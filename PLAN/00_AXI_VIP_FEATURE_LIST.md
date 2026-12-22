# AXI3/4 UVM VIP - Comprehensive Feature & Knob Matrix

This document provides the definitive, exhaustive extraction of every configurable knob, architectural feature, protocol rule, hook, and verification checkpoint across the entire AXI VIP codebase (`ENV/`, `MASTER_AGENT_UVC/`, `SLAVE_AGENT_UVC/`, `TEST/`, `TOP/`).

Every feature is cataloged with a permanent **Feature ID** (`FEAT_*`) so that testcase specifications across all 6 tiers can achieve 100% traceable, granular verification coverage.

---

## 1. Environment & Topology Features (`FEAT_ENV_*`)

| Feature ID | Scope / File | Component / Knob Name | Valid Range / Data Type | Default | Description & Verification Impact |
|---|---|---|---|---|---|
| `FEAT_ENV_01` | `axi_env_config.sv` | `num_agents` | `1 .. AXI_MAX_AGENTS (4)` | `1` | Configures active agent lanes; scales virtual interface generation loop in `axi_tb_top.sv` and virtual sequencer arrays. |
| `FEAT_ENV_02` | `axi_env_config.sv` | `has_master_uvc` | `bit (1'b0 / 1'b1)` | `1'b1` | Toggles construction of `axi_master_uvc` container and all sub-agents. |
| `FEAT_ENV_03` | `axi_env_config.sv` | `has_slave_uvc` | `bit (1'b0 / 1'b1)` | `1'b1` | Toggles construction of `axi_slave_uvc` container and all reactive slave sub-agents. |
| `FEAT_ENV_04` | `axi_env_config.sv` | `has_scoreboard` | `bit (1'b0 / 1'b1)` | `1'b1` | Toggles instantiation of `axi_scoreboard` pure-TLM checking engine. |
| `FEAT_ENV_05` | `axi_env_config.sv` | `has_ref_model` | `bit (1'b0 / 1'b1)` | `1'b1` | Toggles instantiation of `axi_ref_model` prediction component. |
| `FEAT_ENV_06` | `axi_env_config.sv` | `protocol_version` | `axi_version_e (AXI3, AXI4)` | `AXI4` | Top-level protocol version; dictates WID presence, maximum burst lengths, and checking rules. |
| `FEAT_ENV_07` | `axi_env_config.sv` | `ref_mode` | `axi_ref_mode_e (DIRECT, STORAGE)` | `DIRECT` | `DIRECT`: slave monitor pass-through prediction; `STORAGE`: independent golden memory storage model. |
| `FEAT_ENV_08` | `axi_env_config.sv` | `max_orphans` | `int unsigned (0..N)` | `0` (disabled) | Debug fatality threshold: triggers `UVM_FATAL` if uncompared transactions in scoreboard queues exceed this count. |
| `FEAT_ENV_09` | `axi_virtual_sequencer.sv`| `master_sqr[]` / `slave_sqr[]` | Dynamic arrays | Sized to `num_agents` | 3-tier hierarchical routing of virtual sequences onto targeted master/slave lane sequencers. |
| `FEAT_ENV_10` | `axi_env.sv` | Pure Dynamic Subscribers | `axi_lane_subscriber` | Dynamic arrays | Zero-macro analysis port fan-out connecting master monitors, slave monitors, ref_model, and scoreboard. |
| `FEAT_ENV_11` | `axi_test_config.sv` | `drain_time` | `realtime` | `AXI_DRAIN_TIME (100ns)`| Post-sequence simulation drain window before dropping final objection. |

---

## 2. Master Agent Architecture & Knobs (`FEAT_MST_*`)

