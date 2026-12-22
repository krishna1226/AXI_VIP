//------------------------------------------------------------------------------
// File        : axi_stress_mid_reset_pipelined_vseq.sv
// Component   : axi_stress_mid_reset_pipelined_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 6.2 Mid-Reset under 16-Deep Pipelining
// Author      : krishna.p
// Description : Drives 16-deep pipelined streaming traffic interrupted by a
//               TRIGGER_PACKETS mid-test reset, verifies in-flight discard,
//               scoreboard partial-drop filtering, memory wipe, and clean
//               post-reset recovery across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_MID_RESET_PIPELINED_VSEQ_SV
`define AXI_STRESS_MID_RESET_PIPELINED_VSEQ_SV

class axi_stress_mid_reset_pipelined_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_stress_mid_reset_pipelined_vseq)

    axi_version_e                  target_version = AXI4;
    axi_reset_telemetry_cb         reset_cb;
    axi_reset_matrix_master_driver#() drv_h;
    axi_master_vif_t               m_vif;
    axi_ref_model                  ref_h;
    axi_scoreboard                 scb_h;

    function new(string name = "axi_stress_mid_reset_pipelined_vseq");
        super.new(name);
    endfunction

    protected virtual task inject_partial_burst_samples();
        axi_slave_item_base_t  s_wr, s_rd;
        axi_master_item_base_t m_wr, m_rd;

        if (ref_h == null || scb_h == null) return;

        // Truncated WRITE & READ to ref_model partial-drop filter
        s_wr = axi_slave_item_base_t::type_id::create("mid_rst_trunc_slv_wr");
        s_wr.axi_kind         = WRITE;
        s_wr.axi_addr         = 32'h0000_9000;
        s_wr.axi_len          = 8'd7;
        s_wr.axi_size         = 3'd2;
        s_wr.axi_burst        = INCR;
        s_wr.axi_id           = 4'h1;
        s_wr.protocol_version = target_version;
        s_wr.axi_data         = new[3];
        s_wr.axi_wstrb        = new[3];
        ref_h.slave_sub[0].write(s_wr);

        s_rd = axi_slave_item_base_t::type_id::create("mid_rst_trunc_slv_rd");
        s_rd.axi_kind         = READ;
        s_rd.axi_addr         = 32'h0000_9040;
        s_rd.axi_len          = 8'd7;
        s_rd.axi_size         = 3'd2;
        s_rd.axi_burst        = INCR;
        s_rd.axi_id           = 4'h2;
        s_rd.protocol_version = target_version;
        s_rd.axi_data         = new[8];
        s_rd.axi_rresp        = new[2];
        ref_h.slave_sub[0].write(s_rd);

        // Truncated WRITE & READ to scoreboard partial-drop filter
        m_wr = axi_master_item_base_t::type_id::create("mid_rst_trunc_mst_wr");
        m_wr.axi_kind         = WRITE;
        m_wr.axi_addr         = 32'h0000_9100;
        m_wr.axi_len          = 8'd7;
        m_wr.axi_size         = 3'd2;
        m_wr.axi_burst        = INCR;
        m_wr.axi_id           = 4'h3;
        m_wr.protocol_version = target_version;
        m_wr.axi_data         = new[3];
        m_wr.axi_wstrb        = new[8];
        scb_h.master_sub[0].write(m_wr);

        m_rd = axi_master_item_base_t::type_id::create("mid_rst_trunc_mst_rd");
        m_rd.axi_kind         = READ;
        m_rd.axi_addr         = 32'h0000_9140;
        m_rd.axi_len          = 8'd7;
        m_rd.axi_size         = 3'd2;
        m_rd.axi_burst        = INCR;
        m_rd.axi_id           = 4'h4;
        m_rd.protocol_version = target_version;
        m_rd.axi_data         = new[2];
        m_rd.axi_rresp        = new[2];
        scb_h.master_sub[0].write(m_rd);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_stress_mid_reset_pipelined_vseq
    // Description : Drives 16-deep pipelined streaming traffic interrupted by
    //               a TRIGGER_PACKETS mid-test reset, verifies in-flight
    //               discard, scoreboard partial-drop filtering, memory wipe,
    //               and clean post-reset recovery across AXI4 and AXI3.
    // Knobs       : target_version=AXI4, reset_cb, drv_h, m_vif, ref_h, scb_h
    //--------------------------------------------------------------------------
    virtual task body();
        axi_reset_burst_seq#()     rst_burst;
        axi_burst_incr_seq_t       wipe_rd;
        axi_pipelined_stream_seq_t rec_seq;
        if (m_vif == null || reset_cb == null || drv_h == null || ref_h == null || scb_h == null) begin
            `uvm_fatal("MID_RST_CFG", "Missing required handle in axi_stress_mid_reset_pipelined_vseq")
        end

        `uvm_info(get_name(), $sformatf("=== Starting Tier 6.2 Mid-Reset 16-Deep Pipelined Sequence (%s) ===",
                                        target_version.name()), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Phase 1     : Fill 16-deep pipeline and interrupt mid-flight via
        //               TRIGGER_PACKETS=4 reset
        //--------------------------------------------------------------------
        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));
        rst_burst = axi_reset_burst_seq#()::type_id::create("pipe16_mid_reset_burst");
        rst_burst.seq_version = target_version;
        rst_burst.seq_addr    = 32'h0000_1000;
        rst_burst.seq_len     = 8'd7;
        rst_burst.num_trans   = 16;
        rst_burst.seq_kind         = WRITE;
        rst_burst.mix_raw          = 1'b1;
        rst_burst.avoid_raw_hazard = is_rtl_dut_mode();
        rst_burst.mon_vif          = m_vif;
        start_master_seq(rst_burst, 0);

        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));
        repeat (4) @(m_vif.mon_cb);

        //--------------------------------------------------------------------
        // Phase 2     : Exercise ref_model & scoreboard partial-drop filters
        //               on truncated bursts
        //--------------------------------------------------------------------
        inject_partial_burst_samples();

        //--------------------------------------------------------------------
        // Phase 3     : Verify STORAGE wipe at pre-reset address and run
        //               16-deep post-reset recovery stream
        //--------------------------------------------------------------------
        wipe_rd = axi_burst_incr_seq_t::type_id::create("post_rst_wipe_rd");
        if (!wipe_rd.randomize() with {
            seq_version == target_version;
            seq_mode    == SEQ_READ;
            seq_addr    == 32'h0000_1000;
            seq_len     == 8'd3;
            seq_size    == 3'd2;
            seq_id      == 4'h1;
        }) begin
            `uvm_fatal("RNDERR", "post_rst_wipe_rd randomization failed")
        end
        start_master_seq(wipe_rd, 0);

        rec_seq = axi_pipelined_stream_seq_t::type_id::create("post_rst_pipe16_rec");
        rec_seq.seq_version = target_version;
        rec_seq.seq_addr    = 32'h0000_4000;
        rec_seq.addr_stride = 32'h40;
        rec_seq.seq_len     = 8'd3;
        rec_seq.seq_size    = 3'd2;
        rec_seq.base_id     = 4'h0;
        rec_seq.id_mask     = 4'hf;
        rec_seq.rotate_ids  = 1'b1;
        rec_seq.num_trans   = 16;
        rec_seq.seq_mode    = SEQ_PAIRS;
        start_master_seq(rec_seq, 0);

        `uvm_info(get_name(), $sformatf(
            "Mid-Reset Pipelined Telemetry (%s): resets=%0d | pre_cb=%0d | post_cb=%0d | discarded=%0d | preserved=%0d",
            target_version.name(), drv_h.resets_executed,
            reset_cb.pre_reset_hits, reset_cb.post_reset_hits,
            drv_h.in_flight_discards, drv_h.queued_preserved), UVM_LOW)

        if (drv_h.resets_executed != 1) begin
            `uvm_error("MID_RST_CNT", $sformatf("Expected exactly 1 mid-test reset executed, got %0d", drv_h.resets_executed))
        end

        if (drv_h.in_flight_discards == 0) begin
            `uvm_error("MID_RST_DISC", "Expected in_flight_discards > 0 during 16-deep pipelined mid-reset")
        end

        if (p_sequencer != null && p_sequencer.slave_sqr[0] == null && is_rtl_dut_mode()) begin
            if (reset_cb.pre_reset_hits < 1 || reset_cb.post_reset_hits < 1) begin
                `uvm_error("MID_RST_CB", $sformatf("Expected pre/post reset callbacks >= 1 (master), got pre=%0d post=%0d",
                                                   reset_cb.pre_reset_hits, reset_cb.post_reset_hits))
            end
        end else if (reset_cb.pre_reset_hits != 2 || reset_cb.post_reset_hits != 2) begin
            `uvm_error("MID_RST_CB", $sformatf("Expected pre/post reset callbacks == 2 (master+slave), got pre=%0d post=%0d",
                                               reset_cb.pre_reset_hits, reset_cb.post_reset_hits))
        end

        `uvm_info(get_name(), "=== Tier 6.2 Mid-Reset 16-Deep Pipelined Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
