//------------------------------------------------------------------------------
// File        : axi_slave_fifo_overflow_test.sv
// Component   : axi_slave_fifo_overflow_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 5.9 Slave Sequencer FIFO Overflow Fatality
// Author      : krishna.p
// Description : Enables slave_fifo_overflow_fatal=1 with depth=1 and verifies
//               SLV_FIFO_OVF UVM_FATAL fires on pending_wr_fifo and pending_rd_fifo
//               saturation without spurious overflow alerts on pending_req_fifo.
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_FIFO_OVERFLOW_TEST_SV
`define AXI_SLAVE_FIFO_OVERFLOW_TEST_SV

class axi_slave_fifo_overflow_test extends axi_base_test;

    `uvm_component_utils(axi_slave_fifo_overflow_test)

    axi_err_report_catcher       err_catcher;
    axi_slave_fifo_overflow_vseq fovf_vseq;

    function new(string name = "axi_slave_fifo_overflow_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_slave_fifo_overflow_test
    // Description : Enables slave_fifo_overflow_fatal=1 with depth=1 and
    //               verifies SLV_FIFO_OVF UVM_FATAL fires on pending_wr_fifo
    //               and pending_rd_fifo saturation without spurious overflow
    //               alerts on pending_req_fifo.
    // Switches    : set_slave_fifo_depth(0, 1),
    //               set_slave_fifo_overflow_fatal(1'b1),
    //               set_ref_mode(DIRECT), set_drain_time(200ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        set_slave_fifo_depth(0, 1);
        set_slave_fifo_overflow_fatal(1'b1);
        set_ref_mode(DIRECT);
        set_drain_time(200ns);
        super.build_phase(phase);

        err_catcher = axi_err_report_catcher::type_id::create("err_catcher");
        err_catcher.arm_rule("SLV_FIFO_OVF", UVM_FATAL);
        uvm_report_cb::add(null, err_catcher);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_slave_fifo_overflow_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        if ($cast(fovf_vseq, vseq)) begin
            fovf_vseq.target_version = test_cfg.get_version();
            fovf_vseq.err_catcher    = err_catcher;
        end
    endfunction

    virtual function void check_phase(uvm_phase phase);
        int unsigned fatal_cnt;
        super.check_phase(phase);

        fatal_cnt = err_catcher.get_count("SLV_FIFO_OVF");
        if (fatal_cnt != 2 || fovf_vseq == null || fovf_vseq.ovf_cnt_seen != 2) begin
            `uvm_error("FOVF_CHK_ERR", $sformatf(
                "Expected exactly 2 SLV_FIFO_OVF fatals (WR+RD), got caught=%0d cnt=%0d",
                fatal_cnt, (fovf_vseq != null) ? fovf_vseq.ovf_cnt_seen : 0))
        end
        if (!err_catcher.has_message_matching("SLV_FIFO_OVF", "pending_wr_fifo") ||
            !err_catcher.has_message_matching("SLV_FIFO_OVF", "pending_rd_fifo")) begin
            `uvm_error("FOVF_CHK_ERR", "Missing expected WR or RD FIFO overflow diagnostic message")
        end
        err_catcher.disarm_rule("SLV_FIFO_OVF");
    endfunction

    virtual function void extract_phase(uvm_phase phase);
        super.extract_phase(phase);
        if (err_catcher != null)
            uvm_report_cb::delete(null, err_catcher);
    endfunction

endclass

`endif