| Feature ID | Scope / File | Component / Knob Name | Valid Range / Data Type | Default | Description & Verification Impact |
|---|---|---|---|---|---|
| `FEAT_MST_01` | `axi_master_agent_config.sv` | `active_passive` | `uvm_active_passive_enum` | `UVM_ACTIVE` | `UVM_ACTIVE`: builds driver & sequencer; `UVM_PASSIVE`: builds monitor only for passive bus sniffing. |
| `FEAT_MST_02` | `axi_master_agent_config.sv` | `has_coverage` | `bit` | `1'b1` | Toggles instantiation of master functional coverage collector. |
| `FEAT_MST_03` | `axi_master_agent_config.sv` | `has_checks` | `bit` | `1'b1` | Propagates to `axi_master_if.has_checks` to enable/suppress physical interface SVA assertions. |
| `FEAT_MST_04` | `axi_master_agent_config.sv` | `is_pipelined` | `bit (0 / 1)` | `1'b0` (sequential) | `0`: driver blocks until burst completion; `1`: concurrent non-blocking phase dispatch with `get_response()`. |
| `FEAT_MST_05` | `axi_master_agent_config.sv` | `max_pipeline_depth` | `int unsigned (1..N)` | `1` | Throttles sequencer item retrieval when sum of pending write & read queue sizes reaches depth. |
| `FEAT_MST_06` | `axi_master_agent_config.sv` | `enable_drive_delays` | `bit` | `1'b1` | Enables/bypasses randomized pre-drive and post-drive cycle delays via reset callback lifecycle. |
| `FEAT_MST_07` | `axi_master_agent_config.sv` | `protocol_version` | `AXI3 / AXI4` | `AXI4` | Configures agent version; when `AXI3`, enables `has_wid()` and drives `WID == AWID`. |
| `FEAT_MST_08` | `axi_master_driver.sv` | 5-Channel Queue Architecture | Parallel queues | Unbounded | Semaphore-free concurrent processing (`aw_item_q`, `w_item_q`, `b_item_q`, `ar_item_q`, `r_item_q`). |
| `FEAT_MST_09` | `axi_master_driver.sv` | ID-Indexed Out-of-Order Reassembly | Associative arrays of queues | Dynamic by ID | Independent tracking and retirement of interleaved responses (`b_item_by_id[id]`, `r_item_by_id[id]`). |
| `FEAT_MST_10` | `axi_master_driver.sv` | Mid-Test Reset Discard | Task: `discard_in_flight_transactions` | Automated | Purges transactions with driven address phases on reset; preserves unstarted queued items for post-reset resumption. |
| `FEAT_MST_11` | `axi_master_driver.sv` | Bus Idle Task | Task: `drive_idle_task` | Automated | Explicitly drives all master channel valid signals and address/data lines to zero when queues drain. |
| `FEAT_MST_12` | `axi_master_monitor.sv` | Out-of-Order Write Sampling | Associative arrays of items | Dynamic by ID | Samples AW and W channels independently; handles both AW-first and W-first arrival sequences. |
| `FEAT_MST_13` | `axi_master_monitor.sv` | Out-of-Order Read Beat Assembly | Associative arrays of beats | Dynamic by ID | Samples interleaved R channel beats across multiple active RIDs; publishes completed burst on RLAST. |
| `FEAT_MST_14` | `axi_master_base_seq.sv` | Strobe Calculation Knob | `axi_strb_mode_e` | `STRB_FULL` | `STRB_FULL`: all 1s; `STRB_EXACT`: protocol lane calc; `STRB_SPARSE`: randomized valid byte lanes. |
| `FEAT_MST_15` | `axi_master_base_seq.sv` | WSTRB ASCII Table Logger | `display_strb_table(bit)` | `1'b0` | Formats and prints a cycle-by-cycle ASCII table of active byte lanes, addresses, and strobe bitmasks. |
| `FEAT_MST_16` | `axi_master_base_seq.sv` | Stimulus Mode Knob | `axi_seq_mode_e` | `SEQ_PAIRS` | `SEQ_PAIRS`: alternating write/read; `SEQ_WRITE`: write bursts only; `SEQ_READ`: read bursts only. |

---

## 3. Slave Agent Architecture & Knobs (`FEAT_SLV_*`)

