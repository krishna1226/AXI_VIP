//------------------------------------------------------------------------------
// File        : axi_4k_boundary_vseq.sv
// Component   : axi_4k_boundary_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: 4KB Boundary Enforcement
// Author      : krishna.p
// Description : Virtual sequence executing 4KB boundary enforcement scenarios
//               under AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_4K_BOUNDARY_VSEQ_SV
`define AXI_4K_BOUNDARY_VSEQ_SV

class axi_4k_boundary_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_4k_boundary_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_4k_boundary_vseq");
        super.new(name);
    endfunction

    protected virtual task run_4k_burst(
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
    // Sequence    : axi_4k_boundary_vseq
    // Description : Executing 4KB boundary enforcement scenarios under AXI4
    //               and AXI3.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        `uvm_info(get_name(), $sformatf("=== Starting 4KB Boundary Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        // 1. Launch autonomous background reactive slave responders on all active lanes
        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Exact 16-Beat Boundary Hit
        // Config      : addr=0x1FC0, len=15, size=2: 64B, ends at 0x2000
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: Exact 16-Beat Boundary Hit (0x1FC0 -> 0x2000) ---", target_version.name()), UVM_LOW)
        run_4k_burst("scen1_exact_16b_4k", 32'h0000_1FC0, 8'd15, 3'd2, 4'h1);

        //--------------------------------------------------------------------
        // Scenario 2  : Single Word Exact Boundary Hit
        // Config      : addr=0x2FFC, len=0, size=2: 4B, ends at 0x3000
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: Single-Word Pre-Boundary Hit (0x2FFC -> 0x3000) ---", target_version.name()), UVM_LOW)
        run_4k_burst("scen2_word_4k", 32'h0000_2FFC, 8'd0, 3'd2, 4'h2);

        //--------------------------------------------------------------------
        // Scenario 3  : Single Byte Exact Boundary Hit
        // Config      : addr=0x3FFF, len=0, size=0: 1B, ends at 0x4000
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: Single-Byte Edge Hit (0x3FFF -> 0x4000) ---", target_version.name()), UVM_LOW)
        run_4k_burst("scen3_byte_4k", 32'h0000_3FFF, 8'd0, 3'd0, 4'h3, STRB_EXACT);

        //--------------------------------------------------------------------
        // Scenario 4  : Adjacent-Page Boundary Transition (Page 4 end ->
        //               Page 5 base)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: Adjacent Page Transition (0x4FF0 -> 0x5000) ---", target_version.name()), UVM_LOW)
        run_4k_burst("scen4_pre_page",  32'h0000_4FF0, 8'd3, 3'd2, 4'h4);
        run_4k_burst("scen4_post_page", 32'h0000_5000, 8'd3, 3'd2, 4'h4);

        if (target_version == AXI4) begin
            //----------------------------------------------------------------
            // Scenario 5  : Maximum AXI4 256-Beat Burst Touching 4KB Boundary
            // Config      : addr=0x6C00, len=255, size=2: 1024B
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 5 [AXI4]: Max 256-Beat Burst Ending at 4KB Boundary (0x6C00 -> 0x7000) ---", UVM_LOW)
            run_4k_burst("scen5_max_256b_4k", 32'h0000_6C00, 8'd255, 3'd2, 4'h5);
        end else begin
            //----------------------------------------------------------------
            // Scenario 5  : Intermediate 8-Beat Boundary Access
            // Config      : addr=0x6FE0, len=7, size=2: 32B, ends at 0x7000
            //----------------------------------------------------------------
            `uvm_info(get_name(), "--- Scenario 5 [AXI3]: 8-Beat Boundary Access (0x6FE0 -> 0x7000) ---", UVM_LOW)
            run_4k_burst("scen5_axi3_8b_4k", 32'h0000_6FE0, 8'd7, 3'd2, 4'h5);
        end

        //--------------------------------------------------------------------
        // Scenario 6  : Narrow 2-Byte Halfword Boundary Access
        // Config      : addr=0x7FE0, len=15, size=1: 32B, ends at 0x8000
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 6 [%s]: Narrow 2-Byte Boundary Access (0x7FE0 -> 0x8000) ---", target_version.name()), UVM_LOW)
        run_4k_burst("scen6_narrow_2b_4k", 32'h0000_7FE0, 8'd15, 3'd1, 4'h6, STRB_EXACT);

        //--------------------------------------------------------------------
        // Scenario 7  : Multi-ID Concurrent Boundary Bursts
        //--------------------------------------------------------------------
        if (target_version == AXI4) begin
            `uvm_info(get_name(), "--- Scenario 7 [AXI4]: Multi-ID Boundary Bursts (IDs 0x8, 0x9) ---", UVM_LOW)
            run_4k_burst("scen7_id8_4k", 32'h0000_8FE0, 8'd7, 3'd2, 4'h8);
            run_4k_burst("scen7_id9_4k", 32'h0000_9FE0, 8'd7, 3'd2, 4'h9);
        end else begin
            `uvm_info(get_name(), "--- Scenario 7 [AXI3]: Multi-ID Boundary Bursts (IDs 0x7, 0x8) ---", UVM_LOW)
            run_4k_burst("scen7_axi3_id7_4k", 32'h0000_8FE0, 8'd7, 3'd2, 4'h7);
            run_4k_burst("scen7_axi3_id8_4k", 32'h0000_9FE0, 8'd7, 3'd2, 4'h8);
        end

        `uvm_info(get_name(), "=== 4KB Boundary Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
