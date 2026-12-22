//------------------------------------------------------------------------------
// File        : axi_pipelined_depth_vseq.sv
// Component   : axi_pipelined_depth_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Master Pipelined Streaming & Depth Throttling
// Author      : krishna.p
// Description : Virtual sequence exercising master pipelined concurrent issue
//               (FEAT_MST_04) and max_pipeline_depth queue throttling (FEAT_MST_05)
//               across back-to-back writes, back-to-back reads, full-duplex
//               concurrent write+read streams, and multi-ID depth saturation.
//------------------------------------------------------------------------------

`ifndef AXI_PIPELINED_DEPTH_VSEQ_SV
`define AXI_PIPELINED_DEPTH_VSEQ_SV

class axi_pipelined_depth_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_pipelined_depth_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_pipelined_depth_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_pipelined_depth_vseq
    // Description : Exercising master pipelined concurrent issue
    //               (FEAT_MST_04) and max_pipeline_depth queue throttling
    //               (FEAT_MST_05) across back-to-back writes, back-to-back
    //               reads, full-duplex concurrent write+read streams, and
    //               multi-ID depth saturation.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_pipelined_stream_seq#() pipe_seq;
        axi_pipelined_stream_seq#() wr_duplex_seq;
        axi_pipelined_stream_seq#() rd_duplex_seq;

        `uvm_info(get_name(), $sformatf("=== Starting Pipelined Depth Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        // 1. Launch autonomous background reactive slave responders on all active lanes
        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Back-to-Back Pipelined Write Stream
        // Config      : 8 txns > max_pipeline_depth=4
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: Back-to-Back Pipelined Write Stream (8 txns) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen1_pipe_wr");
        pipe_seq.seq_addr    = 32'h0000_1000;
        pipe_seq.addr_stride = 32'h0000_0040;
        pipe_seq.seq_len     = 3; // 4 beats
        pipe_seq.seq_size    = 2; // 4 bytes
        pipe_seq.base_id     = 4'h0;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 16;
        pipe_seq.seq_mode    = SEQ_WRITE;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 2  : Back-to-Back Pipelined Read-Back Stream
        // Config      : 8 txns > max_pipeline_depth=4
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: Back-to-Back Pipelined Read Stream (8 txns) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen2_pipe_rd");
        pipe_seq.seq_addr    = 32'h0000_1000;
        pipe_seq.addr_stride = 32'h0000_0040;
        pipe_seq.seq_len     = 3; // 4 beats
        pipe_seq.seq_size    = 2;
        pipe_seq.base_id     = 4'h0;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 16;
        pipe_seq.seq_mode    = SEQ_READ;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 3  : Full-Duplex Concurrent Write + Read Pipeline
        //               (disjoint ranges)
        // Description : Writes target 0x2000..0x21C0 while Reads target
        //               pre-written 0x1000..0x11C0
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: Full-Duplex Concurrent Write + Read Pipeline ---",
                                        target_version.name()), UVM_LOW)
        wr_duplex_seq = axi_pipelined_stream_seq#()::type_id::create("scen3_duplex_wr");
        wr_duplex_seq.seq_addr    = 32'h0000_2000;
        wr_duplex_seq.addr_stride = 32'h0000_0040;
        wr_duplex_seq.seq_len     = 3;
        wr_duplex_seq.seq_size    = 2;
        wr_duplex_seq.base_id     = 4'h4;
        wr_duplex_seq.rotate_ids  = 1'b1;
        wr_duplex_seq.num_trans   = 16;
        wr_duplex_seq.seq_mode    = SEQ_WRITE;
        wr_duplex_seq.seq_version = target_version;

        rd_duplex_seq = axi_pipelined_stream_seq#()::type_id::create("scen3_duplex_rd");
        rd_duplex_seq.seq_addr    = 32'h0000_1000;
        rd_duplex_seq.addr_stride = 32'h0000_0040;
        rd_duplex_seq.seq_len     = 3;
        rd_duplex_seq.seq_size    = 2;
        rd_duplex_seq.base_id     = 4'h8;
        rd_duplex_seq.rotate_ids  = 1'b1;
        rd_duplex_seq.num_trans   = 16;
        rd_duplex_seq.seq_mode    = SEQ_READ;
        rd_duplex_seq.seq_version = target_version;

        fork
            start_master_seq(wr_duplex_seq, 0);
            start_master_seq(rd_duplex_seq, 0);
        join

        //--------------------------------------------------------------------
        // Scenario 4  : Extended Depth Saturation Burst Pairs
        // Config      : 12 WR + 12 RD = 24 txns
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: Extended Depth Saturation Stream (12 pairs) ---",
                                        target_version.name()), UVM_LOW)
        pipe_seq = axi_pipelined_stream_seq#()::type_id::create("scen4_depth_sat");
        pipe_seq.seq_addr    = 32'h0000_3000;
        pipe_seq.addr_stride = 32'h0000_0040;
        pipe_seq.seq_len     = (target_version == AXI4) ? 7 : 3;
        pipe_seq.seq_size    = 2;
        pipe_seq.base_id     = 4'hC;
        pipe_seq.rotate_ids  = 1'b1;
        pipe_seq.num_trans   = 24;
        pipe_seq.seq_mode    = SEQ_PAIRS;
        pipe_seq.seq_version = target_version;
        start_master_seq(pipe_seq, 0);

        `uvm_info(get_name(), "=== Pipelined Depth Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
