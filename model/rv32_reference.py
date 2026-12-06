"""Sequential architectural oracle and tiny assembler for the teaching RV32I subset.
No timing model: never use its step count as RTL cycles. EBREAK is a demo terminator.
Reference: https://docs.riscv.org/reference/isa/unpriv/rv32.html
"""

from pathlib import Path
import re

MASK = 0xFFFFFFFF
EBREAK = 0x00100073
ROM_WORDS = 4096


def signed(x, bits=32):
    x &= (1 << bits) - 1
    return x - (1 << bits) if x >> (bits - 1) else x


def reg(s):
    if s == "zero":
        return 0
    if not re.fullmatch(r"x(?:[0-9]|[12][0-9]|3[01])", s):
        raise ValueError(f"Invalid register {s}")
    return int(s[1:])


def assemble(text):
    labels = {}
    lines = []
    pc = 0
    for raw in text.splitlines():
        raw = raw.split("#")[0].strip()
        if not raw:
            continue
        if ":" in raw:
            label, raw = raw.split(":", 1)
            if label in labels:
                raise ValueError("Duplicate label")
            labels[label.strip()] = pc
            raw = raw.strip()
        if not raw:
            continue
        p = re.split(r"[\s,()]+", raw)
        p = [x for x in p if x]
        if p[0] == "li":
            rd = reg(p[1])
            v = signed(int(p[2], 0))
            hi = (v + 0x800) >> 12
            lo = v - (hi << 12)
            if -2048 <= v <= 2047:
                expanded = [["addi", f"x{rd}", "x0", str(v)]]
            else:
                expanded = [
                    ["lui", f"x{rd}", str(hi & 0xFFFFF)],
                    ["addi", f"x{rd}", f"x{rd}", str(lo)],
                ]
        elif p[0] == "nop":
            expanded = [["addi", "x0", "x0", "0"]]
        elif p[0] == "j":
            expanded = [["jal", "x0", p[1]]]
        else:
            expanded = [p]
        for x in expanded:
            lines.append((pc, x, raw))
            pc += 4
    code = []
    listing = []
    r_ops = {
        "add": (0, 0),
        "sub": (0, 32),
        "sll": (1, 0),
        "slt": (2, 0),
        "sltu": (3, 0),
        "xor": (4, 0),
        "srl": (5, 0),
        "sra": (5, 32),
        "or": (6, 0),
        "and": (7, 0),
    }
    i_ops = {
        "addi": 0,
        "slti": 2,
        "sltiu": 3,
        "xori": 4,
        "ori": 6,
        "andi": 7,
        "slli": 1,
        "srli": 5,
        "srai": 5,
    }
    loads = {"lb": 0, "lh": 1, "lw": 2, "lbu": 4, "lhu": 5}
    stores = {"sb": 0, "sh": 1, "sw": 2}
    branches = {"beq": 0, "bne": 1, "blt": 4, "bge": 5, "bltu": 6, "bgeu": 7}

    def imm(v, bits):
        if not -(1 << (bits - 1)) <= v < (1 << (bits - 1)):
            raise ValueError(f"Immediate {v} does not fit signed {bits} bits")
        return v & ((1 << bits) - 1)

    for pc, p, raw in lines:
        op = p[0]
        if op in r_ops:
            f3, f7 = r_ops[op]
            ins = (
                f7 << 25
                | reg(p[3]) << 20
                | reg(p[2]) << 15
                | f3 << 12
                | reg(p[1]) << 7
                | 0x33
            )
        elif op in i_ops:
            v = int(p[3], 0)
            if op in ("slli", "srli", "srai"):
                if not 0 <= v < 32:
                    raise ValueError("Shift out of range")
                v |= 0x400 if op == "srai" else 0
            else:
                v = imm(v, 12)
            ins = v << 20 | reg(p[2]) << 15 | i_ops[op] << 12 | reg(p[1]) << 7 | 0x13
        elif op in loads or op == "jalr":
            v = imm(int(p[2], 0), 12)
            ins = (
                v << 20
                | reg(p[3]) << 15
                | (loads.get(op, 0)) << 12
                | reg(p[1]) << 7
                | (0x67 if op == "jalr" else 3)
            )
        elif op in stores:
            v = imm(int(p[2], 0), 12)
            ins = (
                (v >> 5) << 25
                | reg(p[1]) << 20
                | reg(p[3]) << 15
                | stores[op] << 12
                | (v & 31) << 7
                | 0x23
            )
        elif op in branches:
            delta = labels[p[3]] - pc if p[3] in labels else int(p[3], 0)
            v = imm(delta, 13)
            if v & 1:
                raise ValueError("Odd branch offset")
            ins = (
                ((v >> 12) & 1) << 31
                | ((v >> 5) & 63) << 25
                | reg(p[2]) << 20
                | reg(p[1]) << 15
                | branches[op] << 12
                | ((v >> 1) & 15) << 8
                | ((v >> 11) & 1) << 7
                | 0x63
            )
        elif op in ("lui", "auipc"):
            ins = (
                (int(p[2], 0) & 0xFFFFF) << 12
                | reg(p[1]) << 7
                | (0x37 if op == "lui" else 0x17)
            )
        elif op == "jal":
            delta = labels[p[2]] - pc if p[2] in labels else int(p[2], 0)
            v = imm(delta, 21)
            if v & 1:
                raise ValueError("Odd jump offset")
            ins = (
                ((v >> 20) & 1) << 31
                | ((v >> 1) & 1023) << 21
                | ((v >> 11) & 1) << 20
                | ((v >> 12) & 255) << 12
                | reg(p[1]) << 7
                | 0x6F
            )
        elif op == "fence":
            ins = 0x0FF0000F
        elif op == "ebreak":
            ins = 0x00100073
        elif op == ".word":
            ins = int(p[1], 0)
        else:
            raise ValueError(f"Unsupported assembly instruction: {op}")
        code.append(ins & MASK)
        listing.append(dict(pc=pc, instruction=ins & MASK, assembly=raw))
    return code, listing


