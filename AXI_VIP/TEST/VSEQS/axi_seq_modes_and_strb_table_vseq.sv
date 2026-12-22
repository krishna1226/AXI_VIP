//------------------------------------------------------------------------------
// File        : axi_seq_modes_and_strb_table_vseq.sv
// Component   : axi_seq_modes_and_strb_table_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 2.19 Base Seq Modes, Hooks & Heterogeneous
// Author      : krishna.p
// Description : Directly drives axi_master_base_seq::body() with SEQ_WRITE,
//               SEQ_READ, SEQ_PAIRS, burst_types/burst_sizes queues, random_id,
//               display_strb_table(1), clamp warnings, enable_raw_hazard_check=0,
//               DIRECT-mode FIXED hooks, and heterogeneous 2-agent traffic.
//------------------------------------------------------------------------------

`ifndef AXI_SEQ_MODES_AND_STRB_TABLE_VSEQ_SV
`define AXI_SEQ_MODES_AND_STRB_TABLE_VSEQ_SV

class axi_seq_modes_and_strb_table_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_seq_modes_and_strb_table_vseq)

    localparam int unsigned P_ADDR_W = `AXI_DEFAULT_ADDR_WIDTH;
    localparam int unsigned P_DATA_W = `AXI_DEFAULT_DATA_WIDTH;
    localparam int unsigned P_STRB_W = `AXI_DEFAULT_STRB_WIDTH;

    axi_version_e                 target_version = AXI4;
    axi_ref_mode_e                ref_mode       = STORAGE;
    axi_master_vif_t              m_vif0;
    axi_storage_hook_slave_seq#() slv_hook_seq[2];
    int unsigned                  pairs_done     = 0;

    function new(string name = "axi_seq_modes_and_strb_table_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_seq_modes_and_strb_table_vseq
    // Description : Directly drives axi_master_base_seq::body() with
    //               SEQ_WRITE, SEQ_READ, SEQ_PAIRS, burst_types/burst_sizes
    //               queues, random_id, display_strb_table(1), clamp warnings,
    //               enable_raw_hazard_check=0, DIRECT-mode FIXED hooks, and
    //               heterogeneous 2-agent traffic.
    // Knobs       : P_ADDR_W=`AXI_DEFAULT_ADDR_WIDTH,
    //               P_DATA_W=`AXI_DEFAULT_DATA_WIDTH,
    //               P_STRB_W=`AXI_DEFAULT_STRB_WIDTH, target_version=AXI4,
    //               ref_mode=STORAGE, m_vif0, slv_hook_seq[2], pairs_done=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_master_base_seq#() wr_seq, rd_seq, wrap_clamp, fixed_clamp, kb4_clamp, lane1_seq;
        bit [2:0]              s0, s1;
        if (p_sequencer == null || p_sequencer.num_agents < 2) begin
            `uvm_fatal("SEQ219_CFG", "Requires num_agents=2")
            return;
        end

        // Launch custom storage-hook slave responders on both heterogeneous lanes
        for (int unsigned i = 0; i < 2; i++) begin
            automatic int unsigned idx = i;
            slv_hook_seq[idx] = axi_storage_hook_slave_seq#()::type_id::create($sformatf("hook_slv_l%0d", idx));
            if (idx == 1) begin
                // Verify enable_raw_hazard_check=0 bypass path cleanly on lane 1
                slv_hook_seq[idx].enable_raw_hazard_check = 1'b0;
            end
            fork
                start_slave_seq(slv_hook_seq[idx], idx);
            join_none
        end

        s0 = (P_STRB_W >= 4) ? 3'd2 : $clog2(P_STRB_W);
        s1 = (P_STRB_W >= 2) ? 3'd1 : 3'd0;

        // 1. Lane 0 (pipelined): SEQ_WRITE then matching SEQ_READ via axi_master_base_seq
        wr_seq = axi_master_base_seq#()::type_id::create("base_wr_queue_seq");
        wr_seq.seq_version = target_version;
        wr_seq.seq_mode    = SEQ_WRITE;
        wr_seq.num_trans   = 4;
        wr_seq.base_addr   = P_ADDR_W'('h0000_1000);
        wr_seq.burst_len   = 8'd3;
        wr_seq.burst_types = '{INCR, FIXED, INCR, FIXED};
        wr_seq.burst_sizes = '{s0, s1, s0, s1};
        wr_seq.random_id   = 1'b1;
        wr_seq.strb_mode   = STRB_EXACT;
        wr_seq.display_strb_table(1'b1);
        start_master_seq(wr_seq, 0);

        // Drain all 4 pipelined writes into storage before issuing matching SEQ_READ burst
        if (m_vif0 != null) begin
            for (int unsigned cyc = 0; cyc < 400; cyc++) begin
                if (slv_hook_seq[0].wr_hook_calls >= 4) break;
                @(m_vif0.mon_cb);
            end
            repeat (2) @(m_vif0.mon_cb);
        end

        rd_seq = axi_master_base_seq#()::type_id::create("base_rd_queue_seq");
        rd_seq.seq_version = target_version;
        rd_seq.seq_mode    = SEQ_READ;
        rd_seq.num_trans   = 4;
        rd_seq.base_addr   = P_ADDR_W'('h0000_1000);
        rd_seq.burst_len   = 8'd3;
        rd_seq.burst_types = '{INCR, FIXED, INCR, FIXED};
        rd_seq.burst_sizes = '{s0, s1, s0, s1};
        rd_seq.random_id   = 1'b1;
        start_master_seq(rd_seq, 0);
        pairs_done += 4;

        // 2. Clamp warning exercise: illegal WRAP len=5 -> clamp 3, illegal FIXED len=20 -> clamp 15
        wrap_clamp = axi_master_base_seq#()::type_id::create("clamp_wrap_seq");
        wrap_clamp.seq_version = target_version;
        wrap_clamp.seq_mode    = SEQ_PAIRS;
        wrap_clamp.num_trans   = 2;
        wrap_clamp.base_addr   = P_ADDR_W'('h0000_2000);
        wrap_clamp.burst_len   = 8'd5;
        wrap_clamp.burst_size  = s0;
        wrap_clamp.burst_type  = WRAP;
        wrap_clamp.strb_mode   = STRB_FULL;
        start_master_seq(wrap_clamp, 0);

        fixed_clamp = axi_master_base_seq#()::type_id::create("clamp_fixed_seq");
        fixed_clamp.seq_version = target_version;
        fixed_clamp.seq_mode    = SEQ_PAIRS;
        fixed_clamp.num_trans   = 2;
        fixed_clamp.base_addr   = P_ADDR_W'('h0000_2400);
        fixed_clamp.burst_len   = 8'd20;
        fixed_clamp.burst_size  = s0;
        fixed_clamp.burst_type  = FIXED;
        fixed_clamp.strb_mode   = STRB_FULL;
        start_master_seq(fixed_clamp, 0);

        // 3. 4KB crossing alignment clamp warning inside axi_master_base_seq
        kb4_clamp = axi_master_base_seq#()::type_id::create("clamp_4kb_seq");
        kb4_clamp.seq_version = target_version;
        kb4_clamp.seq_mode    = SEQ_PAIRS;
        kb4_clamp.num_trans   = 2;
        kb4_clamp.base_addr   = P_ADDR_W'('h0000_2FF8);
        kb4_clamp.burst_len   = (target_version == AXI3) ? 8'd7 : 8'd15;
        kb4_clamp.burst_size  = s0;
        kb4_clamp.burst_type  = INCR;
        kb4_clamp.strb_mode   = STRB_FULL;
        start_master_seq(kb4_clamp, 0);
        pairs_done += 3;

        // 4. Lane 1 (non-pipelined, drive_delays=1, enable_raw_hazard_check=0): SEQ_PAIRS FIXED+INCR
        lane1_seq = axi_master_base_seq#()::type_id::create("lane1_base_pairs");
        lane1_seq.seq_version = target_version;
        lane1_seq.seq_mode    = SEQ_PAIRS;
        lane1_seq.num_trans   = 6;
        lane1_seq.base_addr   = P_ADDR_W'('h0000_5000);
        lane1_seq.burst_len   = 8'd3;
        lane1_seq.burst_types = '{FIXED, INCR, WRAP};
        lane1_seq.burst_sizes = '{s0, s1, s0};
        lane1_seq.strb_mode   = STRB_FULL;
        start_master_seq(lane1_seq, 1);
        pairs_done += 3;

        `uvm_info(get_name(), $sformatf(
            "Tier 2.19 completed (%s/%s): l0_hooks(wr=%0d,rd=%0d) l1_hooks(wr=%0d,rd=%0d)",
            target_version.name(), ref_mode.name(),
            slv_hook_seq[0].wr_hook_calls, slv_hook_seq[0].rd_hook_calls,
            slv_hook_seq[1].wr_hook_calls, slv_hook_seq[1].rd_hook_calls), UVM_LOW)
    endtask

endclass

`endif
