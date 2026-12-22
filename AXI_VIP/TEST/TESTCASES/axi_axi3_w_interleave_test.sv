//------------------------------------------------------------------------------
// File        : axi_axi3_w_interleave_test.sv
// Component   : axi_axi3_w_interleave_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.6 AXI3 WID Write Beat Interleaving Verification
// Author      : krishna.p
// Description : Enables AXI3 mode, master_pipelined=1 (depth=8), and
//               enable_axi3_w_interleave=1 in STORAGE mode to verify beat-level
//               WID multiplexing across concurrent write bursts and readback match.
//------------------------------------------------------------------------------

`ifndef AXI_AXI3_W_INTERLEAVE_TEST_SV
`define AXI_AXI3_W_INTERLEAVE_TEST_SV

class axi_axi3_w_interleave_test extends axi_base_test;

    `uvm_component_utils(axi_axi3_w_interleave_test)

    axi_axi3_w_interleave_vseq ilv_vseq;

    function new(string name = "axi_axi3_w_interleave_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    protected virtual function bit lock_protocol_version();
        return 1'b1;
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_axi3_w_interleave_test
    // Description : Enables AXI3 mode, master_pipelined=1 (depth=8), and
    //               enable_axi3_w_interleave=1 in STORAGE mode to verify
    //               beat-level WID multiplexing across concurrent write
    //               bursts and readback match.
    // Switches    : set_protocol_version(AXI3), set_ref_mode(STORAGE),
    //               set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 32),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0),
    //               set_master_axi3_w_interleave(0, 1'b1),
    //               set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_protocol_version(AXI3);
        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 16);
        set_slave_pipeline_depth(0, 16);
        set_slave_fifo_depth(0, 32);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_master_axi3_w_interleave(0, 1'b1);
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_axi3_w_interleave_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(ilv_vseq, vseq))
            if (get_master_config(0) != null) ilv_vseq.m_vif = get_master_config(0).get_vif();
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (ilv_vseq == null || ilv_vseq.w_beats_seen < 64 || ilv_vseq.wid_switch_before_wlast == 0 ||
            ilv_vseq.r_beats_seen < 64 || (!rtl_dut_mode && ilv_vseq.rid_switch_before_rlast == 0)) begin
            `uvm_error("ILV76_CHK_ERR", $sformatf(
                "Expected AXI3 WID%s beat interleaving did not occur: w_beats=%0d wid_sw=%0d r_beats=%0d rid_sw=%0d",
                rtl_dut_mode ? "" : "/RID",
                (ilv_vseq != null) ? ilv_vseq.w_beats_seen : 0,
                (ilv_vseq != null) ? ilv_vseq.wid_switch_before_wlast : 0,
                (ilv_vseq != null) ? ilv_vseq.r_beats_seen : 0,
                (ilv_vseq != null) ? ilv_vseq.rid_switch_before_rlast : 0))
        end
    endfunction

endclass

`endif
