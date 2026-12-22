#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_tier2_resp_latency_test.py
Purpose      : End-to-End Zero-Simulator Verification Suite for Tier 2:
               axi_resp_latency_test (FEAT_SLV_16)
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_hygiene_and_golden_rules():
    print("[1] Verifying Code Hygiene, 7-bit ASCII & Golden Rules...")
    target_files = [
        "ENV/SLAVE_AGENT_UVC/axi_slave_item_base.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_base_seq.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_driver.sv",
        "TEST/SEQS/axi_latency_slave_seq.sv",
        "TEST/VSEQS/axi_resp_latency_vseq.sv",
        "TEST/TESTCASES/axi_resp_latency_test.sv",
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

    print("  PASS: All Tier 2 response latency files 100% 7-bit ASCII and zero wait/while/struct.")


def test_latency_wiring_and_registration():
    print("[2] Verifying End-to-End BVALID/RVALID Latency Wiring & Registration...")

    item_code = open(os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_item_base.sv"), encoding="utf-8").read()
    assert "int unsigned                         bvalid_delay;" in item_code
    assert "int unsigned                         rvalid_delay[];" in item_code
    assert "this.bvalid_delay     = rhs_.bvalid_delay;" in item_code
    assert "this.rvalid_delay     = rhs_.rvalid_delay;" in item_code

    bseq_code = open(os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_base_seq.sv"), encoding="utf-8").read()
    assert "rsp.rvalid_delay[b] = hook_rvalid_delay(req, b);" in bseq_code
    assert "wr_rsp.bvalid_delay = hook_bvalid_delay(wr_req);" in bseq_code

    drv_code = open(os.path.join(REPO_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_driver.sv"), encoding="utf-8").read()
    assert "cur_item.bvalid_delay > 0" in drv_code
    assert "cur_item.rvalid_delay[b_idx] > 0" in drv_code
    assert "vif.drv_cb.rvalid <= 1'b0;" in drv_code

    lseq_code = open(os.path.join(REPO_ROOT, "TEST", "SEQS", "axi_latency_slave_seq.sv"), encoding="utf-8").read()
    assert "extends axi_slave_base_seq#" in lseq_code
    assert "hook_bvalid_delay" in lseq_code and "hook_rvalid_delay" in lseq_code

    vseq_code = open(os.path.join(REPO_ROOT, "TEST", "VSEQS", "axi_resp_latency_vseq.sv"), encoding="utf-8").read()
    assert "class axi_resp_latency_vseq extends axi_virtual_base_seq;" in vseq_code
    assert "start_slave_seq(lat_seq, 0);" in vseq_code
    assert "LAT_NO_DELAY" in vseq_code and "LATENCY_REPORT" in vseq_code
    for scen in ["Scenario 1", "Scenario 2", "Scenario 3", "Scenario 4"]:
        assert scen in vseq_code, f"Missing {scen} in axi_resp_latency_vseq.sv"

    test_code = open(os.path.join(REPO_ROOT, "TEST", "TESTCASES", "axi_resp_latency_test.sv"), encoding="utf-8").read()
    assert "class axi_resp_latency_test extends axi_base_test;" in test_code
    assert "run_phase" not in test_code, "Child testcase must not override run_phase"
    assert "set_ref_mode(STORAGE);" in test_code
    assert "axi_resp_latency_vseq::type_id::create" in test_code

    pkg_code = open(os.path.join(REPO_ROOT, "TEST", "axi_test_pkg.sv"), encoding="utf-8").read()
    assert '`include "SEQS/axi_latency_slave_seq.sv"' in pkg_code
    assert '`include "VSEQS/axi_resp_latency_vseq.sv"' in pkg_code
    assert '`include "TESTCASES/axi_resp_latency_test.sv"' in pkg_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    assert "axi_resp_latency_test" in mk_code

    print("  PASS: Response latency hook wiring, 4 scenarios, and registration verified.")


def test_delimiter_balance():
    print("[3] Verifying Delimiter Balance across all modified/new SV files...")
    target_files = [
        "ENV/SLAVE_AGENT_UVC/axi_slave_item_base.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_base_seq.sv",
        "ENV/SLAVE_AGENT_UVC/axi_slave_driver.sv",
        "TEST/SEQS/axi_latency_slave_seq.sv",
        "TEST/VSEQS/axi_resp_latency_vseq.sv",
        "TEST/TESTCASES/axi_resp_latency_test.sv",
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
    test_latency_wiring_and_registration()
    test_delimiter_balance()
    print("\n>>> ALL TIER 2 RESPONSE LATENCY STATIC CHECKS PASSED (100% CLEAN) <<<")
