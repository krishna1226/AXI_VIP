//------------------------------------------------------------------------------
// File        : axi_random_concurrency_test.sv
// Component   : axi_random_concurrency_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 3 Random Concurrency & All-4-Delay Verification
// Author      : krishna.p
// Description : Executes axi_random_concurrency_vseq via Template Method with
//               all 4 VIP delay mechanisms (pre/post_drive_delay, slave READY
//               stalls, slave B/R latencies, master BREADY/RREADY stalls) and
//               dynamic delay toggling across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_CONCURRENCY_TEST_SV
`define AXI_RANDOM_CONCURRENCY_TEST_SV

class axi_random_concurrency_test extends axi_base_test;

    `uvm_component_utils(axi_random_concurrency_test)

    axi_delay_only_cb delay_cb;

    function new(string name = "axi_random_concurrency_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_random_concurrency_test
    // Description : With all 4 VIP delay mechanisms (pre/post_drive_delay,
    //               slave READY stalls, slave B/R latencies, master
    //               BREADY/RREADY stalls) and dynamic delay toggling across
    //               AXI4 and AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b1),
    //               set_slave_drive_delays(0, 1'b1), set_drain_time(800ns)
    // Overrides   : axi_master_driver -> axi_backpressure_master_driver;
    //               axi_slave_driver -> axi_backpressure_slave_driver
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        axi_master_driver#()::type_id::set_type_override(axi_backpressure_master_driver#()::get_type());
        axi_slave_driver#()::type_id::set_type_override(axi_backpressure_slave_driver#()::get_type());

        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b1);
        set_slave_drive_delays(0, 1'b1);
        set_drain_time(800ns);
        super.build_phase(phase);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        delay_cb = axi_delay_only_cb::type_id::create("delay_cb");
        delay_cb.set_active_drive_enabled(1'b0);
        delay_cb.set_pre_drive_delay(1);
        delay_cb.set_post_drive_delay(1);

        if (get_master_config(0) != null)
            delay_cb.clk_vif = get_master_config(0).get_vif();

        // Register via uvm_callbacks only (without set_reset_cb) so pre/post_drive delays run without triggering reset
        if (env_h != null && env_h.master_uvc != null && env_h.master_uvc.master_agents[0].driver != null)
            uvm_callbacks#(axi_master_driver_t, axi_reset_cb)::add(env_h.master_uvc.master_agents[0].driver, delay_cb);
        if (env_h != null && env_h.slave_uvc != null && env_h.slave_uvc.slave_agents[0].driver != null)
            uvm_callbacks#(axi_slave_driver_t, axi_reset_cb)::add(env_h.slave_uvc.slave_agents[0].driver, delay_cb);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_random_concurrency_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_random_concurrency_vseq c_vseq;
        if ($cast(c_vseq, vseq)) begin
            c_vseq.target_version = test_cfg.get_version();
            c_vseq.m_cfg          = get_master_config(0);
            c_vseq.s_cfg          = get_slave_config(0);
            c_vseq.delay_cb       = delay_cb;
        end
    endfunction

endclass

`endif
