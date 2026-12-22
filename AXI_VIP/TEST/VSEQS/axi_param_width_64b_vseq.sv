//------------------------------------------------------------------------------
// File        : axi_param_width_64b_vseq.sv
// Component   : axi_param_width_64b_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.5 64-Bit Addr/Data & 6-Bit ID Stress
// Author      : krishna.p
// Description : Validates compile-time width parameterization
//               (AXI_DEFAULT_ADDR_WIDTH=64, DATA_WIDTH=64, ID_WIDTH=6) with
//               8B transfers (axi_size=3), upper 64-bit addressing, 8-bit
//               WSTRB exact/sparse masking, and extended IDs (up to 6'h3F)
//               across AXI4 and AXI3 modes.
//------------------------------------------------------------------------------

`ifndef AXI_PARAM_WIDTH_64B_VSEQ_SV
`define AXI_PARAM_WIDTH_64B_VSEQ_SV

class axi_param_64b_master_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_param_64b_master_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e                   seq_version = AXI4;
    axi_trans_kind_e                t_kind      = WRITE;
    axi_burst_e                     t_burst     = INCR;
    bit [ADDR_WIDTH-1:0]            t_addr      = '0;
    bit [7:0]                       t_len       = '0;
    bit [2:0]                       t_size      = 3'd2;
    bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id        = '0;
    axi_strb_mode_e                 t_strb_mode = STRB_FULL;
    bit [DATA_WIDTH-1:0]            base_pattern = '0;
    bit                             use_pattern = 1'b0;
    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp_item;

    function new(string name = "axi_param_64b_master_seq");
        super.new(name);
    endfunction

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        uvm_sequence_item                             base_rsp;

        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("p64_item");
        start_item(item);
        if (!item.randomize() with {
            protocol_version == seq_version;
            axi_kind         == t_kind;
            axi_burst        == t_burst;
            axi_addr         == t_addr;
            axi_len          == t_len;
            axi_size         == t_size;
            axi_id           == t_id;
        }) begin
            `uvm_fatal("RNDERR", "axi_param_64b_master_seq randomization failed")
        end

        if (t_kind == WRITE) begin
            item.calculate_wstrb(t_strb_mode);
            if (use_pattern) begin
                for (int unsigned b = 0; b <= t_len; b++)
                    item.axi_data[b] = base_pattern + DATA_WIDTH'(b);
            end
        end

        finish_item(item);
        get_response(base_rsp);
        void'($cast(rsp_item, base_rsp));
    endtask

endclass

class axi_param_width_64b_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_param_width_64b_vseq)

    localparam int unsigned P_ADDR_W = `AXI_DEFAULT_ADDR_WIDTH;
    localparam int unsigned P_DATA_W = `AXI_DEFAULT_DATA_WIDTH;
    localparam int unsigned P_ID_W   = `AXI_DEFAULT_ID_WIDTH;
    localparam int unsigned P_STRB_W = `AXI_DEFAULT_STRB_WIDTH;

    axi_version_e target_version = AXI4;
    bit           expect_64b     = 1'b0;

    function new(string name = "axi_param_width_64b_vseq");
        super.new(name);
    endfunction

    protected virtual task run_64b_wr_rd_burst(
        input  axi_trans_kind_e                k,
        input  axi_burst_e                     burst,
        input  bit [P_ADDR_W-1:0]              addr,
        input  bit [7:0]                       len,
        input  bit [2:0]                       size,
        input  bit [P_ID_W-1:0]                id,
        input  axi_strb_mode_e                 strb_mode,
        input  bit                             use_pat,
        input  bit [P_DATA_W-1:0]              pat,
        output axi_master_item_base_t          rsp_out
    );
        axi_param_64b_master_seq#() seq = axi_param_64b_master_seq#()::type_id::create("p64_op");
        seq.seq_version  = target_version;
        seq.t_kind       = k;
        seq.t_burst      = burst;
        seq.t_addr       = addr;
        seq.t_len        = len;
        seq.t_size       = size;
        seq.t_id         = id;
        seq.t_strb_mode  = strb_mode;
        seq.use_pattern  = use_pat;
        seq.base_pattern = pat;
        start_master_seq(seq, 0);
        rsp_out = seq.rsp_item;
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_param_width_64b_vseq
    // Description : Validates compile-time width parameterization
    //               (AXI_DEFAULT_ADDR_WIDTH=64, DATA_WIDTH=64, ID_WIDTH=6)
    //               with 8B transfers (axi_size=3), upper 64-bit addressing,
    //               8-bit WSTRB exact/sparse masking, and extended IDs (up to
    //               6'h3F) across AXI4 and AXI3 modes.
    // Knobs       : P_ADDR_W=`AXI_DEFAULT_ADDR_WIDTH,
    //               P_DATA_W=`AXI_DEFAULT_DATA_WIDTH,
    //               P_ID_W=`AXI_DEFAULT_ID_WIDTH,
    //               P_STRB_W=`AXI_DEFAULT_STRB_WIDTH, target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        bit                      is_64b;
        bit [2:0]                full_size;
        bit [P_ADDR_W-1:0]       hi_base;
        bit [P_DATA_W-1:0]       pat_64;
        bit [P_ID_W-1:0]         id_a, id_b, id_c;
        axi_master_item_base_t   rsp;
        is_64b = (P_ADDR_W == 64 && P_DATA_W == 64 && P_ID_W == 6);

        if (expect_64b && !is_64b)
            `uvm_error("PARAM_64B_CFG", $sformatf(
                "Expected 64/64/6 widths with +EXPECT_64B=1, got ADDR=%0d DATA=%0d ID=%0d",
                P_ADDR_W, P_DATA_W, P_ID_W))

        `uvm_info(get_name(), $sformatf(
            "=== Starting Tier 7.5 Parameterized Width Sequence (%s | ADDR=%0db DATA=%0db ID=%0db STRB=%0db) ===",
            target_version.name(), P_ADDR_W, P_DATA_W, P_ID_W, P_STRB_W), UVM_LOW)

        start_all_slaves();

        full_size = is_64b ? 3'd3 : 3'd2;
        hi_base   = is_64b ? ((P_ADDR_W'(1) << 48) + P_ADDR_W'('h1000)) : P_ADDR_W'('h1000);
        pat_64    = is_64b ? ((P_DATA_W'(32'hCAFE_BABE) << 32) | P_DATA_W'(32'h1234_5670)) : P_DATA_W'(32'h1234_5670);
        id_a      = is_64b ? P_ID_W'('h15) : P_ID_W'('h5);
        id_b      = is_64b ? P_ID_W'('h2A) : P_ID_W'('hA);
        id_c      = is_64b ? P_ID_W'('h3F) : P_ID_W'('hF);

        // 1. Full bus-width INCR & WRAP (8B beats at 64b) to upper 64-bit address space & extended IDs
        run_64b_wr_rd_burst(WRITE, INCR, hi_base,                     8'd3, full_size, id_a, STRB_FULL,   1'b1, pat_64, rsp);
        run_64b_wr_rd_burst(WRITE, WRAP, hi_base + P_ADDR_W'('h80),   8'd3, full_size, id_b, STRB_EXACT,  1'b1, pat_64 + P_DATA_W'('h100), rsp);
        run_64b_wr_rd_burst(READ,  INCR, hi_base,                     8'd3, full_size, id_c, STRB_FULL,   1'b0, '0,     rsp);

        if (is_64b) begin
            for (int unsigned b = 0; b < 4; b++) begin
                bit [P_DATA_W-1:0] exp_d = pat_64 + P_DATA_W'(b);
                if (rsp == null || rsp.axi_data.size() <= b || rsp.axi_data[b] !== exp_d) begin
                    `uvm_error("DATA_64B_ERR", $sformatf(
                        "64-bit upper-address beat %0d mismatch: exp=0x%016h got=0x%016h",
                        b, exp_d, (rsp != null && rsp.axi_data.size() > b) ? rsp.axi_data[b] : P_DATA_W'(0)))
                end
            end
        end

        run_64b_wr_rd_burst(READ, WRAP, hi_base + P_ADDR_W'('h80), 8'd3, full_size, id_a, STRB_FULL, 1'b0, '0, rsp);

        // 2. Narrow 1B/2B/4B unaligned writes + sparse 8-bit WSTRB checks + readback verification
        run_64b_wr_rd_burst(WRITE, INCR, hi_base + P_ADDR_W'('h200), 8'd7, 3'd0, id_b, STRB_EXACT,  1'b0, '0, rsp);
        run_64b_wr_rd_burst(READ,  INCR, hi_base + P_ADDR_W'('h200), 8'd7, 3'd0, id_c, STRB_FULL,   1'b0, '0, rsp);

        run_64b_wr_rd_burst(WRITE, INCR, hi_base + P_ADDR_W'('h300), 8'd3, 3'd1, id_c, STRB_SPARSE, 1'b0, '0, rsp);
        run_64b_wr_rd_burst(READ,  INCR, hi_base + P_ADDR_W'('h300), 8'd3, 3'd1, id_a, STRB_FULL,   1'b0, '0, rsp);

        run_64b_wr_rd_burst(WRITE, INCR, hi_base + P_ADDR_W'('h404), 8'd3, 3'd2, id_b, STRB_SPARSE, 1'b0, '0, rsp);
        run_64b_wr_rd_burst(READ,  INCR, hi_base + P_ADDR_W'('h404), 8'd3, 3'd2, id_c, STRB_FULL,   1'b0, '0, rsp);

        // 3. Lower-to-upper 64-bit alias separation check, base_id (<16), and explicit 4GB boundary (bit[32]==1)
        run_64b_wr_rd_burst(WRITE, INCR, P_ADDR_W'('h1000), 8'd1, full_size, P_ID_W'('h5), STRB_FULL, 1'b1, P_DATA_W'('h55AA_55AA), rsp);
        run_64b_wr_rd_burst(READ,  INCR, P_ADDR_W'('h1000), 8'd1, full_size, P_ID_W'('h6), STRB_FULL, 1'b0, '0, rsp);
        if (is_64b) begin
            bit [P_ADDR_W-1:0] addr_4gb = P_ADDR_W'(1) << 32;
            run_64b_wr_rd_burst(WRITE, INCR, addr_4gb, 8'd1, full_size, id_a, STRB_FULL, 1'b1, P_DATA_W'('hA5A5_5A5A), rsp);
            run_64b_wr_rd_burst(READ,  INCR, addr_4gb, 8'd1, full_size, id_b, STRB_FULL, 1'b0, '0, rsp);
            run_64b_wr_rd_burst(READ,  INCR, hi_base,  8'd3, full_size, id_c, STRB_FULL, 1'b0, '0, rsp);
            if (rsp == null || rsp.axi_data.size() == 0 || rsp.axi_data[0] !== pat_64) begin
                `uvm_error("ADDR_ALIAS_64B", $sformatf(
                    "64-bit upper address aliased by lower 0x1000 write: exp=0x%016h got=0x%016h",
                    pat_64, (rsp != null && rsp.axi_data.size() > 0) ? rsp.axi_data[0] : P_DATA_W'(0)))
            end
        end

        `uvm_info(get_name(), "=== Tier 7.5 Parameterized Width Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
