//------------------------------------------------------------------------------
// File        : axi_partial_drop_and_fifo_limit_vseq.sv
// Component   : axi_partial_drop_and_fifo_limit_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.6 Partial Drop & Slave FIFO Limit
// Author      : krishna.p
// Description : Verifies REF_PARTIAL_DROP & SCB_PARTIAL_DROP truncated-burst
//               filtering (plus mid-test reset recovery), and characterizes
//               slave_fifo_depth=2 < max_pipeline_depth=8 try_put saturation.
//------------------------------------------------------------------------------

`ifndef AXI_PARTIAL_DROP_AND_FIFO_LIMIT_VSEQ_SV
`define AXI_PARTIAL_DROP_AND_FIFO_LIMIT_VSEQ_SV

class axi_partial_drop_and_fifo_limit_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_partial_drop_and_fifo_limit_vseq)

    axi_version_e    target_version = AXI4;
    axi_ref_model    ref_h;
    axi_scoreboard   scb_h;
    axi_reset_cb     reset_cb;
    axi_master_vif_t m_vif;

    // Telemetry verified in testcase check_phase
    int unsigned     fifo_depth_seen         = 0;
    bit              fifo_saturated_observed = 1'b0;

    function new(string name = "axi_partial_drop_and_fifo_limit_vseq");
        super.new(name);
    endfunction

    protected task inject_truncated_bursts();
        axi_slave_item_base_t  s_wr, s_rd;
        axi_master_item_base_t m_wr, m_rd;

        if (ref_h == null || scb_h == null) return;

        // Truncated WRITE (axi_len=3 -> expects 4 beats, but only 2 beats present)
        s_wr = axi_slave_item_base_t::type_id::create("trunc_slv_wr");
        s_wr.axi_kind         = WRITE;
        s_wr.axi_addr         = 32'h0000_8000;
        s_wr.axi_len          = 8'd3;
        s_wr.axi_size         = 3'd2;
        s_wr.axi_burst        = INCR;
        s_wr.axi_id           = 4'h1;
        s_wr.protocol_version = target_version;
        s_wr.axi_data         = new[2];
        s_wr.axi_wstrb        = new[2];
        ref_h.slave_sub[0].write(s_wr);

        // Truncated READ (axi_len=3 -> expects 4 beats, but rresp has only 1 entry)
        s_rd = axi_slave_item_base_t::type_id::create("trunc_slv_rd");
        s_rd.axi_kind         = READ;
        s_rd.axi_addr         = 32'h0000_8040;
        s_rd.axi_len          = 8'd3;
        s_rd.axi_size         = 3'd2;
        s_rd.axi_burst        = INCR;
        s_rd.axi_id           = 4'h2;
        s_rd.protocol_version = target_version;
        s_rd.axi_data         = new[4];
        s_rd.axi_rresp        = new[1];
        ref_h.slave_sub[0].write(s_rd);

        // Truncated WRITE & READ directly to scoreboard master_sub[0]
        m_wr = axi_master_item_base_t::type_id::create("trunc_mst_wr");
        m_wr.axi_kind         = WRITE;
        m_wr.axi_addr         = 32'h0000_8100;
        m_wr.axi_len          = 8'd3;
        m_wr.axi_size         = 3'd2;
        m_wr.axi_burst        = INCR;
        m_wr.axi_id           = 4'h3;
        m_wr.protocol_version = target_version;
        m_wr.axi_data         = new[2];
        m_wr.axi_wstrb        = new[4];
        scb_h.master_sub[0].write(m_wr);

        m_rd = axi_master_item_base_t::type_id::create("trunc_mst_rd");
        m_rd.axi_kind         = READ;
        m_rd.axi_addr         = 32'h0000_8140;
        m_rd.axi_len          = 8'd3;
        m_rd.axi_size         = 3'd2;
        m_rd.axi_burst        = INCR;
        m_rd.axi_id           = 4'h4;
        m_rd.protocol_version = target_version;
        m_rd.axi_data         = new[1];
        m_rd.axi_rresp        = new[1];
        scb_h.master_sub[0].write(m_rd);
    endtask

    protected task characterize_slave_fifo_limit();
        axi_slave_sequencer#() s_sqr;
        axi_slave_item_base_t  d0, d1, d2, drained;
        bit                    put0, put1, put2;

        if (p_sequencer == null || p_sequencer.slave_sqr[0] == null) return;
        s_sqr = p_sequencer.slave_sqr[0];
        fifo_depth_seen = s_sqr.get_fifo_depth();

        // Fill capacity (depth=2) and verify 3rd try_put saturates cleanly (returns 0)
        d0 = axi_slave_item_base_t::type_id::create("fifo_probe_0");
        d1 = axi_slave_item_base_t::type_id::create("fifo_probe_1");
        d2 = axi_slave_item_base_t::type_id::create("fifo_probe_2");
        put0 = s_sqr.pending_wr_fifo.try_put(d0);
        put1 = s_sqr.pending_wr_fifo.try_put(d1);
        put2 = s_sqr.pending_wr_fifo.try_put(d2);

        fifo_saturated_observed = (put0 == 1'b1 && put1 == 1'b1 && put2 == 1'b0 &&
                                   s_sqr.pending_wr_fifo.is_full());

        `uvm_info(get_name(), $sformatf(
            "Slave FIFO Saturation Probe: depth=%0d put0=%0b put1=%0b put2=%0b is_full=%0b",
            fifo_depth_seen, put0, put1, put2, s_sqr.pending_wr_fifo.is_full()), UVM_LOW)

        // Drain probe items cleanly before starting live slave sequence
        for (int unsigned i = 0; i < 4; i++)
            if (!s_sqr.pending_wr_fifo.try_get(drained)) break;
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_partial_drop_and_fifo_limit_vseq
    // Description : Verifies REF_PARTIAL_DROP & SCB_PARTIAL_DROP
    //               truncated-burst filtering (plus mid-test reset recovery),
    //               and characterizes slave_fifo_depth=2 <
    //               max_pipeline_depth=8 try_put saturation.
    // Knobs       : target_version=AXI4, ref_h, scb_h, reset_cb, m_vif,
    //               fifo_depth_seen=0, fifo_saturated_observed=1'b0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_pipelined_stream_seq_t pipe_seq;
        axi_reset_burst_seq#()     rst_seq;
        `uvm_info(get_name(), $sformatf("=== Starting Tier 5.6 Partial Drop & FIFO Limit Sequence (%s) ===",
                                        target_version.name()), UVM_LOW)

        //--------------------------------------------------------------------
        // Phase 1     : Characterize slave_fifo_depth=2 try_put saturation
        //               before starting background slave seq
        //--------------------------------------------------------------------
        characterize_slave_fifo_limit();

        //--------------------------------------------------------------------
        // Phase 2     : Inject truncated bursts into ref_model & scoreboard
        //               partial-drop filters
        //--------------------------------------------------------------------
        inject_truncated_bursts();

        //--------------------------------------------------------------------
        // Phase 3     : Start reactive slave and run pipelined depth=8
        //               traffic across slave_fifo_depth=2
        //--------------------------------------------------------------------
        start_all_slaves();

        pipe_seq = axi_pipelined_stream_seq_t::type_id::create("fifo_limit_pipe_seq");
        pipe_seq.seq_version = target_version;
        pipe_seq.seq_addr    = 32'h0000_1000;
        pipe_seq.addr_stride = 32'h40;
        pipe_seq.seq_len     = 8'd3;
        pipe_seq.seq_size    = 3'd2;
        pipe_seq.num_trans   = 12;
        pipe_seq.seq_mode    = SEQ_PAIRS;
        start_master_seq(pipe_seq, 0);

        //--------------------------------------------------------------------
        // Phase 4     : Trigger mid-test reset during pipelined burst stream
        //               and verify clean post-reset recovery
        //--------------------------------------------------------------------
        if (reset_cb != null) begin
            reset_cb.rearm();
            reset_cb.set_trigger_packets(4);
            reset_cb.set_duration_cycles(4);
        end

        rst_seq = axi_reset_burst_seq#()::type_id::create("partial_mid_rst_seq");
        rst_seq.seq_version = target_version;
        rst_seq.seq_addr    = 32'h0000_3000;
        rst_seq.seq_len     = 8'd7;
        rst_seq.num_trans   = 8;
        rst_seq.seq_kind    = WRITE;
        rst_seq.mon_vif     = m_vif;
        start_master_seq(rst_seq, 0);

        if (m_vif != null)
            repeat (6) @(m_vif.mon_cb);

        // Post-reset recovery stream
        pipe_seq = axi_pipelined_stream_seq_t::type_id::create("post_reset_recovery_seq");
        pipe_seq.seq_version = target_version;
        pipe_seq.seq_addr    = 32'h0000_4000;
        pipe_seq.addr_stride = 32'h40;
        pipe_seq.seq_len     = 8'd3;
        pipe_seq.seq_size    = 3'd2;
        pipe_seq.num_trans   = 6;
        pipe_seq.seq_mode    = SEQ_PAIRS;
        start_master_seq(pipe_seq, 0);

        `uvm_info(get_name(), "=== Tier 5.6 Partial Drop & FIFO Limit Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
