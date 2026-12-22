//------------------------------------------------------------------------------
// File        : axi_full_feature_seq.sv
// Component   : axi_full_feature_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Tier 4 Full-Feature Pipelined Traffic
// Author      : krishna.p
// Description : Layer 1 pipelined sequence dispatching pre-charge writes
//               followed by mixed INCR/WRAP full-duplex WRITE/READ bursts
//               across an overlapping address window with concurrent
//               get_response() harvesting in AXI4 and AXI3 modes.
//------------------------------------------------------------------------------

`ifndef AXI_FULL_FEATURE_SEQ_SV
`define AXI_FULL_FEATURE_SEQ_SV

class axi_full_feature_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_full_feature_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Sequence configuration knobs (16 pre-charge + 984 mixed = 1000 txns/lane)
    int unsigned             lane_id     = 0;
    int unsigned             num_mixed           = 984;
    axi_version_e            seq_version         = AXI4;
    bit                      separate_wr_rd_addr = 1'b0;
    bit [ADDR_WIDTH-1:0]     base_addr           = 32'h0000_1000;
    bit [ADDR_WIDTH-1:0]     addr_span           = 32'h0000_03BF;

    // Telemetry counters
    int unsigned             precharge_cnt  = 0;
    int unsigned             wr_cnt         = 0;
    int unsigned             rd_cnt         = 0;
    int unsigned             incr_cnt       = 0;
    int unsigned             wrap_cnt       = 0;
    int unsigned             dispatched_cnt = 0;
    int unsigned             harvested_cnt  = 0;

    function new(string name = "axi_full_feature_seq");
        super.new(name);
    endfunction

    protected function void check_harvested_rsp(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp);
        if (rsp == null) begin
            `uvm_error("FULL_RSP_NULL", $sformatf("[LANE %0d] Received null response item", lane_id))
            return;
        end
        if (rsp.axi_kind == WRITE) begin
            if (rsp.axi_bresp != OKAY) begin
                `uvm_error("FULL_BRESP_ERR", $sformatf("[LANE %0d] Unexpected BRESP=%s on id=0x%0x",
                                                      lane_id, rsp.axi_bresp.name(), rsp.axi_id))
            end
        end else begin
            for (int unsigned b = 0; b < rsp.axi_rresp.size(); b++) begin
                if (rsp.axi_rresp[b] != OKAY) begin
                    `uvm_error("FULL_RRESP_ERR", $sformatf("[LANE %0d] Unexpected RRESP[%0d]=%s on id=0x%0x",
                                                          lane_id, b, rsp.axi_rresp[b].name(), rsp.axi_id))
                end
            end
        end
    endfunction

    virtual task body();
        precharge_cnt  = 0;
        wr_cnt         = 0;
        rd_cnt         = 0;
        incr_cnt       = 0;
        wrap_cnt       = 0;
        dispatched_cnt = 0;
        harvested_cnt  = 0;

        // Disable UVM's default 8-deep response queue cap for depth=16 pipelining
        set_response_queue_depth(-1);

        // 1. Pre-charge 16 pipelined 4-beat INCR writes across 0x1000..0x13C0
        fork
            begin : pre_dispatch
                for (int unsigned p = 0; p < 16; p++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    bit [ADDR_WIDTH-1:0] p_addr = base_addr + (p * 'h40);
                    item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("full_pre_l%0d_%0d", lane_id, p));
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
                        `uvm_fatal("RNDERR", $sformatf("[LANE %0d] Pre-charge %0d randomization failed", lane_id, p))
                    end
                    item.calculate_wstrb(STRB_FULL);
                    precharge_cnt++;
                    incr_cnt++;
                    wr_cnt++;
                    dispatched_cnt++;
                    finish_item(item);
                end
            end

            begin : pre_harvest
                for (int unsigned p = 0; p < 16; p++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                    get_response(rsp);
                    check_harvested_rsp(rsp);
                    harvested_cnt++;
                end
            end
        join

        // 2. Full-duplex mixed INCR/WRAP WRITE/READ pipelined stream
        fork
            begin : mixed_dispatch
                for (int unsigned t = 0; t < num_mixed; t++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    int unsigned strb_pick = $urandom_range(0, 2);
                    axi_strb_mode_e strb_sel = (strb_pick == 0) ? STRB_FULL :
                                               (strb_pick == 1) ? STRB_EXACT : STRB_SPARSE;
                    item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("full_mix_l%0d_%0d", lane_id, t));
                    start_item(item);
                    if (!item.randomize() with {
                        protocol_version == seq_version;
                        axi_kind  dist { WRITE := 50, READ := 50 };
                        axi_burst dist { INCR := 50, WRAP := 25, FIXED := 25 };
                        axi_size  inside { 0, 1, 2 };
                        axi_id    inside { [0:15] };
                        if (separate_wr_rd_addr && axi_kind == READ) {
                            axi_addr inside { [base_addr + 'h1000 : base_addr + 'h1000 + addr_span] };
                        } else {
                            axi_addr inside { [base_addr : base_addr + addr_span] };
                        }
                        if (axi_burst == INCR) {
                            if (seq_version == AXI3) {
                                axi_len <= 8'd15;
                            } else {
                                axi_len <= 8'd31;
                            }
                        }
                    }) begin
                        `uvm_fatal("RNDERR", $sformatf("[LANE %0d] Mixed item %0d randomization failed", lane_id, t))
                    end
                    if (item.axi_burst == INCR) incr_cnt++;
                    else if (item.axi_burst == WRAP) wrap_cnt++;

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
                for (int unsigned t = 0; t < num_mixed; t++) begin
                    axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
                    get_response(rsp);
                    check_harvested_rsp(rsp);
                    harvested_cnt++;
                end
            end
        join

        `uvm_info(get_name(), $sformatf(
            "[LANE %0d] Full-Feature Summary (%s): total=%0d (pre=%0d wr=%0d rd=%0d | INCR=%0d WRAP=%0d) harvested=%0d",
            lane_id, seq_version.name(), dispatched_cnt, precharge_cnt, wr_cnt, rd_cnt, incr_cnt, wrap_cnt, harvested_cnt), UVM_LOW)

        if (wr_cnt == 0 || rd_cnt == 0) begin
            `uvm_error("FULL_DIST_ERR", $sformatf("[LANE %0d] Expected mixed WR/RD traffic, got wr=%0d rd=%0d",
                                                 lane_id, wr_cnt, rd_cnt))
        end
        if (incr_cnt == 0 || wrap_cnt == 0) begin
            `uvm_error("FULL_BURST_ERR", $sformatf("[LANE %0d] Expected mixed INCR/WRAP bursts, got INCR=%0d WRAP=%0d",
                                                  lane_id, incr_cnt, wrap_cnt))
        end
        if (harvested_cnt != dispatched_cnt) begin
            `uvm_error("FULL_HARVEST_ERR", $sformatf("[LANE %0d] Harvest mismatch: dispatched=%0d harvested=%0d",
                                                    lane_id, dispatched_cnt, harvested_cnt))
        end
    endtask

endclass

`endif
