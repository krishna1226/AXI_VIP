//------------------------------------------------------------------------------
// File        : axi_defines.svh
// Role        : Preprocessor macro definitions header
// Author      : krishna.p
// Description : Header file containing protocol macro constants. Safe to include
//               across multiple compilation units.
//------------------------------------------------------------------------------

`ifndef AXI_DEFINES_SVH
`define AXI_DEFINES_SVH

`ifndef AXI_DEFAULT_ADDR_WIDTH
`define AXI_DEFAULT_ADDR_WIDTH 32
`endif

`ifndef AXI_DEFAULT_DATA_WIDTH
`define AXI_DEFAULT_DATA_WIDTH 32
`endif

`ifndef AXI_DEFAULT_ID_WIDTH
`define AXI_DEFAULT_ID_WIDTH   4
`endif

`ifndef AXI_DEFAULT_STRB_WIDTH
`define AXI_DEFAULT_STRB_WIDTH (`AXI_DEFAULT_DATA_WIDTH / 8)
`endif

`ifndef AXI_MAX_AGENTS
`define AXI_MAX_AGENTS 4
`endif

`ifndef AXI_CLOCK_HALF_PERIOD
`define AXI_CLOCK_HALF_PERIOD 5ns
`endif

`ifndef AXI_RESET_CYCLES
`define AXI_RESET_CYCLES 2
`endif

`endif // AXI_DEFINES_SVH
