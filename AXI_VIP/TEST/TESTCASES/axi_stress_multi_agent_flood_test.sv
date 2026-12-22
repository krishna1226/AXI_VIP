//------------------------------------------------------------------------------
// File        : axi_stress_multi_agent_flood_test.sv
// Component   : axi_stress_multi_agent_flood_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 6.3 4-Agent High-Volume Flood Stress Test
// Author      : krishna.p
// Description : Configures all 4 active agents in zero-delay STORAGE mode with
//               pipeline depth=32 and runs axi_stress_multi_agent_flood_vseq
//               (1328 transactions across 8 concurrent master threads).
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_MULTI_AGENT_FLOOD_TEST_SV
`define AXI_STRESS_MULTI_AGENT_FLOOD_TEST_SV

class axi_stress_multi_agent_flood_test extends axi_base_test;

    `uvm_component_utils(axi_stress_multi_agent_flood_test)

    function new(string name = "axi_stress_multi_agent_flood_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_stress_multi_agent_flood_test
    // Description : Configures all 4 active agents in zero-delay STORAGE mode
    //               with pipeline depth=32 and runs
    //               axi_stress_multi_agent_flood_vseq (1328 transactions
    //               across 8 concurrent master threads).
    // Switches    : set_num_agents(4), set_ref_mode(STORAGE),
    //               set_all_masters_pipelined(1'b1),
    //               set_all_masters_drive_delays(1'b0),
    //               set_all_slaves_drive_delays(1'b0),
    //               set_master_pipeline_depth(i, 32),
    //               set_slave_pipeline_depth(i, 32),
    //               set_slave_fifo_depth(i, 32), set_drain_time(600ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_num_agents(4);
        set_ref_mode(STORAGE);
        set_all_masters_pipelined(1'b1);
        set_all_masters_drive_delays(1'b0);
        set_all_slaves_drive_delays(1'b0);
        for (int unsigned i = 0; i < 4; i++) begin
            set_master_pipeline_depth(i, 32);
            set_slave_pipeline_depth(i, 32);
            set_slave_fifo_depth(i, 32);
        end
        set_drain_time(600ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_stress_multi_agent_flood_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_stress_multi_agent_flood_vseq f_vseq;
        if ($cast(f_vseq, vseq))
            f_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
