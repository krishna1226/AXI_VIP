//------------------------------------------------------------------------------
// File        : axi_reset_cb.sv
// Component   : axi_reset_cb
// Package     : axi_defines_pkg
// Role        : Unified Reset Callback & Synchronization Coordinator
// Author      : krishna.p
// Description : Single unified callback class supporting Master and Slave UVCs,
//               providing trigger modes for cycle counts, specific simulation
//               time, and packet counts, with active VIF driving and lifecycle hooks.
//------------------------------------------------------------------------------

`ifndef AXI_RESET_CB_SV
`define AXI_RESET_CB_SV

typedef enum int {
    TRIGGER_CYCLES  = 0,
    TRIGGER_TIME    = 1,
    TRIGGER_PACKETS = 2
} axi_reset_trigger_mode_e;

class axi_reset_cb extends uvm_callback;

    `uvm_object_utils(axi_reset_cb)

    // Configuration Knobs
    protected axi_reset_trigger_mode_e trigger_mode           = TRIGGER_CYCLES;
    protected int unsigned             target_cycles          = 100;
    protected realtime                 target_time            = 500ns;
    protected int unsigned             target_packets         = 10;
    protected int unsigned             reset_duration_cycles  = 5;
    protected realtime                 reset_duration_time    = 20ns;
    protected bit                      use_cycle_duration     = 1'b1;
    protected bit                      scale_time_with_clock  = 1'b1;
    protected bit                      active_drive_enabled   = 1'b1;

    // Inter-transfer Delay Knobs
    protected int unsigned             pre_drive_delay        = 0;
    protected int unsigned             post_drive_delay       = 0;

    // Virtual Interface Handles
    protected virtual axi_master_if master_vif;
    protected virtual axi_slave_if  slave_vif;

    // Internal State
    protected int unsigned             cycle_count            = 0;
    protected int unsigned             packet_count           = 0;
    protected bit                      is_triggered           = 1'b0;
    protected bit                      is_active              = 1'b0;

    // Constructor
    function new(string name = "axi_reset_cb");
        super.new(name);
    endfunction

    // Configuration Setters/Getters
    virtual function void set_trigger_mode(axi_reset_trigger_mode_e m);
        trigger_mode = m;
    endfunction

    virtual function axi_reset_trigger_mode_e get_trigger_mode();
        return trigger_mode;
    endfunction

    virtual function void set_trigger_cycles(int unsigned cycles);
        trigger_mode  = TRIGGER_CYCLES;
        target_cycles = cycles;
    endfunction

    virtual function int unsigned get_trigger_cycles();
        return target_cycles;
    endfunction

    virtual function void set_trigger_time(realtime t);
        trigger_mode = TRIGGER_TIME;
        target_time  = t;
    endfunction

    virtual function realtime get_trigger_time();
        return target_time;
    endfunction

    virtual function void set_trigger_packets(int unsigned pkts);
        trigger_mode   = TRIGGER_PACKETS;
        target_packets = pkts;
    endfunction

    virtual function int unsigned get_trigger_packets();
        return target_packets;
    endfunction

    virtual function void set_duration_cycles(int unsigned cycles);
        use_cycle_duration    = 1'b1;
        reset_duration_cycles = cycles;
    endfunction

    virtual function int unsigned get_duration_cycles();
        return reset_duration_cycles;
    endfunction

    virtual function void set_duration_time(realtime t);
        use_cycle_duration  = 1'b0;
        reset_duration_time = t;
    endfunction

    virtual function realtime get_duration_time();
        return reset_duration_time;
    endfunction

    virtual function void set_scale_time_with_clock(bit en);
        scale_time_with_clock = en;
    endfunction

    virtual function bit get_scale_time_with_clock();
        return scale_time_with_clock;
    endfunction

    virtual function realtime get_effective_target_time();
        realtime eff_period;
        if (!scale_time_with_clock) return target_time;
        eff_period = 2.0 * rt_clk_half_period;
        return (target_time / AXI_BASE_CLOCK_PERIOD) * eff_period;
    endfunction

    virtual function realtime get_effective_duration_time();
        realtime eff_period;
        realtime scaled_t;
        eff_period = 2.0 * rt_clk_half_period;
        scaled_t = scale_time_with_clock ? ((reset_duration_time / AXI_BASE_CLOCK_PERIOD) * eff_period) : reset_duration_time;
        if (scaled_t < eff_period) scaled_t = eff_period;
        return scaled_t;
    endfunction

    virtual function void set_pre_drive_delay(int unsigned d);
        pre_drive_delay = d;
    endfunction

    virtual function int unsigned get_pre_drive_delay();
        return pre_drive_delay;
    endfunction

    virtual function void set_post_drive_delay(int unsigned d);
        post_drive_delay = d;
    endfunction

    virtual function int unsigned get_post_drive_delay();
        return post_drive_delay;
    endfunction

    virtual function void set_active_drive_enabled(bit enable);
        active_drive_enabled = enable;
    endfunction

    virtual function bit get_active_drive_enabled();
        return active_drive_enabled;
    endfunction

    virtual function bit get_is_triggered();
        return is_triggered;
    endfunction

    // Allow driver to set triggered state (used for TRIGGER_TIME mode)
    virtual function void set_triggered();
        is_triggered = 1'b1;
        `uvm_info(get_name(), $sformatf("is_triggered set by driver at %0t", $realtime), UVM_LOW)
    endfunction

    virtual function bit get_use_cycle_duration();
        return use_cycle_duration;
    endfunction

    virtual function bit get_is_active();
        return is_active;
    endfunction

    // Rearm trigger for subsequent mid-test reset cycles
    virtual function void rearm();
        cycle_count  = 0;
        packet_count = 0;
        is_triggered = 1'b0;
        is_active    = 1'b0;
        `uvm_info(get_name(), "axi_reset_cb rearmed for subsequent trigger", UVM_LOW)
    endfunction

    // Standard UVM Callback Lifecycle Hooks
    virtual task pre_reset(uvm_component comp);
        `uvm_info(get_name(), $sformatf("pre_reset hook executed on %s at %0t", comp.get_full_name(), $realtime), UVM_HIGH)
    endtask

    virtual task post_reset(uvm_component comp);
        `uvm_info(get_name(), $sformatf("post_reset hook executed on %s at %0t", comp.get_full_name(), $realtime), UVM_HIGH)
    endtask

    // Inter-transfer Delay Callback Hooks
    virtual task pre_drive(uvm_component comp, uvm_sequence_item item = null);
        `uvm_info(get_name(), $sformatf("pre_drive hook executed on %s (delay=%0d cycles) at %0t", 
                                        comp.get_full_name(), pre_drive_delay, $realtime), UVM_HIGH)
        if (pre_drive_delay > 0) begin
            if (master_vif != null) begin
                repeat (pre_drive_delay) @(posedge master_vif.clk);
            end else if (slave_vif != null)
                repeat (pre_drive_delay) @(posedge slave_vif.clk);
        end
    endtask

    virtual task post_drive(uvm_component comp, uvm_sequence_item item = null);
        `uvm_info(get_name(), $sformatf("post_drive hook executed on %s (delay=%0d cycles) at %0t", 
                                        comp.get_full_name(), post_drive_delay, $realtime), UVM_HIGH)
        if (post_drive_delay > 0) begin
            if (master_vif != null) begin
                repeat (post_drive_delay) @(posedge master_vif.clk);
            end else if (slave_vif != null)
                repeat (post_drive_delay) @(posedge slave_vif.clk);
        end
    endtask

    // Packet Notification Callback Hook (Invoked by Master or Slave Drivers/Monitors)
    virtual function void on_packet_done(uvm_component comp, uvm_sequence_item item = null);
        if (is_triggered) return;

        packet_count++;
        `uvm_info(get_name(), $sformatf("Observed completed packet (%0d/%0d) from %s", 
                                        packet_count, target_packets, comp.get_full_name()), UVM_HIGH)

        if (trigger_mode == TRIGGER_PACKETS && packet_count >= target_packets) begin
            is_triggered = 1'b1;
            `uvm_info(get_name(), $sformatf("Packet count threshold reached (%0d pkts). Triggering reset at %0t", 
                                            packet_count, $realtime), UVM_LOW)
        end
    endfunction


    // Autonomous Watcher Thread for Master VIF (Sets trigger flag; driver executes physical pin assertion)
    virtual task start_master_monitor(virtual axi_master_if vif);
        master_vif = vif;
        if (!active_drive_enabled || vif == null) return;

        fork
            wait_for_trigger_condition_master(vif);
        join_none
    endtask

    // Convenience alias for default master vif
    virtual task start_monitor(virtual axi_master_if vif);
        start_master_monitor(vif);
    endtask

    // Autonomous Watcher Thread for Slave VIF (Sets trigger flag; driver executes physical pin assertion)
    virtual task start_slave_monitor(virtual axi_slave_if vif);
        slave_vif = vif;
        if (!active_drive_enabled || vif == null) return;

        fork
            wait_for_trigger_condition_slave(vif);
        join_none
    endtask

    // Internal condition synchronization for master interface (persistent across rearm() calls)
    protected virtual task wait_for_trigger_condition_master(virtual axi_master_if vif);
        bit time_armed_fired = 1'b0;
        forever begin
            case (trigger_mode)
                TRIGGER_CYCLES: begin
                    time_armed_fired = 1'b0;
                    @(posedge vif.clk);
                    if (!is_triggered && vif.reset_n === 1'b1) begin
                        cycle_count++;
                        if (cycle_count >= target_cycles) begin
                            is_triggered = 1'b1;
                            `uvm_info(get_name(), $sformatf("Cycle threshold reached (%0d cycles). Triggering reset at %0t",
                                                            cycle_count, $realtime), UVM_LOW)
                        end
                    end
                end
                TRIGGER_TIME: begin
                    if (!is_triggered && !time_armed_fired) begin
                        #(get_effective_target_time());
                        if (!is_triggered && trigger_mode == TRIGGER_TIME)
                            is_triggered = 1'b1;
                        time_armed_fired = 1'b1;
                    end else begin
                        if (!is_triggered) time_armed_fired = 1'b0;
                        @(posedge vif.clk);
                    end
                end
                TRIGGER_PACKETS: begin
                    time_armed_fired = 1'b0;
                    @(posedge vif.clk);
                end
                default: @(posedge vif.clk);
            endcase
        end
    endtask

    // Internal condition synchronization for slave interface (counts only in SLAVE_ONLY topology)
    protected virtual task wait_for_trigger_condition_slave(virtual axi_slave_if vif);
        bit time_armed_fired = 1'b0;
        forever begin
            if (master_vif != null) begin
                @(posedge vif.clk);
                continue;
            end
            case (trigger_mode)
                TRIGGER_CYCLES: begin
                    time_armed_fired = 1'b0;
                    @(posedge vif.clk);
                    if (!is_triggered && vif.reset_n === 1'b1) begin
                        cycle_count++;
                        if (cycle_count >= target_cycles) begin
                            is_triggered = 1'b1;
                            `uvm_info(get_name(), $sformatf("Cycle threshold reached (%0d cycles). Triggering reset at %0t",
                                                            cycle_count, $realtime), UVM_LOW)
                        end
                    end
                end
                TRIGGER_TIME: begin
                    if (!is_triggered && !time_armed_fired) begin
                        #(get_effective_target_time());
                        if (!is_triggered && trigger_mode == TRIGGER_TIME)
                            is_triggered = 1'b1;
                        time_armed_fired = 1'b1;
                    end else begin
                        if (!is_triggered) time_armed_fired = 1'b0;
                        @(posedge vif.clk);
                    end
                end
                TRIGGER_PACKETS: begin
                    time_armed_fired = 1'b0;
                    @(posedge vif.clk);
                end
                default: @(posedge vif.clk);
            endcase
        end
    endtask

endclass

`endif
