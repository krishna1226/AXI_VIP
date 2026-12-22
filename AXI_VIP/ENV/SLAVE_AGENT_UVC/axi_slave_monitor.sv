//------------------------------------------------------------------------------
// File        : axi_slave_monitor.sv
// Component   : axi_slave_monitor
// Package     : axi_slave_pkg
// Role        : Slave Component
// Author      : krishna.p
// Description : Cycle-accurate passive monitor publishing observed transfers to mon_port
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_MONITOR_SV
`define AXI_SLAVE_MONITOR_SV

class axi_slave_monitor #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_monitor;

    // Analysis port declarations
    uvm_analysis_port#(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)) req_port;    // Early request port for reactive slave sequencer
    uvm_analysis_port#(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)) mon_port;    // Completed transfer for scoreboard/ref_model
    uvm_analysis_port#(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)) aw_port;     // Early AW address phase notification

    // Configuration and virtual interface handles
    axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH) agent_config;
    protected virtual axi_slave_if#(ADDR_WIDTH, DATA_WIDTH) vif;

    // ID-indexed queues for out-of-order transaction reassembly
    protected axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) pending_wr_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];
    protected axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) pending_rd_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]][$];
    protected axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) aw_order_w_q[$];
    protected axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) early_w_q[$];
    protected int unsigned                                 w_beat_cnt_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];
    protected int unsigned                                 r_beat_cnt_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];

    `uvm_component_param_utils(axi_slave_monitor#(ADDR_WIDTH, DATA_WIDTH))

    // Constructor
    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
        req_port     = new("req_port", this);
        mon_port     = new("mon_port", this);
        aw_port      = new("aw_port", this);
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

    // Run phase: single continuous run_phase with direct VIF reset-aware collection loop
    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);
        @(vif.mon_cb iff (vif.reset_n === 1'b1));
        @(vif.mon_cb);
        `uvm_info(get_name(), $sformatf("Slave Monitor active at %0t", $realtime), UVM_LOW)
        fork
            sample_channels();
            reset_watcher();
        join
    endtask

    // Deterministic single-cycle channel sampler (AW -> W -> B -> AR -> R)
    protected virtual task sample_channels();
        forever begin
            @(vif.mon_cb);
            if (vif.reset_n === 1'b1) begin
                if (vif.mon_cb.awvalid === 1'b1 && vif.mon_cb.awready === 1'b1) sample_aw();
                if (vif.mon_cb.wvalid  === 1'b1 && vif.mon_cb.wready  === 1'b1) sample_w();
                if (vif.mon_cb.bvalid  === 1'b1 && vif.mon_cb.bready  === 1'b1) sample_b();
                if (vif.mon_cb.arvalid === 1'b1 && vif.mon_cb.arready === 1'b1) sample_ar();
                if (vif.mon_cb.rvalid  === 1'b1 && vif.mon_cb.rready  === 1'b1) sample_r();
            end
        end
    endtask

    // 1. Write Address Channel Sampler
    protected virtual function void sample_aw();
        begin
                axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] awid;
                int unsigned target_idx;
                bit found;
                bit early_w_done;
                bit is_axi4;
                awid = vif.mon_cb.awid;
                is_axi4 = (agent_config != null && agent_config.get_version() == AXI4);

                found = 0;
                target_idx = 0;
                early_w_done = 0;

                if (is_axi4) begin
                    // AXI4: pair W-before-AW bursts strictly in arrival FIFO order
                    if (early_w_q.size() > 0) begin
                        item = early_w_q.pop_front();
                        early_w_done = (item.get_name() == "mon_wr_item_w_early_done");
                        item.set_name("mon_wr_item");
                        item.axi_id  = awid;
                        item.axi_wid = '0;
                        pending_wr_by_id[awid].push_back(item);
                        if (!early_w_done)
                            aw_order_w_q.push_back(item);
                    end else begin
                        item = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("mon_wr_item");
                        item.axi_kind  = WRITE;
                        item.axi_id    = awid;
                        item.axi_wid   = '0;
                        item.axi_data  = new[0];
                        item.axi_wstrb = new[0];
                        pending_wr_by_id[awid].push_back(item);
                        aw_order_w_q.push_back(item);
                    end
                end else begin
                    // AXI3: pair early W beats by matching WID == AWID
                    if (pending_wr_by_id.exists(awid) && pending_wr_by_id[awid].size() > 0) begin
                        for (int unsigned i = 0; i < pending_wr_by_id[awid].size(); i++) begin
                            if (pending_wr_by_id[awid][i].get_name() == "mon_wr_item_w_early" ||
                                pending_wr_by_id[awid][i].get_name() == "mon_wr_item_w_early_done") begin
                                target_idx = i;
                                found = 1;
                                break;
                            end
                        end
                    end

                    if (found) begin
                        early_w_done = (pending_wr_by_id[awid][target_idx].get_name() == "mon_wr_item_w_early_done");
                        item = pending_wr_by_id[awid][target_idx];
                        item.set_name("mon_wr_item");
                    end else begin
                        item = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("mon_wr_item");
                        item.axi_kind  = WRITE;
                        item.axi_id    = awid;
                        item.axi_wid   = awid;
                        item.axi_data  = new[0];
                        item.axi_wstrb = new[0];
                        pending_wr_by_id[awid].push_back(item);
                    end
                end

                item.axi_addr   = vif.mon_cb.awaddr;
                item.axi_len    = vif.mon_cb.awlen;
                item.axi_size   = vif.mon_cb.awsize;
                item.axi_burst  = axi_burst_e'(vif.mon_cb.awburst);
                if (agent_config != null)
                    item.protocol_version = agent_config.get_version();
                item.start_time = $realtime;
                // Broadcast early AW notification for RAW hazard tracking
                begin
                    axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) aw_notify_item;
                    aw_notify_item = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("slv_aw_notify");
                    aw_notify_item.copy(item);
                    aw_port.write(aw_notify_item);
                end
                // If W beats arrived first and finished, write request is now complete: broadcast to req_port
                if (early_w_done)
                    req_port.write(item);
                `uvm_info(get_name(), $sformatf("Slave Monitor sampled AW: id=0x%0x addr=0x%08h len=%0d at %0t", item.axi_id, item.axi_addr, item.axi_len, $realtime), UVM_MEDIUM)
        end
    endfunction

    // 2. Write Data Channel Sampler
    protected virtual function void sample_w();
        begin
                axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] wid;
                int unsigned b_idx;
                int unsigned target_idx;
                bit found;
                bit is_axi4;
                wid = vif.mon_cb.wid;
                is_axi4 = (agent_config != null && agent_config.get_version() == AXI4);

                if (is_axi4) begin
                    // AXI4: WID is omitted; W bursts strictly follow AW FIFO order
                    if (aw_order_w_q.size() > 0) begin
                        item = aw_order_w_q[0];
                    end else begin
                        if (early_w_q.size() > 0 && early_w_q[early_w_q.size() - 1].get_name() == "mon_wr_item_w_early") begin
                            item = early_w_q[early_w_q.size() - 1];
                        end else begin
                            item = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("mon_wr_item_w_early");
                            item.axi_kind         = WRITE;
                            item.axi_id           = '0;
                            item.axi_wid          = '0;
                            item.protocol_version = AXI4;
                            item.axi_data         = new[0];
                            item.axi_wstrb        = new[0];
                            early_w_q.push_back(item);
                        end
                    end

                    b_idx = item.axi_data.size();
                    item.axi_data  = new[b_idx + 1](item.axi_data);
                    item.axi_wstrb = new[b_idx + 1](item.axi_wstrb);
                    item.axi_data[b_idx]  = vif.mon_cb.wdata;
                    item.axi_wstrb[b_idx] = vif.mon_cb.wstrb;

                    if (vif.mon_cb.wlast === 1'b1) begin
                        if (item.get_name() == "mon_wr_item_w_early") begin
                            item.set_name("mon_wr_item_w_early_done");
                        end else begin
                            if (aw_order_w_q.size() > 0)
                                void'(aw_order_w_q.pop_front());
                            req_port.write(item);
                        end
                    end
                end else begin
                    // AXI3: WID identifies the write burst and allows interleaving
                    found = 0;
                    target_idx = 0;
                    if (pending_wr_by_id.exists(wid) && pending_wr_by_id[wid].size() > 0) begin
                        for (int unsigned i = 0; i < pending_wr_by_id[wid].size(); i++) begin
                            if (pending_wr_by_id[wid][i].get_name() == "mon_wr_item_w_early" ||
                                pending_wr_by_id[wid][i].axi_data.size() < (pending_wr_by_id[wid][i].axi_len + 1)) begin
                                target_idx = i;
                                found = 1;
                                break;
                            end
                        end
                    end

                    if (!found) begin
                        item = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("mon_wr_item_w_early");
                        item.axi_kind  = WRITE;
                        item.axi_id    = wid;
                        item.axi_wid   = wid;
                        if (agent_config != null) item.protocol_version = agent_config.get_version();
                        item.axi_data  = new[0];
                        item.axi_wstrb = new[0];
                        pending_wr_by_id[wid].push_back(item);
                        target_idx = pending_wr_by_id[wid].size() - 1;
                        w_beat_cnt_by_id[wid] = 0;
                    end

                    item = pending_wr_by_id[wid][target_idx];
                    b_idx = item.axi_data.size();

                    item.axi_data  = new[b_idx + 1](item.axi_data);
                    item.axi_wstrb = new[b_idx + 1](item.axi_wstrb);
                    item.axi_data[b_idx]  = vif.mon_cb.wdata;
                    item.axi_wstrb[b_idx] = vif.mon_cb.wstrb;
                    w_beat_cnt_by_id[wid] = b_idx + 1;

                    if (vif.mon_cb.wlast === 1'b1) begin
                        w_beat_cnt_by_id[wid] = 0;
                        if (item.get_name() == "mon_wr_item_w_early") begin
                            item.set_name("mon_wr_item_w_early_done");
                        end else begin
                            // AW arrived first and now WLAST has arrived: both are complete, broadcast to req_port
                            req_port.write(item);
                        end
                    end
                end
                `uvm_info(get_name(), $sformatf("Slave Monitor sampled W beat: data=0x%0h strb=0x%0h last=%0b wid=0x%0x at %0t", vif.mon_cb.wdata, vif.mon_cb.wstrb, vif.mon_cb.wlast, wid, $realtime), UVM_HIGH)
        end
    endfunction

    // 3. Write Response Channel Sampler (Out-of-Order B Response Matching by ID)
    protected virtual function void sample_b();
        begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] bid;
                bid = vif.mon_cb.bid;
                if (!pending_wr_by_id.exists(bid) || pending_wr_by_id[bid].size() == 0) begin
                    `uvm_error(get_name(), $sformatf("Spurious B response observed: BID=0x%0h has no active pending write request in queue", bid))
                end else begin
                    axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    item = pending_wr_by_id[bid].pop_front();
                    item.axi_bresp = axi_resp_e'(vif.mon_cb.bresp);
                    item.is_error  = (vif.mon_cb.bresp !== 2'b00);
                    item.end_time  = $realtime;
                    if (item.axi_data.size() < (item.axi_len + 1)) begin
                        item.axi_data  = new[item.axi_len + 1](item.axi_data);
                        item.axi_wstrb = new[item.axi_len + 1](item.axi_wstrb);
                    end
                    `uvm_info(get_name(), $sformatf("Slave Monitor completed WRITE transaction:%0s", item.convert2string()), UVM_LOW)
                    mon_port.write(item);
                    if (pending_wr_by_id[bid].size() == 0) begin
                        pending_wr_by_id.delete(bid);
                        w_beat_cnt_by_id.delete(bid);
                    end
                end
        end
    endfunction

    // 4. Read Address Channel Sampler
    protected virtual function void sample_ar();
        begin
                axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] arid;
                arid = vif.mon_cb.arid;
                item = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("mon_rd_item");
                item.axi_kind   = READ;
                item.axi_id     = arid;
                item.axi_addr   = vif.mon_cb.araddr;
                item.axi_len    = vif.mon_cb.arlen;
                item.axi_size   = vif.mon_cb.arsize;
                item.axi_burst  = axi_burst_e'(vif.mon_cb.arburst);
                item.is_error   = 1'b0;
                item.axi_data   = new[item.axi_len + 1];
                item.axi_rresp  = new[item.axi_len + 1];
                if (agent_config != null)
                    item.protocol_version = agent_config.get_version();
                item.start_time = $realtime;
                pending_rd_by_id[arid].push_back(item);
                if (!r_beat_cnt_by_id.exists(arid)) r_beat_cnt_by_id[arid] = 0;
                req_port.write(item);
                `uvm_info(get_name(), $sformatf("Slave Monitor sampled AR: id=0x%0x addr=0x%08h len=%0d at %0t", item.axi_id, item.axi_addr, item.axi_len, $realtime), UVM_MEDIUM)
        end
    endfunction

    // 5. Read Data Channel Sampler (Out-of-Order Bursts & Interleaved Beat Reassembly)
    protected virtual function void sample_r();
        begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] rid;
                rid = vif.mon_cb.rid;
                if (!pending_rd_by_id.exists(rid) || pending_rd_by_id[rid].size() == 0) begin
                    `uvm_error(get_name(), $sformatf("Spurious R response observed: RID=0x%0h has no active pending read request in queue", rid))
                end else begin
                    axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
                    int unsigned b_cnt;
                    item  = pending_rd_by_id[rid][0];
                    if (!r_beat_cnt_by_id.exists(rid)) r_beat_cnt_by_id[rid] = 0;
                    b_cnt = r_beat_cnt_by_id[rid];
                    if (b_cnt < item.axi_data.size()) begin
                        item.axi_data[b_cnt]  = vif.mon_cb.rdata;
                        item.axi_rresp[b_cnt] = axi_resp_e'(vif.mon_cb.rresp);
                        if (vif.mon_cb.rresp !== 2'b00)
                            item.is_error = 1'b1;
                        r_beat_cnt_by_id[rid]++;
                    end
                    if (vif.mon_cb.rlast === 1'b1 || r_beat_cnt_by_id[rid] == (item.axi_len + 1)) begin
                        void'(pending_rd_by_id[rid].pop_front());
                        r_beat_cnt_by_id[rid] = 0;
                        item.end_time = $realtime;
                        `uvm_info(get_name(), $sformatf("Slave Monitor completed READ transaction:%0s", item.convert2string()), UVM_LOW)
                        mon_port.write(item);
                        if (pending_rd_by_id[rid].size() == 0) begin
                            pending_rd_by_id.delete(rid);
                            r_beat_cnt_by_id.delete(rid);
                        end
                    end
                end
        end
    endfunction

    // 6. Reset Watcher Task
    protected virtual task reset_watcher();
        forever begin
            @(vif.mon_cb iff (vif.reset_n === 1'b0));
            `uvm_info(get_name(), $sformatf("Observed reset on slave monitor VIF at %0t", $realtime), UVM_LOW)
            pending_wr_by_id.delete();
            pending_rd_by_id.delete();
            aw_order_w_q.delete();
            early_w_q.delete();
            w_beat_cnt_by_id.delete();
            r_beat_cnt_by_id.delete();
            @(vif.mon_cb iff (vif.reset_n === 1'b1));
            @(vif.mon_cb);
        end
    endtask

endclass

`endif
