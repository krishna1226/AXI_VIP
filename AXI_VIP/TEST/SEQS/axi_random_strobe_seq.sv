//------------------------------------------------------------------------------
// File        : axi_random_strobe_seq.sv
// Component   : axi_random_strobe_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: Randomized Write Strobe Mode Stimulus
// Author      : krishna.p
// Description : Layer 1 randomized sequence combining STRB_FULL, STRB_EXACT,
//               and STRB_SPARSE across multi-beat FIXED, INCR, and WRAP bursts
//               in overlapping STORAGE memory for AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_STROBE_SEQ_SV
`define AXI_RANDOM_STROBE_SEQ_SV

class axi_random_strobe_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_base_master_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_random_strobe_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Randomization configuration knobs
    int unsigned             num_trans   = 720;
    axi_version_e            seq_version = AXI4;
    bit [ADDR_WIDTH-1:0]     base_addr   = 32'h0000_1000;
    bit [ADDR_WIDTH-1:0]     addr_span   = 32'h0000_03BF;

    // Telemetry counters
    int unsigned             precharge_cnt = 0;
    int unsigned             wr_cnt        = 0;
    int unsigned             rd_cnt        = 0;
    int unsigned             full_cnt      = 0;
    int unsigned             exact_cnt     = 0;
    int unsigned             sparse_cnt    = 0;

    function new(string name = "axi_random_strobe_seq");
        super.new(name);
    endfunction

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;

        // 1. Pre-charge overlapping window (0x1000..0x11FF) with 8x 16-beat INCR full writes
        for (int unsigned p = 0; p < 8; p++) begin
            bit [ADDR_WIDTH-1:0] p_addr = base_addr + (p * 'h40);
            item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("precharge_strb_wr_%0d", p));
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

        // 2. Dispatch num_trans randomized bursts combining STRB_FULL, STRB_EXACT, STRB_SPARSE
        for (int unsigned t = 0; t < num_trans; t++) begin
            int unsigned    pct      = $urandom_range(0, 99);
            axi_strb_mode_e strb_sel = (pct < 25) ? STRB_FULL : ((pct < 60) ? STRB_EXACT : STRB_SPARSE);

            item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create($sformatf("rand_strb_item_%0d", t));
            start_item(item);
            if (!item.randomize() with {
                protocol_version == seq_version;
                axi_kind  dist { WRITE := 60, READ := 40 };
                axi_burst inside { FIXED, INCR, WRAP };
                axi_size  inside { 0, 1, 2 };
                axi_addr  inside { [base_addr : base_addr + addr_span] };
                if (axi_burst == INCR && seq_version == AXI4) {
                    axi_len <= 8'd31;
                }
                if (axi_kind == WRITE && strb_sel == STRB_FULL) {
                    axi_size      == 3'd2;
                    axi_addr[1:0] == 2'b00;
                }
            }) begin
                `uvm_fatal("RNDERR", $sformatf("Random strobe burst %0d randomization failed", t))
            end

            if (item.axi_kind == WRITE) begin
                item.calculate_wstrb(strb_sel);
                wr_cnt++;
                case (strb_sel)
                    STRB_FULL:   full_cnt++;
                    STRB_EXACT:  exact_cnt++;
                    STRB_SPARSE: sparse_cnt++;
                    default: ;
                endcase
            end else
                rd_cnt++;

            finish_item(item);
        end

        `uvm_info(get_name(), $sformatf(
            "Random Strobe Summary (%s): total=%0d (pre=%0d, wr=%0d, rd=%0d) | STRB_FULL=%0d STRB_EXACT=%0d STRB_SPARSE=%0d",
            seq_version.name(), precharge_cnt + wr_cnt + rd_cnt, precharge_cnt, wr_cnt, rd_cnt,
            full_cnt, exact_cnt, sparse_cnt), UVM_LOW)

        if (full_cnt == 0 || exact_cnt == 0 || sparse_cnt == 0) begin
            `uvm_error("STRB_DIST_ERR", $sformatf(
                "Expected all strobe modes exercised, got FULL=%0d EXACT=%0d SPARSE=%0d",
                full_cnt, exact_cnt, sparse_cnt))
        end
    endtask

endclass

`endif
