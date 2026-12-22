//------------------------------------------------------------------------------
// File        : axi_env.sv
// Component   : axi_env
// Package     : axi_env_pkg
// Role        : Verification Environment
// Author      : krishna.p
// Description : Top-level verification environment assembling multi-agent Master & Slave
//               UVCs, Virtual Sequencer, Reference Model, and Scoreboard.
//------------------------------------------------------------------------------

`ifndef AXI_ENV_SV
`define AXI_ENV_SV

class axi_env extends uvm_env;

    `uvm_component_utils(axi_env)

    // Environment configuration handle
    axi_env_config cfg;

    // Component handles
    axi_master_uvc        master_uvc;
    axi_slave_uvc         slave_uvc;
    axi_ref_model         ref_model;
    axi_scoreboard        scoreboard;
    axi_virtual_sequencer v_sequencer;

    // Snapshot fields sampled via built-in cg_axi_env_cfg.sample()
    protected int unsigned   s_n_agents;
    protected axi_ref_mode_e s_r_mode;
    protected bit            s_has_mst;
    protected bit            s_has_slv;
    protected bit            s_has_ref;
    protected bit            s_has_scb;
    protected int unsigned   s_max_orph;
    protected bit            s_err_map_en;
    protected bit            s_ovf_fatal_en;
    protected bit            s_raw_def_hit;
    protected bit            s_partial_hit;
    protected bit            s_fifo_ovf_hit;

    // Environment-level Configuration & Telemetry Covergroup
    covergroup cg_axi_env_cfg;
        option.per_instance         = 1;
        type_option.merge_instances = 1;
        option.detect_overlap       = 1;

        cp_num_agents: coverpoint s_n_agents {
            bins one_agent    = {1};
            bins two_agents   = {2};
            bins three_agents = {3};
            bins four_agents  = {4};
        }

        cp_ref_mode: coverpoint s_r_mode {
            bins direct  = {DIRECT};
            bins storage = {STORAGE};
        }

        cp_has_master_uvc: coverpoint s_has_mst { bins off = {1'b0}; bins on = {1'b1}; }
        cp_has_slave_uvc:  coverpoint s_has_slv { bins off = {1'b0}; bins on = {1'b1}; }
        cp_has_ref_model:  coverpoint s_has_ref { bins off = {1'b0}; bins on = {1'b1}; }
        cp_has_scoreboard: coverpoint s_has_scb { bins off = {1'b0}; bins on = {1'b1}; }

        cp_max_orphans: coverpoint s_max_orph {
            bins disabled = {0};
            bins armed    = {[1:$]};
        }

        cp_storage_err_map: coverpoint s_err_map_en { bins off = {1'b0}; bins on = {1'b1}; }

        cp_fifo_ovf_fatal: coverpoint s_ovf_fatal_en { bins off = {1'b0}; bins on = {1'b1}; }

        // Tracks whether STORAGE-mode read deferral fired on a RAW hazard
        cp_raw_deferral_hit: coverpoint s_raw_def_hit { bins not_hit = {1'b0}; bins hit = {1'b1}; }

        // Tracks whether reset-truncated bursts hit the partial-drop filter
        cp_partial_drop_hit: coverpoint s_partial_hit { bins not_hit = {1'b0}; bins hit = {1'b1}; }

        cp_fifo_overflow_hit: coverpoint s_fifo_ovf_hit { bins not_hit = {1'b0}; bins hit = {1'b1}; }
    endgroup

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
        cg_axi_env_cfg = new();
        cg_axi_env_cfg.set_inst_name({get_full_name(), ".cg_axi_env_cfg"});
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        if (!uvm_config_db#(axi_env_config)::get(this, "", "cfg", cfg)) begin
            `uvm_info("NOCFG", "No env_config found in uvm_config_db; creating default instance", UVM_MEDIUM)
            cfg = axi_env_config::type_id::create("cfg");
        end

        if (cfg.has_master_uvc) begin
            uvm_config_db#(int unsigned)::set(this, "master_uvc*", "num_agents", cfg.num_agents);
            master_uvc = axi_master_uvc::type_id::create("master_uvc", this);
        end

        if (cfg.has_slave_uvc) begin
            uvm_config_db#(int unsigned)::set(this, "slave_uvc*", "num_agents", cfg.num_agents);
            slave_uvc  = axi_slave_uvc::type_id::create("slave_uvc", this);
        end

        if (cfg.has_ref_model)
            ref_model  = axi_ref_model::type_id::create("ref_model", this);

        if (cfg.has_scoreboard)
            scoreboard = axi_scoreboard::type_id::create("scoreboard", this);

        v_sequencer = axi_virtual_sequencer::type_id::create("v_sequencer", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        // Connecting active sub-sequencers to virtual sequencer
        if (v_sequencer != null) begin
            v_sequencer.num_agents   = cfg.num_agents;
            v_sequencer.rtl_dut_mode = cfg.rtl_dut_mode;
            for (int unsigned i = 0; i < cfg.num_agents; i++) begin
                if (cfg.has_master_uvc && master_uvc != null && i < master_uvc.master_agents.size()) begin
                    if (master_uvc.master_agents[i] != null)
                        v_sequencer.master_sqr[i] = master_uvc.master_agents[i].sequencer;
                end
                if (cfg.has_slave_uvc && slave_uvc != null && i < slave_uvc.slave_agents.size()) begin
                    if (slave_uvc.slave_agents[i] != null)
                        v_sequencer.slave_sqr[i] = slave_uvc.slave_agents[i].sequencer;
                end
            end
        end

        // Assigning virtual interface to Reference Model for direct reset sensing (with slave VIF fallback)
        if (cfg.has_master_uvc && master_uvc != null && master_uvc.master_agents.size() > 0 && master_uvc.master_agents[0] != null) begin
            axi_master_vif_t env_vif;
            env_vif = master_uvc.master_agents[0].get_vif();
            if (ref_model != null)
                ref_model.set_vif(env_vif);
        end else if (cfg.has_slave_uvc && slave_uvc != null && slave_uvc.slave_agents.size() > 0 && slave_uvc.slave_agents[0] != null) begin
            axi_slave_vif_t slv_env_vif;
            slv_env_vif = slave_uvc.slave_agents[0].get_vif();
            if (ref_model != null)
                ref_model.set_slave_vif(slv_env_vif);
        end

        // Dynamic monitor-to-subscriber dataflow connections
        if (cfg.has_slave_uvc && cfg.has_ref_model && slave_uvc != null && ref_model != null) begin
            for (int unsigned i = 0; i < cfg.num_agents && i < slave_uvc.slave_agents.size() && i < ref_model.slave_sub.size(); i++) begin
                if (slave_uvc.slave_agents[i] != null && slave_uvc.slave_agents[i].monitor != null) begin
                    slave_uvc.slave_agents[i].monitor.mon_port.connect(ref_model.slave_sub[i].analysis_export);
                    if (i < ref_model.slave_req_sub.size() && ref_model.slave_req_sub[i] != null)
                        slave_uvc.slave_agents[i].monitor.req_port.connect(ref_model.slave_req_sub[i].analysis_export);
                    if (i < ref_model.slave_aw_sub.size() && ref_model.slave_aw_sub[i] != null)
                        slave_uvc.slave_agents[i].monitor.aw_port.connect(ref_model.slave_aw_sub[i].analysis_export);
                end
            end
        end

        if (cfg.has_ref_model && cfg.has_scoreboard && ref_model != null && scoreboard != null) begin
            for (int unsigned i = 0; i < cfg.num_agents && i < ref_model.exp_port.size() && i < scoreboard.ref_sub.size(); i++)
                ref_model.exp_port[i].connect(scoreboard.ref_sub[i].analysis_export);
        end

        if (cfg.has_master_uvc && cfg.has_scoreboard && master_uvc != null && scoreboard != null) begin
            for (int unsigned i = 0; i < cfg.num_agents && i < master_uvc.master_agents.size() && i < scoreboard.master_sub.size(); i++) begin
                if (master_uvc.master_agents[i] != null && master_uvc.master_agents[i].monitor != null)
                    master_uvc.master_agents[i].monitor.mon_port.connect(scoreboard.master_sub[i].analysis_export);
            end
        end
    endfunction

    // Report phase: sample environment configuration & lifetime hazard/drop/overflow telemetry
    virtual function void report_phase(uvm_phase phase);
        bit raw_hit;
        bit partial_hit;
        bit ovf_hit;
        super.report_phase(phase);

        raw_hit     = (ref_model != null && ref_model.get_raw_deferral_count() > 0);
        partial_hit = ((ref_model  != null && ref_model.get_total_partial_drops()  > 0) ||
                       (scoreboard != null && scoreboard.get_total_partial_drops() > 0));
        ovf_hit     = 1'b0;
        if (slave_uvc != null) begin
            for (int unsigned i = 0; i < slave_uvc.slave_agents.size(); i++) begin
                if (slave_uvc.slave_agents[i] != null && slave_uvc.slave_agents[i].sequencer != null) begin
                    if (slave_uvc.slave_agents[i].sequencer.get_fifo_overflow_count() > 0)
                        ovf_hit = 1'b1;
                end
            end
        end

        if (cfg != null) begin
            s_n_agents     = cfg.get_num_agents();
            s_r_mode       = cfg.get_ref_mode();
            s_has_mst      = cfg.get_has_master_uvc();
            s_has_slv      = cfg.get_has_slave_uvc();
            s_has_ref      = cfg.get_has_ref_model();
            s_has_scb      = cfg.get_has_scoreboard();
            s_max_orph     = cfg.get_max_orphans();
            s_err_map_en   = cfg.get_enable_storage_err_map();
            s_ovf_fatal_en = cfg.get_slave_fifo_overflow_fatal();
            s_raw_def_hit  = raw_hit;
            s_partial_hit  = partial_hit;
            s_fifo_ovf_hit = ovf_hit;
            cg_axi_env_cfg.sample();
            `uvm_info("ENV_COV_REPORT", $sformatf(
                "%s | EnvCfg=%.2f%% (agents=%0d ref=%s raw_hit=%0b partial_hit=%0b ovf_hit=%0b)",
                get_full_name(), cg_axi_env_cfg.get_inst_coverage(),
                cfg.get_num_agents(), cfg.get_ref_mode().name(),
                raw_hit, partial_hit, ovf_hit), UVM_LOW)
        end
    endfunction

endclass

`endif
