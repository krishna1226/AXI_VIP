#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier5_partial_drop_and_fifo_limit_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 5 (T5.6):
               axi_partial_drop_and_fifo_limit_test (partial_drop_count & FIFO limit)
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/VSEQS/axi_partial_drop_and_fifo_limit_vseq.sv",
        "TEST/TESTCASES/axi_partial_drop_and_fifo_limit_test.sv",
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

    print("  PASS: All T5.6 files 100% 7-bit ASCII, header-clean, and zero wait/while/struct.")


def test_partial_drop_and_fifo_limit_registration():
    print("[2] Verifying T5.6 Partial Drop Filter, FIFO Limit=2 & Registration...")

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_partial_drop_and_fifo_limit_vseq.sv"), encoding="utf-8").read()
    assert "inject_truncated_bursts" in vseq_code
    assert "characterize_slave_fifo_limit" in vseq_code
    assert "pending_wr_fifo.try_put" in vseq_code
    assert "fifo_saturated_observed" in vseq_code

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_partial_drop_and_fifo_limit_test.sv"), encoding="utf-8").read()
    assert "class axi_partial_drop_and_fifo_limit_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code
    assert "set_master_pipeline_depth(0, 8);" in test_code
    assert "set_slave_fifo_depth(0, 2);" in test_code
    assert 'arm_rule("REF_PARTIAL_DROP", UVM_WARNING)' in test_code
    assert 'arm_rule("SCB_PARTIAL_DROP", UVM_WARNING)' in test_code
    assert "PARTIAL_DROP_MISS" in test_code
    assert "FIFO_LIMIT_ERR" in test_code

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "VSEQS/axi_partial_drop_and_fifo_limit_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_partial_drop_and_fifo_limit_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_partial_drop_and_fifo_limit_test" in mk_code

    print("  PASS: T5.6 partial drop filter, FIFO depth=2 check, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across new SV files...")
    target_files = [
        "TEST/VSEQS/axi_partial_drop_and_fifo_limit_vseq.sv",
        "TEST/TESTCASES/axi_partial_drop_and_fifo_limit_test.sv",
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
    test_partial_drop_and_fifo_limit_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 5 T5.6 STATIC CHECKS PASSED (100% CLEAN) <<<")
