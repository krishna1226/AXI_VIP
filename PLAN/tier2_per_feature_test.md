# Tier 2 Verification Specification: Per-Feature Tests

## 1. Objectives & Scope
The Tier 2 suite isolates and systematically verifies each distinct feature of the AXI protocol and VIP architecture in standalone test scenarios.
By testing one feature at a time, failures pinpoint bugs directly to the responsible mechanism without compounding effects.

---

## 2. Testcase Inventory & Feature Mapping

| Testcase Name | Target Feature IDs | Description & Verification Scenario |
|---|---|---|
| `axi_burst_fixed_test` | `FEAT_PROT_02`, `FEAT_PROT_04` | Fixed address bursts: verifies repeated beats to the exact same address (FIFO access mode), `len <= 15`. |
| `axi_burst_wrap_test` | `FEAT_PROT_02`, `FEAT_PROT_04`, `FEAT_PROT_06` | Wrapping bursts: verifies power-of-2 wrap boundaries (`len inside {1, 3, 7, 15}`), start address alignment. |
| `axi_burst_incr_long_test`| `FEAT_PROT_02`, `FEAT_PROT_04` | AXI4 extended burst lengths: verifies multi-beat INCR up to 256 beats (`len=255`) in AXI4 mode. |
| `axi_4k_boundary_test` | `FEAT_PROT_05` | 4KB boundary enforcement: tests address clamping and confirms INCR bursts never cross `0xX000` boundaries. |
| `axi_wstrb_exact_test` | `FEAT_PROT_08`, `FEAT_MST_14`, `FEAT_SLV_09` | Unaligned narrow transfers: verifies byte-lane strobe calculations for 1B/2B transfers on 32-bit bus. |
| `axi_wstrb_sparse_test`| `FEAT_PROT_08`, `FEAT_MST_14`, `FEAT_SLV_09` | Sparse byte strobes: random valid byte lane masks; verifies byte-masked storage and scoreboard check. |
| `axi_pipelined_depth_test`| `FEAT_MST_04`, `FEAT_MST_05` | Master pipelined streaming: back-to-back writes and reads with pipeline throttling up to depth N. |
| `axi_raw_hazard_test` | `FEAT_SLV_11`, `FEAT_SLV_12`, `FEAT_SLV_13` | RAW hazard interlock: concurrent write and read to overlapping address; verifies read deferral until write commit. |
| `axi_ready_backpressure_test`| `FEAT_SLV_17` | Slave ready backpressure: injects wait states on AWREADY, WREADY, ARREADY via slave driver hooks. |
| `axi_resp_latency_test`| `FEAT_SLV_16` | Slave response delays: injects multi-cycle latencies on BVALID and RVALID via sequence hooks. |
| `axi_ooo_interleave_test`| `FEAT_MST_09`, `FEAT_SLV_18` | Out-of-order execution: multi-ID read transactions returning interleaved beats in arbitrary order. |
| `axi_multi_agent_test` | `FEAT_ENV_01`, `FEAT_ENV_09` | Multi-lane concurrency: concurrent transfers across multiple physical master/slave interface lanes. |
| `axi_passive_cfg_test` | `FEAT_MST_01/02/03`, `FEAT_SLV_01/02/03`, `FEAT_ENV_02..05` | Passive & topology toggle checks: `UVM_PASSIVE` monitor-only sniffing on secondary lane(s), `has_checks=0`, `has_coverage=0`, and `has_scoreboard=0` / `has_ref_model=0` builds without null-dereference or objection hangs. |
| `axi_direct_vs_storage_test` | `FEAT_ENV_07`, `FEAT_CHK_06`, `FEAT_SLV_14` | Reference prediction mode parity: executes identical burst sequences in `DIRECT` and `STORAGE` modes (plus `hook_storage_write` / `hook_storage_read` overrides), verifying prediction equivalence for `OKAY` traffic. |
| `axi_exokay_storage_test` | `FEAT_PROT_09`, `FEAT_CHK_01`, `FEAT_CHK_06`, `FEAT_SLV_15` | `EXOKAY`/`SLVERR`/`DECERR` and beat-cycling `RRESP` response mapping in `STORAGE` mode (`enable_storage_err_map=1`) with `is_error` comparison. |
| `axi_oob_addr_wrap_test` | `FEAT_SLV_12`, `FEAT_CHK_06` | High-address top-of-space bursts (`INCR`/`FIXED`/`WRAP` up to `{ADDR_WIDTH{1'b1}}`) proving `get_burst_range()` saturation clamping without wrap-around hazard aliasing. |
| `axi_uvc_isolation_cfg_test` | `FEAT_ENV_02..05`, `slv_vif` reset | `SLAVE_ONLY` (`has_master_uvc=0`, `NUM_AGENTS=3`) odd-lane isolation driven by a pin-level BFM master + scoreboard replay, validating `ref_model.slv_vif` mid-reset storage wipe. |
| `axi_master_only_iso_test` | `FEAT_ENV_03..05`, `axi_base_test` knobs | `MASTER_ONLY` (`has_slave_uvc=0`, `has_ref_model=0`, `has_scoreboard=0`) paired with a reactive pin-level slave BFM, plus `set_clock_period()`, `set_drain_cycles()`, and `set_reset_cycles()`. |
| `axi_seq_modes_and_strb_table_test` | `axi_master_base_seq`, `FEAT_SLV_14`, `FEAT_ENV_01` | Directly exercises `axi_master_base_seq` (`SEQ_WRITE`/`SEQ_READ`/`SEQ_PAIRS`, `burst_types`/`burst_sizes`, `random_id`, `display_strb_table`, clamp warnings), `enable_raw_hazard_check=0`, `DIRECT`/`STORAGE` hooks, and heterogeneous 2-agent settings. |

---

## 3. Sequence Layering Strategy
Each Tier 2 test utilizes dedicated atomic sequences from `AXI_VIP/TEST/SEQS/`:
- `axi_burst_fixed_seq`: Generates FIXED bursts with length clamp constraints.
- `axi_burst_wrap_seq`: Generates WRAP bursts with size-aligned start addresses.
- `axi_burst_incr_seq`: Generates INCR bursts with length bounds.
- `axi_unaligned_strb_seq`: Issues unaligned narrow transfers with exact strobe generation.
- `axi_raw_hazard_seq`: Launches concurrent write and read targeting colliding address ranges.

---

## 4. Pass / Fail Criteria
- Every test must complete with 0 UVM errors and 0 SVA violations.
- Specific feature assertions must be actively sampled and verified.
- Scoreboard must report 100% data fidelity on all payload comparisons.
