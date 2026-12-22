//------------------------------------------------------------------------------
// File        : axi_partial_drop_and_fifo_limit_test.sv
// Component   : axi_partial_drop_and_fifo_limit_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.6 Partial Drop & Slave FIFO Limit Verification
// Author      : krishna.p
// Description : Configures slave_fifo_depth=2 < max_pipeline_depth=8 in STORAGE
//               mode, arms axi_err_report_catcher on REF_PARTIAL_DROP and
//               SCB_PARTIAL_DROP warnings, and verifies partial-burst filtering,
//               mid-reset truncation recovery, and FIFO saturation across AXI4/3.
//------------------------------------------------------------------------------

`ifndef AXI_PARTIAL_DROP_AND_FIFO_LIMIT_TEST_SV
`define AXI_PARTIAL_DROP_AND_FIFO_LIMIT_TEST_SV

class axi_partial_drop_and_fifo_limit_test extends axi_base_test;

    `uvm_component_utils(axi_partial_drop_and_fifo_limit_test)

    axi_err_report_catcher               err_catcher;
    axi_reset_cb                         reset_cb;
    axi_partial_drop_and_fifo_limit_vseq p_vseq_h;

    function new(string name = "axi_partial_drop_and_fifo_limit_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_partial_drop_and_fifo_limit_test
    // Description : Configures slave_fifo_depth=2 < max_pipeline_depth=8 in
    //               STORAGE mode, arms axi_err_report_catcher on
    //               REF_PARTIAL_DROP and SCB_PARTIAL_DROP warnings, and
    //               verifies partial-burst filtering, mid-reset truncation
    //               recovery, and FIFO saturation across AXI4/3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 2),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(600ns)
    // Overrides   : axi_master_driver -> axi_reset_matrix_master_driver
    // Callbacks   : set_trigger_packets(1000), set_duration_cycles(4),
    //               add_master_reset_cb(0, reset_cb),
    //               add_slave_reset_cb(0, reset_cb)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        axi_master_driver#()::type_id::set_type_override(axi_reset_matrix_master_driver#()::get_type());

        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 2);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(600ns);
        super.build_phase(phase);

        err_catcher = axi_err_report_catcher::type_id::create("err_catcher");
        err_catcher.arm_rule("REF_PARTIAL_DROP", UVM_WARNING);
        err_catcher.arm_rule("SCB_PARTIAL_DROP", UVM_WARNING);
        uvm_report_cb::add(null, err_catcher);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        reset_cb = axi_reset_cb::type_id::create("reset_cb");
        reset_cb.set_trigger_packets(1000);
        reset_cb.set_duration_cycles(4);
        reset_cb.set_active_drive_enabled(1'b1);
        add_master_reset_cb(0, reset_cb);
        add_slave_reset_cb(0, reset_cb);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        p_vseq_h = axi_partial_drop_and_fifo_limit_vseq::type_id::create("vseq");
        return p_vseq_h;
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_partial_drop_and_fifo_limit_vseq p_vseq;
        if ($cast(p_vseq, vseq)) begin
            p_vseq.target_version = test_cfg.get_version();
            p_vseq.reset_cb       = reset_cb;
            if (env_h != null) begin
                p_vseq.ref_h = env_h.ref_model;
                p_vseq.scb_h = env_h.scoreboard;
            end
            if (get_master_config(0) != null)
                p_vseq.m_vif = get_master_config(0).get_vif();
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned ref_drops;
        int unsigned scb_drops;
        super.check_phase(phase);

        ref_drops = err_catcher.get_count("REF_PARTIAL_DROP");
        scb_drops = err_catcher.get_count("SCB_PARTIAL_DROP");
        `uvm_info("PARTIAL_FIFO_CHK", $sformatf(
            "Partial Drops Caught: REF=%0d SCB=%0d | FIFO depth=%0d saturated=%0b",
            ref_drops, scb_drops,
            (p_vseq_h != null) ? p_vseq_h.fifo_depth_seen : 0,
            (p_vseq_h != null) ? p_vseq_h.fifo_saturated_observed : 1'b0), UVM_LOW)

        if (ref_drops < 2) begin
            `uvm_error("PARTIAL_DROP_MISS", $sformatf("Expected >= 2 REF_PARTIAL_DROP filters, got %0d", ref_drops))
        end
        if (scb_drops < 2) begin
            `uvm_error("PARTIAL_DROP_MISS", $sformatf("Expected >= 2 SCB_PARTIAL_DROP filters, got %0d", scb_drops))
        end
        if (p_vseq_h == null || p_vseq_h.fifo_depth_seen != 2 || !p_vseq_h.fifo_saturated_observed) begin
            `uvm_error("FIFO_LIMIT_ERR", "Slave FIFO depth=2 saturation probe failed")
        end
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
