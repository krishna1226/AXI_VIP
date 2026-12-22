//------------------------------------------------------------------------------
// File        : axi_scoreboard.sv
// Component   : axi_scoreboard
// Package     : axi_env_pkg
// Role        : Verification Scoreboard
// Author      : krishna.p
// Description : Dynamic multi-lane pure-TLM scoreboard supporting AXI3/4.
//               Features dynamic subscriber arrays, strobe-aware masking,
//               partial drop filtering, and autonomous objections.
//------------------------------------------------------------------------------

`ifndef AXI_SCOREBOARD_SV
`define AXI_SCOREBOARD_SV

class axi_scoreboard extends uvm_scoreboard;

    `uvm_component_utils(axi_scoreboard)

    // Dynamic lane dimensions
    int unsigned num_lanes   = 1;

    // Dynamic analysis subscriber arrays receiving observed actual & predicted expected items
    axi_lane_subscriber#(axi_master_item_base_t, axi_scoreboard) master_sub[];
    axi_lane_subscriber#(axi_master_item_base_t, axi_scoreboard) ref_sub[];

    // Pure TLM Lane-indexed, ID-indexed FIFO queues separated by channel kind (AWID vs ARID independence)
    protected axi_master_item_base_t exp_wr_q[][bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];
    protected axi_master_item_base_t act_wr_q[][bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];

    protected axi_master_item_base_t exp_rd_q[][bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];
    protected axi_master_item_base_t act_rd_q[][bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];

    // Local autonomous objection tracking (zero drain-time dependence)
    protected int unsigned           unmatched_count = 0;
    protected bit                    has_raised_objection = 1'b0;
    protected uvm_phase              run_phase_h;

    // Cumulative verification counters
    protected int unsigned           match_count = 0;
    protected int unsigned           mismatch_count = 0;
    protected int unsigned           lane_match_count[];
    protected int unsigned           lane_mismatch_count[];
    protected int unsigned           partial_drop_count[];

    // Debug fatality threshold for orphan accumulation (0 = disabled)
    protected int unsigned           max_orphans = 0;

    // Static protocol configuration bound in build_phase
    protected axi_version_e          protocol_version = AXI_DEFAULT_VERSION;
    protected bit                    rtl_dut_mode     = 1'b0;

    // Constructor
    function new(string name = "axi_scoreboard", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Build phase: dynamically allocate subscriber arrays, queues, and telemetry counters
    virtual function void build_phase(uvm_phase phase);
        axi_env_config env_cfg;
        super.build_phase(phase);

        if (uvm_config_db#(axi_env_config)::get(this, "", "cfg", env_cfg)) begin
            protocol_version = env_cfg.protocol_version;
            max_orphans      = env_cfg.max_orphans;
            num_lanes        = env_cfg.num_agents;
            rtl_dut_mode     = env_cfg.rtl_dut_mode;
            `uvm_info("SCB", $sformatf("Scoreboard bound config: version=%s, max_orphans=%0d, lanes=%0d, rtl_dut=%0b",
                                      protocol_version.name(), max_orphans, num_lanes, rtl_dut_mode), UVM_MEDIUM)
        end else begin
            `uvm_info("SCB", $sformatf("No env_config in config_db; using default config"), UVM_MEDIUM)
        end

        if (num_lanes == 0) num_lanes = 1;

        master_sub          = new[num_lanes];
        ref_sub             = new[num_lanes];
        exp_wr_q            = new[num_lanes];
        act_wr_q            = new[num_lanes];
        exp_rd_q            = new[num_lanes];
        act_rd_q            = new[num_lanes];
        lane_match_count    = new[num_lanes];
        lane_mismatch_count = new[num_lanes];
        partial_drop_count  = new[num_lanes];

        for (int unsigned i = 0; i < num_lanes; i++) begin
            master_sub[i] = axi_lane_subscriber#(axi_master_item_base_t, axi_scoreboard)::type_id::create($sformatf("master_sub_%0d", i), this);
            master_sub[i].lane_id = i;
            master_sub[i].is_exp  = 1'b0;
        end

        for (int unsigned i = 0; i < num_lanes; i++) begin
            ref_sub[i] = axi_lane_subscriber#(axi_master_item_base_t, axi_scoreboard)::type_id::create($sformatf("ref_sub_%0d", i), this);
            ref_sub[i].lane_id = i;
            ref_sub[i].is_exp  = 1'b1;
        end

        for (int unsigned i = 0; i < num_lanes; i++) begin
            lane_match_count[i]    = 0;
            lane_mismatch_count[i] = 0;
            partial_drop_count[i]  = 0;
        end
    endfunction

    // Subscriber delegation hook
    virtual function void handle_lane_trans(int unsigned lane, bit is_exp, axi_master_item_base_t t);
        process_lane_trans(lane, is_exp, t);
    endfunction

    // Autonomous objection management helpers
    protected function void check_raise_objection();
        if (!has_raised_objection && run_phase_h != null) begin
            run_phase_h.raise_objection(this, "SCB_UNMATCHED_ITEMS_PENDING");
            has_raised_objection = 1'b1;
            `uvm_info("SCB_OBJ", "Scoreboard raised local objection (unmatched items > 0)", UVM_HIGH)
        end
    endfunction

    protected function void check_drop_objection();
        if (unmatched_count == 0 && has_raised_objection && run_phase_h != null) begin
            run_phase_h.drop_objection(this, "SCB_ALL_ITEMS_MATCHED");
            has_raised_objection = 1'b0;
            `uvm_info("SCB_OBJ", "Scoreboard dropped local objection (all items matched)", UVM_HIGH)
        end
    endfunction

    // Debug fatality check when orphan accumulation exceeds threshold
    protected function void check_max_orphans();
        if (max_orphans > 0 && unmatched_count >= max_orphans) begin
            string diag;
            diag = $sformatf("\n[SCB_MAX_ORPHANS] Orphan threshold reached (%0d >= %0d) at %0t!\n",
                             unmatched_count, max_orphans, $realtime);
            diag = {diag, "+------+----------+-------+--------+------------+--------+-------+\n"};
            diag = {diag, "| LANE | TYPE     | KIND  | ID     | ADDRESS    | LENGTH | BURST |\n"};
            diag = {diag, "+------+----------+-------+--------+------------+--------+-------+\n"};
            for (int unsigned l = 0; l < num_lanes; l++) begin
                if (get_lane_orphan_count(l) > 0)
                    diag = {diag, dump_bounded_queue_table(l, 10)};
            end
            diag = {diag, "+------+----------+-------+--------+------------+--------+-------+\n"};
            `uvm_fatal("SCB_MAX_ORPHANS", diag)
        end
    endfunction

    protected function void complete_match(int unsigned lane, axi_master_item_base_t exp, axi_master_item_base_t act);
        unmatched_count--;
        compare_trans(lane, exp, act);
        check_drop_objection();
    endfunction

    protected function void record_pending_orphan();
        unmatched_count++;
        check_raise_objection();
        check_max_orphans();
    endfunction

    // Unified transaction handler for both expected and actual streams
    protected function void process_lane_trans(int unsigned lane, bit is_exp, axi_master_item_base_t t);
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] tid;
        axi_master_item_base_t peer;
        int unsigned exp_beats;

        if (lane >= num_lanes)
            `uvm_fatal("SCB_INVALID_LANE", $sformatf("Invalid lane index %0d (max %0d) in '%s'", lane, num_lanes - 1, get_full_name()))

        // Partial transaction filter: double protection against incomplete bursts
        exp_beats = t.axi_len + 1;
        if (t.axi_data.size() != exp_beats ||
            (t.axi_kind == WRITE && t.axi_wstrb.size() != exp_beats) ||
            (t.axi_kind == READ  && t.axi_rresp.size() != exp_beats)) begin
            partial_drop_count[lane]++;
            `uvm_warning("SCB_PARTIAL_DROP", $sformatf("[LANE %0d] Dropping partial %s trans (ID=0x%0h ADDR=0x%08h LEN=%0d)",
                                                       lane, t.axi_kind.name(), t.axi_id, t.axi_addr, t.axi_len))
            return;
        end

        tid = t.axi_id;

        if (t.axi_kind == WRITE) begin
            if (is_exp) begin
                if (act_wr_q[lane].exists(tid) && act_wr_q[lane][tid].size() > 0) begin
                    peer = act_wr_q[lane][tid].pop_front();
                    if (act_wr_q[lane][tid].size() == 0) act_wr_q[lane].delete(tid);
                    complete_match(lane, t, peer);
                end else begin
                    exp_wr_q[lane][tid].push_back(t);
                    record_pending_orphan();
                end
            end else begin
                if (exp_wr_q[lane].exists(tid) && exp_wr_q[lane][tid].size() > 0) begin
                    peer = exp_wr_q[lane][tid].pop_front();
                    if (exp_wr_q[lane][tid].size() == 0) exp_wr_q[lane].delete(tid);
                    complete_match(lane, peer, t);
                end else begin
                    act_wr_q[lane][tid].push_back(t);
                    record_pending_orphan();
                end
            end
        end else begin
            if (is_exp) begin
                if (act_rd_q[lane].exists(tid) && act_rd_q[lane][tid].size() > 0) begin
                    peer = act_rd_q[lane][tid].pop_front();
                    if (act_rd_q[lane][tid].size() == 0) act_rd_q[lane].delete(tid);
                    complete_match(lane, t, peer);
                end else begin
                    exp_rd_q[lane][tid].push_back(t);
                    record_pending_orphan();
                end
            end else begin
                if (exp_rd_q[lane].exists(tid) && exp_rd_q[lane][tid].size() > 0) begin
                    peer = exp_rd_q[lane][tid].pop_front();
                    if (exp_rd_q[lane][tid].size() == 0) exp_rd_q[lane].delete(tid);
                    complete_match(lane, peer, t);
                end else begin
                    act_rd_q[lane][tid].push_back(t);
                    record_pending_orphan();
                end
            end
        end
    endfunction

    // Calculate active byte-lane mask for an AXI read beat (ARM narrow/unaligned byte-lane rules)
    protected function bit [(`AXI_DEFAULT_DATA_WIDTH/8)-1:0] calc_read_lane_mask(
        input bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] start_addr,
        input bit [7:0]                         len,
        input bit [2:0]                         size,
        input axi_burst_e                       burst,
        input int unsigned                      beat
    );
        int unsigned bus_bytes    = `AXI_DEFAULT_DATA_WIDTH / 8;
        int unsigned number_bytes = 1 << size;
        int unsigned total_bytes  = number_bytes * (len + 1);
        bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] aligned_addr;
        bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] wrap_boundary;
        bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] beat_addr;
        bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] bus_aligned_addr;
        int unsigned lower_byte_lane;
        int unsigned upper_byte_lane;
        bit [(`AXI_DEFAULT_DATA_WIDTH/8)-1:0] mask = '0;

        if (number_bytes > bus_bytes)
            return {(`AXI_DEFAULT_DATA_WIDTH/8){1'b1}};

        aligned_addr = (start_addr / number_bytes) * number_bytes;
        if (beat == 0 || burst == FIXED) begin
            beat_addr = start_addr;
        end else if (burst == INCR) begin
            beat_addr = aligned_addr + (beat * number_bytes);
        end else if (burst == WRAP && total_bytes > 0) begin
            bit [`AXI_DEFAULT_ADDR_WIDTH:0] wrap_end_ext;
            bit [`AXI_DEFAULT_ADDR_WIDTH:0] beat_addr_ext;
            wrap_boundary = (start_addr / total_bytes) * total_bytes;
            wrap_end_ext  = {1'b0, wrap_boundary} + total_bytes;
            beat_addr_ext = {1'b0, aligned_addr} + (beat * number_bytes);
            if (beat_addr_ext >= wrap_end_ext)
                beat_addr_ext = beat_addr_ext - total_bytes;
            beat_addr = beat_addr_ext[`AXI_DEFAULT_ADDR_WIDTH-1:0];
        end else
            beat_addr = aligned_addr + (beat * number_bytes);

        bus_aligned_addr = (beat_addr / bus_bytes) * bus_bytes;
        lower_byte_lane  = beat_addr - bus_aligned_addr;
        upper_byte_lane  = ((beat_addr / number_bytes) * number_bytes) + number_bytes - 1 - bus_aligned_addr;

        for (int unsigned b = 0; b < bus_bytes; b++) begin
            if (b >= lower_byte_lane && b <= upper_byte_lane)
                mask[b] = 1'b1;
        end
        return mask;
    endfunction

    // 5-field & ARM protocol comparison engine with bounded array clamping
    virtual function void compare_trans(int unsigned lane, axi_master_item_base_t exp, axi_master_item_base_t act);
        bit is_match = 1'b1;
        string err_msg = "";
        int unsigned data_cmp_len;
        int unsigned strb_cmp_len;
        int unsigned rresp_cmp_len;

        // 1. Transaction Kind Check
        if (exp.axi_kind != act.axi_kind) begin
            is_match = 1'b0;
            err_msg = {err_msg, $sformatf("Kind mismatch: exp=%s act=%s | ", exp.axi_kind.name(), act.axi_kind.name())};
        end

        // 2. Start Address Check
        if (exp.axi_addr !== act.axi_addr) begin
            is_match = 1'b0;
            err_msg = {err_msg, $sformatf("Addr mismatch: exp=0x%08h act=0x%08h | ", exp.axi_addr, act.axi_addr)};
        end

        // 3. Burst Length Check
        if (exp.axi_len !== act.axi_len) begin
            is_match = 1'b0;
            err_msg = {err_msg, $sformatf("Len mismatch: exp=%0d act=%0d | ", exp.axi_len, act.axi_len)};
        end

        // 4. Burst Size & Type Check
        if (exp.axi_size !== act.axi_size || exp.axi_burst !== act.axi_burst) begin
            is_match = 1'b0;
            err_msg = {err_msg, $sformatf("Burst/Size mismatch: exp=(%s,%0dB) act=(%s,%0dB) | ",
                                          exp.axi_burst.name(), (1 << exp.axi_size),
                                          act.axi_burst.name(), (1 << act.axi_size))};
        end

        // 4KB Boundary Crossing Rule (ARM IHI 0022E Section A3.4.1)
        if (act.axi_burst == INCR && ((act.axi_addr & 12'hFFF) + ((act.axi_len + 1) << act.axi_size)) > 4096) begin
            is_match = 1'b0;
            err_msg = {err_msg, $sformatf("4KB boundary crossing violation: addr=0x%08h len=%0d size=%0d | ",
                                          act.axi_addr, act.axi_len, (1 << act.axi_size))};
        end

        // 5. AXI3 WID Equivalence Check
        if (protocol_version == AXI3 && exp.axi_kind == WRITE) begin
            if (exp.axi_wid !== act.axi_wid) begin
                is_match = 1'b0;
                err_msg = {err_msg, $sformatf("WID mismatch: exp=0x%0x act=0x%0x | ", exp.axi_wid, act.axi_wid)};
            end
        end

        // 6. Beat-by-Beat Data Payload Check with Strobe Masking and Length Clamping
        data_cmp_len = (exp.axi_data.size() < act.axi_data.size()) ? exp.axi_data.size() : act.axi_data.size();
        if (exp.axi_data.size() != act.axi_data.size()) begin
            is_match = 1'b0;
            err_msg = {err_msg, $sformatf("Data size mismatch: exp=%0d act=%0d | ", exp.axi_data.size(), act.axi_data.size())};
        end

        if (exp.axi_kind == WRITE) begin
            // Strobe-aware write data comparison (mask bytes where WSTRB == 0)
            for (int unsigned i = 0; i < data_cmp_len; i++) begin
                bit [(`AXI_DEFAULT_DATA_WIDTH/8)-1:0] strb_mask;
                strb_mask = (i < exp.axi_wstrb.size()) ? exp.axi_wstrb[i] : '0;
                for (int unsigned b = 0; b < (`AXI_DEFAULT_DATA_WIDTH/8); b++) begin
                    if (strb_mask[b] == 1'b1) begin
                        if (exp.axi_data[i][(b*8) +: 8] !== act.axi_data[i][(b*8) +: 8]) begin
                            is_match = 1'b0;
                            err_msg = {err_msg, $sformatf("Beat %0d byte %0d data mismatch: exp=0x%02h act=0x%02h | ",
                                                          i, b, exp.axi_data[i][(b*8) +: 8], act.axi_data[i][(b*8) +: 8])};
                            break;
                        end
                    end
                end
                if (!is_match) break;
            end
        end else begin
            if (rtl_dut_mode) begin
                // Read data comparison (active byte lanes verified per AMBA AXI narrow/unaligned spec)
                for (int unsigned i = 0; i < data_cmp_len; i++) begin
                    bit [(`AXI_DEFAULT_DATA_WIDTH/8)-1:0] r_lane_mask;
                    r_lane_mask = calc_read_lane_mask(exp.axi_addr, exp.axi_len, exp.axi_size, exp.axi_burst, i);
                    for (int unsigned b = 0; b < (`AXI_DEFAULT_DATA_WIDTH/8); b++) begin
                        if (r_lane_mask[b] == 1'b1 && exp.axi_data[i][(b*8) +: 8] !== act.axi_data[i][(b*8) +: 8]) begin
                            is_match = 1'b0;
                            err_msg = {err_msg, $sformatf("Beat %0d byte %0d data mismatch: exp=0x%02h act=0x%02h | ",
                                                          i, b, exp.axi_data[i][(b*8) +: 8], act.axi_data[i][(b*8) +: 8])};
                            break;
                        end
                    end
                    if (!is_match) break;
                end
            end else begin
                // Read data comparison (all bytes verified in VIP-vs-VIP mode)
                for (int unsigned i = 0; i < data_cmp_len; i++) begin
                    if (exp.axi_data[i] !== act.axi_data[i]) begin
                        is_match = 1'b0;
                        err_msg = {err_msg, $sformatf("Beat %0d data mismatch: exp=0x%0h act=0x%0h | ", i, exp.axi_data[i], act.axi_data[i])};
                        break;
                    end
                end
            end
        end

        // 6. Beat-by-Beat Write Strobes Check with Length Clamping (Writes Only)
        if (exp.axi_kind == WRITE) begin
            strb_cmp_len = (exp.axi_wstrb.size() < act.axi_wstrb.size()) ? exp.axi_wstrb.size() : act.axi_wstrb.size();
            if (exp.axi_wstrb.size() != act.axi_wstrb.size()) begin
                is_match = 1'b0;
                err_msg = {err_msg, $sformatf("Strobe size mismatch: exp=%0d act=%0d | ", exp.axi_wstrb.size(), act.axi_wstrb.size())};
            end
            for (int unsigned i = 0; i < strb_cmp_len; i++) begin
                if (exp.axi_wstrb[i] !== act.axi_wstrb[i]) begin
                    is_match = 1'b0;
                    err_msg = {err_msg, $sformatf("Beat %0d strobe mismatch: exp=0x%0h act=0x%0h | ", i, exp.axi_wstrb[i], act.axi_wstrb[i])};
                    break;
                end
            end
        end

        // 7. Response Status & Error Flag Check with Length Clamping
        if (exp.axi_kind == WRITE) begin
            if (exp.axi_bresp !== act.axi_bresp) begin
                is_match = 1'b0;
                err_msg = {err_msg, $sformatf("BRESP mismatch: exp=%s act=%s | ", exp.axi_bresp.name(), act.axi_bresp.name())};
            end
        end else begin
            rresp_cmp_len = (exp.axi_rresp.size() < act.axi_rresp.size()) ? exp.axi_rresp.size() : act.axi_rresp.size();
            if (exp.axi_rresp.size() != act.axi_rresp.size()) begin
                is_match = 1'b0;
                err_msg = {err_msg, $sformatf("RRESP size mismatch: exp=%0d act=%0d | ", exp.axi_rresp.size(), act.axi_rresp.size())};
            end
            for (int unsigned i = 0; i < rresp_cmp_len; i++) begin
                if (exp.axi_rresp[i] !== act.axi_rresp[i]) begin
                    is_match = 1'b0;
                    err_msg = {err_msg, $sformatf("Beat %0d RRESP mismatch: exp=%s act=%s | ", i, exp.axi_rresp[i].name(), act.axi_rresp[i].name())};
                    break;
                end
            end
        end
        if (exp.is_error !== act.is_error) begin
            is_match = 1'b0;
            err_msg = {err_msg, $sformatf("is_error mismatch: exp=%0b act=%0b | ", exp.is_error, act.is_error)};
        end

        // Final Verdict and Accounting
        if (is_match) begin
            match_count++;
            lane_match_count[lane]++;
            `uvm_info("SCB_MATCH", $sformatf("[LANE %0d] MATCH: ID=0x%0h ADDR=0x%08h KIND=%s LEN=%0d",
                                             lane, exp.axi_id, exp.axi_addr, exp.axi_kind.name(), exp.axi_len), UVM_MEDIUM)
        end else begin
            mismatch_count++;
            lane_mismatch_count[lane]++;
            `uvm_error("SCB_MISMATCH", $sformatf("[LANE %0d] MISMATCH: ID=0x%0h KIND=%s Details: %s",
                                                 lane, exp.axi_id, exp.axi_kind.name(), err_msg))
        end
    endfunction

    // Run phase: purely caches phase handle for objection management (pure TLM, zero VIF)
    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);
        run_phase_h = phase;
    endtask

    // Helper: returns count of all orphaned transactions on a lane
    protected function int unsigned get_lane_orphan_count(int unsigned lane);
        int unsigned total = 0;
        if (lane >= num_lanes) return 0;
        foreach (exp_wr_q[l, id])
            if (l == lane) total += exp_wr_q[l][id].size();
        foreach (act_wr_q[l, id])
            if (l == lane) total += act_wr_q[l][id].size();
        foreach (exp_rd_q[l, id])
            if (l == lane) total += exp_rd_q[l][id].size();
        foreach (act_rd_q[l, id])
            if (l == lane) total += act_rd_q[l][id].size();
        return total;
    endfunction

    // Helper: formats bounded diagnostic table for up to max_entries orphans on a lane
    protected function string dump_bounded_queue_table(int unsigned lane, int unsigned max_entries = 5);
        string s = "";
        int unsigned printed = 0;
        int unsigned total_lane = get_lane_orphan_count(lane);

        if (lane >= num_lanes) return s;

        // Dump Expected Writes
        foreach (exp_wr_q[l, id]) begin
            if (l == lane) begin
                for (int unsigned k = 0; k < exp_wr_q[l][id].size(); k++) begin
                    if (printed < max_entries) begin
                        axi_master_item_base_t item = exp_wr_q[l][id][k];
                        s = {s, $sformatf("|   %0d  | EXP      | WRITE | 0x%-4x | 0x%08h | %-6d | %-5s |\n",
                                          lane, item.axi_id, item.axi_addr, item.axi_len, item.axi_burst.name())};
                        printed++;
                    end
                end
            end
        end

        // Dump Actual Writes
        foreach (act_wr_q[l, id]) begin
            if (l == lane) begin
                for (int unsigned k = 0; k < act_wr_q[l][id].size(); k++) begin
                    if (printed < max_entries) begin
                        axi_master_item_base_t item = act_wr_q[l][id][k];
                        s = {s, $sformatf("|   %0d  | ACT      | WRITE | 0x%-4x | 0x%08h | %-6d | %-5s |\n",
                                          lane, item.axi_id, item.axi_addr, item.axi_len, item.axi_burst.name())};
                        printed++;
                    end
                end
            end
        end

        // Dump Expected Reads
        foreach (exp_rd_q[l, id]) begin
            if (l == lane) begin
                for (int unsigned k = 0; k < exp_rd_q[l][id].size(); k++) begin
                    if (printed < max_entries) begin
                        axi_master_item_base_t item = exp_rd_q[l][id][k];
                        s = {s, $sformatf("|   %0d  | EXP      | READ  | 0x%-4x | 0x%08h | %-6d | %-5s |\n",
                                          lane, item.axi_id, item.axi_addr, item.axi_len, item.axi_burst.name())};
                        printed++;
                    end
                end
            end
        end

        // Dump Actual Reads
        foreach (act_rd_q[l, id]) begin
            if (l == lane) begin
                for (int unsigned k = 0; k < act_rd_q[l][id].size(); k++) begin
                    if (printed < max_entries) begin
                        axi_master_item_base_t item = act_rd_q[l][id][k];
                        s = {s, $sformatf("|   %0d  | ACT      | READ  | 0x%-4x | 0x%08h | %-6d | %-5s |\n",
                                          lane, item.axi_id, item.axi_addr, item.axi_len, item.axi_burst.name())};
                        printed++;
                    end
                end
            end
        end

        if (total_lane > max_entries) begin
            s = {s, $sformatf("| ... and %0d more orphaned transactions remaining in lane %0d queues\n",
                              total_lane - max_entries, lane)};
        end

        return s;
    endfunction

    // Check phase: assert all queues are empty at end of test with bounded diagnostic table
    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);

        for (int unsigned lane = 0; lane < num_lanes; lane++) begin
            int unsigned orphan_cnt = get_lane_orphan_count(lane);
            if (orphan_cnt > 0) begin
                string diag;
                diag = $sformatf("\n[SCB_ORPHAN_REPORT] Lane %0d has %0d uncompared transactions remaining:\n", lane, orphan_cnt);
                diag = {diag, "+------+----------+-------+--------+------------+--------+-------+\n"};
                diag = {diag, "| LANE | TYPE     | KIND  | ID     | ADDRESS    | LENGTH | BURST |\n"};
                diag = {diag, "+------+----------+-------+--------+------------+--------+-------+\n"};
                diag = {diag, dump_bounded_queue_table(lane, 5)};
                diag = {diag, "+------+----------+-------+--------+------------+--------+-------+\n"};
                `uvm_error("SCB_ORPHAN", diag)
            end
        end

        if (mismatch_count > 0) begin
            `uvm_error("SCB_FAIL", $sformatf("Scoreboard verification completed with %0d mismatches!", mismatch_count))
        end
    endfunction

    // Coverage telemetry accessor
    virtual function int unsigned get_total_partial_drops();
        int unsigned total = 0;
        for (int unsigned i = 0; i < partial_drop_count.size(); i++)
            total += partial_drop_count[i];
        return total;
    endfunction

    // Report phase: display formatted summary banner
    virtual function void report_phase(uvm_phase phase);
        string s;
        super.report_phase(phase);

        s = "\n=================================================================================\n";
        s = {s, "                     AXI SCOREBOARD VERIFICATION SUMMARY                         \n"};
        s = {s, "=================================================================================\n"};
        s = {s, $sformatf("  Protocol Version     : %s\n", protocol_version.name())};
        s = {s, $sformatf("  Max Orphan Limit     : %0d\n", max_orphans)};
        s = {s, $sformatf("  Configured Lanes     : %0d\n", num_lanes)};
        s = {s, $sformatf("  Total Verified (PASS): %0d\n", match_count)};
        s = {s, $sformatf("  Total Errors   (FAIL): %0d\n", mismatch_count)};
        s = {s, "---------------------------------------------------------------------------------\n"};
        for (int unsigned lane = 0; lane < num_lanes; lane++) begin
            s = {s, $sformatf("  Lane %0d Matches: %-6d | Mismatches: %-6d | Partial Drops: %-4d\n",
                              lane, lane_match_count[lane], lane_mismatch_count[lane], partial_drop_count[lane])};
        end
        s = {s, "=================================================================================\n"};
        `uvm_info("SCB_REPORT", s, UVM_LOW)
    endfunction

endclass

`endif