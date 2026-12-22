//------------------------------------------------------------------------------
// File        : axi_slave_driver.sv
// Component   : axi_slave_driver
// Package     : axi_slave_pkg
// Role        : Slave Component
// Author      : krishna.p
// Description : Protocol pin-level driver supporting dual operating modes (Autonomous
//               vs Reactive), true storage-backed data streaming, non-blocking sequence
//               handover, and centralized virtual hooks
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_DRIVER_SV
`define AXI_SLAVE_DRIVER_SV

class axi_slave_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_driver#(.REQ(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)));

    // Configuration and virtual interface handles
    axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH) agent_config;
    protected virtual axi_slave_if#(ADDR_WIDTH, DATA_WIDTH) vif;

    
    // Reactive sequence response queues (zero structs: class queues by ID)
    protected axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) pending_b_items_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];
    protected axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) pending_r_items_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];

    // Active read stream tracking for beat-level interleaving
    protected int unsigned                                 r_beat_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];
    protected bit [`AXI_DEFAULT_ID_WIDTH-1:0]              r_active_ids[$];

    `uvm_component_param_utils(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH))
    `uvm_register_cb(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb)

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

    // Centralized Virtual Hook Methods for Testcase Writers

    // Ready backpressure hooks: overrideable to test master channel stalls (defaults to 0 for continuous READY)
    virtual function int unsigned hook_awready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        return 0;
    endfunction

    virtual function int unsigned hook_wready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        return 0;
    endfunction

    virtual function int unsigned hook_arready_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req = null);
        return 0;
    endfunction

    // Drive bus to idle / reset state
    virtual task drive_reset_values();
        vif.drv_cb.awready <= 1'b0;
        vif.drv_cb.wready  <= 1'b0;
        vif.drv_cb.bid     <= '0;
        vif.drv_cb.bresp   <= 2'b00;
        vif.drv_cb.bvalid  <= 1'b0;
        vif.drv_cb.arready <= 1'b0;
        vif.drv_cb.rid     <= '0;
        vif.drv_cb.rdata   <= '0;
        vif.drv_cb.rresp   <= 2'b00;
        vif.drv_cb.rlast   <= 1'b0;
        vif.drv_cb.rvalid  <= 1'b0;
    endtask

    // Discard all in-flight requests on reset
    protected virtual function void discard_in_flight_transactions();
        `uvm_info(get_name(), "Slave Driver discarding all in-flight read and write requests on reset", UVM_MEDIUM)
        pending_b_items_by_id.delete();
        pending_r_items_by_id.delete();
        r_active_ids.delete();
        r_beat_by_id.delete();
    endfunction

    // Run phase: single continuous run_phase with initial and mid-test reset recovery
    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);
        drive_reset_values();
        @(vif.drv_cb iff (vif.reset_n === 1'b1));
        @(vif.drv_cb);
        `uvm_info(get_name(), $sformatf("Observed initial reset release (reset_n=1) at %0t, starting slave driver", $realtime), UVM_LOW)

        fork
            fetch_seq_items();
            process_aw();
            process_w();
            process_b();
            process_ar();
            process_r();
            reset_watcher();
        join
    endtask

    // Non-blocking background sequence item fetcher (0-time item_done handover)
        protected virtual task fetch_seq_items();
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;
        forever begin
                seq_item_port.get_next_item(rsp);
                if (rsp != null) begin
                    if (vif.reset_n === 1'b1) begin
                        if (rsp.axi_kind == WRITE) begin
                            pending_b_items_by_id[rsp.axi_id].push_back(rsp);
                        end else if (rsp.axi_kind == READ)
                            pending_r_items_by_id[rsp.axi_id].push_back(rsp);
                    end
                    seq_item_port.item_done();
                end
        end
    endtask


    // 1. Write Address Channel (AW)
    protected virtual task process_aw();
        forever begin
            int unsigned aw_d;
            if (vif.reset_n !== 1'b1) begin
                vif.drv_cb.awready <= 1'b0;
                @(vif.drv_cb iff (vif.reset_n === 1'b1));
                continue;
            end
            aw_d = (agent_config != null && agent_config.get_enable_drive_delays()) ? hook_awready_delay() : 0;
            if (aw_d > 0) begin
                vif.drv_cb.awready <= 1'b0;
                @(vif.drv_cb iff ((vif.drv_cb.awvalid === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
                if (vif.reset_n !== 1'b1) continue;
                for (int unsigned d = 0; d < aw_d; d++) begin
                    if (agent_config != null && !agent_config.get_enable_drive_delays()) break;
                    @(vif.drv_cb);
                    if (vif.reset_n !== 1'b1) break;
                end
                if (vif.reset_n !== 1'b1) continue;
            end
            vif.drv_cb.awready <= 1'b1;
            @(vif.drv_cb iff ((vif.drv_cb.awvalid === 1'b1 && vif.mon_cb.awready === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
            if (vif.reset_n !== 1'b1) begin
                vif.drv_cb.awready <= 1'b0;
                continue;
            end
            `uvm_info(get_name(), $sformatf("Slave AW accepted: id=0x%0x addr=0x%08h len=%0d at %0t", vif.drv_cb.awid, vif.drv_cb.awaddr, vif.drv_cb.awlen, $realtime), UVM_MEDIUM)
        end
    endtask

    // 2. Write Data Channel (W)
    protected virtual task process_w();
        forever begin
            int unsigned w_d;
            if (vif.reset_n !== 1'b1) begin
                vif.drv_cb.wready <= 1'b0;
                @(vif.drv_cb iff (vif.reset_n === 1'b1));
                continue;
            end
            w_d = (agent_config != null && agent_config.get_enable_drive_delays()) ? hook_wready_delay() : 0;
            if (w_d > 0) begin
                vif.drv_cb.wready <= 1'b0;
                @(vif.drv_cb iff ((vif.drv_cb.wvalid === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
                if (vif.reset_n !== 1'b1) continue;
                for (int unsigned d = 0; d < w_d; d++) begin
                    if (agent_config != null && !agent_config.get_enable_drive_delays()) break;
                    @(vif.drv_cb);
                    if (vif.reset_n !== 1'b1) break;
                end
                if (vif.reset_n !== 1'b1) continue;
            end
            vif.drv_cb.wready <= 1'b1;
            @(vif.drv_cb iff ((vif.drv_cb.wvalid === 1'b1 && vif.mon_cb.wready === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
            if (vif.reset_n !== 1'b1) begin
                vif.drv_cb.wready <= 1'b0;
                continue;
            end
            `uvm_info(get_name(), $sformatf("Slave W accepted: data=0x%0h strb=0x%0h last=%0b at %0t", vif.drv_cb.wdata, vif.drv_cb.wstrb, vif.drv_cb.wlast, $realtime), UVM_HIGH)
        end
    endtask

    // 3. Write Response Channel (B)
    protected virtual task process_b();
        forever begin
                if (vif.reset_n !== 1'b1) begin
                    vif.drv_cb.bvalid <= 1'b0;
                    @(vif.drv_cb iff (vif.reset_n === 1'b1));
                    continue;
                end
                // Reactive Mode: drives real response items from sequence/storage
                @(vif.drv_cb iff (pending_b_items_by_id.size() > 0 && vif.reset_n === 1'b1));
                begin
                    bit [`AXI_DEFAULT_ID_WIDTH-1:0] chosen_id;
                    axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) cur_item;
                    bit found_bid;

                    found_bid = 1'b0;
                    foreach (pending_b_items_by_id[bid]) begin
                        if (pending_b_items_by_id[bid].size() > 0) begin
                            chosen_id = bid;
                            found_bid = 1'b1;
                            break;
                        end
                    end
                    if (!found_bid) continue;
                    cur_item = pending_b_items_by_id[chosen_id].pop_front();
                    if (pending_b_items_by_id[chosen_id].size() == 0)
                        pending_b_items_by_id.delete(chosen_id);

                    if (agent_config != null && agent_config.get_enable_drive_delays()) begin
                        `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, pre_drive(this, cur_item))
                    end
                    if (vif.reset_n !== 1'b1) continue;
                    if (agent_config != null && agent_config.get_enable_drive_delays() && cur_item.bvalid_delay > 0) begin
                        vif.drv_cb.bvalid <= 1'b0;
                        for (int unsigned d = 0; d < cur_item.bvalid_delay; d++) begin
                            @(vif.drv_cb);
                            if (vif.reset_n !== 1'b1) break;
                        end
                        if (vif.reset_n !== 1'b1) continue;
                    end
                    vif.drv_cb.bid    <= cur_item.axi_id;
                    vif.drv_cb.bresp  <= cur_item.axi_bresp; 
                    vif.drv_cb.bvalid <= 1'b1;

                    @(vif.drv_cb iff ((vif.mon_cb.bvalid === 1'b1 && vif.drv_cb.bready === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
                    vif.drv_cb.bvalid <= 1'b0;
                    if (vif.reset_n !== 1'b1) continue;
                    `uvm_info(get_name(), $sformatf("Slave Reactive B handshake completed: bresp=%s id=0x%0x at %0t", cur_item.axi_bresp.name(), cur_item.axi_id, $realtime), UVM_MEDIUM)
                    `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, on_packet_done(this, null))
                    if (agent_config != null && agent_config.get_enable_drive_delays()) begin
                        `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, post_drive(this, cur_item))
                    end
                end
        end
    endtask

    // 4. Read Address Channel (AR)
    protected virtual task process_ar();
        forever begin
            int unsigned ar_d;
            if (vif.reset_n !== 1'b1) begin
                vif.drv_cb.arready <= 1'b0;
                @(vif.drv_cb iff (vif.reset_n === 1'b1));
                continue;
            end
            ar_d = (agent_config != null && agent_config.get_enable_drive_delays()) ? hook_arready_delay() : 0;
            if (ar_d > 0) begin
                vif.drv_cb.arready <= 1'b0;
                @(vif.drv_cb iff ((vif.drv_cb.arvalid === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
                if (vif.reset_n !== 1'b1) continue;
                for (int unsigned d = 0; d < ar_d; d++) begin
                    if (agent_config != null && !agent_config.get_enable_drive_delays()) break;
                    @(vif.drv_cb);
                    if (vif.reset_n !== 1'b1) break;
                end
                if (vif.reset_n !== 1'b1) continue;
            end
            vif.drv_cb.arready <= 1'b1;
            @(vif.drv_cb iff ((vif.drv_cb.arvalid === 1'b1 && vif.mon_cb.arready === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
            if (vif.reset_n !== 1'b1) begin
                vif.drv_cb.arready <= 1'b0;
                continue;
            end
            begin
                axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] arid;
                arid = vif.drv_cb.arid;
                if (ar_d > 0 || (agent_config != null && agent_config.get_enable_drive_delays()))
                    vif.drv_cb.arready <= 1'b0;
                if (agent_config != null && agent_config.get_enable_drive_delays()) begin
                    `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, pre_drive(this, null))
                    if (vif.reset_n !== 1'b1) continue;
                end
                item = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("slv_drv_rd_item");
                item.axi_kind  = READ;
                item.axi_id    = arid;
                item.axi_addr  = vif.drv_cb.araddr;
                item.axi_len   = vif.drv_cb.arlen;
                item.axi_size  = vif.drv_cb.arsize;
                item.axi_burst = axi_burst_e'(vif.drv_cb.arburst);
                `uvm_info(get_name(), $sformatf("Slave AR accepted: id=0x%0x addr=0x%08h len=%0d at %0t", arid, item.axi_addr, item.axi_len, $realtime), UVM_MEDIUM)
                if (agent_config != null && agent_config.get_enable_drive_delays()) begin
                    `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, post_drive(this, item))
                    if (vif.reset_n !== 1'b1) continue;
                end
            end
        end
    endtask

    // 5. Read Data Channel (R) - Out-of-Order Bursts & Interleaved Beat Generation
    protected virtual task process_r();
        forever begin
                if (vif.reset_n !== 1'b1) begin
                    vif.drv_cb.rvalid <= 1'b0;
                    vif.drv_cb.rlast  <= 1'b0;
                    @(vif.drv_cb iff (vif.reset_n === 1'b1));
                    continue;
                end
                // Reactive Mode: drives real storage data from sequence response items
                foreach (pending_r_items_by_id[cand_id]) begin
                    if (pending_r_items_by_id[cand_id].size() > 0) begin
                        bit is_active = 0;
                        for (int unsigned a = 0; a < r_active_ids.size(); a++) begin
                            if (r_active_ids[a] == cand_id) begin
                                is_active = 1;
                                break;
                            end
                        end
                        if (!is_active) begin
                            r_active_ids.push_back(cand_id);
                            r_beat_by_id[cand_id] = 0;
                        end
                    end
                end

                if (r_active_ids.size() == 0) begin
                    @(vif.drv_cb iff (pending_r_items_by_id.size() > 0 && vif.reset_n === 1'b1));
                    continue;
                end

                begin
                    int unsigned sel_idx;
                    bit [`AXI_DEFAULT_ID_WIDTH-1:0] sel_id;
                    axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) cur_item;
                    bit is_last;
                    int unsigned b_idx;

                    sel_idx  = (r_active_ids.size() > 1) ? $urandom_range(0, r_active_ids.size() - 1) : 0;
                    sel_id   = r_active_ids[sel_idx];
                    if (!pending_r_items_by_id.exists(sel_id) || pending_r_items_by_id[sel_id].size() == 0) begin
                        r_active_ids.delete(sel_idx);
                        r_beat_by_id.delete(sel_id);
                        continue;
                    end
                    cur_item = pending_r_items_by_id[sel_id][0];
                    b_idx    = r_beat_by_id[sel_id];
                    is_last  = (b_idx == cur_item.axi_len);

                    // c_payload_size guarantees axi_data.size() == axi_len+1 and axi_rresp.size() == axi_len+1.
                    // Fatal fires only if item was built without randomization.
                    if (cur_item.axi_data.size() != (cur_item.axi_len + 1) ||
                        cur_item.axi_rresp.size() != (cur_item.axi_len + 1))
                        `uvm_fatal(get_name(), $sformatf(
                            "process_r: payload size mismatch - axi_len=%0d but axi_data.size=%0d axi_rresp.size=%0d.",
                            cur_item.axi_len, cur_item.axi_data.size(), cur_item.axi_rresp.size()))

                    if (b_idx == 0 && agent_config != null && agent_config.get_enable_drive_delays()) begin
                        `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, pre_drive(this, cur_item))
                    end

                    if (vif.reset_n !== 1'b1) continue;
                    if (!pending_r_items_by_id.exists(sel_id) || pending_r_items_by_id[sel_id].size() == 0) begin
                        r_active_ids.delete(sel_idx);
                        r_beat_by_id.delete(sel_id);
                        continue;
                    end

                    if (agent_config != null && agent_config.get_enable_drive_delays() && b_idx < cur_item.rvalid_delay.size() && cur_item.rvalid_delay[b_idx] > 0) begin
                        vif.drv_cb.rvalid <= 1'b0;
                        vif.drv_cb.rlast  <= 1'b0;
                        for (int unsigned d = 0; d < cur_item.rvalid_delay[b_idx]; d++) begin
                            @(vif.drv_cb);
                            if (vif.reset_n !== 1'b1) break;
                        end
                        if (vif.reset_n !== 1'b1) continue;
                        if (!pending_r_items_by_id.exists(sel_id) || pending_r_items_by_id[sel_id].size() == 0) begin
                            r_active_ids.delete(sel_idx);
                            r_beat_by_id.delete(sel_id);
                            continue;
                        end
                    end

                    vif.drv_cb.rvalid <= 1'b1;
                    vif.drv_cb.rid    <= sel_id;
                    vif.drv_cb.rdata  <= cur_item.axi_data[b_idx];
                    vif.drv_cb.rresp  <= cur_item.axi_rresp[b_idx];
                    vif.drv_cb.rlast  <= is_last ? 1'b1 : 1'b0;

                    @(vif.drv_cb iff ((vif.mon_cb.rvalid === 1'b1 && vif.drv_cb.rready === 1'b1 && vif.reset_n === 1'b1) || (vif.reset_n !== 1'b1)));
                    // Clear RVALID/RLAST immediately on handshake or reset so callback/delay bubbles never hold stale RLAST
                    vif.drv_cb.rvalid <= 1'b0;
                    vif.drv_cb.rlast  <= 1'b0;
                    if (vif.reset_n !== 1'b1) continue;

                    `uvm_info(get_name(), $sformatf("Slave Reactive R beat completed: id=0x%0x beat %0d/%0d data=0x%0h rresp=%s last=%0b at %0t",
                                                    sel_id, b_idx, cur_item.axi_len, cur_item.axi_data[b_idx],
                                                    cur_item.axi_rresp[b_idx].name(),
                                                    is_last, $realtime), UVM_HIGH)

                    r_beat_by_id[sel_id]++;

                    if (r_beat_by_id[sel_id] > cur_item.axi_len) begin
                        bit [7:0] fin_len = cur_item.axi_len;
                        void'(pending_r_items_by_id[sel_id].pop_front());
                        if (pending_r_items_by_id[sel_id].size() == 0)
                            pending_r_items_by_id.delete(sel_id);
                        r_beat_by_id.delete(sel_id);
                        r_active_ids.delete(sel_idx);
                        `uvm_info(get_name(), $sformatf("Slave Reactive R burst completed: id=0x%0x len=%0d at %0t", sel_id, fin_len, $realtime), UVM_MEDIUM)
                        `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, on_packet_done(this, null))
                        if (agent_config != null && agent_config.get_enable_drive_delays()) begin
                            `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, post_drive(this, cur_item))
                        end
                    end
                end
        end
    endtask

    // 6. Reset Watcher Task
    protected virtual task reset_watcher();
        forever begin
            @(vif.drv_cb iff (vif.reset_n === 1'b0));
            `uvm_info(get_name(), $sformatf("Observed reset assertion (reset_n=0) at %0t, resetting slave driver pins", $realtime), UVM_LOW)
            `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, pre_reset(this))
            drive_reset_values();
            discard_in_flight_transactions();
            @(vif.drv_cb iff (vif.reset_n === 1'b1));
            @(vif.drv_cb);
            `uvm_info(get_name(), $sformatf("Observed reset release (reset_n=1) at %0t, slave driver ready", $realtime), UVM_LOW)
            `uvm_do_callbacks(axi_slave_driver#(ADDR_WIDTH, DATA_WIDTH), axi_reset_cb, post_reset(this))
        end
    endtask

endclass

`endif
