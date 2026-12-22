//------------------------------------------------------------------------------
// File        : axi_defines.sv
// Component   : Centralized AXI Defines & Parameters Package
// Author      : krishna.p
// Description : Single centralized source of truth for protocol parameters,
//               bus bit-widths, and protocol enumerations across the VIP.
//------------------------------------------------------------------------------

`ifndef AXI_DEFINES_SV
`define AXI_DEFINES_SV

`include "uvm_macros.svh"
`include "axi_defines.svh"

package axi_defines_pkg;

    import uvm_pkg::*;

    // PROTOCOL PARAMETERS
    parameter int unsigned AXI_ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH;
    parameter int unsigned AXI_DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH;
    parameter int unsigned AXI_STRB_WIDTH = `AXI_DEFAULT_STRB_WIDTH;
    parameter int unsigned AXI_ID_WIDTH   = `AXI_DEFAULT_ID_WIDTH;
    parameter int unsigned AXI_MAX_AGENTS = `AXI_MAX_AGENTS;
    
    // PROTOCOL TIMING PARAMETERS (Cycle-Accurate Realtime)
    parameter realtime     AXI_CLOCK_HALF_PERIOD = `AXI_CLOCK_HALF_PERIOD;
    parameter realtime     AXI_BASE_CLOCK_PERIOD = 10ns;
    parameter int unsigned AXI_RESET_CYCLES      = `AXI_RESET_CYCLES;
    parameter realtime     AXI_RESET_DURATION    = 20ns;
    parameter realtime     AXI_SIM_DURATION      = 50ns;
    parameter realtime     AXI_DRAIN_TIME        = 100ns;

    // Runtime timing state resolved by axi_base_test at t=0 before clock starts
    realtime     rt_clk_half_period = AXI_CLOCK_HALF_PERIOD;
    int unsigned rt_reset_cycles    = AXI_RESET_CYCLES;
    bit          tb_timing_ready    = 1'b0;
    event        tb_timing_ready_ev;

    // PROTOCOL ENUMERATIONS (Unified Types Across Master & Slave UVCs)

    // Protocol Version Knob: AXI3 (with WID) vs AXI4 (WID omitted)
    typedef enum bit {
        AXI3 = 1'b0,
        AXI4 = 1'b1
    } axi_version_e;

    // Default protocol version
    parameter axi_version_e AXI_DEFAULT_VERSION = AXI4;

    // Reference Model Operational Mode
    typedef enum bit {
        DIRECT  = 1'b0,
        STORAGE = 1'b1
    } axi_ref_mode_e;

    // Transaction Transfer Direction
    typedef enum bit {
        READ  = 1'b0,
        WRITE = 1'b1
    } axi_trans_kind_e;

    // AXI Protocol Response Status (RRESP / BRESP)
    typedef enum bit [1:0] {
        OKAY   = 2'b00,
        EXOKAY = 2'b01,
        SLVERR = 2'b10,
        DECERR = 2'b11
    } axi_resp_e;

    // AXI Burst Types (ARBURST / AWBURST)
    typedef enum bit [1:0] {
        FIXED = 2'b00,
        INCR  = 2'b01,
        WRAP  = 2'b10
    } axi_burst_e;

    // AXI Write Strobe Generation Mode
    typedef enum bit [1:0] {
        STRB_EXACT  = 2'b00, // Exact protocol-calculated active byte lanes based on beat address and size
        STRB_SPARSE = 2'b01, // Randomized non-zero sparse byte lanes within valid protocol window
        STRB_FULL   = 2'b10  // Full data bus width ('1 on all byte lanes)
    } axi_strb_mode_e;

    // AXI Sequence Stimulus Mode (Short & Simple)
    typedef enum bit [1:0] {
        SEQ_PAIRS = 2'b00, // Alternating write and read transaction pairs
        SEQ_WRITE = 2'b01, // Write transactions only
        SEQ_READ  = 2'b10  // Read transactions only
    } axi_seq_mode_e;

    // Strobe pattern classification shared by master/slave functional coverage
    typedef enum bit [2:0] {
        PAT_ZERO     = 3'd0,
        PAT_FULL     = 3'd1,
        PAT_ONE_HOT  = 3'd2,
        PAT_HALFWORD = 3'd3,
        PAT_SPARSE   = 3'd4
    } axi_strb_pat_e;

    function automatic axi_strb_pat_e axi_classify_wstrb(logic [63:0] strb_val, int unsigned strb_width);
        logic [63:0] mask = (strb_width >= 64) ? 64'hFFFF_FFFF_FFFF_FFFF : ((64'd1 << strb_width) - 64'd1);
        logic [63:0] v    = strb_val & mask;
        if (v == 64'd0) return PAT_ZERO;
        if (v == mask)  return PAT_FULL;
        if ($onehot(v)) return PAT_ONE_HOT;
        if (strb_width >= 4 && $countones(v) == 2) begin
            for (int unsigned b = 0; b < strb_width; b += 2)
                if (v[b] && v[b + 1]) return PAT_HALFWORD;
        end
        return PAT_SPARSE;
    endfunction

    function automatic void axi_compute_burst_range(
        input  logic [63:0]  addr,
        input  bit [7:0]     len,
        input  bit [2:0]     size,
        input  axi_burst_e   burst,
        input  int unsigned  addr_width,
        output logic [63:0]  start_addr,
        output logic [63:0]  end_addr
    );
        logic [63:0] num_bytes;
        logic [63:0] total_bytes;
        logic [63:0] max_addr;
        logic [63:0] aligned_addr;
        logic [63:0] wrap_base;
        logic [64:0] full_end;

        max_addr    = (addr_width >= 64) ? 64'hFFFF_FFFF_FFFF_FFFF : ((64'd1 << addr_width) - 64'd1);
        num_bytes   = 64'd1 << size;
        total_bytes = (64'd1 + 64'(len)) * num_bytes;

        if (burst == FIXED) begin
            start_addr   = addr & max_addr;
            aligned_addr = ((addr & max_addr) / num_bytes) * num_bytes;
            full_end     = (num_bytes > 0) ? ({1'b0, aligned_addr} + (num_bytes - 64'd1)) : {1'b0, start_addr};
        end else if (burst == WRAP && total_bytes > 0) begin
            wrap_base  = ((addr & max_addr) / total_bytes) * total_bytes;
            start_addr = wrap_base;
            full_end   = {1'b0, wrap_base} + (total_bytes - 64'd1);
        end else begin
            start_addr   = addr & max_addr;
            aligned_addr = ((addr & max_addr) / num_bytes) * num_bytes;
            full_end     = (total_bytes > 0) ? ({1'b0, aligned_addr} + (total_bytes - 64'd1)) : {1'b0, start_addr};
        end

        end_addr = (full_end > {1'b0, max_addr}) ? max_addr : full_end[63:0];
        if (end_addr < start_addr) end_addr = start_addr;
    endfunction

    function automatic bit axi_ranges_overlap(
        logic [63:0] s1, logic [63:0] e1,
        logic [63:0] s2, logic [63:0] e2
    );
        return !((e1 < s2) || (s1 > e2));
    endfunction

    // UNIFIED RESET CALLBACK CLASS
    `include "axi_reset_cb.sv"

endpackage

`endif
