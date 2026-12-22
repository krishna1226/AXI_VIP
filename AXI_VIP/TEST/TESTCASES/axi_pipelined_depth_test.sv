//------------------------------------------------------------------------------
// File        : axi_pipelined_depth_test.sv
// Component   : axi_pipelined_depth_test
// Package     : axi_test_pkg
// Role        : Testcase: Master Pipelined Streaming & Depth Throttling
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_pipelined_depth_vseq
//               via Template Method with Strict Auto-Objection. Validates
//               FEAT_MST_04 (is_pipelined=1) and FEAT_MST_05 (max_pipeline_depth=4)
//               under both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_PIPELINED_DEPTH_TEST_SV
`define AXI_PIPELINED_DEPTH_TEST_SV

class axi_pipelined_depth_test extends axi_base_test;

    `uvm_component_utils(axi_pipelined_depth_test)

    function new(string name = "axi_pipelined_depth_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_pipelined_depth_test
    // Description : Validates FEAT_MST_04 (is_pipelined=1) and FEAT_MST_05
    //               (max_pipeline_depth=4) under both AXI4 and AXI3.
    // Switches    : set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 4),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0), set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 4);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_pipelined_depth_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_pipelined_depth_vseq pipe_vseq;
        if ($cast(pipe_vseq, vseq))
            pipe_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
