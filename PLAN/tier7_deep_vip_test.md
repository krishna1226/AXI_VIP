# Tier 7 Verification Specification: Deep Protocol & VIP Corner Tests

## 1. Objectives & Scope
The Tier 7 suite targets subtle AMBA AXI3/AXI4 protocol timing corners, internal VIP state machines, and compile-time parameterization paths not isolated in Tiers 1–6.
Unless explicitly noted, these tests keep `AXI_VIP/ENV/` untouched and use test-layer virtual sequences or factory overrides (mirroring `axi_backpressure_slave_driver.sv`).

---

## 2. Testcase Inventory & Feature Mapping

| Step | Testcase | Target Code Paths / Features | Protocol Scope | Key Verification Intent |
|---|---|---|---|---|
| `T7.1` | `axi_w_before_aw_test` | `axi_master_monitor::early_w_q`, `axi_slave_monitor::early_w_q`, `axi_master_if::early_w_done_q` | AXI4 & AXI3 | W-first / decoupled AW-W channel timing via `AWREADY` stall (`WREADY=1`). |
| `T7.2` | `axi_master_ready_backpressure_test` | `axi_master_driver` test-layer override, `sva_b_handshake_stability`, `sva_r_handshake_stability` | AXI4 & AXI3 | Master `BREADY`/`RREADY` multi-cycle stall stress while slave drives `BVALID`/`RVALID`. |
| `T7.3` | `axi_same_id_ordering_ooo_test` | `FEAT_MST_09`, `FEAT_SLV_18`, `pending_b_items_by_id`, `r_item_by_id` | AXI4 & AXI3 | Strict FIFO ordering for same-ID transactions mixed with multi-ID OOO `BRESP`/`RDATA` and `AWID == ARID`. |
| `T7.4` | `axi_zero_strb_unwritten_mem_test` | `FEAT_PROT_08`, `axi_slave_storage::write_burst/read_burst`, `axi_scoreboard` | AXI4 & AXI3 | All-zero `WSTRB == '0` beats, narrow page-edge wraps, and unwritten-address `8'h00` read invariants. |
| `T7.5` | `axi_param_width_64b_test` | `FEAT_PARAM_01` (`AXI_DEFAULT_ADDR_WIDTH=64`, `DATA_WIDTH=64`, `ID_WIDTH=6`) | AXI4 & AXI3 | Compile-time width parameterization, `axi_size=3` (8B beats), 8-bit `WSTRB`, 64-bit upper address space. |
| `T7.6` | `axi_axi3_w_interleave_test` | `axi_master_driver::enable_axi3_w_interleave`, `sva_axi3_wid_has_active_aw`, concurrent `RID` interleave | AXI3 | Beat-level round-robin AXI3 `WID` + `RID` interleaving alongside concurrent `AW`/`W`/`AR` and zero-bubble `WLAST` transitions. |
| `T7.7` | `axi_param_width_16b_32a64d_test` | `FEAT_PARAM_01` (`comp_16b` 16/16/4 & `comp_32a_64d` 32/64/4) | AXI4 & AXI3 | Narrow 16-bit and asymmetric 32A/64D width parameterization with adaptive `DATA_WIDTH` sizing. |
| `T7.8` | `axi_param_width_128b_and_env_api_test` | `FEAT_PARAM_01` (`comp_128b` 64/128/8), `4GB` boundary & `ENV/` config/storage APIs | AXI4 & AXI3 | 128-bit (`axi_size=4`) + 8B/4B/2B/1B sub-transfers, `4GB` boundary non-aliasing, `display_strb_table`, `CFG_CLAMP`, and storage APIs. |
| `T7.9` | `axi_wrap_fixed_raw_hazard_test` | `get_burst_range()` `WRAP`/`FIXED` spans, `match_id`, `deferred_rd_q`, `STRB_EXACT`/`ZERO` | AXI4 & AXI3 | Mid-block `WRAP` RAW + adjacent drain, `FIXED` vs adjacent read, overlapping IDs, unaligned `STRB_EXACT`, `FIXED` `STRB_ZERO`, and `len=255` mix. |

---

## 3. Detailed Scenarios

### 3.1 `axi_w_before_aw_test` (`T7.1`)
- **Stimulus & Timing**:
  - Configures pipelined master (`depth=8`) with a slave `AWREADY` stall (`hook_awready_delay > 0`) while `WREADY = 1` (`hook_wready_delay = 0`), plus decoupled multi-beat writes.
  - Under **AXI4**: W beats (and `WLAST`) complete on the bus before `AW` handshakes, exercising `early_w_q` / `mon_wr_item_w_early` / `mon_wr_item_w_early_done` in `axi_master_monitor.sv` and `axi_slave_monitor.sv`, and `early_w_done_q` in `axi_master_if.sv` / `axi_slave_if.sv`.
  - Under **AXI3**: Drives `AWVALID=1` (stalled by `AWREADY=0`) while `WVALID=1` with `WID == AWID` so `sva_axi3_wid_has_active_aw` remains satisfied (`awvalid && (wid == awid)`), validating AXI3 early-W pairing in `pending_wr_by_id`.
- **Pass Criteria**: 0 `AXI_SVA_ERR`, `STORAGE` reads recover 100% of W-first written payloads, 0 scoreboard mismatches.

