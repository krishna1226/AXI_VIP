//------------------------------------------------------------------------------
// File        : axi_oob_addr_wrap_test.sv
// Component   : axi_oob_addr_wrap_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 2.16 High-Address Saturation & Hazard Clamping
// Author      : krishna.p
// Description : Runs pipelined STORAGE mode at the upper address space ceiling
//               to verify get_burst_range() saturation clamping across INCR,
//               FIXED, and WRAP bursts without overflow wrap-around to 0x0.
//------------------------------------------------------------------------------

`ifndef AXI_OOB_ADDR_WRAP_TEST_SV
`define AXI_OOB_ADDR_WRAP_TEST_SV

class axi_oob_addr_wrap_test extends axi_base_test;

    `uvm_component_utils(axi_oob_addr_wrap_test)

    axi_oob_addr_wrap_vseq oob_vseq;

    function new(string name = "axi_oob_addr_wrap_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_oob_addr_wrap_test
    // Description : Runs pipelined STORAGE mode at the upper address space
    //               ceiling to verify get_burst_range() saturation clamping
    //               across INCR, FIXED, and WRAP bursts without overflow
    //               wrap-around to 0x0.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(300ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(300ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_oob_addr_wrap_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(oob_vseq, vseq))
            oob_vseq.target_version = test_cfg.get_version();
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (oob_vseq == null || oob_vseq.bursts_done < 8) begin
            `uvm_error("OOB_CHK_ERR", "Expected top-of-space burst pairs did not complete")
        end
    endfunction

endclass

`endif
