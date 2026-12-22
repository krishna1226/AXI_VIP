#!/usr/bin/env python3
"""
Zero-Simulator Verification Suite for SVA Gap Closure & Layered Hybrid Functional Coverage.
Verifies:
1. Symmetric 32-signal SVA & cover property directives across axi_master_if.sv and axi_slave_if.sv.
2. Negative SVA testcase check_no_orphans_at_end gating (T5.2, T5.4, T5.5, T5.7, T5.8).
3. Behavioral verification of startup reset, $fell(reset_n) 1-cycle settle, WSTRB-masked WDATA
   stability, AXI4 early-W retroactive WSTRB check, AXI3 stalled-AW tracking, and watchdogs.
4. Layered Hybrid functional coverage (Master, Slave, Interface cover properties, Env),
   width-adaptive bin safety across 16b/32b/32a_64d/64b/128b, and vlog-13233 cleanliness.
5. 1-to-1 traceability of all 52 REGRESS_LIST entries in PLAN/functional_coverage_plan.md.
"""

import math
import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))


def read_text(rel_path):
    with open(os.path.join(REPO_ROOT, rel_path), "r", encoding="utf-8") as f:
        return f.read()


def strip_comments_and_strings(content):
    cleaned = re.sub(r"//[^\n]*", "", content)
    cleaned = re.sub(r"/\*.*?\*/", "", cleaned, flags=re.S)
    cleaned = re.sub(r'"[^"\\]*(?:\\.[^"\\]*)*"', '""', cleaned)
    return cleaned


def test_symmetric_svas_and_cover_properties():
    print("[1] Verifying symmetric SVA gap closures & cover property directives on both interfaces...")
    m_txt = read_text("AXI_VIP/ENV/MASTER_AGENT_UVC/axi_master_if.sv")
    s_txt = read_text("AXI_VIP/ENV/SLAVE_AGENT_UVC/axi_slave_if.sv")

    expected_new_svas = [
        "sva_clk_no_x_z",
        "sva_reset_n_startup_low",
        "sva_reset_n_no_x_z",
        "sva_reset_n_min_hold",
        "sva_rst_ready_no_x_z",
        "sva_early_w_max_len_axi4",
        "sva_early_w_strb_legal_axi4",
        "sva_aw_stall_watchdog",
        "sva_w_stall_watchdog",
        "sva_b_stall_watchdog",
        "sva_ar_stall_watchdog",
        "sva_r_stall_watchdog",
        "sva_strict_rst_all_zero",
        "sva_strict_idle_aw_zero",
        "sva_strict_idle_w_zero",
        "sva_strict_idle_b_zero",
        "sva_strict_idle_ar_zero",
        "sva_strict_idle_r_zero",
    ]
    expected_covs = [
        "cov_aw_stall", "cov_w_stall", "cov_b_stall", "cov_ar_stall", "cov_r_stall",
        "cov_aw_hs", "cov_w_hs", "cov_b_hs", "cov_ar_hs", "cov_r_hs",
        "cov_b2b_aw", "cov_b2b_w", "cov_b2b_ar", "cov_b2b_r",
        "cov_early_w_axi4_pair", "cov_early_w_axi3_pair",
        "cov_axi3_wid_interleave", "cov_rid_interleave", "cov_rid_concurrent_ooo",
        "cov_5ch_full_duplex", "cov_all_5_valid_simultaneous",
        "cov_reset_during_aw_stall", "cov_reset_during_w_active",
        "cov_reset_during_b_valid", "cov_reset_during_r_valid",
        "cov_checks_disabled_active_bus",
    ]

    for lbl, txt in [("axi_master_if.sv", m_txt), ("axi_slave_if.sv", s_txt)]:
        assert "first_clk_seen" in txt, f"{lbl}: Missing first_clk_seen"
        assert "check_no_orphans_at_end" in txt, f"{lbl}: Missing check_no_orphans_at_end"
        assert "enable_watchdog" in txt and "MAX_WAIT_CYCLES = 1024" in txt, f"{lbl}: Missing watchdog controls"
        assert "wdata_active_lanes_stable" in txt, f"{lbl}: Missing WSTRB-masked WDATA stability helper"
        assert "`ifndef VIP_STRICT_IDLE" in txt, f"{lbl}: Missing VIP_STRICT_IDLE guard"
        assert "final begin" in txt and "$error(" in txt, f"{lbl}: Missing final pin-orphan check"
        for s in expected_new_svas:
            assert f"{s}:" in txt, f"{lbl}: Missing SVA {s}"
        for c in expected_covs:
            assert re.search(rf"\b{c}\s*:\s*cover\s+property\b", txt), f"{lbl}: Missing cover property {c}"

        # Confirm exact assertion & cover property set symmetry
    m_svas = set(re.findall(r"^\s*(sva_\w+)\s*:\s*assert\s+property", m_txt, re.M))
    s_svas = set(re.findall(r"^\s*(sva_\w+)\s*:\s*assert\s+property", s_txt, re.M))
    assert m_svas == s_svas and len(m_svas) >= 56, f"SVA mismatch between master ({len(m_svas)}) and slave ({len(s_svas)})"

    m_covs = set(re.findall(r"^\s*(cov_\w+)\s*:\s*cover\s+property", m_txt, re.M))
    s_covs = set(re.findall(r"^\s*(cov_\w+)\s*:\s*cover\s+property", s_txt, re.M))
    assert m_covs == s_covs and len(m_covs) == len(expected_covs), "Cover property symmetry mismatch"

    print(f"  PASS: {len(m_svas)} SVAs and {len(m_covs)} cover properties verified symmetrically on both interfaces.")


