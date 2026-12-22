//------------------------------------------------------------------------------
// File        : axi_rd_exp_orphan_fatality_vseq.sv
// Component   : axi_rd_exp_orphan_fatality_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.10 READ & EXP Orphan Fatality Test
// Author      : krishna.p
// Description : Triggers SCB_MAX_ORPHANS via unmatched ACT READ bursts
//               (act_rd_q) and synthetic EXP WRITE/READ items (exp_wr_q,
//               exp_rd_q), then drains all queues cleanly to zero.
//------------------------------------------------------------------------------

`ifndef AXI_RD_EXP_ORPHAN_FATALITY_VSEQ_SV
`define AXI_RD_EXP_ORPHAN_FATALITY_VSEQ_SV

class axi_orphan_read_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_orphan_read_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e          seq_version = AXI4;
    int unsigned           num_reads   = 8;
    bit [ADDR_WIDTH-1:0]   base_addr   = 'h0000_1000;
    axi_master_item_base_t sent_reads[$];

    function new(string name = "axi_orphan_read_seq");
        super.new(name);
    endfunction

    virtual task body();
        bit [2:0] bsize = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);
        set_response_queue_depth(-1);
        sent_reads.delete();

        for (int unsigned i = 0; i < num_reads; i++) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rd_item;
            bit [ADDR_WIDTH-1:0] r_addr = base_addr + (i * 'h40);
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] r_id = i[`AXI_DEFAULT_ID_WIDTH-1:0];

            rd_item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("orph_rd_%0d", i));
            start_item(rd_item);
            if (!rd_item.randomize() with {
                protocol_version == seq_version;
                axi_kind         == READ;
                axi_addr         == r_addr;
                axi_len          == 8'd1;
                axi_size         == bsize;
                axi_burst        == INCR;
                axi_id           == r_id;
            }) `uvm_fatal("RNDERR", "Orphan read randomization failed")
            finish_item(rd_item);
            sent_reads.push_back(rd_item);
        end

        for (int unsigned i = 0; i < num_reads; i++) begin
            uvm_sequence_item rsp;
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rd_rsp;
            get_response(rsp);
            if ($cast(rd_rsp, rsp) && i < sent_reads.size()) begin
                sent_reads[i].axi_data = new[rd_rsp.axi_data.size()];
                foreach (rd_rsp.axi_data[b]) sent_reads[i].axi_data[b] = rd_rsp.axi_data[b];
                sent_reads[i].axi_rresp = new[rd_rsp.axi_rresp.size()];
                foreach (rd_rsp.axi_rresp[b]) sent_reads[i].axi_rresp[b] = rd_rsp.axi_rresp[b];
                sent_reads[i].is_error = rd_rsp.is_error;
            end
        end
    endtask

endclass

class axi_rd_exp_orphan_fatality_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_rd_exp_orphan_fatality_vseq)

    localparam int unsigned P_ADDR_W = `AXI_DEFAULT_ADDR_WIDTH;
    localparam int unsigned P_DATA_W = `AXI_DEFAULT_DATA_WIDTH;
    localparam int unsigned P_STRB_W = `AXI_DEFAULT_STRB_WIDTH;

    axi_version_e          target_version = AXI4;
    axi_scoreboard         scb_h;
    axi_master_vif_t       m_vif;
    axi_err_report_catcher err_catcher;

    int unsigned rd_orphan_fatals  = 0;
    int unsigned exp_orphan_fatals = 0;

    function new(string name = "axi_rd_exp_orphan_fatality_vseq");
        super.new(name);
    endfunction

    protected function axi_master_item_base_t create_scb_item(
        axi_trans_kind_e kind,
        bit [P_ADDR_W-1:0] addr,
        bit [3:0]        id
    );
        axi_master_item_base_t item;
        bit [2:0] bsize = (P_DATA_W >= 32) ? 3'd2 : $clog2(P_DATA_W / 8);

        item = axi_master_item_base_t::type_id::create($sformatf("exp_orph_%s_%0d", kind.name(), id));
        item.protocol_version = target_version;
        item.axi_kind         = kind;
        item.axi_addr         = addr;
        item.axi_len          = 8'd1;
        item.axi_size         = bsize;
        item.axi_burst        = INCR;
        item.axi_id           = id;
        item.axi_wid          = (kind == WRITE && target_version == AXI3) ? id : '0;
        item.axi_bresp        = OKAY;
        item.is_error         = 1'b0;
        item.axi_data         = new[2];
        item.axi_data[0]      = P_DATA_W'('hA5A5_0000 + id);
        item.axi_data[1]      = P_DATA_W'('hA5A5_0100 + id);
        if (kind == WRITE) begin
            item.axi_wstrb    = new[2];
            item.axi_wstrb[0] = {P_STRB_W{1'b1}};
            item.axi_wstrb[1] = {P_STRB_W{1'b1}};
            item.axi_rresp    = new[0];
        end else begin
            item.axi_wstrb    = new[0];
            item.axi_rresp    = new[2];
            item.axi_rresp[0] = OKAY;
            item.axi_rresp[1] = OKAY;
        end
        return item;
    endfunction

    protected function axi_master_item_base_t clone_rd_item(axi_master_item_base_t src);
        axi_master_item_base_t exp_item;
        exp_item = axi_master_item_base_t::type_id::create("orphan_exp_rd");
        exp_item.protocol_version = src.protocol_version;
        exp_item.axi_kind         = READ;
        exp_item.axi_addr         = src.axi_addr;
        exp_item.axi_len          = src.axi_len;
        exp_item.axi_size         = src.axi_size;
        exp_item.axi_burst        = src.axi_burst;
        exp_item.axi_id           = src.axi_id;
        exp_item.axi_wid          = '0;
        exp_item.is_error         = src.is_error;
        exp_item.axi_wstrb        = new[0];
        exp_item.axi_data         = new[src.axi_data.size()];
        for (int unsigned b = 0; b < src.axi_data.size(); b++)
            exp_item.axi_data[b] = src.axi_data[b];
        exp_item.axi_rresp = new[src.axi_rresp.size()];
        for (int unsigned b = 0; b < src.axi_rresp.size(); b++)
            exp_item.axi_rresp[b] = src.axi_rresp[b];
        return exp_item;
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_rd_exp_orphan_fatality_vseq
    // Description : Triggers SCB_MAX_ORPHANS via unmatched ACT READ bursts
    //               (act_rd_q) and synthetic EXP WRITE/READ items (exp_wr_q,
    //               exp_rd_q), then drains all queues cleanly to zero.
    // Knobs       : P_ADDR_W=`AXI_DEFAULT_ADDR_WIDTH,
    //               P_DATA_W=`AXI_DEFAULT_DATA_WIDTH,
    //               P_STRB_W=`AXI_DEFAULT_STRB_WIDTH, target_version=AXI4,
    //               scb_h, m_vif, err_catcher, rd_orphan_fatals=0,
    //               exp_orphan_fatals=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_orphan_read_seq#() rd_seq;
        axi_master_item_base_t exp_items[8];
        int unsigned           pre_exp_cnt;
        start_all_slaves();

        //--------------------------------------------------------------------
        // Phase A     : 8 unmatched READ bursts accumulate act_rd_q >
        //               max_orphans(4)
        //--------------------------------------------------------------------
        rd_seq = axi_orphan_read_seq#()::type_id::create("orph_rd_seq");
        rd_seq.seq_version = target_version;
        rd_seq.num_reads   = 8;
        start_master_seq(rd_seq, 0);

        if (m_vif != null) repeat (2) @(m_vif.mon_cb);
        rd_orphan_fatals = (err_catcher != null) ? err_catcher.get_count("SCB_MAX_ORPHANS") : 0;

        // Drain act_rd_q to 0 via scoreboard ref_sub[0]
        if (scb_h != null && scb_h.ref_sub.size() > 0 && scb_h.ref_sub[0] != null) begin
            for (int unsigned i = 0; i < rd_seq.sent_reads.size(); i++)
                scb_h.ref_sub[0].write(clone_rd_item(rd_seq.sent_reads[i]));
        end

        //--------------------------------------------------------------------
        // Phase B     : Push 8 unmatched EXP items (4 WR + 4 RD) into
        //               ref_sub[0] -> exp_wr_q/exp_rd_q > max_orphans(4)
        //--------------------------------------------------------------------
        pre_exp_cnt = (err_catcher != null) ? err_catcher.get_count("SCB_MAX_ORPHANS") : 0;
        for (int unsigned i = 0; i < 4; i++) begin
            exp_items[i]     = create_scb_item(WRITE, P_ADDR_W'('h0000_3000) + P_ADDR_W'(i * 'h40), i[3:0]);
            exp_items[4 + i] = create_scb_item(READ,  P_ADDR_W'('h0000_4000) + P_ADDR_W'(i * 'h40), 4'd4 + i[3:0]);
        end
        if (scb_h != null && scb_h.ref_sub.size() > 0 && scb_h.ref_sub[0] != null) begin
            for (int unsigned i = 0; i < 8; i++)
                scb_h.ref_sub[0].write(exp_items[i]);
        end
        exp_orphan_fatals = (err_catcher != null) ? (err_catcher.get_count("SCB_MAX_ORPHANS") - pre_exp_cnt) : 0;

        // Drain exp_wr_q and exp_rd_q to 0 via matching master_sub[0] replays
        if (scb_h != null && scb_h.master_sub.size() > 0 && scb_h.master_sub[0] != null) begin
            for (int unsigned i = 0; i < 8; i++) begin
                axi_trans_kind_e k = (i < 4) ? WRITE : READ;
                bit [P_ADDR_W-1:0] a = (i < 4) ? (P_ADDR_W'('h0000_3000) + P_ADDR_W'(i * 'h40)) :
                                                 (P_ADDR_W'('h0000_4000) + P_ADDR_W'((i - 4) * 'h40));
                bit [3:0] d_id = (i < 4) ? i[3:0] : (4'd4 + (i - 4));
                scb_h.master_sub[0].write(create_scb_item(k, a, d_id));
            end
        end

        `uvm_info(get_name(), $sformatf("Tier 5.10 completed (%s): rd_fatals=%0d exp_fatals=%0d",
                                        target_version.name(), rd_orphan_fatals, exp_orphan_fatals), UVM_LOW)
    endtask

endclass

`endif
