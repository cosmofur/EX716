#!/usr/bin/env python3

"""
Generate EX716 arithmetic stack boundary test programs.

TEST_CASE:

    0 = ADDS with empty stack
    1 = ADDS with one operand
    2 = SUBS with empty stack
    3 = SUBS with one operand
    4 = CMPS with empty stack
    5 = CMPS with one operand
    6 = ADDS with full stack
    7 = SUBS with full stack
    8 = CMPS with full stack
"""

from pathlib import Path

TEST_DIR = Path(__file__).resolve().parent

MAX_STACK = 253

TEST_CASES = [
    ("ADDS", 0),
    ("ADDS", 1),
    ("SUBS", 0),
    ("SUBS", 1),
    ("CMPS", 0),
    ("CMPS", 1),
    ("ADDS", MAX_STACK),
    ("SUBS", MAX_STACK),
    ("CMPS", MAX_STACK),
]


def stack_value(index):
    """Return a distinctive value for each stack position."""

    return (0x1234 + index * 0x0101) & 0xFFFF


for test_number, (operation, depth) in enumerate(TEST_CASES):

    lines = [
        "I common.mc",
        ".ORG 0",
        "",
        f"# Test case {test_number}",
        f"# Operation: {operation}",
        f"# Initial stack depth: {depth}",
        "",
        "# Establish nonzero FLAGS before testing.",
        "# 0 - 1 sets negative and borrow.",
        "@PUSH 0",
        "@PUSH 1",
        "@CMPS",
        "@POPNULL",
        "@POPNULL",
        "",
        "# Establish required stack depth.",
    ]

    for index in range(depth):

        lines.append(
            f"@PUSH 0x{stack_value(index):04X}"
        )

    lines.extend([
        "",
        "# Instruction under test.",
        f"@{operation}",
    ])

    if depth == MAX_STACK:

        # CMPS preserves the stack.
        # ADDS and SUBS reduce its depth by one.

        remaining = depth

        if operation != "CMPS":
            remaining -= 1

        lines.extend([
            "",
            "# Drain and verify the entire remaining stack.",
        ])

        for index in range(remaining):
            lines.append("@POPNULL")

    output = TEST_DIR / f"alu_stack_{test_number}.asm"

    output.write_text("\n".join(lines) + "\n")

    print(
        f"Generated {output.name:20s} "
        f"{operation:4s} SP={depth}"
    )

print("")
print(f"Generated {len(TEST_CASES)} test programs.")
