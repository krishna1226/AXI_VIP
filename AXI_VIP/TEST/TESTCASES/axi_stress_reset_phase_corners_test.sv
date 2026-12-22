//------------------------------------------------------------------------------
// File        : axi_stress_reset_phase_corners_test.sv
// Component   : axi_stress_reset_phase_corners_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 6.7 Reset Phase Stalls & Callback Removal
// Author      : krishna.p
// Description : Configures axi_reset_matrix_master_driver and
//               axi_phase_stall_slave_driver in pipelined STORAGE mode with
//               reset_cb plus passive_cb (active_drive_enabled=0) and
//               verifies B/R/AW-stall resets, delete_reset_cb, and recovery.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_RESET_PHASE_CORNERS_TEST_SV
`define AXI_STRESS_RESET_PHASE_CORNERS_TEST_SV

class axi_stress_reset_phase_corners_test extends axi_base_test;

    `uvm_component_utils(axi_stress_reset_phase_corners_test)

    axi_reset_telemetry_cb               reset_cb;
    axi_reset_telemetry_cb               passive_cb;
    axi_stress_reset_phase_corners_vseq  rst_vseq;

    function new(string name = "axi_stress_reset_phase_corners_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_stress_reset_phase_corners_test
    // Description : Configures axi_reset_matrix_master_driver and
    //               axi_phase_stall_slave_driver in pipelined STORAGE mode
    //               with reset_cb plus passive_cb (active_drive_enabled=0)
    //               and verifies B/R/AW-stall resets, delete_reset_cb, and
    //               recovery.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b1), set_drain_time(500ns)
    // Overrides   : axi_master_driver -> axi_reset_matrix_master_driver;
    //               axi_slave_driver -> axi_phase_stall_slave_driver
    // Callbacks   : set_trigger_cycles(18), set_duration_cycles(4),
    //               add_master_reset_cb(0, reset_cb),
    //               add_slave_reset_cb(0, reset_cb),
    //               set_trigger_cycles(999999), set_duration_cycles(2),
    //               add_master_reset_cb(0, passive_cb),
    //               add_slave_reset_cb(0, passive_cb)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        factory.set_type_override_by_type(
            axi_master_driver#()::get_type(),
            axi_reset_matrix_master_driver#()::get_type()
        );
        factory.set_type_override_by_type(
            axi_slave_driver#()::get_type(),
            axi_phase_stall_slave_driver#()::get_type()
        );

        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 16);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b1);
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        reset_cb = axi_reset_telemetry_cb::type_id::create("reset_cb");
        reset_cb.set_trigger_cycles(18);
        reset_cb.set_duration_cycles(4);
        reset_cb.set_active_drive_enabled(1'b1);
        add_master_reset_cb(0, reset_cb);
        add_slave_reset_cb(0, reset_cb);

        passive_cb = axi_reset_telemetry_cb::type_id::create("passive_cb");
        passive_cb.set_trigger_cycles(999999);
        passive_cb.set_duration_cycles(2);
        passive_cb.set_active_drive_enabled(1'b0);
        add_master_reset_cb(0, passive_cb);
        add_slave_reset_cb(0, passive_cb);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_stress_reset_phase_corners_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(rst_vseq, vseq)) begin
            rst_vseq.target_version = test_cfg.get_version();
            rst_vseq.reset_cb       = reset_cb;
            rst_vseq.passive_cb     = passive_cb;
            rst_vseq.s_cfg          = get_slave_config(0);
            if (get_master_config(0) != null)
                rst_vseq.m_vif = get_master_config(0).get_vif();
            if (env_h != null) begin
                if (env_h.master_uvc != null) begin
                    rst_vseq.m_agent_h = env_h.master_uvc.master_agents[0];
                    if ($cast(rst_vseq.drv_h, env_h.master_uvc.master_agents[0].driver))
                        rst_vseq.drv_h.max_resets = 4;
                end
                if (env_h.slave_uvc != null) begin
                    rst_vseq.s_agent_h = env_h.slave_uvc.slave_agents[0];
                    void'($cast(rst_vseq.slv_drv_h, env_h.slave_uvc.slave_agents[0].driver));
                end
            end
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (rst_vseq == null || rst_vseq.drv_h == null || rst_vseq.drv_h.resets_executed != 4 ||
            rst_vseq.passive_hits_before_delete < 3 ||
            rst_vseq.passive_hits_after_delete != rst_vseq.passive_hits_before_delete ||
            rst_vseq.recovery_pairs_done != 4) begin
            `uvm_error("RST67_CHK", $sformatf(
                "Reset corner checks failed: resets=%0d passive=%0d->%0d rec=%0d",
                (rst_vseq != null && rst_vseq.drv_h != null) ? rst_vseq.drv_h.resets_executed : 0,
                (rst_vseq != null) ? rst_vseq.passive_hits_before_delete : 0,
                (rst_vseq != null) ? rst_vseq.passive_hits_after_delete : 0,
                (rst_vseq != null) ? rst_vseq.recovery_pairs_done : 0))
        end
    endfunction

endclass

`endif
