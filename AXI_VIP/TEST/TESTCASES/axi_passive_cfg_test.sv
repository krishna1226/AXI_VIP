//------------------------------------------------------------------------------
// File        : axi_passive_cfg_test.sv
// Component   : axi_passive_cfg_test
// Package     : axi_test_pkg
// Role        : Testcase: Passive Mode & Configuration Knob Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_passive_cfg_vseq
//               via Template Method with Strict Auto-Objection. Validates
//               UVM_PASSIVE monitor-only snooping on lane 1, has_coverage=0,
//               has_checks=0 suppression on lane 1, and optional +NO_SCB_REF=1
//               across both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_PASSIVE_CFG_TEST_SV
`define AXI_PASSIVE_CFG_TEST_SV

class axi_passive_cfg_test extends axi_base_test;

    `uvm_component_utils(axi_passive_cfg_test)

    bit no_scb_ref = 1'b0;

    function new(string name = "axi_passive_cfg_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_passive_cfg_test
    // Description : Validates UVM_PASSIVE monitor-only snooping on lane 1,
    //               has_coverage=0, has_checks=0 suppression on lane 1, and
    //               optional +NO_SCB_REF=1 across both AXI4 and AXI3.
    // Switches    : set_num_agents(2), set_ref_mode(STORAGE),
    //               set_has_coverage(1'b0),
    //               set_master_active(0, UVM_ACTIVE),
    //               set_slave_active(0, UVM_ACTIVE),
    //               set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 4),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_master_active(1, UVM_PASSIVE),
    //               set_slave_active(1, UVM_PASSIVE),
    //               set_has_scoreboard(1'b0), set_has_ref_model(1'b0),
    //               set_drain_time(400ns), set_has_checks(1'b0)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        int unsigned scb_ref_flag = 0;

        set_num_agents(2);
        set_ref_mode(STORAGE);
        set_has_coverage(1'b0);

        set_master_active(0, UVM_ACTIVE);
        set_slave_active(0, UVM_ACTIVE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 4);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);

        set_master_active(1, UVM_PASSIVE);
        set_slave_active(1, UVM_PASSIVE);

        if ($value$plusargs("NO_SCB_REF=%0d", scb_ref_flag) && scb_ref_flag != 0) begin
            no_scb_ref = 1'b1;
            set_has_scoreboard(1'b0);
            set_has_ref_model(1'b0);
        end

        set_drain_time(400ns);
        super.build_phase(phase);

        // Suppress interface SVAs exclusively on passive lane 1 while lane 0 stays checked
        if (get_master_config(1) != null)
            get_master_config(1).set_has_checks(1'b0);
        if (get_slave_config(1) != null)
            get_slave_config(1).set_has_checks(1'b0);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_passive_cfg_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_passive_cfg_vseq p_vseq;
        if ($cast(p_vseq, vseq)) begin
            p_vseq.target_version = test_cfg.get_version();
            if (get_master_config(1) != null)
                p_vseq.passive_m_vif = get_master_config(1).get_vif();
            if (get_slave_config(1) != null)
                p_vseq.passive_s_vif = get_slave_config(1).get_vif();
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);

        if (env_h == null || env_h.master_uvc == null || env_h.slave_uvc == null) begin
            `uvm_fatal("PASSIVE_CHK", "Environment or UVC containers unexpectedly null")
        end

        // Lane 0 must be UVM_ACTIVE with coverage disabled
        if (env_h.master_uvc.master_agents[0].driver == null ||
            env_h.master_uvc.master_agents[0].sequencer == null ||
            env_h.master_uvc.master_agents[0].monitor == null ||
            env_h.master_uvc.master_agents[0].coverage != null) begin
            `uvm_error("PASSIVE_CHK", "Lane 0 master agent topology mismatch (expected ACTIVE, monitor!=null, coverage==null)")
        end

        if (env_h.slave_uvc.slave_agents[0].driver == null ||
            env_h.slave_uvc.slave_agents[0].sequencer == null ||
            env_h.slave_uvc.slave_agents[0].monitor == null ||
            env_h.slave_uvc.slave_agents[0].coverage != null) begin
            `uvm_error("PASSIVE_CHK", "Lane 0 slave agent topology mismatch (expected ACTIVE, monitor!=null, coverage==null)")
        end

        // Lane 1 must be UVM_PASSIVE (no driver/sequencer, monitor active, coverage==null, has_checks==0)
        if (env_h.master_uvc.master_agents[1].driver != null ||
            env_h.master_uvc.master_agents[1].sequencer != null ||
            env_h.master_uvc.master_agents[1].monitor == null ||
            env_h.master_uvc.master_agents[1].coverage != null) begin
            `uvm_error("PASSIVE_CHK", "Lane 1 master agent topology mismatch (expected PASSIVE, driver/sqr==null, monitor!=null)")
        end

        if (env_h.slave_uvc.slave_agents[1].driver != null ||
            env_h.slave_uvc.slave_agents[1].sequencer != null ||
            env_h.slave_uvc.slave_agents[1].monitor == null ||
            env_h.slave_uvc.slave_agents[1].coverage != null) begin
            `uvm_error("PASSIVE_CHK", "Lane 1 slave agent topology mismatch (expected PASSIVE, driver/sqr==null, monitor!=null)")
        end

        if (get_master_config(1).get_vif().has_checks !== 1'b0 ||
            get_slave_config(1).get_vif().has_checks !== 1'b0 ||
            get_master_config(0).get_vif().has_checks !== 1'b1) begin
            `uvm_error("PASSIVE_CHK", "Interface has_checks propagation mismatch between active lane 0 and passive lane 1")
        end

        if (no_scb_ref) begin
            if (env_h.scoreboard != null || env_h.ref_model != null) begin
                `uvm_error("PASSIVE_CHK", "Expected scoreboard==null and ref_model==null when +NO_SCB_REF=1")
            end
        end else begin
            if (env_h.scoreboard == null || env_h.ref_model == null) begin
                `uvm_error("PASSIVE_CHK", "Expected scoreboard!=null and ref_model!=null in default mode")
            end
        end
    endfunction

endclass

`endif