def execute(code, max_steps=100000):
    regs = [0] * 32
    mem = {}
    pc = 0
    commits = []
    cause = 0
    read = lambda a: mem.get(a, a ^ 0xA5A5A5E5)
    # Mirror the instruction ROM the testbench builds: every word past the program is
    # EBREAK, so a program without a terminator stops there instead of running off.
    rom = code + [EBREAK] * max(0, ROM_WORDS - len(code))
    for step in range(max_steps):
        if pc & 3:
            cause = 1
            break
        if pc // 4 >= ROM_WORDS:
            # Beyond the ROM the testbench presents 0xffffffff, an illegal instruction.
            cause = 2
            break
        ins = rom[pc // 4]
        op = ins & 127
        rd = (ins >> 7) & 31
        f3 = (ins >> 12) & 7
        rs1 = (ins >> 15) & 31
        rs2 = (ins >> 20) & 31
        f7 = ins >> 25
        a = regs[rs1]
        b = regs[rs2]
        v = 0
        write = False
        next_pc = pc + 4
        error = 0
        immediate = signed(ins >> 20, 12)
        if ins == EBREAK:
            break
        if op == 0x37:
            v = ins & 0xFFFFF000
            write = True
        elif op == 0x17:
            v = pc + (ins & 0xFFFFF000)
            write = True
        elif op in (0x33, 0x13):
            write = True
            rhs = b if op == 0x33 else immediate & MASK
            sh = rhs & 31
            if op == 0x33 and f7 not in (0, 32):
                error = 2
            if op == 0x33 and f7 == 32 and f3 not in (0, 5):
                error = 2
            if op == 0x13 and (
                (f3 == 1 and f7 != 0) or (f3 == 5 and f7 not in (0, 32))
            ):
                error = 2
            if f3 == 0:
                v = a - rhs if op == 0x33 and f7 == 32 else a + rhs
            elif f3 == 1:
                v = a << sh
            elif f3 == 2:
                v = int(signed(a) < signed(rhs))
            elif f3 == 3:
                v = int(a < rhs)
            elif f3 == 4:
                v = a ^ rhs
            elif f3 == 5:
                v = signed(a) >> sh if f7 == 32 else a >> sh
            elif f3 == 6:
                v = a | rhs
            elif f3 == 7:
                v = a & rhs
        elif op in (3, 0x23):
            if op == 0x23:
                immediate = signed(((ins >> 25) << 5) | ((ins >> 7) & 31), 12)
            addr = (a + immediate) & MASK
            size = 1 << (f3 & 3)
            if (op == 3 and f3 not in (0, 1, 2, 4, 5)) or (
                op == 0x23 and f3 not in (0, 1, 2)
            ):
                error = 2
            elif addr % size:
                error = 4
            else:
                base = addr & ~3
                shift = (addr & 3) * 8
                mask = (1 << (8 * size)) - 1
                if op == 3:
                    v = (read(base) >> shift) & mask
                    if f3 < 4:
                        v = signed(v, 8 * size)
                    write = True
                else:
                    mem[base] = (read(base) & ~(mask << shift)) | ((b & mask) << shift)
        elif op == 0x63:
            off = (
                ((ins >> 31) << 12)
                | (((ins >> 7) & 1) << 11)
                | (((ins >> 25) & 63) << 5)
                | (((ins >> 8) & 15) << 1)
            )
            compare = {
                0: a == b,
                1: a != b,
                4: signed(a) < signed(b),
                5: signed(a) >= signed(b),
                6: a < b,
                7: a >= b,
            }
            if f3 not in compare:
                error = 2
            elif compare[f3]:
                next_pc = (pc + signed(off, 13)) & MASK
        elif op == 0x6F:
            off = (
                ((ins >> 31) << 20)
                | (((ins >> 12) & 255) << 12)
                | (((ins >> 20) & 1) << 11)
                | (((ins >> 21) & 1023) << 1)
            )
            v = pc + 4
            write = True
            next_pc = (pc + signed(off, 21)) & MASK
        elif op == 0x67:
            if f3 != 0:
                error = 2
            v = pc + 4
            write = True
            next_pc = (a + immediate) & 0xFFFFFFFE
        elif op == 0x0F:
            if f3 != 0:
                error = 2
        else:
            error = 2
        if next_pc & 3:
            error = 1
        if error:
            cause = error
            break
        if write and rd:
            regs[rd] = v & MASK
        commits.append(
            dict(
                pc=pc,
                instruction=ins,
                rd=rd,
                write=int(write and rd != 0),
                data=v & MASK,
            )
        )
        regs[0] = 0
        pc = next_pc
    else:
        raise RuntimeError("Reference execution timed out")
    return dict(
        registers=regs,
        memory={str(a): v for a, v in mem.items() if v != (a ^ 0xA5A5A5E5)},
        commits=commits,
        halt_cause=cause,
    )
