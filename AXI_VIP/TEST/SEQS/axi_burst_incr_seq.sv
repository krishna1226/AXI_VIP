//------------------------------------------------------------------------------
// File        : axi_burst_incr_seq.sv
// Component   : axi_burst_incr_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: INCR Burst Mode
// Author      : krishna.p
// Description : Atomic sequence executing INCR address bursts with constrained
//               length bounds (len <= 15 for AXI3, len <= 255 for AXI4) and
//               4KB address boundary enforcement.
//------------------------------------------------------------------------------

`ifndef AXI_BURST_INCR_SEQ_SV
`define AXI_BURST_INCR_SEQ_SV

class axi_burst_incr_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_burst_incr_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Operational mode: pairs (write then read), write only, or read only
    rand axi_seq_mode_e      seq_mode;
    rand axi_version_e       seq_version;
    bit [DATA_WIDTH-1:0]     wr_data[];
    bit [(DATA_WIDTH/8)-1:0] wr_wstrb[];

    // Constraint Clamping: Protocol limits for INCR bursts
    constraint c_incr_protocol_rules {
        seq_burst == INCR;
        if (seq_version == AXI3) {
            seq_len <= 15;
            } else {
            seq_len <= 255;
        }
        // 4KB boundary enforcement: burst must not cross a 4096-byte boundary
        ((seq_addr & 12'hFFF) + ((seq_len + 1) << seq_size)) <= 4096;
        (1 << seq_size) <= (DATA_WIDTH / 8);
    }

    constraint c_incr_defaults {
        soft seq_mode      == SEQ_PAIRS;
        soft seq_len       == 3; // 4 beats default
        soft seq_size      == ((DATA_WIDTH >= 32) ? 2 : $clog2(DATA_WIDTH / 8));
        soft seq_strb_mode == STRB_FULL;
        soft seq_version   == AXI4;
    }

    function new(string name = "axi_burst_incr_seq");
        super.new(name);
        seq_burst     = INCR;
        seq_len       = 3;
        seq_size      = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);
        seq_mode      = SEQ_PAIRS;
        seq_strb_mode = STRB_FULL;
        seq_version   = AXI4;
    endfunction

    // Specialized write_trans passing seq_version to item randomization
    virtual task write_trans(
        input  bit [ADDR_WIDTH-1:0]            t_addr,
        input  bit [DATA_WIDTH-1:0]            t_data[]  = null,
        input  bit [(DATA_WIDTH/8)-1:0]        t_wstrb[] = null,
        input  bit [7:0]                       t_len     = 0,
        input  bit [2:0]                       t_size    = ((DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8)),
        input  axi_burst_e                     t_burst   = INCR,
        input  bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id      = 0,
        input  axi_strb_mode_e                 t_strb_mode = STRB_FULL,
        output axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item
    );
        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("master_wr_item");
        start_item(item);

        if (!item.randomize() with {
            axi_kind         == WRITE;
            axi_addr         == t_addr;
            axi_len          == t_len;
            axi_size         == t_size;
            axi_burst        == t_burst;
            axi_id           == t_id;
            protocol_version == seq_version;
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

    // Specialized read_trans passing seq_version to item randomization
    virtual task read_trans(
        input  bit [ADDR_WIDTH-1:0]            t_addr,
        input  bit [7:0]                       t_len     = 0,
        input  bit [2:0]                       t_size    = ((DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8)),
        input  axi_burst_e                     t_burst   = INCR,
        input  bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id      = 0,
        output axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item
    );
        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("master_rd_item");
        start_item(item);

        if (!item.randomize() with {
            axi_kind         == READ;
            axi_addr         == t_addr;
            axi_len          == t_len;
            axi_size         == t_size;
            axi_burst        == t_burst;
            axi_id           == t_id;
            protocol_version == seq_version;
        }) begin
            `uvm_error(get_name(), "Randomization failed in read_trans wrapper")
        end

        finish_item(item);
    endtask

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
                INCR,
                seq_id,
                seq_strb_mode,
                wr_item
            );
            `uvm_info(get_name(), $sformatf("Completed INCR write burst: addr=0x%08h len=%0d size=%0dB id=0x%0x ver=%s",
                                            seq_addr, seq_len, (1 << seq_size), seq_id, seq_version.name()), UVM_HIGH)
        end

        if (seq_mode == SEQ_PAIRS || seq_mode == SEQ_READ) begin
            read_trans(
                seq_addr,
                seq_len,
                seq_size,
                INCR,
                seq_id,
                rd_item
            );
            `uvm_info(get_name(), $sformatf("Completed INCR read burst: addr=0x%08h len=%0d size=%0dB id=0x%0x ver=%s",
                                            seq_addr, seq_len, (1 << seq_size), seq_id, seq_version.name()), UVM_HIGH)
        end
    endtask

endclass

`endif
