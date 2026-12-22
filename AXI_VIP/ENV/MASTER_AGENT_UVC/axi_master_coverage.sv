//------------------------------------------------------------------------------
// File        : axi_master_coverage.sv
// Component   : axi_master_coverage
// Package     : axi_master_pkg
// Role        : Master Component
// Author      : krishna.p
// Description : Layered functional coverage subscriber sampling observed AXI3/4
//               master transactions, beat strobes, responses, and agent config.
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_COVERAGE_SV
`define AXI_MASTER_COVERAGE_SV

class axi_master_coverage #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_subscriber#(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH));

    localparam int STRB_WIDTH      = DATA_WIDTH / 8;
    localparam int MAX_SIZE        = $clog2(STRB_WIDTH);
    localparam int ID_WIDTH        = `AXI_DEFAULT_ID_WIDTH;
    localparam int MAX_ID          = (1 << ID_WIDTH) - 1;
    localparam int AT_LEAST_COMMON = (ADDR_WIDTH == 32 && DATA_WIDTH == 32) ? 100 : 1;
    localparam int AT_LEAST_MED    = (ADDR_WIDTH == 32 && DATA_WIDTH == 32) ? 20  : 1;
    localparam int AT_LEAST_RARE   = (ADDR_WIDTH == 32 && DATA_WIDTH == 32) ? 4   : 1;

    // Configuration handle (assigned by axi_master_agent)
    axi_master_agent_config#(ADDR_WIDTH, DATA_WIDTH) agent_config;

    // Snapshot fields sampled via built-in cg.sample()
    protected axi_version_e           s_ver;
    protected axi_trans_kind_e        s_kind;
    protected bit [1:0]               s_burst_raw;
    protected bit [2:0]               s_size_val;
    protected bit [7:0]               s_len_val;
    protected bit [ID_WIDTH-1:0]      s_id_val;
    protected bit                     s_id_ge16;
    protected bit                     s_wid_eq_id;
    protected int unsigned            s_reach_4k;
    protected bit                     s_page_base_start;
    protected bit [1:0]               s_addr_lsb;
    protected bit                     s_oob_top_space;
    protected bit                     s_touches_4gb;

    protected axi_strb_pat_e          s_strb_pat;
    protected axi_resp_e              s_bresp_val;
    protected axi_resp_e              s_rresp_val;
    protected bit                     s_mixed_rresp;
    protected bit                     s_is_multi_beat_rd;

    protected bit                     s_is_pipe;
    protected int unsigned            s_pipe_depth;
    protected bit                     s_drive_delays;
    protected uvm_active_passive_enum s_act_pas;
    protected bit                     s_checks_en;
    protected bit                     s_w_ilv;

    // Sample counters for report_phase telemetry
    protected int unsigned txn_sampled_cnt  = 0;
    protected int unsigned beat_sampled_cnt = 0;
    protected bit          cfg_sampled      = 1'b0;

    `uvm_component_param_utils(axi_master_coverage#(ADDR_WIDTH, DATA_WIDTH))

    // Protocol & Transaction Covergroup (Sampled once per completed transaction)
    covergroup cg_axi_txn_protocol;
        option.per_instance            = 1;
        type_option.merge_instances    = 1;
        option.detect_overlap          = 1;
        option.cross_num_print_missing = 1000;

        cp_version: coverpoint s_ver {
            option.at_least = AT_LEAST_MED;
            bins axi3 = {AXI3};
            bins axi4 = {AXI4};
        }

        cp_kind: coverpoint s_kind {
            option.at_least = AT_LEAST_COMMON;
            bins wr = {WRITE};
            bins rd = {READ};
        }

        cp_kind_trans: coverpoint s_kind {
            option.at_least = AT_LEAST_COMMON;
            bins wr_to_rd     = (WRITE => READ);
            bins rd_to_wr     = (READ  => WRITE);
            bins back2back_wr = (WRITE => WRITE);
            bins back2back_rd = (READ  => READ);
        }

        // Reserved burst encoding 2'b11 is illegal per AMBA AXI
        cp_burst: coverpoint s_burst_raw {
            option.at_least = AT_LEAST_MED;
            bins         fixed    = {2'b00};
            bins         incr     = {2'b01};
            bins         wrap     = {2'b10};
            illegal_bins reserved = {2'b11};
        }

        // Width-adaptive size bins up to DATA_WIDTH/8 bytes; wider transfers are illegal
        cp_size: coverpoint s_size_val {
            option.at_least = AT_LEAST_COMMON;
            bins         sizes[]         = {[0 : MAX_SIZE]};
            illegal_bins ill_size_gt_bus = {[MAX_SIZE + 1 : 7]};
        }

        cp_len: coverpoint s_len_val {
            option.at_least = AT_LEAST_RARE;
            bins single      = {0};
            bins short_burst = {[1:3]};
            bins mid_burst   = {[4:15]};
            bins ext_mid     = {[16:63]};
            bins ext_high    = {[64:254]};
            bins axi4_max    = {255};
        }

        // Legal WRAP burst lengths are 2, 4, 8, or 16 beats
        cp_wrap_len: coverpoint s_len_val iff (s_burst_raw == 2'b10) {
            option.at_least = AT_LEAST_MED;
            bins         wrap_2       = {1};
            bins         wrap_4       = {3};
            bins         wrap_8       = {7};
            bins         wrap_16      = {15};
            illegal_bins ill_wrap_len = {0, 2, [4:6], [8:14], [16:255]};
        }

        // AXI3 bursts are capped at 16 beats (len <= 15)
        cp_axi3_len_illegal: coverpoint s_len_val iff (s_ver == AXI3) {
            option.at_least = AT_LEAST_MED;
            bins         legal_axi3    = {[0:15]};
            illegal_bins ill_axi3_gt15 = {[16:255]};
        }

        // FIXED bursts are capped at 16 beats (len <= 15) in AXI3 and AXI4
        cp_fixed_len_illegal: coverpoint s_len_val iff (s_burst_raw == 2'b00) {
            option.at_least = AT_LEAST_MED;
            bins         legal_fixed    = {[0:15]};
            illegal_bins ill_fixed_gt15 = {[16:255]};
        }

        cp_id: coverpoint s_id_val {
            option.at_least = AT_LEAST_COMMON;
            bins id_zero  = {0};
            bins id_low   = {[1:7]};
            bins id_upper = {[8:MAX_ID]};
        }

        // AXI3 requires WID == AWID on writes; AXI4 requires WID == 0
        cp_axi3_wid_match: coverpoint s_wid_eq_id iff (s_ver == AXI3 && s_kind == WRITE) {
            option.at_least = AT_LEAST_COMMON;
            bins         wid_eq_id = {1'b1};
            illegal_bins wid_ne_id = {1'b0};
        }

        cp_axi4_wid_zero: coverpoint s_wid_eq_id iff (s_ver == AXI4 && s_kind == WRITE) {
            option.at_least = AT_LEAST_COMMON;
            bins         wid_zero    = {1'b1};
            illegal_bins wid_nonzero = {1'b0};
        }

        // INCR bursts may reach the 4KB boundary (4096) without crossing (>4096 illegal)
        cp_4k_reach: coverpoint s_reach_4k iff (s_burst_raw == 2'b01) {
            option.at_least = AT_LEAST_RARE;
            bins         sub_4k       = {[1:4095]};
            bins         exact_4k_hit = {4096};
            illegal_bins ill_4k_cross = {[4097:65536]};
        }

        // Distinguishes 4KB page-aligned start (offset 0x000) from mid-page starts
        cp_page_base: coverpoint s_page_base_start iff (s_burst_raw == 2'b01) {
            option.at_least = AT_LEAST_COMMON;
            bins page_aligned_start = {1'b1};
            bins non_zero_offset    = {1'b0};
        }

        cp_unaligned_addr: coverpoint s_addr_lsb {
            option.at_least = AT_LEAST_COMMON;
            bins lsb_00 = {2'b00};
            bins lsb_01 = {2'b01};
            bins lsb_10 = {2'b10};
            bins lsb_11 = {2'b11};
        }

        // Bursts near {ADDR_WIDTH{1'b1}} check top-of-address-space handling without wrap aliasing
        cp_oob_top_space: coverpoint s_oob_top_space {
            option.at_least = AT_LEAST_RARE;
            bins normal_space      = {1'b0};
            bins top_of_addr_space = {1'b1};
        }

        cx_kind_x_burst: cross cp_kind, cp_burst {
            option.at_least = AT_LEAST_MED;
        }

        cx_burst_x_size: cross cp_burst, cp_size {
            option.at_least = AT_LEAST_MED;
        }

        // Prune protocol-illegal burst/length combinations per version
        cx_version_x_burst_x_len: cross cp_version, cp_burst, cp_len {
            option.at_least = AT_LEAST_RARE;
            ignore_bins axi3_gt15       = binsof(cp_version.axi3) && binsof(cp_len) intersect {[16:255]};
            ignore_bins fixed_gt15      = binsof(cp_burst.fixed) && binsof(cp_len) intersect {[16:255]};
            ignore_bins wrap_gt15       = binsof(cp_burst.wrap)  && binsof(cp_len) intersect {[16:255]};
            ignore_bins wrap_not_single = binsof(cp_burst.wrap)  && binsof(cp_len.single);
        }

        // Ensures AWID and ARID overlap across all ID range buckets
        cx_kind_x_id: cross cp_kind, cp_id {
            option.at_least = AT_LEAST_COMMON;
        }
    endgroup

    // Beat-Level Write Strobe Covergroup (Sampled once per beat on WRITE transactions)
    covergroup cg_axi_wstrb;
        option.per_instance            = 1;
        type_option.merge_instances    = 1;
        option.detect_overlap          = 1;
        option.cross_num_print_missing = 1000;

        cp_size: coverpoint s_size_val {
            option.at_least = AT_LEAST_COMMON;
            bins sizes[] = {[0 : MAX_SIZE]};
        }

        // Multi-lane patterns are split into cp_strb_multi_lane (gated on STRB_WIDTH >= 4)
        cp_strb_pattern: coverpoint s_strb_pat {
            option.at_least = AT_LEAST_RARE;
            bins        strb_zero                = {PAT_ZERO};
            bins        strb_full                = {PAT_FULL};
            bins        strb_one_hot             = {PAT_ONE_HOT};
            ignore_bins multi_handled_separately = {PAT_HALFWORD, PAT_SPARSE};
        }

        // Weighted only when data bus is >= 32 bits (STRB_WIDTH >= 4)
        cp_strb_multi_lane: coverpoint s_strb_pat {
            option.weight   = (STRB_WIDTH >= 4) ? 1 : 0;
            option.at_least = AT_LEAST_COMMON;
            bins        strb_halfword             = {PAT_HALFWORD};
            bins        strb_sparse               = {PAT_SPARSE};
            ignore_bins single_handled_separately = {PAT_ZERO, PAT_FULL, PAT_ONE_HOT};
        }

        // Narrow transfers require ONE_HOT or multi-lane strobes; full/zero apply at bus width
        cx_size_x_strb_pattern: cross cp_size, cp_strb_pattern {
            option.at_least = AT_LEAST_RARE;
            ignore_bins narrow_no_full = binsof(cp_size) intersect {[0 : MAX_SIZE - 1]} && binsof(cp_strb_pattern.strb_full);
            ignore_bins narrow_no_zero = binsof(cp_size) intersect {[0 : MAX_SIZE - 1]} && binsof(cp_strb_pattern.strb_zero);
        }
    endgroup

    // Response Status & Error Transition Covergroup
    covergroup cg_axi_resp;
        option.per_instance         = 1;
        type_option.merge_instances = 1;
        option.detect_overlap       = 1;

        cp_bresp: coverpoint s_bresp_val iff (s_kind == WRITE) {
            option.at_least = AT_LEAST_RARE;
            bins okay   = {OKAY};
            bins exokay = {EXOKAY};
            bins slverr = {SLVERR};
            bins decerr = {DECERR};
        }

        cp_rresp: coverpoint s_rresp_val iff (s_kind == READ) {
            option.at_least = AT_LEAST_RARE;
            bins okay   = {OKAY};
            bins exokay = {EXOKAY};
            bins slverr = {SLVERR};
            bins decerr = {DECERR};
        }

        // Beat-by-beat RRESP status transitions across mixed-error bursts
        cp_rresp_trans: coverpoint s_rresp_val iff (s_kind == READ) {
            option.at_least = AT_LEAST_RARE;
            bins okay_to_exokay   = (OKAY   => EXOKAY);
            bins exokay_to_slverr = (EXOKAY => SLVERR);
            bins slverr_to_decerr = (SLVERR => DECERR);
        }

        // Distinguishes uniform read bursts from mixed-beat error bursts
        cp_mixed_rresp_burst: coverpoint s_mixed_rresp iff (s_kind == READ && s_is_multi_beat_rd) {
            option.at_least = AT_LEAST_RARE;
            bins uniform_resp      = {1'b0};
            bins mixed_error_burst = {1'b1};
        }
    endgroup

    // Master Agent Configuration Covergroup
    covergroup cg_axi_agent_cfg;
        option.per_instance         = 1;
        type_option.merge_instances = 1;
        option.detect_overlap       = 1;

        cp_pipelined: coverpoint s_is_pipe {
            bins sequential = {1'b0};
            bins pipelined  = {1'b1};
        }

        cp_pipeline_depth: coverpoint s_pipe_depth iff (s_is_pipe) {
            bins shallow = {[1:4]};
            bins mid     = {[5:15]};
            bins deep    = {[16:32]};
        }

        cp_drive_delays: coverpoint s_drive_delays {
            bins zero_gap = {1'b0};
            bins delayed  = {1'b1};
        }

        cp_active_passive: coverpoint s_act_pas {
            bins active  = {UVM_ACTIVE};
            bins passive = {UVM_PASSIVE};
        }

        cp_checks_en: coverpoint s_checks_en {
            bins checks_off = {1'b0};
            bins checks_on  = {1'b1};
        }

        cp_axi3_w_interleave: coverpoint s_w_ilv iff (s_ver == AXI3) {
            bins ilv_off = {1'b0};
            bins ilv_on  = {1'b1};
        }
    endgroup

    // Extended ID Coverage (Instantiated strictly when ID_WIDTH > 4 so 32b builds stay clean)
    covergroup cg_axi_id_ext;
        option.per_instance         = 1;
        type_option.merge_instances = 1;
        // Extended IDs >= 16 exercised on 6-bit and 8-bit ID_WIDTH builds
        cp_id_ext: coverpoint s_id_ge16 {
            bins base_id     = {1'b0};
            bins ext_id_ge16 = {1'b1};
        }
    endgroup

    // Extended 64-Bit 4GB Boundary Coverage (Instantiated strictly when ADDR_WIDTH > 32)
    covergroup cg_axi_4gb_addr;
        option.per_instance         = 1;
        type_option.merge_instances = 1;
        // 64-bit addressing reaching or crossing the 4GB boundary when ADDR_WIDTH > 32
        cp_4gb_boundary: coverpoint s_touches_4gb {
            bins below_4gb         = {1'b0};
            bins near_or_above_4gb = {1'b1};
        }
    endgroup

    // Constructor
    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
        cg_axi_txn_protocol = new();
        cg_axi_wstrb        = new();
        cg_axi_resp         = new();
        cg_axi_agent_cfg    = new();
        cg_axi_txn_protocol.set_inst_name({get_full_name(), ".cg_axi_txn_protocol"});
        cg_axi_wstrb.set_inst_name({get_full_name(), ".cg_axi_wstrb"});
        cg_axi_resp.set_inst_name({get_full_name(), ".cg_axi_resp"});
        cg_axi_agent_cfg.set_inst_name({get_full_name(), ".cg_axi_agent_cfg"});
        if (ID_WIDTH > 4) begin
            cg_axi_id_ext = new();
            cg_axi_id_ext.set_inst_name({get_full_name(), ".cg_axi_id_ext"});
        end
        if (ADDR_WIDTH > 32) begin
            cg_axi_4gb_addr = new();
            cg_axi_4gb_addr.set_inst_name({get_full_name(), ".cg_axi_4gb_addr"});
        end
    endfunction

    // Analysis subscriber write callback
    virtual function void write(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) t);
        virtual axi_master_if#(ADDR_WIDTH, DATA_WIDTH) vif;
        bit              has_checks_active;
        bit              valid_non_xz;
        longint unsigned total_bytes;
        bit [ADDR_WIDTH-1:0] max_addr_val;
        bit [63:0]       a64_start;
        bit [63:0]       a64_end;
        bit              mixed_r;
        axi_resp_e       first_r;

        if (t == null) return;

        vif = (agent_config != null) ? agent_config.get_vif() : null;
        has_checks_active = (vif != null) ? vif.has_checks :
                            ((agent_config != null) ? agent_config.get_has_checks() : 1'b1);

        if (agent_config != null) begin
            s_is_pipe      = agent_config.get_is_pipelined();
            s_pipe_depth   = agent_config.get_max_pipeline_depth();
            s_drive_delays = agent_config.get_enable_drive_delays();
            s_act_pas      = agent_config.get_active_passive();
            s_checks_en    = has_checks_active;
            s_ver          = agent_config.get_version();
            s_w_ilv        = agent_config.get_enable_axi3_w_interleave();
            cg_axi_agent_cfg.sample();
            cfg_sampled    = 1'b1;
        end

        valid_non_xz = !$isunknown({t.axi_addr, t.axi_len, t.axi_size, t.axi_burst,
                                    t.axi_id, t.axi_wid, t.protocol_version, t.axi_kind});
        if (!has_checks_active || !valid_non_xz)
            return;

        // Guard against sampling incomplete/invalid transactions from negative wire-injection tests
        if ((t.axi_burst == 2'b11) || ((32'd1 << t.axi_size) > STRB_WIDTH))
            return;
        if ((t.protocol_version == AXI3 && t.axi_len > 15) ||
            (t.axi_burst == FIXED && t.axi_len > 15) ||
            (t.axi_burst == WRAP && !(t.axi_len inside {1, 3, 7, 15})))
            return;

        s_reach_4k = (int'(t.axi_addr & 12'hFFF)) + ((int'(t.axi_len) + 1) << t.axi_size);
        if (t.axi_burst == INCR && s_reach_4k > 4096)
            return;

        s_ver             = t.protocol_version;
        s_kind            = t.axi_kind;
        s_burst_raw       = t.axi_burst[1:0];
        s_size_val        = t.axi_size;
        s_len_val         = t.axi_len;
        s_id_val          = t.axi_id;
        s_id_ge16         = (t.axi_id >= 16);
        s_wid_eq_id       = (t.protocol_version == AXI3) ? (t.axi_wid == t.axi_id) : (t.axi_wid == '0);
        s_page_base_start = ((t.axi_addr & 12'hFFF) == 12'h000);
        s_addr_lsb        = t.axi_addr[1:0];
        max_addr_val      = {ADDR_WIDTH{1'b1}};
        total_bytes       = (64'd1 + longint'(t.axi_len)) << t.axi_size;
        s_oob_top_space   = (t.axi_addr >= (max_addr_val - 'hFF));
        s_touches_4gb     = 1'b0;
        if (ADDR_WIDTH > 32) begin
            a64_start = 64'(t.axi_addr);
            a64_end   = a64_start + total_bytes - 64'd1;
            s_touches_4gb = ((a64_start >> 32) != (a64_end >> 32)) ||
                            (a64_start[31:0] >= 32'hFFFF_FF00) ||
                            (a64_start[32] == 1'b1);
        end

        cg_axi_txn_protocol.sample();
        if (cg_axi_id_ext != null)
            cg_axi_id_ext.sample();
        if (cg_axi_4gb_addr != null)
            cg_axi_4gb_addr.sample();
        txn_sampled_cnt++;

        if (t.axi_kind == WRITE) begin
            foreach (t.axi_wstrb[i]) begin
                s_strb_pat = axi_classify_wstrb(64'(t.axi_wstrb[i]), STRB_WIDTH);
                cg_axi_wstrb.sample();
                beat_sampled_cnt++;
            end
            s_bresp_val        = t.axi_bresp;
            s_rresp_val        = OKAY;
            s_mixed_rresp      = 1'b0;
            s_is_multi_beat_rd = 1'b0;
            cg_axi_resp.sample();
        end else begin
            mixed_r = 1'b0;
            first_r = (t.axi_rresp.size() > 0) ? t.axi_rresp[0] : OKAY;
            foreach (t.axi_rresp[i])
                if (t.axi_rresp[i] != first_r) mixed_r = 1'b1;
            s_bresp_val        = OKAY;
            s_mixed_rresp      = mixed_r;
            s_is_multi_beat_rd = (t.axi_len > 0);
            foreach (t.axi_rresp[i]) begin
                s_rresp_val = t.axi_rresp[i];
                cg_axi_resp.sample();
                beat_sampled_cnt++;
            end
        end
    endfunction

    // Report phase: ensure 0-txn configs are sampled and publish per-instance coverage telemetry
    virtual function void report_phase(uvm_phase phase);
        virtual axi_master_if#(ADDR_WIDTH, DATA_WIDTH) vif;
        super.report_phase(phase);
        if (!cfg_sampled && agent_config != null) begin
            vif = agent_config.get_vif();
            s_is_pipe      = agent_config.get_is_pipelined();
            s_pipe_depth   = agent_config.get_max_pipeline_depth();
            s_drive_delays = agent_config.get_enable_drive_delays();
            s_act_pas      = agent_config.get_active_passive();
            s_checks_en    = (vif != null) ? vif.has_checks : agent_config.get_has_checks();
            s_ver          = agent_config.get_version();
            s_w_ilv        = agent_config.get_enable_axi3_w_interleave();
            cg_axi_agent_cfg.sample();
            cfg_sampled    = 1'b1;
        end
        `uvm_info("MST_COV_REPORT", $sformatf(
            "%s | Txns=%0d Beats=%0d | Protocol=%.2f%% | WSTRB=%.2f%% | Resp=%.2f%% | Cfg=%.2f%%",
            get_full_name(), txn_sampled_cnt, beat_sampled_cnt,
            cg_axi_txn_protocol.get_inst_coverage(),
            cg_axi_wstrb.get_inst_coverage(),
            cg_axi_resp.get_inst_coverage(),
            cg_axi_agent_cfg.get_inst_coverage()), UVM_LOW)
    endfunction

endclass

`endif
