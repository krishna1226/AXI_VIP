//------------------------------------------------------------------------------
// File        : axi_same_id_ordering_ooo_vseq.sv
// Component   : axi_same_id_ordering_ooo_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.3 Same-ID Ordering & OOO Responses
// Author      : krishna.p
// Description : Verifies strict ARM A5.3 FIFO ordering for same-ID reads and
//               writes concurrently with multi-ID OOO BRESP (via ID 0xF hold
//               triggering ascending-key process_b dispatch), interleaved multi-ID
//               RDATA, and simultaneous AWID==ARID (0x3) channel separation.
//------------------------------------------------------------------------------

`ifndef AXI_SAME_ID_ORDERING_OOO_VSEQ_SV
`define AXI_SAME_ID_ORDERING_OOO_VSEQ_SV

class axi_ooo_order_slave_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_base_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_ooo_order_slave_seq#(ADDR_WIDTH, DATA_WIDTH))

    function new(string name = "axi_ooo_order_slave_seq");
        super.new(name);
    endfunction

    // Stall BVALID on AWID=0xF so lower-ID writes queue in pending_b_items_by_id for OOO BRESP
    virtual function int unsigned hook_bvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        if (req != null && req.axi_id == 4'hF) return 12;
        return 0;
    endfunction

endclass

class axi_det_burst_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_det_burst_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e                   seq_version = AXI4;
    axi_trans_kind_e                kind_q[$];
    bit [ADDR_WIDTH-1:0]            addr_q[$];
    bit [7:0]                       len_q[$];
    bit [`AXI_DEFAULT_ID_WIDTH-1:0] id_q[$];
    bit [DATA_WIDTH-1:0]            word0_q[$];
    bit                             force_word0_q[$];
    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp_q[$];

    function new(string name = "axi_det_burst_seq");
        super.new(name);
    endfunction

    function void queue_burst_op(
        axi_trans_kind_e                k,
        bit [ADDR_WIDTH-1:0]            addr,
        bit [7:0]                       len,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id,
        bit                             use_w0 = 1'b0,
        bit [DATA_WIDTH-1:0]            w0 = '0
    );
        kind_q.push_back(k);
        addr_q.push_back(addr);
        len_q.push_back(len);
        id_q.push_back(id);
        force_word0_q.push_back(use_w0);
        word0_q.push_back(w0);
    endfunction

    virtual task body();
        int unsigned n = kind_q.size();
        set_response_queue_depth(-1);
        rsp_q.delete();

        for (int unsigned i = 0; i < n; i++) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
            axi_trans_kind_e                k_i  = kind_q[i];
            bit [ADDR_WIDTH-1:0]            a_i  = addr_q[i];
            bit [7:0]                       l_i  = len_q[i];
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] id_i = id_q[i];

            item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("det_op_%0d", i));
            start_item(item);
            if (!item.randomize() with {
                protocol_version == seq_version;
                axi_kind         == k_i;
                axi_burst        == INCR;
                axi_addr         == a_i;
                axi_len          == l_i;
                axi_size         == 3'd2;
                axi_id           == id_i;
            }) begin
                `uvm_fatal("RNDERR", $sformatf("Deterministic op %0d randomization failed", i))
            end
            if (k_i == WRITE) begin
                item.calculate_wstrb(STRB_FULL);
                if (force_word0_q[i] && item.axi_data.size() > 0)
                    item.axi_data[0] = word0_q[i];
            end
            finish_item(item);
        end

        for (int unsigned j = 0; j < n; j++) begin
            uvm_sequence_item base_rsp;
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
            get_response(base_rsp);
            if ($cast(rsp, base_rsp)) rsp_q.push_back(rsp);
        end
    endtask

endclass

class axi_same_id_ordering_ooo_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_same_id_ordering_ooo_vseq)

    axi_version_e target_version = AXI4;
    int unsigned  r_id_switches  = 0;
    int unsigned  b_ooo_count    = 0;

    function new(string name = "axi_same_id_ordering_ooo_vseq");
        super.new(name);
    endfunction

    protected virtual task monitor_ooo_channels();
        axi_slave_agent_config_t                s_cfg;
        virtual axi_slave_if#()                 slv_vif;
        bit                                     active_r_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];
        bit [`AXI_DEFAULT_ID_WIDTH-1:0]         prev_rid;
        bit                                     has_prev_r = 1'b0;
        bit [`AXI_DEFAULT_ID_WIDTH-1:0]         aw_issue_q[$];

        if (p_sequencer == null || p_sequencer.slave_sqr[0] == null) return;
        s_cfg = p_sequencer.slave_sqr[0].get_agent_config();
        if (s_cfg == null) return;
        slv_vif = s_cfg.get_vif();
        if (slv_vif == null) return;

        forever begin
            @(slv_vif.mon_cb);
            if (slv_vif.reset_n !== 1'b1) begin
                active_r_by_id.delete();
                aw_issue_q.delete();
                has_prev_r = 1'b0;
                continue;
            end
            if (slv_vif.mon_cb.awvalid === 1'b1 && slv_vif.mon_cb.awready === 1'b1)
                aw_issue_q.push_back(slv_vif.mon_cb.awid);
            if (slv_vif.mon_cb.bvalid === 1'b1 && slv_vif.mon_cb.bready === 1'b1) begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] cur_bid = slv_vif.mon_cb.bid;
                if (aw_issue_q.size() > 0) begin
                    if (cur_bid != aw_issue_q[0]) b_ooo_count++;
                    for (int unsigned k = 0; k < aw_issue_q.size(); k++) begin
                        if (aw_issue_q[k] == cur_bid) begin
                            aw_issue_q.delete(k);
                            break;
                        end
                    end
                end
            end
            if (slv_vif.mon_cb.rvalid === 1'b1 && slv_vif.mon_cb.rready === 1'b1) begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] cur_rid = slv_vif.mon_cb.rid;
                if (has_prev_r && (cur_rid != prev_rid) && active_r_by_id.exists(prev_rid))
                    r_id_switches++;
                if (slv_vif.mon_cb.rlast === 1'b1) begin
                    active_r_by_id.delete(cur_rid);
                end else
                    active_r_by_id[cur_rid] = 1'b1;
                prev_rid   = cur_rid;
                has_prev_r = 1'b1;
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_same_id_ordering_ooo_vseq
    // Description : Verifies strict ARM A5.3 FIFO ordering for same-ID reads
    //               and writes concurrently with multi-ID OOO BRESP (via ID
    //               0xF hold triggering ascending-key process_b dispatch),
    //               interleaved multi-ID RDATA, and simultaneous AWID==ARID
    //               (0x3) channel separation.
    // Knobs       : target_version=AXI4, r_id_switches=0, b_ooo_count=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_ooo_order_slave_seq#() slv_seq;
        axi_det_burst_seq#()       seed_seq;
        axi_det_burst_seq#()       same_id_rd_seq;
        axi_det_burst_seq#()       ooo_mix_seq;
        axi_det_burst_seq#()       b_ooo_seq;
        axi_det_burst_seq#()       same_id_wr_seq;
        bit [7:0]                  rd_lens[6];
        `uvm_info(get_name(), $sformatf(
            "=== Starting Tier 7.3 Same-ID Ordering & OOO Response Sequence (%s) ===",
            target_version.name()), UVM_LOW)

        r_id_switches = 0;
        b_ooo_count   = 0;

        slv_seq = axi_ooo_order_slave_seq#()::type_id::create("ooo_order_slv_seq");
        fork
            start_slave_seq(slv_seq, 0);
            monitor_ooo_channels();
        join_none

        //--------------------------------------------------------------------
        // Phase 1     : Seed 6 distinct addresses with unique signature word0
        //               values
        //--------------------------------------------------------------------
        rd_lens[0] = 8'd3;
        rd_lens[1] = 8'd1;
        rd_lens[2] = 8'd7;
        rd_lens[3] = 8'd1;
        rd_lens[4] = 8'd3;
        rd_lens[5] = 8'd7;

        seed_seq = axi_det_burst_seq#()::type_id::create("same_id_seed_seq");
        seed_seq.seq_version = target_version;
        for (int unsigned k = 0; k < 6; k++)
            seed_seq.queue_burst_op(WRITE, 32'h0000_1000 + (k * 32'h40), rd_lens[k], k[3:0], 1'b1, 32'hCAFE_0001 + k);
        start_master_seq(seed_seq, 0);

        //--------------------------------------------------------------------
        // Phase 2     : 6 back-to-back ARID=0x2 reads + concurrent IDs
        //               (0x1,0x5,0xA) & AWID==ARID (0x3)
        //--------------------------------------------------------------------
        same_id_rd_seq = axi_det_burst_seq#()::type_id::create("same_id_rd_seq");
        same_id_rd_seq.seq_version = target_version;
        for (int unsigned k = 0; k < 6; k++)
            same_id_rd_seq.queue_burst_op(READ, 32'h0000_1000 + (k * 32'h40), rd_lens[k], 4'h2);

        ooo_mix_seq = axi_det_burst_seq#()::type_id::create("ooo_mix_seq");
        ooo_mix_seq.seq_version = target_version;
        ooo_mix_seq.queue_burst_op(READ,  32'h0000_1000, 8'd7, 4'h1);
        ooo_mix_seq.queue_burst_op(WRITE, 32'h0000_2000, 8'd3, 4'h3, 1'b1, 32'hA5A5_0003);
        ooo_mix_seq.queue_burst_op(READ,  32'h0000_1080, 8'd7, 4'h5);
        ooo_mix_seq.queue_burst_op(READ,  32'h0000_1000, 8'd3, 4'h3);
        ooo_mix_seq.queue_burst_op(READ,  32'h0000_1140, 8'd7, 4'hA);

        fork
            start_master_seq(same_id_rd_seq, 0);
            start_master_seq(ooo_mix_seq, 0);
        join

        // Assert strict FIFO order across all 6 ARID=0x2 read responses
        for (int unsigned k = 0; k < 6; k++) begin
            bit [31:0] exp_w0 = 32'hCAFE_0001 + k;
            if (k >= same_id_rd_seq.rsp_q.size() || same_id_rd_seq.rsp_q[k].axi_data[0] !== exp_w0) begin
                `uvm_error("SAME_ID_RD_ORD", $sformatf(
                    "ARID=0x2 response[%0d] out of FIFO order: exp=0x%08h got=0x%08h",
                    k, exp_w0, (k < same_id_rd_seq.rsp_q.size()) ? same_id_rd_seq.rsp_q[k].axi_data[0] : 32'h0))
            end
        end

        //--------------------------------------------------------------------
        // Phase 3     : Force OOO BRESP
        // Config      : 0xF held 12 cycles while 0xA -> 0x5 -> 0x1 queue &
        //               return out-of-order
        //--------------------------------------------------------------------
        b_ooo_seq = axi_det_burst_seq#()::type_id::create("b_ooo_seq");
        b_ooo_seq.seq_version = target_version;
        b_ooo_seq.queue_burst_op(WRITE, 32'h0000_4000, 8'd0, 4'hF, 1'b1, 32'h1111_000F);
        b_ooo_seq.queue_burst_op(WRITE, 32'h0000_4040, 8'd0, 4'hA, 1'b1, 32'h1111_000A);
        b_ooo_seq.queue_burst_op(WRITE, 32'h0000_4080, 8'd0, 4'h5, 1'b1, 32'h1111_0005);
        b_ooo_seq.queue_burst_op(WRITE, 32'h0000_40C0, 8'd0, 4'h1, 1'b1, 32'h1111_0001);
        start_master_seq(b_ooo_seq, 0);

        //--------------------------------------------------------------------
        // Phase 4     : Strict Same-ID Write FIFO Ordering
        // Config      : AWID=0x7 overwrites 0x3000 4x -> final 0xBEEF_0004
        //               wins
        //--------------------------------------------------------------------
        same_id_wr_seq = axi_det_burst_seq#()::type_id::create("same_id_wr_seq");
        same_id_wr_seq.seq_version = target_version;
        if (is_rtl_dut_mode()) begin
            axi_det_burst_seq#() same_id_wr_chk_seq;
            for (int unsigned k = 0; k < 4; k++)
                same_id_wr_seq.queue_burst_op(WRITE, 32'h0000_3000, 8'd1, 4'h7, 1'b1, 32'hBEEF_0001 + k);
            start_master_seq(same_id_wr_seq, 0);

            same_id_wr_chk_seq = axi_det_burst_seq#()::type_id::create("same_id_wr_chk_seq");
            same_id_wr_chk_seq.seq_version = target_version;
            same_id_wr_chk_seq.queue_burst_op(READ, 32'h0000_3000, 8'd1, 4'h7);
            start_master_seq(same_id_wr_chk_seq, 0);

            if (same_id_wr_chk_seq.rsp_q.size() < 1 || same_id_wr_chk_seq.rsp_q[0].axi_data[0] !== 32'hBEEF_0004) begin
                `uvm_error("SAME_ID_WR_ORD", $sformatf(
                    "AWID=0x7 overwrite order violated: exp=0xBEEF0004 got=0x%08h",
                    (same_id_wr_chk_seq.rsp_q.size() >= 1) ? same_id_wr_chk_seq.rsp_q[0].axi_data[0] : 32'h0))
            end
        end else begin
            for (int unsigned k = 0; k < 4; k++)
                same_id_wr_seq.queue_burst_op(WRITE, 32'h0000_3000, 8'd1, 4'h7, 1'b1, 32'hBEEF_0001 + k);
            same_id_wr_seq.queue_burst_op(READ, 32'h0000_3000, 8'd1, 4'h7);
            start_master_seq(same_id_wr_seq, 0);

            if (same_id_wr_seq.rsp_q.size() < 5 || same_id_wr_seq.rsp_q[4].axi_data[0] !== 32'hBEEF_0004) begin
                `uvm_error("SAME_ID_WR_ORD", $sformatf(
                    "AWID=0x7 overwrite order violated: exp=0xBEEF0004 got=0x%08h",
                    (same_id_wr_seq.rsp_q.size() >= 5) ? same_id_wr_seq.rsp_q[4].axi_data[0] : 32'h0))
            end
        end

        `uvm_info(get_name(), $sformatf(
            "Same-ID & OOO Telemetry (%s): b_ooo_count=%0d | r_id_switches=%0d | same_id_rd=%0d",
            target_version.name(), b_ooo_count, r_id_switches, same_id_rd_seq.rsp_q.size()), UVM_LOW)

        if (p_sequencer != null && p_sequencer.slave_sqr[0] == null && is_rtl_dut_mode()) begin
            `uvm_info("OOO_ACTIVITY_INFO", "RTL_DUT_MODE=1: skipping OOO BRESP/R-interleave assertion for in-order RTL slave (same-ID FIFO checks passed)", UVM_LOW)
        end else if (b_ooo_count == 0 || r_id_switches == 0) begin
            `uvm_error("OOO_ACTIVITY_ERR", $sformatf(
                "Expected OOO BRESP and interleaved RDATA, got b_ooo=%0d r_switches=%0d",
                b_ooo_count, r_id_switches))
        end

        `uvm_info(get_name(), "=== Tier 7.3 Same-ID Ordering & OOO Response Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
