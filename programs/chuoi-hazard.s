# Chuoi chung trong bao cao: load-use, ALU forwarding, branch va flush.
addi x2, x0, 256
addi x4, x0, 5
addi x6, x0, 12
addi x10, x0, 7
sw   x10, 0(x2)
lw   x1, 0(x2)
add  x3, x1, x4
sub  x5, x3, x6
beq  x5, x0, thanh_cong
sw   x4, 4(x2)       # Lenh sai duong: tuyet doi khong duoc ghi bo nho.
addi x31, x0, -1
thanh_cong:
addi x11, x0, 42
sw   x11, 8(x2)
ebreak
