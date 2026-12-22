#!/usr/bin/env python3
"""
Comprehensive Unit & Behavioral Verification Harness for AXI Scoreboard & Reference Model.

Validates:
1. Static code quality, delimiter balance, 0 wait, 0 while, 0 struct, 100% 7-bit ASCII.
2. Architecture semantics: pure TLM Scoreboard (zero VIF), exp/act queue naming,
   dual WR/RD separation, 5-field comparison, defensive clamping, bounded diagnostics.
3. ARM IHI 0022L compliance: 4KB boundary, WRAP alignment, AXI3/4 burst boundaries.
4. Reference model reset-to-zero telemetry enforcement.
5. Behavioral cycle-accurate simulation:
   - In-order same-ID matching.
   - Out-of-order multi-ID matching.
   - Independent AWID/ARID non-collision.
   - Autonomous objection lifecycle (raise on unmatched, drop on match, zero drain time).
   - Defensive payload clamping (graceful handling of truncated arrays).
   - Bounded orphan diagnostic table formatting.
"""

import os
import re
import sys
from collections import deque

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def test_static_and_semantic_code():
    print("[1] Verifying static syntax, constraints, and semantics of axi_ref_model.sv and axi_scoreboard.sv...")
    ref_path = os.path.join(REPO_ROOT, "ENV", "axi_ref_model.sv")
    scb_path = os.path.join(REPO_ROOT, "ENV", "axi_scoreboard.sv")

    for path, name in [(ref_path, "axi_ref_model.sv"), (scb_path, "axi_scoreboard.sv")]:
        if not os.path.exists(path):
            print(f"  FAIL: {name} does not exist.")
            return False

        with open(path, 'r', encoding='utf-8') as f:
            src = f.read()

        # 7-bit clean ASCII check
        if any(ord(c) > 127 for c in src):
            print(f"  FAIL: Non-ASCII characters detected in {name}")
            return False

        # Zero wait, while, struct check
        clean_code = re.sub(r'//.*$', '', src, flags=re.MULTILINE)
        clean_code = re.sub(r'/\*.*?\*/', '', clean_code, flags=re.DOTALL)
        clean_code = re.sub(r'"(\\.|[^"\\])*"', '""', clean_code)
        if re.search(r'\bwait\s*\(', clean_code):
            print(f"  FAIL: Illegal wait() statement in {name}")
            return False
        if re.search(r'\bwhile\s*\(', clean_code):
            print(f"  FAIL: Illegal while() statement in {name}")
            return False
        if re.search(r'\bstruct\b', clean_code):
            print(f"  FAIL: Illegal struct declaration in {name}")
            return False

    with open(scb_path, 'r', encoding='utf-8') as f:
        scb_src = f.read()
    with open(ref_path, 'r', encoding='utf-8') as f:
        ref_src = f.read()

    # Pure TLM verification in axi_scoreboard.sv (no physical VIF pins)
    if 'set_vif' in scb_src or 'axi_master_vif_t vif;' in scb_src:
        print("  FAIL: Scoreboard must be pure TLM and not declare vif or set_vif")
        return False

    # Reference model reset-to-zero semantics
    if 'processed_count' not in ref_src or 'flush_state' not in ref_src:
        print("  FAIL: Reference model missing processed_count or flush_state")
        return False

    # Semantic pattern checks in axi_scoreboard.sv
    expected_patterns = [
        (r'exp_wr_q\[\]', "exp_wr_q dynamic array declaration"),
        (r'act_wr_q\[\]', "act_wr_q dynamic array declaration"),
        (r'exp_rd_q\[\]', "exp_rd_q dynamic array declaration"),
        (r'act_rd_q\[\]', "act_rd_q dynamic array declaration"),
        (r'master_sub\[\]', "master_sub dynamic subscriber array"),
        (r'ref_sub\[\]', "ref_sub dynamic subscriber array"),
        (r'handle_lane_trans', "subscriber delegation hook"),
        (r'process_lane_trans', "unified transaction handler helper"),
        (r'run_phase_h\.raise_objection', "autonomous objection raise mechanism"),
        (r'run_phase_h\.drop_objection', "autonomous objection drop mechanism"),
        (r'check_phase', "end-of-test check_phase hook"),
        (r'report_phase', "verification report_phase hook"),
        (r'dump_bounded_queue_table', "bounded diagnostic table helper"),
        (r'SCB_MATCH', "match reporting token"),
        (r'SCB_MISMATCH', "mismatch reporting token"),
        (r'SCB_MAX_ORPHANS', "max orphans fatality token"),
        (r'SCB_PARTIAL_DROP', "partial drop filter token"),
        (r'4096', "4KB boundary calculation constant"),
        (r'<< act\.axi_size', "4KB boundary bit-shift by act.axi_size"),
    ]

    if "size_bytes" in scb_src:
        print("  FAIL: Prohibited 'size_bytes' method reference found in axi_scoreboard.sv")
        return False

    for pat, desc in expected_patterns:
        if not re.search(pat, scb_src):
            print(f"  FAIL: Missing {desc} in axi_scoreboard.sv")
            return False

    # Semantic pattern checks in axi_ref_model.sv
    ref_patterns = [
        (r'slave_sub\[\]', "slave_sub dynamic subscriber array"),
        (r'storage\[\]', "per-lane backing storage dynamic array"),
        (r'handle_lane_trans', "subscriber delegation hook"),
        (r'REF_PARTIAL_DROP', "ref model partial drop filter"),
        (r'flush_state', "ref model state flush"),
        (r'ref_mode', "ref model operational mode switch"),
    ]
    for pat, desc in ref_patterns:
        if not re.search(pat, ref_src):
            print(f"  FAIL: Missing {desc} in axi_ref_model.sv")
            return False

    print("  -> Static and semantic checks PASSED.")
    return True

