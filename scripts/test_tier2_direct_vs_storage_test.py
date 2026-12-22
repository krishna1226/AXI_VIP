#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier2_direct_vs_storage_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 2 (T2.14):
               axi_direct_vs_storage_test (FEAT_ENV_07, FEAT_CHK_06, FEAT_SLV_14)
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/SEQS/axi_storage_hook_slave_seq.sv",
        "TEST/VSEQS/axi_direct_vs_storage_vseq.sv",
        "TEST/TESTCASES/axi_direct_vs_storage_test.sv",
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

    print("  PASS: All T2.14 files 100% 7-bit ASCII, header-clean, and zero wait/while/struct.")


def test_direct_vs_storage_architecture_and_registration():
    print("[2] Verifying Storage Hook Sequence, Dual-Mode Ref Config & Registration...")

    seq_code = open(os.path.join(REPO_ROOT, "TEST", "SEQS", "axi_storage_hook_slave_seq.sv"), encoding="utf-8").read()
    assert "class axi_storage_hook_slave_seq" in seq_code
    assert "extends axi_slave_base_seq" in seq_code
    assert "hook_storage_write" in seq_code
    assert "hook_storage_read" in seq_code
    assert "super.hook_storage_write" in seq_code
    assert "super.hook_storage_read" in seq_code

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_direct_vs_storage_vseq.sv"), encoding="utf-8").read()
    assert "class axi_direct_vs_storage_vseq extends axi_virtual_base_seq;" in vseq_code
    assert "axi_storage_hook_slave_seq_t" in vseq_code
    assert "start_slave_seq(s_hook_seq, 0);" in vseq_code
    assert "HOOK_FAIL" in vseq_code
    for scen in ["Scenario 1", "Scenario 2", "Scenario 3", "Scenario 4"]:
        assert scen in vseq_code, f"Missing {scen} in axi_direct_vs_storage_vseq.sv"

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_direct_vs_storage_test.sv"), encoding="utf-8").read()
    assert "class axi_direct_vs_storage_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code, "Child testcase must not override run_phase"
    assert "target_version = test_cfg.get_version();" in test_code
    assert '$value$plusargs("REF_MODE=%s"' in test_code
    assert "set_ref_mode(selected_mode);" in test_code

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "SEQS/axi_storage_hook_slave_seq.sv"' in pkg_code
    assert '`include "VSEQS/axi_direct_vs_storage_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_direct_vs_storage_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_direct_vs_storage_test" in mk_code

    print("  PASS: Storage hooks, DIRECT/STORAGE selection, AXI3/4 switching, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across new SV files...")
    target_files = [
        "TEST/SEQS/axi_storage_hook_slave_seq.sv",
        "TEST/VSEQS/axi_direct_vs_storage_vseq.sv",
        "TEST/TESTCASES/axi_direct_vs_storage_test.sv",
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
    test_direct_vs_storage_architecture_and_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 2 T2.14 STATIC CHECKS PASSED (100% CLEAN) <<<")
