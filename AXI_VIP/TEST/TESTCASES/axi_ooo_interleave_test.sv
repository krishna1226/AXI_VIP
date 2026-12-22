//------------------------------------------------------------------------------
// File        : axi_ooo_interleave_test.sv
// Component   : axi_ooo_interleave_test
// Package     : axi_test_pkg
// Role        : Testcase: Out-of-Order & Read Beat Interleaving Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing
//               axi_ooo_interleave_vseq via Template Method with Strict
//               Auto-Objection. Validates FEAT_MST_09 and FEAT_SLV_18 in
//               STORAGE mode across both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_OOO_INTERLEAVE_TEST_SV
`define AXI_OOO_INTERLEAVE_TEST_SV

class axi_ooo_interleave_test extends axi_base_test;

    `uvm_component_utils(axi_ooo_interleave_test)

    function new(string name = "axi_ooo_interleave_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_ooo_interleave_test
    // Description : Validates FEAT_MST_09 and FEAT_SLV_18 in STORAGE mode
    //               across both AXI4 and AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0), set_drain_time(500ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_ooo_interleave_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_ooo_interleave_vseq ooo_vseq;
        if ($cast(ooo_vseq, vseq))
            ooo_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
