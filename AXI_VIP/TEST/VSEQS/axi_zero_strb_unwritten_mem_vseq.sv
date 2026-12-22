//------------------------------------------------------------------------------
// File        : axi_zero_strb_unwritten_mem_vseq.sv
// Component   : axi_zero_strb_unwritten_mem_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.4 Zero-WSTRB & Unwritten Memory
// Author      : krishna.p
// Description : Pre-charges STORAGE memory with 0xAA55_AA55, drives full and
//               mixed WSTRB=='0 writes, page-edge INCR (0x0FF8..0x0FFF) and
//               narrow WRAP (0x1FFE..0x1FF8) bursts, and reads unwritten
//               sparse addresses confirming 8'h00 default invariants.
//------------------------------------------------------------------------------

`ifndef AXI_ZERO_STRB_UNWRITTEN_MEM_VSEQ_SV
`define AXI_ZERO_STRB_UNWRITTEN_MEM_VSEQ_SV

class axi_wstrb_corner_master_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_wstrb_corner_master_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e                   seq_version = AXI4;
    axi_trans_kind_e                t_kind      = WRITE;
    axi_burst_e                     t_burst     = INCR;
    bit [ADDR_WIDTH-1:0]            t_addr      = '0;
    bit [7:0]                       t_len       = '0;
    bit [2:0]                       t_size      = 3'd2;
    bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id        = '0;
    bit [DATA_WIDTH-1:0]            t_data[];
    bit [(DATA_WIDTH/8)-1:0]        t_strb[];
    bit                             use_explicit_strb = 1'b0;
    bit                             use_explicit_data = 1'b0;
    axi_strb_mode_e                 t_strb_mode = STRB_FULL;
    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp_item;

    function new(string name = "axi_wstrb_corner_master_seq");
        super.new(name);
    endfunction

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        uvm_sequence_item                             base_rsp;

        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("wstrb_corner_item");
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
            `uvm_fatal("RNDERR", "axi_wstrb_corner_master_seq item randomization failed")
        end

        if (t_kind == WRITE) begin
            item.calculate_wstrb(t_strb_mode);
            if (use_explicit_data) begin
                for (int unsigned b = 0; b <= t_len && b < t_data.size(); b++)
                    item.axi_data[b] = t_data[b];
            end
            if (use_explicit_strb) begin
                for (int unsigned b = 0; b <= t_len && b < t_strb.size(); b++)
                    item.axi_wstrb[b] = t_strb[b];
            end
        end

        finish_item(item);
        get_response(base_rsp);
        void'($cast(rsp_item, base_rsp));
    endtask

endclass

class axi_zero_strb_unwritten_mem_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_zero_strb_unwritten_mem_vseq)

    axi_version_e target_version = AXI4;

    function new(string name = "axi_zero_strb_unwritten_mem_vseq");
        super.new(name);
    endfunction

    protected virtual task run_zero_strb_burst(
        input  axi_trans_kind_e      k,
        input  axi_burst_e           burst,
        input  bit [31:0]            addr,
        input  bit [7:0]             len,
        input  bit [2:0]             size,
        input  bit [3:0]             id,
        input  bit                   exp_data_en,
        input  bit [31:0]            fill_word,
        input  bit                   exp_strb_en,
        input  bit [3:0]             strb0,
        input  bit [3:0]             strb1,
        input  bit [3:0]             strb2,
        input  bit [3:0]             strb3,
        output axi_master_item_base_t rsp_out
    );
        axi_wstrb_corner_master_seq#() seq = axi_wstrb_corner_master_seq#()::type_id::create("corner_op");
        seq.seq_version       = target_version;
        seq.t_kind            = k;
        seq.t_burst           = burst;
        seq.t_addr            = addr;
        seq.t_len             = len;
        seq.t_size            = size;
        seq.t_id              = id;
        seq.t_strb_mode       = STRB_EXACT;
        seq.use_explicit_data = exp_data_en;
        seq.use_explicit_strb = exp_strb_en;

        if (exp_data_en) begin
            seq.t_data = new[len + 1];
            for (int unsigned b = 0; b <= len; b++) seq.t_data[b] = fill_word;
        end
        if (exp_strb_en) begin
            seq.t_strb = new[len + 1];
            for (int unsigned b = 0; b <= len; b++) begin
                case (b % 4)
                    0: seq.t_strb[b] = strb0;
                    1: seq.t_strb[b] = strb1;
                    2: seq.t_strb[b] = strb2;
                    default: seq.t_strb[b] = strb3;
                endcase
            end
        end

        start_master_seq(seq, 0);
        rsp_out = seq.rsp_item;
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_zero_strb_unwritten_mem_vseq
    // Description : Pre-charges STORAGE memory with 0xAA55_AA55, drives full
    //               and mixed WSTRB=='0 writes, page-edge INCR
    //               (0x0FF8..0x0FFF) and narrow WRAP (0x1FFE..0x1FF8) bursts,
    //               and reads unwritten sparse addresses confirming 8'h00
    //               default invariants.
    // Knobs       : target_version=AXI4
    //--------------------------------------------------------------------------
    virtual task body();
        axi_master_item_base_t rsp;
        `uvm_info(get_name(), $sformatf(
            "=== Starting Tier 7.4 Zero-WSTRB & Unwritten Memory Sequence (%s) ===",
            target_version.name()), UVM_LOW)

        start_all_slaves();

        // Pre-charge target addresses with 0xAA55_AA55
        run_zero_strb_burst(WRITE, INCR, 32'h0000_1000, 8'd3, 3'd2, 4'h0, 1'b1, 32'hAA55_AA55, 1'b1, 4'hF, 4'hF, 4'hF, 4'hF, rsp);
        run_zero_strb_burst(WRITE, INCR, 32'h0000_1040, 8'd0, 3'd2, 4'h1, 1'b1, 32'hAA55_AA55, 1'b1, 4'hF, 4'hF, 4'hF, 4'hF, rsp);
        run_zero_strb_burst(WRITE, INCR, 32'h0000_1080, 8'd3, 3'd2, 4'h2, 1'b1, 32'hAA55_AA55, 1'b1, 4'hF, 4'hF, 4'hF, 4'hF, rsp);

        // 1. All-zero WSTRB=='0 writes (4-beat burst + single-beat) must leave 0xAA55_AA55 untouched
        run_zero_strb_burst(WRITE, INCR, 32'h0000_1000, 8'd3, 3'd2, 4'h3, 1'b1, 32'hDEAD_BEEF, 1'b1, 4'h0, 4'h0, 4'h0, 4'h0, rsp);
        run_zero_strb_burst(WRITE, INCR, 32'h0000_1040, 8'd0, 3'd2, 4'h4, 1'b1, 32'h1234_5678, 1'b1, 4'h0, 4'h0, 4'h0, 4'h0, rsp);

        run_zero_strb_burst(READ, INCR, 32'h0000_1000, 8'd3, 3'd2, 4'h5, 1'b0, 32'h0, 1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);
        for (int unsigned b = 0; b < 4; b++) begin
            if (rsp == null || rsp.axi_data.size() <= b || rsp.axi_data[b] !== 32'hAA55_AA55) begin
                `uvm_error("ZERO_STRB_ERR", $sformatf(
                    "Full zero-WSTRB burst modified beat %0d: exp=0xAA55AA55 got=0x%08h",
                    b, (rsp != null && rsp.axi_data.size() > b) ? rsp.axi_data[b] : 32'h0))
            end
        end

        run_zero_strb_burst(READ, INCR, 32'h0000_1040, 8'd0, 3'd2, 4'h6, 1'b0, 32'h0, 1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);
        if (rsp == null || rsp.axi_data.size() == 0 || rsp.axi_data[0] !== 32'hAA55_AA55) begin
            `uvm_error("ZERO_STRB_ERR", "Single-beat zero-WSTRB write modified pre-charged word")
        end

        // 2. Mixed-beat zero & partial WSTRB burst: {0x0, 0xA, 0x0, 0xF} over 0xAA55_AA55 with 0x1122_3344
        run_zero_strb_burst(WRITE, INCR, 32'h0000_1080, 8'd3, 3'd2, 4'h7, 1'b1, 32'h1122_3344, 1'b1, 4'h0, 4'hA, 4'h0, 4'hF, rsp);
        run_zero_strb_burst(READ,  INCR, 32'h0000_1080, 8'd3, 3'd2, 4'h8, 1'b0, 32'h0,         1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);
        if (rsp == null || rsp.axi_data.size() < 4 ||
            rsp.axi_data[0] !== 32'hAA55_AA55 || rsp.axi_data[1] !== 32'h1155_3355 ||
            rsp.axi_data[2] !== 32'hAA55_AA55 || rsp.axi_data[3] !== 32'h1122_3344) begin
            `uvm_error("MIX_STRB_ERR", $sformatf(
                "Mixed zero/partial WSTRB mismatch: b0=0x%08h b1=0x%08h b2=0x%08h b3=0x%08h",
                (rsp != null && rsp.axi_data.size() > 0) ? rsp.axi_data[0] : 32'h0,
                (rsp != null && rsp.axi_data.size() > 1) ? rsp.axi_data[1] : 32'h0,
                (rsp != null && rsp.axi_data.size() > 2) ? rsp.axi_data[2] : 32'h0,
                (rsp != null && rsp.axi_data.size() > 3) ? rsp.axi_data[3] : 32'h0))
        end

        // 3. Page-edge narrow INCR (0x0FF8..0x0FFF) and page-edge narrow WRAP (0x1FFE -> 0x1FF8..0x1FFC)
        run_zero_strb_burst(WRITE, INCR, 32'h0000_0FF8, 8'd3, 3'd1, 4'h9, 1'b0, 32'h0, 1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);
        run_zero_strb_burst(READ,  INCR, 32'h0000_0FF8, 8'd3, 3'd1, 4'hA, 1'b0, 32'h0, 1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);

        run_zero_strb_burst(WRITE, WRAP, 32'h0000_1FFE, 8'd3, 3'd1, 4'hB, 1'b0, 32'h0, 1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);
        run_zero_strb_burst(READ,  INCR, 32'h0000_1FF8, 8'd1, 3'd2, 4'hC, 1'b0, 32'h0, 1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);

        // 4. Unwritten sparse reads must return 0x0000_0000 (8'h00 per byte lane)
        run_zero_strb_burst(READ, INCR, 32'h0000_5000, 8'd3, 3'd2, 4'hD, 1'b0, 32'h0, 1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);
        for (int unsigned b = 0; b < 4; b++) begin
            if (rsp == null || rsp.axi_data.size() <= b || rsp.axi_data[b] !== 32'h0000_0000) begin
                `uvm_error("UNWRITTEN_ERR", $sformatf(
                    "Unwritten address 0x5000 beat %0d returned non-zero 0x%08h",
                    b, (rsp != null && rsp.axi_data.size() > b) ? rsp.axi_data[b] : 32'hDEAD_DEAD))
            end
        end

        run_zero_strb_burst(READ, INCR, 32'h0000_7A00, 8'd7, 3'd2, 4'hE, 1'b0, 32'h0, 1'b0, 4'h0, 4'h0, 4'h0, 4'h0, rsp);
        for (int unsigned b = 0; b < 8; b++) begin
            if (rsp == null || rsp.axi_data.size() <= b || rsp.axi_data[b] !== 32'h0000_0000) begin
                `uvm_error("UNWRITTEN_ERR", $sformatf(
                    "Unwritten address 0x7A00 beat %0d returned non-zero 0x%08h",
                    b, (rsp != null && rsp.axi_data.size() > b) ? rsp.axi_data[b] : 32'hDEAD_DEAD))
            end
        end

        `uvm_info(get_name(), "=== Tier 7.4 Zero-WSTRB & Unwritten Memory Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
