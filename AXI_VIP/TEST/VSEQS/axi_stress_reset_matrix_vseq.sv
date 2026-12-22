//------------------------------------------------------------------------------
// File        : axi_stress_reset_matrix_vseq.sv
// Component   : axi_stress_reset_matrix_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Dedicated Full Mid-Reset Matrix Verification
// Author      : krishna.p
// Description : Exercises TRIGGER_CYCLES, TRIGGER_PACKETS, and TRIGGER_TIME,
//               cycle/realtime durations, rearm() across 3 mid-test resets,
//               RAW deferral reset flush, and post-reset STORAGE recovery
//               across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_RESET_MATRIX_VSEQ_SV
`define AXI_STRESS_RESET_MATRIX_VSEQ_SV

// Tracking reset callback counting pre_reset and post_reset invocations
class axi_reset_telemetry_cb extends axi_reset_cb;

    `uvm_object_utils(axi_reset_telemetry_cb)

    int unsigned pre_reset_hits  = 0;
    int unsigned post_reset_hits = 0;

    function new(string name = "axi_reset_telemetry_cb");
        super.new(name);
    endfunction

    virtual task pre_reset(uvm_component comp);
        pre_reset_hits++;
        super.pre_reset(comp);
    endtask

    virtual task post_reset(uvm_component comp);
        post_reset_hits++;
        super.post_reset(comp);
    endtask

endclass

