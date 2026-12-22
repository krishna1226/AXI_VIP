# AXI3 / AXI4 UVM Verification IP (`AXI_VIP`)

This document describes the `AXI_VIP` SystemVerilog / UVM 1.2 Verification IP. All prose follows the ASD-STE100 standard (Simplified Technical English, approximately 80% compliance). Every item in this document maps directly to source code in `AXI_VIP/`.

---

## 1. Overview & Achieved Scope

`AXI_VIP` verifies AMBA AXI3 and AMBA AXI4 point-to-point transactions across 1 to 4 independent lanes (`AXI_MAX_AGENTS = 4`).

| Metric | Verified Value | Source Location |
|---|---|---|
| Total SystemVerilog Files | `172` files (`29,039` lines) | `AXI_VIP/ENV/`, `AXI_VIP/TEST/`, `AXI_VIP/TOP/` |
| Environment Files (`ENV/`) | `34` files (`11,224` lines) | `AXI_VIP/ENV/` |
| Testbench & Sequence Files (`TEST/`) | `137` files (`17,688` lines) | `AXI_VIP/TEST/` (`23` `SEQS/`, `53` `VSEQS/`, `53` `TESTCASES/`, `8` base/pkg) |
| Top Module (`TOP/`) | `1` file (`127` lines) | `AXI_VIP/TOP/axi_tb_top.sv` |
| Physical Bus Signals | `32` signals | `axi_master_if.sv`, `axi_slave_if.sv` |
| Interface SVA Assertions | `59` `sva_*` assertions + `final` check per interface | `axi_master_if.sv`, `axi_slave_if.sv` |
| Interface SVA Cover Directives | `26` `cov_*` directives per interface | `axi_master_if.sv`, `axi_slave_if.sv` |
| Functional Covergroups | `11` defined (`9` on `32b` builds + `2` extended-width) | `axi_master_coverage.sv`, `axi_slave_coverage.sv`, `axi_env.sv` |
| Regression Testcases | `54` tests (`axi_base_test` + `T1`–`T7.11`) | `AXI_VIP/SIM/makefile` (`REGRESS_LIST`) |
| Parameter & Clock Builds | `5` targets (`comp_16b`, `comp_32a_64d`, `comp_64b`, `comp_128b`, `comp_500mhz`) | `AXI_VIP/SIM/makefile` |
| Server Verification Status | `54/54` AXI4 + `54/54` AXI3 + `5` param/500MHz (`100.00%` merged CG) | Executed on QuestaSim server (`run_full_cov_regress.sh`) |

---

## 2. Architecture Topology

![AXI_VIP Full Component Architecture](svgs/axi_vip_architecture.svg)

The testbench uses three stimulus layers and two UVM Verification Components (UVCs):

1. **Test Layer (`axi_base_test`)**: Creates `axi_test_config`, `axi_env_config`, `m_cfgs[]`, and `s_cfgs[]`. Resolves runtime plusargs and starts the virtual sequence with strict auto-objection.
2. **Virtual Sequence Layer (`axi_virtual_base_seq`)**: Coordinates `axi_master_base_seq` and `axi_slave_base_seq` across lanes `0` to `num_agents - 1` through `axi_virtual_sequencer`.
3. **Master UVC (`axi_master_uvc`)**: Drives `AW`, `W`, `AR`, `BREADY`, and `RREADY`. Reassembles out-of-order `BID` and interleaved `RID` responses. Samples protocol transactions into `axi_master_coverage` and `axi_scoreboard`.
4. **Slave UVC (`axi_slave_uvc`)**: Captures early `AW`/`AR` requests through `monitor.req_port` and `monitor.aw_port`. Tracks RAW address overlap in `axi_slave_sequencer`, commits byte-masked writes to `axi_slave_storage`, and drives reactive `B`/`R` responses with optional `RID` interleaving.
5. **Prediction & Checking (`axi_ref_model` & `axi_scoreboard`)**: Predicts expected transactions in `DIRECT` (monitor pass-through) or `STORAGE` (independent memory) mode. Compares actual vs. expected transactions across 7 fields and byte-masked data without virtual interface coupling.

---

