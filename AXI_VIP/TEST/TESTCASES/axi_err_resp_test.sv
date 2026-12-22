//------------------------------------------------------------------------------
// File        : axi_err_resp_test.sv
// Component   : axi_err_resp_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.1 Slave Error Response Verification
// Author      : krishna.p
// Description : Executes axi_err_resp_vseq via Template Method with Strict
//               Auto-Objection. Configures DIRECT mode, pipelined depth=8,
//               and SVA assertions active to verify FEAT_SLV_15 across AXI4/AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_ERR_RESP_TEST_SV
`define AXI_ERR_RESP_TEST_SV

class axi_err_resp_test extends axi_base_test;

    `uvm_component_utils(axi_err_resp_test)

    function new(string name = "axi_err_resp_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_err_resp_test
    // Description : Configures DIRECT mode, pipelined depth=8, and SVA
    //               assertions active to verify FEAT_SLV_15 across AXI4/AXI3.
    // Switches    : set_ref_mode(DIRECT), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16), set_drain_time(500ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(DIRECT);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_err_resp_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_err_resp_vseq err_vseq;
        if ($cast(err_vseq, vseq))
            err_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
