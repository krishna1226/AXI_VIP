//------------------------------------------------------------------------------
// File        : axi_sva_burst_and_id_err_test.sv
// Component   : axi_sva_burst_and_id_err_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.4 Burst, Boundary & ID SVA Negatives
// Author      : krishna.p
// Description : Executes axi_sva_burst_and_id_err_vseq via Template Method with
//               axi_err_report_catcher armed for AXI_SVA_ERR. Verifies 4KB,
//               WRAP, AXI3 len>15, AXI3 orphan WID, and AXI4 WID!=0 SVA fires.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_BURST_AND_ID_ERR_TEST_SV
`define AXI_SVA_BURST_AND_ID_ERR_TEST_SV

class axi_sva_burst_and_id_err_test extends axi_base_test;

    `uvm_component_utils(axi_sva_burst_and_id_err_test)

    axi_err_report_catcher err_catcher;

    function new(string name = "axi_sva_burst_and_id_err_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_sva_burst_and_id_err_test
    // Description : With axi_err_report_catcher armed for AXI_SVA_ERR.
    //               Verifies 4KB, WRAP, AXI3 len>15, AXI3 orphan WID, and
    //               AXI4 WID!=0 SVA fires.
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
        return axi_sva_burst_and_id_err_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_sva_burst_and_id_err_vseq b_vseq;
        if ($cast(b_vseq, vseq)) begin
            b_vseq.target_version = test_cfg.get_version();
            if (get_master_config(0) != null) begin
                b_vseq.m_vif = get_master_config(0).get_vif();
                if (b_vseq.m_vif != null) b_vseq.m_vif.check_no_orphans_at_end = 1'b0;
            end
            if (get_slave_config(0) != null) begin
                b_vseq.s_vif = get_slave_config(0).get_vif();
                if (b_vseq.s_vif != null) b_vseq.s_vif.check_no_orphans_at_end = 1'b0;
            end
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned sva_cnt;
        super.check_phase(phase);

        sva_cnt = err_catcher.get_count("AXI_SVA_ERR");
        `uvm_info("SVA_BURST_CHK", $sformatf("Captured %0d expected AXI_SVA_ERR assertions", sva_cnt), UVM_LOW)

        if (sva_cnt < 20) begin
            `uvm_error("SVA_BURST_MISS", $sformatf("Expected >= 20 AXI_SVA_ERR fires (10 triggers x 2 interfaces), got %0d", sva_cnt))
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AW INCR burst crosses 4KB address boundary")) begin
            `uvm_error("SVA_BURST_MISS", "Missing expected fire for sva_incr_4k_page_boundary_aw")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AR INCR burst crosses 4KB address boundary")) begin
            `uvm_error("SVA_BURST_MISS", "Missing expected fire for sva_incr_4k_page_boundary_ar")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AW WRAP burst length must be")) begin
            `uvm_error("SVA_BURST_MISS", "Missing expected fire for sva_wrap_burst_rules_aw")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AR WRAP burst length must be")) begin
            `uvm_error("SVA_BURST_MISS", "Missing expected fire for sva_wrap_burst_rules_ar")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AXI3 AWLEN must not exceed 15")) begin
            `uvm_error("SVA_BURST_MISS", "Missing expected fire for sva_axi3_burst_len_cap_aw")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AXI3 ARLEN must not exceed 15")) begin
            `uvm_error("SVA_BURST_MISS", "Missing expected fire for sva_axi3_burst_len_cap_ar")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "has no corresponding active AW address transaction")) begin
            `uvm_error("SVA_BURST_MISS", "Missing expected fire for sva_axi3_wid_has_active_aw")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "WID must be 0 in AXI4 mode")) begin
            `uvm_error("SVA_BURST_MISS", "Missing expected fire for sva_axi4_wid_omitted")
        end
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
