//------------------------------------------------------------------------------
// File        : axi_base_master_seq.sv
// Component   : axi_base_master_seq
// Package     : axi_test_pkg
// Role        : Base Master Stimulus Sequence with Unified Task Wrappers
// Author      : krishna.p
// Description : Base sequence providing parameterized item execution wrappers
//               (write_trans and read_trans) that encapsulate start_item,
//               controlled randomization, strobe calculation, and finish_item.
//------------------------------------------------------------------------------

`ifndef AXI_BASE_MASTER_SEQ_SV
`define AXI_BASE_MASTER_SEQ_SV

class axi_base_master_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_sequence#(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH));

    `uvm_object_param_utils(axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH))
    `uvm_declare_p_sequencer(axi_master_sequencer#(ADDR_WIDTH, DATA_WIDTH))

    // Knobs for sequence customization
    rand bit [ADDR_WIDTH-1:0]            seq_addr;
    rand bit [7:0]                       seq_len;
    rand bit [2:0]                       seq_size;
    rand axi_burst_e                     seq_burst;
    rand bit [`AXI_DEFAULT_ID_WIDTH-1:0] seq_id;
    rand axi_strb_mode_e                 seq_strb_mode;

    constraint c_base_defaults {
        soft seq_addr      == 'h1000;
        soft seq_len       == 0;
        soft seq_size      == ((DATA_WIDTH >= 32) ? 2 : $clog2(DATA_WIDTH / 8));
        soft seq_burst     == INCR;
        soft seq_id        == 0;
        soft seq_strb_mode == STRB_FULL;
        (1 << seq_size)    <= (DATA_WIDTH / 8);
    }

    // Constructor
    function new(string name = "axi_base_master_seq");
        super.new(name);
        seq_addr      = 'h1000;
        seq_len       = 0;
        seq_size      = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);
        seq_burst     = INCR;
        seq_id        = 0;
        seq_strb_mode = STRB_FULL;
    endfunction

    // Issues a constrained randomized AXI write transaction with automatic strobe generation
    virtual task write_trans(
        input  bit [ADDR_WIDTH-1:0]          t_addr,
        input  bit [DATA_WIDTH-1:0]          t_data[]  = null,
        input  bit [(DATA_WIDTH/8)-1:0]      t_wstrb[] = null,
        input  bit [7:0]                     t_len     = 0,
        input  bit [2:0]                     t_size    = ((DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8)),
        input  axi_burst_e                   t_burst   = INCR,
        input  bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id    = 0,
        input  axi_strb_mode_e               t_strb_mode = STRB_FULL,
        output axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item
    );
        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("master_wr_item");
        start_item(item);

        if (!item.randomize() with {
            axi_kind  == WRITE;
            axi_addr  == t_addr;
            axi_len   == t_len;
            axi_size  == t_size;
            axi_burst == t_burst;
            axi_id    == t_id;
            if (t_data.size() > 0) {
                foreach (t_data[k]) {
                    axi_data[k] == t_data[k];
                }
            }
            if (t_wstrb.size() > 0) {
                foreach (t_wstrb[k]) {
                    axi_wstrb[k] == t_wstrb[k];
                }
            }
        }) begin
            `uvm_error(get_name(), "Randomization failed in write_trans wrapper")
        end

        // Calculate write strobe masks if not explicitly supplied
        if (t_wstrb.size() == 0) begin
            if (t_strb_mode == STRB_FULL && ((32'd1 << t_size) >= (DATA_WIDTH / 8)) && ((t_addr % (DATA_WIDTH / 8)) == 0)) begin
                for (int unsigned beat = 0; beat <= t_len; beat++)
                    item.axi_wstrb[beat] = '1;
            end else
                item.calculate_wstrb(t_strb_mode);
        end

        finish_item(item);
    endtask

    // Issues a constrained randomized AXI read transaction
    virtual task read_trans(
        input  bit [ADDR_WIDTH-1:0]          t_addr,
        input  bit [7:0]                     t_len     = 0,
        input  bit [2:0]                     t_size    = ((DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8)),
        input  axi_burst_e                   t_burst   = INCR,
        input  bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id    = 0,
        output axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item
    );
        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("master_rd_item");
        start_item(item);

        if (!item.randomize() with {
            axi_kind  == READ;
            axi_addr  == t_addr;
            axi_len   == t_len;
            axi_size  == t_size;
            axi_burst == t_burst;
            axi_id    == t_id;
        }) begin
            `uvm_error(get_name(), "Randomization failed in read_trans wrapper")
        end

        finish_item(item);
    endtask

    // Default body implementation (can be overridden by child sequences)
    virtual task body();
        `uvm_info(get_name(), "axi_base_master_seq body executed", UVM_HIGH)
    endtask

endclass

`endif