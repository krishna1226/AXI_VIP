//------------------------------------------------------------------------------
// File        : axi_sva_resp_order_and_overrun_vseq.sv
// Component   : axi_sva_resp_order_and_overrun_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.8 SVA Order, Overrun, Early-W & Reset Traps
// Author      : krishna.p
// Description : Injects BVALID before WLAST, mismatched BID, unmatched RID,
//               W/R beat count overruns, mismatched early W-before-AW burst lengths
//               in AXI4 and AXI3, and settled/post-reset VALID violations.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_RESP_ORDER_AND_OVERRUN_VSEQ_SV
`define AXI_SVA_RESP_ORDER_AND_OVERRUN_VSEQ_SV

class axi_sva_resp_order_and_overrun_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_sva_resp_order_and_overrun_vseq)

    axi_master_vif_t m_vif;
    axi_slave_vif_t  s_vif;

    function new(string name = "axi_sva_resp_order_and_overrun_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_sva_resp_order_and_overrun_vseq
    // Description : Injects BVALID before WLAST, mismatched BID, unmatched
    //               RID, W/R beat count overruns, mismatched early
    //               W-before-AW burst lengths in AXI4 and AXI3, and
    //               settled/post-reset VALID violations.
    // Knobs       : m_vif, s_vif
    //--------------------------------------------------------------------------
    virtual task body();
        axi_version_e orig_ver;
        if (m_vif == null || s_vif == null) begin
            `uvm_fatal("SVA58_NOVIF", "m_vif or s_vif is null")
            return;
        end
        orig_ver = m_vif.protocol_version;

        drive_bus_idle(m_vif, s_vif);
        @(m_vif.drv_cb iff (m_vif.reset_n === 1'b1));
        repeat (3) @(m_vif.drv_cb);

        // 1. Orphan BID (BVALID with BID=0xE and no active AW) -> sva_bid_matches_active_aw
        s_vif.drv_cb.bvalid <= 1'b1;
        s_vif.drv_cb.bid    <= 4'hE;
        s_vif.drv_cb.bresp  <= 2'b00;
        m_vif.drv_cb.bready <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.bvalid <= 1'b0;
        m_vif.drv_cb.bready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 2. Premature BVALID after AW but before WLAST -> sva_bvalid_after_aw_and_wlast
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= 4'h1;
        m_vif.drv_cb.awaddr  <= 32'h0000_1000;
        m_vif.drv_cb.awlen   <= 8'd0;
        m_vif.drv_cb.awsize  <= 3'd2;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;

        s_vif.drv_cb.bvalid  <= 1'b1;
        s_vif.drv_cb.bid     <= 4'h1;
        s_vif.drv_cb.bresp   <= 2'b00;
        m_vif.drv_cb.bready  <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.bvalid  <= 1'b0;
        m_vif.drv_cb.bready  <= 1'b0;

        // Cleanly retire WLAST then B to flush AW(1)
        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wid     <= 4'h1;
        m_vif.drv_cb.wstrb   <= 4'hF;
        m_vif.drv_cb.wlast   <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wid     <= '0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;
        s_vif.drv_cb.bvalid  <= 1'b1;
        s_vif.drv_cb.bid     <= 4'h1;
        m_vif.drv_cb.bready  <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.bvalid  <= 1'b0;
        m_vif.drv_cb.bready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 3. Orphan RID (RVALID with RID=0xD and no active AR) -> sva_rvalid_matches_active_ar
        s_vif.drv_cb.rvalid  <= 1'b1;
        s_vif.drv_cb.rid     <= 4'hD;
        s_vif.drv_cb.rdata   <= 32'hBAD0_DEAD;
        s_vif.drv_cb.rresp   <= 2'b00;
        s_vif.drv_cb.rlast   <= 1'b1;
        m_vif.drv_cb.rready  <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.rvalid  <= 1'b0;
        s_vif.drv_cb.rlast   <= 1'b0;
        m_vif.drv_cb.rready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 3b. Same-cycle ARVALID && ARREADY && RVALID (RID=0xC, no prior AR) -> sva_rvalid_matches_active_ar
        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.arid    <= 4'hC;
        m_vif.drv_cb.araddr  <= 32'h0000_1C00;
        m_vif.drv_cb.arlen   <= 8'd0;
        m_vif.drv_cb.arsize  <= 3'd2;
        m_vif.drv_cb.arburst <= 2'b01;
        s_vif.drv_cb.arready <= 1'b1;
        s_vif.drv_cb.rvalid  <= 1'b1;
        s_vif.drv_cb.rid     <= 4'hC;
        s_vif.drv_cb.rdata   <= 32'hBAD0_000C;
        s_vif.drv_cb.rresp   <= 2'b00;
        s_vif.drv_cb.rlast   <= 1'b1;
        m_vif.drv_cb.rready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        s_vif.drv_cb.rvalid  <= 1'b0;
        s_vif.drv_cb.rlast   <= 1'b0;
        m_vif.drv_cb.rready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 4. Write overrun: AWLEN=1 (2 beats), send 3 beats with WLAST=0 -> sva_w_no_extra_beats
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= 4'h2;
        m_vif.drv_cb.awaddr  <= 32'h0000_2000;
        m_vif.drv_cb.awlen   <= 8'd1;
        m_vif.drv_cb.awsize  <= 3'd2;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;
        for (int unsigned b = 0; b < 3; b++) begin
            m_vif.drv_cb.wvalid <= 1'b1;
            m_vif.drv_cb.wid    <= 4'h2;
            m_vif.drv_cb.wstrb  <= 4'hF;
            m_vif.drv_cb.wlast  <= (b == 2);
            s_vif.drv_cb.wready <= 1'b1;
            @(m_vif.drv_cb);
        end
        m_vif.drv_cb.wvalid <= 1'b0;
        m_vif.drv_cb.wid    <= '0;
        m_vif.drv_cb.wlast  <= 1'b0;
        s_vif.drv_cb.wready <= 1'b0;

        // 5. Read overrun: ARLEN=1 (2 beats), send 3 R beats -> sva_r_no_extra_beats
        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.arid    <= 4'h3;
        m_vif.drv_cb.araddr  <= 32'h0000_3000;
        m_vif.drv_cb.arlen   <= 8'd1;
        m_vif.drv_cb.arsize  <= 3'd2;
        m_vif.drv_cb.arburst <= 2'b01;
        s_vif.drv_cb.arready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        for (int unsigned b = 0; b < 3; b++) begin
            s_vif.drv_cb.rvalid <= 1'b1;
            s_vif.drv_cb.rid    <= 4'h3;
            s_vif.drv_cb.rlast  <= (b == 2);
            m_vif.drv_cb.rready <= 1'b1;
            @(m_vif.drv_cb);
        end
        s_vif.drv_cb.rvalid <= 1'b0;
        s_vif.drv_cb.rlast  <= 1'b0;
        m_vif.drv_cb.rready <= 1'b0;

        // 6. Early W length mismatch in AXI4 (2 early W beats, then AWLEN=3)
        m_vif.protocol_version = AXI4;
        s_vif.protocol_version = AXI4;
        @(m_vif.drv_cb);
        for (int unsigned b = 0; b < 2; b++) begin
            m_vif.drv_cb.wvalid <= 1'b1;
            m_vif.drv_cb.wstrb  <= 4'hF;
            m_vif.drv_cb.wlast  <= (b == 1);
            s_vif.drv_cb.wready <= 1'b1;
            @(m_vif.drv_cb);
        end
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= 4'h4;
        m_vif.drv_cb.awaddr  <= 32'h0000_4000;
        m_vif.drv_cb.awlen   <= 8'd3;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;

        // 7. Early W length mismatch in AXI3 (2 early W beats WID=5, then AWID=5 AWLEN=3)
        m_vif.protocol_version = AXI3;
        s_vif.protocol_version = AXI3;
        @(m_vif.drv_cb);
        for (int unsigned b = 0; b < 2; b++) begin
            m_vif.drv_cb.wvalid <= 1'b1;
            m_vif.drv_cb.wid    <= 4'h5;
            m_vif.drv_cb.wstrb  <= 4'hF;
            m_vif.drv_cb.wlast  <= (b == 1);
            s_vif.drv_cb.wready <= 1'b1;
            @(m_vif.drv_cb);
        end
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        m_vif.drv_cb.wid     <= '0;
        s_vif.drv_cb.wready  <= 1'b0;
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= 4'h5;
        m_vif.drv_cb.awaddr  <= 32'h0000_5000;
        m_vif.drv_cb.awlen   <= 8'd3;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;
        m_vif.protocol_version = orig_ver;
        s_vif.protocol_version = orig_ver;
        repeat (2) @(m_vif.drv_cb);

        // 8. Settled reset master AWVALID & slave BVALID, plus post-reset exit ARVALID violation
        m_vif.reset_n        <= 1'b0;
        m_vif.drv_cb.awvalid <= 1'b1;
        s_vif.drv_cb.bvalid  <= 1'b1;
        @(m_vif.drv_cb);
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.bvalid  <= 1'b0;
        m_vif.drv_cb.arvalid <= 1'b1;
        s_vif.drv_cb.arready <= 1'b1;
        m_vif.reset_n        <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);
    endtask

endclass

`endif
