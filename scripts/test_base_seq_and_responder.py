#!/usr/bin/env python3
"""
Static Verification Suite for AXI Master Base Sequence & Slave Autonomous Responder
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def check_file_balance(path):
    with open(path, "r", encoding="utf-8") as f:
        content = f.read()

    # Verify 7-bit ASCII
    for i, line in enumerate(content.splitlines()):
        for ch in line:
            if ord(ch) > 127:
                return [f"Non-ASCII character {ch!r} found at {os.path.basename(path)} line {i+1}"]

    code_no_comments = re.sub(r'//.*$', '', content, flags=re.MULTILINE)
    code_no_comments = re.sub(r'/\*.*?\*/', '', code_no_comments, flags=re.DOTALL)
    cleaned_code = re.sub(r'"(\\.|[^"\\])*"', '""', code_no_comments)

    pairs = [
        (r'\bbegin\b', r'\bend\b', "begin/end"),
        (r'\bclass\b', r'\bendclass\b', "class/endclass"),
        (r'(?<!end)\bfunction\b', r'\bendfunction\b', "function/endfunction"),
        (r'(?<!end)\btask\b', r'\bendtask\b', "task/endtask"),
        (r'`ifndef\b', r'`endif\b', "`ifndef/`endif"),
    ]

    errors = []
    for open_pat, close_pat, name in pairs:
        opens = len(re.findall(open_pat, cleaned_code))
        closes = len(re.findall(close_pat, cleaned_code))
        if opens != closes:
            errors.append(f"{name} mismatch in {os.path.basename(path)}: {opens} opens vs {closes} closes")

    for open_ch, close_ch in [('{', '}'), ('(', ')')]:
        o = cleaned_code.count(open_ch)
        c = cleaned_code.count(close_ch)
        if o != c:
            errors.append(f"Brace/Parenthesis '{open_ch}{close_ch}' mismatch in {os.path.basename(path)}: {o} vs {c}")

    return errors

def verify_all():
    errors = []

    # 0. AXI Defines Verification (axi_strb_mode_e)
    defines_file = os.path.join(REPO_ROOT, "ENV", "axi_defines.sv")
    print("[0] Verifying axi_defines.sv for axi_strb_mode_e...")
    errs = check_file_balance(defines_file)
    errors.extend(errs)
    with open(defines_file, "r", encoding="utf-8") as f:
        d_code = f.read()
    if "axi_strb_mode_e" not in d_code:
        errors.append("Missing axi_strb_mode_e enum in axi_defines.sv")
    for mode in ["STRB_EXACT", "STRB_SPARSE", "STRB_FULL"]:
        if mode not in d_code:
            errors.append(f"Missing mode {mode} in axi_defines.sv")

    # 1. Master Base Sequence Verification
    m_seq_file = os.path.join(REPO_ROOT, "ENV", "MASTER_AGENT_UVC", "axi_master_base_seq.sv")
    print("[1] Verifying axi_master_base_seq.sv...")
    errs = check_file_balance(m_seq_file)
    errors.extend(errs)

    with open(m_seq_file, "r", encoding="utf-8") as f:
        m_code = f.read()

    required_m_seq_patterns = [
        r'\brand\s+int\s+unsigned\s+num_trans\b',
        r'\brand\s+bit\s*\[ADDR_WIDTH-1:0\]\s+base_addr\b',
        r'\brand\s+bit\s*\[7:0\]\s+burst_len\b',
        r'\brand\s+bit\s*\[2:0\]\s+burst_size\b',
        r'\brand\s+bit\s*\[`AXI_DEFAULT_ID_WIDTH-1:0\]\s+trans_id\b',
        r'\brand\s+axi_strb_mode_e\s+strb_mode\b',
        r'soft\s+strb_mode\s*==\s*STRB_FULL;',
        r'\bconstraint\s+c_default_knobs\b',
        r'\btask\s+write_trans\s*\(',
        r't_wstrb',
        r"item\.axi_wstrb\[beat\]\s*=\s*'1;",
        r'\btask\s+read_trans\s*\(',
        r'\btask\s+body\s*\(\)',
        r'write_trans\s*\(cur_addr',
        r'read_trans\s*\(cur_addr'
    ]
    for pat in required_m_seq_patterns:
        if not re.search(pat, m_code):
            errors.append(f"Missing required pattern in axi_master_base_seq.sv: {pat}")

    # 2. Slave Driver Auto-Accept Responder Verification
    s_drv_file = os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_driver.sv")
    print("[2] Verifying axi_slave_driver.sv...")
    errs = check_file_balance(s_drv_file)
    errors.extend(errs)

    with open(s_drv_file, "r", encoding="utf-8") as f:
        s_code = f.read()

    required_s_drv_items = [
        "pending_b_items_by_id",
        "pending_r_items_by_id",
        "vif.drv_cb.awready <= 1'b1",
        "vif.drv_cb.wready <= 1'b1",
        "vif.drv_cb.bvalid <= 1'b1",
        "vif.drv_cb.arready <= 1'b1",
        "vif.drv_cb.rvalid <= 1'b1",
        "drive_reset_values()",
    ]
    for item in required_s_drv_items:
        if item not in s_code:
            errors.append(f"Missing required construct in axi_slave_driver.sv: {item}")

    # 3. Sanity Test Single Master Sequencer Verification
    test_file = os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_sanity_test.sv")
    vseq_file = os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_sanity_vseq.sv")
    print("[3] Verifying axi_sanity_test.sv and axi_sanity_vseq.sv...")
    errs = check_file_balance(test_file)
    errors.extend(errs)
    errs = check_file_balance(vseq_file)
    errors.extend(errs)

    with open(test_file, "r", encoding="utf-8") as f:
        t_code = f.read()
    with open(vseq_file, "r", encoding="utf-8") as f:
        v_code = f.read()

    if "class axi_sanity_test extends axi_base_test" not in t_code:
        errors.append("axi_sanity_test.sv missing inheritance from axi_base_test")
    if "axi_sanity_vseq" not in t_code:
        errors.append("axi_sanity_test.sv missing axi_sanity_vseq binding")
    if ("pair_seq" not in v_code and "m_seq" not in v_code) or "start_master_seq" not in v_code:
        errors.append("axi_sanity_vseq.sv missing master sequence execution")

    if errors:
        print(f"\nFAILED with {len(errors)} errors:")
        for e in errors:
            print(f"  ERROR: {e}")
        sys.exit(1)
    else:
        print("\nALL MASTER BASE SEQUENCE & SLAVE RESPONDER CHECKS PASSED (100%)!")

if __name__ == "__main__":
    verify_all()
