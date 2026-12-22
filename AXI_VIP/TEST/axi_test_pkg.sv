//------------------------------------------------------------------------------
// File        : axi_test_pkg.sv
// Package     : axi_test_pkg
// Role        : Test Package
// Author      : krishna.p
// Description : Package encapsulating test cases, atomic sequences, and virtual sequences
//------------------------------------------------------------------------------

`ifndef AXI_TEST_PKG_SV
`define AXI_TEST_PKG_SV

`include "uvm_macros.svh"
`include "axi_defines.svh"

package axi_test_pkg;

    import uvm_pkg::*;
    import axi_defines_pkg::*;
    import axi_master_pkg::*;
    import axi_slave_pkg::*;
    import axi_env_pkg::*;

    // Configuration & Base Test
    `include "axi_test_config.sv"
    `include "axi_base_test.sv"
    `include "axi_backpressure_slave_driver.sv"
    `include "axi_w_before_aw_slave_driver.sv"
    `include "axi_backpressure_master_driver.sv"
    `include "axi_reset_matrix_master_driver.sv"
    `include "axi_err_report_catcher.sv"

    // Layer 1: Atomic Stimulus Sequences
    `include "SEQS/axi_base_master_seq.sv"
    `include "SEQS/axi_single_write_seq.sv"
    `include "SEQS/axi_single_read_seq.sv"
    `include "SEQS/axi_wr_rd_pair_seq.sv"
    `include "SEQS/axi_burst_write_seq.sv"
    `include "SEQS/axi_burst_read_seq.sv"
    `include "SEQS/axi_burst_fixed_seq.sv"
    `include "SEQS/axi_burst_wrap_seq.sv"
    `include "SEQS/axi_burst_incr_seq.sv"
    `include "SEQS/axi_unaligned_strb_seq.sv"
    `include "SEQS/axi_pipelined_stream_seq.sv"
    `include "SEQS/axi_raw_hazard_seq.sv"
    `include "SEQS/axi_latency_slave_seq.sv"
    `include "SEQS/axi_storage_hook_slave_seq.sv"
    `include "SEQS/axi_random_burst_mix_seq.sv"
    `include "SEQS/axi_random_strobe_seq.sv"
    `include "SEQS/axi_random_id_seq.sv"
    `include "SEQS/axi_random_concurrency_seq.sv"
    `include "SEQS/axi_full_feature_seq.sv"
    `include "SEQS/axi_err_resp_slave_seq.sv"
    `include "SEQS/axi_exokay_storage_slave_seq.sv"
    `include "SEQS/axi_err_resp_seq.sv"
    `include "SEQS/axi_orphan_write_seq.sv"

    // Default atomic sequence typedefs
    typedef axi_base_master_seq#()  axi_base_master_seq_t;
    typedef axi_single_write_seq#() axi_single_write_seq_t;
    typedef axi_single_read_seq#()  axi_single_read_seq_t;
    typedef axi_wr_rd_pair_seq#()   axi_wr_rd_pair_seq_t;
    typedef axi_burst_write_seq#()  axi_burst_write_seq_t;
    typedef axi_burst_read_seq#()   axi_burst_read_seq_t;
    typedef axi_burst_fixed_seq#()  axi_burst_fixed_seq_t;
    typedef axi_burst_wrap_seq#()   axi_burst_wrap_seq_t;
    typedef axi_burst_incr_seq#()   axi_burst_incr_seq_t;
    typedef axi_unaligned_strb_seq#() axi_unaligned_strb_seq_t;
    typedef axi_pipelined_stream_seq#() axi_pipelined_stream_seq_t;
    typedef axi_raw_hazard_seq#()       axi_raw_hazard_seq_t;
    typedef axi_latency_slave_seq#()    axi_latency_slave_seq_t;
    typedef axi_storage_hook_slave_seq#() axi_storage_hook_slave_seq_t;
    typedef axi_random_burst_mix_seq#()   axi_random_burst_mix_seq_t;
    typedef axi_random_strobe_seq#()      axi_random_strobe_seq_t;
    typedef axi_random_id_seq#()          axi_random_id_seq_t;
    typedef axi_random_concurrency_seq#() axi_random_concurrency_seq_t;
    typedef axi_full_feature_seq#()       axi_full_feature_seq_t;
    typedef axi_err_resp_slave_seq#()     axi_err_resp_slave_seq_t;
    typedef axi_exokay_storage_slave_seq#() axi_exokay_storage_slave_seq_t;
    typedef axi_err_resp_seq#()           axi_err_resp_seq_t;
    typedef axi_orphan_write_seq#()       axi_orphan_write_seq_t;

    // Layer 2: Dedicated Virtual Sequences
    `include "VSEQS/axi_sanity_vseq.sv"
    `include "VSEQS/axi_burst_fixed_vseq.sv"
    `include "VSEQS/axi_burst_wrap_vseq.sv"
    `include "VSEQS/axi_burst_incr_long_vseq.sv"
    `include "VSEQS/axi_4k_boundary_vseq.sv"
    `include "VSEQS/axi_wstrb_exact_vseq.sv"
    `include "VSEQS/axi_wstrb_sparse_vseq.sv"
    `include "VSEQS/axi_pipelined_depth_vseq.sv"
    `include "VSEQS/axi_raw_hazard_vseq.sv"
    `include "VSEQS/axi_ready_backpressure_vseq.sv"
    `include "VSEQS/axi_resp_latency_vseq.sv"
    `include "VSEQS/axi_ooo_interleave_vseq.sv"
    `include "VSEQS/axi_multi_agent_vseq.sv"
    `include "VSEQS/axi_passive_cfg_vseq.sv"
    `include "VSEQS/axi_direct_vs_storage_vseq.sv"
    `include "VSEQS/axi_random_burst_mix_vseq.sv"
    `include "VSEQS/axi_random_strobe_vseq.sv"
    `include "VSEQS/axi_random_id_vseq.sv"
    `include "VSEQS/axi_random_concurrency_vseq.sv"
    `include "VSEQS/axi_full_feature_vseq.sv"
    `include "VSEQS/axi_err_resp_vseq.sv"
    `include "VSEQS/axi_sva_violation_vseq.sv"
    `include "VSEQS/axi_orphan_fatality_vseq.sv"
    `include "VSEQS/axi_sva_burst_and_id_err_vseq.sv"
    `include "VSEQS/axi_sva_resp_handshake_err_vseq.sv"
    `include "VSEQS/axi_stress_reset_matrix_vseq.sv"
    `include "VSEQS/axi_partial_drop_and_fifo_limit_vseq.sv"
    `include "VSEQS/axi_stress_zero_gap_vseq.sv"
    `include "VSEQS/axi_stress_mid_reset_pipelined_vseq.sv"
    `include "VSEQS/axi_stress_multi_agent_flood_vseq.sv"
    `include "VSEQS/axi_stress_clock_boundary_vseq.sv"
    `include "VSEQS/axi_w_before_aw_vseq.sv"
    `include "VSEQS/axi_master_ready_backpressure_vseq.sv"
    `include "VSEQS/axi_same_id_ordering_ooo_vseq.sv"
    `include "VSEQS/axi_zero_strb_unwritten_mem_vseq.sv"
    `include "VSEQS/axi_param_width_64b_vseq.sv"
    `include "VSEQS/axi_exokay_storage_vseq.sv"
    `include "VSEQS/axi_oob_addr_wrap_vseq.sv"
    `include "VSEQS/axi_sva_illegal_size_burst_xz_vseq.sv"
    `include "VSEQS/axi_sva_resp_order_and_overrun_vseq.sv"
    `include "VSEQS/axi_slave_fifo_overflow_vseq.sv"
    `include "VSEQS/axi_stress_1agent_backpressure_vseq.sv"
    `include "VSEQS/axi_axi3_w_interleave_vseq.sv"
    `include "VSEQS/axi_param_width_16b_32a64d_vseq.sv"
    `include "VSEQS/axi_param_width_128b_and_env_api_vseq.sv"
    `include "VSEQS/axi_uvc_isolation_cfg_vseq.sv"
    `include "VSEQS/axi_master_only_iso_vseq.sv"
    `include "VSEQS/axi_seq_modes_and_strb_table_vseq.sv"
    `include "VSEQS/axi_rd_exp_orphan_fatality_vseq.sv"
    `include "VSEQS/axi_stress_reset_phase_corners_vseq.sv"
    `include "VSEQS/axi_wrap_fixed_raw_hazard_vseq.sv"
    `include "VSEQS/axi_multi_lane_passive_cfg_vseq.sv"
    `include "VSEQS/axi_multi_lane_cov_closure_vseq.sv"

    // Layer 3: Testcases
    `include "TESTCASES/axi_sanity_test.sv"
    `include "TESTCASES/axi_burst_fixed_test.sv"
    `include "TESTCASES/axi_burst_wrap_test.sv"
    `include "TESTCASES/axi_burst_incr_long_test.sv"
    `include "TESTCASES/axi_4k_boundary_test.sv"
    `include "TESTCASES/axi_wstrb_exact_test.sv"
    `include "TESTCASES/axi_wstrb_sparse_test.sv"
    `include "TESTCASES/axi_pipelined_depth_test.sv"
    `include "TESTCASES/axi_raw_hazard_test.sv"
    `include "TESTCASES/axi_ready_backpressure_test.sv"
    `include "TESTCASES/axi_resp_latency_test.sv"
    `include "TESTCASES/axi_ooo_interleave_test.sv"
    `include "TESTCASES/axi_multi_agent_test.sv"
    `include "TESTCASES/axi_passive_cfg_test.sv"
    `include "TESTCASES/axi_direct_vs_storage_test.sv"
    `include "TESTCASES/axi_random_burst_mix_test.sv"
    `include "TESTCASES/axi_random_strobe_test.sv"
    `include "TESTCASES/axi_random_id_test.sv"
    `include "TESTCASES/axi_random_concurrency_test.sv"
    `include "TESTCASES/axi_full_feature_test.sv"
    `include "TESTCASES/axi_err_resp_test.sv"
    `include "TESTCASES/axi_sva_violation_test.sv"
    `include "TESTCASES/axi_orphan_fatality_test.sv"
    `include "TESTCASES/axi_sva_burst_and_id_err_test.sv"
    `include "TESTCASES/axi_sva_resp_handshake_err_test.sv"
    `include "TESTCASES/axi_partial_drop_and_fifo_limit_test.sv"
    `include "TESTCASES/axi_stress_zero_gap_test.sv"
    `include "TESTCASES/axi_stress_mid_reset_pipelined_test.sv"
    `include "TESTCASES/axi_stress_multi_agent_flood_test.sv"
    `include "TESTCASES/axi_stress_reset_matrix_test.sv"
    `include "TESTCASES/axi_stress_clock_boundary_test.sv"
    `include "TESTCASES/axi_w_before_aw_test.sv"
    `include "TESTCASES/axi_master_ready_backpressure_test.sv"
    `include "TESTCASES/axi_same_id_ordering_ooo_test.sv"
    `include "TESTCASES/axi_zero_strb_unwritten_mem_test.sv"
    `include "TESTCASES/axi_param_width_64b_test.sv"
    `include "TESTCASES/axi_exokay_storage_test.sv"
    `include "TESTCASES/axi_oob_addr_wrap_test.sv"
    `include "TESTCASES/axi_sva_illegal_size_burst_xz_test.sv"
    `include "TESTCASES/axi_sva_resp_order_and_overrun_test.sv"
    `include "TESTCASES/axi_slave_fifo_overflow_test.sv"
    `include "TESTCASES/axi_stress_1agent_backpressure_test.sv"
    `include "TESTCASES/axi_axi3_w_interleave_test.sv"
    `include "TESTCASES/axi_param_width_16b_32a64d_test.sv"
    `include "TESTCASES/axi_param_width_128b_and_env_api_test.sv"
    `include "TESTCASES/axi_uvc_isolation_cfg_test.sv"
    `include "TESTCASES/axi_master_only_iso_test.sv"
    `include "TESTCASES/axi_seq_modes_and_strb_table_test.sv"
    `include "TESTCASES/axi_rd_exp_orphan_fatality_test.sv"
    `include "TESTCASES/axi_stress_reset_phase_corners_test.sv"
    `include "TESTCASES/axi_wrap_fixed_raw_hazard_test.sv"
    `include "TESTCASES/axi_multi_lane_passive_cfg_test.sv"
    `include "TESTCASES/axi_multi_lane_cov_closure_test.sv"

endpackage

`endif
