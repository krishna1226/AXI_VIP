//------------------------------------------------------------------------------
// File        : axi_multi_lane_cov_closure_test.sv
// Component   : axi_multi_lane_cov_closure_test
// Package     : axi_test_pkg
// Role        : Testcase: 4-Lane Hardened 100% Coverage Closure
// Author      : krishna.p
// Description : Configures all 4 active lanes in pipelined STORAGE mode with
//               error map, AXI3 WID interleave, mid-depth=8, drive_delays=1,
//               and per-lane reset/phase-stall overrides to close all 4-agent
//               functional coverage and SVA cover property holes.
//------------------------------------------------------------------------------

`ifndef AXI_MULTI_LANE_COV_CLOSURE_TEST_SV
`define AXI_MULTI_LANE_COV_CLOSURE_TEST_SV

class axi_multi_lane_cov_closure_test extends axi_base_test;

    `uvm_component_utils(axi_multi_lane_cov_closure_test)

    axi_reset_telemetry_cb           reset_cb[4];
    axi_multi_lane_cov_closure_vseq  clos_vseq;

    function new(string name = "axi_multi_lane_cov_closure_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_multi_lane_cov_closure_test
    // Description : Configures all 4 active lanes in pipelined STORAGE mode
    //               with error map, AXI3 WID interleave, mid-depth=8,
    //               drive_delays=1, and per-lane reset/phase-stall overrides
    //               to close all 4-agent functional coverage and SVA cover
    //               property holes.
    // Switches    : set_num_agents(4), set_ref_mode(STORAGE),
    //               set_enable_storage_err_map(1'b1),
    //               set_all_masters_pipelined(1'b1),
    //               set_all_masters_drive_delays(1'b1),
    //               set_all_slaves_drive_delays(1'b1),
    //               set_all_masters_axi3_w_interleave(1'b1),
    //               set_master_pipeline_depth(l, 8),
    //               set_slave_pipeline_depth(l, 16),
    //               set_slave_fifo_depth(l, 16), set_drain_time(1000ns)
    // Overrides   : axi_master_driver -> axi_cov_closure_master_driver;
    //               axi_slave_driver -> axi_phase_stall_slave_driver
    // Callbacks   : set_trigger_cycles(999999), set_duration_cycles(4),
    //               add_master_reset_cb(l, reset_cb[l]),
    //               add_slave_reset_cb(l, reset_cb[l])
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        factory.set_type_override_by_type(
            axi_master_driver#()::get_type(),
            axi_cov_closure_master_driver#()::get_type()
        );
        factory.set_type_override_by_type(
            axi_slave_driver#()::get_type(),
            axi_phase_stall_slave_driver#()::get_type()
        );

        set_num_agents(4);
        set_ref_mode(STORAGE);
        set_enable_storage_err_map(1'b1);
        set_all_masters_pipelined(1'b1);
        set_all_masters_drive_delays(1'b1);
        set_all_slaves_drive_delays(1'b1);
        set_all_masters_axi3_w_interleave(1'b1);

        for (int unsigned l = 0; l < 4; l++) begin
            set_master_pipeline_depth(l, 8);
            set_slave_pipeline_depth(l, 16);
            set_slave_fifo_depth(l, 16);
        end

        set_drain_time(1000ns);
        super.build_phase(phase);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        for (int unsigned l = 0; l < 4; l++) begin
            reset_cb[l] = axi_reset_telemetry_cb::type_id::create($sformatf("clos_rst_cb_%0d", l));
            reset_cb[l].set_trigger_cycles(999999);
            reset_cb[l].set_duration_cycles(4);
            reset_cb[l].set_active_drive_enabled(1'b1);
            add_master_reset_cb(l, reset_cb[l]);
            add_slave_reset_cb(l, reset_cb[l]);
        end
    endfunction

    virtual function void end_of_elaboration_phase(uvm_phase phase);
        super.end_of_elaboration_phase(phase);
        if (env_h != null && env_h.master_uvc != null) begin
            for (int unsigned l = 0; l < 4; l++) begin
                axi_reset_matrix_master_driver#() drv;
                if ($cast(drv, env_h.master_uvc.master_agents[l].driver)) begin
                    drv.max_resets      = 4;
                    drv.reset_arm_ready = 1'b0;
                end
            end
        end
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_multi_lane_cov_closure_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(clos_vseq, vseq)) begin
            clos_vseq.target_version = test_cfg.get_version();
            for (int unsigned l = 0; l < 4; l++) begin
                clos_vseq.reset_cb[l] = reset_cb[l];
                clos_vseq.m_cfg[l]    = get_master_config(l);
                clos_vseq.s_cfg[l]    = get_slave_config(l);
                if (clos_vseq.m_cfg[l] != null) clos_vseq.m_vif[l] = clos_vseq.m_cfg[l].get_vif();
                if (clos_vseq.s_cfg[l] != null) clos_vseq.s_vif[l] = clos_vseq.s_cfg[l].get_vif();
                if (env_h != null && env_h.master_uvc != null) begin
                    void'($cast(clos_vseq.drv_h[l], env_h.master_uvc.master_agents[l].driver));
                    void'($cast(clos_vseq.clos_drv_h[l], env_h.master_uvc.master_agents[l].driver));
                end
                if (env_h != null && env_h.slave_uvc != null)
                    void'($cast(clos_vseq.slv_drv_h[l], env_h.slave_uvc.slave_agents[l].driver));
            end
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (clos_vseq == null) begin
            `uvm_fatal("CLOS4_CHK", "Closure virtual sequence handle is null")
        end
        for (int unsigned l = 0; l < 4; l++) begin
            if (clos_vseq.drv_h[l] == null || clos_vseq.drv_h[l].resets_executed < 4) begin
                `uvm_error("CLOS4_RST_ERR", $sformatf(
                    "Lane %0d expected 4 reset corners executed, got %0d",
                    l, (clos_vseq.drv_h[l] != null) ? clos_vseq.drv_h[l].resets_executed : 0))
            end
        end
    endfunction

endclass

`endif
