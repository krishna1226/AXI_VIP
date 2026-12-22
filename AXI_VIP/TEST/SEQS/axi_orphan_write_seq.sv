//------------------------------------------------------------------------------
// File        : axi_orphan_write_seq.sv
// Component   : axi_orphan_write_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Tier 5.3 Orphan Accumulation Writes
// Author      : krishna.p
// Description : Layer 1 pipelined write sequence dispatching 10 WRITE bursts
//               and retaining harvested responses so the virtual sequence can
//               verify SCB_MAX_ORPHANS first and resolve orphans afterwards.
//------------------------------------------------------------------------------

`ifndef AXI_ORPHAN_WRITE_SEQ_SV
`define AXI_ORPHAN_WRITE_SEQ_SV

class axi_orphan_write_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_orphan_write_seq#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned  num_writes  = 10;
    axi_version_e seq_version = AXI4;

    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) sent_items[$];

    function new(string name = "axi_orphan_write_seq");
        super.new(name);
    endfunction

    virtual task body();
        sent_items.delete();
        set_response_queue_depth(-1);

        fork
            begin : orphan_dispatch
                for (int unsigned i = 0; i < num_writes; i++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    bit [ADDR_WIDTH-1:0] w_addr = 32'h0000_1000 + (i * 'h40);
                    item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("orphan_wr_%0d", i));
                    start_item(item);
                    if (!item.randomize() with {
                        protocol_version == seq_version;
                        axi_kind         == WRITE;
                        axi_addr         == w_addr;
                        axi_len          == 8'd3;
                        axi_size         == 3'd2;
                        axi_burst        == INCR;
                        axi_id           == i[3:0];
                    }) begin
                        `uvm_fatal("RNDERR", $sformatf("Orphan write %0d randomization failed", i))
                    end
                    item.calculate_wstrb(STRB_FULL);
                    finish_item(item);
                end
            end

            begin : orphan_harvest
                for (int unsigned i = 0; i < num_writes; i++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                    get_response(rsp);
                    if (rsp != null)
                        sent_items.push_back(rsp);
                end
            end
        join

        `uvm_info(get_name(), $sformatf("Orphan write stream finished (%s): dispatched=%0d harvested=%0d",
                                        seq_version.name(), num_writes, sent_items.size()), UVM_LOW)
    endtask

endclass

`endif
