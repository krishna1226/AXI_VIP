//------------------------------------------------------------------------------
// File        : axi_slave_storage.sv
// Component   : axi_slave_storage
// Package     : axi_slave_pkg
// Role        : Slave Storage Model
// Author      : krishna.p
// Description : Protocol backing storage / byte-addressable associative memory
//               with byte strobe masking and FIXED/INCR/WRAP burst support.
//------------------------------------------------------------------------------

`ifndef AXI_SLAVE_STORAGE_SV
`define AXI_SLAVE_STORAGE_SV

class axi_slave_storage #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends uvm_object;

    `uvm_object_param_utils(axi_slave_storage#(ADDR_WIDTH, DATA_WIDTH))

    // Byte-addressable associative memory array
    protected bit [7:0] mem[bit [ADDR_WIDTH-1:0]];

    function new(string name = "axi_slave_storage");
        super.new(name);
    endfunction

    // Write single byte
    virtual function void write_byte(bit [ADDR_WIDTH-1:0] addr, bit [7:0] data);
        mem[addr] = data;
    endfunction

    // Read single byte (returns 8'h00 if unwritten)
    virtual function bit [7:0] read_byte(bit [ADDR_WIDTH-1:0] addr);
        if (mem.exists(addr))
            return mem[addr];
        return 8'h00;
    endfunction

    // Calculate beat address per ARM AMBA AXI Spec
    protected virtual function bit [ADDR_WIDTH-1:0] get_beat_addr(
        bit [ADDR_WIDTH-1:0] start_addr,
        bit [2:0]            size,
        axi_burst_e          burst,
        bit [7:0]            len,
        int unsigned         beat
    );
        int unsigned number_bytes = 1 << size;
        int unsigned total_bytes  = number_bytes * (len + 1);
        bit [ADDR_WIDTH-1:0] aligned_addr;
        bit [ADDR_WIDTH-1:0] wrap_boundary;
        bit [ADDR_WIDTH-1:0] beat_addr;

        if (beat == 0) return start_addr;

        aligned_addr = (start_addr / number_bytes) * number_bytes;

        case (burst)
            FIXED:
                beat_addr = start_addr;
            INCR:
                beat_addr = aligned_addr + (beat * number_bytes);
            WRAP: begin
                if (total_bytes > 0) begin
                    bit [ADDR_WIDTH:0] wrap_end_ext;
                    bit [ADDR_WIDTH:0] beat_addr_ext;
                    wrap_boundary = (start_addr / total_bytes) * total_bytes;
                    wrap_end_ext  = {1'b0, wrap_boundary} + total_bytes;
                    beat_addr_ext = {1'b0, aligned_addr} + (beat * number_bytes);
                    if (beat_addr_ext >= wrap_end_ext)
                        beat_addr_ext = beat_addr_ext - total_bytes;
                    beat_addr = beat_addr_ext[ADDR_WIDTH-1:0];
                end else
                    beat_addr = aligned_addr + (beat * number_bytes);
            end
            default: beat_addr = start_addr;
        endcase

        return beat_addr;
    endfunction

    // Write complete burst with byte-strobe masking
    virtual function void write_burst(
        input bit [ADDR_WIDTH-1:0]          start_addr,
        input bit [7:0]                     len,
        input bit [2:0]                     size,
        input axi_burst_e                   burst,
        input bit [DATA_WIDTH-1:0]          data[],
        input bit [(DATA_WIDTH/8)-1:0]      wstrb[]
    );
        int unsigned bus_bytes = DATA_WIDTH / 8;
        int unsigned number_bytes = 1 << size;

        for (int unsigned beat = 0; beat <= len; beat++) begin
            bit [ADDR_WIDTH-1:0] beat_addr;
            bit [ADDR_WIDTH-1:0] bus_aligned_addr;
            int unsigned lower_byte_lane;
            int unsigned upper_byte_lane;

            beat_addr = get_beat_addr(start_addr, size, burst, len, beat);
            bus_aligned_addr = (beat_addr / bus_bytes) * bus_bytes;
            lower_byte_lane = beat_addr - bus_aligned_addr;
            upper_byte_lane = ((beat_addr / number_bytes) * number_bytes) + number_bytes - 1 - bus_aligned_addr;

            for (int unsigned lane = 0; lane < bus_bytes; lane++) begin
                if (lane >= lower_byte_lane && lane <= upper_byte_lane) begin
                    if (wstrb.size() > beat && wstrb[beat][lane] == 1'b1) begin
                        bit [ADDR_WIDTH-1:0] byte_addr = bus_aligned_addr + lane;
                        bit [7:0] byte_val = data[beat][(lane*8) +: 8];
                        mem[byte_addr] = byte_val;
                    end
                end
            end
        end
    endfunction

    // Read complete burst returning assembled data words and OKAY response
    virtual function void read_burst(
        input  bit [ADDR_WIDTH-1:0]          start_addr,
        input  bit [7:0]                     len,
        input  bit [2:0]                     size,
        input  axi_burst_e                   burst,
        output bit [DATA_WIDTH-1:0]          data[],
        output axi_resp_e                    rresp[]
    );
        int unsigned bus_bytes = DATA_WIDTH / 8;
        data  = new[len + 1];
        rresp = new[len + 1];

        for (int unsigned beat = 0; beat <= len; beat++) begin
            bit [ADDR_WIDTH-1:0] beat_addr;
            bit [ADDR_WIDTH-1:0] bus_aligned_addr;

            beat_addr = get_beat_addr(start_addr, size, burst, len, beat);
            bus_aligned_addr = (beat_addr / bus_bytes) * bus_bytes;

            data[beat]  = '0;
            rresp[beat] = OKAY;

            for (int unsigned lane = 0; lane < bus_bytes; lane++) begin
                bit [ADDR_WIDTH-1:0] byte_addr = bus_aligned_addr + lane;
                if (mem.exists(byte_addr)) begin
                    data[beat][(lane*8) +: 8] = mem[byte_addr];
                end else
                    data[beat][(lane*8) +: 8] = 8'h00;
            end
        end
    endfunction

    // Flush memory state on reset
    virtual function void clear();
        mem.delete();
    endfunction

    // Total stored bytes count
    virtual function int unsigned get_memory_size();
        return mem.num();
    endfunction

endclass

`endif
