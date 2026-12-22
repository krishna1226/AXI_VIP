//------------------------------------------------------------------------------
// File        : axi_orphan_fatality_vseq.sv
// Component   : axi_orphan_fatality_vseq
// Package     : axi_test_pkg
// Role        : Virtual Sequence: Tier 5.3 Orphan Accumulation Fatality
// Author      : krishna.p
// Description : Runs 10 WRITE bursts with ref_model disabled so scoreboard
//               accumulates orphans past max_orphans=5 and fires
//               SCB_MAX_ORPHANS, then feeds expected items to drain cleanly.
//------------------------------------------------------------------------------

`ifndef AXI_ORPHAN_FATALITY_VSEQ_SV
`define AXI_ORPHAN_FATALITY_VSEQ_SV

class axi_orphan_fatality_vseq extends axi_virtual_base_seq;

    `uvm_object_utils(axi_orphan_fatality_vseq)

    axi_version_e          target_version = AXI4;
    axi_scoreboard         scb_h;
    axi_master_vif_t       m_vif;
    axi_err_report_catcher err_catcher;

    function new(string name = "axi_orphan_fatality_vseq");
        super.new(name);
    endfunction

    protected function axi_master_item_base_t create_expected_write_item(axi_master_item_base_t src);
        axi_master_item_base_t exp_item;
        exp_item = axi_master_item_base_t::type_id::create("orphan_exp_item");
        exp_item.axi_kind         = src.axi_kind;
        exp_item.axi_addr         = src.axi_addr;
        exp_item.axi_len          = src.axi_len;
        exp_item.axi_size         = src.axi_size;
        exp_item.axi_burst        = src.axi_burst;
        exp_item.axi_id           = src.axi_id;
        exp_item.axi_wid          = (src.protocol_version == AXI4) ? '0 : src.axi_wid;
        exp_item.protocol_version = src.protocol_version;
        exp_item.axi_bresp        = src.axi_bresp;
        exp_item.axi_data         = new[src.axi_data.size()];
        for (int unsigned b = 0; b < src.axi_data.size(); b++)
            exp_item.axi_data[b] = src.axi_data[b];
        exp_item.axi_wstrb        = new[src.axi_wstrb.size()];
        for (int unsigned b = 0; b < src.axi_wstrb.size(); b++)
            exp_item.axi_wstrb[b] = src.axi_wstrb[b];
        exp_item.axi_rresp = new[0];
        return exp_item;
    endfunction

    //--------------------------------------------------------------------------
    // Sequence    : axi_orphan_fatality_vseq
    // Description : Runs 10 WRITE bursts with ref_model disabled so
    //               scoreboard accumulates orphans past max_orphans=5 and
    //               fires SCB_MAX_ORPHANS, then feeds expected items to drain
    //               cleanly.
    // Knobs       : target_version=AXI4, scb_h, m_vif, err_catcher
    //--------------------------------------------------------------------------
    virtual task body();
        axi_orphan_write_seq_t wr_seq;
        `uvm_info(get_name(), $sformatf("=== Starting Tier 5.3 Orphan Fatality Virtual Sequence (Protocol: %s) ===",
                                        target_version.name()), UVM_LOW)

        start_all_slaves();

        //--------------------------------------------------------------------
        // Phase A     : Issue 10 unmatched writes with ref_model disabled to
        //               trigger SCB_MAX_ORPHANS at threshold 5
        //--------------------------------------------------------------------
        wr_seq = axi_orphan_write_seq_t::type_id::create("orphan_wr_seq");
        wr_seq.seq_version = target_version;
        wr_seq.num_writes  = 10;
        start_master_seq(wr_seq, 0);

        if (m_vif != null)
            repeat (2) @(m_vif.mon_cb);

        if (err_catcher != null && err_catcher.get_count("SCB_MAX_ORPHANS") == 0) begin
            `uvm_error("ORPHAN_NO_FATAL", "Expected SCB_MAX_ORPHANS did not fire after 10 unmatched writes")
        end

        //--------------------------------------------------------------------
        // Phase B     : Replay expected items into scoreboard ref_sub[0] so
        //               unmatched_count returns to 0
        //--------------------------------------------------------------------
        if (scb_h != null && scb_h.ref_sub.size() > 0 && scb_h.ref_sub[0] != null) begin
            `uvm_info(get_name(), $sformatf("Resolving %0d orphan writes via scoreboard ref_sub[0] for clean drain",
                                            wr_seq.sent_items.size()), UVM_LOW)
            for (int unsigned i = 0; i < wr_seq.sent_items.size(); i++) begin
                axi_master_item_base_t exp_item = create_expected_write_item(wr_seq.sent_items[i]);
                scb_h.ref_sub[0].write(exp_item);
            end
        end

        `uvm_info(get_name(), "=== Tier 5.3 Orphan Fatality Virtual Sequence Completed ===", UVM_LOW)
    endtask

endclass

`endif
