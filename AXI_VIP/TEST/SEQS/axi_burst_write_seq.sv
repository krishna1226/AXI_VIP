//------------------------------------------------------------------------------
// File        : axi_burst_write_seq.sv
// Component   : axi_burst_write_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Multi-Beat Burst Write
// Author      : krishna.p
// Description : Atomic sequence generating parameterized multi-beat write bursts
//               supporting FIXED, INCR, and WRAP burst types.
//------------------------------------------------------------------------------

`ifndef AXI_BURST_WRITE_SEQ_SV
`define AXI_BURST_WRITE_SEQ_SV

class axi_burst_write_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_burst_write_seq#(ADDR_WIDTH, DATA_WIDTH))

    bit [DATA_WIDTH-1:0]     wr_data[];
    bit [(DATA_WIDTH/8)-1:0] wr_wstrb[];

    function new(string name = "axi_burst_write_seq");
        super.new(name);
        seq_len = 3; // 4 beats default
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
        `uvm_info(get_name(), $sformatf("Completed burst write: addr=0x%08h len=%0d burst=%s id=0x%0x",
                                        seq_addr, seq_len, seq_burst.name(), seq_id), UVM_HIGH)
    endtask

endclass

`endif