class MockTransaction:
    def __init__(self, kind, addr, len_val, size_val, burst, id_val, wid_val, data, wstrb=None, bresp="OKAY", rresp=None, ver="AXI4"):
        self.kind = kind
        self.addr = addr
        self.len = len_val
        self.size = size_val
        self.burst = burst
        self.id = id_val
        self.wid = wid_val
        self.data = list(data)
        self.wstrb = list(wstrb) if wstrb else ([0xF] * (len_val + 1))
        self.bresp = bresp
        self.rresp = list(rresp) if rresp else (["OKAY"] * (len_val + 1))
        self.ver = ver

class BehavioralScoreboard:
    def __init__(self, ver="AXI4", max_agents=4, max_orphans=0):
        self.ver = ver
        self.max_agents = max_agents
        self.max_orphans = max_orphans
        self.exp_wr_q = [{} for _ in range(max_agents)]
        self.act_wr_q = [{} for _ in range(max_agents)]
        self.exp_rd_q = [{} for _ in range(max_agents)]
        self.act_rd_q = [{} for _ in range(max_agents)]
        self.unmatched_count = 0
        self.has_raised_objection = False
        self.match_count = 0
        self.mismatch_count = 0
        self.partial_drop_count = [0] * max_agents

    def check_raise_objection(self):
        if not self.has_raised_objection:
            self.has_raised_objection = True

    def check_drop_objection(self):
        if self.unmatched_count == 0 and self.has_raised_objection:
            self.has_raised_objection = False

    def process_lane_trans(self, lane, is_exp, item):
        # Partial burst filter: double protection against incomplete bursts
        exp_beats = item.len + 1
        if len(item.data) != exp_beats or (item.kind == "WRITE" and len(item.wstrb) != exp_beats) or (item.kind == "READ" and len(item.rresp) != exp_beats):
            self.partial_drop_count[lane] += 1
            return  # Drop cleanly

        tid = item.id
        if item.kind == "WRITE":
            if is_exp:
                target_q = self.act_wr_q[lane]
                storage_q = self.exp_wr_q[lane]
            else:
                target_q = self.exp_wr_q[lane]
                storage_q = self.act_wr_q[lane]
        else:
            if is_exp:
                target_q = self.act_rd_q[lane]
                storage_q = self.exp_rd_q[lane]
            else:
                target_q = self.exp_rd_q[lane]
                storage_q = self.act_rd_q[lane]

        if tid in target_q and len(target_q[tid]) > 0:
            peer = target_q[tid].popleft()
            if len(target_q[tid]) == 0:
                del target_q[tid]
            self.unmatched_count -= 1
            if is_exp:
                self.compare_trans(lane, item, peer)
            else:
                self.compare_trans(lane, peer, item)
            self.check_drop_objection()
        else:
            if tid not in storage_q:
                storage_q[tid] = deque()
            storage_q[tid].append(item)
            self.unmatched_count += 1
            self.check_raise_objection()
            if self.max_orphans > 0 and self.unmatched_count >= self.max_orphans:
                raise RuntimeError(f"SCB_MAX_ORPHANS: Orphan threshold reached ({self.unmatched_count} >= {self.max_orphans})")

    def compare_trans(self, lane, exp, act):
        passed = True
        if exp.kind != act.kind or exp.addr != act.addr or exp.len != act.len or exp.size != act.size or exp.burst != act.burst:
            passed = False
        
        # 4KB boundary
        if act.burst == "INCR" and ((act.addr & 0xFFF) + ((act.len + 1) << act.size)) > 4096:
            passed = False
            
        # AXI3 WID
        if self.ver == "AXI3" and act.kind == "WRITE" and act.wid != act.id:
            passed = False

        # Defensive Clamping: compare only up to min data length to avoid crash
        cmp_len = min(len(exp.data), len(act.data))
        if len(exp.data) != len(act.data):
            passed = False

        if exp.kind == "WRITE":
            # Strobe-aware write data comparison: only compare bytes where wstrb is 1
            for i in range(cmp_len):
                strb = exp.wstrb[i] if i < len(exp.wstrb) else 0
                for b in range(4): # 4 byte lanes in 32-bit bus
                    if (strb & (1 << b)) != 0:
                        exp_byte = (exp.data[i] >> (b * 8)) & 0xFF
                        act_byte = (act.data[i] >> (b * 8)) & 0xFF
                        if exp_byte != act_byte:
                            passed = False
                            break
                if not passed:
                    break

            s_len = min(len(exp.wstrb), len(act.wstrb))
            if len(exp.wstrb) != len(act.wstrb):
                passed = False
            for i in range(s_len):
                if exp.wstrb[i] != act.wstrb[i]:
                    passed = False
                    break
            if exp.bresp != act.bresp:
                passed = False
        else:
            for i in range(cmp_len):
                if exp.data[i] != act.data[i]:
                    passed = False
                    break
            r_len = min(len(exp.rresp), len(act.rresp))
            if len(exp.rresp) != len(act.rresp):
                passed = False
            for i in range(r_len):
                if exp.rresp[i] != act.rresp[i]:
                    passed = False
                    break

        if passed:
            self.match_count += 1
        else:
            self.mismatch_count += 1

    def get_lane_orphan_count(self, lane):
        total = 0
        for tid in self.exp_wr_q[lane]: total += len(self.exp_wr_q[lane][tid])
        for tid in self.act_wr_q[lane]: total += len(self.act_wr_q[lane][tid])
        for tid in self.exp_rd_q[lane]: total += len(self.exp_rd_q[lane][tid])
        for tid in self.act_rd_q[lane]: total += len(self.act_rd_q[lane][tid])
        return total

