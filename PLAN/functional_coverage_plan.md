# AXI3/4 UVM VIP — Functional Coverage & SVA Verification Plan

Last Updated: 2026-12-07
Architecture: **Layered Hybrid** (Symmetric Master & Slave `covergroup`s + Interface SVA `cover property` + Environment `cg_axi_env_cfg`)

---

## 1. Physical Signal Inventory & SVA Audit Baseline (`clk` -> `rready`)

### 1.1 Exact Interface Signal Inventory (32 Signals)
All functional coverage and SVA assertions are anchored strictly to the **32 physical signals** declared in `AXI_VIP/ENV/MASTER_AGENT_UVC/axi_master_if.sv` and `AXI_VIP/ENV/SLAVE_AGENT_UVC/axi_slave_if.sv`:
- **Global (2)**: `clk`, `reset_n`
- **AW Channel (7)**: `awid`, `awaddr`, `awlen`, `awsize`, `awburst`, `awvalid`, `awready`
- **W Channel (6)**: `wid`, `wdata`, `wstrb`, `wlast`, `wvalid`, `wready`
- **B Channel (4)**: `bid`, `bresp`, `bvalid`, `bready`
- **AR Channel (7)**: `arid`, `araddr`, `arlen`, `arsize`, `arburst`, `arvalid`, `arready`
- **R Channel (6)**: `rid`, `rdata`, `rresp`, `rlast`, `rvalid`, `rready`
- **Explicitly Excluded (Not Present in Interfaces)**: `AxLOCK`, `AxCACHE`, `AxPROT`, `AxQOS`, `AxREGION`, `*USER`, and unpopulated monitor fields (`axi_slave_item_base::bvalid_delay` / `rvalid_delay[]` on monitor items, replaced by `(end_time - start_time)` cycle latency and interface stall `cover property` directives).

### 1.2 SVA Protocol Assertion Suite (38 Baseline + Gap-Closure SVAs)
Maintained symmetrically inside both `axi_master_if.sv` and `axi_slave_if.sv` (preserving all 38 baseline names/messages for `T5.*` `axi_err_report_catcher` compatibility):
- **Clock & Reset Lifecycle**: `sva_clk_no_x_z` (`@(clk)` X/Z check), `sva_reset_n_startup_low` (`reset_n === 1'b0` prior to initial release), `sva_reset_n_no_x_z`, `sva_reset_n_min_hold` (Extra 3: `$fell(reset_n) && first_clk_seen |=>` all 5 `VALID==0`), `sva_rst_val_zero` & `sva_rst_slave_val_zero` (using `first_clk_seen` so startup cycle 2+ reset is actively checked), `sva_rst_ready_no_x_z` (settled-reset `*READY` non-X/Z), `sva_post_reset_valid_low`.
- **Optional Strict Idle (`+define+VIP_STRICT_IDLE`, Extra 1)**: `sva_strict_rst_all_zero` and `sva_strict_idle_{aw,w,b,ar,r}_zero`.
- **Handshake Stability & Active-Lane `WDATA` (Extra 2)**: `sva_aw_handshake_stability`, `sva_w_handshake_stability` (checks `$stable(wstrb,wlast,wid)` unconditionally and `wdata` stability on active `wstrb[b]==1` byte lanes), `sva_ar_handshake_stability`, `sva_b_handshake_stability`, `sva_r_handshake_stability`.
- **Burst, Boundary, Size & Strobe Rules**: `sva_incr_4k_page_boundary_aw/ar`, `sva_wrap_burst_rules_aw/ar`, `sva_axi3_burst_len_cap_aw/ar`, `sva_fixed_burst_len_cap_aw/ar`, `sva_reserved_burst_aw/ar`, `sva_burst_size_max_aw/ar`, `sva_narrow_wstrb_legal`, `sva_axi4_wid_omitted`, `sva_axi3_wid_has_active_aw`.
- **`W`-before-`AW` & Stalled-`AW` Blind-Spot Closures**: `sva_early_w_max_len_axi4` (`w_beat_cnt <= 255`), `sva_early_w_strb_legal_axi4` (retroactive `WSTRB` check for completed and in-progress early `W` bursts), `sva_early_w_len_match_axi4/axi3`, and AXI3 stalled-`AW` (`awvalid && !awready && wid==awid`) live `WLAST`/`WSTRB`/overrun checking.
- **X/Z, LAST, Response Ordering, Watchdogs & End-of-Sim Drain**: `sva_ctrl_no_x_z_valid/ready`, `sva_{aw,w,b,ar,r}_payload_no_x_z`, `sva_{w,r}last_not_early`, `sva_{w,r}last_on_final_beat`, `sva_{w,r}_no_extra_beats`, `sva_bid_matches_active_aw`, `sva_bvalid_after_aw_and_wlast`, `sva_rvalid_matches_active_ar`, 5-channel `sva_*_stall_watchdog` (`MAX_WAIT_CYCLES=1024`, gated by `enable_watchdog`), and `final` pin-orphan check (gated by `has_checks && check_no_orphans_at_end`, cleared in `T5.2/5.4/5.5/5.7/5.8`).

