//------------------------------------------------------------------------------
// File        : axi_direct_vs_storage_vseq.sv
// Component   : axi_direct_vs_storage_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: DIRECT vs STORAGE Mode & Hook Verification
// Author      : krishna.p
// Description : Virtual sequence running axi_storage_hook_slave_seq on lane 0
//               across INCR, WRAP, FIXED, and unaligned/sparse WSTRB pairs
//               to verify FEAT_ENV_07, FEAT_CHK_06, and FEAT_SLV_14 in both
//               AXI4 and AXI3 modes.
//------------------------------------------------------------------------------

`ifndef AXI_DIRECT_VS_STORAGE_VSEQ_SV
`define AXI_DIRECT_VS_STORAGE_VSEQ_SV

class axi_direct_vs_storage_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_direct_vs_storage_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_direct_vs_storage_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_direct_vs_storage_vseq
    // Description : Running axi_storage_hook_slave_seq on lane 0 across INCR,
    //               WRAP, FIXED, and unaligned/sparse WSTRB pairs to verify
    //               FEAT_ENV_07, FEAT_CHK_06, and FEAT_SLV_14 in both AXI4
    //               and AXI3 modes.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_storage_hook_slave_seq_t s_hook_seq;

        `uvm_info(get_name(), $sformatf("=== Starting DIRECT vs STORAGE & Storage Hook Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        // Start reactive slave storage-hook sequence on lane 0 in background
        s_hook_seq = axi_storage_hook_slave_seq_t::type_id::create("s_hook_seq");
        void'(s_hook_seq.randomize());
        fork
            start_slave_seq(s_hook_seq, 0);
        join_none

        //--------------------------------------------------------------------
        // Scenario 1  : INCR Burst Pairs
        // Config      : short 4-beat + extended 32-beat AXI4 / 16-beat AXI3
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: INCR Burst Pairs (Storage Consistency) ---",
                                        target_version.name()), UVM_LOW)
        begin
            axi_burst_incr_seq_t incr_short = axi_burst_incr_seq_t::type_id::create("incr_short");
            axi_burst_incr_seq_t incr_long  = axi_burst_incr_seq_t::type_id::create("incr_long");
            if (!incr_short.randomize() with {
                seq_version   == target_version;
                seq_mode      == SEQ_PAIRS;
                seq_addr      == 32'h0000_1000;
                seq_len       == 8'd3;
                seq_size      == 3'd2;
                seq_id        == 4'h1;
                seq_strb_mode == STRB_FULL;
            }) `uvm_fatal("RNDERR", "incr_short randomization failed")
            start_master_seq(incr_short, 0);

            if (!incr_long.randomize() with {
                seq_version   == target_version;
                seq_mode      == SEQ_PAIRS;
                seq_addr      == 32'h0000_1400;
                seq_len       == ((target_version == AXI3) ? 8'd15 : 8'd31);
                seq_size      == 3'd2;
                seq_id        == 4'h2;
                seq_strb_mode == STRB_FULL;
            }) `uvm_fatal("RNDERR", "incr_long randomization failed")
            start_master_seq(incr_long, 0);
        end

        //--------------------------------------------------------------------
        // Scenario 2  : WRAP Burst Pairs
        // Config      : 4-beat and mid-block 8-beat wrap
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: WRAP Burst Pairs (Mid-Block Wrap) ---",
                                        target_version.name()), UVM_LOW)
        begin
            axi_burst_wrap_seq_t wrap_4 = axi_burst_wrap_seq_t::type_id::create("wrap_4");
            axi_burst_wrap_seq_t wrap_8 = axi_burst_wrap_seq_t::type_id::create("wrap_8");
            if (!wrap_4.randomize() with {
                seq_mode      == SEQ_PAIRS;
                seq_addr      == 32'h0000_2000;
                seq_len       == 8'd3;
                seq_size      == 3'd2;
                seq_id        == 4'h3;
                seq_strb_mode == STRB_FULL;
            }) `uvm_fatal("RNDERR", "wrap_4 randomization failed")
            start_master_seq(wrap_4, 0);

            if (!wrap_8.randomize() with {
                seq_mode      == SEQ_PAIRS;
                seq_addr      == 32'h0000_2108;
                seq_len       == 8'd7;
                seq_size      == 3'd2;
                seq_id        == 4'h4;
                seq_strb_mode == STRB_FULL;
            }) `uvm_fatal("RNDERR", "wrap_8 randomization failed")
            start_master_seq(wrap_8, 0);
        end

        //--------------------------------------------------------------------
        // Scenario 3  : FIXED Burst Pairs
        // Config      : 4-beat FIFO-mode overwrite & readback
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: FIXED Burst Pairs (FIFO Address Mode) ---",
                                        target_version.name()), UVM_LOW)
        begin
            axi_burst_fixed_seq_t fixed_seq = axi_burst_fixed_seq_t::type_id::create("fixed_seq");
            if (!fixed_seq.randomize() with {
                seq_mode      == SEQ_PAIRS;
                seq_addr      == 32'h0000_3000;
                seq_len       == 8'd3;
                seq_size      == 3'd2;
                seq_id        == 4'h5;
                seq_strb_mode == STRB_FULL;
            }) `uvm_fatal("RNDERR", "fixed_seq randomization failed")
            start_master_seq(fixed_seq, 0);
        end

        //--------------------------------------------------------------------
        // Scenario 4  : Unaligned & Sparse WSTRB Memory Isolation across
        //               Storage Hooks
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: Unaligned Exact & Sparse Strobe Isolation ---",
                                        target_version.name()), UVM_LOW)
        begin
            axi_unaligned_strb_seq_t pre_wr = axi_unaligned_strb_seq_t::type_id::create("pre_wr");
            axi_unaligned_strb_seq_t exact_wr = axi_unaligned_strb_seq_t::type_id::create("exact_wr");
            axi_unaligned_strb_seq_t sparse_wr = axi_unaligned_strb_seq_t::type_id::create("sparse_wr");
            axi_unaligned_strb_seq_t rd_back = axi_unaligned_strb_seq_t::type_id::create("rd_back");

            if (!pre_wr.randomize() with {
                seq_version   == target_version;
                seq_mode      == SEQ_WRITE;
                seq_addr      == 32'h0000_4000;
                seq_len       == 8'd0;
                seq_size      == 3'd2;
                seq_id        == 4'h6;
                seq_strb_mode == STRB_FULL;
            }) `uvm_fatal("RNDERR", "pre_wr randomization failed")
            start_master_seq(pre_wr, 0);

            if (!exact_wr.randomize() with {
                seq_version   == target_version;
                seq_mode      == SEQ_WRITE;
                seq_addr      == 32'h0000_4001;
                seq_len       == 8'd0;
                seq_size      == 3'd0;
                seq_id        == 4'h7;
                seq_strb_mode == STRB_EXACT;
            }) `uvm_fatal("RNDERR", "exact_wr randomization failed")
            start_master_seq(exact_wr, 0);

            if (!sparse_wr.randomize() with {
                seq_version   == target_version;
                seq_mode      == SEQ_WRITE;
                seq_addr      == 32'h0000_4010;
                seq_len       == 8'd1;
                seq_size      == 3'd2;
                seq_id        == 4'h8;
                seq_strb_mode == STRB_SPARSE;
            }) `uvm_fatal("RNDERR", "sparse_wr randomization failed")
            start_master_seq(sparse_wr, 0);

            if (!rd_back.randomize() with {
                seq_version == target_version;
                seq_mode    == SEQ_READ;
                seq_addr    == 32'h0000_4000;
                seq_len     == 8'd4;
                seq_size    == 3'd2;
                seq_id      == 4'h9;
            }) `uvm_fatal("RNDERR", "rd_back randomization failed")
            start_master_seq(rd_back, 0);
        end

        `uvm_info(get_name(), $sformatf("Storage Hook Telemetry: wr_hook_calls=%0d, rd_hook_calls=%0d, rd_beats_served=%0d",
                                        s_hook_seq.wr_hook_calls, s_hook_seq.rd_hook_calls, s_hook_seq.rd_beats_served), UVM_LOW)

        if (s_hook_seq.wr_hook_calls == 0 || s_hook_seq.rd_hook_calls == 0) begin
            `uvm_error("HOOK_FAIL", $sformatf(
                "Expected non-zero hook_storage_write/read calls, got wr=%0d rd=%0d",
                s_hook_seq.wr_hook_calls, s_hook_seq.rd_hook_calls))
        end

        `uvm_info(get_name(), "=== DIRECT vs STORAGE & Storage Hook Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
