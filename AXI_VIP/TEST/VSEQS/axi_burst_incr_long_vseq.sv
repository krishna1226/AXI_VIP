//------------------------------------------------------------------------------
// File        : axi_burst_incr_long_vseq.sv
// Component   : axi_burst_incr_long_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Extended INCR Burst Verification
// Author      : krishna.p
// Description : Virtual sequence executing comprehensive INCR burst scenarios:
//               - AXI4 mode: extended bursts up to 256 beats (len=255, FEAT_PROT_04),
//                 multi-beat progression, narrow transfer sizes, and streaming multi-ID.
//               - AXI3 mode: strict compliance with max 16 beats (len=15, FEAT_PROT_04),
//                 WID per-beat driving, and protocol assertion checks.
//------------------------------------------------------------------------------

`ifndef AXI_BURST_INCR_LONG_VSEQ_SV
`define AXI_BURST_INCR_LONG_VSEQ_SV

class axi_burst_incr_long_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_burst_incr_long_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_burst_incr_long_vseq");
        super.new(name);
    endfunction

    protected virtual task run_incr_burst(
        string          tag,
        bit [31:0]      addr,
        bit [7:0]       len,
        bit [2:0]       size,
        bit [3:0]       id,
        axi_strb_mode_e strb_mode = STRB_FULL
    );
        axi_burst_incr_seq#() incr_seq = axi_burst_incr_seq#()::type_id::create(tag);
        incr_seq.seq_addr      = addr;
        incr_seq.seq_len       = len;
        incr_seq.seq_size      = size;
        incr_seq.seq_id        = id;
        incr_seq.seq_version   = target_version;
        incr_seq.seq_mode      = SEQ_PAIRS;
        incr_seq.seq_strb_mode = strb_mode;
        start_master_seq(incr_seq, 0);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_burst_incr_long_vseq
    // Description : Executing comprehensive INCR burst scenarios: - AXI4
    //               mode: extended bursts up to 256 beats (len=255,
    //               FEAT_PROT_04), multi-beat progression, narrow transfer
    //               sizes, and streaming multi-ID. - AXI3 mode: strict
    //               compliance with max 16 beats (len=15, FEAT_PROT_04), WID
    //               per-beat driving, and protocol assertion checks.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        `uvm_info(get_name(), $sformatf("=== Starting Extended INCR Burst Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        // 1. Launch autonomous background reactive slave responders on all active lanes
        start_all_slaves();

        if (target_version == AXI4) begin
            //----------------------------------------------------------------
            // Scenario 1  : Short 4-Beat INCR Burst
            // Config      : len=3, size=2, addr=0x1000
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 1 [AXI4]: Short 4-Beat INCR (len=3, addr=0x1000) ---", UVM_LOW)
            run_incr_burst("scen1_short_incr", 32'h0000_1000, 8'd3, 3'd2, 4'h1);

            //----------------------------------------------------------------
            // Scenario 2  : Intermediate 32-Beat INCR Burst
            // Config      : len=31, size=2, addr=0x2000, 128B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 2 [AXI4]: Intermediate 32-Beat INCR (len=31, addr=0x2000) ---", UVM_LOW)
            run_incr_burst("scen2_32b_incr", 32'h0000_2000, 8'd31, 3'd2, 4'h2);

            //----------------------------------------------------------------
            // Scenario 3  : 64-Beat INCR Burst
            // Config      : len=63, size=2, addr=0x3000, 256B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 3 [AXI4]: 64-Beat INCR (len=63, addr=0x3000) ---", UVM_LOW)
            run_incr_burst("scen3_64b_incr", 32'h0000_3000, 8'd63, 3'd2, 4'h3);

            //----------------------------------------------------------------
            // Scenario 4  : 128-Beat INCR Burst
            // Config      : len=127, size=2, addr=0x4000, 512B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 4 [AXI4]: 128-Beat INCR (len=127, addr=0x4000) ---", UVM_LOW)
            run_incr_burst("scen4_128b_incr", 32'h0000_4000, 8'd127, 3'd2, 4'h4);

            //----------------------------------------------------------------
            // Scenario 5  : Maximum AXI4 INCR Burst
            // Config      : len=255, 256 beats, size=2, addr=0x5000, 1024B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 5 [AXI4]: Maximum 256-Beat INCR (len=255, addr=0x5000) ---", UVM_LOW)
            run_incr_burst("scen5_max_256b_incr", 32'h0000_5000, 8'd255, 3'd2, 4'h5);

            //----------------------------------------------------------------
            // Scenario 6  : Narrow Transfer Long INCR
            // Config      : len=31, 32 beats, size=0: 1 byte/beat,
            //               addr=0x6000
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 6 [AXI4]: Narrow 1-Byte Long INCR (len=31, size=1B, addr=0x6000) ---", UVM_LOW)
            run_incr_burst("scen6_narrow_1b_incr", 32'h0000_6000, 8'd31, 3'd0, 4'h6, STRB_EXACT);

            //----------------------------------------------------------------
            // Scenario 7  : Narrow Transfer Halfword INCR
            // Config      : len=63, 64 beats, size=1: 2 bytes/beat,
            //               addr=0x6100
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 7 [AXI4]: Narrow 2-Byte Long INCR (len=63, size=2B, addr=0x6100) ---", UVM_LOW)
            run_incr_burst("scen7_narrow_2b_incr", 32'h0000_6100, 8'd63, 3'd1, 4'h7, STRB_EXACT);

            //----------------------------------------------------------------
            // Scenario 8  : Streaming Multi-ID Consecutive Bursts
            // Config      : ID=0x8 len=15, ID=0x9 len=31, ID=0xA len=63
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 8 [AXI4]: Multi-ID Streaming Long Bursts (IDs: 0x8, 0x9, 0xA) ---", UVM_LOW)
            run_incr_burst("scen8_id8_incr", 32'h0000_7000, 8'd15, 3'd2, 4'h8);
            run_incr_burst("scen8_id9_incr", 32'h0000_7100, 8'd31, 3'd2, 4'h9);
            run_incr_burst("scen8_ida_incr", 32'h0000_7300, 8'd63, 3'd2, 4'hA);

        end else begin
            //----------------------------------------------------------------
            // Scenario 1  : Maximum AXI3 INCR Burst
            // Config      : len=15, 16 beats, size=2, addr=0x1000, 64B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 1 [AXI3]: Maximum 16-Beat INCR (len=15, addr=0x1000) ---", UVM_LOW)
            run_incr_burst("scen1_axi3_max_16b_incr", 32'h0000_1000, 8'd15, 3'd2, 4'h1);

            //----------------------------------------------------------------
            // Scenario 2  : Intermediate 8-Beat AXI3 INCR Burst
            // Config      : len=7, size=2, addr=0x2000, 32B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 2 [AXI3]: 8-Beat INCR (len=7, addr=0x2000) ---", UVM_LOW)
            run_incr_burst("scen2_axi3_8b_incr", 32'h0000_2000, 8'd7, 3'd2, 4'h2);

            //----------------------------------------------------------------
            // Scenario 3  : Standard 4-Beat AXI3 INCR Burst
            // Config      : len=3, size=2, addr=0x3000, 16B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 3 [AXI3]: 4-Beat INCR (len=3, addr=0x3000) ---", UVM_LOW)
            run_incr_burst("scen3_axi3_4b_incr", 32'h0000_3000, 8'd3, 3'd2, 4'h3);

            //----------------------------------------------------------------
            // Scenario 4  : Single-Beat AXI3 INCR Transfer
            // Config      : len=0, size=2, addr=0x4000, 4B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 4 [AXI3]: Single-Beat INCR (len=0, addr=0x4000) ---", UVM_LOW)
            run_incr_burst("scen4_axi3_single_incr", 32'h0000_4000, 8'd0, 3'd2, 4'h4);

            //----------------------------------------------------------------
            // Scenario 5  : Narrow 1-Byte Max AXI3 Burst
            // Config      : len=15, 16 beats, size=0: 1B, addr=0x5000
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 5 [AXI3]: Narrow 1-Byte 16-Beat INCR (len=15, size=1B, addr=0x5000) ---", UVM_LOW)
            run_incr_burst("scen5_axi3_narrow_1b_incr", 32'h0000_5000, 8'd15, 3'd0, 4'h5, STRB_EXACT);

            //----------------------------------------------------------------
            // Scenario 6  : Narrow 2-Byte Max AXI3 Burst
            // Config      : len=15, 16 beats, size=1: 2B, addr=0x5100
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 6 [AXI3]: Narrow 2-Byte 16-Beat INCR (len=15, size=2B, addr=0x5100) ---", UVM_LOW)
            run_incr_burst("scen6_axi3_narrow_2b_incr", 32'h0000_5100, 8'd15, 3'd1, 4'h6, STRB_EXACT);

            //----------------------------------------------------------------
            // Scenario 7  : Multi-ID Consecutive AXI3 Bursts
            // Config      : ID=0x7 len=15, ID=0x8 len=7
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 7 [AXI3]: Multi-ID Streaming AXI3 Bursts (IDs: 0x7, 0x8) ---", UVM_LOW)
            run_incr_burst("scen7_axi3_id7_incr", 32'h0000_6000, 8'd15, 3'd2, 4'h7);
            run_incr_burst("scen7_axi3_id8_incr", 32'h0000_6100, 8'd7,  3'd2, 4'h8);
        end

        `uvm_info(get_name(), "=== Extended INCR Burst Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
