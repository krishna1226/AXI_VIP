# Tier 5 Verification Specification: Error Injection Tests

## 1. Objectives & Scope
The Tier 5 suite systematically introduces intentional protocol infractions, slave error responses, and boundary violations.
The objective is to verify that:
1. Slaves correctly return and propagate protocol error responses (`SLVERR`, `DECERR`).
2. SVA assertions successfully catch and flag illegal protocol handshakes.
3. The scoreboard appropriately handles and reports expected error statuses without crashing.
4. Scoreboard debug knobs (e.g. `max_orphans` threshold) trigger fatal reporting when unhandled transactions accumulate.

---

## 2. Error Injection Scenarios

### 2.1 Slave Error Responses (`axi_err_resp_test`)
- **BRESP Error Injection**:
  - Slave sequence overrides `hook_get_bresp()` to return `SLVERR` (2'b10) and `DECERR` (2'b11).
  - Scoreboard verifies that master receives the exact injected error response status.
- **RRESP Error Injection**:
  - Slave sequence overrides `hook_get_rresp()` to inject `SLVERR` on specific burst beats (e.g. beat 2 of a 4-beat burst).
  - Scoreboard verifies beat-accurate error status mapping.

### 2.2 SVA Handshake Violation Triggers (`axi_sva_violation_test`)
- **AW Stability Break**: Intentionally alter `awaddr` while `awvalid=1` and `awready=0`. SVA `p_aw_stable` must fire.
- **W Stability Break**: Deassert `wvalid` before `wready` is sampled. SVA `p_w_stable` must fire.
- **Premature / Late WLAST**: Assert `wlast` on beat 0 of a 4-beat burst. SVA `p_wlast_check` must fire.
- **Control Signal X/Z**: Force `awvalid = 1'bx` during active clock cycle. SVA `p_no_x_awvalid` must fire.

### 2.3 Orphan Accumulation Fatality (`axi_orphan_fatality_test`)
- Test sets `max_orphans = 5` in `axi_env_config`.
- Sequence issues 10 WRITE operations without matching READs or responses.
- Scoreboard must immediately trigger `UVM_FATAL("SCB_MAX_ORPHANS")` and dump the diagnostic orphan table.

### 2.4 Burst, Boundary & ID Protocol SVA Triggers (`axi_sva_burst_and_id_err_test`)
- Uses a `uvm_report_catcher` to intercept, count, and verify exact firing of `AXI_SVA_ERR` without aborting simulation prematurely:
  - **4KB Boundary Violations**: Drive `INCR` burst crossing `0x1000` on `AW` (`sva_incr_4k_page_boundary_aw`) and `AR` (`sva_incr_4k_page_boundary_ar`).
  - **WRAP Rule Violations**: Drive unaligned `WRAP` start address and illegal `len=2` on `AW` (`sva_wrap_burst_rules_aw`) and `AR` (`sva_wrap_burst_rules_ar`).
  - **AXI3 Length Cap Violations**: Under `AXI3`, drive `awlen=16` (`sva_axi3_burst_len_cap_aw`) and `arlen=16` (`sva_axi3_burst_len_cap_ar`).
  - **WID Protocol Violations**: Under `AXI4`, drive `wvalid=1, wid!=0` (`sva_axi4_wid_omitted`); under `AXI3`, drive orphan `wvalid=1` with `wid` having no active `AW` (`sva_axi3_wid_has_active_aw`).

### 2.5 Response Handshake, LAST & Check-Suppression (`axi_sva_resp_handshake_err_test`)
- Exercises slave-side and response-channel SVA triggers with report-catcher count checks:
  - **Response Stability Breaks**: Alter `bresp`/`bid` while `bvalid && !bready` (`sva_b_handshake_stability`) and `rdata`/`rresp`/`rlast`/`rid` while `rvalid && !rready` (`sva_r_handshake_stability`).
  - **LAST Beat Alignment**: Assert premature `rlast` (`sva_rlast_not_early`), omit final `rlast` (`sva_rlast_on_final_beat`), and omit final `wlast` (`sva_wlast_on_final_beat`).
  - **READY X/Z Check**: Force `awready = 1'bx` (`sva_ctrl_no_x_z_ready`).
  - **Suppression Gate (`has_checks=0`)**: Re-inject violations with `set_has_checks(1'b0)` and assert 0 `AXI_SVA_ERR` messages are emitted.

### 2.6 Partial Burst Drop & Slave FIFO Limit (`axi_partial_drop_and_fifo_limit_test`)
- Truncates in-flight bursts across mid-test reset and checks `axi_ref_model` (`REF_PARTIAL_DROP`) and `axi_scoreboard` (`SCB_PARTIAL_DROP`) filter incomplete items cleanly without false mismatches.
- Configures `slave_fifo_depth = 2` against `max_pipeline_depth = 8` to characterize and document `try_put` saturation behavior in `axi_slave_sequencer.sv`.

### 2.7 Reserved Burst, Size Overflow, Narrow WSTRB & Payload X/Z SVA Triggers (`axi_sva_illegal_size_burst_xz_test`)
- Drives `AWBURST`/`ARBURST = 2'b11` (`sva_reserved_burst_*`), `AWSIZE`/`ARSIZE > DATA_WIDTH/8` (`sva_burst_size_max_*`), `FIXED` `AxLEN > 15` (`sva_fixed_burst_len_cap_*`), narrow inactive byte strobes (`sva_narrow_wstrb_legal`), and X/Z payload mutations on `AW`/`W`/`B`/`AR`/`R` channels while checking `has_checks=0` suppression.

### 2.8 Response Order, Burst Overrun, Early-W Match & Reset Exit SVAs (`axi_sva_resp_order_and_overrun_test`)
- Exercises orphan `BID`/`RID` triggers (`sva_bid_matches_active_aw`, `sva_rvalid_matches_active_ar`), premature `BVALID` before `WLAST` (`sva_bvalid_after_aw_and_wlast`), `W`/`R` beat overruns (`sva_w_no_extra_beats`, `sva_r_no_extra_beats`), early `W`-before-`AW` beat count mismatches (`sva_early_w_len_match_axi4/axi3`), and settled/post-reset VALID violations (`sva_rst_slave_val_zero`, `sva_post_reset_valid_low`).

### 2.9 Slave Sequencer FIFO Overflow Fatality (`axi_slave_fifo_overflow_test`)
- Configures `slave_fifo_depth = 1` with `slave_fifo_overflow_fatal = 1` and verifies `SLV_FIFO_OVF` `UVM_FATAL` interception on `pending_wr_fifo` and `pending_rd_fifo` overflow while incrementing `fifo_overflow_count` cleanly.

### 2.10 READ & EXP Queue Orphan Fatality (`axi_rd_exp_orphan_fatality_test`)
- Configures `max_orphans = 4` with `has_ref_model = 0`, accumulating unmatched `ACT` READ bursts (`act_rd_q`) and synthetic `EXP` WRITE/READ items (`exp_wr_q`/`exp_rd_q`) to trigger `SCB_MAX_ORPHANS` fatals with full diagnostic table dumps before draining cleanly to zero.

---

## 3. Pass / Fail Criteria
- Error responses (`SLVERR`, `DECERR`, `EXOKAY`) are accurately detected and reported by monitors and scoreboards (`DIRECT` and `STORAGE` modes).
- All 38 targeted SVA assertions fire specifically on the cycle of violation when `has_checks=1`, and stay silent when `has_checks=0`.
- System gracefully recovers or fatals according to test intent.
