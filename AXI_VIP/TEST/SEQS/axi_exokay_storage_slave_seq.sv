//------------------------------------------------------------------------------
// File        : axi_exokay_storage_slave_seq.sv
// Component   : axi_exokay_storage_slave_seq
// Package     : axi_test_pkg
// Role        : Reactive Slave Sequence: EXOKAY / Multi-Error Page Map
// Author      : krishna.p
// Description : Subclass of axi_slave_base_seq matching STORAGE ref_model page map:
//               addr[11:8] == 4'hA -> EXOKAY, 4'hB -> SLVERR, 4'hC -> DECERR,
//               4'hD -> SLVERR BRESP and beat%4 cycling {OKAY,EXOKAY,SLVERR,DECERR} RRESP.
//------------------------------------------------------------------------------

`ifndef AXI_EXOKAY_STORAGE_SLAVE_SEQ_SV
`define AXI_EXOKAY_STORAGE_SLAVE_SEQ_SV

class axi_exokay_storage_slave_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_base_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_exokay_storage_slave_seq#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned exokay_cnt = 0;
    int unsigned err_cnt    = 0;

    function new(string name = "axi_exokay_storage_slave_seq");
        super.new(name);
    endfunction

    virtual function axi_resp_e hook_get_bresp(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        bit [3:0] page = req.axi_addr[11:8];
        case (page)
            4'hA: begin
                exokay_cnt++;
                return EXOKAY;
            end
            4'hB: begin
                err_cnt++;
                return SLVERR;
            end
            4'hC: begin
                err_cnt++;
                return DECERR;
            end
            4'hD: begin
                err_cnt++;
                return SLVERR;
            end
            default: return OKAY;
        endcase
    endfunction

    virtual function axi_resp_e hook_get_rresp(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req, int unsigned beat_idx);
        bit [3:0] page = req.axi_addr[11:8];
        case (page)
            4'hA: begin
                exokay_cnt++;
                return EXOKAY;
            end
            4'hB: begin
                err_cnt++;
                return SLVERR;
            end
            4'hC: begin
                err_cnt++;
                return DECERR;
            end
            4'hD: begin
                case (beat_idx % 4)
                    0: return OKAY;
                    1: begin
                        exokay_cnt++;
                        return EXOKAY;
                    end
                    2: begin
                        err_cnt++;
                        return SLVERR;
                    end
                    default: begin
                        err_cnt++;
                        return DECERR;
                    end
                endcase
            end
            default: return OKAY;
        endcase
    endfunction

endclass

`endif
