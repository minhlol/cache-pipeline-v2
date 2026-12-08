// Geometry and widths shared by the RTL, the testbenches and the reference model.
// The same file is compiled into both sides so LINE_WORDS cannot drift (PDF bug log item 11).
`ifndef CACHE_CONFIG_SVH
`define CACHE_CONFIG_SVH

// Demo geometry: 8 set x 2 way x 4 word = 256 B. Large geometry: 128 x 4 x 16 = 32 KiB.
// Pass -DLARGE_GEOM to iverilog to build the large one.
`ifdef LARGE_GEOM
`define CACHE_SETS 128
`define CACHE_WAYS 4
`define CACHE_LINE_WORDS 16
`else
`define CACHE_SETS 8
`define CACHE_WAYS 2
`define CACHE_LINE_WORDS 4
`endif

`define CACHE_ADDR_W 32
`define CACHE_DATA_W 32
`define CACHE_ID_W 4
`define CACHE_MSHRS 4
`define CACHE_WAITERS 4
`define CACHE_REPLAY_DEPTH 8
`define CACHE_SB_DEPTH 4
`define CACHE_RSPQ_DEPTH 8
`define CACHE_BANKS 4

`define CACHE_LINE_BYTES (`CACHE_LINE_WORDS * 4)
`define CACHE_BANK_AW $clog2(`CACHE_BANKS)

`endif
