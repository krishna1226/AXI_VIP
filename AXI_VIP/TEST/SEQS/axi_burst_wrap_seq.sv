//------------------------------------------------------------------------------
// File        : axi_burst_wrap_seq.sv
// Component   : axi_burst_wrap_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: WRAP Burst Mode
// Author      : krishna.p
// Description : Atomic sequence executing WRAP address bursts with constrained
//               power-of-2 length clamping (len in {1,3,7,15}) and size-aligned
//               addressing.
//------------------------------------------------------------------------------

`ifndef AXI_BURST_WRAP_SEQ_SV
`define AXI_BURST_WRAP_SEQ_SV

class axi_burst_wrap_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_burst_wrap_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Operational mode: pairs (write then read), write only, or read only
    rand axi_seq_mode_e      seq_mode;
    bit [DATA_WIDTH-1:0]     wr_data[];
    bit [(DATA_WIDTH/8)-1:0] wr_wstrb[];

    // Constraint Clamping: Protocol limits for WRAP bursts
    constraint c_wrap_protocol_rules {
        seq_burst == WRAP;
        seq_len inside {1, 3, 7, 15}; // Strictly 2, 4, 8, or 16 beats
        (seq_addr & ((1 << seq_size) - 1)) == '0; // Start address must be size-aligned
        (1 << seq_size) <= (DATA_WIDTH / 8);
    }

    constraint c_wrap_defaults {
        soft seq_mode      == SEQ_PAIRS;
        soft seq_len       == 3; // 4 beats default
        soft seq_size      == ((DATA_WIDTH >= 32) ? 2 : $clog2(DATA_WIDTH / 8));
        soft seq_strb_mode == STRB_FULL;
    }

    function new(string name = "axi_burst_wrap_seq");
        super.new(name);
        seq_burst     = WRAP;
        seq_len       = 3;
        seq_size      = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);
        seq_mode      = SEQ_PAIRS;
        seq_strb_mode = STRB_FULL;
    endfunction

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) wr_item;
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rd_item;

        if (seq_mode == SEQ_PAIRS || seq_mode == SEQ_WRITE) begin
            write_trans(
                seq_addr,
                wr_data,
                wr_wstrb,
                seq_len,
                seq_size,
                WRAP,
                seq_id,
                seq_strb_mode,
                wr_item
            );
            `uvm_info(get_name(), $sformatf("Completed WRAP write burst: addr=0x%08h len=%0d size=%0dB id=0x%0x",
                                            seq_addr, seq_len, (1 << seq_size), seq_id), UVM_HIGH)
        end

        if (seq_mode == SEQ_PAIRS || seq_mode == SEQ_READ) begin
            read_trans(
                seq_addr,
                seq_len,
                seq_size,
                WRAP,
                seq_id,
                rd_item
            );
            `uvm_info(get_name(), $sformatf("Completed WRAP read burst: addr=0x%08h len=%0d size=%0dB id=0x%0x",
                                            seq_addr, seq_len, (1 << seq_size), seq_id), UVM_HIGH)
        end
    endtask

endclass

`endif
