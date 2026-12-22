//------------------------------------------------------------------------------
// File        : axi_master_ready_backpressure_vseq.sv
// Component   : axi_master_ready_backpressure_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.2 Master BREADY/RREADY Backpressure
// Author      : krishna.p
// Description : Exercises deterministic and randomized master BREADY/RREADY
//               wait states against multi-beat writes, multi-ID interleaved
//               reads, and simultaneous WR/RD pipelined streaming in STORAGE
//               mode across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_READY_BACKPRESSURE_VSEQ_SV
`define AXI_MASTER_READY_BACKPRESSURE_VSEQ_SV

class axi_master_ready_backpressure_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_master_ready_backpressure_vseq)

    axi_version_e target_version = AXI4;

    function new(string name = "axi_master_ready_backpressure_vseq");
        super.new(name);
    endfunction

    protected function axi_pipelined_stream_seq_t create_stream_seq(
        string         s_name,
        bit [31:0]     addr,
        bit [31:0]     stride,
        bit [7:0]      len,
        bit [3:0]      base_id,
        bit [3:0]      id_mask,
        int unsigned   count,
        axi_seq_mode_e mode
    );
        axi_pipelined_stream_seq_t seq;
        seq = axi_pipelined_stream_seq_t::type_id::create(s_name);
        seq.seq_version = target_version;
        seq.seq_addr    = addr;
        seq.addr_stride = stride;
        seq.seq_len     = len;
        seq.seq_size    = 3'd2;
        seq.base_id     = base_id;
        seq.id_mask     = id_mask;
        seq.rotate_ids  = 1'b1;
        seq.num_trans   = count;
        seq.seq_mode    = mode;
        return seq;
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_master_ready_backpressure_vseq
    // Description : Exercises deterministic and randomized master
    //               BREADY/RREADY wait states against multi-beat writes,
    //               multi-ID interleaved reads, and simultaneous WR/RD
    //               pipelined streaming in STORAGE mode across AXI4 and AXI3.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_pipelined_stream_seq_t p1_wr, p2_rd, p3_wr, p3_rd, p3_chk;
        `uvm_info(get_name(), $sformatf(
            "=== Starting Tier 7.2 Master BREADY/RREADY Backpressure Sequence (%s) ===",
            target_version.name()), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Phase 1     : Stalled BVALID && !BREADY across 24 pipelined 8-beat
        //               writes (populates STORAGE)
        //--------------------------------------------------------------------
        p1_wr = create_stream_seq("mst_bp_p1_wr", 32'h0000_1000, 32'h40, 8'd7, 4'h0, 4'h7, 24, SEQ_WRITE);
        start_master_seq(p1_wr, 0);

        //--------------------------------------------------------------------
        // Phase 2     : Interleaved multi-ID RVALID && !RREADY across 24
        //               pipelined 8-beat reads (4 active IDs)
        //--------------------------------------------------------------------
        p2_rd = create_stream_seq("mst_bp_p2_rd", 32'h0000_1000, 32'h40, 8'd7, 4'h0, 4'h3, 24, SEQ_READ);
        start_master_seq(p2_rd, 0);

        //--------------------------------------------------------------------
        // Phase 3     : Concurrent stalled B & interleaved R streams on
        //               disjoint pages
        //--------------------------------------------------------------------
        p3_wr = create_stream_seq("mst_bp_p3_wr", 32'h0000_3000, 32'h40, 8'd3, 4'h4, 4'h3, 16, SEQ_WRITE);
        p3_rd = create_stream_seq("mst_bp_p3_rd", 32'h0000_1000, 32'h40, 8'd7, 4'h8, 4'h3, 16, SEQ_READ);
        fork
            start_master_seq(p3_wr, 0);
            start_master_seq(p3_rd, 0);
        join

        // Read back Phase 3 writes to confirm intact STORAGE payload under overlapped backpressure
        p3_chk = create_stream_seq("mst_bp_p3_chk", 32'h0000_3000, 32'h40, 8'd3, 4'hc, 4'h3, 16, SEQ_READ);
        start_master_seq(p3_chk, 0);

        `uvm_info(get_name(), $sformatf(
            "Master Backpressure Telemetry (%s): p1=%0d p2=%0d p3_wr=%0d p3_rd=%0d p3_chk=%0d",
            target_version.name(), p1_wr.harvested_count, p2_rd.harvested_count,
            p3_wr.harvested_count, p3_rd.harvested_count, p3_chk.harvested_count), UVM_LOW)

        `uvm_info(get_name(), "=== Tier 7.2 Master BREADY/RREADY Backpressure Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