---

## 2. Stage 1 — Complete 53-Testcase Coverage Extraction (`T1`–`T7.11`)

Every entry in `AXI_VIP/SIM/makefile` `REGRESS_LIST` (54 entries: `axi_base_test` + 53 testcases) is extracted below before consolidation:

| ID | Testcase | Extracted Coverage Items (Txn Bins, Config Knobs, SVA Events, Env State) |
|---|---|---|
| `Base` | `axi_base_test` | Baseline config defaults (`num_agents=1`, `DIRECT`, `UVM_ACTIVE`, `has_checks=1`, `has_coverage=1`), zero-traffic reset lifecycle (`sva_rst_val_zero`, `sva_post_reset_valid_low`). |
| `T1` | `axi_sanity_test` | `AXI4` & `AXI3` (`+AXI_VERSION`), `WRITE` & `READ`, `WRITE=>READ` / `READ=>WRITE`, `INCR`, `len=0` (`single`), `len=3` (`short`), `size=2` (`4B`), `STRB_FULL`, `OKAY`, `wid_eq_id`, `cov_*_hs`. |
| `T2.1` | `axi_burst_fixed_test` | `FIXED` (`2'b00`) `WRITE`/`READ`, `len` `0..15`, sizes `1B/2B/4B`, `cx_kind_x_burst`, `cx_burst_x_size`. |
| `T2.2` | `axi_burst_wrap_test` | `WRAP` (`2'b10`) `WRITE`/`READ`, `cp_wrap_len` `{1, 3, 7, 15}`, size-aligned start addr, `cx_version_x_burst_x_len`. |
| `T2.3` | `axi_burst_incr_long_test` | `INCR` extended lengths: `ext_mid` `[16:63]`, `ext_high` `[64:254]`, `axi4_max` (`255`) in `AXI4`; `<=15` in `AXI3`; `WRITE=>WRITE` / `READ=>READ`. |
| `T2.4` | `axi_4k_boundary_test` | `INCR` `cp_4k_reach.exact_4k_hit` (`4096`), `cp_4k_reach.sub_4k`, `cp_page_base.page_aligned_start` (`0x000`). |
| `T2.5` | `axi_wstrb_exact_test` | `cp_unaligned_addr` (`2'b00..2'b11`), narrow `1B`/`2B` transfers, `PAT_ONE_HOT`, `PAT_HALFWORD`, `cx_size_x_strb_pattern`. |
| `T2.6` | `axi_wstrb_sparse_test` | `STRB_SPARSE` multi-lane non-full masks (`PAT_SPARSE`) across multi-beat `INCR`/`WRAP`/`FIXED`. |
| `T2.7` | `axi_pipelined_depth_test` | `cp_pipelined=1`, `cp_pipeline_depth` `shallow` (`1..4`) & `mid` (`5..15`), concurrent outstanding `AW`/`W`/`AR`. |
| `T2.8` | `axi_raw_hazard_test` | `STORAGE` mode (`cp_ref_mode=STORAGE`), overlapping WR->RD address deferral (`cp_raw_deferral_hit=1`), `cp_txn_latency`. |
| `T2.9` | `axi_ready_backpressure_test` | Slave `AWREADY`/`WREADY`/`ARREADY` stalls (`cov_aw_stall`, `cov_w_stall`, `cov_ar_stall`), `cp_txn_latency.backpressured_long`. |
| `T2.10` | `axi_resp_latency_test` | Slave `BVALID`/`RVALID` response delays (`cp_txn_latency.normal` / `backpressured_long`). |
| `T2.11` | `axi_ooo_interleave_test` | Multi-ID OOO read beat interleaving (`cov_rid_interleave`, `cov_rid_concurrent_ooo`), `cp_id` (`id_zero`, `id_low`, `id_upper`). |
| `T2.12` | `axi_multi_agent_test` | `cp_num_agents=4`, `per_instance=1` across all 4 master & slave agent lanes. |
| `T2.13` | `axi_passive_cfg_test` | `num_agents=2`, `UVM_PASSIVE` on lane 1, `has_coverage=0`, `has_checks=0` (`cov_checks_disabled_active_bus`), `has_scoreboard=0`/`has_ref_model=0` (`+NO_SCB_REF=1`). |
| `T2.14` | `axi_direct_vs_storage_test` | `DIRECT` vs `STORAGE` parity (`cp_ref_mode` `DIRECT` & `STORAGE`), `hook_storage_write`/`read`. |
| `T2.15` | `axi_exokay_storage_test` | `cp_storage_err_map=1`, `BRESP`/`RRESP` `OKAY`/`EXOKAY`/`SLVERR`/`DECERR`, `cp_rresp_trans`, `cp_mixed_rresp_burst=1`. |
| `T2.16` | `axi_oob_addr_wrap_test` | `cp_oob_top_space=1` (`INCR`/`FIXED`/`WRAP` near `{ADDR_WIDTH{1'b1}}`). |
| `T2.17` | `axi_uvc_isolation_cfg_test` | `cp_has_master_uvc=0`, `cp_num_agents=3`, `STORAGE` `slv_vif` reset wipe. |
| `T2.18` | `axi_master_only_iso_test` | `cp_has_slave_uvc=0`, `cp_has_ref_model=0`, `cp_has_scoreboard=0`, `set_clock_period`/`set_drain_cycles`/`set_reset_cycles`. |
| `T2.19` | `axi_seq_modes_and_strb_table_test` | `num_agents=2`, `SEQ_WRITE`/`SEQ_READ`/`SEQ_PAIRS`, `enable_raw_hazard_check=0`, `display_strb_table`. |
| `T3.1` | `axi_random_burst_mix_test` | Randomized `cx_kind_x_burst`, `cx_burst_x_size`, `cx_version_x_burst_x_len` (`INCR`/`FIXED`/`WRAP`, `1B/2B/4B`). |
| `T3.2` | `axi_random_strobe_test` | Randomized `STRB_FULL`/`EXACT`/`SPARSE`, `cx_size_x_strb_pattern` closure. |
| `T3.3` | `axi_random_id_test` | Randomized `axi_id` (`0..15`), `cx_kind_x_id` (`AWID`/`ARID` across all ID buckets). |
| `T3.4` | `axi_random_concurrency_test` | `is_pipelined=1`, `depth=8`, `fifo_depth=16`, dynamic `enable_drive_delays=0/1`, all 4 delay mechanisms + `cov_*_stall`. |
| `T4.1` | `axi_full_feature_test` | `num_agents=4`, `depth=16`, `fifo_depth=16`, `STORAGE`, `500+` txns, `cov_5ch_full_duplex`, `cov_all_5_valid_simultaneous`. |
| `T5.1` | `axi_err_resp_test` | `DIRECT` `BRESP`/`RRESP` `SLVERR` & `DECERR`, `cp_mixed_rresp_burst=1`. |
| `T5.2` | `axi_sva_violation_test` | Negative SVA (`AW`/`W` stability, premature `WLAST`, `AWVALID=X`); gated out of `illegal_bins` via `check_no_orphans_at_end=0` & report-catcher. |
| `T5.3` | `axi_orphan_fatality_test` | `cp_max_orphans.armed` (`max_orphans=5`), `has_ref_model=0`. |
| `T5.4` | `axi_sva_burst_and_id_err_test` | Negative SVA (`4KB`, `WRAP`, `AXI3 len>15`, `AXI3` orphan `WID`, `AXI4 WID!=0`); protocol violation capture. |
| `T5.5` | `axi_sva_resp_handshake_err_test` | Negative SVA (`AR`/`B`/`R` stability, `RLAST`/`WLAST`, `READY=X`, `has_checks=0` suppression `cov_checks_disabled_active_bus`). |
| `T5.6` | `axi_partial_drop_and_fifo_limit_test` | `cp_partial_drop_hit=1` (`REF_PARTIAL_DROP` & `SCB_PARTIAL_DROP`), `cp_fifo_depth.shallow` (`2`). |
| `T5.7` | `axi_sva_illegal_size_burst_xz_test` | Negative SVA (`2'b11`, `AxSIZE>bus`, `FIXED>15`, illegal narrow `WSTRB`, payload `X/Z`, `has_checks=0`). |
| `T5.8` | `axi_sva_resp_order_and_overrun_test` | Negative SVA (orphan `BID`/`RID`, premature `BVALID`, `W`/`R` overrun, early-W mismatch, reset `VALID=1`). |
| `T5.9` | `axi_slave_fifo_overflow_test` | `cp_fifo_depth.shallow` (`1`), `cp_fifo_ovf_fatal=1`, `cp_fifo_overflow_hit=1`. |
| `T5.10` | `axi_rd_exp_orphan_fatality_test` | `cp_max_orphans.armed` (`4`), `has_ref_model=0`, `ACT READ` & `EXP WR/RD` orphan paths. |
| `T6.1` | `axi_stress_zero_gap_test` | `cp_drive_delays=0`, `cov_b2b_aw`, `cov_b2b_w`, `cov_b2b_ar`, `cov_b2b_r`, `cp_txn_latency.fast_zero_gap`. |
| `T6.2` | `axi_stress_mid_reset_pipelined_test` | `depth=16`, `TRIGGER_PACKETS` mid-reset, `cp_partial_drop_hit=1`, `cov_reset_during_w_active`. |
| `T6.3` | `axi_stress_multi_agent_flood_test` | `num_agents=4`, `depth=16`, `1000+` txns, `cov_5ch_full_duplex`. |
| `T6.4` | `axi_stress_reset_matrix_test` | `TRIGGER_CYCLES`/`PACKETS`/`TIME`, `rearm()` 3x resets, `cov_reset_during_w_active`/`r_valid`, post-reset recovery. |
| `T6.5` | `axi_stress_clock_boundary_test` | `500 MHz` (`1ns` half-period), `num_agents=4`, `enable_drive_delays=0`, `cov_b2b_*`. |
| `T6.6` | `axi_stress_1agent_backpressure_test` | `depth=16`, simultaneous master + slave ready stalls + response latency (`cov_*_stall`, `backpressured_long`). |
| `T6.7` | `axi_stress_reset_phase_corners_test` | `cov_reset_during_b_valid`, `cov_reset_during_r_valid`, `cov_reset_during_aw_stall`, `delete_reset_cb()`. |
| `T7.1` | `axi_w_before_aw_test` | `cov_early_w_axi4_pair`, `cov_early_w_axi3_pair` (stalled `AW` with early `W` arrival). |
| `T7.2` | `axi_master_ready_backpressure_test` | Master `BREADY`/`RREADY` stall (`cov_b_stall`, `cov_r_stall`). |
| `T7.3` | `axi_same_id_ordering_ooo_test` | Same-ID FIFO + OOO `BRESP`/`RDATA` + `AWID == ARID` (`cx_kind_x_id`, `cov_rid_concurrent_ooo`). |
| `T7.4` | `axi_zero_strb_unwritten_mem_test` | `PAT_ZERO` (`WSTRB == '0`) single/mixed beats, narrow page-edge `WRAP`/`INCR`, unwritten `0x00` reads. |
| `T7.5` | `axi_param_width_64b_test` | `64/64/6` build: `size=3` (`8B`), 8-bit `WSTRB`, `cp_id_ext` (`id>=16`), `cp_4gb_boundary`. |
| `T7.6` | `axi_axi3_w_interleave_test` | `AXI3`, `cp_axi3_w_interleave=1`, `cov_axi3_wid_interleave` (`WID` mid-burst beat switch), `cov_rid_interleave`. |
| `T7.7` | `axi_param_width_16b_32a64d_test` | `16/16/4` (`MAX_SIZE=1`, `1B/2B`) and `32/64/4` (`MAX_SIZE=3`, `1B..8B`) builds. |
| `T7.8` | `axi_param_width_128b_and_env_api_test` | `64/128/8` build: `size=4` (`16B`), `16`-bit `WSTRB`, `cp_4gb_boundary.near_or_above_4gb`, `cp_id_ext` (`8'hA5`). |
| `T7.9` | `axi_wrap_fixed_raw_hazard_test` | `WRAP`/`FIXED` `RAW` (`cp_raw_deferral_hit=1`), unaligned `STRB_EXACT`, `FIXED` `STRB_ZERO`, `len=31/127/255`. |
| `T7.10` | `axi_multi_lane_passive_cfg_test` | `num_agents=4`, `has_coverage=1`, `UVM_PASSIVE`, `sequential`, `checks_off`, `fifo_depth=shallow(2)`, `fatal_mode` across all 4 master/slave lanes. |
| `T7.11` | `axi_multi_lane_cov_closure_test` | `num_agents=4`, tiered `AT_LEAST` (`100`/`20`/`4`) closure across lanes `0..3` (`size`, `LSB`, `ID`, `page_base`, `FIXED`/`WRAP`/`axi4_max`, `EXOKAY..DECERR`, `backpressured_long`, `WID` interleave, early-`W`, 4-lane reset corners, dynamic `has_checks=0`). |

