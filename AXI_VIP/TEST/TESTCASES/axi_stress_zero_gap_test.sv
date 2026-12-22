//------------------------------------------------------------------------------
// File        : axi_stress_zero_gap_test.sv
// Component   : axi_stress_zero_gap_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 6.1 Zero-Gap Continuous Throughput Stress
// Author      : krishna.p
// Description : Executes axi_stress_zero_gap_vseq via Template Method with
//               enable_drive_delays=0 on master/slave, depth=32 pipelining,
//               and STORAGE mode across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_ZERO_GAP_TEST_SV
`define AXI_STRESS_ZERO_GAP_TEST_SV

class axi_stress_zero_gap_test extends axi_base_test;

    `uvm_component_utils(axi_stress_zero_gap_test)

    function new(string name = "axi_stress_zero_gap_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_stress_zero_gap_test
    // Description : With enable_drive_delays=0 on master/slave, depth=32
    //               pipelining, and STORAGE mode across AXI4 and AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 32),
    //               set_slave_pipeline_depth(0, 32),
    //               set_slave_fifo_depth(0, 32),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 32);
        set_slave_pipeline_depth(0, 32);
        set_slave_fifo_depth(0, 32);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_stress_zero_gap_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_stress_zero_gap_vseq z_vseq;
        if ($cast(z_vseq, vseq)) begin
            z_vseq.target_version = test_cfg.get_version();
            if (get_master_config(0) != null) z_vseq.m_vif = get_master_config(0).get_vif();
        end
    endfunction

endclass

`endif
