param([switch]$Worker, [string]$Video, [string]$Sub, [string]$Upscale = "no", [string]$Compress = "no", [string]$Style = "normal")

$ErrorActionPreference = "Stop"
$inv = [Globalization.CultureInfo]::InvariantCulture
Set-Location -LiteralPath $PSScriptRoot

$lockFile   = Join-Path $PSScriptRoot "hardsub.lock"
$statusFile = Join-Path $PSScriptRoot "hardsub_status.txt"

# Upscale choices: the box (long side, short side) the picture must fit in
$sizes = @{ "720" = 1280, 720; "1080" = 1920, 1080; "hd" = 1920, 1080; "4k" = 3840, 2160 }

function Write-Status($text) {
    try { [IO.File]::WriteAllText($statusFile, $text) } catch {}
}

function Read-Status {
    try { [IO.File]::ReadAllText($statusFile) } catch { "" }
}

# The background job holds the lock file open for as long as it encodes
function Test-Running {
    if (-not (Test-Path -LiteralPath $lockFile)) { return $false }
    try { [IO.File]::Open($lockFile, "Open", "ReadWrite", "None").Close(); return $false }
    catch { return $true }
}

function Get-Info($path) {
    $json = ffprobe -v error -select_streams V:0 -show_streams -show_format -of json $path
    if ($LASTEXITCODE -ne 0) { throw "ffprobe can't read $path" }
    $info = ($json -join "`n") | ConvertFrom-Json
    if (-not $info.streams) { throw "No video stream in $path" }
    return $info
}

function Get-SiblingPath($name, $suffix) {
    Join-Path $PSScriptRoot ([IO.Path]::GetFileNameWithoutExtension($name) + $suffix)
}

# Output width and height for a choice; "no" gives the source size as ffmpeg decodes it
function Get-FrameSize($stream, $choice) {
    $w = [int]$stream.width
    $h = [int]$stream.height
    $pixelAspect = 1.0
    if ($stream.sample_aspect_ratio -match '^([1-9]\d*):([1-9]\d*)$') { $pixelAspect = [double]$Matches[1] / [double]$Matches[2] }
    $rotation = ($stream.side_data_list | Where-Object { $null -ne $_.rotation } | Select-Object -First 1).rotation
    if ([Math]::Abs([int]$rotation) % 180 -eq 90) { $w, $h = $h, $w; $pixelAspect = 1 / $pixelAspect }
    if ($choice -eq "no") { return $w, $h }

    # Keep the picture's shape, so nothing gets stretched or cropped
    $shownWidth = $w * $pixelAspect
    $box = $sizes[$choice]
    $factor = [Math]::Min($box[0] / [Math]::Max($shownWidth, $h), $box[1] / [Math]::Min($shownWidth, $h))
    return (2 * [int][Math]::Round($shownWidth * $factor / 2)), (2 * [int][Math]::Round($h * $factor / 2))
}