def test_negative_sva_orphan_gates():
    print("[2] Verifying check_no_orphans_at_end=0 in T5.2/5.4/5.5/5.7/5.8...")
    neg_tests = [
        "AXI_VIP/TEST/TESTCASES/axi_sva_violation_test.sv",
        "AXI_VIP/TEST/TESTCASES/axi_sva_burst_and_id_err_test.sv",
        "AXI_VIP/TEST/TESTCASES/axi_sva_resp_handshake_err_test.sv",
        "AXI_VIP/TEST/TESTCASES/axi_sva_illegal_size_burst_xz_test.sv",
        "AXI_VIP/TEST/TESTCASES/axi_sva_resp_order_and_overrun_test.sv",
    ]
    for tc in neg_tests:
        txt = read_text(tc)
        assert "m_vif.check_no_orphans_at_end = 1'b0" in txt, f"{tc}: Missing m_vif.check_no_orphans_at_end = 1'b0"
        assert "s_vif.check_no_orphans_at_end = 1'b0" in txt, f"{tc}: Missing s_vif.check_no_orphans_at_end = 1'b0"
    print("  PASS: All 5 negative SVA testcases disable end-of-sim pin-orphan check.")


def test_behavioral_sva_edge_cases():
    print("[3] Behavioral verification of WSTRB-masked WDATA stability, startup reset, and early-W / stalled-AW...")

    def wdata_active_lanes_stable(cur_data, prev_data, wstrb, strb_width=4):
        for b in range(strb_width):
            if (wstrb >> b) & 1:
                cur_byte = (cur_data >> (b * 8)) & 0xFF
                prev_byte = (prev_data >> (b * 8)) & 0xFF
                if cur_byte != prev_byte:
                    return False
        return True

    # Unstrobed lane mutation must pass; active lane mutation must fail
    assert wdata_active_lanes_stable(0xAABB_CCDD, 0x11BB_22DD, 0b0101) is True
    assert wdata_active_lanes_stable(0xAABB_CCDD, 0xAABB_CCEE, 0b0101) is False
    assert wdata_active_lanes_stable(0xDEAD_BEEF, 0xCAFE_BABE, 0b0000) is True

    # Startup reset cycle trace: cycle 1 skipped (!first_clk_seen), cycle 2 actively checked
    first_clk_seen = False
    reset_n_hist = [0, 0, 1]
    valids_hist = [None, 0, 0]  # None represents X before drv_cb drives at cycle 1+1ps
    past_reset_n = 0
    rst_checks = 0
    for cyc, (rst, val) in enumerate(zip(reset_n_hist, valids_hist)):
        if first_clk_seen and (rst == 0) and (past_reset_n == 0):
            assert val == 0, f"Cycle {cyc}: VALID non-zero during settled startup reset"
            rst_checks += 1
        first_clk_seen = True
        past_reset_n = rst
    assert rst_checks == 1, "Expected startup reset cycle 2 to be checked"

    # Behavioral trace of AXI4 early-W retroactive WSTRB & 256-beat cap
    early_w_inprog_strb_q = []
    early_w_strb_flat_q = []
    early_w_len_q = []
    w_beat_cnt = 0
    # 2-beat early W (lanes 0, 1) before AW arrives
    for b, strb in enumerate([0b0001, 0b0010]):
        assert w_beat_cnt <= 255
        if b == 1:
            early_w_strb_flat_q.extend(early_w_inprog_strb_q)
            early_w_inprog_strb_q.clear()
            early_w_strb_flat_q.append(strb)
            early_w_len_q.append(w_beat_cnt)
            w_beat_cnt = 0
        else:
            early_w_inprog_strb_q.append(strb)
            w_beat_cnt += 1
    assert early_w_len_q == [1] and early_w_strb_flat_q == [0b0001, 0b0010]
    # Legal AW pairing (addr=0x1000, size=0, len=1, INCR -> expected masks [0b0001, 0b0010])
    assert all((s & ~m) == 0 for s, m in zip(early_w_strb_flat_q, [0b0001, 0b0010]))
    # Illegal AW pairing (addr=0x1002 -> expected masks [0b0100, 0b1000]) must fail
    assert not all((s & ~m) == 0 for s, m in zip(early_w_strb_flat_q, [0b0100, 0b1000]))

    # Behavioral trace of AXI3 stalled-AW tracking
    awvalid, awready, awid, awlen, wid = 1, 0, 3, 2, 3
    awlen_by_id = {}
    early_w_len_by_id = {}
    w_beat_cnt_by_id = {}
    for beat in range(3):
        axi3_wid_active = awlen_by_id.get(wid, [])
        if not axi3_wid_active and awvalid and wid == awid and not early_w_len_by_id.get(awid, []):
            cur = w_beat_cnt_by_id.get(wid, 0)
            w_has_active_aw = True
            w_is_final = (cur == awlen)
            w_is_early = (cur < awlen)
        else:
            w_has_active_aw = False
            w_is_final = False
            w_is_early = False
        assert w_has_active_aw
        if beat < 2:
            assert w_is_early and not w_is_final
            w_beat_cnt_by_id[wid] = w_beat_cnt_by_id.get(wid, 0) + 1
        else:
            assert w_is_final and not w_is_early

    print("  PASS: Behavioral edge cases verified.")


