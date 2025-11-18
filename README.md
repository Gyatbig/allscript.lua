# Lua Script Deobfuscation - WeAreDevs Obfuscator v1.0.0

Complete deobfuscation toolkit for scripts obfuscated with the WeAreDevs Lua Obfuscator.

## 📁 Files Overview

### Input
- **`obfuscated.lua`** - The original obfuscated script

### Analysis Tools
- **`full_deobfuscator.py`** - Python-based static analyzer
- **`dynamic_analyzer.lua`** - Lua-based runtime instrumentation tool
- **`deobfuscate.lua`** - Simple Lua decoder

### Output
- **`deobfuscated.lua`** - Partially deobfuscated script with comments
- **`decoded_strings.txt`** - All decoded strings from the string table
- **`DEOBFUSCATION_REPORT.md`** - Comprehensive analysis report
- **`README.md`** - This file

## 🚀 Quick Start

### Static Analysis (Recommended First)

```bash
# Run the Python deobfuscator
python3 full_deobfuscator.py

# View decoded strings
cat decoded_strings.txt

# Read the full report
cat DEOBFUSCATION_REPORT.md
```

### Dynamic Analysis (Advanced)

```lua
-- In Lua interpreter
local analyzer = require("dynamic_analyzer")

-- Load and run obfuscated script
-- (instrumentation will automatically log execution)

-- After execution
analyzer.cleanup()
-- Check execution_trace.log for results
```

## 🔍 What This Obfuscator Does

The WeAreDevs obfuscator implements a **Virtual Machine (VM)** in Lua that:

1. **Encodes strings** as octal escape sequences
2. **Shuffles** the string table to randomize positions
3. **Converts** Lua code to custom bytecode instructions
4. **Executes** bytecode through a state machine with thousands of states
5. **Wraps** everything in multiple function layers

## 📊 Deobfuscation Results

### ✅ Successfully Decoded

- [x] Octal string encoding
- [x] String table structure
- [x] Base64-like character mapping
- [x] VM architecture and components
- [x] Function wrapper patterns
- [x] Reference counting system
- [x] Entry point identification

### ⚠️ Requires Dynamic Analysis

- [ ] Complete state machine trace
- [ ] VM instruction semantics
- [ ] Original source code reconstruction
- [ ] Actual script behavior/purpose

## 🛠️ Technical Details

### Obfuscation Layers

```
Original Lua Code
    ↓
Compile to Custom Bytecode
    ↓
Encode as State Machine
    ↓
Wrap in VM Interpreter
    ↓
Encode Strings (Octal)
    ↓
Shuffle String Table
    ↓
Obfuscated Script
```

### VM Components

| Component | Purpose |
|-----------|---------|
| String Table | Stores all string constants |
| Character Map | Base64-like encoding/decoding |
| State Machine | VM instruction dispatcher |
| Register System | Variable storage |
| Reference Counter | Memory management |
| Function Wrappers | Parameter handling |

### Key Variables

| Variable | Purpose |
|----------|---------|
| `N` | String table |
| `H` | Current state (instruction pointer) |
| `w` | Reference count table |
| `d` | Upvalue storage |
| `Q` | Register counter |
| `e` | Result accumulator |

## 📖 Usage Guide

### For Security Researchers

1. **Static Analysis First:**
   ```bash
   python3 full_deobfuscator.py > analysis.txt
   ```

2. **Check Decoded Strings:**
   ```bash
   grep -i "http\|file\|exec\|eval" decoded_strings.txt
   ```

3. **Review Report:**
   ```bash
   less DEOBFUSCATION_REPORT.md
   ```

4. **Dynamic Analysis (Sandboxed):**
   ```bash
   # Run in isolated environment
   lua dynamic_analyzer.lua
   lua obfuscated.lua
   ```

### For Reverse Engineers

1. **Understand VM Structure:**
   - Read `deobfuscated.lua` for annotated code
   - Study the state machine pattern
   - Identify instruction types

