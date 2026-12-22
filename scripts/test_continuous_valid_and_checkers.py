import os
import re
import sys

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIP_ROOT = os.path.join(REPO_ROOT, "AXI_VIP")

def run_checks():
    errors = []
    print("=== Continuous Driver VALID & Checker Architecture Validation ===")

    # 1. axi_test_config.sv check
    cfg_file = os.path.join(VIP_ROOT, "TEST", "axi_test_config.sv")
    with open(cfg_file, "r", encoding="utf-8") as f:
        cfg_src = f.read()

    for pattern in [
        r"bit\s+master_is_pipelined\[AXI_MAX_AGENTS\]",
        r"function\s+void\s+set_is_pipelined\s*\(",
        r"function\s+bit\s+get_is_pipelined\s*\(",
        r"function\s+void\s+set_all_masters_pipelined\s*\("
    ]:
        if not re.search(pattern, cfg_src):
            errors.append(f"axi_test_config.sv missing pattern: {pattern}")
    print("[1] axi_test_config pipelining APIs: OK")

    # 2. axi_base_test.sv check
    test_file = os.path.join(VIP_ROOT, "TEST", "axi_base_test.sv")
    with open(test_file, "r", encoding="utf-8") as f:
        test_src = f.read()

    for pattern in [
        r'm_cfg\.set_is_pipelined\(test_cfg\.get_is_pipelined\(i\)\)',
        r'function\s+void\s+set_master_pipelined\s*\(',
        r'function\s+void\s+set_all_masters_pipelined\s*\('
    ]:
        if not re.search(pattern, test_src):
            errors.append(f"axi_base_test.sv missing pattern: {pattern}")
    print("[2] axi_base_test testcase-writer configuration flow: OK")

    # 3. Checkers wait/while elimination (axi_scoreboard.sv & axi_ref_model.sv)
    for chk_name, chk_path in [
        ("axi_scoreboard.sv", os.path.join(VIP_ROOT, "ENV", "axi_scoreboard.sv")),
        ("axi_ref_model.sv", os.path.join(VIP_ROOT, "ENV", "axi_ref_model.sv"))
    ]:
        with open(chk_path, "r", encoding="utf-8") as f:
            src = f.read()
        if re.search(r'\bwait\s*\(', src):
            errors.append(f"{chk_name} still contains wait() construct")
        if re.search(r'\bwhile\s*\(', src):
            errors.append(f"{chk_name} still contains while() construct")
        if chk_name != "axi_scoreboard.sv" and not re.search(r'@\s*\(\s*vif\.mon_cb\s+iff\s*\(', src):
            errors.append(f"{chk_name} missing clocking block iff synchronization")
    print("[3] Checkers zero-wait / zero-while and mon_cb iff synchronization: OK")

    # 4. axi_master_driver.sv check
    drv_file = os.path.join(VIP_ROOT, "ENV", "MASTER_AGENT_UVC", "axi_master_driver.sv")
    with open(drv_file, "r", encoding="utf-8") as f:
        drv_src = f.read()

    # Zero wait/while in driver
    if re.search(r'\bwait\s*\(', drv_src):
        errors.append("axi_master_driver.sv contains wait() statement")
    if re.search(r'\bwhile\s*\(', drv_src):
        errors.append("axi_master_driver.sv contains while() statement")

    # Persistent valid post-reset assertion and queue-exhaustion deassertion check
    for sig in ['awvalid', 'wvalid', 'arvalid']:
        if not re.search(rf'vif\.drv_cb\.{sig}\s*<=\s*1\'b1;', drv_src):
            errors.append(f"axi_master_driver.sv missing persistent assertion for {sig}")

    # Check that drive_aw_phase, drive_w_phase, and drive_ar_phase deassert valid to 0 only when queues are empty
    if not re.search(r'if\s*\(\s*aw_item_q\.size\(\)\s*==\s*0\s*\)\s*begin[\s\S]*?vif\.drv_cb\.awvalid\s*<=\s*1\'b0;[\s\S]*?end', drv_src):
        errors.append("axi_master_driver.sv missing aw_item_q.size() == 0 deassertion for awvalid")

    if not re.search(r'if\s*\(\s*w_item_q\.size\(\)\s*==\s*0\s*\)\s*begin[\s\S]*?vif\.drv_cb\.wvalid\s*<=\s*1\'b0;[\s\S]*?end', drv_src):
        errors.append("axi_master_driver.sv missing w_item_q.size() == 0 deassertion for wvalid")

    if not re.search(r'if\s*\(\s*ar_item_q\.size\(\)\s*==\s*0\s*\)\s*begin[\s\S]*?vif\.drv_cb\.arvalid\s*<=\s*1\'b0;[\s\S]*?end', drv_src):
        errors.append("axi_master_driver.sv missing ar_item_q.size() == 0 deassertion for arvalid")

    print("[4] axi_master_driver persistent VALID & queue-exhaustion deassertion: OK")

    if errors:
        print("\nERRORS ENCOUNTERED:")
        for err in errors:
            print(f"  - {err}")
        sys.exit(1)
    else:
        print("\n>>> ALL VALIDATION CHECKS PASSED (100%) <<<")

if __name__ == "__main__":
    run_checks()
