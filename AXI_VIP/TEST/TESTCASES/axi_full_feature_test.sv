//------------------------------------------------------------------------------
// File        : axi_full_feature_test.sv
// Component   : axi_full_feature_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 4 Full-Feature 4-Lane Pipelined Verification
// Author      : krishna.p
// Description : Executes axi_full_feature_vseq via Template Method with Strict
//               Auto-Objection. Configures 4 active lanes, depth=16 pipelining,
//               slave_fifo_depth=16, STORAGE mode, drive delays, and READY/RESP
//               backpressure overrides across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_FULL_FEATURE_TEST_SV
`define AXI_FULL_FEATURE_TEST_SV

class axi_full_feature_test extends axi_base_test;

    `uvm_component_utils(axi_full_feature_test)

    function new(string name = "axi_full_feature_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_full_feature_test
    // Description : Configures 4 active lanes, depth=16 pipelining,
    //               slave_fifo_depth=16, STORAGE mode, drive delays, and
    //               READY/RESP backpressure overrides across AXI4 and AXI3.
    // Switches    : set_num_agents(4), set_ref_mode(STORAGE),
    //               set_all_masters_pipelined(1'b1),
    //               set_all_masters_drive_delays(1'b1),
    //               set_all_slaves_drive_delays(1'b1),
    //               set_master_pipeline_depth(i, 16),
    //               set_slave_pipeline_depth(i, 16),
    //               set_slave_fifo_depth(i, 16), set_drain_time(1500ns)
    // Overrides   : axi_master_driver -> axi_backpressure_master_driver;
    //               axi_slave_driver -> axi_backpressure_slave_driver
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        axi_master_driver#()::type_id::set_type_override(axi_backpressure_master_driver#()::get_type());
        axi_slave_driver#()::type_id::set_type_override(axi_backpressure_slave_driver#()::get_type());

        set_num_agents(4);
        set_ref_mode(STORAGE);
        set_all_masters_pipelined(1'b1);
        set_all_masters_drive_delays(1'b1);
        set_all_slaves_drive_delays(1'b1);
        for (int unsigned i = 0; i < 4; i++) begin
            set_master_pipeline_depth(i, 16);
            set_slave_pipeline_depth(i, 16);
            set_slave_fifo_depth(i, 16);
        end
        set_drain_time(1500ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_full_feature_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_full_feature_vseq ff_vseq;
        if ($cast(ff_vseq, vseq))
            ff_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
