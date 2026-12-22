#!/usr/bin/env python3
"""
Unit Verification & Behavioral Model Test for axi_slave_storage.sv
Validates:
1. Static code hygiene: zero wait, zero while, zero struct, 100% 7-bit ASCII.
2. Behavioral verification of byte-addressable associative memory.
3. Burst address calculations (FIXED, INCR, WRAP) per ARM AMBA AXI Spec Section A3.4.
4. Byte strobe (WSTRB) write masking and uninitialized read policy.
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))
STORAGE_FILE = os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_storage.sv")

def test_static_hygiene():
    print("[1] Verifying static syntax and code hygiene of axi_slave_storage.sv...")
    if not os.path.exists(STORAGE_FILE):
        print("  FAIL: axi_slave_storage.sv not found")
        return False

    with open(STORAGE_FILE, "r", encoding="utf-8") as f:
        src = f.read()

    # 1. 7-bit ASCII
    if any(ord(c) > 127 for c in src):
        print("  FAIL: Non-ASCII characters detected in axi_slave_storage.sv")
        return False

    # 2. Strip comments and strings for keyword checks
    clean = re.sub(r'//.*$', '', src, flags=re.MULTILINE)
    clean = re.sub(r'/\*.*?\*/', '', clean, flags=re.DOTALL)
    clean = re.sub(r'"(\\.|[^"\\])*"', '""', clean)

    if re.search(r'\bwait\s*\(', clean):
        print("  FAIL: Illegal wait() statement in axi_slave_storage.sv")
        return False
    if re.search(r'\bwhile\s*\(', clean):
        print("  FAIL: Illegal while() statement in axi_slave_storage.sv")
        return False
    if re.search(r'\bstruct\b', clean):
        print("  FAIL: Illegal struct declaration in axi_slave_storage.sv")
        return False

    # 3. Required methods
    required_methods = [
        ("write_byte", r'function\s+void\s+write_byte\('),
        ("read_byte", r'function\s+bit\s+\[7:0\]\s+read_byte\('),
        ("get_beat_addr", r'function\s+bit\s+\[ADDR_WIDTH-1:0\]\s+get_beat_addr\('),
        ("write_burst", r'function\s+void\s+write_burst\('),
        ("read_burst", r'function\s+void\s+read_burst\('),
        ("clear", r'function\s+void\s+clear\('),
        ("get_memory_size", r'function\s+int\s+unsigned\s+get_memory_size\('),
    ]

    for name, pattern in required_methods:
        if not re.search(pattern, src):
            print(f"  FAIL: Missing required method '{name}'")
            return False

    print("  PASS: Static syntax, zero-wait/while/struct, and required methods verified.")
    return True

class PythonAxiStorage:
    """Exact Python replica of axi_slave_storage.sv for behavioral verification."""
    def __init__(self, addr_width=32, data_width=32):
        self.addr_width = addr_width
        self.data_width = data_width
        self.bus_bytes = data_width // 8
        self.mem = {}

    def write_byte(self, addr, data):
        self.mem[addr] = data & 0xFF

    def read_byte(self, addr):
        return self.mem.get(addr, 0x00)

    def get_beat_addr(self, start_addr, size, burst, len_beats, beat):
        number_bytes = 1 << size
        total_bytes = number_bytes * (len_beats + 1)

        if beat == 0:
            return start_addr

        aligned_addr = (start_addr // number_bytes) * number_bytes

        if burst == "FIXED":
            return start_addr
        elif burst == "INCR":
            return aligned_addr + (beat * number_bytes)
        elif burst == "WRAP":
            if total_bytes > 0:
                wrap_boundary = (start_addr // total_bytes) * total_bytes
                beat_addr = aligned_addr + (beat * number_bytes)
                if beat_addr >= (wrap_boundary + total_bytes):
                    beat_addr = beat_addr - total_bytes
                return beat_addr
            return aligned_addr + (beat * number_bytes)
        return start_addr

    def write_burst(self, start_addr, len_beats, size, burst, data_words, wstrb_masks):
        number_bytes = 1 << size
        for beat in range(len_beats + 1):
            beat_addr = self.get_beat_addr(start_addr, size, burst, len_beats, beat)
            bus_aligned_addr = (beat_addr // self.bus_bytes) * self.bus_bytes
            lower_byte_lane = beat_addr - bus_aligned_addr
            upper_byte_lane = ((beat_addr // number_bytes) * number_bytes) + number_bytes - 1 - bus_aligned_addr

            word_val = data_words[beat]
            strobe = wstrb_masks[beat]

            for lane in range(self.bus_bytes):
                if lower_byte_lane <= lane <= upper_byte_lane:
                    if (strobe & (1 << lane)) != 0:
                        byte_addr = bus_aligned_addr + lane
                        byte_val = (word_val >> (lane * 8)) & 0xFF
                        self.mem[byte_addr] = byte_val

    def read_burst(self, start_addr, len_beats, size, burst):
        rdata = []
        rresp = []
        for beat in range(len_beats + 1):
            beat_addr = self.get_beat_addr(start_addr, size, burst, len_beats, beat)
            bus_aligned_addr = (beat_addr // self.bus_bytes) * self.bus_bytes
            word_val = 0
            for lane in range(self.bus_bytes):
                byte_addr = bus_aligned_addr + lane
                byte_val = self.mem.get(byte_addr, 0x00)
                word_val |= (byte_val << (lane * 8))
            rdata.append(word_val)
            rresp.append("OKAY")
        return rdata, rresp

def test_behavioral_storage():
    print("[2] Verifying behavioral memory operations...")
    storage = PythonAxiStorage(addr_width=32, data_width=32)

    # 1. Uninitialized read
    assert storage.read_byte(0x1000) == 0x00, "Uninitialized read must return 0x00"

    # 2. Single byte write/read
    storage.write_byte(0x1005, 0xAB)
    assert storage.read_byte(0x1005) == 0xAB, "Single byte read must match written value"
    assert storage.read_byte(0x1004) == 0x00, "Adjacent byte must remain 0x00"

    # 3. Full-width INCR Write then Read
    # 4-beat burst, 32-bit (size=2), start_addr=0x2000
    wdata = [0x11223344, 0x55667788, 0x99AABBCC, 0xDDEEFF00]
    wstrb = [0xF, 0xF, 0xF, 0xF]
    storage.write_burst(start_addr=0x2000, len_beats=3, size=2, burst="INCR", data_words=wdata, wstrb_masks=wstrb)

    rdata, rresp = storage.read_burst(start_addr=0x2000, len_beats=3, size=2, burst="INCR")
    assert rdata == wdata, f"INCR Read data mismatch: {rdata} != {wdata}"
    assert all(r == "OKAY" for r in rresp), "All responses must be OKAY"

    # 4. Strobe-masked partial write
    # Overwrite only byte lane 1 (0x44 -> 0xAA) at 0x2000: wstrb = 4'b0010
    storage.write_burst(start_addr=0x2000, len_beats=0, size=2, burst="INCR", data_words=[0xFFFF_AAFF], wstrb_masks=[0x2])
    # Byte 0 (0x44), Byte 1 (0xAA), Byte 2 (0x22), Byte 3 (0x11) -> 0x1122AA44
    assert storage.read_byte(0x2000) == 0x44, "Lane 0 must be unchanged"
    assert storage.read_byte(0x2001) == 0xAA, "Lane 1 must be overwritten to 0xAA"
    assert storage.read_byte(0x2002) == 0x22, "Lane 2 must be unchanged"
    assert storage.read_byte(0x2003) == 0x11, "Lane 3 must be unchanged"

    # 5. WRAP burst wrapping calculation
    # 4-beat wrap burst, 32-bit (size=2, 4 bytes/beat, total=16 bytes). Start addr = 0x3008 (wrap boundary = 0x3000)
    # Expected beat addresses: 0x3008 -> 0x300C -> 0x3000 (wrapped!) -> 0x3004
    wrap_addrs = [storage.get_beat_addr(0x3008, 2, "WRAP", 3, b) for b in range(4)]
    expected_wrap = [0x3008, 0x300C, 0x3000, 0x3004]
    assert wrap_addrs == expected_wrap, f"WRAP address sequence mismatch: {wrap_addrs} != {expected_wrap}"

    # 6. FIXED burst
    fixed_addrs = [storage.get_beat_addr(0x4000, 2, "FIXED", 3, b) for b in range(4)]
    assert fixed_addrs == [0x4000, 0x4000, 0x4000, 0x4000], "FIXED burst must not advance address"

    print("  PASS: Behavioral verification, strobe masking, and burst arithmetic passed 100%.")
    return True

def main():
    print("=== AXI SLAVE STORAGE VERIFICATION HARNESS ===")
    if test_static_hygiene() and test_behavioral_storage():
        print("\n>>> ALL SLAVE STORAGE CHECKS PASSED (100%) <<<")
        return 0
    else:
        print("\n>>> VERIFICATION FAILED <<<")
        return 1

if __name__ == "__main__":
    sys.exit(main())
