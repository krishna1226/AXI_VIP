#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier2_ready_backpressure_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 2:
               axi_ready_backpressure_test (FEAT_SLV_17)
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/axi_backpressure_slave_driver.sv",
        "TEST/VSEQS/axi_ready_backpressure_vseq.sv",
        "TEST/TESTCASES/axi_ready_backpressure_test.sv",
        "TEST/axi_test_pkg.sv",
        "SIM/makefile",
    ]

    for rel in target_files:
        fpath = os.path.join(REPO_ROOT, rel.replace("/", os.sep))
        assert os.path.exists(fpath), f"File not found: {rel}"
        content = open(fpath, "r", encoding="utf-8").read()

        for i, line in enumerate(content.splitlines(), start=1):
            for ch in line:
                assert ord(ch) <= 127, f"{rel}:{i}: Non-ASCII character {ch!r} found"

        if rel.endswith(".sv"):
            code_clean = re.sub(r"//.*$", "", content, flags=re.MULTILINE)
            code_clean = re.sub(r"/\*.*?\*/", "", code_clean, flags=re.DOTALL)
            code_clean = re.sub(r'"(\\.|[^"\\])*"', '""', code_clean)

            assert not re.search(r"\bwait\s*\(", code_clean), f"{rel}: Prohibited wait() found"
            assert not re.search(r"\bwhile\s*\(", code_clean), f"{rel}: Prohibited while() found"
            assert not re.search(r"\bstruct\b", code_clean), f"{rel}: Prohibited struct found"

    print("  PASS: All Tier 2 ready backpressure files 100% 7-bit ASCII and zero wait/while/struct.")


def test_backpressure_architecture_and_registration():
    print("[2] Verifying Backpressure Factory Override, Stall Gate & Registration...")

    drv_code = open(os.path.join(REPO_ROOT, "TEST", "axi_backpressure_slave_driver.sv"), encoding="utf-8").read()
    assert "extends axi_slave_driver#" in drv_code
    assert "hook_awready_delay" in drv_code
    assert "hook_wready_delay" in drv_code
    assert "hook_arready_delay" in drv_code
    assert "aw_stall_cycles == 0 || w_stall_cycles == 0 || ar_stall_cycles == 0" in drv_code
    assert "BP_NO_STALL" in drv_code
    assert "BACKPRESSURE_REPORT" in drv_code

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_ready_backpressure_vseq.sv"), encoding="utf-8").read()
    assert "class axi_ready_backpressure_vseq extends axi_virtual_base_seq;" in vseq_code
    assert "start_all_slaves();" in vseq_code
    for scen in ["Scenario 1", "Scenario 2", "Scenario 3", "Scenario 4"]:
        assert scen in vseq_code, f"Missing {scen} in axi_ready_backpressure_vseq.sv"

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_ready_backpressure_test.sv"), encoding="utf-8").read()
    assert "class axi_ready_backpressure_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code, "Child testcase must not override run_phase"
    override_pos = test_code.find("set_type_override(axi_backpressure_slave_driver#()::get_type())")
    super_pos = test_code.find("super.build_phase(phase);")
    assert override_pos != -1 and super_pos != -1 and override_pos < super_pos, "Factory override must run before super.build_phase"

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "axi_backpressure_slave_driver.sv"' in pkg_code
    assert '`include "VSEQS/axi_ready_backpressure_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_ready_backpressure_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_ready_backpressure_test" in mk_code

    print("  PASS: Backpressure driver override, stall gate, 4 scenarios, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across all new SV files...")
    target_files = [
        "TEST/axi_backpressure_slave_driver.sv",
        "TEST/VSEQS/axi_ready_backpressure_vseq.sv",
        "TEST/TESTCASES/axi_ready_backpressure_test.sv",
    ]

    for rel in target_files:
        fpath = os.path.join(REPO_ROOT, rel.replace("/", os.sep))
        content = open(fpath, "r", encoding="utf-8").read()

        clean = re.sub(r"//.*$", "", content, flags=re.MULTILINE)
        clean = re.sub(r"/\*.*?\*/", "", clean, flags=re.DOTALL)
        clean = re.sub(r'"(\\.|[^"\\])*"', '""', clean)

        begins = len(re.findall(r"\bbegin\b", clean))
        ends = len(re.findall(r"\bend\b", clean))
        assert begins == ends, f"{rel}: Mismatched begin/end ({begins} vs {ends})"

        for op_ch, cl_ch in [("(", ")"), ("[", "]"), ("{", "}")]:
            assert clean.count(op_ch) == clean.count(cl_ch), f"{rel}: Mismatched {op_ch}/{cl_ch}"

    print("  PASS: All delimiters perfectly balanced.")


if __name__ == "__main__":
    test_hygiene_and_golden_rules()
    test_backpressure_architecture_and_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 2 READY BACKPRESSURE STATIC CHECKS PASSED (100% CLEAN) <<<")
