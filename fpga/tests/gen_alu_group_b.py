#!/usr/bin/env python3
"""
EX716 FPGA Group B ALU regression test generator.

Generate assembly programs and independent expected
instruction-boundary states for the following addressing modes:

    immediate        ADD, SUB, CMP, AND, OR, XOR
    indirect         ADDI, SUBI, CMPI, ANDI, ORI, XORI
    double_indirect  ADDII, SUBII, CMPII, ANDII, ORII, XORII

Expected arithmetic results and flags are explicitly defined
rather than calculated using an ALU simulation.

Usage:

    python3 tests/gen_alu_group_b.py
    python3 tests/gen_alu_group_b.py --mode immediate
    python3 tests/gen_alu_group_b.py --mode indirect
    python3 tests/gen_alu_group_b.py --mode double_indirect
    python3 tests/gen_alu_group_b.py --mode all

Generated files are written beside this script.
"""

import argparse
from pathlib import Path


OUT = Path(__file__).resolve().parent


# ============================================================
# Opcode definitions
# ============================================================

OPCODES = {
    'PUSH':     1,
    'POPNULL':  6,

    'CMP':     11,
    'CMPS':    12,
    'CMPI':    13,
    'CMPII':   14,

    'ADD':     15,
    'ADDS':    16,
    'ADDI':    17,
    'ADDII':   18,

    'SUB':     19,
    'SUBI':    21,
    'SUBII':   22,

    'OR':      23,
    'ORI':     25,
    'ORII':    26,

    'AND':     27,
    'ANDI':    29,
    'ANDII':   30,

    'XOR':     31,
    'XORI':    33,
    'XORII':   34,
}


# ============================================================
# Addressing mode definitions
#
# Each tuple contains:
#
#   Filename group suffix
#   Opcode suffix
#   Number of dereferences
#   Expected execution cycles
#   Expected READ16 transactions
# ============================================================

MODES = {
    'immediate':       ('b1', '',   0, 12, 1),
    'indirect':        ('b2', 'I',  1, 17, 2),
    'double_indirect': ('b3', 'II', 2, 22, 3),
}


# ============================================================
# Explicit arithmetic test vectors
#
# Each tuple contains:
#
#   Operand A
#   Operand B
#   Expected arithmetic result
#   Expected FLAGS
#
# FLAGS:
#
#   Bit 0 = Z (Zero)
#   Bit 1 = N (Negative)
#   Bit 2 = C (Carry or borrow)
#   Bit 3 = O (Signed overflow)
#
# SUB vectors are also used for CMP, since both instructions
# perform the same arithmetic operation. CMP does not write
# the arithmetic result back to the stack.
# ============================================================

ADD_VECTORS = [
    (0x0001, 0x0002, 0x0003, 0x0),
    (0x0000, 0x0000, 0x0000, 0x1),
    (0xFFFF, 0x0001, 0x0000, 0x5),
    (0x7FFF, 0x0001, 0x8000, 0xA),
    (0x8000, 0x8000, 0x0000, 0xD),
    (0xFFFF, 0xFFFF, 0xFFFE, 0x6),
    (0x8000, 0x0001, 0x8001, 0x2),
    (0x1234, 0x4321, 0x5555, 0x0),
]

SUB_VECTORS = [
    (0x0003, 0x0001, 0x0002, 0x0),
    (0x0001, 0x0001, 0x0000, 0x1),
    (0x0000, 0x0001, 0xFFFF, 0x6),
    (0x8000, 0x0001, 0x7FFF, 0x8),
    (0x7FFF, 0xFFFF, 0x8000, 0xE),
    (0xFFFF, 0xFFFF, 0x0000, 0x1),
    (0x8001, 0x0001, 0x8000, 0x2),
    (0xFFFF, 0x0001, 0xFFFE, 0x2),
    (0x1234, 0x4321, 0xCF13, 0x6),
]

AND_VECTORS = [
    (0xF0F0, 0x0FF0, 0x00F0, 0x0),
    (0xAAAA, 0x5555, 0x0000, 0x1),
    (0xFFFF, 0x8001, 0x8001, 0x2),
    (0x0000, 0xFFFF, 0x0000, 0x1),
    (0xFFFF, 0xFFFF, 0xFFFF, 0x2),
]

OR_VECTORS = [
    (0x0000, 0x0000, 0x0000, 0x1),
    (0x1234, 0x00F0, 0x12F4, 0x0),
    (0x8000, 0x0001, 0x8001, 0x2),
    (0xAAAA, 0x5555, 0xFFFF, 0x2),
    (0x0000, 0x1234, 0x1234, 0x0),
]

