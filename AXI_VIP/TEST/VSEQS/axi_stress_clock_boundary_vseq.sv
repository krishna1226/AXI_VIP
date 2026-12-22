//------------------------------------------------------------------------------
// File        : axi_stress_clock_boundary_vseq.sv
// Component   : axi_stress_clock_boundary_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 6.5 500 MHz Clock Boundary Stress
// Author      : krishna.p
// Description : Measures live clock period against runtime rt_clk_half_period
//               (2.0 ns / 500 MHz default via testcase, or any CLI override)
//               and drives 4-lane zero-delay pipelined traffic (512 txns).
//------------------------------------------------------------------------------

`ifndef AXI_STRESS_CLOCK_BOUNDARY_VSEQ_SV
`define AXI_STRESS_CLOCK_BOUNDARY_VSEQ_SV

class axi_stress_clock_boundary_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_stress_clock_boundary_vseq)

    axi_version_e    target_version = AXI4;
    axi_master_vif_t m_vif;
    int unsigned     pairs_per_lane = 128;
    bit              expect_500mhz  = 1'b0;

    function new(string name = "axi_stress_clock_boundary_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_stress_clock_boundary_vseq
    // Description : Measures live clock period against runtime
    //               rt_clk_half_period (2.0 ns / 500 MHz default via
    //               testcase, or any CLI override) and drives 4-lane
    //               zero-delay pipelined traffic (512 txns).
    // Knobs       : target_version=AXI4, m_vif, pairs_per_lane=128
    //--------------------------------------------------------------------------
    virtual task body();
        axi_pipelined_stream_seq_t lane_seq[4];
        bit [7:0]                  lane_lens[4];
        realtime                   t0, t1, clk_period_ns, exp_period_ns, diff_ns;
        int unsigned               total_dispatched = 0;
        int unsigned               total_harvested  = 0;
        if (m_vif == null || p_sequencer == null || p_sequencer.num_agents < 4) begin
            `uvm_fatal("CLK_BND_CFG", $sformatf(
                "axi_stress_clock_boundary_vseq requires valid m_vif and 4 agents, got agents=%0d",
                (p_sequencer != null) ? p_sequencer.num_agents : 0))
        end

        // Measure actual simulation clock period after initial reset release
        @(m_vif.mon_cb iff (m_vif.reset_n === 1'b1));
        @(posedge m_vif.clk);
        t0 = $realtime;
        @(posedge m_vif.clk);
        t1 = $realtime;
        clk_period_ns = t1 - t0;

        exp_period_ns = (2.0 * rt_clk_half_period) / 1ns;
        diff_ns       = (clk_period_ns >= exp_period_ns) ? (clk_period_ns - exp_period_ns) : (exp_period_ns - clk_period_ns);

        `uvm_info(get_name(), $sformatf(
            "=== Tier 6.5 Clock Boundary (%s): rt_half=%0t | expected=%0.3fns | measured=%0.3fns (%.3f MHz) ===",
            target_version.name(), rt_clk_half_period, exp_period_ns, clk_period_ns,
            (clk_period_ns > 0.0) ? (1000.0 / clk_period_ns) : 0.0), UVM_LOW)

        if (diff_ns > 0.002) begin
            `uvm_error("CLK_PERIOD_ERR", $sformatf(
                "Measured clock period %0.3fns mismatches expected %0.3fns", clk_period_ns, exp_period_ns))
        end

        if (expect_500mhz && (clk_period_ns < 1.998 || clk_period_ns > 2.002))
            `uvm_error("CLK_500MHZ_ERR", $sformatf(
                "Expected 2.0ns clock period (500 MHz), measured %0.3fns", clk_period_ns))

        start_all_slaves();

        lane_lens[0] = 8'd3;
        lane_lens[1] = 8'd7;
        lane_lens[2] = 8'd1;
        lane_lens[3] = 8'd15;

        for (int unsigned i = 0; i < 4; i++) begin
            lane_seq[i] = axi_pipelined_stream_seq_t::type_id::create($sformatf("clk_bnd_l%0d", i));
            lane_seq[i].seq_version = target_version;
            lane_seq[i].seq_addr    = (i + 1) * 32'h0001_0000;
            lane_seq[i].addr_stride = 32'h40;
            lane_seq[i].seq_len     = lane_lens[i];
            lane_seq[i].seq_size    = 3'd2;
            lane_seq[i].base_id     = 4'h0;
            lane_seq[i].id_mask     = 4'hf;
            lane_seq[i].rotate_ids  = 1'b1;
            lane_seq[i].num_trans   = pairs_per_lane;
            lane_seq[i].seq_mode    = SEQ_PAIRS;
        end

        fork
            start_master_seq(lane_seq[0], 0);
            start_master_seq(lane_seq[1], 1);
            start_master_seq(lane_seq[2], 2);
            start_master_seq(lane_seq[3], 3);
        join

        for (int unsigned i = 0; i < 4; i++) begin
            total_dispatched += lane_seq[i].dispatched_count;
            total_harvested  += lane_seq[i].harvested_count;
        end

        `uvm_info(get_name(), $sformatf(
            "Clock Boundary Telemetry (%s): dispatched=%0d harvested=%0d | period=%0.3fns",
            target_version.name(), total_dispatched, total_harvested, clk_period_ns), UVM_LOW)

        if (total_dispatched != (8 * pairs_per_lane) || total_harvested != total_dispatched) begin
            `uvm_error("CLK_BND_CNT", $sformatf(
                "Expected %0d harvested txns across 4 lanes, got disp=%0d harv=%0d",
                8 * pairs_per_lane, total_dispatched, total_harvested))
        end

        `uvm_info(get_name(), "=== Tier 6.5 Clock Boundary Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
