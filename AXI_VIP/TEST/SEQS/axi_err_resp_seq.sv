//------------------------------------------------------------------------------
// File        : axi_err_resp_seq.sv
// Component   : axi_err_resp_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Tier 5.1 Error Response Verification
// Author      : krishna.p
// Description : Layer 1 master sequence issuing writes and reads to OKAY,
//               SLVERR, and DECERR address regions across INCR, WRAP, and
//               FIXED bursts and verifying exact harvested BRESP/RRESP status.
//------------------------------------------------------------------------------

`ifndef AXI_ERR_RESP_SEQ_SV
`define AXI_ERR_RESP_SEQ_SV

class axi_err_resp_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_err_resp_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e seq_version = AXI4;

    // Telemetry counters
    int unsigned total_dispatched = 0;
    int unsigned total_harvested  = 0;
    int unsigned okay_seen        = 0;
    int unsigned wr_slverr_seen   = 0;
    int unsigned wr_decerr_seen   = 0;
    int unsigned rd_slverr_seen   = 0;
    int unsigned rd_decerr_seen   = 0;

    function new(string name = "axi_err_resp_seq");
        super.new(name);
    endfunction

    protected function axi_resp_e expected_bresp(bit [ADDR_WIDTH-1:0] addr);
        bit [3:0] page = addr[11:8];
        if (page == 4'h1 || page == 4'h3) return SLVERR;
        if (page == 4'h2)                 return DECERR;
        return OKAY;
    endfunction

    protected function axi_resp_e expected_rresp(bit [ADDR_WIDTH-1:0] addr, bit [7:0] len, int unsigned beat_idx);
        bit [3:0] page = addr[11:8];
        if (page == 4'h1) return ((beat_idx & 1) == 1) ? SLVERR : OKAY;
        if (page == 4'h2) return (beat_idx == len) ? DECERR : OKAY;
        if (page == 4'h3) return DECERR;
        return OKAY;
    endfunction

    protected function void verify_rsp(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp);
        if (rsp == null) begin
            `uvm_error("ERR_RSP_NULL", "Harvested null master response item")
            return;
        end
        if (rsp.axi_kind == WRITE) begin
            axi_resp_e exp_b = expected_bresp(rsp.axi_addr);
            if (rsp.axi_bresp !== exp_b) begin
                `uvm_error("ERR_BRESP_MISMATCH", $sformatf(
                    "BRESP mismatch at addr=0x%08h id=0x%0x: exp=%s act=%s",
                    rsp.axi_addr, rsp.axi_id, exp_b.name(), rsp.axi_bresp.name()))
            end
            if (rsp.axi_bresp == OKAY)        okay_seen++;
            else if (rsp.axi_bresp == SLVERR) wr_slverr_seen++;
            else if (rsp.axi_bresp == DECERR) wr_decerr_seen++;
        end else begin
            if (rsp.axi_rresp.size() != (rsp.axi_len + 1)) begin
                `uvm_error("ERR_RRESP_SIZE", $sformatf(
                    "RRESP array size mismatch at addr=0x%08h: exp=%0d act=%0d",
                    rsp.axi_addr, rsp.axi_len + 1, rsp.axi_rresp.size()))
                return;
            end
            for (int unsigned b = 0; b <= rsp.axi_len; b++) begin
                axi_resp_e exp_r = expected_rresp(rsp.axi_addr, rsp.axi_len, b);
                if (rsp.axi_rresp[b] !== exp_r) begin
                    `uvm_error("ERR_RRESP_MISMATCH", $sformatf(
                        "Beat %0d RRESP mismatch at addr=0x%08h id=0x%0x: exp=%s act=%s",
                        b, rsp.axi_addr, rsp.axi_id, exp_r.name(), rsp.axi_rresp[b].name()))
                end
                if (rsp.axi_rresp[b] == OKAY)        okay_seen++;
                else if (rsp.axi_rresp[b] == SLVERR) rd_slverr_seen++;
                else if (rsp.axi_rresp[b] == DECERR) rd_decerr_seen++;
            end
        end
    endfunction

    protected task issue_single(
        axi_trans_kind_e     kind,
        bit [ADDR_WIDTH-1:0] addr,
        bit [7:0]            len,
        bit [2:0]            size,
        axi_burst_e          burst,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id
    );
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("err_item");
        start_item(item);
        if (!item.randomize() with {
            protocol_version == seq_version;
            axi_kind         == kind;
            axi_addr         == addr;
            axi_len          == len;
            axi_size         == size;
            axi_burst        == burst;
            axi_id           == id;
        }) begin
            `uvm_fatal("RNDERR", $sformatf("Randomization failed for %s addr=0x%08h", kind.name(), addr))
        end
        if (kind == WRITE) item.calculate_wstrb(STRB_FULL);
        total_dispatched++;
        finish_item(item);

        get_response(rsp);
        verify_rsp(rsp);
        total_harvested++;
    endtask

    virtual task body();
        total_dispatched = 0;
        total_harvested  = 0;
        okay_seen        = 0;
        wr_slverr_seen   = 0;
        wr_decerr_seen   = 0;
        rd_slverr_seen   = 0;
        rd_decerr_seen   = 0;

        set_response_queue_depth(-1);

        // 1. Directed OKAY baseline
        issue_single(WRITE, 32'h0000_1000, 8'd3, 3'd2, INCR, 4'h0);
        issue_single(READ,  32'h0000_1000, 8'd3, 3'd2, INCR, 4'h0);

        // 2. Directed BRESP SLVERR & DECERR across INCR, WRAP, FIXED
        issue_single(WRITE, 32'h0000_1100, 8'd0, 3'd2, INCR,  4'h1);
        issue_single(WRITE, 32'h0000_1120, 8'd3, 3'd2, WRAP,  4'h2);
        issue_single(WRITE, 32'h0000_1200, 8'd0, 3'd2, INCR,  4'h3);
        issue_single(WRITE, 32'h0000_1220, 8'd3, 3'd2, FIXED, 4'h4);
        issue_single(WRITE, 32'h0000_1300, 8'd3, 3'd2, INCR,  4'h5);

        // 3. Directed per-beat RRESP SLVERR & DECERR (odd-beat SLVERR, final-beat DECERR, all-beat DECERR)
        issue_single(READ,  32'h0000_1100, 8'd3, 3'd2, INCR, 4'h6);
        issue_single(READ,  32'h0000_1140, 8'd7, 3'd2, INCR, 4'h7);
        issue_single(READ,  32'h0000_1200, 8'd0, 3'd2, INCR, 4'h8);
        issue_single(READ,  32'h0000_1240, 8'd3, 3'd2, WRAP, 4'h9);
        issue_single(READ,  32'h0000_1300, 8'd3, 3'd2, INCR, 4'hA);

        // 4. Pipelined concurrent mixed error responses (8 WR + 8 RD across all 4 pages)
        fork
            begin : pipe_err_dispatch
                for (int unsigned i = 0; i < 16; i++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    bit [3:0]            page_sel = i[1:0];
                    bit [ADDR_WIDTH-1:0] p_addr   = 32'h0000_1000 | (page_sel << 8) | ((i >> 2) << 5);
                    axi_trans_kind_e     p_kind   = (i[2] == 1'b0) ? WRITE : READ;
                    item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("pipe_err_%0d", i));
                    start_item(item);
                    if (!item.randomize() with {
                        protocol_version == seq_version;
                        axi_kind         == p_kind;
                        axi_addr         == p_addr;
                        axi_len          == 8'd3;
                        axi_size         == 3'd2;
                        axi_burst        == INCR;
                        axi_id           == i[3:0];
                    }) begin
                        `uvm_fatal("RNDERR", $sformatf("Pipelined error item %0d randomization failed", i))
                    end
                    if (p_kind == WRITE) item.calculate_wstrb(STRB_FULL);
                    total_dispatched++;
                    finish_item(item);
                end
            end

            begin : pipe_err_harvest
                for (int unsigned i = 0; i < 16; i++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                    get_response(rsp);
                    verify_rsp(rsp);
                    total_harvested++;
                end
            end
        join

        `uvm_info(get_name(), $sformatf(
            "Error Response Summary (%s): txns=%0d/%0d | okay=%0d wr_slverr=%0d wr_decerr=%0d rd_slverr=%0d rd_decerr=%0d",
            seq_version.name(), total_harvested, total_dispatched,
            okay_seen, wr_slverr_seen, wr_decerr_seen, rd_slverr_seen, rd_decerr_seen), UVM_LOW)

        if (okay_seen == 0 || wr_slverr_seen == 0 || wr_decerr_seen == 0 ||
            rd_slverr_seen == 0 || rd_decerr_seen == 0 || total_harvested != total_dispatched) begin
            `uvm_error("ERR_RESP_COV_FAIL", "Incomplete error response status coverage or harvest mismatch")
        end
    endtask

endclass

`endif
