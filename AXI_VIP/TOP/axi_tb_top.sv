//------------------------------------------------------------------------------
// File        : axi_tb_top.sv
// Component   : axi_tb_top
// Package     : Top Level Testbench
// Author      : krishna.p
// Description : Top-level testbench module generating clock, reset,
//               and connecting Master and Slave interfaces pin-to-pin
//               across all lanes via generate loop.
//------------------------------------------------------------------------------

`timescale 1ns/1ps

`include "uvm_macros.svh"
`include "axi_defines.svh"

module axi_tb_top #(
    parameter int unsigned NUM_AGENTS = axi_defines_pkg::AXI_MAX_AGENTS
) ();

    import uvm_pkg::*;
    import axi_defines_pkg::*;
    import axi_test_pkg::*;

    // System clock and probe reset net
    logic clk;
    wire  reset_n = gen_axi_lane[0].master_if.reset_n;

    // Clock generator synchronized to resolved runtime half-period at t=0
    initial begin
        clk = 1'b0;
        if (!tb_timing_ready) @(tb_timing_ready_ev);
        forever #(rt_clk_half_period) clk = ~clk;
    end

    // MULTI-AGENT PHYSICAL INTERFACES & CHANNEL PIN INTERCONNECT GENERATE LOOP
    genvar i;
    generate
        for (i = 0; i < NUM_AGENTS; i++) begin : gen_axi_lane

            // Startup reset synchronized to clock cycles and falling clock edge
            initial begin
                master_if.reset_n = 1'b0;
                if (!tb_timing_ready) @(tb_timing_ready_ev);
                `uvm_info("TB_TOP", $sformatf("Lane %0d initial reset asserted (reset_n=0 for %0d cycles)", i, rt_reset_cycles), UVM_LOW)
                repeat (rt_reset_cycles) @(posedge clk);
                @(negedge clk);
                master_if.reset_n = 1'b1;
                `uvm_info("TB_TOP", $sformatf("Lane %0d initial reset released (reset_n=1)", i), UVM_LOW)
            end

            // Master and Slave physical interfaces for lane i
            axi_master_if #(
                .ADDR_WIDTH(AXI_ADDR_WIDTH),
                .DATA_WIDTH(AXI_DATA_WIDTH),
                .ID_WIDTH(AXI_ID_WIDTH)
            ) master_if (
                .clk(clk)
            );

            axi_slave_if #(
                .ADDR_WIDTH(AXI_ADDR_WIDTH),
                .DATA_WIDTH(AXI_DATA_WIDTH),
                .ID_WIDTH(AXI_ID_WIDTH)
            ) slave_if (
                .clk(clk),
                .reset_n(master_if.reset_n)
            );

            // CHANNEL-BY-CHANNEL POINT-TO-POINT PIN INTERCONNECT
            // Write Address Channel (AW)
            assign slave_if.awid     = master_if.awid;
            assign slave_if.awaddr   = master_if.awaddr;
            assign slave_if.awlen    = master_if.awlen;
            assign slave_if.awsize   = master_if.awsize;
            assign slave_if.awburst  = master_if.awburst;
            assign slave_if.awvalid  = master_if.awvalid;
            assign master_if.awready = slave_if.awready;

            // Write Data Channel (W)
            assign slave_if.wid      = master_if.wid;     // AXI3 support
            assign slave_if.wdata    = master_if.wdata;
            assign slave_if.wstrb    = master_if.wstrb;
            assign slave_if.wlast    = master_if.wlast;
            assign slave_if.wvalid   = master_if.wvalid;
            assign master_if.wready  = slave_if.wready;

            // Write Response Channel (B)
            assign master_if.bid     = slave_if.bid;
            assign master_if.bresp   = slave_if.bresp;
            assign master_if.bvalid  = slave_if.bvalid;
            assign slave_if.bready   = master_if.bready;

            // Read Address Channel (AR)
            assign slave_if.arid     = master_if.arid;
            assign slave_if.araddr   = master_if.araddr;
            assign slave_if.arlen    = master_if.arlen;
            assign slave_if.arsize   = master_if.arsize;
            assign slave_if.arburst  = master_if.arburst;
            assign slave_if.arvalid  = master_if.arvalid;
            assign master_if.arready = slave_if.arready;

            // Read Data Channel (R)
            assign master_if.rid     = slave_if.rid;
            assign master_if.rdata   = slave_if.rdata;
            assign master_if.rresp   = slave_if.rresp;
            assign master_if.rlast   = slave_if.rlast;
            assign master_if.rvalid  = slave_if.rvalid;
            assign slave_if.rready   = master_if.rready;

            // Register virtual interfaces in uvm_config_db
            initial begin
                uvm_config_db#(virtual axi_master_if#(AXI_ADDR_WIDTH, AXI_DATA_WIDTH))::set(
                    null, $sformatf("*master_agent_%0d*", i), "vif", master_if
                );
                uvm_config_db#(virtual axi_slave_if#(AXI_ADDR_WIDTH, AXI_DATA_WIDTH))::set(
                    null, $sformatf("*slave_agent_%0d*", i), "vif", slave_if
                );
            end

        end
    endgenerate

    // UVM simulation / Run_test
    initial
        run_test();

endmodule
