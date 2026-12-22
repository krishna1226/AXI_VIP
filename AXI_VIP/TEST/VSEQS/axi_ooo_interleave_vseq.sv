//------------------------------------------------------------------------------
// File        : axi_ooo_interleave_vseq.sv
// Component   : axi_ooo_interleave_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Out-of-Order & Read Beat Interleaving
// Author      : krishna.p
// Description : Virtual sequence exercising multi-ID read beat interleaving
//               (FEAT_SLV_18) and master ID-indexed OOO reassembly (FEAT_MST_09)
//               across 4 scenarios in both AXI4 and AXI3 modes, gated by a
//               physical R-channel mid-burst RID-switch observer.
//------------------------------------------------------------------------------

`ifndef AXI_OOO_INTERLEAVE_VSEQ_SV
`define AXI_OOO_INTERLEAVE_VSEQ_SV

class axi_ooo_interleave_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_ooo_interleave_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    // Physical R-channel interleaving telemetry
    int unsigned  r_id_switches = 0;
    int unsigned  total_r_beats = 0;

    function new(string name = "axi_ooo_interleave_vseq");
        super.new(name);
    endfunction

    // Passively monitors slave VIF R-channel for genuine mid-burst RID switching
    protected virtual task observe_r_interleaving();
        axi_slave_agent_config_t                s_cfg;
        virtual axi_slave_if#()                 slv_vif;
        bit                                     active_r_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];
        bit [`AXI_DEFAULT_ID_WIDTH-1:0]         prev_rid;
        bit                                     has_prev_r = 1'b0;

        if (p_sequencer == null || p_sequencer.slave_sqr[0] == null) return;
        s_cfg = p_sequencer.slave_sqr[0].get_agent_config();
        if (s_cfg == null) return;
        slv_vif = s_cfg.get_vif();
        if (slv_vif == null) return;

        forever begin
            @(slv_vif.mon_cb iff (slv_vif.reset_n === 1'b1));
            if (slv_vif.mon_cb.rvalid === 1'b1 && slv_vif.mon_cb.rready === 1'b1) begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] cur_rid = slv_vif.mon_cb.rid;
                total_r_beats++;
                if (has_prev_r && (cur_rid != prev_rid) && active_r_by_id.exists(prev_rid))
                    r_id_switches++;
                if (slv_vif.mon_cb.rlast === 1'b1) begin
                    active_r_by_id.delete(cur_rid);
                end else
                    active_r_by_id[cur_rid] = 1'b1;
                prev_rid   = cur_rid;
                has_prev_r = 1'b1;
            end
        end
    endtask

    // Helper creating a configured axi_pipelined_stream_seq instance
    protected function axi_pipelined_stream_seq#() create_stream_seq(
        string                          s_name,
        bit [31:0]                      addr,
        bit [31:0]                      stride,
        bit [7:0]                       len,
        bit [3:0]                       base_id,
        bit [3:0]                       id_mask,
        int unsigned                    n_trans,
        axi_seq_mode_e                  mode
    );
        axi_pipelined_stream_seq#() seq;
        seq = axi_pipelined_stream_seq#()::type_id::create(s_name);
        seq.seq_addr    = addr;
        seq.addr_stride = stride;
        seq.seq_len     = len;
        seq.seq_size    = 2;
        seq.base_id     = base_id;
        seq.id_mask     = id_mask;
        seq.rotate_ids  = 1'b1;
        seq.num_trans   = n_trans;
        seq.seq_mode    = mode;
        seq.seq_version = target_version;
        return seq;
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_ooo_interleave_vseq
    // Description : Exercising multi-ID read beat interleaving (FEAT_SLV_18)
    //               and master ID-indexed OOO reassembly (FEAT_MST_09) across
    //               4 scenarios in both AXI4 and AXI3 modes, gated by a
    //               physical R-channel mid-burst RID-switch observer.
    // Knobs       : target_version=AXI4, r_id_switches=0, total_r_beats=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_pipelined_stream_seq#() wr_seq;
        axi_pipelined_stream_seq#() rd_seq;
        axi_pipelined_stream_seq#() asym_seq0;
        axi_pipelined_stream_seq#() asym_seq1;
        axi_pipelined_stream_seq#() asym_seq2;
        axi_pipelined_stream_seq#() asym_seq3;

        `uvm_info(get_name(), $sformatf("=== Starting OOO & Read Beat Interleaving Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        r_id_switches = 0;
        total_r_beats = 0;

        start_all_slaves();
        if (p_sequencer != null && p_sequencer.slave_sqr[0] != null) begin
            fork
                observe_r_interleaving();
            join_none
        end

        //--------------------------------------------------------------------
        // Scenario 1  : 4-ID Multi-Beat Read Interleaving
        // Config      : IDs 0x0..0x3, 8 beats each
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: 4-ID Multi-Beat Read Interleaving (0x1000..0x10C0) ---",
                                        target_version.name()), UVM_LOW)
        wr_seq = create_stream_seq("scen1_ooo_pre_wr", 32'h0000_1000, 32'h0000_0040, 7, 4'h0, 4'h3, 4, SEQ_WRITE);
        start_master_seq(wr_seq, 0);

        rd_seq = create_stream_seq("scen1_ooo_rd", 32'h0000_1000, 32'h0000_0040, 7, 4'h0, 4'h3, 4, SEQ_READ);
        start_master_seq(rd_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 2  : Asymmetric-Length OOO Burst Completion
        // Config      : 16 / 2 / 8 / 4 beats across IDs 0x4..0x7
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: Asymmetric-Length OOO Burst Completion (16/2/8/4 beats) ---",
                                        target_version.name()), UVM_LOW)
        asym_seq0 = create_stream_seq("scen2_pre_wr0", 32'h0000_2000, 32'h0000_0040, 15, 4'h4, 4'h0, 1, SEQ_WRITE);
        asym_seq1 = create_stream_seq("scen2_pre_wr1", 32'h0000_2100, 32'h0000_0040,  1, 4'h5, 4'h0, 1, SEQ_WRITE);
        asym_seq2 = create_stream_seq("scen2_pre_wr2", 32'h0000_2200, 32'h0000_0040,  7, 4'h6, 4'h0, 1, SEQ_WRITE);
        asym_seq3 = create_stream_seq("scen2_pre_wr3", 32'h0000_2300, 32'h0000_0040,  3, 4'h7, 4'h0, 1, SEQ_WRITE);
        start_master_seq(asym_seq0, 0);
        start_master_seq(asym_seq1, 0);
        start_master_seq(asym_seq2, 0);
        start_master_seq(asym_seq3, 0);

        asym_seq0 = create_stream_seq("scen2_ooo_rd0", 32'h0000_2000, 32'h0000_0040, 15, 4'h4, 4'h0, 1, SEQ_READ);
        asym_seq1 = create_stream_seq("scen2_ooo_rd1", 32'h0000_2100, 32'h0000_0040,  1, 4'h5, 4'h0, 1, SEQ_READ);
        asym_seq2 = create_stream_seq("scen2_ooo_rd2", 32'h0000_2200, 32'h0000_0040,  7, 4'h6, 4'h0, 1, SEQ_READ);
        asym_seq3 = create_stream_seq("scen2_ooo_rd3", 32'h0000_2300, 32'h0000_0040,  3, 4'h7, 4'h0, 1, SEQ_READ);
        fork
            start_master_seq(asym_seq0, 0);
            start_master_seq(asym_seq1, 0);
            start_master_seq(asym_seq2, 0);
            start_master_seq(asym_seq3, 0);
        join

        //--------------------------------------------------------------------
        // Scenario 3  : 8-ID Deep Pipeline Saturation + Same-ID In-Order
        //               Retirement (16 reads across IDs 0x0..0x7)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: 8-ID Deep Pipeline + Same-ID Ordering (16 reads) ---",
                                        target_version.name()), UVM_LOW)
        wr_seq = create_stream_seq("scen3_ooo_pre_wr", 32'h0000_3000, 32'h0000_0040, 3, 4'h0, 4'h7, 16, SEQ_WRITE);
        start_master_seq(wr_seq, 0);

        rd_seq = create_stream_seq("scen3_ooo_rd", 32'h0000_3000, 32'h0000_0040, 3, 4'h0, 4'h7, 16, SEQ_READ);
        start_master_seq(rd_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 4  : Full-Duplex Concurrent Writes + OOO Interleaved Reads
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: Full-Duplex Concurrent Writes + OOO Reads ---",
                                        target_version.name()), UVM_LOW)
        wr_seq = create_stream_seq("scen4_ooo_duplex_wr", 32'h0000_4000, 32'h0000_0040, 3, 4'h8, 4'h7, 8, SEQ_WRITE);
        rd_seq = create_stream_seq("scen4_ooo_duplex_rd", 32'h0000_3000, 32'h0000_0040, 3, 4'h0, 4'h7, 8, SEQ_READ);
        fork
            start_master_seq(wr_seq, 0);
            start_master_seq(rd_seq, 0);
        join

        if (p_sequencer != null && p_sequencer.slave_sqr[0] == null && is_rtl_dut_mode()) begin
            `uvm_info("OOO_REPORT", "RTL_DUT_MODE=1: skipping mid-burst R-channel interleaving check for in-order RTL slave", UVM_LOW)
        end else if (r_id_switches == 0) begin
            `uvm_error("OOO_NO_INTERLEAVE", $sformatf(
                "Zero mid-burst R-channel RID switches observed across %0d total R beats", total_r_beats))
        end else begin
            `uvm_info("OOO_REPORT", $sformatf(
                "Observed %0d mid-burst R-channel beat interleaves across %0d total R beats",
                r_id_switches, total_r_beats), UVM_LOW)
        end

        `uvm_info(get_name(), "=== OOO & Read Beat Interleaving Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
