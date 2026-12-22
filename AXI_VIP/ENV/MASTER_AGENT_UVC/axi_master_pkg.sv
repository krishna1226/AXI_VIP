//------------------------------------------------------------------------------
// File        : axi_master_pkg.sv
// Package     : axi_master_pkg
// Role        : Consolidated Master Package (Agent + UVC)
// Author      : krishna.p
// Description : Single consolidated package defining Master agent components,
//               typed sequence items, sequences, UVC config, and UVC environment wrapper.
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_PKG_SV
`define AXI_MASTER_PKG_SV

`include "uvm_macros.svh"
`include "axi_defines.svh"

package axi_master_pkg;
    import uvm_pkg::*;
    import axi_defines_pkg::*;

    // Protocol parameter defaults linked to centralized defines
    localparam int unsigned DEFAULT_ADDR_WIDTH = AXI_ADDR_WIDTH;
    localparam int unsigned DEFAULT_DATA_WIDTH = AXI_DATA_WIDTH;
    localparam int unsigned DEFAULT_STRB_WIDTH = AXI_STRB_WIDTH;
    localparam int unsigned DEFAULT_ID_WIDTH   = AXI_ID_WIDTH;

    // Default virtual interface typedef
    typedef virtual axi_master_if#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH) axi_master_vif_t;

    // Master Agent Components
    `include "axi_master_agent_config.sv"
    `include "axi_master_item_base.sv"
    `include "axi_master_sequencer.sv"
    `include "axi_master_driver.sv"
    `include "axi_master_monitor.sv"
    `include "axi_master_coverage.sv"
    `include "axi_master_agent.sv"
    `include "axi_master_base_seq.sv"


    // Default component and object typedefs
    typedef axi_master_agent_config#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)  axi_master_agent_config_t;
    typedef axi_master_item_base#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)     axi_master_item_base_t;
    typedef axi_master_sequencer#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)     axi_master_sequencer_t;
    typedef axi_master_driver#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)        axi_master_driver_t;
    typedef axi_master_monitor#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)       axi_master_monitor_t;
    typedef axi_master_coverage#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)      axi_master_coverage_t;
    typedef axi_master_agent#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)         axi_master_agent_t;
    typedef axi_master_base_seq#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)      axi_master_base_seq_t;

    // Master UVC Components
    `include "axi_master_uvc.sv"

endpackage

`endif
