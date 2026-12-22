//------------------------------------------------------------------------------
// File        : axi_base_test.sv
// Component   : axi_base_test
// Package     : axi_test_pkg
// Role        : Verification Base Test
// Author      : krishna.p
// Description : Base test managing 3-tier configuration hierarchy (test_config,
//               env_config, agent_configs) via uvm_config_db, and initiating
//               the multi-agent sanity virtual sequence.
//------------------------------------------------------------------------------

`ifndef AXI_BASE_TEST_SV
`define AXI_BASE_TEST_SV

class axi_base_test extends uvm_test;

    // Configuration handles
    axi_test_config           test_cfg;
    axi_env_config            env_cfg;
    axi_master_agent_config_t m_cfgs[AXI_MAX_AGENTS];
    axi_slave_agent_config_t  s_cfgs[AXI_MAX_AGENTS];

    // Environment handle
    axi_env                   env_h;

    `uvm_component_utils(axi_base_test)

    // Configurable drain time defaulting to centralized define
    realtime drain_time = AXI_DRAIN_TIME;

    // RTL DUT passive-slave + STORAGE mode flag (+RTL_DUT_MODE=1)
    bit rtl_dut_mode = 1'b0;

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Helper ensuring test_cfg is allocated before pre-super knob access
    protected function void ensure_test_cfg();
        if (test_cfg == null) begin
            if (!uvm_config_db#(axi_test_config)::get(this, "", "test_cfg", test_cfg))
                test_cfg = axi_test_config::type_id::create("test_cfg");
        end
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_drain_time(realtime t)
    // Description : Configures simulation drain time waited before dropping objection.
    // Default     : AXI_DRAIN_TIME (300ns)
    // Values      : Any valid realtime value (e.g. 100ns, 500ns, 1us).
    // Outcome     : Set higher for long burst latencies or complex slave responder delays;
    //               set lower to minimize idle simulation wall-clock time.
    // Example     : set_drain_time(500ns);
    //--------------------------------------------------------------------------
    virtual function void set_drain_time(realtime t);
        ensure_test_cfg();
        drain_time = t;
        test_cfg.set_drain_time(t);
    endfunction

    // Switch : set_drain_cycles / set_clock_half_period / set_clock_period / set_clock_freq_mhz / set_reset_cycles
    virtual function void set_drain_cycles(int unsigned cycles);
        ensure_test_cfg();
        test_cfg.set_drain_cycles(cycles);
    endfunction

    virtual function void set_clock_half_period(realtime hp);
        ensure_test_cfg();
        test_cfg.set_clock_half_period(hp);
    endfunction

    virtual function void set_clock_period(realtime p);
        ensure_test_cfg();
        test_cfg.set_clock_period(p);
    endfunction

    virtual function void set_clock_freq_mhz(real mhz);
        ensure_test_cfg();
        test_cfg.set_clock_freq_mhz(mhz);
    endfunction

    virtual function void set_reset_cycles(int unsigned cycles);
        ensure_test_cfg();
        test_cfg.set_reset_cycles(cycles);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_protocol_version(axi_version_e v)
    // Description : Selects AXI3 vs AXI4 protocol rules across environment and agents.
    // Default     : AXI_DEFAULT_VERSION (AXI4)
    // Values      : 
    //   AXI3 -> WID signal active on write data channel; burst length capped at 16.
    //   AXI4 -> WID signal omitted; INCR burst length allowed up to 256.
    // Outcome     : Switch to AXI3 when testing legacy AXI3 interconnects or bridges;
    //               keep AXI4 for modern AMBA 4 AXI designs.
    // Example     : set_protocol_version(AXI3);
    //--------------------------------------------------------------------------
    virtual function void set_protocol_version(axi_version_e v);
        ensure_test_cfg();
        test_cfg.set_version(v);
        if (env_cfg != null) env_cfg.set_version(v);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (m_cfgs[i] != null) m_cfgs[i].set_version(v);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (s_cfgs[i] != null) s_cfgs[i].set_version(v);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_has_coverage(bit val)
    // Description : Controls functional coverage collector instantiation in agents.
    // Default     : 1'b1 (Coverage enabled)
    // Values      : 
    //   1'b1 -> Master and slave coverage monitors instantiated and sample transactions.
    //   1'b0 -> Coverage collectors omitted, saving simulation memory and CPU cycles.
    // Outcome     : Set to 1'b0 during performance stress tests or fast regressions;
    //               keep 1'b1 for coverage closure runs.
    // Example     : set_has_coverage(1'b0);
    //--------------------------------------------------------------------------
    virtual function void set_has_coverage(bit val);
        ensure_test_cfg();
        test_cfg.set_has_coverage(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (m_cfgs[i] != null) m_cfgs[i].set_has_coverage(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (s_cfgs[i] != null) s_cfgs[i].set_has_coverage(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_has_checks(bit val)
    // Description : Enables or disables protocol assertion checks on interface vif.
    // Default     : 1'b1 (Assertions enabled)
    // Values      : 
    //   1'b1 -> Interface assertion checkers monitor protocol rules (handshakes, 4KB boundaries).
    //   1'b0 -> Assertions suppressed on virtual interfaces.
    // Outcome     : Set to 1'b0 when writing error-injection testcases with intentionally
    //               illegal transaction attributes; keep 1'b1 for all compliant testing.
    // Example     : set_has_checks(1'b0);
    //--------------------------------------------------------------------------
    virtual function void set_has_checks(bit val);
        ensure_test_cfg();
        test_cfg.set_has_checks(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (m_cfgs[i] != null) m_cfgs[i].set_has_checks(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (s_cfgs[i] != null) s_cfgs[i].set_has_checks(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_has_scoreboard(bit val)
    // Description : Controls scoreboard instantiation in the environment.
    // Default     : 1'b1 (Scoreboard enabled)
    // Values      : 
    //   1'b1 -> axi_scoreboard instantiated; verifies data integrity against reference model.
    //   1'b0 -> axi_scoreboard omitted from environment.
    // Outcome     : Set to 1'b0 when using external DUT scoreboards or running standalone VIP checks.
    // Example     : set_has_scoreboard(1'b0);
    //--------------------------------------------------------------------------
    virtual function void set_has_scoreboard(bit val);
        ensure_test_cfg();
        test_cfg.set_has_scoreboard(val);
        if (env_cfg != null) env_cfg.set_has_scoreboard(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_has_ref_model(bit val)
    // Description : Controls reference model instantiation in the environment.
    // Default     : 1'b1 (Reference model enabled)
    // Values      : 
    //   1'b1 -> axi_ref_model instantiated; maintains golden memory state.
    //   1'b0 -> axi_ref_model omitted from environment.
    // Outcome     : Set to 1'b0 for custom check environments without golden memory prediction.
    // Example     : set_has_ref_model(1'b0);
    //--------------------------------------------------------------------------
    virtual function void set_has_ref_model(bit val);
        ensure_test_cfg();
        test_cfg.set_has_ref_model(val);
        if (env_cfg != null) env_cfg.set_has_ref_model(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_master_active(idx, mode) / set_all_masters_active(mode)
    // Description : Sets master agent active (stimulus) or passive (monitor-only).
    // Default     : UVM_ACTIVE
    // Values      : 
    //   UVM_ACTIVE  -> Instantiates master driver and sequencer to generate bus stimulus.
    //   UVM_PASSIVE -> Instantiates only master monitor (passive snooping).
    // Outcome     : Set to UVM_PASSIVE when connecting to a real RTL master core.
    // Example     : set_master_active(0, UVM_PASSIVE);
    //--------------------------------------------------------------------------
    virtual function void set_master_active(int unsigned idx, uvm_active_passive_enum mode);
        ensure_test_cfg();
        test_cfg.set_master_active(idx, mode);
        if (idx < test_cfg.num_agents && m_cfgs[idx] != null)
            m_cfgs[idx].set_active_passive(mode);
    endfunction

    virtual function void set_all_masters_active(uvm_active_passive_enum mode);
        ensure_test_cfg();
        test_cfg.set_all_masters_active(mode);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (m_cfgs[i] != null) m_cfgs[i].set_active_passive(mode);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_slave_active(idx, mode) / set_all_slaves_active(mode)
    // Description : Sets slave agent active (autonomous responder) or passive.
    // Default     : UVM_ACTIVE
    // Values      : 
    //   UVM_ACTIVE  -> Instantiates slave driver to autonomously accept and respond to requests.
    //   UVM_PASSIVE -> Instantiates only slave monitor (passive snooping on slave port).
    // Outcome     : Set to UVM_PASSIVE when real RTL memory/slave is connected to the bus.
    // Example     : set_slave_active(0, UVM_PASSIVE);
    //--------------------------------------------------------------------------
    virtual function void set_slave_active(int unsigned idx, uvm_active_passive_enum mode);
        ensure_test_cfg();
        test_cfg.set_slave_active(idx, mode);
        if (idx < test_cfg.num_agents && s_cfgs[idx] != null)
            s_cfgs[idx].set_active_passive(mode);
    endfunction

    virtual function void set_all_slaves_active(uvm_active_passive_enum mode);
        ensure_test_cfg();
        test_cfg.set_all_slaves_active(mode);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (s_cfgs[i] != null) s_cfgs[i].set_active_passive(mode);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_master_pipelined(agent_idx, val) / set_all_masters_pipelined(val)
    // Description : Toggles master driver pipelined concurrent vs sequential blocking mode.
    // Default     : 1'b0 (Sequential blocking mode)
    // Values      : 
    //   1'b0 -> Sequential: driver blocks until complete burst response (B or R) completes.
    //   1'b1 -> Pipelined: driver launches AW/W/AR phases concurrently without waiting.
    // Outcome     : Set to 1'b1 for bus throughput maximization, interleaving, and pipeline stress;
    //               keep 1'b0 for straightforward ordered transaction tests.
    // Example     : set_master_pipelined(0, 1'b1);
    //--------------------------------------------------------------------------
    virtual function void set_master_pipelined(int unsigned agent_idx, bit val);
        ensure_test_cfg();
        test_cfg.set_is_pipelined(agent_idx, val);
        if (agent_idx < test_cfg.num_agents && m_cfgs[agent_idx] != null)
            m_cfgs[agent_idx].set_is_pipelined(val);
    endfunction

    virtual function void set_all_masters_pipelined(bit val);
        ensure_test_cfg();
        test_cfg.set_all_masters_pipelined(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (m_cfgs[i] != null) m_cfgs[i].set_is_pipelined(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_master_pipeline_depth(agent_idx, depth)
    // Description : Limits maximum in-flight concurrent transactions when pipelined.
    // Default     : 1
    // Values      : Any positive integer (e.g. 2, 4, 8, 16).
    // Outcome     : Bounds driver queue depth to prevent buffer overrun on slow slaves.
    // Example     : set_master_pipeline_depth(0, 4);
    //--------------------------------------------------------------------------
    virtual function void set_master_pipeline_depth(int unsigned agent_idx, int unsigned depth);
        ensure_test_cfg();
        test_cfg.set_master_pipeline_depth(agent_idx, depth);
        if (agent_idx < test_cfg.num_agents && m_cfgs[agent_idx] != null)
            m_cfgs[agent_idx].set_max_pipeline_depth(depth);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_slave_fifo_depth(agent_idx, depth)
    // Description : Sets reactive request buffer capacity inside slave sequencer.
    // Default     : 0 (Unbounded request queue)
    // Values      : 0 for unbounded; > 0 to impose backpressure threshold.
    // Outcome     : Use non-zero depth to test slave request queue saturation handling.
    // Example     : set_slave_fifo_depth(0, 8);
    //--------------------------------------------------------------------------
    virtual function void set_slave_fifo_depth(int unsigned agent_idx, int unsigned depth);
        ensure_test_cfg();
        test_cfg.set_slave_fifo_depth(agent_idx, depth);
        if (agent_idx < test_cfg.num_agents && s_cfgs[agent_idx] != null)
            s_cfgs[agent_idx].set_slave_fifo_depth(depth);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_master_drive_delays(agent_idx, val) / set_all_masters_drive_delays(val)
    // Description : Toggles pre-drive and post-drive cycle delays in master driver.
    // Default     : 1'b1 (Delays enabled)
    // Values      : 
    //   1'b1 -> Master inserts randomized cycle delays before/between transfer phases.
    //   1'b0 -> Master drives back-to-back with zero idle cycles (maximum bus pressure).
    // Outcome     : Set to 1'b0 for peak bandwidth and stress testing; 1'b1 for realistic timing.
    // Example     : set_master_drive_delays(0, 1'b0);
    //--------------------------------------------------------------------------
    virtual function void set_master_drive_delays(int unsigned agent_idx, bit val);
        ensure_test_cfg();
        test_cfg.set_master_drive_delays(agent_idx, val);
        if (agent_idx < test_cfg.num_agents && m_cfgs[agent_idx] != null)
            m_cfgs[agent_idx].set_enable_drive_delays(val);
    endfunction

    virtual function void set_all_masters_drive_delays(bit val);
        ensure_test_cfg();
        test_cfg.set_all_masters_drive_delays(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (m_cfgs[i] != null) m_cfgs[i].set_enable_drive_delays(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_slave_drive_delays(agent_idx, val) / set_all_slaves_drive_delays(val)
    // Description : Toggles ready handshake wait states and response latencies in slave.
    // Default     : 1'b1 (Delays enabled)
    // Values      : 
    //   1'b1 -> Slave inserts random wait states on ready and response channels.
    //   1'b0 -> Zero-wait-state auto-accept: ready signals asserted immediately, 0 delay.
    // Outcome     : Set to 1'b0 for zero-latency ideal slave testing; 1'b1 to verify master
    //               stability under heavy slave backpressure.
    // Example     : set_slave_drive_delays(0, 1'b0);
    //--------------------------------------------------------------------------
    virtual function void set_slave_drive_delays(int unsigned agent_idx, bit val);
        ensure_test_cfg();
        test_cfg.set_slave_drive_delays(agent_idx, val);
        if (agent_idx < test_cfg.num_agents && s_cfgs[agent_idx] != null)
            s_cfgs[agent_idx].set_enable_drive_delays(val);
    endfunction

    virtual function void set_all_slaves_drive_delays(bit val);
        ensure_test_cfg();
        test_cfg.set_all_slaves_drive_delays(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (s_cfgs[i] != null) s_cfgs[i].set_enable_drive_delays(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_num_agents(int unsigned n)
    // Description : Configures number of active master and slave agent lanes.
    // Default     : 1 (up to AXI_MAX_AGENTS)
    // Values      : 1 .. 4
    // Outcome     : Scales interface generation loops and virtual sequencer arrays;
    //               must be called before super.build_phase().
    // Example     : set_num_agents(2);
    //--------------------------------------------------------------------------
    virtual function void set_num_agents(int unsigned n);
        ensure_test_cfg();
        test_cfg.set_num_agents(n);
        if (env_cfg != null) env_cfg.set_num_agents(n);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_ref_mode(axi_ref_mode_e mode)
    // Description : Selects reference model operational prediction mode.
    // Default     : DIRECT
    // Values      : 
    //   DIRECT  -> Pass-through prediction from slave monitor transfers.
    //   STORAGE -> Independent golden associative memory prediction.
    // Outcome     : Set to STORAGE when verifying complex storage models or
    //               running standalone tests without physical slave memory.
    // Example     : set_ref_mode(STORAGE);
    //--------------------------------------------------------------------------
    virtual function void set_ref_mode(axi_ref_mode_e mode);
        ensure_test_cfg();
        test_cfg.set_ref_mode(mode);
        if (env_cfg != null) env_cfg.set_ref_mode(mode);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_max_orphans(int unsigned n)
    // Description : Sets debug fatality threshold for scoreboard orphan accumulation.
    // Default     : 0 (disabled)
    // Values      : 0 to disable; > 0 to fatal out when uncompared items reach n.
    // Outcome     : Early debug abort to dump bounded orphan tables on stuck tests.
    // Example     : set_max_orphans(10);
    //--------------------------------------------------------------------------
    virtual function void set_max_orphans(int unsigned n);
        ensure_test_cfg();
        test_cfg.set_max_orphans(n);
        if (env_cfg != null) env_cfg.set_max_orphans(n);
    endfunction

    // Switch : set_enable_storage_err_map / set_slave_fifo_overflow_fatal / AXI3 W interleaving
    virtual function void set_enable_storage_err_map(bit val);
        ensure_test_cfg();
        test_cfg.set_enable_storage_err_map(val);
        if (env_cfg != null) env_cfg.set_enable_storage_err_map(val);
    endfunction

    virtual function void set_slave_fifo_overflow_fatal(bit val);
        ensure_test_cfg();
        test_cfg.set_slave_fifo_overflow_fatal(val);
        if (env_cfg != null) env_cfg.set_slave_fifo_overflow_fatal(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (s_cfgs[i] != null) s_cfgs[i].set_fifo_overflow_fatal(val);
    endfunction

    virtual function void set_master_axi3_w_interleave(int unsigned agent_idx, bit val);
        ensure_test_cfg();
        test_cfg.set_master_axi3_w_interleave(agent_idx, val);
        if (agent_idx < test_cfg.num_agents && m_cfgs[agent_idx] != null)
            m_cfgs[agent_idx].set_enable_axi3_w_interleave(val);
    endfunction

    virtual function void set_all_masters_axi3_w_interleave(bit val);
        ensure_test_cfg();
        test_cfg.set_all_masters_axi3_w_interleave(val);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (m_cfgs[i] != null) m_cfgs[i].set_enable_axi3_w_interleave(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_has_master_uvc(bit val)
    // Description : Controls instantiation of master UVC container in environment.
    // Default     : 1'b1 (Master UVC enabled)
    // Values      : 1'b1 to build master UVC; 1'b0 to omit.
    // Outcome     : Set to 1'b0 when testbench interfaces exclusively with external masters.
    // Example     : set_has_master_uvc(1'b0);
    //--------------------------------------------------------------------------
    virtual function void set_has_master_uvc(bit val);
        ensure_test_cfg();
        test_cfg.set_has_master_uvc(val);
        if (env_cfg != null) env_cfg.set_has_master_uvc(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_has_slave_uvc(bit val)
    // Description : Controls instantiation of slave UVC container in environment.
    // Default     : 1'b1 (Slave UVC enabled)
    // Values      : 1'b1 to build slave UVC; 1'b0 to omit.
    // Outcome     : Set to 1'b0 when testbench interfaces exclusively with external RTL slaves.
    // Example     : set_has_slave_uvc(1'b0);
    //--------------------------------------------------------------------------
    virtual function void set_has_slave_uvc(bit val);
        ensure_test_cfg();
        test_cfg.set_has_slave_uvc(val);
        if (env_cfg != null) env_cfg.set_has_slave_uvc(val);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_slave_pipeline_depth(agent_idx, depth)
    // Description : Configures maximum in-flight pipeline depth for specific slave agent.
    // Default     : 1 (16 when pipelined)
    // Values      : Any positive integer.
    // Outcome     : Regulates slave response concurrency limits.
    // Example     : set_slave_pipeline_depth(0, 8);
    //--------------------------------------------------------------------------
    virtual function void set_slave_pipeline_depth(int unsigned agent_idx, int unsigned depth);
        ensure_test_cfg();
        test_cfg.set_slave_pipeline_depth(agent_idx, depth);
        if (agent_idx < test_cfg.num_agents && s_cfgs[agent_idx] != null)
            s_cfgs[agent_idx].set_max_pipeline_depth(depth);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_all_slave_fifo_depths(int unsigned depth)
    // Description : Broadcasts reactive request FIFO depth across all active slave agents.
    // Default     : 1 (16 when pipelined)
    // Values      : Any positive integer (e.g. 4, 8, 16, 32).
    // Outcome     : Tests uniform slave request buffer backpressure handling.
    // Example     : set_all_slave_fifo_depths(16);
    //--------------------------------------------------------------------------
    virtual function void set_all_slave_fifo_depths(int unsigned depth);
        ensure_test_cfg();
        test_cfg.set_all_slave_fifo_depths(depth);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (s_cfgs[i] != null) s_cfgs[i].set_slave_fifo_depth(depth);
    endfunction

    //--------------------------------------------------------------------------
    // Switch      : set_all_slave_pipeline_depths(int unsigned depth)
    // Description : Broadcasts maximum in-flight pipeline depth across all slave agents.
    // Default     : 1 (16 when pipelined)
    // Values      : Any positive integer.
    // Outcome     : Regulates concurrent in-flight capacity uniformly across all slaves.
    // Example     : set_all_slave_pipeline_depths(8);
    //--------------------------------------------------------------------------
    virtual function void set_all_slave_pipeline_depths(int unsigned depth);
        ensure_test_cfg();
        test_cfg.set_all_slave_pipeline_depths(depth);
        for (int unsigned i = 0; i < test_cfg.num_agents; i++)
            if (s_cfgs[i] != null) s_cfgs[i].set_max_pipeline_depth(depth);
    endfunction

    //--------------------------------------------------------------------------
    // Direct Post-Super Config Accessors for Test Writers
    // Description : Retrieve direct object handles to env or agent configurations
    //               after super.build_phase(phase) to modify properties directly.
    // Example     : get_master_config(0).set_max_pipeline_depth(4);
    //--------------------------------------------------------------------------
    virtual function axi_env_config get_env_config();
        return env_cfg;
    endfunction

    virtual function axi_master_agent_config_t get_master_config(int unsigned idx = 0);
        if (idx < test_cfg.num_agents)
            return m_cfgs[idx];
        `uvm_error("CFG", $sformatf("get_master_config: index %0d out of bounds (num_agents=%0d)", idx, test_cfg.num_agents))
        return null;
    endfunction

    virtual function axi_slave_agent_config_t get_slave_config(int unsigned idx = 0);
        if (idx < test_cfg.num_agents)
            return s_cfgs[idx];
        `uvm_error("CFG", $sformatf("get_slave_config: index %0d out of bounds (num_agents=%0d)", idx, test_cfg.num_agents))
        return null;
    endfunction

    virtual function axi_virtual_sequencer get_v_sequencer();
        return (env_h != null) ? env_h.v_sequencer : null;
    endfunction

    // Reset callback convenience registration for test writers
    virtual function void add_master_reset_cb(int unsigned agent_idx, axi_reset_cb cb);
        if (env_h != null && env_h.master_uvc != null)
            env_h.master_uvc.add_reset_cb(agent_idx, cb);
    endfunction

    virtual function void add_slave_reset_cb(int unsigned agent_idx, axi_reset_cb cb);
        if (env_h != null && env_h.slave_uvc != null)
            env_h.slave_uvc.add_reset_cb(agent_idx, cb);
    endfunction

    // Hook allowing AXI3-only verification tests to lock protocol_version against +AXI_VERSION overrides
    protected virtual function bit lock_protocol_version();
        return 1'b0;
    endfunction

    // build phase: manages 3-tier configuration hierarchy and propagates all knobs
    virtual function void build_phase(uvm_phase phase);
        string ver_str;
        int unsigned n_a;
        axi_version_e ver = AXI_DEFAULT_VERSION;

        super.build_phase(phase);

        // Retrieve test_config from config_db or create default
        ensure_test_cfg();

        // Parse runtime plusargs into test_cfg (strictly limited to version and topology counts)
        if ($value$plusargs("AXI_VERSION=%s", ver_str)) begin
            if (lock_protocol_version()) begin
                `uvm_info("CFG", $sformatf("Protocol locked to %s by testcase; ignoring +AXI_VERSION=%s",
                                           test_cfg.get_version().name(), ver_str), UVM_LOW)
            end else begin
                if (ver_str == "AXI3") begin
                    ver = AXI3;
                    `uvm_info("CFG", "Selected protocol version: AXI3 (WID enabled)", UVM_LOW)
                end else if (ver_str == "AXI4") begin
                    ver = AXI4;
                    `uvm_info("CFG", "Selected protocol version: AXI4 (WID omitted)", UVM_LOW)
                end else begin
                    `uvm_warning("CFG", $sformatf("Unknown AXI_VERSION '%s', defaulting to %s", ver_str, ver.name()))
                end
                test_cfg.set_version(ver);
            end
        end

        if ($value$plusargs("NUM_AGENTS=%0d", n_a)) begin
            `uvm_info("CFG", $sformatf("Setting num_agents to %0d from plusarg", n_a), UVM_LOW)
            test_cfg.set_num_agents(n_a);
        end

        // RTL DUT Mode: force STORAGE reference model and UVM_PASSIVE slave monitors across all lanes
        begin
            int rtl_mode_arg = 0;
            if ($value$plusargs("RTL_DUT_MODE=%0d", rtl_mode_arg)) begin
                rtl_dut_mode = (rtl_mode_arg != 0);
            end else if ($test$plusargs("RTL_DUT_MODE"))
                rtl_dut_mode = 1'b1;
            if (rtl_dut_mode) begin
                `uvm_info("RTL_DUT", "RTL_DUT_MODE=1 active: forcing ref_mode=STORAGE and all slave agents UVM_PASSIVE", UVM_LOW)
                test_cfg.set_rtl_dut_mode(1'b1);
                test_cfg.set_ref_mode(STORAGE);
                test_cfg.set_all_slaves_active(UVM_PASSIVE);
            end
        end

        // Resolve dynamic clock, reset, drain, and watchdog timing (CLI > Testcase > Default)
        begin
            real             cli_val;
            int unsigned     cli_cyc;
            longint unsigned cli_to_ps;
            realtime         eff_period;
            string           clk_src;

            clk_src = test_cfg.clock_overridden ? "TESTCASE" : "DEFAULT";
            if ($value$plusargs("CLK_HALF_PERIOD_NS=%f", cli_val)) begin
                test_cfg.set_clock_half_period(cli_val * 1ns);
                clk_src = "CLI(+CLK_HALF_PERIOD_NS)";
            end else if ($value$plusargs("CLK_PERIOD_NS=%f", cli_val)) begin
                test_cfg.set_clock_period(cli_val * 1ns);
                clk_src = "CLI(+CLK_PERIOD_NS)";
            end else if ($value$plusargs("CLK_FREQ_MHZ=%f", cli_val)) begin
                test_cfg.set_clock_freq_mhz(cli_val);
                clk_src = "CLI(+CLK_FREQ_MHZ)";
            end

            if (test_cfg.get_clock_half_period() < 0.005ns) begin
                `uvm_fatal("CLK_CFG_ERR", $sformatf(
                    "Invalid clock half-period %0t from %s (must be >= 5ps for 1ps clocking-block skew)",
                    test_cfg.get_clock_half_period(), clk_src))
            end

            if ($value$plusargs("RESET_CYCLES=%0d", cli_cyc)) begin
                if (cli_cyc == 0) begin
                    `uvm_fatal("CLK_CFG_ERR", "Invalid +RESET_CYCLES=0 (must be >= 1 clock cycle)")
                end
                test_cfg.set_reset_cycles(cli_cyc);
            end else if (test_cfg.get_reset_cycles() == 0) begin
                `uvm_fatal("CLK_CFG_ERR", "Invalid testcase reset_cycles=0 (must be >= 1 clock cycle)")
            end

            eff_period = test_cfg.get_clock_period();
            if ($value$plusargs("DRAIN_NS=%f", cli_val)) begin
                if (cli_val <= 0.0) begin
                    `uvm_fatal("CLK_CFG_ERR", "Invalid +DRAIN_NS <= 0")
                end
                drain_time = cli_val * 1ns;
            end else if ($value$plusargs("DRAIN_CYCLES=%0d", cli_cyc)) begin
                if (cli_cyc == 0) cli_cyc = 1;
                test_cfg.set_drain_cycles(cli_cyc);
                drain_time = cli_cyc * eff_period;
            end else if (test_cfg.get_drain_cycles() > 0) begin
                drain_time = test_cfg.get_drain_cycles() * eff_period;
            end else begin
                drain_time = (test_cfg.drain_time / AXI_BASE_CLOCK_PERIOD) * eff_period;
                if (drain_time < eff_period) drain_time = eff_period;
            end

            if ($value$plusargs("UVM_TIMEOUT=%d", cli_to_ps) && (cli_to_ps == 64'd1000000000) && (eff_period > AXI_BASE_CLOCK_PERIOD)) begin
                // mtiUvm uvm_pkg uses 1ps timeunit; scale cli_to_ps directly in ps
                time scaled_to = time'(real'(cli_to_ps) * (eff_period / AXI_BASE_CLOCK_PERIOD));
                uvm_top.set_timeout(scaled_to, 1);
            end

            axi_defines_pkg::rt_clk_half_period = test_cfg.get_clock_half_period();
            axi_defines_pkg::rt_reset_cycles    = test_cfg.get_reset_cycles();

            `uvm_info("TIMING_CFG", $sformatf(
                "Clock=%0.3f MHz (period=%0t, half=%0t, src=%s) | Reset=%0d cycles | Drain=%0t",
                1000.0 / (real'(eff_period) / real'(1ns)),
                eff_period, axi_defines_pkg::rt_clk_half_period, clk_src,
                axi_defines_pkg::rt_reset_cycles, drain_time), UVM_LOW)
        end

        // Create environment configuration from test_cfg and register via uvm_config_db
        env_cfg = axi_env_config::type_id::create("env_cfg");
        env_cfg.set_num_agents(test_cfg.num_agents);
        env_cfg.set_version(test_cfg.protocol_version);
        env_cfg.has_master_uvc = test_cfg.has_master_uvc;
        env_cfg.has_slave_uvc  = test_cfg.has_slave_uvc;
        env_cfg.has_scoreboard = test_cfg.has_scoreboard;
        env_cfg.has_ref_model  = test_cfg.has_ref_model;
        env_cfg.set_ref_mode(test_cfg.ref_mode);
        env_cfg.set_enable_storage_err_map(test_cfg.enable_storage_err_map);
        env_cfg.set_slave_fifo_overflow_fatal(test_cfg.slave_fifo_overflow_fatal);
        env_cfg.set_rtl_dut_mode(test_cfg.rtl_dut_mode);
        env_cfg.set_max_orphans(test_cfg.max_orphans);
        uvm_config_db#(axi_env_config)::set(this, "*env_h*", "cfg", env_cfg);

        // Create and register agent_config for each master agent directly via config_db
        for (int unsigned i = 0; i < test_cfg.num_agents; i++) begin
            string agent_name = $sformatf("master_agent_%0d", i);
            axi_master_agent_config_t m_cfg = axi_master_agent_config_t::type_id::create($sformatf("m_cfg_%0d", i));
            m_cfg.set_active_passive(test_cfg.master_active_passive[i]);
            m_cfg.set_version(test_cfg.protocol_version);
            m_cfg.set_has_coverage(test_cfg.has_coverage);
            m_cfg.set_has_checks(test_cfg.has_checks);
            m_cfg.set_is_pipelined(test_cfg.get_is_pipelined(i));
            m_cfg.set_max_pipeline_depth(test_cfg.get_master_pipeline_depth(i));
            m_cfg.set_enable_drive_delays(test_cfg.get_master_drive_delays(i));
            m_cfg.set_enable_axi3_w_interleave(test_cfg.get_master_axi3_w_interleave(i));
            m_cfgs[i] = m_cfg;
            uvm_config_db#(axi_master_agent_config_t)::set(this, $sformatf("*%s*", agent_name), "agent_config", m_cfg);
        end

        // Create and register agent_config for each slave agent directly via config_db
        for (int unsigned i = 0; i < test_cfg.num_agents; i++) begin
            string agent_name = $sformatf("slave_agent_%0d", i);
            axi_slave_agent_config_t s_cfg = axi_slave_agent_config_t::type_id::create($sformatf("s_cfg_%0d", i));
            s_cfg.set_active_passive(test_cfg.slave_active_passive[i]);
            s_cfg.set_version(test_cfg.protocol_version);
            s_cfg.set_has_coverage(test_cfg.has_coverage);
            s_cfg.set_has_checks(test_cfg.has_checks);
            s_cfg.set_is_pipelined(test_cfg.get_is_pipelined(i));
            s_cfg.set_max_pipeline_depth(test_cfg.get_slave_pipeline_depth(i));
            s_cfg.set_enable_drive_delays(test_cfg.get_slave_drive_delays(i));
            s_cfg.set_slave_fifo_depth(test_cfg.get_slave_fifo_depth(i));
            s_cfg.set_fifo_overflow_fatal(test_cfg.slave_fifo_overflow_fatal);
            s_cfgs[i] = s_cfg;
            uvm_config_db#(axi_slave_agent_config_t)::set(this, $sformatf("*%s*", agent_name), "agent_config", s_cfg);
        end

        // Create environment component
        env_h = axi_env::type_id::create("env_h", this);
    endfunction

    // end of elaboration phase
    virtual function void end_of_elaboration_phase(uvm_phase phase);
        super.end_of_elaboration_phase(phase);
        uvm_top.print_topology();
    endfunction

    // start of simulation phase: release tb_top clock and reset generators at t=0
    virtual function void start_of_simulation_phase(uvm_phase phase);
        super.start_of_simulation_phase(phase);
        if (!axi_defines_pkg::tb_timing_ready) begin
            axi_defines_pkg::tb_timing_ready = 1'b1;
            -> axi_defines_pkg::tb_timing_ready_ev;
        end
    endfunction

    // Factory hook for child tests (returns specific dedicated virtual sequence)
    virtual function axi_virtual_base_seq create_vseq();
        return null;
    endfunction

    // Optional configuration hook for child tests before sequence randomization
    virtual function void configure_vseq(axi_virtual_base_seq vseq);
    endfunction

    // run phase: Template Method with Strict Auto-Objection
    virtual task run_phase(uvm_phase phase);
        axi_virtual_base_seq vseq;
        super.run_phase(phase);

        vseq = create_vseq();
        if (vseq != null) begin
            phase.raise_objection(this);
            configure_vseq(vseq);
            if (!vseq.randomize()) begin
                `uvm_fatal("RNDERR", $sformatf("Randomization failed for %s", vseq.get_type_name()))
            end
            `uvm_info(get_name(), $sformatf("Starting virtual sequence %s on v_sequencer (drain_time=%0t)",
                                            vseq.get_type_name(), drain_time), UVM_LOW)
            vseq.start(env_h.v_sequencer);
            #(drain_time);
            phase.drop_objection(this);
        end else begin
            phase.raise_objection(this);
            `uvm_info("BASE_TEST", "Base test run_phase waiting for drain time...", UVM_LOW)
            #(drain_time);
            phase.drop_objection(this);
        end
    endtask

endclass

`endif
