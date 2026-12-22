"""Strict, anti-vacuous QuestaSim compile/elaborate/simulation log grader for AXI_VIP."""

import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIM_DIR = os.path.join(ROOT, "AXI_VIP", "SIM")
MAKEFILE = os.path.join(SIM_DIR, "makefile")

NO_SCB_TESTS = {
    "axi_passive_cfg_test",
    "axi_master_only_iso_test",
    "axi_sva_violation_test",
    "axi_sva_burst_and_id_err_test",
    "axi_sva_resp_handshake_err_test",
    "axi_sva_illegal_size_burst_xz_test",
    "axi_sva_resp_order_and_overrun_test",
}
NO_REF_TESTS = NO_SCB_TESTS | {
    "axi_orphan_fatality_test",
    "axi_rd_exp_orphan_fatality_test",
}
FORCED_AXI3_TESTS = {"axi_axi3_w_interleave_test"}
PARTIAL_DROP_ALLOWED = {
    "axi_stress_reset_matrix_test",
    "axi_stress_reset_phase_corners_test",
}

MIN_PASS_FLOORS = {
    "axi_base_test": 0,
    "axi_sanity_test": 2,
    "axi_exokay_storage_test": 6,
    "axi_oob_addr_wrap_test": 4,
    "axi_uvc_isolation_cfg_test": 6,
    "axi_stress_zero_gap_test": 16,
    "axi_stress_multi_agent_flood_test": 32,
    "axi_stress_reset_matrix_test": 8,
    "axi_stress_clock_boundary_test": 16,
    "axi_stress_1agent_backpressure_test": 12,
    "axi_stress_reset_phase_corners_test": 8,
    "axi_w_before_aw_test": 4,
    "axi_master_ready_backpressure_test": 8,
    "axi_same_id_ordering_ooo_test": 8,
    "axi_zero_strb_unwritten_mem_test": 6,
    "axi_param_width_64b_test": 6,
    "axi_axi3_w_interleave_test": 12,
    "axi_param_width_16b_32a64d_test": 10,
    "axi_param_width_128b_and_env_api_test": 12,
    "axi_wrap_fixed_raw_hazard_test": 26,
    "axi_full_feature_test": 16,
    "axi_err_resp_test": 4,
    "axi_direct_vs_storage_test": 6,
    "axi_seq_modes_and_strb_table_test": 10,
    "axi_orphan_fatality_test": 10,
    "axi_rd_exp_orphan_fatality_test": 16,
}


def load_regress_list():
    """Extract ordered REGRESS_LIST from AXI_VIP/SIM/makefile."""
    txt = open(MAKEFILE, encoding="utf-8").read()
    m = re.search(r"^REGRESS_LIST\s*\?=\s*(.+)$", txt, re.M)
    return m.group(1).split() if m else []


def infer_test_name(path):
    """Map sim_[<variant>_]<test>.log back to canonical UVM testname."""
    base = os.path.basename(path)[4:-4]
    for prefix in ("500mhz_", "64b_", "16b_", "32a_64d_", "128b_"):
        if base.startswith(prefix):
            return base[len(prefix):]
    return base


VARIANT_PREFIXES = ("500mhz_", "64b_", "16b_", "32a_64d_", "128b_")


def resolve_log_dirs():
    """Locate active compile/param, AXI4, and AXI3 log directories."""
    a4_dir = next(
        (os.path.join(SIM_DIR, d) for d in ("axi4logs", "axi4_logs", "axi4 & all otherlogs") if os.path.isdir(os.path.join(SIM_DIR, d))),
        os.path.join(SIM_DIR, "axi4logs"),
    )
    a3_dir = next(
        (os.path.join(SIM_DIR, d) for d in ("axi3logs", "axi3_logs") if os.path.isdir(os.path.join(SIM_DIR, d))),
        os.path.join(SIM_DIR, "axi3logs"),
    )
    param_dir = next(
        (os.path.join(SIM_DIR, d) for d in ("logs", "axi4 & all otherlogs") if os.path.isdir(os.path.join(SIM_DIR, d))),
        os.path.join(SIM_DIR, "logs"),
    )
    comp_dirs = [os.path.join(SIM_DIR, d) for d in ("logs", "axi4 & all otherlogs", "axi4logs", "axi4_logs", "axi3logs", "axi3_logs") if os.path.isdir(os.path.join(SIM_DIR, d))]
    return a4_dir, a3_dir, param_dir, comp_dirs


