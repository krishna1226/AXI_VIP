//------------------------------------------------------------------------------
// File        : axi_param_width_64b_test.sv
// Component   : axi_param_width_64b_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.5 Parameterized 64b/64b/6b Width Test
// Author      : krishna.p
// Description : Configures STORAGE pipelined mode (depth=8) and runs
//               axi_param_width_64b_vseq covering 8B beats (axi_size=3), upper
//               64-bit addressing, 8-bit WSTRB, and extended 6-bit IDs across
//               AXI4 and AXI3 (compiled via make comp_64b && make sim_64b).
//------------------------------------------------------------------------------

`ifndef AXI_PARAM_WIDTH_64B_TEST_SV
`define AXI_PARAM_WIDTH_64B_TEST_SV

class axi_param_width_64b_test extends axi_base_test;

    `uvm_component_utils(axi_param_width_64b_test)

    function new(string name = "axi_param_width_64b_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_param_width_64b_test
    // Description : Configures STORAGE pipelined mode (depth=8) and runs
    //               axi_param_width_64b_vseq covering 8B beats (axi_size=3),
    //               upper 64-bit addressing, 8-bit WSTRB, and extended 6-bit
    //               IDs across AXI4 and AXI3 (compiled via make comp_64b &&
    //               make sim_64b).
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_param_width_64b_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_param_width_64b_vseq p_vseq;
        if ($cast(p_vseq, vseq)) begin
            p_vseq.target_version = test_cfg.get_version();
            p_vseq.expect_64b     = $test$plusargs("EXPECT_64B");
        end
    endfunction

endclass

`endif
