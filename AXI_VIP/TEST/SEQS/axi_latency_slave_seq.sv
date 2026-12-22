//------------------------------------------------------------------------------
// File        : axi_latency_slave_seq.sv
// Component   : axi_latency_slave_seq
// Package     : axi_test_pkg
// Role        : Reactive Slave Sequence: Response Latency Injection
// Author      : krishna.p
// Description : Subclass of axi_slave_base_seq overriding hook_bvalid_delay and
//               hook_rvalid_delay (FEAT_SLV_16) to inject multi-cycle BVALID
//               and per-beat RVALID latencies and track injected delay cycles.
//------------------------------------------------------------------------------

`ifndef AXI_LATENCY_SLAVE_SEQ_SV
`define AXI_LATENCY_SLAVE_SEQ_SV

class axi_latency_slave_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_base_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_latency_slave_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Latency telemetry counters
    int unsigned b_hook_calls   = 0;
    int unsigned b_delay_cycles = 0;
    int unsigned r_hook_calls   = 0;
    int unsigned r_delay_cycles = 0;

    function new(string name = "axi_latency_slave_seq");
        super.new(name);
    endfunction

    virtual function int unsigned hook_bvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        int unsigned d = $urandom_range(2, 6);
        b_hook_calls++;
        b_delay_cycles += d;
        return d;
    endfunction

    virtual function int unsigned hook_rvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req, int unsigned beat_idx);
        int unsigned d = $urandom_range(1, 4);
        r_hook_calls++;
        r_delay_cycles += d;
        return d;
    endfunction

endclass

`endif
