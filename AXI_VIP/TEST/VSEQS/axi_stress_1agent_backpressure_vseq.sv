//------------------------------------------------------------------------------
// File        : axi_stress_1agent_backpressure_vseq.sv
// Component   : axi_stress_1agent_backpressure_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 6.6 Dual-Sided Master+Slave Backpressure
// Author      : krishna.p
// Description : Drives high-concurrency mixed INCR/WRAP/FIXED and narrow/sparse
//               traffic in STORAGE mode under simultaneous master BREADY/RREADY
//               backpressure, slave AWREADY/WREADY/ARREADY stalls, and BVALID/
//               RVALID response latencies.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_1AGENT_BACKPRESSURE_VSEQ_SV
`define AXI_STRESS_1AGENT_BACKPRESSURE_VSEQ_SV

class axi_stress_1agent_backpressure_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_stress_1agent_backpressure_vseq)

    axi_version_e target_version = AXI4;
    int unsigned  total_tx       = 0;

    function new(string name = "axi_stress_1agent_backpressure_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_stress_1agent_backpressure_vseq
    // Description : Drives high-concurrency mixed INCR/WRAP/FIXED and
    //               narrow/sparse traffic in STORAGE mode under simultaneous
    //               master BREADY/RREADY backpressure, slave
    //               AWREADY/WREADY/ARREADY stalls, and BVALID/ RVALID
    //               response latencies.
    // Knobs       : target_version=AXI4, total_tx=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_latency_slave_seq_t      slv_seq;
        axi_random_concurrency_seq_t conc_seq;
        axi_burst_wrap_seq_t         wrap_seq;
        axi_burst_fixed_seq_t        fix_seq;
        slv_seq = axi_latency_slave_seq_t::type_id::create("bp_lat_slv_seq");
        fork
            start_slave_seq(slv_seq, 0);
        join_none

        // Concurrent pipelined random writes and reads
        conc_seq = axi_random_concurrency_seq_t::type_id::create("bp_conc_seq");
        conc_seq.num_trans   = 32;
        conc_seq.seq_version = target_version;
        start_master_seq(conc_seq, 0);
        total_tx += conc_seq.num_trans;

        // Mixed WRAP and FIXED write/read pairs under full dual-side stalls
        wrap_seq = axi_burst_wrap_seq_t::type_id::create("bp_wrap_seq");
        wrap_seq.seq_addr      = 32'h0000_5000;
        wrap_seq.seq_len       = 3;
        wrap_seq.seq_strb_mode = STRB_EXACT;
        start_master_seq(wrap_seq, 0);
        total_tx += 2;

        fix_seq = axi_burst_fixed_seq_t::type_id::create("bp_fix_seq");
        fix_seq.seq_addr      = 32'h0000_5100;
        fix_seq.seq_len       = 3;
        fix_seq.seq_strb_mode = STRB_SPARSE;
        start_master_seq(fix_seq, 0);
        total_tx += 2;

        `uvm_info(get_name(), $sformatf("Tier 6.6 completed (%s): total_tx=%0d",
                                        target_version.name(), total_tx), UVM_LOW)
    endtask

endclass

`endif
