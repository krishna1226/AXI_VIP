//------------------------------------------------------------------------------
// File        : axi_wstrb_sparse_vseq.sv
// Component   : axi_wstrb_sparse_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Sparse Write Strobe Verification
// Author      : krishna.p
// Description : Virtual sequence executing randomized and selective sparse write
//               strobes.
//------------------------------------------------------------------------------

`ifndef AXI_WSTRB_SPARSE_VSEQ_SV
`define AXI_WSTRB_SPARSE_VSEQ_SV

class axi_wstrb_sparse_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_wstrb_sparse_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_wstrb_sparse_vseq");
        super.new(name);
    endfunction

    protected function axi_unaligned_strb_seq#() create_strb_seq(
        string          tag,
        bit [31:0]      addr,
        bit [7:0]       len,
        bit [2:0]       size,
        bit [3:0]       id,
        axi_seq_mode_e  seq_mode  = SEQ_PAIRS,
        axi_strb_mode_e strb_mode = STRB_SPARSE
    );
        axi_unaligned_strb_seq#() s = axi_unaligned_strb_seq#()::type_id::create(tag);
        s.seq_addr      = addr;
        s.seq_len       = len;
        s.seq_size      = size;
        s.seq_id        = id;
        s.seq_version   = target_version;
        s.seq_mode      = seq_mode;
        s.seq_strb_mode = strb_mode;
        return s;
    endfunction

    protected virtual task run_single_mask_burst(
        string     tag,
        bit [31:0] addr,
        bit [2:0]  size,
        bit [3:0]  id,
        bit [3:0]  mask
    );
        axi_unaligned_strb_seq#() s = create_strb_seq(tag, addr, 8'd0, size, id);
        s.wr_wstrb    = new[1];
        s.wr_wstrb[0] = mask;
        start_master_seq(s, 0);
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_wstrb_sparse_vseq
    // Description : Executing randomized and selective sparse write strobes.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_unaligned_strb_seq#() strb_seq;

        `uvm_info(get_name(), $sformatf("=== Starting Sparse Write Strobe Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        // 1. Launch autonomous background reactive slave responders on all active lanes
        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Checkerboard Alternating Sparse Strobes (0b0101 and
        //               0b1010)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: Alternating Checkerboard Strobes (0x05, 0x0A) ---", target_version.name()), UVM_LOW)
        run_single_mask_burst("scen1_check_05", 32'h0000_1000, 3'd2, 4'h1, 4'b0101);
        run_single_mask_burst("scen1_check_0a", 32'h0000_1004, 3'd2, 4'h1, 4'b1010);

        //--------------------------------------------------------------------
        // Scenario 2  : 3-Byte Sparse Strobes (0b0111, 0b1011, 0b1101,
        //               0b1110)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: 3-Byte Sparse Strobes (1 byte masked per word) ---", target_version.name()), UVM_LOW)
        strb_seq = create_strb_seq("scen2_sparse_3b", 32'h0000_2000, 8'd3, 3'd2, 4'h2);
        strb_seq.wr_wstrb    = new[4];
        strb_seq.wr_wstrb[0] = 4'b0111;
        strb_seq.wr_wstrb[1] = 4'b1011;
        strb_seq.wr_wstrb[2] = 4'b1101;
        strb_seq.wr_wstrb[3] = 4'b1110;
        start_master_seq(strb_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 3  : Randomized STRB_SPARSE Multi-Beat Burst
        // Config      : 4 beats
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: Randomized STRB_SPARSE Burst (4 beats) ---", target_version.name()), UVM_LOW)
        strb_seq = create_strb_seq("scen3_rand_sparse", 32'h0000_3000, 8'd3, 3'd2, 4'h3, SEQ_PAIRS, STRB_SPARSE);
        start_master_seq(strb_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 4  : Narrow Halfword Sparse Strobes (1 byte active)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: Narrow Halfword Sparse Strobes ---", target_version.name()), UVM_LOW)
        run_single_mask_burst("scen4_halfword_low_sparse",  32'h0000_4000, 3'd1, 4'h4, 4'b0001);
        run_single_mask_burst("scen4_halfword_high_sparse", 32'h0000_4002, 3'd1, 4'h4, 4'b1000);

        //--------------------------------------------------------------------
        // Scenario 5  : Double-Strobe RAW Memory Isolation Test
        // Description : Step A: Pre-charge 0x5000 with 0x55555555 (full
        //               width) Step B: Sparse overwrite with 0xAAAAAAAA
        //               using wstrb=4'b1010 Step C: Read back 0x5000 ->
        //               Expected: 0xAA55AA55
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 5 [%s]: Double-Strobe RAW Isolation Test (0x5000) ---", target_version.name()), UVM_LOW)
        strb_seq = create_strb_seq("scen5_prep", 32'h0000_5000, 8'd0, 3'd2, 4'h5, SEQ_WRITE, STRB_FULL);
        start_master_seq(strb_seq, 0);
        run_single_mask_burst("scen5_sparse_patch", 32'h0000_5000, 3'd2, 4'h5, 4'b1010);

        //--------------------------------------------------------------------
        // Scenario 6  : Multi-Beat Sparse Burst
        // Config      : 8 beats, alternating patterns
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 6 [%s]: 8-Beat Alternating Sparse Burst (0x6000) ---", target_version.name()), UVM_LOW)
        strb_seq = create_strb_seq("scen6_8b_sparse", 32'h0000_6000, 8'd7, 3'd2, 4'h6);
        strb_seq.wr_wstrb = new[8];
        for (int unsigned b = 0; b < 8; b++)
            strb_seq.wr_wstrb[b] = (b % 2 == 0) ? 4'b0101 : 4'b1010;
        start_master_seq(strb_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 7  : Multi-ID Streaming Sparse Transfers
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 7 [%s]: Multi-ID Streaming Sparse Transfers ---", target_version.name()), UVM_LOW)
        if (target_version == AXI4) begin
            run_single_mask_burst("scen7_id8_sparse", 32'h0000_7000, 3'd2, 4'h8, 4'b0101);
            run_single_mask_burst("scen7_id9_sparse", 32'h0000_7004, 3'd2, 4'h9, 4'b1010);
        end else begin
            run_single_mask_burst("scen7_axi3_id7_sparse", 32'h0000_7000, 3'd2, 4'h7, 4'b0101);
            run_single_mask_burst("scen7_axi3_id8_sparse", 32'h0000_7004, 3'd2, 4'h8, 4'b1010);
        end

        `uvm_info(get_name(), "=== Sparse Write Strobe Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