| Feature ID | Scope / File | Component / Knob Name | Valid Range / Data Type | Default | Description & Verification Impact |
|---|---|---|---|---|---|
| `FEAT_SLV_01` | `axi_slave_agent_config.sv` | `active_passive` | `uvm_active_passive_enum` | `UVM_ACTIVE` | `UVM_ACTIVE`: builds driver & sequencer responder; `UVM_PASSIVE`: builds monitor only. |
| `FEAT_SLV_02` | `axi_slave_agent_config.sv` | `has_coverage` | `bit` | `1'b1` | Toggles instantiation of slave functional coverage collector. |
| `FEAT_SLV_03` | `axi_slave_agent_config.sv` | `has_checks` | `bit` | `1'b1` | Propagates to `axi_slave_if.has_checks` to enable/suppress physical interface SVA assertions. |
| `FEAT_SLV_04` | `axi_slave_agent_config.sv` | `is_pipelined` | `bit` | `1'b0` | Adjusts default FIFO capacity and enables streaming slave response concurrency. |
| `FEAT_SLV_05` | `axi_slave_agent_config.sv` | `slave_fifo_depth` | `int unsigned (0..N)` | `1` (16 if pipelined)| Sets capacity of reactive sequencer FIFOs; non-zero value exercises request queue backpressure. |
| `FEAT_SLV_06` | `axi_slave_agent_config.sv` | `enable_drive_delays` | `bit` | `1'b1` | Enables/bypasses randomized ready wait states and response latencies. |
| `FEAT_SLV_07` | `axi_slave_storage.sv` | Associative Memory Storage | `bit [7:0] mem[addr]` | Unbounded | True byte-addressable memory model providing real data persistence across write and read operations. |
| `FEAT_SLV_08` | `axi_slave_storage.sv` | Multi-Burst Beat Calculation | Method: `get_beat_addr` | Protocol compliant | Calculates per-beat addresses for FIXED (static), INCR (strided), and WRAP (sub-block wrapped) bursts. |
| `FEAT_SLV_09` | `axi_slave_storage.sv` | Byte Strobe Masking | Method: `write_burst` | ARM A3.4.4 | Updates only memory bytes where corresponding `wstrb` bit is `1'b1`; unmasked bytes remain untouched. |
| `FEAT_SLV_10` | `axi_slave_sequencer.sv` | Dual-Channel Reactive FIFOs | `uvm_tlm_fifo` | Sized to `fifo_depth`| Dedicated `pending_wr_fifo` and `pending_rd_fifo` enabling concurrent full-duplex request handling. |
| `FEAT_SLV_11` | `axi_slave_sequencer.sv` | Early AW Hazard Registration | Port: `aw_imp` | Instantaneous | Captures AW address range on clock cycle 0 of AW handshake to prevent read-after-write hazards. |
| `FEAT_SLV_12` | `axi_slave_sequencer.sv` | RAW Hazard Detection | Method: `has_write_hazard`| Range overlap | Evaluates full address interval overlap `(rd_end >= wr_start) && (rd_start <= wr_end)`. |
| `FEAT_SLV_13` | `axi_slave_base_seq.sv` | Deferred Read Queue | `deferred_rd_q[$]` | Dynamic | Holds read requests colliding with active writes; drains and dispatches automatically upon write storage commit. |
| `FEAT_SLV_14` | `axi_slave_base_seq.sv` | Storage Hook Overrides | `hook_storage_write` / `hook_storage_read` | Virtual methods | Subclass hooks for custom data generation, algorithmic responders, or ECC payload manipulation. |
| `FEAT_SLV_15` | `axi_slave_base_seq.sv` | Response Error Injection Hooks | `hook_get_bresp` / `hook_get_rresp` | `OKAY` | Virtual hooks to inject `SLVERR`, `DECERR`, or `EXOKAY` on write or read channels per beat. |
| `FEAT_SLV_16` | `axi_slave_base_seq.sv` | Latency Control Hooks | `hook_bvalid_delay` / `hook_rvalid_delay` | `0 .. 2` cycles | Virtual hooks returning randomized or deterministic cycle delays before asserting response valids. |
| `FEAT_SLV_17` | `axi_slave_driver.sv` | Ready Backpressure Hooks | `hook_awready_delay` / `hook_wready_delay` / `hook_arready_delay` | `0` cycles | Virtual hooks on driver to inject wait states before asserting AWREADY, WREADY, or ARREADY. |
| `FEAT_SLV_18` | `axi_slave_driver.sv` | Read Beat Interleaving | `r_active_ids[$]` / `r_beat_by_id` | Dynamic | Interleaves read data beats from different active read transactions in randomized round-robin order. |

---

## 4. AMBA AXI Protocol Attributes & Constraints (`FEAT_PROT_*`)

