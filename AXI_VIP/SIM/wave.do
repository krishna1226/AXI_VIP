# ==============================================================================
# WAVE.DO - Clean Standalone Waveform Setup for AXI VIP
# Supports: Single Master (Default), Single Slave, Both (Master+Slave), or All Lanes
# Runtime Selection:
#   make gui WAVE_MODE=both     (via WAVE_MODE environment variable)
#   vsim -gui -do wave.do       (Direct macro loading)
#   do wave.do [master|slave|both|all] (Interactive console)
# Styling: Native logic colors with Red highlighting for X, Z, U, W states
# ==============================================================================

onerror {resume}
view wave
quietly WaveActivateNextPane {} 0

set TOP_PATH "/axi_tb_top"
set M_IF     "$TOP_PATH/gen_axi_lane\[0\]/master_if"
set S_IF     "$TOP_PATH/gen_axi_lane\[0\]/slave_if"

# ------------------------------------------------------------------------------
# 1. LOGIC STATE COLORING (RED FOR UNKNOWN & HIGH-Z STATES)
# ------------------------------------------------------------------------------
set LogicStyleTable(LOGIC_X) {Solid red 1}
set LogicStyleTable(LOGIC_Z) {Solid red 1}
set LogicStyleTable(LOGIC_U) {Solid red 1}
set LogicStyleTable(LOGIC_W) {DoubleDash red 1}
catch { pref set Pref.Wave.logicXColor red }
catch { pref set Pref.Wave.logicZColor red }

