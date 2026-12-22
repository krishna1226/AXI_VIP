//------------------------------------------------------------------------------
// File        : axi_slave_agent.sv
// Component   : axi_slave_agent
// Package     : axi_slave_pkg
// Role        : Slave Component
// Author      : krishna.p
// Description : Agent container component assembling sequencer, driver, monitor, and coverage
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_AGENT_SV
`define AXI_SLAVE_AGENT_SV


class axi_slave_agent #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_agent;

    // Configuration handle
    axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH) agent_config;

    // Component handles
    axi_slave_monitor#(ADDR_WIDTH, DATA_WIDTH) monitor;
    axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH) driver;
    axi_slave_sequencer#(ADDR_WIDTH, DATA_WIDTH) sequencer;

    // Coverage component handle
    axi_slave_coverage#(ADDR_WIDTH, DATA_WIDTH) coverage;

    `uvm_component_param_utils(axi_slave_agent#(ADDR_WIDTH, DATA_WIDTH))

    // Constructor
    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Build phase
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        // Attempt to get agent_config from uvm_config_db; create default instance if not found
        if(!uvm_config_db#(axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH))::get(this, "", "agent_config", agent_config)) begin
            `uvm_info("NOCFG", $sformatf("Configuration object 'agent_config' not found in uvm_config_db for %s; creating default instance", get_full_name()), UVM_MEDIUM)
            agent_config = axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("agent_config");
        end

        if(agent_config.get_vif() == null) begin
            virtual axi_slave_if#(ADDR_WIDTH, DATA_WIDTH) vif_handle;
            if(uvm_config_db#(virtual axi_slave_if#(ADDR_WIDTH, DATA_WIDTH))::get(this, "", "vif", vif_handle))
                agent_config.set_vif(vif_handle);
            else begin
                `uvm_fatal("NOVIF", $sformatf("Virtual interface handle is null in '%0s.agent_config' and not found in uvm_config_db.", get_full_name()))
            end
        end

        monitor = axi_slave_monitor#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("monitor", this);
        monitor.agent_config = agent_config;
        if(agent_config.get_has_coverage()) begin
            coverage = axi_slave_coverage#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("coverage", this);
            coverage.agent_config = agent_config;
        end

        if(agent_config.get_active_passive() == UVM_ACTIVE) begin
            driver    = axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("driver", this);
            driver.agent_config = agent_config;
            sequencer = axi_slave_sequencer#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("sequencer", this);
            sequencer.agent_config = agent_config;
            sequencer.set_fifo_depth(agent_config.get_slave_fifo_depth());
        end
    endfunction

    // Connect phase
    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        if(coverage != null)
            monitor.mon_port.connect(coverage.analysis_export);

        // Synchronize interface assertion check knob and protocol version with agent configuration
        if(agent_config != null && agent_config.get_vif() != null) begin
            agent_config.get_vif().has_checks       = agent_config.get_has_checks();
            agent_config.get_vif().protocol_version = agent_config.get_version();
            `uvm_info("SVA_STATUS", $sformatf("Lane %s: SVA assertions ENABLED (has_checks=%0d, version=%s)",
                      get_name(), agent_config.get_has_checks(), agent_config.get_version().name()), UVM_LOW)
        end

        if(agent_config.get_active_passive() == UVM_ACTIVE) begin
            driver.seq_item_port.connect(sequencer.seq_item_export);
            // Connect monitor's early request port to slave sequencer for reactive sequences
            monitor.req_port.connect(sequencer.req_imp);
            monitor.aw_port.connect(sequencer.aw_imp);
        end
    endfunction
    // Virtual interface query
    virtual function virtual axi_slave_if#(ADDR_WIDTH, DATA_WIDTH) get_vif();
        if (agent_config != null) return agent_config.get_vif();
        return null;
    endfunction

    // Reset callback convenience methods
    virtual function void add_reset_cb(axi_reset_cb cb);
        if (cb == null) return;
        if (driver != null)
            uvm_callbacks#(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb)::add(driver, cb);
        if (cb.get_active_drive_enabled() && agent_config != null && agent_config.get_vif() != null) begin
            fork
                cb.start_slave_monitor(agent_config.get_vif());
            join_none
        end
    endfunction

    virtual function void delete_reset_cb(axi_reset_cb cb);
        if (cb == null) return;
        if (driver != null)
            uvm_callbacks#(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb)::delete(driver, cb);
    endfunction

    // Drive delay configuration passthroughs
    virtual function bit get_enable_drive_delays();
        if(agent_config != null)
            return agent_config.get_enable_drive_delays();
        return 1'b1;
    endfunction

    virtual function void set_enable_drive_delays(bit value);
        if(agent_config != null)
            agent_config.set_enable_drive_delays(value);
    endfunction

endclass

`endif
