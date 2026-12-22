//------------------------------------------------------------------------------
// File        : axi_multi_agent_vseq.sv
// Component   : axi_multi_agent_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Multi-Agent 4-Lane Concurrency Verification
// Author      : krishna.p
// Description : Virtual sequence exercising all 4 active master/slave agent
//               lanes concurrently (FEAT_ENV_01, FEAT_ENV_09) across parallel
//               disjoint streams, shared-address isolation across lanes, and
//               asymmetric per-lane burst lengths in AXI4 and AXI3 modes.
//------------------------------------------------------------------------------

`ifndef AXI_MULTI_AGENT_VSEQ_SV
`define AXI_MULTI_AGENT_VSEQ_SV

class axi_multi_agent_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_multi_agent_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_multi_agent_vseq");
        super.new(name);
    endfunction

    // Helper creating a configured pipelined stream sequence
    protected function axi_pipelined_stream_seq#() make_lane_stream(
        string                          s_name,
        bit [31:0]                      addr,
        bit [31:0]                      stride,
        bit [7:0]                       len,
        bit [3:0]                       base_id,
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
        seq.id_mask     = 4'h3;
        seq.rotate_ids  = 1'b1;
        seq.num_trans   = n_trans;
        seq.seq_mode    = mode;
        seq.seq_version = target_version;
        return seq;
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_multi_agent_vseq
    // Description : Exercising all 4 active master/slave agent lanes
    //               concurrently (FEAT_ENV_01, FEAT_ENV_09) across parallel
    //               disjoint streams, shared-address isolation across lanes,
    //               and asymmetric per-lane burst lengths in AXI4 and AXI3
    //               modes.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();

        if (p_sequencer == null || p_sequencer.num_agents < 4) begin
            `uvm_fatal("MULTI_AGENT_CFG", $sformatf(
                "axi_multi_agent_vseq requires 4 active agents, found %0d",
                (p_sequencer != null) ? p_sequencer.num_agents : 0))
        end

        `uvm_info(get_name(), $sformatf("=== Starting 4-Lane Multi-Agent Virtual Sequence (Protocol: %s, Agents: %0d) ===",
                                        target_version.name(), p_sequencer.num_agents), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Simultaneous 4-Lane Parallel Disjoint Streams
        // Config      : 4 WR + 4 RD per lane
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: Simultaneous 4-Lane Parallel Streams (Disjoint Pages) ---",
                                        target_version.name()), UVM_LOW)
        begin
            axi_pipelined_stream_seq#() s0 = make_lane_stream("scen1_lane0", 32'h0000_1000, 32'h40, 3, 4'h0, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s1 = make_lane_stream("scen1_lane1", 32'h0000_2000, 32'h40, 3, 4'h4, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s2 = make_lane_stream("scen1_lane2", 32'h0000_3000, 32'h40, 3, 4'h8, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s3 = make_lane_stream("scen1_lane3", 32'h0000_4000, 32'h40, 3, 4'hC, 32, SEQ_PAIRS);
            fork
                start_master_seq(s0, 0);
                start_master_seq(s1, 1);
                start_master_seq(s2, 2);
                start_master_seq(s3, 3);
            join
        end

        //--------------------------------------------------------------------
        // Scenario 2  : Same-Address Space Isolation Across All 4 Lanes
        //               (0x5000..0x50C0)
        // Description : Verifies zero cross-lane memory contamination across
        //               slave_storage[0..3] and ref_model.storage[0..3]
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: 4-Lane Shared-Address Memory Isolation (0x5000) ---",
                                        target_version.name()), UVM_LOW)
        begin
            axi_pipelined_stream_seq#() s0 = make_lane_stream("scen2_iso_lane0", 32'h0000_5000, 32'h40, 3, 4'h0, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s1 = make_lane_stream("scen2_iso_lane1", 32'h0000_5000, 32'h40, 3, 4'h1, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s2 = make_lane_stream("scen2_iso_lane2", 32'h0000_5000, 32'h40, 3, 4'h2, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s3 = make_lane_stream("scen2_iso_lane3", 32'h0000_5000, 32'h40, 3, 4'h3, 32, SEQ_PAIRS);
            fork
                start_master_seq(s0, 0);
                start_master_seq(s1, 1);
                start_master_seq(s2, 2);
                start_master_seq(s3, 3);
            join
        end

        //--------------------------------------------------------------------
        // Scenario 3  : Asymmetric Burst Lengths Across Concurrent Lanes
        // Config      : 2, 4, 8, 16 beats
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: Asymmetric Per-Lane Burst Lengths (2/4/8/16 beats) ---",
                                        target_version.name()), UVM_LOW)
        begin
            axi_pipelined_stream_seq#() s0 = make_lane_stream("scen3_asym_lane0", 32'h0000_6000, 32'h100, 8'd1,  4'h0, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s1 = make_lane_stream("scen3_asym_lane1", 32'h0000_6000, 32'h100, 8'd3,  4'h0, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s2 = make_lane_stream("scen3_asym_lane2", 32'h0000_6000, 32'h100, 8'd7,  4'h0, 32, SEQ_PAIRS);
            axi_pipelined_stream_seq#() s3 = make_lane_stream("scen3_asym_lane3", 32'h0000_6000, 32'h100, 8'd15, 4'h0, 32, SEQ_PAIRS);
            fork
                start_master_seq(s0, 0);
                start_master_seq(s1, 1);
                start_master_seq(s2, 2);
                start_master_seq(s3, 3);
            join
        end

        `uvm_info(get_name(), "=== 4-Lane Multi-Agent Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
