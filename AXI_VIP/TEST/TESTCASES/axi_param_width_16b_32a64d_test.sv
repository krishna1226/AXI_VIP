//------------------------------------------------------------------------------
// File        : axi_param_width_16b_32a64d_test.sv
// Component   : axi_param_width_16b_32a64d_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.7 Narrow 16b & Asymmetric 32A/64D Parameter Test
// Author      : krishna.p
// Description : Configures STORAGE pipelined mode and runs
//               axi_param_width_16b_32a64d_vseq to verify comp_16b, comp_32a_64d,
//               and default width configurations seamlessly.
//------------------------------------------------------------------------------

`ifndef AXI_PARAM_WIDTH_16B_32A64D_TEST_SV
`define AXI_PARAM_WIDTH_16B_32A64D_TEST_SV

class axi_param_width_16b_32a64d_test extends axi_base_test;

    `uvm_component_utils(axi_param_width_16b_32a64d_test)

    axi_param_width_16b_32a64d_vseq p_vseq;

    function new(string name = "axi_param_width_16b_32a64d_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_param_width_16b_32a64d_test
    // Description : Configures STORAGE pipelined mode and runs
    //               axi_param_width_16b_32a64d_vseq to verify comp_16b,
    //               comp_32a_64d, and default width configurations
    //               seamlessly.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(300ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(300ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_param_width_16b_32a64d_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(p_vseq, vseq)) begin
            p_vseq.target_version = test_cfg.get_version();
            p_vseq.expect_16b     = $test$plusargs("EXPECT_16B");
            p_vseq.expect_32a_64d = $test$plusargs("EXPECT_32A_64D");
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (p_vseq == null || p_vseq.ops_completed < 10) begin
            `uvm_error("P16_CHK_ERR", "Expected parameterized width operations did not complete")
        end
    endfunction

endclass

`endif
