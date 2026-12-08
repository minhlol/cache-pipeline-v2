// Integration point. Owns the CPU request queue, the response queue, the replay path
// and the memory side. A response payload stays stable while rsp_valid && !rsp_ready.
`ifndef CACHE_TOP_SV
`define CACHE_TOP_SV
`include "cache_config.svh"

module cache_top #(
    parameter int SETS       = `CACHE_SETS,
    parameter int WAYS       = `CACHE_WAYS,
    parameter int LINE_WORDS = `CACHE_LINE_WORDS,
    parameter int BANKS      = `CACHE_BANKS,
    parameter int MSHRS      = `CACHE_MSHRS,
    parameter int ADDR_W     = `CACHE_ADDR_W,
    parameter int DATA_W     = `CACHE_DATA_W,
    parameter int ID_W       = `CACHE_ID_W
) (
    input  logic clk,
    input  logic rst_n,

    // CPU side
    input  logic              cpu_req_valid,
    output logic              cpu_req_ready,
    input  logic [ADDR_W-1:0] cpu_req_addr,
    input  logic              cpu_req_we,
    input  logic [DATA_W-1:0] cpu_req_wdata,
    input  logic [3:0]        cpu_req_wmask,
    input  logic [ID_W-1:0]   cpu_req_id,

    output logic              cpu_rsp_valid,
    input  logic              cpu_rsp_ready,
    output logic [DATA_W-1:0] cpu_rsp_rdata,
    output logic [ID_W-1:0]   cpu_rsp_id,
    output logic              cpu_rsp_error,

    // memory side
    output logic              mem_req_valid,
    input  logic              mem_req_ready,
    output logic [ADDR_W-1:0] mem_req_addr,
    output logic              mem_req_we,
    output logic [ID_W-1:0]   mem_req_id,

    input  logic              mem_rsp_valid,
    output logic              mem_rsp_ready,
    input  logic [DATA_W-1:0] mem_rsp_data,
    input  logic [7:0]        mem_rsp_beat,
    input  logic              mem_rsp_last,
    input  logic [ID_W-1:0]   mem_rsp_id,
    input  logic              mem_rsp_error,

    // counters
    output logic [31:0] stat_cycles,
    output logic [31:0] stat_accepted,
    output logic [31:0] stat_completed,
    output logic [31:0] stat_hits,
    output logic [31:0] stat_misses,
    output logic [31:0] stat_merges,
    output logic [31:0] stat_retries,
    output logic [31:0] stat_bank_stalls,
    output logic [31:0] stat_mem_reads,
    output logic [31:0] stat_mem_writes,
    output logic [31:0] stat_writebacks,
    output logic [31:0] stat_mshr_occupied,

    // debug
    output logic [MSHRS-1:0]             mshr_busy,
    output logic [MSHRS-1:0][ADDR_W-1:0] mshr_line
);
    assign cpu_req_ready     = 1'b0;
    assign cpu_rsp_valid     = 1'b0;
    assign cpu_rsp_rdata     = '0;
    assign cpu_rsp_id        = '0;
    assign cpu_rsp_error     = 1'b0;
    assign mem_req_valid     = 1'b0;
    assign mem_req_addr      = '0;
    assign mem_req_we        = 1'b0;
    assign mem_req_id        = '0;
    assign mem_rsp_ready     = 1'b0;
    assign stat_cycles       = '0;
    assign stat_accepted     = '0;
    assign stat_completed    = '0;
    assign stat_hits         = '0;
    assign stat_misses       = '0;
    assign stat_merges       = '0;
    assign stat_retries      = '0;
    assign stat_bank_stalls  = '0;
    assign stat_mem_reads    = '0;
    assign stat_mem_writes   = '0;
    assign stat_writebacks   = '0;
    assign stat_mshr_occupied= '0;
    assign mshr_busy         = '0;
    assign mshr_line         = '0;
endmodule
`endif
