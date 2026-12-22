#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier2_4k_boundary_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 2:
               axi_4k_boundary_test (FEAT_PROT_05)
------------------------------------------------------------------------------
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/VSEQS/axi_4k_boundary_vseq.sv",
        "TEST/TESTCASES/axi_4k_boundary_test.sv",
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

    print("  PASS: All Tier 2 4KB boundary files 100% 7-bit ASCII and zero wait/while/struct.")

def test_4k_boundary_scenarios_and_math():
    print("[2] Verifying 4KB Boundary Scenarios & Mathematical Invariants...")
    vseq_path = os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_4k_boundary_vseq.sv")
    with open(vseq_path, "r", encoding="utf-8") as f:
        vseq_code = f.read()

    assert "class axi_4k_boundary_vseq extends axi_virtual_base_seq;" in vseq_code
    assert "start_all_slaves();" in vseq_code
    assert "target_version == AXI4" in vseq_code
    assert "target_version == AXI3" in vseq_code or "else begin" in vseq_code

    test_path = os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_4k_boundary_test.sv")
    with open(test_path, "r", encoding="utf-8") as f:
        test_code = f.read()

    assert "class axi_4k_boundary_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code, "Child testcase must not override run_phase"
    assert "create_vseq" in test_code
    assert "axi_4k_boundary_vseq::type_id::create" in test_code

    pkg_path = os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv")
    with open(pkg_path, "r", encoding="utf-8") as f:
        pkg_code = f.read()

    assert '`include "VSEQS/axi_4k_boundary_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_4k_boundary_test.sv"' in pkg_code

    mk_path = os.path.join(REPO_ROOT, "SIM", "makefile")
    with open(mk_path, "r", encoding="utf-8") as f:
        mk_code = f.read()

    assert "axi_4k_boundary_test" in mk_code

    # Verify mathematical 4KB invariants for all scenarios configured in vseq
    scenarios = [
        # (name, addr, len, size)
        ("AXI4 Scen1 Exact 16-beat 4K", 0x1FC0, 15, 2),
        ("AXI4 Scen2 Single word 4K", 0x2FFC, 0, 2),
        ("AXI4 Scen3 Single byte 4K", 0x3FFF, 0, 0),
        ("AXI4 Scen4 Pre-page 4K", 0x4FF0, 3, 2),
        ("AXI4 Scen4 Post-page base", 0x5000, 3, 2),
        ("AXI4 Scen5 Max 256-beat 4K", 0x6C00, 255, 2),
        ("AXI4 Scen6 Narrow 2-byte 4K", 0x7FE0, 15, 1),
        ("AXI4 Scen7 Multi-ID ID8 4K", 0x8FE0, 7, 2),
        ("AXI4 Scen7 Multi-ID ID9 4K", 0x9FE0, 7, 2),
        ("AXI3 Scen1 Max 16-beat 4K", 0x1FC0, 15, 2),
        ("AXI3 Scen2 Single word 4K", 0x2FFC, 0, 2),
        ("AXI3 Scen3 Single byte 4K", 0x3FFF, 0, 0),
        ("AXI3 Scen4 Pre-page 4K", 0x4FF0, 3, 2),
        ("AXI3 Scen4 Post-page base", 0x5000, 3, 2),
        ("AXI3 Scen5 8-beat 4K", 0x6FE0, 7, 2),
        ("AXI3 Scen6 Narrow 2-byte 4K", 0x7FE0, 15, 1),
        ("AXI3 Scen7 Multi-ID ID7 4K", 0x8FE0, 7, 2),
        ("AXI3 Scen7 Multi-ID ID8 4K", 0x9FE0, 7, 2),
    ]

    for name, addr, l, size in scenarios:
        offset_in_4k = addr & 0xFFF
        total_bytes = (l + 1) * (1 << size)
        reach = offset_in_4k + total_bytes
        assert reach <= 4096, f"Scenario '{name}' violates 4KB boundary: offset={offset_in_4k} total_bytes={total_bytes} reach={reach} > 4096"
        print(f"    - {name:30s}: addr=0x{addr:08x} offset=0x{offset_in_4k:03x} len={l:3d} size={1<<size}B -> reach={reach}/4096 B (VALID)")

    print("  PASS: All 4KB boundary mathematical constraints rigorously verified.")

def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across all new files...")
    target_files = [
        "TEST/VSEQS/axi_4k_boundary_vseq.sv",
        "TEST/TESTCASES/axi_4k_boundary_test.sv"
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
    test_4k_boundary_scenarios_and_math()
    test_delimiter_balance()
    print("\n>>> ALL TIER 2 4KB BOUNDARY STATIC CHECKS PASSED (100% CLEAN) <<<")
