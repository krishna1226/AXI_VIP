//------------------------------------------------------------------------------
// File        : axi_stress_zero_gap_vseq.sv
// Component   : axi_stress_zero_gap_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 6.1 Zero-Gap Continuous Throughput
// Author      : krishna.p
// Description : Drives back-to-back depth=32 pipelined writes and reads with
//               enable_drive_delays=0 in STORAGE mode and verifies sustained
//               1-beat/cycle W-channel throughput and zero READY stalls.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_ZERO_GAP_VSEQ_SV
`define AXI_STRESS_ZERO_GAP_VSEQ_SV

class axi_stress_zero_gap_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_stress_zero_gap_vseq)

    axi_version_e    target_version = AXI4;
    axi_master_vif_t m_vif;

    // Throughput & zero-stall telemetry
    bit              stream_done      = 1'b0;
    int unsigned     w_beats_total    = 0;
    int unsigned     max_consec_w     = 0;
    int unsigned     max_consec_aw    = 0;
    int unsigned     max_consec_ar    = 0;
    int unsigned     aw_stall_cycles  = 0;
    int unsigned     w_stall_cycles   = 0;
    int unsigned     ar_stall_cycles  = 0;

    function new(string name = "axi_stress_zero_gap_vseq");
        super.new(name);
    endfunction

    protected task monitor_zero_gap_bus();
        int unsigned cur_consec_w  = 0;
        int unsigned cur_consec_aw = 0;
        int unsigned cur_consec_ar = 0;

        if (m_vif == null) return;
        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));
        forever begin
            @(m_vif.mon_cb);
            if (stream_done) break;
            if (m_vif.reset_n !== 1'b1) continue;

            if (m_vif.mon_cb.awvalid === 1'b1 && m_vif.mon_cb.awready === 1'b0) aw_stall_cycles++;
            if (m_vif.mon_cb.wvalid  === 1'b1 && m_vif.mon_cb.wready  === 1'b0) w_stall_cycles++;
            if (m_vif.mon_cb.arvalid === 1'b1 && m_vif.mon_cb.arready === 1'b0) ar_stall_cycles++;

            if (m_vif.mon_cb.awvalid === 1'b1 && m_vif.mon_cb.awready === 1'b1) begin
                cur_consec_aw++;
                if (cur_consec_aw > max_consec_aw) max_consec_aw = cur_consec_aw;
            end else
                cur_consec_aw = 0;

            if (m_vif.mon_cb.wvalid === 1'b1 && m_vif.mon_cb.wready === 1'b1) begin
                w_beats_total++;
                cur_consec_w++;
                if (cur_consec_w > max_consec_w) max_consec_w = cur_consec_w;
            end else
                cur_consec_w = 0;

            if (m_vif.mon_cb.arvalid === 1'b1 && m_vif.mon_cb.arready === 1'b1) begin
                cur_consec_ar++;
                if (cur_consec_ar > max_consec_ar) max_consec_ar = cur_consec_ar;
            end else
                cur_consec_ar = 0;
        end
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_stress_zero_gap_vseq
    // Description : Drives back-to-back depth=32 pipelined writes and reads
    //               with enable_drive_delays=0 in STORAGE mode and verifies
    //               sustained 1-beat/cycle W-channel throughput and zero
    //               READY stalls.
    // Knobs       : target_version=AXI4, m_vif, stream_done=1'b0,
    //               w_beats_total=0, max_consec_w=0, max_consec_aw=0,
    //               max_consec_ar=0, aw_stall_cycles=0, w_stall_cycles=0,
    //               ar_stall_cycles=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_pipelined_stream_seq_t wr_seq, rd_seq;
        stream_done = 1'b0;

        `uvm_info(get_name(), $sformatf("=== Starting Tier 6.1 Zero-Gap Stress Virtual Sequence (%s) ===",
                                        target_version.name()), UVM_LOW)

        start_all_slaves();

        fork
            monitor_zero_gap_bus();
        join_none

        // 1. Sustained 64 x 8-beat INCR writes (512 consecutive beats, depth=32)
        wr_seq = axi_pipelined_stream_seq_t::type_id::create("zero_gap_wr_seq");
        wr_seq.seq_version = target_version;
        wr_seq.seq_addr    = 32'h0000_1000;
        wr_seq.addr_stride = 32'h20;
        wr_seq.seq_len     = 8'd7;
        wr_seq.seq_size    = 3'd2;
        wr_seq.base_id     = 4'h0;
        wr_seq.id_mask     = 4'hF;
        wr_seq.rotate_ids  = 1'b1;
        wr_seq.num_trans   = 128;
        wr_seq.seq_mode    = SEQ_WRITE;
        start_master_seq(wr_seq, 0);

        // 2. Sustained 64 x 8-beat INCR reads verifying STORAGE integrity
        rd_seq = axi_pipelined_stream_seq_t::type_id::create("zero_gap_rd_seq");
        rd_seq.seq_version = target_version;
        rd_seq.seq_addr    = 32'h0000_1000;
        rd_seq.addr_stride = 32'h20;
        rd_seq.seq_len     = 8'd7;
        rd_seq.seq_size    = 3'd2;
        rd_seq.base_id     = 4'h0;
        rd_seq.id_mask     = 4'hF;
        rd_seq.rotate_ids  = 1'b1;
        rd_seq.num_trans   = 128;
        rd_seq.seq_mode    = SEQ_READ;
        start_master_seq(rd_seq, 0);

        if (m_vif != null)
            repeat (2) @(m_vif.mon_cb);
        stream_done = 1'b1;

        `uvm_info(get_name(), $sformatf(
            "Zero-Gap Telemetry (%s): w_beats=%0d | max_consec(AW=%0d, W=%0d, AR=%0d) | stalls(AW=%0d, W=%0d, AR=%0d)",
            target_version.name(), w_beats_total, max_consec_aw, max_consec_w, max_consec_ar,
            aw_stall_cycles, w_stall_cycles, ar_stall_cycles), UVM_LOW)

        if (p_sequencer != null && p_sequencer.slave_sqr[0] == null && is_rtl_dut_mode()) begin
            if (w_beats_total < 1024) begin
                `uvm_error("ZERO_GAP_RTL_BEATS", $sformatf(
                    "Expected 1024 W beats under RTL_DUT_MODE, got %0d", w_beats_total))
            end
        end else begin
            if (aw_stall_cycles != 0 || w_stall_cycles != 0 || ar_stall_cycles != 0) begin
                `uvm_error("ZERO_GAP_STALL", $sformatf(
                    "Expected 0 READY stall cycles under enable_drive_delays=0, got AW=%0d W=%0d AR=%0d",
                    aw_stall_cycles, w_stall_cycles, ar_stall_cycles))
            end

            if (max_consec_w < 32 || max_consec_aw < 8 || max_consec_ar < 8) begin
                `uvm_error("ZERO_GAP_TPUT", $sformatf(
                    "Insufficient continuous zero-gap throughput: max_consec_W=%0d AW=%0d AR=%0d",
                    max_consec_w, max_consec_aw, max_consec_ar))
            end
        end

        `uvm_info(get_name(), "=== Tier 6.1 Zero-Gap Stress Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
