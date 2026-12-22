//------------------------------------------------------------------------------
// File        : axi_single_write_seq.sv
// Component   : axi_single_write_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Single Write Transaction
// Author      : krishna.p
// Description : Atomic sequence generating a single configurable write transfer
//               using the unified write_trans task wrapper.
//------------------------------------------------------------------------------

`ifndef AXI_SINGLE_WRITE_SEQ_SV
`define AXI_SINGLE_WRITE_SEQ_SV

class axi_single_write_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_single_write_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Optional user-specified data payload
    bit [DATA_WIDTH-1:0]       wr_data[];
    bit [(DATA_WIDTH/8)-1:0]   wr_wstrb[];

    function new(string name = "axi_single_write_seq");
        super.new(name);
        seq_len = 0; // Single beat
    endfunction

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) itm;
        write_trans(
            seq_addr,
            wr_data,
            wr_wstrb,
            seq_len,
            seq_size,
            seq_burst,
            seq_id,
            seq_strb_mode,
            itm
        );
        `uvm_info(get_name(), $sformatf("Completed single write: addr=0x%08h data=0x%0h id=0x%0x",
                                        seq_addr, (itm.axi_data.size() > 0 ? itm.axi_data[0] : '0), seq_id), UVM_HIGH)
    endtask

endclass

`endif