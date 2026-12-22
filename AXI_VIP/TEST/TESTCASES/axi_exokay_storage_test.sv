//------------------------------------------------------------------------------
// File        : axi_exokay_storage_test.sv
// Component   : axi_exokay_storage_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 2.15 EXOKAY & STORAGE Response Prediction Verification
// Author      : krishna.p
// Description : Enables STORAGE mode with enable_storage_err_map=1 to verify
//               OKAY, EXOKAY, SLVERR, DECERR, and beat-cycling RRESP prediction,
//               is_error flag checking, and scoreboard matching.
//------------------------------------------------------------------------------

`ifndef AXI_EXOKAY_STORAGE_TEST_SV
`define AXI_EXOKAY_STORAGE_TEST_SV

class axi_exokay_storage_test extends axi_base_test;

    `uvm_component_utils(axi_exokay_storage_test)

    axi_exokay_storage_vseq e_vseq;

    function new(string name = "axi_exokay_storage_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_exokay_storage_test
    // Description : Enables STORAGE mode with enable_storage_err_map=1 to
    //               verify OKAY, EXOKAY, SLVERR, DECERR, and beat-cycling
    //               RRESP prediction, is_error flag checking, and scoreboard
    //               matching.
    // Switches    : set_ref_mode(STORAGE), set_enable_storage_err_map(1'b1),
    //               set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 8),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b0),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(300ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_ref_mode(STORAGE);
        set_enable_storage_err_map(1'b1);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 8);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b0);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(300ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_exokay_storage_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(e_vseq, vseq))
            e_vseq.target_version = test_cfg.get_version();
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (e_vseq == null || e_vseq.err_tx < 8 || e_vseq.slv_seq == null || e_vseq.slv_seq.exokay_cnt == 0) begin
            `uvm_error("EXO_CHK_ERR", "Expected EXOKAY/SLVERR/DECERR responses were not fully exercised")
        end
    endfunction

endclass

`endif
