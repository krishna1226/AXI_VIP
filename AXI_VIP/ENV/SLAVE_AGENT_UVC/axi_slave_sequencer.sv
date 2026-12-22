//------------------------------------------------------------------------------
// File        : axi_slave_sequencer.sv
// Component   : axi_slave_sequencer
// Package     : axi_slave_pkg
// Role        : Slave Sequencer
// Mode        : Bus Protocol (Parameterized addr and data)
// Author      : krishna.p
// Description : Reactive slave sequencer pairing incoming requests with response items
//               featuring dual-channel FIFOs and reset-aware FIFO flushing
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_SEQUENCER_SV
`define AXI_SLAVE_SEQUENCER_SV

`uvm_analysis_imp_decl(_aw)

class axi_slave_sequencer #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_sequencer#(.REQ(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)));

    // TLM FIFOs and analysis imp declarations
    uvm_tlm_fifo#(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)) pending_req_fifo;
    uvm_tlm_fifo#(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)) pending_wr_fifo;
    uvm_tlm_fifo#(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH)) pending_rd_fifo;
    uvm_analysis_imp#(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH), axi_slave_sequencer#(ADDR_WIDTH, DATA_WIDTH)) req_imp;
    uvm_analysis_imp_aw#(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH), axi_slave_sequencer#(ADDR_WIDTH, DATA_WIDTH)) aw_imp;

    // Storage and configuration handles
    axi_slave_storage#(ADDR_WIDTH, DATA_WIDTH) storage;
    axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH) agent_config;
    protected int unsigned fifo_depth = 0;
    protected int unsigned fifo_overflow_count = 0;

    // In-flight active write address range tracking for RAW hazard detection (zero structs)
    protected bit [ADDR_WIDTH-1:0]            active_wr_start_q[$];
    protected bit [ADDR_WIDTH-1:0]            active_wr_end_q[$];
    protected bit [`AXI_DEFAULT_ID_WIDTH-1:0] active_wr_id_q[$];

    `uvm_component_param_utils(axi_slave_sequencer#(ADDR_WIDTH, DATA_WIDTH))

    // Constructor
    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
        req_imp = new("req_imp", this);
        aw_imp  = new("aw_imp", this);
    endfunction

    // FIFO depth setter: must be called before build_phase instantiates FIFOs with new()
    virtual function void set_fifo_depth(int unsigned depth);
        if(pending_req_fifo != null) begin
            `uvm_error("FIFO_RESIZE", "set_fifo_depth() must be called BEFORE build_phase / FIFO new() instantiation!")
            return;
        end
        fifo_depth = depth;
    endfunction

    // FIFO depth getter
    virtual function int unsigned get_fifo_depth();
        return fifo_depth;
    endfunction

    // FIFO overflow counter accessors
    virtual function int unsigned get_fifo_overflow_count();
        return fifo_overflow_count;
    endfunction

    virtual function void reset_fifo_overflow_count();
        fifo_overflow_count = 0;
    endfunction

    protected virtual function void report_fifo_overflow(
        string fifo_name,
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item
    );
        string msg;
        fifo_overflow_count++;
        msg = $sformatf("Slave sequencer FIFO '%0s' full (depth=%0d, ovf_count=%0d); dropping request id=0x%0x addr=0x%08h",
                        fifo_name, fifo_depth, fifo_overflow_count, item.axi_id, item.axi_addr);
        if (agent_config != null && agent_config.get_fifo_overflow_fatal()) begin
            `uvm_fatal("SLV_FIFO_OVF", msg)
        end else begin
            `uvm_warning("SLV_FIFO_OVF", msg)
        end
    endfunction

    // Storage accessors
    virtual function void set_storage(axi_slave_storage#(ADDR_WIDTH, DATA_WIDTH) s);
        storage = s;
    endfunction

    virtual function axi_slave_storage#(ADDR_WIDTH, DATA_WIDTH) get_storage();
        return storage;
    endfunction

    // Configuration accessors
    virtual function void set_agent_config(axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH) cfg);
        agent_config = cfg;
    endfunction

    virtual function axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH) get_agent_config();
        return agent_config;
    endfunction

    // Build phase
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        // Ensure fifo_depth override from uvm_config_db is captured before FIFO instantiation
        void'(uvm_config_db#(int unsigned)::get(this, "", "fifo_depth", fifo_depth));

        // Attempt to retrieve agent_config if not directly assigned by agent
        if (agent_config == null)
            void'(uvm_config_db#(axi_slave_agent_config#(ADDR_WIDTH, DATA_WIDTH))::get(this, "", "agent_config", agent_config));

        // Instantiate pending FIFOs with pre-configured fifo_depth
        pending_req_fifo = new("pending_req_fifo", this, fifo_depth);
        pending_wr_fifo  = new("pending_wr_fifo",  this, fifo_depth);
        pending_rd_fifo  = new("pending_rd_fifo",  this, fifo_depth);

        // Storage configuration (default instance created if not overridden via uvm_config_db)
        if(!uvm_config_db#(axi_slave_storage#(ADDR_WIDTH, DATA_WIDTH))::get(this, "", "storage", storage))
            storage = axi_slave_storage#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("storage");
    endfunction

    // Analysis imp write callback: routes incoming requests to channel FIFOs
    virtual function void write(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item);
        if (item == null) return;

        // unified FIFO routing
        void'(pending_req_fifo.try_put(item));

        // Channel-specific FIFO routing for full-duplex parallel processing
        if (item.axi_kind == WRITE) begin
            if (pending_wr_fifo.is_full())
                report_fifo_overflow("pending_wr_fifo", item);
            void'(pending_wr_fifo.try_put(item));
        end else if (item.axi_kind == READ) begin
            if (pending_rd_fifo.is_full())
                report_fifo_overflow("pending_rd_fifo", item);
            void'(pending_rd_fifo.try_put(item));
        end

        `uvm_info(get_name(), $sformatf("Slave Sequencer queued request: kind=%s id=0x%0x addr=0x%08h len=%0d at %0t",
                                        item.axi_kind.name(), item.axi_id, item.axi_addr, item.axi_len, $realtime), UVM_HIGH)
    endfunction

    // Analysis imp write callback for early AW address phase
    virtual function void write_aw(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item);
        if (item == null) return;
        register_in_flight_write(item);
    endfunction

    // Computes accurate AXI burst address range [start_addr .. end_addr] with saturation clamp
    virtual function void get_burst_range(
        input  axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item,
        output bit [ADDR_WIDTH-1:0] s_addr,
        output bit [ADDR_WIDTH-1:0] e_addr
    );
        longint unsigned num_bytes;
        longint unsigned total_bytes;
        bit [ADDR_WIDTH:0] aligned_addr_ext;
        bit [ADDR_WIDTH:0] end_ext;
        bit [ADDR_WIDTH:0] max_addr_ext;

        num_bytes        = 64'd1 << item.axi_size;
        total_bytes      = (64'd1 + longint'(item.axi_len)) * num_bytes;
        aligned_addr_ext = ({1'b0, item.axi_addr} / num_bytes) * num_bytes;
        max_addr_ext     = {1'b0, {ADDR_WIDTH{1'b1}}};

        if (item.axi_burst == FIXED) begin
            s_addr  = item.axi_addr;
            end_ext = (num_bytes > 0) ? (aligned_addr_ext + num_bytes - 1) : {1'b0, s_addr};
        end else if (item.axi_burst == WRAP && total_bytes > 0) begin
            bit [ADDR_WIDTH:0] wrap_base = ({1'b0, item.axi_addr} / total_bytes) * total_bytes;
            s_addr  = wrap_base[ADDR_WIDTH-1:0];
            end_ext = wrap_base + total_bytes - 1;
        end else begin
            s_addr  = item.axi_addr;
            end_ext = (total_bytes > 0) ? (aligned_addr_ext + total_bytes - 1) : {1'b0, s_addr};
        end

        if (end_ext > max_addr_ext) begin
            e_addr = {ADDR_WIDTH{1'b1}};
        end else
            e_addr = end_ext[ADDR_WIDTH-1:0];
    endfunction

    // Registers in-flight write address range upon AW handshake
    virtual function void register_in_flight_write(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) item);
        bit [ADDR_WIDTH-1:0] s_addr, e_addr;
        get_burst_range(item, s_addr, e_addr);
        active_wr_start_q.push_back(s_addr);
        active_wr_end_q.push_back(e_addr);
        active_wr_id_q.push_back(item.axi_id);
        `uvm_info(get_name(), $sformatf("Sequencer registered AW hazard range: [0x%08h..0x%08h] id=0x%0x at %0t",
                                        s_addr, e_addr, item.axi_id, $realtime), UVM_HIGH)
    endfunction

    // Unregisters in-flight write address range after commit to storage (ID-matched first, range fallback)
    virtual function void unregister_in_flight_write(
        bit [ADDR_WIDTH-1:0] s_addr,
        bit [ADDR_WIDTH-1:0] e_addr,
        bit match_id = 1'b0,
        bit [`AXI_DEFAULT_ID_WIDTH-1:0] wr_id = '0
    );
        bit unregistered = 1'b0;
        for (int unsigned i = 0; i < active_wr_start_q.size(); i++) begin
            if (active_wr_start_q[i] == s_addr && active_wr_end_q[i] == e_addr &&
                (!match_id || active_wr_id_q[i] == wr_id)) begin
                active_wr_start_q.delete(i);
                active_wr_end_q.delete(i);
                active_wr_id_q.delete(i);
                unregistered = 1'b1;
                `uvm_info(get_name(), $sformatf("Sequencer unregistered AW hazard range: [0x%08h..0x%08h] id=0x%0x at %0t",
                                                s_addr, e_addr, wr_id, $realtime), UVM_HIGH)
                break;
            end
        end
        if (match_id && !unregistered) begin
            for (int unsigned i = 0; i < active_wr_start_q.size(); i++) begin
                if (active_wr_start_q[i] == s_addr && active_wr_end_q[i] == e_addr) begin
                    active_wr_start_q.delete(i);
                    active_wr_end_q.delete(i);
                    active_wr_id_q.delete(i);
                    `uvm_info(get_name(), $sformatf("Sequencer unregistered AW hazard range (fallback): [0x%08h..0x%08h] at %0t",
                                                    s_addr, e_addr, $realtime), UVM_HIGH)
                    break;
                end
            end
        end
    endfunction

    // Checks if read interval overlaps any active in-flight write
    virtual function bit has_write_hazard(bit [ADDR_WIDTH-1:0] rd_start, bit [ADDR_WIDTH-1:0] rd_end);
        for (int unsigned i = 0; i < active_wr_start_q.size(); i++) begin
            if (!((rd_end < active_wr_start_q[i]) || (rd_start > active_wr_end_q[i])))
                return 1'b1;
        end
        return 1'b0;
    endfunction

    // Run phase: reset-aware FIFO flushing using clocking block edge synchronization (zero wait/while)
    virtual task run_phase(uvm_phase phase);
        super.run_phase(phase);

        if (agent_config != null && agent_config.get_vif() != null) begin
            virtual axi_slave_if#(ADDR_WIDTH, DATA_WIDTH) vif = agent_config.get_vif();
            forever begin
                @(vif.drv_cb iff (vif.reset_n === 1'b0));
                `uvm_info(get_name(), "Reset asserted on VIF, flushing reactive slave FIFOs and hazard tables", UVM_LOW)
                pending_req_fifo.flush();
                pending_wr_fifo.flush();
                pending_rd_fifo.flush();
                active_wr_start_q.delete();
                active_wr_end_q.delete();
                active_wr_id_q.delete();
                if (storage != null)
                    storage.clear();
                @(vif.drv_cb iff (vif.reset_n === 1'b1));
                @(vif.drv_cb);
            end
        end
    endtask

endclass

`endif
