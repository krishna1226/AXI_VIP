//------------------------------------------------------------------------------
// File        : axi_stress_clock_boundary_test.sv
// Component   : axi_stress_clock_boundary_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 6.5 500 MHz Clock Boundary Stress Test
// Author      : krishna.p
// Description : Configures 4 active agents in pipelined zero-delay STORAGE
//               mode with native 500 MHz clock (set_clock_half_period(1ns))
//               and runs axi_stress_clock_boundary_vseq across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_CLOCK_BOUNDARY_TEST_SV
`define AXI_STRESS_CLOCK_BOUNDARY_TEST_SV

class axi_stress_clock_boundary_test extends axi_base_test;

    `uvm_component_utils(axi_stress_clock_boundary_test)

    function new(string name = "axi_stress_clock_boundary_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_stress_clock_boundary_test
    // Description : Configures 4 active agents in pipelined zero-delay
    //               STORAGE mode with native 500 MHz clock
    //               (set_clock_half_period(1ns)) and runs
    //               axi_stress_clock_boundary_vseq across AXI4 and AXI3.
    // Switches    : set_num_agents(4), set_ref_mode(STORAGE),
    //               set_clock_half_period(1ns),
    //               set_all_masters_pipelined(1'b1),
    //               set_all_masters_drive_delays(1'b0),
    //               set_all_slaves_drive_delays(1'b0),
    //               set_master_pipeline_depth(i, 16),
    //               set_slave_pipeline_depth(i, 16),
    //               set_slave_fifo_depth(i, 16), set_drain_time(200ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_num_agents(4);
        set_ref_mode(STORAGE);
        set_clock_half_period(1ns);
        set_all_masters_pipelined(1'b1);
        set_all_masters_drive_delays(1'b0);
        set_all_slaves_drive_delays(1'b0);
        for (int unsigned i = 0; i < 4; i++) begin
            set_master_pipeline_depth(i, 16);
            set_slave_pipeline_depth(i, 16);
            set_slave_fifo_depth(i, 16);
        end
        set_drain_time(200ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_stress_clock_boundary_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_stress_clock_boundary_vseq c_vseq;
        if ($cast(c_vseq, vseq)) begin
            c_vseq.target_version = test_cfg.get_version();
            c_vseq.expect_500mhz  = $test$plusargs("EXPECT_500MHZ");
            if (get_master_config(0) != null)
                c_vseq.m_vif = get_master_config(0).get_vif();
        end
    endfunction

endclass

`endif
