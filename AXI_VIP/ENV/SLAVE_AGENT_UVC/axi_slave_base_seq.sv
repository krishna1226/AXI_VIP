//------------------------------------------------------------------------------
// File        : axi_slave_base_seq.sv
// Component   : axi_slave_base_seq
// Package     : axi_slave_pkg
// Role        : Slave Sequence
// Author      : krishna.p
// Description : Generic reactive slave responder sequence with parallel write/read loops,
//               RAW address hazard interlock, memory storage interaction, and virtual hooks
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_BASE_SEQ_SV
`define AXI_SLAVE_BASE_SEQ_SV

class axi_slave_base_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_sequence#(.REQ(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)));

    `uvm_object_param_utils(axi_slave_base_seq#(ADDR_WIDTH, DATA_WIDTH))
    `uvm_declare_p_sequencer(axi_slave_sequencer#(ADDR_WIDTH, DATA_WIDTH))

    // Response status knobs (overrideable via inline constraints or subclassing)
    rand axi_resp_e default_bresp;
    rand axi_resp_e default_rresp;

    // RAW Address Hazard tracking control knob
    bit enable_raw_hazard_check;

    // In-flight active write address range tracking (zero structs: parallel primitive queues)
    protected bit [ADDR_WIDTH-1:0]            active_wr_start_q[$];
    protected bit [ADDR_WIDTH-1:0]            active_wr_end_q[$];
    protected bit [`AXI_DEFAULT_ID_WIDTH-1:0] active_wr_id_q[$];

    // Deferred read queue for RAW hazard resolution
    protected axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) deferred_rd_q[$];

    // Virtual interface handle cached from p_sequencer in body()
    protected virtual axi_slave_if#(ADDR_WIDTH, DATA_WIDTH) vif;

    constraint c_resp_defaults {
        soft default_bresp == OKAY;
        soft default_rresp == OKAY;
    }

    // Constructor
    function new(string name = "axi_slave_base_seq");
        super.new(name);
        default_bresp           = OKAY;
        default_rresp           = OKAY;
        enable_raw_hazard_check = 1'b1;
    endfunction

    // Address Range & Overlap Helpers

    // Computes start and end byte address of a transaction burst footprint
    virtual function void get_burst_range(
        input  axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item,
        output bit [ADDR_WIDTH-1:0] start_addr,
        output bit [ADDR_WIDTH-1:0] end_addr
    );
        logic [63:0] s64, e64;
        axi_compute_burst_range(64'(item.axi_addr), item.axi_len, item.axi_size, item.axi_burst,
                                ADDR_WIDTH, s64, e64);
        start_addr = s64[ADDR_WIDTH-1:0];
        end_addr   = e64[ADDR_WIDTH-1:0];
    endfunction

    // Evaluates whether two byte address intervals [s1, e1] and [s2, e2] overlap
    virtual function bit check_range_overlap(
        bit [ADDR_WIDTH-1:0] s1, bit [ADDR_WIDTH-1:0] e1,
        bit [ADDR_WIDTH-1:0] s2, bit [ADDR_WIDTH-1:0] e2
    );
        return axi_ranges_overlap(64'(s1), 64'(e1), 64'(s2), 64'(e2));
    endfunction

    // Checks if a given read burst overlaps with any currently in-flight write burst
    virtual function bit has_write_hazard(bit [ADDR_WIDTH-1:0] rd_start, bit [ADDR_WIDTH-1:0] rd_end);
        if (!enable_raw_hazard_check) return 1'b0;
        if (p_sequencer != null)
            return p_sequencer.has_write_hazard(rd_start, rd_end);
        for (int unsigned i = 0; i < active_wr_start_q.size(); i++) begin
            if (check_range_overlap(rd_start, rd_end, active_wr_start_q[i], active_wr_end_q[i]))
                return 1'b1;
        end
        return 1'b0;
    endfunction

    // Virtual Hook Methods

    // Storage write hook: commits write burst payload to backing memory storage
    virtual function void hook_storage_write(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        if (p_sequencer != null && p_sequencer.storage != null) begin
            p_sequencer.storage.write_burst(
                req.axi_addr,
                req.axi_len,
                req.axi_size,
                req.axi_burst,
                req.axi_data,
                req.axi_wstrb
            );
        end
    endfunction

    // Storage read hook: fetches read data payload from backing memory storage
    virtual function void hook_storage_read(
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req,
        ref bit [DATA_WIDTH-1:0] data[],
        ref axi_resp_e rresp[]
    );
        if (p_sequencer != null && p_sequencer.storage != null) begin
            p_sequencer.storage.read_burst(
                req.axi_addr,
                req.axi_len,
                req.axi_size,
                req.axi_burst,
                data,
                rresp
            );
        end else begin
            data  = new[req.axi_len + 1];
            rresp = new[req.axi_len + 1];
            for (int unsigned i = 0; i <= req.axi_len; i++) begin
                data[i]  = '0;
                rresp[i] = OKAY;
            end
        end
    endfunction

    // Write response status hook (overrideable for SLVERR / DECERR error injection)
    virtual function axi_resp_e hook_get_bresp(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        return default_bresp;
    endfunction

    // Read response status hook (overrideable for per-beat error injection)
    virtual function axi_resp_e hook_get_rresp(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req, int unsigned beat_idx);
        return default_rresp;
    endfunction

    // Response latency hooks (overrideable for specialized delay profiles)
    virtual function int unsigned hook_bvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        if (p_sequencer != null && p_sequencer.agent_config != null && p_sequencer.agent_config.get_enable_drive_delays())
            return $urandom_range(0, 2);
        return 0;
    endfunction

    virtual function int unsigned hook_rvalid_delay(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req, int unsigned beat_idx);
        if (p_sequencer != null && p_sequencer.agent_config != null && p_sequencer.agent_config.get_enable_drive_delays())
            return $urandom_range(0, 2);
        return 0;
    endfunction

    // Response Construction & Dispatch Helpers

    // Dispatches a completed read response transaction to the driver
    virtual task dispatch_read_response(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) rsp;

        rsp = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("slv_rd_rsp");
        rsp.copy(req);

        hook_storage_read(req, rsp.axi_data, rsp.axi_rresp);

        // Apply hook-defined read response status and per-beat RVALID latency
        rsp.rvalid_delay = new[req.axi_len + 1];
        rsp.is_error     = 1'b0;
        for (int unsigned b = 0; b <= req.axi_len; b++) begin
            axi_resp_e hooked_rresp;
            hooked_rresp = hook_get_rresp(req, b);
            if (hooked_rresp != OKAY)
                rsp.axi_rresp[b] = hooked_rresp;
            if (rsp.axi_rresp[b] != OKAY)
                rsp.is_error = 1'b1;
            rsp.rvalid_delay[b] = hook_rvalid_delay(req, b);
        end

        `uvm_info(get_name(), $sformatf("Slave Sequence dispatching READ response: id=0x%0x addr=0x%08h len=%0d at %0t",
                                        rsp.axi_id, rsp.axi_addr, rsp.axi_len, $realtime), UVM_HIGH)

        start_item(rsp);
        finish_item(rsp);
    endtask

    // Checks if an older deferred read with the same AXI ID exists ahead of max_idx (ARM A5.3)
    virtual function bit has_older_deferred_same_id(
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] id,
        int unsigned max_idx
    );
        int unsigned limit = (max_idx < deferred_rd_q.size()) ? max_idx : deferred_rd_q.size();
        for (int unsigned i = 0; i < limit; i++) begin
            if (deferred_rd_q[i].axi_id == id)
                return 1'b1;
        end
        return 1'b0;
    endfunction

    // Direct drain: inspects deferred read queue after a write commits to storage and releases matching reads
    virtual task drain_matching_deferred_reads(bit [ADDR_WIDTH-1:0] wr_start, bit [ADDR_WIDTH-1:0] wr_end);
        for (int unsigned idx = 0; idx < deferred_rd_q.size(); ) begin
            bit [ADDR_WIDTH-1:0] rd_start, rd_end;
            axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) candidate_rd;
            candidate_rd = deferred_rd_q[idx];
            get_burst_range(candidate_rd, rd_start, rd_end);

            // Preserve same-ID ordering (ARM A5.3): never allow a newer same-ID read to overtake an older deferred read
            if (!has_write_hazard(rd_start, rd_end) && !has_older_deferred_same_id(candidate_rd.axi_id, idx)) begin
                `uvm_info(get_name(), $sformatf("RAW Hazard cleared: unblocking deferred READ id=0x%0x addr=0x%08h at %0t",
                                                candidate_rd.axi_id, candidate_rd.axi_addr, $realtime), UVM_MEDIUM)
                // Remove BEFORE blocking start_item/finish_item so parallel loops cannot re-visit this item
                void'(deferred_rd_q.delete(idx));
                dispatch_read_response(candidate_rd);
            end else
                idx++;
        end
    endtask

    // Parallel Execution Worker Loops

    // Write Channel Processor
    virtual task process_write_loop();
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) wr_req;
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) wr_rsp;
        bit [ADDR_WIDTH-1:0] wr_start, wr_end;

        forever begin
            // Unblock FIFO get on reset so sequencer FIFO flush cannot stall this loop
            wr_req = null;
            if (vif != null) begin
                fork
                    begin : wait_wr_item
                        p_sequencer.pending_wr_fifo.get(wr_req);
                    end
                    begin : wait_wr_reset
                        @(vif.mon_cb iff (vif.reset_n === 1'b0));
                    end
                join_any
                disable fork;
            end else
                p_sequencer.pending_wr_fifo.get(wr_req);

            // If interrupted by reset, hold until reset deasserts before continuing
            if (wr_req == null) begin
                if (vif != null)
                    @(vif.mon_cb iff (vif.reset_n === 1'b1));
                continue;
            end

            get_burst_range(wr_req, wr_start, wr_end);

            // Register in-flight write range for RAW hazard tracking
            active_wr_start_q.push_back(wr_start);
            active_wr_end_q.push_back(wr_end);
            active_wr_id_q.push_back(wr_req.axi_id);

            `uvm_info(get_name(), $sformatf("Slave Sequence processing WRITE: id=0x%0x addr=0x%08h len=%0d range=[0x%0h..0x%0h] at %0t",
                                            wr_req.axi_id, wr_req.axi_addr, wr_req.axi_len, wr_start, wr_end, $realtime), UVM_HIGH)

            // Commit data to backing memory
            hook_storage_write(wr_req);

            // Unregister active write range from sequencer (ID-matched first)
            if (p_sequencer != null)
                p_sequencer.unregister_in_flight_write(wr_start, wr_end, 1'b1, wr_req.axi_id);

            // Unregister active write range (ID-matched first with range fallback)
            begin
                bit local_unreg = 1'b0;
                for (int unsigned i = 0; i < active_wr_start_q.size(); i++) begin
                    if (active_wr_start_q[i] == wr_start && active_wr_end_q[i] == wr_end && active_wr_id_q[i] == wr_req.axi_id) begin
                        active_wr_start_q.delete(i);
                        active_wr_end_q.delete(i);
                        active_wr_id_q.delete(i);
                        local_unreg = 1'b1;
                        break;
                    end
                end
                if (!local_unreg) begin
                    for (int unsigned i = 0; i < active_wr_start_q.size(); i++) begin
                        if (active_wr_start_q[i] == wr_start && active_wr_end_q[i] == wr_end) begin
                            active_wr_start_q.delete(i);
                            active_wr_end_q.delete(i);
                            active_wr_id_q.delete(i);
                            break;
                        end
                    end
                end
            end

            // Drain matching deferred reads with fresh data committed to memory
            drain_matching_deferred_reads(wr_start, wr_end);

            // Construct and dispatch write response item
            wr_rsp = axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("slv_wr_rsp");
            wr_rsp.copy(wr_req);
            wr_rsp.axi_bresp    = hook_get_bresp(wr_req);
            wr_rsp.is_error     = (wr_rsp.axi_bresp != OKAY);
            wr_rsp.bvalid_delay = hook_bvalid_delay(wr_req);

            start_item(wr_rsp);
            finish_item(wr_rsp);
        end
    endtask

    // Read Channel Processor
    virtual task process_read_loop();
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) rd_req;
        bit [ADDR_WIDTH-1:0] rd_start, rd_end;

        forever begin
            // Unblock FIFO get on reset so sequencer FIFO flush cannot stall this loop
            rd_req = null;
            if (vif != null) begin
                fork
                    begin : wait_rd_item
                        p_sequencer.pending_rd_fifo.get(rd_req);
                    end
                    begin : wait_rd_reset
                        @(vif.mon_cb iff (vif.reset_n === 1'b0));
                    end
                join_any
                disable fork;
            end else
                p_sequencer.pending_rd_fifo.get(rd_req);

            // If interrupted by reset, hold until reset deasserts before continuing
            if (rd_req == null) begin
                if (vif != null)
                    @(vif.mon_cb iff (vif.reset_n === 1'b1));
                continue;
            end

            get_burst_range(rd_req, rd_start, rd_end);

            // Check for RAW address collision or older deferred read with the same ARID (ARM A5.3)
            if (has_write_hazard(rd_start, rd_end) ||
                has_older_deferred_same_id(rd_req.axi_id, deferred_rd_q.size())) begin
                `uvm_info(get_name(), $sformatf("RAW Hazard detected: deferring READ id=0x%0x addr=0x%08h len=%0d range=[0x%0h..0x%0h] at %0t",
                                                rd_req.axi_id, rd_req.axi_addr, rd_req.axi_len, rd_start, rd_end, $realtime), UVM_MEDIUM)
                deferred_rd_q.push_back(rd_req);
            end else
                dispatch_read_response(rd_req);
        end
    endtask

    // Reset watcher: synchronizes to VIF reset assertion and flushes in-flight hazard state
    virtual task reset_watcher();
        if (vif != null) begin
            forever begin
                @(vif.mon_cb iff (vif.reset_n === 1'b0));
                `uvm_info(get_name(), "Observed reset assertion in reactive sequence, flushing RAW hazard queues", UVM_LOW)
                active_wr_start_q.delete();
                active_wr_end_q.delete();
                active_wr_id_q.delete();
                deferred_rd_q.delete();
                @(vif.mon_cb iff (vif.reset_n === 1'b1));
                @(vif.mon_cb);
            end
        end
    endtask

    // Pre-start hook: ensure leaf name is never empty if started anonymously
    virtual task pre_start();
        super.pre_start();
        if (get_name() == "")
            set_name("slave_seq");
    endtask

    // Main sequence body: executes write and read loops concurrently
    virtual task body();
        if (p_sequencer == null) begin
            `uvm_fatal("NO_P_SEQ", "axi_slave_base_seq started on null or incompatible p_sequencer!")
            return;
        end

        if (p_sequencer.agent_config != null)
            vif = p_sequencer.agent_config.get_vif();

        `uvm_info(get_name(), "Slave reactive base sequence active with RAW hazard interlock", UVM_LOW)

        fork
            process_write_loop();
            process_read_loop();
            reset_watcher();
        join
    endtask

endclass

`endif
