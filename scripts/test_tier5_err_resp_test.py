#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier5_err_resp_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 5 (T5.1):
               axi_err_resp_test (SLVERR/DECERR BRESP & Per-Beat RRESP)
               and shared axi_err_report_catcher.
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/axi_err_report_catcher.sv",
        "TEST/SEQS/axi_err_resp_slave_seq.sv",
        "TEST/SEQS/axi_err_resp_seq.sv",
        "TEST/VSEQS/axi_err_resp_vseq.sv",
        "TEST/TESTCASES/axi_err_resp_test.sv",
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

    print("  PASS: All T5.1 & report catcher files 100% 7-bit ASCII, header-clean, and zero wait/while/struct.")


def test_err_resp_and_catcher_registration():
    print("[2] Verifying T5.1 Error Injection Hooks, DIRECT Mode & Report Catcher...")

    catcher_code = open(os.path.join(REPO_ROOT, "TEST", "axi_err_report_catcher.sv"), encoding="utf-8").read()
    assert "class axi_err_report_catcher extends uvm_report_catcher;" in catcher_code
    assert "arm_rule" in catcher_code and "has_message_matching" in catcher_code
    assert "set_severity(UVM_INFO)" in catcher_code

    slv_code = open(os.path.join(REPO_ROOT, "TEST", "SEQS", "axi_err_resp_slave_seq.sv"), encoding="utf-8").read()
    assert "hook_get_bresp" in slv_code and "hook_get_rresp" in slv_code
    assert "SLVERR" in slv_code and "DECERR" in slv_code

    seq_code = open(os.path.join(REPO_ROOT, "TEST", "SEQS", "axi_err_resp_seq.sv"), encoding="utf-8").read()
    assert "set_response_queue_depth(-1);" in seq_code
    assert "ERR_BRESP_MISMATCH" in seq_code and "ERR_RRESP_MISMATCH" in seq_code
    assert "ERR_RESP_COV_FAIL" in seq_code

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_err_resp_vseq.sv"), encoding="utf-8").read()
    assert "axi_err_resp_slave_seq_t" in vseq_code and "axi_err_resp_seq_t" in vseq_code
    assert "ERR_SLV_CNT" in vseq_code

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_err_resp_test.sv"), encoding="utf-8").read()
    assert "class axi_err_resp_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code
    assert "set_ref_mode(DIRECT);" in test_code

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "axi_err_report_catcher.sv"' in pkg_code
    assert '`include "SEQS/axi_err_resp_slave_seq.sv"' in pkg_code
    assert '`include "SEQS/axi_err_resp_seq.sv"' in pkg_code
    assert '`include "VSEQS/axi_err_resp_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_err_resp_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_err_resp_test" in mk_code

    print("  PASS: T5.1 hooks, DIRECT mode, report catcher, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across new SV files...")
    target_files = [
        "TEST/axi_err_report_catcher.sv",
        "TEST/SEQS/axi_err_resp_slave_seq.sv",
        "TEST/SEQS/axi_err_resp_seq.sv",
        "TEST/VSEQS/axi_err_resp_vseq.sv",
        "TEST/TESTCASES/axi_err_resp_test.sv",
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
    test_err_resp_and_catcher_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 5 T5.1 STATIC CHECKS PASSED (100% CLEAN) <<<")