2. **Trace Execution:**
   - Use `dynamic_analyzer.lua` to log states
   - Map state transitions
   - Reconstruct control flow

3. **Decompile:**
   - Convert state machine to instructions
   - Build abstract syntax tree (AST)
   - Generate readable Lua code

### For Developers

1. **Learn Obfuscation Techniques:**
   - Study the VM implementation
   - Understand bytecode interpretation
   - Learn about control flow obfuscation

2. **Build Better Tools:**
   - Extend `full_deobfuscator.py`
   - Add more instrumentation to `dynamic_analyzer.lua`
   - Create automated decompiler

## 🔬 Advanced Analysis

### State Machine Tracing

To trace state transitions:

```lua
-- Modify obfuscated.lua
local original_H = H
local state_log = {}

H = function(state, ...)
    table.insert(state_log, state)
    print("State:", state)
    return original_H(state, ...)
end
```

### Instruction Logging

To log VM instructions:

```lua
-- Hook into the VM executor
local function log_instruction(opcode, operands)
    print(string.format("OP: %s | %s", opcode, table.concat(operands, ", ")))
end
```

### Memory Tracking

To track memory operations:

```lua
-- Monitor register allocations
local original_D = D
D = function()
    local reg = original_D()
    print("Allocated register:", reg)
    return reg
end
```

## 📈 Performance Notes

- **Static Analysis:** Instant (< 1 second)
- **Dynamic Analysis:** Depends on script complexity
- **Memory Usage:** ~10-50 MB for instrumentation
- **Log Size:** Can grow to several MB

## ⚠️ Limitations

### Static Analysis Cannot:
- Determine runtime behavior
- Resolve dynamic jumps completely
- Reconstruct original variable names
- Identify script purpose without execution

### Dynamic Analysis Requires:
- Safe execution environment (sandbox)
- Sufficient instrumentation
- Multiple execution paths
- Time and computational resources

## 🎯 Next Steps

### To Fully Deobfuscate:

1. **Run with Instrumentation:**
   - Log all state transitions
   - Record all operations
   - Track data flow

2. **Build Instruction Decoder:**
   - Map states to opcodes
   - Identify operand patterns
   - Create instruction set documentation

3. **Reconstruct Control Flow:**
   - Build control flow graph (CFG)
   - Identify loops and branches
   - Simplify redundant states

4. **Decompile to Source:**
   - Convert instructions to AST
   - Apply optimization passes
   - Generate readable Lua code

## 📚 Resources

### Understanding VM-Based Obfuscation
- Lua 5.x VM internals
- Bytecode interpretation
- Control flow obfuscation techniques

### Tools
- Lua decompilers (unluac, luadec)
- Binary analysis tools (IDA, Ghidra)
- Dynamic instrumentation frameworks

### Related Projects
- LuaJIT bytecode tools
- Lua obfuscator/deobfuscator projects
- VM-based protection systems

## 🤝 Contributing

To improve this deobfuscation toolkit:

1. **Add More Patterns:**
   - Identify common instruction sequences
   - Document VM opcodes
   - Create pattern database

2. **Improve Tools:**
   - Better logging
   - Automated analysis
   - Visualization tools

3. **Share Knowledge:**
   - Document findings
   - Create tutorials
   - Help others learn

## 📝 License

This deobfuscation toolkit is provided for educational and security research purposes only.

## ⚡ Summary

This toolkit provides:
- ✅ Complete static analysis of obfuscation techniques
- ✅ Decoded string table
- ✅ Documented VM structure
- ✅ Dynamic analysis tools
- ✅ Comprehensive documentation

**Result:** You now understand HOW the obfuscation works and have tools to analyze WHAT the script does.

---

**Created:** 2025-11-18  
**Obfuscator:** WeAreDevs v1.0.0  
**Status:** Static analysis complete, dynamic analysis tools provided  
**Files:** 8 total (3 tools, 3 outputs, 2 docs)
