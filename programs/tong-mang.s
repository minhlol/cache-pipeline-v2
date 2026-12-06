# Ghi 1..8 roi tinh tong 36. Hai vong lap co nhanh quay lui.
addi x2, x0, 256
addi x3, x0, 9
addi x4, x0, 1
ghi:
sw x4, 0(x2)
addi x2, x2, 4
addi x4, x4, 1
bne x4, x3, ghi
addi x2, x0, 256
addi x3, x0, 8
addi x5, x0, 0
cong:
lw x6, 0(x2)
add x5, x5, x6
addi x2, x2, 4
addi x3, x3, -1
bne x3, x0, cong
sw x5, 0(x2)
ebreak
