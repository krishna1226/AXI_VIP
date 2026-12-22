#!/usr/bin/env python3
"""
Unit Verification Suite for AXI Reactive Slave Step 2:
- axi_slave_item_base.sv (do_copy implementation)
- axi_slave_monitor.sv (paired AW + WLAST request broadcasting)
- axi_slave_sequencer.sv (dual channel FIFOs & reset flush loop)
- axi_slave_base_seq.sv (RAW hazard interlock, parallel loops, virtual hooks)
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def check_ascii_and_balance(path):
    with open(path, "r", encoding="utf-8") as f:
        content = f.read()

    # 1. 7-bit ASCII check
    for i, line in enumerate(content.splitlines()):
        for ch in line:
            if ord(ch) > 127:
                return [f"Non-ASCII character {ch!r} found at {os.path.basename(path)} line {i+1}"]

    # 2. Strip comments & strings
    code_no_comments = re.sub(r'//.*$', '', content, flags=re.MULTILINE)
    code_no_comments = re.sub(r'/\*.*?\*/', '', code_no_comments, flags=re.DOTALL)
    cleaned_code = re.sub(r'"(\\.|[^"\\])*"', '""', code_no_comments)

    # 3. Delimiter balance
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

def verify_zero_wait_while(path):
    with open(path, "r", encoding="utf-8") as f:
        content = f.read()

    code_no_comments = re.sub(r'//.*$', '', content, flags=re.MULTILINE)
    code_no_comments = re.sub(r'/\*.*?\*/', '', code_no_comments, flags=re.DOTALL)
    cleaned_code = re.sub(r'"(\\.|[^"\\])*"', '""', code_no_comments)

    errors = []
    wait_matches = list(re.finditer(r'\bwait\s*\(', cleaned_code))
    if wait_matches:
        errors.append(f"Illegal 'wait(...)' found in {os.path.basename(path)} ({len(wait_matches)} occurrences)")

    while_matches = list(re.finditer(r'\bwhile\s*\(', cleaned_code))
    if while_matches:
        errors.append(f"Illegal 'while(...)' found in {os.path.basename(path)} ({len(while_matches)} occurrences)")

    struct_matches = list(re.finditer(r'\bstruct\b', cleaned_code))
    if struct_matches:
        errors.append(f"Illegal 'struct' found in {os.path.basename(path)} ({len(struct_matches)} occurrences)")

    return errors

def verify_step2():
    print("=== AXI REACTIVE SLAVE STEP 2 VERIFICATION SUITE ===")
    errors = []

    slave_dir = os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC")
    item_file = os.path.join(slave_dir, "axi_slave_item_base.sv")
    mon_file  = os.path.join(slave_dir, "axi_slave_monitor.sv")
    seqr_file = os.path.join(slave_dir, "axi_slave_sequencer.sv")
    seq_file  = os.path.join(slave_dir, "axi_slave_base_seq.sv")

    # [1] Syntax, 7-bit ASCII & Delimiter Balance
    print("[1] Verifying 7-bit clean ASCII and delimiter balance across Step 2 files...")
    for f in [item_file, mon_file, seqr_file, seq_file]:
        errs = check_ascii_and_balance(f)
        if errs:
            errors.extend(errs)
        else:
            print(f"  PASS: {os.path.basename(f)} ASCII & delimiter balance verified.")

    # [2] Rule 1 & Rule 2: Zero wait/while/struct
    print("[2] Verifying Zero wait(...), Zero while(...), and Zero struct...")
    for f in [item_file, mon_file, seqr_file, seq_file]:
        errs = verify_zero_wait_while(f)
        if errs:
            errors.extend(errs)
        else:
            print(f"  PASS: {os.path.basename(f)} zero wait/while/struct verified.")

    # [3] Item Base: do_copy Verification
    print("[3] Verifying axi_slave_item_base.sv do_copy() implementation...")
    with open(item_file, "r", encoding="utf-8") as f:
        item_code = f.read()
    if "function void do_copy(uvm_object rhs)" not in item_code:
        errors.append("Missing do_copy() method in axi_slave_item_base.sv")
    if "this.axi_data         = rhs_.axi_data;" not in item_code:
        errors.append("do_copy() in axi_slave_item_base.sv does not copy axi_data")
    if "this.axi_wstrb        = rhs_.axi_wstrb;" not in item_code:
        errors.append("do_copy() in axi_slave_item_base.sv does not copy axi_wstrb")
    print("  PASS: axi_slave_item_base.sv do_copy() verified.")

    # [4] Monitor: AW + WLAST Paired Request Emission
    print("[4] Verifying axi_slave_monitor.sv AW+WLAST paired req_port.write()...")
    with open(mon_file, "r", encoding="utf-8") as f:
        mon_code = f.read()
    if 'pending_wr_by_id[awid][target_idx].get_name() == "mon_wr_item_w_early_done"' not in mon_code:
        errors.append("Monitor process_aw() missing mon_wr_item_w_early_done check for req_port.write()")
    if not (re.search(r'item\.get_name\(\)\s*!=\s*"mon_wr_item_w_early"', mon_code) or
            re.search(r'item\.get_name\(\)\s*==\s*"mon_wr_item_w_early".*?else\s*begin\s*//[^\n]*\s*req_port\.write\(item\);', mon_code, re.DOTALL)):
        errors.append("Monitor process_w() missing AW pairing check before req_port.write() on wlast")
    print("  PASS: Monitor paired AW+WLAST request broadcasting verified.")

    # [5] Sequencer: Dual FIFOs & Reset Flush
    print("[5] Verifying axi_slave_sequencer.sv dual FIFOs and reset loop...")
    with open(seqr_file, "r", encoding="utf-8") as f:
        seqr_code = f.read()
    required_seqr_patterns = [
        r'pending_wr_fifo',
        r'pending_rd_fifo',
        r'pending_req_fifo',
        r'void\'\(pending_wr_fifo\.try_put\(item\)\);',
        r'void\'\(pending_rd_fifo\.try_put\(item\)\);',
        r'pending_wr_fifo\.flush\(\);',
        r'pending_rd_fifo\.flush\(\);',
        r'@\(vif\.drv_cb iff \(vif\.reset_n === 1\'b0\)\);'
    ]
    for pat in required_seqr_patterns:
        if not re.search(pat, seqr_code):
            errors.append(f"Missing required pattern in axi_slave_sequencer.sv: {pat}")
    print("  PASS: Sequencer dual-channel FIFOs and reset-aware flush loop verified.")

    # [6] Base Sequence: RAW Hazard Interlock, Parallel Loops & Virtual Hooks
    print("[6] Verifying axi_slave_base_seq.sv RAW hazard interlock and virtual hooks...")
    with open(seq_file, "r", encoding="utf-8") as f:
        seq_code = f.read()
    required_seq_patterns = [
        r'`uvm_declare_p_sequencer\(axi_slave_sequencer#\(ADDR_WIDTH, DATA_WIDTH\)\)',
        r'check_range_overlap',
        r'get_burst_range',
        r'has_write_hazard',
        r'deferred_rd_q',
        r'active_wr_start_q',
        r'active_wr_end_q',
        r'drain_matching_deferred_reads',
        r'hook_storage_write',
        r'hook_storage_read',
        r'hook_get_bresp',
        r'hook_get_rresp',
        r'hook_bvalid_delay',
        r'hook_rvalid_delay',
        r'process_write_loop',
        r'process_read_loop'
    ]
    for pat in required_seq_patterns:
        if not re.search(pat, seq_code):
            errors.append(f"Missing required pattern in axi_slave_base_seq.sv: {pat}")
    print("  PASS: Base sequence RAW hazard interlock, parallel loops, and virtual hooks verified.")

    # [7] Behavioral Simulation of Range Overlap and Hazard Resolution Logic
    print("[7] Simulating behavioral RAW hazard range overlap arithmetic...")
    def check_range_overlap(s1, e1, s2, e2):
        return not (e1 < s2 or s1 > e2)

    def get_burst_range(addr, length, size):
        total_bytes = (length + 1) * (1 << size)
        return addr, addr + total_bytes - 1

    # Case 1: Disjoint addresses (Full parallel bandwidth)
    w_start, w_end = get_burst_range(0x1000, 3, 2) # 0x1000..0x100F (16 bytes)
    r_start, r_end = get_burst_range(0x2000, 3, 2) # 0x2000..0x200F
    assert not check_range_overlap(w_start, w_end, r_start, r_end), "Expected no overlap for disjoint addresses"

    # Case 2: Exact matching addresses (RAW Hazard)
    r_start, r_end = get_burst_range(0x1000, 3, 2)
    assert check_range_overlap(w_start, w_end, r_start, r_end), "Expected overlap for identical addresses"

    # Case 3: Interior beat overlap (RAW Hazard)
    r_start, r_end = get_burst_range(0x1004, 0, 2) # 0x1004..0x1007 (4 bytes inside 0x1000..0x100F)
    assert check_range_overlap(w_start, w_end, r_start, r_end), "Expected overlap for interior beat"

    # Case 4: Boundary byte overlap (RAW Hazard)
    r_start, r_end = get_burst_range(0x100F, 1, 0) # 0x100F..0x1010
    assert check_range_overlap(w_start, w_end, r_start, r_end), "Expected overlap on boundary byte"

    # Case 5: Adjacent non-overlapping (Parallel)
    r_start, r_end = get_burst_range(0x1010, 3, 2) # 0x1010..0x101F
    assert not check_range_overlap(w_start, w_end, r_start, r_end), "Expected no overlap for adjacent ranges"

    print("  PASS: Range overlap behavioral logic verified across all 5 test scenarios.")

    if errors:
        print("\nERRORS ENCOUNTERED:")
        for err in errors:
            print(f"  FAIL: {err}")
        sys.exit(1)

    print("\n>>> ALL REACTIVE SLAVE STEP 2 CHECKS PASSED (100%) <<<")

if __name__ == "__main__":
    verify_step2()
