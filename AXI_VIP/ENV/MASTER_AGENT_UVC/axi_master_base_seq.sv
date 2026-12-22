//------------------------------------------------------------------------------
// File        : axi_master_base_seq.sv
// Component   : axi_master_base_seq
// Package     : axi_master_pkg
// Role        : Master Component
// Author      : krishna.p
// Description : Base sequence defining common sequence item stimulus with meaningful strobe calculation
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_BASE_SEQ_SV
`define AXI_MASTER_BASE_SEQ_SV

class axi_master_base_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_sequence#(.REQ(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)));

    `uvm_object_param_utils(axi_master_base_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Knobs for simple stimulus generation
    rand int unsigned                    num_trans;
    rand bit [ADDR_WIDTH-1:0]            base_addr;
    rand bit [7:0]                       burst_len;
    rand bit [2:0]                       burst_size;
    rand bit [`AXI_DEFAULT_ID_WIDTH-1:0] trans_id;
    rand axi_burst_e                     burst_type;
    axi_burst_e                          burst_types[$];
    bit [2:0]                            burst_sizes[$];
    rand bit                             random_id;
    bit                                  enable_strb_table;
    rand axi_strb_mode_e                 strb_mode;
    rand axi_seq_mode_e                  seq_mode;
    axi_version_e                        seq_version;

    constraint c_default_knobs {
        soft num_trans   == 6;
        soft base_addr inside {['h1000 : 'h2000]};
        soft burst_len   == 3;
        soft burst_size  == $clog2(DATA_WIDTH / 8);
        soft trans_id    == 0;
        soft burst_type  == INCR;
        soft random_id   == 0;
        soft strb_mode   == STRB_FULL;
        soft seq_mode    == SEQ_PAIRS;
    }

    // AXI FIXED bursts burst length must be 1 to 16 transfers
    constraint c_fixed_knobs {
        if (burst_type == FIXED) {
            burst_len <= 15;
        }
    }

    // AXI WRAP bursts burst length must be 2, 4, 8, or 16 transfers
    constraint c_wrap_knobs {
        if (burst_type == WRAP) {
            burst_len inside {1, 3, 7, 15};
        }
    }

    // Constructor
    function new(string name = "axi_master_base_seq");
        super.new(name);
        num_trans   = 2;
        base_addr   = 'h1000;
        burst_len   = 0;
        burst_size  = $clog2(DATA_WIDTH / 8);
        trans_id    = 0;
        burst_type  = INCR;
        burst_types.delete();
        burst_sizes.delete();
        random_id   = 0;
        enable_strb_table = 1'b0;
        strb_mode   = STRB_FULL;
        seq_mode    = SEQ_PAIRS;
        seq_version = AXI_DEFAULT_VERSION;
    endfunction

    protected function axi_version_e resolve_protocol_version();
        axi_master_sequencer#(ADDR_WIDTH, DATA_WIDTH) m_sqr;
        if (m_sequencer != null && $cast(m_sqr, m_sequencer) && m_sqr.agent_config != null)
            return m_sqr.agent_config.get_version();
        return seq_version;
    endfunction

    // Testcase writer convenience function to toggle WSTRB calculation table display
    virtual function void display_strb_table(bit enable = 1'b1);
        enable_strb_table = enable;
    endfunction

    // Write transaction helper task
    virtual task write_trans(
        input  bit [ADDR_WIDTH-1:0]          t_addr,
        input  bit [DATA_WIDTH-1:0]          t_data[] = null,
        input  bit [(DATA_WIDTH/8)-1:0]      t_wstrb[] = null,
        input  bit [7:0]                     t_len = 0,
        input  bit [2:0]                     t_size = $clog2(DATA_WIDTH / 8),
        output axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item
    );
        axi_version_e eff_ver = resolve_protocol_version();
        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("write_item");
        start_item(item);

        if (!item.randomize() with {
            protocol_version == eff_ver;
            axi_kind  == WRITE;
            axi_addr  == t_addr;
            axi_len   == t_len;
            axi_size  == t_size;
            axi_burst == burst_type;
            axi_id    == trans_id;
            // axi_wid is intentionally omitted here: the item's own constraint
            // resolves it correctly per protocol -- AXI3: wid==id, AXI4: wid=='0.
            if (t_data.size() > 0) {
                foreach (t_data[k]) {
                    axi_data[k] == t_data[k];
                }
            }
            if (t_wstrb.size() > 0) {
                foreach (t_wstrb[k]) {
                    axi_wstrb[k] == t_wstrb[k];
                }
            }
        }) begin
            `uvm_error(get_name(), "Randomization failed in write_trans")
        end

        // Direct full-strobe assignment per beat if not explicitly provided
        if (t_wstrb.size() == 0) begin
            if (strb_mode == STRB_FULL && ((32'd1 << t_size) >= (DATA_WIDTH / 8)) && ((t_addr % (DATA_WIDTH / 8)) == 0)) begin
                for (int unsigned beat = 0; beat <= t_len; beat++)
                    item.axi_wstrb[beat] = '1; 
            end else
                item.calculate_wstrb(strb_mode);
        end

        // Conditionally print formatted WSTRB calculation table controlled by knob
        if (enable_strb_table)
            item.print_wstrb_table(strb_mode);

        foreach (item.axi_wstrb[b]) begin
            `uvm_info(get_name(), $sformatf("WSTRB calc: beat %0d/%0d addr=0x%0h size=%0d burst=%0s -> wstrb=0x%0h (mode=%0s)", 
                b, t_len, t_addr, t_size, burst_type.name(), item.axi_wstrb[b], strb_mode.name()), UVM_HIGH)
        end

        finish_item(item);
    endtask

    // Read transaction helper task
    virtual task read_trans(
        input  bit [ADDR_WIDTH-1:0] t_addr,
        input  bit [7:0]            t_len = 0,
        input  bit [2:0]            t_size = $clog2(DATA_WIDTH / 8),
        output axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item
    );
        axi_version_e eff_ver = resolve_protocol_version();
        item = axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH)::type_id::create("read_item");
        start_item(item);
        if (!item.randomize() with {
            protocol_version == eff_ver;
            axi_kind  == READ;
            axi_addr  == t_addr;
            axi_len   == t_len;
            axi_size  == t_size;
            axi_burst == burst_type;
            axi_id    == trans_id;
        }) begin
            `uvm_error(get_name(), "Randomization failed in read_trans")
        end
        finish_item(item);
    endtask

    // Sequence body: generates transactions based on seq_mode
    virtual task body();
        axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH) item;
        int unsigned var_i;
        axi_version_e eff_ver = resolve_protocol_version();

        set_response_queue_depth(-1);

        if (seq_mode == SEQ_WRITE || seq_mode == SEQ_READ) begin
            var_i = (num_trans > 0) ? num_trans : 1;
        end else
            var_i = (num_trans > 1) ? (num_trans / 2) : 1;

        `uvm_info(get_name(), $sformatf("Starting base sequence: mode=%0s var_i=%0d burst_len=%0d base_addr=0x%0h (strb_mode=%0s)", 
            seq_mode.name(), var_i, burst_len, base_addr, strb_mode.name()), UVM_LOW)

        for (int unsigned i = 0; i < var_i; i++) begin
            bit [ADDR_WIDTH-1:0] cur_addr;
            int unsigned         stride;
            bit [7:0]            cur_len;

            // Determine burst type and burst size for this transaction from preserved queues
            if (burst_types.size() > 0)
                burst_type = burst_types[i % burst_types.size()];
            if (burst_sizes.size() > 0)
                burst_size = burst_sizes[i % burst_sizes.size()];

            // If random_id enabled, generate unique random ID per transaction pair
            if (random_id)
                trans_id = $urandom();

            cur_len = burst_len;
            // Clamp AXI3 burst length to 16 beats max (len <= 15)
            if (eff_ver == AXI3 && cur_len > 15) begin
                `uvm_warning(get_name(), $sformatf("burst_len=%0d illegal for AXI3 (Section A3.4.1 max 15). Clamping to 15.", cur_len))
                cur_len = 15;
            end
            // Clamp FIXED burst length to 16 beats max (len <= 15)
            if (burst_type == FIXED && cur_len > 15) begin
                `uvm_warning(get_name(), $sformatf("burst_len=%0d illegal for FIXED burst (Section A3.4.1 max 15). Clamping to 15.", cur_len))
                cur_len = 15;
            end
            // Clamp WRAP burst length to legal {2, 4, 8, 16} beats (len inside {1, 3, 7, 15})
            if (burst_type == WRAP && !(cur_len inside {1, 3, 7, 15})) begin
                `uvm_warning(get_name(), $sformatf("burst_len=%0d illegal for WRAP burst (Section A3.4.1 requires 1, 3, 7, or 15). Clamping to 3.", cur_len))
                cur_len = 3;
            end

            stride = ((cur_len + 1) << burst_size);
            if (stride < (DATA_WIDTH / 8)) stride = (DATA_WIDTH / 8);

            // Generic non-overlapping address stride with staggered unaligned offsets:
            cur_addr = base_addr + (i * stride) + (i * 2);

            // Enforce AXI protocol address alignment rules only where required:
            // - FIXED: allows unaligned addresses (no masking)
            // - INCR:  allows unaligned addresses; clamp to prevent crossing 4KB boundary
            // - WRAP:  requires alignment to transfer size (1 << burst_size)
            if (burst_type == WRAP)
                cur_addr = cur_addr & ~((ADDR_WIDTH'(1) << burst_size) - ADDR_WIDTH'(1));
            if (burst_type == INCR && (((cur_addr & 12'hFFF) + ((cur_len + 1) << burst_size)) > 4096)) begin
                `uvm_warning(get_name(), $sformatf("cur_addr=0x%0h len=%0d size=%0d crosses 4KB boundary; aligning to 4KB base.", cur_addr, cur_len, burst_size))
                cur_addr = (cur_addr & ~ADDR_WIDTH'(12'hFFF));
            end

            `uvm_info(get_name(), $sformatf("Executing transaction %0d/%0d at addr=0x%0h (mode=%0s, burst=%0s, size=%0d, id=0x%0x, len=%0d, strb=%0s)", 
                i + 1, var_i, cur_addr, seq_mode.name(), burst_type.name(), burst_size, trans_id, cur_len, strb_mode.name()), UVM_MEDIUM)

            // Write transaction (uses default null for data and strobe)
            if (seq_mode == SEQ_WRITE || seq_mode == SEQ_PAIRS)
                write_trans(cur_addr, , , cur_len, burst_size, item);

            // Read transaction
            if (seq_mode == SEQ_READ || seq_mode == SEQ_PAIRS)
                read_trans(cur_addr, cur_len, burst_size, item);
        end

        `uvm_info(get_name(), "Base sequence completed all transactions successfully", UVM_LOW)
    endtask

endclass

`endif