// Reset-interruptible pipelined burst sequence (never blocks forever on discarded responses)
class axi_reset_burst_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_reset_burst_seq#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned     num_trans    = 8;
    axi_version_e    seq_version  = AXI4;
    axi_trans_kind_e seq_kind         = WRITE;
    bit              mix_raw          = 1'b0;
    bit              avoid_raw_hazard = 1'b0;
    bit              use_fixed_id     = 1'b0;
    bit [3:0]        fixed_id     = 4'h0;
    axi_master_vif_t mon_vif;

    function new(string name = "axi_reset_burst_seq");
        super.new(name);
    endfunction

    virtual task body();
        bit reset_seen = 1'b0;
        set_response_queue_depth(-1);

        if (mon_vif != null) begin
            fork
                begin : reset_watcher
                    @(mon_vif.mon_cb iff (mon_vif.reset_n === 1'b0));
                    @(mon_vif.mon_cb iff (mon_vif.reset_n === 1'b1));
                    reset_seen = 1'b1;
                end
            join_none
        end

        // Dispatch all items immediately into pipelined driver queues so disable fork never kills start_item/finish_item
        for (int unsigned i = 0; i < num_trans; i++) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
            axi_trans_kind_e k = mix_raw ? ((i % 2 == 0) ? WRITE : READ) : seq_kind;
            bit [ADDR_WIDTH-1:0] addr_i = (mix_raw && k == READ && avoid_raw_hazard) ?
                                          (seq_addr + 'h800 + ((i / 2) * 'h20)) :
                                          (mix_raw ? (seq_addr + ((i / 2) * 'h20)) : (seq_addr + (i * 'h40)));
            bit [3:0] target_id = use_fixed_id ? fixed_id : i[3:0];

            if (reset_seen || (mon_vif != null && mon_vif.reset_n === 1'b0)) break;

            item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("rst_item_%0d", i));
            start_item(item);
            if (!item.randomize() with {
                protocol_version == seq_version;
                axi_kind         == k;
                axi_burst        == INCR;
                axi_addr         == addr_i;
                axi_len          == seq_len;
                axi_size         == 3'd2;
                axi_id           == target_id;
            }) begin
                `uvm_fatal("RNDERR", $sformatf("Reset burst item %0d randomization failed", i))
            end
            if (seq_version == AXI3 && k == WRITE)
                item.axi_wid = target_id;
            if (k == WRITE) item.calculate_wstrb(STRB_FULL);
            finish_item(item);
        end

        if (!reset_seen) begin
            fork
                begin : harvest_thread
                    for (int unsigned i = 0; i < num_trans; i++) begin
                        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                        get_response(rsp);
                    end
                end

                begin : reset_abort
                    if (mon_vif != null)
                        @(mon_vif.mon_cb iff (reset_seen == 1'b1));
                    else begin
                        realtime max_guard = 10ms * ((2.0 * rt_clk_half_period) / AXI_BASE_CLOCK_PERIOD);
                        if (max_guard < 10ms) max_guard = 10ms;
                        #(max_guard);
                    end
                end
            join_any
        end
        disable fork;
    endtask

endclass

class axi_stress_reset_matrix_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_stress_reset_matrix_vseq)

    axi_version_e                  target_version = AXI4;
    axi_reset_telemetry_cb         reset_cb;
    axi_reset_matrix_master_driver#() drv_h;
    axi_master_vif_t               m_vif;

    function new(string name = "axi_stress_reset_matrix_vseq");
        super.new(name);
    endfunction

    protected virtual task run_phase_burst(
        string           tag,
        bit [31:0]       addr,
        bit [7:0]        len,
        int unsigned     count,
        axi_trans_kind_e kind,
        bit              mix_raw
    );
        axi_reset_burst_seq#() seq = axi_reset_burst_seq#()::type_id::create(tag);
        seq.seq_version = target_version;
        seq.seq_addr    = addr;
        seq.seq_len     = len;
        seq.num_trans   = count;
        seq.seq_kind         = kind;
        seq.mix_raw          = mix_raw;
        seq.avoid_raw_hazard = is_rtl_dut_mode();
        seq.mon_vif          = m_vif;
        start_master_seq(seq, 0);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_stress_reset_matrix_vseq
    // Description : Exercises TRIGGER_CYCLES, TRIGGER_PACKETS, and
    //               TRIGGER_TIME, cycle/realtime durations, rearm() across 3
    //               mid-test resets, RAW deferral reset flush, and post-reset
    //               STORAGE recovery across AXI4 and AXI3.
    // Knobs       : target_version=AXI4, reset_cb, drv_h, m_vif
    //--------------------------------------------------------------------------
    virtual task body();
        if (m_vif == null || reset_cb == null || drv_h == null) begin
            `uvm_fatal("RST_MTX_CFG", "Missing m_vif, reset_cb, or drv_h in axi_stress_reset_matrix_vseq")
        end

        `uvm_info(get_name(), $sformatf("=== Starting Full Mid-Reset Matrix Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Phase 1     : TRIGGER_CYCLES + Cycle Duration (5 cycles) during
        //               active multi-beat pipelined writes
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Reset Phase 1: TRIGGER_CYCLES (35 cycles) + Cycle Duration (5 cycles) ---", UVM_LOW)
        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));
        run_phase_burst("p1_rst_cycles", 32'h0000_1000, 8'd7, 10, WRITE, 1'b0);
        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));
        repeat (3) @(m_vif.mon_cb);

        //--------------------------------------------------------------------
        // Phase 2     : Rearm -> TRIGGER_PACKETS (4 pkts) + Realtime Duration
        //               (25ns) during RAW hazard traffic
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Reset Phase 2: rearm() -> TRIGGER_PACKETS (4 pkts) + Realtime Duration (25ns) during RAW ---", UVM_LOW)
        reset_cb.rearm();
        reset_cb.set_trigger_packets(4);
        reset_cb.set_duration_time(25ns);
        drv_h.arm_next_reset();
        run_phase_burst("p2_rst_packets_raw", 32'h0000_2000, 8'd7, 12, WRITE, 1'b1);
        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));
        repeat (3) @(m_vif.mon_cb);

        //--------------------------------------------------------------------
        // Phase 3     : Rearm -> TRIGGER_TIME (120ns) + Cycle Duration (4
        //               cycles) during multi-ID reads
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Reset Phase 3: rearm() -> TRIGGER_TIME (120ns) + Cycle Duration (4 cycles) ---", UVM_LOW)
        reset_cb.rearm();
        reset_cb.set_trigger_time(120ns);
        reset_cb.set_duration_cycles(4);
        drv_h.arm_next_reset();
        run_phase_burst("p3_rst_time", 32'h0000_3000, 8'd7, 12, READ, 1'b0);
        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));
        repeat (4) @(m_vif.mon_cb);

        //--------------------------------------------------------------------
        // Phase 4     : Post-Reset Recovery & Memory-Wipe Check
        // Config      : verify wiped addresses return 0 and new WR+RD match
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Phase 4: Post-Reset STORAGE Memory Wipe & Clean WR+RD Recovery ---", UVM_LOW)
        begin
            axi_burst_incr_seq_t wipe_rd = axi_burst_incr_seq_t::type_id::create("post_rst_wipe_rd");
            axi_pipelined_stream_seq_t rec_seq = axi_pipelined_stream_seq_t::type_id::create("post_rst_rec_seq");

            if (!wipe_rd.randomize() with {
                seq_version == target_version;
                seq_mode    == SEQ_READ;
                seq_addr    == 32'h0000_1000;
                seq_len     == 8'd3;
                seq_size    == 3'd2;
                seq_id      == 4'h1;
            }) `uvm_fatal("RNDERR", "post_rst_wipe_rd randomization failed")
            start_master_seq(wipe_rd, 0);

            rec_seq.seq_version = target_version;
            rec_seq.seq_addr    = 32'h0000_4000;
            rec_seq.addr_stride = 32'h40;
            rec_seq.seq_len     = 8'd3;
            rec_seq.seq_size    = 3'd2;
            rec_seq.base_id     = 4'h0;
            rec_seq.id_mask     = 4'h7;
            rec_seq.rotate_ids  = 1'b1;
            rec_seq.num_trans   = 8;
            rec_seq.seq_mode    = SEQ_PAIRS;
            start_master_seq(rec_seq, 0);
        end

        `uvm_info(get_name(), $sformatf(
            "Reset Matrix Telemetry: resets_executed=%0d | pre_reset_hits=%0d | post_reset_hits=%0d | discarded=%0d | preserved=%0d",
            drv_h.resets_executed, reset_cb.pre_reset_hits, reset_cb.post_reset_hits,
            drv_h.in_flight_discards, drv_h.queued_preserved), UVM_LOW)

        if (drv_h.resets_executed < 3) begin
            `uvm_error("RST_CNT_ERR", $sformatf("Expected 3 mid-test resets executed, got %0d", drv_h.resets_executed))
        end

        if (reset_cb.pre_reset_hits < 3 || reset_cb.post_reset_hits < 3) begin
            `uvm_error("RST_CB_ERR", $sformatf("Expected >=3 pre/post_reset callbacks, got pre=%0d post=%0d",
                                               reset_cb.pre_reset_hits, reset_cb.post_reset_hits))
        end

        `uvm_info(get_name(), "=== Full Mid-Reset Matrix Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
