//------------------------------------------------------------------------------
// File        : axi_sanity_vseq.sv
// Component   : axi_sanity_vseq
// Package     : axi_test_pkg
// Role        : Extended Sanity Virtual Sequence
// Author      : krishna.p
// Description : Extended Sanity Virtual Sequence (Single, Unwritten, INCR, WRAP, FIXED)
//------------------------------------------------------------------------------

`ifndef AXI_SANITY_VSEQ_SV
`define AXI_SANITY_VSEQ_SV

class axi_sanity_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_sanity_vseq)

    function new(string name = "axi_sanity_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_sanity_vseq
    // Description : Executes sanity scenarios (Single, Unwritten, INCR, WRAP,
    //               FIXED).
    //--------------------------------------------------------------------------
    virtual task body();
        axi_wr_rd_pair_seq#()   pair_seq;
        axi_single_read_seq#()  unwr_rd_seq;
        axi_wr_rd_pair_seq#()   incr_pair_seq;
        axi_wr_rd_pair_seq#()   wrap_pair_seq;
        axi_wr_rd_pair_seq#()   fixed_pair_seq;

        `uvm_info(get_name(), "=== Starting Extended Sanity Virtual Sequence ===", UVM_LOW)

        // 1. Launch autonomous background reactive slave responders on all active lanes
        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Single Write followed by Single Read
        // Config      : INCR, len=0, size=2
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 1: Single Beat Write + Read (addr=0x1000) ---", UVM_LOW)
        pair_seq = axi_wr_rd_pair_seq#()::type_id::create("scen1_single_pair");
        pair_seq.seq_addr      = 32'h0000_1000;
        pair_seq.seq_len       = 0;
        pair_seq.seq_size      = 2; // 4 bytes
        pair_seq.seq_burst     = INCR;
        pair_seq.seq_id        = 4'h1;
        pair_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(pair_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 2  : Unwritten Memory Read
        // Config      : addr=0x2000
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 2: Unwritten Address Read (addr=0x2000) ---", UVM_LOW)
        unwr_rd_seq = axi_single_read_seq#()::type_id::create("scen2_unwr_read");
        unwr_rd_seq.seq_addr  = 32'h0000_2000;
        unwr_rd_seq.seq_len   = 0;
        unwr_rd_seq.seq_size  = 2;
        unwr_rd_seq.seq_burst = INCR;
        unwr_rd_seq.seq_id    = 4'h2;
        start_master_seq(unwr_rd_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 3  : 4-Beat INCR Burst Write + Read
        // Config      : addr=0x3000, len=3, size=2
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 3: 4-Beat INCR Burst W+R (addr=0x3000) ---", UVM_LOW)
        incr_pair_seq = axi_wr_rd_pair_seq#()::type_id::create("scen3_incr_pair");
        incr_pair_seq.seq_addr      = 32'h0000_3000;
        incr_pair_seq.seq_len       = 3; // 4 beats
        incr_pair_seq.seq_size      = 2;
        incr_pair_seq.seq_burst     = INCR;
        incr_pair_seq.seq_id        = 4'h3;
        incr_pair_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(incr_pair_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 4  : 4-Beat WRAP Burst Write + Read
        // Config      : addr=0x4000, len=3, size=2
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 4: 4-Beat WRAP Burst W+R (addr=0x4000) ---", UVM_LOW)
        wrap_pair_seq = axi_wr_rd_pair_seq#()::type_id::create("scen4_wrap_pair");
        wrap_pair_seq.seq_addr      = 32'h0000_4000; // Aligned to total burst size (16 bytes)
        wrap_pair_seq.seq_len       = 3; // 4 beats
        wrap_pair_seq.seq_size      = 2;
        wrap_pair_seq.seq_burst     = WRAP;
        wrap_pair_seq.seq_id        = 4'h4;
        wrap_pair_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(wrap_pair_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 5  : 4-Beat FIXED Burst Write + Read
        // Config      : addr=0x5000, len=3, size=2
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 5: 4-Beat FIXED Burst W+R (addr=0x5000) ---", UVM_LOW)
        fixed_pair_seq = axi_wr_rd_pair_seq#()::type_id::create("scen5_fixed_pair");
        fixed_pair_seq.seq_addr      = 32'h0000_5000;
        fixed_pair_seq.seq_len       = 3; // 4 beats
        fixed_pair_seq.seq_size      = 2;
        fixed_pair_seq.seq_burst     = FIXED;
        fixed_pair_seq.seq_id        = 4'h5;
        fixed_pair_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(fixed_pair_seq, 0);

        `uvm_info(get_name(), "=== Extended Sanity Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
