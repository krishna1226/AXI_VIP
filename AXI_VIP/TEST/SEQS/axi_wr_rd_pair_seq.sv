//------------------------------------------------------------------------------
// File        : axi_wr_rd_pair_seq.sv
// Component   : axi_wr_rd_pair_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Write-then-Read Pair
// Author      : krishna.p
// Description : Atomic sequence executing a write transaction followed immediately
//               by a read transaction to the same address with matching burst attributes.
//------------------------------------------------------------------------------

`ifndef AXI_WR_RD_PAIR_SEQ_SV
`define AXI_WR_RD_PAIR_SEQ_SV

class axi_wr_rd_pair_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_wr_rd_pair_seq#(ADDR_WIDTH, DATA_WIDTH))

    bit [DATA_WIDTH-1:0]     wr_data[];
    bit [(DATA_WIDTH/8)-1:0] wr_wstrb[];

    function new(string name = "axi_wr_rd_pair_seq");
        super.new(name);
    endfunction

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) wr_item;
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rd_item;

        // 1. Dispatch Write transfer
        write_trans(
            seq_addr,
            wr_data,
            wr_wstrb,
            seq_len,
            seq_size,
            seq_burst,
            seq_id,
            seq_strb_mode,
            wr_item
        );

        // 2. Dispatch Read transfer to identical address
        read_trans(
            seq_addr,
            seq_len,
            seq_size,
            seq_burst,
            seq_id,
            rd_item
        );

        `uvm_info(get_name(), $sformatf("Completed W+R pair: addr=0x%08h len=%0d burst=%s id=0x%0x",
                                        seq_addr, seq_len, seq_burst.name(), seq_id), UVM_HIGH)
    endtask

endclass

`endif