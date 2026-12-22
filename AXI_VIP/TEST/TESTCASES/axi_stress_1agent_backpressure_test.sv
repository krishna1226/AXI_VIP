//------------------------------------------------------------------------------
// File        : axi_stress_1agent_backpressure_test.sv
// Component   : axi_stress_1agent_backpressure_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 6.6 Dual-Sided Master+Slave Backpressure Stress
// Author      : krishna.p
// Description : Applies factory overrides for both axi_backpressure_master_driver
//               and axi_backpressure_slave_driver in STORAGE pipelined mode
//               (depth=16, delays=1) and runs axi_stress_1agent_backpressure_vseq.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_1AGENT_BACKPRESSURE_TEST_SV
`define AXI_STRESS_1AGENT_BACKPRESSURE_TEST_SV

class axi_stress_1agent_backpressure_test extends axi_base_test;

    `uvm_component_utils(axi_stress_1agent_backpressure_test)

    axi_stress_1agent_backpressure_vseq bp_vseq;

    function new(string name = "axi_stress_1agent_backpressure_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_stress_1agent_backpressure_test
    // Description : Applies factory overrides for both
    //               axi_backpressure_master_driver and
    //               axi_backpressure_slave_driver in STORAGE pipelined mode
    //               (depth=16, delays=1) and runs
    //               axi_stress_1agent_backpressure_vseq.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b1),
    //               set_slave_drive_delays(0, 1'b1), set_drain_time(2000ns)
    // Overrides   : axi_master_driver -> axi_backpressure_master_driver;
    //               axi_slave_driver -> axi_backpressure_slave_driver
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 16);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b1);
        set_slave_drive_delays(0, 1'b1);
        set_drain_time(2000ns);

        factory.set_type_override_by_type(
            axi_master_driver#()::get_type(),
            axi_backpressure_master_driver#()::get_type()
        );
        factory.set_type_override_by_type(
            axi_slave_driver#()::get_type(),
            axi_backpressure_slave_driver#()::get_type()
        );
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_stress_1agent_backpressure_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(bp_vseq, vseq))
            bp_vseq.target_version = test_cfg.get_version();
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (bp_vseq == null || bp_vseq.total_tx < 36) begin
            `uvm_error("BP66_CHK_ERR", "Expected backpressure stress transactions did not complete")
        end
    endfunction

endclass

`endif
