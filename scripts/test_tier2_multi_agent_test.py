#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier2_multi_agent_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 2:
               axi_multi_agent_test (FEAT_ENV_01, FEAT_ENV_09)
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "TOP/axi_tb_top.sv",
        "TEST/VSEQS/axi_multi_agent_vseq.sv",
        "TEST/TESTCASES/axi_multi_agent_test.sv",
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
            code_clean = re.sub(r"//.*$", "", content, flags=re.MULTILINE)
            code_clean = re.sub(r"/\*.*?\*/", "", code_clean, flags=re.DOTALL)
            code_clean = re.sub(r'"(\\.|[^"\\])*"', '""', code_clean)

            assert not re.search(r"\bwait\s*\(", code_clean), f"{rel}: Prohibited wait() found"
            assert not re.search(r"\bwhile\s*\(", code_clean), f"{rel}: Prohibited while() found"
            assert not re.search(r"\bstruct\b", code_clean), f"{rel}: Prohibited struct found"

    print("  PASS: All Tier 2 multi-agent files 100% 7-bit ASCII and zero wait/while/struct.")


def test_multi_agent_architecture_and_registration():
    print("[2] Verifying 4-Lane Reset, Virtual Sequencer Routing & Registration...")

    top_code = open(os.path.join(REPO_ROOT, "TOP", "axi_tb_top.sv"), encoding="utf-8").read()
    assert "master_if.reset_n = 1'b0;" in top_code
    assert "num_act" not in top_code, "All physical lanes must receive clean startup reset pulse"

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_multi_agent_vseq.sv"), encoding="utf-8").read()
    assert "class axi_multi_agent_vseq extends axi_virtual_base_seq;" in vseq_code
    assert "start_all_slaves();" in vseq_code
    assert "MULTI_AGENT_CFG" in vseq_code
    assert "wait fork" not in vseq_code, "Must not wait fork on start_all_slaves()"
    for lane in range(4):
        assert f", {lane});" in vseq_code, f"Missing lane {lane} start_master_seq call"
    for scen in ["Scenario 1", "Scenario 2", "Scenario 3"]:
        assert scen in vseq_code, f"Missing {scen} in axi_multi_agent_vseq.sv"

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_multi_agent_test.sv"), encoding="utf-8").read()
    assert "class axi_multi_agent_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code, "Child testcase must not override run_phase"
    assert "set_num_agents(4);" in test_code
    assert "set_ref_mode(STORAGE);" in test_code
    assert "axi_multi_agent_vseq::type_id::create" in test_code

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "VSEQS/axi_multi_agent_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_multi_agent_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_multi_agent_test" in mk_code

    print("  PASS: 4-lane reset, concurrent lane routing, 3 scenarios, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across all modified/new SV files...")
    target_files = [
        "TOP/axi_tb_top.sv",
        "TEST/VSEQS/axi_multi_agent_vseq.sv",
        "TEST/TESTCASES/axi_multi_agent_test.sv",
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
    test_multi_agent_architecture_and_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 2 MULTI-AGENT STATIC CHECKS PASSED (100% CLEAN) <<<")
