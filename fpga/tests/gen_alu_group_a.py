#!/usr/bin/env python3
"""Generate assembly and independent expected instruction-boundary states.
Run from fpga/ or any directory; outputs go beside this script.
Expected ALU results are explicit test vectors, not calculated by RTL.
"""
from pathlib import Path

out = Path(__file__).resolve().parent
asm = ['I common.mc', '.ORG 0']
checks = []
stack = []
pc = flags = clocks = pushes = 0
opcodes = dict(PUSH=1, POPNULL=6, CMPS=12, ADDS=16, ORS=24,
               ANDS=28, XORS=32, RRTC=44, RLTC=45, SHR=46,
               SHL=47, INV=48, COMP2=49)

def emit(op, value=None, result=None, new_flags=None):
    global pc, flags, clocks, pushes
    asm.append(f'@{op}' + (f' 0x{value:04X}' if value is not None else ''))
    if op == 'PUSH':
        stack.append(value)
        pushes += 1
    elif op == 'POPNULL':
        stack.pop()
    elif op == 'CMPS':
        assert len(stack) >= 2
    elif op in ('ADDS', 'ANDS', 'ORS', 'XORS'):
        stack.pop()
        stack[-1] = result
    else:
        stack[-1] = result
    if new_flags is not None:
        flags = new_flags
    pc += 3 if op == 'PUSH' else 1
    cycles = 12 if op == 'PUSH' else 7
    clocks += cycles
    tos = stack[-1] if stack else 0
    sft = stack[-2] if len(stack) >= 2 else 0
    checks.append(f'execute_instruction("{op}", 8\'h{opcodes[op]:02X}, '
                  f'16\'h{pc:04X}, 8\'d{len(stack)}, 16\'h{tos:04X}, '
                  f'16\'h{sft:04X}, 8\'h{flags:02X}, {cycles});')

def seed(f):
    # Establish flags using previously verified instructions.
    assert not stack
    a,b,op,r = {0:(1,2,'ADDS',3), 1:(1,1,'CMPS',None),
                5:(0xffff,1,'ADDS',0), 6:(0,1,'CMPS',None),
                10:(0x7fff,1,'ADDS',0x8000),
                13:(0x8000,0x8000,'ADDS',0)}[f]
    emit('PUSH',a); emit('PUSH',b)
    emit(op,result=r,new_flags=f)
    while stack: emit('POPNULL')

# Binary logical vectors: start with C and O both set.
for op,a,b,r,f in [
    ('ANDS',0xf0f0,0x0ff0,0x00f0,0), ('ANDS',0xaaaa,0x5555,0,1),
    ('ANDS',0xffff,0x8001,0x8001,2), ('ORS',0,0,0,1),
    ('ORS',0x1234,0x00f0,0x12f4,0), ('ORS',0x8000,1,0x8001,2),
    ('XORS',0xaaaa,0xaaaa,0,1), ('XORS',0xaaaa,0x5555,0xffff,2),
    ('XORS',0xffff,0x8000,0x7fff,0)]:
    seed(13)
    emit('PUSH',0xbeef); emit('PUSH',a); emit('PUSH',b)
    emit(op,result=r,new_flags=f)
    emit('POPNULL'); emit('POPNULL')

# Unary vectors: retain a sentinel in SFT to detect accidental reduction.
for op,a,r,f in [('INV',0,0xffff,2),('INV',0xffff,0,1),
                 ('INV',0x1234,0xedcb,2),('COMP2',0,0,1),
                 ('COMP2',1,0xffff,2),('COMP2',0x8000,0x8000,2),
                 ('COMP2',0xffff,1,0)]:
    seed(13); emit('PUSH',0xbeef); emit('PUSH',a)
    emit(op,result=r,new_flags=f)
    emit('POPNULL'); emit('POPNULL')

# Explicit shift/rotate vectors: (input flags, input word, result, output flags).
# Exercise all four combinations of incoming/outgoing carry for rotations.
for op, vectors in {
    'SHL':[(10,0x8000,0,14),(13,1,2,9),(1,0x8001,2,5),(6,0,0,2)],
    'SHR':[(10,1,0,14),(13,0x8000,0x4000,9),(1,3,1,5),(6,0,0,2)],
    'RLTC':[(10,1,2,10),(10,0x8000,0,14),(13,1,3,9),(13,0x8000,1,13)],
    'RRTC':[(10,2,1,10),(10,1,0,14),(13,2,0x8001,9),(13,1,0x8000,13)],
}.items():
    for f,a,r,new_f in vectors:
        seed(f); emit('PUSH',0xbeef); emit('PUSH',a)
        emit(op,result=r,new_flags=new_f)
        emit('POPNULL'); emit('POPNULL')

assert not stack
checks += [f'verify(instruction_count == {len(checks)}, "Instruction count");',
           f'verify(cycle_count == {clocks}, "Total clocks");',
           f'verify(read8_count == {len(asm)-2}, "Opcode reads");',
           f'verify(read16_count == {pushes}, "Operand reads");',
           'verify(write16_count == 0, "No memory writes");']
(out/'alu_group_a.asm').write_text('\n'.join(asm)+'\n')
(out/'alu_group_a_cases.svh').write_text('\n'.join(checks)+'\n')
print(f'32 vectors; {len(asm)-2} instructions; {clocks} clocks; {pushes} READ16; PC={pc:04X}; FLAGS={flags:02X}')
