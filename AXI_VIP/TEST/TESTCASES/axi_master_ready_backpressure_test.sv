//------------------------------------------------------------------------------
// File        : axi_master_ready_backpressure_test.sv
// Component   : axi_master_ready_backpressure_test
// Package     : axi_test_pkg
// Role        : Testcase: Tier 7.2 Master BREADY/RREADY Wait-State Backpressure
// Author      : krishna.p
// Description : Applies a test-layer subclass of axi_backpressure_master_driver
//               injecting deterministic multi-cycle and randomized BREADY/RREADY
//               stalls in STORAGE mode, verifying handshake stability SVAs and
//               zero-drop slave response holding across AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_MASTER_READY_BACKPRESSURE_TEST_SV
`define AXI_MASTER_READY_BACKPRESSURE_TEST_SV

class axi_master_bp_corner_driver #(
    int unsigned ADDR_WIDTH = `AXI_DEFAULT_ADDR_WIDTH,
    int unsigned DATA_WIDTH = `AXI_DEFAULT_DATA_WIDTH
) extends axi_backpressure_master_driver#(ADDR_WIDTH, DATA_WIDTH);

    `uvm_component_param_utils(axi_master_bp_corner_driver#(ADDR_WIDTH, DATA_WIDTH))

    int unsigned b_det_calls = 0;
    int unsigned r_det_calls = 0;

    function new(string name = "", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function int unsigned hook_bready_delay();
        int unsigned idx;
        if (agent_config == null || !agent_config.get_enable_drive_delays()) return 0;
        idx = b_det_calls;
        b_det_calls++;
        if (idx < 4) begin
            case (idx)
                0: return 5;
                1: return 3;
                2: return 4;
                default: return 1;
            endcase
        end
        return $urandom_range(1, 4);
    endfunction

    virtual function int unsigned hook_rready_delay();
        int unsigned idx;
        if (agent_config == null || !agent_config.get_enable_drive_delays()) return 0;
        idx = r_det_calls;
        r_det_calls++;
        if (idx < 4) begin
            case (idx)
                0: return 6;
                1: return 2;
                2: return 4;
                default: return 1;
            endcase
        end
        return $urandom_range(1, 4);
    endfunction

    virtual function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (b_stall_cycles < 30 || r_stall_cycles < 100) begin
            `uvm_error("MST_BP_LOW_CNT", $sformatf(
                "Expected sustained master READY stalls (B>=30, R>=100), got B=%0d R=%0d",
                b_stall_cycles, r_stall_cycles))
        end
    endfunction

endclass

class axi_master_ready_backpressure_test extends axi_base_test;

    `uvm_component_utils(axi_master_ready_backpressure_test)

    function new(string name = "axi_master_ready_backpressure_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_master_ready_backpressure_test
    // Description : Applies a test-layer subclass of
    //               axi_backpressure_master_driver injecting deterministic
    //               multi-cycle and randomized BREADY/RREADY stalls in
    //               STORAGE mode, verifying handshake stability SVAs and
    //               zero-drop slave response holding across AXI4 and AXI3.
    // Switches    : set_ref_mode(STORAGE), set_master_pipelined(0, 1'b1),
    //               set_master_pipeline_depth(0, 16),
    //               set_slave_fifo_depth(0, 16),
    //               set_master_drive_delays(0, 1'b1),
    //               set_slave_drive_delays(0, 1'b0), set_drain_time(600ns)
    // Overrides   : axi_master_driver -> axi_master_bp_corner_driver
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        axi_master_driver#()::type_id::set_type_override(axi_master_bp_corner_driver#()::get_type());

        set_ref_mode(STORAGE);
        set_master_pipelined(0, 1'b1);
        set_master_pipeline_depth(0, 16);
        set_slave_fifo_depth(0, 16);
        set_master_drive_delays(0, 1'b1);
        set_slave_drive_delays(0, 1'b0);
        set_drain_time(600ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_master_ready_backpressure_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_master_ready_backpressure_vseq bp_vseq;
        if ($cast(bp_vseq, vseq))
            bp_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
