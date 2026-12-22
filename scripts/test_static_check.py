#!/usr/bin/env python3
"""
Zero-Simulator Static Verification Suite for AXI VIP Multi-Agent Architecture
Verifies syntax balance, macro guards, direct TLM imp topology, virtual sequencing,
and multi-agent configuration and package integrity.
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def check_file_balance(path):
    with open(path, "r", encoding="utf-8") as f:
        content = f.read()

    # Strip single-line comments
    code_no_comments = re.sub(r'//.*$', '', content, flags=re.MULTILINE)
    # Strip block comments
    code_no_comments = re.sub(r'/\*.*?\*/', '', code_no_comments, flags=re.DOTALL)
    # Strip string literals so words inside strings aren't treated as SV keywords
    cleaned_code = re.sub(r'"(\\.|[^"\\])*"', '""', code_no_comments)

    # Check pair balances
    pairs = [
        (r'\bbegin\b', r'\bend\b', "begin/end"),
        (r'\bclass\b', r'\bendclass\b', "class/endclass"),
        (r'\bpackage\b', r'\bendpackage\b', "package/endpackage"),
        (r'(?<!virtual\s)\binterface\s+\w+', r'\bendinterface\b', "interface/endinterface"),
        (r'\bmodule\s+\w+', r'\bendmodule\b', "module/endmodule"),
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

    # Check parentheses and braces balance
    for open_ch, close_ch in [('{', '}'), ('(', ')')]:
        o = cleaned_code.count(open_ch)
        c = cleaned_code.count(close_ch)
        if o != c:
            errors.append(f"Brace/Parenthesis '{open_ch}{close_ch}' mismatch in {os.path.basename(path)}: {o} vs {c}")

    return errors

def run_checks():
    files_to_check = [
        "ENV/axi_defines.svh",
        "ENV/axi_defines.sv",
        "ENV/axi_env_config.sv",
        "ENV/axi_ref_model.sv",
        "ENV/axi_scoreboard.sv",
        "ENV/axi_lane_subscriber.sv",
        "ENV/axi_env_pkg.sv",
        "ENV/axi_env.sv",
        "ENV/MASTER_AGENT_UVC/axi_master_pkg.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_pkg.sv",
        "ENV/MASTER_AGENT_UVC/axi_master_agent_config.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_agent_config.sv",
        "ENV/MASTER_AGENT_UVC/axi_master_uvc.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_uvc.sv",
        "ENV/MASTER_AGENT_UVC/axi_master_item_base.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_item_base.sv",
        "ENV/MASTER_AGENT_UVC/axi_master_if.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_if.sv",
        "ENV/axi_virtual_sequencer.sv",
        "ENV/axi_virtual_base_seq.sv",
        "TOP/axi_tb_top.sv",
        "TEST/axi_test_pkg.sv",
        "TEST/axi_test_config.sv",
        "TEST/axi_base_test.sv",
        "TEST/SEQS/axi_base_master_seq.sv",
        "TEST/SEQS/axi_single_write_seq.sv",
        "TEST/SEQS/axi_single_read_seq.sv",
        "TEST/SEQS/axi_wr_rd_pair_seq.sv",
        "TEST/SEQS/axi_burst_write_seq.sv",
        "TEST/SEQS/axi_burst_read_seq.sv",
        "TEST/VSEQS/axi_sanity_vseq.sv",
        "TEST/TESTCASES/axi_sanity_test.sv"
    ]

    all_errors = []

    print("[1] Checking file existence and delimiter balance...")
    for rel_path in files_to_check:
        full_path = os.path.join(REPO_ROOT, rel_path.replace("/", os.sep))
        if not os.path.exists(full_path):
            all_errors.append(f"Missing file: {rel_path}")
            continue
        errs = check_file_balance(full_path)
        all_errors.extend(errs)

    # Semantic checks
    print("[2] Verifying Reference Model dynamic subscriber architecture...")
    ref_file = os.path.join(REPO_ROOT, "ENV", "axi_ref_model.sv")
    with open(ref_file, "r") as f:
        c = f.read()
        assert "class axi_ref_model extends uvm_component;" in c, "axi_ref_model must extend uvm_component"
        assert "slave_sub" in c, "missing slave_sub dynamic subscriber array"
        assert "exp_port" in c, "missing exp_port array"
        assert "handle_lane_trans" in c, "missing handle_lane_trans delegate"
        assert "`uvm_component_utils(axi_ref_model)" in c, "missing component_utils"

    print("[3] Verifying Scoreboard dynamic subscriber architecture...")
    scb_file = os.path.join(REPO_ROOT, "ENV", "axi_scoreboard.sv")
    with open(scb_file, "r") as f:
        c = f.read()
        assert "class axi_scoreboard extends uvm_scoreboard;" in c, "axi_scoreboard must extend uvm_scoreboard"
        assert "master_sub" in c, "missing master_sub dynamic subscriber array"
        assert "ref_sub" in c, "missing ref_sub dynamic subscriber array"
        assert "handle_lane_trans" in c, "missing handle_lane_trans delegate"
        assert "`uvm_component_utils(axi_scoreboard)" in c

    print("[4] Verifying Environment dynamic agent-to-subscriber wiring...")
    env_file = os.path.join(REPO_ROOT, "ENV", "axi_env.sv")
    with open(env_file, "r") as f:
        c = f.read()
        assert "axi_env_config cfg;" in c, "Missing axi_env_config handle in axi_env"
        assert "uvm_config_db#(axi_env_config)::get" in c, "Missing env_config get in axi_env"
        assert "ref_model.slave_sub[i].analysis_export" in c, "Missing dynamic slave_agent->ref_model connection"
        assert "scoreboard.ref_sub[i].analysis_export" in c, "Missing dynamic ref_model->scoreboard connection"
        assert "scoreboard.master_sub[i].analysis_export" in c, "Missing dynamic master_agent->scoreboard connection"

    print("[5] Verifying Centralized Defines Package & Macro Header...")
    defines_file = os.path.join(REPO_ROOT, "ENV", "axi_defines.sv")
    with open(defines_file, "r") as f:
        dc = f.read()
        assert "package axi_defines_pkg;" in dc, "Missing package axi_defines_pkg in axi_defines.sv"
        assert '`include "axi_defines.svh"' in dc, "Missing include axi_defines.svh in axi_defines.sv"
        assert "parameter int unsigned AXI_MAX_AGENTS = `AXI_MAX_AGENTS;" in dc

    header_file = os.path.join(REPO_ROOT, "ENV", "axi_defines.svh")
    with open(header_file, "r") as f:
        hc = f.read()
        assert "`define AXI_MAX_AGENTS" in hc

    print("[6] Verifying Consolidated Master & Slave Packages...")
    for pkg_rel in ["ENV/MASTER_AGENT_UVC/axi_master_pkg.sv", "ENV/SLAVE_AGENT_UVC/axi_slave_pkg.sv"]:
        pkg_file = os.path.join(REPO_ROOT, pkg_rel.replace("/", os.sep))
        with open(pkg_file, "r") as f:
            c = f.read()
            assert '`include "axi_defines.svh"' in c
            assert "import axi_defines_pkg::*;" in c

    print("[7] Verifying Base Test & Direct Single Master Sequencing...")
    test_file = os.path.join(REPO_ROOT, "TEST", "axi_base_test.sv")
    with open(test_file, "r") as f:
        c = f.read()
        assert "axi_test_config" in c
        assert "env_cfg = axi_env_config::type_id::create(\"env_cfg\");" in c

    sanity_file = os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_sanity_test.sv")
    with open(sanity_file, "r") as f:
        sc = f.read()
        assert "axi_sanity_vseq" in sc
        assert "create_vseq" in sc

    sanity_vseq_file = os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_sanity_vseq.sv")
    with open(sanity_vseq_file, "r") as f:
        vc = f.read()
        assert "axi_wr_rd_pair_seq" in vc
        assert "start_master_seq(pair_seq, 0);" in vc

    print("[8] Verifying Top Module generate loop interfaces...")
    top_file = os.path.join(REPO_ROOT, "TOP", "axi_tb_top.sv")
    with open(top_file, "r") as f:
        c = f.read()
        assert "parameter int unsigned NUM_AGENTS = axi_defines_pkg::AXI_MAX_AGENTS" in c
        assert "for (i = 0; i < NUM_AGENTS; i++) begin : gen_axi_lane" in c
        assert "master_if" in c and "slave_if" in c

    print("[9] Verifying UVM Printer API compliance (zero print_field_int)...")
    for root, dirs, files in os.walk(REPO_ROOT):
        for f in files:
            if f.endswith('.sv') or f.endswith('.svh'):
                fpath = os.path.join(root, f)
                with open(fpath, "r", encoding="utf-8") as fh:
                    txt = fh.read()
                    if "print_field_int" in txt:
                        all_errors.append(f"Invalid UVM printer call 'print_field_int' found in {os.path.relpath(fpath, REPO_ROOT)}")

    print("[10] Verifying Zero wait / Zero while rule across entire AXI_VIP codebase...")
    for root, dirs, files in os.walk(REPO_ROOT):
        for f in files:
            if f.endswith('.sv') or f.endswith('.svh'):
                fpath = os.path.join(root, f)
                with open(fpath, "r", encoding="utf-8") as fh:
                    content = fh.read()
                code_clean = re.sub(r'//.*$', '', content, flags=re.MULTILINE)
                code_clean = re.sub(r'/\*.*?\*/', '', code_clean, flags=re.DOTALL)
                code_clean = re.sub(r'"(\\.|[^"\\])*"', '""', code_clean)
                if re.search(r'\bwait\s*\(', code_clean):
                    all_errors.append(f"Prohibited wait() statement found in {os.path.relpath(fpath, REPO_ROOT)}")
                if re.search(r'\bwhile\s*\(', code_clean):
                    all_errors.append(f"Prohibited while() statement found in {os.path.relpath(fpath, REPO_ROOT)}")

    if all_errors:
        print("\nFAILURES DETECTED:")
        for e in all_errors:
            print(f"  - {e}")
        sys.exit(1)
    else:
        print(f"\nALL ZERO-SIMULATOR STATIC CHECKS PASSED SUCCESSFULLY ({len(files_to_check)} files validated)!")

if __name__ == "__main__":
    run_checks()
