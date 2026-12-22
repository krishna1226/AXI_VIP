//------------------------------------------------------------------------------
// File        : axi_burst_read_seq.sv
// Component   : axi_burst_read_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Multi-Beat Burst Read
// Author      : krishna.p
// Description : Atomic sequence generating parameterized multi-beat read bursts
//               supporting FIXED, INCR, and WRAP burst types.
//------------------------------------------------------------------------------

`ifndef AXI_BURST_READ_SEQ_SV
`define AXI_BURST_READ_SEQ_SV

class axi_burst_read_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_burst_read_seq#(ADDR_WIDTH, DATA_WIDTH))

    function new(string name = "axi_burst_read_seq");
        super.new(name);
        seq_len = 3; // 4 beats default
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
        `uvm_info(get_name(), $sformatf("Completed burst read: addr=0x%08h len=%0d burst=%s id=0x%0x",
                                        seq_addr, seq_len, seq_burst.name(), seq_id), UVM_HIGH)
    endtask

endclass

`endif