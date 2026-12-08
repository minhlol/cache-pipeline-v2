// Elaboration smoke top. Not a test. It exists so `run.ps1 lint` proves that
// cache_top's ports are legal and that every module in rtl/ compiles together.
`timescale 1ns/1ps
`include "cache_config.svh"

module smoke_top;
    localparam int LINE_WORDS = `CACHE_LINE_WORDS;
    localparam int ADDR_W     = `CACHE_ADDR_W;
    localparam int DATA_W     = `CACHE_DATA_W;
    localparam int ID_W       = `CACHE_ID_W;
    localparam int MSHRS      = `CACHE_MSHRS;

    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic              cpu_req_valid = 1'b0;
    logic              cpu_req_ready;
    logic [ADDR_W-1:0] cpu_req_addr = '0;
    logic              cpu_req_we = 1'b0;
    logic [DATA_W-1:0] cpu_req_wdata = '0;
    logic [3:0]        cpu_req_wmask = '0;
    logic [ID_W-1:0]   cpu_req_id = '0;

    logic              cpu_rsp_valid;
    logic              cpu_rsp_ready = 1'b1;
    logic [DATA_W-1:0] cpu_rsp_rdata;
    logic [ID_W-1:0]   cpu_rsp_id;
    logic              cpu_rsp_error;

    logic              mem_req_valid;
    logic              mem_req_ready = 1'b1;
    logic [ADDR_W-1:0] mem_req_addr;
    logic              mem_req_we;
    logic [DATA_W-1:0] mem_req_wdata;
    logic [3:0]        mem_req_wmask;
    logic [ID_W-1:0]   mem_req_id;

    logic              mem_rsp_valid = 1'b0;
    logic              mem_rsp_ready;
    logic [DATA_W-1:0] mem_rsp_data = '0;
    logic [7:0]        mem_rsp_beat = '0;
    logic              mem_rsp_last = 1'b0;
    logic [ID_W-1:0]   mem_rsp_id = '0;
    logic              mem_rsp_error = 1'b0;

    logic [31:0] stat_cycles, stat_accepted, stat_completed, stat_hits, stat_misses;
    logic [31:0] stat_merges, stat_retries, stat_bank_stalls, stat_mem_reads;
    logic [31:0] stat_mem_writes, stat_writebacks, stat_mshr_occupied;
    logic [MSHRS-1:0]             mshr_busy;
    logic [MSHRS-1:0][ADDR_W-1:0] mshr_line;

    cache_top dut (
        .clk(clk), .rst_n(rst_n),
        .cpu_req_valid(cpu_req_valid), .cpu_req_ready(cpu_req_ready),
        .cpu_req_addr(cpu_req_addr), .cpu_req_we(cpu_req_we),
        .cpu_req_wdata(cpu_req_wdata), .cpu_req_wmask(cpu_req_wmask),
        .cpu_req_id(cpu_req_id),
        .cpu_rsp_valid(cpu_rsp_valid), .cpu_rsp_ready(cpu_rsp_ready),
        .cpu_rsp_rdata(cpu_rsp_rdata), .cpu_rsp_id(cpu_rsp_id),
        .cpu_rsp_error(cpu_rsp_error),
        .mem_req_valid(mem_req_valid), .mem_req_ready(mem_req_ready),
        .mem_req_addr(mem_req_addr), .mem_req_we(mem_req_we),
        .mem_req_wdata(mem_req_wdata), .mem_req_wmask(mem_req_wmask),
        .mem_req_id(mem_req_id),
        .mem_rsp_valid(mem_rsp_valid), .mem_rsp_ready(mem_rsp_ready),
        .mem_rsp_data(mem_rsp_data), .mem_rsp_beat(mem_rsp_beat),
        .mem_rsp_last(mem_rsp_last), .mem_rsp_id(mem_rsp_id),
        .mem_rsp_error(mem_rsp_error),
        .stat_cycles(stat_cycles), .stat_accepted(stat_accepted),
        .stat_completed(stat_completed), .stat_hits(stat_hits),
        .stat_misses(stat_misses), .stat_merges(stat_merges),
        .stat_retries(stat_retries), .stat_bank_stalls(stat_bank_stalls),
        .stat_mem_reads(stat_mem_reads), .stat_mem_writes(stat_mem_writes),
        .stat_writebacks(stat_writebacks), .stat_mshr_occupied(stat_mshr_occupied),
        .mshr_busy(mshr_busy), .mshr_line(mshr_line)
    );

    always #5 clk = ~clk;

    initial begin
        repeat (2) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);
        $display("SMOKE ok line_words=%0d", LINE_WORDS);
        $finish;
    end
endmodule