---

## 3. Stage 2 — Consolidation, Deduplication & Pruning Ledger

1. **Deduplication Across Tiers**:
   - Repeated `INCR`/`FIXED`/`WRAP`, `len`, `size`, `STRB_*`, and `ID` goals across `T1`..`T7.9` merge into a single parametric transaction covergroup (`cg_axi_txn_protocol` on Master, `cg_slv_txn_protocol` on Slave) and per-beat strobe covergroup (`cg_axi_wstrb` / `cg_slv_wstrb`).
2. **Layer Partitioning (Why Each Item Lives Where It Does)**:
   - **Transaction `covergroup`s (`axi_master_coverage.sv`, `axi_slave_coverage.sv`)**: Protocol field values, width-adaptive size/ID/4GB boundaries, address alignment, strobe patterns, response values/transitions, and per-agent config knobs.
   - **Interface SVA `cover property` (`axi_master_if.sv`, `axi_slave_if.sv`)**: Cycle-level pin handshakes, `VALID && !READY` backpressure stalls, zero-gap `##1` back-to-back transfers, `W`-before-`AW`, `WID`/`RID` mid-burst interleaving, 5-channel full-duplex overlap, mid-test reset phase collisions, and `has_checks=0` bus activity.
   - **Environment `cg_axi_env_cfg` (`axi_env.sv`)**: System topology (`num_agents`, `has_*_uvc`, `has_ref_model`, `has_scoreboard`), `ref_mode`, `max_orphans`, `enable_storage_err_map`, `slave_fifo_overflow_fatal`, and lifetime hazard/drop/overflow telemetry (`raw_deferrals_hit`, `partial_drop_hit`, `fifo_overflow_hit`).
