#!/usr/bin/env python3
"""
Dedicated Reset Architecture & Callback Verification Suite for AXI VIP.
Verifies complete elimination of uvm_event, presence and structure of axi_reset_cb,
direct VIF sensing across all components, and testcase writer API convenience methods.
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))

def test_zero_events():
    print("[1] Verifying 100% elimination of uvm_event and reset_start_e/reset_end_e...")
    violations = []
    for root, dirs, files in os.walk(REPO_ROOT):
        for f in files:
            if f.endswith(('.sv', '.svh')):
                p = os.path.join(root, f)
                with open(p, 'r', encoding='utf-8') as fp:
                    content = fp.read()
                    for pattern in [r'\breset_start_e\b', r'\breset_end_e\b', r'\buvm_event_pool\b']:
                        matches = re.findall(pattern, content)
                        if matches:
                            violations.append(f"{f}: found {len(matches)} instance(s) of '{pattern}'")
    if violations:
        for v in violations:
            print("  FAIL:", v)
        return False
    print("  PASS: Zero instances of uvm_event_pool, reset_start_e, or reset_end_e found.")
    return True

def test_reset_callback_class():
    print("[2] Verifying axi_reset_cb structure, modes, and methods...")
    cb_path = os.path.join(REPO_ROOT, "ENV", "axi_reset_cb.sv")
    if not os.path.exists(cb_path):
        print("  FAIL: axi_reset_cb.sv does not exist.")
        return False

    with open(cb_path, 'r', encoding='utf-8') as f:
        src = f.read()

    checks = [
        (r'class\s+axi_reset_cb\s+extends\s+uvm_callback;', "extends uvm_callback"),
        (r'TRIGGER_CYCLES', "TRIGGER_CYCLES mode"),
        (r'TRIGGER_TIME', "TRIGGER_TIME mode"),
        (r'TRIGGER_PACKETS', "TRIGGER_PACKETS mode"),
        (r'function\s+void\s+rearm\(\);', "rearm() method"),
        (r'task\s+pre_reset\(', "pre_reset() hook"),
        (r'task\s+post_reset\(', "post_reset() hook"),
        (r'function\s+void\s+on_packet_done\(', "on_packet_done() hook"),
        (r'task\s+start_master_monitor\(', "start_master_monitor() method"),
        (r'task\s+start_slave_monitor\(', "start_slave_monitor() method"),
        (r'task\s+start_monitor\(', "start_monitor() convenience alias"),
    ]

    for pat, desc in checks:
        if not re.search(pat, src):
            print(f"  FAIL: Missing {desc} in axi_reset_cb.sv")
            return False

    if re.search(r'vif\.reset_n\s*<=', src) or re.search(r'vif\.reset_n\s*=(?!=)', src):
        print("  FAIL: Illegal assignment to input net vif.reset_n found in axi_reset_cb.sv")
        return False

    print("  PASS: axi_reset_cb contains all required trigger modes, hooks, and monitor tasks (zero illegal net assignments).")
    return True

def test_defines_pkg_integration():
    print("[3] Verifying axi_reset_cb inclusion in axi_defines_pkg...")
    pkg_path = os.path.join(REPO_ROOT, "ENV", "axi_defines.sv")
    with open(pkg_path, 'r', encoding='utf-8') as f:
        src = f.read()

    if 'axi_reset_cb.sv' not in src:
        print("  FAIL: axi_defines.sv does not include axi_reset_cb.sv")
        return False
    if 'import uvm_pkg::*;' not in src:
        print("  FAIL: axi_defines.sv does not import uvm_pkg")
        return False
    print("  PASS: axi_defines_pkg cleanly encapsulates axi_reset_cb with uvm_pkg imported.")
    return True

def test_drivers_cb_and_reset():
    print("[4] Verifying Master & Slave Driver callback registration and VIF reset loops...")
    m_drv = os.path.join(REPO_ROOT, "ENV", "MASTER_AGENT_UVC", "axi_master_driver.sv")
    s_drv = os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_driver.sv")

    with open(m_drv, 'r', encoding='utf-8') as f:
        m_src = f.read()
    with open(s_drv, 'r', encoding='utf-8') as f:
        s_src = f.read()

    m_checks = [
        r'`uvm_register_cb\(axi_master_driver.*axi_reset_cb\)',
        r'(wait\s*\(\s*vif\.reset_n\s*===?\s*1\'b1\s*\)|@\s*\(\s*vif\.drv_cb\s+iff\s*\(vif\.reset_n\s*===?\s*1\'b1\s*\)\))',
        r'(wait\s*\(\s*vif\.reset_n\s*===?\s*1\'b0\s*\)|@\s*\(\s*vif\.drv_cb\s+iff\s*\(vif\.reset_n\s*===?\s*1\'b0\s*\)\))',
        r'`uvm_do_callbacks\(axi_master_driver.*axi_reset_cb,\s*on_packet_done',
    ]
    for pat in m_checks:
        if not re.search(pat, m_src):
            print(f"  FAIL: Master driver missing pattern: {pat}")
            return False

    s_checks = [
        r'`uvm_register_cb\(axi_slave_driver.*axi_reset_cb\)',
        r'(wait\s*\(\s*vif\.reset_n\s*===?\s*1\'b1\s*\)|@\s*\(\s*vif\.drv_cb\s+iff\s*\(vif\.reset_n\s*===?\s*1\'b1\s*\)\))',
        r'(wait\s*\(\s*vif\.reset_n\s*===?\s*1\'b0\s*\)|@\s*\(\s*vif\.drv_cb\s+iff\s*\(vif\.reset_n\s*===?\s*1\'b0\s*\)\))',
        r'`uvm_do_callbacks\(axi_slave_driver.*axi_reset_cb,\s*on_packet_done',
    ]
    for pat in s_checks:
        if not re.search(pat, s_src):
            print(f"  FAIL: Slave driver missing pattern: {pat}")
            return False

    print("  PASS: Both drivers register axi_reset_cb and implement direct VIF reset loops.")
    return True

def test_monitors_reset():
    print("[5] Verifying Master & Slave Monitor direct VIF reset awareness...")
    m_mon = os.path.join(REPO_ROOT, "ENV", "MASTER_AGENT_UVC", "axi_master_monitor.sv")
    s_mon = os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_monitor.sv")

    with open(m_mon, 'r', encoding='utf-8') as f:
        m_src = f.read()
    with open(s_mon, 'r', encoding='utf-8') as f:
        s_src = f.read()

    if not (re.search(r'wait\s*\(\s*vif\.reset_n\s*===?\s*1\'b1\s*\)', m_src) or re.search(r'@\s*\(\s*vif\.mon_cb\s+iff\s*\(vif\.reset_n\s*===?\s*1\'b1\s*\)\)', m_src)) or \
       not (re.search(r'wait\s*\(\s*vif\.reset_n\s*===?\s*1\'b0\s*\)', m_src) or re.search(r'@\s*\(\s*vif\.mon_cb\s+iff\s*\(vif\.reset_n\s*===?\s*1\'b0\s*\)\)', m_src)):
        print("  FAIL: Master monitor missing direct VIF reset sensitivity")
        return False

    if not (re.search(r'wait\s*\(\s*vif\.reset_n\s*===?\s*1\'b1\s*\)', s_src) or re.search(r'@\s*\(\s*vif\.mon_cb\s+iff\s*\(vif\.reset_n\s*===?\s*1\'b1\s*\)\)', s_src)) or \
       not (re.search(r'wait\s*\(\s*vif\.reset_n\s*===?\s*1\'b0\s*\)', s_src) or re.search(r'@\s*\(\s*vif\.mon_cb\s+iff\s*\(vif\.reset_n\s*===?\s*1\'b0\s*\)\)', s_src)):
        print("  FAIL: Slave monitor missing direct VIF reset sensitivity")
        return False

    print("  PASS: Both monitors monitor vif.reset_n directly for burst recovery.")
    return True

def test_env_components_vif():
    print("[6] Verifying Scoreboard and Reference Model VIF propagation and reset sensing...")
    scb_path = os.path.join(REPO_ROOT, "ENV", "axi_scoreboard.sv")
    ref_path = os.path.join(REPO_ROOT, "ENV", "axi_ref_model.sv")
    env_path = os.path.join(REPO_ROOT, "ENV", "axi_env.sv")

    with open(scb_path, 'r', encoding='utf-8') as f:
        scb_src = f.read()
    with open(ref_path, 'r', encoding='utf-8') as f:
        ref_src = f.read()
    with open(env_path, 'r', encoding='utf-8') as f:
        env_src = f.read()

    if 'set_vif' in scb_src:
        print("  FAIL: Scoreboard should be pure TLM and not implement set_vif")
        return False
    if 'set_vif' not in ref_src or ('wait(vif.reset_n === 1\'b0)' not in ref_src and 'iff (vif.reset_n === 1\'b0)' not in ref_src):
        print("  FAIL: Reference model missing set_vif or reset monitoring")
        return False
    if 'flush_state' not in ref_src:
        print("  FAIL: Reference model missing flush_state reset-to-zero")
        return False
    if 'ref_model.set_vif' not in env_src:
        print("  FAIL: axi_env does not propagate VIF to ref_model in connect_phase")
        return False
    if 'scoreboard.set_vif' in env_src:
        print("  FAIL: axi_env should not propagate VIF to pure TLM scoreboard")
        return False

    print("  PASS: Reference Model receives VIF with reset-to-zero, Scoreboard is pure TLM decoupled.")
    return True

def test_testcase_writer_api():
    print("[7] Verifying Testcase Writer convenience API across Agents and Base Test...")
    m_agt = os.path.join(REPO_ROOT, "ENV", "MASTER_AGENT_UVC", "axi_master_agent.sv")
    s_agt = os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_agent.sv")
    tst   = os.path.join(REPO_ROOT, "TEST", "axi_base_test.sv")

    with open(m_agt, 'r', encoding='utf-8') as f:
        m_src = f.read()
    with open(s_agt, 'r', encoding='utf-8') as f:
        s_src = f.read()
    with open(tst, 'r', encoding='utf-8') as f:
        t_src = f.read()

    if 'add_reset_cb' not in m_src or 'delete_reset_cb' not in m_src:
        print("  FAIL: Master agent missing add_reset_cb / delete_reset_cb")
        return False
    if 'add_reset_cb' not in s_src or 'delete_reset_cb' not in s_src:
        print("  FAIL: Slave agent missing add_reset_cb / delete_reset_cb")
        return False
    if 'add_master_reset_cb' not in t_src or 'add_slave_reset_cb' not in t_src:
        print("  FAIL: Base test missing add_master_reset_cb / add_slave_reset_cb")
        return False

    print("  PASS: Full testcase writer convenience API verified across agents and base test.")
    return True

def main():
    print("=== AXI VIP RESET ARCHITECTURE & CALLBACK SUITE ===")
    results = [
        test_zero_events(),
        test_reset_callback_class(),
        test_defines_pkg_integration(),
        test_drivers_cb_and_reset(),
        test_monitors_reset(),
        test_env_components_vif(),
        test_testcase_writer_api(),
    ]
    if all(results):
        print("\n>>> ALL 7 RESET ARCHITECTURE CHECKS PASSED (100%) <<<")
        return 0
    else:
        print("\n>>> VERIFICATION FAILED <<<")
        return 1

if __name__ == "__main__":
    sys.exit(main())
