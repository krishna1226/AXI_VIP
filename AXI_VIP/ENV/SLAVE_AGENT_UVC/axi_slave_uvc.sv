//------------------------------------------------------------------------------
// File        : axi_slave_uvc.sv
// Component   : axi_slave_uvc
// Package     : axi_slave_pkg
// Role        : Slave UVC Environment
// Author      : krishna.p
// Description : Hierarchical verification environment encapsulating multiple Slave agents
//               directly configured via env_cfg without an intermediate UVC config.
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_UVC_SV
`define AXI_SLAVE_UVC_SV

class axi_slave_uvc extends uvm_env;
    `uvm_component_utils(axi_slave_uvc)

    // Number of agents to instantiate (retrieved from env_cfg or plusargs)
    int unsigned num_agents = 1;

    // Component handles: dynamic array of slave agents
    axi_slave_agent_t slave_agents[];

    // Convenience handle pointing to primary slave agent (agent 0)
    axi_slave_agent_t slave_agent;

    // Constructor
    function new(string name = "axi_slave_uvc", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Build phase
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        // Retrieve agent count from parent env_cfg if available
        void'(uvm_config_db#(int unsigned)::get(this, "", "num_agents", num_agents));

        if (num_agents > 0) begin
            slave_agents = new[num_agents];

            for (int unsigned i = 0; i < num_agents; i++) begin
                string agent_name = $sformatf("slave_agent_%0d", i);
                slave_agents[i] = axi_slave_agent_t::type_id::create(agent_name, this);
            end

            slave_agent = slave_agents[0];
        end
    endfunction

    // Reset callback convenience method for specific agent lane
    virtual function void add_reset_cb(int unsigned idx, axi_reset_cb cb);
        if (idx < slave_agents.size() && slave_agents[idx] != null)
            slave_agents[idx].add_reset_cb(cb);
    endfunction

    // Drive delays callback convenience methods
    virtual function void set_enable_drive_delays(int unsigned idx, bit value);
        if (idx < slave_agents.size() && slave_agents[idx] != null)
            slave_agents[idx].set_enable_drive_delays(value);
    endfunction

    virtual function bit get_enable_drive_delays(int unsigned idx);
        if (idx < slave_agents.size() && slave_agents[idx] != null)
            return slave_agents[idx].get_enable_drive_delays();
        return 1'b0;
    endfunction

endclass

`endif