3. **Pruned / Excluded Items**:
   - `AxLOCK`, `AxCACHE`, `AxPROT`, `AxQOS`, `AxREGION`, `*USER`: Excluded (not present on the 32-signal interface).
   - `bvalid_delay` / `rvalid_delay[]` inside `axi_slave_coverage`: Pruned (slave monitor does not populate driver delay fields; replaced by `(end_time - start_time)` cycle latency + interface `cov_*_stall`).
   - `256`-bin `cp_id` explosion in `T7.8`: Pruned via `3`-bucket `cp_id` + weight-gated `cp_id_ext` (`ID_WIDTH > 4`).
   - Unreachable `(narrow size, STRB_FULL)` cross bins and `(AXI3/FIXED, len > 15)` / `(WRAP, len != {1,3,7,15})` cross bins: Pruned via `ignore_bins` / `illegal_bins` with `option.detect_overlap = 1`.
   - Negative test (`T5.2/5.4/5.5/5.7/5.8`) false `illegal_bins` trips: Prevented by gating transaction/strobe/response sampling on `has_checks && valid_non_xz`.

---

## 4. Layered Hybrid Coverage Blueprint

1. **Master Collector (`AXI_VIP/ENV/MASTER_AGENT_UVC/axi_master_coverage.sv`)**:
   - `cg_axi_txn_protocol`, `cg_axi_wstrb`, `cg_axi_resp`, `cg_axi_agent_cfg`.
