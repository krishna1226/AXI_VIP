//------------------------------------------------------------------------------
// File        : axi_err_resp_slave_seq.sv
// Component   : axi_err_resp_slave_seq
// Package     : axi_test_pkg
// Role        : Reactive Slave Sequence: Deterministic Error Response Injection
// Author      : krishna.p
// Description : Subclass of axi_slave_base_seq overriding hook_get_bresp() and
//               hook_get_rresp() (FEAT_SLV_15) using deterministic address-
//               region mapping for OKAY, SLVERR, and DECERR verification.
//------------------------------------------------------------------------------

`ifndef AXI_ERR_RESP_SLAVE_SEQ_SV
`define AXI_ERR_RESP_SLAVE_SEQ_SV

class axi_err_resp_slave_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_base_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_err_resp_slave_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Injection telemetry counters
    int unsigned b_okay_cnt   = 0;
    int unsigned b_slverr_cnt = 0;
    int unsigned b_decerr_cnt = 0;
    int unsigned r_okay_cnt   = 0;
    int unsigned r_slverr_cnt = 0;
    int unsigned r_decerr_cnt = 0;

    function new(string name = "axi_err_resp_slave_seq");
        super.new(name);
    endfunction

    // Address page [11:8] deterministically selects BRESP status:
    //   0x1 -> SLVERR, 0x2 -> DECERR, 0x3 -> SLVERR, others -> OKAY
    virtual function axi_resp_e hook_get_bresp(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        bit [3:0] page = req.axi_addr[11:8];
        if (page == 4'h1 || page == 4'h3) begin
            b_slverr_cnt++;
            return SLVERR;
        end else if (page == 4'h2) begin
            b_decerr_cnt++;
            return DECERR;
        end
        b_okay_cnt++;
        return OKAY;
    endfunction

    // Address page [11:8] deterministically selects per-beat RRESP status:
    //   0x1 -> alternating OKAY (even beats) / SLVERR (odd beats)
    //   0x2 -> DECERR on final beat (or beat 0 when len==0), OKAY otherwise
    //   0x3 -> DECERR on every beat
    //   others -> OKAY
    virtual function axi_resp_e hook_get_rresp(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req, int unsigned beat_idx);
        bit [3:0] page = req.axi_addr[11:8];
        if (page == 4'h1) begin
            if ((beat_idx & 1) == 1) begin
                r_slverr_cnt++;
                return SLVERR;
            end
            r_okay_cnt++;
            return OKAY;
        end else if (page == 4'h2) begin
            if (beat_idx == req.axi_len) begin
                r_decerr_cnt++;
                return DECERR;
            end
            r_okay_cnt++;
            return OKAY;
        end else if (page == 4'h3) begin
            r_decerr_cnt++;
            return DECERR;
        end
        r_okay_cnt++;
        return OKAY;
    endfunction

endclass

`endif
