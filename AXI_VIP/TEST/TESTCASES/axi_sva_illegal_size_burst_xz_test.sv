//------------------------------------------------------------------------------
// File        : axi_sva_illegal_size_burst_xz_test.sv
// Component   : axi_sva_illegal_size_burst_xz_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.7 SVA Size, Burst, Narrow WSTRB & X/Z Verification
// Author      : krishna.p
// Description : Drives illegal AxBURST, AxSIZE, FIXED length, narrow WSTRB, and
//               payload X/Z on passive interfaces, verifying all 12 SVA rules
//               fire accurately under axi_err_report_catcher and suppress when
//               has_checks=0.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_ILLEGAL_SIZE_BURST_XZ_TEST_SV
`define AXI_SVA_ILLEGAL_SIZE_BURST_XZ_TEST_SV

class axi_sva_illegal_size_burst_xz_test extends axi_base_test;

    `uvm_component_utils(axi_sva_illegal_size_burst_xz_test)

    axi_err_report_catcher             err_catcher;
    axi_sva_illegal_size_burst_xz_vseq v_seq;

    function new(string name = "axi_sva_illegal_size_burst_xz_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_sva_illegal_size_burst_xz_test
    // Description : Drives illegal AxBURST, AxSIZE, FIXED length, narrow
    //               WSTRB, and payload X/Z on passive interfaces, verifying
    //               all 12 SVA rules fire accurately under
    //               axi_err_report_catcher and suppress when has_checks=0.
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
        return axi_sva_illegal_size_burst_xz_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(v_seq, vseq)) begin
            if (get_master_config(0) != null) begin
                v_seq.m_vif = get_master_config(0).get_vif();
                if (v_seq.m_vif != null) v_seq.m_vif.check_no_orphans_at_end = 1'b0;
            end
            if (get_slave_config(0) != null) begin
                v_seq.s_vif = get_slave_config(0).get_vif();
                if (v_seq.s_vif != null) v_seq.s_vif.check_no_orphans_at_end = 1'b0;
            end
            v_seq.err_catcher = err_catcher;
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned sva_cnt;
        super.check_phase(phase);

        sva_cnt = err_catcher.get_count("AXI_SVA_ERR");
        if (sva_cnt < 24) begin
            `uvm_error("SVA57_MISS", $sformatf("Expected >= 24 AXI_SVA_ERR fires (12 rules x 2 interfaces), got %0d", sva_cnt))
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AWBURST=2'b11")) begin
            `uvm_error("SVA57_MISS", "Missing sva_reserved_burst_aw")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "ARBURST=2'b11")) begin
            `uvm_error("SVA57_MISS", "Missing sva_reserved_burst_ar")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AWSIZE=")) begin
            `uvm_error("SVA57_MISS", "Missing sva_burst_size_max_aw")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "ARSIZE=")) begin
            `uvm_error("SVA57_MISS", "Missing sva_burst_size_max_ar")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "FIXED AWLEN=")) begin
            `uvm_error("SVA57_MISS", "Missing sva_fixed_burst_len_cap_aw")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "FIXED ARLEN=")) begin
            `uvm_error("SVA57_MISS", "Missing sva_fixed_burst_len_cap_ar")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "inactive byte lanes")) begin
            `uvm_error("SVA57_MISS", "Missing sva_narrow_wstrb_legal")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AW payload contains X or Z")) begin
            `uvm_error("SVA57_MISS", "Missing sva_aw_payload_no_x_z")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "W payload")) begin
            `uvm_error("SVA57_MISS", "Missing sva_w_payload_no_x_z")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "B payload contains X or Z")) begin
            `uvm_error("SVA57_MISS", "Missing sva_b_payload_no_x_z")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AR payload contains X or Z")) begin
            `uvm_error("SVA57_MISS", "Missing sva_ar_payload_no_x_z")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "R payload contains X or Z")) begin
            `uvm_error("SVA57_MISS", "Missing sva_r_payload_no_x_z")
        end
        if (v_seq != null && (v_seq.post_disable_cnt != v_seq.pre_disable_cnt)) begin
            `uvm_error("SVA57_GATE", "SVA fired while has_checks=0")
        end
        err_catcher.disarm_rule("AXI_SVA_ERR");
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
