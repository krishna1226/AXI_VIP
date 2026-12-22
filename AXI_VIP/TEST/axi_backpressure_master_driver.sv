//------------------------------------------------------------------------------
// File        : axi_backpressure_master_driver.sv
// Component   : axi_backpressure_master_driver
// Package     : axi_test_pkg
// Role        : Testbench Master Driver Override (BREADY/RREADY Backpressure)
// Author      : krishna.p
// Description : Subclass of axi_master_driver injecting randomized wait states
//               on BREADY and RREADY when enable_drive_delays is active, and
//               verifying physical BVALID && !BREADY and RVALID && !RREADY
//               stall cycles on the master interface.
//------------------------------------------------------------------------------

`ifndef AXI_BACKPRESSURE_MASTER_DRIVER_SV
`define AXI_BACKPRESSURE_MASTER_DRIVER_SV

class axi_backpressure_master_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_master_driver#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_component_param_utils(axi_backpressure_master_driver#(ADDR_WIDTH, DATA_WIDTH))

    // Physical response channel stall counters (VALID == 1 && READY == 0)
    int unsigned b_stall_cycles = 0;
    int unsigned r_stall_cycles = 0;

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function int unsigned hook_bready_delay();
        if (agent_config != null && agent_config.get_enable_drive_delays())
            return $urandom_range(1, 3);
        return 0;
    endfunction

    virtual function int unsigned hook_rready_delay();
        if (agent_config != null && agent_config.get_enable_drive_delays())
            return $urandom_range(1, 3);
        return 0;
    endfunction

    // Samples physical interface signals to confirm genuine BREADY/RREADY stalls
    protected virtual task count_master_ready_stalls();
        if (vif == null) return;
        @(vif.mon_cb iff (vif.reset_n === 1'b1));
        forever begin
            @(vif.mon_cb iff (vif.reset_n === 1'b1));
            if (vif.mon_cb.bvalid === 1'b1 && vif.mon_cb.bready === 1'b0) b_stall_cycles++;
            if (vif.mon_cb.rvalid === 1'b1 && vif.mon_cb.rready === 1'b0) r_stall_cycles++;
        end
    endtask

    virtual task run_phase(uvm_phase phase);
        fork
            super.run_phase(phase);
            count_master_ready_stalls();
        join
    endtask

    // Write Response Channel Worker (B) with BREADY backpressure
    protected virtual task process_b();
        forever begin
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] bid;
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
            bit pipelined;
            int unsigned b_d;

            item = null;

            if (b_item_q.size() == 0 || !vif.reset_n || mid_reset_active) begin
                vif.drv_cb.bready <= 1'b0;
                @(vif.drv_cb iff (b_item_q.size() > 0 && vif.reset_n && !mid_reset_active));
            end

            if (!vif.reset_n || mid_reset_active) begin
                vif.drv_cb.bready <= 1'b0;
                continue;
            end

            b_d = (agent_config != null && agent_config.get_enable_drive_delays()) ? hook_bready_delay() : 0;
            if (b_d > 0) begin
                vif.drv_cb.bready <= 1'b0;
                @(vif.drv_cb iff ((vif.drv_cb.bvalid && vif.reset_n && !mid_reset_active) || !vif.reset_n || mid_reset_active));
                if (!vif.reset_n || mid_reset_active) begin
                    vif.drv_cb.bready <= 1'b0;
                    continue;
                end
                for (int unsigned d_cyc = 0; d_cyc < b_d; d_cyc++) begin
                    @(vif.drv_cb);
                    if (!vif.reset_n || mid_reset_active) break;
                end
                if (!vif.reset_n || mid_reset_active) begin
                    vif.drv_cb.bready <= 1'b0;
                    continue;
                end
            end

            vif.drv_cb.bready <= 1'b1;

            @(vif.drv_cb iff ((vif.drv_cb.bvalid && vif.reset_n && !mid_reset_active) || !vif.reset_n || mid_reset_active));
            if (!vif.reset_n || mid_reset_active) begin
                vif.drv_cb.bready <= 1'b0;
                continue;
            end

            bid = vif.drv_cb.bid;
            if (b_item_by_id.exists(bid) && b_item_by_id[bid].size() > 0) begin
                item = b_item_by_id[bid].pop_front();
                delete_item_from_q(b_item_q, item);
            end else if (b_item_q.size() > 0)
                item = b_item_q.pop_front();

            if (item != null) begin
                if (!$isunknown(vif.drv_cb.bresp)) begin
                    item.axi_bresp = axi_resp_e'(vif.drv_cb.bresp);
                end else
                    item.axi_bresp = OKAY;
                item.is_error = (item.axi_bresp != OKAY);
                item.end_time = $realtime;
                `uvm_info(get_name(), $sformatf("Master B handshake completed: bresp=%0s id=0x%0x at %0t",
                                                item.axi_bresp.name(), bid, $realtime), UVM_MEDIUM)
                `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, on_packet_done(this, item))
                pipelined = agent_config.get_is_pipelined();
                if (!pipelined) begin
                    done_q.push_back(item);
                end else
                    seq_item_port.put_response(item);
            end

            if (b_item_q.size() == 0 || (agent_config != null && agent_config.get_enable_drive_delays()))
                vif.drv_cb.bready <= 1'b0;
        end
    endtask

    // Read Data Channel Worker (R) with RREADY backpressure
    protected virtual task process_r();
        forever begin
            bit [`AXI_DEFAULT_ID_WIDTH-1:0] rid;
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
            int unsigned b_cnt;
            bit pipelined;
            int unsigned r_d;

            item = null;

            if (r_item_q.size() == 0 || !vif.reset_n || mid_reset_active) begin
                vif.drv_cb.rready <= 1'b0;
                @(vif.drv_cb iff (r_item_q.size() > 0 && vif.reset_n && !mid_reset_active));
            end

            if (!vif.reset_n || mid_reset_active) begin
                vif.drv_cb.rready <= 1'b0;
                continue;
            end

            r_d = (agent_config != null && agent_config.get_enable_drive_delays()) ? hook_rready_delay() : 0;
            if (r_d > 0) begin
                vif.drv_cb.rready <= 1'b0;
                @(vif.drv_cb iff ((vif.drv_cb.rvalid && vif.reset_n && !mid_reset_active) || !vif.reset_n || mid_reset_active));
                if (!vif.reset_n || mid_reset_active) begin
                    vif.drv_cb.rready <= 1'b0;
                    continue;
                end
                for (int unsigned d_cyc = 0; d_cyc < r_d; d_cyc++) begin
                    @(vif.drv_cb);
                    if (!vif.reset_n || mid_reset_active) break;
                end
                if (!vif.reset_n || mid_reset_active) begin
                    vif.drv_cb.rready <= 1'b0;
                    continue;
                end
            end

            vif.drv_cb.rready <= 1'b1;

            @(vif.drv_cb iff ((vif.drv_cb.rvalid && vif.reset_n && !mid_reset_active) || !vif.reset_n || mid_reset_active));
            if (!vif.reset_n || mid_reset_active) begin
                vif.drv_cb.rready <= 1'b0;
                continue;
            end

            rid = vif.drv_cb.rid;
            if (r_item_by_id.exists(rid) && r_item_by_id[rid].size() > 0) begin
                item  = r_item_by_id[rid][0];
                b_cnt = r_beat_cnt_by_id[rid];

                if (b_cnt == 0 && (item.axi_data.size() != (item.axi_len + 1) || item.axi_rresp.size() != (item.axi_len + 1))) begin
                    `uvm_fatal(get_name(), $sformatf("process_r: payload size mismatch - axi_len=%0d but axi_data.size=%0d axi_rresp.size=%0d",
                                                    item.axi_len, item.axi_data.size(), item.axi_rresp.size()))
                end

                item.axi_data[b_cnt]  = vif.drv_cb.rdata;
                item.axi_rresp[b_cnt] = (!$isunknown(vif.drv_cb.rresp)) ? axi_resp_e'(vif.drv_cb.rresp) : OKAY;
                if (item.axi_rresp[b_cnt] != OKAY)
                    item.is_error = 1'b1;
                r_beat_cnt_by_id[rid]++;

                `uvm_info(get_name(), $sformatf("Master R handshake completed: rid=0x%0x beat %0d/%0d data=0x%0h last=%0b at %0t",
                                                rid, b_cnt, item.axi_len, vif.drv_cb.rdata, vif.drv_cb.rlast, $realtime), UVM_MEDIUM)

                if (vif.drv_cb.rlast == 1'b1 || r_beat_cnt_by_id[rid] == (item.axi_len + 1)) begin
                    void'(r_item_by_id[rid].pop_front());
                    r_beat_cnt_by_id[rid] = 0;
                    delete_item_from_q(r_item_q, item);
                    item.end_time = $realtime;
                    `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, on_packet_done(this, item))
                    pipelined = agent_config.get_is_pipelined();
                    if (!pipelined) begin
                        done_q.push_back(item);
                    end else
                        seq_item_port.put_response(item);
                end
            end

            if (r_item_q.size() == 0 || (agent_config != null && agent_config.get_enable_drive_delays()))
                vif.drv_cb.rready <= 1'b0;
        end
    endtask

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (b_stall_cycles == 0 || r_stall_cycles == 0) begin
            `uvm_error("MST_BP_NO_STALL", $sformatf(
                "Zero master ready backpressure stalls observed: BREADY_stall=%0d RREADY_stall=%0d",
                b_stall_cycles, r_stall_cycles))
        end
    endfunction

    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("MST_BP_REPORT", $sformatf(
            "Observed Master Ready Stall Cycles -> BVALID&&!BREADY=%0d | RVALID&&!RREADY=%0d",
            b_stall_cycles, r_stall_cycles), UVM_LOW)
    endfunction

endclass

`endif
