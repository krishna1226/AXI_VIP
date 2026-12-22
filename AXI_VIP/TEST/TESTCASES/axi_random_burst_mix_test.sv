//------------------------------------------------------------------------------
// File        : axi_random_burst_mix_test.sv
// Component   : axi_random_burst_mix_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 3 Random Burst & Size Mix Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing
//               axi_random_burst_mix_vseq via Template Method with Strict
//               Auto-Objection. Exercises 120 randomized FIXED/INCR/WRAP
//               transfers across 1B/2B/4B sizes in STORAGE mode for both
//               AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_BURST_MIX_TEST_SV
`define AXI_RANDOM_BURST_MIX_TEST_SV

class axi_random_burst_mix_test extends axi_base_test;

    `uvm_component_utils(axi_random_burst_mix_test)

    function new(string name = "axi_random_burst_mix_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_random_burst_mix_test
    // Description : Exercises 120 randomized FIXED/INCR/WRAP transfers across
    //               1B/2B/4B sizes in STORAGE mode for both AXI4 and AXI3.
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
        return axi_random_burst_mix_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_random_burst_mix_vseq m_vseq;
        if ($cast(m_vseq, vseq))
            m_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
