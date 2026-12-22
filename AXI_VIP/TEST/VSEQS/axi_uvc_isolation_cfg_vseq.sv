//------------------------------------------------------------------------------
// File        : axi_uvc_isolation_cfg_vseq.sv
// Component   : axi_uvc_isolation_cfg_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 2.17 SLAVE_ONLY 3-Agent Isolation & Reset
// Author      : krishna.p
// Description : Exercises has_master_uvc=0 (SLAVE_ONLY) across NUM_AGENTS=3 odd
//               multi-lane topology using pin-level master BFM, scoreboard
//               replay, and Bug #2 slv_vif mid-reset storage wipe verification.
//------------------------------------------------------------------------------

`ifndef AXI_UVC_ISOLATION_CFG_VSEQ_SV
`define AXI_UVC_ISOLATION_CFG_VSEQ_SV

class axi_uvc_isolation_cfg_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_uvc_isolation_cfg_vseq)

    localparam int unsigned P_ADDR_W = `AXI_DEFAULT_ADDR_WIDTH;
    localparam int unsigned P_DATA_W = `AXI_DEFAULT_DATA_WIDTH;
    localparam int unsigned P_ID_W   = `AXI_DEFAULT_ID_WIDTH;
    localparam int unsigned P_STRB_W = `AXI_DEFAULT_STRB_WIDTH;

    axi_version_e    target_version = AXI4;
    axi_master_vif_t m_vif[3];
    axi_slave_vif_t  s_vif[3];
    axi_scoreboard   scb_h;
    axi_ref_model    ref_h;

    int unsigned pairs_completed          = 0;
    bit          post_reset_zero_verified = 1'b0;

    function new(string name = "axi_uvc_isolation_cfg_vseq");
        super.new(name);
    endfunction

    protected task bfm_write(
        input  int unsigned         lane,
        input  bit [P_ADDR_W-1:0]   addr,
        input  bit [7:0]            len,
        input  bit [2:0]            size,
        input  axi_burst_e          burst,
        input  bit [P_ID_W-1:0]     id,
        input  bit [P_DATA_W-1:0]   seed_data
    );
        axi_master_item_base_t obs_wr;
        axi_resp_e             obs_bresp = OKAY;
        bit                    got_hs;

        obs_wr = axi_master_item_base_t::type_id::create($sformatf("iso_bfm_wr_l%0d", lane));
        obs_wr.protocol_version = target_version;
        obs_wr.axi_kind         = WRITE;
        obs_wr.axi_addr         = addr;
        obs_wr.axi_len          = len;
        obs_wr.axi_size         = size;
        obs_wr.axi_burst        = burst;
        obs_wr.axi_id           = id;
        obs_wr.axi_wid          = (target_version == AXI3) ? id : '0;
        obs_wr.axi_data         = new[len + 1];
        obs_wr.axi_wstrb        = new[len + 1];
        obs_wr.axi_rresp        = new[0];
        for (int unsigned b = 0; b <= len; b++)
            obs_wr.axi_data[b] = seed_data + P_DATA_W'(b);
        obs_wr.calculate_wstrb(STRB_FULL);

        // Drive AW channel
        m_vif[lane].drv_cb.awid    <= id;
        m_vif[lane].drv_cb.awaddr  <= addr;
        m_vif[lane].drv_cb.awlen   <= len;
        m_vif[lane].drv_cb.awsize  <= size;
        m_vif[lane].drv_cb.awburst <= burst[1:0];
        m_vif[lane].drv_cb.awvalid <= 1'b1;
        got_hs = 1'b0;
        for (int unsigned cyc = 0; cyc < 500; cyc++) begin
            @(m_vif[lane].drv_cb);
            if (m_vif[lane].reset_n === 1'b1 && m_vif[lane].drv_cb.awready === 1'b1) begin
                got_hs = 1'b1;
                break;
            end
        end
        m_vif[lane].drv_cb.awvalid <= 1'b0;
        if (!got_hs) `uvm_fatal("ISO_BFM_TO", $sformatf("[LANE %0d] AW handshake timeout", lane))

        // Drive W beats
        for (int unsigned b = 0; b <= len; b++) begin
            m_vif[lane].drv_cb.wid    <= (target_version == AXI3) ? id : '0;
            m_vif[lane].drv_cb.wdata  <= obs_wr.axi_data[b];
            m_vif[lane].drv_cb.wstrb  <= obs_wr.axi_wstrb[b];
            m_vif[lane].drv_cb.wlast  <= (b == len);
            m_vif[lane].drv_cb.wvalid <= 1'b1;
            got_hs = 1'b0;
            for (int unsigned cyc = 0; cyc < 500; cyc++) begin
                @(m_vif[lane].drv_cb);
                if (m_vif[lane].reset_n === 1'b1 && m_vif[lane].drv_cb.wready === 1'b1) begin
                    got_hs = 1'b1;
                    break;
                end
            end
            if (!got_hs) `uvm_fatal("ISO_BFM_TO", $sformatf("[LANE %0d] W beat %0d timeout", lane, b))
        end
        m_vif[lane].drv_cb.wvalid <= 1'b0;
        m_vif[lane].drv_cb.wlast  <= 1'b0;
        m_vif[lane].drv_cb.wid    <= '0;

        // Wait for B response
        m_vif[lane].drv_cb.bready <= 1'b1;
        got_hs = 1'b0;
        for (int unsigned cyc = 0; cyc < 500; cyc++) begin
            @(m_vif[lane].drv_cb);
            if (m_vif[lane].reset_n === 1'b1 && m_vif[lane].drv_cb.bvalid === 1'b1) begin
                obs_bresp = axi_resp_e'(m_vif[lane].drv_cb.bresp);
                got_hs = 1'b1;
                break;
            end
        end
        m_vif[lane].drv_cb.bready <= 1'b0;
        if (!got_hs) `uvm_fatal("ISO_BFM_TO", $sformatf("[LANE %0d] B response timeout", lane))

        obs_wr.axi_bresp = obs_bresp;
        obs_wr.is_error  = (obs_bresp != OKAY);
        if (scb_h != null && lane < scb_h.master_sub.size() && scb_h.master_sub[lane] != null)
            scb_h.master_sub[lane].write(obs_wr);
    endtask

    protected task bfm_read(
        input  int unsigned         lane,
        input  bit [P_ADDR_W-1:0]   addr,
        input  bit [7:0]            len,
        input  bit [2:0]            size,
        input  axi_burst_e          burst,
        input  bit [P_ID_W-1:0]     id,
        output bit [P_DATA_W-1:0]   beat0_data
    );
        axi_master_item_base_t obs_rd;
        bit                    got_hs;
        int unsigned           beats_rcvd = 0;

        obs_rd = axi_master_item_base_t::type_id::create($sformatf("iso_bfm_rd_l%0d", lane));
        obs_rd.protocol_version = target_version;
        obs_rd.axi_kind         = READ;
        obs_rd.axi_addr         = addr;
        obs_rd.axi_len          = len;
        obs_rd.axi_size         = size;
        obs_rd.axi_burst        = burst;
        obs_rd.axi_id           = id;
        obs_rd.axi_wid          = '0;
        obs_rd.axi_data         = new[len + 1];
        obs_rd.axi_wstrb        = new[0];
        obs_rd.axi_rresp        = new[len + 1];
        obs_rd.is_error         = 1'b0;
        beat0_data              = '0;

        // Drive AR channel
        m_vif[lane].drv_cb.arid    <= id;
        m_vif[lane].drv_cb.araddr  <= addr;
        m_vif[lane].drv_cb.arlen   <= len;
        m_vif[lane].drv_cb.arsize  <= size;
        m_vif[lane].drv_cb.arburst <= burst[1:0];
        m_vif[lane].drv_cb.arvalid <= 1'b1;
        got_hs = 1'b0;
        for (int unsigned cyc = 0; cyc < 500; cyc++) begin
            @(m_vif[lane].drv_cb);
            if (m_vif[lane].reset_n === 1'b1 && m_vif[lane].drv_cb.arready === 1'b1) begin
                got_hs = 1'b1;
                break;
            end
        end
        m_vif[lane].drv_cb.arvalid <= 1'b0;
        if (!got_hs) `uvm_fatal("ISO_BFM_TO", $sformatf("[LANE %0d] AR handshake timeout", lane))

        // Receive R beats
        m_vif[lane].drv_cb.rready <= 1'b1;
        for (int unsigned cyc = 0; cyc < 1000; cyc++) begin
            @(m_vif[lane].drv_cb);
            if (m_vif[lane].reset_n === 1'b1 && m_vif[lane].drv_cb.rvalid === 1'b1) begin
                obs_rd.axi_data[beats_rcvd]  = m_vif[lane].drv_cb.rdata;
                obs_rd.axi_rresp[beats_rcvd] = axi_resp_e'(m_vif[lane].drv_cb.rresp);
                if (obs_rd.axi_rresp[beats_rcvd] != OKAY) obs_rd.is_error = 1'b1;
                if (beats_rcvd == 0) beat0_data = m_vif[lane].drv_cb.rdata;
                beats_rcvd++;
                if (beats_rcvd > len) break;
            end
        end
        m_vif[lane].drv_cb.rready <= 1'b0;
        if (beats_rcvd <= len) begin
            `uvm_fatal("ISO_BFM_TO", $sformatf("[LANE %0d] R channel incomplete (%0d/%0d)", lane, beats_rcvd, len + 1))
        end

        if (scb_h != null && lane < scb_h.master_sub.size() && scb_h.master_sub[lane] != null)
            scb_h.master_sub[lane].write(obs_rd);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_uvc_isolation_cfg_vseq
    // Description : Exercises has_master_uvc=0 (SLAVE_ONLY) across
    //               NUM_AGENTS=3 odd multi-lane topology using pin-level
    //               master BFM, scoreboard replay, and slv_vif mid-reset
    //               storage wipe verification.
    // Knobs       : P_ADDR_W=`AXI_DEFAULT_ADDR_WIDTH,
    //               P_DATA_W=`AXI_DEFAULT_DATA_WIDTH,
    //               P_ID_W=`AXI_DEFAULT_ID_WIDTH,
    //               P_STRB_W=`AXI_DEFAULT_STRB_WIDTH, target_version=AXI4,
    //               m_vif[3], s_vif[3], scb_h, ref_h, pairs_completed=0,
    //               post_reset_zero_verified=1'b0
    //--------------------------------------------------------------------------
    virtual task body();
        bit [2:0]          bsize;
        bit [P_DATA_W-1:0] rd_d0, rd_d1, rd_d2, wiped_d0;
        bit [P_DATA_W-1:0] exp_d0;
        for (int unsigned i = 0; i < 3; i++) begin
            if (m_vif[i] == null || s_vif[i] == null) begin
                `uvm_fatal("ISO_NOVIF", $sformatf("Null VIF on isolation lane %0d", i))
                return;
            end
            drive_master_bus_idle(m_vif[i]);
        end

        start_all_slaves();

        for (int unsigned i = 0; i < 3; i++) begin
            for (int unsigned cyc = 0; cyc < 200; cyc++) begin
                @(m_vif[i].drv_cb);
                if (m_vif[i].reset_n === 1'b1) break;
            end
        end
        repeat (2) @(m_vif[0].drv_cb);

        bsize  = (P_DATA_W >= 32) ? 3'd2 : $clog2(P_DATA_W / 8);
        exp_d0 = P_DATA_W'('hCAFE_BABE);

        //--------------------------------------------------------------------
        // Phase 1     : Pre-reset WR+RD pairs across all 3 active slave lanes
        //--------------------------------------------------------------------
        bfm_write(0, P_ADDR_W'('h0000_1000), 8'd1, bsize, INCR, P_ID_W'('h1), exp_d0);
        bfm_read (0, P_ADDR_W'('h0000_1000), 8'd1, bsize, INCR, P_ID_W'('h1), rd_d0);
        if (rd_d0 !== exp_d0) begin
            `uvm_error("ISO_DATA_ERR", $sformatf("Lane 0 pre-reset mismatch exp=0x%0h act=0x%0h", exp_d0, rd_d0))
        end

        bfm_write(1, P_ADDR_W'('h0000_2000), 8'd1, bsize, INCR, P_ID_W'('h2), P_DATA_W'('h1122_3344));
        bfm_read (1, P_ADDR_W'('h0000_2000), 8'd1, bsize, INCR, P_ID_W'('h2), rd_d1);

        bfm_write(2, P_ADDR_W'('h0000_3000), 8'd1, bsize, INCR, P_ID_W'('h3), P_DATA_W'('h5566_7788));
        bfm_read (2, P_ADDR_W'('h0000_3000), 8'd1, bsize, INCR, P_ID_W'('h3), rd_d2);
        pairs_completed += 3;

        repeat (4) @(m_vif[0].drv_cb);

        //--------------------------------------------------------------------
        // Phase 2     : Mid-test reset across all 3 lanes verifying ref_model
        //               slv_vif fallback
        //--------------------------------------------------------------------
        for (int unsigned i = 0; i < 3; i++)
            m_vif[i].reset_n <= 1'b0;
        repeat (5) @(m_vif[0].drv_cb);
        for (int unsigned i = 0; i < 3; i++)
            m_vif[i].reset_n <= 1'b1;
        repeat (4) @(m_vif[0].drv_cb);

        //--------------------------------------------------------------------
        // Phase 3     : Readback at 0x1000 confirms zero-wipe across
        //               ref_model + slave, plus 3 recovery pairs
        //--------------------------------------------------------------------
        bfm_read(0, P_ADDR_W'('h0000_1000), 8'd1, bsize, INCR, P_ID_W'('h4), wiped_d0);
        if (wiped_d0 !== '0) begin
            `uvm_error("ISO_RST_WIPE", $sformatf("Expected wiped 0x0 after slv_vif reset at 0x1000, got 0x%0h", wiped_d0))
        end else
            post_reset_zero_verified = 1'b1;

        bfm_write(0, P_ADDR_W'('h0000_4000), 8'd1, bsize, INCR, P_ID_W'('h5), P_DATA_W'('hDEAD_BEEF));
        bfm_read (0, P_ADDR_W'('h0000_4000), 8'd1, bsize, INCR, P_ID_W'('h5), rd_d0);

        bfm_write(1, P_ADDR_W'('h0000_5000), 8'd1, bsize, INCR, P_ID_W'('h6), P_DATA_W'('hA5A5_5A5A));
        bfm_read (1, P_ADDR_W'('h0000_5000), 8'd1, bsize, INCR, P_ID_W'('h6), rd_d1);

        bfm_write(2, P_ADDR_W'('h0000_6000), 8'd1, bsize, INCR, P_ID_W'('h7), P_DATA_W'('h0F0E_0D0C));
        bfm_read (2, P_ADDR_W'('h0000_6000), 8'd1, bsize, INCR, P_ID_W'('h7), rd_d2);
        pairs_completed += 3;

        repeat (4) @(m_vif[0].drv_cb);
        `uvm_info(get_name(), $sformatf("Tier 2.17 SLAVE_ONLY 3-lane isolation passed (%s): pairs=%0d",
                                        target_version.name(), pairs_completed), UVM_LOW)
    endtask

endclass

`endif
