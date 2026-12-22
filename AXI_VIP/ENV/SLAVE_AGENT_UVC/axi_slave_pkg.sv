//------------------------------------------------------------------------------
// File        : axi_slave_pkg.sv
// Package     : axi_slave_pkg
// Role        : Consolidated Slave Package (Agent + UVC)
// Author      : krishna.p
// Description : Single consolidated package defining Slave agent components,
//               storage model, sequences, UVC config, and UVC environment wrapper.
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_PKG_SV
`define AXI_SLAVE_PKG_SV

`include "uvm_macros.svh"
`include "axi_defines.svh"

package axi_slave_pkg;
    import uvm_pkg::*;
    import axi_defines_pkg::*;

    // Protocol parameter defaults linked to centralized defines
    localparam int unsigned DEFAULT_ADDR_WIDTH = AXI_ADDR_WIDTH;
    localparam int unsigned DEFAULT_DATA_WIDTH = AXI_DATA_WIDTH;
    localparam int unsigned DEFAULT_STRB_WIDTH = AXI_STRB_WIDTH;
    localparam int unsigned DEFAULT_ID_WIDTH   = AXI_ID_WIDTH;

    // Default virtual interface typedef
    typedef virtual axi_slave_if#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH) axi_slave_vif_t;

    // Slave Agent Components
    `include "axi_slave_agent_config.sv"
    `include "axi_slave_item_base.sv"
    `include "axi_slave_storage.sv"
    `include "axi_slave_sequencer.sv"
    `include "axi_slave_driver.sv"
    `include "axi_slave_monitor.sv"
    `include "axi_slave_coverage.sv"
    `include "axi_slave_base_seq.sv"
    `include "axi_slave_agent.sv"


    // Default component and object typedefs
    typedef axi_slave_agent_config#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)  axi_slave_agent_config_t;
    typedef axi_slave_item_base#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)     axi_slave_item_base_t;
    typedef axi_slave_storage#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)       axi_slave_storage_t;
    typedef axi_slave_sequencer#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)     axi_slave_sequencer_t;
    typedef axi_slave_driver#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)        axi_slave_driver_t;
    typedef axi_slave_monitor#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)       axi_slave_monitor_t;
    typedef axi_slave_coverage#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)      axi_slave_coverage_t;
    typedef axi_slave_agent#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)         axi_slave_agent_t;
    typedef axi_slave_base_seq#(DEFAULT_ADDR_WIDTH, DEFAULT_DATA_WIDTH)      axi_slave_base_seq_t;

    // Slave UVC Components
    `include "axi_slave_uvc.sv"

endpackage

`endif
