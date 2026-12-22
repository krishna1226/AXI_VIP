//------------------------------------------------------------------------------
// File        : axi_random_concurrency_seq.sv
// Component   : axi_random_concurrency_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Full-Duplex Random Concurrent Stimulus
// Author      : krishna.p
// Description : Layer 1 pipelined sequence continuously posting mixed WRITE
//               and READ bursts across overlapping memory (0x1000..0x13FF) with
//               concurrent get_response() harvesting for AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_CONCURRENCY_SEQ_SV
`define AXI_RANDOM_CONCURRENCY_SEQ_SV

class axi_random_concurrency_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_random_concurrency_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Concurrency configuration knobs
    int unsigned             num_trans           = 560;
    axi_version_e            seq_version         = AXI4;
    bit                      separate_wr_rd_addr = 1'b0;
    bit [ADDR_WIDTH-1:0]     base_addr           = 32'h0000_1000;
    bit [ADDR_WIDTH-1:0]     addr_span           = 32'h0000_03BF;

    // Telemetry counters
    int unsigned             precharge_cnt  = 0;
    int unsigned             wr_cnt         = 0;
    int unsigned             rd_cnt         = 0;
    int unsigned             dispatched_cnt = 0;
    int unsigned             harvested_cnt  = 0;

    function new(string name = "axi_random_concurrency_seq");
        super.new(name);
    endfunction

    virtual task body();
        set_response_queue_depth(-1);
        // 1. Pre-charge 16 pipelined 4-beat INCR writes across 0x1000..0x13C0
        fork
            begin : pre_dispatch
                for (int unsigned p = 0; p < 16; p++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    bit [ADDR_WIDTH-1:0] p_addr = base_addr + (p * 'h40);
                    item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("conc_pre_%0d", p));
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
                        `uvm_fatal("RNDERR", $sformatf("Concurrency pre-charge %0d randomization failed", p))
                    end
                    item.calculate_wstrb(STRB_FULL);
                    precharge_cnt++;
                    dispatched_cnt++;
                    finish_item(item);
                end
            end

            begin : pre_harvest
                for (int unsigned p = 0; p < 16; p++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                    get_response(rsp);
                    harvested_cnt++;
                end
            end
        join

        // 2. Continuous full-duplex mixed WRITE/READ pipelined stream
        fork
            begin : mixed_dispatch
                for (int unsigned t = 0; t < num_trans; t++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    axi_strb_mode_e strb_sel = ($urandom_range(0, 99) < 50) ? STRB_EXACT : STRB_SPARSE;
                    item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("conc_mix_%0d", t));
                    start_item(item);
                    if (!item.randomize() with {
                        protocol_version == seq_version;
                        axi_kind  dist { WRITE := 50, READ := 50 };
                        axi_burst inside { FIXED, INCR, WRAP };
                        axi_size  inside { 0, 1, 2 };
                        axi_id    inside { [0:15] };
                        if (separate_wr_rd_addr && axi_kind == READ) {
                            axi_addr inside { [base_addr + 'h1000 : base_addr + 'h1000 + addr_span] };
                        } else {
                            axi_addr inside { [base_addr : base_addr + addr_span] };
                        }
                        if (axi_burst == INCR) {
                            axi_len <= 8'd7;
                        }
                    }) begin
                        `uvm_fatal("RNDERR", $sformatf("Concurrency mixed item %0d randomization failed", t))
                    end
                    if (item.axi_kind == WRITE) begin
                        item.calculate_wstrb(strb_sel);
                        wr_cnt++;
                    end else
                        rd_cnt++;
                    dispatched_cnt++;
                    finish_item(item);
                end
            end

            begin : mixed_harvest
                for (int unsigned t = 0; t < num_trans; t++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                    get_response(rsp);
                    harvested_cnt++;
                end
            end
        join

        `uvm_info(get_name(), $sformatf(
            "Random Concurrency Summary (%s): total=%0d (pre=%0d, wr=%0d, rd=%0d) | harvested=%0d",
            seq_version.name(), dispatched_cnt, precharge_cnt, wr_cnt, rd_cnt, harvested_cnt), UVM_LOW)

        if (wr_cnt == 0 || rd_cnt == 0) begin
            `uvm_error("CONC_DIST_ERR", $sformatf("Expected mixed WR and RD traffic, got wr=%0d rd=%0d", wr_cnt, rd_cnt))
        end

        if (harvested_cnt != dispatched_cnt) begin
            `uvm_error("HARVEST_ERR", $sformatf("Response harvest mismatch: dispatched=%0d harvested=%0d",
                                                dispatched_cnt, harvested_cnt))
        end
    endtask

endclass

`endif
