//------------------------------------------------------------------------------
// File        : axi_raw_hazard_vseq.sv
// Component   : axi_raw_hazard_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Slave RAW Hazard Interlock Verification
// Author      : krishna.p
// Description : Virtual sequence executing 6 RAW hazard scenarios across AXI4
//               and AXI3: exact start collision, interior beat overlap,
//               tail-byte sub-word overlap, disjoint non-hazard, 3x multi-read
//               deferral stack, and back-to-back 2-write overlap.
//------------------------------------------------------------------------------

`ifndef AXI_RAW_HAZARD_VSEQ_SV
`define AXI_RAW_HAZARD_VSEQ_SV

class axi_raw_hazard_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_raw_hazard_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    function new(string name = "axi_raw_hazard_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_raw_hazard_vseq
    // Description : Executing 6 RAW hazard scenarios across AXI4 and AXI3:
    //               exact start collision, interior beat overlap, tail-byte
    //               sub-word overlap, disjoint non-hazard, 3x multi-read
    //               deferral stack, and back-to-back 2-write overlap.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_raw_hazard_seq#() raw_seq;

        `uvm_info(get_name(), $sformatf("=== Starting RAW Hazard Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Scenario 1  : Exact Start-Address RAW Collision [0x1000..0x101F]
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 1 [%s]: Exact Start-Address RAW Collision (0x1000) ---",
                                        target_version.name()), UVM_LOW)
        raw_seq = axi_raw_hazard_seq#()::type_id::create("scen1_exact_raw");
        raw_seq.seq_version = target_version;
        raw_seq.hazard_mode = 0;
        raw_seq.wr_addr     = 32'h0000_1000;
        raw_seq.wr_len      = 7;
        raw_seq.wr_size     = 2;
        raw_seq.wr_id       = 4'h1;
        raw_seq.rd_addr     = 32'h0000_1000;
        raw_seq.rd_len      = 3;
        raw_seq.rd_size     = 2;
        raw_seq.rd_id       = 4'h2;
        start_master_seq(raw_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 2  : Interior Beat Overlap (Write 0x2000..0x201F, Read
        //               0x2010..0x2017)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 2 [%s]: Interior Beat Overlap (0x2000 / 0x2010) ---",
                                        target_version.name()), UVM_LOW)
        raw_seq = axi_raw_hazard_seq#()::type_id::create("scen2_interior_raw");
        raw_seq.seq_version = target_version;
        raw_seq.hazard_mode = 0;
        raw_seq.wr_addr     = 32'h0000_2000;
        raw_seq.wr_len      = 7;
        raw_seq.wr_size     = 2;
        raw_seq.wr_id       = 4'h3;
        raw_seq.rd_addr     = 32'h0000_2010;
        raw_seq.rd_len      = 1;
        raw_seq.rd_size     = 2;
        raw_seq.rd_id       = 4'h4;
        start_master_seq(raw_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 3  : Tail-Byte Sub-Word Overlap (Write 0x3000..0x300F, 1B
        //               Read 0x300F)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 3 [%s]: Tail-Byte Sub-Word Overlap (0x3000 / 0x300F) ---",
                                        target_version.name()), UVM_LOW)
        raw_seq = axi_raw_hazard_seq#()::type_id::create("scen3_tail_byte_raw");
        raw_seq.seq_version = target_version;
        raw_seq.hazard_mode = 0;
        raw_seq.wr_addr     = 32'h0000_3000;
        raw_seq.wr_len      = 3;
        raw_seq.wr_size     = 2;
        raw_seq.wr_id       = 4'h5;
        raw_seq.rd_addr     = 32'h0000_300F;
        raw_seq.rd_len      = 0;
        raw_seq.rd_size     = 0; // 1 byte at upper lane of beat 3
        raw_seq.rd_id       = 4'h6;
        start_master_seq(raw_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 4  : Non-Colliding Disjoint Read (Write 0x4000..0x401F,
        //               Read 0x4100)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 4 [%s]: Non-Colliding Disjoint Read (0x4000 / 0x4100) ---",
                                        target_version.name()), UVM_LOW)
        raw_seq = axi_raw_hazard_seq#()::type_id::create("scen4_disjoint");
        raw_seq.seq_version = target_version;
        raw_seq.hazard_mode = 0;
        raw_seq.wr_addr     = 32'h0000_4000;
        raw_seq.wr_len      = 7;
        raw_seq.wr_size     = 2;
        raw_seq.wr_id       = 4'h7;
        raw_seq.rd_addr     = 32'h0000_4100;
        raw_seq.rd_len      = 0;
        raw_seq.rd_size     = 2;
        raw_seq.rd_id       = 4'h8;
        start_master_seq(raw_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 5  : 3x Multi-Read Deferral Stack on Single Active Write
        //               (0x5000..0x501F)
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 5 [%s]: 3x Multi-Read Deferral Stack (0x5000) ---",
                                        target_version.name()), UVM_LOW)
        raw_seq = axi_raw_hazard_seq#()::type_id::create("scen5_multi_rd_stack");
        raw_seq.seq_version = target_version;
        raw_seq.hazard_mode = 1;
        raw_seq.wr_addr     = 32'h0000_5000;
        raw_seq.wr_len      = 7;
        raw_seq.wr_size     = 2;
        raw_seq.wr_id       = 4'h9;
        raw_seq.rd_addr     = 32'h0000_5000;
        raw_seq.rd_addr2    = 32'h0000_5008;
        raw_seq.rd_addr3    = 32'h0000_5018;
        raw_seq.rd_len      = 0;
        raw_seq.rd_size     = 2;
        raw_seq.rd_id       = 4'hA;
        start_master_seq(raw_seq, 0);

        //--------------------------------------------------------------------
        // Scenario 6  : Back-to-Back 2-Write Overlap
        // Config      : 0x6000 8-beat + 0x6008 4-beat + Read 0x6000 8-beat
        //--------------------------------------------------------------------
        `uvm_info(get_name(), $sformatf("--- Scenario 6 [%s]: Back-to-Back 2-Write Overlap (0x6000) ---",
                                        target_version.name()), UVM_LOW)
        raw_seq = axi_raw_hazard_seq#()::type_id::create("scen6_double_wr_raw");
        raw_seq.seq_version = target_version;
        raw_seq.hazard_mode = 2;
        raw_seq.wr_addr     = 32'h0000_6000;
        raw_seq.wr_len      = 7;
        raw_seq.wr_size     = 2;
        raw_seq.wr_id       = 4'hD;
        raw_seq.wr2_addr    = 32'h0000_6008;
        raw_seq.wr2_len     = 3;
        raw_seq.wr2_size    = 2;
        raw_seq.wr2_id      = 4'hE;
        raw_seq.rd_addr     = 32'h0000_6000;
        raw_seq.rd_len      = 7;
        raw_seq.rd_size     = 2;
        raw_seq.rd_id       = 4'hF;
        start_master_seq(raw_seq, 0);

        `uvm_info(get_name(), "=== RAW Hazard Virtual Sequence Completed All Scenarios ===", UVM_LOW)
    endtask

endclass

`endif
