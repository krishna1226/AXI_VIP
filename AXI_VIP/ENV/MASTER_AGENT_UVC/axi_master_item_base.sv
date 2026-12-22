//------------------------------------------------------------------------------
// File        : axi_master_item_base.sv
// Component   : axi_master_item_base
// Package     : axi_master_pkg
// Role        : Master Base Item
// Author      : krishna.p
// Description : Base transaction item with protocol parameters and UVM automation methods
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_ITEM_BASE_SV
`define AXI_MASTER_ITEM_BASE_SV

class axi_master_item_base #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_sequence_item;

    `uvm_object_param_utils(axi_master_item_base#(ADDR_WIDTH, DATA_WIDTH))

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

    // AXI WRAP bursts start address must be aligned to the size of each transfer
    constraint c_wrap_align {
        if (axi_burst == WRAP) {
            (axi_addr & ((1 << axi_size) - 1)) == '0;
        }
    }

    // AXI 4KB boundary rule: INCR burst must not cross a 4KB address boundary to prevent accessing multiple slaves.
    constraint c_4k_boundary{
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

    virtual function void do_print(uvm_printer printer);
        super.do_print(printer);
        printer.print_string("transaction_view", convert2string());
        printer.print_time("start_time", start_time);
        printer.print_time("end_time", end_time);
        printer.print_field("is_error", is_error, 1, UVM_BIN);
    endfunction

    // Calculate AXI protocol write strobe (WSTRB) per beat
    virtual function void calculate_wstrb(axi_strb_mode_e mode = STRB_EXACT);
        int unsigned number_bytes = DATA_WIDTH / 8;
        int unsigned total_bytes  = (1 << axi_size) * (axi_len + 1);
        bit [ADDR_WIDTH-1:0] wrap_boundary;
        bit [ADDR_WIDTH-1:0] beat_addr;
        bit [ADDR_WIDTH-1:0] aligned_addr;

        if (axi_kind != WRITE) return;

        axi_wstrb = new[axi_len + 1];

        if (axi_burst == WRAP && total_bytes > 0)
            wrap_boundary = (axi_addr / total_bytes) * total_bytes;

        for (int unsigned beat = 0; beat <= axi_len; beat++) begin
            int unsigned lower_byte_lane;
            int unsigned upper_byte_lane;
            bit [(DATA_WIDTH/8)-1:0] exact_mask = '0;

            // Compute beat address
            if (beat == 0) begin
                beat_addr = axi_addr;
            end else begin
                case (axi_burst)
                    FIXED: beat_addr = axi_addr;
                    INCR: begin
                        aligned_addr = (axi_addr / (1 << axi_size)) * (1 << axi_size);
                        beat_addr = aligned_addr + (beat * (1 << axi_size));
                    end
                    WRAP: begin
                        bit [ADDR_WIDTH:0] wrap_end_ext;
                        bit [ADDR_WIDTH:0] beat_addr_ext;
                        aligned_addr  = (axi_addr / (1 << axi_size)) * (1 << axi_size);
                        wrap_end_ext  = {1'b0, wrap_boundary} + total_bytes;
                        beat_addr_ext = {1'b0, aligned_addr} + (beat * (1 << axi_size));
                        if (total_bytes > 0 && beat_addr_ext >= wrap_end_ext)
                            beat_addr_ext = beat_addr_ext - total_bytes;
                        beat_addr = beat_addr_ext[ADDR_WIDTH-1:0];
                    end
                    default: beat_addr = axi_addr;
                endcase
            end

            // Clamp STRB_FULL to legal active byte lanes whenever transfer is narrow or unaligned
            if (mode == STRB_FULL && ((32'd1 << axi_size) >= number_bytes) && ((beat_addr % number_bytes) == 0)) begin
                axi_wstrb[beat] = '1;
            end else begin
                // Active byte lane windows:
                // Lower_Byte_Lane = Address - (floor(Address / Number_Bytes)) * Number_Bytes
                // Upper_Byte_Lane = Aligned_Address + (2^Size - 1) - (floor(Address / Number_Bytes)) * Number_Bytes
                aligned_addr = (beat_addr / (1 << axi_size)) * (1 << axi_size);
                lower_byte_lane = beat_addr - (beat_addr / number_bytes) * number_bytes;
                upper_byte_lane = aligned_addr + (1 << axi_size) - 1 - (beat_addr / number_bytes) * number_bytes;

                for (int unsigned b = 0; b < number_bytes; b++) begin
                    if (b >= lower_byte_lane && b <= upper_byte_lane)
                        exact_mask[b] = 1'b1;
                end

                if (mode == STRB_EXACT || mode == STRB_FULL) begin
                    axi_wstrb[beat] = exact_mask;
                end else if (mode == STRB_SPARSE) begin
                    bit [(DATA_WIDTH/8)-1:0] rand_bits = $urandom();
                    axi_wstrb[beat] = exact_mask & rand_bits;
                    if (axi_wstrb[beat] == '0)
                        axi_wstrb[beat][lower_byte_lane] = 1'b1;
                end
            end
        end
    endfunction

    // Generate ASCII WSTRB calculation table
    virtual function string get_wstrb_table(axi_strb_mode_e mode = STRB_EXACT);
        string s;
        int unsigned number_bytes = DATA_WIDTH / 8;
        int unsigned total_bytes  = (1 << axi_size) * (axi_len + 1);
        bit [ADDR_WIDTH-1:0] wrap_boundary;
        bit [ADDR_WIDTH-1:0] beat_addr;
        bit [ADDR_WIDTH-1:0] aligned_addr;
        string sub_hdr;

        if (axi_kind != WRITE) return "";

        if (axi_burst == WRAP && total_bytes > 0)
            wrap_boundary = (axi_addr / total_bytes) * total_bytes;

        sub_hdr = $sformatf("ID:0x%0x | ADDR:0x%08h | BURST:%-5s | LEN:%0d (%0d beats) | SIZE:%0dB | MODE:%-10s",
                            axi_id, axi_addr, axi_burst.name(), axi_len, axi_len + 1, (1 << axi_size), mode.name());

        s = "\n+------------------------------------------------------------------------------------------------------------------+\n";
        s = {s, "| AXI WRITE STROBE (WSTRB) CALCULATION TABLE                                                                       |\n"};
        s = {s, $sformatf("| %-112s |\n", sub_hdr)};
        s = {s, "+------+--------------+--------------+------------+------------+---------------+-----------+-----------------------+\n"};
        s = {s, "| Beat |  Beat Addr   | Aligned Addr | Lower Lane | Upper Lane | Active Lanes  | WSTRB Hex |  Binary Mask (Lanes)  |\n"};
        s = {s, "+------+--------------+--------------+------------+------------+---------------+-----------+-----------------------+\n"};

        for (int unsigned beat = 0; beat <= axi_len; beat++) begin
            int unsigned lower_byte_lane;
            int unsigned upper_byte_lane;
            bit [(DATA_WIDTH/8)-1:0] strb_val;
            string bin_str = "";
            string lanes_str;
            string bin_full;

            if (beat == 0) begin
                beat_addr = axi_addr;
            end else begin
                case (axi_burst)
                    FIXED: beat_addr = axi_addr;
                    INCR: begin
                        aligned_addr = (axi_addr / (1 << axi_size)) * (1 << axi_size);
                        beat_addr = aligned_addr + (beat * (1 << axi_size));
                    end
                    WRAP: begin
                        bit [ADDR_WIDTH:0] wrap_end_ext;
                        bit [ADDR_WIDTH:0] beat_addr_ext;
                        aligned_addr  = (axi_addr / (1 << axi_size)) * (1 << axi_size);
                        wrap_end_ext  = {1'b0, wrap_boundary} + total_bytes;
                        beat_addr_ext = {1'b0, aligned_addr} + (beat * (1 << axi_size));
                        if (total_bytes > 0 && beat_addr_ext >= wrap_end_ext)
                            beat_addr_ext = beat_addr_ext - total_bytes;
                        beat_addr = beat_addr_ext[ADDR_WIDTH-1:0];
                    end
                    default: beat_addr = axi_addr;
                endcase
            end

            aligned_addr = (beat_addr / (1 << axi_size)) * (1 << axi_size);

            if (mode == STRB_FULL) begin
                lower_byte_lane = 0;
                upper_byte_lane = number_bytes - 1;
            end else begin
                lower_byte_lane = beat_addr - (beat_addr / number_bytes) * number_bytes;
                upper_byte_lane = aligned_addr + (1 << axi_size) - 1 - (beat_addr / number_bytes) * number_bytes;
            end

            strb_val = (beat < axi_wstrb.size()) ? axi_wstrb[beat] : '1;

            for (int int_b = number_bytes - 1; int_b >= 0; int_b--)
                bin_str = {bin_str, (strb_val[int_b] ? "1" : "0")};

            lanes_str = $sformatf("[%0d:%0d]", upper_byte_lane, lower_byte_lane);
            bin_full  = $sformatf("        %0d'b%s", number_bytes, bin_str);

            s = {s, $sformatf("|  #%-2d | 0x%010h | 0x%010h |     %-2d     |     %-2d     |     %-7s   |   0x%-5h | %-21s |\n",
                beat, beat_addr, aligned_addr, lower_byte_lane, upper_byte_lane, lanes_str, strb_val, bin_full)};
        end

        s = {s, "+------+--------------+--------------+------------+------------+---------------+-----------+-----------------------+"};
        return s;
    endfunction

    // Print ASCII WSTRB calculation table directly to simulation log
    virtual function void print_wstrb_table(axi_strb_mode_e mode = STRB_EXACT);
        if (axi_kind == WRITE) begin
            `uvm_info("WSTRB_CALC", get_wstrb_table(mode), UVM_LOW)
        end
    endfunction

endclass

`endif
