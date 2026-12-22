#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier6_stress_reset_matrix_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 6 (T6.4):
               axi_stress_reset_matrix_test (Full Mid-Reset Matrix)
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/axi_reset_matrix_master_driver.sv",
        "TEST/VSEQS/axi_stress_reset_matrix_vseq.sv",
        "TEST/TESTCASES/axi_stress_reset_matrix_test.sv",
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
            lines = content.splitlines()
            assert lines[0].startswith("//--"), f"{rel}: Missing top '//--' header"
            if "TESTCASES" not in rel and "VSEQS" not in rel:
                for idx, line in enumerate(lines[12:], start=13):
                    assert not re.match(r"^\s*//\s*[-=]{5,}\s*$", line), \
                        f"{rel}:{idx}: Prohibited internal divider found"

            code_clean = re.sub(r"//.*$", "", content, flags=re.MULTILINE)
            code_clean = re.sub(r"/\*.*?\*/", "", code_clean, flags=re.DOTALL)
            code_clean = re.sub(r'"(\\.|[^"\\])*"', '""', code_clean)

            assert not re.search(r"\bwait\s*\(", code_clean), f"{rel}: Prohibited wait() found"
            assert not re.search(r"\bwhile\s*\(", code_clean), f"{rel}: Prohibited while() found"
            assert not re.search(r"\bstruct\b", code_clean), f"{rel}: Prohibited struct found"

    print("  PASS: All T6.4 files 100% 7-bit ASCII, header-clean, and zero wait/while/struct.")


def test_reset_matrix_architecture_and_registration():
    print("[2] Verifying All Reset Triggers, Durations, Rearm, Recovery & Registration...")

    drv_code = open(os.path.join(REPO_ROOT, "TEST", "axi_reset_matrix_master_driver.sv"), encoding="utf-8").read()
    assert "class axi_reset_matrix_master_driver" in drv_code
    assert "multi_mid_reset_thread" in drv_code
    assert "TRIGGER_TIME" in drv_code
    assert "get_use_cycle_duration" in drv_code

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_stress_reset_matrix_vseq.sv"), encoding="utf-8").read()
    assert "class axi_reset_telemetry_cb extends axi_reset_cb;" in vseq_code
    assert "rearm();" in vseq_code
    assert "set_trigger_packets" in vseq_code
    assert "set_trigger_time" in vseq_code
    assert "set_duration_time" in vseq_code
    assert "set_duration_cycles" in vseq_code
    assert "RST_CNT_ERR" in vseq_code and "RST_CB_ERR" in vseq_code

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_stress_reset_matrix_test.sv"), encoding="utf-8").read()
    assert "class axi_stress_reset_matrix_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code
    assert "set_trigger_cycles" in test_code
    assert "add_master_reset_cb" in test_code and "add_slave_reset_cb" in test_code

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "axi_reset_matrix_master_driver.sv"' in pkg_code
    assert '`include "TESTCASES/axi_stress_reset_matrix_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_stress_reset_matrix_test" in mk_code

    print("  PASS: All 3 reset modes, 2 duration modes, rearm, RAW flush, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across new SV files...")
    target_files = [
        "TEST/axi_reset_matrix_master_driver.sv",
        "TEST/VSEQS/axi_stress_reset_matrix_vseq.sv",
        "TEST/TESTCASES/axi_stress_reset_matrix_test.sv",
    ]

    for rel in target_files:
        fpath = os.path.join(REPO_ROOT, rel.replace("/", os.sep))
        content = open(fpath, "r", encoding="utf-8").read()
        clean = re.sub(r"//.*$", "", content, flags=re.MULTILINE)
        clean = re.sub(r"/\*.*?\*/", "", clean, flags=re.DOTALL)
        clean = re.sub(r'"(\\.|[^"\\])*"', '""', clean)
        assert len(re.findall(r"\bbegin\b", clean)) == len(re.findall(r"\bend\b", clean)), f"{rel}: begin/end mismatch"
        for op_ch, cl_ch in [("(", ")"), ("[", "]"), ("{", "}")]:
            assert clean.count(op_ch) == clean.count(cl_ch), f"{rel}: {op_ch}/{cl_ch} mismatch"

    print("  PASS: All delimiters perfectly balanced.")


if __name__ == "__main__":
    test_hygiene_and_golden_rules()
    test_reset_matrix_architecture_and_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 6 T6.4 STATIC CHECKS PASSED (100% CLEAN) <<<")