### 3.2 `axi_master_ready_backpressure_test` (`T7.2`)
- **Stimulus & Override**:
  - Applies a test-layer subclass override of `axi_master_driver` (without altering `ENV/`) to deassert `bready` and `rready` in deterministic and randomized stall bursts while slave returns `BVALID` and interleaved multi-ID `RVALID` streams.
- **Verification Intent**:
  - Actively exercises `sva_b_handshake_stability` (`BRESP`/`BID` hold while `BVALID && !BREADY`) and `sva_r_handshake_stability` (`RDATA`/`RRESP`/`RLAST`/`RID` hold while `RVALID && !RREADY`).
  - Confirms `axi_slave_driver` holds response channels stable without beat drops, reordering corruption, or premature `RLAST`.

### 3.3 `axi_same_id_ordering_ooo_test` (`T7.3`)
- **Stimulus**:
  - Issues 4+ back-to-back reads with **identical `ARID`** targeting distinct addresses containing unique signature words, concurrently with writes and reads on **different IDs** (`0x1`, `0x5`, `0xA`) plus simultaneous `AWID == ARID` (`0x3`).
  - Forces OOO `BRESP` (writes with higher `AWID` completing before lower `AWID`, exercising ascending-key dispatch in `axi_slave_driver::process_b`) and OOO interleaved `RDATA` across different `RID`s.
- **Pass Criteria**: Same-ID read responses return strictly in issue order (per ARM IHI 0022E A5.3), distinct-ID responses reassemble cleanly in `b_item_by_id` / `r_item_by_id`, and `AWID == ARID` channels never alias in `axi_scoreboard`.

### 3.4 `axi_zero_strb_unwritten_mem_test` (`T7.4`)
- **Stimulus**:
  - Pre-charges target words (`0xAA55_AA55`), then issues:
    1. Full-burst and single-beat writes with legal `WSTRB == '0` (all byte lanes masked off).
    2. Mixed-beat bursts containing alternating non-zero and `WSTRB == '0` beats.
    3. Narrow unaligned `INCR`/`WRAP` edge accesses bordering `0x0FFF`/`0x1000`.
    4. Reads from never-written sparse addresses (`STORAGE` mode).
- **Pass Criteria**: `WSTRB == '0` writes preserve `0xAA55_AA55` untouched in `axi_slave_storage`; unwritten reads return `8'h00` per byte lane; `axi_scoreboard` byte-masked comparison reports 0 mismatches.

### 3.5 `axi_param_width_64b_test` (`T7.5`)
- **Compile Configuration**:
  - Compiled/elaborated with `+define+AXI_DEFAULT_ADDR_WIDTH=64 +define+AXI_DEFAULT_DATA_WIDTH=64 +define+AXI_DEFAULT_ID_WIDTH=6`.
- **Stimulus**:
  - Exercises 8-byte transfers (`axi_size = 3`), 8-bit `WSTRB` (`STRB_EXACT` & `STRB_SPARSE` across byte lanes `0..7`), upper 64-bit addresses (`64'h0001_0000_0000_1000`), and extended IDs (`axi_id > 15`, up to `6'h3F`).
- **Pass Criteria**: Clean compilation/elaboration under 64/64/6 widths, 0 truncation warnings, 100% scoreboard & storage match.

### 3.6 `axi_axi3_w_interleave_test` (`T7.6`)
- **Stimulus**: Configures `AXI3`, `is_pipelined=1`, and `enable_axi3_w_interleave=1`, dispatching 4 concurrent 8-beat writes on IDs `0..3` so `process_w()` interleaves beats across `WID`s before `WLAST` while staying aligned with active `AWID`s.
- **Pass Criteria**: Physical `mid_burst_wid_switches > 0`, 0 `AXI_SVA_ERR`, 100% `STORAGE` read-back match.

### 3.7 `axi_param_width_16b_32a64d_test` (`T7.7`)
- **Stimulus**: Built under default 32/32/4, `make comp_16b` (16/16/4), and `make comp_32a_64d` (32/64/4); validates adaptive sizing (`1B`/`2B`/`8B`), `STRB_EXACT`/`SPARSE`, and `INCR`/`WRAP`/`FIXED`.

### 3.8 `axi_param_width_128b_and_env_api_test` (`T7.8`)
- **Stimulus**: Built under `make comp_128b` (64/128/8) and default; tests 16B (`axi_size=4`), 8B, 4B, 2B, and 1B sub-transfers, 16-bit `WSTRB`, `4GB` boundary (`0x0000_0000_FFFF_FFC0` / `0x0000_0001_0000_0000`), `display_strb_table(1)`, 8-bit IDs (`8'hA5`), `CFG_CLAMP`, `allow_override=1`, and `axi_slave_storage` byte APIs.

### 3.9 `axi_wrap_fixed_raw_hazard_test` (`T7.9`)
- **Stimulus**: Exercises mid-block `WRAP` (`0x1008`) RAW deferral + adjacent `0x1010` drain (`deferred_rd_q.delete(idx)`), `FIXED` (`0x2000`) RAW interlock vs adjacent `0x2004` non-hazard read, overlapping distinct-ID writes (`match_id`), unaligned word/halfword/`FIXED` `STRB_EXACT`, `FIXED` `STRB_ZERO`, and randomized long AXI4 (`len=31/127/255`) mix.

---

## 4. Pass / Fail Criteria
- All 9 Tier 7 testcases pass in both **AXI4** and **AXI3** modes with 0 UVM errors, 0 SVA violations, and 0 scoreboard orphans.
