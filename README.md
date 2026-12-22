# AXI3 / AXI4 UVM Verification IP (`AXI_VIP`)

[![SystemVerilog](https://img.shields.io/badge/SystemVerilog-IEEE%201800-1a365d.svg)](#)
[![UVM](https://img.shields.io/badge/UVM-1.2-2b6cb0.svg)](#)
[![Protocol](https://img.shields.io/badge/AMBA-AXI3%20%2F%20AXI4-2e7d32.svg)](#)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

`AXI_VIP` is a standalone, multi-lane AMBA AXI3 and AMBA AXI4 Verification IP built in IEEE 1800 SystemVerilog and UVM 1.2. All prose follows the ASD-STE100 standard (approximately 80% compliance), and every metric maps directly to source code in `AXI_VIP/`.

---

## Architecture Overview

![AXI_VIP Full Component Architecture](main/svgs/axi_vip_architecture.svg)

---

## Verified Scope & Key Metrics

| Metric | Value | Source |
|---|---|---|
| **SystemVerilog Source** | `172` files (`29,039` lines) | `34` `AXI_VIP/ENV/`, `137` `AXI_VIP/TEST/`, `1` `AXI_VIP/TOP/` |
| **Physical Bus Interface** | `32` signals | `clk`, `reset_n`, `AW[7]`, `W[6]` (`wid` in AXI3), `B[4]`, `AR[7]`, `R[6]` |
| **Interface SVA Suite** | `59` `sva_*` + `final` check per IF | `axi_master_if.sv` & `axi_slave_if.sv` |
| **Interface Cover Directives** | `26` `cov_*` directives per IF | Closed across lanes `0..3` |
| **Functional Covergroups** | `11` defined (`9` on `32b` + `2` ext width) | `axi_master_coverage.sv`, `axi_slave_coverage.sv`, `axi_env.sv` |
| **Regression Suite** | `54` tests (`axi_base_test` + `T1`–`T7.11`) | `AXI_VIP/SIM/makefile` (`REGRESS_LIST`) |
| **Width & Clock Builds** | `5` targets | `16/16/4`, `32/64/4`, `64/64/6`, `64/128/8`, `500 MHz` (`1ns` half-period) |
| **Server Closure Status** | `54/54` AXI4 & AXI3 + `5` builds | `100.00%` merged covergroups (server QuestaSim closure) |

> **Excluded Signals (Planned V2 Expansion)**: `AxLOCK`, `AxCACHE`, `AxPROT`, `AxQOS`, `AxREGION`, and `*USER` are excluded from the V1.0 `32`-signal interface. Chapter 7 of [axi_vip_verification_document.docx](main/docx/axi_vip_verification_document.docx) specifies their V2 roadmap and verification plan.

---

## Key Engineering Highlights

- **Decoupled 5-Channel Master & Reactive Slave UVCs**: Parallel `aw`/`w`/`b`/`ar`/`r` channel queues, out-of-order `BID` and interleaved `RID` reassembly, AXI3 `WID` beat interleaving, `W`-before-`AW` tracking (`early_w_q[$]`), and `axi_slave_storage` byte memory with early-`AW` RAW hazard deferral (`deferred_rd_q[$]`).
- **Dual-Mode Predictor & Pure-TLM Scoreboard**: `axi_ref_model` (`DIRECT` monitor snoop vs. `STORAGE` golden memory + `enable_storage_err_map`) and `axi_scoreboard` (7-field + strobe-aware comparison, partial-burst reset filter, `max_orphans` fatality guard, and autonomous run-phase objections).
- **Synchronous Mid-Test Reset Architecture**: `axi_reset_cb` triggers resets by cycles, time, or packets (`rearm()`), flushing in-flight transactions while retaining unstarted queued items.
- **Zero-Fluff Coding Discipline**: Zero `wait`/`while` statements, zero `struct` declarations, zero hierarchical HDL paths, zero warning-suppression flags, and 100% 7-bit ASCII compliance.

---

## Repository Structure & Documentation

| Path | Description |
|---|---|
| `AXI_VIP/` | Core VIP (`ENV/`, `TEST/`, `TOP/`, `SIM/`) |
| [main/README.md](main/README.md) | Detailed VIP overview, engineering rules, and external connection guide |
| [main/feature.md](main/feature.md) | Full `FEAT_*` catalog, `59` SVAs, `26` `cov_*` directives, `11` covergroups, and `54` tests |
| [main/docx/axi_vip_verification_document.docx](main/docx/axi_vip_verification_document.docx) | V1.0 7-chapter Word specification (with Index Table, page breaks, integration playbook, and V2 signal roadmap) |
| [main/excel/axi_vip_feature_list.xlsx](main/excel/axi_vip_feature_list.xlsx) | Extended 5+3 Excel verification matrix (KPI dashboard + 3 pie charts, features, 54+5 tests, coverage, checkers, knobs, SVAs, integration) |
| `PLAN/` | Master verification plan, per-tier specs (`T1`–`T7`), and layered coverage plan |
| `scripts/` | Zero-simulator Python static verification and log-grading harnesses |

---

## Quickstart

### 1. Zero-Simulator Static Checks (Runs Locally / GitHub Actions)

```bash
python scripts/deep_verify.py
python scripts/test_static_check.py
python scripts/test_codebase_hygiene_and_axi_compliance.py
```

### 2. QuestaSim Simulation & Regression (`AXI_VIP/SIM/`)

```bash
cd AXI_VIP/SIM
make comp
make sim TEST=axi_sanity_test AXI_VERSION=AXI4 SEED=100

# Full 54-test regression (AXI4 or AXI3)
make regress AXI_VERSION=AXI4 SEED=100
make regress AXI_VERSION=AXI3 SEED=100

# Parameterized width and 500 MHz builds
make comp_16b     && make sim_16b     TEST=axi_param_width_16b_32a64d_test
make comp_32a_64d && make sim_32a_64d TEST=axi_param_width_16b_32a64d_test
make comp_64b     && make sim_64b     TEST=axi_param_width_64b_test
make comp_128b    && make sim_128b    TEST=axi_param_width_128b_and_env_api_test
make comp_500mhz  && make sim_500mhz  TEST=axi_stress_clock_boundary_test

# Full UCDB coverage merge + log grading
bash run_full_cov_regress.sh
python3 ../../scripts/verify_sim_logs.py
```

---

## Connecting Any External VIP or RTL DUT

`AXI_VIP` supports direct connection to any external Master VIP, Slave VIP, or RTL DUT without modifying `AXI_VIP/ENV/`:

- **External Slave DUT / VIP**: Pass `+RTL_DUT_MODE=1` (sets `rtl_dut_mode=1`, `ref_mode=STORAGE`, passive slave monitors, and scoreboard `calc_read_lane_mask()` active-byte masking).
- **External Master DUT / VIP**: Set `set_has_master_uvc(1'b0)` (slave-only responder with `slv_vif` reset fallback) or `set_all_masters_active(UVM_PASSIVE)` (keeps `axi_scoreboard` active).
- **Passive Bus Monitor**: Set both Master and Slave agents to `UVM_PASSIVE` with `has_checks=1` and `has_coverage=1`.

See [main/README.md](main/README.md#5-how-to-connect-any-external-vip-or-rtl-dut-generic-guide) for step-by-step `axi_tb_top` wiring and `uvm_config_db` binding examples.
