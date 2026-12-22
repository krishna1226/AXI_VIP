# AXI3/4 UVM VIP - Master Verification Plan

## 1. Executive Summary
This document establishes the overarching verification strategy for the AMBA AXI3 / AXI4 Verification IP (VIP).
The goal is to deliver a rock-solid, production-grade verification environment that proves protocol compliance across all operating modes, burst configurations, pipeline conditions, error responses, and stress bounds.

The plan follows an incremental, 7-tier progression (with functional coverage closure scheduled last to minimize simulation overhead during testcase bring-up):
```
Tier 1: Sanity Test           -> Baseline VIP infrastructure, single beats, AXI3/AXI4 protocol switch
Tier 2: Per-Feature Tests     -> Isolated verification of individual protocol, VIP & config capabilities
Tier 3: Random Tests          -> Randomized multi-feature permutations and out-of-order interleaving
Tier 4: Full-Feature Test     -> Maximum legal concurrent traffic with full memory storage prediction
Tier 5: Error Injection Tests -> Bus protocol faults, slave error codes (SLVERR/DECERR), all 38 interface SVA rules, FIFO/orphan fatals
Tier 6: Stress Tests          -> Clock frequency limits, zero wait-state back-to-back, full reset matrix
Tier 7: Deep VIP Corners      -> W-before-AW, BREADY/RREADY stalls, same-ID vs OOO, WSTRB=0, 64-bit widths
Coverage Closure (Final)      -> Master/Slave covergroup implementation & merged UCDB closure (after T1-T7)
```

---

## 2. Testbench Architecture & Layering

The testbench employs a 3-layer decoupled sequence architecture:
1. **Layer 1: Atomic Sequences (`AXI_VIP/TEST/SEQS/`)**:
   Self-contained sequence primitives driving single protocol operations (e.g. `axi_single_write_seq`, `axi_single_read_seq`, `axi_burst_write_seq`).
2. **Layer 2: Combining Virtual Sequences (`AXI_VIP/TEST/VSEQS/`)**:
   Orchestrators combining multiple atomic sequences across parallel master and slave agents.
3. **Layer 3: Thin Testcases (`AXI_VIP/TEST/TESTCASES/`)**:
   Standard UVM tests extending `axi_base_test`, configuring environment knobs in `build_phase`, and starting a dedicated virtual sequence using the Template Method Pattern with Strict Auto-Objection.

```
       +-------------------------------------------------------------+
       |             Testcase Layer (axi_sanity_test)                |
       |  - Configures axi_test_config / env_cfg / agent_configs     |
       |  - Instantiates and parameterizes virtual sequence          |
       +------------------------------+------------------------------+
                                      |
                                      v
       +-------------------------------------------------------------+
       |           Virtual Sequence Layer (axi_sanity_vseq)          |
       |  - Orchestrates multi-agent execution flows                 |
       |  - Instantiates & coordinates Atomic Sequences              |
       +--------------+-------------------------------+--------------+
                      |                               |
                      v                               v
       +------------------------------+ +----------------------------+
       | Atomic Seq (single_write)    | | Atomic Seq (single_read)   |
       +--------------+---------------+ +-------------+--------------+
                      |                               |
                      v                               v
       +-------------------------------------------------------------+
       |                    Master / Slave Sequencers                |
       +-------------------------------------------------------------+
```

---

## 3. SystemVerilog Assertions (SVA) Strategy

Assertions are embedded directly within `axi_master_if.sv` and `axi_slave_if.sv`, controlled by the `has_checks` boolean knob:
- **Handshake Stability**: Once `xVALID` is asserted, all address, control, strobe, and data signals must remain strictly stable until the corresponding `xREADY` is observed.
- **Last Beat Identification**: `WLAST` and `RLAST` must be asserted strictly on the terminating beat (`axi_len + 1`) of each burst.
- **AXI3 WID Compliance**: When operating in AXI3 mode, `WID` driven on the write data channel must match `AWID`.
- **4KB Boundary Protection**: For `INCR` bursts, address arithmetic must verify `(addr & 12'hFFF) + ((len+1)<<size) <= 4096`.
- **X/Z Prevention**: No unknown floating states allowed on valid or ready handshakes.

---

## 4. Phased Verification Road Map

| Tier | Name | Key Feature Targets | Implementation Status |
|---|---|---|---|
| **Tier 1** | Sanity Test | `FEAT_PROT_01, 02, 07, 08`, `FEAT_MST_04`, `FEAT_SLV_07`, `FEAT_CHK_01, 08..13` | **Verified (`1/1`)** |
| **Tier 2** | Per-Feature Tests | `FEAT_PROT_02..09`, `FEAT_MST_01..05, 14, 15`, `FEAT_SLV_01..05, 11..18`, `FEAT_ENV_01..07, 09` | **19/19 Implemented** (`14` verified; `T2.15`–`T2.19` pending run) |
| **Tier 3** | Random Tests | Randomized permutations across all `FEAT_PROT_*`, out-of-order IDs | **Verified (`4/4`)** |
| **Tier 4** | Full-Feature Test | `FEAT_MST_04` (pipelined), `FEAT_SLV_07` (storage), concurrent full-duplex | **Verified (`1/1`)** |
| **Tier 5** | Error Injection | `FEAT_SLV_15` (`EXOKAY`/`SLVERR`/`DECERR`), all 38 interface SVA rules, `SCB_MAX_ORPHANS` (WR/RD/EXP) & `SLV_FIFO_OVF` | **10/10 Implemented** (`6` verified; `T5.7`–`T5.10` pending run) |
| **Tier 6** | Stress Tests | Zero delay (`FEAT_MST_06=0`), max depth (`FEAT_MST_05`), full reset matrix, 500 MHz, backpressure, B/R/AW-stall resets | **7/7 Implemented** (`5` verified; `T6.6`–`T6.7` pending run) |
| **Tier 7** | Deep VIP Corners | W-before-AW, `BREADY`/`RREADY` stall, OOO, `WSTRB=0`, AXI3 `WID`/`RID`, `WRAP`/`FIXED` RAW, `16b`/`32a_64d`/`64b`/`128b` | **9/9 Implemented** (`5` verified; `T7.6`–`T7.9` pending run) |
| **Final** | Functional Coverage | `axi_master_coverage.sv` & `axi_slave_coverage.sv` covergroups + merged UCDB | **Deferred until T1–T7 pass** |

---

## 5. Standalone Tier Specifications
Detailed scenario steps, stimulus recipes, sequence layering, and pass/fail criteria are detailed in dedicated documents:
- [Tier 1: Sanity Test](tier1_sanity_test.md)
- [Tier 2: Per-Feature Tests](tier2_per_feature_test.md)
- [Tier 3: Random Tests](tier3_random_test.md)
- [Tier 4: Full-Feature Test](tier4_full_test.md)
- [Tier 5: Error Injection Tests](tier5_err_inject_test.md)
- [Tier 6: Stress Tests](tier6_stress_test.md)
- [Tier 7: Deep Protocol & VIP Corner Tests](tier7_deep_vip_test.md)
- [Functional Coverage Plan & Status](functional_coverage_plan.md) *(deferred until T1–T7 pass)*
