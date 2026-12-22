//------------------------------------------------------------------------------
// File        : axi_wstrb_exact_vseq.sv
// Component   : axi_wstrb_exact_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Exact Write Strobe Verification
// Author      : krishna.p
// Description : Virtual sequence executing unaligned narrow transfers with
//               exact byte-lane write strobe checks.
//------------------------------------------------------------------------------

`ifndef AXI_WSTRB_EXACT_VSEQ_SV
`define AXI_WSTRB_EXACT_VSEQ_SV

class axi_wstrb_exact_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_wstrb_exact_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_wstrb_exact_vseq");
        super.new(name);
    endfunction

    protected virtual task run_strb_burst(
        string          tag,
        bit [31:0]      addr,
        bit [7:0]       len,
        bit [2:0]       size,
        bit [3:0]       id,
        axi_seq_mode_e  seq_mode  = SEQ_PAIRS,
        axi_strb_mode_e strb_mode = STRB_EXACT
    );
        axi_unaligned_strb_seq#() strb_seq = axi_unaligned_strb_seq#()::type_id::create(tag);
        strb_seq.seq_addr      = addr;
        strb_seq.seq_len       = len;
        strb_seq.seq_size      = size;
        strb_seq.seq_id        = id;
        strb_seq.seq_version   = target_version;
        strb_seq.seq_mode      = seq_mode;
        strb_seq.seq_strb_mode = strb_mode;
        start_master_seq(strb_seq, 0);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_wstrb_exact_vseq
    // Description : Executing unaligned narrow transfers with exact byte-lane
    //               write strobe checks.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        `uvm_info(get_name(), $sformatf("=== Starting Exact Write Strobe Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        // 1. Launch autonomous background reactive slave responders on all active lanes
        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Single-Byte Unaligned Sweeps across All 4 Byte Lanes
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: Single-Byte Lane Sweeps (Bytes 0..3) ---", target_version.name()), UVM_LOW)
        for (int unsigned byte_offset = 0; byte_offset < 4; byte_offset++)
            run_strb_burst($sformatf("scen1_byte_lane_%0d", byte_offset), 32'h0000_1000 + byte_offset, 8'd0, 3'd0, 4'h1);

        //--------------------------------------------------------------------
        // Scenario 2  : Halfword Unaligned Sweeps (Lower & Upper Halfwords)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: Halfword Lane Sweeps (0x2000, 0x2002) ---", target_version.name()), UVM_LOW)
        run_strb_burst("scen2_halfword_low",  32'h0000_2000, 8'd0, 3'd1, 4'h2);
        run_strb_burst("scen2_halfword_high", 32'h0000_2002, 8'd0, 3'd1, 4'h2);

        //--------------------------------------------------------------------
        // Scenario 3  : Sequential Byte-Stepping Unaligned INCR Burst
        // Config      : 4 beats, size=0
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: 4-Beat Byte-Stepping Burst (0x3001) ---", target_version.name()), UVM_LOW)
        run_strb_burst("scen3_byte_stepping", 32'h0000_3001, 8'd3, 3'd0, 4'h3);

        //--------------------------------------------------------------------
        // Scenario 4  : Multi-Beat Unaligned Halfword INCR Burst
        // Config      : 4 beats, size=1
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: 4-Beat Halfword Burst (0x4002) ---", target_version.name()), UVM_LOW)
        run_strb_burst("scen4_halfword_burst", 32'h0000_4002, 8'd3, 3'd1, 4'h4);

        //--------------------------------------------------------------------
        // Scenario 5  : Full Word Baseline with Exact Strobes
        // Config      : size=2, len=3
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 5 [%s]: Full Word Baseline Burst (0x5000) ---", target_version.name()), UVM_LOW)
        run_strb_burst("scen5_full_word_burst", 32'h0000_5000, 8'd3, 3'd2, 4'h5);

        //--------------------------------------------------------------------
        // Scenario 6  : Byte-Lane Isolation Read-After-Write Test
        // Description : Step A: Write full word 0xAAAA_AAAA to 0x6000
        //               Step B: Write single byte 0x55 to lane 1 (0x6001)
        //               Step C: Read back narrow byte from 0x6001
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 6 [%s]: Byte-Lane Strobe Isolation (0x6000/0x6001) ---", target_version.name()), UVM_LOW)
        run_strb_burst("scen6_full_prep",    32'h0000_6000, 8'd0, 3'd2, 4'h6, SEQ_WRITE, STRB_FULL);
        run_strb_burst("scen6_narrow_patch", 32'h0000_6001, 8'd0, 3'd0, 4'h6);

        //--------------------------------------------------------------------
        // Scenario 7  : Multi-ID Streaming Unaligned Transfers
        //--------------------------------------------------------------------
        if (target_version == AXI4) begin
            `uvm_info(get_name(), "--- Scenario 7 [AXI4]: Multi-ID Streaming Unaligned (IDs 0x8, 0x9) ---", UVM_LOW)
            run_strb_burst("scen7_id8_unaligned", 32'h0000_7002, 8'd0, 3'd0, 4'h8);
            run_strb_burst("scen7_id9_unaligned", 32'h0000_7006, 8'd0, 3'd1, 4'h9);
        end else begin
            `uvm_info(get_name(), "--- Scenario 7 [AXI3]: Multi-ID Streaming Unaligned (IDs 0x7, 0x8) ---", UVM_LOW)
            run_strb_burst("scen7_axi3_id7_unaligned", 32'h0000_7002, 8'd0, 3'd0, 4'h7);
            run_strb_burst("scen7_axi3_id8_unaligned", 32'h0000_7006, 8'd0, 3'd1, 4'h8);
        end

        `uvm_info(get_name(), "=== Exact Write Strobe Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
