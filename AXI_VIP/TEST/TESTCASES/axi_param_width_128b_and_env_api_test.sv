//------------------------------------------------------------------------------
// File        : axi_param_width_128b_and_env_api_test.sv
// Component   : axi_param_width_128b_and_env_api_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.8 Wide 128b Bus & ENV API Closure Test
// Author      : krishna.p
// Description : Runs axi_param_width_128b_and_env_api_vseq via Template Method to
//               validate comp_128b (64/128/8) transfers, CFG_CLAMP warnings, and
//               uncovered ENV/TEST/STORAGE API methods.
//------------------------------------------------------------------------------

`ifndef AXI_PARAM_WIDTH_128B_AND_ENV_API_TEST_SV
`define AXI_PARAM_WIDTH_128B_AND_ENV_API_TEST_SV

class axi_param_width_128b_and_env_api_test extends axi_base_test;

    `uvm_component_utils(axi_param_width_128b_and_env_api_test)

    axi_param_width_128b_and_env_api_vseq w_vseq;
    axi_err_report_catcher                warn_catcher;

    function new(string name = "axi_param_width_128b_and_env_api_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_param_width_128b_and_env_api_test
    // Description : Runs axi_param_width_128b_and_env_api_vseq to validate
    //               comp_128b (64/128/8) transfers, CFG_CLAMP warnings, and
    //               uncovered ENV/TEST/STORAGE API methods.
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

        warn_catcher = axi_err_report_catcher::type_id::create("warn_catcher");
        warn_catcher.arm_rule("CFG_CLAMP", UVM_WARNING);
        uvm_report_cb::add(null, warn_catcher);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_param_width_128b_and_env_api_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(w_vseq, vseq)) begin
            w_vseq.target_version = test_cfg.get_version();
            w_vseq.expect_128b    = $test$plusargs("EXPECT_128B");
            w_vseq.m_cfg          = get_master_config(0);
            w_vseq.s_cfg          = get_slave_config(0);
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (w_vseq == null || !w_vseq.api_verified || w_vseq.ops_completed < 8 || warn_catcher.get_count("CFG_CLAMP") < 4) begin
            `uvm_error("P128_CHK_ERR", "Expected 128b ops or CFG_CLAMP/API checks did not pass")
        end
        warn_catcher.disarm_rule("CFG_CLAMP");
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (warn_catcher != null)
            uvm_report_cb::delete(null, warn_catcher);
    endfunction

endclass

`endif
