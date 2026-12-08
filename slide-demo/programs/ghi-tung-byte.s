addi x10, x0, 256
li x1, 0x11223344
sw x1, 0(x10)
addi x2, x0, 128
sb x2, 1(x10)
lb x3, 1(x10)
lbu x4, 1(x10)
li x5, 0xffee
sh x5, 2(x10)
lh x6, 2(x10)
lhu x7, 2(x10)
lw x8, 0(x10)
fence
ebreak
