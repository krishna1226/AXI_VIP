//------------------------------------------------------------------------------
// File        : axi_sva_resp_handshake_err_test.sv
// Component   : axi_sva_resp_handshake_err_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.5 Response, LAST & Check-Suppression SVA
// Author      : krishna.p
// Description : Executes axi_sva_resp_handshake_err_vseq via Template Method with
//               axi_err_report_catcher armed for AXI_SVA_ERR. Verifies AR/B/R
//               stability, RLAST/WLAST alignment, READY X/Z, and has_checks=0.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_RESP_HANDSHAKE_ERR_TEST_SV
`define AXI_SVA_RESP_HANDSHAKE_ERR_TEST_SV

class axi_sva_resp_handshake_err_test extends axi_base_test;

    `uvm_component_utils(axi_sva_resp_handshake_err_test)

    axi_err_report_catcher        err_catcher;
    axi_sva_resp_handshake_err_vseq resp_vseq_h;

    function new(string name = "axi_sva_resp_handshake_err_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_sva_resp_handshake_err_test
    // Description : With axi_err_report_catcher armed for AXI_SVA_ERR.
    //               Verifies AR/B/R stability, RLAST/WLAST alignment, READY
    //               X/Z, and has_checks=0.
    // Switches    : set_master_active(0, UVM_PASSIVE),
    //               set_slave_active(0, UVM_PASSIVE),
    //               set_has_scoreboard(1'b0), set_has_ref_model(1'b0),
    //               set_has_checks(1'b1), set_drain_time(200ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_master_active(0, UVM_PASSIVE);
        set_slave_active(0, UVM_PASSIVE);
        set_has_scoreboard(1'b0);
        set_has_ref_model(1'b0);
        set_has_checks(1'b1);
        set_drain_time(200ns);
        super.build_phase(phase);

        err_catcher = axi_err_report_catcher::type_id::create("err_catcher");
        err_catcher.arm_rule("AXI_SVA_ERR", UVM_ERROR);
        uvm_report_cb::add(null, err_catcher);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        resp_vseq_h = axi_sva_resp_handshake_err_vseq::type_id::create("vseq");
        return resp_vseq_h;
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_sva_resp_handshake_err_vseq r_vseq;
        if ($cast(r_vseq, vseq)) begin
            r_vseq.target_version = test_cfg.get_version();
            if (get_master_config(0) != null) begin
                r_vseq.m_vif = get_master_config(0).get_vif();
                if (r_vseq.m_vif != null) r_vseq.m_vif.check_no_orphans_at_end = 1'b0;
            end
            if (get_slave_config(0) != null) begin
                r_vseq.s_vif = get_slave_config(0).get_vif();
                if (r_vseq.s_vif != null) r_vseq.s_vif.check_no_orphans_at_end = 1'b0;
            end
            r_vseq.err_catcher = err_catcher;
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned sva_cnt;
        super.check_phase(phase);

        sva_cnt = err_catcher.get_count("AXI_SVA_ERR");
        `uvm_info("SVA_RESP_CHK", $sformatf("Captured %0d expected AXI_SVA_ERR assertions", sva_cnt), UVM_LOW)

        if (sva_cnt < 14) begin
            `uvm_error("SVA_RESP_MISS", $sformatf("Expected >= 14 AXI_SVA_ERR fires (7 rules x 2 interfaces), got %0d", sva_cnt))
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "ARADDR/ARLEN/ARSIZE/ARBURST/ARID must remain stable")) begin
            `uvm_error("SVA_RESP_MISS", "Missing expected fire for sva_ar_handshake_stability")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "BRESP/BID must remain stable")) begin
            `uvm_error("SVA_RESP_MISS", "Missing expected fire for sva_b_handshake_stability")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "RDATA/RRESP/RLAST/RID must remain stable")) begin
            `uvm_error("SVA_RESP_MISS", "Missing expected fire for sva_r_handshake_stability")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "RLAST asserted prematurely")) begin
            `uvm_error("SVA_RESP_MISS", "Missing expected fire for sva_rlast_not_early")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "RLAST missing on final beat")) begin
            `uvm_error("SVA_RESP_MISS", "Missing expected fire for sva_rlast_on_final_beat")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "WLAST missing on final beat")) begin
            `uvm_error("SVA_RESP_MISS", "Missing expected fire for sva_wlast_on_final_beat")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "READY control signals must not contain X or Z")) begin
            `uvm_error("SVA_RESP_MISS", "Missing expected fire for sva_ctrl_no_x_z_ready")
        end
        if (resp_vseq_h == null || resp_vseq_h.post_disable_cnt != resp_vseq_h.pre_disable_cnt) begin
            `uvm_error("SVA_SUPPRESS_ERR", $sformatf(
                "has_checks=0 failed to suppress SVA fires: pre=%0d post=%0d",
                (resp_vseq_h != null) ? resp_vseq_h.pre_disable_cnt : 0,
                (resp_vseq_h != null) ? resp_vseq_h.post_disable_cnt : 0))
        end
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
