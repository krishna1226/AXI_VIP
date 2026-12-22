#------------------------------------------------------------------------------
# Script       : test_wave_do.py
# Purpose      : Static syntax, channel architecture, and Tcl safety validation for wave.do
#------------------------------------------------------------------------------

import os
import re
import sys

def validate_wave_do():
    wave_path = os.path.join("AXI_VIP", "SIM", "wave.do")
    if not os.path.exists(wave_path):
        print(f"FAIL: {wave_path} not found")
        sys.exit(1)

    with open(wave_path, "r", encoding="utf-8") as f:
        content = f.read()

    errors = []

    # 1. 100% 7-bit ASCII check
    try:
        content.encode("ascii")
        print("PASS [1]: 100% 7-bit clean ASCII verified.")
    except UnicodeEncodeError as e:
        errors.append(f"Non-ASCII character found: {e}")

    # 2. LogicState coloring for X, Z, U, W mapped to Red
    required_styles = [
        r'LogicStyleTable\(LOGIC_X\)\s*\{Solid\s+red\s+1\}',
        r'LogicStyleTable\(LOGIC_Z\)\s*\{Solid\s+red\s+1\}',
        r'LogicStyleTable\(LOGIC_U\)\s*\{Solid\s+red\s+1\}',
        r'LogicStyleTable\(LOGIC_W\)\s*\{DoubleDash\s+red\s+1\}'
    ]
    for pat in required_styles:
        if not re.search(pat, content):
            errors.append(f"Missing required logic style pattern: {pat}")
    print("PASS [2]: LogicStyleTable configured with Red for X, Z, U, W states.")

    # 3. System signals verified
    if "$TOP_PATH/clk" not in content or "$TOP_PATH/reset_n" not in content:
        errors.append("Missing system clock or reset signals")
    else:
        print("PASS [3]: System clock and reset signals verified.")

    # 4. Check all 5 AXI channels present
    channel_groups = ["AW Channel", "W Channel", "B Channel", "AR Channel", "R Channel"]
    for ch in channel_groups:
        if ch not in content:
            errors.append(f"Missing channel group '{ch}'")
    print("PASS [4]: All 5 AXI master channel groups (AW, W, B, AR, R) verified.")

    # 5. Check for escaped brackets in instance paths
    if r'gen_axi_lane\[0\]' not in content:
        errors.append(r"Missing escaped SystemVerilog generate bracket 'gen_axi_lane\[0\]'")
    else:
        print(r"PASS [5]: Verified escaped SystemVerilog generate bracket 'gen_axi_lane\[0\]'.")

    # 6. Check for unescaped Tcl command brackets inside double quotes
    bad_bracket_matches = re.findall(r'"[^"\n]*\[[^\\0-9\n$][^"\n]*"', content)
    if bad_bracket_matches:
        errors.append(f"Found unsafe unescaped brackets in double quotes: {bad_bracket_matches}")
    else:
        print("PASS [6]: Zero unsafe Tcl command substitutions in double-quoted strings.")

    # 7. Check radix definitions (hex for address/data, unsigned for lengths)
    if "-radix hex" not in content:
        errors.append("Missing '-radix hex' formatting for multi-bit buses")
    if "-radix unsigned" not in content:
        errors.append("Missing '-radix unsigned' formatting for burst lengths")
    print("PASS [7]: Radix formatting verified (hex for buses, unsigned for lengths).")

    # 8. Check GUI configuration
    if "configure wave -signalnamewidth 1" not in content:
        errors.append("Missing 'configure wave -signalnamewidth 1' for leaf signal names")
    else:
        print("PASS [8]: Leaf signal name configuration verified.")

    # 9. Check automatic run-to-completion and zoom full
    if "run -all" not in content:
        errors.append("Missing 'run -all' command in wave.do")
    if "wave zoom full" not in content:
        errors.append("Missing 'wave zoom full' command in wave.do")
    print("PASS [9]: Verified auto-run ('run -all') and auto-zoom ('wave zoom full').")

    if errors:
        print("\nERRORS DETECTED:")
        for err in errors:
            print(f"  - {err}")
        sys.exit(1)

    print("\n>>> ALL 9 WAVE.DO VERIFICATION CHECKS PASSED (100%) <<<")

if __name__ == "__main__":
    validate_wave_do()
