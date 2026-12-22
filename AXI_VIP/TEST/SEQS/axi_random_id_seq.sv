//------------------------------------------------------------------------------
// File        : axi_random_id_seq.sv
// Component   : axi_random_id_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Full 4-Bit ID Randomization & OOO Pipeline
// Author      : krishna.p
// Description : Layer 1 pipelined sequence randomizing axi_id across 0..15
//               with concurrent get_response() harvesting to force out-of-order
//               BRESP matching and multi-ID read beat interleaving in AXI4/AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_ID_SEQ_SV
`define AXI_RANDOM_ID_SEQ_SV

class axi_random_id_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_random_id_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Randomization configuration knobs
    int unsigned             num_wr      = 320;
    int unsigned             num_rd      = 320;
    axi_version_e            seq_version = AXI4;
    bit [ADDR_WIDTH-1:0]     base_addr   = 32'h0000_1000;
    bit [ADDR_WIDTH-1:0]     addr_span   = 32'h0000_03BF;

    // Telemetry counters
    int unsigned             precharge_cnt   = 0;
    int unsigned             dispatched_cnt  = 0;
    int unsigned             harvested_cnt   = 0;
    int unsigned             id_hits[16];

    function new(string name = "axi_random_id_seq");
        super.new(name);
        for (int unsigned i = 0; i < 16; i++)
            id_hits[i] = 0;
    endfunction

    // Dispatches count pipelined random-ID bursts and harvests all responses concurrently
    virtual task run_pipelined_random_batch(axi_trans_kind_e kind, int unsigned count);
        fork
            begin : dispatch_thread
                for (int unsigned i = 0; i < count; i++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create(
                        $sformatf("rand_id_%s_%0d", kind.name(), i));
                    start_item(item);
                    if (!item.randomize() with {
                        protocol_version == seq_version;
                        axi_kind         == kind;
                        axi_id           inside { [0:15] };
                        axi_burst        inside { INCR, WRAP };
                        axi_addr         inside { [base_addr : base_addr + addr_span] };
                        if (kind == WRITE) {
                            axi_size inside { 0, 1, 2 };
                            axi_len  <= 8'd7;
                        } else {
                            axi_size == 3'd2;
                            axi_len  inside { 3, 7 };
                        }
                    }) begin
                        `uvm_fatal("RNDERR", $sformatf("Random ID %s item %0d randomization failed", kind.name(), i))
                    end
                    if (kind == WRITE)
                        item.calculate_wstrb(STRB_EXACT);
                    id_hits[item.axi_id]++;
                    dispatched_cnt++;
                    finish_item(item);
                end
            end

            begin : harvest_thread
                for (int unsigned i = 0; i < count; i++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                    get_response(rsp);
                    harvested_cnt++;
                end
            end
        join
    endtask

    virtual task body();
        int unsigned unique_ids = 0;
        set_response_queue_depth(-1);

        // 1. Pre-charge 16 pipelined 4-beat INCR writes covering IDs 0..15 (0x1000..0x13C0)
        fork
            begin : precharge_dispatch
                for (int unsigned p = 0; p < 16; p++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    bit [ADDR_WIDTH-1:0] p_addr = base_addr + (p * 'h40);
                    item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("precharge_id_%0d", p));
                    start_item(item);
                    if (!item.randomize() with {
                        protocol_version == seq_version;
                        axi_kind         == WRITE;
                        axi_burst        == INCR;
                        axi_addr         == p_addr;
                        axi_len          == 8'd3;
                        axi_size         == 3'd2;
                        axi_id           == p[3:0];
                    }) begin
                        `uvm_fatal("RNDERR", $sformatf("Pre-charge ID %0d randomization failed", p))
                    end
                    item.calculate_wstrb(STRB_FULL);
                    id_hits[item.axi_id]++;
                    precharge_cnt++;
                    dispatched_cnt++;
                    finish_item(item);
                end
            end

            begin : precharge_harvest
                for (int unsigned p = 0; p < 16; p++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                    get_response(rsp);
                    harvested_cnt++;
                end
            end
        join

        // 2. Run 52 pipelined randomized-ID WRITE bursts
        run_pipelined_random_batch(WRITE, num_wr);

        // 3. Run 52 pipelined randomized-ID multi-beat READ bursts (forces R-beat interleaving)
        run_pipelined_random_batch(READ, num_rd);

        for (int unsigned i = 0; i < 16; i++) begin
            if (id_hits[i] > 0)
                unique_ids++;
        end

        `uvm_info(get_name(), $sformatf(
            "Random ID Summary (%s): total=%0d (pre=%0d, wr=%0d, rd=%0d) | harvested=%0d | unique_ids=%0d/16",
            seq_version.name(), dispatched_cnt, precharge_cnt, num_wr, num_rd, harvested_cnt, unique_ids), UVM_LOW)

        if (unique_ids < 16) begin
            `uvm_error("ID_COV_ERR", $sformatf("Expected all 16 AXI IDs (0..15) hit, got %0d/16", unique_ids))
        end

        if (harvested_cnt != dispatched_cnt) begin
            `uvm_error("HARVEST_ERR", $sformatf("Response harvest mismatch: dispatched=%0d harvested=%0d",
                                                dispatched_cnt, harvested_cnt))
        end
    endtask

endclass

`endif
