//------------------------------------------------------------------------------
// File        : axi_exokay_storage_vseq.sv
// Component   : axi_exokay_storage_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 2.15 EXOKAY & STORAGE Response Prediction
// Author      : krishna.p
// Description : Exercises EXOKAY, SLVERR, DECERR, and beat-cycling RRESP in
//               STORAGE mode with enable_storage_err_map=1 across AXI4 and AXI3,
//               verifying BRESP/RRESP, is_error propagation, and scoreboard match.
//------------------------------------------------------------------------------

`ifndef AXI_EXOKAY_STORAGE_VSEQ_SV
`define AXI_EXOKAY_STORAGE_VSEQ_SV

class axi_exokay_storage_master_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_exokay_storage_master_seq#(ADDR_WIDTH, DATA_WIDTH))

    axi_version_e seq_version = AXI4;
    int unsigned  tx_count    = 0;
    int unsigned  err_tx_cnt  = 0;

    function new(string name = "axi_exokay_storage_master_seq");
        super.new(name);
    endfunction

    protected task run_pair(
        bit [ADDR_WIDTH-1:0] addr,
        bit [7:0]            len,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id,
        axi_resp_e           exp_bresp,
        bit                  exp_err
    );
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) wr_item;
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rd_item;
        uvm_sequence_item rsp;
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) wr_rsp, rd_rsp;
        bit [2:0] bus_size = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);

        wr_item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("exo_wr");
        start_item(wr_item);
        if (!wr_item.randomize() with {
            protocol_version == seq_version;
            axi_kind         == WRITE;
            axi_addr         == addr;
            axi_len          == len;
            axi_size         == bus_size;
            axi_burst        == INCR;
            axi_id           == id;
        }) `uvm_fatal("RNDERR", "EXOKAY write randomization failed")
        wr_item.calculate_wstrb(STRB_FULL);
        finish_item(wr_item);
        get_response(rsp);
        void'($cast(wr_rsp, rsp));
        tx_count++;
        if (wr_rsp.axi_bresp !== exp_bresp || wr_rsp.is_error !== exp_err) begin
            `uvm_error("EXO_WR_MISMATCH", $sformatf(
                "Addr=0x%08h BRESP exp=%s act=%s is_error exp=%0b act=%0b",
                addr, exp_bresp.name(), wr_rsp.axi_bresp.name(), exp_err, wr_rsp.is_error))
        end
        if (wr_rsp.is_error) err_tx_cnt++;

        rd_item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("exo_rd");
        start_item(rd_item);
        if (!rd_item.randomize() with {
            protocol_version == seq_version;
            axi_kind         == READ;
            axi_addr         == addr;
            axi_len          == len;
            axi_size         == bus_size;
            axi_burst        == INCR;
            axi_id           == id;
        }) `uvm_fatal("RNDERR", "EXOKAY read randomization failed")
        finish_item(rd_item);
        get_response(rsp);
        void'($cast(rd_rsp, rsp));
        tx_count++;
        for (int unsigned b = 0; b <= len; b++) begin
            axi_resp_e exp_r = OKAY;
            case (addr[11:8])
                4'hA: exp_r = EXOKAY;
                4'hB: exp_r = SLVERR;
                4'hC: exp_r = DECERR;
                4'hD: begin
                    case (b % 4)
                        0: exp_r = OKAY;
                        1: exp_r = EXOKAY;
                        2: exp_r = SLVERR;
                        default: exp_r = DECERR;
                    endcase
                end
                default: exp_r = OKAY;
            endcase
            if (rd_rsp.axi_rresp.size() <= b || rd_rsp.axi_rresp[b] !== exp_r) begin
                `uvm_error("EXO_RRESP_MISMATCH", $sformatf(
                    "Addr=0x%08h beat %0d RRESP mismatch: exp=%s act=%s",
                    addr, b, exp_r.name(), (rd_rsp.axi_rresp.size() > b) ? rd_rsp.axi_rresp[b].name() : "OOB"))
            end
        end
        if (rd_rsp.is_error !== exp_err) begin
            `uvm_error("EXO_RD_ERR_FLAG", $sformatf(
                "Addr=0x%08h read is_error mismatch: exp=%0b act=%0b",
                addr, exp_err, rd_rsp.is_error))
        end
        if (rd_rsp.is_error) err_tx_cnt++;
    endtask

    virtual task body();
        set_response_queue_depth(-1);
        run_pair('h0000_1000, 8'd3, 'h0, OKAY,   1'b0);
        run_pair('h0000_1A00, 8'd3, 'h1, EXOKAY, 1'b1);
        run_pair('h0000_1B00, 8'd3, 'h2, SLVERR, 1'b1);
        run_pair('h0000_1C00, 8'd3, 'h3, DECERR, 1'b1);
        run_pair('h0000_1D00, 8'd7, 'h4, SLVERR, 1'b1);
    endtask

endclass

class axi_exokay_storage_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_exokay_storage_vseq)

    axi_version_e                 target_version = AXI4;
    axi_exokay_storage_slave_seq#() slv_seq;
    int unsigned                  total_tx  = 0;
    int unsigned                  err_tx    = 0;

    function new(string name = "axi_exokay_storage_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_exokay_storage_vseq
    // Description : Exercises EXOKAY, SLVERR, DECERR, and beat-cycling RRESP
    //               in STORAGE mode with enable_storage_err_map=1 across AXI4
    //               and AXI3, verifying BRESP/RRESP, is_error propagation,
    //               and scoreboard match.
    // Knobs       : target_version=AXI4, slv_seq, total_tx=0, err_tx=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_exokay_storage_master_seq#() mst_seq;
        slv_seq = axi_exokay_storage_slave_seq#()::type_id::create("exokay_slv_seq");
        fork
            start_slave_seq(slv_seq, 0);
        join_none

        mst_seq = axi_exokay_storage_master_seq#()::type_id::create("exokay_mst_seq");
        mst_seq.seq_version = target_version;
        start_master_seq(mst_seq, 0);

        total_tx = mst_seq.tx_count;
        err_tx   = mst_seq.err_tx_cnt;
        `uvm_info(get_name(), $sformatf("Tier 2.15 completed (%s): total_tx=%0d err_tx=%0d slv_exokay=%0d",
                                        target_version.name(), total_tx, err_tx, slv_seq.exokay_cnt), UVM_LOW)
    endtask

endclass

`endif
