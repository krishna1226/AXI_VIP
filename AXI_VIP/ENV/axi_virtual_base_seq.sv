//------------------------------------------------------------------------------
// File        : axi_virtual_base_seq.sv
// Component   : axi_virtual_base_seq
// Package     : axi_env_pkg
// Role        : Virtual Base Sequence
// Author      : krishna.p
// Description : Base virtual sequence establishing typed p_sequencer handle
//               and boundary-safe multi-lane sub-sequence execution tasks.
//------------------------------------------------------------------------------

`ifndef AXI_VIRTUAL_BASE_SEQ_SV
`define AXI_VIRTUAL_BASE_SEQ_SV

class axi_virtual_base_seq extends uvm_sequence #(uvm_sequence_item);

    `uvm_object_utils(axi_virtual_base_seq)
    `uvm_declare_p_sequencer(axi_virtual_sequencer)

    function new(string name = "axi_virtual_base_seq");
        super.new(name);
    endfunction

    protected virtual function bit require_p_sequencer(string caller);
        if (p_sequencer == null) begin
            `uvm_fatal("VSEQ_NULL_SEQR", $sformatf("%s called with null p_sequencer", caller))
            return 1'b0;
        end
        return 1'b1;
    endfunction

    // Boundary-guarded master sequence execution on targeted lane
    virtual task start_master_seq(uvm_sequence_base seq, int unsigned lane = 0);
        if (!require_p_sequencer("start_master_seq")) return;
        if (lane >= p_sequencer.num_agents || p_sequencer.master_sqr[lane] == null) begin
            `uvm_error("VSEQ_INVALID_LANE", $sformatf("Invalid master lane %0d (configured agents: %0d)",
                                                      lane, p_sequencer.num_agents))
            return;
        end
        seq.start(p_sequencer.master_sqr[lane]);
    endtask

    // Helper checking whether RTL DUT passive-slave mode is active
    protected virtual function bit is_rtl_dut_mode();
        return (p_sequencer != null && p_sequencer.rtl_dut_mode);
    endfunction

    // Boundary-guarded slave sequence execution on targeted lane
    virtual task start_slave_seq(uvm_sequence_base seq, int unsigned lane = 0);
        if (!require_p_sequencer("start_slave_seq")) return;
        if (lane < p_sequencer.num_agents && p_sequencer.slave_sqr[lane] == null && is_rtl_dut_mode()) begin
            `uvm_info("VSEQ_RTL_PASSIVE", $sformatf(
                "Skipping slave sequence %s on lane %0d (RTL_DUT_MODE=1, slave is UVM_PASSIVE)",
                seq.get_name(), lane), UVM_HIGH)
            return;
        end
        if (lane >= p_sequencer.num_agents || p_sequencer.slave_sqr[lane] == null) begin
            `uvm_error("VSEQ_INVALID_LANE", $sformatf("Invalid slave lane %0d (configured agents: %0d)",
                                                      lane, p_sequencer.num_agents))
            return;
        end
        seq.start(p_sequencer.slave_sqr[lane]);
    endtask

    // Drives all master-side AXI interface pins to quiet idle defaults
    protected virtual task drive_master_bus_idle(axi_master_vif_t m_vif);
        if (m_vif == null) return;
        m_vif.drv_cb.awid    <= '0;
        m_vif.drv_cb.awaddr  <= '0;
        m_vif.drv_cb.awlen   <= '0;
        m_vif.drv_cb.awsize  <= '0;
        m_vif.drv_cb.awburst <= '0;
        m_vif.drv_cb.awvalid <= 1'b0;
        m_vif.drv_cb.wid     <= '0;
        m_vif.drv_cb.wdata   <= '0;
        m_vif.drv_cb.wstrb   <= '0;
        m_vif.drv_cb.wlast   <= 1'b0;
        m_vif.drv_cb.wvalid  <= 1'b0;
        m_vif.drv_cb.bready  <= 1'b0;
        m_vif.drv_cb.arid    <= '0;
        m_vif.drv_cb.araddr  <= '0;
        m_vif.drv_cb.arlen   <= '0;
        m_vif.drv_cb.arsize  <= '0;
        m_vif.drv_cb.arburst <= '0;
        m_vif.drv_cb.arvalid <= 1'b0;
        m_vif.drv_cb.rready  <= 1'b0;
    endtask

    // Drives all slave-side AXI interface pins to quiet idle defaults
    protected virtual task drive_slave_bus_idle(axi_slave_vif_t s_vif);
        if (s_vif == null) return;
        s_vif.drv_cb.awready <= 1'b0;
        s_vif.drv_cb.wready  <= 1'b0;
        s_vif.drv_cb.bid     <= '0;
        s_vif.drv_cb.bresp   <= 2'b00;
        s_vif.drv_cb.bvalid  <= 1'b0;
        s_vif.drv_cb.arready <= 1'b0;
        s_vif.drv_cb.rid     <= '0;
        s_vif.drv_cb.rdata   <= '0;
        s_vif.drv_cb.rresp   <= 2'b00;
        s_vif.drv_cb.rlast   <= 1'b0;
        s_vif.drv_cb.rvalid  <= 1'b0;
    endtask

    protected virtual task drive_bus_idle(axi_master_vif_t m_vif, axi_slave_vif_t s_vif);
        drive_master_bus_idle(m_vif);
        drive_slave_bus_idle(s_vif);
    endtask

    // Autonomous background slave responders on all active lanes
    virtual task start_all_slaves();
        if (!require_p_sequencer("start_all_slaves")) return;
        for (int unsigned i = 0; i < p_sequencer.num_agents; i++) begin
            if (p_sequencer.slave_sqr[i] != null) begin
                automatic int unsigned lane_idx = i;
                fork
                    begin
                        axi_slave_base_seq_t s_seq = axi_slave_base_seq_t::type_id::create($sformatf("s_seq_lane_%0d", lane_idx));
                        void'(s_seq.randomize());
                        s_seq.start(p_sequencer.slave_sqr[lane_idx]);
                    end
                join_none
            end
        end
    endtask

endclass

`endif
