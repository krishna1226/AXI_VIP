//------------------------------------------------------------------------------
// File        : axi_resp_latency_vseq.sv
// Component   : axi_resp_latency_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Slave Response Latency Verification
// Author      : krishna.p
// Description : Virtual sequence exercising multi-cycle BVALID and per-beat
//               RVALID response latencies (FEAT_SLV_16) via axi_latency_slave_seq
//               across writes, reads, full-duplex concurrency, and 16-beat bursts.
//------------------------------------------------------------------------------

`ifndef AXI_RESP_LATENCY_VSEQ_SV
`define AXI_RESP_LATENCY_VSEQ_SV

class axi_resp_latency_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_resp_latency_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_resp_latency_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_resp_latency_vseq
    // Description : Exercising multi-cycle BVALID and per-beat RVALID
    //               response latencies (FEAT_SLV_16) via
    //               axi_latency_slave_seq across writes, reads, full-duplex
    //               concurrency, and 16-beat bursts.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_latency_slave_seq#()    lat_seq;
        axi_pipelined_stream_seq#() pipe_seq;
        axi_pipelined_stream_seq#() wr_duplex_seq;
        axi_pipelined_stream_seq#() rd_duplex_seq;

        `uvm_info(get_name(), $sformatf("=== Starting Slave Response Latency Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        // Launch custom latency-injecting reactive slave responder on lane 0
        lat_seq = axi_latency_slave_seq#()::type_id::create("lat_slave_seq_0");
        void'(lat_seq.randomize());
        fork
            start_slave_seq(lat_seq, 0);
        join_none

        //--------------------------------------------------------------------
        // Scenario 1  : Write BVALID Latency
        // Config      : 8 pipelined writes x 4 beats, 2-6 cycle BVALID delay
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: Pipelined Write BVALID Latency (8 txns) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen1_lat_wr");
        pipe_seq.seq_addr    = 32'h0000_1000;
        pipe_seq.addr_stride = 32'h0000_0040;
        pipe_seq.seq_len     = 3;
        pipe_seq.seq_size    = 2;
        pipe_seq.base_id     = 4'h0;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 8;
        pipe_seq.seq_mode    = SEQ_WRITE;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 2  : Read RVALID Per-Beat Latency Bubbles
        // Config      : 8 pipelined reads x 4 beats, 1-4 cycle beat delay
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: Pipelined Read RVALID Beat Latency (8 txns) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen2_lat_rd");
        pipe_seq.seq_addr    = 32'h0000_1000;
        pipe_seq.addr_stride = 32'h0000_0040;
        pipe_seq.seq_len     = 3;
        pipe_seq.seq_size    = 2;
        pipe_seq.base_id     = 4'h0;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 8;
        pipe_seq.seq_mode    = SEQ_READ;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 3  : Full-Duplex Concurrent BVALID + RVALID Latencies
        // Config      : 8 WR + 8 RD
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: Full-Duplex Concurrent Response Latency (8 WR + 8 RD) ---",
                                        target_version.name()), UVM_LOW)
        wr_duplex_seq = axi_pipelined_stream_seq#()::type_id::create("scen3_lat_duplex_wr");
        wr_duplex_seq.seq_addr    = 32'h0000_2000;
        wr_duplex_seq.addr_stride = 32'h0000_0040;
        wr_duplex_seq.seq_len     = 3;
        wr_duplex_seq.seq_size    = 2;
        wr_duplex_seq.base_id     = 4'h4;
        wr_duplex_seq.rotate_ids  = 1'b1;
        wr_duplex_seq.num_trans   = 8;
        wr_duplex_seq.seq_mode    = SEQ_WRITE;
        wr_duplex_seq.seq_version = target_version;

        rd_duplex_seq = axi_pipelined_stream_seq#()::type_id::create("scen3_lat_duplex_rd");
        rd_duplex_seq.seq_addr    = 32'h0000_1000;
        rd_duplex_seq.addr_stride = 32'h0000_0040;
        rd_duplex_seq.seq_len     = 3;
        rd_duplex_seq.seq_size    = 2;
        rd_duplex_seq.base_id     = 4'h8;
        rd_duplex_seq.rotate_ids  = 1'b1;
        rd_duplex_seq.num_trans   = 8;
        rd_duplex_seq.seq_mode    = SEQ_READ;
        rd_duplex_seq.seq_version = target_version;

        fork
            start_master_seq(wr_duplex_seq, 0);
            start_master_seq(rd_duplex_seq, 0);
        join

        //--------------------------------------------------------------------
        // Scenario 4  : Extended 16-Beat Burst Response Latency (4 pairs)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: Extended 16-Beat Burst Response Latency (4 pairs) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen4_lat_long");
        pipe_seq.seq_addr    = 32'h0000_3000;
        pipe_seq.addr_stride = 32'h0000_0100;
        pipe_seq.seq_len     = 15;
        pipe_seq.seq_size    = 2;
        pipe_seq.base_id     = 4'hC;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 4;
        pipe_seq.seq_mode    = SEQ_PAIRS;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        if (lat_seq.b_hook_calls == 0 || lat_seq.b_delay_cycles == 0 ||
            lat_seq.r_hook_calls == 0 || lat_seq.r_delay_cycles == 0) begin
            `uvm_error("LAT_NO_DELAY", $sformatf(
                "Zero response latency injected: b_calls=%0d b_cycles=%0d r_calls=%0d r_cycles=%0d",
                lat_seq.b_hook_calls, lat_seq.b_delay_cycles, lat_seq.r_hook_calls, lat_seq.r_delay_cycles))
        end else begin
            `uvm_info("LATENCY_REPORT", $sformatf(
                "Injected response delays -> BVALID: %0d calls (%0d cycles) | RVALID: %0d beats (%0d cycles)",
                lat_seq.b_hook_calls, lat_seq.b_delay_cycles, lat_seq.r_hook_calls, lat_seq.r_delay_cycles), UVM_LOW)
        end

        `uvm_info(get_name(), "=== Slave Response Latency Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
