# Tier 1 Verification Specification: Sanity Test

## 1. Objectives & Scope
The Tier 1 Sanity Test serves as the foundational smoke test for the AXI VIP.
Its primary goals are:
1. Verify baseline reset sequencing and initial bus handshakes on all 5 channels.
2. Verify basic single-beat write and read operations (`INCR`, `len=0`, `size=2` 4-byte).
3. Validate memory persistence: write to address, read back from address, verify 100% data match via scoreboard.
4. Verify unwritten memory behavior (read from address with no prior write returns 0x0 without bus lockup).
5. Verify multi-beat `INCR` burst (4 beats) with full strobe.
6. Verify seamless protocol version switching (`AXI4` default and `AXI3` with WID).
7. Ensure all interface assertions (SVA) remain active and clean (0 assertion violations).

---

## 2. Feature Coverage Matrix

| Feature ID | Feature Name | How Exercised in Tier 1 |
|---|---|---|
| `FEAT_PROT_01` | Transaction Direction | Executes explicit WRITE and READ sequence items. |
| `FEAT_PROT_02` | Burst Type | Exercises standard `INCR` bursts. |
| `FEAT_PROT_03` | Transfer Size | Uses full-width 32-bit transfers (`axi_size = 2` for 4 bytes). |
| `FEAT_PROT_04` | Burst Length | Exercises single-beat (`len=0`) and 4-beat (`len=3`) transfers. |
| `FEAT_PROT_07` | AXI3 WID Rule | Validates `WID == AWID` when running with `+AXI_VERSION=AXI3`. |
| `FEAT_PROT_08` | Strobe Mode | Uses `STRB_FULL` (`'1` on all 4 byte lanes). |
| `FEAT_MST_04` | Sequential Mode | Runs in sequential blocking mode (`is_pipelined = 0`). |
| `FEAT_SLV_07` | Memory Storage | Validates write commitment and read recovery from associative storage. |
| `FEAT_CHK_01` | Scoreboard Matching | Confirms 100% data match across expected and actual transaction streams. |
| `FEAT_CHK_08..13` | Interface SVA | Validates clean assertion execution across all 5 AXI channels. |

---

## 3. Sequence Architecture (3-Layer)

### 3.1 Layer 1: Atomic Sequences (`AXI_VIP/TEST/SEQS/`)
- `axi_single_write_seq`: Generates one WRITE transaction item with configurable address and data.
- `axi_single_read_seq`: Generates one READ transaction item to specified address.
- `axi_wr_rd_pair_seq`: Chained atomic sequence issuing a write followed by a read to verify data integrity.

### 3.2 Layer 2: Combining Virtual Sequence (`AXI_VIP/TEST/VSEQS/axi_sanity_vseq.sv`)
Orchestrates the following four sequential phases:
- **Phase A (Single-Beat Write/Read)**:
  - Write `0xDEAD_BEEF` to address `0x1000`.
  - Read from address `0x1000`; scoreboard checks `exp == act`.
- **Phase B (Unwritten Address Read)**:
  - Read from uninitialized address `0x2000`.
  - Expects `OKAY` response with default `0x0000_0000` data.
- **Phase C (Multi-Beat Burst)**:
  - Write 4 beats of incrementing data to `0x3000` (`INCR`, `len=3`, `size=2`).
  - Read back 4 beats from `0x3000`.
- **Phase D (Multi-Agent Smoke)**:
  - If `num_agents > 1`, runs concurrent single-beat write/read across all active lanes.

### 3.3 Layer 3: Testcase Class (`AXI_VIP/TEST/TESTCASES/axi_sanity_test.sv`)
- Inherits from `axi_base_test`.
- Uses Template Method pattern with Strict Auto-Objection.
- Overrides `create_vseq()` to return an instance of `axi_sanity_vseq`.

---

## 4. Pass / Fail Criteria
1. Zero UVM errors (`UVM_ERROR == 0`, `UVM_FATAL == 0`).
2. Scoreboard reports 100% matches with 0 mismatches:
   `Lane 0 Matches: >= 3 | Mismatches: 0 | Partial Drops: 0`.
3. Zero orphaned transactions remaining in scoreboard queues at test completion.
4. Zero SystemVerilog Assertion (SVA) failures in simulation logs.
5. Runs cleanly on both AXI4 (`make sim TEST=axi_sanity_test`) and AXI3 (`make sim TEST=axi_sanity_test +AXI_VERSION=AXI3`).
