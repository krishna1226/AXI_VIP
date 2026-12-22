//------------------------------------------------------------------------------
// File        : axi_random_burst_mix_vseq.sv
// Component   : axi_random_burst_mix_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 3 Random Burst & Size Mix Verification
// Author      : krishna.p
// Description : Virtual sequence launching reactive slave responder and
//               120 randomized FIXED/INCR/WRAP transfers across 1B/2B/4B sizes
//               in overlapping STORAGE memory space for both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_BURST_MIX_VSEQ_SV
`define AXI_RANDOM_BURST_MIX_VSEQ_SV

class axi_random_burst_mix_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_random_burst_mix_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_random_burst_mix_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_random_burst_mix_vseq
    // Description : Launching reactive slave responder and 120 randomized
    //               FIXED/INCR/WRAP transfers across 1B/2B/4B sizes in
    //               overlapping STORAGE memory space for both AXI4 and AXI3.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_random_burst_mix_seq_t mix_seq;

        `uvm_info(get_name(), $sformatf("=== Starting Random Burst Mix Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        start_all_slaves();

        mix_seq = axi_random_burst_mix_seq_t::type_id::create("mix_seq");
        mix_seq.seq_version = target_version;
        mix_seq.num_trans   = 720;
        start_master_seq(mix_seq, 0);

        `uvm_info(get_name(), "=== Random Burst Mix Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
