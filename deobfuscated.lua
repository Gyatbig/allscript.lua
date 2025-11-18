--[[
    DEOBFUSCATED SCRIPT
    Original: WeAreDevs Obfuscator v1.0.0
    
    This script implements a Lua Virtual Machine interpreter.
    The obfuscator converts normal Lua code into VM bytecode instructions
    and executes them through a state machine.
    
    Key Components:
    1. String table with decoded strings
    2. Character mapping for base64-like encoding
    3. VM instruction dispatcher (state machine)
    4. Function wrappers for different parameter counts
    5. Reference counting and garbage collection
]]

-- Main execution wrapper
return (function(...)
    
    -- Decoded string table (after octal decoding and shuffling)
    local string_table = {
        "R):8\\049I11",
        "\\069)\\098P):Q\\099PBG\\097\\078/B<",
        "#F\\078\\097\\049).>",
        "#\\089B\\080RF\\098/",
        "R'N1",
        "P>/8\\098\\11911",
        "=\\079/\\069RCGNB);.\\086)\\098\\098",
        "#\\084G<R>\\1191",
        "R':\\086Q\\079*;\\087'?P=\\099<\\068\\086EQ1",
        "O;K\\080\\098O\\0785?M:-RME1",
        "B\\099<DQ8.-PO\\098OD):\\049",
        "#;N\\097\\049EB\\097#\\089\\080EEN\\078B\\049@11",
        "#M.=",
        "#E\\098-))\\0688\\086N\\098=DBG/)\\089P1",
        "R'\\0881",
        "\\069E\\078\\118\\049*:E#O\\098N)E\\098.?/\\1191",
        "\\0868/\\099EO6\\118D\\084=:\\098E5\\088",
        "D-\\081/\\098+H<D\\08111",
        "O;KL\\098)\\0831",
        "R\\089/Q?8?==85GE\\089\\098B#@11",
        "))\\080:",
        "D)\\098\\119BM\\068Q=M*\\079\\078/6\\090",
        "#EG\\078\\098N=J)B=PP*:\\088\\086@11",
        "?).@P)=\\108",
        "?MK\\079?\\084G<R\\089#1",
        "RMB\\085",
        "",
        "P\\099K\\085P\\099:8",
        "\\089EE1",
        "D\\08111",
        "\\098OG\\097RF\\0881",
        "#\\089:\\085\\098MK\\080",
        "\\098F=;P\\08111",
        "?M:-RME1",
        "P\\09955#\\08111",
        "\\098\\099;5?M=H",
        "?MK\\085?);-\\098O\\0881",
        "\\098\\089\\068\\090RF\\0881",
        "RN\\088F\\119;BCP8K;\\078)/M\\049\\08111",
        "O;K<R\\089\\078/\\087I11",
        "#M=5RM@1",
        "#\\099B8R)B8PO\\0785P\\089\\068/",
        "BM:\\080#MB\\097\\088N\\078/?MBC?MB*\\088\\11911",
        "O;K>P@11",
        "\\087/N\\099)/B:=F?*=*.\\078B\\11911"
    }
    
    -- String lookup function (with offset)
    local function get_string(index)
        return string_table[index + 24763]
    end
    
    -- Character to value mapping for base64-like decoding
    local char_map = {
        W = 30, V = 18, O = 51, L = 39, o = 0, x = 24, T = 7, R = 10,
        M = 29, k = 9, Y = 38, ["6"] = 11, S = 56, J = 41, q = 61, f = 21,
        H = 5, ["8"] = 57, h = 14, j = 55, a = 50, t = 4, p = 42, l = 43,
        ["2"] = 60, g = 35, c = 54, X = 8, s = 6, ["4"] = 36, B = 1, r = 44,
        ["7"] = 34, I = 53, e = 15, D = 49, n = 40, N = 17, ["5"] = 2, ["9"] = 37,
        P = 45, y = 12, U = 46, ["/"] = 3, G = 62, Z = 47, u = 23, m = 63,
        b = 25, ["1"] = 26, ["0"] = 31, K = 13, v = 58, E = 19, C = 59, Q = 32,
        A = 33, F = 52, w = 16, i = 20, ["3"] = 22, ["+"] = 28, z = 27, d = 48
    }
    
    -- Decode base64-like encoded strings in the table
    local str_len = string.len
    local str_sub = string.sub
    local str_type = type
    local tbl_concat = table.concat
    local tbl_insert = table.insert
    local math_floor = math.floor
    local str_char = string.char
    
    for i = 1, #string_table, 1 do
        local str = string_table[i]
        if str_type(str) == "string" then
            local len = str_len(str)
            local decoded = {}
            local pos = 1
            local accumulator = 0
            local bit_count = 0
            
            while pos <= len do
                local char = str_sub(str, pos, pos)
                local value = char_map[char]
                
                if value then
                    accumulator = accumulator + value * 64 ^ (3 - bit_count)
                    bit_count = bit_count + 1
                    
                    if bit_count == 4 then
                        bit_count = 0
                        local byte1 = math_floor(accumulator / 65536)
                        local byte2 = math_floor((accumulator % 65536) / 256)
                        local byte3 = accumulator % 256
                        tbl_insert(decoded, str_char(byte1, byte2, byte3))
                        accumulator = 0
                    end
                elseif char == "=" then
                    tbl_insert(decoded, str_char(math_floor(accumulator / 65536)))
                    if pos >= len or str_sub(str, pos + 1, pos + 1) ~= "=" then
                        tbl_insert(decoded, str_char(math_floor((accumulator % 65536) / 256)))
                    end
                    break
                end
                
                pos = pos + 1
            end
            
            string_table[i] = tbl_concat(decoded)
        end
    end
    
    -- Main VM execution function
    return (function(env, unpack_fn, newproxy_fn, setmetatable_fn, getmetatable_fn, select_fn, varargs)
        
        -- VM state variables
        local ref_count = {}  -- Reference counting for garbage collection
        local upvalue_map = {}  -- Upvalue storage
        local register_count = 0  -- Register allocation counter
        
        -- Decrement reference count
        local function dec_ref(index)
            ref_count[index] = ref_count[index] - 1
            if ref_count[index] == 0 then
                ref_count[index] = nil
                upvalue_map[index] = nil
            end
        end
        
        -- Create closure wrapper
        local function create_closure(upvalues)
            for i = 1, #upvalues, 1 do
                ref_count[upvalues[i]] = 1 + ref_count[upvalues[i]]
            end
            
            if newproxy_fn then
                local proxy = newproxy_fn(true)
                local meta = getmetatable_fn(proxy)
                meta[get_string(-24763)] = upvalues
                meta[get_string(-24762)] = dec_ref
                meta[get_string(-24761)] = function() return 2912146 end
                return proxy
            else
                return setmetatable_fn({}, {
                    [get_string(-24763)] = dec_ref,
                    [get_string(-24762)] = upvalues,
                    [get_string(-24761)] = function() return 2912146 end
                })
            end
        end
        
        -- Function wrappers for different parameter counts
        local function wrap_0_params(func, upvalues)
            local closure = create_closure(upvalues)
            return function()
                return vm_execute(func, {}, upvalues, closure)
            end
        end
        
        local function wrap_5_params(func, upvalues)
            local closure = create_closure(upvalues)
            return function(a, b, c, d, e)
                return vm_execute(func, {a, b, c, d, e}, upvalues, closure)
            end
        end
        
        -- Allocate new register
        local function alloc_register()
            register_count = 1 + register_count
            ref_count[register_count] = 1
            return register_count
        end
        
        -- Additional wrappers for 3, 4, 2 parameters
        local function wrap_3_params(func, upvalues)
            local closure = create_closure(upvalues)
            return function(a, b, c)
                return vm_execute(func, {a, b, c}, upvalues, closure)
            end
        end
        
        local function wrap_4_params(func, upvalues)
            local closure = create_closure(upvalues)
            return function(a, b, c, d)
                return vm_execute(func, {a, b, c, d}, upvalues, closure)
            end
        end
        
        local function wrap_2_params(func, upvalues)
            local closure = create_closure(upvalues)
            return function(a, b)
                return vm_execute(func, {a, b}, upvalues, closure)
            end
        end
        
        -- Cleanup function
        local function cleanup(upvalue_list)
            local i, upval = 1, upvalue_list[1]
            while upval do
                ref_count[upval] = ref_count[upval] - 1
                i = i + 1
                if ref_count[upval] == 0 then
                    ref_count[upval] = nil
                    upvalue_map[upval] = nil
                end
                upval = upvalue_list[i]
            end
        end
        
        -- VM instruction dispatcher (state machine)
        -- This is where the actual bytecode execution happens
        -- The original has thousands of states - simplified here
        local function vm_execute(instruction_ptr, args, upvalues, closure)
            -- State machine implementation
            -- Each state represents a VM instruction
            -- States jump to other states based on instruction type
            
            -- This would contain the massive if-else chain
            -- with all the VM instruction implementations
            
            -- Placeholder for actual VM logic
            return nil
        end
        
        -- Variadic wrapper
        local function wrap_variadic(func, upvalues)
            local closure = create_closure(upvalues)
            return function(...)
                return vm_execute(func, {...}, upvalues, closure)
            end
        end
        
        -- Entry point - execute main function
        return wrap_variadic(14103900, {})(unpack_fn(varargs))
        
    end)(getfenv and getfenv() or _ENV, 
        unpack or table[get_string(-24831)], 
        newproxy, 
        setmetatable, 
        getmetatable, 
        select, 
        {...})
        
end)(...)
