#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier7_w_before_aw_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 7 (T7.1):
               axi_w_before_aw_test
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/axi_w_before_aw_slave_driver.sv",
        "TEST/VSEQS/axi_w_before_aw_vseq.sv",
        "TEST/TESTCASES/axi_w_before_aw_test.sv",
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

    print("  PASS: All T7.1 files 100% 7-bit ASCII, header-clean, and zero wait/while/struct.")


def test_w_before_aw_and_registration():
    print("[2] Verifying T7.1 Driver Override, Sequences & Registration...")

    drv_code = open(os.path.join(REPO_ROOT, "TEST", "axi_w_before_aw_slave_driver.sv"), encoding="utf-8").read()
    assert "class axi_w_before_aw_slave_driver" in drv_code
    assert "extends axi_slave_driver" in drv_code
    assert "W_BEFORE_AW_ERR" in drv_code
    assert "early_wlast_count" in drv_code
    assert "return 0;" in drv_code

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_w_before_aw_vseq.sv"), encoding="utf-8").read()
    assert "axi_w_first_master_seq" in vseq_code
    assert "w_first_phase1" in vseq_code
    assert "w_first_phase2_pipe" in vseq_code
    assert "w_first_rd1" in vseq_code

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_w_before_aw_test.sv"), encoding="utf-8").read()
    assert "class axi_w_before_aw_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code
    assert "axi_w_before_aw_slave_driver" in test_code
    assert "set_ref_mode(STORAGE);" in test_code
    assert "set_master_pipeline_depth(0, 8);" in test_code

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "axi_w_before_aw_slave_driver.sv"' in pkg_code
    assert '`include "VSEQS/axi_w_before_aw_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_w_before_aw_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_w_before_aw_test" in mk_code

    print("  PASS: T7.1 driver override, W-first sequences, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across new SV files...")
    target_files = [
        "TEST/axi_w_before_aw_slave_driver.sv",
        "TEST/VSEQS/axi_w_before_aw_vseq.sv",
        "TEST/TESTCASES/axi_w_before_aw_test.sv",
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
    test_w_before_aw_and_registration()
    test_delimiter_balance()
    print("\nALL TIER 7.1 W-BEFORE-AW STATIC CHECKS PASSED SUCCESSFULLY!")
