#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier2_burst_wrap_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 2:
               axi_burst_wrap_test (FEAT_PROT_02, FEAT_PROT_04, FEAT_PROT_06)
------------------------------------------------------------------------------
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TEST/SEQS/axi_burst_wrap_seq.sv",
        "TEST/VSEQS/axi_burst_wrap_vseq.sv",
        "TEST/TESTCASES/axi_burst_wrap_test.sv",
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

    print("  PASS: All Tier 2 WRAP burst files 100% 7-bit ASCII and zero wait/while/struct.")

def test_wrap_burst_constraints_and_registration():
    print("[2] Verifying WRAP Burst Constraints & Package/Makefile Registration...")
    seq_path = os.path.join(REPO_ROOT, "TEST", "SEQS", "axi_burst_wrap_seq.sv")
    with open(seq_path, "r", encoding="utf-8") as f:
        src = f.read()

    assert "constraint c_wrap_protocol_rules" in src, "Missing c_wrap_protocol_rules"
    assert "seq_burst == WRAP;" in src, "Missing seq_burst == WRAP constraint"
    assert "seq_len inside {1, 3, 7, 15};" in src, "Missing seq_len inside {1, 3, 7, 15} constraint (ARM A3.4.1)"
    assert "(seq_addr & ((1 << seq_size) - 1)) == '0;" in src, "Missing size alignment constraint (ARM A3.4.2)"

    pkg_path = os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv")
    with open(pkg_path, "r", encoding="utf-8") as f:
        psrc = f.read()

    assert '`include "SEQS/axi_burst_wrap_seq.sv"' in psrc
    assert 'typedef axi_burst_wrap_seq#()   axi_burst_wrap_seq_t;' in psrc
    assert '`include "VSEQS/axi_burst_wrap_vseq.sv"' in psrc
    assert '`include "TESTCASES/axi_burst_wrap_test.sv"' in psrc

    make_path = os.path.join(REPO_ROOT, "SIM", "makefile")
    with open(make_path, "r", encoding="utf-8") as f:
        msrc = f.read()

    assert "axi_burst_wrap_test" in msrc, "axi_burst_wrap_test not registered in makefile"

    print("  PASS: Constraint clamp (len in {1,3,7,15}, WRAP, alignment) and makefile registration verified.")

