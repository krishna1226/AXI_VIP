//------------------------------------------------------------------------------
// File        : axi_burst_wrap_test.sv
// Component   : axi_burst_wrap_test
// Package     : axi_test_pkg
// Role        : Testcase: WRAP Address Burst Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_burst_wrap_vseq
//               via the Template Method with Strict Auto-Objection.
//------------------------------------------------------------------------------

`ifndef AXI_BURST_WRAP_TEST_SV
`define AXI_BURST_WRAP_TEST_SV

class axi_burst_wrap_test extends axi_base_test;

    `uvm_component_utils(axi_burst_wrap_test)

    function new(string name = "axi_burst_wrap_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_burst_wrap_test
    // Description : Configures environment switches and runs
    //               axi_burst_wrap_vseq.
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
        return axi_burst_wrap_vseq::type_id::create("vseq");
    endfunction

endclass

`endif
