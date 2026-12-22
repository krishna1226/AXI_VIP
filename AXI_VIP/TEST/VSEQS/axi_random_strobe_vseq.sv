//------------------------------------------------------------------------------
// File        : axi_random_strobe_vseq.sv
// Component   : axi_random_strobe_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 3 Random Strobe Verification
// Author      : krishna.p
// Description : Virtual sequence launching reactive slave responder and
//               120 randomized strobe-mixed transfers (STRB_FULL, STRB_EXACT,
//               STRB_SPARSE) in STORAGE mode for both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_STROBE_VSEQ_SV
`define AXI_RANDOM_STROBE_VSEQ_SV

class axi_random_strobe_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_random_strobe_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_random_strobe_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_random_strobe_vseq
    // Description : Launching reactive slave responder and 120 randomized
    //               strobe-mixed transfers (STRB_FULL, STRB_EXACT,
    //               STRB_SPARSE) in STORAGE mode for both AXI4 and AXI3.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_random_strobe_seq_t strb_seq;

        `uvm_info(get_name(), $sformatf("=== Starting Random Strobe Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        start_all_slaves();

        strb_seq = axi_random_strobe_seq_t::type_id::create("strb_seq");
        strb_seq.seq_version = target_version;
        strb_seq.num_trans   = 720;
        start_master_seq(strb_seq, 0);

        `uvm_info(get_name(), "=== Random Strobe Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
