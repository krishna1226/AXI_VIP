# `AXI_VIP` — Verified Feature, SVA, Coverage & Testcase Catalog

Every entry below is verified directly from `AXI_VIP/ENV/`, `AXI_VIP/TEST/`, `AXI_VIP/TOP/`, and `AXI_VIP/SIM/`. Prose uses ~80% ASD-STE100.

---

## 1. Environment & Topology Features (`FEAT_ENV_*`)

| Feature ID | Source File | Knob / Component | Range / Type | Default | Function |
|---|---|---|---|---|---|
| `FEAT_ENV_01` | `axi_env_config.sv` | `num_agents` | `1 .. AXI_MAX_AGENTS (4)` | `1` | Configures active lane count across `axi_env`, `v_sequencer`, and `axi_tb_top` |
| `FEAT_ENV_02` | `axi_env_config.sv` | `has_master_uvc` | `bit` | `1'b1` | Enables or omits `axi_master_uvc` construction |
| `FEAT_ENV_03` | `axi_env_config.sv` | `has_slave_uvc` | `bit` | `1'b1` | Enables or omits `axi_slave_uvc` construction |
| `FEAT_ENV_04` | `axi_env_config.sv` | `has_scoreboard` | `bit` | `1'b1` | Enables or omits `axi_scoreboard` construction |
| `FEAT_ENV_05` | `axi_env_config.sv` | `has_ref_model` | `bit` | `1'b1` | Enables or omits `axi_ref_model` construction |
| `FEAT_ENV_06` | `axi_env_config.sv` | `protocol_version` | `AXI3` \| `AXI4` | `AXI4` | Selects `WID` active (`AXI3`) vs omitted (`AXI4`) and burst rules |
| `FEAT_ENV_07` | `axi_env_config.sv` | `ref_mode` | `DIRECT` \| `STORAGE` | `DIRECT` | Selects slave-snoop pass-through (`DIRECT`) vs golden memory (`STORAGE`) |
| `FEAT_ENV_08` | `axi_env_config.sv` | `max_orphans` | `int unsigned` | `0` (off) | Triggers `SCB_MAX_ORPHANS` `UVM_FATAL` when unmatched count meets threshold |
| `FEAT_ENV_09` | `axi_env_config.sv` | `enable_storage_err_map` | `bit` | `1'b0` | Enables `hook_predict_bresp()` / `hook_predict_rresp()` non-`OKAY` prediction in `STORAGE` |
| `FEAT_ENV_10` | `axi_env_config.sv` | `slave_fifo_overflow_fatal` | `bit` | `1'b0` | Promotes `SLV_FIFO_OVF` from warning/drop to `UVM_FATAL` |
| `FEAT_ENV_11` | `axi_env_config.sv` | `rtl_dut_mode` | `bit` | `1'b0` | Enables `+RTL_DUT_MODE=1` passive-slave bypass and active-byte read lane masking |
| `FEAT_ENV_12` | `axi_virtual_sequencer.sv` | `master_sqr[]` / `slave_sqr[]` | Fixed `[AXI_MAX_AGENTS]` | `null` | Routes Layer 2 virtual sequences to per-lane Layer 1 sequencers |
| `FEAT_ENV_13` | `axi_lane_subscriber.sv` | `axi_lane_subscriber` | Dynamic arrays | Sized `num_agents` | Connects monitors to `axi_ref_model` and `axi_scoreboard` without macros |
| `FEAT_ENV_14` | `axi_test_config.sv` | `drain_time` / `drain_cycles` | `realtime` / `int unsigned` | `100ns` / `0` | Sets post-sequence drain window before `axi_base_test` drops objection |

---

## 2. Master UVC Features (`FEAT_MST_*`)

