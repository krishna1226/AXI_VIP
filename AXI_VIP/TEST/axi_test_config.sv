//------------------------------------------------------------------------------
// File        : axi_test_config.sv
// Component   : axi_test_config
// Package     : axi_test_pkg
// Role        : Test Configuration
// Author      : krishna.p
// Description : Top-level test configuration object encapsulating testbench
//               knobs, agent counts, protocol version, active/passive states,
//               and test iteration parameters.
//------------------------------------------------------------------------------

`ifndef AXI_TEST_CONFIG_SV
`define AXI_TEST_CONFIG_SV

class axi_test_config extends uvm_object;

    `uvm_object_utils(axi_test_config)

    // Agent count knob (default 1, up to AXI_MAX_AGENTS)
    int unsigned num_agents = 1;

    // Protocol version knob defaulting to centralized define
    axi_version_e protocol_version = AXI_DEFAULT_VERSION;

    // Component enablement knobs
    bit has_master_uvc = 1'b1;
    bit has_slave_uvc  = 1'b1;
    bit has_coverage   = 1'b1;
    bit has_checks     = 1'b1;
    bit has_scoreboard = 1'b1;
    bit has_ref_model  = 1'b1;

    // Reference model mode & error prediction map knobs
    axi_ref_mode_e ref_mode = DIRECT;
    bit            enable_storage_err_map = 1'b0;

    // Slave sequencer FIFO overflow fatality knob
    bit            slave_fifo_overflow_fatal = 1'b0;
    bit            rtl_dut_mode              = 1'b0;

    // Scoreboard debug orphan fatality threshold (0 = disabled)
    int unsigned max_orphans = 0;

    // Per-agent active/passive configuration knobs
    uvm_active_passive_enum master_active_passive[AXI_MAX_AGENTS];
    uvm_active_passive_enum slave_active_passive[AXI_MAX_AGENTS];

    // Per-agent pipelining & AXI3 W beat interleaving configuration knobs
    bit master_is_pipelined[AXI_MAX_AGENTS];
    bit master_enable_axi3_w_interleave[AXI_MAX_AGENTS];

    // Per-agent pipeline depth configuration knobs
    int unsigned master_max_pipeline_depth[AXI_MAX_AGENTS];
    int unsigned slave_max_pipeline_depth[AXI_MAX_AGENTS];

    // Reactive slave request FIFO sizing knob
    int unsigned slave_fifo_depth[AXI_MAX_AGENTS];

    // Per-agent pre/post drive delay callback configuration knobs
    bit master_enable_drive_delays[AXI_MAX_AGENTS];
    bit slave_enable_drive_delays[AXI_MAX_AGENTS];

    // Test execution & dynamic clock timing knobs
    realtime     clock_half_period       = AXI_CLOCK_HALF_PERIOD;
    bit          clock_overridden        = 1'b0;
    int unsigned reset_cycles            = AXI_RESET_CYCLES;
    bit          reset_cycles_overridden = 1'b0;
    realtime     drain_time              = 100ns;
    int unsigned drain_cycles            = 0;

    // Constructor
    function new(string name = "axi_test_config");
        super.new(name);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++) begin
            master_active_passive[i]       = UVM_ACTIVE;
            slave_active_passive[i]        = UVM_ACTIVE;
            master_is_pipelined[i]         = 1'b0;
            master_enable_axi3_w_interleave[i] = 1'b0;
            master_max_pipeline_depth[i]   = 1;
            slave_max_pipeline_depth[i]    = 1;
            slave_fifo_depth[i]            = 1;
            master_enable_drive_delays[i]  = 1'b1;
            slave_enable_drive_delays[i]   = 1'b1;
        end
    endfunction

    // Knobs accessors
    virtual function void set_num_agents(int unsigned n);
        if (n > AXI_MAX_AGENTS) begin
            `uvm_warning("CFG_CLAMP", $sformatf("Requested num_agents=%0d exceeds AXI_MAX_AGENTS=%0d; clamping to %0d", n, AXI_MAX_AGENTS, AXI_MAX_AGENTS))
            n = AXI_MAX_AGENTS;
        end
        if (n == 0) begin
            `uvm_warning("CFG_CLAMP", "Requested num_agents=0; clamping to minimum 1")
            n = 1;
        end
        num_agents = n;
    endfunction

    virtual function int unsigned get_num_agents();
        return num_agents;
    endfunction

    virtual function void set_version(axi_version_e v);
        protocol_version = v;
    endfunction

    virtual function axi_version_e get_version();
        return protocol_version;
    endfunction

    virtual function void set_master_active(int unsigned idx, uvm_active_passive_enum mode);
        if (idx < AXI_MAX_AGENTS)
            master_active_passive[idx] = mode;
    endfunction

    virtual function void set_slave_active(int unsigned idx, uvm_active_passive_enum mode);
        if (idx < AXI_MAX_AGENTS)
            slave_active_passive[idx] = mode;
    endfunction

    virtual function void set_all_masters_active(uvm_active_passive_enum mode);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++)
            master_active_passive[i] = mode;
    endfunction

    virtual function void set_all_slaves_active(uvm_active_passive_enum mode);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++)
            slave_active_passive[i] = mode;
    endfunction

    // Pipelining accessors
    virtual function void set_is_pipelined(int unsigned idx, bit val);
        if (idx < AXI_MAX_AGENTS) begin
            master_is_pipelined[idx] = val;
            if (val && slave_fifo_depth[idx] <= 1) begin
                slave_fifo_depth[idx] = 16;
            end else if (!val && slave_fifo_depth[idx] == 16)
                slave_fifo_depth[idx] = 1;
        end
    endfunction

    virtual function bit get_is_pipelined(int unsigned idx);
        if (idx < AXI_MAX_AGENTS)
            return master_is_pipelined[idx];
        return 1'b0;
    endfunction

    virtual function void set_drain_time(realtime t);
        drain_time   = t;
        drain_cycles = 0;
    endfunction

    virtual function realtime get_drain_time();
        return drain_time;
    endfunction

    virtual function void set_drain_cycles(int unsigned c);
        drain_cycles = c;
    endfunction

    virtual function int unsigned get_drain_cycles();
        return drain_cycles;
    endfunction

    // Dynamic clock & reset cycle accessors
    virtual function void set_clock_half_period(realtime hp);
        clock_half_period = hp;
        clock_overridden  = 1'b1;
    endfunction

    virtual function void set_clock_period(realtime p);
        clock_half_period = p * 0.5;
        clock_overridden  = 1'b1;
    endfunction

    virtual function void set_clock_freq_mhz(real mhz);
        if (mhz > 0.0) begin
            clock_half_period = (500.0 / mhz) * 1ns;
        end else
            clock_half_period = 0ns;
        clock_overridden = 1'b1;
    endfunction

    virtual function realtime get_clock_half_period();
        return clock_half_period;
    endfunction

    virtual function realtime get_clock_period();
        return 2.0 * clock_half_period;
    endfunction

    virtual function void set_reset_cycles(int unsigned c);
        reset_cycles            = c;
        reset_cycles_overridden = 1'b1;
    endfunction

    virtual function int unsigned get_reset_cycles();
        return reset_cycles;
    endfunction

    virtual function void set_all_masters_pipelined(bit val);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++) begin
            master_is_pipelined[i] = val;
            if (val && slave_fifo_depth[i] <= 1) begin
                slave_fifo_depth[i] = 16;
            end else if (!val && slave_fifo_depth[i] == 16)
                slave_fifo_depth[i] = 1;
        end
    endfunction

    // Drive delays callback accessors
    virtual function void set_master_drive_delays(int unsigned idx, bit val);
        if (idx < AXI_MAX_AGENTS)
            master_enable_drive_delays[idx] = val;
    endfunction

    virtual function bit get_master_drive_delays(int unsigned idx);
        if (idx < AXI_MAX_AGENTS)
            return master_enable_drive_delays[idx];
        return 1'b1;
    endfunction

    virtual function void set_all_masters_drive_delays(bit val);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++)
            master_enable_drive_delays[i] = val;
    endfunction

    virtual function void set_slave_drive_delays(int unsigned idx, bit val);
        if (idx < AXI_MAX_AGENTS)
            slave_enable_drive_delays[idx] = val;
    endfunction

    virtual function bit get_slave_drive_delays(int unsigned idx);
        if (idx < AXI_MAX_AGENTS)
            return slave_enable_drive_delays[idx];
        return 1'b1;
    endfunction

    virtual function void set_all_slaves_drive_delays(bit val);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++)
            slave_enable_drive_delays[i] = val;
    endfunction

    // Coverage knob accessors
    virtual function void set_has_coverage(bit val);
        has_coverage = val;
    endfunction

    virtual function bit get_has_coverage();
        return has_coverage;
    endfunction

    // Interface assertion check accessors
    virtual function void set_has_checks(bit val);
        has_checks = val;
    endfunction

    virtual function bit get_has_checks();
        return has_checks;
    endfunction

    // Scoreboard knob accessors
    virtual function void set_has_scoreboard(bit val);
        has_scoreboard = val;
    endfunction

    virtual function bit get_has_scoreboard();
        return has_scoreboard;
    endfunction

    // Reference model knob accessors
    virtual function void set_has_ref_model(bit val);
        has_ref_model = val;
    endfunction

    virtual function bit get_has_ref_model();
        return has_ref_model;
    endfunction

    // Master pipeline depth accessors
    virtual function void set_master_pipeline_depth(int unsigned idx, int unsigned depth);
        if (idx < AXI_MAX_AGENTS)
            master_max_pipeline_depth[idx] = (depth > 0) ? depth : 1;
    endfunction

    virtual function int unsigned get_master_pipeline_depth(int unsigned idx);
        if (idx < AXI_MAX_AGENTS)
            return (master_max_pipeline_depth[idx] > 0) ? master_max_pipeline_depth[idx] : 1;
        return 1;
    endfunction

    // Slave pipeline depth accessors
    virtual function void set_slave_pipeline_depth(int unsigned idx, int unsigned depth);
        if (idx < AXI_MAX_AGENTS)
            slave_max_pipeline_depth[idx] = (depth > 0) ? depth : 1;
    endfunction

    virtual function int unsigned get_slave_pipeline_depth(int unsigned idx);
        if (idx < AXI_MAX_AGENTS)
            return (slave_max_pipeline_depth[idx] > 0) ? slave_max_pipeline_depth[idx] : 1;
        return 1;
    endfunction

    // Slave FIFO depth accessors
    virtual function void set_slave_fifo_depth(int unsigned idx, int unsigned depth);
        if (idx < AXI_MAX_AGENTS)
            slave_fifo_depth[idx] = depth;
    endfunction

    virtual function void set_all_slave_fifo_depths(int unsigned depth);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++)
            slave_fifo_depth[i] = depth;
    endfunction

    virtual function void set_all_slave_pipeline_depths(int unsigned depth);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++)
            slave_max_pipeline_depth[i] = (depth > 0) ? depth : 1;
    endfunction

    virtual function int unsigned get_slave_fifo_depth(int unsigned idx);
        if (idx < AXI_MAX_AGENTS) begin
            if (slave_fifo_depth[idx] > 0)
                return slave_fifo_depth[idx];
            return master_is_pipelined[idx] ? 16 : 1;
        end
        return 1;
    endfunction

    // UVC enablement accessors
    virtual function void set_has_master_uvc(bit val);
        has_master_uvc = val;
    endfunction

    virtual function bit get_has_master_uvc();
        return has_master_uvc;
    endfunction

    virtual function void set_has_slave_uvc(bit val);
        has_slave_uvc = val;
    endfunction

    virtual function bit get_has_slave_uvc();
        return has_slave_uvc;
    endfunction

    // Reference model mode accessors
    virtual function void set_ref_mode(axi_ref_mode_e mode);
        ref_mode = mode;
    endfunction

    virtual function axi_ref_mode_e get_ref_mode();
        return ref_mode;
    endfunction

    // Orphan threshold accessors
    virtual function void set_max_orphans(int unsigned n);
        max_orphans = n;
    endfunction

    virtual function int unsigned get_max_orphans();
        return max_orphans;
    endfunction

    // Storage error-response prediction map accessors
    virtual function void set_enable_storage_err_map(bit val);
        enable_storage_err_map = val;
    endfunction

    virtual function bit get_enable_storage_err_map();
        return enable_storage_err_map;
    endfunction

    // Slave sequencer FIFO overflow fatality accessors
    virtual function void set_slave_fifo_overflow_fatal(bit val);
        slave_fifo_overflow_fatal = val;
    endfunction

    virtual function bit get_slave_fifo_overflow_fatal();
        return slave_fifo_overflow_fatal;
    endfunction

    virtual function void set_rtl_dut_mode(bit val);
        rtl_dut_mode = val;
    endfunction

    virtual function bit get_rtl_dut_mode();
        return rtl_dut_mode;
    endfunction

    // Master AXI3 W beat interleaving accessors
    virtual function void set_master_axi3_w_interleave(int unsigned idx, bit val);
        if (idx < AXI_MAX_AGENTS)
            master_enable_axi3_w_interleave[idx] = val;
    endfunction

    virtual function bit get_master_axi3_w_interleave(int unsigned idx);
        if (idx < AXI_MAX_AGENTS)
            return master_enable_axi3_w_interleave[idx];
        return 1'b0;
    endfunction

    virtual function void set_all_masters_axi3_w_interleave(bit val);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++)
            master_enable_axi3_w_interleave[i] = val;
    endfunction

endclass

`endif
