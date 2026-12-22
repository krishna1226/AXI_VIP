//------------------------------------------------------------------------------
// File        : axi_stress_reset_matrix_test.sv
// Component   : axi_stress_reset_matrix_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 6 Full Mid-Reset Matrix Verification
// Author      : krishna.p
// Description : Executes axi_stress_reset_matrix_vseq covering TRIGGER_CYCLES,
//               TRIGGER_PACKETS, TRIGGER_TIME, cycle/realtime durations,
//               rearm() 3x resets, RAW flush, and STORAGE recovery (AXI4/AXI3).
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_RESET_MATRIX_TEST_SV
`define AXI_STRESS_RESET_MATRIX_TEST_SV

class axi_stress_reset_matrix_test extends axi_base_test;

    `uvm_component_utils(axi_stress_reset_matrix_test)

    axi_reset_telemetry_cb reset_cb;

    function new(string name = "axi_stress_reset_matrix_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_stress_reset_matrix_test
    // Description : Executes axi_stress_reset_matrix_vseq covering
    //               TRIGGER_CYCLES, TRIGGER_PACKETS, TRIGGER_TIME,
    //               cycle/realtime durations, rearm() 3x resets, RAW flush,
    //               and STORAGE recovery (AXI4/AXI3).
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(500ns)
    // Overrides   : axi_master_driver -> axi_reset_matrix_master_driver
    // Callbacks   : set_trigger_cycles(35), set_duration_cycles(5),
    //               add_master_reset_cb(0, reset_cb),
    //               add_slave_reset_cb(0, reset_cb)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        axi_master_driver#()::type_id::set_type_override(axi_reset_matrix_master_driver#()::get_type());

        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 16);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        reset_cb = axi_reset_telemetry_cb::type_id::create("reset_cb");
        reset_cb.set_trigger_cycles(35);
        reset_cb.set_duration_cycles(5);
        reset_cb.set_active_drive_enabled(1'b1);
        add_master_reset_cb(0, reset_cb);
        add_slave_reset_cb(0, reset_cb);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_stress_reset_matrix_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_stress_reset_matrix_vseq r_vseq;
        if ($cast(r_vseq, vseq)) begin
            r_vseq.target_version = test_cfg.get_version();
            r_vseq.reset_cb       = reset_cb;
            if (get_master_config(0) != null)
                r_vseq.m_vif = get_master_config(0).get_vif();
            if (env_h != null && env_h.master_uvc != null && env_h.master_uvc.master_agents[0].driver != null)
                void'($cast(r_vseq.drv_h, env_h.master_uvc.master_agents[0].driver));
        end
    endfunction

endclass

`endif
