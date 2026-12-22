//------------------------------------------------------------------------------
// File        : axi_reset_matrix_master_driver.sv
// Component   : axi_reset_matrix_master_driver
// Package     : axi_test_pkg
// Role        : Testbench Master Driver Override (Multi-Reset Matrix)
// Author      : krishna.p
// Description : Subclass of axi_master_driver supporting multiple consecutive
//               mid-test resets (rearmable across TRIGGER_CYCLES,
//               TRIGGER_PACKETS, and TRIGGER_TIME with cycle and realtime
//               durations) while keeping pins SVA-clean on reset assertion.
//------------------------------------------------------------------------------

`ifndef AXI_RESET_MATRIX_MASTER_DRIVER_SV
`define AXI_RESET_MATRIX_MASTER_DRIVER_SV

class axi_reset_matrix_master_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_master_driver#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_component_param_utils(axi_reset_matrix_master_driver#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned max_resets          = 3;
    int unsigned resets_executed     = 0;
    int unsigned in_flight_discards  = 0;
    int unsigned queued_preserved    = 0;
    bit          reset_arm_ready     = 1'b1;

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void arm_next_reset();
        reset_arm_ready = 1'b1;
    endfunction

    protected virtual function void discard_in_flight_transactions();
        int unsigned before_total = b_item_q.size() + r_item_q.size();
        int unsigned after_total;
        super.discard_in_flight_transactions();
        after_total = b_item_q.size() + r_item_q.size();
        if (before_total >= after_total)
            in_flight_discards += (before_total - after_total);
        queued_preserved += after_total;
    endfunction

    // Multi-reset capable thread supporting rearm() across all trigger/duration modes
    protected virtual task multi_mid_reset_thread();
        @(vif.drv_cb iff (vif.reset_n == 1'b1));

        for (int unsigned r = 0; r < max_resets; r++) begin
            @(vif.drv_cb iff (reset_arm_ready == 1'b1 && vif.reset_n == 1'b1));
            if (reset_cb == null) break;

            if (reset_cb.get_trigger_mode() == TRIGGER_TIME) begin
                #(reset_cb.get_effective_target_time());
                reset_cb.set_triggered();
            end else
                @(vif.drv_cb iff (reset_cb.get_is_triggered() == 1'b1));

            `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, pre_reset(this))
            @(vif.drv_cb);
            mid_reset_active = 1'b1;
            `uvm_info(get_name(), $sformatf("Mid-test reset #%0d asserted by master driver at %0t", r + 1, $realtime), UVM_LOW)
            drive_reset_values();
            vif.reset_n <= 1'b0;

            if (reset_cb.get_use_cycle_duration()) begin
                repeat (reset_cb.get_duration_cycles()) @(vif.drv_cb);
            end else begin
                #(reset_cb.get_effective_duration_time());
                @(vif.drv_cb);
            end

            vif.reset_n <= 1'b1;
            @(vif.drv_cb);
            mid_reset_active = 1'b0;
            reset_arm_ready = 1'b0;
            resets_executed++;
            `uvm_info(get_name(), $sformatf("Mid-test reset #%0d deasserted by master driver at %0t", r + 1, $realtime), UVM_LOW)
            `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, post_reset(this))
        end
    endtask

    // Mirrors axi_master_driver::run_phase but replaces single-shot mid_reset_thread with multi_mid_reset_thread
    virtual task run_phase(uvm_phase phase);
        drive_reset_values();
        @(vif.drv_cb iff (vif.reset_n == 1'b1));
        @(vif.drv_cb);
        `uvm_info(get_name(), $sformatf("Observed initial reset release (vif.reset_n==1) at %0t", $realtime), UVM_LOW)

        fork
            drive_transactions();
            process_aw();
            process_w();
            process_b();
            process_ar();
            process_r();

            begin : reset_watcher
                forever begin
                    @(vif.drv_cb iff (vif.reset_n == 1'b0));
                    `uvm_info(get_name(), $sformatf("Observed reset assertion (vif.reset_n==0) at %0t, resetting master pins", $realtime), UVM_LOW)
                    drive_reset_values();
                    discard_in_flight_transactions();

                    @(vif.drv_cb iff (vif.reset_n == 1'b1));
                    @(vif.drv_cb);
                    `uvm_info(get_name(), $sformatf("Observed reset release (vif.reset_n==1) at %0t, resuming held queue transactions", $realtime), UVM_LOW)
                end
            end

            multi_mid_reset_thread();
        join
    endtask

endclass

`endif
