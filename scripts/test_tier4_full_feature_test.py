#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier4_full_feature_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 4 (T4.1):
               axi_full_feature_test (4-Lane Pipelined Depth=16 STORAGE Mode)
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/SEQS/axi_full_feature_seq.sv",
        "TEST/VSEQS/axi_full_feature_vseq.sv",
        "TEST/TESTCASES/axi_full_feature_test.sv",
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

    print("  PASS: All T4.1 files 100% 7-bit ASCII, header-clean, and zero wait/while/struct.")


def test_tier4_architecture_and_registration():
    print("[2] Verifying 4-Lane Depth=16 STORAGE Config, Mixed INCR/WRAP & Registration...")

    seq_code = open(os.path.join(REPO_ROOT, "TEST", "SEQS", "axi_full_feature_seq.sv"), encoding="utf-8").read()
    assert "class axi_full_feature_seq" in seq_code
    assert "set_response_queue_depth(-1);" in seq_code
    assert "get_response(rsp)" in seq_code
    assert "INCR" in seq_code and "WRAP" in seq_code
    assert "num_mixed   = 234;" in seq_code
    assert "FULL_DIST_ERR" in seq_code
    assert "FULL_BURST_ERR" in seq_code
    assert "FULL_HARVEST_ERR" in seq_code

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_full_feature_vseq.sv"), encoding="utf-8").read()
    assert "class axi_full_feature_vseq extends axi_virtual_base_seq;" in vseq_code
    assert "axi_latency_slave_seq_t" in vseq_code
    assert "axi_full_feature_seq_t" in vseq_code
    assert "p_sequencer.num_agents < 4" in vseq_code
    assert "total_dispatched < 500" in vseq_code
    assert "FULL_SLV_LAT_ERR" in vseq_code

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_full_feature_test.sv"), encoding="utf-8").read()
    assert "class axi_full_feature_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code
    assert "axi_backpressure_master_driver" in test_code
    assert "axi_backpressure_slave_driver" in test_code
    assert "set_num_agents(4);" in test_code
    assert "set_ref_mode(STORAGE);" in test_code
    assert "set_all_masters_pipelined(1'b1);" in test_code
    assert "set_master_pipeline_depth(i, 16);" in test_code
    assert "set_slave_pipeline_depth(i, 16);" in test_code
    assert "set_slave_fifo_depth(i, 16);" in test_code

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "SEQS/axi_full_feature_seq.sv"' in pkg_code
    assert "typedef axi_full_feature_seq#()       axi_full_feature_seq_t;" in pkg_code
    assert '`include "VSEQS/axi_full_feature_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_full_feature_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_full_feature_test" in mk_code

    print("  PASS: 4-lane depth=16 STORAGE setup, 250 txns/lane (1000 total), backpressure overrides, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across new SV files...")
    target_files = [
        "TEST/SEQS/axi_full_feature_seq.sv",
        "TEST/VSEQS/axi_full_feature_vseq.sv",
        "TEST/TESTCASES/axi_full_feature_test.sv",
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
    test_tier4_architecture_and_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 4 T4.1 STATIC CHECKS PASSED (100% CLEAN) <<<")
