#!/usr/bin/env python3
"""Generate 27 independent stack-boundary assembly programs and SV metadata."""
from pathlib import Path

OUT = Path(__file__).resolve().parent
# Explicit expected results for depth 1 (1234) and depth 253
# (SFT=0E2F, TOS=0F30). Initial FLAGS=06 in every case.
# Each tuple: mnemonic, opcode, binary, result1, flags1, result253, flags253.
OPS = [
    ('ANDS', 0x1C, True,  0, 0, 0x0E20, 0),
    ('ORS',  0x18, True,  0, 0, 0x0F3F, 0),
    ('XORS', 0x20, True,  0, 0, 0x011F, 0),
    ('INV',  0x30, False, 0xEDCB, 2, 0xF0CF, 2),
    ('COMP2',0x31, False, 0xEDCC, 2, 0xF0D0, 2),
    ('SHL',  0x2F, False, 0x2468, 2, 0x1E60, 2),
    ('SHR',  0x2E, False, 0x091A, 2, 0x0798, 2),
    ('RLTC', 0x2D, False, 0x2469, 2, 0x1E61, 2),
    ('RRTC', 0x2C, False, 0x891A, 2, 0x8798, 2),
]

def main():
    # Generate literal filename constants: avoid Icarus's elaboration
    # problem with $sformatf in string-valued localparams.
    metadata = []
    for bank in ('even', 'odd'):
        metadata.append(f'localparam INIT_{bank.upper()} =')
        for n in range(27):
            metadata.append(f'    (TEST_CASE == {n}) ? "build/alu_group_a_stack_{n:02d}_{bank}.hex" :')
        metadata.append(f'    "build/alu_group_a_stack_XX_{bank}.hex";')
    metadata += ['task automatic select_case;', '    case (TEST_CASE)']
    for i, (name, opcode, binary, r1, f1, rfull, ffull) in enumerate(OPS):
        for j, depth in enumerate((0, 1, 253)):
            n = 3*i+j
            underflow = depth < (2 if binary else 1)
            result, flags = (rfull, ffull) if depth == 253 else (r1, f1)
            lines = ['I common.mc', '.ORG 0', '@PUSH 0', '@PUSH 1', '@CMPS', '@POPNULL', '@POPNULL']
            lines += [f'@PUSH 0x{(0x1234+k*0x101)&0xffff:04X}' for k in range(depth)]
            lines.append('@'+name)
            if not underflow:
                lines += ['@POPNULL'] * (depth-int(binary))
            (OUT/f'alu_group_a_stack_{n:02d}.asm').write_text('\n'.join(lines)+'\n')
            metadata.append(f'        {n}: begin test_name="{name}"; test_opcode=8\'h{opcode:02X}; initial_depth={depth}; binary_op=1\'b{int(binary)}; expected_result=16\'h{result:04X}; expected_flags=8\'h{flags:02X}; end')
            print(f'{n:02d}: {name:5s} SP={depth:3d} {"UNDERFLOW" if underflow else "REDUCE" if binary else "REPLACE"}')
    metadata += ['        default: $fatal(1, "Invalid TEST_CASE");', '    endcase', 'endtask']
    (OUT/'alu_group_a_stack_cases.svh').write_text('\n'.join(metadata)+'\n')

if __name__ == '__main__':
    main()