# ---------- Background job: runs hidden and does the encoding ----------
if ($Worker) {
    $lock = $null
    for ($i = 0; $i -lt 20 -and -not $lock; $i++) {
        try { $lock = [IO.File]::Open($lockFile, "OpenOrCreate", "ReadWrite", "None") }
        catch { Start-Sleep -Milliseconds 100 }
    }
    if (-not $lock) { exit 1 }

    $inPath  = Join-Path $PSScriptRoot $Video
    $out     = Get-SiblingPath $Video "_hardsub.mp4"
    $partial = Get-SiblingPath $Video ".partial.mp4"
    # Plain temporary name, so the ffmpeg filter needs no escaping
    $tmpSub     = "_sub_tmp_$PID$([IO.Path]::GetExtension($Sub))"
    $tmpSubPath = Join-Path $PSScriptRoot $tmpSub
    $success = $false

    try {
        Write-Status "Preparing..."

        # Stop Windows from sleeping while encoding (the screen may still turn off)
        Add-Type -Namespace HardSub -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
        [void][HardSub.Power]::SetThreadExecutionState([uint32]2147483649)  # ES_CONTINUOUS | ES_SYSTEM_REQUIRED

        $info = Get-Info $inPath
        $v = $info.streams[0]
        $duration = [double]::Parse($info.format.duration, $inv)
        $is10bit = $v.pix_fmt -match 'p(010|10|12)'
        $useHevc = $is10bit -or $v.codec_name -eq "hevc"

        if ($Compress -eq "yes") {
            # CPU HEVC: slower, but much smaller files for similar quality
            $useHevc = $true
            $codec = "libx265"
            $pix = if ($is10bit) { "yuv420p10le" } else { "yuv420p" }
            $enc = "-c:v", $codec, "-preset", "medium", "-crf", "24"
        } else {
            # NVIDIA encoder if it works, otherwise CPU
            $codec = if ($useHevc) { "hevc_nvenc" } else { "h264_nvenc" }
            $pix   = if ($is10bit) { "p010le" } else { "yuv420p" }
            $ErrorActionPreference = "Continue"
            ffmpeg -nostdin -v quiet -f lavfi -i color=s=256x256:d=0.2 -pix_fmt $pix -c:v $codec -f null -
            if ($LASTEXITCODE -eq 0) {
                $enc = "-c:v", $codec, "-preset", "p6", "-rc", "vbr", "-cq", "23", "-b:v", "0", "-spatial-aq", "1"
            } else {
                $codec = if ($useHevc) { "libx265" } else { "libx264" }
                if ($is10bit) { $pix = "yuv420p10le" }
                $crf = if ($useHevc) { "23" } else { "21" }
                $enc = "-c:v", $codec, "-preset", "medium", "-crf", $crf
            }
            $ErrorActionPreference = "Stop"
        }
        if ($useHevc) { $enc += "-tag:v", "hvc1" }

        $w, $h = Get-FrameSize $v $Upscale

        # Cap the video bitrate near the source's, so the file can't balloon
        $srcRate = [double]$v.bit_rate
        if (-not $srcRate) { $srcRate = [double]$info.format.bit_rate }
        if ($srcRate) {
            $srcW, $srcH = Get-FrameSize $v "no"
            $cap = $srcRate * [Math]::Pow(($w * $h) / ($srcW * $srcH), 0.75)
            # AV1 and VP9 compress better than H.264, so allow more room
            if ($v.codec_name -in "av1", "vp9") { $cap *= 1.5 }
            if ($Compress -eq "yes") { $cap *= 0.6 }
            $kbps = [int]($cap / 1000)
            $enc += "-maxrate", "${kbps}k", "-bufsize", "$(2 * $kbps)k"
        }

        # Box style: white text on a see-through black box (srt and vtt only)
        $subFilter = "subtitles=$tmpSub"
        if ($Style -eq "box" -and $Sub -match '\.(srt|vtt)$') {
            $subFilter += ":force_style='FontName=Arial,FontSize=20,PrimaryColour=&H00FFFFFF,OutlineColour=&H40000000,BorderStyle=3,Outline=1,Shadow=0,MarginV=27,ScaledBorderAndShadow=yes'"
        }
        $filters = "$subFilter,format=$pix"
        # Scale before drawing the text, so the subtitles stay sharp
        if ($Upscale -ne "no") { $filters = "scale=${w}:${h}:flags=lanczos,setsar=1,$filters" }

        [IO.File]::Copy((Join-Path $PSScriptRoot $Sub), $tmpSubPath, $true)
        $env:FFREPORT = "file=hardsub_ffmpeg.log:level=16"   # ffmpeg errors go to this file

        $ErrorActionPreference = "Continue"
        ffmpeg -nostdin -y -loglevel error -nostats -progress pipe:1 -i $inPath `
            -map 0:V:0 -map "0:a?" -map_metadata 0 -map_chapters 0 `
            -vf $filters $enc -fps_mode passthrough -c:a copy $partial |
            ForEach-Object {
                if ($_ -match '^frame=\s*(\d+)') { $frame = $Matches[1] }
                if ($_ -match '^fps=\s*([\d.]+)') { $fps = $Matches[1] }
                if ($_ -match '^out_time_us=(\d+)') { $done = [double]$Matches[1] / 1000000 }
                if ($_ -match '^speed=\s*([\d.]+)x') { $speed = [double]::Parse($Matches[1], $inv) }
                if ($_ -match '^progress=' -and $speed -gt 0) {
                    $left = [Math]::Max(0, ($duration - $done) / $speed)
                    Write-Status ("{0:N1}%  left {1:hh\:mm\:ss}  finishes about {2:HH:mm:ss}  (frame {3}, fps {4}, {5}x, {6})" -f `
                        [Math]::Min(100, 100 * $done / $duration), [TimeSpan]::FromSeconds($left),
                        (Get-Date).AddSeconds($left), $frame, $fps, $speed, $codec)
                }
            }
        $code = $LASTEXITCODE
        $ErrorActionPreference = "Stop"
        $env:FFREPORT = $null   # otherwise ffprobe below overwrites the log
        if ($code -ne 0) { throw "ffmpeg exit code $code, see hardsub_ffmpeg.log" }

        # Accept the result only if it has the chosen size and the source length
        $o = Get-Info $partial
        $outDuration = [double]::Parse($o.format.duration, $inv)
        if ($o.streams[0].width -ne $w -or $o.streams[0].height -ne $h -or [Math]::Abs($outDuration - $duration) -gt 2) {
            throw "Output size or length is not what was expected"
        }

        Move-Item -LiteralPath $partial -Destination $out
        $success = $true
        $message = "Done: $out"
        # One-time use: disable the script only after success
        Move-Item -LiteralPath $PSCommandPath -Destination "$PSCommandPath.done" -Force -ErrorAction SilentlyContinue
    }
    catch {
        $message = "FAILED: $($_.Exception.Message)"
    }
    finally {
        Remove-Item -LiteralPath $tmpSubPath -ErrorAction SilentlyContinue
        if (-not $success) { Remove-Item -LiteralPath $partial -ErrorAction SilentlyContinue }
    }

    Write-Status $message
    $lock.Close()
    Remove-Item -LiteralPath $lockFile -ErrorAction SilentlyContinue
    try { [void][HardSub.Power]::SetThreadExecutionState([uint32]2147483648) } catch {}   # allow sleep again
    try {
        $icon = if ($success) { 64 } else { 16 }
        [void](New-Object -ComObject WScript.Shell).Popup($message, 0, "hardsub", $icon + 4096)
    } catch {}
    exit
}

# ---------- Visible window: confirm, start the job, show progress ----------
function Select-File($items, $what) {
    if ($items.Count -eq 1) { return $items[0] }
    Write-Host "Several $what files found:"
    for ($i = 0; $i -lt $items.Count; $i++) { Write-Host "  $($i + 1). $($items[$i].Name)" }
    do { $n = Read-Host "Number" } until ($n -match '^\d{1,3}$' -and [int]$n -ge 1 -and [int]$n -le $items.Count)
    return $items[[int]$n - 1]
}

function Show-Banner {
    Write-Host @'

   #### #   #  ###  ##### ####  ###  ####
  #      # #  #   #   #   #   #  #  #
  #  ##   #   #####   #   ####   #  #  ##
  #   #   #   #   #   #   #   #  #  #   #
   ####   #   #   #   #   ####  ###  ####

  
  #   #
   # #
   # #
  #   #

   #### #      ###  #   # ####  #####
  #     #     #   # #   # #   # #
  #     #     ##### #   # #   # ####
  #     #     #   # #   # #   # #
   #### ##### #   #  ###  ####  #####

  Credits: Gyatbig x Claude (helps)

'@ -ForegroundColor Cyan
}

function Show-Progress {
    Write-Host "Encoding runs in the background. You can close this window." -ForegroundColor Cyan
    Write-Host "Run the script again to see progress. To cancel, end ffmpeg.exe in Task Manager."
    while (Test-Running) {
        Write-Host -NoNewline ("`r" + "$(Read-Status)".PadRight(100))
        Start-Sleep -Seconds 1
    }
    $last = "$(Read-Status)"
    if ($last -notmatch '^(Done|FAILED)') { $last = "The job stopped before finishing. Run the script again." }
    Write-Host ""
    Write-Host $last
}

function Start-HardSub {
    foreach ($tool in "ffmpeg", "ffprobe") {
        if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool is not installed or not in PATH" }
    }

    $files  = @(Get-ChildItem -LiteralPath $PSScriptRoot -File)
    $videos = @($files | Where-Object { $_.Extension -eq ".mp4" -and $_.BaseName -notmatch '(_hardsub|\.partial)$' })
    if (-not $videos) { throw "No mp4 found in this folder" }
    $videoFile = Select-File $videos "video"

    $subs = @($files | Where-Object { $_.Extension -in ".srt", ".ass", ".ssa", ".vtt" -and $_.Name -notlike "_sub_tmp_*" })
    if (-not $subs) { throw "No srt, ass, ssa or vtt found in this folder" }
    $named = @($subs | Where-Object { $_.BaseName -eq $videoFile.BaseName })
    $subFile = if ($named.Count -eq 1) { $named[0] } else { Select-File $subs "subtitle" }

    $out = Get-SiblingPath $videoFile.Name "_hardsub.mp4"
    if (Test-Path -LiteralPath $out) { throw "Output already exists, move it first: $out" }
    $v = (Get-Info $videoFile.FullName).streams[0]
    $srcW, $srcH = Get-FrameSize $v "no"

    Write-Host ""
    Write-Host "Video     $($videoFile.Name)"
    Write-Host "Subtitle  $($subFile.Name)"
    Write-Host "Source    ${srcW}x${srcH}, $($v.codec_name), $($v.pix_fmt)"

    do {
        $choice = "$(Read-Host 'Upscale? Type 720, 1080 (or hd), 4k, or no')".Trim().ToLower() -replace 'p$'
    } until ($choice -eq "no" -or $sizes.ContainsKey($choice))
    $w, $h = Get-FrameSize $v $choice

    do { $compressChoice = "$(Read-Host 'Compress to a smaller file? Slower (yes/no)')".Trim().ToLower() } until ($compressChoice -in "yes", "no")
    do { $styleChoice = "$(Read-Host 'Subtitle style? (normal/box)')".Trim().ToLower() } until ($styleChoice -in "normal", "box")

    Write-Host "Output    $([IO.Path]::GetFileName($out)), ${w}x${h}, compress: $compressChoice, style: $styleChoice"
    if ($w * $h -lt $srcW * $srcH) {
        Write-Host "WARNING: this is smaller than the source, so the picture will shrink." -ForegroundColor Yellow
    }
    if ($v.color_transfer -in "smpte2084", "arib-std-b67") {
        Write-Host "WARNING: HDR video. HDR metadata may be lost and subtitles may look very bright." -ForegroundColor Yellow
    }
    if ($v.pix_fmt -match '422|444') { Write-Host "WARNING: color sampling will be reduced to 4:2:0." -ForegroundColor Yellow }
    if ($styleChoice -eq "box" -and $subFile.Extension -in ".ass", ".ssa") {
        Write-Host "NOTE: $($subFile.Extension) files keep their own style, so no box is added." -ForegroundColor Yellow
    }

    do { $answer = Read-Host "Is this correct? Continue? (yes/no)" } until ($answer -match '^(y|yes|n|no)$')
    if ($answer -match '^n') { Write-Host "Cancelled, nothing changed"; return }

    Write-Status "Starting..."
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Worker " +
                 "-Video `"$($videoFile.Name)`" -Sub `"$($subFile.Name)`" -Upscale $choice -Compress $compressChoice -Style $styleChoice"
    $job = Start-Process powershell.exe -ArgumentList $arguments -WindowStyle Hidden -WorkingDirectory $env:SystemRoot -PassThru
    while ((Read-Status) -eq "Starting..." -and -not $job.HasExited) { Start-Sleep -Milliseconds 200 }
    Show-Progress
}

try {
    Show-Banner
    if (Test-Running) { Show-Progress } else { Start-HardSub }
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
}
[void](Read-Host "Press Enter to close this window")
