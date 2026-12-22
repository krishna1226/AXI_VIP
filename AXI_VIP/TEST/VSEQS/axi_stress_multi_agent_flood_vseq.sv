//------------------------------------------------------------------------------
// File        : axi_stress_multi_agent_flood_vseq.sv
// Component   : axi_stress_multi_agent_flood_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 6.3 4-Agent Multi-Threaded Flood
// Author      : krishna.p
// Description : Orchestrates 4 active lanes at pipeline depth=32 and zero
//               drive delays with 8 concurrent master sequences (WR+RD per
//               lane) exercising multi-threaded UVM sequencer arbitration and
//               1300+ total transactions across AXI4 and AXI3 modes.
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_MULTI_AGENT_FLOOD_VSEQ_SV
`define AXI_STRESS_MULTI_AGENT_FLOOD_VSEQ_SV

class axi_stress_multi_agent_flood_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_stress_multi_agent_flood_vseq)

    axi_version_e target_version    = AXI4;
    int unsigned  warmup_per_lane   = 16;
    int unsigned  flood_per_thread  = 480;
    int unsigned  verify_per_lane   = 16;

    function new(string name = "axi_stress_multi_agent_flood_vseq");
        super.new(name);
    endfunction

    protected function axi_pipelined_stream_seq_t create_stream_seq(
        string           s_name,
        bit [31:0]       addr,
        bit [31:0]       stride,
        bit [7:0]        len,
        bit [3:0]        base_id,
        bit [3:0]        id_mask,
        int unsigned     count,
        axi_seq_mode_e   mode
    );
        axi_pipelined_stream_seq_t seq;
        seq = axi_pipelined_stream_seq_t::type_id::create(s_name);
        seq.seq_version = target_version;
        seq.seq_addr    = addr;
        seq.addr_stride = stride;
        seq.seq_len     = len;
        seq.seq_size    = 3'd2;
        seq.base_id     = base_id;
        seq.id_mask     = id_mask;
        seq.rotate_ids  = 1'b1;
        seq.num_trans   = count;
        seq.seq_mode    = mode;
        return seq;
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_stress_multi_agent_flood_vseq
    // Description : Orchestrates 4 active lanes at pipeline depth=32 and zero
    //               drive delays with 8 concurrent master sequences (WR+RD
    //               per lane) exercising multi-threaded UVM sequencer
    //               arbitration and 1300+ total transactions across AXI4 and
    //               AXI3 modes.
    // Knobs       : target_version=AXI4, warmup_per_lane=16,
    //               flood_per_thread=480, verify_per_lane=16
    //--------------------------------------------------------------------------
    virtual task body();
        axi_pipelined_stream_seq_t warm_seq[4];
        axi_pipelined_stream_seq_t wr_flood[4];
        axi_pipelined_stream_seq_t rd_flood[4];
        axi_pipelined_stream_seq_t chk_seq[4];
        int unsigned               total_dispatched = 0;
        int unsigned               total_harvested  = 0;
        if (p_sequencer == null || p_sequencer.num_agents < 4) begin
            `uvm_fatal("FLOOD_CFG", $sformatf(
                "axi_stress_multi_agent_flood_vseq requires 4 active agents, found %0d",
                (p_sequencer != null) ? p_sequencer.num_agents : 0))
        end

        `uvm_info(get_name(), $sformatf(
            "=== Starting Tier 6.3 4-Agent Flood Sequence (%s, depth=32, target=%0d txns) ===",
            target_version.name(), 4 * (warmup_per_lane + (2 * flood_per_thread) + verify_per_lane)), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Phase 1     : Seed read-page storage across all 4 lanes
        //               concurrently
        //--------------------------------------------------------------------
        for (int unsigned i = 0; i < 4; i++) begin
            bit [31:0] lane_base = (i + 1) * 32'h0001_0000;
            warm_seq[i] = create_stream_seq(
                $sformatf("flood_warm_l%0d", i),
                lane_base + 32'h4000, 32'h40, 8'd3, 4'h8, 4'h7, warmup_per_lane, SEQ_WRITE);
        end
        fork
            start_master_seq(warm_seq[0], 0);
            start_master_seq(warm_seq[1], 1);
            start_master_seq(warm_seq[2], 2);
            start_master_seq(warm_seq[3], 3);
        join

        //--------------------------------------------------------------------
        // Phase 2     : 8 concurrent master sequences (WR + RD per lane)
        //               hammering sequencer arbitration
        //--------------------------------------------------------------------
        for (int unsigned i = 0; i < 4; i++) begin
            bit [31:0] lane_base = (i + 1) * 32'h0001_0000;
            wr_flood[i] = create_stream_seq(
                $sformatf("flood_wr_l%0d", i),
                lane_base, 32'h40, 8'd3, 4'h0, 4'h7, flood_per_thread, SEQ_WRITE);
            rd_flood[i] = create_stream_seq(
                $sformatf("flood_rd_l%0d", i),
                lane_base + 32'h4000, 32'h40, 8'd3, 4'h8, 4'h7, flood_per_thread, SEQ_READ);
        end
        fork
            start_master_seq(wr_flood[0], 0);
            start_master_seq(rd_flood[0], 0);
            start_master_seq(wr_flood[1], 1);
            start_master_seq(rd_flood[1], 1);
            start_master_seq(wr_flood[2], 2);
            start_master_seq(rd_flood[2], 2);
            start_master_seq(wr_flood[3], 3);
            start_master_seq(rd_flood[3], 3);
        join

        //--------------------------------------------------------------------
        // Phase 3     : Read back written flood region on all 4 lanes to
        //               confirm memory integrity
        //--------------------------------------------------------------------
        for (int unsigned i = 0; i < 4; i++) begin
            bit [31:0] lane_base = (i + 1) * 32'h0001_0000;
            chk_seq[i] = create_stream_seq(
                $sformatf("flood_chk_l%0d", i),
                lane_base, 32'h40, 8'd3, 4'h0, 4'h7, verify_per_lane, SEQ_READ);
        end
        fork
            start_master_seq(chk_seq[0], 0);
            start_master_seq(chk_seq[1], 1);
            start_master_seq(chk_seq[2], 2);
            start_master_seq(chk_seq[3], 3);
        join

        for (int unsigned i = 0; i < 4; i++) begin
            int unsigned lane_disp = warm_seq[i].dispatched_count + wr_flood[i].dispatched_count +
                                     rd_flood[i].dispatched_count + chk_seq[i].dispatched_count;
            int unsigned lane_harv = warm_seq[i].harvested_count  + wr_flood[i].harvested_count  +
                                     rd_flood[i].harvested_count  + chk_seq[i].harvested_count;
            total_dispatched += lane_disp;
            total_harvested  += lane_harv;
        end

        `uvm_info(get_name(), $sformatf(
            "4-Agent Flood Telemetry (%s): total_dispatched=%0d total_harvested=%0d (4 lanes x %0d)",
            target_version.name(), total_dispatched, total_harvested, total_dispatched / 4), UVM_LOW)

        if (total_dispatched < 1000 || total_harvested != total_dispatched) begin
            `uvm_error("FLOOD_CNT_ERR", $sformatf(
                "Expected >= 1000 fully harvested flood txns across 4 lanes, got disp=%0d harv=%0d",
                total_dispatched, total_harvested))
        end

        `uvm_info(get_name(), "=== Tier 6.3 4-Agent Flood Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