XOR_VECTORS = [
    (0xAAAA, 0xAAAA, 0x0000, 0x1),
    (0xAAAA, 0x5555, 0xFFFF, 0x2),
    (0xFFFF, 0x8000, 0x7FFF, 0x0),
    (0x1234, 0x0000, 0x1234, 0x0),
    (0x0000, 0x8000, 0x8000, 0x2),
]

VECTORS = {
    'ADD': ADD_VECTORS,
    'SUB': SUB_VECTORS,
    'CMP': SUB_VECTORS,
    'AND': AND_VECTORS,
    'OR':  OR_VECTORS,
    'XOR': XOR_VECTORS,
}


# ============================================================
# Test program generator
#
# Each instance maintains independent architectural state and
# transaction counters for one addressing mode.
# ============================================================

class TestProgram:

    def __init__(self, mode):

        self.mode = mode

        (
            self.group,
            self.suffix,
            self.dereferences,
            self.alu_cycles,
            self.alu_reads
        ) = MODES[mode]

        self.asm = [
            'I common.mc',
            '.ORG 0',
        ]

        self.checks = []
        self.stack = []

        self.pc = 0
        self.flags = 0

        self.clocks = 0
        self.instructions = 0
        self.read8 = 0
        self.read16 = 0
        self.write16 = 0

        self.vector_count = 0

        # Memory operands and pointer tables are placed well
        # above the generated executable instructions.

        self.data = {}
        self.next_data_address = 0x8000


    # --------------------------------------------------------
    # Allocate a word in the assembly program's data area.
    #
    # Return its 16-bit address for use as an operand or pointer.
    # --------------------------------------------------------

    def allocate_word(self, value):

        address = self.next_data_address

        assert 0 <= value <= 0xFFFF
        assert address <= 0xFFFE

        self.data[address] = value

        self.next_data_address += 2

        return address


    # --------------------------------------------------------
    # Construct the instruction operand for the selected
    # addressing mode.
    #
    # Immediate:
    #     instruction operand = value
    #
    # Indirect:
    #     instruction operand = address of value
    #
    # Double indirect:
    #     instruction operand = address of pointer
    #     pointer contains address of value
    # --------------------------------------------------------

    def make_operand(self, value):

        operand = value

        for _ in range(self.dereferences):
            operand = self.allocate_word(operand)

        return operand


    # --------------------------------------------------------
    # Generate an instruction and its expected architectural
    # state at the instruction completion boundary.
    # --------------------------------------------------------

    def emit(self, op, value=None, result=None, new_flags=None):

        instruction = '@' + op

        if value is not None:
            instruction += f' 0x{value:04X}'

        self.asm.append(instruction)

        # Default properties for a single-byte instruction.

        length = 1
        cycles = 7
        operand_reads = 0

        if op == 'PUSH':

            assert value is not None
            assert len(self.stack) < 253

            self.stack.append(value)

            length = 3
            cycles = 12
            operand_reads = 1

        elif op == 'POPNULL':

            assert self.stack
            self.stack.pop()

        elif op == 'CMPS':

            assert len(self.stack) >= 2

            # Stack comparison preserves both operands.

        elif op == 'ADDS':

            assert len(self.stack) >= 2

            self.stack.pop()
            self.stack[-1] = result

        else:

            # All remaining instructions belong to Group B.

            assert self.stack
            assert value is not None

            length = 3
            cycles = self.alu_cycles
            operand_reads = self.alu_reads

            # CMP updates FLAGS without modifying TOS.

            if op not in ('CMP', 'CMPI', 'CMPII'):

                assert result is not None
                self.stack[-1] = result

        if new_flags is not None:
            self.flags = new_flags

        self.pc = (self.pc + length) & 0xFFFF

        self.instructions += 1
        self.clocks += cycles
        self.read8 += 1
        self.read16 += operand_reads

        tos = self.stack[-1] if self.stack else 0

        sft = (
            self.stack[-2]
            if len(self.stack) >= 2
            else 0
        )

        # Preserve the existing Group A testbench interface.

        self.checks.append(
            f'execute_instruction("{op}", '
            f"8'h{OPCODES[op]:02X}, "
            f"16'h{self.pc:04X}, "
            f"8'd{len(self.stack)}, "
            f"16'h{tos:04X}, "
            f"16'h{sft:04X}, "
            f"8'h{self.flags:02X}, "
            f'{cycles});'
        )


    # --------------------------------------------------------
    # Establish a known initial FLAGS value using previously
    # verified Group A instructions.
    #
    # 8000 + 8000 = 0000
    #
    # FLAGS = 0D (Zero, Carry, Overflow)
    #
    # Starting with these flags set helps detect instructions
    # that fail to clear old flag values.
    # --------------------------------------------------------

    def seed_flags(self):

        assert not self.stack

        self.emit('PUSH', 0x8000)
        self.emit('PUSH', 0x8000)

        self.emit(
            'ADDS',
            result=0x0000,
            new_flags=0x0D
        )

        self.emit('POPNULL')

        assert not self.stack
        assert self.flags == 0x0D


    # --------------------------------------------------------
    # Generate one complete ALU test vector.
    #
    # The sentinel in SFT detects accidental stack reduction
    # or corruption of the second stack entry.
    # --------------------------------------------------------

    def generate_vector(self, operation, a, b, result, flags):

        assert not self.stack

        self.vector_count += 1

        opcode = operation + self.suffix

        self.asm.append('')
        self.asm.append(
            f'# Test {self.vector_count:03d}: '
            f'{opcode} A={a:04X} B={b:04X}'
        )

        self.seed_flags()

        self.emit('PUSH', 0xBEEF)
        self.emit('PUSH', a)

        operand = self.make_operand(b)

        self.emit(
            opcode,
            value=operand,
            result=result,
            new_flags=flags
        )

        # Remove the result or preserved comparison operand.
        # The first POPNULL also verifies that the sentinel
        # becomes the new TOS.

        self.emit('POPNULL')
        self.emit('POPNULL')

        assert not self.stack


    # --------------------------------------------------------
    # Generate every arithmetic vector for this mode.
    # --------------------------------------------------------

    def generate(self):

        for operation, vectors in VECTORS.items():

            for a, b, result, flags in vectors:

                self.generate_vector(
                    operation,
                    a,
                    b,
                    result,
                    flags
                )


    # --------------------------------------------------------
    # Write the assembly program and SystemVerilog checks.
    # --------------------------------------------------------

    def write_files(self):

        assert not self.stack

        # Ensure executable instructions cannot overlap the
        # memory operand and pointer tables.

        assert self.pc < 0x8000

        if self.data:

            self.asm.append('')
            self.asm.append('# Memory operands and pointers')
            self.asm.append('.ORG 0x8000')

            for address, value in sorted(self.data.items()):

                self.asm.append(
                    f'0x{value:04X} # Address {address:04X}'
                )

        # Aggregate checks use the same counters as Group A.

        self.checks += [
            f'verify(instruction_count == '
            f'{self.instructions}, "Instruction count");',

            f'verify(cycle_count == '
            f'{self.clocks}, "Total clocks");',

            f'verify(read8_count == '
            f'{self.read8}, "Opcode reads");',

            f'verify(read16_count == '
            f'{self.read16}, "Operand reads");',

            f'verify(write16_count == '
            f'{self.write16}, "No memory writes");',
        ]

        basename = f'alu_group_{self.group}'

        asm_file = OUT / f'{basename}.asm'
        sv_file = OUT / f'{basename}_cases.svh'

        asm_file.write_text('\n'.join(self.asm) + '\n')
        sv_file.write_text('\n'.join(self.checks) + '\n')

        print()
        print(f'Group {self.group.upper()}: {self.mode}')
        print('=' * 40)
        print(f'Vectors      : {self.vector_count}')
        print(f'Instructions : {self.instructions}')
        print(f'Clock cycles : {self.clocks}')
        print(f'READ8        : {self.read8}')
        print(f'READ16       : {self.read16}')
        print(f'WRITE16      : {self.write16}')
        print(f'Final PC     : {self.pc:04X}')
        print(f'Final FLAGS  : {self.flags:02X}')
        print(f'Data words   : {len(self.data)}')
        print('-' * 40)
        print(f'Generated: {asm_file.name}')
        print(f'Generated: {sv_file.name}')


# ============================================================
# Main program
# ============================================================

def main():

    parser = argparse.ArgumentParser(
        description='Generate EX716 Group B ALU regression tests'
    )

    parser.add_argument(
        '--mode',
        choices=[*MODES, 'all'],
        default='immediate',
        help='Addressing mode to generate (default: immediate)'
    )

    args = parser.parse_args()

    modes = (
        list(MODES)
        if args.mode == 'all'
        else [args.mode]
    )

    for mode in modes:

        program = TestProgram(mode)

        program.generate()
        program.write_files()


if __name__ == '__main__':
    main()
    