| Feature ID | Scope / File | Attribute / Rule | Valid Values / Constraints | Protocol Standard | Description & Verification Impact |
|---|---|---|---|---|---|
| `FEAT_PROT_01`| `axi_master_item_base.sv` | Transaction Direction (`axi_kind`)| `WRITE`, `READ` | AMBA AXI | Fundamental transaction transfer kind. |
| `FEAT_PROT_02`| `axi_master_item_base.sv` | Burst Type (`axi_burst`)| `FIXED (2'b00)`, `INCR (2'b01)`, `WRAP (2'b10)` | ARM A3.4.1 | Address progression rules across multi-beat bursts. |
| `FEAT_PROT_03`| `axi_master_item_base.sv` | Transfer Size (`axi_size`) | `0 (1B), 1 (2B), 2 (4B)` | ARM A3.4.1 | Bytes transferred per beat; constrained by `(1 << axi_size) <= DATA_WIDTH/8`. |
| `FEAT_PROT_04`| `axi_master_item_base.sv` | Burst Length (`axi_len`) | AXI3: `0..15`; AXI4 INCR: `0..255`; FIXED: `0..15`; WRAP: `{1, 3, 7, 15}` | ARM A3.4.1 | Total transfers equals `axi_len + 1` beats. |
| `FEAT_PROT_05`| `axi_master_item_base.sv` | 4KB Boundary Rule | `((addr & 12'hFFF) + ((len+1)<<size)) <= 4096` | ARM A3.4.1 | Prevents INCR bursts from crossing a 4KB memory boundary into adjacent slave space. |
| `FEAT_PROT_06`| `axi_master_item_base.sv` | WRAP Start Address Alignment | `(axi_addr & ((1 << axi_size) - 1)) == '0` | ARM A3.4.2 | Start address of a WRAP burst must be strictly aligned to the size of the transfer. |
| `FEAT_PROT_07`| `axi_master_item_base.sv` | AXI3 WID Presence & Matching | `axi_wid == axi_id` (AXI3 WRITE); `axi_wid == '0` (AXI4) | ARM A3.4.3 | In AXI3, each write data beat carries WID matching AWID; omitted in AXI4. |
| `FEAT_PROT_08`| `axi_master_item_base.sv` | Write Strobe Calculation | `axi_wstrb` per beat | ARM A3.4.4 | Byte-lane mask derived from beat address and transfer size (`STRB_EXACT`, `STRB_FULL`, `STRB_SPARSE`). |
| `FEAT_PROT_09`| `axi_master_item_base.sv` | Protocol Response Status | `OKAY (2'b00)`, `EXOKAY (2'b01)`, `SLVERR (2'b10)`, `DECERR (2'b11)` | ARM A3.4.5 | Slave response completion status on BRESP and RRESP channels. |
| `FEAT_PROT_10`| `axi_master_if.sv` | Handshake Stability (AW/W/AR) | Signal stability once VALID=1 until READY=1 | ARM A3.2.1 | Transmitter must keep control/data signals strictly stable until handshake completes. |
| `FEAT_PROT_11`| `axi_master_if.sv` | Last Beat Identifiers | `wlast` / `rlast` | ARM A3.4.1 | Must be asserted exclusively on the final transfer beat of a burst. |

---

## 5. Verification, Checking & Telemetry Features (`FEAT_CHK_*`)

