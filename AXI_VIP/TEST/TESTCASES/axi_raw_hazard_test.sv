//------------------------------------------------------------------------------
// File        : axi_raw_hazard_test.sv
// Component   : axi_raw_hazard_test
// Package     : axi_test_pkg
// Role        : Testcase: Slave RAW Hazard Interlock Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_raw_hazard_vseq
//               via Template Method with Strict Auto-Objection. Enables
//               ref_mode = STORAGE and pipelined dispatch to verify FEAT_SLV_11,
//               FEAT_SLV_12, and FEAT_SLV_13 under both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RAW_HAZARD_TEST_SV
`define AXI_RAW_HAZARD_TEST_SV

class axi_raw_hazard_test extends axi_base_test;

    `uvm_component_utils(axi_raw_hazard_test)

    function new(string name = "axi_raw_hazard_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_raw_hazard_test
    // Description : Enables ref_mode = STORAGE and pipelined dispatch to
    //               verify FEAT_SLV_11, FEAT_SLV_12, and FEAT_SLV_13 under
    //               both AXI4 and AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0), set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_raw_hazard_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_raw_hazard_vseq raw_vseq;
        if ($cast(raw_vseq, vseq))
            raw_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
