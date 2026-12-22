//------------------------------------------------------------------------------
// File        : axi_slave_item_base.sv
// Component   : axi_slave_item_base
// Package     : axi_slave_pkg
// Role        : Slave Base Item
// Author      : krishna.p
// Description : Base transaction item with protocol parameters and UVM automation methods
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_ITEM_BASE_SV
`define AXI_SLAVE_ITEM_BASE_SV

class axi_slave_item_base #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_sequence_item;

    `uvm_object_param_utils(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH))

    // Bus transaction fields
    rand axi_trans_kind_e                axi_kind;
    rand bit [ADDR_WIDTH-1:0]            axi_addr;
    rand bit [7:0]                       axi_len;
    rand bit [2:0]                       axi_size;
    rand axi_burst_e                     axi_burst;
    rand bit [DATA_WIDTH-1:0]            axi_data[];
    rand bit [(DATA_WIDTH/8)-1:0]        axi_wstrb[];
    rand bit [`AXI_DEFAULT_ID_WIDTH-1:0] axi_id;
    rand bit [`AXI_DEFAULT_ID_WIDTH-1:0] axi_wid;
    rand axi_resp_e                      axi_bresp;
    rand axi_resp_e                      axi_rresp[];
    rand axi_version_e                   protocol_version;

    // Cycle-accurate timing and status metadata
    realtime                             start_time;
    realtime                             end_time;
    bit                                  is_error;
    int unsigned                         bvalid_delay;
    int unsigned                         rvalid_delay[];

    // AXI burst sizing rule: total transfers equals axi_len + 1 beats.
    // Allocates write strobes exclusively for writes and read responses for reads.
    constraint c_payload_size {
        axi_data.size() == axi_len + 1;
        if (axi_kind == WRITE) {
            axi_wstrb.size() == axi_len + 1;
        } else {
            axi_wstrb.size() == 0;
        }
        if (axi_kind == READ) {
            axi_rresp.size() == axi_len + 1;
        } else {
            axi_rresp.size() == 0;
        }
    }

    // Soft-defaults all active write byte lanes to 1 for full-width writes.
    // Can be overridden with inline constraints for sparse or unaligned writes.
    constraint c_wstrb_default {
        if (axi_kind == WRITE) {
            foreach (axi_wstrb[i]) {
                soft axi_wstrb[i] == '1;
            }
        }
    }

    // AXI transfer size (2^axi_size bytes) cannot exceed physical data bus width.
    constraint c_burst_size {
        (1 << axi_size) <= (DATA_WIDTH / 8);
    }

    // AXI burst length bounds:
    // AXI3 and FIXED bursts max 16 beats (axi_len <= 15); WRAP bursts must be 2, 4, 8, or 16 beats; AXI4 INCR max 256 beats.
    constraint c_burst_len {
        if (protocol_version == AXI3) {
            axi_len <= 15;
        }
        if (axi_burst == FIXED) {
            axi_len <= 15;
        }
        if (axi_burst == WRAP) {
            axi_len inside {1, 3, 7, 15};
        }
        if (axi_burst == INCR && protocol_version == AXI4) {
            axi_len <= 255;
        }
    }

    // AXI 4KB boundary rule: INCR bursts must not cross a 4KB address boundary to prevent accessing multiple slaves.
    constraint c_4k_boundary {
        if (axi_burst == INCR) {
            ((axi_addr & 12'hFFF) + ((axi_len + 1) << axi_size)) <= 4096;
        }
    }

    // Soft-defaults write response (axi_bresp) and read responses (axi_rresp) to OKAY; overridable for error injection.
    constraint c_resp_default {
        soft axi_bresp == OKAY;
        foreach (axi_rresp[i]) {
            soft axi_rresp[i] == OKAY;
        }
    }

    // Default protocol version soft constraint: defaults to centralized AXI4
    constraint c_protocol_default {
        soft protocol_version == AXI_DEFAULT_VERSION;
    }

    // Write data channel WID matches AWID for AXI3; omitted/0 in AXI4
    constraint c_wid_match {
        if (protocol_version == AXI3 && axi_kind == WRITE) {
            axi_wid == axi_id;
        } else {
            soft axi_wid == '0;
        }
    }

    // Constructor
    function new(string name = "");
        super.new(name);
        protocol_version = AXI4;
        axi_len          = '0;
        axi_size         = (DATA_WIDTH >= 32) ? 3'd2 : $clog2(DATA_WIDTH / 8);
        axi_burst        = INCR;
        axi_kind         = WRITE;
        axi_bresp        = OKAY;
        bvalid_delay     = 0;
        axi_data         = new[1];
        axi_wstrb        = new[1];
        axi_wstrb[0]     = '1;
    endfunction

    // Standard UVM overrides
    virtual function string convert2string();
        string s;
        realtime duration;
        string resp_name = (axi_kind == WRITE) ? axi_bresp.name() : "N/A";
        s = "\n+---------------------------------------------------------------------------------+\n";
        s = {s, $sformatf("| AXI%0d %-5s | ID:0x%0x | ADDR:0x%08h | BURST:%-4s | LEN:%0d (%0d beats) | SIZE:%0dB\n",
                      (protocol_version == AXI3) ? 3 : 4,
                      axi_kind.name(), axi_id, axi_addr, axi_burst.name(), axi_len, axi_len + 1, (1 << axi_size))};
        if (axi_kind == WRITE) begin
            if (protocol_version == AXI3) begin
                s = {s, $sformatf("| WID:0x%0x | BRESP:%-6s\n", axi_wid, resp_name)};
            end else
                s = {s, $sformatf("| BRESP:%-6s\n", resp_name)};
        end
        s = {s, "+------+--------------------+--------+--------------------------------------------+\n"};
        if (axi_kind == WRITE) begin
            s = {s, "| Beat |        DATA        |  STRB  | FLAGS                                      |\n"};
            s = {s, "+------+--------------------+--------+--------------------------------------------+\n"};
            for (int unsigned i = 0; i < axi_data.size(); i++) begin
                string flags_s = (i == axi_data.size() - 1) ? "WLAST" : "";
                bit [(DATA_WIDTH/8)-1:0] strb_val = (i < axi_wstrb.size()) ? axi_wstrb[i] : '0;
                s = {s, $sformatf("|  #%-2d | 0x%016h |  0x%02h  | %-42s |\n", i, axi_data[i], strb_val, flags_s)};
            end
        end 
        else begin
            s = {s, "| Beat |        DATA        | RRESP  | FLAGS                                      |\n"};
            s = {s, "+------+--------------------+--------+--------------------------------------------+\n"};
            for (int unsigned i = 0; i < axi_data.size(); i++) begin
                string flags_s = (i == axi_data.size() - 1) ? "RLAST" : "";
                string rresp_s = (i < axi_rresp.size()) ? axi_rresp[i].name() : "OKAY";
                s = {s, $sformatf("|  #%-2d | 0x%016h | %-6s | %-42s |\n", i, axi_data[i], rresp_s, flags_s)};
            end
        end
        s = {s, "+------+--------------------+--------+--------------------------------------------+\n"};
        if (end_time > 0 && end_time >= start_time) begin
            duration = end_time - start_time;
            s = {s, $sformatf("| TIMING: start=%0t | end=%0t | duration=%0t | is_error=%0b\n", start_time, end_time, duration, is_error)};
        end else
            s = {s, $sformatf("| TIMING: start=%0t | end=IN_FLIGHT | duration=N/A | is_error=%0b\n", start_time, is_error)};
        s = {s, "+---------------------------------------------------------------------------------+"};
        return s;
    endfunction

    virtual function void do_copy(uvm_object rhs);
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) rhs_;
        if (!$cast(rhs_, rhs)) begin
            `uvm_error("DO_COPY", "Cast failed in do_copy")
            return;
        end
        super.do_copy(rhs);
        this.axi_kind         = rhs_.axi_kind;
        this.axi_addr         = rhs_.axi_addr;
        this.axi_len          = rhs_.axi_len;
        this.axi_size         = rhs_.axi_size;
        this.axi_burst        = rhs_.axi_burst;
        this.axi_data         = rhs_.axi_data;
        this.axi_wstrb        = rhs_.axi_wstrb;
        this.axi_id           = rhs_.axi_id;
        this.axi_wid          = rhs_.axi_wid;
        this.axi_bresp        = rhs_.axi_bresp;
        this.axi_rresp        = rhs_.axi_rresp;
        this.protocol_version = rhs_.protocol_version;
        this.start_time       = rhs_.start_time;
        this.end_time         = rhs_.end_time;
        this.is_error         = rhs_.is_error;
        this.bvalid_delay     = rhs_.bvalid_delay;
        this.rvalid_delay     = rhs_.rvalid_delay;
    endfunction

    virtual function void do_print(uvm_printer printer);
        super.do_print(printer);
        printer.print_string("transaction_view", convert2string());
        printer.print_time("start_time", start_time);
        printer.print_time("end_time", end_time);
        printer.print_field("is_error", is_error, 1, UVM_BIN);
    endfunction

endclass

`endif
