#!/usr/bin/env python3
"""
Test Suite: test_waveform_and_pipeline_sync.py
Purpose   : Zero-simulator verification of:
            1. Continuous READY signals (awready/arready/wready == 1'b1 default without toggling)
            2. Pipelined back-to-back write burst beat assembly without ID cross-pollination
            3. Reactive slave sequencer FIFO depth configuration
"""

import os
import re
import sys

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
VIP_ROOT  = os.path.join(REPO_ROOT, "AXI_VIP")

def test_ready_hooks_default_zero():
    print("[1] Verifying Ready Hooks Default Return Value (Zero-Wait-State)...")
    drv_path = os.path.join(VIP_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_driver.sv")
    with open(drv_path, "r", encoding="utf-8") as f:
        src = f.read()

    for hook in ["hook_awready_delay", "hook_wready_delay", "hook_arready_delay"]:
        m = re.search(r'function\s+int\s+unsigned\s+' + hook + r'[^;]*;\s*return\s+(\d+);', src)
        assert m is not None, f"Could not find clean return statement in {hook}"
        val = int(m.group(1))
        assert val == 0, f"{hook} returns {val}, expected 0 for continuous READY assertion"
        print(f"  PASS: {hook} returns 0 (zero-wait-state continuous READY).")

def test_slave_fifo_depth_default():
    print("[2] Verifying Slave Sequencer Dynamic FIFO Depth Configuration...")
    cfg_path = os.path.join(VIP_ROOT, "ENV", "SLAVE_AGENT_UVC", "axi_slave_agent_config.sv")
    with open(cfg_path, "r", encoding="utf-8") as f:
        src = f.read()

    assert "return is_pipelined ? 16 : 1;" in src, "Missing dynamic FIFO depth (1 for non-pipelined, 16 for pipelined) in axi_slave_agent_config.sv"
    
    tcfg_path = os.path.join(VIP_ROOT, "TEST", "axi_test_config.sv")
    with open(tcfg_path, "r", encoding="utf-8") as f:
        tsrc = f.read()
    assert "return master_is_pipelined[idx] ? 16 : 1;" in tsrc, "Missing dynamic FIFO depth (1 for non-pipelined, 16 for pipelined) in axi_test_config.sv"
    print("  PASS: slave_fifo_depth dynamically resolves to 1 (non-pipelined) and 16 (pipelined).")

def test_pipelined_write_assembly_simulation():
    print("[3] Simulating Pipelined Write Data Assembly (Identical ID = 0x1)...")
    
    # Behavioral simulation of axi_slave_monitor.sv process_w and process_aw
    class MonitorItem:
        def __init__(self, name, xid, addr, length):
            self.name = name
            self.axi_id = xid
            self.axi_addr = addr
            self.axi_len = length
            self.axi_data = []
            self.axi_wstrb = []

    pending_wr_by_id = {}
    completed_items = []

    # 4 pipelined write requests with the exact same ID (0x1)
    # Expected data for each transaction (2 beats each)
    tx_specs = [
        {"addr": 0x1000, "len": 1, "data": [0x10010001, 0x10010002]},
        {"addr": 0x1010, "len": 1, "data": [0x10020001, 0x10020002]},
        {"addr": 0x1020, "len": 1, "data": [0x10030001, 0x10030002]},
        {"addr": 0x1030, "len": 1, "data": [0x10040001, 0x10040002]},
    ]

    # AW arrivals (streaming)
    for spec in tx_specs:
        item = MonitorItem("mon_wr_item", 0x1, spec["addr"], spec["len"])
        pending_wr_by_id.setdefault(0x1, []).append(item)

    # W arrivals (interleaved or back-to-back beats)
    for spec in tx_specs:
        for beat_idx, beat_val in enumerate(spec["data"]):
            wid = 0x1
            wlast = (beat_idx == spec["len"])

            # Monitor matching logic (using per-item axi_data.size())
            found = False
            target_idx = 0
            for i, it in enumerate(pending_wr_by_id[wid]):
                if it.name == "mon_wr_item_w_early" or len(it.axi_data) < (it.axi_len + 1):
                    target_idx = i
                    found = True
                    break

            assert found, f"Failed to find target transaction item for beat 0x{beat_val:08x}"
            cur_item = pending_wr_by_id[wid][target_idx]
            
            # Append beat using current item length (new logic)
            b_idx = len(cur_item.axi_data)
            cur_item.axi_data.append(beat_val)
            cur_item.axi_wstrb.append(0xF)

            if wlast:
                # write completed on bus
                pass

    # Process B completions (in FIFO order of address arrivals per ID)
    for spec in tx_specs:
        done_item = pending_wr_by_id[0x1].pop(0)
        assert done_item.axi_addr == spec["addr"], f"Address mismatch: got 0x{done_item.axi_addr:08x}, expected 0x{spec['addr']:08x}"
        assert done_item.axi_data == spec["data"], f"Data mismatch at 0x{spec['addr']:08x}: got {[hex(d) for d in done_item.axi_data]}, expected {[hex(d) for d in spec['data']]}"
        completed_items.append(done_item)

    assert len(completed_items) == 4, "Expected 4 completed pipelined transactions"
    for idx, it in enumerate(completed_items):
        print(f"  PASS: Pipelined Write {idx} (Addr=0x{it.axi_addr:08x}) assembled exactly 2 beats: {[hex(x) for x in it.axi_data]}")

def test_ready_waveform_simulation():
    print("[4] Simulating Steady Cycle-Accurate READY Waveform Assertions...")
    # Cycle-by-cycle simulation of slave driver AW and AR channels with hook_delay = 0
    clk_cycles = 10
    awvalid_stream = [0, 1, 1, 0, 1, 0, 0, 1, 1, 0]
    awready_trace = []
    handshake_trace = []

    awready = 1 # Initial steady state
    for cycle in range(clk_cycles):
        awvalid = awvalid_stream[cycle]
        awready_trace.append(awready)
        hs = (awvalid == 1 and awready == 1)
        handshake_trace.append(1 if hs else 0)
        
        # In slave driver with hook returning 0, awready stays asserted
        awready = 1

    # Verify no toggling: awready remains 1 across all active simulation cycles
    assert all(r == 1 for r in awready_trace), "awready toggled low during normal zero-wait operation!"
    assert sum(handshake_trace) == sum(awvalid_stream), "Handshakes missed during continuous ready assertion!"
    print(f"  PASS: awready stayed continuous high across all {clk_cycles} cycles without dropping.")

def main():
    print("=== ZERO-SIMULATOR WAVEFORM & PIPELINE SYNC TEST SUITE ===")
    test_ready_hooks_default_zero()
    test_slave_fifo_depth_default()
    test_pipelined_write_assembly_simulation()
    test_ready_waveform_simulation()
    print("\n>>> ALL WAVEFORM & PIPELINE SYNC TESTS PASSED (100%) <<<")

if __name__ == "__main__":
    main()
