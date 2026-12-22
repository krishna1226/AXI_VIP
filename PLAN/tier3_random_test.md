# Tier 3 Verification Specification: Random Tests

## 1. Objectives & Scope
The Tier 3 Random Test suite exercises random combinations of protocol parameters, sizes, burst types, address boundaries, and strobes simultaneously.
The objective is to reveal unpredicted corner cases and complex interactions between orthogonal protocol features.

---

## 2. Stimulus Generation & Constraint Model

Stimulus is driven by randomized configurations adhering to full AXI protocol rules:

```systemverilog
// Dynamic random transaction constraints
constraint c_tier3_random_mix {
    axi_burst inside {FIXED, INCR, WRAP};
    axi_size inside {0, 1, 2}; // 1B, 2B, 4B on 32-bit bus
    (1 << axi_size) <= (DATA_WIDTH / 8);
    
    if (axi_burst == FIXED) {
        axi_len <= 15;
    } else if (axi_burst == WRAP) {
        axi_len inside {1, 3, 7, 15};
        (axi_addr & ((1 << axi_size) - 1)) == '0; // Aligned start address
    } else if (axi_burst == INCR) {
        if (protocol_version == AXI3) {
            axi_len <= 15;
        } else {
            axi_len <= 63; // Bounded for simulation runtime efficiency
        }
        ((axi_addr & 12'hFFF) + ((axi_len + 1) << axi_size)) <= 4096;
    }
}
```

---

## 3. Test Scenarios

### 3.1 `axi_random_burst_mix_test`
- Mixes `FIXED`, `INCR`, and `WRAP` transfers targeting overlapping memory spaces.
- Exercises random narrow sizes (1B, 2B) and full-width sizes (4B) in the same traffic stream.

### 3.2 `axi_random_strobe_test`
- Combines `STRB_FULL`, `STRB_EXACT`, and `STRB_SPARSE` modes across multi-beat bursts.
- Verifies that the scoreboard correctly compares only written byte lanes while ignoring unmasked bytes.

### 3.3 `axi_random_id_test`
- Randomizes `axi_id` values across the full `AXI_DEFAULT_ID_WIDTH` (0 to 15).
- Forces out-of-order response matching in both master driver and slave driver.

### 3.4 `axi_random_concurrency_test`
- Configures `is_pipelined = 1` with `max_pipeline_depth = 8`, `slave_fifo_depth = 16`, and `ref_mode = STORAGE`.
- Continuously posts concurrent `WRITE` and `READ` transactions (`120` total) while dynamically toggling `enable_drive_delays` (`0`/`1`) across **all 4 VIP delay types**:
  1. `pre_drive_delay` / `post_drive_delay` via `axi_delay_only_cb` callback.
  2. Slave `AWREADY` / `WREADY` / `ARREADY` backpressure via `axi_backpressure_slave_driver`.
  3. Slave `BVALID` / per-beat `RVALID` response latency via `axi_latency_slave_seq`.
  4. Master `BREADY` / `RREADY` backpressure via `axi_backpressure_master_driver`.

---

## 4. Pass / Fail Criteria
- 100+ randomized transactions executed per test run without deadlocks.
- Scoreboard zero-mismatch rule: all written data correctly recovered by matching reads.
- SVA assertions verify 0 protocol violations under heavy random stimulus.
