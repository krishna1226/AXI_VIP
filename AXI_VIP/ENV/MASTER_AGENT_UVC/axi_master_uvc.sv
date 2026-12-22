//------------------------------------------------------------------------------
// File        : axi_master_uvc.sv
// Component   : axi_master_uvc
// Package     : axi_master_pkg
// Role        : Master UVC Environment
// Author      : krishna.p
// Description : Hierarchical verification environment encapsulating multiple Master agents
//               directly configured via env_cfg without an intermediate UVC config.
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_UVC_SV
`define AXI_MASTER_UVC_SV

class axi_master_uvc extends uvm_env;
    `uvm_component_utils(axi_master_uvc)

    // Number of agents to instantiate (retrieved from env_cfg or plusargs)
    int unsigned num_agents = 1;

    // Component handles: dynamic array of master agents
    axi_master_agent_t master_agents[];

    // Convenience handle pointing to primary master agent (agent 0)
    axi_master_agent_t master_agent;

    // Constructor
    function new(string name = "axi_master_uvc", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Build phase
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        // Retrieve agent count from parent env_cfg if available
        void'(uvm_config_db#(int unsigned)::get(this, "", "num_agents", num_agents));

        if (num_agents > 0) begin
            master_agents = new[num_agents];

            for (int unsigned i = 0; i < num_agents; i++) begin
                string agent_name = $sformatf("master_agent_%0d", i);
                master_agents[i] = axi_master_agent_t::type_id::create(agent_name, this);
            end

            master_agent = master_agents[0];
        end
    endfunction

    // Reset callback convenience method for specific agent lane
    virtual function void add_reset_cb(int unsigned idx, axi_reset_cb cb);
        if (idx < master_agents.size() && master_agents[idx] != null)
            master_agents[idx].add_reset_cb(cb);
    endfunction

    // Drive delays callback convenience methods
    virtual function void set_enable_drive_delays(int unsigned idx, bit value);
        if (idx < master_agents.size() && master_agents[idx] != null)
            master_agents[idx].set_enable_drive_delays(value);
    endfunction

    virtual function bit get_enable_drive_delays(int unsigned idx);
        if (idx < master_agents.size() && master_agents[idx] != null)
            return master_agents[idx].get_enable_drive_delays();
        return 1'b0;
    endfunction

endclass

`endif