2. **Slave Collector (`AXI_VIP/ENV/SLAVE_AGENT_UVC/axi_slave_coverage.sv`)**:
   - `cg_slv_txn_protocol`, `cg_slv_wstrb`, `cg_slv_resp`, `cg_slv_agent_cfg` (with cycle-bucketed `cp_txn_latency`).
3. **Interface SVA Directives (`axi_master_if.sv` & `axi_slave_if.sv`)**:
   - 26 `cov_*` `cover property` directives per interface.
4. **Environment Coverage (`AXI_VIP/ENV/axi_env.sv`)**:
   - `cg_axi_env_cfg` sampled in `report_phase()` using `axi_env_config` + `axi_ref_model::get_raw_deferral_count()` / `get_total_partial_drops()`, `axi_scoreboard::get_total_partial_drops()`, and `axi_slave_sequencer::get_fifo_overflow_count()`.
5. **SystemVerilog Built-In Features, Tiered Hit Hardness & Rationale Comments**:
   - Every covergroup uses built-in `cg.sample()` (reading dedicated class snapshot fields for strict static-check `function/endfunction` parity), `option.per_instance = 1`, `type_option.merge_instances = 1`, `option.detect_overlap = 1`, `option.cross_num_print_missing = 1000`, `set_inst_name()`, `get_inst_coverage()` in `report_phase()`, `iff` guards, `illegal_bins` / `ignore_bins`, transition bins, `binsof() intersect {}`, and `// [TC: ...] Why: ...` inline rationale comments.
   - Tiered `option.at_least` thresholds on 32b default builds (`ADDR_WIDTH == 32 && DATA_WIDTH == 32`): `AT_LEAST_COMMON = 100` (fundamental R/W, burst transitions, sizes, unaligned LSBs, base IDs, multi-lane strobes), `AT_LEAST_MED = 20` (protocol version, burst types, wrap lens, slave latency buckets), and `AT_LEAST_RARE = 4` (4KB exact boundary, `axi4_max`, top-of-space, rare strobes, error responses/transitions); non-32b param builds and static config covergroups (`cg_axi_agent_cfg`, `cg_slv_agent_cfg`, `cg_axi_env_cfg`) stay at `1`.

