//------------------------------------------------------------------------------
// File        : axi_rd_exp_orphan_fatality_test.sv
// Component   : axi_rd_exp_orphan_fatality_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.10 READ & EXP Orphan Fatality Verification
// Author      : krishna.p
// Description : Configures max_orphans=4 with has_ref_model=0 and verifies
//               SCB_MAX_ORPHANS fatality triggers on both ACT READ (act_rd_q)
//               and EXP WRITE/READ (exp_wr_q, exp_rd_q) orphan queues.
//------------------------------------------------------------------------------

`ifndef AXI_RD_EXP_ORPHAN_FATALITY_TEST_SV
`define AXI_RD_EXP_ORPHAN_FATALITY_TEST_SV

class axi_rd_exp_orphan_fatality_test extends axi_base_test;

    `uvm_component_utils(axi_rd_exp_orphan_fatality_test)

    axi_err_report_catcher           err_catcher;
    axi_rd_exp_orphan_fatality_vseq  o_vseq;

    function new(string name = "axi_rd_exp_orphan_fatality_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_rd_exp_orphan_fatality_test
    // Description : Configures max_orphans=4 with has_ref_model=0 and
    //               verifies SCB_MAX_ORPHANS fatality triggers on both ACT
    //               READ (act_rd_q) and EXP WRITE/READ (exp_wr_q, exp_rd_q)
    //               orphan queues.
    // Switches    : set_max_orphans(4), set_has_ref_model(1'b0),
    //               set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16), set_drain_time(300ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_max_orphans(4);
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
        return axi_rd_exp_orphan_fatality_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(o_vseq, vseq)) begin
            o_vseq.target_version = test_cfg.get_version();
            if (env_h != null) o_vseq.scb_h = env_h.scoreboard;
            if (get_master_config(0) != null) o_vseq.m_vif = get_master_config(0).get_vif();
            o_vseq.err_catcher = err_catcher;
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (o_vseq == null || o_vseq.rd_orphan_fatals < 4 || o_vseq.exp_orphan_fatals < 4) begin
            `uvm_error("ORPHAN510_MISS", $sformatf(
                "Expected >= 4 RD and >= 4 EXP orphan fatals, got rd=%0d exp=%0d",
                (o_vseq != null) ? o_vseq.rd_orphan_fatals : 0,
                (o_vseq != null) ? o_vseq.exp_orphan_fatals : 0))
        end
        if (!err_catcher.has_message_matching("SCB_MAX_ORPHANS", "ACT") ||
            !err_catcher.has_message_matching("SCB_MAX_ORPHANS", "EXP") ||
            !err_catcher.has_message_matching("SCB_MAX_ORPHANS", "READ")) begin
            `uvm_error("ORPHAN510_TBL", "Missing expected ACT/EXP/READ fields in SCB_MAX_ORPHANS diagnostic dump")
        end
        err_catcher.disarm_rule("SCB_MAX_ORPHANS");
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
