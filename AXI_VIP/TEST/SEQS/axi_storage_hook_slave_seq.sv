//------------------------------------------------------------------------------
// File        : axi_storage_hook_slave_seq.sv
// Component   : axi_storage_hook_slave_seq
// Package     : axi_test_pkg
// Role        : Reactive Slave Sequence: Storage Hook Override Verification
// Author      : krishna.p
// Description : Subclass of axi_slave_base_seq overriding hook_storage_write
//               and hook_storage_read (FEAT_SLV_14) to verify storage hook
//               invocation telemetry across DIRECT and STORAGE reference modes.
//------------------------------------------------------------------------------

`ifndef AXI_STORAGE_HOOK_SLAVE_SEQ_SV
`define AXI_STORAGE_HOOK_SLAVE_SEQ_SV

class axi_storage_hook_slave_seq #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_slave_base_seq#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_object_param_utils(axi_storage_hook_slave_seq#(ADDR_WIDTH, DATA_WIDTH))

    // Hook invocation telemetry counters
    int unsigned wr_hook_calls   = 0;
    int unsigned rd_hook_calls   = 0;
    int unsigned rd_beats_served = 0;

    function new(string name = "axi_storage_hook_slave_seq");
        super.new(name);
    endfunction

    virtual function void hook_storage_write(axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req);
        wr_hook_calls++;
        `uvm_info(get_name(), $sformatf("hook_storage_write #%0d: addr=0x%08h len=%0d burst=%s",
                                        wr_hook_calls, req.axi_addr, req.axi_len, req.axi_burst.name()), UVM_HIGH)
        super.hook_storage_write(req);
    endfunction

    virtual function void hook_storage_read(
        axi_slave_item_base#(ADDR_WIDTH, DATA_WIDTH) req,
        ref bit [DATA_WIDTH-1:0] data[],
        ref axi_resp_e rresp[]
    );
        rd_hook_calls++;
        rd_beats_served += (req.axi_len + 1);
        `uvm_info(get_name(), $sformatf("hook_storage_read #%0d: addr=0x%08h len=%0d burst=%s",
                                        rd_hook_calls, req.axi_addr, req.axi_len, req.axi_burst.name()), UVM_HIGH)
        super.hook_storage_read(req, data, rresp);
    endfunction

endclass

`endif
