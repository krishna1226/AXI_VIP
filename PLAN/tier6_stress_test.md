# Tier 6 Verification Specification: Stress Tests

## 1. Objectives & Scope
The Tier 6 Stress Test pushes the VIP components to physical, algorithmic, and timing extremes.
The focus is on catching race conditions, memory leaks, FIFO overflows, and reset recovery vulnerabilities under maximum load.

---

## 2. Stress Vectors & Knobs

| Stress Vector | Knob Configuration | Value / Mode | Verification Intent |
|---|---|---|---|
| Zero Idle Cycles | `enable_drive_delays` | `1'b0` | Eliminates all pre/post delays; drives 100% back-to-back bus saturation. |
| Extreme Pipeline Depth | `max_pipeline_depth` | `32` | Pushes in-flight queue management to its architectural limit. |
| Slave Queue Saturation | `slave_fifo_depth` | `4` | Deliberately restricts slave sequencer FIFOs to force upstream backpressure. |
| High Transaction Volume | `num_trans` | `1000+` | Exercises memory garbage collection and long-term scoreboard queue integrity. |
| Mid-Test Reset Thrashing | `axi_reset_cb` modes | CYCLES, TIME, PACKETS | Asserts reset during active multi-beat bursts and pipelined in-flight streaming. |
| Clock Boundary Stress | `AXI_CLOCK_HALF_PERIOD`| `1ns` (500MHz) | Tests timing accuracy and race-free clocking block sampling. |

---

## 3. Stress Scenarios

### 3.1 `axi_stress_zero_gap_test`
- Configures `enable_drive_delays = 0` on all masters and slaves.
- Masters continuously drive `AWVALID=1` and `WVALID=1`; slaves maintain `AWREADY=1` and `WREADY=1`.
- Verifies maximum continuous throughput (1 beat per clock cycle sustained).

### 3.2 `axi_stress_mid_reset_pipelined_test`
- Runs 16-deep pipelined streaming traffic.
- Fires mid-test reset via `axi_reset_cb` in `TRIGGER_PACKETS` mode right in the middle of in-flight bursts.
- Verifies that:
  - In-flight transactions are cleanly discarded (`discard_in_flight_transactions`).
  - Scoreboard partial drop filter drops incomplete bursts without flagging mismatches.
  - Testbench recovers and successfully issues post-reset transactions.

### 3.3 `axi_stress_multi_agent_flood_test`
- Configures all 4 agents in simultaneous pipelined read/write streaming.
- Tests multi-threaded UVM sequencer arbitration and analysis port broadcasting under heavy load.

### 3.4 `axi_stress_reset_matrix_test`
- Exercises every `axi_reset_cb` trigger, duration, and recovery path across AXI4 & AXI3 via `axi_reset_matrix_master_driver`:
  - **Trigger Modes**: `TRIGGER_CYCLES` (`35` cycles), `TRIGGER_PACKETS` (`4` packets), and `TRIGGER_TIME` (`120ns`).
  - **Duration Modes**: cycle duration (`use_cycle_duration=1`, `5` & `4` cycles) and realtime duration (`use_cycle_duration=0`, `25ns`).
  - **Multi-Reset Thrashing (`rearm()`)**: Executes 3 consecutive mid-test resets using `rearm()`, hitting active multi-beat `W` bursts, overlapping RAW hazard traffic (`axi_slave_base_seq::deferred_rd_q`), and multi-ID `R` traffic.
  - **Invariants Verified**: `pre_reset`/`post_reset` lifecycle hooks execute (`>= 3` each); `discard_in_flight_transactions` drops driven transactions cleanly; `axi_ref_model::flush_state()` and `axi_slave_storage::clear()` wipe memory (post-reset reads of pre-reset addresses return `0`); post-reset `STORAGE` `WR+RD` recovery completes with `0` scoreboard mismatches and `0` orphans.

### 3.5 `axi_stress_clock_boundary_test`
- Overrides `AXI_CLOCK_HALF_PERIOD=1ns` (500 MHz clock boundary) under `num_agents=4`, `is_pipelined=1`, `enable_drive_delays=0`.
- Verifies race-free `drv_cb` / `mon_cb` clocking block sampling and zero SVA/scoreboard glitches at sub-nanosecond-class clock edges.

### 3.6 `axi_stress_1agent_backpressure_test`
- Single-agent pipelined (`depth=16`) `STORAGE` stress combining simultaneous `axi_backpressure_master_driver` (`BREADY`/`RREADY` wait states), `axi_backpressure_slave_driver` (`AWREADY`/`WREADY`/`ARREADY` stalls), and `axi_latency_slave_seq` response delays across mixed bursts.

### 3.7 `axi_stress_reset_phase_corners_test`
- Exercises controlled mid-test resets specifically inside B-channel stall (`BVALID` delayed), R-channel stall (`RVALID` delayed), and AW-channel stall (`AWREADY` delayed forcing `W`-before-`AW`, Bug #5), validates passive reset observation (`active_drive_enabled=0`) and `delete_reset_cb()` removal, and verifies `enable_drive_delays=0` uniform gating (Bug #7) during clean `STORAGE` recovery.

---

## 4. Pass / Fail Criteria
- 1000+ completed transactions without memory leaks or simulation slowdown.
- Complete recovery from mid-test resets with 0 orphaned items remaining at end of test.
- Zero SVA violations, zero scoreboard mismatches.
