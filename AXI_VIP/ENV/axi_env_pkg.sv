//------------------------------------------------------------------------------
// File        : axi_env_pkg.sv
// Package     : axi_env_pkg
// Role        : Verification Environment Package
// Author      : krishna.p
// Description : Assembles environment configuration, virtual sequencers & sequences,
//               reference model, scoreboard, and top verification environment.
//------------------------------------------------------------------------------

`ifndef AXI_ENV_PKG_SV
`define AXI_ENV_PKG_SV

`include "uvm_macros.svh"
`include "axi_defines.svh"

package axi_env_pkg;
    
    import uvm_pkg::*;
    import axi_defines_pkg::*;
    import axi_master_pkg::*;
    import axi_slave_pkg::*;

    `include "axi_env_config.sv"
    `include "axi_lane_subscriber.sv"
    `include "axi_ref_model.sv"
    `include "axi_scoreboard.sv"
    `include "axi_virtual_sequencer.sv"
    `include "axi_virtual_base_seq.sv"
    `include "axi_env.sv"

endpackage

`endif
