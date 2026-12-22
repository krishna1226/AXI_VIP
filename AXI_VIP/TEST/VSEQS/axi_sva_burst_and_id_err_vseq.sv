//------------------------------------------------------------------------------
// File        : axi_sva_burst_and_id_err_vseq.sv
// Component   : axi_sva_burst_and_id_err_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.4 Burst, Boundary & ID SVA Triggers
// Author      : krishna.p
// Description : Injects controlled protocol violations on passive interfaces
//               to trigger and verify 4KB boundary, WRAP length/alignment,
//               AXI3 burst length cap (>15), AXI3 orphan WID, and AXI4 WID!=0
//               SVA assertions across master_if and slave_if.
//------------------------------------------------------------------------------

`ifndef AXI_SVA_BURST_AND_ID_ERR_VSEQ_SV
`define AXI_SVA_BURST_AND_ID_ERR_VSEQ_SV

class axi_sva_burst_and_id_err_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_sva_burst_and_id_err_vseq)

    axi_master_vif_t m_vif;
    axi_slave_vif_t  s_vif;
    axi_version_e    target_version = AXI4;

    function new(string name = "axi_sva_burst_and_id_err_vseq");
        super.new(name);
    endfunction

    protected task drive_aw_and_w_beats(
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id,
        bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] addr,
        bit [7:0] len,
        bit [2:0] size,
        bit [1:0] burst,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] wid_val
    );
        m_vif.drv_cb.awvalid <= 1'b1;
        m_vif.drv_cb.awid    <= id;
        m_vif.drv_cb.awaddr  <= addr;
        m_vif.drv_cb.awlen   <= len;
        m_vif.drv_cb.awsize  <= size;
        m_vif.drv_cb.awburst <= burst;
        s_vif.drv_cb.awready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.awvalid <= 1'b0;
        s_vif.drv_cb.awready <= 1'b0;

        for (int unsigned b = 0; b <= len; b++) begin
            m_vif.drv_cb.wvalid <= 1'b1;
            m_vif.drv_cb.wid    <= wid_val;
            m_vif.drv_cb.wdata  <= 32'hD000_0000 + b;
            m_vif.drv_cb.wstrb  <= 4'hF;
            m_vif.drv_cb.wlast  <= (b == len) ? 1'b1 : 1'b0;
            s_vif.drv_cb.wready <= 1'b1;
            @(m_vif.drv_cb);
        end
        m_vif.drv_cb.wvalid <= 1'b0;
        m_vif.drv_cb.wlast  <= 1'b0;
        m_vif.drv_cb.wid    <= '0;
        s_vif.drv_cb.wready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);
    endtask

    protected task drive_ar_pulse(
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id,
        bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] addr,
        bit [7:0] len,
        bit [2:0] size,
        bit [1:0] burst
    );
        m_vif.drv_cb.arvalid <= 1'b1;
        m_vif.drv_cb.arid    <= id;
        m_vif.drv_cb.araddr  <= addr;
        m_vif.drv_cb.arlen   <= len;
        m_vif.drv_cb.arsize  <= size;
        m_vif.drv_cb.arburst <= burst;
        s_vif.drv_cb.arready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.arvalid <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_sva_burst_and_id_err_vseq
    // Description : Injects controlled protocol violations on passive
    //               interfaces to trigger and verify 4KB boundary, WRAP
    //               length/alignment, AXI3 burst length cap (>15), AXI3
    //               orphan WID, and AXI4 WID!=0 SVA assertions across
    //               master_if and slave_if.
    // Knobs       : m_vif, s_vif, target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        if (m_vif == null || s_vif == null) begin
            `uvm_fatal("SVA_BURST_NOVIF", "m_vif or s_vif is null in axi_sva_burst_and_id_err_vseq")
            return;
        end

        drive_bus_idle(m_vif, s_vif);
        @(m_vif.drv_cb iff (m_vif.reset_n === 1'b1));
        repeat (3) @(m_vif.drv_cb);

        `uvm_info(get_name(), "=== Starting Tier 5.4 Burst, Boundary & ID SVA Sequence ===", UVM_LOW)

        // 1. 4KB Boundary Violations (AW & AR)
        `uvm_info(get_name(), "[1/6] Injecting AW/AR 4KB boundary crossing violations", UVM_LOW)
        drive_aw_and_w_beats(4'h0, 32'h0000_0FFC, 8'd1, 3'd2, 2'b01, 4'h0);
        drive_ar_pulse(4'h0, 32'h0000_0FFC, 8'd1, 3'd2, 2'b01);

        // 2. WRAP Illegal Length (len=2) & Unaligned Start Address (AW & AR)
        `uvm_info(get_name(), "[2/6] Injecting AW/AR WRAP length and alignment violations", UVM_LOW)
        drive_aw_and_w_beats(4'h1, 32'h0000_1000, 8'd2, 3'd2, 2'b10, (target_version == AXI3) ? 4'h1 : 4'h0);
        drive_aw_and_w_beats(4'h2, 32'h0000_1001, 8'd1, 3'd2, 2'b10, (target_version == AXI3) ? 4'h2 : 4'h0);
        drive_ar_pulse(4'h1, 32'h0000_1000, 8'd2, 3'd2, 2'b10);
        drive_ar_pulse(4'h2, 32'h0000_1002, 8'd3, 3'd2, 2'b10);

        // 3. AXI3 Mode Checks: Burst Length > 15 (AW & AR) + Orphan WID
        `uvm_info(get_name(), "[3/6] Injecting AXI3 AWLEN/ARLEN > 15 and orphan WID violations", UVM_LOW)
        m_vif.protocol_version = AXI3;
        s_vif.protocol_version = AXI3;
        @(m_vif.drv_cb);
        drive_aw_and_w_beats(4'h3, 32'h0000_2000, 8'd16, 3'd2, 2'b01, 4'h3);
        drive_ar_pulse(4'h3, 32'h0000_2000, 8'd16, 3'd2, 2'b01);

        // Orphan WID (no active AW for WID=0x7)
        m_vif.drv_cb.wvalid <= 1'b1;
        m_vif.drv_cb.wid    <= 4'h7;
        m_vif.drv_cb.wdata  <= 32'hBAD0_0007;
        m_vif.drv_cb.wstrb  <= 4'hF;
        m_vif.drv_cb.wlast  <= 1'b1;
        s_vif.drv_cb.wready <= 1'b1;
        @(m_vif.drv_cb);
        m_vif.drv_cb.wvalid <= 1'b0;
        m_vif.drv_cb.wlast  <= 1'b0;
        m_vif.drv_cb.wid    <= '0;
        s_vif.drv_cb.wready <= 1'b0;
        repeat (2) @(m_vif.drv_cb);

        // 4. AXI4 Mode Check: WID != 0
        `uvm_info(get_name(), "[4/6] Injecting AXI4 WID != 0 violation", UVM_LOW)
        m_vif.protocol_version = AXI4;
        s_vif.protocol_version = AXI4;
        @(m_vif.drv_cb);
        drive_aw_and_w_beats(4'h4, 32'h0000_3000, 8'd0, 3'd2, 2'b01, 4'h5);

        // Restore configured protocol version
        m_vif.protocol_version = target_version;
        s_vif.protocol_version = target_version;
        repeat (3) @(m_vif.drv_cb);

        `uvm_info(get_name(), "=== Tier 5.4 Burst, Boundary & ID SVA Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
