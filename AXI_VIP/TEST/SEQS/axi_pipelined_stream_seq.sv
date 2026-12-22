//------------------------------------------------------------------------------
// File        : axi_pipelined_stream_seq.sv
// Component   : axi_pipelined_stream_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Pipelined Stream with Response Harvesting
// Author      : krishna.p
// Description : Layer 1 atomic sequence dispatching back-to-back pipelined AXI
//               transactions while concurrently harvesting completed responses
//               via get_response() across AXI4 and AXI3 modes.
//------------------------------------------------------------------------------

`ifndef AXI_PIPELINED_STREAM_SEQ_SV
`define AXI_PIPELINED_STREAM_SEQ_SV

class axi_pipelined_stream_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_burst_incr_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_pipelined_stream_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Stream configuration knobs
    int unsigned                        num_trans   = 8;
    bit [ADDR_WIDTH-1:0]                addr_stride = 'h40;
    bit [`AXI_DEFAULT_ID_WIDTH-1:0]     base_id     = 'h0;
    bit                                 rotate_ids  = 1'b1;
    bit [`AXI_DEFAULT_ID_WIDTH-1:0]     id_mask     = 'h3;

    // Telemetry counters verified at stream completion
    int unsigned                        dispatched_count = 0;
    int unsigned                        harvested_count  = 0;

    function new(string name = "axi_pipelined_stream_seq");
        super.new(name);
    endfunction

    // Dispatches count pipelined transfers and harvests all responses concurrently
    virtual task run_pipelined_batch(axi_trans_kind_e kind, int unsigned count);
        int unsigned batch_dispatched = 0;
        int unsigned batch_harvested  = 0;

        fork
            begin : dispatch_thread
                for (int unsigned i = 0; i < count; i++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    bit [ADDR_WIDTH-1:0]            t_addr;
                    bit [`AXI_DEFAULT_ID_WIDTH-1:0] t_id;

                    t_addr = seq_addr + (i * addr_stride);
                    t_id   = rotate_ids ? (base_id + (i & id_mask)) : base_id;

                    if (kind == WRITE) begin
                        write_trans(
                            t_addr,
                            wr_data,
                            wr_wstrb,
                            seq_len,
                            seq_size,
                            INCR,
                            t_id,
                            seq_strb_mode,
                            item
                        );
                    end else begin
                        read_trans(
                            t_addr,
                            seq_len,
                            seq_size,
                            INCR,
                            t_id,
                            item
                        );
                    end
                    batch_dispatched++;
                end
            end

            begin : harvest_thread
                for (int unsigned j = 0; j < count; j++) begin
                    uvm_sequence_item base_rsp;
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;

                    get_response(base_rsp);
                    if (base_rsp == null || !$cast(rsp, base_rsp)) begin
                        `uvm_error(get_name(), "Failed to cast harvested pipelined response item")
                        continue;
                    end

                    if (rsp.axi_kind != kind) begin
                        `uvm_error(get_name(), $sformatf("Harvested response kind mismatch: exp=%s act=%s",
                                                         kind.name(), rsp.axi_kind.name()))
                    end

                    if (kind == WRITE) begin
                        if (rsp.axi_bresp != OKAY) begin
                            `uvm_error(get_name(), $sformatf("Unexpected write BRESP=%s on id=0x%0x",
                                                             rsp.axi_bresp.name(), rsp.axi_id))
                        end
                    end else begin
                        for (int unsigned b = 0; b < rsp.axi_rresp.size(); b++) begin
                            if (rsp.axi_rresp[b] != OKAY) begin
                                `uvm_error(get_name(), $sformatf("Unexpected read RRESP[%0d]=%s on id=0x%0x",
                                                                 b, rsp.axi_rresp[b].name(), rsp.axi_id))
                            end
                        end
                    end
                    batch_harvested++;
                end
            end
        join

        dispatched_count += batch_dispatched;
        harvested_count  += batch_harvested;

        if (batch_dispatched != count || batch_harvested != count) begin
            `uvm_error(get_name(), $sformatf("Pipelined batch mismatch (%s): dispatched=%0d harvested=%0d exp=%0d",
                                             kind.name(), batch_dispatched, batch_harvested, count))
        end
    endtask

    virtual task body();
        dispatched_count = 0;
        harvested_count  = 0;

        // Disable default depth-8 response queue cap for arbitrary pipelined streams
        set_response_queue_depth(-1);

        if (num_trans == 0) return;

        if (seq_mode == SEQ_WRITE) begin
            run_pipelined_batch(WRITE, num_trans);
        end else if (seq_mode == SEQ_READ) begin
            run_pipelined_batch(READ, num_trans);
        end else begin
            // SEQ_PAIRS: complete pipelined write batch before pipelined read-back batch
            run_pipelined_batch(WRITE, num_trans);
            run_pipelined_batch(READ, num_trans);
        end

        `uvm_info(get_name(), $sformatf("Pipelined stream done: mode=%s ver=%s dispatched=%0d harvested=%0d",
                                        seq_mode.name(), seq_version.name(), dispatched_count, harvested_count), UVM_MEDIUM)
    endtask

endclass

`endif
