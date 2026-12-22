//------------------------------------------------------------------------------
// File        : axi_err_report_catcher.sv
// Component   : axi_err_report_catcher
// Package     : axi_test_pkg
// Role        : Shared Negative-Test UVM Report Catcher
// Author      : krishna.p
// Description : Reusable uvm_report_catcher for Tier 5 negative/SVA/fatality
//               tests. Intercepts only explicitly armed (id, severity) pairs,
//               records counts and message text for verification, and emits
//               CAUGHT so expected fault injections keep regressions clean.
//------------------------------------------------------------------------------

`ifndef AXI_ERR_REPORT_CATCHER_SV
`define AXI_ERR_REPORT_CATCHER_SV

class axi_err_report_catcher extends uvm_report_catcher;

    `uvm_object_utils(axi_err_report_catcher)

    // Armed interception rules keyed by UVM report ID
    protected bit          rule_armed[string];
    protected uvm_severity rule_sev[string];

    // Telemetry and message capture per report ID
    int unsigned           caught_counts[string];
    protected string       caught_msgs[string][$];
    int unsigned           total_caught = 0;

    function new(string name = "axi_err_report_catcher");
        super.new(name);
    endfunction

    virtual function void arm_rule(string id, uvm_severity sev = UVM_ERROR);
        rule_armed[id] = 1'b1;
        rule_sev[id]   = sev;
    endfunction

    virtual function void disarm_rule(string id);
        if (rule_armed.exists(id)) rule_armed.delete(id);
        if (rule_sev.exists(id))   rule_sev.delete(id);
    endfunction

    virtual function void clear_rules();
        rule_armed.delete();
        rule_sev.delete();
    endfunction

    virtual function void reset_counts();
        caught_counts.delete();
        caught_msgs.delete();
        total_caught = 0;
    endfunction

    virtual function int unsigned get_count(string id);
        if (caught_counts.exists(id)) return caught_counts[id];
        return 0;
    endfunction

    virtual function bit has_message_matching(string id, string pattern);
        if (!caught_msgs.exists(id)) return 1'b0;
        for (int unsigned i = 0; i < caught_msgs[id].size(); i++) begin
            string msg = caught_msgs[id][i];
            int msg_len = msg.len();
            int pat_len = pattern.len();
            if (pat_len == 0) return 1'b1;
            if (msg_len >= pat_len) begin
                for (int j = 0; j <= (msg_len - pat_len); j++) begin
                    if (msg.substr(j, j + pat_len - 1) == pattern)
                        return 1'b1;
                end
            end
        end
        return 1'b0;
    endfunction

    protected function string sev_to_string(uvm_severity s);
        case (s)
            UVM_INFO:    return "UVM_INFO";
            UVM_WARNING: return "UVM_WARNING";
            UVM_ERROR:   return "UVM_ERROR";
            UVM_FATAL:   return "UVM_FATAL";
            default:     return $sformatf("SEV_%0d", s);
        endcase
    endfunction

    virtual function action_e catch();
        string       rid = get_id();
        uvm_severity sev = get_severity();

        if (rule_armed.exists(rid) && rule_armed[rid] == 1'b1 && rule_sev[rid] == sev) begin
            string msg = get_message();
            if (!caught_counts.exists(rid)) caught_counts[rid] = 0;
            caught_counts[rid]++;
            caught_msgs[rid].push_back(msg);
            total_caught++;
            set_severity(UVM_INFO);
            set_action(UVM_DISPLAY);
            set_id("ERR_CATCHER");
            set_message($sformatf("Intercepted expected %s [%s]: %s", sev_to_string(sev), rid, msg));
            return THROW;
        end
        return THROW;
    endfunction

endclass

`endif
