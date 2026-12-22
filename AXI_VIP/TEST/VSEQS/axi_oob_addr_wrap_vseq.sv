//------------------------------------------------------------------------------
// File        : axi_oob_addr_wrap_vseq.sv
// Component   : axi_oob_addr_wrap_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 2.16 High-Address Boundary & Range Clamping
// Author      : krishna.p
// Description : Exercises INCR/FIXED/WRAP bursts right up to all-ones top-of-space
//               ({ADDR_WIDTH{1'b1}}) concurrently with address 0x0000_0000 to verify
//               unsigned range clamping in ref_model and slave_sequencer without
//               32/64-bit wrap-around hazard aliasing.
//------------------------------------------------------------------------------

`ifndef AXI_OOB_ADDR_WRAP_VSEQ_SV
`define AXI_OOB_ADDR_WRAP_VSEQ_SV

class axi_oob_addr_wrap_master_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_oob_addr_wrap_master_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e seq_version = AXI4;
    bit           wait_wr_resp = 1'b0;
    int unsigned  bursts_done = 0;

    function new(string name = "axi_oob_addr_wrap_master_seq");
        super.new(name);
    endfunction

    protected task issue_rw_pair(
        bit [ADDR_WIDTH-1:0] addr,
        bit [7:0]            len,
        axi_burst_e          burst,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id
    );
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) wr_item, rd_item;
        bit [2:0] bsize = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);

        wr_item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("oob_wr");
        start_item(wr_item);
        if (!wr_item.randomize() with {
            protocol_version == seq_version;
            axi_kind         == WRITE;
            axi_addr         == addr;
            axi_len          == len;
            axi_size         == bsize;
            axi_burst        == burst;
            axi_id           == id;
        }) `uvm_fatal("RNDERR", "OOB write randomization failed")
        wr_item.calculate_wstrb(STRB_FULL);
        finish_item(wr_item);
        if (wait_wr_resp) begin
            uvm_sequence_item wr_rsp;
            get_response(wr_rsp);
        end

        rd_item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("oob_rd");
        start_item(rd_item);
        if (!rd_item.randomize() with {
            protocol_version == seq_version;
            axi_kind         == READ;
            axi_addr         == addr;
            axi_len          == len;
            axi_size         == bsize;
            axi_burst        == burst;
            axi_id           == id;
        }) `uvm_fatal("RNDERR", "OOB read randomization failed")
        finish_item(rd_item);
        if (wait_wr_resp) begin
            uvm_sequence_item rd_rsp;
            get_response(rd_rsp);
        end
        bursts_done += 2;
    endtask

    virtual task body();
        int unsigned         beat_bytes = (DATA_WIDTH >= 32) ? 4 : (DATA_WIDTH / 8);
        int unsigned         burst_bytes = beat_bytes * 4;
        bit [ADDR_WIDTH-1:0] all_ones   = {ADDR_WIDTH{1'b1}};
        bit [ADDR_WIDTH-1:0] bus_mask   = ADDR_WIDTH'(DATA_WIDTH / 8) - ADDR_WIDTH'(1);
        bit [ADDR_WIDTH-1:0] top_word   = all_ones & ~bus_mask;
        bit [ADDR_WIDTH-1:0] top_incr16 = all_ones & ~ADDR_WIDTH'(burst_bytes - 1);
        bit [ADDR_WIDTH-1:0] top_wrap   = (all_ones & ~ADDR_WIDTH'(burst_bytes - 1)) + ADDR_WIDTH'(beat_bytes);

        set_response_queue_depth(-1);

        // 1. INCR ending cleanly at top_of_space (no overflow below 0)
        issue_rw_pair(top_incr16, 8'd3, INCR, 'h0);

        // 2. FIXED multi-beat sitting on the exact top word (stride would overflow without clamp)
        issue_rw_pair(top_word, 8'd3, FIXED, 'h1);

        // 3. WRAP starting inside top wrap block up to all_ones (tests wrap_end_ext clamp)
        issue_rw_pair(top_wrap, 8'd3, WRAP, 'h2);

        // 4. Low address 0x0000_0000 un-aliased verification
        issue_rw_pair('h0, 8'd3, INCR, 'h3);

        if (!wait_wr_resp) begin
            for (int unsigned k = 0; k < bursts_done; k++) begin
                uvm_sequence_item rsp;
                get_response(rsp);
            end
        end
    endtask

endclass

class axi_oob_addr_wrap_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_oob_addr_wrap_vseq)

    axi_version_e target_version = AXI4;
    int unsigned  bursts_done    = 0;

    function new(string name = "axi_oob_addr_wrap_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_oob_addr_wrap_vseq
    // Description : Exercises INCR/FIXED/WRAP bursts right up to all-ones
    //               top-of-space ({ADDR_WIDTH{1'b1}}) concurrently with
    //               address 0x0000_0000 to verify unsigned range clamping in
    //               ref_model and slave_sequencer without 32/64-bit
    //               wrap-around hazard aliasing.
    // Knobs       : target_version=AXI4, bursts_done=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_oob_addr_wrap_master_seq#() mst_seq;
        start_all_slaves();
        mst_seq = axi_oob_addr_wrap_master_seq#()::type_id::create("oob_mst_seq");
        mst_seq.seq_version  = target_version;
        mst_seq.wait_wr_resp = is_rtl_dut_mode();
        start_master_seq(mst_seq, 0);
        bursts_done = mst_seq.bursts_done;
        `uvm_info(get_name(), $sformatf("Tier 2.16 completed (%s): bursts_done=%0d",
                                        target_version.name(), bursts_done), UVM_LOW)
    endtask

endclass

`endif
