//------------------------------------------------------------------------------
// File        : axi_random_id_test.sv
// Component   : axi_random_id_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 3 Random ID & OOO Pipeline Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_random_id_vseq
//               via Template Method with Strict Auto-Objection. Configures
//               pipelined depth=8, slave_fifo_depth=16, and STORAGE mode to
//               stress full 0..15 ID OOO matching in both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_ID_TEST_SV
`define AXI_RANDOM_ID_TEST_SV

class axi_random_id_test extends axi_base_test;

    `uvm_component_utils(axi_random_id_test)

    function new(string name = "axi_random_id_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_random_id_test
    // Description : Configures pipelined depth=8, slave_fifo_depth=16, and
    //               STORAGE mode to stress full 0..15 ID OOO matching in both
    //               AXI4 and AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b1), set_drain_time(600ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b1);
        set_drain_time(600ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_random_id_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_random_id_vseq id_vseq;
        if ($cast(id_vseq, vseq))
            id_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
