//------------------------------------------------------------------------------
// File        : axi_w_before_aw_test.sv
// Component   : axi_w_before_aw_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.1 W-Before-AW Decoupled Write Timing
// Author      : krishna.p
// Description : Overrides slave driver with axi_w_before_aw_slave_driver to
//               stall AWREADY while keeping WREADY=1 in pipelined STORAGE
//               mode, validating early_w_q pairing across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_W_BEFORE_AW_TEST_SV
`define AXI_W_BEFORE_AW_TEST_SV

class axi_w_before_aw_test extends axi_base_test;

    `uvm_component_utils(axi_w_before_aw_test)

    function new(string name = "axi_w_before_aw_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_w_before_aw_test
    // Description : Overrides slave driver with axi_w_before_aw_slave_driver
    //               to stall AWREADY while keeping WREADY=1 in pipelined
    //               STORAGE mode, validating early_w_q pairing across AXI4
    //               and AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0), set_drain_time(500ns)
    // Overrides   : axi_slave_driver -> axi_w_before_aw_slave_driver
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        axi_slave_driver#()::type_id::set_type_override(axi_w_before_aw_slave_driver#()::get_type());

        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_w_before_aw_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_w_before_aw_vseq w_vseq;
        if ($cast(w_vseq, vseq))
            w_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
