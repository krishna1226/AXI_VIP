//------------------------------------------------------------------------------
// File        : axi_multi_agent_test.sv
// Component   : axi_multi_agent_test
// Package     : axi_test_pkg
// Role        : Testcase: Multi-Agent 4-Lane Concurrency Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_multi_agent_vseq
//               via Template Method with Strict Auto-Objection. Configures
//               num_agents=4 in STORAGE mode to validate FEAT_ENV_01 and
//               FEAT_ENV_09 under both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_MULTI_AGENT_TEST_SV
`define AXI_MULTI_AGENT_TEST_SV

class axi_multi_agent_test extends axi_base_test;

    `uvm_component_utils(axi_multi_agent_test)

    function new(string name = "axi_multi_agent_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_multi_agent_test
    // Description : Configures num_agents=4 in STORAGE mode to validate
    //               FEAT_ENV_01 and FEAT_ENV_09 under both AXI4 and AXI3.
    // Switches    : set_num_agents(4), set_ref_mode(STORAGE),
    //               set_all_masters_pipelined(1'b1),
    //               set_all_masters_drive_delays(1'b0),
    //               set_master_pipeline_depth(i, 4),
    //               set_slave_fifo_depth(i, 16), set_drain_time(500ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_num_agents(4);
        set_ref_mode(STORAGE);
        set_all_masters_pipelined(1'b1);
        set_all_masters_drive_delays(1'b0);
        for (int unsigned i = 0; i < 4; i++) begin
            set_master_pipeline_depth(i, 4);
            set_slave_fifo_depth(i, 16);
        end
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_multi_agent_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_multi_agent_vseq ma_vseq;
        if ($cast(ma_vseq, vseq))
            ma_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
