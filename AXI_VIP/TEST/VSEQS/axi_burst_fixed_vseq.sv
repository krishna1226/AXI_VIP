//------------------------------------------------------------------------------
// File        : axi_burst_fixed_vseq.sv
// Component   : axi_burst_fixed_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: FIXED Address Burst Verification
// Author      : krishna.p
// Description : Virtual sequence executing 5 comprehensive scenarios targeting
//               FIXED burst rules, boundary length clamp, and narrow transfers.
//------------------------------------------------------------------------------

`ifndef AXI_BURST_FIXED_VSEQ_SV
`define AXI_BURST_FIXED_VSEQ_SV

class axi_burst_fixed_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_burst_fixed_vseq)

    function new(string name = "axi_burst_fixed_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_burst_fixed_vseq
    // Description : Executing 5 comprehensive scenarios targeting FIXED burst
    //               rules, boundary length clamp, and narrow transfers.
    //--------------------------------------------------------------------------
    virtual task body();
        axi_burst_fixed_seq#() fixed_seq;

        `uvm_info(get_name(), "=== Starting FIXED Burst Virtual Sequence ===", UVM_LOW)

        // 1. Launch autonomous background reactive slave responders on all active lanes
        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Minimum Multi-Beat FIXED Burst
        // Config      : len=1, 2 beats, 4B
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 1: Min Multi-Beat FIXED Burst (len=1, addr=0x6000) ---", UVM_LOW)
        fixed_seq = axi_burst_fixed_seq#()::type_id::create("scen1_min_fixed");
        fixed_seq.seq_addr      = 32'h0000_6000;
        fixed_seq.seq_len       = 1; // 2 beats
        fixed_seq.seq_size      = 2; // 4 bytes
        fixed_seq.seq_id        = 4'h1;
        fixed_seq.seq_mode      = SEQ_PAIRS;
        fixed_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(fixed_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 2  : Standard 4-Beat FIXED Burst
        // Config      : len=3, 4 beats, 4B
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 2: Standard 4-Beat FIXED Burst (len=3, addr=0x6100) ---", UVM_LOW)
        fixed_seq = axi_burst_fixed_seq#()::type_id::create("scen2_std_fixed");
        fixed_seq.seq_addr      = 32'h0000_6100;
        fixed_seq.seq_len       = 3; // 4 beats
        fixed_seq.seq_size      = 2; // 4 bytes
        fixed_seq.seq_id        = 4'h2;
        fixed_seq.seq_mode      = SEQ_PAIRS;
        fixed_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(fixed_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 3  : Maximum Boundary FIXED Burst
        // Config      : len=15, 16 beats, 4B
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 3: Max Boundary FIXED Burst (len=15, addr=0x6200) ---", UVM_LOW)
        fixed_seq = axi_burst_fixed_seq#()::type_id::create("scen3_max_fixed");
        fixed_seq.seq_addr      = 32'h0000_6200;
        fixed_seq.seq_len       = 15; // 16 beats (ARM protocol ceiling for FIXED)
        fixed_seq.seq_size      = 2;  // 4 bytes
        fixed_seq.seq_id        = 4'h3;
        fixed_seq.seq_mode      = SEQ_PAIRS;
        fixed_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(fixed_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 4  : Narrow Transfers on FIXED Address
        // Config      : size=0: 1B, size=1: 2B
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 4: Narrow FIXED Bursts (1B and 2B, addr=0x6300) ---", UVM_LOW)
        // 4a. 4-beat 1-byte transfers
        fixed_seq = axi_burst_fixed_seq#()::type_id::create("scen4a_1byte_fixed");
        fixed_seq.seq_addr      = 32'h0000_6300;
        fixed_seq.seq_len       = 3; // 4 beats
        fixed_seq.seq_size      = 0; // 1 byte
        fixed_seq.seq_id        = 4'h4;
        fixed_seq.seq_mode      = SEQ_PAIRS;
        fixed_seq.seq_strb_mode = STRB_EXACT;
        start_master_seq(fixed_seq, 0);

        // 4b. 4-beat 2-byte transfers
        fixed_seq = axi_burst_fixed_seq#()::type_id::create("scen4b_2byte_fixed");
        fixed_seq.seq_addr      = 32'h0000_6302; // 2-byte aligned
        fixed_seq.seq_len       = 3; // 4 beats
        fixed_seq.seq_size      = 1; // 2 bytes
        fixed_seq.seq_id        = 4'h5;
        fixed_seq.seq_mode      = SEQ_PAIRS;
        fixed_seq.seq_strb_mode = STRB_EXACT;
        start_master_seq(fixed_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 5  : Multi-Transaction FIFO Emulation (back-to-back
        //               writes, then reads)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 5: FIFO Stream Emulation (addr=0x6400) ---", UVM_LOW)
        // Write packet 1
        fixed_seq = axi_burst_fixed_seq#()::type_id::create("scen5_wr1_fixed");
        fixed_seq.seq_addr      = 32'h0000_6400;
        fixed_seq.seq_len       = 3;
        fixed_seq.seq_size      = 2;
        fixed_seq.seq_id        = 4'h6;
        fixed_seq.seq_mode      = SEQ_WRITE;
        fixed_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(fixed_seq, 0);

        // Write packet 2 (different ID to same FIFO address)
        fixed_seq = axi_burst_fixed_seq#()::type_id::create("scen5_wr2_fixed");
        fixed_seq.seq_addr      = 32'h0000_6400;
        fixed_seq.seq_len       = 3;
        fixed_seq.seq_size      = 2;
        fixed_seq.seq_id        = 4'h7;
        fixed_seq.seq_mode      = SEQ_WRITE;
        fixed_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(fixed_seq, 0);

        // Read back from FIFO address
        fixed_seq = axi_burst_fixed_seq#()::type_id::create("scen5_rd_fixed");
        fixed_seq.seq_addr      = 32'h0000_6400;
        fixed_seq.seq_len       = 3;
        fixed_seq.seq_size      = 2;
        fixed_seq.seq_id        = 4'h8;
        fixed_seq.seq_mode      = SEQ_READ;
        start_master_seq(fixed_seq, 0);

        `uvm_info(get_name(), "=== FIXED Burst Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
