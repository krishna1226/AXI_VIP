# Tier 4 Verification Specification: Full-Feature Test

## 1. Objectives & Scope
The Tier 4 Full-Feature Test represents the highest level of compliant traffic density.
All architectural features, pipeline modes, multi-agent topologies, and memory models are active simultaneously under realistic traffic loads.

---

## 2. Test Configuration & Environment Setup

| Component | Configuration Parameter | Setting | Impact |
|---|---|---|---|
| Topology | `num_agents` | `AXI_MAX_AGENTS (4)` | All 4 physical master and slave interface lanes active. |
| Master Mode | `is_pipelined` | `1'b1` | Full asynchronous address/data pipeline enabled. |
| Pipeline Window | `max_pipeline_depth` | `16` | Allows up to 16 outstanding in-flight transactions per lane. |
| Slave Queue | `slave_fifo_depth` | `16` | Reactive slave queue sized to match pipeline depth. |
| Slave Memory | `ref_mode` | `STORAGE` | Reference model operates in golden memory model mode. |
| Delays | `enable_drive_delays`| `1'b1` | Randomized ready delays and response latencies active. |
| Protocol Switch | `protocol_version` | Tested on both `AXI4` and `AXI3` | Validates complete feature set under both specifications. |

---

## 3. Traffic Pattern & Execution Flow
1. **Concurrent Multi-Lane Dispatch**:
   - Master lanes 0 through 3 generate parallel streams of mixed `INCR` and `WRAP` writes.
2. **Pipelined Harvesting**:
   - Master drivers utilize `seq_item_port.put_response()` and sequencers collect via `get_response()`.
3. **Full-Duplex Interleaving**:
   - Reads are interleaved with writes on identical address blocks to stress the slave sequencer's RAW hazard detection and deferred queue logic.
4. **Autonomous Scoreboard Draining**:
   - Scoreboard maintains independent ID-indexed queues per lane, dynamically raising and dropping objections as responses complete.

---

## 4. Pass / Fail Criteria
- 500+ total transactions executed across all 4 lanes.
- Zero dropped packets, zero deadlocks, zero orphaned items in scoreboard.
- Reference model golden memory matches physical slave storage 100%.