## 3. Physical Interface Signals & Protocol Scope

`axi_master_if` and `axi_slave_if` declare exactly **32 physical signals**:

| Group | Count | Signals |
|---|---|---|
| Global | `2` | `clk`, `reset_n` (`axi_master_if` drives `logic reset_n`; `axi_slave_if` receives `input reset_n`) |
| Write Address (`AW`) | `7` | `awid`, `awaddr`, `awlen`, `awsize`, `awburst`, `awvalid`, `awready` |
| Write Data (`W`) | `6` | `wid` (active in `AXI3`, `0` in `AXI4`), `wdata`, `wstrb`, `wlast`, `wvalid`, `wready` |
| Write Response (`B`) | `4` | `bid`, `bresp`, `bvalid`, `bready` |
| Read Address (`AR`) | `7` | `arid`, `araddr`, `arlen`, `arsize`, `arburst`, `arvalid`, `arready` |
| Read Data (`R`) | `6` | `rid`, `rdata`, `rresp`, `rlast`, `rvalid`, `rready` |

> **Excluded AMBA Signals**: `AxLOCK`, `AxCACHE`, `AxPROT`, `AxQOS`, `AxREGION`, and `*USER` are not declared or driven by `AXI_VIP`.

### Parameterized Width & Clock Presets (`AXI_VIP/ENV/axi_defines.svh` & `makefile`)

| Build Target | `AXI_DEFAULT_ADDR_WIDTH` | `AXI_DEFAULT_DATA_WIDTH` | `AXI_DEFAULT_ID_WIDTH` | `AXI_CLOCK_HALF_PERIOD` |
|---|---|---|---|---|
| Default (`comp`) | `32` | `32` | `4` | `5ns` (`100 MHz`) |
| `comp_16b` | `16` | `16` | `4` | `5ns` |
| `comp_32a_64d` | `32` | `64` | `4` | `5ns` |
| `comp_64b` | `64` | `64` | `6` | `5ns` |
| `comp_128b` | `64` | `128` | `8` | `5ns` |
| `comp_500mhz` | `32` | `32` | `4` | `1ns` (`500 MHz`) |

---

## 4. Mandatory Engineering Rules

1. **Zero `wait` / `while`**: Synchronization uses clocking block events (`@(vif.drv_cb iff cond)` or `@(vif.mon_cb iff cond)`).
2. **Zero `struct`**: Dynamic state uses SystemVerilog queues and associative arrays.
3. **Zero `ENV/` Plusargs (Except `RTL_DUT_MODE`)**: Testbench configuration flows through `axi_test_config` and `axi_env_config`. `axi_base_test` parses runtime controls (`+AXI_VERSION`, `+NUM_AGENTS`, `+RTL_DUT_MODE`, `+CLK_*`, `+RESET_CYCLES`, `+DRAIN_*`).
4. **Zero Hardcoded Hierarchical Paths**: Components access pins solely through virtual interfaces (`vif`).
5. **Single Mid-Test Reset Driver**: `axi_tb_top` drives startup `reset_n`. `axi_master_driver` drives mid-test `master_if.reset_n` when `axi_reset_cb` triggers.
6. **Passive Reset Listeners**: Secondary components monitor `vif.reset_n`, call `discard_in_flight_transactions()`, and retain unstarted queued items.
7. **Zero Warning Suppression**: `AXI_VIP/SIM/makefile` compiles without `-suppress` flags.
8. **Direct Callback Binding**: Agents attach `axi_reset_cb` objects directly to drivers and trigger them via `uvm_do_callbacks`.
9. **Standard UVM Printer API**: Objects use `printer.print_int`, `printer.print_generic`, and `printer.print_string`.
10. **Strict 7-Bit ASCII**: All SystemVerilog files use pure 7-bit ASCII characters.

---

## 5. How to Connect Any External VIP or RTL DUT (Generic Guide)

`AXI_VIP` provides built-in configuration knobs and interface taps to connect to any external AXI3/AXI4 Master VIP, Slave VIP, or RTL DUT without altering `AXI_VIP/ENV/` internals.

### 5.1 Supported Connection Topologies

