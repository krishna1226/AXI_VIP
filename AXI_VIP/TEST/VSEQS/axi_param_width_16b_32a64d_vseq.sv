//------------------------------------------------------------------------------
// File        : axi_param_width_16b_32a64d_vseq.sv
// Component   : axi_param_width_16b_32a64d_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 7.7 Narrow 16b & Asymmetric 32A/64D Widths
// Author      : krishna.p
// Description : Exercises parameterized 16a/16d/4id (comp_16b) and asymmetric
//               32a/64d/4id (comp_32a_64d) widths plus adaptive fallback under
//               default 32/32/4 builds across INCR/WRAP/FIXED and STRB_EXACT/SPARSE.
//------------------------------------------------------------------------------

`ifndef AXI_PARAM_WIDTH_16B_32A64D_VSEQ_SV
`define AXI_PARAM_WIDTH_16B_32A64D_VSEQ_SV

class axi_param_width_16b_32a64d_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_param_width_16b_32a64d_vseq)

    localparam int unsigned P_ADDR_W = `AXI_DEFAULT_ADDR_WIDTH;
    localparam int unsigned P_DATA_W = `AXI_DEFAULT_DATA_WIDTH;
    localparam int unsigned P_ID_W   = `AXI_DEFAULT_ID_WIDTH;
    localparam int unsigned P_STRB_W = `AXI_DEFAULT_STRB_WIDTH;

    axi_version_e target_version = AXI4;
    bit           expect_16b     = 1'b0;
    bit           expect_32a_64d = 1'b0;
    int unsigned  ops_completed  = 0;

    function new(string name = "axi_param_width_16b_32a64d_vseq");
        super.new(name);
    endfunction

    protected virtual task run_wr_rd_burst(
        input  axi_trans_kind_e                k,
        input  axi_burst_e                     burst,
        input  bit [P_ADDR_W-1:0]              addr,
        input  bit [7:0]                       len,
        input  bit [2:0]                       size,
        input  bit [P_ID_W-1:0]                id,
        input  axi_strb_mode_e                 strb_mode,
        output axi_master_item_base_t          rsp_out
    );
        axi_param_64b_master_seq#() seq = axi_param_64b_master_seq#()::type_id::create("p_w_op");
        seq.seq_version = target_version;
        seq.t_kind      = k;
        seq.t_burst     = burst;
        seq.t_addr      = addr;
        seq.t_len       = len;
        seq.t_size      = size;
        seq.t_id        = id;
        seq.t_strb_mode = strb_mode;
        seq.use_pattern = 1'b0;
        start_master_seq(seq, 0);
        rsp_out = seq.rsp_item;
        ops_completed++;
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_param_width_16b_32a64d_vseq
    // Description : Exercises parameterized 16a/16d/4id (comp_16b) and
    //               asymmetric 32a/64d/4id (comp_32a_64d) widths plus
    //               adaptive fallback under default 32/32/4 builds across
    //               INCR/WRAP/FIXED and STRB_EXACT/SPARSE.
    // Knobs       : P_ADDR_W=`AXI_DEFAULT_ADDR_WIDTH,
    //               P_DATA_W=`AXI_DEFAULT_DATA_WIDTH,
    //               P_ID_W=`AXI_DEFAULT_ID_WIDTH,
    //               P_STRB_W=`AXI_DEFAULT_STRB_WIDTH, target_version=AXI4,
    //               ops_completed=0
    //--------------------------------------------------------------------------
    virtual task body();
        bit                      is_16b;
        bit                      is_32a_64d;
        bit [2:0]                max_size;
        axi_master_item_base_t   rsp;
        is_16b     = (P_ADDR_W == 16 && P_DATA_W == 16 && P_ID_W == 4);
        is_32a_64d = (P_ADDR_W == 32 && P_DATA_W == 64 && P_ID_W == 4);

        if (expect_16b && !is_16b)
            `uvm_error("PARAM_16B_CFG", $sformatf(
                "Expected 16/16/4 widths with +EXPECT_16B=1, got ADDR=%0d DATA=%0d ID=%0d",
                P_ADDR_W, P_DATA_W, P_ID_W))
        if (expect_32a_64d && !is_32a_64d)
            `uvm_error("PARAM_32A64D_CFG", $sformatf(
                "Expected 32/64/4 widths with +EXPECT_32A_64D=1, got ADDR=%0d DATA=%0d ID=%0d",
                P_ADDR_W, P_DATA_W, P_ID_W))

        start_all_slaves();
        max_size = $clog2(P_STRB_W);

        // Full bus-width INCR, WRAP, and FIXED within 16-bit safe address space
        run_wr_rd_burst(WRITE, INCR,  P_ADDR_W'('h1000), 8'd3, max_size, P_ID_W'('h1), STRB_FULL, rsp);
        run_wr_rd_burst(READ,  INCR,  P_ADDR_W'('h1000), 8'd3, max_size, P_ID_W'('h1), STRB_FULL, rsp);
        run_wr_rd_burst(WRITE, WRAP,  P_ADDR_W'('h1080), 8'd3, max_size, P_ID_W'('h2), STRB_EXACT, rsp);
        run_wr_rd_burst(READ,  WRAP,  P_ADDR_W'('h1080), 8'd3, max_size, P_ID_W'('h2), STRB_FULL, rsp);
        run_wr_rd_burst(WRITE, FIXED, P_ADDR_W'('h1100), 8'd3, max_size, P_ID_W'('h3), STRB_EXACT, rsp);
        run_wr_rd_burst(READ,  FIXED, P_ADDR_W'('h1100), 8'd3, max_size, P_ID_W'('h3), STRB_FULL, rsp);

        // Narrow 1-byte unaligned & sparse lane checks
        run_wr_rd_burst(WRITE, INCR, P_ADDR_W'('h1201), 8'd3, 3'd0, P_ID_W'('h4), STRB_EXACT,  rsp);
        run_wr_rd_burst(READ,  INCR, P_ADDR_W'('h1201), 8'd3, 3'd0, P_ID_W'('h4), STRB_FULL,   rsp);
        run_wr_rd_burst(WRITE, INCR, P_ADDR_W'('h1300), 8'd3, max_size, P_ID_W'('h5), STRB_SPARSE, rsp);
        run_wr_rd_burst(READ,  INCR, P_ADDR_W'('h1300), 8'd3, max_size, P_ID_W'('h5), STRB_FULL,   rsp);

        `uvm_info(get_name(), $sformatf("Tier 7.7 completed (%s | %0db/%0db/%0db): ops=%0d",
                                        target_version.name(), P_ADDR_W, P_DATA_W, P_ID_W, ops_completed), UVM_LOW)
    endtask

endclass

`endif
