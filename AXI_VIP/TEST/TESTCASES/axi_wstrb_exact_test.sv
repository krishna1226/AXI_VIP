//------------------------------------------------------------------------------
// File        : axi_wstrb_exact_test.sv
// Component   : axi_wstrb_exact_test
// Package     : axi_test_pkg
// Role        : Testcase: Exact Write Strobe Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_wstrb_exact_vseq
//               via the Template Method with Strict Auto-Objection.
//               Validates (exact byte strobes)
//               (unaligned narrow transfers) under AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_WSTRB_EXACT_TEST_SV
`define AXI_WSTRB_EXACT_TEST_SV

class axi_wstrb_exact_test extends axi_base_test;

    `uvm_component_utils(axi_wstrb_exact_test)

    function new(string name = "axi_wstrb_exact_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_wstrb_exact_test
    // Description : Validates (exact byte strobes) (unaligned narrow
    //               transfers) under AXI4 and AXI3.
    // Switches    : set_master_pipelined(0, 1'b0),
    //               set_master_drive_delays(0, 1'b0), set_drain_time(300ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_master_pipelined(0, 1'b0);
        set_master_drive_delays(0, 1'b0);
        set_drain_time(300ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_wstrb_exact_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_wstrb_exact_vseq strb_vseq;
        if ($cast(strb_vseq, vseq))
            strb_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
