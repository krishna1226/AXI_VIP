//------------------------------------------------------------------------------
// File        : axi_backpressure_slave_driver.sv
// Component   : axi_backpressure_slave_driver
// Package     : axi_test_pkg
// Role        : Testbench Slave Driver Override (Ready Backpressure)
// Author      : krishna.p
// Description : Subclass of axi_slave_driver injecting randomized multi-cycle
//               wait states on AWREADY, WREADY, and ARREADY (FEAT_SLV_17) and
//               verifying physical VALID && !READY stall cycles on all 3 channels.
//------------------------------------------------------------------------------

`ifndef AXI_BACKPRESSURE_SLAVE_DRIVER_SV
`define AXI_BACKPRESSURE_SLAVE_DRIVER_SV

class axi_backpressure_slave_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_component_param_utils(axi_backpressure_slave_driver#(ADDR_WIDTH, DATA_WIDTH))

    // Physical channel stall counters (VALID == 1 && READY == 0)
    int unsigned aw_stall_cycles = 0;
    int unsigned w_stall_cycles  = 0;
    int unsigned ar_stall_cycles = 0;

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Randomized asymmetric backpressure hooks (gated by enable_drive_delays)
    virtual function int unsigned hook_awready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        if (agent_config != null && !agent_config.get_enable_drive_delays()) return 0;
        return $urandom_range(1, 5);
    endfunction

    virtual function int unsigned hook_wready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        if (agent_config != null && !agent_config.get_enable_drive_delays()) return 0;
        return $urandom_range(1, 3);
    endfunction

    virtual function int unsigned hook_arready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        if (agent_config != null && !agent_config.get_enable_drive_delays()) return 0;
        return $urandom_range(1, 5);
    endfunction

    // Samples physical interface signals to confirm genuine stall cycles occurred
    protected virtual task count_stall_cycles();
        if (vif == null) return;
        @(vif.mon_cb iff (vif.reset_n === 1'b1));
        forever begin
            @(vif.mon_cb iff (vif.reset_n === 1'b1));
            if (vif.mon_cb.awvalid === 1'b1 && vif.mon_cb.awready === 1'b0) aw_stall_cycles++;
            if (vif.mon_cb.wvalid  === 1'b1 && vif.mon_cb.wready  === 1'b0) w_stall_cycles++;
            if (vif.mon_cb.arvalid === 1'b1 && vif.mon_cb.arready === 1'b0) ar_stall_cycles++;
        end
    endtask

    virtual task run_phase(uvm_phase phase);
        fork
            super.run_phase(phase);
            count_stall_cycles();
        join
    endtask

    // Gate against false passes with zero stall cycles on any target channel
    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (aw_stall_cycles == 0 || w_stall_cycles == 0 || ar_stall_cycles == 0) begin
            `uvm_error("BP_NO_STALL", $sformatf(
                "Zero backpressure stalls observed on channel(s): AW=%0d W=%0d AR=%0d",
                aw_stall_cycles, w_stall_cycles, ar_stall_cycles))
        end
    endfunction

    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("BACKPRESSURE_REPORT", $sformatf(
            "Observed VALID && !READY stall cycles -> AW=%0d | W=%0d | AR=%0d",
            aw_stall_cycles, w_stall_cycles, ar_stall_cycles), UVM_LOW)
    endfunction

endclass

`endif
