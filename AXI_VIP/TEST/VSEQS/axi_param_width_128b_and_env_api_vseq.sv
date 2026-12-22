//------------------------------------------------------------------------------
// File        : axi_param_width_128b_and_env_api_vseq.sv
// Component   : axi_param_width_128b_and_env_api_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.8 Wide 128b & ENV API Coverage
// Author      : krishna.p
// Description : Exercises 64a/128d/8id wide bus transfers (make comp_128b) plus
//               direct ENV configuration, clamping, VIF override, and storage APIs.
//------------------------------------------------------------------------------

`ifndef AXI_PARAM_WIDTH_128B_AND_ENV_API_VSEQ_SV
`define AXI_PARAM_WIDTH_128B_AND_ENV_API_VSEQ_SV

class axi_param_width_128b_and_env_api_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_param_width_128b_and_env_api_vseq)

    localparam int unsigned P_ADDR_W = `AXI_DEFAULT_ADDR_WIDTH;
    localparam int unsigned P_DATA_W = `AXI_DEFAULT_DATA_WIDTH;
    localparam int unsigned P_ID_W   = `AXI_DEFAULT_ID_WIDTH;
    localparam int unsigned P_STRB_W = `AXI_DEFAULT_STRB_WIDTH;

    axi_version_e            target_version = AXI4;
    axi_master_agent_config_t m_cfg;
    axi_slave_agent_config_t  s_cfg;
    int unsigned             ops_completed  = 0;
    bit                      expect_128b    = 1'b0;
    bit                      api_verified   = 1'b0;

    function new(string name = "axi_param_width_128b_and_env_api_vseq");
        super.new(name);
    endfunction

    protected function void exercise_env_and_storage_apis();
        axi_env_config          probe_cfg;
        axi_test_config         probe_tcfg;
        axi_slave_storage#()    probe_stor;
        bit [P_ADDR_W-1:0]      t_addr = P_ADDR_W'('h3456);
        bit [7:0]               rd_b;

        probe_cfg = axi_env_config::type_id::create("probe_cfg");
        probe_cfg.set_num_agents(0);
        if (probe_cfg.get_num_agents() != 1) `uvm_error("API_ERR", "env_cfg zero clamp failed")
        probe_cfg.set_num_agents(AXI_MAX_AGENTS + 3);
        if (probe_cfg.get_num_agents() != AXI_MAX_AGENTS) `uvm_error("API_ERR", "env_cfg max clamp failed")
        probe_cfg.set_version(AXI3);
        if (!probe_cfg.has_wid() || probe_cfg.get_version() != AXI3) `uvm_error("API_ERR", "env_cfg AXI3 failed")
        probe_cfg.set_has_master_uvc(1'b0);
        probe_cfg.set_has_slave_uvc(1'b0);
        if (probe_cfg.get_has_master_uvc() || probe_cfg.get_has_slave_uvc()) `uvm_error("API_ERR", "env_cfg UVC getters failed")
        probe_cfg.set_enable_storage_err_map(1'b1);
        probe_cfg.set_slave_fifo_overflow_fatal(1'b1);
        if (!probe_cfg.get_enable_storage_err_map() || !probe_cfg.get_slave_fifo_overflow_fatal()) `uvm_error("API_ERR", "env_cfg flag getters failed")

        probe_tcfg = axi_test_config::type_id::create("probe_tcfg");
        probe_tcfg.set_num_agents(0);
        if (probe_tcfg.get_num_agents() != 1) `uvm_error("API_ERR", "test_cfg zero clamp failed")
        probe_tcfg.set_num_agents(AXI_MAX_AGENTS + 2);
        if (probe_tcfg.get_num_agents() != AXI_MAX_AGENTS) `uvm_error("API_ERR", "test_cfg max clamp failed")
        probe_tcfg.set_clock_freq_mhz(250.0);
        if (probe_tcfg.get_clock_period() != 4ns) `uvm_error("API_ERR", "clock_freq_mhz failed")

        probe_stor = axi_slave_storage#()::type_id::create("probe_stor");
        probe_stor.write_byte(t_addr, 8'hA7);
        rd_b = probe_stor.read_byte(t_addr);
        if (rd_b !== 8'hA7 || probe_stor.get_memory_size() == 0) `uvm_error("API_ERR", "slave storage byte ops failed")
        probe_stor.clear();
        if (probe_stor.get_memory_size() != 0) `uvm_error("API_ERR", "slave storage clear failed")

        if (m_cfg != null && m_cfg.get_vif() != null)
            m_cfg.set_vif(m_cfg.get_vif(), 1'b1);
        if (s_cfg != null && s_cfg.get_vif() != null)
            s_cfg.set_vif(s_cfg.get_vif(), 1'b1);
        api_verified = 1'b1;
    endfunction

    protected virtual task run_128b_wr_rd_burst(
        input  axi_trans_kind_e                k,
        input  axi_burst_e                     burst,
        input  bit [P_ADDR_W-1:0]              addr,
        input  bit [7:0]                       len,
        input  bit [2:0]                       size,
        input  bit [P_ID_W-1:0]                id,
        input  axi_strb_mode_e                 strb_mode
    );
        axi_param_64b_master_seq#() seq = axi_param_64b_master_seq#()::type_id::create("p_128_op");
        seq.seq_version = target_version;
        seq.t_kind      = k;
        seq.t_burst     = burst;
        seq.t_addr      = addr;
        seq.t_len       = len;
        seq.t_size      = size;
        seq.t_id        = id;
        seq.t_strb_mode = strb_mode;
        seq.use_pattern = 1'b0;
        start_master_seq(seq, 0);
        ops_completed++;
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_param_width_128b_and_env_api_vseq
    // Description : Exercises 64a/128d/8id wide bus transfers (make
    //               comp_128b) plus direct ENV configuration, clamping, VIF
    //               override, and storage APIs.
    // Knobs       : P_ADDR_W=`AXI_DEFAULT_ADDR_WIDTH,
    //               P_DATA_W=`AXI_DEFAULT_DATA_WIDTH,
    //               P_ID_W=`AXI_DEFAULT_ID_WIDTH,
    //               P_STRB_W=`AXI_DEFAULT_STRB_WIDTH, target_version=AXI4,
    //               m_cfg, s_cfg, ops_completed=0, api_verified=1'b0
    //--------------------------------------------------------------------------
    virtual task body();
        bit                      is_128b;
        bit [2:0]                max_size;
        bit [P_ADDR_W-1:0]       hi_addr;
        bit [P_ID_W-1:0]         hi_id;
        axi_master_base_seq#()   base_strb_seq;
        is_128b = (P_ADDR_W == 64 && P_DATA_W == 128 && P_ID_W == 8);
        if (expect_128b && !is_128b)
            `uvm_error("PARAM_128B_CFG", $sformatf(
                "Expected 64/128/8 widths with +EXPECT_128B=1, got ADDR=%0d DATA=%0d ID=%0d",
                P_ADDR_W, P_DATA_W, P_ID_W))

        exercise_env_and_storage_apis();
        start_all_slaves();

        max_size = $clog2(P_STRB_W);
        hi_addr  = (P_ADDR_W >= 64) ? ((P_ADDR_W'(1) << 52) + P_ADDR_W'('h2000)) : P_ADDR_W'('h2000);
        hi_id    = (P_ID_W >= 8)    ? P_ID_W'('hA5) : P_ID_W'('h9);

        run_128b_wr_rd_burst(WRITE, INCR, hi_addr,                    8'd3, max_size, hi_id, STRB_FULL);
        run_128b_wr_rd_burst(READ,  INCR, hi_addr,                    8'd3, max_size, hi_id, STRB_FULL);
        run_128b_wr_rd_burst(WRITE, WRAP, hi_addr + P_ADDR_W'('h100), 8'd3, max_size, hi_id, STRB_EXACT);
        run_128b_wr_rd_burst(READ,  WRAP, hi_addr + P_ADDR_W'('h100), 8'd3, max_size, hi_id, STRB_FULL);
        run_128b_wr_rd_burst(WRITE, INCR, hi_addr + P_ADDR_W'('h203), 8'd3, 3'd0,     hi_id, STRB_SPARSE);
        run_128b_wr_rd_burst(READ,  INCR, hi_addr + P_ADDR_W'('h203), 8'd3, 3'd0,     hi_id, STRB_FULL);

        // Width-gated sub-transfers: 2B, 4B, 8B
        if (P_STRB_W >= 2) begin
            run_128b_wr_rd_burst(WRITE, INCR, hi_addr + P_ADDR_W'('h280), 8'd1, 3'd1, hi_id, STRB_EXACT);
            run_128b_wr_rd_burst(READ,  INCR, hi_addr + P_ADDR_W'('h280), 8'd1, 3'd1, hi_id, STRB_FULL);
        end
        if (P_STRB_W >= 4) begin
            run_128b_wr_rd_burst(WRITE, INCR, hi_addr + P_ADDR_W'('h300), 8'd1, 3'd2, hi_id, STRB_EXACT);
            run_128b_wr_rd_burst(READ,  INCR, hi_addr + P_ADDR_W'('h300), 8'd1, 3'd2, hi_id, STRB_FULL);
        end
        if (P_STRB_W >= 8) begin
            run_128b_wr_rd_burst(WRITE, INCR, hi_addr + P_ADDR_W'('h380), 8'd1, 3'd3, hi_id, STRB_EXACT);
            run_128b_wr_rd_burst(READ,  INCR, hi_addr + P_ADDR_W'('h380), 8'd1, 3'd3, hi_id, STRB_FULL);
        end

        // 4GB boundary top-of-low-32b and 4GB page start non-aliasing check
        if (P_ADDR_W >= 34 && P_STRB_W >= 16) begin
            run_128b_wr_rd_burst(WRITE, INCR, P_ADDR_W'('h0000_0000_FFFF_FFC0), 8'd3, 3'd4, hi_id, STRB_FULL);
            run_128b_wr_rd_burst(READ,  INCR, P_ADDR_W'('h0000_0000_FFFF_FFC0), 8'd3, 3'd4, hi_id, STRB_FULL);
            run_128b_wr_rd_burst(WRITE, INCR, P_ADDR_W'('h0000_0001_0000_0000), 8'd3, 3'd4, hi_id, STRB_FULL);
            run_128b_wr_rd_burst(READ,  INCR, P_ADDR_W'('h0000_0001_0000_0000), 8'd3, 3'd4, hi_id, STRB_FULL);
        end

        // Low-32b (<4GB) + base ID (<16) op closing cg_axi_id_ext.base_id and cg_axi_4gb_addr.below_4gb
        run_128b_wr_rd_burst(WRITE, INCR, P_ADDR_W'('h1000), 8'd1, max_size, P_ID_W'('h3), STRB_FULL);
        run_128b_wr_rd_burst(READ,  INCR, P_ADDR_W'('h1000), 8'd1, max_size, P_ID_W'('h3), STRB_FULL);

        // Direct axi_master_base_seq wide transfer exercising display_strb_table(1)
        base_strb_seq = axi_master_base_seq#()::type_id::create("p_128_base_strb");
        base_strb_seq.seq_version = target_version;
        base_strb_seq.num_trans   = 2;
        base_strb_seq.base_addr   = hi_addr + P_ADDR_W'('h503);
        base_strb_seq.burst_len   = 8'd3;
        base_strb_seq.burst_size  = max_size;
        base_strb_seq.trans_id    = hi_id;
        base_strb_seq.burst_type  = INCR;
        base_strb_seq.strb_mode   = STRB_EXACT;
        base_strb_seq.seq_mode    = is_rtl_dut_mode() ? SEQ_WRITE : SEQ_PAIRS;
        base_strb_seq.display_strb_table(1'b1);
        start_master_seq(base_strb_seq, 0);
        ops_completed += is_rtl_dut_mode() ? 2 : 4;

        `uvm_info(get_name(), $sformatf("Tier 7.8 completed (%s | %0db/%0db/%0db): ops=%0d",
                                        target_version.name(), P_ADDR_W, P_DATA_W, P_ID_W, ops_completed), UVM_LOW)
    endtask

endclass

`endif
