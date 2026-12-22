//------------------------------------------------------------------------------
// File        : axi_ref_model.sv
// Component   : axi_ref_model
// Package     : axi_env_pkg
// Role        : Verification Reference Model
// Author      : krishna.p
// Description : Dynamic multi-lane reference model with dynamic subscriber array.
//               Features dual-mode DIRECT and STORAGE prediction, partial burst
//               filtering, and strict ephemeral reset wipe without fixed bounds.
//------------------------------------------------------------------------------

`ifndef AXI_REF_MODEL_SV
`define AXI_REF_MODEL_SV

class axi_ref_model extends uvm_component;

    `uvm_component_utils(axi_ref_model)

    // Number of active slave input lanes (dynamically sized)
    int unsigned num_lanes = 1;

    // Dynamic analysis subscriber arrays receiving completed, early req_port, and AW transactions
    axi_lane_subscriber#(axi_slave_item_base_t, axi_ref_model) slave_sub[];
    axi_lane_subscriber#(axi_slave_item_base_t, axi_ref_model) slave_req_sub[];
    axi_lane_subscriber#(axi_slave_item_base_t, axi_ref_model) slave_aw_sub[];

    // Dynamic analysis port array sending predicted transactions to scoreboard per lane
    uvm_analysis_port#(axi_master_item_base_t) exp_port[];

    // Virtual interface handles for direct reset synchronization (master primary, slave fallback)
    axi_master_vif_t vif;
    axi_slave_vif_t  slv_vif;

    // Per-lane backing storage model for autonomous read prediction
    protected axi_slave_storage_t storage[];

    // Operational prediction mode (DIRECT pass-through vs STORAGE golden memory)
    protected axi_ref_mode_e ref_mode = DIRECT;
    protected bit            enable_storage_err_map = 1'b0;

    // Lane transaction tracking counters with strict reset-to-zero enforcement
    protected int unsigned processed_count[];
    protected int unsigned wr_count[];
    protected int unsigned rd_count[];
    protected int unsigned partial_drop_count[];
    protected int unsigned req_wr_pending[];
    protected int unsigned raw_deferral_count = 0;

    // STORAGE-mode RAW/WAR synchronization state per lane
    protected bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] active_wr_start_q[int unsigned][$];
    protected bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] active_wr_end_q[int unsigned][$];
    protected bit [`AXI_DEFAULT_ID_WIDTH-1:0]   active_wr_id_q[int unsigned][$];
    protected axi_slave_item_base_t             deferred_rd_q[int unsigned][$];
    protected axi_slave_item_base_t             sampled_rd_q[longint unsigned][$];

    // Constructor
    function new(string name = "axi_ref_model", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Virtual interface setters
    virtual function void set_vif(axi_master_vif_t v);
        if (v == null) begin
            `uvm_fatal("NOVIF", $sformatf("Virtual interface set to null in '%0s'", get_full_name()))
        end
        vif = v;
    endfunction

    virtual function void set_slave_vif(axi_slave_vif_t v);
        if (v == null) begin
            `uvm_fatal("NOVIF", $sformatf("Slave virtual interface set to null in '%0s'", get_full_name()))
        end
        slv_vif = v;
    endfunction

    // Build phase: dynamically allocate subscriber arrays, ports, and storage models
    virtual function void build_phase(uvm_phase phase);
        axi_env_config env_cfg;
        super.build_phase(phase);

        if (uvm_config_db#(axi_env_config)::get(this, "", "cfg", env_cfg)) begin
            ref_mode               = env_cfg.ref_mode;
            num_lanes              = env_cfg.num_agents;
            enable_storage_err_map = env_cfg.get_enable_storage_err_map();
            `uvm_info("REF_MODEL", $sformatf("Ref model bound config: mode=%s, num_lanes=%0d, err_map=%0b",
                                             ref_mode.name(), num_lanes, enable_storage_err_map), UVM_MEDIUM)
        end

        if (num_lanes == 0) num_lanes = 1;

        slave_sub          = new[num_lanes];
        slave_req_sub      = new[num_lanes];
        slave_aw_sub       = new[num_lanes];
        exp_port           = new[num_lanes];
        storage            = new[num_lanes];
        processed_count    = new[num_lanes];
        wr_count           = new[num_lanes];
        rd_count           = new[num_lanes];
        partial_drop_count = new[num_lanes];
        req_wr_pending     = new[num_lanes];

        for (int unsigned i = 0; i < num_lanes; i++) begin
            slave_sub[i] = axi_lane_subscriber#(axi_slave_item_base_t, axi_ref_model)::type_id::create($sformatf("slave_sub_%0d", i), this);
            slave_sub[i].lane_id = i;
            slave_sub[i].is_exp  = 1'b0;

            slave_req_sub[i] = axi_lane_subscriber#(axi_slave_item_base_t, axi_ref_model)::type_id::create($sformatf("slave_req_sub_%0d", i), this);
            slave_req_sub[i].lane_id = i;
            slave_req_sub[i].is_exp  = 1'b1;

            slave_aw_sub[i] = axi_lane_subscriber#(axi_slave_item_base_t, axi_ref_model)::type_id::create($sformatf("slave_aw_sub_%0d", i), this);
            slave_aw_sub[i].lane_id = i;
            slave_aw_sub[i].is_exp  = 1'b1;

            exp_port[i] = new($sformatf("exp_port_%0d", i), this);
            storage[i]  = axi_slave_storage_t::type_id::create($sformatf("storage_%0d", i));

            processed_count[i]    = '0;
            wr_count[i]           = '0;
            rd_count[i]           = '0;
            partial_drop_count[i] = '0;
            req_wr_pending[i]     = '0;
        end
    endfunction

    protected function longint unsigned pack_read_key(int unsigned lane, bit [`AXI_DEFAULT_ID_WIDTH-1:0] id);
        longint unsigned res = lane;
        return (res << 32) | longint'(id);
    endfunction

    protected function void get_burst_range(
        input  axi_slave_item_base_t item,
        output bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] start_addr,
        output bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] end_addr
    );
        logic [63:0] s64, e64;
        axi_compute_burst_range(64'(item.axi_addr), item.axi_len, item.axi_size, item.axi_burst,
                                `AXI_DEFAULT_ADDR_WIDTH, s64, e64);
        start_addr = s64[`AXI_DEFAULT_ADDR_WIDTH-1:0];
        end_addr   = e64[`AXI_DEFAULT_ADDR_WIDTH-1:0];
    endfunction

    // Independent STORAGE-mode response prediction hooks (overrideable or page-mapped)
    virtual function axi_resp_e hook_predict_bresp(axi_slave_item_base_t t);
        bit [3:0] page;
        if (!enable_storage_err_map || t == null) return OKAY;
        page = t.axi_addr[11:8];
        case (page)
            4'hA: return EXOKAY;
            4'hB: return SLVERR;
            4'hC: return DECERR;
            4'hD: return SLVERR;
            default: return OKAY;
        endcase
    endfunction

    virtual function axi_resp_e hook_predict_rresp(axi_slave_item_base_t t, int unsigned beat_idx);
        bit [3:0] page;
        if (!enable_storage_err_map || t == null) return OKAY;
        page = t.axi_addr[11:8];
        case (page)
            4'hA: return EXOKAY;
            4'hB: return SLVERR;
            4'hC: return DECERR;
            4'hD: begin
                case (beat_idx % 4)
                    0: return OKAY;
                    1: return EXOKAY;
                    2: return SLVERR;
                    default: return DECERR;
                endcase
            end
            default: return OKAY;
        endcase
    endfunction

    protected function bit has_write_hazard(
        int unsigned lane,
        bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] rd_start,
        bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] rd_end
    );
        if (!active_wr_start_q.exists(lane)) return 1'b0;
        for (int unsigned i = 0; i < active_wr_start_q[lane].size(); i++) begin
            if (axi_ranges_overlap(64'(rd_start), 64'(rd_end),
                                   64'(active_wr_start_q[lane][i]), 64'(active_wr_end_q[lane][i])))
                return 1'b1;
        end
        return 1'b0;
    endfunction

    protected function bit has_older_deferred_same_id(
        int unsigned lane,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id,
        int unsigned max_idx
    );
        int unsigned limit;
        if (!deferred_rd_q.exists(lane)) return 1'b0;
        limit = (max_idx < deferred_rd_q[lane].size()) ? max_idx : deferred_rd_q[lane].size();
        for (int unsigned i = 0; i < limit; i++) begin
            if (deferred_rd_q[lane][i].axi_id == id)
                return 1'b1;
        end
        return 1'b0;
    endfunction

    protected function void capture_expected_read(int unsigned lane, axi_slave_item_base_t req);
        axi_slave_item_base_t snap;
        longint unsigned k;
        snap = axi_slave_item_base_t::type_id::create($sformatf("ref_rd_snap_l%0d", lane));
        snap.copy(req);
        storage[lane].read_burst(snap.axi_addr, snap.axi_len, snap.axi_size, snap.axi_burst, snap.axi_data, snap.axi_rresp);
        for (int unsigned b = 0; b <= snap.axi_len && b < snap.axi_rresp.size(); b++)
            snap.axi_rresp[b] = hook_predict_rresp(snap, b);
        k = pack_read_key(lane, snap.axi_id);
        sampled_rd_q[k].push_back(snap);
    endfunction

    // Subscriber delegation hook (is_exp=1: AW / req_port; is_exp=0: completed mon_port)
    virtual function void handle_lane_trans(int unsigned lane, bit is_exp, axi_slave_item_base_t t);
        if (is_exp) begin
            bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] s_addr, e_addr;
            if (lane >= num_lanes) begin
                `uvm_fatal("REF_INVALID_LANE", $sformatf("Invalid lane index %0d (max %0d) in '%s'", lane, num_lanes - 1, get_full_name()))
            end
            if (ref_mode == STORAGE) begin
                if (t.axi_kind == WRITE && t.get_name() == "slv_aw_notify") begin
                    get_burst_range(t, s_addr, e_addr);
                    active_wr_start_q[lane].push_back(s_addr);
                    active_wr_end_q[lane].push_back(e_addr);
                    active_wr_id_q[lane].push_back(t.axi_id);
                end else if (t.axi_kind == WRITE) begin
                    int unsigned exp_beats = t.axi_len + 1;
                    bit removed_wr = 1'b0;
                    if (t.axi_data.size() == exp_beats && t.axi_wstrb.size() == exp_beats) begin
                        storage[lane].write_burst(t.axi_addr, t.axi_len, t.axi_size, t.axi_burst, t.axi_data, t.axi_wstrb);
                        req_wr_pending[lane]++;
                    end
                    get_burst_range(t, s_addr, e_addr);
                    if (active_wr_start_q.exists(lane)) begin
                        for (int unsigned i = 0; i < active_wr_start_q[lane].size(); i++) begin
                            if (active_wr_id_q[lane][i] == t.axi_id &&
                                active_wr_start_q[lane][i] == s_addr &&
                                active_wr_end_q[lane][i] == e_addr) begin
                                active_wr_start_q[lane].delete(i);
                                active_wr_end_q[lane].delete(i);
                                active_wr_id_q[lane].delete(i);
                                removed_wr = 1'b1;
                                break;
                            end
                        end
                        if (!removed_wr) begin
                            for (int unsigned i = 0; i < active_wr_start_q[lane].size(); i++) begin
                                if (active_wr_start_q[lane][i] == s_addr && active_wr_end_q[lane][i] == e_addr) begin
                                    active_wr_start_q[lane].delete(i);
                                    active_wr_end_q[lane].delete(i);
                                    active_wr_id_q[lane].delete(i);
                                    break;
                                end
                            end
                        end
                    end
                    if (deferred_rd_q.exists(lane)) begin
                        for (int unsigned idx = 0; idx < deferred_rd_q[lane].size(); ) begin
                            bit [`AXI_DEFAULT_ADDR_WIDTH-1:0] rd_s, rd_e;
                            axi_slave_item_base_t cand = deferred_rd_q[lane][idx];
                            get_burst_range(cand, rd_s, rd_e);
                            if (!has_write_hazard(lane, rd_s, rd_e) &&
                                !has_older_deferred_same_id(lane, cand.axi_id, idx)) begin
                                deferred_rd_q[lane].delete(idx);
                                capture_expected_read(lane, cand);
                            end else
                                idx++;
                        end
                    end
                end else if (t.axi_kind == READ) begin
                    get_burst_range(t, s_addr, e_addr);
                    if (has_write_hazard(lane, s_addr, e_addr) ||
                        (deferred_rd_q.exists(lane) && has_older_deferred_same_id(lane, t.axi_id, deferred_rd_q[lane].size()))) begin
                        axi_slave_item_base_t def_rd = axi_slave_item_base_t::type_id::create($sformatf("ref_def_rd_l%0d", lane));
                        def_rd.copy(t);
                        deferred_rd_q[lane].push_back(def_rd);
                        raw_deferral_count++;
                    end else
                        capture_expected_read(lane, t);
                end
            end
            return;
        end
        predict_slave_trans(lane, t);
    endfunction

    protected function void copy_write_payload(axi_slave_item_base_t src, axi_master_item_base_t dst);
        dst.axi_data = new[src.axi_data.size()];
        for (int unsigned i = 0; i < src.axi_data.size(); i++)
            dst.axi_data[i] = src.axi_data[i];

        dst.axi_wstrb = new[src.axi_wstrb.size()];
        for (int unsigned i = 0; i < src.axi_wstrb.size(); i++)
            dst.axi_wstrb[i] = src.axi_wstrb[i];
    endfunction

    // Indexed transaction processing methods with item cloning and partial burst filtering
    virtual function void predict_slave_trans(int unsigned lane, axi_slave_item_base_t t);
        axi_master_item_base_t exp_item;
        int unsigned exp_beats;

        if (lane >= num_lanes) begin
            `uvm_fatal("REF_INVALID_LANE", $sformatf("Invalid lane index %0d (max %0d) in '%s'", lane, num_lanes - 1, get_full_name()))
        end

        // Partial transaction filter: double protection against incomplete bursts
        exp_beats = t.axi_len + 1;
        if (t.axi_data.size() != exp_beats ||
            (t.axi_kind == WRITE && t.axi_wstrb.size() != exp_beats) ||
            (t.axi_kind == READ  && t.axi_rresp.size() != exp_beats)) begin
            partial_drop_count[lane]++;
            `uvm_warning("REF_PARTIAL_DROP", $sformatf("[LANE %0d] Dropping partial %s transaction (ID=0x%0h ADDR=0x%08h LEN=%0d)",
                                                       lane, t.axi_kind.name(), t.axi_id, t.axi_addr, t.axi_len))
            return;
        end

        exp_item = axi_master_item_base_t::type_id::create($sformatf("ref_exp_item_l%0d", lane));
        exp_item.axi_kind         = t.axi_kind;
        exp_item.axi_addr         = t.axi_addr;
        exp_item.axi_len          = t.axi_len;
        exp_item.axi_size         = t.axi_size;
        exp_item.axi_burst        = t.axi_burst;
        exp_item.axi_id           = t.axi_id;
        exp_item.axi_wid          = (t.protocol_version == AXI4) ? '0 : t.axi_wid;
        exp_item.protocol_version = t.protocol_version;

        if (ref_mode == DIRECT) begin
            exp_item.axi_bresp = t.axi_bresp;
            copy_write_payload(t, exp_item);
            exp_item.axi_rresp = new[t.axi_rresp.size()];
            for (int unsigned i = 0; i < t.axi_rresp.size(); i++)
                exp_item.axi_rresp[i] = t.axi_rresp[i];
        end else begin // STORAGE mode
            if (t.axi_kind == WRITE) begin
                if (req_wr_pending[lane] > 0)
                    req_wr_pending[lane]--;
                else
                    storage[lane].write_burst(t.axi_addr, t.axi_len, t.axi_size, t.axi_burst, t.axi_data, t.axi_wstrb);
                exp_item.axi_bresp = hook_predict_bresp(t);
                copy_write_payload(t, exp_item);
                exp_item.axi_rresp = new[0];
            end else begin // READ mode
                longint unsigned k = pack_read_key(lane, t.axi_id);
                exp_item.axi_bresp = OKAY;
                exp_item.axi_wstrb = new[0];
                if (sampled_rd_q.exists(k) && sampled_rd_q[k].size() > 0) begin
                    axi_slave_item_base_t snap = sampled_rd_q[k].pop_front();
                    if (sampled_rd_q[k].size() == 0) sampled_rd_q.delete(k);
                    exp_item.axi_data  = snap.axi_data;
                    exp_item.axi_rresp = snap.axi_rresp;
                end else begin
                    storage[lane].read_burst(t.axi_addr, t.axi_len, t.axi_size, t.axi_burst, exp_item.axi_data, exp_item.axi_rresp);
                    for (int unsigned b = 0; b <= t.axi_len && b < exp_item.axi_rresp.size(); b++)
                        exp_item.axi_rresp[b] = hook_predict_rresp(t, b);
                end
            end
        end

        if (exp_item.axi_kind == WRITE) begin
            exp_item.is_error = (exp_item.axi_bresp != OKAY);
        end else begin
            exp_item.is_error = 1'b0;
            for (int unsigned i = 0; i < exp_item.axi_rresp.size(); i++) begin
                if (exp_item.axi_rresp[i] != OKAY)
                    exp_item.is_error = 1'b1;
            end
        end

        // Telemetry accounting
        processed_count[lane]++;
        if (t.axi_kind == WRITE) begin
            wr_count[lane]++;
        end else
            rd_count[lane]++;

        `uvm_info("REF_MODEL", $sformatf("Lane %0d predicted master item in %s mode (ID=0x%0h, ADDR=0x%08h, KIND=%s)",
                                         lane, ref_mode.name(), exp_item.axi_id, exp_item.axi_addr, exp_item.axi_kind.name()), UVM_HIGH)

        exp_port[lane].write(exp_item);
    endfunction

    // Run phase: direct VIF reset monitoring via clocking block iff and prediction state flush
    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);
        if (vif == null && slv_vif == null) return;

        forever begin
            if (vif != null) begin
                @(vif.mon_cb iff (vif.reset_n === 1'b0));
                `uvm_info("REF_MODEL", $sformatf("Reset asserted on VIF (reset_n=0) at %0t, flushing reference state to zero", $realtime), UVM_LOW)
                flush_state();
                @(vif.mon_cb iff (vif.reset_n === 1'b1));
                `uvm_info("REF_MODEL", $sformatf("Reset released on VIF (reset_n=1) at %0t, reference model ready", $realtime), UVM_LOW)
            end else begin
                @(slv_vif.mon_cb iff (slv_vif.reset_n === 1'b0));
                `uvm_info("REF_MODEL", $sformatf("Reset asserted on slave VIF (reset_n=0) at %0t, flushing reference state to zero", $realtime), UVM_LOW)
                flush_state();
                @(slv_vif.mon_cb iff (slv_vif.reset_n === 1'b1));
                `uvm_info("REF_MODEL", $sformatf("Reset released on slave VIF (reset_n=1) at %0t, reference model ready", $realtime), UVM_LOW)
            end
        end
    endtask

    // Flush reference prediction state: clears backing storage memory while preserving lifetime telemetry
    virtual function void flush_state();
        for (int unsigned i = 0; i < num_lanes; i++) begin
            if (storage[i] != null)
                storage[i].clear();
            if (i < req_wr_pending.size())
                req_wr_pending[i] = '0;
        end
        active_wr_start_q.delete();
        active_wr_end_q.delete();
        active_wr_id_q.delete();
        deferred_rd_q.delete();
        sampled_rd_q.delete();
        `uvm_info("REF_MODEL", "Reference model reset completed: backing memory storage cleared (lifetime telemetry counters preserved)", UVM_LOW)
    endfunction

    // Coverage telemetry accessors
    virtual function int unsigned get_raw_deferral_count();
        return raw_deferral_count;
    endfunction

    virtual function int unsigned get_total_partial_drops();
        int unsigned total = 0;
        for (int unsigned i = 0; i < partial_drop_count.size(); i++)
            total += partial_drop_count[i];
        return total;
    endfunction

    // Report phase: display prediction telemetry summary
    virtual function void report_phase(uvm_phase phase);
        string s;
        super.report_phase(phase);

        s = "\n=================================================================================\n";
        s = {s, "                     AXI REFERENCE MODEL TELEMETRY SUMMARY                       \n"};
        s = {s, "=================================================================================\n"};
        s = {s, $sformatf("  Operational Mode      : %s\n", ref_mode.name())};
        for (int unsigned lane = 0; lane < num_lanes; lane++) begin
            s = {s, $sformatf("  Lane %0d Total: %-6d (Writes: %-6d | Reads: %-6d | Partial Drops: %-4d)\n",
                              lane, processed_count[lane], wr_count[lane], rd_count[lane], partial_drop_count[lane])};
        end
        s = {s, "=================================================================================\n"};
        `uvm_info("REF_REPORT", s, UVM_LOW)
    endfunction

endclass

`endif