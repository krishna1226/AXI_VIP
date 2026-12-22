//------------------------------------------------------------------------------
// File        : axi_multi_lane_passive_cfg_vseq.sv
// Component   : axi_multi_lane_passive_cfg_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: 4-Lane UVM_PASSIVE Configuration Coverage
// Author      : krishna.p
// Description : Holds all 4 UVM_PASSIVE master/slave lanes in clean idle state
//               so agent and environment report_phase coverage collectors sample
//               passive, sequential, checks_off, shallow FIFO, and fatal_mode bins.
//------------------------------------------------------------------------------

`ifndef AXI_MULTI_LANE_PASSIVE_CFG_VSEQ_SV
`define AXI_MULTI_LANE_PASSIVE_CFG_VSEQ_SV

class axi_multi_lane_passive_cfg_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_multi_lane_passive_cfg_vseq)

    axi_version_e    target_version = AXI4;
    axi_master_vif_t m_vifs[4];
    axi_slave_vif_t  s_vifs[4];

    function new(string name = "axi_multi_lane_passive_cfg_vseq");
        super.new(name);
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_multi_lane_passive_cfg_vseq
    // Description : Holds all 4 UVM_PASSIVE master/slave lanes in clean idle
    //               state so agent and environment report_phase coverage
    //               collectors sample passive, sequential, checks_off,
    //               shallow FIFO, and fatal_mode bins.
    // Knobs       : target_version=AXI4, m_vifs[4], s_vifs[4]
    //--------------------------------------------------------------------------
    virtual task body();
        for (int unsigned l = 0; l < 4; l++) begin
            if (m_vifs[l] == null || s_vifs[l] == null) begin
                `uvm_fatal("PASSIVE4_NOVIF", $sformatf("Missing passive VIF on lane %0d", l))
            end
            drive_bus_idle(m_vifs[l], s_vifs[l]);
        end

        for (int unsigned l = 0; l < 4; l++)
            @(m_vifs[l].drv_cb iff (m_vifs[l].reset_n === 1'b1));
        repeat (10) @(m_vifs[0].drv_cb);

        `uvm_info(get_name(), $sformatf(
            "4-Lane UVM_PASSIVE config closure idle complete (%s)", target_version.name()), UVM_LOW)
    endtask

endclass

`endif
