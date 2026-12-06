// bank_arbiter.sv
// Chọn một trong B nguồn request để đưa vào mảng, tránh bank đang bị refill giữ.
// Round-robin trên các nguồn, và một bank bận thì nguồn nhắm bank đó không được grant.

module bank_arbiter #(
    parameter B     = 2,          // số nguồn request
    parameter NBANK = 4,
    parameter IDX_W = 2
) (
    input  logic                clk,
    input  logic                rst_n,

    input  logic [B-1:0]        req_valid,
    input  logic [B-1:0][IDX_W-1:0] req_bank,

    input  logic [NBANK-1:0]    bank_busy,   // bank đang bị refill ghi trong chu kỳ này

    output logic [B-1:0]        grant,       // one-hot, tối đa một grant mỗi chu kỳ
    output logic                grant_valid,
    output logic [IDX_W-1:0]    grant_bank
);
    logic [$clog2(B)-1:0] prio_q;

    logic [B-1:0] candidate;
    logic [B-1:0] rotated;
    integer k;

    always_comb begin
        candidate = '0;
        for (int b = 0; b < B; b++)
            candidate[b] = req_valid[b] && !bank_busy[req_bank[b]];
    end

    // xoay vòng ưu tiên: nguồn prio_q được xét trước
    always_comb begin
        logic found;
        found = 1'b0;
        grant = '0;
        for (int i = 0; i < B; i++) begin
            k = (prio_q + i) % B;
            if (candidate[k] && !found) begin
                grant[k] = 1'b1;
                found = 1'b1;
            end
        end
        grant_valid = found;
        grant_bank  = '0;
        for (int b = 0; b < B; b++)
            if (grant[b]) grant_bank = req_bank[b];
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            prio_q <= '0;
        else if (grant_valid) begin
            for (int b = 0; b < B; b++)
                if (grant[b]) prio_q <= ($clog2(B))'(b + 1);
        end
    end
endmodule