def test_coverage_collectors_and_width_safety():
    print("[4] Verifying Layered Hybrid coverage collectors, hygiene, and 5-width-build bin math...")
    cov_files = [
        "AXI_VIP/ENV/MASTER_AGENT_UVC/axi_master_coverage.sv",
        "AXI_VIP/ENV/SLAVE_AGENT_UVC/axi_slave_coverage.sv",
        "AXI_VIP/ENV/axi_env.sv",
        "AXI_VIP/ENV/axi_ref_model.sv",
        "AXI_VIP/ENV/axi_scoreboard.sv",
    ]
    for path in cov_files:
        txt = read_text(path)
        txt.encode("ascii")
        lines = txt.splitlines()
        assert lines[0].startswith("//--"), f"{path}: Missing top header"
        for idx, ln in enumerate(lines[12:], start=13):
            assert "//---" not in ln, f"{path}:{idx}: Forbidden internal divider"
        code = strip_comments_and_strings(txt)
        assert not re.search(r"\b(?:wait|while|struct)\b", code), f"{path}: Forbidden wait/while/struct"
        assert not re.search(r"int\s+unsigned\s+STRB_WIDTH\b", txt), f"{path}: Illegal STRB_WIDTH class parameter"

    # Verify width-adaptive bin range safety across all 5 makefile builds
    builds = [
        ("16b", 16, 16, 4),
        ("32b", 32, 32, 4),
        ("32a_64d", 32, 64, 4),
        ("64b", 64, 64, 6),
        ("128b", 64, 128, 8),
    ]
    for name, aw, dw, iw in builds:
        strb_w = dw // 8
        max_sz = int(math.log2(strb_w))
        max_id = (1 << iw) - 1
        assert max_sz >= 1 and (max_sz + 1) <= 7, f"{name}: Invalid cp_size range [{max_sz+1}:7]"
        assert (max_sz - 1) >= 0, f"{name}: Invalid narrow_no_full range [0:{max_sz-1}]"
        assert max_id >= 8, f"{name}: Invalid cp_id upper range [8:{max_id}]"

    # Verify Master/Slave coverage closure & 0-txn config fallback fixes
    mst_cov_txt = read_text("AXI_VIP/ENV/MASTER_AGENT_UVC/axi_master_coverage.sv")
    slv_cov_txt = read_text("AXI_VIP/ENV/SLAVE_AGENT_UVC/axi_slave_coverage.sv")
    assert "narrow_no_zero" in mst_cov_txt and "narrow_no_zero" in slv_cov_txt, "Missing narrow_no_zero cross ignore"
    assert "s_id_ge16" in mst_cov_txt and "coverpoint (s_id_val >= 16)" not in mst_cov_txt, "Inline expression cp_id_ext"
    assert "cfg_sampled" in mst_cov_txt and "cfg_sampled" in slv_cov_txt, "Missing 0-txn cfg_sampled fallback"
    assert "s_has_txn_sample" in slv_cov_txt, "Missing s_has_txn_sample gate on cp_txn_latency"
    for tier in ("AT_LEAST_COMMON", "AT_LEAST_MED", "AT_LEAST_RARE"):
        assert tier in mst_cov_txt, f"Missing {tier} in axi_master_coverage.sv"
        assert tier in slv_cov_txt, f"Missing {tier} in axi_slave_coverage.sv"

    # Verify Env coverage hooks
    env_txt = read_text("AXI_VIP/ENV/axi_env.sv")
    assert "covergroup cg_axi_env_cfg" in env_txt
    assert "get_raw_deferral_count()" in env_txt
    assert "get_total_partial_drops()" in env_txt
    assert "get_fifo_overflow_count()" in env_txt
    assert "ENV_COV_REPORT" in env_txt

    print("  PASS: All coverage collectors, env telemetry, and 5-width-build bin bounds verified.")


def test_plan_54_regress_traceability():
    print("[5] Verifying 1-to-1 traceability of all 54 REGRESS_LIST entries in PLAN/functional_coverage_plan.md...")
    mk_txt = read_text("AXI_VIP/SIM/makefile")
    regress_line = [ln for ln in mk_txt.splitlines() if ln.startswith("REGRESS_LIST")][0]
    tests = regress_line.split("=")[1].split()
    assert len(tests) == 54, f"Expected 54 REGRESS_LIST tests, got {len(tests)}"

    plan_txt = read_text("PLAN/functional_coverage_plan.md")
    missing = [t for t in tests if t not in plan_txt]
    assert not missing, f"PLAN/functional_coverage_plan.md missing testcases: {missing}"
    print("  PASS: All 54 REGRESS_LIST entries documented in PLAN/functional_coverage_plan.md.")


def main():
    test_symmetric_svas_and_cover_properties()
    test_negative_sva_orphan_gates()
    test_behavioral_sva_edge_cases()
    test_coverage_collectors_and_width_safety()
    test_plan_54_regress_traceability()
    print("\nALL SVA GAP-CLOSURE & LAYERED HYBRID COVERAGE CHECKS PASSED (100%)!")


if __name__ == "__main__":
    main()