| Feature ID | Scope / File | Checkpoint / Mechanism | Mechanism Type | Implementation Status | Description & Verification Impact |
|---|---|---|---|---|---|
| `FEAT_CHK_01` | `axi_scoreboard.sv` | 7-Field Transaction Comparison | Pure-TLM comparator | Active in codebase | Verifies kind, addr, len, size, burst, AXI3 WID, and response status. |
| `FEAT_CHK_02` | `axi_scoreboard.sv` | Strobe-Aware Byte-Masked Data Verification | Pure-TLM comparator | Active in codebase | For writes, masks unasserted byte lanes (`wstrb[b]==0`); for reads, checks 100% of bytes. |
| `FEAT_CHK_03` | `axi_scoreboard.sv` | Partial Burst Filter | Pre-comparison filter | Active in codebase | Filters incomplete or truncated bursts caused by mid-test reset before comparator execution. |
| `FEAT_CHK_04` | `axi_scoreboard.sv` | Autonomous Local Objections | UVM objection API | Active in codebase | Raises objection when `unmatched_count > 0`; drops objection when `0` (zero drain-time dependence). |
| `FEAT_CHK_05` | `axi_scoreboard.sv` | Bounded Diagnostic Queue Dump | Diagnostic reporting | Active in codebase | Formats ASCII table of up to N orphaned transactions per lane upon check_phase failure. |
| `FEAT_CHK_06` | `axi_ref_model.sv` | Dual-Mode Golden Prediction | DIRECT vs STORAGE | Active in codebase | Predicts expected transactions either from slave monitor snooping or independent storage. |
| `FEAT_CHK_07` | `axi_ref_model.sv` | Ephemeral Per-Lane Reset Wipe | Reset event handler | Active in codebase | Completely flushes internal storage and per-lane telemetry on reset without fixed array bounds. |
| `FEAT_CHK_08` | `axi_master_if.sv` / `axi_slave_if.sv` | SVA: Handshake & Reset Rules | Concurrent assertions (7) | Active in codebase | Stability on AW/W/AR/B/R + reset `sva_rst_val_zero` / `sva_rst_slave_val_zero` / `sva_post_reset_valid_low`. |
| `FEAT_CHK_09` | `axi_master_if.sv` / `axi_slave_if.sv` | SVA: WLAST / RLAST & Overrun Rules | Concurrent assertions (8) | Active in codebase | `sva_*last_not_early`, `sva_*last_on_final_beat`, `sva_w_no_extra_beats`, `sva_r_no_extra_beats`, `sva_early_w_len_match_axi4/axi3`. |
| `FEAT_CHK_10` | `axi_master_if.sv` / `axi_slave_if.sv` | SVA: Boundary, Burst, Size & WSTRB Rules | Concurrent assertions (11) | Active in codebase | `sva_incr_4k_page_boundary_aw/ar`, `sva_wrap_burst_rules_aw/ar`, `sva_reserved_burst_aw/ar`, `sva_burst_size_max_aw/ar`, `sva_fixed_burst_len_cap_aw/ar`, `sva_narrow_wstrb_legal`. |
| `FEAT_CHK_11` | `axi_master_if.sv` / `axi_slave_if.sv` | SVA: Control & Payload X/Z Prohibition | Concurrent assertions (7) | Active in codebase | `sva_ctrl_no_x_z_valid/ready` + 5 channel payload X/Z checks (`AW`, `W`, `B`, `AR`, `R`). |
| `FEAT_CHK_12` | `axi_master_if.sv` / `axi_slave_if.sv` | SVA: ID, WID & Response Dependency Rules | Concurrent assertions (7) | Active in codebase | `sva_axi3_burst_len_cap_aw/ar`, `sva_axi4_wid_omitted`, `sva_axi3_wid_has_active_aw`, `sva_bid_matches_active_aw`, `sva_bvalid_after_aw_and_wlast`, `sva_rvalid_matches_active_ar`. |
| `FEAT_COV_01` | `axi_master_coverage.sv` | Master Functional Coverage Collector | `uvm_subscriber` (`TODO`) | Deferred (Post-T7) | Protocol/strobe/response/config covergroups sampled from `monitor.mon_port`. |
| `FEAT_COV_02` | `axi_slave_coverage.sv` | Slave Functional Coverage Collector | `uvm_subscriber` (`TODO`) | Deferred (Post-T7) | Reactive slave response/latency/config covergroups sampled from `monitor.mon_port`. |
| `FEAT_PARAM_01` | `axi_defines.svh` | Compile-Time Width Parameterization | Macro/class params | Active (16b..128b) | `AXI_DEFAULT_ADDR_WIDTH`, `DATA_WIDTH`, `ID_WIDTH`, `STRB_WIDTH` (`T7.5`, `T7.7`, `T7.8`). |

---

## 6. Reset, Timing & Stress Knobs (`FEAT_RST_*`)

