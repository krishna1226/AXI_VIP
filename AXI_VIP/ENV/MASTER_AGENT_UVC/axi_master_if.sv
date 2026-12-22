//------------------------------------------------------------------------------
// File        : axi_master_if.sv
// Component   : axi_master_if
// Role        : Master Interface
// Author      : krishna.p
// Description : SystemVerilog master pin interface with clocking blocks, modports, and assertions
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_IF_SV
`define AXI_MASTER_IF_SV

`include "uvm_macros.svh"
import uvm_pkg::*;
`include "axi_defines.svh"

interface axi_master_if #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH,
    int unsigned ID_WIDTH   = `AXI_DEFAULT_ID_WIDTH
) (
    input logic clk
);

    localparam int unsigned STRB_WIDTH = DATA_WIDTH / 8;

    // Physical active-low reset signal (driven by tb_top at startup, master driver mid-test)
    logic reset_n = 1'b0;

    // WRITE ADDRESS CHANNEL (AW)
    logic [ID_WIDTH-1:0]   awid;
    logic [ADDR_WIDTH-1:0] awaddr;
    logic [7:0]            awlen;     // AXI3: [3:0] active (upper 0); AXI4: [7:0]
    logic [2:0]            awsize;
    logic [1:0]            awburst;
    logic                  awvalid;
    logic                  awready;

    // WRITE DATA CHANNEL (W)
    logic [ID_WIDTH-1:0]       wid;   // AXI3 active; AXI4 tied to 0
    logic [DATA_WIDTH-1:0]     wdata;
    logic [(DATA_WIDTH/8)-1:0] wstrb;
    logic                      wlast;
    logic                      wvalid;
    logic                      wready;

    // WRITE RESPONSE CHANNEL (B)
    logic [ID_WIDTH-1:0] bid;
    logic [1:0]          bresp;
    logic                bvalid;
    logic                bready;

    // READ ADDRESS CHANNEL (AR)
    logic [ID_WIDTH-1:0]   arid;
    logic [ADDR_WIDTH-1:0] araddr;
    logic [7:0]            arlen;     // AXI3: [3:0] active (upper 0); AXI4: [7:0]
    logic [2:0]            arsize;
    logic [1:0]            arburst;
    logic                  arvalid;
    logic                  arready;

    // READ DATA CHANNEL (R)
    logic [ID_WIDTH-1:0]   rid;
    logic [DATA_WIDTH-1:0] rdata;
    logic [1:0]            rresp;
    logic                  rlast;
    logic                  rvalid;
    logic                  rready;

    // MASTER DRIVER CLOCKING BLOCK
    clocking drv_cb @(posedge clk);
        default input #1step output #1ps;
        // Write Address Channel (Outputs from Master, Input Ready from Slave)
        output awid, awaddr, awlen, awsize, awburst, awvalid;
        input  awready;
        // Write Data Channel (Outputs from Master, Input Ready from Slave)
        output wid, wdata, wstrb, wlast, wvalid;
        input  wready;
        // Write Response Channel (Inputs from Slave, Output Ready from Master)
        input  bid, bresp, bvalid;
        output bready;
        // Read Address Channel (Outputs from Master, Input Ready from Slave)
        output arid, araddr, arlen, arsize, arburst, arvalid;
        input  arready;
        // Read Data Channel (Inputs from Slave, Output Ready from Master)
        input  rid, rdata, rresp, rlast, rvalid;
        output rready;
    endclocking

    // MASTER MONITOR CLOCKING BLOCK (All inputs for passive sampling)
    clocking mon_cb @(posedge clk);
        default input #1step;
        // Write Address Channel
        input awid, awaddr, awlen, awsize, awburst, awvalid, awready;
        // Write Data Channel
        input wid, wdata, wstrb, wlast, wvalid, wready;
        // Write Response Channel
        input bid, bresp, bvalid, bready;
        // Read Address Channel
        input arid, araddr, arlen, arsize, arburst, arvalid, arready;
        // Read Data Channel
        input rid, rdata, rresp, rlast, rvalid, rready;
    endclocking

    // Modports
    modport drv_mp (clocking drv_cb, input reset_n);
    modport mon_mp (clocking mon_cb, input reset_n);

    // Protocol check control knobs (disabled by default; active agents enable in connect_phase)
    bit has_checks = 1'b0;
    bit check_no_orphans_at_end = 1'b1;
    bit enable_watchdog = 1'b1;
    localparam int unsigned MAX_WAIT_CYCLES = 1024;
    int unsigned max_wait_cycles = MAX_WAIT_CYCLES;

    // Track first sampled clock edge, settled reset cycles, and post-initial reset state
    bit          first_clk_seen     = 1'b0;
    int unsigned rst_low_cycles     = 0;
    bit          initial_reset_done = 1'b0;

    always @(posedge clk) begin
        first_clk_seen <= 1'b1;
        if (reset_n === 1'b0) begin
            rst_low_cycles <= rst_low_cycles + 1;
        end else
            rst_low_cycles <= 0;
    end

    always @(posedge clk or posedge reset_n) begin
        if (reset_n)
            initial_reset_done <= 1'b1;
    end

    // Dynamic protocol version setting synchronized from agent_config in connect_phase
    axi_defines_pkg::axi_version_e protocol_version = axi_defines_pkg::AXI_DEFAULT_VERSION;

    // SYSTEMVERILOG ASSERTIONS (SVA) PROTOCOL CHECKERS
    // Standard: AMBA AXI3 / AXI4 Protocol Specification
    // Severity: `uvm_error with [%m] hierarchical path logging for UVM max_quit_count tracking
    // Gating  : disable iff (!reset_n || !has_checks)

    //--------------------------------------------------------------------------
    // Assertion   : sva_clk_no_x_z
    // What        : Verifies interface clock clk never transitions to X or Z
    //               once driving begins.
    // How         : Triggers on @(clk) with disable iff (!has_checks ||
    //               !first_clk_seen) and checks !$isunknown(clk) and binary
    //               0/1.
    // Why         : Prevents silent X-propagation from stalling edge-triggered
    //               VIP drivers, monitors, and SVA sequences.
    //--------------------------------------------------------------------------
    property p_clk_no_x_z;
        @(clk) disable iff (!has_checks || !first_clk_seen)
        (!$isunknown(clk) && (clk === 1'b0 || clk === 1'b1));
    endproperty
    sva_clk_no_x_z: assert property (p_clk_no_x_z)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : Clock signal clk must not contain X or Z"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_reset_n_startup_low
    // What        : Verifies reset_n starts and stays asserted LOW until the
    //               first reset release completes.
    // How         : Samples @(posedge clk) reset_n === 1'b0 while
    //               !initial_reset_done and has_checks is set.
    // Why         : Ensures testbench components and attached DUTs enter reset
    //               cleanly before any bus traffic begins.
    //--------------------------------------------------------------------------
    property p_reset_n_startup_low;
        @(posedge clk) disable iff (!has_checks || initial_reset_done)
        (reset_n === 1'b0);
    endproperty
    sva_reset_n_startup_low: assert property (p_reset_n_startup_low)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : reset_n must remain LOW during startup before initial reset release"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_reset_n_no_x_z
    // What        : Verifies active-low reset reset_n never contains X or Z on
    //               any clock edge.
    // How         : Samples @(posedge clk) !$isunknown(reset_n), gated only by
    //               !has_checks.
    // Why         : Guarantees deterministic reset entry/exit gating because
    //               every SVA disable iff depends on reset_n.
    //--------------------------------------------------------------------------
    property p_reset_n_no_x_z;
        @(posedge clk) disable iff (!has_checks)
        !$isunknown(reset_n);
    endproperty
    sva_reset_n_no_x_z: assert property (p_reset_n_no_x_z)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : reset_n must not contain X or Z"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_reset_n_min_hold
    // What        : Verifies all five AXI channel VALID signals settle LOW one
    //               cycle after reset_n falls.
    // How         : Samples ($fell(reset_n) && first_clk_seen) |=> (!awvalid &&
    //               !wvalid && !arvalid && !bvalid && !rvalid).
    // Why         : Confirms master and slave interfaces flush active VALID
    //               outputs promptly upon mid-test reset (ARM IHI 0022E
    //               A3.1.2).
    //--------------------------------------------------------------------------
    property p_reset_n_min_hold;
        @(posedge clk) disable iff (!has_checks)
        ($fell(reset_n) && first_clk_seen) |=> (!awvalid && !wvalid && !arvalid && !bvalid && !rvalid);
    endproperty
    sva_reset_n_min_hold: assert property (p_reset_n_min_hold)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : All channel VALID signals must settle LOW within 1 cycle of reset_n falling"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_rst_val_zero
    // What        : Verifies all five channel VALID signals remain LOW
    //               throughout settled active-low reset.
    // How         : Checks (first_clk_seen && !reset_n && rst_low_cycles >= 1)
    //               |-> (!awvalid && !wvalid && !arvalid && !bvalid &&
    //               !rvalid).
    // Why         : Enforces AMBA AXI reset value mandate (ARM IHI 0022E
    //               A3.1.2) while allowing READY signals to stay unrestricted.
    //--------------------------------------------------------------------------
    property p_rst_val_zero;
        @(posedge clk) disable iff (!has_checks)
        (first_clk_seen && !reset_n && (rst_low_cycles >= 1)) |-> (!awvalid && !wvalid && !arvalid && !bvalid && !rvalid);
    endproperty
    sva_rst_val_zero: assert property (p_rst_val_zero)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : All channel VALID signals must be driven LOW while reset_n is asserted"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_rst_slave_val_zero
    // What        : Verifies slave response VALID signals (BVALID, RVALID)
    //               remain LOW during settled reset.
    // How         : Checks (first_clk_seen && !reset_n && rst_low_cycles >= 1)
    //               |-> (!bvalid && !rvalid) at @(posedge clk).
    // Why         : Isolates slave reset compliance so spurious slave responses
    //               under reset are reported unambiguously.
    //--------------------------------------------------------------------------
    property p_rst_slave_val_zero;
        @(posedge clk) disable iff (!has_checks)
        (first_clk_seen && !reset_n && (rst_low_cycles >= 1)) |-> (!bvalid && !rvalid);
    endproperty
    sva_rst_slave_val_zero: assert property (p_rst_slave_val_zero)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : Slave BVALID/RVALID must be driven LOW while reset_n remains asserted"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_rst_ready_no_x_z
    // What        : Verifies all five channel READY signals are known (no X or
    //               Z) during settled reset.
    // How         : Checks (first_clk_seen && !reset_n && rst_low_cycles >= 1)
    //               |-> !$isunknown({awready, wready, arready, bready,
    //               rready}).
    // Why         : Allows unconstrained 0/1 READY values in reset (ARM IHI
    //               0022E A3.1.2) while catching undriven READY nets.
    //--------------------------------------------------------------------------
    property p_rst_ready_no_x_z;
        @(posedge clk) disable iff (!has_checks)
        (first_clk_seen && !reset_n && (rst_low_cycles >= 1)) |-> !$isunknown({awready, wready, arready, bready, rready});
    endproperty
    sva_rst_ready_no_x_z: assert property (p_rst_ready_no_x_z)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : READY signals must not contain X or Z during settled reset"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_post_reset_valid_low
    // What        : Verifies all five channel VALID signals remain LOW on the
    //               first cycle reset_n rises HIGH.
    // How         : Checks ($past(reset_n === 1'b0) && reset_n === 1'b1) |->
    //               (!awvalid && !wvalid && !arvalid && !bvalid && !rvalid).
    // Why         : Prevents premature transaction launches on the exact clock
    //               edge exiting reset (ARM IHI 0022E A3.1.2).
    //--------------------------------------------------------------------------
    property p_post_reset_valid_low;
        @(posedge clk) disable iff (!has_checks || !reset_n)
        ($past(reset_n === 1'b0) && (reset_n === 1'b1)) |-> (!awvalid && !wvalid && !arvalid && !bvalid && !rvalid);
    endproperty
    sva_post_reset_valid_low: assert property (p_post_reset_valid_low)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : All channel VALID signals must be LOW exiting reset"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_aw_handshake_stability
    // What        : Verifies AWVALID stays HIGH and AW payload signals remain
    //               constant while stalled (!AWREADY).
    // How         : Checks (awvalid && !awready) |=> (awvalid &&
    //               $stable(awaddr, awlen, awsize, awburst, awid)) under
    //               reset_n && has_checks.
    // Why         : Prevents master from dropping or mutating an unaccepted
    //               write address (ARM IHI 0022E A3.2.1).
    //--------------------------------------------------------------------------
    property p_aw_handshake_stability;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (awvalid && !awready) |=> (awvalid && $stable(awaddr) && $stable(awlen) && $stable(awsize) && $stable(awburst) && $stable(awid));
    endproperty
    sva_aw_handshake_stability: assert property (p_aw_handshake_stability)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AWADDR/AWLEN/AWSIZE/AWBURST/AWID must remain stable while AWVALID && !AWREADY"))

    // Active-lane WDATA stability helper used by p_w_handshake_stability
    function automatic bit wdata_active_lanes_stable(
        input logic [DATA_WIDTH-1:0] cur_data,
        input logic [DATA_WIDTH-1:0] prev_data,
        input logic [STRB_WIDTH-1:0] strb_val
    );
        for (int unsigned b = 0; b < STRB_WIDTH; b++) begin
            if (strb_val[b] === 1'b1 && (cur_data[b*8 +: 8] !== prev_data[b*8 +: 8]))
                return 1'b0;
        end
        return 1'b1;
    endfunction

    //--------------------------------------------------------------------------
    // Assertion   : sva_w_handshake_stability
    // What        : Verifies WVALID stays HIGH and WSTRB, WLAST, WID, and
    //               strobed WDATA byte lanes hold steady while !WREADY.
    // How         : Checks (wvalid && !wready) |=> (wvalid &&
    //               wdata_active_lanes_stable(...) && $stable(wstrb, wlast,
    //               wid)).
    // Why         : Enforces AXI write data stability without false-failing on
    //               unstrobed WDATA byte lanes (ARM IHI 0022E A3.2.1).
    //--------------------------------------------------------------------------
    property p_w_handshake_stability;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (wvalid && !wready) |=> (wvalid && wdata_active_lanes_stable(wdata, $past(wdata), wstrb) && $stable(wstrb) && $stable(wlast) && $stable(wid));
    endproperty
    sva_w_handshake_stability: assert property (p_w_handshake_stability)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : WDATA/WSTRB/WLAST/WID must remain stable while WVALID && !WREADY"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_ar_handshake_stability
    // What        : Verifies ARVALID stays HIGH and AR payload signals remain
    //               constant while stalled (!ARREADY).
    // How         : Checks (arvalid && !arready) |=> (arvalid &&
    //               $stable(araddr, arlen, arsize, arburst, arid)) under
    //               reset_n && has_checks.
    // Why         : Prevents master from altering or withdrawing an
    //               unacknowledged read request (ARM IHI 0022E A3.2.1).
    //--------------------------------------------------------------------------
    property p_ar_handshake_stability;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (arvalid && !arready) |=> (arvalid && $stable(araddr) && $stable(arlen) && $stable(arsize) && $stable(arburst) && $stable(arid));
    endproperty
    sva_ar_handshake_stability: assert property (p_ar_handshake_stability)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : ARADDR/ARLEN/ARSIZE/ARBURST/ARID must remain stable while ARVALID && !ARREADY"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_b_handshake_stability
    // What        : Verifies BVALID stays HIGH and BRESP/BID hold steady while
    //               stalled (!BREADY).
    // How         : Checks (bvalid && !bready) |=> (bvalid && $stable(bresp) &&
    //               $stable(bid)) under reset_n && has_checks.
    // Why         : Ensures slave never retracts or modifies an unaccepted
    //               write response (ARM IHI 0022E A3.2.1).
    //--------------------------------------------------------------------------
    property p_b_handshake_stability;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (bvalid && !bready) |=> (bvalid && $stable(bresp) && $stable(bid));
    endproperty
    sva_b_handshake_stability: assert property (p_b_handshake_stability)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : BRESP/BID must remain stable while BVALID && !BREADY"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_r_handshake_stability
    // What        : Verifies RVALID stays HIGH and RDATA, RRESP, RLAST, and RID
    //               hold steady while !RREADY.
    // How         : Checks (rvalid && !rready) |=> (rvalid && $stable(rdata,
    //               rresp, rlast, rid)) under reset_n && has_checks.
    // Why         : Ensures slave preserves read beat integrity across master
    //               RREADY backpressure (ARM IHI 0022E A3.2.1).
    //--------------------------------------------------------------------------
    property p_r_handshake_stability;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (rvalid && !rready) |=> (rvalid && $stable(rdata) && $stable(rresp) && $stable(rlast) && $stable(rid));
    endproperty
    sva_r_handshake_stability: assert property (p_r_handshake_stability)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : RDATA/RRESP/RLAST/RID must remain stable while RVALID && !RREADY"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_incr_4k_page_boundary_aw
    // What        : Verifies write INCR bursts never cross a 4KB (4096-byte)
    //               address boundary.
    // How         : Checks (awvalid && awburst == 2'b01) |-> (((awaddr &
    //               12'hFFF) + ((awlen + 1) << awsize)) <= 4096).
    // Why         : Prevents write bursts from spanning two independent 4KB
    //               slave address spaces (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_incr_4k_boundary_aw;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (awvalid && awburst == 2'b01) |-> (((awaddr & 12'hFFF) + ((awlen + 1) << awsize)) <= 4096);
    endproperty
    sva_incr_4k_page_boundary_aw: assert property (p_incr_4k_boundary_aw)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AW INCR burst crosses 4KB address boundary"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_incr_4k_page_boundary_ar
    // What        : Verifies read INCR bursts never cross a 4KB (4096-byte)
    //               address boundary.
    // How         : Checks (arvalid && arburst == 2'b01) |-> (((araddr &
    //               12'hFFF) + ((arlen + 1) << arsize)) <= 4096).
    // Why         : Prevents read bursts from spanning two independent 4KB
    //               slave address spaces (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_incr_4k_boundary_ar;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (arvalid && arburst == 2'b01) |-> (((araddr & 12'hFFF) + ((arlen + 1) << arsize)) <= 4096);
    endproperty
    sva_incr_4k_page_boundary_ar: assert property (p_incr_4k_boundary_ar)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AR INCR burst crosses 4KB address boundary"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_wrap_burst_rules_aw
    // What        : Verifies write WRAP bursts use length 2, 4, 8, or 16 beats
    //               and a size-aligned AWADDR.
    // How         : Checks (awvalid && awburst == 2'b10) |-> (awlen inside {1,
    //               3, 7, 15}) && ((awaddr & ((1 << awsize) - 1)) == '0).
    // Why         : Enforces AXI WRAP burst alignment and binary beat-count
    //               legality on writes (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_wrap_burst_rules_aw;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (awvalid && awburst == 2'b10) |-> (awlen inside {1, 3, 7, 15}) && ((awaddr & ((1 << awsize) - 1)) == '0);
    endproperty
    sva_wrap_burst_rules_aw: assert property (p_wrap_burst_rules_aw)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AW WRAP burst length must be {2,4,8,16} and start address size-aligned"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_wrap_burst_rules_ar
    // What        : Verifies read WRAP bursts use length 2, 4, 8, or 16 beats
    //               and a size-aligned ARADDR.
    // How         : Checks (arvalid && arburst == 2'b10) |-> (arlen inside {1,
    //               3, 7, 15}) && ((araddr & ((1 << arsize) - 1)) == '0).
    // Why         : Enforces AXI WRAP burst alignment and binary beat-count
    //               legality on reads (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_wrap_burst_rules_ar;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (arvalid && arburst == 2'b10) |-> (arlen inside {1, 3, 7, 15}) && ((araddr & ((1 << arsize) - 1)) == '0);
    endproperty
    sva_wrap_burst_rules_ar: assert property (p_wrap_burst_rules_ar)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AR WRAP burst length must be {2,4,8,16} and start address size-aligned"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_axi3_burst_len_cap_aw
    // What        : Verifies write burst length does not exceed 16 beats (AWLEN
    //               <= 15) when configured as AXI3.
    // How         : Checks (protocol_version == AXI3 && awvalid) |-> (awlen <=
    //               15) at @(posedge clk).
    // Why         : Enforces AXI3 4-bit AWLEN protocol ceiling across all write
    //               burst types (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_axi3_len_cap_aw;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (protocol_version == axi_defines_pkg::AXI3 && awvalid) |-> (awlen <= 15);
    endproperty
    sva_axi3_burst_len_cap_aw: assert property (p_axi3_len_cap_aw)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AXI3 AWLEN must not exceed 15 (max 16 beats)"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_axi3_burst_len_cap_ar
    // What        : Verifies read burst length does not exceed 16 beats (ARLEN
    //               <= 15) when configured as AXI3.
    // How         : Checks (protocol_version == AXI3 && arvalid) |-> (arlen <=
    //               15) at @(posedge clk).
    // Why         : Enforces AXI3 4-bit ARLEN protocol ceiling across all read
    //               burst types (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_axi3_len_cap_ar;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (protocol_version == axi_defines_pkg::AXI3 && arvalid) |-> (arlen <= 15);
    endproperty
    sva_axi3_burst_len_cap_ar: assert property (p_axi3_len_cap_ar)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AXI3 ARLEN must not exceed 15 (max 16 beats)"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_axi4_wid_omitted
    // What        : Verifies WID is held at zero on active write data beats in
    //               AXI4 mode.
    // How         : Checks (protocol_version == AXI4 && wvalid) |-> (wid == '0)
    //               at @(posedge clk).
    // Why         : Confirms AXI4 removes write data interleaving tag usage
    //               cleanly on shared-pin VIP interfaces.
    //--------------------------------------------------------------------------
    property p_axi4_wid_omitted;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (protocol_version == axi_defines_pkg::AXI4 && wvalid) |-> (wid == '0);
    endproperty
    sva_axi4_wid_omitted: assert property (p_axi4_wid_omitted)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : WID must be 0 in AXI4 mode (omitted in AXI4)"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_ctrl_no_x_z_valid
    // What        : Verifies all five channel VALID signals never go X or Z
    //               outside reset.
    // How         : Checks !$isunknown({awvalid, wvalid, arvalid, bvalid,
    //               rvalid}) at @(posedge clk) while reset_n && has_checks.
    // Why         : Catches uninitialized or conflicting control drivers
    //               immediately on the handshake plane.
    //--------------------------------------------------------------------------
    property p_ctrl_no_x_z_valid;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        !$isunknown({awvalid, wvalid, arvalid, bvalid, rvalid});
    endproperty
    sva_ctrl_no_x_z_valid: assert property (p_ctrl_no_x_z_valid)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : VALID control signals must not contain X or Z values"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_ctrl_no_x_z_ready
    // What        : Verifies all five channel READY signals never go X or Z
    //               outside reset.
    // How         : Checks !$isunknown({awready, wready, arready, bready,
    //               rready}) at @(posedge clk) while reset_n && has_checks.
    // Why         : Prevents ambiguous READY states from deadlocking or
    //               corrupting channel handshakes.
    //--------------------------------------------------------------------------
    property p_ctrl_no_x_z_ready;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        !$isunknown({awready, wready, arready, bready, rready});
    endproperty
    sva_ctrl_no_x_z_ready: assert property (p_ctrl_no_x_z_ready)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : READY control signals must not contain X or Z values"))

    // Multi-Cycle State Tracking for Beat, WSTRB, Response & Burst Length Assertions
    int unsigned                 awlen_q[$];
    logic [ADDR_WIDTH-1:0]       awaddr_q[$];
    logic [2:0]                  awsize_q[$];
    logic [1:0]                  awburst_q[$];
    logic [ID_WIDTH-1:0]         aw_w_pair_q[$];

    int unsigned                 awlen_by_id[logic [ID_WIDTH-1:0]][$];
    logic [ADDR_WIDTH-1:0]       awaddr_by_id[logic [ID_WIDTH-1:0]][$];
    logic [2:0]                  awsize_by_id[logic [ID_WIDTH-1:0]][$];
    logic [1:0]                  awburst_by_id[logic [ID_WIDTH-1:0]][$];

    int unsigned                 early_w_len_q[$];
    logic [STRB_WIDTH-1:0]       early_w_inprog_strb_q[$];
    logic [STRB_WIDTH-1:0]       early_w_strb_flat_q[$];
    int unsigned                 early_w_len_by_id[logic [ID_WIDTH-1:0]][$];
    int unsigned                 w_beat_cnt = 0;
    int unsigned                 w_beat_cnt_by_id[logic [ID_WIDTH-1:0]];

    int unsigned                 aw_seen_by_id[logic [ID_WIDTH-1:0]];
    int unsigned                 aw_id_pending_w[logic [ID_WIDTH-1:0]];
    int unsigned                 b_ready_by_id[logic [ID_WIDTH-1:0]];

    int unsigned                 arlen_by_id[logic [ID_WIDTH-1:0]][$];
    int unsigned                 r_beat_cnt_by_id[logic [ID_WIDTH-1:0]];

    int unsigned                 aw_stall_cnt = 0;
    int unsigned                 w_stall_cnt  = 0;
    int unsigned                 b_stall_cnt  = 0;
    int unsigned                 ar_stall_cnt = 0;
    int unsigned                 r_stall_cnt  = 0;

    logic                        w_has_active_aw;
    logic                        w_is_final_beat;
    logic                        w_is_early_beat;
    logic                        w_is_overrun_beat;
    logic                        axi3_wid_active;
    logic [STRB_WIDTH-1:0]       w_legal_strb_mask;

    logic                        r_has_active_ar;
    logic                        r_is_final_beat;
    logic                        r_is_early_beat;
    logic                        r_is_overrun_beat;

    logic                        b_has_active_aw;
    logic                        b_has_ready_wlast;
    logic                        early_w_axi3_pending;
    logic                        early_w_axi3_len_eq;
    logic                        early_w_axi4_strb_ok;

    function automatic logic [STRB_WIDTH-1:0] calc_expected_wstrb_mask(
        input logic [ADDR_WIDTH-1:0] addr,
        input int unsigned           len,
        input logic [2:0]            size,
        input logic [1:0]            burst,
        input int unsigned           beat_idx
    );
        logic [STRB_WIDTH-1:0] mask = '0;
        int unsigned number_bytes = STRB_WIDTH;
        int unsigned xfer_bytes;
        int unsigned total_bytes;
        logic [ADDR_WIDTH-1:0] aligned_addr;
        logic [ADDR_WIDTH-1:0] wrap_boundary;
        logic [ADDR_WIDTH-1:0] beat_addr;
        int unsigned lower_byte_lane;
        int unsigned upper_byte_lane;
        logic [ADDR_WIDTH:0] wrap_end_ext;
        logic [ADDR_WIDTH:0] beat_addr_ext;

        if ($isunknown({addr, size, burst})) return '1;
        xfer_bytes = (32'd1 << size);
        if (xfer_bytes == 0 || xfer_bytes > number_bytes) return '1;

        if (beat_idx == 0 || burst == 2'b00) begin
            beat_addr = addr;
        end else if (burst == 2'b01) begin
            aligned_addr = (addr / xfer_bytes) * xfer_bytes;
            beat_addr    = aligned_addr + (beat_idx * xfer_bytes);
        end else if (burst == 2'b10) begin
            total_bytes   = xfer_bytes * (len + 1);
            wrap_boundary = (total_bytes > 0) ? ((addr / total_bytes) * total_bytes) : addr;
            aligned_addr  = (addr / xfer_bytes) * xfer_bytes;
            wrap_end_ext  = {1'b0, wrap_boundary} + total_bytes;
            beat_addr_ext = {1'b0, aligned_addr} + (beat_idx * xfer_bytes);
            if (total_bytes > 0 && beat_addr_ext >= wrap_end_ext)
                beat_addr_ext = beat_addr_ext - total_bytes;
            beat_addr = beat_addr_ext[ADDR_WIDTH-1:0];
        end else
            return '1;

        aligned_addr    = (beat_addr / xfer_bytes) * xfer_bytes;
        lower_byte_lane = beat_addr - (beat_addr / number_bytes) * number_bytes;
        upper_byte_lane = aligned_addr + xfer_bytes - 1 - (beat_addr / number_bytes) * number_bytes;

        for (int unsigned b = 0; b < number_bytes; b++) begin
            if (b >= lower_byte_lane && b <= upper_byte_lane)
                mask[b] = 1'b1;
        end
        return mask;
    endfunction

    function automatic bit wdata_active_lanes_known(
        input logic [DATA_WIDTH-1:0] data_val,
        input logic [STRB_WIDTH-1:0] strb_val
    );
        for (int unsigned b = 0; b < STRB_WIDTH; b++) begin
            if (strb_val[b] === 1'b1 && $isunknown(data_val[b*8 +: 8]))
                return 1'b0;
        end
        return 1'b1;
    endfunction

    always_comb begin
        int unsigned w_cur_beat;
        int unsigned r_cur_beat;
        logic [STRB_WIDTH-1:0] exp_m;
        w_cur_beat           = 0;
        r_cur_beat           = 0;
        exp_m                = '1;
        w_legal_strb_mask    = '1;
        w_is_overrun_beat    = 1'b0;
        r_is_overrun_beat    = 1'b0;
        b_has_active_aw      = 1'b0;
        b_has_ready_wlast    = 1'b0;
        early_w_axi3_pending = 1'b0;
        early_w_axi3_len_eq  = 1'b0;
        early_w_axi4_strb_ok = 1'b1;

        if (protocol_version == axi_defines_pkg::AXI3) begin
            axi3_wid_active = (!$isunknown(wid)) && awlen_by_id.exists(wid) && (awlen_by_id[wid].size() > 0);
            w_has_active_aw = axi3_wid_active;
            if (axi3_wid_active) begin
                w_cur_beat        = w_beat_cnt_by_id.exists(wid) ? w_beat_cnt_by_id[wid] : 0;
                w_is_final_beat   = (w_cur_beat == awlen_by_id[wid][0]);
                w_is_early_beat   = (w_cur_beat < awlen_by_id[wid][0]);
                w_is_overrun_beat = (w_cur_beat > awlen_by_id[wid][0]);
                w_legal_strb_mask = calc_expected_wstrb_mask(
                    awaddr_by_id[wid][0], awlen_by_id[wid][0], awsize_by_id[wid][0], awburst_by_id[wid][0], w_cur_beat);
            end else if ((awvalid === 1'b1) && !$isunknown({wid, awid, awlen, awsize, awburst}) && (wid == awid) &&
                         !(early_w_len_by_id.exists(awid) && (early_w_len_by_id[awid].size() > 0))) begin
                w_cur_beat        = w_beat_cnt_by_id.exists(wid) ? w_beat_cnt_by_id[wid] : 0;
                w_has_active_aw   = 1'b1;
                w_is_final_beat   = (w_cur_beat == awlen);
                w_is_early_beat   = (w_cur_beat < awlen);
                w_is_overrun_beat = (w_cur_beat > awlen);
                w_legal_strb_mask = calc_expected_wstrb_mask(awaddr, awlen, awsize, awburst, w_cur_beat);
            end else begin
                w_is_final_beat = 1'b0;
                w_is_early_beat = 1'b0;
            end
        end else begin
            axi3_wid_active = 1'b0;
            if (awlen_q.size() > 0) begin
                w_has_active_aw   = 1'b1;
                w_is_final_beat   = (w_beat_cnt == awlen_q[0]);
                w_is_early_beat   = (w_beat_cnt < awlen_q[0]);
                w_is_overrun_beat = (w_beat_cnt > awlen_q[0]);
                w_legal_strb_mask = calc_expected_wstrb_mask(
                    awaddr_q[0], awlen_q[0], awsize_q[0], awburst_q[0], w_beat_cnt);
            end else if ((awvalid === 1'b1) && (awready === 1'b1) && (early_w_len_q.size() == 0)) begin
                w_has_active_aw   = 1'b1;
                w_is_final_beat   = (w_beat_cnt == awlen);
                w_is_early_beat   = (w_beat_cnt < awlen);
                w_is_overrun_beat = (w_beat_cnt > awlen);
                w_legal_strb_mask = calc_expected_wstrb_mask(awaddr, awlen, awsize, awburst, w_beat_cnt);
            end else begin
                w_has_active_aw = 1'b0;
                w_is_final_beat = 1'b0;
                w_is_early_beat = 1'b0;
            end
        end

        if ((!$isunknown(rid)) && arlen_by_id.exists(rid) && (arlen_by_id[rid].size() > 0)) begin
            r_cur_beat        = r_beat_cnt_by_id.exists(rid) ? r_beat_cnt_by_id[rid] : 0;
            r_has_active_ar   = 1'b1;
            r_is_final_beat   = (r_cur_beat == arlen_by_id[rid][0]);
            r_is_early_beat   = (r_cur_beat < arlen_by_id[rid][0]);
            r_is_overrun_beat = (r_cur_beat > arlen_by_id[rid][0]);
        end else begin
            r_has_active_ar = 1'b0;
            r_is_final_beat = 1'b0;
            r_is_early_beat = 1'b0;
        end

        if ((reset_n === 1'b1) && !$isunknown(bid)) begin
            if (aw_seen_by_id.exists(bid) && (aw_seen_by_id[bid] > 0)) b_has_active_aw   = 1'b1;
            if (b_ready_by_id.exists(bid) && (b_ready_by_id[bid] > 0)) b_has_ready_wlast = 1'b1;
        end

        if ((reset_n === 1'b1) && !$isunknown(awid) &&
            early_w_len_by_id.exists(awid) && (early_w_len_by_id[awid].size() > 0)) begin
            early_w_axi3_pending = 1'b1;
            early_w_axi3_len_eq  = (awlen == early_w_len_by_id[awid][0]);
        end

        if ((reset_n === 1'b1) && (protocol_version == axi_defines_pkg::AXI4)) begin
            if (early_w_len_q.size() > 0) begin
                for (int unsigned b = 0; b <= early_w_len_q[0] && b < early_w_strb_flat_q.size(); b++) begin
                    exp_m = calc_expected_wstrb_mask(awaddr, awlen, awsize, awburst, b);
                    if (!$isunknown(early_w_strb_flat_q[b]) && ((early_w_strb_flat_q[b] & ~exp_m) != '0))
                        early_w_axi4_strb_ok = 1'b0;
                end
            end else if (awlen_q.size() == 0 && early_w_inprog_strb_q.size() > 0) begin
                for (int unsigned b = 0; b < early_w_inprog_strb_q.size(); b++) begin
                    exp_m = calc_expected_wstrb_mask(awaddr, awlen, awsize, awburst, b);
                    if (!$isunknown(early_w_inprog_strb_q[b]) && ((early_w_inprog_strb_q[b] & ~exp_m) != '0))
                        early_w_axi4_strb_ok = 1'b0;
                end
            end
        end
    end

    always @(posedge clk) begin
        int unsigned cur_b;
        int unsigned pop_cnt;
        logic [ID_WIDTH-1:0] tx_id;
        cur_b   = 0;
        pop_cnt = 0;
        tx_id   = '0;
        if (!reset_n) begin
            awlen_q.delete();
            awaddr_q.delete();
            awsize_q.delete();
            awburst_q.delete();
            aw_w_pair_q.delete();
            awlen_by_id.delete();
            awaddr_by_id.delete();
            awsize_by_id.delete();
            awburst_by_id.delete();
            early_w_len_q.delete();
            early_w_inprog_strb_q.delete();
            early_w_strb_flat_q.delete();
            early_w_len_by_id.delete();
            w_beat_cnt <= 0;
            w_beat_cnt_by_id.delete();
            aw_seen_by_id.delete();
            aw_id_pending_w.delete();
            b_ready_by_id.delete();
            arlen_by_id.delete();
            r_beat_cnt_by_id.delete();
            aw_stall_cnt <= 0;
            w_stall_cnt  <= 0;
            b_stall_cnt  <= 0;
            ar_stall_cnt <= 0;
            r_stall_cnt  <= 0;
        end else if (has_checks) begin
            aw_stall_cnt <= (awvalid && !awready) ? (aw_stall_cnt + 1) : 0;
            w_stall_cnt  <= (wvalid  && !wready)  ? (w_stall_cnt  + 1) : 0;
            b_stall_cnt  <= (bvalid  && !bready)  ? (b_stall_cnt  + 1) : 0;
            ar_stall_cnt <= (arvalid && !arready) ? (ar_stall_cnt + 1) : 0;
            r_stall_cnt  <= (rvalid  && !rready)  ? (r_stall_cnt  + 1) : 0;

            // 1. Capture Write Address phase (pair with any early WLAST burst first)
            if (awvalid && awready) begin
                if (!aw_seen_by_id.exists(awid)) aw_seen_by_id[awid] = 1;
                else aw_seen_by_id[awid] = aw_seen_by_id[awid] + 1;

                if (protocol_version == axi_defines_pkg::AXI3) begin
                    if (early_w_len_by_id.exists(awid) && early_w_len_by_id[awid].size() > 0) begin
                        void'(early_w_len_by_id[awid].pop_front());
                        if (early_w_len_by_id[awid].size() == 0) early_w_len_by_id.delete(awid);
                        if (!b_ready_by_id.exists(awid)) b_ready_by_id[awid] = 1;
                        else b_ready_by_id[awid] = b_ready_by_id[awid] + 1;
                    end else begin
                        awlen_by_id[awid].push_back(awlen);
                        awaddr_by_id[awid].push_back(awaddr);
                        awsize_by_id[awid].push_back(awsize);
                        awburst_by_id[awid].push_back(awburst);
                        if (!aw_id_pending_w.exists(awid)) aw_id_pending_w[awid] = 1;
                        else aw_id_pending_w[awid] = aw_id_pending_w[awid] + 1;
                    end
                end else begin
                    if (early_w_len_q.size() > 0) begin
                        pop_cnt = early_w_len_q.pop_front() + 1;
                        for (int unsigned p = 0; p < pop_cnt && early_w_strb_flat_q.size() > 0; p++)
                            void'(early_w_strb_flat_q.pop_front());
                        if (!b_ready_by_id.exists(awid)) b_ready_by_id[awid] = 1;
                        else b_ready_by_id[awid] = b_ready_by_id[awid] + 1;
                    end else begin
                        early_w_inprog_strb_q.delete();
                        awlen_q.push_back(awlen);
                        awaddr_q.push_back(awaddr);
                        awsize_q.push_back(awsize);
                        awburst_q.push_back(awburst);
                        aw_w_pair_q.push_back(awid);
                    end
                end
            end

            // 2. Track Write Data beats & retire on WLAST
            if (wvalid && wready) begin
                if (protocol_version == axi_defines_pkg::AXI3) begin
                    if (wlast) begin
                        cur_b = w_beat_cnt_by_id.exists(wid) ? w_beat_cnt_by_id[wid] : 0;
                        w_beat_cnt_by_id.delete(wid);
                        if (awlen_by_id.exists(wid) && awlen_by_id[wid].size() > 0) begin
                            void'(awlen_by_id[wid].pop_front());
                            void'(awaddr_by_id[wid].pop_front());
                            void'(awsize_by_id[wid].pop_front());
                            void'(awburst_by_id[wid].pop_front());
                            if (awlen_by_id[wid].size() == 0) begin
                                awlen_by_id.delete(wid);
                                awaddr_by_id.delete(wid);
                                awsize_by_id.delete(wid);
                                awburst_by_id.delete(wid);
                            end
                            if (aw_id_pending_w.exists(wid) && aw_id_pending_w[wid] > 0) begin
                                aw_id_pending_w[wid] = aw_id_pending_w[wid] - 1;
                                if (aw_id_pending_w[wid] == 0) aw_id_pending_w.delete(wid);
                            end
                            if (!b_ready_by_id.exists(wid)) b_ready_by_id[wid] = 1;
                            else b_ready_by_id[wid] = b_ready_by_id[wid] + 1;
                        end else
                            early_w_len_by_id[wid].push_back(cur_b);
                    end else begin
                        if (!w_beat_cnt_by_id.exists(wid)) begin
                            w_beat_cnt_by_id[wid] = 1;
                        end else
                            w_beat_cnt_by_id[wid] = w_beat_cnt_by_id[wid] + 1;
                    end
                end else begin
                    if (wlast) begin
                        cur_b = w_beat_cnt;
                        w_beat_cnt <= 0;
                        if (awlen_q.size() > 0) begin
                            void'(awlen_q.pop_front());
                            void'(awaddr_q.pop_front());
                            void'(awsize_q.pop_front());
                            void'(awburst_q.pop_front());
                            tx_id = aw_w_pair_q.pop_front();
                            if (!b_ready_by_id.exists(tx_id)) b_ready_by_id[tx_id] = 1;
                            else b_ready_by_id[tx_id] = b_ready_by_id[tx_id] + 1;
                        end else begin
                            for (int unsigned k = 0; k < early_w_inprog_strb_q.size(); k++)
                                early_w_strb_flat_q.push_back(early_w_inprog_strb_q[k]);
                            early_w_inprog_strb_q.delete();
                            early_w_strb_flat_q.push_back(wstrb);
                            early_w_len_q.push_back(cur_b);
                        end
                    end else begin
                        w_beat_cnt <= w_beat_cnt + 1;
                        if (awlen_q.size() == 0)
                            early_w_inprog_strb_q.push_back(wstrb);
                    end
                end
            end

            // 3. Retire Write Response on B handshake
            if (bvalid && bready) begin
                if (b_ready_by_id.exists(bid) && b_ready_by_id[bid] > 0) begin
                    b_ready_by_id[bid] = b_ready_by_id[bid] - 1;
                    if (b_ready_by_id[bid] == 0) b_ready_by_id.delete(bid);
                end
                if (aw_seen_by_id.exists(bid) && aw_seen_by_id[bid] > 0) begin
                    aw_seen_by_id[bid] = aw_seen_by_id[bid] - 1;
                    if (aw_seen_by_id[bid] == 0) aw_seen_by_id.delete(bid);
                end
            end

            // 4. Capture Read Address phase
            if (arvalid && arready)
                arlen_by_id[arid].push_back(arlen);

            // 5. Track Read Data beats & retire on RLAST (ID-interleaved)
            if (rvalid && rready) begin
                if (rlast) begin
                    r_beat_cnt_by_id.delete(rid);
                    if (arlen_by_id.exists(rid) && arlen_by_id[rid].size() > 0) begin
                        void'(arlen_by_id[rid].pop_front());
                        if (arlen_by_id[rid].size() == 0)
                            arlen_by_id.delete(rid);
                    end
                end else begin
                    if (!r_beat_cnt_by_id.exists(rid)) begin
                        r_beat_cnt_by_id[rid] = 1;
                    end else
                        r_beat_cnt_by_id[rid] = r_beat_cnt_by_id[rid] + 1;
                end
            end
        end else begin
            aw_stall_cnt <= 0;
            w_stall_cnt  <= 0;
            b_stall_cnt  <= 0;
            ar_stall_cnt <= 0;
            r_stall_cnt  <= 0;
        end
    end

    //--------------------------------------------------------------------------
    // Assertion   : sva_wlast_not_early
    // What        : Verifies WLAST is not asserted before the expected final
    //               beat of an active write burst.
    // How         : Checks (wvalid === 1'b1 && w_has_active_aw &&
    //               w_is_early_beat) |-> !wlast using tracked w_beat_cnt vs
    //               AWLEN.
    // Why         : Catches premature write burst termination that causes
    //               slave/scoreboard beat count mismatches (ARM IHI 0022E
    //               A3.4.1).
    //--------------------------------------------------------------------------
    property p_wlast_not_early;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (wvalid === 1'b1 && w_has_active_aw && w_is_early_beat) |-> !wlast;
    endproperty
    sva_wlast_not_early: assert property (p_wlast_not_early)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : WLAST asserted prematurely before final beat of write burst"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_wlast_on_final_beat
    // What        : Verifies WLAST is asserted HIGH on the exact final beat
    //               (beat == AWLEN) of an active write burst.
    // How         : Checks (wvalid === 1'b1 && w_has_active_aw &&
    //               w_is_final_beat) |-> wlast at @(posedge clk).
    // Why         : Prevents missing WLAST from hanging slave completion and
    //               B-response generation (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_wlast_on_final_beat;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (wvalid === 1'b1 && w_has_active_aw && w_is_final_beat) |-> wlast;
    endproperty
    sva_wlast_on_final_beat: assert property (p_wlast_on_final_beat)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : WLAST missing on final beat of write burst"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_w_no_extra_beats
    // What        : Verifies accepted write data beats never overrun AWLEN + 1
    //               beats.
    // How         : Checks (wvalid === 1'b1 && w_has_active_aw) |->
    //               !w_is_overrun_beat against active AWLEN.
    // Why         : Prevents extra trailing W beats from bleeding into
    //               subsequent write transactions or corrupting slave memory.
    //--------------------------------------------------------------------------
    property p_w_no_extra_beats;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (wvalid === 1'b1 && w_has_active_aw) |-> !w_is_overrun_beat;
    endproperty
    sva_w_no_extra_beats: assert property (p_w_no_extra_beats)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : Write data beat count exceeds AWLEN + 1"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_rlast_not_early
    // What        : Verifies RLAST is not asserted before the expected final
    //               beat of an active read burst.
    // How         : Checks (rvalid === 1'b1 && r_has_active_ar &&
    //               r_is_early_beat) |-> !rlast using per-RID beat tracking vs
    //               ARLEN.
    // Why         : Catches truncated slave read bursts before master data
    //               harvesting finishes prematurely (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_rlast_not_early;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (rvalid === 1'b1 && r_has_active_ar && r_is_early_beat) |-> !rlast;
    endproperty
    sva_rlast_not_early: assert property (p_rlast_not_early)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : RLAST asserted prematurely before final beat of read burst"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_rlast_on_final_beat
    // What        : Verifies RLAST is asserted HIGH on the exact final beat
    //               (beat == ARLEN) of an active read burst.
    // How         : Checks (rvalid === 1'b1 && r_has_active_ar &&
    //               r_is_final_beat) |-> rlast using per-RID beat tracking.
    // Why         : Prevents missing RLAST from stranding open read
    //               transactions in master monitor/scoreboard (ARM IHI 0022E
    //               A3.4.1).
    //--------------------------------------------------------------------------
    property p_rlast_on_final_beat;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (rvalid === 1'b1 && r_has_active_ar && r_is_final_beat) |-> rlast;
    endproperty
    sva_rlast_on_final_beat: assert property (p_rlast_on_final_beat)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : RLAST missing on final beat of read burst"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_r_no_extra_beats
    // What        : Verifies returned read data beats for a given RID never
    //               exceed ARLEN + 1 beats.
    // How         : Checks (rvalid === 1'b1 && r_has_active_ar) |->
    //               !r_is_overrun_beat via per-RID read counter.
    // Why         : Catches slave read burst overruns that corrupt interleaved
    //               R streams or pipeline accounting.
    //--------------------------------------------------------------------------
    property p_r_no_extra_beats;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (rvalid === 1'b1 && r_has_active_ar) |-> !r_is_overrun_beat;
    endproperty
    sva_r_no_extra_beats: assert property (p_r_no_extra_beats)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : Read data beat count exceeds ARLEN + 1 for RID=0x%0x", rid))

    //--------------------------------------------------------------------------
    // Assertion   : sva_axi3_wid_has_active_aw
    // What        : Verifies every AXI3 write beat WID matches an active queued
    //               AW or same-cycle AWVALID/AWID.
    // How         : Checks (protocol_version == AXI3 && wvalid === 1'b1) |->
    //               (axi3_wid_active || (awvalid === 1'b1 && wid == awid)).
    // Why         : Catches orphan/mismatched AXI3 WID transfers lacking an
    //               associated write address (ARM IHI 0022E A3.4.3).
    //--------------------------------------------------------------------------
    property p_axi3_wid_has_active_aw;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (protocol_version == axi_defines_pkg::AXI3 && wvalid === 1'b1) |-> (axi3_wid_active || (awvalid === 1'b1 && (wid == awid)));
    endproperty
    sva_axi3_wid_has_active_aw: assert property (p_axi3_wid_has_active_aw)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AXI3 WID 0x%0x has no corresponding active AW address transaction", wid))

    //--------------------------------------------------------------------------
    // Assertion   : sva_reserved_burst_aw
    // What        : Verifies reserved burst encoding 2'b11 is never driven on
    //               AWBURST.
    // How         : Checks (awvalid === 1'b1) |-> (awburst != 2'b11), gated by
    //               !reset_n || !has_checks.
    // Why         : Catches illegal reserved burst types before they corrupt
    //               slave address decoding (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_reserved_burst_aw;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (awvalid === 1'b1) |-> (awburst != 2'b11);
    endproperty
    sva_reserved_burst_aw: assert property (p_reserved_burst_aw)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AWBURST=2'b11 is reserved and illegal in AXI3/AXI4"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_reserved_burst_ar
    // What        : Verifies reserved burst encoding 2'b11 is never driven on
    //               ARBURST.
    // How         : Checks (arvalid === 1'b1) |-> (arburst != 2'b11), gated by
    //               !reset_n || !has_checks.
    // Why         : Catches illegal reserved burst types before they corrupt
    //               read address decoding (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_reserved_burst_ar;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (arvalid === 1'b1) |-> (arburst != 2'b11);
    endproperty
    sva_reserved_burst_ar: assert property (p_reserved_burst_ar)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : ARBURST=2'b11 is reserved and illegal in AXI3/AXI4"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_burst_size_max_aw
    // What        : Verifies write transfer byte count (2^AWSIZE) does not
    //               exceed bus data width (STRB_WIDTH bytes).
    // How         : Checks (awvalid === 1'b1 && !$isunknown(awsize)) |->
    //               ((32'd1 << awsize) <= STRB_WIDTH).
    // Why         : Prevents writes wider than the physical data bus (ARM IHI
    //               0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_burst_size_max_aw;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (awvalid === 1'b1 && !$isunknown(awsize)) |-> ((32'd1 << awsize) <= STRB_WIDTH);
    endproperty
    sva_burst_size_max_aw: assert property (p_burst_size_max_aw)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AWSIZE=%0d exceeds data bus width (%0d bytes)", awsize, STRB_WIDTH))

    //--------------------------------------------------------------------------
    // Assertion   : sva_burst_size_max_ar
    // What        : Verifies read transfer byte count (2^ARSIZE) does not
    //               exceed bus data width (STRB_WIDTH bytes).
    // How         : Checks (arvalid === 1'b1 && !$isunknown(arsize)) |->
    //               ((32'd1 << arsize) <= STRB_WIDTH).
    // Why         : Prevents reads wider than the physical data bus (ARM IHI
    //               0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_burst_size_max_ar;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (arvalid === 1'b1 && !$isunknown(arsize)) |-> ((32'd1 << arsize) <= STRB_WIDTH);
    endproperty
    sva_burst_size_max_ar: assert property (p_burst_size_max_ar)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : ARSIZE=%0d exceeds data bus width (%0d bytes)", arsize, STRB_WIDTH))

    //--------------------------------------------------------------------------
    // Assertion   : sva_fixed_burst_len_cap_aw
    // What        : Verifies write FIXED bursts never exceed 16 beats (AWLEN <=
    //               15) in AXI3 or AXI4.
    // How         : Checks (awvalid === 1'b1 && awburst == 2'b00) |-> (awlen <=
    //               8'd15) at @(posedge clk).
    // Why         : Enforces AXI specification 16-beat upper bound specific to
    //               FIXED bursts (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_fixed_burst_len_cap_aw;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (awvalid === 1'b1 && awburst == 2'b00) |-> (awlen <= 8'd15);
    endproperty
    sva_fixed_burst_len_cap_aw: assert property (p_fixed_burst_len_cap_aw)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : FIXED AWLEN=%0d exceeds maximum 16 beats (15)", awlen))

    //--------------------------------------------------------------------------
    // Assertion   : sva_fixed_burst_len_cap_ar
    // What        : Verifies read FIXED bursts never exceed 16 beats (ARLEN <=
    //               15) in AXI3 or AXI4.
    // How         : Checks (arvalid === 1'b1 && arburst == 2'b00) |-> (arlen <=
    //               8'd15) at @(posedge clk).
    // Why         : Enforces AXI specification 16-beat upper bound specific to
    //               FIXED read bursts (ARM IHI 0022E A3.4.1).
    //--------------------------------------------------------------------------
    property p_fixed_burst_len_cap_ar;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (arvalid === 1'b1 && arburst == 2'b00) |-> (arlen <= 8'd15);
    endproperty
    sva_fixed_burst_len_cap_ar: assert property (p_fixed_burst_len_cap_ar)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : FIXED ARLEN=%0d exceeds maximum 16 beats (15)", arlen))

    //--------------------------------------------------------------------------
    // Assertion   : sva_narrow_wstrb_legal
    // What        : Verifies WSTRB only asserts byte-enable bits within legal
    //               narrow/unaligned beat byte lanes.
    // How         : Checks (wvalid === 1'b1 && !$isunknown(wstrb) &&
    //               w_has_active_aw) |-> ((wstrb & ~w_legal_strb_mask) == '0)
    //               via calc_expected_wstrb_mask().
    // Why         : Catches illegal byte strobes outside the active beat window
    //               defined by AWADDR/AWSIZE/AWBURST (ARM IHI 0022E A3.4.3).
    //--------------------------------------------------------------------------
    property p_narrow_wstrb_legal;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (wvalid === 1'b1 && !$isunknown(wstrb) && w_has_active_aw) |-> ((wstrb & ~w_legal_strb_mask) == '0);
    endproperty
    sva_narrow_wstrb_legal: assert property (p_narrow_wstrb_legal)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : WSTRB=0x%0h asserts inactive byte lanes outside legal mask 0x%0h", wstrb, w_legal_strb_mask))

    //--------------------------------------------------------------------------
    // Assertion   : sva_aw_payload_no_x_z
    // What        : Verifies AWID, AWADDR, AWLEN, AWSIZE, and AWBURST contain
    //               no X or Z when AWVALID is HIGH.
    // How         : Checks (awvalid === 1'b1) |-> !$isunknown({awid, awaddr,
    //               awlen, awsize, awburst}) under reset_n && has_checks.
    // Why         : Prevents unknown write address attributes from corrupting
    //               slave decoding or burst tracking.
    //--------------------------------------------------------------------------
    property p_aw_payload_no_x_z;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (awvalid === 1'b1) |-> !$isunknown({awid, awaddr, awlen, awsize, awburst});
    endproperty
    sva_aw_payload_no_x_z: assert property (p_aw_payload_no_x_z)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AW payload contains X or Z while AWVALID is asserted"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_w_payload_no_x_z
    // What        : Verifies WID, WSTRB, WLAST, and strobed WDATA byte lanes
    //               contain no X or Z when WVALID is HIGH.
    // How         : Checks (wvalid === 1'b1) |-> (!$isunknown({wid, wstrb,
    //               wlast}) && wdata_active_lanes_known(wdata, wstrb)).
    // Why         : Enforces known write payload on enabled byte lanes while
    //               allowing X on disabled WSTRB=0 bytes.
    //--------------------------------------------------------------------------
    property p_w_payload_no_x_z;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (wvalid === 1'b1) |-> (!$isunknown({wid, wstrb, wlast}) && wdata_active_lanes_known(wdata, wstrb));
    endproperty
    sva_w_payload_no_x_z: assert property (p_w_payload_no_x_z)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : W payload (or enabled WDATA lane) contains X or Z while WVALID is asserted"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_b_payload_no_x_z
    // What        : Verifies BID and BRESP contain no X or Z whenever BVALID is
    //               HIGH.
    // How         : Checks (bvalid === 1'b1) |-> !$isunknown({bid, bresp})
    //               under reset_n && has_checks.
    // Why         : Prevents unknown write response status or ID from
    //               corrupting completion tracking.
    //--------------------------------------------------------------------------
    property p_b_payload_no_x_z;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (bvalid === 1'b1) |-> !$isunknown({bid, bresp});
    endproperty
    sva_b_payload_no_x_z: assert property (p_b_payload_no_x_z)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : B payload contains X or Z while BVALID is asserted"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_ar_payload_no_x_z
    // What        : Verifies ARID, ARADDR, ARLEN, ARSIZE, and ARBURST contain
    //               no X or Z when ARVALID is HIGH.
    // How         : Checks (arvalid === 1'b1) |-> !$isunknown({arid, araddr,
    //               arlen, arsize, arburst}) under reset_n && has_checks.
    // Why         : Prevents unknown read address attributes from corrupting
    //               slave storage lookups or beat counters.
    //--------------------------------------------------------------------------
    property p_ar_payload_no_x_z;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (arvalid === 1'b1) |-> !$isunknown({arid, araddr, arlen, arsize, arburst});
    endproperty
    sva_ar_payload_no_x_z: assert property (p_ar_payload_no_x_z)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AR payload contains X or Z while ARVALID is asserted"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_r_payload_no_x_z
    // What        : Verifies RID, RDATA, RRESP, and RLAST contain no X or Z
    //               whenever RVALID is HIGH.
    // How         : Checks (rvalid === 1'b1) |-> !$isunknown({rid, rdata,
    //               rresp, rlast}) under reset_n && has_checks.
    // Why         : Ensures clean known read beat payload delivery to master
    //               monitor, driver, and scoreboard.
    //--------------------------------------------------------------------------
    property p_r_payload_no_x_z;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (rvalid === 1'b1) |-> !$isunknown({rid, rdata, rresp, rlast});
    endproperty
    sva_r_payload_no_x_z: assert property (p_r_payload_no_x_z)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : R payload contains X or Z while RVALID is asserted"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_bid_matches_active_aw
    // What        : Verifies any BVALID response carries a BID matching an
    //               active outstanding write AW.
    // How         : Checks (bvalid === 1'b1 && !$isunknown(bid)) |->
    //               b_has_active_aw against aw_seen_by_id.
    // Why         : Catches spurious or misrouted B responses with no matching
    //               write address (ARM IHI 0022E A3.2.1).
    //--------------------------------------------------------------------------
    property p_bid_matches_active_aw;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (bvalid === 1'b1 && !$isunknown(bid)) |-> b_has_active_aw;
    endproperty
    sva_bid_matches_active_aw: assert property (p_bid_matches_active_aw)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : BVALID asserted for BID=0x%0x with no matching active AW", bid))

    //--------------------------------------------------------------------------
    // Assertion   : sva_bvalid_after_aw_and_wlast
    // What        : Verifies BVALID is never driven for a BID before both AW
    //               and final WLAST handshakes finish.
    // How         : Checks (bvalid === 1'b1 && !$isunknown(bid) &&
    //               b_has_active_aw) |-> b_has_ready_wlast via b_ready_by_id.
    // Why         : Enforces AXI write ordering causality requiring full write
    //               acceptance prior to BVALID (ARM IHI 0022E A3.2.1).
    //--------------------------------------------------------------------------
    property p_bvalid_after_aw_and_wlast;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (bvalid === 1'b1 && !$isunknown(bid) && b_has_active_aw) |-> b_has_ready_wlast;
    endproperty
    sva_bvalid_after_aw_and_wlast: assert property (p_bvalid_after_aw_and_wlast)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : BVALID asserted for BID=0x%0x before both AW and WLAST completed", bid))

    //--------------------------------------------------------------------------
    // Assertion   : sva_rvalid_matches_active_ar
    // What        : Verifies any RVALID beat carries a RID matching an active
    //               outstanding read AR.
    // How         : Checks (rvalid === 1'b1 && !$isunknown(rid)) |->
    //               r_has_active_ar against arlen_by_id.
    // Why         : Catches unsolicited read beats or unknown RID values
    //               lacking an outstanding AR (ARM IHI 0022E A3.2.1).
    //--------------------------------------------------------------------------
    property p_rvalid_matches_active_ar;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (rvalid === 1'b1 && !$isunknown(rid)) |-> r_has_active_ar;
    endproperty
    sva_rvalid_matches_active_ar: assert property (p_rvalid_matches_active_ar)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : RVALID asserted for RID=0x%0x with no active matching AR", rid))

    //--------------------------------------------------------------------------
    // Assertion   : sva_early_w_len_match_axi4
    // What        : Verifies paired AXI4 AWLEN matches beat count buffered
    //               during earlier W-before-AW traffic.
    // How         : Checks (AXI4 && awvalid && awready && early_w_len_q.size()
    //               > 0) |-> (awlen == early_w_len_q[0]).
    // Why         : Catches AWLEN vs early-W beat-count mismatches in AXI4
    //               FIFO-ordered write data leading address.
    //--------------------------------------------------------------------------
    property p_early_w_len_match_axi4;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (protocol_version == axi_defines_pkg::AXI4 && awvalid === 1'b1 && awready === 1'b1 && (early_w_len_q.size() > 0)) |->
            (awlen == early_w_len_q[0]);
    endproperty
    sva_early_w_len_match_axi4: assert property (p_early_w_len_match_axi4)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : Early W burst beat count does not match paired AXI4 AWLEN=%0d", awlen))

    //--------------------------------------------------------------------------
    // Assertion   : sva_early_w_len_match_axi3
    // What        : Verifies paired AXI3 AWLEN matches early-W beat count
    //               buffered for matching AWID.
    // How         : Checks (AXI3 && awvalid && awready && early_w_axi3_pending)
    //               |-> early_w_axi3_len_eq against early_w_len_by_id[awid][0].
    // Why         : Catches per-ID length mismatches when AXI3 write beats
    //               arrive before their AW handshake.
    //--------------------------------------------------------------------------
    property p_early_w_len_match_axi3;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (protocol_version == axi_defines_pkg::AXI3 && awvalid === 1'b1 && awready === 1'b1 && early_w_axi3_pending) |->
            early_w_axi3_len_eq;
    endproperty
    sva_early_w_len_match_axi3: assert property (p_early_w_len_match_axi3)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : Early W burst beat count does not match paired AXI3 AWID=0x%0x AWLEN=%0d", awid, awlen))

    //--------------------------------------------------------------------------
    // Assertion   : sva_early_w_max_len_axi4
    // What        : Verifies buffered AXI4 W-before-AW beats before AW arrival
    //               never exceed 256 beats.
    // How         : Checks (AXI4 && wvalid === 1'b1 && !w_has_active_aw) |->
    //               (w_beat_cnt <= 255) at @(posedge clk).
    // Why         : Prevents runaway early-W bursts missing WLAST or
    //               overflowing maximum AXI4 burst length.
    //--------------------------------------------------------------------------
    property p_early_w_max_len_axi4;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (protocol_version == axi_defines_pkg::AXI4 && wvalid === 1'b1 && !w_has_active_aw) |-> (w_beat_cnt <= 255);
    endproperty
    sva_early_w_max_len_axi4: assert property (p_early_w_max_len_axi4)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AXI4 early W-before-AW burst exceeds 256 beats (w_beat_cnt=%0d)", w_beat_cnt))

    //--------------------------------------------------------------------------
    // Assertion   : sva_early_w_strb_legal_axi4
    // What        : Verifies WSTRB masks saved during AXI4 early W-before-AW
    //               satisfy AWADDR/AWSIZE/AWBURST on AW arrival.
    // How         : Checks (AXI4 && awvalid && awready && buffered early W
    //               exists) |-> early_w_axi4_strb_ok via combinational loop.
    // Why         : Enforces narrow/unaligned WSTRB legality retroactively even
    //               when W precedes AW.
    //--------------------------------------------------------------------------
    property p_early_w_strb_legal_axi4;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (protocol_version == axi_defines_pkg::AXI4 && awvalid === 1'b1 && awready === 1'b1 &&
         ((early_w_len_q.size() > 0) || (awlen_q.size() == 0 && early_w_inprog_strb_q.size() > 0))) |->
            early_w_axi4_strb_ok;
    endproperty
    sva_early_w_strb_legal_axi4: assert property (p_early_w_strb_legal_axi4)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : Early W-before-AW WSTRB violated legal narrow/unaligned lanes for AWADDR=0x%0h AWSIZE=%0d", awaddr, awsize))

    //--------------------------------------------------------------------------
    // Assertion   : sva_aw_stall_watchdog
    // What        : Verifies AW channel backpressure (AWVALID && !AWREADY) does
    //               not exceed max_wait_cycles.
    // How         : Checks (awvalid && !awready) |-> (aw_stall_cnt <
    //               max_wait_cycles), gated by enable_watchdog && reset_n &&
    //               has_checks.
    // Why         : Detects hung slave AWREADY logic promptly instead of
    //               waiting until global UVM timeout.
    //--------------------------------------------------------------------------
    property p_aw_stall_watchdog;
        @(posedge clk) disable iff (!reset_n || !has_checks || !enable_watchdog)
        (awvalid && !awready) |-> (aw_stall_cnt < max_wait_cycles);
    endproperty
    sva_aw_stall_watchdog: assert property (p_aw_stall_watchdog)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AW channel stalled (AWVALID && !AWREADY) for >= %0d cycles", max_wait_cycles))

    //--------------------------------------------------------------------------
    // Assertion   : sva_w_stall_watchdog
    // What        : Verifies W channel backpressure (WVALID && !WREADY) does
    //               not exceed max_wait_cycles.
    // How         : Checks (wvalid && !wready) |-> (w_stall_cnt <
    //               max_wait_cycles), gated by enable_watchdog && reset_n &&
    //               has_checks.
    // Why         : Detects stalled slave WREADY absorption promptly under
    //               deadlock conditions.
    //--------------------------------------------------------------------------
    property p_w_stall_watchdog;
        @(posedge clk) disable iff (!reset_n || !has_checks || !enable_watchdog)
        (wvalid && !wready) |-> (w_stall_cnt < max_wait_cycles);
    endproperty
    sva_w_stall_watchdog: assert property (p_w_stall_watchdog)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : W channel stalled (WVALID && !WREADY) for >= %0d cycles", max_wait_cycles))

    //--------------------------------------------------------------------------
    // Assertion   : sva_b_stall_watchdog
    // What        : Verifies B channel backpressure (BVALID && !BREADY) does
    //               not exceed max_wait_cycles.
    // How         : Checks (bvalid && !bready) |-> (b_stall_cnt <
    //               max_wait_cycles), gated by enable_watchdog && reset_n &&
    //               has_checks.
    // Why         : Detects stalled master BREADY acceptance promptly without
    //               waiting for phase timeout.
    //--------------------------------------------------------------------------
    property p_b_stall_watchdog;
        @(posedge clk) disable iff (!reset_n || !has_checks || !enable_watchdog)
        (bvalid && !bready) |-> (b_stall_cnt < max_wait_cycles);
    endproperty
    sva_b_stall_watchdog: assert property (p_b_stall_watchdog)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : B channel stalled (BVALID && !BREADY) for >= %0d cycles", max_wait_cycles))

    //--------------------------------------------------------------------------
    // Assertion   : sva_ar_stall_watchdog
    // What        : Verifies AR channel backpressure (ARVALID && !ARREADY) does
    //               not exceed max_wait_cycles.
    // How         : Checks (arvalid && !arready) |-> (ar_stall_cnt <
    //               max_wait_cycles), gated by enable_watchdog && reset_n &&
    //               has_checks.
    // Why         : Detects hung slave ARREADY acceptance promptly during read
    //               address phases.
    //--------------------------------------------------------------------------
    property p_ar_stall_watchdog;
        @(posedge clk) disable iff (!reset_n || !has_checks || !enable_watchdog)
        (arvalid && !arready) |-> (ar_stall_cnt < max_wait_cycles);
    endproperty
    sva_ar_stall_watchdog: assert property (p_ar_stall_watchdog)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : AR channel stalled (ARVALID && !ARREADY) for >= %0d cycles", max_wait_cycles))

    //--------------------------------------------------------------------------
    // Assertion   : sva_r_stall_watchdog
    // What        : Verifies R channel backpressure (RVALID && !RREADY) does
    //               not exceed max_wait_cycles.
    // How         : Checks (rvalid && !rready) |-> (r_stall_cnt <
    //               max_wait_cycles), gated by enable_watchdog && reset_n &&
    //               has_checks.
    // Why         : Detects hung master RREADY backpressure promptly before
    //               global simulation timeout.
    //--------------------------------------------------------------------------
    property p_r_stall_watchdog;
        @(posedge clk) disable iff (!reset_n || !has_checks || !enable_watchdog)
        (rvalid && !rready) |-> (r_stall_cnt < max_wait_cycles);
    endproperty
    sva_r_stall_watchdog: assert property (p_r_stall_watchdog)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : R channel stalled (RVALID && !RREADY) for >= %0d cycles", max_wait_cycles))

`ifndef VIP_STRICT_IDLE
`else
    // Optional Strict Zero-Idle Assertions (+define+VIP_STRICT_IDLE)
    //--------------------------------------------------------------------------
    // Assertion   : sva_strict_rst_all_zero
    // What        : Verifies all READY signals and all five channel payloads
    //               stay 0 during settled reset under VIP_STRICT_IDLE.
    // How         : Checks (first_clk_seen && !reset_n && rst_low_cycles >= 1)
    //               |-> ({readies} === 5'b0 && all payloads === '0).
    // Why         : Supports strict zero-bus reset audits when
    //               +define+VIP_STRICT_IDLE is enabled for deterministic
    //               RTL/VIP integration.
    //--------------------------------------------------------------------------
    property p_strict_rst_all_zero;
        @(posedge clk) disable iff (!has_checks)
        (first_clk_seen && !reset_n && (rst_low_cycles >= 1)) |->
            ({awready, wready, arready, bready, rready} === 5'b00000 &&
             awid === '0 && awaddr === '0 && awlen === '0 && awsize === '0 && awburst === '0 &&
             wid === '0 && wdata === '0 && wstrb === '0 && wlast === 1'b0 &&
             bid === '0 && bresp === '0 &&
             arid === '0 && araddr === '0 && arlen === '0 && arsize === '0 && arburst === '0 &&
             rid === '0 && rdata === '0 && rresp === '0 && rlast === 1'b0);
    endproperty
    sva_strict_rst_all_zero: assert property (p_strict_rst_all_zero)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : VIP_STRICT_IDLE non-zero bus/ready detected during settled reset"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_strict_idle_aw_zero
    // What        : Verifies AW payload signals stay strictly zero while
    //               AWVALID is LOW under VIP_STRICT_IDLE.
    // How         : Checks (!awvalid) |-> (awid === '0 && awaddr === '0 &&
    //               awlen === '0 && awsize === '0 && awburst === '0).
    // Why         : Confirms strict bus-park-to-zero hygiene on idle AW wires
    //               when compiled with +define+VIP_STRICT_IDLE.
    //--------------------------------------------------------------------------
    property p_strict_idle_aw_zero;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (!awvalid) |-> (awid === '0 && awaddr === '0 && awlen === '0 && awsize === '0 && awburst === '0);
    endproperty
    sva_strict_idle_aw_zero: assert property (p_strict_idle_aw_zero)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : VIP_STRICT_IDLE non-zero AW payload while !AWVALID"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_strict_idle_w_zero
    // What        : Verifies W payload signals stay strictly zero while WVALID
    //               is LOW under VIP_STRICT_IDLE.
    // How         : Checks (!wvalid) |-> (wid === '0 && wdata === '0 && wstrb
    //               === '0 && wlast === 1'b0).
    // Why         : Confirms strict bus-park-to-zero hygiene on idle W wires
    //               when compiled with +define+VIP_STRICT_IDLE.
    //--------------------------------------------------------------------------
    property p_strict_idle_w_zero;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (!wvalid) |-> (wid === '0 && wdata === '0 && wstrb === '0 && wlast === 1'b0);
    endproperty
    sva_strict_idle_w_zero: assert property (p_strict_idle_w_zero)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : VIP_STRICT_IDLE non-zero W payload while !WVALID"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_strict_idle_b_zero
    // What        : Verifies B payload signals (BID, BRESP) stay strictly zero
    //               while BVALID is LOW under VIP_STRICT_IDLE.
    // How         : Checks (!bvalid) |-> (bid === '0 && bresp === '0) under
    //               reset_n && has_checks.
    // Why         : Confirms strict bus-park-to-zero hygiene on idle B wires
    //               when compiled with +define+VIP_STRICT_IDLE.
    //--------------------------------------------------------------------------
    property p_strict_idle_b_zero;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (!bvalid) |-> (bid === '0 && bresp === '0);
    endproperty
    sva_strict_idle_b_zero: assert property (p_strict_idle_b_zero)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : VIP_STRICT_IDLE non-zero B payload while !BVALID"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_strict_idle_ar_zero
    // What        : Verifies AR payload signals stay strictly zero while
    //               ARVALID is LOW under VIP_STRICT_IDLE.
    // How         : Checks (!arvalid) |-> (arid === '0 && araddr === '0 &&
    //               arlen === '0 && arsize === '0 && arburst === '0).
    // Why         : Confirms strict bus-park-to-zero hygiene on idle AR wires
    //               when compiled with +define+VIP_STRICT_IDLE.
    //--------------------------------------------------------------------------
    property p_strict_idle_ar_zero;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (!arvalid) |-> (arid === '0 && araddr === '0 && arlen === '0 && arsize === '0 && arburst === '0);
    endproperty
    sva_strict_idle_ar_zero: assert property (p_strict_idle_ar_zero)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : VIP_STRICT_IDLE non-zero AR payload while !ARVALID"))

    //--------------------------------------------------------------------------
    // Assertion   : sva_strict_idle_r_zero
    // What        : Verifies R payload signals stay strictly zero while RVALID
    //               is LOW under VIP_STRICT_IDLE.
    // How         : Checks (!rvalid) |-> (rid === '0 && rdata === '0 && rresp
    //               === '0 && rlast === 1'b0) under reset_n && has_checks.
    // Why         : Confirms strict bus-park-to-zero hygiene on idle R wires
    //               when compiled with +define+VIP_STRICT_IDLE.
    //--------------------------------------------------------------------------
    property p_strict_idle_r_zero;
        @(posedge clk) disable iff (!reset_n || !has_checks)
        (!rvalid) |-> (rid === '0 && rdata === '0 && rresp === '0 && rlast === 1'b0);
    endproperty
    sva_strict_idle_r_zero: assert property (p_strict_idle_r_zero)
        else `uvm_error("AXI_SVA_ERR", $sformatf("[%m] : VIP_STRICT_IDLE non-zero R payload while !RVALID"))
`endif

    //--------------------------------------------------------------------------
    // Check       : final pin-orphan drain check
    // What        : Verifies all 8 pin-level write/read/early-W/B tracking
    //               queues and maps are empty at simulation end.
    // How         : Runs inside SV final block when (has_checks &&
    //               check_no_orphans_at_end) and flags $error on non-zero
    //               sizes.
    // Why         : Catches leaked or half-completed AXI pin transactions even
    //               in tests running with scoreboard disabled.
    //--------------------------------------------------------------------------
    final begin
        if (has_checks && check_no_orphans_at_end) begin
            if (aw_seen_by_id.num() != 0 || awlen_q.size() != 0 || awlen_by_id.num() != 0 ||
                arlen_by_id.num() != 0 || early_w_len_q.size() != 0 || early_w_len_by_id.num() != 0 ||
                early_w_inprog_strb_q.size() != 0 || b_ready_by_id.num() != 0) begin
                $error("[%m] : End-of-simulation pin-level AXI orphans detected (aw_seen=%0d awlen_q=%0d awlen_id=%0d arlen=%0d early_w=%0d early_w_id=%0d inprog_w=%0d b_ready=%0d)",
                       aw_seen_by_id.num(), awlen_q.size(), awlen_by_id.num(),
                       arlen_by_id.num(), early_w_len_q.size(), early_w_len_by_id.num(),
                       early_w_inprog_strb_q.size(), b_ready_by_id.num());
            end
        end
    end

    // SVA Cover Property Directives (Pin Timing, Stall Backpressure, Interleaving & Reset Corners)
    //--------------------------------------------------------------------------
    // Cover       : cov_aw_stall
    // What        : Records AW channel backpressure (AWVALID=1 with AWREADY=0)
    //               outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (awvalid ===
    //               1'b1 && awready === 1'b0).
    // Why         : Confirms p_aw_handshake_stability was exercised
    //               non-vacuously under real slave stall pressure.
    //--------------------------------------------------------------------------
    cov_aw_stall: cover property (@(posedge clk) disable iff (!reset_n) (awvalid === 1'b1 && awready === 1'b0));

    //--------------------------------------------------------------------------
    // Cover       : cov_w_stall
    // What        : Records W channel backpressure (WVALID=1 with WREADY=0)
    //               outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (wvalid ===
    //               1'b1 && wready === 1'b0).
    // Why         : Confirms p_w_handshake_stability was exercised
    //               non-vacuously under real slave WREADY stalls.
    //--------------------------------------------------------------------------
    cov_w_stall:  cover property (@(posedge clk) disable iff (!reset_n) (wvalid  === 1'b1 && wready  === 1'b0));

    //--------------------------------------------------------------------------
    // Cover       : cov_b_stall
    // What        : Records B channel backpressure (BVALID=1 with BREADY=0)
    //               outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (bvalid ===
    //               1'b1 && bready === 1'b0).
    // Why         : Confirms p_b_handshake_stability was exercised
    //               non-vacuously under master BREADY stalls.
    //--------------------------------------------------------------------------
    cov_b_stall:  cover property (@(posedge clk) disable iff (!reset_n) (bvalid  === 1'b1 && bready  === 1'b0));

    //--------------------------------------------------------------------------
    // Cover       : cov_ar_stall
    // What        : Records AR channel backpressure (ARVALID=1 with ARREADY=0)
    //               outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (arvalid ===
    //               1'b1 && arready === 1'b0).
    // Why         : Confirms p_ar_handshake_stability was exercised
    //               non-vacuously under slave ARREADY stalls.
    //--------------------------------------------------------------------------
    cov_ar_stall: cover property (@(posedge clk) disable iff (!reset_n) (arvalid === 1'b1 && arready === 1'b0));

    //--------------------------------------------------------------------------
    // Cover       : cov_r_stall
    // What        : Records R channel backpressure (RVALID=1 with RREADY=0)
    //               outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (rvalid ===
    //               1'b1 && rready === 1'b0).
    // Why         : Confirms p_r_handshake_stability was exercised
    //               non-vacuously under master RREADY stalls.
    //--------------------------------------------------------------------------
    cov_r_stall:  cover property (@(posedge clk) disable iff (!reset_n) (rvalid  === 1'b1 && rready  === 1'b0));

    //--------------------------------------------------------------------------
    // Cover       : cov_aw_hs
    // What        : Records successful AW channel handshake (AWVALID &&
    //               AWREADY) outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (awvalid ===
    //               1'b1 && awready === 1'b1).
    // Why         : Proves write address transfer activity occurred cleanly
    //               across SVA assertions.
    //--------------------------------------------------------------------------
    cov_aw_hs: cover property (@(posedge clk) disable iff (!reset_n) (awvalid === 1'b1 && awready === 1'b1));

    //--------------------------------------------------------------------------
    // Cover       : cov_w_hs
    // What        : Records successful W channel beat handshake (WVALID &&
    //               WREADY) outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (wvalid ===
    //               1'b1 && wready === 1'b1).
    // Why         : Proves write data beat transfer activity occurred cleanly
    //               across W/WSTRB assertions.
    //--------------------------------------------------------------------------
    cov_w_hs:  cover property (@(posedge clk) disable iff (!reset_n) (wvalid  === 1'b1 && wready  === 1'b1));

    //--------------------------------------------------------------------------
    // Cover       : cov_b_hs
    // What        : Records successful B channel response handshake (BVALID &&
    //               BREADY) outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (bvalid ===
    //               1'b1 && bready === 1'b1).
    // Why         : Proves write completion handshake activity occurred cleanly
    //               across BID/BVALID checks.
    //--------------------------------------------------------------------------
    cov_b_hs:  cover property (@(posedge clk) disable iff (!reset_n) (bvalid  === 1'b1 && bready  === 1'b1));

    //--------------------------------------------------------------------------
    // Cover       : cov_ar_hs
    // What        : Records successful AR channel handshake (ARVALID &&
    //               ARREADY) outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (arvalid ===
    //               1'b1 && arready === 1'b1).
    // Why         : Proves read address transfer activity occurred cleanly
    //               across AR/burst assertions.
    //--------------------------------------------------------------------------
    cov_ar_hs: cover property (@(posedge clk) disable iff (!reset_n) (arvalid === 1'b1 && arready === 1'b1));

    //--------------------------------------------------------------------------
    // Cover       : cov_r_hs
    // What        : Records successful R channel beat handshake (RVALID &&
    //               RREADY) outside reset.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (rvalid ===
    //               1'b1 && rready === 1'b1).
    // Why         : Proves read data beat transfer activity occurred cleanly
    //               across RLAST/RID checks.
    //--------------------------------------------------------------------------
    cov_r_hs:  cover property (@(posedge clk) disable iff (!reset_n) (rvalid  === 1'b1 && rready  === 1'b1));

    //--------------------------------------------------------------------------
    // Cover       : cov_b2b_aw
    // What        : Records consecutive back-to-back AW handshakes on adjacent
    //               clock cycles.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (awvalid &&
    //               awready) ##1 (awvalid && awready).
    // Why         : Verifies zero-bubble single-cycle throughput acceptance on
    //               write address channel.
    //--------------------------------------------------------------------------
    cov_b2b_aw: cover property (@(posedge clk) disable iff (!reset_n) (awvalid && awready) ##1 (awvalid && awready));

    //--------------------------------------------------------------------------
    // Cover       : cov_b2b_w
    // What        : Records consecutive back-to-back W handshakes on adjacent
    //               clock cycles.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (wvalid &&
    //               wready) ##1 (wvalid && wready).
    // Why         : Verifies zero-bubble continuous write data streaming across
    //               beat boundaries.
    //--------------------------------------------------------------------------
    cov_b2b_w:  cover property (@(posedge clk) disable iff (!reset_n) (wvalid  && wready)  ##1 (wvalid  && wready));

    //--------------------------------------------------------------------------
    // Cover       : cov_b2b_ar
    // What        : Records consecutive back-to-back AR handshakes on adjacent
    //               clock cycles.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (arvalid &&
    //               arready) ##1 (arvalid && arready).
    // Why         : Verifies zero-bubble single-cycle throughput acceptance on
    //               read address channel.
    //--------------------------------------------------------------------------
    cov_b2b_ar: cover property (@(posedge clk) disable iff (!reset_n) (arvalid && arready) ##1 (arvalid && arready));

    //--------------------------------------------------------------------------
    // Cover       : cov_b2b_r
    // What        : Records consecutive back-to-back R handshakes on adjacent
    //               clock cycles.
    // How         : Covers @(posedge clk) disable iff (!reset_n) (rvalid &&
    //               rready) ##1 (rvalid && rready).
    // Why         : Verifies zero-bubble continuous read data streaming without
    //               inter-beat gaps.
    //--------------------------------------------------------------------------
    cov_b2b_r:  cover property (@(posedge clk) disable iff (!reset_n) (rvalid  && rready)  ##1 (rvalid  && rready));

    //--------------------------------------------------------------------------
    // Cover       : cov_early_w_axi4_pair
    // What        : Records AXI4 AW handshake pairing with previously buffered
    //               W-before-AW data.
    // How         : Covers (AXI4 && awvalid && awready && early_w_len_q.size()
    //               > 0) outside reset.
    // Why         : Confirms W-before-AW timing corner exercised AXI4 early-W
    //               length and strobe assertions.
    //--------------------------------------------------------------------------
    cov_early_w_axi4_pair: cover property (@(posedge clk) disable iff (!reset_n)
        (protocol_version == axi_defines_pkg::AXI4 && awvalid === 1'b1 && awready === 1'b1 && (early_w_len_q.size() > 0)));

    //--------------------------------------------------------------------------
    // Cover       : cov_early_w_axi3_pair
    // What        : Records AXI3 AW handshake pairing with previously buffered
    //               per-ID W-before-AW data.
    // How         : Covers (AXI3 && awvalid && awready && early_w_axi3_pending)
    //               outside reset.
    // Why         : Confirms W-before-AW timing corner exercised AXI3 per-WID
    //               length matching checks.
    //--------------------------------------------------------------------------
    cov_early_w_axi3_pair: cover property (@(posedge clk) disable iff (!reset_n)
        (protocol_version == axi_defines_pkg::AXI3 && awvalid === 1'b1 && awready === 1'b1 && early_w_axi3_pending));

    //--------------------------------------------------------------------------
    // Cover       : cov_axi3_wid_interleave
    // What        : Records AXI3 write beat interleaving where WID switches
    //               mid-burst before WLAST.
    // How         : Covers (AXI3 && w_hs && !wlast) ##1 (AXI3 && w_hs && wid
    //               !== $past(wid)) outside reset.
    // Why         : Confirms multi-ID AXI3 write data interleaving actually
    //               drove different WIDs on consecutive beats.
    //--------------------------------------------------------------------------
    cov_axi3_wid_interleave: cover property (@(posedge clk) disable iff (!reset_n)
        (protocol_version == axi_defines_pkg::AXI3 && wvalid === 1'b1 && wready === 1'b1 && !wlast) ##1
        (protocol_version == axi_defines_pkg::AXI3 && wvalid === 1'b1 && wready === 1'b1 && wid !== $past(wid)));

    //--------------------------------------------------------------------------
    // Cover       : cov_rid_interleave
    // What        : Records read beat interleaving where RID switches mid-burst
    //               before RLAST.
    // How         : Covers (r_hs && !rlast) ##1 (r_hs && rid !== $past(rid))
    //               outside reset.
    // Why         : Confirms multi-ID interleaved R data traffic exercised
    //               per-RID beat tracking.
    //--------------------------------------------------------------------------
    cov_rid_interleave: cover property (@(posedge clk) disable iff (!reset_n)
        (rvalid === 1'b1 && rready === 1'b1 && !rlast) ##1
        (rvalid === 1'b1 && rready === 1'b1 && rid !== $past(rid)));

    //--------------------------------------------------------------------------
    // Cover       : cov_rid_concurrent_ooo
    // What        : Records read data returning while multiple distinct read
    //               IDs remain concurrently pending.
    // How         : Covers (rvalid === 1'b1 && rready === 1'b1 &&
    //               arlen_by_id.num() > 1) outside reset.
    // Why         : Confirms concurrent out-of-order multi-ID read execution
    //               occurred at pin level.
    //--------------------------------------------------------------------------
    cov_rid_concurrent_ooo: cover property (@(posedge clk) disable iff (!reset_n)
        (rvalid === 1'b1 && rready === 1'b1 && arlen_by_id.num() > 1));

    //--------------------------------------------------------------------------
    // Cover       : cov_5ch_full_duplex
    // What        : Records simultaneous write (AW+W), read (AR), and response
    //               (B or R) channel activity.
    // How         : Covers (awvalid && wvalid && arvalid && (bvalid || rvalid))
    //               outside reset.
    // Why         : Confirms concurrent full-duplex AXI bus stress across
    //               independent channels.
    //--------------------------------------------------------------------------
    cov_5ch_full_duplex: cover property (@(posedge clk) disable iff (!reset_n)
        (awvalid && wvalid && arvalid && (bvalid || rvalid)));

    //--------------------------------------------------------------------------
    // Cover       : cov_all_5_valid_simultaneous
    // What        : Records all five AXI channel VALID signals asserted HIGH in
    //               the same clock cycle.
    // How         : Covers (awvalid && wvalid && bvalid && arvalid && rvalid)
    //               outside reset.
    // Why         : Confirms peak 5-channel simultaneous contention corner was
    //               hit during regression.
    //--------------------------------------------------------------------------
    cov_all_5_valid_simultaneous: cover property (@(posedge clk) disable iff (!reset_n)
        (awvalid && wvalid && bvalid && arvalid && rvalid));

    //--------------------------------------------------------------------------
    // Cover       : cov_reset_during_aw_stall
    // What        : Records mid-test reset assertion immediately following an
    //               AW stall cycle.
    // How         : Covers (first_clk_seen && initial_reset_done &&
    //               $fell(reset_n) && $past(awvalid && !awready)).
    // Why         : Confirms reset flush rules exercised live AW channel
    //               backpressure interruption.
    //--------------------------------------------------------------------------
    cov_reset_during_aw_stall: cover property (@(posedge clk)
        (first_clk_seen && initial_reset_done && $fell(reset_n) && $past(awvalid && !awready)));

    //--------------------------------------------------------------------------
    // Cover       : cov_reset_during_w_active
    // What        : Records mid-test reset assertion while write data beat
    //               transfer was active.
    // How         : Covers (first_clk_seen && initial_reset_done &&
    //               $fell(reset_n) && $past(wvalid)).
    // Why         : Confirms reset flush rules exercised active write data
    //               burst interruption.
    //--------------------------------------------------------------------------
    cov_reset_during_w_active: cover property (@(posedge clk)
        (first_clk_seen && initial_reset_done && $fell(reset_n) && $past(wvalid)));

    //--------------------------------------------------------------------------
    // Cover       : cov_reset_during_b_valid
    // What        : Records mid-test reset assertion while BVALID was asserted
    //               HIGH.
    // How         : Covers (first_clk_seen && initial_reset_done &&
    //               $fell(reset_n) && $past(bvalid)).
    // Why         : Confirms reset flush rules exercised in-flight write
    //               response clearing.
    //--------------------------------------------------------------------------
    cov_reset_during_b_valid: cover property (@(posedge clk)
        (first_clk_seen && initial_reset_done && $fell(reset_n) && $past(bvalid)));

    //--------------------------------------------------------------------------
    // Cover       : cov_reset_during_r_valid
    // What        : Records mid-test reset assertion while RVALID was asserted
    //               HIGH.
    // How         : Covers (first_clk_seen && initial_reset_done &&
    //               $fell(reset_n) && $past(rvalid)).
    // Why         : Confirms reset flush rules exercised active read burst
    //               interruption.
    //--------------------------------------------------------------------------
    cov_reset_during_r_valid: cover property (@(posedge clk)
        (first_clk_seen && initial_reset_done && $fell(reset_n) && $past(rvalid)));

    //--------------------------------------------------------------------------
    // Cover       : cov_checks_disabled_active_bus
    // What        : Records active VALID bus traffic while interface protocol
    //               checking is gated off (has_checks=0).
    // How         : Covers (!has_checks && (awvalid || wvalid || arvalid ||
    //               bvalid || rvalid)) outside reset.
    // Why         : Confirms negative/SVA-disable test modes cleanly ran active
    //               bus traffic with has_checks gating.
    //--------------------------------------------------------------------------
    cov_checks_disabled_active_bus: cover property (@(posedge clk) disable iff (!reset_n)
        (!has_checks && (awvalid || wvalid || arvalid || bvalid || rvalid)));

endinterface

`endif
