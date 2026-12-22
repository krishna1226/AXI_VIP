//------------------------------------------------------------------------------
// File        : axi_sva_violation_test.sv
// Component   : axi_sva_violation_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.2 SVA Handshake Violation Verification
// Author      : krishna.p
// Description : Executes axi_sva_violation_vseq via Template Method with
//               axi_err_report_catcher armed for AXI_SVA_ERR. Verifies exact
//               firing of sva_aw_handshake_stability, sva_w_handshake_stability,
//               sva_wlast_not_early, and sva_ctrl_no_x_z_valid across AXI4/AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_VIOLATION_TEST_SV
`define AXI_SVA_VIOLATION_TEST_SV

class axi_sva_violation_test extends axi_base_test;

    `uvm_component_utils(axi_sva_violation_test)

    axi_err_report_catcher err_catcher;

    function new(string name = "axi_sva_violation_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_sva_violation_test
    // Description : With axi_err_report_catcher armed for AXI_SVA_ERR.
    //               Verifies exact firing of sva_aw_handshake_stability,
    //               sva_w_handshake_stability, sva_wlast_not_early, and
    //               sva_ctrl_no_x_z_valid across AXI4/AXI3.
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
        return axi_sva_violation_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_sva_violation_vseq s_vseq;
        if ($cast(s_vseq, vseq)) begin
            if (get_master_config(0) != null) begin
                s_vseq.m_vif = get_master_config(0).get_vif();
                if (s_vseq.m_vif != null) s_vseq.m_vif.check_no_orphans_at_end = 1'b0;
            end
            if (get_slave_config(0) != null) begin
                s_vseq.s_vif = get_slave_config(0).get_vif();
                if (s_vseq.s_vif != null) s_vseq.s_vif.check_no_orphans_at_end = 1'b0;
            end
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned sva_cnt;
        super.check_phase(phase);

        sva_cnt = err_catcher.get_count("AXI_SVA_ERR");
        `uvm_info("SVA_VIOL_CHK", $sformatf("Captured %0d expected AXI_SVA_ERR assertions", sva_cnt), UVM_LOW)

        if (sva_cnt < 8) begin
            `uvm_error("SVA_VIOL_MISS", $sformatf("Expected >= 8 AXI_SVA_ERR fires (4 rules x 2 interfaces), got %0d", sva_cnt))
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "AWADDR/AWLEN/AWSIZE/AWBURST/AWID must remain stable")) begin
            `uvm_error("SVA_VIOL_MISS", "Missing expected fire for sva_aw_handshake_stability")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "WDATA/WSTRB/WLAST/WID must remain stable")) begin
            `uvm_error("SVA_VIOL_MISS", "Missing expected fire for sva_w_handshake_stability")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "WLAST asserted prematurely")) begin
            `uvm_error("SVA_VIOL_MISS", "Missing expected fire for sva_wlast_not_early")
        end
        if (!err_catcher.has_message_matching("AXI_SVA_ERR", "VALID control signals must not contain X or Z")) begin
            `uvm_error("SVA_VIOL_MISS", "Missing expected fire for sva_ctrl_no_x_z_valid")
        end
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
