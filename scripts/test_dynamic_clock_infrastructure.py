#!/usr/bin/env python3
"""
------------------------------------------------------------------------------
Script       : test_dynamic_clock_infrastructure.py
Purpose      : Static verification for dynamic clock, cycle-accurate reset,
               proportional drain & UVM watchdog scaling, and CLI > Testcase >
               Default precedence across AXI_VIP.
------------------------------------------------------------------------------
"""

import os
import re

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "AXI_VIP"))


def test_golden_rules_and_ascii():
    print("[1] Checking Golden Rules & 7-bit ASCII across modified timing files...")
    rel_files = [
        "ENV/axi_defines.svh",
        "ENV/axi_defines.sv",
        "ENV/axi_reset_cb.sv",
        "ENV/MASTER_AGENT_UVC/axi_master_driver.sv",
        "TOP/axi_tb_top.sv",
        "TEST/axi_reset_matrix_master_driver.sv",
        "TEST/axi_test_config.sv",
        "TEST/axi_base_test.sv",
        "TEST/VSEQS/axi_stress_reset_matrix_vseq.sv",
        "TEST/VSEQS/axi_stress_clock_boundary_vseq.sv",
        "TEST/TESTCASES/axi_stress_clock_boundary_test.sv",
        "SIM/makefile",
    ]

    for rel in rel_files:
        fpath = os.path.join(REPO_ROOT, rel.replace("/", os.sep))
        assert os.path.exists(fpath), f"Missing file: {rel}"
        content = open(fpath, "r", encoding="utf-8").read()

        for i, line in enumerate(content.splitlines(), start=1):
            for ch in line:
                assert ord(ch) <= 127, f"{rel}:{i}: Non-ASCII char {ch!r}"

        if rel.endswith(".sv"):
            lines = content.splitlines()
            assert lines[0].startswith("//--"), f"{rel}: Missing top '//--' header"
            clean = re.sub(r"//.*$", "", content, flags=re.MULTILINE)
            clean = re.sub(r"/\*.*?\*/", "", clean, flags=re.DOTALL)
            clean = re.sub(r'"(\\.|[^"\\])*"', '""', clean)
            assert not re.search(r"\bwait\s*\(", clean), f"{rel}: Prohibited wait() found"
            assert not re.search(r"\bwhile\s*\(", clean), f"{rel}: Prohibited while() found"
            assert not re.search(r"\bstruct\b", clean), f"{rel}: Prohibited struct found"
            assert len(re.findall(r"\bbegin\b", clean)) == len(re.findall(r"\bend\b", clean)), f"{rel}: begin/end mismatch"
            for op_ch, cl_ch in [("(", ")"), ("[", "]"), ("{", "}")]:
                assert clean.count(op_ch) == clean.count(cl_ch), f"{rel}: {op_ch}/{cl_ch} mismatch"

    print("  PASS: All 12 timing files clean (7-bit ASCII, 0 wait/while/struct, balanced).")


def test_dynamic_clock_semantics():
    print("[2] Verifying Precedence, Cycle Reset, Drain/Timeout Scaling & Guardrails...")

    base_code = open(os.path.join(REPO_ROOT, "TEST", "axi_base_test.sv"), encoding="utf-8").read()
    assert "CLK_HALF_PERIOD_NS=%f" in base_code
    assert "CLK_PERIOD_NS=%f" in base_code
    assert "CLK_FREQ_MHZ=%f" in base_code
    assert "RESET_CYCLES=%0d" in base_code
    assert "DRAIN_CYCLES=%0d" in base_code
    assert "DRAIN_NS=%f" in base_code
    assert "0.005ns" in base_code
    assert "uvm_top.set_timeout(scaled_to, 1)" in base_code
    assert "-> axi_defines_pkg::tb_timing_ready_ev" in base_code
    assert "TIMING_CFG" in base_code

    top_code = open(os.path.join(REPO_ROOT, "TOP", "axi_tb_top.sv"), encoding="utf-8").read()
    assert "if (!tb_timing_ready) @(tb_timing_ready_ev);" in top_code
    assert "forever #(rt_clk_half_period) clk = ~clk;" in top_code
    assert "repeat (rt_reset_cycles) @(posedge clk);" in top_code

    rcb_code = open(os.path.join(REPO_ROOT, "ENV", "axi_reset_cb.sv"), encoding="utf-8").read()
    assert "get_effective_target_time" in rcb_code
    assert "get_effective_duration_time" in rcb_code

    mk_code = open(os.path.join(REPO_ROOT, "SIM", "makefile"), encoding="utf-8").read()
    for var in ["CLK_PERIOD_NS", "CLK_HALF_PERIOD_NS", "CLK_FREQ_MHZ", "RESET_CYCLES", "DRAIN_CYCLES", "DRAIN_NS"]:
        assert f"+{var}=$({var})" in mk_code, f"Missing {var} in makefile"

    print("  PASS: Precedence, cycle reset, drain/timeout scaling & guardrails verified.")


if __name__ == "__main__":
    test_golden_rules_and_ascii()
    test_dynamic_clock_semantics()
    print("\nALL DYNAMIC CLOCK INFRASTRUCTURE CHECKS PASSED!")
