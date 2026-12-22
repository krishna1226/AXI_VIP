//------------------------------------------------------------------------------
// File        : axi_uvc_isolation_cfg_test.sv
// Component   : axi_uvc_isolation_cfg_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 2.17 SLAVE_ONLY 3-Agent Isolation & slv_vif Reset
// Author      : krishna.p
// Description : Configures has_master_uvc=0 and NUM_AGENTS=3 via Template
//               Method to verify isolated slave UVC topology, ref_model slv_vif
//               reset fallback (Bug #2), and 3-lane scoreboard comparison.
//------------------------------------------------------------------------------

`ifndef AXI_UVC_ISOLATION_CFG_TEST_SV
`define AXI_UVC_ISOLATION_CFG_TEST_SV

class axi_uvc_isolation_cfg_test extends axi_base_test;

    `uvm_component_utils(axi_uvc_isolation_cfg_test)

    axi_uvc_isolation_cfg_vseq iso_vseq;

    function new(string name = "axi_uvc_isolation_cfg_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_uvc_isolation_cfg_test
    // Description : Configures has_master_uvc=0 and NUM_AGENTS=3 to verify
    //               isolated slave UVC topology, ref_model slv_vif reset
    //               fallback, and 3-lane scoreboard comparison.
    // Switches    : set_num_agents(3), set_has_master_uvc(1'b0),
    //               set_has_slave_uvc(1'b1), set_has_ref_model(1'b1),
    //               set_has_scoreboard(1'b1), set_ref_mode(STORAGE),
    //               set_slave_fifo_depth(i, 16),
    //               set_slave_drive_delays(i, 1'b0), set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_num_agents(3);
        set_has_master_uvc(1'b0);
        set_has_slave_uvc(1'b1);
        set_has_ref_model(1'b1);
        set_has_scoreboard(1'b1);
        set_ref_mode(STORAGE);
        for (int unsigned i = 0; i < 3; i++) begin
            set_slave_fifo_depth(i, 16);
            set_slave_drive_delays(i, 1'b0);
        end
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_uvc_isolation_cfg_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(iso_vseq, vseq)) begin
            iso_vseq.target_version = test_cfg.get_version();
            if (env_h != null) begin
                iso_vseq.scb_h = env_h.scoreboard;
                iso_vseq.ref_h = env_h.ref_model;
            end
            for (int unsigned i = 0; i < 3; i++) begin
                axi_master_vif_t mv;
                if (!uvm_config_db#(axi_master_vif_t)::get(null, $sformatf("uvm_test_top.env_h.master_uvc.master_agent_%0d", i), "vif", mv)) begin
                    `uvm_fatal("ISO_NOVIF", $sformatf("Could not find master_agent_%0d vif", i))
                end
                iso_vseq.m_vif[i] = mv;
                if (get_slave_config(i) != null)
                    iso_vseq.s_vif[i] = get_slave_config(i).get_vif();
            end
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (env_h == null || env_h.master_uvc != null || env_h.slave_uvc == null ||
            env_h.slave_uvc.slave_agents.size() != 3 || env_h.ref_model == null || env_h.scoreboard == null) begin
            `uvm_error("ISO217_TOPO", "SLAVE_ONLY 3-agent topology mismatch")
        end
        if (env_h != null && env_h.ref_model != null && get_slave_config(0) != null) begin
            if (env_h.ref_model.slv_vif != get_slave_config(0).get_vif()) begin
                `uvm_error("ISO217_SLVVIF", "ref_model.slv_vif fallback not bound to slave_agents[0] vif")
            end
        end
        if (iso_vseq == null || iso_vseq.pairs_completed < 6 || !iso_vseq.post_reset_zero_verified) begin
            `uvm_error("ISO217_CHK", "Expected 3-lane isolation traffic or slv_vif reset wipe failed")
        end
    endfunction

endclass

`endif