# Log all simulation signals recursively for offline debug
log -r /*

# ------------------------------------------------------------------------------
# 2. RUNTIME MODE RESOLUTION
# ------------------------------------------------------------------------------
set RUNTIME_MODE "master"

if {[info exists env(WAVE_MODE)] && $env(WAVE_MODE) != ""} {
    set RUNTIME_MODE $env(WAVE_MODE)
} elseif {[info exists 1] && $1 != ""} {
    set RUNTIME_MODE $1
} elseif {[info exists WAVE_MODE] && $WAVE_MODE != ""} {
    set RUNTIME_MODE $WAVE_MODE
} elseif {[info exists env(WAVE_TYPE)] && $env(WAVE_TYPE) != ""} {
    set RUNTIME_MODE $env(WAVE_TYPE)
} elseif {[info exists WAVE_TYPE] && $WAVE_TYPE != ""} {
    set RUNTIME_MODE $WAVE_TYPE
}

if {$RUNTIME_MODE != "slave" && $RUNTIME_MODE != "both" && $RUNTIME_MODE != "all"} {
    set RUNTIME_MODE "master"
}

# ------------------------------------------------------------------------------
# 3. SYSTEM SIGNALS (CLOCK & RESET)
# ------------------------------------------------------------------------------
add wave -noupdate -divider -height 28 "SYSTEM SIGNALS"
add wave -noupdate -group "System"                         $TOP_PATH/clk
add wave -noupdate -group "System"                         $TOP_PATH/reset_n

# ------------------------------------------------------------------------------
# 4. AXI MASTER INTERFACE (Displayed for master and both modes)
# ------------------------------------------------------------------------------
if {$RUNTIME_MODE == "master" || $RUNTIME_MODE == "both"} {
    add wave -noupdate -divider -height 28 "AXI MASTER INTERFACE"

    # Write Address Channel (AW)
    add wave -noupdate -group "AW Channel" -radix hex          $M_IF/awid
    add wave -noupdate -group "AW Channel" -radix hex          $M_IF/awaddr
    add wave -noupdate -group "AW Channel" -radix unsigned     $M_IF/awlen
    add wave -noupdate -group "AW Channel" -radix hex          $M_IF/awsize
    add wave -noupdate -group "AW Channel" -radix hex          $M_IF/awburst
    add wave -noupdate -group "AW Channel"                     $M_IF/awvalid
    add wave -noupdate -group "AW Channel"                     $M_IF/awready

    # Write Data Channel (W)
    add wave -noupdate -group "W Channel"  -radix hex          $M_IF/wid
    add wave -noupdate -group "W Channel"  -radix hex          $M_IF/wdata
    add wave -noupdate -group "W Channel"  -radix hex          $M_IF/wstrb
    add wave -noupdate -group "W Channel"                      $M_IF/wlast
    add wave -noupdate -group "W Channel"                      $M_IF/wvalid
    add wave -noupdate -group "W Channel"                      $M_IF/wready

    # Write Response Channel (B)
    add wave -noupdate -group "B Channel"  -radix hex          $M_IF/bid
    add wave -noupdate -group "B Channel"  -radix hex          $M_IF/bresp
    add wave -noupdate -group "B Channel"                      $M_IF/bvalid
    add wave -noupdate -group "B Channel"                      $M_IF/bready

    # Read Address Channel (AR)
    add wave -noupdate -group "AR Channel" -radix hex          $M_IF/arid
    add wave -noupdate -group "AR Channel" -radix hex          $M_IF/araddr
    add wave -noupdate -group "AR Channel" -radix unsigned     $M_IF/arlen
    add wave -noupdate -group "AR Channel" -radix hex          $M_IF/arsize
    add wave -noupdate -group "AR Channel" -radix hex          $M_IF/arburst
    add wave -noupdate -group "AR Channel"                     $M_IF/arvalid
    add wave -noupdate -group "AR Channel"                     $M_IF/arready

    # Read Data Channel (R)
    add wave -noupdate -group "R Channel"  -radix hex          $M_IF/rid
    add wave -noupdate -group "R Channel"  -radix hex          $M_IF/rdata
    add wave -noupdate -group "R Channel"  -radix hex          $M_IF/rresp
    add wave -noupdate -group "R Channel"                      $M_IF/rlast
    add wave -noupdate -group "R Channel"                      $M_IF/rvalid
    add wave -noupdate -group "R Channel"                      $M_IF/rready
}

# ------------------------------------------------------------------------------
# 5. AXI SLAVE INTERFACE (Displayed for slave and both modes)
# ------------------------------------------------------------------------------
if {$RUNTIME_MODE == "slave" || $RUNTIME_MODE == "both"} {
    add wave -noupdate -divider -height 28 "AXI SLAVE INTERFACE"

    # Write Address Channel (AW)
    add wave -noupdate -group "Slave AW Channel" -radix hex          $S_IF/awid
    add wave -noupdate -group "Slave AW Channel" -radix hex          $S_IF/awaddr
    add wave -noupdate -group "Slave AW Channel" -radix unsigned     $S_IF/awlen
    add wave -noupdate -group "Slave AW Channel" -radix hex          $S_IF/awsize
    add wave -noupdate -group "Slave AW Channel" -radix hex          $S_IF/awburst
    add wave -noupdate -group "Slave AW Channel"                     $S_IF/awvalid
    add wave -noupdate -group "Slave AW Channel"                     $S_IF/awready

    # Write Data Channel (W)
    add wave -noupdate -group "Slave W Channel"  -radix hex          $S_IF/wid
    add wave -noupdate -group "Slave W Channel"  -radix hex          $S_IF/wdata
    add wave -noupdate -group "Slave W Channel"  -radix hex          $S_IF/wstrb
    add wave -noupdate -group "Slave W Channel"                      $S_IF/wlast
    add wave -noupdate -group "Slave W Channel"                      $S_IF/wvalid
    add wave -noupdate -group "Slave W Channel"                      $S_IF/wready

    # Write Response Channel (B)
    add wave -noupdate -group "Slave B Channel"  -radix hex          $S_IF/bid
    add wave -noupdate -group "Slave B Channel"  -radix hex          $S_IF/bresp
    add wave -noupdate -group "Slave B Channel"                      $S_IF/bvalid
    add wave -noupdate -group "Slave B Channel"                      $S_IF/bready

    # Read Address Channel (AR)
    add wave -noupdate -group "Slave AR Channel" -radix hex          $S_IF/arid
    add wave -noupdate -group "Slave AR Channel" -radix hex          $S_IF/araddr
    add wave -noupdate -group "Slave AR Channel" -radix unsigned     $S_IF/arlen
    add wave -noupdate -group "Slave AR Channel" -radix hex          $S_IF/arsize
    add wave -noupdate -group "Slave AR Channel" -radix hex          $S_IF/arburst
    add wave -noupdate -group "Slave AR Channel"                     $S_IF/arvalid
    add wave -noupdate -group "Slave AR Channel"                     $S_IF/arready

    # Read Data Channel (R)
    add wave -noupdate -group "Slave R Channel"  -radix hex          $S_IF/rid
    add wave -noupdate -group "Slave R Channel"  -radix hex          $S_IF/rdata
    add wave -noupdate -group "Slave R Channel"  -radix hex          $S_IF/rresp
    add wave -noupdate -group "Slave R Channel"                      $S_IF/rlast
    add wave -noupdate -group "Slave R Channel"                      $S_IF/rvalid
    add wave -noupdate -group "Slave R Channel"                      $S_IF/rready
}

# ------------------------------------------------------------------------------
# 5b. ALL-LANE MULTI-AGENT INTERFACES (Displayed for WAVE_MODE=all)
# ------------------------------------------------------------------------------
if {$RUNTIME_MODE == "all"} {
    for {set lane 0} {$lane < 16} {incr lane} {
        set L_M_IF "$TOP_PATH/gen_axi_lane\[$lane\]/master_if"
        set L_S_IF "$TOP_PATH/gen_axi_lane\[$lane\]/slave_if"
        set m_sig_ok [llength [find signals "$L_M_IF/awvalid"]]
        set s_sig_ok [llength [find signals "$L_S_IF/awvalid"]]
        if {$m_sig_ok == 0 && $s_sig_ok == 0} {
            break
        }

        add wave -noupdate -divider -height 28 "LANE $lane : AXI MASTER INTERFACE"
        add wave -noupdate -group "Lane $lane Master AW" -radix hex      $L_M_IF/awid
        add wave -noupdate -group "Lane $lane Master AW" -radix hex      $L_M_IF/awaddr
        add wave -noupdate -group "Lane $lane Master AW" -radix unsigned $L_M_IF/awlen
        add wave -noupdate -group "Lane $lane Master AW" -radix hex      $L_M_IF/awsize
        add wave -noupdate -group "Lane $lane Master AW" -radix hex      $L_M_IF/awburst
        add wave -noupdate -group "Lane $lane Master AW"                 $L_M_IF/awvalid
        add wave -noupdate -group "Lane $lane Master AW"                 $L_M_IF/awready
        add wave -noupdate -group "Lane $lane Master W"  -radix hex      $L_M_IF/wid
        add wave -noupdate -group "Lane $lane Master W"  -radix hex      $L_M_IF/wdata
        add wave -noupdate -group "Lane $lane Master W"  -radix hex      $L_M_IF/wstrb
        add wave -noupdate -group "Lane $lane Master W"                  $L_M_IF/wlast
        add wave -noupdate -group "Lane $lane Master W"                  $L_M_IF/wvalid
        add wave -noupdate -group "Lane $lane Master W"                  $L_M_IF/wready
        add wave -noupdate -group "Lane $lane Master B"  -radix hex      $L_M_IF/bid
        add wave -noupdate -group "Lane $lane Master B"  -radix hex      $L_M_IF/bresp
        add wave -noupdate -group "Lane $lane Master B"                  $L_M_IF/bvalid
        add wave -noupdate -group "Lane $lane Master B"                  $L_M_IF/bready
        add wave -noupdate -group "Lane $lane Master AR" -radix hex      $L_M_IF/arid
        add wave -noupdate -group "Lane $lane Master AR" -radix hex      $L_M_IF/araddr
        add wave -noupdate -group "Lane $lane Master AR" -radix unsigned $L_M_IF/arlen
        add wave -noupdate -group "Lane $lane Master AR" -radix hex      $L_M_IF/arsize
        add wave -noupdate -group "Lane $lane Master AR" -radix hex      $L_M_IF/arburst
        add wave -noupdate -group "Lane $lane Master AR"                 $L_M_IF/arvalid
        add wave -noupdate -group "Lane $lane Master AR"                 $L_M_IF/arready
        add wave -noupdate -group "Lane $lane Master R"  -radix hex      $L_M_IF/rid
        add wave -noupdate -group "Lane $lane Master R"  -radix hex      $L_M_IF/rdata
        add wave -noupdate -group "Lane $lane Master R"  -radix hex      $L_M_IF/rresp
        add wave -noupdate -group "Lane $lane Master R"                  $L_M_IF/rlast
        add wave -noupdate -group "Lane $lane Master R"                  $L_M_IF/rvalid
        add wave -noupdate -group "Lane $lane Master R"                  $L_M_IF/rready

        add wave -noupdate -divider -height 28 "LANE $lane : AXI SLAVE INTERFACE"
        add wave -noupdate -group "Lane $lane Slave AW"  -radix hex      $L_S_IF/awid
        add wave -noupdate -group "Lane $lane Slave AW"  -radix hex      $L_S_IF/awaddr
        add wave -noupdate -group "Lane $lane Slave AW"  -radix unsigned $L_S_IF/awlen
        add wave -noupdate -group "Lane $lane Slave AW"  -radix hex      $L_S_IF/awsize
        add wave -noupdate -group "Lane $lane Slave AW"  -radix hex      $L_S_IF/awburst
        add wave -noupdate -group "Lane $lane Slave AW"                  $L_S_IF/awvalid
        add wave -noupdate -group "Lane $lane Slave AW"                  $L_S_IF/awready
        add wave -noupdate -group "Lane $lane Slave W"   -radix hex      $L_S_IF/wid
        add wave -noupdate -group "Lane $lane Slave W"   -radix hex      $L_S_IF/wdata
        add wave -noupdate -group "Lane $lane Slave W"   -radix hex      $L_S_IF/wstrb
        add wave -noupdate -group "Lane $lane Slave W"                   $L_S_IF/wlast
        add wave -noupdate -group "Lane $lane Slave W"                   $L_S_IF/wvalid
        add wave -noupdate -group "Lane $lane Slave W"                   $L_S_IF/wready
        add wave -noupdate -group "Lane $lane Slave B"   -radix hex      $L_S_IF/bid
        add wave -noupdate -group "Lane $lane Slave B"   -radix hex      $L_S_IF/bresp
        add wave -noupdate -group "Lane $lane Slave B"                   $L_S_IF/bvalid
        add wave -noupdate -group "Lane $lane Slave B"                   $L_S_IF/bready
        add wave -noupdate -group "Lane $lane Slave AR"  -radix hex      $L_S_IF/arid
        add wave -noupdate -group "Lane $lane Slave AR"  -radix hex      $L_S_IF/araddr
        add wave -noupdate -group "Lane $lane Slave AR"  -radix unsigned $L_S_IF/arlen
        add wave -noupdate -group "Lane $lane Slave AR"  -radix hex      $L_S_IF/arsize
        add wave -noupdate -group "Lane $lane Slave AR"  -radix hex      $L_S_IF/arburst
        add wave -noupdate -group "Lane $lane Slave AR"                  $L_S_IF/arvalid
        add wave -noupdate -group "Lane $lane Slave AR"                  $L_S_IF/arready
        add wave -noupdate -group "Lane $lane Slave R"   -radix hex      $L_S_IF/rid
        add wave -noupdate -group "Lane $lane Slave R"   -radix hex      $L_S_IF/rdata
        add wave -noupdate -group "Lane $lane Slave R"   -radix hex      $L_S_IF/rresp
        add wave -noupdate -group "Lane $lane Slave R"                   $L_S_IF/rlast
        add wave -noupdate -group "Lane $lane Slave R"                   $L_S_IF/rvalid
        add wave -noupdate -group "Lane $lane Slave R"                   $L_S_IF/rready
    }
}

# ------------------------------------------------------------------------------
# 6. GUI DISPLAY FORMATTING & AUTO-EXECUTION
# ------------------------------------------------------------------------------
TreeUpdate [SetDefaultTree]
configure wave -namecolwidth 220
configure wave -valuecolwidth 120
configure wave -justifyvalue left
configure wave -signalnamewidth 1
configure wave -timelineunits ns

# Execute simulation to completion and fit full history
run -all
update
wave zoom full
