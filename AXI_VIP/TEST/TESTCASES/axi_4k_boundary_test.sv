//------------------------------------------------------------------------------
// File        : axi_4k_boundary_test.sv
// Component   : axi_4k_boundary_test
// Package     : axi_test_pkg
// Role        : Testcase: 4KB Address Boundary Enforcement
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_4k_boundary_vseq
//               via the Template Method with Strict Auto-Objection.
//               Validates across both AXI4 and AXI3 configurations.
//------------------------------------------------------------------------------

`ifndef AXI_4K_BOUNDARY_TEST_SV
`define AXI_4K_BOUNDARY_TEST_SV

class axi_4k_boundary_test extends axi_base_test;

    `uvm_component_utils(axi_4k_boundary_test)

    function new(string name = "axi_4k_boundary_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_4k_boundary_test
    // Description : Validates across both AXI4 and AXI3 configurations.
    // Switches    : set_master_pipelined(0, 1'b0),
    //               set_master_drive_delays(0, 1'b0), set_drain_time(500ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_master_pipelined(0, 1'b0);
        set_master_drive_delays(0, 1'b0);
        set_drain_time(500ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_4k_boundary_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_4k_boundary_vseq bnd_vseq;
        if ($cast(bnd_vseq, vseq))
            bnd_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
