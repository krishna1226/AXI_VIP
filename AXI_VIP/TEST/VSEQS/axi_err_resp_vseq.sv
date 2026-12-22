//------------------------------------------------------------------------------
// File        : axi_err_resp_vseq.sv
// Component   : axi_err_resp_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.1 Slave Error Response Verification
// Author      : krishna.p
// Description : Virtual sequence running axi_err_resp_slave_seq alongside
//               axi_err_resp_seq in DIRECT mode to validate BRESP/RRESP
//               SLVERR & DECERR propagation across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_ERR_RESP_VSEQ_SV
`define AXI_ERR_RESP_VSEQ_SV

class axi_err_resp_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_err_resp_vseq)

    axi_version_e target_version = AXI4;

    function new(string name = "axi_err_resp_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_err_resp_vseq
    // Description : Running axi_err_resp_slave_seq alongside axi_err_resp_seq
    //               in DIRECT mode to validate BRESP/RRESP SLVERR & DECERR
    //               propagation across AXI4 and AXI3.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_err_resp_slave_seq_t slv_seq;
        axi_err_resp_seq_t       mst_seq;
        `uvm_info(get_name(), $sformatf("=== Starting Tier 5.1 Error Response Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        slv_seq = axi_err_resp_slave_seq_t::type_id::create("err_resp_slv_seq");
        void'(slv_seq.randomize());
        fork
            start_slave_seq(slv_seq, 0);
        join_none

        mst_seq = axi_err_resp_seq_t::type_id::create("err_resp_mst_seq");
        mst_seq.seq_version = target_version;
        start_master_seq(mst_seq, 0);

        `uvm_info(get_name(), $sformatf(
            "Slave Error Injection Counts: b_okay=%0d b_slverr=%0d b_decerr=%0d | r_okay=%0d r_slverr=%0d r_decerr=%0d",
            slv_seq.b_okay_cnt, slv_seq.b_slverr_cnt, slv_seq.b_decerr_cnt,
            slv_seq.r_okay_cnt, slv_seq.r_slverr_cnt, slv_seq.r_decerr_cnt), UVM_LOW)

        if (slv_seq.b_slverr_cnt == 0 || slv_seq.b_decerr_cnt == 0 ||
            slv_seq.r_slverr_cnt == 0 || slv_seq.r_decerr_cnt == 0) begin
            `uvm_error("ERR_SLV_CNT", "Slave error sequence failed to inject all expected BRESP/RRESP error types")
        end

        `uvm_info(get_name(), "=== Tier 5.1 Error Response Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
