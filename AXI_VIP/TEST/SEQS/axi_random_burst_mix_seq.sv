//------------------------------------------------------------------------------
// File        : axi_random_burst_mix_seq.sv
// Component   : axi_random_burst_mix_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Randomized Mixed Burst & Size Stimulus
// Author      : krishna.p
// Description : Layer 1 randomized sequence mixing FIXED, INCR, and WRAP
//               transfers across 1B/2B/4B sizes in overlapping memory space
//               with protocol-legal AXI3/AXI4 constraints and STRB_EXACT writes.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_BURST_MIX_SEQ_SV
`define AXI_RANDOM_BURST_MIX_SEQ_SV

class axi_random_burst_mix_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_random_burst_mix_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Randomization configuration knobs
    int unsigned             num_trans   = 720;
    axi_version_e            seq_version = AXI4;
    bit [ADDR_WIDTH-1:0]     base_addr   = 32'h0000_1000;
    bit [ADDR_WIDTH-1:0]     addr_span   = 32'h0000_03BF;

    // Telemetry counters
    int unsigned             precharge_cnt = 0;
    int unsigned             wr_cnt        = 0;
    int unsigned             rd_cnt        = 0;
    int unsigned             fixed_cnt     = 0;
    int unsigned             incr_cnt      = 0;
    int unsigned             wrap_cnt      = 0;
    int unsigned             sz_cnt[3];

    function new(string name = "axi_random_burst_mix_seq");
        super.new(name);
        for (int unsigned i = 0; i < 3; i++)
            sz_cnt[i] = 0;
    endfunction

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;

        // 1. Pre-charge overlapping window (0x1000..0x11FF) with 8x 16-beat INCR writes
        for (int unsigned p = 0; p < 8; p++) begin
            bit [ADDR_WIDTH-1:0] p_addr = base_addr + (p * 'h40);
            item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("precharge_wr_%0d", p));
            start_item(item);
            if (!item.randomize() with {
                protocol_version == seq_version;
                axi_kind         == WRITE;
                axi_burst        == INCR;
                axi_addr         == p_addr;
                axi_len          == 8'd15;
                axi_size         == 3'd2;
                axi_id           == p[3:0];
            }) begin
                `uvm_fatal("RNDERR", $sformatf("Pre-charge write %0d randomization failed", p))
            end
            item.calculate_wstrb(STRB_FULL);
            finish_item(item);
            precharge_cnt++;
        end

        // 2. Dispatch num_trans randomized mixed FIXED/INCR/WRAP transfers across {1B, 2B, 4B}
        for (int unsigned t = 0; t < num_trans; t++) begin
            item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("rand_mix_item_%0d", t));
            start_item(item);
            if (!item.randomize() with {
                protocol_version == seq_version;
                axi_kind  dist { WRITE := 50, READ := 50 };
                axi_burst dist { FIXED := 30, INCR := 40, WRAP := 30 };
                axi_size  inside { 0, 1, 2 };
                axi_addr  inside { [base_addr : base_addr + addr_span] };
                if (axi_burst == INCR && seq_version == AXI4) {
                    axi_len <= 8'd31;
                }
            }) begin
                `uvm_fatal("RNDERR", $sformatf("Random mixed burst %0d randomization failed", t))
            end

            if (item.axi_kind == WRITE) begin
                item.calculate_wstrb(STRB_EXACT);
                wr_cnt++;
            end else
                rd_cnt++;

            case (item.axi_burst)
                FIXED: fixed_cnt++;
                INCR:  incr_cnt++;
                WRAP:  wrap_cnt++;
                default: ;
            endcase

            if (item.axi_size < 3)
                sz_cnt[item.axi_size]++;

            finish_item(item);
        end

        `uvm_info(get_name(), $sformatf(
            "Random Burst Mix Summary (%s): total=%0d (pre=%0d, wr=%0d, rd=%0d) | FIXED=%0d INCR=%0d WRAP=%0d | 1B=%0d 2B=%0d 4B=%0d",
            seq_version.name(), precharge_cnt + wr_cnt + rd_cnt, precharge_cnt, wr_cnt, rd_cnt,
            fixed_cnt, incr_cnt, wrap_cnt, sz_cnt[0], sz_cnt[1], sz_cnt[2]), UVM_LOW)

        if (fixed_cnt == 0 || incr_cnt == 0 || wrap_cnt == 0) begin
            `uvm_error("MIX_DIST_ERR", $sformatf(
                "Expected all burst types exercised, got FIXED=%0d INCR=%0d WRAP=%0d",
                fixed_cnt, incr_cnt, wrap_cnt))
        end

        if (sz_cnt[0] == 0 || sz_cnt[1] == 0 || sz_cnt[2] == 0) begin
            `uvm_error("SIZE_DIST_ERR", $sformatf(
                "Expected all transfer sizes exercised, got 1B=%0d 2B=%0d 4B=%0d",
                sz_cnt[0], sz_cnt[1], sz_cnt[2]))
        end
    endtask

endclass

`endif
