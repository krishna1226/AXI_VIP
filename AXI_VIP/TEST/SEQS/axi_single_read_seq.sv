//------------------------------------------------------------------------------
// File        : axi_single_read_seq.sv
// Component   : axi_single_read_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Single Read Transaction
// Author      : krishna.p
// Description : Atomic sequence generating a single configurable read transfer
//               using the unified read_trans task wrapper.
//------------------------------------------------------------------------------

`ifndef AXI_SINGLE_READ_SEQ_SV
`define AXI_SINGLE_READ_SEQ_SV

class axi_single_read_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_single_read_seq#(ADDR_WIDTH, DATA_WIDTH))

    function new(string name = "axi_single_read_seq");
        super.new(name);
        seq_len = 0; // Single beat
    endfunction

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) itm;
        read_trans(
            seq_addr,
            seq_len,
            seq_size,
            seq_burst,
            seq_id,
            itm
        );
        `uvm_info(get_name(), $sformatf("Completed single read: addr=0x%08h id=0x%0x", seq_addr, seq_id), UVM_HIGH)
    endtask

endclass

`endif