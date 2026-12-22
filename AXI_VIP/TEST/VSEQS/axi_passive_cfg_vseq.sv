//------------------------------------------------------------------------------
// File        : axi_passive_cfg_vseq.sv
// Component   : axi_passive_cfg_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Passive Agent & Configuration Knobs Verification
// Author      : krishna.p
// Description : Virtual sequence verifying UVM_PASSIVE monitor-only snooping
//               on lane 1 concurrently with UVM_ACTIVE stimulus on lane 0 across
//               both AXI4 and AXI3 protocols (FEAT_MST_01..03, FEAT_SLV_01..03,
//               FEAT_ENV_02..05).
//------------------------------------------------------------------------------

`ifndef AXI_PASSIVE_CFG_VSEQ_SV
`define AXI_PASSIVE_CFG_VSEQ_SV

class axi_passive_cfg_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_passive_cfg_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    // Passive lane 1 virtual interfaces supplied by axi_passive_cfg_test
    axi_master_vif_t passive_m_vif;
    axi_slave_vif_t  passive_s_vif;

    function new(string name = "axi_passive_cfg_vseq");
        super.new(name);
    endfunction

    // Drive external-BFM pin traffic on UVM_PASSIVE lane 1 so monitors snoop real transactions
    protected virtual task run_passive_lane_bfm();
        bit [3:0]  txn_id   = 4'h5;
        bit [31:0] txn_addr = 32'h0000_8000;
        bit [31:0] txn_data = 32'hCAFE_BABE;

        if (passive_m_vif == null || passive_s_vif == null) begin
            `uvm_fatal("PASSIVE_NOVIF", "Passive lane 1 virtual interfaces not assigned in axi_passive_cfg_vseq")
        end

        drive_bus_idle(passive_m_vif, passive_s_vif);
        @(passive_m_vif.drv_cb iff (passive_m_vif.reset_n === 1'b1));
        repeat (3) @(passive_m_vif.drv_cb);

        `uvm_info(get_name(), $sformatf("--- Lane 1 [UVM_PASSIVE %s]: Driving pin-level WR+RD BFM (0x%08h) ---",
                                        target_version.name(), txn_addr), UVM_LOW)

        // 1. Single-beat Write (AW + W handshake on 1 cycle, followed by B)
        passive_m_vif.drv_cb.awid    <= txn_id;
        passive_m_vif.drv_cb.awaddr  <= txn_addr;
        passive_m_vif.drv_cb.awlen   <= 8'd0;
        passive_m_vif.drv_cb.awsize  <= 3'd2;
        passive_m_vif.drv_cb.awburst <= 2'b01;
        passive_m_vif.drv_cb.awvalid <= 1'b1;

        passive_m_vif.drv_cb.wid     <= (target_version == AXI3) ? txn_id : '0;
        passive_m_vif.drv_cb.wdata   <= txn_data;
        passive_m_vif.drv_cb.wstrb   <= 4'hF;
        passive_m_vif.drv_cb.wlast   <= 1'b1;
        passive_m_vif.drv_cb.wvalid  <= 1'b1;
        passive_m_vif.drv_cb.bready  <= 1'b1;

        passive_s_vif.drv_cb.awready <= 1'b1;
        passive_s_vif.drv_cb.wready  <= 1'b1;

        @(passive_m_vif.drv_cb);
        passive_m_vif.drv_cb.awvalid <= 1'b0;
        passive_m_vif.drv_cb.wvalid  <= 1'b0;
        passive_m_vif.drv_cb.wlast   <= 1'b0;
        passive_m_vif.drv_cb.wid     <= '0;
        passive_s_vif.drv_cb.awready <= 1'b0;
        passive_s_vif.drv_cb.wready  <= 1'b0;

        passive_s_vif.drv_cb.bid     <= txn_id;
        passive_s_vif.drv_cb.bresp   <= 2'b00;
        passive_s_vif.drv_cb.bvalid  <= 1'b1;
        @(passive_m_vif.drv_cb);
        passive_s_vif.drv_cb.bvalid  <= 1'b0;
        passive_m_vif.drv_cb.bready  <= 1'b0;
        @(passive_m_vif.drv_cb);

        // 2. Single-beat Read (AR handshake, followed by R returning 0xCAFE_BABE)
        passive_m_vif.drv_cb.arid    <= txn_id;
        passive_m_vif.drv_cb.araddr  <= txn_addr;
        passive_m_vif.drv_cb.arlen   <= 8'd0;
        passive_m_vif.drv_cb.arsize  <= 3'd2;
        passive_m_vif.drv_cb.arburst <= 2'b01;
        passive_m_vif.drv_cb.arvalid <= 1'b1;
        passive_m_vif.drv_cb.rready  <= 1'b1;
        passive_s_vif.drv_cb.arready <= 1'b1;

        @(passive_m_vif.drv_cb);
        passive_m_vif.drv_cb.arvalid <= 1'b0;
        passive_s_vif.drv_cb.arready <= 1'b0;

        passive_s_vif.drv_cb.rid     <= txn_id;
        passive_s_vif.drv_cb.rdata   <= txn_data;
        passive_s_vif.drv_cb.rresp   <= 2'b00;
        passive_s_vif.drv_cb.rlast   <= 1'b1;
        passive_s_vif.drv_cb.rvalid  <= 1'b1;
        @(passive_m_vif.drv_cb);
        passive_s_vif.drv_cb.rvalid  <= 1'b0;
        passive_s_vif.drv_cb.rlast   <= 1'b0;
        passive_m_vif.drv_cb.rready  <= 1'b0;
        @(passive_m_vif.drv_cb);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_passive_cfg_vseq
    // Description : Verifying UVM_PASSIVE monitor-only snooping on lane 1
    //               concurrently with UVM_ACTIVE stimulus on lane 0 across
    //               both AXI4 and AXI3 protocols (FEAT_MST_01..03,
    //               FEAT_SLV_01..03, FEAT_ENV_02..05).
    // Knobs       : target_version=AXI4, passive_m_vif, passive_s_vif
    //--------------------------------------------------------------------------
    virtual task body();

        if (p_sequencer == null || p_sequencer.num_agents < 2) begin
            `uvm_fatal("PASSIVE_CFG_ERR", $sformatf(
                "axi_passive_cfg_vseq requires 2 agents (lane 0 active, lane 1 passive), found %0d",
                (p_sequencer != null) ? p_sequencer.num_agents : 0))
        end

        `uvm_info(get_name(), $sformatf("=== Starting Passive & Config Knobs Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        // Start reactive slave responder on active lane 0 (skips passive lane 1 where slave_sqr[1] == null)
        start_all_slaves();

        fork
            begin : lane0_active_traffic
                axi_pipelined_stream_seq#() active_seq;
                active_seq = axi_pipelined_stream_seq#()::type_id::create("lane0_active_seq");
                active_seq.seq_addr    = 32'h0000_1000;
                active_seq.addr_stride = 32'h40;
                active_seq.seq_len     = 8'd3;
                active_seq.seq_size    = 3'd2;
                active_seq.base_id     = 4'h0;
                active_seq.id_mask     = 4'h3;
                active_seq.rotate_ids  = 1'b1;
                active_seq.num_trans   = 4;
                active_seq.seq_mode    = SEQ_PAIRS;
                active_seq.seq_version = target_version;
                start_master_seq(active_seq, 0);
            end
            begin : lane1_passive_bfm
                run_passive_lane_bfm();
            end
        join

        `uvm_info(get_name(), "=== Passive & Config Knobs Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
