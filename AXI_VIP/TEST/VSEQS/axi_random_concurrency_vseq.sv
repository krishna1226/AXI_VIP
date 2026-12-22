//------------------------------------------------------------------------------
// File        : axi_random_concurrency_vseq.sv
// Component   : axi_random_concurrency_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 3 Random Concurrency & All-4-Delay Mix
// Author      : krishna.p
// Description : Virtual sequence orchestrating all 4 VIP delay types
//               (pre/post_drive_delay callback, slave READY backpressure,
//               slave BVALID/RVALID latencies, master BREADY/RREADY stalls)
//               with dynamic delay toggling and 120 mixed pipelined WR/RD txns.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_CONCURRENCY_VSEQ_SV
`define AXI_RANDOM_CONCURRENCY_VSEQ_SV

// Non-resetting callback subclass exercising pre_drive and post_drive cycle delays
class axi_delay_only_cb extends axi_reset_cb;

    `uvm_object_utils(axi_delay_only_cb)

    axi_master_vif_t clk_vif;
    int unsigned     pre_delay_hits  = 0;
    int unsigned     post_delay_hits = 0;

    function new(string name = "axi_delay_only_cb");
        super.new(name);
    endfunction

    virtual task pre_drive(uvm_component comp, uvm_sequence_item item = null);
        if (pre_drive_delay > 0 && clk_vif != null) begin
            pre_delay_hits++;
            repeat (pre_drive_delay) @(clk_vif.mon_cb);
        end
    endtask

    virtual task post_drive(uvm_component comp, uvm_sequence_item item = null);
        if (post_drive_delay > 0 && clk_vif != null) begin
            post_delay_hits++;
            repeat (post_drive_delay) @(clk_vif.mon_cb);
        end
    endtask

endclass

class axi_random_concurrency_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_random_concurrency_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e            target_version = AXI4;

    // Configuration handles & delay-only callback provided by testcase
    axi_master_agent_config_t m_cfg;
    axi_slave_agent_config_t  s_cfg;
    axi_delay_only_cb         delay_cb;

    // Toggle telemetry
    int unsigned              delay_on_cnt  = 0;
    int unsigned              delay_off_cnt = 0;

    function new(string name = "axi_random_concurrency_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_random_concurrency_vseq
    // Description : Orchestrating all 4 VIP delay types (pre/post_drive_delay
    //               callback, slave READY backpressure, slave BVALID/RVALID
    //               latencies, master BREADY/RREADY stalls) with dynamic
    //               delay toggling and 120 mixed pipelined WR/RD txns.
    // Knobs       : target_version=AXI4, m_cfg, s_cfg, delay_cb,
    //               delay_on_cnt=0, delay_off_cnt=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_latency_slave_seq_t      lat_slv_seq;
        axi_random_concurrency_seq_t conc_seq;
        axi_master_vif_t             m_vif;
        bit                          stream_done = 1'b0;

        if (m_cfg != null)
            m_vif = m_cfg.get_vif();

        `uvm_info(get_name(), $sformatf("=== Starting Random Concurrency Virtual Sequence (Protocol: %s, All 4 Delay Types) ===",
                                        target_version.name()), UVM_LOW)

        // 1. Start slave latency sequence (BVALID/RVALID delays + RAW interlock)
        lat_slv_seq = axi_latency_slave_seq_t::type_id::create("conc_lat_slv_seq");
        void'(lat_slv_seq.randomize());
        fork
            start_slave_seq(lat_slv_seq, 0);
        join_none

        // 2. Dynamically toggle enable_drive_delays (0/1) and pre/post_drive_delay while traffic runs
        if (m_vif != null && m_cfg != null && s_cfg != null) begin
            fork
                begin : delay_toggler
                    for (int unsigned cyc = 0; cyc < 5000 && !stream_done; cyc++) begin
                        repeat (12) @(m_vif.mon_cb);
                        if (stream_done) break;
                        if (cyc == 0) begin
                            m_cfg.set_enable_drive_delays(1'b1);
                            s_cfg.set_enable_drive_delays(1'b1);
                            if (delay_cb != null) begin
                                delay_cb.set_pre_drive_delay(1);
                                delay_cb.set_post_drive_delay(1);
                            end
                            delay_on_cnt++;
                        end else if (cyc == 1) begin
                            m_cfg.set_enable_drive_delays(1'b0);
                            s_cfg.set_enable_drive_delays(1'b0);
                            if (delay_cb != null) begin
                                delay_cb.set_pre_drive_delay(0);
                                delay_cb.set_post_drive_delay(0);
                            end
                            delay_off_cnt++;
                        end else begin
                            bit rand_en = $urandom_range(0, 1);
                            m_cfg.set_enable_drive_delays(rand_en);
                            s_cfg.set_enable_drive_delays(rand_en);
                            if (delay_cb != null) begin
                                delay_cb.set_pre_drive_delay(rand_en ? $urandom_range(1, 2) : 0);
                                delay_cb.set_post_drive_delay(rand_en ? $urandom_range(0, 1) : 0);
                            end
                            if (rand_en) delay_on_cnt++;
                            else         delay_off_cnt++;
                        end
                    end
                end
            join_none
        end

        // 3. Dispatch 120 concurrent mixed WR+RD pipelined bursts
        conc_seq = axi_random_concurrency_seq_t::type_id::create("conc_seq");
        conc_seq.seq_version         = target_version;
        conc_seq.num_trans           = 560;
        conc_seq.separate_wr_rd_addr = is_rtl_dut_mode();
        start_master_seq(conc_seq, 0);
        stream_done = 1'b1;

        // Re-enable delays cleanly for any draining responses
        if (m_cfg != null) m_cfg.set_enable_drive_delays(1'b1);
        if (s_cfg != null) s_cfg.set_enable_drive_delays(1'b1);

        `uvm_info(get_name(), $sformatf(
            "Delay Matrix Telemetry: on_toggles=%0d off_toggles=%0d | pre_cb_hits=%0d post_cb_hits=%0d | slv_b_hooks=%0d slv_r_hooks=%0d",
            delay_on_cnt, delay_off_cnt,
            (delay_cb != null) ? delay_cb.pre_delay_hits : 0,
            (delay_cb != null) ? delay_cb.post_delay_hits : 0,
            lat_slv_seq.b_hook_calls, lat_slv_seq.r_hook_calls), UVM_LOW)

        if (delay_on_cnt == 0 || delay_off_cnt == 0) begin
            `uvm_error("TOGGLE_ERR", $sformatf("Expected both ON and OFF delay toggles, got on=%0d off=%0d",
                                               delay_on_cnt, delay_off_cnt))
        end

        if (p_sequencer != null && p_sequencer.slave_sqr[0] != null) begin
            if (lat_slv_seq.b_hook_calls == 0 || lat_slv_seq.r_hook_calls == 0) begin
                `uvm_error("LAT_HOOK_ERR", $sformatf("Expected slave B/R latency hooks invoked, got b=%0d r=%0d",
                                                     lat_slv_seq.b_hook_calls, lat_slv_seq.r_hook_calls))
            end
        end else if (is_rtl_dut_mode()) begin
            `uvm_info("LAT_HOOK_INFO", "RTL_DUT_MODE=1: skipping slave B/R latency hook assertion (slave is UVM_PASSIVE)", UVM_LOW)
        end

        `uvm_info(get_name(), "=== Random Concurrency Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
