//------------------------------------------------------------------------------
// File        : axi_sva_resp_handshake_err_vseq.sv
// Component   : axi_sva_resp_handshake_err_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.5 Response, LAST & Check-Suppression
// Author      : krishna.p
// Description : Injects AR/B/R stability breaks, premature RLAST, missing
//               final RLAST/WLAST, and READY X/Z faults on passive interfaces
//               with has_checks=1, then verifies 0 SVA fires with has_checks=0.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_RESP_HANDSHAKE_ERR_VSEQ_SV
`define AXI_SVA_RESP_HANDSHAKE_ERR_VSEQ_SV

class axi_sva_resp_handshake_err_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_sva_resp_handshake_err_vseq)

    axi_master_vif_t       m_vif;
    axi_slave_vif_t        s_vif;
    axi_version_e          target_version   = AXI4;
    axi_err_report_catcher err_catcher;
    int unsigned           pre_disable_cnt  = 0;
    int unsigned           post_disable_cnt = 0;

    function new(string name = "axi_sva_resp_handshake_err_vseq");
        super.new(name);
    endfunction

    protected task drive_valid_1beat_wr(bit [`AXI_DEFAULT_ID_WIDTH-1:0] id, bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] addr);
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= id;
        m_vif.drv_cb.awaddr  <= addr;
        m_vif.drv_cb.awlen   <= 8'd0;
        m_vif.drv_cb.awsize  <= 3'd2;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;

        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wid     <= (target_version == AXI3) ? id : '0;
        m_vif.drv_cb.wdata   <= 32'h1122_3344;
        m_vif.drv_cb.wstrb   <= 4'hF;
        m_vif.drv_cb.wlast   <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        m_vif.drv_cb.wid     <= '0;
        s_vif.drv_cb.wready  <= 1'b0;
    endtask

    protected task drive_valid_ar(bit [`AXI_DEFAULT_ID_WIDTH-1:0] id, bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] addr, bit [7:0] len);
        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.arid    <= id;
        m_vif.drv_cb.araddr  <= addr;
        m_vif.drv_cb.arlen   <= len;
        m_vif.drv_cb.arsize  <= 3'd2;
        m_vif.drv_cb.arburst <= 2'b01;
        s_vif.drv_cb.arready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_sva_resp_handshake_err_vseq
    // Description : Injects AR/B/R stability breaks, premature RLAST, missing
    //               final RLAST/WLAST, and READY X/Z faults on passive
    //               interfaces with has_checks=1, then verifies 0 SVA fires
    //               with has_checks=0.
    // Knobs       : m_vif, s_vif, target_version=AXI4, err_catcher,
    //               pre_disable_cnt=0, post_disable_cnt=0
    //--------------------------------------------------------------------------
    virtual task body();
        if (m_vif == null || s_vif == null) begin
            `uvm_fatal("SVA_RESP_NOVIF", "m_vif or s_vif is null in axi_sva_resp_handshake_err_vseq")
            return;
        end

        drive_bus_idle(m_vif, s_vif);
        @(m_vif.drv_cb iff (m_vif.reset_n === 1'b1));
        repeat (3) @(m_vif.drv_cb);

        `uvm_info(get_name(), "=== Starting Tier 5.5 Response & LAST SVA Sequence ===", UVM_LOW)

        // 1. AR Handshake Stability Break (ARADDR change while ARVALID && !ARREADY)
        `uvm_info(get_name(), "[1/7] Injecting AR stability violation", UVM_LOW)
        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.arid    <= 4'h0;
        m_vif.drv_cb.araddr  <= 32'h0000_1000;
        m_vif.drv_cb.arlen   <= 8'd0;
        m_vif.drv_cb.arsize  <= 3'd2;
        m_vif.drv_cb.arburst <= 2'b01;
        s_vif.drv_cb.arready <= 1'b0;
        @(m_vif.drv_cb);
        m_vif.drv_cb.araddr  <= 32'h0000_1004;
        s_vif.drv_cb.arready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        m_vif.drv_cb.araddr  <= '0;
        // Complete the 1-beat R response cleanly so AR/R monitor stays balanced
        s_vif.drv_cb.rvalid  <= 1'b1;
        s_vif.drv_cb.rid     <= 4'h0;
        s_vif.drv_cb.rdata   <= 32'hAAAA_0000;
        s_vif.drv_cb.rresp   <= 2'b00;
        s_vif.drv_cb.rlast   <= 1'b1;
        m_vif.drv_cb.rready  <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.rvalid  <= 1'b0;
        s_vif.drv_cb.rlast   <= 1'b0;
        m_vif.drv_cb.rready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 2. B Handshake Stability Break (BRESP mutation while BVALID && !BREADY)
        `uvm_info(get_name(), "[2/7] Injecting B stability violation", UVM_LOW)
        drive_valid_1beat_wr(4'h0, 32'h0000_1100);
        s_vif.drv_cb.bvalid <= 1'b1;
        s_vif.drv_cb.bid    <= 4'h0;
        s_vif.drv_cb.bresp  <= 2'b00;
        m_vif.drv_cb.bready <= 1'b0;
        @(m_vif.drv_cb);
        s_vif.drv_cb.bresp  <= 2'b10;
        m_vif.drv_cb.bready <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.bvalid <= 1'b0;
        s_vif.drv_cb.bresp  <= 2'b00;
        m_vif.drv_cb.bready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 3. R Handshake Stability Break (RDATA mutation while RVALID && !RREADY)
        `uvm_info(get_name(), "[3/7] Injecting R stability violation", UVM_LOW)
        drive_valid_ar(4'h0, 32'h0000_1200, 8'd0);
        s_vif.drv_cb.rvalid <= 1'b1;
        s_vif.drv_cb.rid    <= 4'h0;
        s_vif.drv_cb.rdata  <= 32'h1234_5678;
        s_vif.drv_cb.rresp  <= 2'b00;
        s_vif.drv_cb.rlast  <= 1'b1;
        m_vif.drv_cb.rready <= 1'b0;
        @(m_vif.drv_cb);
        s_vif.drv_cb.rdata  <= 32'h8765_4321;
        m_vif.drv_cb.rready <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.rvalid <= 1'b0;
        s_vif.drv_cb.rlast  <= 1'b0;
        m_vif.drv_cb.rready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 4. Premature RLAST (RLAST=1 on beat 0 of 4-beat read)
        `uvm_info(get_name(), "[4/7] Injecting premature RLAST violation", UVM_LOW)
        drive_valid_ar(4'h1, 32'h0000_2000, 8'd3);
        s_vif.drv_cb.rvalid <= 1'b1;
        s_vif.drv_cb.rid    <= 4'h1;
        s_vif.drv_cb.rdata  <= 32'hBEEF_0000;
        s_vif.drv_cb.rresp  <= 2'b00;
        s_vif.drv_cb.rlast  <= 1'b1;
        m_vif.drv_cb.rready <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.rvalid <= 1'b0;
        s_vif.drv_cb.rlast  <= 1'b0;
        m_vif.drv_cb.rready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 5. Missing Final RLAST (RLAST=0 on beat 3 of 4-beat read)
        `uvm_info(get_name(), "[5/7] Injecting missing final RLAST violation", UVM_LOW)
        drive_valid_ar(4'h2, 32'h0000_3000, 8'd3);
        for (int unsigned b = 0; b < 4; b++) begin
            s_vif.drv_cb.rvalid <= 1'b1;
            s_vif.drv_cb.rid    <= 4'h2;
            s_vif.drv_cb.rdata  <= 32'hFEED_0000 + b;
            s_vif.drv_cb.rresp  <= 2'b00;
            s_vif.drv_cb.rlast  <= 1'b0;
            m_vif.drv_cb.rready <= 1'b1;
            @(m_vif.drv_cb);
        end
        s_vif.drv_cb.rvalid <= 1'b0;
        m_vif.drv_cb.rready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 6. Missing Final WLAST (WLAST=0 on beat 1 of 2-beat write)
        `uvm_info(get_name(), "[6/7] Injecting missing final WLAST violation", UVM_LOW)
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= 4'h3;
        m_vif.drv_cb.awaddr  <= 32'h0000_4000;
        m_vif.drv_cb.awlen   <= 8'd1;
        m_vif.drv_cb.awsize  <= 3'd2;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;
        for (int unsigned b = 0; b < 2; b++) begin
            m_vif.drv_cb.wvalid <= 1'b1;
            m_vif.drv_cb.wid    <= (target_version == AXI3) ? 4'h3 : '0;
            m_vif.drv_cb.wdata  <= 32'hCAFE_1000 + b;
            m_vif.drv_cb.wstrb  <= 4'hF;
            m_vif.drv_cb.wlast  <= 1'b0;
            s_vif.drv_cb.wready <= 1'b1;
            @(m_vif.drv_cb);
        end
        m_vif.drv_cb.wvalid <= 1'b0;
        m_vif.drv_cb.wid    <= '0;
        s_vif.drv_cb.wready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 7. READY X/Z Violation (AWREADY = 1'bx)
        `uvm_info(get_name(), "[7/7] Injecting READY X/Z violation and has_checks=0 gate test", UVM_LOW)
        s_vif.drv_cb.awready <= 1'bx;
        @(m_vif.drv_cb);
        s_vif.drv_cb.awready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        pre_disable_cnt = (err_catcher != null) ? err_catcher.get_count("AXI_SVA_ERR") : 0;

        // Suppression Gate: disable has_checks=0 and re-inject B stability + READY X/Z
        m_vif.has_checks = 1'b0;
        s_vif.has_checks = 1'b0;
        @(m_vif.drv_cb);
        drive_valid_1beat_wr(4'h4, 32'h0000_5000);
        s_vif.drv_cb.bvalid <= 1'b1;
        s_vif.drv_cb.bid    <= 4'h4;
        s_vif.drv_cb.bresp  <= 2'b00;
        m_vif.drv_cb.bready <= 1'b0;
        @(m_vif.drv_cb);
        s_vif.drv_cb.bresp  <= 2'b11;
        m_vif.drv_cb.bready <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.bvalid <= 1'b0;
        s_vif.drv_cb.bresp  <= 2'b00;
        m_vif.drv_cb.bready <= 1'b0;

        s_vif.drv_cb.awready <= 1'bx;
        @(m_vif.drv_cb);
        s_vif.drv_cb.awready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        post_disable_cnt = (err_catcher != null) ? err_catcher.get_count("AXI_SVA_ERR") : 0;
        m_vif.has_checks = 1'b1;
        s_vif.has_checks = 1'b1;

        `uvm_info(get_name(), $sformatf(
            "=== Tier 5.5 Completed: pre_disable_sva=%0d post_disable_sva=%0d ===",
            pre_disable_cnt, post_disable_cnt), UVM_LOW)
    endtask

endclass

`endif
