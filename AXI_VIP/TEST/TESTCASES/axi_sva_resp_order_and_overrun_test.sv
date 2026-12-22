//------------------------------------------------------------------------------
// File        : axi_sva_resp_order_and_overrun_test.sv
// Component   : axi_sva_resp_order_and_overrun_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.8 SVA Response Order, Overrun & Reset Exit Verification
// Author      : krishna.p
// Description : Executes axi_sva_resp_order_and_overrun_vseq via Template Method and
//               verifies expected firing of sva_bid_matches_active_aw,
//               sva_bvalid_after_aw_and_wlast, sva_rvalid_matches_active_ar,
//               sva_w_no_extra_beats, sva_r_no_extra_beats, early-W length checks,
//               sva_rst_slave_val_zero, and sva_post_reset_valid_low.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_RESP_ORDER_AND_OVERRUN_TEST_SV
`define AXI_SVA_RESP_ORDER_AND_OVERRUN_TEST_SV

class axi_sva_resp_order_and_overrun_test extends axi_base_test;

    `uvm_component_utils(axi_sva_resp_order_and_overrun_test)

    axi_err_report_catcher              err_catcher;
    axi_sva_resp_order_and_overrun_vseq o_vseq;

    function new(string name = "axi_sva_resp_order_and_overrun_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_sva_resp_order_and_overrun_test
    // Description : And verifies expected firing of
    //               sva_bid_matches_active_aw, sva_bvalid_after_aw_and_wlast,
    //               sva_rvalid_matches_active_ar, sva_w_no_extra_beats,
    //               sva_r_no_extra_beats, early-W length checks,
    //               sva_rst_slave_val_zero, and sva_post_reset_valid_low.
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
        err_catcher.arm_rule("monitor", UVM_ERROR);
        uvm_report_cb::add(null, err_catcher);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_sva_resp_order_and_overrun_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(o_vseq, vseq)) begin
            if (get_master_config(0) != null) begin
                o_vseq.m_vif = get_master_config(0).get_vif();
                if (o_vseq.m_vif != null) o_vseq.m_vif.check_no_orphans_at_end = 1'b0;
            end
            if (get_slave_config(0) != null) begin
                o_vseq.s_vif = get_slave_config(0).get_vif();
                if (o_vseq.s_vif != null) o_vseq.s_vif.check_no_orphans_at_end = 1'b0;
            end
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned sva_cnt;
        int unsigned mon_cnt;
        super.check_phase(phase);

        sva_cnt = err_catcher.get_count("AXI_SVA_ERR");
        mon_cnt = err_catcher.get_count("monitor");
        if (sva_cnt < 22) begin
            `uvm_error("SVA58_MISS", $sformatf("Expected >= 22 AXI_SVA_ERR fires across both interfaces, got %0d", sva_cnt))
        end
        if (mon_cnt < 6 ||
            !err_catcher.has_message_matching("monitor", "Spurious B response") ||
            !err_catcher.has_message_matching("monitor", "Spurious R response")) begin
            `uvm_error("SVA58_MISS", $sformatf("Expected >= 6 monitor spurious B/R alerts, got %0d", mon_cnt))
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "no matching active AW")) begin
            `uvm_error("SVA58_MISS", "Missing sva_bid_matches_active_aw")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "before both AW and WLAST completed")) begin
            `uvm_error("SVA58_MISS", "Missing sva_bvalid_after_aw_and_wlast")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "no active matching AR")) begin
            `uvm_error("SVA58_MISS", "Missing sva_rvalid_matches_active_ar")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "exceeds AWLEN + 1")) begin
            `uvm_error("SVA58_MISS", "Missing sva_w_no_extra_beats")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "exceeds ARLEN + 1")) begin
            `uvm_error("SVA58_MISS", "Missing sva_r_no_extra_beats")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "paired AXI4 AWLEN")) begin
            `uvm_error("SVA58_MISS", "Missing sva_early_w_len_match_axi4")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "paired AXI3 AWID")) begin
            `uvm_error("SVA58_MISS", "Missing sva_early_w_len_match_axi3")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "All channel VALID signals must be driven LOW while reset_n is asserted")) begin
            `uvm_error("SVA58_MISS", "Missing sva_rst_val_zero")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "Slave BVALID/RVALID must be driven LOW")) begin
            `uvm_error("SVA58_MISS", "Missing sva_rst_slave_val_zero")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "All channel VALID signals must be LOW exiting reset")) begin
            `uvm_error("SVA58_MISS", "Missing sva_post_reset_valid_low")
        end
        err_catcher.disarm_rule("AXI_SVA_ERR");
        err_catcher.disarm_rule("monitor");
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