| Topology | Purpose | Required VIP Knobs | Required `axi_tb_top` Wiring |
|---|---|---|---|
| **Mode A: Verify External Slave (RTL or VIP)** | `AXI_VIP` Master drives external Slave | `+RTL_DUT_MODE=1` (sets `rtl_dut_mode=1`, `ref_mode=STORAGE`, `set_all_slaves_active(UVM_PASSIVE)`) | Connect `master_if` pins to external Slave inputs; drive `master_if.awready/wready/bid/bresp/bvalid/arready/rid/rdata/rresp/rlast/rvalid` from external Slave; wire `slave_if` as passive tap (`slave_if.* = master_if.*`) |
| **Mode B: Verify External Master (RTL or VIP)** | External Master drives `AXI_VIP` Slave | `set_has_master_uvc(1'b0)` (or `set_all_masters_active(UVM_PASSIVE)`), `set_ref_mode(STORAGE)` or `DIRECT` | External Master drives `slave_if` request/write pins and consumes `slave_if` ready/response pins; if `has_master_uvc=0`, `axi_ref_model` falls back to `slv_vif` for reset detection |
| **Mode C: Passive Bus Monitor Only** | Non-intrusive SVA + coverage + scoreboard check | `set_all_masters_active(UVM_PASSIVE)`, `set_all_slaves_active(UVM_PASSIVE)`, `set_has_checks(1'b1)`, `set_has_coverage(1'b1)` | Tap both `master_if` and `slave_if` passively onto the target bus wires; do not connect any `drv_cb` outputs |
| **Mode D: Multi-Lane Interconnect (`1..4` ports)** | Connect 2–4 independent AXI ports | `set_num_agents(N)` or `+NUM_AGENTS=N` (`1..AXI_MAX_AGENTS`) | Instantiate `gen_axi_lane[0..N-1]` and register per-lane `vif` keys in `uvm_config_db` |

### 5.2 Step-by-Step Generic Connection Wiring (`axi_tb_top`)

1. **Instantiate Interfaces with Matching Width Parameters**:
   ```systemverilog
   axi_master_if #(
       .ADDR_WIDTH(AXI_ADDR_WIDTH),
       .DATA_WIDTH(AXI_DATA_WIDTH),
       .ID_WIDTH  (AXI_ID_WIDTH)
   ) master_if (.clk(clk));

   axi_slave_if #(
       .ADDR_WIDTH(AXI_ADDR_WIDTH),
       .DATA_WIDTH(AXI_DATA_WIDTH),
       .ID_WIDTH  (AXI_ID_WIDTH)
   ) slave_if (.clk(clk), .reset_n(master_if.reset_n));
   ```
2. **Bind Virtual Interfaces via `uvm_config_db`** (must match `axi_master_agent` / `axi_slave_agent` `build_phase()`):
   ```systemverilog
   uvm_config_db#(virtual axi_master_if#(AXI_ADDR_WIDTH, AXI_DATA_WIDTH))::set(
       null, $sformatf("*master_agent_%0d*", lane), "vif", master_if
   );
   uvm_config_db#(virtual axi_slave_if#(AXI_ADDR_WIDTH, AXI_DATA_WIDTH))::set(
       null, $sformatf("*slave_agent_%0d*", lane), "vif", slave_if
   );
   ```
3. **Wire External Slave DUT / Slave VIP (Mode A Example)**:
   - Connect `master_if` master-driven outputs (`awid..awvalid`, `wid..wvalid`, `bready`, `arid..arvalid`, `rready`, `reset_n`) to the external Slave ports.
   - Connect external Slave outputs (`awready`, `wready`, `bid..bvalid`, `arready`, `rid..rvalid`) back to `master_if`.
   - Keep `slave_if` passively mirrored to `master_if` so `axi_slave_monitor` feeds `axi_ref_model` (`mon_port`, `req_port`, `aw_port`).
