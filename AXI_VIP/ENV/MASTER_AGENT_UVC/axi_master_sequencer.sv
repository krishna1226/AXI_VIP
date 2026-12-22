//------------------------------------------------------------------------------
// File        : axi_master_sequencer.sv
// Component   : axi_master_sequencer
// Package     : axi_master_pkg
// Role        : Master Component
// Author      : krishna.p
// Description : Transaction sequencer managing stimulus arbitration and reset cleanup
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_SEQUENCER_SV
`define AXI_MASTER_SEQUENCER_SV

class axi_master_sequencer #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_sequencer#(.REQ(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)));

    axi_master_agent_config#(ADDR_WIDTH, DATA_WIDTH) agent_config;

    `uvm_component_param_utils(axi_master_sequencer#(ADDR_WIDTH, DATA_WIDTH))

    // Constructor
    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

endclass

`endif
