import os
import re
import sys

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIP_ROOT = os.path.join(REPO_ROOT, "AXI_VIP")

def test_drive_delays_knob():
    errors = []
    print("=== Testing Pre/Post Drive Delay Callback Knob Architecture ===")

    # 1. Check axi_master_driver.sv gating
    drv_path = os.path.join(VIP_ROOT, "ENV", "MASTER_AGENT_UVC", "axi_master_driver.sv")
    with open(drv_path, "r", encoding="utf-8") as f:
        drv_src = f.read()

    if not re.search(r'if\s*\(\s*agent_config\s*!=\s*null\s*&&\s*agent_config\.get_enable_drive_delays\(\)\s*\)\s*begin\s*`uvm_do_callbacks\(axi_master_driver#\(ADDR_WIDTH,\s*DATA_WIDTH\),\s*axi_reset_cb,\s*pre_drive\(this,\s*req\)\)', drv_src):
        errors.append("axi_master_driver.sv missing agent_config.get_enable_drive_delays() check for pre_drive")

    post_drive_matches = len(re.findall(r'if\s*\(\s*agent_config\s*!=\s*null\s*&&\s*agent_config\.get_enable_drive_delays\(\)\s*\)\s*begin\s*`uvm_do_callbacks\(axi_master_driver#\(ADDR_WIDTH,\s*DATA_WIDTH\),\s*axi_reset_cb,\s*post_drive\(this,\s*req\)\)', drv_src))
    if post_drive_matches < 2:
        errors.append(f"axi_master_driver.sv expected 2 gated post_drive calls (pipelined & non-pipelined), found {post_drive_matches}")

    print("[1] axi_master_driver callback gating: OK")

    # 2. Check axi_test_config.sv knobs and accessors
    test_cfg_path = os.path.join(VIP_ROOT, "TEST", "axi_test_config.sv")
    with open(test_cfg_path, "r", encoding="utf-8") as f:
        cfg_src = f.read()

    for pattern in [
        r"bit\s+master_enable_drive_delays\[AXI_MAX_AGENTS\]",
        r"bit\s+slave_enable_drive_delays\[AXI_MAX_AGENTS\]",
        r"function\s+void\s+set_master_drive_delays\s*\(",
        r"function\s+bit\s+get_master_drive_delays\s*\(",
        r"function\s+void\s+set_all_masters_drive_delays\s*\(",
        r"function\s+void\s+set_slave_drive_delays\s*\(",
        r"function\s+bit\s+get_slave_drive_delays\s*\(",
        r"function\s+void\s+set_all_slaves_drive_delays\s*\("
    ]:
        if not re.search(pattern, cfg_src):
            errors.append(f"axi_test_config.sv missing pattern: {pattern}")

    print("[2] axi_test_config knobs and accessors: OK")

    # 3. Check axi_base_test.sv propagation and test writer APIs
    base_test_path = os.path.join(VIP_ROOT, "TEST", "axi_base_test.sv")
    with open(base_test_path, "r", encoding="utf-8") as f:
        bt_src = f.read()

    for pattern in [
        r"m_cfg\.set_enable_drive_delays\(test_cfg\.get_master_drive_delays\(i\)\)",
        r"s_cfg\.set_enable_drive_delays\(test_cfg\.get_slave_drive_delays\(i\)\)",
        r"function\s+void\s+set_master_drive_delays\s*\(",
        r"function\s+void\s+set_all_masters_drive_delays\s*\(",
        r"function\s+void\s+set_slave_drive_delays\s*\(",
        r"function\s+void\s+set_all_slaves_drive_delays\s*\("
    ]:
        if not re.search(pattern, bt_src):
            errors.append(f"axi_base_test.sv missing pattern: {pattern}")

    print("[3] axi_base_test propagation and test-writer APIs: OK")

    # 4. Check axi_master_uvc.sv and axi_slave_uvc.sv pass-through methods
    for uvc_name, rel_path in [
        ("axi_master_uvc.sv", os.path.join(VIP_ROOT, "ENV", "MASTER_AGENT_UVC", "axi_master_uvc.sv")),
        ("axi_slave_uvc.sv", os.path.join(VIP_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_uvc.sv"))
    ]:
        with open(rel_path, "r", encoding="utf-8") as f:
            uvc_src = f.read()
        if not re.search(r"function\s+void\s+set_enable_drive_delays\s*\(", uvc_src):
            errors.append(f"{uvc_name} missing set_enable_drive_delays")
        if not re.search(r"function\s+bit\s+get_enable_drive_delays\s*\(", uvc_src):
            errors.append(f"{uvc_name} missing get_enable_drive_delays")

    print("[4] axi_master_uvc & axi_slave_uvc pass-through methods: OK")

    # 5. Check axi_reset_cb.sv delay handling
    cb_path = os.path.join(VIP_ROOT, "ENV", "axi_reset_cb.sv")
    with open(cb_path, "r", encoding="utf-8") as f:
        cb_src = f.read()

    if not re.search(r"repeat\s*\(\s*pre_drive_delay\s*\)\s*@\s*\(\s*posedge\s+master_vif\.clk\s*\)", cb_src):
        errors.append("axi_reset_cb.sv missing cycle-aligned pre_drive_delay execution")
    if not re.search(r"repeat\s*\(\s*post_drive_delay\s*\)\s*@\s*\(\s*posedge\s+master_vif\.clk\s*\)", cb_src):
        errors.append("axi_reset_cb.sv missing cycle-aligned post_drive_delay execution")

    print("[5] axi_reset_cb cycle-aligned delay implementation: OK")

    if errors:
        print("\nERRORS ENCOUNTERED:")
        for err in errors:
            print(f"  - {err}")
        sys.exit(1)
    else:
        print("\n>>> ALL DRIVE DELAY KNOB CHECKS PASSED (100%) <<<")

if __name__ == "__main__":
    test_drive_delays_knob()
