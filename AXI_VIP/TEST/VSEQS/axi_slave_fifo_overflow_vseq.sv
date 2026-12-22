//------------------------------------------------------------------------------
// File        : axi_slave_fifo_overflow_vseq.sv
// Component   : axi_slave_fifo_overflow_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.9 Slave Sequencer FIFO Overflow Fatality
// Author      : krishna.p
// Description : Drives WR and RD analysis writes past slave_fifo_depth=1 with
//               fifo_overflow_fatal=1 to trigger and verify SLV_FIFO_OVF report
//               and fifo_overflow_count tracking, then flushes and runs clean traffic.
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_FIFO_OVERFLOW_VSEQ_SV
`define AXI_SLAVE_FIFO_OVERFLOW_VSEQ_SV

class axi_slave_fifo_overflow_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_slave_fifo_overflow_vseq)

    axi_version_e          target_version = AXI4;
    axi_err_report_catcher err_catcher;
    int unsigned           ovf_cnt_seen   = 0;

    function new(string name = "axi_slave_fifo_overflow_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_slave_fifo_overflow_vseq
    // Description : Drives WR and RD analysis writes past slave_fifo_depth=1
    //               with fifo_overflow_fatal=1 to trigger and verify
    //               SLV_FIFO_OVF report and fifo_overflow_count tracking,
    //               then flushes and runs clean traffic.
    // Knobs       : target_version=AXI4, err_catcher, ovf_cnt_seen=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_slave_sequencer#() s_sqr;
        axi_slave_item_base_t  w0, w1, r0, r1, drained;
        axi_burst_incr_seq_t   clean_seq;
        if (p_sequencer == null || p_sequencer.slave_sqr[0] == null) begin
            `uvm_fatal("FOVF_NO_SQR", "Null slave_sqr[0]")
            return;
        end

        s_sqr = p_sequencer.slave_sqr[0];
        s_sqr.reset_fifo_overflow_count();

        // Fill depth=1 write and read FIFOs, then overflow both to trigger SLV_FIFO_OVF fatals
        w0 = axi_slave_item_base_t::type_id::create("ovf_w0");
        w0.axi_kind = WRITE; w0.axi_id = 4'h1; w0.axi_addr = 'h1000;
        w1 = axi_slave_item_base_t::type_id::create("ovf_w1");
        w1.axi_kind = WRITE; w1.axi_id = 4'h2; w1.axi_addr = 'h1040;
        r0 = axi_slave_item_base_t::type_id::create("ovf_r0");
        r0.axi_kind = READ;  r0.axi_id = 4'h3; r0.axi_addr = 'h2000;
        r1 = axi_slave_item_base_t::type_id::create("ovf_r1");
        r1.axi_kind = READ;  r1.axi_id = 4'h4; r1.axi_addr = 'h2040;

        s_sqr.write(w0);
        s_sqr.write(w1);
        s_sqr.write(r0);
        s_sqr.write(r1);

        ovf_cnt_seen = s_sqr.get_fifo_overflow_count();

        // Drain probe items cleanly before running normal sequential sanity traffic
        for (int unsigned k = 0; k < 4; k++)
            if (!s_sqr.pending_wr_fifo.try_get(drained)) break;
        for (int unsigned k = 0; k < 4; k++)
            if (!s_sqr.pending_rd_fifo.try_get(drained)) break;
        for (int unsigned k = 0; k < 8; k++)
            if (!s_sqr.pending_req_fifo.try_get(drained)) break;

        start_all_slaves();
        clean_seq = axi_burst_incr_seq_t::type_id::create("fovf_clean_pair");
        clean_seq.seq_mode    = SEQ_PAIRS;
        clean_seq.seq_addr    = 32'h0000_3000;
        clean_seq.seq_len     = 8'd0;
        clean_seq.seq_version = target_version;
        start_master_seq(clean_seq, 0);
    endtask

endclass

`endif