| Feature ID | Source File | Knob / Component | Range / Type | Default | Function |
|---|---|---|---|---|---|
| `FEAT_MST_01` | `axi_master_agent_config.sv` | `active_passive` | `UVM_ACTIVE` \| `UVM_PASSIVE` | `UVM_ACTIVE` | Builds driver + sequencer (`ACTIVE`) or monitor-only (`PASSIVE`) |
| `FEAT_MST_02` | `axi_master_agent_config.sv` | `has_coverage` | `bit` | `1'b1` | Controls `axi_master_coverage` instantiation |
| `FEAT_MST_03` | `axi_master_agent_config.sv` | `has_checks` | `bit` | `1'b1` | Propagates to `axi_master_if.has_checks` in `connect_phase` |
| `FEAT_MST_04` | `axi_master_agent_config.sv` | `is_pipelined` | `bit` | `1'b0` | Blocking single-txn (`0`) vs non-blocking concurrent phases (`1`) |
| `FEAT_MST_05` | `axi_master_agent_config.sv` | `max_pipeline_depth` | `int unsigned` | `1` | Caps concurrent pending writes + reads in `axi_master_driver` |
| `FEAT_MST_06` | `axi_master_agent_config.sv` | `enable_drive_delays` | `bit` | `1'b1` | Enables or bypasses `axi_reset_cb` pre/post-drive idle delays |
| `FEAT_MST_07` | `axi_master_agent_config.sv` | `enable_axi3_w_interleave` | `bit` | `1'b0` | Enables round-robin AXI3 `WID` beat interleaving across active writes |
| `FEAT_MST_08` | `axi_master_driver.sv` | 5-Channel Queues | `aw/w/b/ar/r_item_q[$]` | Unbounded | Drives `AW`, `W`, `BREADY`, `AR`, `RREADY` in 5 parallel tasks |
| `FEAT_MST_09` | `axi_master_driver.sv` | OOO ID Reassembly | `b_item_by_id`, `r_item_by_id` | Dynamic by ID | Matches out-of-order `BID` and interleaved `RID` beats to original items |
| `FEAT_MST_10` | `axi_master_driver.sv` | Response Delay Hooks | `hook_bready_delay()` / `hook_rready_delay()` | `0` cycles | Injects master-side `BREADY` and `RREADY` backpressure wait states |
| `FEAT_MST_11` | `axi_master_driver.sv` | Mid-Test Reset Discard | `discard_in_flight_transactions()` | Automated | Discards started in-flight items on reset; preserves unstarted queued items |
| `FEAT_MST_12` | `axi_master_monitor.sv` | `sample_channels()` | `pending_wr/rd_by_id`, `early_w_q` | Single process | Reconstructs bursts deterministically, including `W`-before-`AW` arrival |
| `FEAT_MST_13` | `axi_master_base_seq.sv` | `strb_mode` / `seq_mode` | `STRB_*` / `SEQ_*` | `STRB_FULL` / `SEQ_PAIRS` | Controls byte-strobe calculation and write/read pairing; prints `display_strb_table()` |

---

## 3. Slave UVC Features (`FEAT_SLV_*`)

