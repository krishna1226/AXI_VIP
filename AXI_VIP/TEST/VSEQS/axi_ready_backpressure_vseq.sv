//------------------------------------------------------------------------------
// File        : axi_ready_backpressure_vseq.sv
// Component   : axi_ready_backpressure_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Slave Ready Backpressure Verification
// Author      : krishna.p
// Description : Virtual sequence exercising pipelined back-to-back writes,
//               reads, full-duplex concurrent traffic, and 16-beat bursts under
//               randomized AWREADY/WREADY/ARREADY slave wait states (FEAT_SLV_17).
//------------------------------------------------------------------------------

`ifndef AXI_READY_BACKPRESSURE_VSEQ_SV
`define AXI_READY_BACKPRESSURE_VSEQ_SV

class axi_ready_backpressure_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_ready_backpressure_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_ready_backpressure_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_ready_backpressure_vseq
    // Description : Exercising pipelined back-to-back writes, reads,
    //               full-duplex concurrent traffic, and 16-beat bursts under
    //               randomized AWREADY/WREADY/ARREADY slave wait states
    //               (FEAT_SLV_17).
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_pipelined_stream_seq#() pipe_seq;
        axi_pipelined_stream_seq#() wr_duplex_seq;
        axi_pipelined_stream_seq#() rd_duplex_seq;

        `uvm_info(get_name(), $sformatf("=== Starting Slave Ready Backpressure Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Pipelined Write Backpressure
        // Config      : 10 txns x 4 beats -> AWREADY + WREADY stalls
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: Pipelined Write Backpressure (10 txns) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen1_bp_wr");
        pipe_seq.seq_addr    = 32'h0000_1000;
        pipe_seq.addr_stride = 32'h0000_0040;
        pipe_seq.seq_len     = 3;
        pipe_seq.seq_size    = 2;
        pipe_seq.base_id     = 4'h0;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 10;
        pipe_seq.seq_mode    = SEQ_WRITE;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 2  : Pipelined Read Backpressure
        // Config      : 10 txns x 4 beats -> ARREADY stalls
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: Pipelined Read Backpressure (10 txns) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen2_bp_rd");
        pipe_seq.seq_addr    = 32'h0000_1000;
        pipe_seq.addr_stride = 32'h0000_0040;
        pipe_seq.seq_len     = 3;
        pipe_seq.seq_size    = 2;
        pipe_seq.base_id     = 4'h0;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 10;
        pipe_seq.seq_mode    = SEQ_READ;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 3  : Full-Duplex Concurrent Write + Read Under
        //               Simultaneous Backpressure
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: Full-Duplex Concurrent Backpressure (8 WR + 8 RD) ---",
                                        target_version.name()), UVM_LOW)
        wr_duplex_seq = axi_pipelined_stream_seq#()::type_id::create("scen3_bp_duplex_wr");
        wr_duplex_seq.seq_addr    = 32'h0000_2000;
        wr_duplex_seq.addr_stride = 32'h0000_0040;
        wr_duplex_seq.seq_len     = 3;
        wr_duplex_seq.seq_size    = 2;
        wr_duplex_seq.base_id     = 4'h4;
        wr_duplex_seq.rotate_ids  = 1'b1;
        wr_duplex_seq.num_trans   = 8;
        wr_duplex_seq.seq_mode    = SEQ_WRITE;
        wr_duplex_seq.seq_version = target_version;

        rd_duplex_seq = axi_pipelined_stream_seq#()::type_id::create("scen3_bp_duplex_rd");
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
        // Scenario 4  : Extended 16-Beat Burst Pairs Under Intra-Burst WREADY
        //               Backpressure (4 pairs)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: Extended 16-Beat Burst Backpressure (4 pairs) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen4_bp_long");
        pipe_seq.seq_addr    = 32'h0000_3000;
        pipe_seq.addr_stride = 32'h0000_0100;
        pipe_seq.seq_len     = 15; // 16 beats (legal in both AXI4 and AXI3)
        pipe_seq.seq_size    = 2;
        pipe_seq.base_id     = 4'hC;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 4;
        pipe_seq.seq_mode    = SEQ_PAIRS;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        `uvm_info(get_name(), "=== Slave Ready Backpressure Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