---

## 5. Industry Closure & Anti-Slippage Practices

1. **Test Ranking**: `vcover ranktest merged.ucdb -out rank_report.txt` to order minimal closure sets and detect redundant vectors.
2. **Anti-Vacuity Assertion + Cover Pairing**: Every protocol `assert property` class has matching `cov_*` directives (`cov_*_hs`, `cov_*_stall`, `cov_early_w_*`, `cov_*_interleave`, `cov_reset_during_*`) proving non-vacuous execution.
3. **Per-Component Telemetry**: `report_phase()` in `axi_master_coverage`, `axi_slave_coverage`, and `axi_env` prints `get_inst_coverage()` per instance.
4. **Hole Gate**: `vcover report -below 100 -details merged.ucdb` must show zero unexpected holes across merged builds.
5. **5-Width-Build UCDB Closure Matrix**: Merge UCDBs across default (`32/32/4`), `comp_16b` (`16/16/4`), `comp_32a_64d` (`32/64/4`), `comp_64b` (`64/64/6`), and `comp_128b` (`64/128/8`).

---

## 6. 54-Testcase Traceability & UCDB Status Matrix

| Coverage Layer / Component | Scope | Mapped Testcases | Implementation Status | UCDB Status |
|---|---|---|---|---|
| `axi_master_coverage.sv` (`cg_axi_txn_protocol`, `cg_axi_wstrb`, `cg_axi_resp`, `cg_axi_agent_cfg`, conditional `cg_axi_id_ext`/`cg_axi_4gb_addr`) | `mon_port` + `agent_config` | `T1`–`T7.11` (active/passive w/ `has_coverage=1`) | **Implemented (Tiered at_least)** | **Target 100.00%** (`32b` AXI4+AXI3 merged) |
| `axi_slave_coverage.sv` (`cg_slv_txn_protocol`, `cg_slv_wstrb`, `cg_slv_resp`, `cg_slv_agent_cfg`) | `mon_port` + `agent_config` + latency | `T1`–`T7.11` (active/passive w/ `has_coverage=1`) | **Implemented (Tiered at_least)** | **Target 100.00%** (`32b` AXI4+AXI3 merged) |
| `axi_master_if.sv` & `axi_slave_if.sv` (`cov_*` directives + SVAs) | Pin-level 32 signals | `T1`–`T7.11` | **Implemented (4-Lane Closed)** | **Target 100.00%** (`208/208` across lanes 0..3) |
| `axi_env.sv` (`cg_axi_env_cfg`) | Topology & env telemetry | `Base` + `T1`–`T7.11` | **Implemented** | **Target 100.00%** (`26/26` bins) |

### Coverage Closure Execution Procedure
```bash
cd AXI_VIP/SIM
bash run_full_cov_regress.sh
```
