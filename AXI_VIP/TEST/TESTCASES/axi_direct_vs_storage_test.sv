//------------------------------------------------------------------------------
// File        : axi_direct_vs_storage_test.sv
// Component   : axi_direct_vs_storage_test
// Package     : axi_test_pkg
// Role        : Testcase: DIRECT vs STORAGE Reference Mode & Hook Verification
// Author      : krishna.p
// Description : Testcase extending axi_base_test executing
//               axi_direct_vs_storage_vseq via Template Method with Strict
//               Auto-Objection. Validates FEAT_ENV_07, FEAT_CHK_06, and
//               FEAT_SLV_14 across STORAGE (default) and +REF_MODE=DIRECT in
//               both AXI4 and AXI3 modes.
//------------------------------------------------------------------------------

`ifndef AXI_DIRECT_VS_STORAGE_TEST_SV
`define AXI_DIRECT_VS_STORAGE_TEST_SV

class axi_direct_vs_storage_test extends axi_base_test;

    `uvm_component_utils(axi_direct_vs_storage_test)

    function new(string name = "axi_direct_vs_storage_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    //--------------------------------------------------------------------------
    // Test Config : axi_direct_vs_storage_test
    // Description : Validates FEAT_ENV_07, FEAT_CHK_06, and FEAT_SLV_14
    //               across STORAGE (default) and +REF_MODE=DIRECT in both
    //               AXI4 and AXI3 modes.
    // Switches    : set_ref_mode(selected_mode), set_drain_time(400ns)
    //--------------------------------------------------------------------------
    virtual function void build_phase(uvm_phase phase);
        string mode_str;
        axi_ref_mode_e selected_mode = STORAGE;

        if ($value$plusargs("REF_MODE=%s", mode_str)) begin
            if (mode_str == "DIRECT") begin
                selected_mode = DIRECT;
            end else if (mode_str == "STORAGE")
                selected_mode = STORAGE;
        end

        set_ref_mode(selected_mode);
        set_drain_time(400ns);
        super.build_phase(phase);
    endfunction

    virtual function axi_virtual_base_seq create_vseq();
        return axi_direct_vs_storage_vseq::type_id::create("vseq");
    endfunction

    virtual function void configure_vseq(axi_virtual_base_seq vseq);
        axi_direct_vs_storage_vseq ds_vseq;
        if ($cast(ds_vseq, vseq))
            ds_vseq.target_version = test_cfg.get_version();
    endfunction

endclass

`endif
