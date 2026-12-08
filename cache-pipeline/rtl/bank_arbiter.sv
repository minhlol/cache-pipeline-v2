// One grant per bank per cycle. Refill wins a tie because the entry cannot be released
// otherwise. The round-robin bit remembers which side lost, so that side holds priority
// on the next collision and neither stream starves.
`ifndef BANK_ARBITER_SV
`define BANK_ARBITER_SV
`include "cache_config.svh"

module bank_arbiter #(
    parameter int BANKS = `CACHE_BANKS
) (
    input  logic clk,
    input  logic rst_n,

    input  logic       lk_req,
    input  logic [7:0] lk_bank,
    input  logic       rf_req,
    input  logic [7:0] rf_bank,

    output logic       lk_gnt,
    output logic       rf_gnt,
    output logic [BANKS-1:0] busy,

    output logic [31:0] stat_conflicts
);
    // 1 means refill holds the priority when both sides name the same bank.
    logic rf_prio;

    logic lk_ok;
    logic rf_ok;
    logic tie;

    assign lk_ok = lk_req && (lk_bank < BANKS);
    assign rf_ok = rf_req && (rf_bank < BANKS);
    assign tie   = lk_ok && rf_ok && (lk_bank == rf_bank);

    assign lk_gnt = lk_ok && !(tie &&  rf_prio);
    assign rf_gnt = rf_ok && !(tie && !rf_prio);

    always_comb begin
        for (int b = 0; b < BANKS; b++) begin
            busy[b] = (lk_gnt && (lk_bank == b)) || (rf_gnt && (rf_bank == b));
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            rf_prio        <= 1'b1;
            stat_conflicts <= 32'd0;
        end else if (tie) begin
            stat_conflicts <= stat_conflicts + 32'd1;
            // The loser goes first next cycle, so a run of ties alternates.
            rf_prio        <= ~rf_prio;
        end
    end
endmodule
`endif
