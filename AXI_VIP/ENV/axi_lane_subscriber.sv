//------------------------------------------------------------------------------
// File        : axi_lane_subscriber.sv
// Component   : axi_lane_subscriber
// Package     : axi_env_pkg
// Role        : Parameterized Multi-Lane Analysis Subscriber
// Author      : krishna.p
// Description : Generic lightweight subscriber receiving analysis transactions
//               on a designated lane and forwarding them directly to the parent
//               component handler method without macro boilerplate.
//------------------------------------------------------------------------------

`ifndef AXI_LANE_SUBSCRIBER_SV
`define AXI_LANE_SUBSCRIBER_SV

class axi_lane_subscriber #(
    type T = uvm_sequence_item,
    type PARENT_T = uvm_component
) extends uvm_subscriber #(T);

    `uvm_component_param_utils(axi_lane_subscriber#(T, PARENT_T))

    int unsigned lane_id;
    bit          is_exp;
    PARENT_T     parent_comp;

    function new(string name = "axi_lane_subscriber", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!$cast(parent_comp, get_parent())) begin
            `uvm_fatal("SUB_CAST", $sformatf("Failed to cast parent of %s to expected parent type", get_full_name()))
        end
    endfunction

    virtual function void write(T t);
        parent_comp.handle_lane_trans(lane_id, is_exp, t);
    endfunction

endclass

`endif
