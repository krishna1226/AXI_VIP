//------------------------------------------------------------------------------
// File        : axi_sva_illegal_size_burst_xz_vseq.sv
// Component   : axi_sva_illegal_size_burst_xz_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.7 SVA Size, Burst, Narrow WSTRB & X/Z Traps
// Author      : krishna.p
// Description : Injects controlled protocol violations on passive interfaces to
//               trigger and verify reserved burst (2'b11), AxSIZE overflow, FIXED
//               len > 15, narrow illegal WSTRB, and X/Z payload SVAs on AW/W/B/AR/R,
//               plus has_checks=0 gate suppression.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_ILLEGAL_SIZE_BURST_XZ_VSEQ_SV
`define AXI_SVA_ILLEGAL_SIZE_BURST_XZ_VSEQ_SV

class axi_sva_illegal_size_burst_xz_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_sva_illegal_size_burst_xz_vseq)

    axi_master_vif_t       m_vif;
    axi_slave_vif_t        s_vif;
    axi_err_report_catcher err_catcher;
    int unsigned           pre_disable_cnt  = 0;
    int unsigned           post_disable_cnt = 0;

    function new(string name = "axi_sva_illegal_size_burst_xz_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_sva_illegal_size_burst_xz_vseq
    // Description : Injects controlled protocol violations on passive
    //               interfaces to trigger and verify reserved burst (2'b11),
    //               AxSIZE overflow, FIXED len > 15, narrow illegal WSTRB,
    //               and X/Z payload SVAs on AW/W/B/AR/R, plus has_checks=0
    //               gate suppression.
    // Knobs       : m_vif, s_vif, err_catcher, pre_disable_cnt=0,
    //               post_disable_cnt=0
    //--------------------------------------------------------------------------
    virtual task body();
        localparam int unsigned     STRB_W       = `AXI_DEFAULT_STRB_WIDTH;
        localparam bit [2:0]        LEGAL_SIZE   = (STRB_W >= 4) ? 3'd2 : $clog2(STRB_W);
        localparam bit [2:0]        ILLEGAL_SIZE = 3'($clog2(STRB_W) + 1);
        localparam bit [STRB_W-1:0] ALL_STRB     = {STRB_W{1'b1}};
        localparam bit [STRB_W-1:0] LANE0_STRB   = {{(STRB_W-1){1'b0}}, 1'b1};

        if (m_vif == null || s_vif == null) begin
            `uvm_fatal("SVA57_NOVIF", "m_vif or s_vif is null")
            return;
        end

        drive_bus_idle(m_vif, s_vif);
        @(m_vif.drv_cb iff (m_vif.reset_n === 1'b1));
        repeat (3) @(m_vif.drv_cb);

        // 1. Reserved AWBURST = 2'b11 & ARBURST = 2'b11
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awaddr  <= 32'h0000_1000;
        m_vif.drv_cb.awlen   <= 8'd0;
        m_vif.drv_cb.awsize  <= LEGAL_SIZE;
        m_vif.drv_cb.awburst <= 2'b11;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;
        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wstrb   <= ALL_STRB;
        m_vif.drv_cb.wlast   <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;

        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.araddr  <= 32'h0000_1000;
        m_vif.drv_cb.arlen   <= 8'd0;
        m_vif.drv_cb.arsize  <= LEGAL_SIZE;
        m_vif.drv_cb.arburst <= 2'b11;
        s_vif.drv_cb.arready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 2. Illegal AWSIZE / ARSIZE > DATA_WIDTH/8
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awaddr  <= 32'h0000_2000;
        m_vif.drv_cb.awlen   <= 8'd0;
        m_vif.drv_cb.awsize  <= ILLEGAL_SIZE;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;
        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wstrb   <= ALL_STRB;
        m_vif.drv_cb.wlast   <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;

        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.araddr  <= 32'h0000_2000;
        m_vif.drv_cb.arlen   <= 8'd0;
        m_vif.drv_cb.arsize  <= ILLEGAL_SIZE;
        m_vif.drv_cb.arburst <= 2'b01;
        s_vif.drv_cb.arready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 3. FIXED Burst Length > 15 (awburst=2'b00, awlen=16; arburst=2'b00, arlen=16)
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awaddr  <= 32'h0000_3000;
        m_vif.drv_cb.awlen   <= 8'd16;
        m_vif.drv_cb.awsize  <= LEGAL_SIZE;
        m_vif.drv_cb.awburst <= 2'b00;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;
        for (int unsigned b = 0; b <= 16; b++) begin
            m_vif.drv_cb.wvalid <= 1'b1;
            m_vif.drv_cb.wstrb  <= ALL_STRB;
            m_vif.drv_cb.wlast  <= (b == 16);
            s_vif.drv_cb.wready <= 1'b1;
            @(m_vif.drv_cb);
        end
        m_vif.drv_cb.wvalid <= 1'b0;
        m_vif.drv_cb.wlast  <= 1'b0;
        s_vif.drv_cb.wready <= 1'b0;

        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.araddr  <= 32'h0000_3000;
        m_vif.drv_cb.arlen   <= 8'd16;
        m_vif.drv_cb.arsize  <= LEGAL_SIZE;
        m_vif.drv_cb.arburst <= 2'b00;
        s_vif.drv_cb.arready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 4. Narrow WSTRB Legal Check: 1-byte transfer at +0 driving inactive upper strobes all-1s
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awaddr  <= 32'h0000_4000;
        m_vif.drv_cb.awlen   <= 8'd0;
        m_vif.drv_cb.awsize  <= 3'd0;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;
        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wdata   <= 'h1122_3344;
        m_vif.drv_cb.wstrb   <= ALL_STRB;
        m_vif.drv_cb.wlast   <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 5. Payload X/Z Faults on AW, W (active lane), B, AR, R
        // AW payload X
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= 4'h1;
        m_vif.drv_cb.awaddr  <= 'hXXXX_5000;
        m_vif.drv_cb.awlen   <= 8'd0;
        m_vif.drv_cb.awsize  <= LEGAL_SIZE;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        m_vif.drv_cb.awaddr  <= 'h0000_5000;
        s_vif.drv_cb.awready <= 1'b0;

        // W payload X on enabled byte lane 0 (match WID=1 for AXI3 compatibility)
        m_vif.drv_cb.wvalid  <= 1'b1;
        m_vif.drv_cb.wid     <= 4'h1;
        m_vif.drv_cb.wdata   <= 'h0000_00XX;
        m_vif.drv_cb.wstrb   <= LANE0_STRB;
        m_vif.drv_cb.wlast   <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.wid     <= '0;
        m_vif.drv_cb.wdata   <= '0;
        m_vif.drv_cb.wlast   <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;

        // B payload X (bresp = 2'bxx for active AWID 0x1)
        s_vif.drv_cb.bvalid  <= 1'b1;
        s_vif.drv_cb.bid     <= 4'h1;
        s_vif.drv_cb.bresp   <= 2'bxx;
        m_vif.drv_cb.bready  <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.bvalid  <= 1'b0;
        s_vif.drv_cb.bresp   <= 2'b00;
        m_vif.drv_cb.bready  <= 1'b0;

        // AR payload X
        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.arid    <= 4'h2;
        m_vif.drv_cb.araddr  <= 'hXXXX_6000;
        m_vif.drv_cb.arlen   <= 8'd0;
        m_vif.drv_cb.arsize  <= LEGAL_SIZE;
        m_vif.drv_cb.arburst <= 2'b01;
        s_vif.drv_cb.arready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        m_vif.drv_cb.araddr  <= 'h0000_6000;
        s_vif.drv_cb.arready <= 1'b0;

        // R payload X
        s_vif.drv_cb.rvalid  <= 1'b1;
        s_vif.drv_cb.rid     <= 4'h2;
        s_vif.drv_cb.rdata   <= 'hXXXX_1234;
        s_vif.drv_cb.rresp   <= 2'b00;
        s_vif.drv_cb.rlast   <= 1'b1;
        m_vif.drv_cb.rready  <= 1'b1;
        @(m_vif.drv_cb);
        s_vif.drv_cb.rvalid  <= 1'b0;
        s_vif.drv_cb.rdata   <= '0;
        s_vif.drv_cb.rlast   <= 1'b0;
        m_vif.drv_cb.rready  <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        pre_disable_cnt = (err_catcher != null) ? err_catcher.get_count("AXI_SVA_ERR") : 0;

        // Disable has_checks and confirm zero additional SVA fires
        m_vif.has_checks = 1'b0;
        s_vif.has_checks = 1'b0;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awburst <= 2'b11;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        m_vif.drv_cb.awburst <= 2'b01;
        s_vif.drv_cb.awready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        post_disable_cnt = (err_catcher != null) ? err_catcher.get_count("AXI_SVA_ERR") : 0;
        m_vif.has_checks = 1'b1;
        s_vif.has_checks = 1'b1;
    endtask

endclass

`endif
