//------------------------------------------------------------------------------
// File        : axi_w_before_aw_vseq.sv
// Component   : axi_w_before_aw_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.1 W-Before-AW Decoupled Write Timing
// Author      : krishna.p
// Description : Executes W-before-AW write bursts across INCR/WRAP/FIXED and
//               pipelined multi-burst early_w_q queuing, followed by STORAGE
//               read-back verification across AXI4 and AXI3 modes.
//------------------------------------------------------------------------------

`ifndef AXI_W_BEFORE_AW_VSEQ_SV
`define AXI_W_BEFORE_AW_VSEQ_SV

class axi_w_first_master_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_w_first_master_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e seq_version  = AXI4;
    bit           pipelined_wr = 1'b0;
    int unsigned  num_trans    = 8;
    bit [31:0]    addr_stride  = 32'h40;
    bit [3:0]     fixed_id     = 4'h5;
    bit           use_fixed_id = 1'b0;

    function new(string name = "axi_w_first_master_seq");
        super.new(name);
    endfunction

    virtual task body();
        axi_burst_e bursts[3];
        set_response_queue_depth(-1);

        bursts[0] = INCR;
        bursts[1] = WRAP;
        bursts[2] = FIXED;

        for (int unsigned i = 0; i < num_trans; i++) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
            axi_burst_e b_type = pipelined_wr ? INCR : bursts[i % 3];
            bit [ADDR_WIDTH-1:0] t_addr = seq_addr + (i * addr_stride);
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id = use_fixed_id ? fixed_id : (i[3:0] + (pipelined_wr ? 4'h8 : 4'h0));

            item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("w_first_item_%0d", i));
            start_item(item);
            if (!item.randomize() with {
                protocol_version == seq_version;
                axi_kind         == WRITE;
                axi_burst        == b_type;
                axi_addr         == t_addr;
                axi_len          == seq_len;
                axi_size         == 3'd2;
                axi_id           == t_id;
            }) begin
                `uvm_fatal("RNDERR", $sformatf("W-first item %0d randomization failed", i))
            end
            item.calculate_wstrb(STRB_FULL);
            finish_item(item);

            if (!pipelined_wr) begin
                uvm_sequence_item rsp;
                get_response(rsp);
            end
        end

        if (pipelined_wr) begin
            for (int unsigned j = 0; j < num_trans; j++) begin
                uvm_sequence_item rsp;
                get_response(rsp);
            end
        end
    endtask

endclass

class axi_w_before_aw_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_w_before_aw_vseq)

    axi_version_e target_version = AXI4;

    function new(string name = "axi_w_before_aw_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_w_before_aw_vseq
    // Description : Executes W-before-AW write bursts across INCR/WRAP/FIXED
    //               and pipelined multi-burst early_w_q queuing, followed by
    //               STORAGE read-back verification across AXI4 and AXI3
    //               modes.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_w_first_master_seq#()  p1_seq;
        axi_w_first_master_seq#()  p2_seq;
        axi_pipelined_stream_seq_t rd1_seq;
        axi_pipelined_stream_seq_t rd2_seq;
        `uvm_info(get_name(), $sformatf(
            "=== Starting Tier 7.1 W-Before-AW Sequence (%s) ===",
            target_version.name()), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Phase 1     : Single-outstanding multi-beat WLAST-before-AW across
        //               INCR/WRAP/FIXED
        //--------------------------------------------------------------------
        p1_seq = axi_w_first_master_seq#()::type_id::create("w_first_phase1");
        p1_seq.seq_version  = target_version;
        p1_seq.pipelined_wr = 1'b0;
        p1_seq.num_trans    = 18;
        p1_seq.seq_addr     = 32'h0000_1000;
        p1_seq.addr_stride  = 32'h40;
        p1_seq.seq_len      = 8'd3;
        start_master_seq(p1_seq, 0);

        //--------------------------------------------------------------------
        // Phase 2     : Pipelined multi-burst early_w_q stacking (distinct
        //               IDs in AXI4, same ID in AXI3)
        //--------------------------------------------------------------------
        p2_seq = axi_w_first_master_seq#()::type_id::create("w_first_phase2_pipe");
        p2_seq.seq_version  = target_version;
        p2_seq.pipelined_wr = 1'b1;
        p2_seq.num_trans    = 8;
        p2_seq.seq_addr     = 32'h0000_2000;
        p2_seq.addr_stride  = 32'h40;
        p2_seq.seq_len      = 8'd1;
        p2_seq.use_fixed_id = (target_version == AXI3);
        p2_seq.fixed_id     = 4'h5;
        start_master_seq(p2_seq, 0);

        //--------------------------------------------------------------------
        // Phase 3     : STORAGE read-back verification of Phase 1 (INCR/WRAP
        //               beats) and Phase 2
        //--------------------------------------------------------------------
        rd1_seq = axi_pipelined_stream_seq_t::type_id::create("w_first_rd1");
        rd1_seq.seq_version = target_version;
        rd1_seq.seq_addr    = 32'h0000_1000;
        rd1_seq.addr_stride = 32'h40;
        rd1_seq.seq_len     = 8'd3;
        rd1_seq.seq_size    = 3'd2;
        rd1_seq.base_id     = 4'h0;
        rd1_seq.id_mask     = 4'h7;
        rd1_seq.rotate_ids  = 1'b1;
        rd1_seq.num_trans   = 18;
        rd1_seq.seq_mode    = SEQ_READ;
        start_master_seq(rd1_seq, 0);

        rd2_seq = axi_pipelined_stream_seq_t::type_id::create("w_first_rd2");
        rd2_seq.seq_version = target_version;
        rd2_seq.seq_addr    = 32'h0000_2000;
        rd2_seq.addr_stride = 32'h40;
        rd2_seq.seq_len     = 8'd1;
        rd2_seq.seq_size    = 3'd2;
        rd2_seq.base_id     = 4'h0;
        rd2_seq.id_mask     = 4'h3;
        rd2_seq.rotate_ids  = 1'b1;
        rd2_seq.num_trans   = 8;
        rd2_seq.seq_mode    = SEQ_READ;
        start_master_seq(rd2_seq, 0);

        `uvm_info(get_name(), "=== Tier 7.1 W-Before-AW Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
