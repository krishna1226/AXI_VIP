//------------------------------------------------------------------------------
// File        : axi_multi_lane_cov_closure_vseq.sv
// Component   : axi_multi_lane_cov_closure_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: 4-Lane Hardened Coverage Closure
// Author      : krishna.p
// Description : Drives balanced 4-lane stimulus in STORAGE mode with error map,
//               unaligned/ID/size/burst/strobe closure, dynamic has_checks=0
//               active-bus triggering, AXI3 WID interleaving, W-before-AW,
//               and synchronized 4-lane reset-phase corner triggers.
//------------------------------------------------------------------------------

`ifndef AXI_MULTI_LANE_COV_CLOSURE_VSEQ_SV
`define AXI_MULTI_LANE_COV_CLOSURE_VSEQ_SV

class axi_cov_closure_master_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_reset_matrix_master_driver#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_component_param_utils(axi_cov_closure_master_driver#(ADDR_WIDTH, DATA_WIDTH))

    bit bready_stall_en = 1'b0;
    bit rready_stall_en = 1'b0;

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function int unsigned hook_bready_delay();
        if (bready_stall_en && agent_config != null && agent_config.get_enable_drive_delays())
            return 25;
        return 0;
    endfunction

    virtual function int unsigned hook_rready_delay();
        if (rready_stall_en && agent_config != null && agent_config.get_enable_drive_delays())
            return 25;
        return 0;
    endfunction

endclass

class axi_cov_closure_slave_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_exokay_storage_slave_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_cov_closure_slave_seq#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned b_delay_cycles = 0;
    int unsigned r_delay_cycles = 0;

    function new(string name = "axi_cov_closure_slave_seq");
        super.new(name);
    endfunction

    virtual function int unsigned hook_bvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        return b_delay_cycles;
    endfunction

    virtual function int unsigned hook_rvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req, int unsigned beat_idx);
        return r_delay_cycles;
    endfunction

endclass

