//------------------------------------------------------------------------------
// File        : axi_same_id_ordering_ooo_test.sv
// Component   : axi_same_id_ordering_ooo_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.3 Same-ID FIFO Ordering & OOO Responses
// Author      : krishna.p
// Description : Executes axi_same_id_ordering_ooo_vseq in depth=16 pipelined
//               STORAGE mode with zero drive delays to verify strict same-ID
//               FIFO ordering alongside OOO BRESP and RDATA interleaving.
//------------------------------------------------------------------------------

`ifndef AXI_SAME_ID_ORDERING_OOO_TEST_SV
`define AXI_SAME_ID_ORDERING_OOO_TEST_SV

class axi_same_id_ordering_ooo_test extends axi_base_test;

    `uvm_component_utils(axi_same_id_ordering_ooo_test)

    function new(string name = "axi_same_id_ordering_ooo_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_same_id_ordering_ooo_test
    // Description : Executes axi_same_id_ordering_ooo_vseq in depth=16
    //               pipelined STORAGE mode with zero drive delays to verify
    //               strict same-ID FIFO ordering alongside OOO BRESP and
    //               RDATA interleaving.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(500ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 16);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_same_id_ordering_ooo_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_same_id_ordering_ooo_vseq o_vseq;
        if ($cast(o_vseq, vseq))
            o_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
