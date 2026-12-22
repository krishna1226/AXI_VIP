//------------------------------------------------------------------------------
// File        : axi_orphan_fatality_test.sv
// Component   : axi_orphan_fatality_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.3 Scoreboard Orphan Fatality Verification
// Author      : krishna.p
// Description : Configures max_orphans=5 with has_ref_model=0 so 10 master
//               writes accumulate in scoreboard and trigger SCB_MAX_ORPHANS.
//               Captures UVM_FATAL("SCB_MAX_ORPHANS") via axi_err_report_catcher
//               and verifies the diagnostic orphan table in check_phase.
//------------------------------------------------------------------------------

`ifndef AXI_ORPHAN_FATALITY_TEST_SV
`define AXI_ORPHAN_FATALITY_TEST_SV

class axi_orphan_fatality_test extends axi_base_test;

    `uvm_component_utils(axi_orphan_fatality_test)

    axi_err_report_catcher err_catcher;

    function new(string name = "axi_orphan_fatality_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_orphan_fatality_test
    // Description : Configures max_orphans=5 with has_ref_model=0 so 10
    //               master writes accumulate in scoreboard and trigger
    //               SCB_MAX_ORPHANS. Captures UVM_FATAL("SCB_MAX_ORPHANS")
    //               via axi_err_report_catcher and verifies the diagnostic
    //               orphan table in check_phase.
    // Switches    : set_max_orphans(5), set_has_ref_model(1'b0),
    //               set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16), set_drain_time(300ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_max_orphans(5);
        set_has_ref_model(1'b0);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 16);
        set_slave_fifo_depth(0, 16);
        set_drain_time(300ns);
        super.build_phase(phase);

        err_catcher = axi_err_report_catcher::type_id::create("err_catcher");
        err_catcher.arm_rule("SCB_MAX_ORPHANS", UVM_FATAL);
        uvm_report_cb::add(null, err_catcher);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_orphan_fatality_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_orphan_fatality_vseq o_vseq;
        if ($cast(o_vseq, vseq)) begin
            o_vseq.target_version = test_cfg.get_version();
            if (env_h != null) o_vseq.scb_h = env_h.scoreboard;
            if (get_master_config(0) != null) o_vseq.m_vif = get_master_config(0).get_vif();
            o_vseq.err_catcher = err_catcher;
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned fatal_cnt;
        super.check_phase(phase);

        fatal_cnt = err_catcher.get_count("SCB_MAX_ORPHANS");
        `uvm_info("ORPHAN_CHK", $sformatf("Captured %0d expected SCB_MAX_ORPHANS fatals", fatal_cnt), UVM_LOW)

        if (fatal_cnt < 6) begin
            `uvm_error("ORPHAN_CHK_ERR", $sformatf(
                "Expected >= 6 SCB_MAX_ORPHANS fires (unmatched 5..10), got %0d", fatal_cnt))
        end
        if (!err_catcher.has_message_matching("SCB_MAX_ORPHANS", "Orphan threshold reached")) begin
            `uvm_error("ORPHAN_CHK_ERR", "Missing threshold message in SCB_MAX_ORPHANS diagnostic")
        end
        if (!err_catcher.has_message_matching("SCB_MAX_ORPHANS", "| LANE | TYPE     | KIND  | ID     | ADDRESS    | LENGTH | BURST |")) begin
            `uvm_error("ORPHAN_CHK_ERR", "Missing orphan diagnostic table header in SCB_MAX_ORPHANS")
        end
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
