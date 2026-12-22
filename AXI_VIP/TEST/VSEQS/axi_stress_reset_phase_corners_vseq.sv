//------------------------------------------------------------------------------
// File        : axi_stress_reset_phase_corners_vseq.sv
// Component   : axi_stress_reset_phase_corners_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 6.7 Reset Phase Stalls & Callback Corners
// Author      : krishna.p
// Description : Exercises mid-test resets specifically inside B-channel stall,
//               R-channel stall, and AW-channel stall (W-before-AW, Bug #5),
//               plus delete_reset_cb(), active_drive_enabled=0 observation,
//               and Bug #7 slave enable_drive_delays=0 uniform gating.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_RESET_PHASE_CORNERS_VSEQ_SV
`define AXI_STRESS_RESET_PHASE_CORNERS_VSEQ_SV

class axi_phase_stall_slave_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_base_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_phase_stall_slave_seq#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned stall_mode = 0;

    function new(string name = "axi_phase_stall_slave_seq");
        super.new(name);
    endfunction

    virtual function int unsigned hook_bvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        return (stall_mode == 0) ? 14 : 0;
    endfunction

    virtual function int unsigned hook_rvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req, int unsigned beat_idx);
        return (stall_mode == 1) ? 14 : 0;
    endfunction

endclass

class axi_phase_stall_slave_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_component_param_utils(axi_phase_stall_slave_driver#(ADDR_WIDTH, DATA_WIDTH))

    bit aw_stall_en = 1'b0;

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function int unsigned hook_awready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        if (aw_stall_en && agent_config != null && agent_config.get_enable_drive_delays())
            return 14;
        return 0;
    endfunction

    virtual function int unsigned hook_wready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        return 0;
    endfunction

    virtual function int unsigned hook_arready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        return 0;
    endfunction

endclass

class axi_stress_reset_phase_corners_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_stress_reset_phase_corners_vseq)

    axi_version_e                      target_version = AXI4;
    axi_reset_telemetry_cb             reset_cb;
    axi_reset_telemetry_cb             passive_cb;
    axi_reset_matrix_master_driver#()  drv_h;
    axi_phase_stall_slave_driver#()    slv_drv_h;
    axi_master_agent#()                m_agent_h;
    axi_slave_agent#()                 s_agent_h;
    axi_slave_agent_config_t           s_cfg;
    axi_master_vif_t                   m_vif;

    int unsigned passive_hits_before_delete = 0;
    int unsigned passive_hits_after_delete  = 0;
    int unsigned recovery_pairs_done        = 0;

    function new(string name = "axi_stress_reset_phase_corners_vseq");
        super.new(name);
    endfunction

    protected task wait_resets_reach(int unsigned target_cnt);
        for (int unsigned cyc = 0; cyc < 500; cyc++) begin
            @(m_vif.mon_cb);
            if (drv_h.resets_executed >= target_cnt && m_vif.reset_n === 1'b1) break;
        end
        repeat (3) @(m_vif.mon_cb);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_stress_reset_phase_corners_vseq
    // Description : Exercises mid-test resets specifically inside B-channel
    //               stall, R-channel stall, and AW-channel stall
    //               (W-before-AW), plus delete_reset_cb(),
    //               active_drive_enabled=0 observation, and slave
    //               enable_drive_delays=0 uniform gating.
    // Knobs       : target_version=AXI4, reset_cb, passive_cb, drv_h,
    //               slv_drv_h, m_agent_h, s_agent_h, s_cfg, m_vif,
    //               passive_hits_before_delete=0,
    //               passive_hits_after_delete=0, recovery_pairs_done=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_phase_stall_slave_seq#() slv_seq;
        axi_reset_burst_seq#()       burst_seq;
        axi_burst_incr_seq_t         rec_pair;
        if (m_vif == null || reset_cb == null || passive_cb == null || drv_h == null || slv_drv_h == null || s_cfg == null) begin
            `uvm_fatal("RST67_CFG", "Missing required handle in axi_stress_reset_phase_corners_vseq")
            return;
        end

        slv_seq = axi_phase_stall_slave_seq#()::type_id::create("phase_stall_slv_seq");
        fork
            start_slave_seq(slv_seq, 0);
        join_none

        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));

        //--------------------------------------------------------------------
        // Phase 1     : Mid-reset during B-channel stall
        // Config      : stall_mode=0 -> 14c BVALID delay
        //--------------------------------------------------------------------
        slv_seq.stall_mode    = 0;
        slv_drv_h.aw_stall_en = 1'b0;
        burst_seq = axi_reset_burst_seq#()::type_id::create("rst_b_stall_seq");
        burst_seq.seq_version = target_version;
        burst_seq.seq_addr    = 32'h0000_1000;
        burst_seq.seq_len     = 8'd3;
        burst_seq.num_trans   = 8;
        burst_seq.seq_kind    = WRITE;
        burst_seq.mon_vif     = m_vif;
        start_master_seq(burst_seq, 0);
        wait_resets_reach(1);

        //--------------------------------------------------------------------
        // Phase 2     : Mid-reset during R-channel stall
        // Config      : stall_mode=1 -> 14c RVALID delay
        //--------------------------------------------------------------------
        slv_seq.stall_mode    = 1;
        slv_drv_h.aw_stall_en = 1'b0;
        reset_cb.rearm();
        reset_cb.set_trigger_cycles(14);
        reset_cb.set_duration_cycles(4);
        drv_h.reset_arm_ready = 1'b1;

        burst_seq = axi_reset_burst_seq#()::type_id::create("rst_r_stall_seq");
        burst_seq.seq_version = target_version;
        burst_seq.seq_addr    = 32'h0000_2000;
        burst_seq.seq_len     = 8'd3;
        burst_seq.num_trans   = 8;
        burst_seq.seq_kind    = READ;
        burst_seq.mon_vif     = m_vif;
        start_master_seq(burst_seq, 0);
        wait_resets_reach(2);

        //--------------------------------------------------------------------
        // Phase 3     : Mid-reset during AW-channel stall / W-before-AW
        //--------------------------------------------------------------------
        slv_seq.stall_mode    = 2;
        slv_drv_h.aw_stall_en = 1'b1;
        reset_cb.rearm();
        reset_cb.set_trigger_cycles(10);
        reset_cb.set_duration_cycles(4);
        drv_h.reset_arm_ready = 1'b1;

        burst_seq = axi_reset_burst_seq#()::type_id::create("rst_aw_stall_seq");
        burst_seq.seq_version  = target_version;
        burst_seq.seq_addr     = 32'h0000_3000;
        burst_seq.seq_len      = 8'd3;
        burst_seq.num_trans    = 8;
        burst_seq.seq_kind     = WRITE;
        burst_seq.use_fixed_id = (target_version == AXI3);
        burst_seq.fixed_id     = 4'h2;
        burst_seq.mon_vif      = m_vif;
        start_master_seq(burst_seq, 0);
        wait_resets_reach(3);

        //--------------------------------------------------------------------
        // Phase 4     : Verify active_drive_enabled=0 passive callback
        //               observed 3 resets, then delete_reset_cb()
        //--------------------------------------------------------------------
        passive_hits_before_delete = passive_cb.pre_reset_hits;
        if (m_agent_h != null) m_agent_h.delete_reset_cb(passive_cb);
        if (s_agent_h != null) s_agent_h.delete_reset_cb(passive_cb);
        drv_h.set_reset_cb(reset_cb);

        slv_drv_h.aw_stall_en = 1'b0;
        reset_cb.rearm();
        reset_cb.set_trigger_cycles(5);
        reset_cb.set_duration_cycles(4);
        drv_h.reset_arm_ready = 1'b1;
        wait_resets_reach(4);
        passive_hits_after_delete = passive_cb.pre_reset_hits;

        //--------------------------------------------------------------------
        // Phase 5     : Disable enable_drive_delays uniformly while keeping
        //               hook_bvalid_delay=14, verify recovery
        //--------------------------------------------------------------------
        s_cfg.set_enable_drive_delays(1'b0);
        slv_seq.stall_mode = 0;
        for (int unsigned p = 0; p < 4; p++) begin
            rec_pair = axi_burst_incr_seq_t::type_id::create($sformatf("rst67_rec_%0d", p));
            rec_pair.seq_mode    = SEQ_PAIRS;
            rec_pair.seq_version = target_version;
            rec_pair.seq_addr    = 32'h0000_4000 + (p * 32'h40);
            rec_pair.seq_len     = 8'd3;
            rec_pair.seq_id      = p[3:0];
            start_master_seq(rec_pair, 0);
            recovery_pairs_done++;
        end

        `uvm_info(get_name(), $sformatf(
            "Tier 6.7 completed (%s): resets=%0d passive_pre=%0d->%0d rec_pairs=%0d",
            target_version.name(), drv_h.resets_executed,
            passive_hits_before_delete, passive_hits_after_delete, recovery_pairs_done), UVM_LOW)
    endtask

endclass

`endif
