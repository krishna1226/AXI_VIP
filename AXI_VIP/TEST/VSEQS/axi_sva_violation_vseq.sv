//------------------------------------------------------------------------------
// File        : axi_sva_violation_vseq.sv
// Component   : axi_sva_violation_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.2 SVA Handshake Violation Triggers
// Author      : krishna.p
// Description : Injects controlled 1-cycle protocol violations on passive
//               master_if/slave_if interfaces to trigger and verify
//               sva_aw_handshake_stability, sva_w_handshake_stability,
//               sva_wlast_not_early, and sva_ctrl_no_x_z_valid via
//               axi_err_report_catcher across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_VIOLATION_VSEQ_SV
`define AXI_SVA_VIOLATION_VSEQ_SV

class axi_sva_violation_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_sva_violation_vseq)

    axi_master_vif_t m_vif;
    axi_slave_vif_t  s_vif;

    function new(string name = "axi_sva_violation_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_sva_violation_vseq
    // Description : Injects controlled 1-cycle protocol violations on passive
    //               master_if/slave_if interfaces to trigger and verify
    //               sva_aw_handshake_stability, sva_w_handshake_stability,
    //               sva_wlast_not_early, and sva_ctrl_no_x_z_valid via
    //               axi_err_report_catcher across AXI4 and AXI3.
    // Knobs       : m_vif, s_vif
    //--------------------------------------------------------------------------
    virtual task body();
        if (m_vif == null || s_vif == null) begin
            `uvm_fatal("SVA_VIOL_NOVIF", "m_vif or s_vif is null in axi_sva_violation_vseq")
            return;
        end

        drive_bus_idle(m_vif, s_vif);
        @(m_vif.drv_cb iff (m_vif.reset_n === 1'b1));
        repeat (3) @(m_vif.drv_cb);

        `uvm_info(get_name(), "=== Starting Tier 5.2 SVA Handshake Violation Sequence ===", UVM_LOW)

        // 1. Trigger sva_aw_handshake_stability: mutate AWADDR while AWVALID && !AWREADY
        `uvm_info(get_name(), "[1/4] Injecting AW stability violation (awaddr change while !awready)", UVM_LOW)
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= '0;
        m_vif.drv_cb.awaddr  <= 32'h0000_1000;
        m_vif.drv_cb.awlen   <= 8'd0;
        m_vif.drv_cb.awsize  <= 3'd2;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b0;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awaddr  <= 32'h0000_1004;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;
        m_vif.drv_cb.awaddr  <= '0;
        // Retire beat 0 of the accepted 1-beat AW so AW/W FIFO stays balanced
        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wid     <= '0;
        m_vif.drv_cb.wdata   <= 32'hAAAA_0001;
        m_vif.drv_cb.wstrb   <= 4'hF;
        m_vif.drv_cb.wlast   <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 2. Trigger sva_w_handshake_stability: deassert WVALID before WREADY
        `uvm_info(get_name(), "[2/4] Injecting W stability violation (wvalid drop while !wready)", UVM_LOW)
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= '0;
        m_vif.drv_cb.awaddr  <= 32'h0000_2000;
        m_vif.drv_cb.awlen   <= 8'd1;
        m_vif.drv_cb.awsize  <= 3'd2;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;

        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wid     <= '0;
        m_vif.drv_cb.wdata   <= 32'hDEAD_BEEF;
        m_vif.drv_cb.wstrb   <= 4'hF;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        @(m_vif.drv_cb);
        // Complete the 2-beat W burst cleanly
        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wdata   <= 32'hDEAD_BEE1;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wdata   <= 32'hDEAD_BEE2;
        m_vif.drv_cb.wlast   <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 3. Trigger sva_wlast_not_early: assert WLAST on beat 0 of 4-beat burst
        `uvm_info(get_name(), "[3/4] Injecting premature WLAST violation (beat 0 of 4-beat burst)", UVM_LOW)
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= '0;
        m_vif.drv_cb.awaddr  <= 32'h0000_3000;
        m_vif.drv_cb.awlen   <= 8'd3;
        m_vif.drv_cb.awsize  <= 3'd2;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;

        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wid     <= '0;
        m_vif.drv_cb.wdata   <= 32'hCAFE_0001;
        m_vif.drv_cb.wstrb   <= 4'hF;
        m_vif.drv_cb.wlast   <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 4. Trigger sva_ctrl_no_x_z_valid: drive AWVALID = 1'bx for 1 cycle
        `uvm_info(get_name(), "[4/4] Injecting X/Z VALID violation (awvalid=1'bx)", UVM_LOW)
        m_vif.drv_cb.awlen   <= '0;
        m_vif.drv_cb.awburst <= '0;
        m_vif.drv_cb.awvalid <= 1'bx;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        repeat (3) @(m_vif.drv_cb);

        `uvm_info(get_name(), "=== Tier 5.2 SVA Handshake Violation Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
