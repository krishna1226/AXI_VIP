//------------------------------------------------------------------------------
// File        : axi_full_feature_vseq.sv
// Component   : axi_full_feature_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 4 4-Lane Full-Feature Concurrency
// Author      : krishna.p
// Description : Virtual sequence orchestrating 4 concurrent pipelined master
//               streams (250 txns/lane = 1000 total) and 4 latency-injecting
//               reactive slave responders in STORAGE mode across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_FULL_FEATURE_VSEQ_SV
`define AXI_FULL_FEATURE_VSEQ_SV

class axi_full_feature_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_full_feature_vseq)

    // Protocol and per-lane traffic volume knobs
    axi_version_e target_version     = AXI4;
    int unsigned  num_mixed_per_lane = 984;

    function new(string name = "axi_full_feature_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_full_feature_vseq
    // Description : Orchestrating 4 concurrent pipelined master streams (250
    //               txns/lane = 1000 total) and 4 latency-injecting reactive
    //               slave responders in STORAGE mode across AXI4 and AXI3.
    // Knobs       : target_version=AXI4, num_mixed_per_lane=984
    //--------------------------------------------------------------------------
    virtual task body();
        axi_latency_slave_seq_t slv_seq[AXI_MAX_AGENTS];
        axi_full_feature_seq_t  mst_seq[AXI_MAX_AGENTS];
        int unsigned            total_dispatched = 0;
        int unsigned            total_harvested  = 0;

        if (p_sequencer == null || p_sequencer.num_agents < 4) begin
            `uvm_fatal("FULL_FEAT_CFG", $sformatf(
                "axi_full_feature_vseq requires 4 active agents, found %0d",
                (p_sequencer != null) ? p_sequencer.num_agents : 0))
        end

        `uvm_info(get_name(), $sformatf(
            "=== Starting Tier 4 Full-Feature Virtual Sequence (Protocol: %s, Agents: %0d, Target: %0d txns/lane) ===",
            target_version.name(), p_sequencer.num_agents, 16 + num_mixed_per_lane), UVM_LOW)

        // 1. Launch reactive latency slave responders on all 4 lanes
        for (int unsigned i = 0; i < 4; i++) begin
            automatic int unsigned lane_idx = i;
            slv_seq[lane_idx] = axi_latency_slave_seq_t::type_id::create($sformatf("full_lat_slv_lane%0d", lane_idx));
            void'(slv_seq[lane_idx].randomize());
            fork
                start_slave_seq(slv_seq[lane_idx], lane_idx);
            join_none
        end

        // 2. Prepare and launch 4 concurrent depth=16 master streams
        for (int unsigned i = 0; i < 4; i++) begin
            mst_seq[i] = axi_full_feature_seq_t::type_id::create($sformatf("full_mst_lane%0d", i));
            mst_seq[i].lane_id             = i;
            mst_seq[i].seq_version         = target_version;
            mst_seq[i].num_mixed           = num_mixed_per_lane;
            mst_seq[i].separate_wr_rd_addr = is_rtl_dut_mode();
        end

        fork
            start_master_seq(mst_seq[0], 0);
            start_master_seq(mst_seq[1], 1);
            start_master_seq(mst_seq[2], 2);
            start_master_seq(mst_seq[3], 3);
        join

        // 3. Aggregate telemetry and verify 500+ total txns & slave latency activity
        for (int unsigned i = 0; i < 4; i++) begin
            total_dispatched += mst_seq[i].dispatched_cnt;
            total_harvested  += mst_seq[i].harvested_cnt;
            if (p_sequencer.slave_sqr[i] != null) begin
                if (slv_seq[i].b_hook_calls == 0 || slv_seq[i].r_hook_calls == 0) begin
                    `uvm_error("FULL_SLV_LAT_ERR", $sformatf(
                        "[LANE %0d] Expected slave B/R latency hooks invoked, got b=%0d r=%0d",
                        i, slv_seq[i].b_hook_calls, slv_seq[i].r_hook_calls))
                end
            end
        end

        `uvm_info(get_name(), $sformatf(
            "Tier 4 Aggregate Telemetry (%s): dispatched=%0d harvested=%0d across 4 lanes",
            target_version.name(), total_dispatched, total_harvested), UVM_LOW)

        if (total_dispatched < 500 || total_harvested != total_dispatched) begin
            `uvm_error("FULL_COUNT_ERR", $sformatf(
                "Expected >= 500 matched transactions across 4 lanes, got dispatched=%0d harvested=%0d",
                total_dispatched, total_harvested))
        end

        `uvm_info(get_name(), "=== Tier 4 Full-Feature Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
