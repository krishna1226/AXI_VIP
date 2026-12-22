//------------------------------------------------------------------------------
// File        : axi_master_only_iso_test.sv
// Component   : axi_master_only_iso_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 2.18 MASTER_ONLY UVC Isolation & ENV Knobs
// Author      : krishna.p
// Description : Configures has_slave_uvc=0, has_ref_model=0, has_scoreboard=0,
//               set_clock_period(), set_drain_cycles(), and set_reset_cycles()
//               via Template Method against a pin-level reactive slave BFM.
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_ONLY_ISO_TEST_SV
`define AXI_MASTER_ONLY_ISO_TEST_SV

class axi_master_only_iso_test extends axi_base_test;

    `uvm_component_utils(axi_master_only_iso_test)

    axi_master_only_iso_vseq miso_vseq;

    function new(string name = "axi_master_only_iso_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_master_only_iso_test
    // Description : Configures has_slave_uvc=0, has_ref_model=0,
    //               has_scoreboard=0, set_clock_period(), set_drain_cycles(),
    //               and set_reset_cycles() against a pin-level reactive slave
    //               BFM.
    // Switches    : set_has_master_uvc(1'b1), set_has_slave_uvc(1'b0),
    //               set_has_ref_model(1'b0), set_has_scoreboard(1'b0),
    //               set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 4),
    //               set_master_drive_delays(0, 1'b0),
    //               set_clock_period(10ns), set_drain_cycles(20),
    //               set_reset_cycles(6)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_has_master_uvc(1'b1);
        set_has_slave_uvc(1'b0);
        set_has_ref_model(1'b0);
        set_has_scoreboard(1'b0);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 4);
        set_master_drive_delays(0, 1'b0);
        set_clock_period(10ns);
        set_drain_cycles(20);
        set_reset_cycles(6);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_master_only_iso_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(miso_vseq, vseq)) begin
            axi_slave_vif_t sv;
            miso_vseq.target_version = test_cfg.get_version();
            if (get_master_config(0) != null)
                miso_vseq.m_vif = get_master_config(0).get_vif();
            if (!uvm_config_db#(axi_slave_vif_t)::get(null, "uvm_test_top.env_h.slave_uvc.slave_agent_0", "vif", sv)) begin
                `uvm_fatal("MISO_NOSVIF", "Could not find slave_agent_0 vif")
            end
            miso_vseq.s_vif = sv;
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (env_h == null || env_h.master_uvc == null || env_h.slave_uvc != null ||
            env_h.ref_model != null || env_h.scoreboard != null) begin
            `uvm_error("MISO218_TOPO", "MASTER_ONLY isolated topology mismatch")
        end
        if (test_cfg.get_clock_period() != 10ns || test_cfg.get_drain_cycles() != 20 || test_cfg.get_reset_cycles() != 6) begin
            `uvm_error("MISO218_CFG", "set_clock_period / set_drain_cycles / set_reset_cycles verification failed")
        end
        if (miso_vseq == null || miso_vseq.wr_tx_served < 4 || miso_vseq.rd_tx_served < 4 || !miso_vseq.data_verified) begin
            `uvm_error("MISO218_CHK", $sformatf("Expected 4 WR/RD served, got wr=%0d rd=%0d",
                                                (miso_vseq != null) ? miso_vseq.wr_tx_served : 0,
                                                (miso_vseq != null) ? miso_vseq.rd_tx_served : 0))
        end
    endfunction

endclass

`endif
