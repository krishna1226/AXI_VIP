//------------------------------------------------------------------------------
// File        : axi_master_driver.sv
// Component   : axi_master_driver
// Package     : axi_master_pkg
// Role        : Master Component
// Author      : krishna.p
// Description : Protocol pin-level driver with reset-safe sequential and pipelined driving
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_DRIVER_SV
`define AXI_MASTER_DRIVER_SV

class axi_master_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_driver#(.REQ(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)));

    // Configuration and virtual interface handles
    axi_master_agent_config#(ADDR_WIDTH, DATA_WIDTH) agent_config;
    protected virtual axi_master_if#(ADDR_WIDTH, DATA_WIDTH) vif;

    // 5 Independent AXI Channel Queues (Semaphore-Free Pipeline Architecture)
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) aw_item_q[$];
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) w_item_q[$];
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) b_item_q[$];
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) ar_item_q[$];
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) r_item_q[$];
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) done_q[$];
    protected bit item_in_flight = 0;
    protected bit mid_reset_active = 1'b0;

    // ID-indexed queues for out-of-order response matching and read beat reassembly
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) b_item_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) r_item_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];
    protected int unsigned                                  r_beat_cnt_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];

    // AXI3 W beat interleaving state (active when AXI3 + enable_axi3_w_interleave)
    protected axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) w_interleave_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];
    protected int unsigned                                  w_beat_idx_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];
    protected bit [`AXI_DEFAULT_ID_WIDTH-1:0]               w_active_ids[$];

    // Active reset callback handle (direct reference, zero callback iterator)
    protected axi_reset_cb                                  reset_cb;

    `uvm_component_param_utils(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH))
    `uvm_register_cb(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb)

    // Constructor
    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    // Connect phase
    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        if (agent_config == null)
            `uvm_fatal("NOCFG", $sformatf("Configuration object '%0s.agent_config' is null", get_full_name()))
        vif = agent_config.get_vif();
        if (vif == null)
            `uvm_fatal("NOVIF", $sformatf("Virtual interface is null in '%0s'", get_full_name()))
    endfunction

    // Reset callback accessors
    virtual function void set_reset_cb(axi_reset_cb cb);
        reset_cb = cb;
    endfunction

    virtual function axi_reset_cb get_reset_cb();
        return reset_cb;
    endfunction

    // Optional virtual hooks for response ready backpressure (promoted to base driver)
    virtual function int unsigned hook_bready_delay();
        return 0;
    endfunction

    virtual function int unsigned hook_rready_delay();
        return 0;
    endfunction

    // Run phase: continuous driving without killing sub-processes on mid-test reset
    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);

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

            begin : mid_reset_thread
                // Wait for initial startup reset to release first
                @(vif.drv_cb iff (vif.reset_n == 1'b1));

                if (reset_cb != null) begin
                    // For time-mode: fire the trigger at the configured absolute time
                    if (reset_cb.get_trigger_mode() == TRIGGER_TIME) begin
                        #(reset_cb.get_effective_target_time());
                        reset_cb.set_triggered();
                    end else begin
                        // Cycles/packets: is_triggered is set via on_clock_tick()/on_packet_done() hooks
                        @(vif.drv_cb iff (reset_cb.get_is_triggered() == 1'b1));
                    end

                    `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, pre_reset(this))
                    @(vif.drv_cb);
                    mid_reset_active = 1'b1;
                    drive_reset_values();
                    `uvm_info(get_name(), $sformatf("Mid-test reset asserted by master driver at %0t", $realtime), UVM_LOW)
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
                    `uvm_info(get_name(), $sformatf("Mid-test reset deasserted by master driver at %0t", $realtime), UVM_LOW)
                    `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, post_reset(this))
                end
            end
        join
    endtask

    // Main sequencer dispatcher task: routes transactions to the 5 channel queues
    protected virtual task drive_transactions();
        forever begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) req;
            bit pipelined;

            // Throttle sequencer item fetch when in-flight pipeline depth is reached
            if (agent_config != null && agent_config.get_is_pipelined()) begin
                if ((b_item_q.size() + r_item_q.size()) >= agent_config.get_max_pipeline_depth()) begin
                    @(vif.drv_cb iff (vif.reset_n == 1'b1));
                    continue;
                end
            end

            // Do not pull new items from sequencer while reset is asserted
            if (!vif.reset_n || mid_reset_active) begin
                @(vif.drv_cb iff (vif.reset_n == 1'b1 && !mid_reset_active));
                continue;
            end

            seq_item_port.try_next_item(req);

            // If no transaction is available from sequencer right now
            if (req == null) begin
                if ((aw_item_q.size() | w_item_q.size() | ar_item_q.size() | b_item_q.size() | r_item_q.size()) == 0 && !item_in_flight)
                    drive_idle_task();
                @(vif.drv_cb iff (vif.reset_n == 1'b1));
                continue;
            end

            // Pre-drive callback hook execution (conditionally gated by agent_config knob)
            if (agent_config != null && agent_config.get_enable_drive_delays()) begin
                `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, pre_drive(this, req))
            end

            // Hold dequeued request across reset rather than silently dropping it
            if (!vif.reset_n || mid_reset_active) begin
                @(vif.drv_cb iff (vif.reset_n == 1'b1 && !mid_reset_active));
                @(vif.drv_cb);
            end

            req.is_error   = 1'b0;
            req.start_time = $realtime;
            `uvm_info(get_name(), $sformatf("Dispatching master transaction to 5 channel queues:%0s", req.convert2string()), UVM_LOW)

            // Determine if this transaction runs in pipelined mode (exclusively from agent_config)
            pipelined = agent_config.get_is_pipelined();

            // Route to corresponding channel queues
            if (req.axi_kind == WRITE) begin
                if (agent_config != null && agent_config.get_version() == AXI4) begin
                    req.axi_wid = '0;
                end else if (req.axi_wid == '0 && req.axi_id != '0 && ((agent_config != null && agent_config.get_version() == AXI3) || req.protocol_version == AXI3))
                    req.axi_wid = req.axi_id;
                aw_item_q.push_back(req);
                w_item_q.push_back(req);
                b_item_q.push_back(req);
                b_item_by_id[req.axi_id].push_back(req);
            end else begin
                ar_item_q.push_back(req);
                r_item_q.push_back(req);
                r_item_by_id[req.axi_id].push_back(req);
                if (!r_beat_cnt_by_id.exists(req.axi_id)) r_beat_cnt_by_id[req.axi_id] = 0;
            end

            if (pipelined) begin
                // PIPELINED: Unblock sequencer immediately once queued into channel workers
                seq_item_port.item_done();

                // Post-drive callback hook execution (conditionally gated by agent_config knob)
                if (agent_config != null && agent_config.get_enable_drive_delays()) begin
                    `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, post_drive(this, req))
                end
            end else begin
                // NON-PIPELINED: Wait for full transaction completion or in-flight reset discard
                item_in_flight = 1'b1;
                @(vif.drv_cb iff (done_q.size() > 0 || !vif.reset_n));
                if (done_q.size() == 0 && !vif.reset_n &&
                    (is_item_in_q(aw_item_q, req) || is_item_in_q(w_item_q, req) || is_item_in_q(ar_item_q, req))) begin
                    // Held unstarted item survived reset discard: wait for post-reset completion
                    @(vif.drv_cb iff (done_q.size() > 0 || !is_item_in_q(b_item_q, req) && !is_item_in_q(r_item_q, req)));
                end
                if (done_q.size() > 0)
                    void'(done_q.pop_front());
                item_in_flight = 1'b0;
                seq_item_port.item_done();
                // Post-drive callback hook execution (conditionally gated by agent_config knob)
                if (agent_config != null && agent_config.get_enable_drive_delays()) begin
                    `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, post_drive(this, req))
                end
            end
        end
    endtask

    // 1. Write Address Channel Worker (AW)
    protected virtual task process_aw();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        forever begin
            if (aw_item_q.size() == 0 || !vif.reset_n || mid_reset_active)
                @(vif.drv_cb iff (aw_item_q.size() > 0 && vif.reset_n && !mid_reset_active));
            item = aw_item_q.pop_front();
            drive_aw_phase(item);
        end
    endtask

    // Admit AXI3 write requests whose AW phase has already started into per-ID interleave queues
    protected virtual function void admit_interleave_w_items();
        for (int unsigned idx = 0; idx < w_item_q.size(); ) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) cand = w_item_q[idx];
            if (!is_item_in_q(aw_item_q, cand)) begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] cid = (cand.axi_wid != '0) ? cand.axi_wid : cand.axi_id;
                w_item_q.delete(idx);
                if (!w_interleave_by_id.exists(cid) || w_interleave_by_id[cid].size() == 0) begin
                    w_active_ids.push_back(cid);
                    w_beat_idx_by_id[cid] = 0;
                end
                w_interleave_by_id[cid].push_back(cand);
            end else
                idx++;
        end
    endfunction

    // 2. Write Data Channel Worker (W) - Sequential or AXI3 WID beat-interleaved
    protected virtual task process_w();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        forever begin
            bit do_interleave = (agent_config != null && agent_config.get_version() == AXI3 && agent_config.get_enable_axi3_w_interleave());

            if (!do_interleave && w_active_ids.size() == 0) begin
                if (w_item_q.size() == 0 || !vif.reset_n || mid_reset_active)
                    @(vif.drv_cb iff (w_item_q.size() > 0 && vif.reset_n && !mid_reset_active));
                // In AXI3 non-interleaved mode, yield cleanly with WVALID=0 until process_aw dequeues the matching AW
                if (agent_config != null && agent_config.get_version() == AXI3 &&
                    w_item_q.size() > 0 && is_item_in_q(aw_item_q, w_item_q[0])) begin
                    vif.drv_cb.wvalid <= 1'b0;
                    vif.drv_cb.wlast  <= 1'b0;
                    vif.drv_cb.wstrb  <= '0;
                    vif.drv_cb.wdata  <= '0;
                    vif.drv_cb.wid    <= '0;
                    @(vif.drv_cb);
                    continue;
                end
                item = w_item_q.pop_front();
                drive_w_phase(item);
            end else begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] cur_id;
                int unsigned                    beat;
                bit [DATA_WIDTH-1:0]            beat_data;
                bit [(DATA_WIDTH/8)-1:0]        beat_strb;
                bit                             beat_last;

                if (!vif.reset_n || mid_reset_active)
                    @(vif.drv_cb iff (vif.reset_n && !mid_reset_active));

                admit_interleave_w_items();
                if (w_active_ids.size() == 0) begin
                    @(vif.drv_cb);
                    continue;
                end

                cur_id = w_active_ids[0];
                item   = w_interleave_by_id[cur_id][0];
                beat   = w_beat_idx_by_id[cur_id];

                if (item.axi_data.size() != (item.axi_len + 1) || item.axi_wstrb.size() != (item.axi_len + 1)) begin
                    `uvm_fatal(get_name(), $sformatf(
                        "process_w: payload size mismatch - axi_len=%0d but axi_data.size=%0d axi_wstrb.size=%0d.",
                        item.axi_len, item.axi_data.size(), item.axi_wstrb.size()))
                end

                beat_data = item.axi_data[beat];
                beat_strb = item.axi_wstrb[beat];
                beat_last = (beat == item.axi_len);

                vif.drv_cb.wvalid <= 1'b1;
                vif.drv_cb.wlast  <= beat_last;
                vif.drv_cb.wdata  <= beat_data;
                vif.drv_cb.wstrb  <= beat_strb;
                vif.drv_cb.wid    <= cur_id;

                @(vif.drv_cb iff ((vif.drv_cb.wready && vif.reset_n && !mid_reset_active) || !vif.reset_n || mid_reset_active));
                if (!vif.reset_n || mid_reset_active) begin
                    vif.drv_cb.wvalid <= 1'b0;
                    vif.drv_cb.wlast  <= 1'b0;
                    vif.drv_cb.wstrb  <= '0;
                    vif.drv_cb.wdata  <= '0;
                    vif.drv_cb.wid    <= '0;
                    continue;
                end

                `uvm_info(get_name(), $sformatf("Master interleaved W handshake completed: wid=0x%0x beat %0d/%0d data=0x%0h wstrb=0x%0h last=%0b at %0t",
                                                cur_id, beat, item.axi_len, beat_data, beat_strb, beat_last, $realtime), UVM_MEDIUM)

                void'(w_active_ids.pop_front());
                admit_interleave_w_items();
                w_beat_idx_by_id[cur_id]++;
                if (beat_last) begin
                    void'(w_interleave_by_id[cur_id].pop_front());
                    w_beat_idx_by_id[cur_id] = 0;
                    if (w_interleave_by_id[cur_id].size() > 0) begin
                        w_active_ids.push_back(cur_id);
                    end else begin
                        w_interleave_by_id.delete(cur_id);
                        w_beat_idx_by_id.delete(cur_id);
                    end
                    vif.drv_cb.wlast <= 1'b0;
                    vif.drv_cb.wstrb <= '0;
                end else
                    w_active_ids.push_back(cur_id);

                if (w_active_ids.size() == 0) begin
                    vif.drv_cb.wvalid <= 1'b0;
                    vif.drv_cb.wlast  <= 1'b0;
                    vif.drv_cb.wstrb  <= '0;
                    vif.drv_cb.wdata  <= '0;
                    vif.drv_cb.wid    <= '0;
                end
            end
        end
    endtask

    // 3. Write Response Channel Worker (B)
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

            if (mid_reset_active || !vif.reset_n) begin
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
                `uvm_info(get_name(), $sformatf("Master B handshake completed: bresp=%0s id=0x%0x at %0t", item.axi_bresp.name(), bid, $realtime), UVM_MEDIUM)
                `uvm_do_callbacks(axi_master_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, on_packet_done(this, item))
                pipelined = agent_config.get_is_pipelined();
                if (!pipelined) begin
                    done_q.push_back(item);
                end else
                    seq_item_port.put_response(item);
            end

            if (b_item_q.size() == 0 || b_d > 0)
                vif.drv_cb.bready <= 1'b0;
        end
    endtask

    // 4. Read Address Channel Worker (AR)
    protected virtual task process_ar();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        forever begin
            if (ar_item_q.size() == 0 || !vif.reset_n || mid_reset_active)
                @(vif.drv_cb iff (ar_item_q.size() > 0 && vif.reset_n && !mid_reset_active));
            item = ar_item_q.pop_front();
            drive_ar_phase(item);
        end
    endtask

    // 5. Read Data Channel Worker (R) - Out-of-Order Bursts & Interleaved Beat Reassembly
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

            if (mid_reset_active || !vif.reset_n) begin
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
                    `uvm_fatal(get_name(), $sformatf("process_r: item payload size mismatch - axi_len=%0d but axi_data.size=%0d axi_rresp.size=%0d",
                                                    item.axi_len, item.axi_data.size(), item.axi_rresp.size()))
                end

                item.axi_data[b_cnt] = vif.drv_cb.rdata;
                item.axi_rresp[b_cnt] = (!$isunknown(vif.drv_cb.rresp)) ? axi_resp_e'(vif.drv_cb.rresp) : OKAY;
                if (item.axi_rresp[b_cnt] != OKAY)
                    item.is_error = 1'b1;
                r_beat_cnt_by_id[rid]++;

                `uvm_info(get_name(), $sformatf("Master R handshake completed: rid=0x%0x beat %0d/%0d data=0x%0h last=%0b at %0t", rid, b_cnt, item.axi_len, vif.drv_cb.rdata, vif.drv_cb.rlast, $realtime), UVM_MEDIUM)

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

            if (r_item_q.size() == 0 || r_d > 0)
                vif.drv_cb.rready <= 1'b0;
        end
    endtask

    // Drive bus to idle / reset state
    protected virtual task drive_reset_values();
        // Write Address Channel (AW)
        vif.drv_cb.awid    <= '0;
        vif.drv_cb.awaddr  <= '0;
        vif.drv_cb.awlen   <= '0;
        vif.drv_cb.awsize  <= '0;
        vif.drv_cb.awburst <= '0;
        vif.drv_cb.awvalid <= 1'b0;

        // Write Data Channel (W)
        vif.drv_cb.wid     <= '0;
        vif.drv_cb.wdata   <= '0;
        vif.drv_cb.wstrb   <= '0;
        vif.drv_cb.wlast   <= 1'b0;
        vif.drv_cb.wvalid  <= 1'b0;

        // Write Response Channel (B)
        vif.drv_cb.bready  <= 1'b0;

        // Read Address Channel (AR)
        vif.drv_cb.arid    <= '0;
        vif.drv_cb.araddr  <= '0;
        vif.drv_cb.arlen   <= '0;
        vif.drv_cb.arsize  <= '0;
        vif.drv_cb.arburst <= '0;
        vif.drv_cb.arvalid <= 1'b0;

        // Read Data Channel (R)
        vif.drv_cb.rready  <= 1'b0;
    endtask

    // Queue search and deletion helper functions
    protected function void delete_item_from_q(ref axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) q[$], input axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) itm);
        for (int unsigned idx = 0; idx < q.size(); idx++) begin
            if (q[idx] == itm) begin
                q.delete(idx);
                break;
            end
        end
    endfunction

    protected function bit is_item_in_q(const ref axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) q[$], input axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) itm);
        for (int unsigned a = 0; a < q.size(); a++)
            if (q[a] == itm) return 1'b1;
        return 1'b0;
    endfunction

    protected function void remove_item_from_id_map(
        ref axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) id_map[bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$],
        input axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) itm
    );
        if (id_map.exists(itm.axi_id)) begin
            delete_item_from_q(id_map[itm.axi_id], itm);
            if (id_map[itm.axi_id].size() == 0) id_map.delete(itm.axi_id);
        end
    endfunction

    // Discard only in-flight transactions while preserving held queued transactions
    protected virtual function void discard_in_flight_transactions();
        // 1. In-flight Write Transactions: drop items whose AW or W phase already left the pending queues
        for (int unsigned b = 0; b < b_item_q.size(); ) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) b_item = b_item_q[b];
            if (!is_item_in_q(aw_item_q, b_item) || !is_item_in_q(w_item_q, b_item)) begin
                `uvm_info(get_name(), $sformatf("Discarding in-flight write transaction on reset: id=0x%0x addr=0x%08h", b_item.axi_id, b_item.axi_addr), UVM_MEDIUM)
                delete_item_from_q(aw_item_q, b_item);
                delete_item_from_q(w_item_q, b_item);
                remove_item_from_id_map(b_item_by_id, b_item);
                b_item_q.delete(b);
            end else
                b++;
        end

        w_interleave_by_id.delete();
        w_beat_idx_by_id.delete();
        w_active_ids.delete();

        // 2. In-flight Read Transactions: drop items whose AR has driven on pins
        for (int unsigned r = 0; r < r_item_q.size(); ) begin
            axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) r_item = r_item_q[r];
            if (!is_item_in_q(ar_item_q, r_item)) begin
                `uvm_info(get_name(), $sformatf("Discarding in-flight read transaction on reset: id=0x%0x addr=0x%08h", r_item.axi_id, r_item.axi_addr), UVM_MEDIUM)
                if (r_item_by_id.exists(r_item.axi_id)) begin
                    delete_item_from_q(r_item_by_id[r_item.axi_id], r_item);
                    if (r_item_by_id[r_item.axi_id].size() == 0) begin
                        r_item_by_id.delete(r_item.axi_id);
                        r_beat_cnt_by_id.delete(r_item.axi_id);
                    end else
                        r_beat_cnt_by_id[r_item.axi_id] = 0;
                end
                r_item_q.delete(r);
            end else
                r++;
        end

        done_q.delete();
        item_in_flight = 1'b0;
    endfunction

    // Explicit idle task to show everything is completed
    virtual task drive_idle_task();
        drive_reset_values();
    endtask

    // Write Address Phase (AW)
    protected virtual task drive_aw_phase(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item);
        if (mid_reset_active || !vif.reset_n) begin
            vif.drv_cb.awvalid <= 1'b0;
            vif.drv_cb.awaddr  <= '0;
            vif.drv_cb.awid    <= '0;
            vif.drv_cb.awlen   <= '0;
            vif.drv_cb.awsize  <= '0;
            vif.drv_cb.awburst <= '0;
            return;
        end
        vif.drv_cb.awid    <= item.axi_id;
        vif.drv_cb.awaddr  <= item.axi_addr;
        vif.drv_cb.awlen   <= item.axi_len;
        vif.drv_cb.awsize  <= item.axi_size;
        vif.drv_cb.awburst <= item.axi_burst;
        vif.drv_cb.awvalid <= 1'b1;

        @(vif.drv_cb iff ((vif.drv_cb.awready && vif.reset_n && !mid_reset_active) || !vif.reset_n || mid_reset_active));
        if (!vif.reset_n || mid_reset_active) begin
            vif.drv_cb.awvalid <= 1'b0;
            vif.drv_cb.awaddr  <= '0;
            vif.drv_cb.awid    <= '0;
            vif.drv_cb.awlen   <= '0;
            vif.drv_cb.awsize  <= '0;
            vif.drv_cb.awburst <= '0;
            return;
        end

        `uvm_info(get_name(), $sformatf("Master AW handshake completed: addr=0x%08h id=0x%0x len=%0d size=%0d at %0t", item.axi_addr, item.axi_id, item.axi_len, item.axi_size, $realtime), UVM_MEDIUM)

        // Deassert to 0 once all queued write address transfers are completed
        if (aw_item_q.size() == 0) begin
            vif.drv_cb.awvalid <= 1'b0;
            vif.drv_cb.awaddr  <= '0;
            vif.drv_cb.awid    <= '0;
            vif.drv_cb.awlen   <= '0;
            vif.drv_cb.awsize  <= '0;
            vif.drv_cb.awburst <= '0;
        end
    endtask

    // Write Data Phase (W)
    protected virtual task drive_w_phase(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item);
        // Fatal fires only if an unrandomized item has mismatched payload array sizes
        if (item.axi_data.size() != (item.axi_len + 1) || item.axi_wstrb.size() != (item.axi_len + 1))
            `uvm_fatal(get_name(), $sformatf(
                "drive_w_phase: payload size mismatch - axi_len=%0d but axi_data.size=%0d axi_wstrb.size=%0d. Use randomize() or size arrays to axi_len+1.",
                item.axi_len, item.axi_data.size(), item.axi_wstrb.size()))

        for (int unsigned beat = 0; beat <= item.axi_len; beat++) begin
            bit [DATA_WIDTH-1:0]     beat_data = item.axi_data[beat];
            bit [(DATA_WIDTH/8)-1:0] beat_strb = item.axi_wstrb[beat];
            bit                      beat_last = (beat == item.axi_len);

            if (mid_reset_active || !vif.reset_n) begin
                vif.drv_cb.wvalid <= 1'b0;
                vif.drv_cb.wlast  <= 1'b0;
                vif.drv_cb.wstrb  <= '0;
                vif.drv_cb.wdata  <= '0;
                vif.drv_cb.wid    <= '0;
                return;
            end
            vif.drv_cb.wvalid <= 1'b1;
            vif.drv_cb.wlast  <= beat_last;
            vif.drv_cb.wdata  <= beat_data;
            vif.drv_cb.wstrb  <= beat_strb;
            vif.drv_cb.wid    <= (item.axi_wid != '0) ? item.axi_wid : (((agent_config != null && agent_config.get_version() == AXI3) || item.protocol_version == AXI3) ? item.axi_id : '0);

            @(vif.drv_cb iff ((vif.drv_cb.wready && vif.reset_n && !mid_reset_active) || !vif.reset_n || mid_reset_active));
            if (!vif.reset_n || mid_reset_active) begin
                vif.drv_cb.wvalid <= 1'b0;
                vif.drv_cb.wlast  <= 1'b0;
                vif.drv_cb.wstrb  <= '0;
                vif.drv_cb.wdata  <= '0;
                vif.drv_cb.wid    <= '0;
                return;
            end

            `uvm_info(get_name(), $sformatf("Master W handshake completed: beat %0d/%0d data=0x%0h wstrb=0x%0h last=%0b at %0t", beat, item.axi_len, beat_data, beat_strb, beat_last, $realtime), UVM_MEDIUM)
        end

        vif.drv_cb.wlast  <= 1'b0;
        vif.drv_cb.wstrb  <= '0;

        // Deassert to 0 once all queued write data transfers are completed
        if (w_item_q.size() == 0) begin
            vif.drv_cb.wvalid <= 1'b0;
            vif.drv_cb.wdata  <= '0;
            vif.drv_cb.wid    <= '0;
        end
    endtask

    // Read Address Phase (AR)
    protected virtual task drive_ar_phase(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item);
        if (mid_reset_active || !vif.reset_n) begin
            vif.drv_cb.arvalid <= 1'b0;
            vif.drv_cb.araddr  <= '0;
            vif.drv_cb.arid    <= '0;
            vif.drv_cb.arlen   <= '0;
            vif.drv_cb.arsize  <= '0;
            vif.drv_cb.arburst <= '0;
            return;
        end
        vif.drv_cb.arid    <= item.axi_id;
        vif.drv_cb.araddr  <= item.axi_addr;
        vif.drv_cb.arlen   <= item.axi_len;
        vif.drv_cb.arsize  <= item.axi_size;
        vif.drv_cb.arburst <= item.axi_burst;
        vif.drv_cb.arvalid <= 1'b1;

        @(vif.drv_cb iff ((vif.drv_cb.arready && vif.reset_n && !mid_reset_active) || !vif.reset_n || mid_reset_active));
        if (!vif.reset_n || mid_reset_active) begin
            vif.drv_cb.arvalid <= 1'b0;
            vif.drv_cb.araddr  <= '0;
            vif.drv_cb.arid    <= '0;
            vif.drv_cb.arlen   <= '0;
            vif.drv_cb.arsize  <= '0;
            vif.drv_cb.arburst <= '0;
            return;
        end

        `uvm_info(get_name(), $sformatf("Master AR handshake completed: addr=0x%08h id=0x%0x len=%0d size=%0d at %0t", item.axi_addr, item.axi_id, item.axi_len, item.axi_size, $realtime), UVM_MEDIUM)

        // Deassert to 0 once all queued read address transfers are completed
        if (ar_item_q.size() == 0) begin
            vif.drv_cb.arvalid <= 1'b0;
            vif.drv_cb.araddr  <= '0;
            vif.drv_cb.arid    <= '0;
            vif.drv_cb.arlen   <= '0;
            vif.drv_cb.arsize  <= '0;
            vif.drv_cb.arburst <= '0;
        end
    endtask

endclass

`endif
