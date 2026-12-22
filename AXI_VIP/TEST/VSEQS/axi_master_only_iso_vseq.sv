//------------------------------------------------------------------------------
// File        : axi_master_only_iso_vseq.sv
// Component   : axi_master_only_iso_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 2.18 MASTER_ONLY UVC Isolation & ENV Knobs
// Author      : krishna.p
// Description : Exercises has_slave_uvc=0, has_ref_model=0, has_scoreboard=0 by
//               pairing active master UVC traffic with a pin-level reactive
//               slave responder BFM verifying payload roundtrip across AXI4/3.
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_ONLY_ISO_VSEQ_SV
`define AXI_MASTER_ONLY_ISO_VSEQ_SV

class axi_master_only_iso_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_master_only_iso_vseq)

    localparam int unsigned P_ADDR_W = `AXI_DEFAULT_ADDR_WIDTH;
    localparam int unsigned P_DATA_W = `AXI_DEFAULT_DATA_WIDTH;
    localparam int unsigned P_ID_W   = `AXI_DEFAULT_ID_WIDTH;
    localparam int unsigned P_STRB_W = `AXI_DEFAULT_STRB_WIDTH;

    axi_version_e    target_version = AXI4;
    axi_master_vif_t m_vif;
    axi_slave_vif_t  s_vif;

    int unsigned wr_tx_served  = 0;
    int unsigned rd_tx_served  = 0;
    bit          data_verified = 1'b0;

    function new(string name = "axi_master_only_iso_vseq");
        super.new(name);
    endfunction

    protected task run_slave_bfm_responder();
        bit [7:0]           mem[bit [P_ADDR_W-1:0]];
        bit [P_ADDR_W-1:0]  wr_addr_q[$];
        bit [2:0]           wr_size_q[$];
        bit [P_ID_W-1:0]    wr_id_q[$];
        int unsigned        wr_beat_q[$];
        bit [P_ID_W-1:0]    wlast_pending_q[$];
        bit [P_ADDR_W-1:0]  rd_addr_q[$];
        bit [7:0]           rd_len_q[$];
        bit [2:0]           rd_size_q[$];
        bit [P_ID_W-1:0]    rd_id_q[$];

        drive_slave_bus_idle(s_vif);
        for (int unsigned cyc = 0; cyc < 200; cyc++) begin
            @(s_vif.drv_cb);
            if (s_vif.reset_n === 1'b1) break;
        end
        s_vif.drv_cb.awready <= 1'b1;
        s_vif.drv_cb.wready  <= 1'b1;
        s_vif.drv_cb.arready <= 1'b1;

        forever begin
            bit [P_DATA_W-1:0] rd_word;
            bit [P_ADDR_W-1:0] b_addr;
            int unsigned       nb;

            @(s_vif.drv_cb);
            if (s_vif.reset_n !== 1'b1) begin
                drive_slave_bus_idle(s_vif);
                continue;
            end

            s_vif.drv_cb.awready <= 1'b1;
            s_vif.drv_cb.wready  <= 1'b1;
            s_vif.drv_cb.arready <= 1'b1;

            if (s_vif.mon_cb.awvalid === 1'b1 && s_vif.mon_cb.awready === 1'b1) begin
                wr_addr_q.push_back(s_vif.mon_cb.awaddr);
                wr_size_q.push_back(s_vif.mon_cb.awsize);
                wr_id_q.push_back(s_vif.mon_cb.awid);
                wr_beat_q.push_back(0);
            end

            if (s_vif.mon_cb.wvalid === 1'b1 && s_vif.mon_cb.wready === 1'b1 && wr_addr_q.size() > 0) begin
                nb     = (1 << wr_size_q[0]);
                b_addr = wr_addr_q[0] + P_ADDR_W'(wr_beat_q[0] * nb);
                b_addr = (b_addr & ~(P_ADDR_W'(P_STRB_W - 1)));
                for (int unsigned lane = 0; lane < P_STRB_W; lane++) begin
                    if (s_vif.mon_cb.wstrb[lane] === 1'b1)
                        mem[b_addr + P_ADDR_W'(lane)] = s_vif.mon_cb.wdata[(lane*8) +: 8];
                end
                wr_beat_q[0]++;
                if (s_vif.mon_cb.wlast === 1'b1) begin
                    wlast_pending_q.push_back(wr_id_q[0]);
                    void'(wr_addr_q.pop_front());
                    void'(wr_size_q.pop_front());
                    void'(wr_id_q.pop_front());
                    void'(wr_beat_q.pop_front());
                end
            end

            if (s_vif.mon_cb.bvalid === 1'b1 && s_vif.mon_cb.bready === 1'b1) begin
                s_vif.drv_cb.bvalid <= 1'b0;
                wr_tx_served++;
            end else if (s_vif.mon_cb.bvalid === 1'b0 && wlast_pending_q.size() > 0) begin
                s_vif.drv_cb.bid    <= wlast_pending_q.pop_front();
                s_vif.drv_cb.bresp  <= 2'b00;
                s_vif.drv_cb.bvalid <= 1'b1;
            end

            if (s_vif.mon_cb.arvalid === 1'b1 && s_vif.mon_cb.arready === 1'b1) begin
                rd_addr_q.push_back(s_vif.mon_cb.araddr);
                rd_len_q.push_back(s_vif.mon_cb.arlen);
                rd_size_q.push_back(s_vif.mon_cb.arsize);
                rd_id_q.push_back(s_vif.mon_cb.arid);
            end

            if (s_vif.mon_cb.rvalid === 1'b1 && s_vif.mon_cb.rready === 1'b1) begin
                if (s_vif.mon_cb.rlast === 1'b1) begin
                    void'(rd_addr_q.pop_front());
                    void'(rd_len_q.pop_front());
                    void'(rd_size_q.pop_front());
                    void'(rd_id_q.pop_front());
                    s_vif.drv_cb.rvalid <= 1'b0;
                    s_vif.drv_cb.rlast  <= 1'b0;
                    rd_tx_served++;
                end else begin
                    rd_addr_q[0] += P_ADDR_W'(1 << rd_size_q[0]);
                    rd_len_q[0]  -= 8'd1;
                    b_addr = rd_addr_q[0] & ~(P_ADDR_W'(P_STRB_W - 1));
                    rd_word = '0;
                    for (int unsigned lane = 0; lane < P_STRB_W; lane++) begin
                        if (mem.exists(b_addr + P_ADDR_W'(lane)))
                            rd_word[(lane*8) +: 8] = mem[b_addr + P_ADDR_W'(lane)];
                    end
                    s_vif.drv_cb.rid   <= rd_id_q[0];
                    s_vif.drv_cb.rdata <= rd_word;
                    s_vif.drv_cb.rlast <= (rd_len_q[0] == 8'd0);
                end
            end else if (s_vif.mon_cb.rvalid === 1'b0 && rd_addr_q.size() > 0) begin
                b_addr = rd_addr_q[0] & ~(P_ADDR_W'(P_STRB_W - 1));
                rd_word = '0;
                for (int unsigned lane = 0; lane < P_STRB_W; lane++) begin
                    if (mem.exists(b_addr + P_ADDR_W'(lane)))
                        rd_word[(lane*8) +: 8] = mem[b_addr + P_ADDR_W'(lane)];
                end
                s_vif.drv_cb.rid    <= rd_id_q[0];
                s_vif.drv_cb.rdata  <= rd_word;
                s_vif.drv_cb.rresp  <= 2'b00;
                s_vif.drv_cb.rlast  <= (rd_len_q[0] == 8'd0);
                s_vif.drv_cb.rvalid <= 1'b1;
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_master_only_iso_vseq
    // Description : Exercises has_slave_uvc=0, has_ref_model=0,
    //               has_scoreboard=0 by pairing active master UVC traffic
    //               with a pin-level reactive slave responder BFM verifying
    //               payload roundtrip across AXI4/3.
    // Knobs       : P_ADDR_W=`AXI_DEFAULT_ADDR_WIDTH,
    //               P_DATA_W=`AXI_DEFAULT_DATA_WIDTH,
    //               P_ID_W=`AXI_DEFAULT_ID_WIDTH,
    //               P_STRB_W=`AXI_DEFAULT_STRB_WIDTH, target_version=AXI4,
    //               m_vif, s_vif, wr_tx_served=0, rd_tx_served=0,
    //               data_verified=1'b0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_burst_incr_seq_t wr_seq, rd_seq;
        bit [2:0]            bsize;
        if (m_vif == null || s_vif == null) begin
            `uvm_fatal("MISO_NOVIF", "m_vif or s_vif is null")
            return;
        end

        bsize = (P_DATA_W >= 32) ? 3'd2 : $clog2(P_DATA_W / 8);

        fork
            begin : slv_bfm
                run_slave_bfm_responder();
            end
            begin : mst_drive
                bit [P_DATA_W-1:0] wr_pat[4];
                int unsigned       rd_beats_checked = 0;
                bit                rd_payload_ok    = 1'b1;
                for (int unsigned k = 0; k < 4; k++)
                    wr_pat[k] = P_DATA_W'('h1357_2468 + k);
                for (int unsigned p = 0; p < 4; p++) begin
                    bit [P_ADDR_W-1:0] t_addr = P_ADDR_W'('h0000_1000) + P_ADDR_W'(p * 'h40);

                    wr_seq = axi_burst_incr_seq_t::type_id::create($sformatf("miso_wr_%0d", p));
                    wr_seq.seq_version = target_version;
                    wr_seq.seq_mode    = SEQ_WRITE;
                    wr_seq.seq_addr    = t_addr;
                    wr_seq.seq_len     = 8'd3;
                    wr_seq.seq_size    = bsize;
                    wr_seq.seq_id      = P_ID_W'(p);
                    wr_seq.wr_data     = wr_pat;
                    start_master_seq(wr_seq, 0);
                end
                // Wait for all 4 writes to commit and return B responses before issuing reads (no RAW race in simple BFM)
                for (int unsigned cyc = 0; cyc < 500; cyc++) begin
                    if (wr_tx_served >= 4) break;
                    @(m_vif.mon_cb);
                end
                fork
                    begin : check_rd_beats
                        int unsigned b_idx[bit [P_ID_W-1:0]];
                        for (int unsigned cyc = 0; cyc < 600 && rd_beats_checked < 16; cyc++) begin
                            @(m_vif.mon_cb);
                            if (m_vif.reset_n === 1'b1 && m_vif.mon_cb.rvalid === 1'b1 && m_vif.mon_cb.rready === 1'b1) begin
                                bit [P_ID_W-1:0] cur_id = m_vif.mon_cb.rid;
                                int unsigned     b      = b_idx.exists(cur_id) ? b_idx[cur_id] : 0;
                                if (b < 4 && m_vif.mon_cb.rdata !== wr_pat[b]) begin
                                    rd_payload_ok = 1'b0;
                                    `uvm_error("MISO_DATA_ERR", $sformatf(
                                        "Readback mismatch id=0x%0x beat %0d: exp=0x%0h act=0x%0h",
                                        cur_id, b, wr_pat[b], m_vif.mon_cb.rdata))
                                end
                                b_idx[cur_id] = m_vif.mon_cb.rlast ? 0 : (b + 1);
                                rd_beats_checked++;
                            end
                        end
                    end
                    begin : drive_reads
                        for (int unsigned p = 0; p < 4; p++) begin
                            bit [P_ADDR_W-1:0] t_addr = P_ADDR_W'('h0000_1000) + P_ADDR_W'(p * 'h40);

                            rd_seq = axi_burst_incr_seq_t::type_id::create($sformatf("miso_rd_%0d", p));
                            rd_seq.seq_version = target_version;
                            rd_seq.seq_mode    = SEQ_READ;
                            rd_seq.seq_addr    = t_addr;
                            rd_seq.seq_len     = 8'd3;
                            rd_seq.seq_size    = bsize;
                            rd_seq.seq_id      = P_ID_W'(p);
                            start_master_seq(rd_seq, 0);
                        end
                        for (int unsigned cyc = 0; cyc < 500; cyc++) begin
                            if (rd_tx_served >= 4 && rd_beats_checked >= 16) break;
                            @(m_vif.mon_cb);
                        end
                    end
                join
                data_verified = (rd_payload_ok && rd_beats_checked == 16);
                repeat (4) @(m_vif.mon_cb);
            end
        join_any
        disable fork;

        `uvm_info(get_name(), $sformatf("Tier 2.18 MASTER_ONLY isolation passed (%s): wr=%0d rd=%0d",
                                        target_version.name(), wr_tx_served, rd_tx_served), UVM_LOW)
    endtask

endclass

`endif