def check_compile_elaborate_logs(comp_dirs):
    """Grade all compile*.log and elaborate*.log files across available log directories."""
    failures = []
    paths = []
    for d in comp_dirs:
        paths.extend(sorted(glob.glob(os.path.join(d, "compile*.log")) + glob.glob(os.path.join(d, "elaborate*.log"))))
    for path in paths:
        label = f"{os.path.basename(os.path.dirname(path))}/{os.path.basename(path)}"
        txt = open(path, encoding="utf-8", errors="ignore").read()
        errs = re.findall(r"\*\* Error[^\n]*", txt)
        vlog_13233 = re.findall(r"\(vlog-13233\)[^\n]*", txt)
        tail = re.findall(r"Errors:\s*(\d+),\s*Warnings:\s*(\d+)", txt)
        probs = []
        if errs or (tail and tail[-1][0] != "0"):
            probs.append(f"errors={len(errs)} tail={tail}")
        if vlog_13233:
            probs.append(f"vlog-13233={len(vlog_13233)}")
        if probs:
            failures.append((label, probs))
    return len(paths), failures


def grade_sim_log(path, expected_ver=None, require_expect_tag=False):
    """Grade a single QuestaSim simulation log against all strict gates."""
    txt = open(path, encoding="utf-8", errors="ignore").read()
    tname = infer_test_name(path)
    parts = txt.split("--- UVM Report Summary ---")
    body = parts[0]
    summary = parts[1] if len(parts) > 1 else ""
    probs = []

    if f"Running test {tname}" not in body:
        probs.append("MISSING_TEST_BANNER")
    if not summary:
        probs.append("MISSING_UVM_SUMMARY")
    if not re.search(r"# \*\* Note: \$finish", txt):
        probs.append("MISSING_FINISH")
    if "[PH_TIMEOUT]" in body or "[UVM_TIMEOUT]" in body or "Quit count reached!" in summary:
        probs.append("TIMEOUT_OR_MAXQUIT")

    # Protocol version check
    vers = re.findall(r"Selected protocol version:\s*(AXI[34])", body)
    locked = re.findall(r"Protocol locked to (AXI[34])", body)
    eff_ver = locked[-1] if locked else (vers[-1] if vers else None)
    if tname in FORCED_AXI3_TESTS:
        if eff_ver != "AXI3":
            probs.append(f"VER={eff_ver}!=AXI3")
    elif expected_ver and eff_ver != expected_ver:
        probs.append(f"VER={eff_ver}!={expected_ver}")

    # Strict UVM severity counts
    uvm = {}
    for sev in ("UVM_INFO", "UVM_WARNING", "UVM_ERROR", "UVM_FATAL"):
        m = re.search(rf"#\s*{sev}\s*:\s*(\d+)", summary)
        uvm[sev] = int(m.group(1)) if m else -1
    if uvm["UVM_ERROR"] != 0:
        probs.append(f"UVM_ERROR={uvm['UVM_ERROR']}")
    if uvm["UVM_FATAL"] != 0:
        probs.append(f"UVM_FATAL={uvm['UVM_FATAL']}")
    if uvm["UVM_WARNING"] != 0:
        if tname in PARTIAL_DROP_ALLOWED:
            warn_ids = set(re.findall(r"^#\s*UVM_WARNING\s+[^\[]*\[([^\]]+)\]", body, re.M))
            disallowed = warn_ids - {"REF_PARTIAL_DROP", "SCB_PARTIAL_DROP"}
            if disallowed or not warn_ids:
                probs.append(f"UNEXPECTED_WARN_IDS={sorted(warn_ids)}")
        else:
            warn_ids = re.findall(r"^#\s*UVM_WARNING\s+[^\[]*\[([^\]]+)\]", body, re.M)
            probs.append(f"UVM_WARNING={uvm['UVM_WARNING']}:{warn_ids[:5]}")

    # Strict Questa simulator errors/warnings check
    qtail = re.findall(r"^# Errors:\s*(\d+),\s*Warnings:\s*(\d+)", txt, re.M)
    if not qtail or qtail[-1][0] != "0":
        probs.append(f"VSIM_TAIL={qtail[-1] if qtail else None}")
    for code in ("vsim-16053", "vsim-3829", "vsim-8441"):
        cnt = len(re.findall(rf"\({code}\)", body))
        if cnt > 0:
            probs.append(f"{code}={cnt}")

    # Anti-vacuous Scoreboard / Ref Model checks
    m_pass = re.search(r"Total Verified \(PASS\):\s*(\d+)", body)
    m_fail = re.search(r"Total Errors\s+\(FAIL\):\s*(\d+)", body)
    scb_pass = int(m_pass.group(1)) if m_pass else None
    scb_fail = int(m_fail.group(1)) if m_fail else None
    if tname not in NO_SCB_TESTS:
        if "SCB_REPORT" not in body:
            probs.append("MISSING_SCB_REPORT")
        elif scb_fail != 0:
            probs.append(f"SCB_FAIL={scb_fail}")
        else:
            floor = MIN_PASS_FLOORS.get(tname, 1)
            if tname == "axi_param_width_128b_and_env_api_test" and "+EXPECT_128B=1" in txt:
                floor = 18
            if tname == "axi_base_test":
                if scb_pass != 0:
                    probs.append(f"BASE_SCB_PASS={scb_pass}!=0")
            elif scb_pass is None or scb_pass < floor:
                probs.append(f"SCB_PASS={scb_pass}<{floor}")
    if tname not in NO_REF_TESTS and "REF_REPORT" not in body:
        probs.append("MISSING_REF_REPORT")

    # Body-only ERR_CATCHER & per-test behavioral checks
    catcher_lines = re.findall(r"^[^\n]*\[ERR_CATCHER\][^\n]*", body, re.M)
    c_cnt = len(catcher_lines)
    if tname == "axi_seq_modes_and_strb_table_test":
        for cid in ("clamp_wrap_seq", "clamp_fixed_seq", "clamp_4kb_seq"):
            if not any(f"[{cid}]" in ln for ln in catcher_lines):
                probs.append(f"MISS_{cid}")
    elif tname == "axi_sva_violation_test" and c_cnt < 8:
        probs.append(f"ERR_CATCHER={c_cnt}<8")
    elif tname == "axi_sva_resp_handshake_err_test" and c_cnt < 14:
        probs.append(f"ERR_CATCHER={c_cnt}<14")
    elif tname == "axi_sva_illegal_size_burst_xz_test" and c_cnt < 24:
        probs.append(f"ERR_CATCHER={c_cnt}<24")
    elif tname == "axi_sva_resp_order_and_overrun_test":
        sva_c = sum(1 for ln in catcher_lines if "[AXI_SVA_ERR]" in ln)
        mon_c = sum(1 for ln in catcher_lines if "[monitor]" in ln)
        if sva_c < 22 or mon_c < 6:
            probs.append(f"ERR_CATCHER(sva={sva_c},mon={mon_c})")
    elif tname == "axi_orphan_fatality_test" and c_cnt < 6:
        probs.append(f"ERR_CATCHER={c_cnt}<6")
    elif tname == "axi_rd_exp_orphan_fatality_test" and c_cnt < 8:
        probs.append(f"ERR_CATCHER={c_cnt}<8")
    elif tname in ("axi_partial_drop_and_fifo_limit_test", "axi_stress_mid_reset_pipelined_test"):
        ref_c = sum(1 for ln in catcher_lines if "[REF_PARTIAL_DROP]" in ln)
        scb_c = sum(1 for ln in catcher_lines if "[SCB_PARTIAL_DROP]" in ln)
        if ref_c < 2 or scb_c < 2:
            probs.append(f"PARTIAL_CATCHER(ref={ref_c},scb={scb_c})")
    elif tname == "axi_slave_fifo_overflow_test" and c_cnt != 2:
        probs.append(f"ERR_CATCHER={c_cnt}!=2")
    elif tname == "axi_param_width_128b_and_env_api_test" and c_cnt < 4:
        probs.append(f"ERR_CATCHER={c_cnt}<4")
    elif tname == "axi_resp_latency_test" and "LATENCY_REPORT" not in body:
        probs.append("MISSING_LATENCY_REPORT")
    elif tname == "axi_ooo_interleave_test" and "OOO_REPORT" not in body:
        probs.append("MISSING_OOO_REPORT")

    if require_expect_tag and not re.search(r"\+EXPECT_\w+=1", body + parts[0]):
        pass  # vsim line is already in body[0]; kept for future strict variant checks

    return probs


