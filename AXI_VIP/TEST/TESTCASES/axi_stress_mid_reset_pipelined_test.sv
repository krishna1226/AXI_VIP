//------------------------------------------------------------------------------
// File        : axi_stress_mid_reset_pipelined_test.sv
// Component   : axi_stress_mid_reset_pipelined_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 6.2 Mid-Reset under 16-Deep Pipelined Traffic
// Author      : krishna.p
// Description : Configures 16-deep pipelined STORAGE mode with TRIGGER_PACKETS
//               mid-test reset and axi_err_report_catcher on partial-drop
//               warnings, verifying in-flight discard and post-reset recovery.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_MID_RESET_PIPELINED_TEST_SV
`define AXI_STRESS_MID_RESET_PIPELINED_TEST_SV

class axi_stress_mid_reset_pipelined_test extends axi_base_test;

    `uvm_component_utils(axi_stress_mid_reset_pipelined_test)

    axi_err_report_catcher             err_catcher;
    axi_reset_telemetry_cb             reset_cb;
    axi_stress_mid_reset_pipelined_vseq p_vseq_h;

    function new(string name = "axi_stress_mid_reset_pipelined_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_stress_mid_reset_pipelined_test
    // Description : Configures 16-deep pipelined STORAGE mode with
    //               TRIGGER_PACKETS mid-test reset and axi_err_report_catcher
    //               on partial-drop warnings, verifying in-flight discard and
    //               post-reset recovery.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(500ns)
    // Overrides   : axi_master_driver -> axi_reset_matrix_master_driver
    // Callbacks   : set_trigger_packets(4), set_duration_cycles(5),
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

        err_catcher = axi_err_report_catcher::type_id::create("err_catcher");
        err_catcher.arm_rule("REF_PARTIAL_DROP", UVM_WARNING);
        err_catcher.arm_rule("SCB_PARTIAL_DROP", UVM_WARNING);
        uvm_report_cb::add(null, err_catcher);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        reset_cb = axi_reset_telemetry_cb::type_id::create("reset_cb");
        reset_cb.set_trigger_packets(4);
        reset_cb.set_duration_cycles(5);
        reset_cb.set_active_drive_enabled(1'b1);
        add_master_reset_cb(0, reset_cb);
        add_slave_reset_cb(0, reset_cb);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        p_vseq_h = axi_stress_mid_reset_pipelined_vseq::type_id::create("vseq");
        return p_vseq_h;
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_stress_mid_reset_pipelined_vseq r_vseq;
        if ($cast(r_vseq, vseq)) begin
            r_vseq.target_version = test_cfg.get_version();
            r_vseq.reset_cb       = reset_cb;
            if (env_h != null) begin
                r_vseq.ref_h = env_h.ref_model;
                r_vseq.scb_h = env_h.scoreboard;
                if (env_h.master_uvc != null && env_h.master_uvc.master_agents[0].driver != null) begin
                    if ($cast(r_vseq.drv_h, env_h.master_uvc.master_agents[0].driver))
                        r_vseq.drv_h.max_resets = 1;
                end
            end
            if (get_master_config(0) != null)
                r_vseq.m_vif = get_master_config(0).get_vif();
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned ref_drops;
        int unsigned scb_drops;
        super.check_phase(phase);

        ref_drops = err_catcher.get_count("REF_PARTIAL_DROP");
        scb_drops = err_catcher.get_count("SCB_PARTIAL_DROP");
        `uvm_info("MID_RST_PIPE_CHK", $sformatf(
            "Mid-Reset Pipelined Partial Drops Caught: REF=%0d SCB=%0d", ref_drops, scb_drops), UVM_LOW)

        if (ref_drops < 2) begin
            `uvm_error("PARTIAL_DROP_MISS", $sformatf("Expected >= 2 REF_PARTIAL_DROP filters, got %0d", ref_drops))
        end
        if (scb_drops < 2) begin
            `uvm_error("PARTIAL_DROP_MISS", $sformatf("Expected >= 2 SCB_PARTIAL_DROP filters, got %0d", scb_drops))
        end
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