| Feature ID | Scope / File | Mechanism / Knob Name | Valid Range / Data Type | Default | Description & Verification Impact |
|---|---|---|---|---|---|
| `FEAT_RST_01` | `axi_reset_cb.sv` | `trigger_mode` | `TRIGGER_CYCLES`, `TRIGGER_TIME`, `TRIGGER_PACKETS` | `TRIGGER_CYCLES` | Selects condition that initiates asynchronous/synchronous mid-test reset sequence. |
| `FEAT_RST_02` | `axi_reset_cb.sv` | `target_cycles` | `int unsigned` | `100` | Clock cycle threshold before firing reset trigger in cycle mode. |
| `FEAT_RST_03` | `axi_reset_cb.sv` | `target_time` | `realtime` | `500ns` | Absolute simulation timestamp before firing reset trigger in time mode. |
| `FEAT_RST_04` | `axi_reset_cb.sv` | `target_packets` | `int unsigned` | `10` | Completed packet count before firing reset trigger in packet mode. |
| `FEAT_RST_05` | `axi_reset_cb.sv` | `reset_duration_cycles` | `int unsigned` | `5` | Duration of active-low reset assertion in clock cycles. |
| `FEAT_RST_06` | `axi_reset_cb.sv` | `reset_duration_time` | `realtime` | `20ns` | Duration of active-low reset assertion in realtime units. |
| `FEAT_RST_07` | `axi_reset_cb.sv` | `active_drive_enabled` | `bit` | `1'b1` | When enabled, callback coordinates physical driving of `vif.reset_n <= 1'b0`. |
| `FEAT_RST_08` | `axi_reset_cb.sv` | `pre_drive_delay` / `post_drive_delay` | `int unsigned (cycles)` | `0` | Injected inter-transfer idle cycle delays executed via driver callback hooks. |
| `FEAT_RST_09` | `axi_reset_cb.sv` | `pre_reset` / `post_reset` Lifecycle | UVM callback tasks | Active in codebase | Clean architectural hooks executed immediately before reset assertion and after deassertion. |
| `FEAT_RST_10` | `axi_reset_cb.sv` | Rearm Capability | Method: `rearm()` | Automated | Reinitializes cycle and packet counters to enable multiple successive mid-test resets. |

---

## 7. Mix-and-Match Feature Matrix for Testcase Derivation

This cross-reference table illustrates how individual atomic features map into the 7 progressive test tiers:

```
+------------------------------------+--------+--------+--------+--------+--------+--------+--------+
| Feature Area                       | Tier 1 | Tier 2 | Tier 3 | Tier 4 | Tier 5 | Tier 6 | Tier 7 |
|                                    | Sanity | Feat.  | Random | Full   | ErrInj | Stress | Deep   |
+------------------------------------+--------+--------+--------+--------+--------+--------+--------+
| FEAT_PROT_01 (WRITE / READ)        |   X    |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_02 (INCR burst)          |   X    |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_02 (FIXED burst)         |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_02 (WRAP burst)          |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_03 (Size: 1B..16B)       |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_04 (AXI3 len <= 15)      |   X    |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_04 (AXI4 len up to 255)  |        |   X    |   X    |   X    |   X    |   X    |        |
| FEAT_PROT_05 (4KB Boundary Clamp)  |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_06 (WRAP Alignment)      |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_07 (AXI3 WID Match & Ilv)|   X    |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_08 (STRB_FULL/EXACT/SPRS)|   X    |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PROT_08 (WSTRB == 0)          |        |        |        |        |        |        |   X    |
| FEAT_MST_01 / SLV_01 (PASSIVE)     |        |   X    |        |        |   X    |        |        |
| FEAT_MST_04 (Sequential Mode)      |   X    |   X    |   X    |        |   X    |        |        |
| FEAT_MST_04 (Pipelined Mode)       |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_MST_05 (Pipeline Depth > 1)   |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_MST_12 / early_w_q (W-first)  |        |        |        |        |        |        |   X    |
| Master BREADY/RREADY Backpressure  |        |        |        |        |   X    |   X    |   X    |
| FEAT_SLV_07 (Memory Storage)       |   X    |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_SLV_11/12 (RAW Interlock)     |        |   X    |   X    |   X    |   X    |   X    |        |
| FEAT_SLV_15 (EXOKAY/SLVERR/DECERR) |        |   X    |        |        |   X    |        |        |
| FEAT_SLV_17 (Ready Backpressure)   |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_SLV_18 (OOO & Same-ID Order)  |        |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_RST_01..10 (Reset Matrix)     |        |        |        |        |   X    |   X    |        |
| FEAT_ENV_01 (Multi-Agent > 1)      |        |   X    |   X    |   X    |   X    |   X    |        |
| FEAT_CHK_08..12 (38 Interface SVAs)|   X    |   X    |   X    |   X    |   X    |   X    |   X    |
| FEAT_PARAM_01 (16b..128b Widths)   |        |        |        |        |        |        |   X    |
+------------------------------------+--------+--------+--------+--------+--------+--------+--------+
```