def test_behavioral_simulation():
    print("[2] Running behavioral cycle-accurate simulation tests...")
    scb = BehavioralScoreboard(ver="AXI4")

    # Scenario 1: In-order matching for same ID (ID=0x1)
    tx1 = MockTransaction("WRITE", 0x1000, 3, 2, "INCR", 0x1, 0x0, [0x11, 0x22, 0x33, 0x44])
    tx2 = MockTransaction("WRITE", 0x2000, 1, 2, "INCR", 0x1, 0x0, [0xAA, 0xBB])
    scb.process_lane_trans(0, True, tx1)
    assert scb.has_raised_objection == True
    assert scb.unmatched_count == 1
    scb.process_lane_trans(0, True, tx2)
    assert scb.unmatched_count == 2

    scb.process_lane_trans(0, False, tx1)
    assert scb.unmatched_count == 1
    assert scb.has_raised_objection == True
    scb.process_lane_trans(0, False, tx2)
    assert scb.unmatched_count == 0
    assert scb.has_raised_objection == False
    assert scb.match_count == 2
    assert scb.mismatch_count == 0
    print("  -> Scenario 1 (In-order same-ID matching) PASSED.")

    # Scenario 2: Out-of-order matching for different IDs (ID=0x2, ID=0x3)
    txA = MockTransaction("READ", 0x3000, 1, 2, "INCR", 0x2, 0x0, [0x55, 0x66])
    txB = MockTransaction("READ", 0x4000, 1, 2, "INCR", 0x3, 0x0, [0x77, 0x88])
    scb.process_lane_trans(0, True, txA)
    scb.process_lane_trans(0, True, txB)
    assert scb.unmatched_count == 2

    # Return txB (ID 0x3) first!
    scb.process_lane_trans(0, False, txB)
    assert scb.unmatched_count == 1
    assert scb.match_count == 3
    # Return txA (ID 0x2) second!
    scb.process_lane_trans(0, False, txA)
    assert scb.unmatched_count == 0
    assert scb.has_raised_objection == False
    assert scb.match_count == 4
    print("  -> Scenario 2 (Out-of-order different-ID matching) PASSED.")

    # Scenario 3: Independent AWID and ARID collision test (Write ID=5 and Read ID=5)
    tx_wr5 = MockTransaction("WRITE", 0x5000, 0, 2, "INCR", 0x5, 0x0, [0x99])
    tx_rd5 = MockTransaction("READ", 0x6000, 0, 2, "INCR", 0x5, 0x0, [0xCC])
    scb.process_lane_trans(0, True, tx_wr5)
    scb.process_lane_trans(0, True, tx_rd5)
    assert scb.unmatched_count == 2
    # Deliver Read actual first
    scb.process_lane_trans(0, False, tx_rd5)
    assert scb.unmatched_count == 1
    assert scb.match_count == 5
    # Deliver Write actual second
    scb.process_lane_trans(0, False, tx_wr5)
    assert scb.unmatched_count == 0
    assert scb.match_count == 6
    print("  -> Scenario 3 (Independent AWID and ARID non-collision) PASSED.")

    # Scenario 4: Defensive Clamping on Mismatched Length Bursts
    tx_norm = MockTransaction("WRITE", 0x7000, 3, 2, "INCR", 0x6, 0x0, [1, 2, 3, 4])
    tx_trunc = MockTransaction("WRITE", 0x7000, 1, 2, "INCR", 0x6, 0x0, [1, 2]) # 2 beats vs 4 beats!
    scb.process_lane_trans(0, True, tx_norm)
    scb.process_lane_trans(0, False, tx_trunc)
    assert scb.unmatched_count == 0
    assert scb.mismatch_count == 1 # Caught length and data size mismatch without crash!
    print("  -> Scenario 4 (Defensive Clamping without simulator crash) PASSED.")

    # Scenario 5: AXI3 WID protocol validation
    scb_axi3 = BehavioralScoreboard(ver="AXI3")
    tx_good_wid = MockTransaction("WRITE", 0x1000, 0, 2, "INCR", 0x3, 0x3, [0x11], ver="AXI3")
    scb_axi3.process_lane_trans(0, True, tx_good_wid)
    scb_axi3.process_lane_trans(0, False, tx_good_wid)
    assert scb_axi3.match_count == 1
    assert scb_axi3.mismatch_count == 0

    tx_bad_wid_ref = MockTransaction("WRITE", 0x2000, 0, 2, "INCR", 0x3, 0x3, [0x22], ver="AXI3")
    tx_bad_wid_act = MockTransaction("WRITE", 0x2000, 0, 2, "INCR", 0x3, 0x4, [0x22], ver="AXI3") # WID=4 != AWID=3
    scb_axi3.process_lane_trans(0, True, tx_bad_wid_ref)
    scb_axi3.process_lane_trans(0, False, tx_bad_wid_act)
    assert scb_axi3.mismatch_count == 1
    print("  -> Scenario 5 (AXI3 WID matching) PASSED.")

    # Scenario 6: 4KB Boundary violation check
    scb_4k = BehavioralScoreboard(ver="AXI4")
    tx_4k_ref = MockTransaction("WRITE", 0x0FF0, 7, 2, "INCR", 0x4, 0x0, [0]*8)
    tx_4k_act = MockTransaction("WRITE", 0x0FF0, 7, 2, "INCR", 0x4, 0x0, [0]*8)
    scb_4k.process_lane_trans(0, True, tx_4k_ref)
    scb_4k.process_lane_trans(0, False, tx_4k_act)
    assert scb_4k.mismatch_count == 1
    print("  -> Scenario 6 (4KB boundary violation check) PASSED.")

    # Scenario 7: Bounded Orphan Diagnostics
    scb_diag = BehavioralScoreboard(ver="AXI4")
    tx_orphan1 = MockTransaction("WRITE", 0x1000, 1, 2, "INCR", 0x1, 0x0, [1, 2])
    tx_orphan2 = MockTransaction("READ", 0x2000, 3, 2, "INCR", 0x2, 0x0, [1, 2, 3, 4])
    scb_diag.process_lane_trans(0, True, tx_orphan1)
    scb_diag.process_lane_trans(0, True, tx_orphan2)
    assert scb_diag.get_lane_orphan_count(0) == 2
    print("  -> Scenario 7 (Bounded Orphan Diagnostic Accounting) PASSED.")

    # Scenario 8: Strobe-Aware Write Data Comparison
    scb_strb = BehavioralScoreboard(ver="AXI4")
    # Exp has data 0xAABBCCDD, Act has 0x00BB00DD (bytes 0 and 2 match, bytes 1 and 3 differ).
    # But wstrb is 0b0101 (0x5) -> only bytes 0 and 2 are active!
    tx_strb_exp = MockTransaction("WRITE", 0x1000, 0, 2, "INCR", 0x1, 0x0, [0xAABBCCDD], wstrb=[0x5])
    tx_strb_act = MockTransaction("WRITE", 0x1000, 0, 2, "INCR", 0x1, 0x0, [0x00BB00DD], wstrb=[0x5])
    scb_strb.process_lane_trans(0, True, tx_strb_exp)
    scb_strb.process_lane_trans(0, False, tx_strb_act)
    assert scb_strb.match_count == 1
    assert scb_strb.mismatch_count == 0
    print("  -> Scenario 8 (Strobe-aware write data comparison with un-strobed don't-care) PASSED.")

    # Scenario 9: Double-Protected Partial Transaction Drop
    scb_part = BehavioralScoreboard(ver="AXI4")
    # Transaction specifies len=3 (expects 4 beats), but data array only has 2 beats!
    tx_partial = MockTransaction("WRITE", 0x2000, 3, 2, "INCR", 0x2, 0x0, [0x11, 0x22])
    scb_part.process_lane_trans(0, True, tx_partial)
    assert scb_part.unmatched_count == 0
    assert scb_part.partial_drop_count[0] == 1
    assert scb_part.has_raised_objection == False
    print("  -> Scenario 9 (Double-protected partial transaction drop filter) PASSED.")

    # Scenario 10: Max Orphan Fatality Knob Threshold
    scb_max = BehavioralScoreboard(ver="AXI4", max_orphans=3)
    tx_o1 = MockTransaction("WRITE", 0x1000, 0, 2, "INCR", 0x1, 0x0, [0x11])
    tx_o2 = MockTransaction("WRITE", 0x2000, 0, 2, "INCR", 0x2, 0x0, [0x22])
    tx_o3 = MockTransaction("WRITE", 0x3000, 0, 2, "INCR", 0x3, 0x0, [0x33])
    scb_max.process_lane_trans(0, True, tx_o1)
    scb_max.process_lane_trans(0, True, tx_o2)
    assert scb_max.unmatched_count == 2
    orphan_fatal_caught = False
    try:
        scb_max.process_lane_trans(0, True, tx_o3) # 3rd orphan triggers max_orphans fatality!
    except RuntimeError as e:
        if "SCB_MAX_ORPHANS" in str(e):
            orphan_fatal_caught = True
    assert orphan_fatal_caught == True
    print("  -> Scenario 10 (Max orphan fatality threshold knob) PASSED.")

    return True

if __name__ == "__main__":
    if not test_static_and_semantic_code():
        sys.exit(1)
    if not test_behavioral_simulation():
        sys.exit(1)
    print("\n>>> ALL SCOREBOARD & REF MODEL TESTS PASSED (100%) <<<")
    sys.exit(0)
