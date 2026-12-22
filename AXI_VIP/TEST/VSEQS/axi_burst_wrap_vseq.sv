//------------------------------------------------------------------------------
// File        : axi_burst_wrap_vseq.sv
// Component   : axi_burst_wrap_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: WRAP Address Burst Verification
// Author      : krishna.p
// Description : Virtual sequence executing 7 comprehensive scenarios targeting
//               WRAP burst boundary wrapping, mid-block start addresses,
//               power-of-2 length limits, and narrow transfer sizes.
//------------------------------------------------------------------------------

`ifndef AXI_BURST_WRAP_VSEQ_SV
`define AXI_BURST_WRAP_VSEQ_SV

class axi_burst_wrap_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_burst_wrap_vseq)

    function new(string name = "axi_burst_wrap_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_burst_wrap_vseq
    // Description : Executing 7 comprehensive scenarios targeting WRAP burst
    //               boundary wrapping, mid-block start addresses, power-of-2
    //               length limits, and narrow transfer sizes.
    //--------------------------------------------------------------------------
    virtual task body();
        axi_burst_wrap_seq#() wrap_seq;

        `uvm_info(get_name(), "=== Starting WRAP Burst Virtual Sequence ===", UVM_LOW)

        // 1. Launch autonomous background reactive slave responders on all active lanes
        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Base Aligned 4-Beat WRAP Burst
        // Config      : len=3, size=2, addr=0x7000
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 1: Base Aligned 4-Beat WRAP (len=3, addr=0x7000) ---", UVM_LOW)
        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen1_base_wrap");
        wrap_seq.seq_addr      = 32'h0000_7000;
        wrap_seq.seq_len       = 3; // 4 beats
        wrap_seq.seq_size      = 2; // 4 bytes
        wrap_seq.seq_id        = 4'h1;
        wrap_seq.seq_mode      = SEQ_PAIRS;
        wrap_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(wrap_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 2  : Mid-Block Start Address WRAP Burst
        // Config      : len=3, size=2, addr=0x7008
        // Description : Total bytes = 16 (0x7000 to 0x700F). Start addr =
        //               0x7008. Beat addresses: 0x7008, 0x700C, 0x7000
        //               (WRAP), 0x7004
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 2: Mid-Block Start Address WRAP (len=3, addr=0x7008) ---", UVM_LOW)
        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen2_mid_wrap");
        wrap_seq.seq_addr      = 32'h0000_7008; // Mid-block start offset
        wrap_seq.seq_len       = 3; // 4 beats
        wrap_seq.seq_size      = 2; // 4 bytes
        wrap_seq.seq_id        = 4'h2;
        wrap_seq.seq_mode      = SEQ_PAIRS;
        wrap_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(wrap_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 3  : 2-Beat WRAP Burst
        // Config      : len=1, size=2, addr=0x7024
        // Description : Total bytes = 8 (0x7020 to 0x7027). Start addr =
        //               0x7024. Beat addresses: 0x7024, 0x7020 (WRAP)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 3: 2-Beat WRAP Burst (len=1, addr=0x7024) ---", UVM_LOW)
        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen3_2beat_wrap");
        wrap_seq.seq_addr      = 32'h0000_7024;
        wrap_seq.seq_len       = 1; // 2 beats
        wrap_seq.seq_size      = 2; // 4 bytes
        wrap_seq.seq_id        = 4'h3;
        wrap_seq.seq_mode      = SEQ_PAIRS;
        wrap_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(wrap_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 4  : 8-Beat WRAP Burst
        // Config      : len=7, size=2, addr=0x7054
        // Description : Total bytes = 32 (0x7040 to 0x705F). Start addr =
        //               0x7054. Beats wrap around across 32-byte boundary
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 4: 8-Beat WRAP Burst (len=7, addr=0x7054) ---", UVM_LOW)
        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen4_8beat_wrap");
        wrap_seq.seq_addr      = 32'h0000_7054;
        wrap_seq.seq_len       = 7; // 8 beats
        wrap_seq.seq_size      = 2; // 4 bytes
        wrap_seq.seq_id        = 4'h4;
        wrap_seq.seq_mode      = SEQ_PAIRS;
        wrap_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(wrap_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 5  : Maximum Boundary 16-Beat WRAP Burst
        // Config      : len=15, size=2, addr=0x7120
        // Description : Total bytes = 64 (0x7100 to 0x713F). Start addr =
        //               0x7120. Beats wrap around across 64-byte boundary
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 5: Max 16-Beat WRAP Burst (len=15, addr=0x7120) ---", UVM_LOW)
        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen5_16beat_wrap");
        wrap_seq.seq_addr      = 32'h0000_7120;
        wrap_seq.seq_len       = 15; // 16 beats (ARM protocol ceiling for WRAP)
        wrap_seq.seq_size      = 2;  // 4 bytes
        wrap_seq.seq_id        = 4'h5;
        wrap_seq.seq_mode      = SEQ_PAIRS;
        wrap_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(wrap_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 6  : Narrow Transfers WRAP Bursts
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 6: Narrow WRAP Bursts (1B and 2B) ---", UVM_LOW)
        // 6a. 4-beat 2-byte transfers (total 8B, wrap boundary 0x7200, start 0x7202)
        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen6a_2byte_wrap");
        wrap_seq.seq_addr      = 32'h0000_7202; // Aligned to 2 bytes
        wrap_seq.seq_len       = 3; // 4 beats
        wrap_seq.seq_size      = 1; // 2 bytes
        wrap_seq.seq_id        = 4'h6;
        wrap_seq.seq_mode      = SEQ_PAIRS;
        wrap_seq.seq_strb_mode = STRB_EXACT;
        start_master_seq(wrap_seq, 0);

        // 6b. 4-beat 1-byte transfers (total 4B, wrap boundary 0x7200, start 0x7201)
        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen6b_1byte_wrap");
        wrap_seq.seq_addr      = 32'h0000_7201; // Aligned to 1 byte
        wrap_seq.seq_len       = 3; // 4 beats
        wrap_seq.seq_size      = 0; // 1 byte
        wrap_seq.seq_id        = 4'h7;
        wrap_seq.seq_mode      = SEQ_PAIRS;
        wrap_seq.seq_strb_mode = STRB_EXACT;
        start_master_seq(wrap_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 7  : Multi-ID WRAP Streaming (back-to-back writes, then
        //               reads)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), "--- Scenario 7: Multi-ID WRAP Stream (addr=0x7308) ---", UVM_LOW)
        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen7_wr1_wrap");
        wrap_seq.seq_addr      = 32'h0000_7308;
        wrap_seq.seq_len       = 3;
        wrap_seq.seq_size      = 2;
        wrap_seq.seq_id        = 4'h8;
        wrap_seq.seq_mode      = SEQ_WRITE;
        wrap_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(wrap_seq, 0);

        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen7_wr2_wrap");
        wrap_seq.seq_addr      = 32'h0000_7318;
        wrap_seq.seq_len       = 3;
        wrap_seq.seq_size      = 2;
        wrap_seq.seq_id        = 4'h9;
        wrap_seq.seq_mode      = SEQ_WRITE;
        wrap_seq.seq_strb_mode = STRB_FULL;
        start_master_seq(wrap_seq, 0);

        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen7_rd1_wrap");
        wrap_seq.seq_addr      = 32'h0000_7308;
        wrap_seq.seq_len       = 3;
        wrap_seq.seq_size      = 2;
        wrap_seq.seq_id        = 4'h8;
        wrap_seq.seq_mode      = SEQ_READ;
        start_master_seq(wrap_seq, 0);

        wrap_seq = axi_burst_wrap_seq#()::type_id::create("scen7_rd2_wrap");
        wrap_seq.seq_addr      = 32'h0000_7318;
        wrap_seq.seq_len       = 3;
        wrap_seq.seq_size      = 2;
        wrap_seq.seq_id        = 4'h9;
        wrap_seq.seq_mode      = SEQ_READ;
        start_master_seq(wrap_seq, 0);

        `uvm_info(get_name(), "=== WRAP Burst Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
