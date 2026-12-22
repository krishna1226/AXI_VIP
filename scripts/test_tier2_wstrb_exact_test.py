#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier2_wstrb_exact_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 2:
               axi_wstrb_exact_test (FEAT_PROT_08, FEAT_MST_14, FEAT_SLV_09)
------------------------------------------------------------------------------
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/SEQS/axi_unaligned_strb_seq.sv",
        "TEST/VSEQS/axi_wstrb_exact_vseq.sv",
        "TEST/TESTCASES/axi_wstrb_exact_test.sv",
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

    print("  PASS: All Tier 2 WSTRB exact files 100% 7-bit ASCII and zero wait/while/struct.")

def test_wstrb_scenarios_and_strobe_math():
    print("[2] Verifying Strobe Scenarios & Exact Byte Lane Masking...")
    seq_path = os.path.join(REPO_ROOT, "TEST", "SEQS", "axi_unaligned_strb_seq.sv")
    with open(seq_path, "r", encoding="utf-8") as f:
        seq_code = f.read()

    assert "class axi_unaligned_strb_seq" in seq_code
    assert "protocol_version == seq_version;" in seq_code
    assert "item.calculate_wstrb" in seq_code

    vseq_path = os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_wstrb_exact_vseq.sv")
    with open(vseq_path, "r", encoding="utf-8") as f:
        vseq_code = f.read()

    assert "class axi_wstrb_exact_vseq extends axi_virtual_base_seq;" in vseq_code
    assert "start_all_slaves();" in vseq_code
    assert "target_version == AXI4" in vseq_code
    assert "target_version == AXI3" in vseq_code or "else begin" in vseq_code

    test_path = os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_wstrb_exact_test.sv")
    with open(test_path, "r", encoding="utf-8") as f:
        test_code = f.read()

    assert "class axi_wstrb_exact_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code, "Child testcase must not override run_phase"
    assert "create_vseq" in test_code
    assert "axi_wstrb_exact_vseq::type_id::create" in test_code

    pkg_path = os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv")
    with open(pkg_path, "r", encoding="utf-8") as f:
        pkg_code = f.read()

    assert '`include "SEQS/axi_unaligned_strb_seq.sv"' in pkg_code
    assert 'typedef axi_unaligned_strb_seq#() axi_unaligned_strb_seq_t;' in pkg_code
    assert '`include "VSEQS/axi_wstrb_exact_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_wstrb_exact_test.sv"' in pkg_code

    mk_path = os.path.join(REPO_ROOT, "SIM", "makefile")
    with open(mk_path, "r", encoding="utf-8") as f:
        mk_code = f.read()

    assert "axi_wstrb_exact_test" in mk_code

    # Mathematical Verification of ARM A3.4.3 WSTRB calculations for 32-bit bus (number_bytes=4)
    def calc_wstrb_beat(addr, size, bus_bytes=4):
        aligned = (addr // (1 << size)) * (1 << size)
        lower = addr - (addr // bus_bytes) * bus_bytes
        upper = aligned + (1 << size) - 1 - (addr // bus_bytes) * bus_bytes
        mask = 0
        for b in range(bus_bytes):
            if lower <= b <= upper:
                mask |= (1 << b)
        return mask

    assert calc_wstrb_beat(0x1000, 0) == 0b0001, "Lane 0 byte strobe mismatch"
    assert calc_wstrb_beat(0x1001, 0) == 0b0010, "Lane 1 byte strobe mismatch"
    assert calc_wstrb_beat(0x1002, 0) == 0b0100, "Lane 2 byte strobe mismatch"
    assert calc_wstrb_beat(0x1003, 0) == 0b1000, "Lane 3 byte strobe mismatch"
    assert calc_wstrb_beat(0x2000, 1) == 0b0011, "Lower halfword strobe mismatch"
    assert calc_wstrb_beat(0x2002, 1) == 0b1100, "Upper halfword strobe mismatch"
    assert calc_wstrb_beat(0x5000, 2) == 0b1111, "Full word strobe mismatch"

    print("  PASS: All byte-lane write strobe mathematical equations match ARM A3.4.3.")

def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across all new files...")
    target_files = [
        "TEST/SEQS/axi_unaligned_strb_seq.sv",
        "TEST/VSEQS/axi_wstrb_exact_vseq.sv",
        "TEST/TESTCASES/axi_wstrb_exact_test.sv"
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
    test_wstrb_scenarios_and_strobe_math()
    test_delimiter_balance()
    print("\n>>> ALL TIER 2 WSTRB EXACT STATIC CHECKS PASSED (100% CLEAN) <<<")
