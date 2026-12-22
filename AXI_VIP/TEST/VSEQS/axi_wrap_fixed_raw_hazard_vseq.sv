//------------------------------------------------------------------------------
// File        : axi_wrap_fixed_raw_hazard_vseq.sv
// Component   : axi_wrap_fixed_raw_hazard_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.9 WRAP/FIXED RAW & Strobe Edge Mix
// Author      : krishna.p
// Description : Exercises WRAP mid-block RAW deferral + adjacent drain
//               (Bugs #1 & #8), FIXED vs adjacent non-hazard RAW, overlapping
//               writes across distinct IDs, unaligned size=2/1/FIXED exact
//               strobes, FIXED STRB_ZERO preservation, and long burst mix.
//------------------------------------------------------------------------------

`ifndef AXI_WRAP_FIXED_RAW_HAZARD_VSEQ_SV
`define AXI_WRAP_FIXED_RAW_HAZARD_VSEQ_SV

class axi_wrap_fixed_raw_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_wrap_fixed_raw_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e seq_version = AXI4;
    int unsigned  tx_count    = 0;

    function new(string name = "axi_wrap_fixed_raw_seq");
        super.new(name);
    endfunction

    protected task issue_raw_hazard_seq(
        input axi_trans_kind_e                kind,
        input bit [ADDR_WIDTH-1:0]            addr,
        input bit [7:0]                       len,
        input bit [2:0]                       size,
        input axi_burst_e                     burst,
        input bit [`AXI_DEFAULT_ID_WIDTH-1:0] id,
        input axi_strb_mode_e                 smode = STRB_FULL,
        input bit                             force_zero_strb = 1'b0
    );
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("wf_raw_%s", kind.name()));
        start_item(item);
        if (!item.randomize() with {
            protocol_version == seq_version;
            axi_kind         == kind;
            axi_addr         == addr;
            axi_len          == len;
            axi_size         == size;
            axi_burst        == burst;
            axi_id           == id;
        }) `uvm_fatal("RNDERR", "WRAP/FIXED RAW seq randomization failed")
        if (kind == WRITE) begin
            item.calculate_wstrb(smode);
            if (force_zero_strb)
                foreach (item.axi_wstrb[b]) item.axi_wstrb[b] = '0;
        end
        finish_item(item);
        tx_count++;
    endtask

    protected task harvest(int unsigned n);
        for (int unsigned k = 0; k < n; k++) begin
            uvm_sequence_item rsp;
            get_response(rsp);
        end
    endtask

    virtual task body();
        bit [2:0] bsize = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);
        set_response_queue_depth(-1);

        // 1. Mid-block WRAP write (0x1008 -> wraps to 0x1000..0x100F) + colliding RD(0x1004) + adjacent RD(0x1010)
        issue_raw_hazard_seq(WRITE, 'h0000_1008, 8'd3, bsize, WRAP, 'h1, STRB_FULL);
        issue_raw_hazard_seq(READ,  'h0000_1004, 8'd1, bsize, INCR, 'h2);
        issue_raw_hazard_seq(READ,  'h0000_1010, 8'd1, bsize, INCR, 'h3);
        harvest(3);

        // 2. FIXED multi-beat write (0x2000, len=7 -> [0x2000..0x2003]) + colliding RD(0x2000) + adjacent RD(0x2004)
        issue_raw_hazard_seq(WRITE, 'h0000_2000, 8'd7, bsize, FIXED, 'h4, STRB_FULL);
        issue_raw_hazard_seq(READ,  'h0000_2000, 8'd0, bsize, INCR,  'h5);
        issue_raw_hazard_seq(READ,  'h0000_2004, 8'd3, bsize, INCR,  'h6);
        harvest(3);

        // 3. Two distinct-ID overlapping INCR writes (0x3000..0x301F & 0x3010..0x302F) + hazard read on 0x3014
        issue_raw_hazard_seq(WRITE, 'h0000_3000, 8'd7, bsize, INCR, 'h7, STRB_FULL);
        issue_raw_hazard_seq(WRITE, 'h0000_3010, 8'd7, bsize, INCR, 'h8, STRB_FULL);
        issue_raw_hazard_seq(READ,  'h0000_3014, 8'd1, bsize, INCR, 'h9);
        harvest(3);

        // 4. Unaligned STRB_EXACT edge cases: word @+1/+2/+3, halfword @+1, FIXED @+2
        issue_raw_hazard_seq(WRITE, 'h0000_4001, 8'd3, bsize, INCR,  'h1, STRB_EXACT);
        issue_raw_hazard_seq(READ,  'h0000_4001, 8'd3, bsize, INCR,  'h1);
        harvest(2);

        issue_raw_hazard_seq(WRITE, 'h0000_4082, 8'd3, bsize, INCR,  'h2, STRB_EXACT);
        issue_raw_hazard_seq(READ,  'h0000_4082, 8'd3, bsize, INCR,  'h2);
        harvest(2);

        issue_raw_hazard_seq(WRITE, 'h0000_4101, 8'd3, 3'd1,  INCR,  'h3, STRB_EXACT);
        issue_raw_hazard_seq(READ,  'h0000_4101, 8'd3, 3'd1,  INCR,  'h3);
        harvest(2);

        issue_raw_hazard_seq(WRITE, 'h0000_4202, 8'd3, 3'd1,  FIXED, 'h4, STRB_EXACT);
        issue_raw_hazard_seq(READ,  'h0000_4202, 8'd3, 3'd1,  FIXED, 'h4);
        harvest(2);

        // 5. FIXED WSTRB=='0 non-destructive preserve
        issue_raw_hazard_seq(WRITE, 'h0000_5000, 8'd0, bsize, FIXED, 'h5, STRB_FULL);
        harvest(1);
        issue_raw_hazard_seq(WRITE, 'h0000_5000, 8'd3, bsize, FIXED, 'h5, STRB_FULL, 1'b1);
        harvest(1);
        issue_raw_hazard_seq(READ,  'h0000_5000, 8'd0, bsize, FIXED, 'h5);
        harvest(1);

        // 6. Randomized long AXI4 INCR (len=32,127,255) + FIXED + STRB_EXACT mix
        if (seq_version == AXI4) begin
            bit [7:0] long_lens[3] = '{8'd31, 8'd127, 8'd255};
            for (int unsigned k = 0; k < 3; k++) begin
                bit [ADDR_WIDTH-1:0] a = 'h0000_6000 + (k * 'h1000);
                issue_raw_hazard_seq(WRITE, a, long_lens[k], bsize, INCR, k[3:0], STRB_FULL);
                harvest(1);
                issue_raw_hazard_seq(READ,  a, long_lens[k], bsize, INCR, k[3:0]);
                harvest(1);
            end
        end else begin
            bit [7:0] axi3_lens[3] = '{8'd3, 8'd7, 8'd15};
            for (int unsigned k = 0; k < 3; k++) begin
                bit [ADDR_WIDTH-1:0] a = 'h0000_6000 + (k * 'h400);
                issue_raw_hazard_seq(WRITE, a, axi3_lens[k], bsize, INCR, k[3:0], STRB_EXACT);
                harvest(1);
                issue_raw_hazard_seq(READ,  a, axi3_lens[k], bsize, INCR, k[3:0]);
                harvest(1);
            end
        end
    endtask

endclass

class axi_wrap_fixed_raw_hazard_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_wrap_fixed_raw_hazard_vseq)

    axi_version_e target_version = AXI4;
    int unsigned  total_tx       = 0;

    function new(string name = "axi_wrap_fixed_raw_hazard_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_wrap_fixed_raw_hazard_vseq
    // Description : Exercises WRAP mid-block RAW deferral and adjacent
    //               drain, FIXED vs adjacent non-hazard RAW, overlapping
    //               writes across distinct IDs, unaligned size=2/1/FIXED
    //               exact strobes, FIXED STRB_ZERO preservation, and long
    //               burst mix.
    // Knobs       : target_version=AXI4, total_tx=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_wrap_fixed_raw_seq#() mst_seq;
        start_all_slaves();
        mst_seq = axi_wrap_fixed_raw_seq#()::type_id::create("wf_raw_mst");
        mst_seq.seq_version = target_version;
        start_master_seq(mst_seq, 0);
        total_tx = mst_seq.tx_count;

        `uvm_info(get_name(), $sformatf("Tier 7.9 completed (%s): tx=%0d", target_version.name(), total_tx), UVM_LOW)
    endtask

endclass

`endif
