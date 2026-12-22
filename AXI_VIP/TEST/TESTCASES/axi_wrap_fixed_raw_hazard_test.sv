//------------------------------------------------------------------------------
// File        : axi_wrap_fixed_raw_hazard_test.sv
// Component   : axi_wrap_fixed_raw_hazard_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.9 WRAP/FIXED RAW & Long Strobe Mix Verification
// Author      : krishna.p
// Description : Configures pipelined STORAGE mode (depth=16) via Template
//               Method to validate Bugs #1 and #8 across WRAP/FIXED RAW
//               interlocks, unaligned FIXED/narrow strobes, and len=255 mix.
//------------------------------------------------------------------------------

`ifndef AXI_WRAP_FIXED_RAW_HAZARD_TEST_SV
`define AXI_WRAP_FIXED_RAW_HAZARD_TEST_SV

class axi_wrap_fixed_raw_hazard_test extends axi_base_test;

    `uvm_component_utils(axi_wrap_fixed_raw_hazard_test)

    axi_wrap_fixed_raw_hazard_vseq wf_vseq;

    function new(string name = "axi_wrap_fixed_raw_hazard_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_wrap_fixed_raw_hazard_test
    // Description : Configures pipelined STORAGE mode (depth=16) to verify
    //               WRAP/FIXED RAW interlocks, unaligned FIXED/narrow
    //               strobes, and len=255 mix.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(600ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 16);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(600ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_wrap_fixed_raw_hazard_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(wf_vseq, vseq))
            wf_vseq.target_version = test_cfg.get_version();
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (wf_vseq == null || wf_vseq.total_tx < 26) begin
            `uvm_error("WF79_CHK", $sformatf("Expected >= 26 WRAP/FIXED/RAW transactions, got %0d",
                                             (wf_vseq != null) ? wf_vseq.total_tx : 0))
        end
    endfunction

endclass

`endif
