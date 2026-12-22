//------------------------------------------------------------------------------
// File        : axi_burst_incr_long_test.sv
// Component   : axi_burst_incr_long_test
// Package     : axi_test_pkg
// Role        : Testcase: Extended INCR Burst Length Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_burst_incr_long_vseq
//               via the Template Method with Strict Auto-Objection.
//               Validates (INCR bursts) and (up to 256 beats for AXI4, clamped to 16 beats for AXI3).
//------------------------------------------------------------------------------

`ifndef AXI_BURST_INCR_LONG_TEST_SV
`define AXI_BURST_INCR_LONG_TEST_SV

class axi_burst_incr_long_test extends axi_base_test;

    `uvm_component_utils(axi_burst_incr_long_test)

    function new(string name = "axi_burst_incr_long_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_burst_incr_long_test
    // Description : Validates (INCR bursts) and (up to 256 beats for AXI4,
    //               clamped to 16 beats for AXI3).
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
        return axi_burst_incr_long_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_burst_incr_long_vseq incr_vseq;
        if ($cast(incr_vseq, vseq))
            incr_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
