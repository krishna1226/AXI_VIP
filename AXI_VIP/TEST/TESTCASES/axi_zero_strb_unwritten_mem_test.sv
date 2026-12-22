//------------------------------------------------------------------------------
// File        : axi_zero_strb_unwritten_mem_test.sv
// Component   : axi_zero_strb_unwritten_mem_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.4 Zero-WSTRB & Unwritten Memory Verification
// Author      : krishna.p
// Description : Configures STORAGE mode with STRB checks enabled and runs
//               axi_zero_strb_unwritten_mem_vseq covering WSTRB=='0 writes,
//               mixed partial strobes, page-edge narrow INCR/WRAP bursts, and
//               unwritten 8'h00 memory reads across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_ZERO_STRB_UNWRITTEN_MEM_TEST_SV
`define AXI_ZERO_STRB_UNWRITTEN_MEM_TEST_SV

class axi_zero_strb_unwritten_mem_test extends axi_base_test;

    `uvm_component_utils(axi_zero_strb_unwritten_mem_test)

    function new(string name = "axi_zero_strb_unwritten_mem_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_zero_strb_unwritten_mem_test
    // Description : Configures STORAGE mode with STRB checks enabled and runs
    //               axi_zero_strb_unwritten_mem_vseq covering WSTRB=='0
    //               writes, mixed partial strobes, page-edge narrow INCR/WRAP
    //               bursts, and unwritten 8'h00 memory reads across AXI4 and
    //               AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_zero_strb_unwritten_mem_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_zero_strb_unwritten_mem_vseq z_vseq;
        if ($cast(z_vseq, vseq))
            z_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