| Feature ID | Source File | Knob / Component | Range / Type | Default | Function |
|---|---|---|---|---|---|
| `FEAT_SLV_01` | `axi_slave_agent_config.sv` | `active_passive` | `UVM_ACTIVE` \| `UVM_PASSIVE` | `UVM_ACTIVE` | Builds reactive driver + sequencer (`ACTIVE`) or monitor-only (`PASSIVE`) |
| `FEAT_SLV_02` | `axi_slave_agent_config.sv` | `has_coverage` | `bit` | `1'b1` | Controls `axi_slave_coverage` instantiation |
| `FEAT_SLV_03` | `axi_slave_agent_config.sv` | `has_checks` | `bit` | `1'b1` | Propagates to `axi_slave_if.has_checks` in `connect_phase` |
| `FEAT_SLV_04` | `axi_slave_agent_config.sv` | `is_pipelined` | `bit` | `1'b0` | Enables pipelined slave response concurrency |
| `FEAT_SLV_05` | `axi_slave_agent_config.sv` | `slave_fifo_depth` | `int unsigned` | `1` | Bounds `pending_wr_fifo` / `pending_rd_fifo` depth (`0` = unbounded) |
| `FEAT_SLV_06` | `axi_slave_agent_config.sv` | `enable_drive_delays` | `bit` | `1'b1` | Gates ready wait states and response latencies dynamically |
| `FEAT_SLV_07` | `axi_slave_storage.sv` | Byte Memory Model | `bit [7:0] mem[addr]` | Unbounded | Stores byte-addressed payloads; returns `8'h00` for unwritten addresses |
| `FEAT_SLV_08` | `axi_slave_storage.sv` | Strobe & Burst Math | `write_burst` / `read_burst` / `get_beat_addr` | ARM A3.4.3/4 | Computes `FIXED`, `INCR`, `WRAP` beat addresses and writes `wstrb == 1` bytes only |
| `FEAT_SLV_09` | `axi_slave_sequencer.sv` | Reactive FIFOs & Overflow | `pending_wr_fifo`, `pending_rd_fifo` | Sized to depth | Receives `req_port` / `aw_port`; tracks `fifo_overflow_count` (`SLV_FIFO_OVF`) |
| `FEAT_SLV_10` | `axi_slave_sequencer.sv` | Early `AW` Hazard Tracker | `aw_imp`, `has_write_hazard()` | Range overlap | Registers write span on `AW` cycle 0; checks `[s1,e1]` vs `[s2,e2]` overlap |
| `FEAT_SLV_11` | `axi_slave_base_seq.sv` | `deferred_rd_q[$]` | Dynamic queue | `enable_raw_hazard_check=1` | Holds colliding reads until matching write commits to storage |
| `FEAT_SLV_12` | `axi_slave_base_seq.sv` | Responder Hooks | `hook_storage_*`, `hook_get_*resp`, `hook_*valid_delay` | Virtual methods | Customizes memory behavior, `EXOKAY`/`SLVERR`/`DECERR`, and response delays |
| `FEAT_SLV_13` | `axi_slave_driver.sv` | Ready Backpressure & `RID` Ilv | `hook_*ready_delay()`, `r_active_ids[$]` | `0` delay / OOO | Injects `AW`/`W`/`AR` ready stalls and round-robin `R` beat interleaving |

---

## 4. Protocol Rules, Checking, Coverage, Reset & Parameterization

| Feature ID | Source File | Mechanism | Verified Implementation |
|---|---|---|---|
| `FEAT_PROT_01`–`09` | `axi_master_item_base.sv` | Burst & Strobe Rules | `WRITE`/`READ`, `FIXED`/`INCR`/`WRAP`, `axi_size` up to `DATA_WIDTH/8`, `axi_len` (`0..15` AXI3/FIXED, `0..255` AXI4 INCR, `{1,3,7,15}` WRAP), 4KB clamp, WRAP alignment, `WID == AWID` (`AXI3`), `OKAY/EXOKAY/SLVERR/DECERR` |
| `FEAT_CHK_01`–`05` | `axi_scoreboard.sv` | Pure-TLM Comparator | 7-field compare (`kind`, `addr`, `len`, `size`, `burst`, `wid`, `resp`), strobe-masked write + `calc_read_lane_mask()` read compare, partial-burst filter, autonomous objections, bounded orphan dump |
| `FEAT_CHK_06`–`07` | `axi_ref_model.sv` | Dual-Mode Predictor | `DIRECT` pass-through vs `STORAGE` golden memory with `hook_predict_*resp()` and ephemeral reset wipe (`vif` or `slv_vif` fallback) |
| `FEAT_CHK_08`–`12` | `axi_master_if.sv`, `axi_slave_if.sv` | Interface SVA Suite | `59` `sva_*` assertions + `final` pin-orphan check per interface (gated by `has_checks`, `enable_watchdog`, `VIP_STRICT_IDLE`) |
| `FEAT_COV_01`–`03` | `axi_master_coverage.sv`, `axi_slave_coverage.sv`, `axi_env.sv`, `*_if.sv` | Layered Hybrid Coverage | `6` master CGs + `4` slave CGs + `1` env `cg_axi_env_cfg` + `26` `cov_*` directives per interface |
| `FEAT_RST_01`–`10` | `axi_reset_cb.sv` | Reset & Delay Callback | `TRIGGER_CYCLES` / `TRIGGER_TIME` / `TRIGGER_PACKETS`, cycle/realtime duration scaling, `pre_reset`/`post_reset`, `rearm()` |
| `FEAT_PARAM_01` | `axi_defines.svh`, `makefile` | Width & Clock Params | Verified `16/16/4`, `32/32/4`, `32/64/4`, `64/64/6`, `64/128/8`, and `500 MHz` (`1ns` half-period) |

---