class axi_cov_closure_master_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_cov_closure_master_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e seq_version = AXI4;
    int unsigned  phase_sel   = 0;

    function new(string name = "axi_cov_closure_master_seq");
        super.new(name);
    endfunction

    protected function bit [3:0] pick_id_bucket(int unsigned idx);
        case (idx % 3)
            0: return idx[1:0];
            1: return 4'd4 + {1'b0, idx[2:0]};
            default: return 4'd12 + idx[1:0];
        endcase
    endfunction

    protected task run_single_txn(
        axi_trans_kind_e              kind,
        bit [ADDR_WIDTH-1:0]          addr,
        bit [7:0]                     len,
        bit [2:0]                     size,
        axi_burst_e                   burst,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id,
        bit                           use_custom_strb = 1'b0,
        int unsigned                  strb_pat_mode   = 0
    );
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        uvm_sequence_item rsp;
        bit [(DATA_WIDTH/8)-1:0] pat_s;

        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("cov_item");
        start_item(item);
        if (!item.randomize() with {
            protocol_version == seq_version;
            axi_kind         == kind;
            axi_addr         == addr;
            axi_len          == len;
            axi_size         == size;
            axi_burst        == burst;
            axi_id           == id;
            if (seq_version == AXI3 && kind == WRITE) {
                axi_wid == id;
            }
        }) `uvm_fatal("RNDERR", "Coverage closure item randomization failed")

        if (kind == WRITE) begin
            if (!use_custom_strb) begin
                item.calculate_wstrb(STRB_FULL);
            end else begin
                foreach (item.axi_wstrb[b]) begin
                    case (strb_pat_mode)
                        0:       pat_s = '0;
                        1:       pat_s = (size == 3'd1) ? ((b % 2) ? (DATA_WIDTH/8)'('h4) : (DATA_WIDTH/8)'('h1)) : ((DATA_WIDTH/8)'('h1) << (b % 4));
                        2:       pat_s = (b % 2) ? (DATA_WIDTH/8)'('hC) : (DATA_WIDTH/8)'('h3);
                        default: pat_s = (b % 2) ? (DATA_WIDTH/8)'('hA) : (DATA_WIDTH/8)'('h5);
                    endcase
                    item.axi_wstrb[b] = pat_s;
                end
            end
        end

        finish_item(item);
        get_response(rsp);
    endtask

    protected task run_wr_rd_pair(
        bit [ADDR_WIDTH-1:0]            addr,
        bit [7:0]                       len,
        bit [2:0]                       size,
        axi_burst_e                     burst,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id
    );
        run_single_txn(WRITE, addr, len, size, burst, id);
        run_single_txn(READ,  addr, len, size, burst, id);
    endtask

    protected task run_phase_err_resp();
        for (int unsigned i = 0; i < 4; i++) begin
            bit [3:0] tid = i[3:0];
            run_wr_rd_pair('h0000_1A00, 8'd3, 3'd2, INCR, tid);
            run_wr_rd_pair('h0000_1B00, 8'd3, 3'd2, INCR, tid);
            run_wr_rd_pair('h0000_1C00, 8'd3, 3'd2, INCR, tid);
            run_wr_rd_pair('h0000_1D00, 8'd7, 3'd2, INCR, tid);
        end
    endtask

    protected task run_phase_latency_pairs();
        for (int unsigned i = 0; i < 8; i++)
            run_wr_rd_pair('h0000_2000 + (i * 'h20), 8'd1, 3'd2, INCR, i[3:0]);
    endtask

    protected task run_phase_protocol_and_strb();
        bit [7:0]   fix_lens[3];
        bit [7:0]   wrap_lens[4];
        bit [ADDR_WIDTH-1:0] all_ones   = {ADDR_WIDTH{1'b1}};
        bit [ADDR_WIDTH-1:0] bus_mask   = ADDR_WIDTH'(DATA_WIDTH / 8) - ADDR_WIDTH'(1);
        bit [ADDR_WIDTH-1:0] top_word   = all_ones & ~bus_mask;
        bit [ADDR_WIDTH-1:0] top_incr16 = all_ones & ~ADDR_WIDTH'(15);
        bit [ADDR_WIDTH-1:0] top_wrap   = (all_ones & ~ADDR_WIDTH'(15)) + ADDR_WIDTH'(4);

        fix_lens  = '{8'd0, 8'd3, 8'd7};
        wrap_lens = '{8'd1, 8'd3, 8'd7, 8'd15};

        // 222 WR+RD pairs hitting size 0/1/2, LSB 01/10/11/00, page_base, and ID low/mid/high
        for (int unsigned i = 0; i < 54; i++) begin
            run_wr_rd_pair('h0000_3001 + ((i % 4) * 'h10), 8'd1, 3'd0, INCR, pick_id_bucket(i));
            run_wr_rd_pair('h0000_3002 + ((i % 4) * 'h10), 8'd1, 3'd1, INCR, pick_id_bucket(i + 1));
            run_wr_rd_pair('h0000_3003 + ((i % 4) * 'h10), 8'd1, 3'd0, INCR, pick_id_bucket(i + 2));
        end
        for (int unsigned i = 0; i < 60; i++)
            run_wr_rd_pair('h0000_4000, 8'd1, 3'd2, INCR, pick_id_bucket(i));

        // Back-to-back WR->WR and RD->RD transitions
        for (int unsigned i = 0; i < 30; i++)
            run_single_txn(WRITE, 'h0000_4100 + ((i % 8) * 'h10), 8'd0, 3'd2, INCR, pick_id_bucket(i));
        for (int unsigned i = 0; i < 30; i++)
            run_single_txn(READ, 'h0000_4100 + ((i % 8) * 'h10), 8'd0, 3'd2, INCR, pick_id_bucket(i));

        // FIXED burst x size (0,1,2) x len (0,3,7) matrix
        for (int unsigned sz = 0; sz < 3; sz++) begin
            foreach (fix_lens[li]) begin
                for (int unsigned k = 0; k < 4; k++)
                    run_wr_rd_pair('h0000_5000, fix_lens[li], sz[2:0], FIXED, pick_id_bucket(k + li));
            end
        end

        // WRAP burst x size (0,1,2) x wrap_len (1,3,7,15) matrix
        for (int unsigned sz = 0; sz < 3; sz++) begin
            foreach (wrap_lens[wi]) begin
                for (int unsigned k = 0; k < 2; k++)
                    run_wr_rd_pair('h0000_6000, wrap_lens[wi], sz[2:0], WRAP, pick_id_bucket(k + wi));
            end
        end

        // Exact 4KB reach boundary (0x1FC0 + 64B = 0x2000; 0x1Fxx is OKAY in error map)
        for (int unsigned i = 0; i < 4; i++)
            run_wr_rd_pair('h0000_1FC0, 8'd15, 3'd2, INCR, i[3:0]);

        // AXI4 extended high [64:254] & maximum length 255 INCR
        if (seq_version == AXI4) begin
            for (int unsigned i = 0; i < 4; i++) begin
                run_wr_rd_pair('h0000_7400, 8'd127, 3'd2, INCR, i[3:0]);
                run_wr_rd_pair('h0000_7000, 8'd255, 3'd2, INCR, i[3:0]);
            end
        end

        // Top-of-address-space bursts
        for (int unsigned i = 0; i < 2; i++) begin
            run_wr_rd_pair(top_incr16, 8'd3, 3'd2, INCR,  4'h0);
            run_wr_rd_pair(top_word,   8'd3, 3'd2, FIXED, 4'h1);
            run_wr_rd_pair(top_wrap,   8'd3, 3'd2, WRAP,  4'h2);
        end

        // Write strobe size x pattern matrix + multi-lane >= 100 beats per run
        for (int unsigned i = 0; i < 2; i++) begin
            run_single_txn(WRITE, 'h0000_2100, 8'd3, 3'd0, INCR, i[3:0], 1'b0, 0);
            run_single_txn(WRITE, 'h0000_2140, 8'd3, 3'd1, INCR, i[3:0], 1'b1, 1);
            run_single_txn(WRITE, 'h0000_2180, 8'd3, 3'd2, INCR, i[3:0], 1'b1, 1);
            run_single_txn(WRITE, 'h0000_21C0, 8'd3, 3'd2, INCR, i[3:0], 1'b1, 0);
        end
        for (int unsigned i = 0; i < 15; i++) begin
            run_single_txn(WRITE, 'h0000_2200, 8'd3, 3'd2, INCR, pick_id_bucket(i), 1'b1, 2);
            run_single_txn(WRITE, 'h0000_2240, 8'd3, 3'd2, INCR, pick_id_bucket(i), 1'b1, 3);
        end
    endtask

    protected task run_phase_checks_off_active();
        for (int unsigned i = 0; i < 2; i++)
            run_wr_rd_pair('h0000_2500 + (i * 'h20), 8'd3, 3'd2, INCR, i[3:0]);
    endtask

    virtual task body();
        set_response_queue_depth(-1);
        case (phase_sel)
            0:       run_phase_err_resp();
            1:       run_phase_latency_pairs();
            2:       run_phase_protocol_and_strb();
            default: run_phase_checks_off_active();
        endcase
    endtask

endclass

class axi_multi_lane_cov_closure_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_multi_lane_cov_closure_vseq)

    axi_version_e                      target_version = AXI4;
    axi_reset_telemetry_cb             reset_cb[4];
    axi_reset_matrix_master_driver#()  drv_h[4];
    axi_cov_closure_master_driver#()   clos_drv_h[4];
    axi_phase_stall_slave_driver#()    slv_drv_h[4];
    axi_master_agent_config_t          m_cfg[4];
    axi_slave_agent_config_t           s_cfg[4];
    axi_master_vif_t                   m_vif[4];
    axi_slave_vif_t                    s_vif[4];

    function new(string name = "axi_multi_lane_cov_closure_vseq");
        super.new(name);
    endfunction

    protected task wait_lane_resets(int unsigned l, int unsigned target_cnt);
        for (int unsigned cyc = 0; cyc < 500; cyc++) begin
            @(m_vif[l].mon_cb);
            if (drv_h[l].resets_executed >= target_cnt && m_vif[l].reset_n === 1'b1) break;
        end
        repeat (3) @(m_vif[l].mon_cb);
    endtask

    protected task run_lane_phase(int unsigned ph, int unsigned l);
        axi_cov_closure_master_seq#() mseq;
        mseq = axi_cov_closure_master_seq#()::type_id::create($sformatf("closure_ph%0d_l%0d", ph, l));
        mseq.seq_version = target_version;
        mseq.phase_sel   = ph;
        start_master_seq(mseq, l);
    endtask

    protected task run_lane_reset_burst(
        int unsigned     l,
        bit [31:0]       addr,
        bit [7:0]        len,
        axi_trans_kind_e kind,
        bit           use_fix_id,
        bit [3:0]     fix_id,
        int unsigned  target_rst_cnt
    );
        axi_reset_burst_seq#() rseq;
        rseq = axi_reset_burst_seq#()::type_id::create($sformatf("rst_c%0d_l%0d", target_rst_cnt, l));
        rseq.seq_version  = target_version;
        rseq.seq_addr     = addr;
        rseq.seq_len      = len;
        rseq.num_trans    = 8;
        rseq.seq_kind     = kind;
        rseq.use_fixed_id = use_fix_id;
        rseq.fixed_id     = fix_id;
        rseq.mon_vif      = m_vif[l];
        start_master_seq(rseq, l);
        wait_lane_resets(l, target_rst_cnt);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_multi_lane_cov_closure_vseq
    // Description : Drives balanced 4-lane stimulus in STORAGE mode with
    //               error map, unaligned/ID/size/burst/strobe closure,
    //               dynamic has_checks=0 active-bus triggering, AXI3 WID
    //               interleaving, W-before-AW, and synchronized 4-lane
    //               reset-phase corner triggers.
    // Knobs       : target_version=AXI4, reset_cb[4], drv_h[4],
    //               clos_drv_h[4], slv_drv_h[4], m_cfg[4], s_cfg[4],
    //               m_vif[4], s_vif[4]
    //--------------------------------------------------------------------------
    virtual task body();
        axi_cov_closure_slave_seq#() slv_seq[4];
        for (int unsigned l = 0; l < 4; l++) begin
            if (m_vif[l] == null || s_vif[l] == null || reset_cb[l] == null ||
                drv_h[l] == null || slv_drv_h[l] == null || m_cfg[l] == null || s_cfg[l] == null) begin
                `uvm_fatal("CLOS4_CFG", $sformatf("Missing required handle for lane %0d", l))
            end
            slv_seq[l] = axi_cov_closure_slave_seq#()::type_id::create($sformatf("closure_slv_%0d", l));
            slv_drv_h[l].aw_stall_en = 1'b0;
            drv_h[l].max_resets      = 4;
            drv_h[l].reset_arm_ready = 1'b0;
        end

        fork
            start_slave_seq(slv_seq[0], 0);
            start_slave_seq(slv_seq[1], 1);
            start_slave_seq(slv_seq[2], 2);
            start_slave_seq(slv_seq[3], 3);
        join_none

        for (int unsigned l = 0; l < 4; l++)
            @(m_vif[l].mon_cb iff (m_vif[l].reset_n === 1'b1));

        //--------------------------------------------------------------------
        // Phase 1a    : Error map & mixed RRESP across all 4 lanes
        //--------------------------------------------------------------------
        fork
            run_lane_phase(0, 0);
            run_lane_phase(0, 1);
            run_lane_phase(0, 2);
            run_lane_phase(0, 3);
        join

        //--------------------------------------------------------------------
        // Phase 1b    : Backpressured (>=21c) and Normal (5..20c) slave
        //               latency across all 4 lanes
        //--------------------------------------------------------------------
        for (int unsigned l = 0; l < 4; l++) begin
            slv_seq[l].b_delay_cycles = 22;
            slv_seq[l].r_delay_cycles = 22;
        end
        fork
            run_lane_phase(1, 0);
            run_lane_phase(1, 1);
            run_lane_phase(1, 2);
            run_lane_phase(1, 3);
        join

        for (int unsigned l = 0; l < 4; l++) begin
            slv_seq[l].b_delay_cycles = 7;
            slv_seq[l].r_delay_cycles = 7;
        end
        fork
            run_lane_phase(1, 0);
            run_lane_phase(1, 1);
            run_lane_phase(1, 2);
            run_lane_phase(1, 3);
        join

        for (int unsigned l = 0; l < 4; l++) begin
            slv_seq[l].b_delay_cycles = 0;
            slv_seq[l].r_delay_cycles = 0;
        end

        //--------------------------------------------------------------------
        // Phase 2     : Protocol, size, unaligned LSB, ID, page_base, FIXED,
        //               WRAP, 4K, OOB, WSTRB
        //--------------------------------------------------------------------
        fork
            run_lane_phase(2, 0);
            run_lane_phase(2, 1);
            run_lane_phase(2, 2);
            run_lane_phase(2, 3);
        join

        //--------------------------------------------------------------------
        // Phase 3     : Active bus traffic under has_checks=0 to trigger
        //               cov_checks_disabled_active_bus
        //--------------------------------------------------------------------
        for (int unsigned l = 0; l < 4; l++) begin
            m_vif[l].has_checks = 1'b0;
            s_vif[l].has_checks = 1'b0;
        end
        fork
            run_lane_phase(3, 0);
            run_lane_phase(3, 1);
            run_lane_phase(3, 2);
            run_lane_phase(3, 3);
        join
        for (int unsigned l = 0; l < 4; l++) begin
            m_vif[l].has_checks = 1'b1;
            s_vif[l].has_checks = 1'b1;
        end

        //--------------------------------------------------------------------
        // Phase 4     : AXI3 WID write beat interleaving across all 4 lanes
        //--------------------------------------------------------------------
        if (target_version == AXI3) begin
            axi_axi3_w_interleave_master_seq#() ilv[4];
            for (int unsigned l = 0; l < 4; l++) begin
                ilv[l] = axi_axi3_w_interleave_master_seq#()::type_id::create($sformatf("ilv4_l%0d", l));
                ilv[l].num_ids = 4;
            end
            fork
                start_master_seq(ilv[0], 0);
                start_master_seq(ilv[1], 1);
                start_master_seq(ilv[2], 2);
                start_master_seq(ilv[3], 3);
            join
        end

        //--------------------------------------------------------------------
        // Phase 5     : Switch master to zero-delay for deterministic early-W
        //               and reset-phase corners
        //--------------------------------------------------------------------
        for (int unsigned l = 0; l < 4; l++) begin
            m_cfg[l].set_enable_drive_delays(1'b0);
            slv_drv_h[l].aw_stall_en = 1'b1;
        end
        begin
            axi_w_first_master_seq#() wf[4];
            for (int unsigned l = 0; l < 4; l++) begin
                wf[l] = axi_w_first_master_seq#()::type_id::create($sformatf("wf4_l%0d", l));
                wf[l].seq_version  = target_version;
                wf[l].seq_addr     = 32'h0000_8000;
                wf[l].seq_len      = 8'd3;
                wf[l].num_trans    = 4;
                wf[l].use_fixed_id = (target_version == AXI3);
                wf[l].fixed_id     = 4'h2;
            end
            fork
                start_master_seq(wf[0], 0);
                start_master_seq(wf[1], 1);
                start_master_seq(wf[2], 2);
                start_master_seq(wf[3], 3);
            join
        end

        //--------------------------------------------------------------------
        // Phase 6a    : Reset during held BVALID (master BREADY=0 for 25c) on
        //               all 4 lanes
        //--------------------------------------------------------------------
        for (int unsigned l = 0; l < 4; l++) begin
            m_cfg[l].set_enable_drive_delays(1'b1);
            if (clos_drv_h[l] != null) begin
                clos_drv_h[l].bready_stall_en = 1'b1;
                clos_drv_h[l].rready_stall_en = 1'b0;
            end
            slv_drv_h[l].aw_stall_en  = 1'b0;
            slv_seq[l].b_delay_cycles = 0;
            slv_seq[l].r_delay_cycles = 0;
            reset_cb[l].rearm();
            reset_cb[l].set_trigger_cycles(12);
            reset_cb[l].set_duration_cycles(4);
            drv_h[l].arm_next_reset();
        end
        fork
            run_lane_reset_burst(0, 32'h0000_1000, 8'd0, WRITE, 1'b0, 4'h0, 1);
            run_lane_reset_burst(1, 32'h0000_1000, 8'd0, WRITE, 1'b0, 4'h0, 1);
            run_lane_reset_burst(2, 32'h0000_1000, 8'd0, WRITE, 1'b0, 4'h0, 1);
            run_lane_reset_burst(3, 32'h0000_1000, 8'd0, WRITE, 1'b0, 4'h0, 1);
        join

        //--------------------------------------------------------------------
        // Phase 6b    : Reset during held RVALID (master RREADY=0 for 25c) on
        //               all 4 lanes
        //--------------------------------------------------------------------
        for (int unsigned l = 0; l < 4; l++) begin
            if (clos_drv_h[l] != null) begin
                clos_drv_h[l].bready_stall_en = 1'b0;
                clos_drv_h[l].rready_stall_en = 1'b1;
            end
            slv_seq[l].b_delay_cycles = 0;
            slv_seq[l].r_delay_cycles = 0;
            reset_cb[l].rearm();
            reset_cb[l].set_trigger_cycles(10);
            reset_cb[l].set_duration_cycles(4);
            drv_h[l].arm_next_reset();
        end
        fork
            run_lane_reset_burst(0, 32'h0000_2000, 8'd0, READ, 1'b0, 4'h0, 2);
            run_lane_reset_burst(1, 32'h0000_2000, 8'd0, READ, 1'b0, 4'h0, 2);
            run_lane_reset_burst(2, 32'h0000_2000, 8'd0, READ, 1'b0, 4'h0, 2);
            run_lane_reset_burst(3, 32'h0000_2000, 8'd0, READ, 1'b0, 4'h0, 2);
        join

        //--------------------------------------------------------------------
        // Phase 6c    : Reset during AW-stall on all 4 lanes
        //--------------------------------------------------------------------
        for (int unsigned l = 0; l < 4; l++) begin
            m_cfg[l].set_enable_drive_delays(1'b0);
            if (clos_drv_h[l] != null) begin
                clos_drv_h[l].bready_stall_en = 1'b0;
                clos_drv_h[l].rready_stall_en = 1'b0;
            end
            slv_seq[l].r_delay_cycles = 0;
            slv_drv_h[l].aw_stall_en  = 1'b1;
            reset_cb[l].rearm();
            reset_cb[l].set_trigger_cycles(10);
            reset_cb[l].set_duration_cycles(4);
            drv_h[l].arm_next_reset();
        end
        fork
            run_lane_reset_burst(0, 32'h0000_3000, 8'd3, WRITE, (target_version == AXI3), 4'h2, 3);
            run_lane_reset_burst(1, 32'h0000_3000, 8'd3, WRITE, (target_version == AXI3), 4'h2, 3);
            run_lane_reset_burst(2, 32'h0000_3000, 8'd3, WRITE, (target_version == AXI3), 4'h2, 3);
            run_lane_reset_burst(3, 32'h0000_3000, 8'd3, WRITE, (target_version == AXI3), 4'h2, 3);
        join

        //--------------------------------------------------------------------
        // Phase 6d    : Reset during W-active phase on all 4 lanes
        //--------------------------------------------------------------------
        for (int unsigned l = 0; l < 4; l++) begin
            slv_drv_h[l].aw_stall_en = 1'b0;
            reset_cb[l].rearm();
            reset_cb[l].set_trigger_cycles(5);
            reset_cb[l].set_duration_cycles(4);
            drv_h[l].arm_next_reset();
        end
        fork
            run_lane_reset_burst(0, 32'h0000_4000, 8'd15, WRITE, 1'b0, 4'h0, 4);
            run_lane_reset_burst(1, 32'h0000_4000, 8'd15, WRITE, 1'b0, 4'h0, 4);
            run_lane_reset_burst(2, 32'h0000_4000, 8'd15, WRITE, 1'b0, 4'h0, 4);
            run_lane_reset_burst(3, 32'h0000_4000, 8'd15, WRITE, 1'b0, 4'h0, 4);
        join

        //--------------------------------------------------------------------
        // Phase 7     : Clean post-reset recovery verification across all 4
        //               lanes
        //--------------------------------------------------------------------
        s_cfg[0].set_enable_drive_delays(1'b0);
        s_cfg[1].set_enable_drive_delays(1'b0);
        s_cfg[2].set_enable_drive_delays(1'b0);
        s_cfg[3].set_enable_drive_delays(1'b0);
        fork
            run_lane_phase(3, 0);
            run_lane_phase(3, 1);
            run_lane_phase(3, 2);
            run_lane_phase(3, 3);
        join

        `uvm_info(get_name(), $sformatf(
            "4-Lane Hardened Coverage Closure complete (%s)", target_version.name()), UVM_LOW)
    endtask

endclass

`endif
