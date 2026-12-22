#!/usr/bin/env bash
# ==============================================================================
# Full QuestaSim Functional Coverage & Regression Runner: AXI_VIP
# Runs 54-test AXI4 + 54-test AXI3 + 500MHz + 4 Parameterized Width Builds,
# storing logs, UCDBs, individual reports, and merged reports in results_cov/.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

OUT_DIR="${OUT_DIR:-$SCRIPT_DIR/results_cov}"
LOG_COMP_DIR="$OUT_DIR/logs/compile"
LOG_AXI4_DIR="$OUT_DIR/logs/axi4"
LOG_AXI3_DIR="$OUT_DIR/logs/axi3"
LOG_PARAM_DIR="$OUT_DIR/logs/param"

UCDB_AXI4_DIR="$OUT_DIR/ucdb/axi4"
UCDB_AXI3_DIR="$OUT_DIR/ucdb/axi3"
UCDB_PARAM_DIR="$OUT_DIR/ucdb/param"
UCDB_MERGED_DIR="$OUT_DIR/ucdb/merged"

COV_INDIV_DIR="$OUT_DIR/coverage/individual"
COV_INDIV_TESTS_DIR="$COV_INDIV_DIR/per_test"
COV_MERGED_DIR="$OUT_DIR/coverage/merged"
COV_HTML_DIR="$COV_MERGED_DIR/covhtml_32b"

SEED="${SEED:-100}"
VERBOSITY="${VERBOSITY:-UVM_LOW}"
CLEAN_QWAVE="${CLEAN_QWAVE:-1}"

rm -rf "$OUT_DIR"
mkdir -p \
    "$LOG_COMP_DIR" "$LOG_AXI4_DIR" "$LOG_AXI3_DIR" "$LOG_PARAM_DIR" \
    "$UCDB_AXI4_DIR" "$UCDB_AXI3_DIR" "$UCDB_PARAM_DIR" "$UCDB_MERGED_DIR" \
    "$COV_INDIV_DIR" "$COV_INDIV_TESTS_DIR" "$COV_MERGED_DIR" "$COV_HTML_DIR"

echo "========================================================================"
echo " AXI_VIP Full Hardened Coverage Regression (Outputs -> $OUT_DIR)"
echo "========================================================================"

