//------------------------------------------------------------------------------
// File        : axi_env_config.sv
// Component   : axi_env_config
// Package     : axi_env_pkg
// Role        : Verification Environment Configuration
// Author      : krishna.p
// Description : Top-level environment configuration object encapsulating
//               component enablement, agent counts, and version settings (no UVC configs).
//------------------------------------------------------------------------------

`ifndef AXI_ENV_CONFIG_SV
`define AXI_ENV_CONFIG_SV

class axi_env_config extends uvm_object;
    `uvm_object_utils(axi_env_config)

    // Agent count knob (default 1, up to AXI_MAX_AGENTS)
    int unsigned num_agents = 1;

    // Component enable knobs
    bit has_master_uvc = 1'b1;
    bit has_slave_uvc  = 1'b1;
    bit has_scoreboard = 1'b1;
    bit has_ref_model  = 1'b1;

    // Protocol version knob defaulting to centralized define
    axi_version_e protocol_version = AXI_DEFAULT_VERSION;

    // Reference model mode knob
    axi_ref_mode_e ref_mode = DIRECT;

    // Scoreboard debug orphan fatality threshold (0 = disabled)
    int unsigned max_orphans = 0;

    // Independent STORAGE-mode non-OKAY error map & slave FIFO overflow fatality knobs
    bit enable_storage_err_map    = 1'b0;
    bit slave_fifo_overflow_fatal = 1'b0;
    bit rtl_dut_mode              = 1'b0;

    // Constructor
    function new(string name = "axi_env_config");
        super.new(name);
    endfunction

    // Agent count setter / getter
    virtual function void set_num_agents(int unsigned n);
        if (n > AXI_MAX_AGENTS) begin
            `uvm_warning("CFG_CLAMP", $sformatf("Requested num_agents=%0d exceeds AXI_MAX_AGENTS=%0d; clamping to %0d",
                                                n, AXI_MAX_AGENTS, AXI_MAX_AGENTS))
            n = AXI_MAX_AGENTS;
        end
        if (n == 0) begin
            `uvm_warning("CFG_CLAMP", "Requested num_agents=0 is invalid; clamping to 1")
            n = 1;
        end
        num_agents = n;
    endfunction

    virtual function int unsigned get_num_agents();
        return num_agents;
    endfunction

    // Protocol version setter / getter
    virtual function void set_version(axi_version_e v);
        protocol_version = v;
    endfunction

    virtual function axi_version_e get_version();
        return protocol_version;
    endfunction

    virtual function bit has_wid();
        return (protocol_version == AXI3);
    endfunction

    // Component enablement getters / setters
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

    virtual function void set_has_scoreboard(bit val);
        has_scoreboard = val;
    endfunction

    virtual function bit get_has_scoreboard();
        return has_scoreboard;
    endfunction

    virtual function void set_has_ref_model(bit val);
        has_ref_model = val;
    endfunction

    virtual function bit get_has_ref_model();
        return has_ref_model;
    endfunction

    virtual function void set_ref_mode(axi_ref_mode_e mode);
        ref_mode = mode;
    endfunction

    virtual function axi_ref_mode_e get_ref_mode();
        return ref_mode;
    endfunction

    virtual function void set_max_orphans(int unsigned n);
        max_orphans = n;
    endfunction

    virtual function int unsigned get_max_orphans();
        return max_orphans;
    endfunction

    virtual function void set_enable_storage_err_map(bit val);
        enable_storage_err_map = val;
    endfunction

    virtual function bit get_enable_storage_err_map();
        return enable_storage_err_map;
    endfunction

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

endclass
`endif
