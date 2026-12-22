//------------------------------------------------------------------------------
// File        : axi_multi_lane_passive_cfg_test.sv
// Component   : axi_multi_lane_passive_cfg_test
// Package     : axi_test_pkg
// Role        : Testcase: 4-Lane UVM_PASSIVE & Coverage Config Closure
// Author      : krishna.p
// Description : Configures all 4 agents in UVM_PASSIVE, sequential, checks_off,
//               shallow slave FIFO (depth=2), fifo_overflow_fatal=1 with
//               has_coverage=1 so per-instance cfg bins close across lanes 0..3.
//------------------------------------------------------------------------------

`ifndef AXI_MULTI_LANE_PASSIVE_CFG_TEST_SV
`define AXI_MULTI_LANE_PASSIVE_CFG_TEST_SV

class axi_multi_lane_passive_cfg_test extends axi_base_test;

    `uvm_component_utils(axi_multi_lane_passive_cfg_test)

    function new(string name = "axi_multi_lane_passive_cfg_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_multi_lane_passive_cfg_test
    // Description : Configures all 4 agents in UVM_PASSIVE, sequential,
    //               checks_off, shallow slave FIFO (depth=2),
    //               fifo_overflow_fatal=1 with has_coverage=1 so per-instance
    //               cfg bins close across lanes 0..3.
    // Switches    : set_num_agents(4), set_ref_mode(STORAGE),
    //               set_has_coverage(1'b1), set_has_checks(1'b0),
    //               set_all_masters_active(UVM_PASSIVE),
    //               set_all_slaves_active(UVM_PASSIVE),
    //               set_all_masters_pipelined(1'b0),
    //               set_all_masters_drive_delays(1'b1),
    //               set_all_slaves_drive_delays(1'b1),
    //               set_all_slave_fifo_depths(2),
    //               set_slave_fifo_overflow_fatal(1'b1),
    //               set_drain_time(200ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_num_agents(4);
        set_ref_mode(STORAGE);
        set_has_coverage(1'b1);
        set_has_checks(1'b0);

        set_all_masters_active(UVM_PASSIVE);
        set_all_slaves_active(UVM_PASSIVE);
        set_all_masters_pipelined(1'b0);
        set_all_masters_drive_delays(1'b1);
        set_all_slaves_drive_delays(1'b1);
        set_all_slave_fifo_depths(2);
        set_slave_fifo_overflow_fatal(1'b1);

        set_drain_time(200ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_multi_lane_passive_cfg_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_multi_lane_passive_cfg_vseq p_vseq;
        if ($cast(p_vseq, vseq)) begin
            p_vseq.target_version = test_cfg.get_version();
            for (int unsigned l = 0; l < 4; l++) begin
                if (get_master_config(l) != null) p_vseq.m_vifs[l] = get_master_config(l).get_vif();
                if (get_slave_config(l) != null)  p_vseq.s_vifs[l] = get_slave_config(l).get_vif();
            end
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (env_h == null || env_h.master_uvc == null || env_h.slave_uvc == null) begin
            `uvm_fatal("PASSIVE4_CHK", "Environment or UVC containers unexpectedly null")
        end
        for (int unsigned l = 0; l < 4; l++) begin
            if (env_h.master_uvc.master_agents[l].driver != null ||
                env_h.master_uvc.master_agents[l].coverage == null ||
                env_h.slave_uvc.slave_agents[l].driver != null ||
                env_h.slave_uvc.slave_agents[l].coverage == null) begin
                `uvm_error("PASSIVE4_CFG_ERR", $sformatf(
                    "Lane %0d expected UVM_PASSIVE (null driver) with coverage != null", l))
            end
        end
    endfunction

endclass

`endif
