//------------------------------------------------------------------------------
// File        : axi_axi3_w_interleave_vseq.sv
// Component   : axi_axi3_w_interleave_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.6 AXI3 WID Write Data Interleaving
// Author      : krishna.p
// Description : Dispatches concurrent multi-beat AXI3 writes across distinct WIDs
//               with enable_axi3_w_interleave=1, observes physical WID alternation
//               on WVALID && WREADY beats prior to WLAST, and verifies STORAGE readback.
//------------------------------------------------------------------------------

`ifndef AXI_AXI3_W_INTERLEAVE_VSEQ_SV
`define AXI_AXI3_W_INTERLEAVE_VSEQ_SV

class axi_axi3_w_interleave_master_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_axi3_w_interleave_master_seq#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned num_ids = 8;

    function new(string name = "axi_axi3_w_interleave_master_seq");
        super.new(name);
    endfunction

    virtual task body();
        bit [2:0] bsize = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);
        set_response_queue_depth(-1);

        // Phase 1: Pre-populate read region (0x2000..0x2300) in STORAGE before concurrent WR+RD
        for (int unsigned i = 0; i < num_ids; i++) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) prep_wr;
            bit [ADDR_WIDTH-1:0] wr_addr = 'h0000_2000 + (i * 'h100);
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id = i[`AXI_DEFAULT_ID_WIDTH-1:0];

            prep_wr = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("ilv_prep_wr_%0d", i));
            start_item(prep_wr);
            if (!prep_wr.randomize() with {
                protocol_version == AXI3;
                axi_kind         == WRITE;
                axi_addr         == wr_addr;
                axi_len          == 8'd7;
                axi_size         == bsize;
                axi_burst        == INCR;
                axi_id           == t_id;
                axi_wid          == t_id;
            }) `uvm_fatal("RNDERR", "AXI3 W-interleave prep write randomization failed")
            prep_wr.calculate_wstrb(STRB_FULL);
            finish_item(prep_wr);
        end

        for (int unsigned i = 0; i < num_ids; i++) begin
            uvm_sequence_item rsp;
            get_response(rsp);
        end

        // Phase 2: Launch 4 concurrent 8-beat writes (0x1000..0x1300) AND 4 concurrent 8-beat reads (0x2000..0x2300)
        for (int unsigned i = 0; i < num_ids; i++) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) wr_item;
            bit [ADDR_WIDTH-1:0] wr_addr = 'h0000_1000 + (i * 'h100);
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id = i[`AXI_DEFAULT_ID_WIDTH-1:0];

            wr_item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("ilv_wr_%0d", i));
            start_item(wr_item);
            if (!wr_item.randomize() with {
                protocol_version == AXI3;
                axi_kind         == WRITE;
                axi_addr         == wr_addr;
                axi_len          == 8'd7;
                axi_size         == bsize;
                axi_burst        == INCR;
                axi_id           == t_id;
                axi_wid          == t_id;
            }) `uvm_fatal("RNDERR", "AXI3 W-interleave write randomization failed")
            wr_item.calculate_wstrb(STRB_FULL);
            finish_item(wr_item);
        end

        for (int unsigned i = 0; i < num_ids; i++) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rd_item;
            bit [ADDR_WIDTH-1:0] rd_addr = 'h0000_2000 + (i * 'h100);
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id = i[`AXI_DEFAULT_ID_WIDTH-1:0];

            rd_item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("ilv_conc_rd_%0d", i));
            start_item(rd_item);
            if (!rd_item.randomize() with {
                protocol_version == AXI3;
                axi_kind         == READ;
                axi_addr         == rd_addr;
                axi_len          == 8'd7;
                axi_size         == bsize;
                axi_burst        == INCR;
                axi_id           == t_id;
            }) `uvm_fatal("RNDERR", "AXI3 concurrent read randomization failed")
            finish_item(rd_item);
        end

        for (int unsigned i = 0; i < (num_ids * 2); i++) begin
            uvm_sequence_item rsp;
            get_response(rsp);
        end

        // Phase 3: Read back all 4 written regions (0x1000..0x1300) concurrently to verify STORAGE integrity
        for (int unsigned i = 0; i < num_ids; i++) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rd_item;
            bit [ADDR_WIDTH-1:0] rd_addr = 'h0000_1000 + (i * 'h100);
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id = i[`AXI_DEFAULT_ID_WIDTH-1:0];

            rd_item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("ilv_rd_%0d", i));
            start_item(rd_item);
            if (!rd_item.randomize() with {
                protocol_version == AXI3;
                axi_kind         == READ;
                axi_addr         == rd_addr;
                axi_len          == 8'd7;
                axi_size         == bsize;
                axi_burst        == INCR;
                axi_id           == t_id;
            }) `uvm_fatal("RNDERR", "AXI3 W-interleave read randomization failed")
            finish_item(rd_item);
        end

        for (int unsigned i = 0; i < num_ids; i++) begin
            uvm_sequence_item rsp;
            get_response(rsp);
        end
    endtask

endclass

class axi_axi3_w_interleave_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_axi3_w_interleave_vseq)

    axi_master_vif_t m_vif;
    int unsigned     wid_switch_before_wlast = 0;
    int unsigned     w_beats_seen            = 0;
    int unsigned     rid_switch_before_rlast = 0;
    int unsigned     r_beats_seen            = 0;
    int unsigned     same_cycle_aw_w_ar      = 0;
    int unsigned     zero_bubble_wlast_seen  = 0;

    function new(string name = "axi_axi3_w_interleave_vseq");
        super.new(name);
    endfunction

    protected task monitor_w_interleaving();
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] prev_wid = '0;
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] prev_rid = '0;
        bit prev_valid        = 1'b0;
        bit prev_last         = 1'b1;
        bit prev_cycle_w_hs   = 1'b0;
        bit prev_cycle_w_last = 1'b0;
        bit has_prev_r        = 1'b0;
        bit active_r_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];
        if (m_vif == null) return;
        forever begin
            @(m_vif.mon_cb);
            if (m_vif.reset_n !== 1'b1) begin
                prev_valid        = 1'b0;
                prev_last         = 1'b1;
                prev_cycle_w_hs   = 1'b0;
                prev_cycle_w_last = 1'b0;
                has_prev_r        = 1'b0;
                active_r_by_id.delete();
                continue;
            end
            if ((m_vif.mon_cb.awvalid === 1'b1 && m_vif.mon_cb.awready === 1'b1) &&
                (m_vif.mon_cb.wvalid  === 1'b1 && m_vif.mon_cb.wready  === 1'b1) &&
                (m_vif.mon_cb.arvalid === 1'b1 && m_vif.mon_cb.arready === 1'b1))
                same_cycle_aw_w_ar++;
            if (m_vif.mon_cb.wvalid === 1'b1 && m_vif.mon_cb.wready === 1'b1) begin
                w_beats_seen++;
                if (prev_cycle_w_hs && prev_cycle_w_last)
                    zero_bubble_wlast_seen++;
                if (prev_valid && !prev_last && (m_vif.mon_cb.wid != prev_wid))
                    wid_switch_before_wlast++;
                prev_wid          = m_vif.mon_cb.wid;
                prev_last         = m_vif.mon_cb.wlast;
                prev_valid        = 1'b1;
                prev_cycle_w_hs   = 1'b1;
                prev_cycle_w_last = (m_vif.mon_cb.wlast === 1'b1);
            end else begin
                prev_cycle_w_hs   = 1'b0;
                prev_cycle_w_last = 1'b0;
            end
            if (m_vif.mon_cb.rvalid === 1'b1 && m_vif.mon_cb.rready === 1'b1) begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] cur_rid = m_vif.mon_cb.rid;
                r_beats_seen++;
                if (has_prev_r && (cur_rid != prev_rid) && active_r_by_id.exists(prev_rid))
                    rid_switch_before_rlast++;
                if (m_vif.mon_cb.rlast === 1'b1) begin
                    active_r_by_id.delete(cur_rid);
                end else
                    active_r_by_id[cur_rid] = 1'b1;
                prev_rid   = cur_rid;
                has_prev_r = 1'b1;
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_axi3_w_interleave_vseq
    // Description : Dispatches concurrent multi-beat AXI3 writes across
    //               distinct WIDs with enable_axi3_w_interleave=1, observes
    //               physical WID alternation on WVALID && WREADY beats prior
    //               to WLAST, and verifies STORAGE readback.
    // Knobs       : m_vif, wid_switch_before_wlast=0, w_beats_seen=0,
    //               rid_switch_before_rlast=0, r_beats_seen=0,
    //               same_cycle_aw_w_ar=0, zero_bubble_wlast_seen=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_axi3_w_interleave_master_seq#() mst_seq;

        start_all_slaves();
        mst_seq = axi_axi3_w_interleave_master_seq#()::type_id::create("axi3_ilv_mst");

        fork
            begin : watch_wid
                monitor_w_interleaving();
            end
            begin : run_ilv
                start_master_seq(mst_seq, 0);
            end
        join_any
        disable fork;

        `uvm_info(get_name(), $sformatf(
            "Tier 7.6 completed: w_beats=%0d wid_switches=%0d r_beats=%0d rid_switches=%0d zero_bubble_wlast=%0d aw_w_ar_same_cycle=%0d",
            w_beats_seen, wid_switch_before_wlast, r_beats_seen, rid_switch_before_rlast,
            zero_bubble_wlast_seen, same_cycle_aw_w_ar), UVM_LOW)
    endtask

endclass

`endif
