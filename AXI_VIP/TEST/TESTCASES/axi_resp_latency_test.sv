//------------------------------------------------------------------------------
// File        : axi_resp_latency_test.sv
// Component   : axi_resp_latency_test
// Package     : axi_test_pkg
// Role        : Testcase: Slave Response Latency Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing axi_resp_latency_vseq
//               via Template Method with Strict Auto-Objection. Validates
//               FEAT_SLV_16 (hook_bvalid_delay / hook_rvalid_delay) in STORAGE
//               mode across both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RESP_LATENCY_TEST_SV
`define AXI_RESP_LATENCY_TEST_SV

class axi_resp_latency_test extends axi_base_test;

    `uvm_component_utils(axi_resp_latency_test)

    function new(string name = "axi_resp_latency_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_resp_latency_test
    // Description : Validates FEAT_SLV_16 (hook_bvalid_delay /
    //               hook_rvalid_delay) in STORAGE mode across both AXI4 and
    //               AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0), set_drain_time(600ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_drain_time(600ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_resp_latency_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_resp_latency_vseq lat_vseq;
        if ($cast(lat_vseq, vseq))
            lat_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