def main():
    regress = load_regress_list()
    a4_dir, a3_dir, param_dir, comp_dirs = resolve_log_dirs()
    comp_cnt, comp_fails = check_compile_elaborate_logs(comp_dirs)
    print(f"Compile/Elaborate logs checked: {comp_cnt} | failures: {len(comp_fails)}")
    for fn, p in comp_fails:
        print(f"  [COMP/ELAB FAIL] {fn}: {p}")

    total_fails = len(comp_fails)
    for ldir, ver in ((a4_dir, "AXI4"), (a3_dir, "AXI3")):
        found = {}
        for p in glob.glob(os.path.join(ldir, "sim_*.log")):
            stem = os.path.basename(p)[4:-4]
            if any(stem.startswith(pref) for pref in VARIANT_PREFIXES):
                continue
            found[stem] = p
        missing = [t for t in regress if t not in found]
        fails = []
        for t in regress:
            if t in found:
                p = grade_sim_log(found[t], expected_ver=ver)
                if p:
                    fails.append((t, p))
        print(f"\n{os.path.basename(ldir)} ({ver}): {len(regress) - len(missing) - len(fails)}/{len(regress)} PASSED | missing={len(missing)} | fail={len(fails)}")
        if missing:
            print(f"  MISSING: {missing}")
        for t, p in fails:
            print(f"  [SIM FAIL] {t}: {p}")
        total_fails += len(missing) + len(fails)

    param_sims = sorted(
        p for p in glob.glob(os.path.join(param_dir, "sim_*.log"))
        if any(os.path.basename(p)[4:-4].startswith(pref) for pref in VARIANT_PREFIXES)
        or os.path.basename(param_dir) == "logs"
    )
    p_fails = []
    for p in param_sims:
        probs = grade_sim_log(p, expected_ver=None)
        if probs:
            p_fails.append((os.path.basename(p), probs))
    print(f"\n{os.path.basename(param_dir)} parameterized/500MHz sims: {len(param_sims) - len(p_fails)}/{len(param_sims)} PASSED | fail={len(p_fails)}")
    for fn, pr in p_fails:
        print(f"  [PARAM FAIL] {fn}: {pr}")
    total_fails += len(p_fails)

    expected_param_artifacts = [
        "compile_16b.log", "sim_16b_axi_param_width_16b_32a64d_test.log",
        "compile_32a_64d.log", "sim_32a_64d_axi_param_width_16b_32a64d_test.log",
        "compile_64b.log", "sim_64b_axi_param_width_64b_test.log",
        "compile_128b.log", "sim_128b_axi_param_width_128b_and_env_api_test.log",
        "compile_500mhz.log", "sim_500mhz_axi_stress_clock_boundary_test.log",
    ]
    missing_param = [f for f in expected_param_artifacts if not os.path.exists(os.path.join(param_dir, f))]
    if missing_param:
        print(f"Missing isolated param/500MHz artifacts in {os.path.basename(param_dir)}/: {missing_param}")
        total_fails += len(missing_param)

    sys.exit(1 if total_fails > 0 else 0)


if __name__ == "__main__":
    main()
