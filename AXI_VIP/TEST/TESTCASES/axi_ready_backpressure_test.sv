//------------------------------------------------------------------------------
// File        : axi_ready_backpressure_test.sv
// Component   : axi_ready_backpressure_test
// Package     : axi_test_pkg
// Role        : Testcase: Slave Ready Backpressure Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing
//               axi_ready_backpressure_vseq via Template Method with Strict
//               Auto-Objection. Applies UVM factory override to inject
//               AWREADY/WREADY/ARREADY wait states (FEAT_SLV_17).
//------------------------------------------------------------------------------

`ifndef AXI_READY_BACKPRESSURE_TEST_SV
`define AXI_READY_BACKPRESSURE_TEST_SV

class axi_ready_backpressure_test extends axi_base_test;

    `uvm_component_utils(axi_ready_backpressure_test)

    function new(string name = "axi_ready_backpressure_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_ready_backpressure_test
    // Description : Applies UVM factory override to inject
    //               AWREADY/WREADY/ARREADY wait states (FEAT_SLV_17).
    // Switches    : set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0), set_drain_time(500ns)
    // Overrides   : axi_slave_driver -> axi_backpressure_slave_driver
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        axi_slave_driver#()::type_id::set_type_override(axi_backpressure_slave_driver#()::get_type());
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_ready_backpressure_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_ready_backpressure_vseq bp_vseq;
        if ($cast(bp_vseq, vseq))
            bp_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
