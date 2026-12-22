#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier2_burst_incr_long_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 2:
               axi_burst_incr_long_test (FEAT_PROT_02, FEAT_PROT_04)
------------------------------------------------------------------------------
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/SEQS/axi_burst_incr_seq.sv",
        "TEST/VSEQS/axi_burst_incr_long_vseq.sv",
        "TEST/TESTCASES/axi_burst_incr_long_test.sv",
        "TEST/axi_test_pkg.sv",
        "SIM/makefile"
    ]

    for rel in target_files:
        fpath = os.path.join(REPO_ROOT, rel.replace("/", os.sep))
        assert os.path.exists(fpath), f"File not found: {rel}"
        with open(fpath, "r", encoding="utf-8") as fh:
            content = fh.read()

        for i, line in enumerate(content.splitlines(), start=1):
            for ch in line:
                assert ord(ch) <= 127, f"{rel}:{i}: Non-ASCII character {ch!r} found"

        if rel.endswith('.sv'):
            code_clean = re.sub(r'//.*$', '', content, flags=re.MULTILINE)
            code_clean = re.sub(r'/\*.*?\*/', '', code_clean, flags=re.DOTALL)
            code_clean = re.sub(r'"(\\.|[^"\\])*"', '""', code_clean)

            assert not re.search(r'\bwait\s*\(', code_clean), f"{rel}: Prohibited wait() found"
            assert not re.search(r'\bwhile\s*\(', code_clean), f"{rel}: Prohibited while() found"
            assert not re.search(r'\bstruct\b', code_clean), f"{rel}: Prohibited struct found"

    print("  PASS: All Tier 2 INCR long burst files 100% 7-bit ASCII and zero wait/while/struct.")

def test_incr_burst_constraints_and_registration():
    print("[2] Verifying INCR Burst Constraints & Package/Makefile Registration...")
    seq_path = os.path.join(REPO_ROOT, "TEST", "SEQS", "axi_burst_incr_seq.sv")
    with open(seq_path, "r", encoding="utf-8") as f:
        seq_code = f.read()

    assert "seq_burst == INCR;" in seq_code, "seq_burst == INCR constraint missing"
    assert "seq_version == AXI3" in seq_code, "AXI3 version constraint missing"
    assert "seq_len <= 15;" in seq_code, "AXI3 max 16 beats constraint missing"
    assert "seq_len <= 255;" in seq_code, "AXI4 max 256 beats constraint missing"
    assert "((seq_addr & 12'hFFF) + ((seq_len + 1) << seq_size)) <= 4096;" in seq_code, "4KB boundary constraint missing"
    assert "protocol_version == seq_version;" in seq_code, "protocol_version binding in item randomization missing"

    vseq_path = os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_burst_incr_long_vseq.sv")
    with open(vseq_path, "r", encoding="utf-8") as f:
        vseq_code = f.read()

    assert "class axi_burst_incr_long_vseq extends axi_virtual_base_seq;" in vseq_code
    assert "start_all_slaves();" in vseq_code, "Autonomous background slave launch missing"
    assert "len = 255" in vseq_code or "seq_len       = 255;" in vseq_code or "8'd255" in vseq_code, "256-beat maximum AXI4 scenario missing"
    assert "len = 127" in vseq_code or "seq_len       = 127;" in vseq_code or "8'd127" in vseq_code, "128-beat scenario missing"
    assert "len = 63" in vseq_code or "seq_len       = 63;" in vseq_code or "8'd63" in vseq_code, "64-beat scenario missing"
    assert "len = 31" in vseq_code or "seq_len       = 31;" in vseq_code or "8'd31" in vseq_code, "32-beat scenario missing"
    assert "target_version == AXI4" in vseq_code, "AXI4 scenario branch missing"
    assert "target_version == AXI3" in vseq_code or "else begin" in vseq_code, "AXI3 scenario branch missing"
    assert "incr_seq.seq_version   = target_version;" in vseq_code, "Target protocol version forwarding missing"

    test_path = os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_burst_incr_long_test.sv")
    with open(test_path, "r", encoding="utf-8") as f:
        test_code = f.read()

    assert "class axi_burst_incr_long_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code, "Child testcase must not override run_phase (Template Method violation)"
    assert "create_vseq" in test_code, "create_vseq factory hook missing"
    assert "axi_burst_incr_long_vseq::type_id::create" in test_code
    assert "target_version = test_cfg.get_version();" in test_code, "test_cfg version propagation missing"

    pkg_path = os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv")
    with open(pkg_path, "r", encoding="utf-8") as f:
        pkg_code = f.read()

    assert '`include "SEQS/axi_burst_incr_seq.sv"' in pkg_code
    assert '`include "VSEQS/axi_burst_incr_long_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_burst_incr_long_test.sv"' in pkg_code
    assert 'typedef axi_burst_incr_seq#()   axi_burst_incr_seq_t;' in pkg_code

    mk_path = os.path.join(REPO_ROOT, "SIM", "makefile")
    with open(mk_path, "r", encoding="utf-8") as f:
        mk_code = f.read()

    assert "axi_burst_incr_long_test" in mk_code, "axi_burst_incr_long_test missing from SIM/makefile REGRESS_LIST"

    print("  PASS: Constraints, virtual sequence scenarios, testcase, and makefile verified.")

def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across all new files...")
    target_files = [
        "TEST/SEQS/axi_burst_incr_seq.sv",
        "TEST/VSEQS/axi_burst_incr_long_vseq.sv",
        "TEST/TESTCASES/axi_burst_incr_long_test.sv"
    ]

    for rel in target_files:
        fpath = os.path.join(REPO_ROOT, rel.replace("/", os.sep))
        with open(fpath, "r", encoding="utf-8") as fh:
            content = fh.read()

        clean = re.sub(r'//.*$', '', content, flags=re.MULTILINE)
        clean = re.sub(r'/\*.*?\*/', '', clean, flags=re.DOTALL)
        clean = re.sub(r'"(\\.|[^"\\])*"', '""', clean)

        begins = len(re.findall(r'\bbegin\b', clean))
        ends = len(re.findall(r'\bend\b', clean))
        assert begins == ends, f"{rel}: Mismatched begin/end ({begins} vs {ends})"

        lparen = clean.count('(')
        rparen = clean.count(')')
        assert lparen == rparen, f"{rel}: Mismatched parentheses ({lparen} vs {rparen})"

        lbracket = clean.count('[')
        rbracket = clean.count(']')
        assert lbracket == rbracket, f"{rel}: Mismatched brackets ({lbracket} vs {rbracket})"

        lbrace = clean.count('{')
        rbrace = clean.count('}')
        assert lbrace == rbrace, f"{rel}: Mismatched braces ({lbrace} vs {rbrace})"

    print("  PASS: All delimiters perfectly balanced.")

if __name__ == "__main__":
    test_hygiene_and_golden_rules()
    test_incr_burst_constraints_and_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 2 INCR LONG BURST STATIC CHECKS PASSED (100% CLEAN) <<<")
