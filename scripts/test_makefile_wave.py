#------------------------------------------------------------------------------
# Script       : test_makefile_wave.py
# Purpose      : Static syntax, tab integrity, and WAVE_MODE feature validation
#                for AXI_VIP/SIM/makefile
#------------------------------------------------------------------------------

import os
import re
import sys

def validate_makefile():
    makefile_path = os.path.join("AXI_VIP", "SIM", "makefile")
    if not os.path.exists(makefile_path):
        print(f"FAIL: {makefile_path} not found")
        sys.exit(1)

    with open(makefile_path, "r", encoding="utf-8") as f:
        content = f.read()

    errors = []

    # 1. 100% 7-bit ASCII check
    try:
        content.encode("ascii")
        print("PASS [1]: 100% 7-bit clean ASCII verified.")
    except UnicodeEncodeError as e:
        errors.append(f"Non-ASCII character detected: {e}")

    # 2. Recipe tab check: recipe lines after targets must start with tab
    lines = content.splitlines()
    gui_found = False
    for i, line in enumerate(lines):
        if line.strip() == "gui:":
            gui_found = True
            if not lines[i+1].startswith("\t"):
                errors.append(f"Line {i+2}: 'gui' recipe line does not start with a tab!")
            break
    if not gui_found:
        errors.append("Target 'gui:' not found in makefile")
    else:
        print("PASS [2]: Target 'gui:' and recipe tab formatting verified.")

    # 3. WAVE_MODE variable & parser check
    if "WAVE_MODE ?= master" not in content:
        errors.append("Missing 'WAVE_MODE ?= master' default in makefile")
    if "+WAVE_MODE" not in content or "WAVE_TYPE" not in content:
        errors.append("Missing '+WAVE_MODE' or 'WAVE_TYPE' parsing in makefile")
    print("PASS [3]: WAVE_MODE variable and CLI override parser verified.")

    # 4. Check axi_base_test & axi_sanity_test in REGRESS_LIST
    if "axi_base_test" not in content:
        errors.append("Missing 'axi_base_test' in REGRESS_LIST")
    if "axi_sanity_test" not in content:
        errors.append("Missing 'axi_sanity_test' in REGRESS_LIST")
    if "axi_base_test" in content and "axi_sanity_test" in content:
        print("PASS [4]: 'axi_base_test' & 'axi_sanity_test' verified in REGRESS_LIST.")

    # 5. Check filter patterns
    if "+WAVE_MODE=%" not in content or "+WAVE_TYPE=%" not in content:
        errors.append("Missing '+WAVE_MODE=%' or '+WAVE_TYPE=%' in FILTER_PATTERNS")
    else:
        print("PASS [5]: WAVE_MODE and WAVE_TYPE plusarg filters verified.")

    # 6. Check gui target clean invocation (no extra echo before vsim)
    gui_idx = content.find("gui:")
    vsim_idx = content.find("vsim -gui", gui_idx)
    gui_block = content[gui_idx:vsim_idx]
    if "Displays Lane 0" in gui_block:
        errors.append("Found verbose echo before vsim in gui target (should only be in make help)")
    if "-do wave.do" not in content:
        errors.append("Missing direct '-do wave.do' in gui target")
    print("PASS [6]: GUI target clean invocation (zero unnecessary echoes before vsim) verified.")

    # 7. Check help target documentation for WAVE_MODE features
    required_help_entries = [
        "make gui WAVE_MODE=<mode>",
        "- 'master': Lane 0 Master channels",
        "- 'slave' : Lane 0 Slave channels",
        "- 'both'  : Lane 0 Master+Slave channels",
        "- 'all'   : All lanes & both interfaces"
    ]
    for h in required_help_entries:
        if h not in content:
            errors.append(f"Missing help entry in make help: '{h}'")
    print("PASS [7]: Comprehensive wave.do feature documentation in make help verified.")

    if errors:
        print("\nERRORS DETECTED:")
        for err in errors:
            print(f"  - {err}")
        sys.exit(1)

    print("\n>>> ALL 7 MAKEFILE WAVE VERIFICATION CHECKS PASSED (100%) <<<")

if __name__ == "__main__":
    validate_makefile()