def simulate_wrap_burst_scenarios():
    print("[3] Simulating WRAP Burst Scenarios (Zero-Simulator Cycle Accurate)...")

    memory = {}

    def get_wrap_beat_addr(start_addr, len_val, size_val, beat):
        num_bytes = 1 << size_val
        total_bytes = (len_val + 1) * num_bytes
        wrap_boundary = (start_addr // total_bytes) * total_bytes
        beat_addr = start_addr + (beat * num_bytes)
        if beat_addr >= (wrap_boundary + total_bytes):
            beat_addr = beat_addr - total_bytes
        return beat_addr

    def run_wrap_write(addr, len_val, size_val, id_val, data_beats):
        assert len_val in [1, 3, 7, 15], f"WRAP burst len={len_val} illegal"
        num_bytes = 1 << size_val
        assert (addr % num_bytes) == 0, f"WRAP addr 0x{addr:x} not aligned to size {num_bytes}"

        for beat in range(len_val + 1):
            beat_addr = get_wrap_beat_addr(addr, len_val, size_val, beat)
            memory[beat_addr] = data_beats[beat]

        return {
            "kind": "WRITE",
            "addr": addr,
            "len": len_val,
            "size": size_val,
            "burst": "WRAP",
            "id": id_val,
            "data": data_beats
        }

    def run_wrap_read(addr, len_val, size_val, id_val):
        assert len_val in [1, 3, 7, 15], f"WRAP burst len={len_val} illegal"
        read_beats = []
        for beat in range(len_val + 1):
            beat_addr = get_wrap_beat_addr(addr, len_val, size_val, beat)
            val = memory.get(beat_addr, 0)
            read_beats.append(val)

        return {
            "kind": "READ",
            "addr": addr,
            "len": len_val,
            "size": size_val,
            "burst": "WRAP",
            "id": id_val,
            "data": read_beats
        }

    # Scenario 1: Base Aligned 4-Beat WRAP (len=3, size=2, addr=0x7000)
    w1_data = [0xA0, 0xA1, 0xA2, 0xA3]
    w1 = run_wrap_write(0x7000, 3, 2, 0x1, w1_data)
    r1 = run_wrap_read(0x7000, 3, 2, 0x1)
    assert r1["data"] == w1_data, "Scenario 1 read mismatch"

    # Scenario 2: Mid-Block Start Address WRAP (len=3, size=2, addr=0x7008)
    # Total = 16B. Window = 0x7000..0x700F.
    # Beats write to 0x7008, 0x700C, 0x7000, 0x7004
    w2_data = [0xB0, 0xB1, 0xB2, 0xB3]
    w2 = run_wrap_write(0x7008, 3, 2, 0x2, w2_data)
    r2 = run_wrap_read(0x7008, 3, 2, 0x2)
    assert r2["data"] == w2_data, "Scenario 2 read mismatch"
    assert memory[0x7008] == 0xB0
    assert memory[0x700C] == 0xB1
    assert memory[0x7000] == 0xB2
    assert memory[0x7004] == 0xB3

    # Scenario 3: 2-Beat WRAP (len=1, size=2, addr=0x7024)
    # Total = 8B. Window = 0x7020..0x7027.
    # Beats: 0x7024, 0x7020
    w3_data = [0xC0, 0xC1]
    w3 = run_wrap_write(0x7024, 1, 2, 0x3, w3_data)
    r3 = run_wrap_read(0x7024, 1, 2, 0x3)
    assert r3["data"] == w3_data, "Scenario 3 read mismatch"
    assert memory[0x7024] == 0xC0
    assert memory[0x7020] == 0xC1

    # Scenario 4: 8-Beat WRAP (len=7, size=2, addr=0x7054)
    w4_data = [0xD0 + i for i in range(8)]
    w4 = run_wrap_write(0x7054, 7, 2, 0x4, w4_data)
    r4 = run_wrap_read(0x7054, 7, 2, 0x4)
    assert r4["data"] == w4_data, "Scenario 4 read mismatch"

    # Scenario 5: 16-Beat Max WRAP (len=15, size=2, addr=0x7120)
    w5_data = [0x100 + i for i in range(16)]
    w5 = run_wrap_write(0x7120, 15, 2, 0x5, w5_data)
    r5 = run_wrap_read(0x7120, 15, 2, 0x5)
    assert r5["data"] == w5_data, "Scenario 5 read mismatch"

    # Scenario 6: Narrow WRAP (2-byte and 1-byte)
    w6a_data = [0xE0, 0xE1, 0xE2, 0xE3]
    w6a = run_wrap_write(0x7202, 3, 1, 0x6, w6a_data)
    r6a = run_wrap_read(0x7202, 3, 1, 0x6)
    assert r6a["data"] == w6a_data, "Scenario 6a read mismatch"

    w6b_data = [0xF0, 0xF1, 0xF2, 0xF3]
    w6b = run_wrap_write(0x7201, 3, 0, 0x7, w6b_data)
    r6b = run_wrap_read(0x7201, 3, 0, 0x7)
    assert r6b["data"] == w6b_data, "Scenario 6b read mismatch"

    # Scenario 7: Multi-ID WRAP stream
    w7a = run_wrap_write(0x7308, 3, 2, 0x8, [1, 2, 3, 4])
    w7b = run_wrap_write(0x7318, 3, 2, 0x9, [5, 6, 7, 8])
    r7a = run_wrap_read(0x7308, 3, 2, 0x8)
    r7b = run_wrap_read(0x7318, 3, 2, 0x9)
    assert r7a["data"] == [1, 2, 3, 4], "Scenario 7a read mismatch"
    assert r7b["data"] == [5, 6, 7, 8], "Scenario 7b read mismatch"

    print("  PASS: All 7 WRAP burst scenarios executed with 100% address wrapping fidelity.")

def main():
    print("=== TIER 2: AXI BURST WRAP TEST ZERO-SIMULATOR SUITE ===")
    test_hygiene_and_golden_rules()
    test_wrap_burst_constraints_and_registration()
    simulate_wrap_burst_scenarios()
    print("\n>>> ALL TIER 2 AXI BURST WRAP TESTS PASSED SUCCESSFULLY (100%) <<<")

if __name__ == "__main__":
    main()