4. **Wire External Master DUT / Master VIP (Mode B Example)**:
   - If using `has_master_uvc = 1'b0`, bind only `slave_if` to `*slave_agent_0*`.
   - Drive `slave_if` master-side inputs (`awid..awvalid`, `wid..wvalid`, `bready`, `arid..arvalid`, `rready`, `reset_n`) from the external Master, and route `slave_if` slave outputs (`awready`, `wready`, `bid..bvalid`, `arready`, `rid..rvalid`) back to the external Master.
   - If keeping `axi_scoreboard` active (`has_scoreboard = 1`), keep `axi_master_agent` in `UVM_PASSIVE` (instead of `has_master_uvc = 0`) and mirror `master_if` to `slave_if` so `master_monitor.mon_port` feeds `scoreboard.master_sub[]`.

### 5.3 Critical Integration Rules & Built-In Safeguards

- **Clocking Alignment (`drv_cb` / `mon_cb`)**: `drv_cb` samples inputs `#1step` before `@(posedge clk)` and drives outputs `#1ps` after `@(posedge clk)`. Synchronous external RTL or VIPs must sample on `@(posedge clk)`.
- **Active-Byte Lane Read Masking (`rtl_dut_mode`)**: When `rtl_dut_mode == 1`, `axi_scoreboard::calc_read_lane_mask()` compares only the active AMBA byte lanes per beat (`lower_byte_lane .. upper_byte_lane` for narrow and unaligned transfers). Inactive lanes on `rdata` can carry `0` or `'x` without false scoreboard mismatches, provided `'x` is sanitized to `0` before `sva_r_payload_no_x_z` if `has_checks == 1`.
- **Passive Slave Sequence Bypass**: When `slave_sqr[lane] == null` and `rtl_dut_mode == 1`, `axi_virtual_base_seq::start_slave_seq()` logs `VSEQ_RTL_PASSIVE` and skips starting a VIP slave responder.
- **Reset Ownership**: Keep `master_if.reset_n` driven by `axi_tb_top` at startup (`rt_reset_cycles`). When an external Master controls reset, disable `axi_reset_cb::set_active_drive_enabled(1'b0)` so two drivers do not contend on `reset_n`.
- **AXI3 vs. AXI4 `WID`**: Set `set_protocol_version(AXI3)` or `+AXI_VERSION=AXI3` when connecting to an AXI3 component. In `AXI4` mode, `sva_axi4_wid_omitted` asserts that `wid == '0`.

---

## 6. Simulation & Regression Flow (`AXI_VIP/SIM/`)

Run all QuestaSim 3-step (`vlog -> vopt -> vsim`) commands from `AXI_VIP/SIM/`:

```bash
# Default 32-bit compile and single test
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

# Complete coverage regression + UCDB merge + anti-vacuous log grading
bash run_full_cov_regress.sh
python3 ../../scripts/verify_sim_logs.py
```

### Runtime Plusargs Supported by `axi_base_test` & `makefile`

| Plusarg | Type / Values | Effect |
|---|---|---|
| `+UVM_TESTNAME=<name>` | String (`axi_*_test`) | Selects UVM testcase class |
| `+AXI_VERSION=<ver>` | `AXI4` \| `AXI3` | Sets protocol version (unless `lock_protocol_version()` returns `1`) |
| `+NUM_AGENTS=<n>` | `1..4` | Overrides `num_agents` topology count |
| `+RTL_DUT_MODE=<0\|1>` | `0` \| `1` | Enables `rtl_dut_mode`, `STORAGE`, and `UVM_PASSIVE` slaves |
| `+CLK_HALF_PERIOD_NS=<f>` / `+CLK_PERIOD_NS=<f>` / `+CLK_FREQ_MHZ=<f>` | Real (`>= 0.005ns` half) | Sets `rt_clk_half_period` before `t=0` clock start |
| `+RESET_CYCLES=<n>` | Integer `>= 1` | Sets initial `axi_tb_top` reset duration |
| `+DRAIN_CYCLES=<n>` / `+DRAIN_NS=<f>` | Integer / Real `> 0` | Overrides post-sequence drain window |

---

## 7. Project Documents

- [Feature, SVA, Coverage & 54-Testcase Catalog](feature.md)
- [V1.0 Word Verification Specification](docx/axi_vip_verification_document.docx) *(generated in Chunk 4)*
- [V1.0 Excel Feature & Coverage Matrix](excel/axi_vip_feature_list.xlsx) *(generated in Chunk 3)*
