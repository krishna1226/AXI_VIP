//------------------------------------------------------------------------------
// File        : axi_raw_hazard_seq.sv
// Component   : axi_raw_hazard_seq
// Package     : axi_test_pkg
// Role        : Atomic Sequence: RAW Hazard Interlock Verification
// Author      : krishna.p
// Description : Layer 1 atomic sequence deterministically issuing pipelined
//               overlapping writes and reads (AW -> AR -> WLAST) to exercise
//               early AW hazard registration (FEAT_SLV_11), range overlap
//               detection (FEAT_SLV_12), and deferred read drain (FEAT_SLV_13).
//------------------------------------------------------------------------------

`ifndef AXI_RAW_HAZARD_SEQ_SV
`define AXI_RAW_HAZARD_SEQ_SV

class axi_raw_hazard_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_burst_incr_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_raw_hazard_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Hazard scenario selector:
    //   0 = Single Write + Single Read (colliding or disjoint)
    //   1 = Single Write + 3 Stacked Overlapping Reads
    //   2 = Back-to-Back 2 Overlapping Writes + Full-Range Read
    int unsigned                        hazard_mode = 0;

    // Primary Write parameters
    bit [ADDR_WIDTH-1:0]                wr_addr     = 'h1000;
    bit [7:0]                           wr_len      = 7;
    bit [2:0]                           wr_size     = 2;
    bit [`AXI_DEFAULT_ID_WIDTH-1:0]     wr_id       = 'h1;

    // Secondary Write parameters (used in hazard_mode == 2)
    bit [ADDR_WIDTH-1:0]                wr2_addr    = 'h6008;
    bit [7:0]                           wr2_len     = 3;
    bit [2:0]                           wr2_size    = 2;
    bit [`AXI_DEFAULT_ID_WIDTH-1:0]     wr2_id      = 'h2;

    // Read parameters (rd_addr2/3 used in hazard_mode == 1)
    bit [ADDR_WIDTH-1:0]                rd_addr     = 'h1000;
    bit [7:0]                           rd_len      = 3;
    bit [2:0]                           rd_size     = 2;
    bit [`AXI_DEFAULT_ID_WIDTH-1:0]     rd_id       = 'h3;

    bit [ADDR_WIDTH-1:0]                rd_addr2    = 'h5008;
    bit [ADDR_WIDTH-1:0]                rd_addr3    = 'h5018;

    // Local golden byte tracker to verify fresh write visibility vs stale reads
    protected bit [7:0]                 exp_bytes[bit [ADDR_WIDTH-1:0]];

    function new(string name = "axi_raw_hazard_seq");
        super.new(name);
    endfunction

    // Records written bytes for an INCR write burst matching slave storage rules
    protected function void record_write(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) w);
        int unsigned bus_bytes = DATA_WIDTH / 8;
        int unsigned num_bytes = 1 << w.axi_size;
        bit [ADDR_WIDTH-1:0] aligned_start = (w.axi_addr / num_bytes) * num_bytes;

        for (int unsigned beat = 0; beat <= w.axi_len; beat++) begin
            bit [ADDR_WIDTH-1:0] beat_addr = (beat == 0) ? w.axi_addr : (aligned_start + (beat * num_bytes));
            bit [ADDR_WIDTH-1:0] bus_aligned = (beat_addr / bus_bytes) * bus_bytes;
            int unsigned low_lane  = beat_addr - bus_aligned;
            int unsigned high_lane = ((beat_addr / num_bytes) * num_bytes) + num_bytes - 1 - bus_aligned;

            for (int unsigned lane = 0; lane < bus_bytes; lane++) begin
                if (lane >= low_lane && lane <= high_lane) begin
                    if (w.axi_wstrb.size() > beat && w.axi_wstrb[beat][lane] == 1'b1)
                        exp_bytes[bus_aligned + lane] = w.axi_data[beat][(lane * 8) +: 8];
                end
            end
        end
    endfunction

    // Verifies harvested read payload against recorded golden bytes
    protected function void verify_read(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) r);
        int unsigned bus_bytes = DATA_WIDTH / 8;
        int unsigned num_bytes = 1 << r.axi_size;
        bit [ADDR_WIDTH-1:0] aligned_start = (r.axi_addr / num_bytes) * num_bytes;

        for (int unsigned beat = 0; beat <= r.axi_len; beat++) begin
            bit [ADDR_WIDTH-1:0] beat_addr = (beat == 0) ? r.axi_addr : (aligned_start + (beat * num_bytes));
            bit [ADDR_WIDTH-1:0] bus_aligned = (beat_addr / bus_bytes) * bus_bytes;
            bit [DATA_WIDTH-1:0] exp_word = '0;

            if (r.axi_rresp[beat] != OKAY) begin
                `uvm_error(get_name(), $sformatf("Read beat %0d returned non-OKAY RRESP=%s", beat, r.axi_rresp[beat].name()))
            end

            for (int unsigned lane = 0; lane < bus_bytes; lane++) begin
                bit [ADDR_WIDTH-1:0] b_addr = bus_aligned + lane;
                if (exp_bytes.exists(b_addr))
                    exp_word[(lane * 8) +: 8] = exp_bytes[b_addr];
            end

            if (r.axi_data[beat] !== exp_word) begin
                `uvm_error(get_name(), $sformatf("RAW stale-read mismatch at addr=0x%08h beat=%0d: exp=0x%08h act=0x%08h",
                                                 beat_addr, beat, exp_word, r.axi_data[beat]))
            end
        end
    endfunction

    // Harvests expected_cnt pipelined responses and verifies every write/read item
    protected virtual task harvest_and_verify(int unsigned expected_cnt);
        for (int unsigned k = 0; k < expected_cnt; k++) begin
            uvm_sequence_item base_rsp;
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;

            get_response(base_rsp);
            if (base_rsp == null || !$cast(rsp, base_rsp)) begin
                `uvm_error(get_name(), "Failed to cast harvested RAW hazard response")
                continue;
            end

            if (rsp.axi_kind == WRITE) begin
                if (rsp.axi_bresp != OKAY) begin
                    `uvm_error(get_name(), $sformatf("Write returned non-OKAY BRESP=%s", rsp.axi_bresp.name()))
                end
            end else
                verify_read(rsp);
        end
    endtask

    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) wr1, wr2, rd1, rd2, rd3;

        set_response_queue_depth(-1);
        exp_bytes.delete();

        if (hazard_mode == 0) begin
            // Single Write followed immediately by Read (AW -> AR -> WLAST)
            write_trans(wr_addr, wr_data, wr_wstrb, wr_len, wr_size, INCR, wr_id, STRB_FULL, wr1);
            record_write(wr1);
            read_trans(rd_addr, rd_len, rd_size, INCR, rd_id, rd1);
            harvest_and_verify(2);
        end else if (hazard_mode == 1) begin
            // Single Write followed immediately by 3 stacked overlapping Reads
            write_trans(wr_addr, wr_data, wr_wstrb, wr_len, wr_size, INCR, wr_id, STRB_FULL, wr1);
            record_write(wr1);
            read_trans(rd_addr,  rd_len, rd_size, INCR, rd_id,     rd1);
            read_trans(rd_addr2, rd_len, rd_size, INCR, rd_id + 1, rd2);
            read_trans(rd_addr3, rd_len, rd_size, INCR, rd_id + 2, rd3);
            harvest_and_verify(4);
        end else begin
            // Back-to-back 2 overlapping Writes followed immediately by full-range Read
            write_trans(wr_addr,  wr_data, wr_wstrb, wr_len,  wr_size,  INCR, wr_id,  STRB_FULL, wr1);
            record_write(wr1);
            write_trans(wr2_addr, wr_data, wr_wstrb, wr2_len, wr2_size, INCR, wr2_id, STRB_FULL, wr2);
            record_write(wr2);
            read_trans(rd_addr, rd_len, rd_size, INCR, rd_id, rd1);
            harvest_and_verify(3);
        end
    endtask

endclass

`endif
