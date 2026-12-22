//------------------------------------------------------------------------------
// File        : axi_random_strobe_test.sv
// Component   : axi_random_strobe_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 3 Random Write Strobe Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing
//               axi_random_strobe_vseq via Template Method with Strict
//               Auto-Objection. Exercises 120 randomized STRB_FULL, STRB_EXACT,
//               and STRB_SPARSE bursts in STORAGE mode for both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_STROBE_TEST_SV
`define AXI_RANDOM_STROBE_TEST_SV

class axi_random_strobe_test extends axi_base_test;

    `uvm_component_utils(axi_random_strobe_test)

    function new(string name = "axi_random_strobe_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_random_strobe_test
    // Description : Exercises 120 randomized STRB_FULL, STRB_EXACT, and
    //               STRB_SPARSE bursts in STORAGE mode for both AXI4 and
    //               AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_random_strobe_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_random_strobe_vseq s_vseq;
        if ($cast(s_vseq, vseq))
            s_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
