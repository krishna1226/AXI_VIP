//------------------------------------------------------------------------------
// File        : axi_virtual_sequencer.sv
// Component   : axi_virtual_sequencer
// Package     : axi_env_pkg
// Role        : Virtual Sequencer
// Author      : krishna.p
// Description : Centralized virtual sequencer aggregating master and slave
//               sub-sequencer handles across all active VIP agents.
//------------------------------------------------------------------------------

`ifndef AXI_VIRTUAL_SEQUENCER_SV
`define AXI_VIRTUAL_SEQUENCER_SV

class axi_virtual_sequencer extends uvm_sequencer #(uvm_sequence_item);

    `uvm_component_utils(axi_virtual_sequencer)

    // Sub-sequencer arrays dimensioned to compile-time capacity
    axi_master_sequencer_t master_sqr[AXI_MAX_AGENTS];
    axi_slave_sequencer_t  slave_sqr[AXI_MAX_AGENTS];

    // Number of active agents configured at elaboration
    int unsigned num_agents   = 1;
    bit          rtl_dut_mode = 1'b0;

    function new(string name = "axi_virtual_sequencer", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        for (int unsigned i = 0; i < AXI_MAX_AGENTS; i++) begin
            master_sqr[i] = null;
            slave_sqr[i]  = null;
        end
    endfunction

endclass

`endif
