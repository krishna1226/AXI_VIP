//------------------------------------------------------------------------------
// File        : axi_random_id_vseq.sv
// Component   : axi_random_id_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 3 Random ID & OOO Verification
// Author      : krishna.p
// Description : Virtual sequence launching reactive slave responder, passive
//               R-channel interleaving observer, and 120 pipelined full-ID
//               (0..15) transactions in STORAGE mode for both AXI4 and AXI3.
//------------------------------------------------------------------------------

`ifndef AXI_RANDOM_ID_VSEQ_SV
`define AXI_RANDOM_ID_VSEQ_SV

class axi_random_id_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_random_id_vseq)

    // Target protocol version (configured by testcase)
    axi_version_e target_version = AXI4;

    // Physical R-channel interleaving telemetry
    int unsigned  r_id_switches = 0;
    int unsigned  total_r_beats = 0;

    function new(string name = "axi_random_id_vseq");
        super.new(name);
    endfunction

    // Passively monitors slave VIF R-channel for mid-burst RID interleaving
    protected virtual task observe_r_interleaving();
        axi_slave_agent_config_t                s_cfg;
        virtual axi_slave_if#()                 slv_vif;
        bit                                     active_r_by_id[bit [`AXI_DEFAULT_ID_WIDTH-1:0]];
        bit [`AXI_DEFAULT_ID_WIDTH-1:0]         prev_rid;
        bit                                     has_prev_r = 1'b0;

        if (p_sequencer == null || p_sequencer.slave_sqr[0] == null) return;
        s_cfg = p_sequencer.slave_sqr[0].get_agent_config();
        if (s_cfg == null) return;
        slv_vif = s_cfg.get_vif();
        if (slv_vif == null) return;

        forever begin
            @(slv_vif.mon_cb iff (slv_vif.reset_n === 1'b1));
            if (slv_vif.mon_cb.rvalid === 1'b1 && slv_vif.mon_cb.rready === 1'b1) begin
                bit [`AXI_DEFAULT_ID_WIDTH-1:0] cur_rid = slv_vif.mon_cb.rid;
                total_r_beats++;
                if (has_prev_r && (cur_rid != prev_rid) && active_r_by_id.exists(prev_rid))
                    r_id_switches++;
                if (slv_vif.mon_cb.rlast === 1'b1) begin
                    active_r_by_id.delete(cur_rid);
                end else
                    active_r_by_id[cur_rid] = 1'b1;
                prev_rid   = cur_rid;
                has_prev_r = 1'b1;
            end
        end
    endtask

    //--------------------------------------------------------------------------
    // Sequence    : axi_random_id_vseq
    // Description : Launching reactive slave responder, passive R-channel
    //               interleaving observer, and 120 pipelined full-ID (0..15)
    //               transactions in STORAGE mode for both AXI4 and AXI3.
    // Knobs       : target_version=AXI4, r_id_switches=0, total_r_beats=0
    //--------------------------------------------------------------------------
    virtual task body();
        axi_random_id_seq_t id_seq;

        `uvm_info(get_name(), $sformatf("=== Starting Random ID Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        r_id_switches = 0;
        total_r_beats = 0;

        start_all_slaves();
        fork
            observe_r_interleaving();
        join_none

        id_seq = axi_random_id_seq_t::type_id::create("id_seq");
        id_seq.seq_version = target_version;
        id_seq.num_wr      = 320;
        id_seq.num_rd      = 320;
        start_master_seq(id_seq, 0);

        `uvm_info(get_name(), $sformatf("R-Channel Interleaving Telemetry: total_r_beats=%0d, mid_burst_rid_switches=%0d",
                                        total_r_beats, r_id_switches), UVM_LOW)

        if (p_sequencer != null && p_sequencer.slave_sqr[0] == null && is_rtl_dut_mode()) begin
            `uvm_info("R_INTERLEAVE_INFO", "RTL_DUT_MODE=1: skipping mid-burst RID interleaving assertion for in-order RTL slave", UVM_LOW)
        end else if (r_id_switches == 0) begin
            `uvm_error("R_INTERLEAVE_ERR", "Expected mid-burst RID beat interleaving across random IDs, observed 0 switches")
        end

        `uvm_info(get_name(), "=== Random ID Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
