//------------------------------------------------------------------------------
// File        : axi_seq_modes_and_strb_table_test.sv
// Component   : axi_seq_modes_and_strb_table_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 2.19 Base Seq Modes, Clamps, Hooks & Heterogeneity
// Author      : krishna.p
// Description : Configures heterogeneous 2-agent topology (lane 0 pipelined vs
//               lane 1 sequential+delays), +REF_MODE=DIRECT|STORAGE support,
//               and arms UVM_WARNING catcher for WRAP/FIXED/4KB clamp checks.
//------------------------------------------------------------------------------

`ifndef AXI_SEQ_MODES_AND_STRB_TABLE_TEST_SV
`define AXI_SEQ_MODES_AND_STRB_TABLE_TEST_SV

class axi_seq_modes_and_strb_table_test extends axi_base_test;

    `uvm_component_utils(axi_seq_modes_and_strb_table_test)

    axi_seq_modes_and_strb_table_vseq seq_vseq;
    axi_err_report_catcher            warn_catcher;
    axi_ref_mode_e                    sel_mode = STORAGE;

    function new(string name = "axi_seq_modes_and_strb_table_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_seq_modes_and_strb_table_test
    // Description : Configures heterogeneous 2-agent topology (lane 0
    //               pipelined vs lane 1 sequential+delays),
    //               +REF_MODE=DIRECT|STORAGE support, and arms UVM_WARNING
    //               catcher for WRAP/FIXED/4KB clamp checks.
    // Switches    : set_num_agents(2), set_ref_mode(sel_mode),
    //               set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0),
    //               set_master_pipelined(1, 1'b0),
    //               set_slave_fifo_depth(1, 8),
    //               set_master_drive_delays(1, 1'b1),
    //               set_slave_drive_delays(1, 1'b1), set_drain_time(500ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        string mode_str;
        if ($value$plusargs("REF_MODE=%s", mode_str)) begin
            if (mode_str == "DIRECT")      sel_mode = DIRECT;
            else if (mode_str == "STORAGE") sel_mode = STORAGE;
        end

        set_num_agents(2);
        set_ref_mode(sel_mode);

        // Heterogeneous lane 0: pipelined, zero delays
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);

        // Heterogeneous lane 1: non-pipelined, drive delays enabled, smaller FIFO
        set_master_pipelined(1, 1'b0);
        set_slave_fifo_depth(1, 8);
        set_master_drive_delays(1, 1'b1);
        set_slave_drive_delays(1, 1'b1);

        set_drain_time(500ns);
        super.build_phase(phase);

        warn_catcher = axi_err_report_catcher::type_id::create("warn_catcher");
        warn_catcher.arm_rule("clamp_wrap_seq",  UVM_WARNING);
        warn_catcher.arm_rule("clamp_fixed_seq", UVM_WARNING);
        warn_catcher.arm_rule("clamp_4kb_seq",   UVM_WARNING);
        uvm_report_cb::add(null, warn_catcher);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_seq_modes_and_strb_table_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(seq_vseq, vseq)) begin
            seq_vseq.target_version = test_cfg.get_version();
            seq_vseq.ref_mode       = sel_mode;
            if (get_master_config(0) != null)
                seq_vseq.m_vif0 = get_master_config(0).get_vif();
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (warn_catcher.get_count("clamp_wrap_seq") == 0 ||
            warn_catcher.get_count("clamp_fixed_seq") == 0 ||
            warn_catcher.get_count("clamp_4kb_seq") == 0) begin
            `uvm_error("SEQ219_CLAMP", $sformatf(
                "Missing expected clamp warnings: wrap=%0d fixed=%0d 4kb=%0d",
                warn_catcher.get_count("clamp_wrap_seq"),
                warn_catcher.get_count("clamp_fixed_seq"),
                warn_catcher.get_count("clamp_4kb_seq")))
        end
        if (seq_vseq == null || seq_vseq.pairs_done < 10 ||
            seq_vseq.slv_hook_seq[0] == null || seq_vseq.slv_hook_seq[1] == null ||
            seq_vseq.slv_hook_seq[0].wr_hook_calls == 0 || seq_vseq.slv_hook_seq[0].rd_hook_calls == 0 ||
            seq_vseq.slv_hook_seq[1].wr_hook_calls == 0 || seq_vseq.slv_hook_seq[1].rd_hook_calls == 0) begin
            `uvm_error("SEQ219_HOOK", "Missing expected slave storage hook calls or pairs on heterogeneous lanes")
        end
        warn_catcher.disarm_rule("clamp_wrap_seq");
        warn_catcher.disarm_rule("clamp_fixed_seq");
        warn_catcher.disarm_rule("clamp_4kb_seq");
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (warn_catcher != null)
            uvm_report_cb::delete(null, warn_catcher);
    endfunction

endclass

`endif