## 5. Interface SVA Assertions (`59`) & Cover Directives (`26`)

Both `axi_master_if.sv` and `axi_slave_if.sv` contain identical sets of `59` `assert property` checks (`sva_*`), `1` `final` orphan check, and `26` `cover property` directives (`cov_*`):

### 5.1 Assertions (`59` `sva_*`)
- **Clock & Reset (`8`)**: `sva_clk_no_x_z`, `sva_reset_n_startup_low`, `sva_reset_n_no_x_z`, `sva_reset_n_min_hold`, `sva_rst_val_zero`, `sva_rst_slave_val_zero`, `sva_rst_ready_no_x_z`, `sva_post_reset_valid_low`.
- **Handshake Stability (`5`)**: `sva_aw_handshake_stability`, `sva_w_handshake_stability` (active `wstrb` byte lanes + `wstrb`/`wlast`/`wid`), `sva_ar_handshake_stability`, `sva_b_handshake_stability`, `sva_r_handshake_stability`.
- **Burst, Size, Boundary & Strobe (`14`)**: `sva_incr_4k_page_boundary_aw`, `sva_incr_4k_page_boundary_ar`, `sva_wrap_burst_rules_aw`, `sva_wrap_burst_rules_ar`, `sva_axi3_burst_len_cap_aw`, `sva_axi3_burst_len_cap_ar`, `sva_fixed_burst_len_cap_aw`, `sva_fixed_burst_len_cap_ar`, `sva_reserved_burst_aw`, `sva_reserved_burst_ar`, `sva_burst_size_max_aw`, `sva_burst_size_max_ar`, `sva_narrow_wstrb_legal`, `sva_axi4_wid_omitted`.
- **X/Z Checks (`7`)**: `sva_ctrl_no_x_z_valid`, `sva_ctrl_no_x_z_ready`, `sva_aw_payload_no_x_z`, `sva_w_payload_no_x_z`, `sva_b_payload_no_x_z`, `sva_ar_payload_no_x_z`, `sva_r_payload_no_x_z`.
- **LAST, Overrun, Response & Early-W (`14`)**: `sva_wlast_not_early`, `sva_wlast_on_final_beat`, `sva_w_no_extra_beats`, `sva_rlast_not_early`, `sva_rlast_on_final_beat`, `sva_r_no_extra_beats`, `sva_axi3_wid_has_active_aw`, `sva_bid_matches_active_aw`, `sva_bvalid_after_aw_and_wlast`, `sva_rvalid_matches_active_ar`, `sva_early_w_len_match_axi4`, `sva_early_w_len_match_axi3`, `sva_early_w_max_len_axi4`, `sva_early_w_strb_legal_axi4`.
- **Stall Watchdogs (`5`, `MAX_WAIT_CYCLES=1024`)**: `sva_aw_stall_watchdog`, `sva_w_stall_watchdog`, `sva_b_stall_watchdog`, `sva_ar_stall_watchdog`, `sva_r_stall_watchdog`.
- **Strict Idle (`6`, `` `ifdef VIP_STRICT_IDLE ``)**: `sva_strict_rst_all_zero`, `sva_strict_idle_aw_zero`, `sva_strict_idle_w_zero`, `sva_strict_idle_b_zero`, `sva_strict_idle_ar_zero`, `sva_strict_idle_r_zero`.

### 5.2 Cover Directives (`26` `cov_*`)
`cov_aw_stall`, `cov_w_stall`, `cov_b_stall`, `cov_ar_stall`, `cov_r_stall`, `cov_aw_hs`, `cov_w_hs`, `cov_b_hs`, `cov_ar_hs`, `cov_r_hs`, `cov_b2b_aw`, `cov_b2b_w`, `cov_b2b_ar`, `cov_b2b_r`, `cov_early_w_axi4_pair`, `cov_early_w_axi3_pair`, `cov_axi3_wid_interleave`, `cov_rid_interleave`, `cov_rid_concurrent_ooo`, `cov_5ch_full_duplex`, `cov_all_5_valid_simultaneous`, `cov_reset_during_aw_stall`, `cov_reset_during_w_active`, `cov_reset_during_b_valid`, `cov_reset_during_r_valid`, `cov_checks_disabled_active_bus`.

---

## 6. Layered Hybrid Covergroups (`11` Defined)

| Layer & File | Covergroup | Coverpoints & Crosses |
|---|---|---|
| Master (`axi_master_coverage.sv`) | `cg_axi_txn_protocol` | `cp_version`, `cp_kind`, `cp_kind_trans`, `cp_burst`, `cp_size`, `cp_len`, `cp_wrap_len`, `cp_axi3_len_illegal`, `cp_fixed_len_illegal`, `cp_id`, `cp_axi3_wid_match`, `cp_axi4_wid_zero`, `cp_4k_reach`, `cp_page_base`, `cp_unaligned_addr`, `cp_oob_top_space`, `cx_kind_x_burst`, `cx_burst_x_size`, `cx_version_x_burst_x_len`, `cx_kind_x_id` |
| Master (`axi_master_coverage.sv`) | `cg_axi_wstrb` | `cp_size`, `cp_strb_pattern`, `cp_strb_multi_lane`, `cx_size_x_strb_pattern` |
| Master (`axi_master_coverage.sv`) | `cg_axi_resp` | `cp_bresp`, `cp_rresp`, `cp_rresp_trans`, `cp_mixed_rresp_burst` |
| Master (`axi_master_coverage.sv`) | `cg_axi_agent_cfg` | `cp_pipelined`, `cp_pipeline_depth`, `cp_drive_delays`, `cp_active_passive`, `cp_checks_en`, `cp_axi3_w_interleave` |
| Master (`axi_master_coverage.sv`) | `cg_axi_id_ext` *(if `ID_WIDTH > 4`)* | `cp_id_ext` |
| Master (`axi_master_coverage.sv`) | `cg_axi_4gb_addr` *(if `ADDR_WIDTH > 32`)* | `cp_4gb_boundary` |
| Slave (`axi_slave_coverage.sv`) | `cg_slv_txn_protocol` | `cp_version`, `cp_kind`, `cp_burst`, `cp_size`, `cp_len`, `cp_wrap_len`, `cp_id`, `cp_axi3_wid_match`, `cp_axi4_wid_zero`, `cp_4k_reach`, `cp_unaligned_addr`, `cp_oob_top_space`, `cx_kind_x_burst`, `cx_burst_x_size` |
| Slave (`axi_slave_coverage.sv`) | `cg_slv_wstrb` | `cp_size`, `cp_strb_pattern`, `cp_strb_multi_lane`, `cx_size_x_strb_pattern` |
| Slave (`axi_slave_coverage.sv`) | `cg_slv_resp` | `cp_bresp`, `cp_rresp`, `cp_mixed_rresp_burst` |
| Slave (`axi_slave_coverage.sv`) | `cg_slv_agent_cfg` | `cp_pipelined`, `cp_fifo_depth`, `cp_fifo_overflow_fatal`, `cp_active_passive`, `cp_drive_delays`, `cp_checks_en`, `cp_txn_latency` |
| Environment (`axi_env.sv`) | `cg_axi_env_cfg` | `cp_num_agents`, `cp_ref_mode`, `cp_has_master_uvc`, `cp_has_slave_uvc`, `cp_has_ref_model`, `cp_has_scoreboard`, `cp_max_orphans`, `cp_storage_err_map`, `cp_fifo_ovf_fatal`, `cp_raw_deferral_hit`, `cp_partial_drop_hit`, `cp_fifo_overflow_hit` |

---

## 7. Complete 54-Testcase Regression Catalog (`REGRESS_LIST`)

All 54 tests in `AXI_VIP/SIM/makefile` passed on server in both `AXI4` and `AXI3` (plus `5` param/500MHz targets):

| # | Tier | Testcase (`TEST=`) | Primary Verification Scope |
|---|---|---|---|
| 1 | Base | `axi_base_test` | Baseline config defaults, zero-traffic startup reset lifecycle |
| 2 | T1 | `axi_sanity_test` | Single/4-beat `INCR` write & read pairs, scoreboard parity |
| 3 | T2.1 | `axi_burst_fixed_test` | `FIXED` bursts across `len=0..15` and `1B/2B/4B` |
| 4 | T2.2 | `axi_burst_wrap_test` | `WRAP` bursts (`len=1,3,7,15`) with size-aligned wrap boundaries |
| 5 | T2.3 | `axi_burst_incr_long_test` | Extended `INCR` lengths up to `len=255` (`AXI4`) and `15` (`AXI3`) |
| 6 | T2.4 | `axi_4k_boundary_test` | Exact 4KB page boundary approach and non-crossing clamp |
| 7 | T2.5 | `axi_wstrb_exact_test` | `STRB_EXACT` across unaligned addresses and narrow sizes |
| 8 | T2.6 | `axi_wstrb_sparse_test` | `STRB_SPARSE` multi-beat masked writes and byte persistence |
| 9 | T2.7 | `axi_pipelined_depth_test` | Pipelined `max_pipeline_depth` throttling and concurrent phases |
| 10 | T2.8 | `axi_raw_hazard_test` | `STORAGE` mode `aw_imp` RAW overlap detection and `deferred_rd_q` |
| 11 | T2.9 | `axi_ready_backpressure_test` | Slave `AWREADY`/`WREADY`/`ARREADY` wait-state injection |
| 12 | T2.10 | `axi_resp_latency_test` | Slave `BVALID`/`RVALID` latency hooks |
| 13 | T2.11 | `axi_ooo_interleave_test` | Multi-ID `R` beat interleaving and out-of-order `B`/`R` retirement |
| 14 | T2.12 | `axi_multi_agent_test` | 4-lane (`num_agents=4`) concurrent traffic across all lanes |
| 15 | T2.13 | `axi_passive_cfg_test` | Mixed `UVM_ACTIVE` / `UVM_PASSIVE`, `has_coverage=0`, `has_checks=0`, `+NO_SCB_REF=1` |
| 16 | T2.14 | `axi_direct_vs_storage_test` | `DIRECT` vs `STORAGE` mode parity and `hook_storage_write`/`read` |
| 17 | T2.15 | `axi_exokay_storage_test` | `enable_storage_err_map=1` predicting `OKAY`/`EXOKAY`/`SLVERR`/`DECERR` |
| 18 | T2.16 | `axi_oob_addr_wrap_test` | Upper-address ceiling saturation in `axi_compute_burst_range()` |
| 19 | T2.17 | `axi_uvc_isolation_cfg_test` | `has_master_uvc=0`, `NUM_AGENTS=3`, `slv_vif` reset detection |
| 20 | T2.18 | `axi_master_only_iso_test` | `has_slave_uvc=0`, `has_ref_model=0`, `has_scoreboard=0`, clock/drain APIs |
| 21 | T2.19 | `axi_seq_modes_and_strb_table_test` | `SEQ_WRITE`/`SEQ_READ`/`SEQ_PAIRS`, `display_strb_table()`, heterogeneous lanes |
| 22 | T3.1 | `axi_random_burst_mix_test` | Randomized `FIXED`/`INCR`/`WRAP` and `1B/2B/4B` permutations |
| 23 | T3.2 | `axi_random_strobe_test` | Randomized `STRB_FULL`/`EXACT`/`SPARSE` multi-beat bursts |
| 24 | T3.3 | `axi_random_id_test` | Randomized full `AXI_ID_WIDTH` OOO ID streams |
| 25 | T3.4 | `axi_random_concurrency_test` | Pipelined `depth=8` + all 4 delay mechanisms + dynamic delay toggle |
| 26 | T4.1 | `axi_full_feature_test` | 4-lane pipelined (`depth=16`) `STORAGE` traffic with backpressure & latency |
| 27 | T5.1 | `axi_err_resp_test` | `DIRECT` mode `SLVERR` and `DECERR` on `BRESP` and per-beat `RRESP` |
| 28 | T5.2 | `axi_sva_violation_test` | Negative SVA test: handshake stability, early `WLAST`, `X` valid |
| 29 | T5.3 | `axi_orphan_fatality_test` | `max_orphans=5` `SCB_MAX_ORPHANS` fatality on write orphan buildup |
| 30 | T5.4 | `axi_sva_burst_and_id_err_test` | Negative SVA test: 4KB, WRAP rules, AXI3 `len>15`, `WID` violations |
| 31 | T5.5 | `axi_sva_resp_handshake_err_test` | Negative SVA test: `B`/`R` stability, `RLAST`/`WLAST`, `READY=X`, `has_checks=0` |
| 32 | T5.6 | `axi_partial_drop_and_fifo_limit_test` | `partial_drop_count` reset filter and `slave_fifo_depth=2` saturation |
| 33 | T5.7 | `axi_sva_illegal_size_burst_xz_test` | Negative SVA test: `burst=2'b11`, `AxSIZE>bus`, `FIXED>15`, narrow `WSTRB`, payload `X/Z` |
| 34 | T5.8 | `axi_sva_resp_order_and_overrun_test` | Negative SVA test: `BID`/`RID` orphan, premature `BVALID`, overruns, reset `VALID` |
| 35 | T5.9 | `axi_slave_fifo_overflow_test` | `slave_fifo_overflow_fatal=1` triggering `SLV_FIFO_OVF` fatality |
| 36 | T5.10 | `axi_rd_exp_orphan_fatality_test` | `max_orphans=4` `SCB_MAX_ORPHANS` fatality on `READ` and `EXP` queues |
| 37 | T6.1 | `axi_stress_zero_gap_test` | `enable_drive_delays=0` sustained zero-bubble streaming (`depth=32`) |
| 38 | T6.2 | `axi_stress_mid_reset_pipelined_test` | `16`-deep pipelined traffic interrupted by `TRIGGER_PACKETS` reset |
| 39 | T6.3 | `axi_stress_multi_agent_flood_test` | 4-lane simultaneous high-volume R/W flood (`depth=32`) |
| 40 | T6.4 | `axi_stress_reset_matrix_test` | `TRIGGER_CYCLES`/`PACKETS`/`TIME`, `rearm()` 3x resets, post-reset recovery |
| 41 | T6.5 | `axi_stress_clock_boundary_test` | `500 MHz` (`1ns` half-period) 4-lane clocking-block stress |
| 42 | T6.6 | `axi_stress_1agent_backpressure_test` | Simultaneous master `BREADY`/`RREADY` + slave `AW/W/ARREADY` stalls |
| 43 | T6.7 | `axi_stress_reset_phase_corners_test` | Mid-reset during `BVALID`, `RVALID`, `AW` stall (`W`-before-`AW`), `delete_reset_cb()` |
| 44 | T7.1 | `axi_w_before_aw_test` | `W`-before-`AW` arrival via `AWREADY` stall (`early_w_q` / `early_w_done_q`) |
| 45 | T7.2 | `axi_master_ready_backpressure_test` | Master `BREADY`/`RREADY` wait-state stalls verifying `B`/`R` stability |
| 46 | T7.3 | `axi_same_id_ordering_ooo_test` | Strict same-ID FIFO order + multi-ID OOO + `AWID == ARID` collision |
| 47 | T7.4 | `axi_zero_strb_unwritten_mem_test` | Legal `WSTRB == '0` beats, page-edge narrow wraps, `8'h00` unwritten reads |
| 48 | T7.5 | `axi_param_width_64b_test` | `comp_64b` (`64/64/6`), `axi_size=3` (8B), 8-bit `WSTRB`, `ID > 15` |
| 49 | T7.6 | `axi_axi3_w_interleave_test` | `AXI3` `enable_axi3_w_interleave=1` beat-level `WID` + `RID` interleaving |
| 50 | T7.7 | `axi_param_width_16b_32a64d_test` | `comp_16b` (`16/16/4`) and `comp_32a_64d` (`32/64/4`) width parameterization |
| 51 | T7.8 | `axi_param_width_128b_and_env_api_test` | `comp_128b` (`64/128/8`), `4GB` non-aliasing, `CFG_CLAMP`, storage byte APIs |
| 52 | T7.9 | `axi_wrap_fixed_raw_hazard_test` | `WRAP`/`FIXED` RAW interlock, `deferred_rd_q` drain, unaligned `STRB_EXACT` |
| 53 | T7.10 | `axi_multi_lane_passive_cfg_test` | 4-lane `UVM_PASSIVE`, `has_checks=0`, shallow FIFO (`2`), `fifo_overflow_fatal=1` |
| 54 | T7.11 | `axi_multi_lane_cov_closure_test` | 4-lane tiered `AT_LEAST` functional & SVA `cov_*` closure across lanes `0..3` |
