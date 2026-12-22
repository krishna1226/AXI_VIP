//------------------------------------------------------------------------------
// File        : axi_master_agent_config.sv
// Component   : axi_master_agent_config
// Package     : axi_master_pkg
// Role        : Master Component
// Author      : krishna.p
// Description : Agent configuration container enclosing knobs, virtual interface, and reset events
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_AGENT_CONFIG_SV
`define AXI_MASTER_AGENT_CONFIG_SV


class axi_master_agent_config #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_object;

    // Virtual interface handle
    protected virtual axi_master_if#(ADDR_WIDTH, DATA_WIDTH) vif;

    // Configuration Knobs & Operating Modes
    protected uvm_active_passive_enum active_passive;      // UVM_ACTIVE (stimulus) vs UVM_PASSIVE (monitor-only)
    protected bit                     has_coverage;        // Enable functional coverage collector component
    protected bit                     has_checks;          // Enable interface and protocol assertion checks
    protected bit                     is_pipelined;        // Pipelined concurrent mode (1) vs sequential blocking (0)
    protected int unsigned            max_pipeline_depth;  // Maximum allowed concurrent in-flight transactions
    protected bit                     enable_drive_delays; // Enable (1) or bypass (0) pre/post-drive delay cycles
    protected bit                     enable_axi3_w_interleave; // Enable beat-by-beat AXI3 WID write interleaving

    // Protocol Version Knob (AXI3 has WID, AXI4 omits WID)
    rand axi_version_e                protocol_version;

    `uvm_object_param_utils(axi_master_agent_config#(ADDR_WIDTH, DATA_WIDTH))

    // Constructor
    function new(string name = "");
        super.new(name);

        active_passive           = UVM_ACTIVE;
        has_coverage             = 1;
        has_checks               = 1;
        is_pipelined             = 0;
        max_pipeline_depth       = 1;
        enable_drive_delays      = 1;
        enable_axi3_w_interleave = 0;
        protocol_version         = AXI_DEFAULT_VERSION;
    endfunction

    // Protocol version accessors
    virtual function void set_version(axi_version_e v);
        protocol_version = v;
    endfunction

    virtual function axi_version_e get_version();
        return protocol_version;
    endfunction

    virtual function bit has_wid();
        return (protocol_version == AXI3);
    endfunction

    // Virtual interface accessors
    virtual function virtual axi_master_if#(ADDR_WIDTH, DATA_WIDTH) get_vif();
        return vif;
    endfunction

    virtual function void set_vif(virtual axi_master_if#(ADDR_WIDTH, DATA_WIDTH) value, bit allow_override = 0);
        if(value == null) begin
            `uvm_fatal("NULL_VIF", "Attempting to set a null virtual interface")
        end

        if(vif != null && !allow_override) begin
            `uvm_fatal("VIF_OVERRIDE", "VIF already set. Use allow_override=1 to reassign.")
        end

        vif = value;
    endfunction

    // Operating mode accessors (active/passive)
    virtual function uvm_active_passive_enum get_active_passive();
        return active_passive;
    endfunction

    virtual function void set_active_passive(uvm_active_passive_enum value);
        active_passive = value;
    endfunction

    // Coverage knob accessors
    virtual function bit get_has_coverage();
        return has_coverage;
    endfunction

    virtual function void set_has_coverage(bit value);
        has_coverage = value;
    endfunction

    // Protocol assertion check accessors
    virtual function bit get_has_checks();
        return has_checks;
    endfunction

    virtual function void set_has_checks(bit value);
        has_checks = value;
    endfunction

    // Pipeline execution accessors
    virtual function bit get_is_pipelined();
        return is_pipelined;
    endfunction

    virtual function void set_is_pipelined(bit value);
        is_pipelined = value;
    endfunction

    virtual function int unsigned get_max_pipeline_depth();
        if(!is_pipelined)
            return 1;
        return (max_pipeline_depth > 0) ? max_pipeline_depth : 1;
    endfunction

    virtual function void set_max_pipeline_depth(int unsigned value);
        if(!is_pipelined) begin
            `uvm_info("CFG", "max_pipeline_depth is configured but will remain inactive until is_pipelined is set to 1.", UVM_MEDIUM)
        end
        max_pipeline_depth = (value > 0) ? value : 1;
    endfunction

    // Inter-transfer delay bypass accessors
    virtual function bit get_enable_drive_delays();
        return enable_drive_delays;
    endfunction

    virtual function void set_enable_drive_delays(bit value);
        enable_drive_delays = value;
    endfunction

    // AXI3 W beat interleaving accessors
    virtual function bit get_enable_axi3_w_interleave();
        return enable_axi3_w_interleave;
    endfunction

    virtual function void set_enable_axi3_w_interleave(bit value);
        enable_axi3_w_interleave = value;
    endfunction
endclass

`endif
