--[[
    Dynamic Analyzer for WeAreDevs Obfuscated Scripts
    
    This script instruments the obfuscated code to log execution
    and help reconstruct the original logic.
    
    Usage:
    1. Load this file
    2. Load the obfuscated script
    3. Run and collect logs
    4. Analyze logs to understand behavior
]]

-- Logging configuration
local LOG_FILE = "execution_trace.log"
local MAX_LOG_ENTRIES = 10000
local log_count = 0
local log_buffer = {}

-- State tracking
local state_history = {}
local state_count = {}
local function_calls = {}
local global_accesses = {}

-- Helper function to serialize values
local function serialize(val, depth)
    depth = depth or 0
    if depth > 3 then return "..." end
    
    local t = type(val)
    if t == "nil" then
        return "nil"
    elseif t == "boolean" then
        return tostring(val)
    elseif t == "number" then
        return tostring(val)
    elseif t == "string" then
        if #val > 50 then
            return string.format("%q", val:sub(1, 50) .. "...")
        else
            return string.format("%q", val)
        end
    elseif t == "table" then
        local items = {}
        local count = 0
        for k, v in pairs(val) do
            count = count + 1
            if count > 5 then
                table.insert(items, "...")
                break
            end
            table.insert(items, string.format("[%s]=%s", 
                serialize(k, depth + 1), 
                serialize(v, depth + 1)))
        end
        return "{" .. table.concat(items, ",") .. "}"
    elseif t == "function" then
        return "function"
    else
        return tostring(val)
    end
end

-- Log function
local function log(category, message, data)
    if log_count >= MAX_LOG_ENTRIES then
        return
    end
    
    log_count = log_count + 1
    local entry = string.format("[%05d] [%s] %s", log_count, category, message)
    
    if data then
        entry = entry .. " | " .. serialize(data)
    end
    
    table.insert(log_buffer, entry)
    
    -- Print to console for real-time monitoring
    if log_count <= 100 then
        print(entry)
    end
end

-- Save logs to file
local function save_logs()
    local file = io.open(LOG_FILE, "w")
    if file then
        file:write("=== EXECUTION TRACE ===\n")
        file:write("Total entries: " .. log_count .. "\n")
        file:write("======================\n\n")
        
        for _, entry in ipairs(log_buffer) do
            file:write(entry .. "\n")
        end
        
        file:write("\n=== STATE STATISTICS ===\n")
        local sorted_states = {}
        for state, count in pairs(state_count) do
            table.insert(sorted_states, {state = state, count = count})
        end
        table.sort(sorted_states, function(a, b) return a.count > b.count end)
        
        for i = 1, math.min(50, #sorted_states) do
            file:write(string.format("State %d: %d times\n", 
                sorted_states[i].state, sorted_states[i].count))
        end
        
        file:write("\n=== FUNCTION CALLS ===\n")
        for func, count in pairs(function_calls) do
            file:write(string.format("%s: %d times\n", func, count))
        end
        
        file:write("\n=== GLOBAL ACCESSES ===\n")
        for global, count in pairs(global_accesses) do
            file:write(string.format("%s: %d times\n", global, count))
        end
        
        file:close()
        print("\n[ANALYZER] Logs saved to: " .. LOG_FILE)
    else
        print("\n[ANALYZER] Failed to save logs")
    end
end

-- Hook into global environment
local original_env = getfenv and getfenv() or _ENV
local instrumented_env = {}

-- Track global accesses
setmetatable(instrumented_env, {
    __index = function(t, k)
        global_accesses[k] = (global_accesses[k] or 0) + 1
        log("GLOBAL_GET", k)
        return original_env[k]
    end,
    __newindex = function(t, k, v)
        global_accesses[k] = (global_accesses[k] or 0) + 1
        log("GLOBAL_SET", k, v)
        original_env[k] = v
    end
})

-- Instrument common functions
local original_print = print
_G.print = function(...)
    function_calls["print"] = (function_calls["print"] or 0) + 1
    log("PRINT", "called", {...})
    return original_print(...)
end

local original_require = require
_G.require = function(module)
    function_calls["require"] = (function_calls["require"] or 0) + 1
    log("REQUIRE", module)
    return original_require(module)
end

-- Hook string functions
local original_string_sub = string.sub
string.sub = function(s, i, j)
    log("STRING_SUB", string.format("(%d, %d)", i or 1, j or -1))
    return original_string_sub(s, i, j)
end

-- Hook table functions
local original_table_insert = table.insert
table.insert = function(t, ...)
    log("TABLE_INSERT", "called")
    return original_table_insert(t, ...)
end

-- Hook math functions
local original_math_floor = math.floor
math.floor = function(x)
    log("MATH_FLOOR", tostring(x))
    return original_math_floor(x)
end

-- State machine tracker
local function track_state(state)
    if type(state) == "number" then
        table.insert(state_history, state)
        state_count[state] = (state_count[state] or 0) + 1
        
        if #state_history <= 100 then
            log("STATE", string.format("Transition to %d", state))
        end
    end
end

-- Cleanup handler
local function cleanup()
    print("\n[ANALYZER] Execution finished. Saving logs...")
    save_logs()
    
    print("\n[ANALYZER] Summary:")
    print("  Total log entries: " .. log_count)
    print("  Unique states: " .. #state_history)
    print("  Function calls: " .. (function_calls["print"] or 0) + (function_calls["require"] or 0))
    print("  Global accesses: " .. #global_accesses)
end

-- Register cleanup on exit
if pcall(require, "os") then
    -- Try to register cleanup handler
    local original_exit = os.exit
    os.exit = function(...)
        cleanup()
        return original_exit(...)
    end
end

-- Export analyzer functions
return {
    log = log,
    track_state = track_state,
    save_logs = save_logs,
    cleanup = cleanup,
    get_stats = function()
        return {
            log_count = log_count,
            state_count = state_count,
            function_calls = function_calls,
            global_accesses = global_accesses
        }
    end
}
