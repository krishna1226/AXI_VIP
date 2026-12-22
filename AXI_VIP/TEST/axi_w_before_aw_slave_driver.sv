//------------------------------------------------------------------------------
// File        : axi_w_before_aw_slave_driver.sv
// Component   : axi_w_before_aw_slave_driver
// Package     : axi_test_pkg
// Role        : Testbench Slave Driver Override (W-Before-AW Stall Timing)
// Author      : krishna.p
// Description : Subclass of axi_slave_driver holding AWREADY deasserted for
//               aw_stall_len cycles after AWVALID asserts while keeping WREADY
//               asserted (0 delay), forcing W beats and WLAST to complete ahead
//               of AW handshakes and counting early-W monitor events.
//------------------------------------------------------------------------------

`ifndef AXI_W_BEFORE_AW_SLAVE_DRIVER_SV
`define AXI_W_BEFORE_AW_SLAVE_DRIVER_SV

class axi_w_before_aw_slave_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_component_param_utils(axi_w_before_aw_slave_driver#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned aw_stall_len      = 6;
    int unsigned aw_stall_cycles   = 0;
    int unsigned early_w_beats     = 0;
    int unsigned early_wlast_count = 0;

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function int unsigned hook_awready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        return aw_stall_len;
    endfunction

    virtual function int unsigned hook_wready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        return 0;
    endfunction

    virtual function int unsigned hook_arready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        return 0;
    endfunction

    // Stall AWREADY after AWVALID asserts so W channel completes beats/WLAST ahead of AW
    protected virtual task process_aw();
        forever begin
            int unsigned aw_d;
            if (vif.reset_n !== 1'b1) begin
                vif.drv_cb.awready <= 1'b0;
                @(vif.drv_cb iff (vif.reset_n === 1'b1));
                continue;
            end
            vif.drv_cb.awready <= 1'b0;
            @(vif.drv_cb iff ((vif.drv_cb.awvalid === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
            if (vif.reset_n !== 1'b1) continue;

            aw_d = hook_awready_delay();
            for (int unsigned d = 0; d < aw_d; d++) begin
                @(vif.drv_cb);
                if (vif.reset_n !== 1'b1) break;
            end
            if (vif.reset_n !== 1'b1) continue;

            vif.drv_cb.awready <= 1'b1;
            @(vif.drv_cb);
            vif.drv_cb.awready <= 1'b0;
        end
    endtask

    protected virtual task count_early_w_events();
        int unsigned aw_hs_cnt   = 0;
        int unsigned w_burst_idx = 0;

        if (vif == null) return;
        @(vif.mon_cb iff (vif.reset_n === 1'b1));
        forever begin
            bit aw_hs;
            bit w_hs;
            @(vif.mon_cb);
            if (vif.reset_n !== 1'b1) begin
                aw_hs_cnt   = 0;
                w_burst_idx = 0;
                continue;
            end
            aw_hs = (vif.mon_cb.awvalid === 1'b1 && vif.mon_cb.awready === 1'b1);
            w_hs  = (vif.mon_cb.wvalid  === 1'b1 && vif.mon_cb.wready  === 1'b1);

            if (vif.mon_cb.awvalid === 1'b1 && vif.mon_cb.awready === 1'b0)
                aw_stall_cycles++;

            if (w_hs && !aw_hs && (w_burst_idx >= aw_hs_cnt)) begin
                early_w_beats++;
                if (vif.mon_cb.wlast === 1'b1) early_wlast_count++;
            end else if (w_hs && aw_hs && (w_burst_idx > aw_hs_cnt)) begin
                early_w_beats++;
                if (vif.mon_cb.wlast === 1'b1) early_wlast_count++;
            end

            if (aw_hs) aw_hs_cnt++;
            if (w_hs && vif.mon_cb.wlast === 1'b1) w_burst_idx++;
        end
    endtask

    virtual task run_phase(uvm_phase phase);
        fork
            super.run_phase(phase);
            count_early_w_events();
        join
    endtask

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (aw_stall_cycles == 0 || early_w_beats == 0 || early_wlast_count < 8) begin
            `uvm_error("W_BEFORE_AW_ERR", $sformatf(
                "Insufficient W-before-AW activity observed: aw_stalls=%0d early_w_beats=%0d early_wlast=%0d",
                aw_stall_cycles, early_w_beats, early_wlast_count))
        end
    endfunction

    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("W_BEFORE_AW_REPORT", $sformatf(
            "Observed W-before-AW timing: aw_stall_cycles=%0d | early_w_beats=%0d | early_wlast_count=%0d",
            aw_stall_cycles, early_w_beats, early_wlast_count), UVM_LOW)
    endfunction

endclass

`endif