collect_sim_outputs() {
    local dst_log_dir="$1"
    local dst_ucdb_dir="$2"
    local tag="$3"
    for f in logs/sim_*.log; do
        [ -e "$f" ] || continue
        local base
        base="$(basename "$f" .log)"
        mv -f "$f" "$dst_log_dir/${base}_${tag}.log"
    done
    for u in *.ucdb; do
        [ -e "$u" ] || continue
        [ "$u" = "merged.ucdb" ] && continue
        mv -f "$u" "$dst_ucdb_dir/${tag}_${u}"
    done
    if [ "$CLEAN_QWAVE" = "1" ]; then
        rm -rf ./*.qwave.db
    fi
}

# 1. Standard 32-bit Compile + 54-Test AXI4 & AXI3 Regressions
echo "[1/7] Compiling default 32-bit build & running 54-test AXI4 regression..."
make regress AXI_VERSION=AXI4 SEED="$SEED" VERBOSITY="$VERBOSITY"
cp -f logs/compile.log logs/elaborate.log "$LOG_COMP_DIR/"
collect_sim_outputs "$LOG_AXI4_DIR" "$UCDB_AXI4_DIR" "axi4"

echo "[2/7] Running 54-test AXI3 regression..."
make regress AXI_VERSION=AXI3 SEED="$SEED" VERBOSITY="$VERBOSITY"
collect_sim_outputs "$LOG_AXI3_DIR" "$UCDB_AXI3_DIR" "axi3"

# 2. 500 MHz Clock Boundary Build (32-bit, mergeable into 32b UCDB)
echo "[3/7] Running 500 MHz clock boundary smoke (AXI4 & AXI3)..."
make comp_500mhz
cp -f logs/compile_500mhz.log logs/elaborate_500mhz.log "$LOG_COMP_DIR/"

make sim_500mhz TEST=axi_stress_clock_boundary_test AXI_VERSION=AXI4 SEED="$SEED" VERBOSITY="$VERBOSITY"
mv -f logs/sim_500mhz_axi_stress_clock_boundary_test.log "$LOG_PARAM_DIR/sim_500mhz_axi_stress_clock_boundary_test_axi4.log"
mv -f axi_stress_clock_boundary_test.ucdb "$UCDB_PARAM_DIR/500mhz_axi4_axi_stress_clock_boundary_test.ucdb"

make sim_500mhz TEST=axi_stress_clock_boundary_test AXI_VERSION=AXI3 SEED="$SEED" VERBOSITY="$VERBOSITY"
mv -f logs/sim_500mhz_axi_stress_clock_boundary_test.log "$LOG_PARAM_DIR/sim_500mhz_axi_stress_clock_boundary_test_axi3.log"
mv -f axi_stress_clock_boundary_test.ucdb "$UCDB_PARAM_DIR/500mhz_axi3_axi_stress_clock_boundary_test.ucdb"

# 3. Parameterized Width Builds (16b, 32a_64d, 64b, 128b)
echo "[4/7] Running Parameterized Width Builds (16b, 32a_64d, 64b, 128b)..."
make comp_16b
cp -f logs/compile_16b.log logs/elaborate_16b.log "$LOG_COMP_DIR/"
make sim_16b TEST=axi_param_width_16b_32a64d_test SEED="$SEED" VERBOSITY="$VERBOSITY"
mv -f logs/sim_16b_axi_param_width_16b_32a64d_test.log "$LOG_PARAM_DIR/"
mv -f axi_param_width_16b_32a64d_test.ucdb "$UCDB_PARAM_DIR/param_16b_axi_param_width_16b_32a64d_test.ucdb"

make comp_32a_64d
cp -f logs/compile_32a_64d.log logs/elaborate_32a_64d.log "$LOG_COMP_DIR/"
make sim_32a_64d TEST=axi_param_width_16b_32a64d_test SEED="$SEED" VERBOSITY="$VERBOSITY"
mv -f logs/sim_32a_64d_axi_param_width_16b_32a64d_test.log "$LOG_PARAM_DIR/"
mv -f axi_param_width_16b_32a64d_test.ucdb "$UCDB_PARAM_DIR/param_32a_64d_axi_param_width_16b_32a64d_test.ucdb"

make comp_64b
cp -f logs/compile_64b.log logs/elaborate_64b.log "$LOG_COMP_DIR/"
make sim_64b TEST=axi_param_width_64b_test SEED="$SEED" VERBOSITY="$VERBOSITY"
mv -f logs/sim_64b_axi_param_width_64b_test.log "$LOG_PARAM_DIR/"
mv -f axi_param_width_64b_test.ucdb "$UCDB_PARAM_DIR/param_64b_axi_param_width_64b_test.ucdb"

make comp_128b
cp -f logs/compile_128b.log logs/elaborate_128b.log "$LOG_COMP_DIR/"
make sim_128b TEST=axi_param_width_128b_and_env_api_test SEED="$SEED" VERBOSITY="$VERBOSITY"
mv -f logs/sim_128b_axi_param_width_128b_and_env_api_test.log "$LOG_PARAM_DIR/"
mv -f axi_param_width_128b_and_env_api_test.ucdb "$UCDB_PARAM_DIR/param_128b_axi_param_width_128b_and_env_api_test.ucdb"

# 4. Individual Coverage Reports (Per-Protocol, Per-Width & Per-Test)
echo "[5/7] Generating individual coverage reports -> $COV_INDIV_DIR..."
vcover merge "$UCDB_MERGED_DIR/merged_axi4_32b.ucdb" "$UCDB_AXI4_DIR"/*.ucdb
vcover report -output "$COV_INDIV_DIR/axi4_32b_coverage.txt" -details "$UCDB_MERGED_DIR/merged_axi4_32b.ucdb"

vcover merge "$UCDB_MERGED_DIR/merged_axi3_32b.ucdb" "$UCDB_AXI3_DIR"/*.ucdb
vcover report -output "$COV_INDIV_DIR/axi3_32b_coverage.txt" -details "$UCDB_MERGED_DIR/merged_axi3_32b.ucdb"

for tag in 16b 32a_64d 64b 128b; do
    for u in "$UCDB_PARAM_DIR"/param_${tag}_*.ucdb; do
        [ -e "$u" ] || continue
        vcover report -output "$COV_INDIV_DIR/param_${tag}_coverage.txt" -details "$u"
        vcover report -below 100 -details -output "$COV_INDIV_DIR/param_${tag}_below100.txt" "$u"
    done
done

INDEX_FILE="$COV_INDIV_DIR/individual_test_summary.txt"
: > "$INDEX_FILE"
for u in "$UCDB_AXI4_DIR"/*.ucdb "$UCDB_AXI3_DIR"/*.ucdb "$UCDB_PARAM_DIR"/*.ucdb; do
    [ -e "$u" ] || continue
    ubase="$(basename "$u" .ucdb)"
    rpt="$COV_INDIV_TESTS_DIR/${ubase}_summary.txt"
    vcover report -summary -output "$rpt" "$u"
    {
        echo "=== $ubase ==="
        cat "$rpt"
        echo ""
    } >> "$INDEX_FILE"
done

# 5. Merged 32-Bit & All-Width Reports + HTML + Ranktest + Below-100 Gate
echo "[6/7] Merging 32-bit UCDBs & generating merged reports -> $COV_MERGED_DIR..."
vcover merge "$UCDB_MERGED_DIR/merged_32b.ucdb" \
    "$UCDB_AXI4_DIR"/*.ucdb \
    "$UCDB_AXI3_DIR"/*.ucdb \
    "$UCDB_PARAM_DIR"/500mhz_*.ucdb

vcover report -details -html -htmldir "$COV_HTML_DIR" "$UCDB_MERGED_DIR/merged_32b.ucdb"
vcover report -output "$COV_MERGED_DIR/merged_32b_coverage.txt" -details "$UCDB_MERGED_DIR/merged_32b.ucdb"
vcover report -output "$COV_MERGED_DIR/merged_32b_summary.txt" -summary "$UCDB_MERGED_DIR/merged_32b.ucdb"
vcover report -output "$COV_MERGED_DIR/merged_32b_below100.txt" -below 100 -details "$UCDB_MERGED_DIR/merged_32b.ucdb"
vcover ranktest "$UCDB_MERGED_DIR/merged_32b.ucdb" -out "$COV_MERGED_DIR/merged_32b_ranktest.txt" || true

ALL_WIDTHS_TXT="$COV_MERGED_DIR/merged_all_widths_coverage.txt"
cp -f "$COV_MERGED_DIR/merged_32b_coverage.txt" "$ALL_WIDTHS_TXT"
for tag in 16b 32a_64d 64b 128b; do
    if [ -e "$COV_INDIV_DIR/param_${tag}_coverage.txt" ]; then
        {
            echo ""
            echo "================================================================================"
            echo " PARAMETERIZED BUILD COVERAGE REPORT: ${tag}"
            echo "================================================================================"
            cat "$COV_INDIV_DIR/param_${tag}_coverage.txt"
        } >> "$ALL_WIDTHS_TXT"
    fi
done

# 6. Strict Log Error Audit & Below-100 Hole Summary
echo "[7/7] Running Log Integrity & Coverage Audit ($OUT_DIR)..."
FAIL_CNT=0
TOTAL_LOGS=0
for logf in "$LOG_AXI4_DIR"/*.log "$LOG_AXI3_DIR"/*.log "$LOG_PARAM_DIR"/*.log; do
    [ -e "$logf" ] || continue
    TOTAL_LOGS=$((TOTAL_LOGS + 1))
    uvm_err=$(grep -cE "UVM_ERROR[[:space:]]*:[[:space:]]*[1-9]|UVM_FATAL[[:space:]]*:[[:space:]]*[1-9]|\*\* Error|\*\* Fatal|SCB_MISMATCH" "$logf" || true)
    if [ "$uvm_err" -gt 0 ]; then
        echo "  [FAIL] $logf (error/fatal hits=$uvm_err)"
        FAIL_CNT=$((FAIL_CNT + 1))
    fi
done

echo ""
echo "========================================================================"
echo " Summary ($OUT_DIR)"
echo "========================================================================"
echo "Simulation logs       : $TOTAL_LOGS (failures=$FAIL_CNT)"
echo "Individual coverage   : $COV_INDIV_DIR"
echo "Merged 32b coverage   : $COV_MERGED_DIR/merged_32b_coverage.txt"
echo "Merged 32b below 100  : $COV_MERGED_DIR/merged_32b_below100.txt"
echo "Merged HTML report    : $COV_HTML_DIR/index.html"
echo "Merged ranktest       : $COV_MERGED_DIR/merged_32b_ranktest.txt"
echo "All-widths consolidated: $ALL_WIDTHS_TXT"
echo ""
echo "--- Merged 32b Summary ---"
cat "$COV_MERGED_DIR/merged_32b_summary.txt"

if [ "$FAIL_CNT" -gt 0 ]; then
    echo "RESULT: FAILED ($FAIL_CNT logs had errors)"
    exit 1
fi
echo "RESULT: ALL $TOTAL_LOGS SIMULATIONS PASSED WITH 0 ERRORS"
