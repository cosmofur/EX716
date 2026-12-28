
#!/usr/bin/env python3
"""
EX716 error-reporting regression driver.

Run using:
    /usr/bin/python3 run_tests.py

Options:
    --verbose       Display complete emulator output
    --test PATTERN  Run tests whose names contain PATTERN
    --list          List available tests
    --timeout N     Subprocess timeout in seconds
    --python PATH   Python interpreter for emulator
    --no-generate   Skip assembly test generation
"""

import argparse
import re
import subprocess
import sys
import time

from dataclasses import dataclass
from pathlib import Path

from generate_tests import generate_tests


TEST_DIR = Path(__file__).resolve().parent
REPO_DIR = TEST_DIR.parent.parent
EMULATOR = REPO_DIR / "cpu.py"
LOG_DIR = TEST_DIR / "logs"


@dataclass
class TestCase:
    name: str
    filename: str

    # Expected Unix process exit status.
    expected_exit: int = 1

    # Literal strings that must appear in the output.
    required: tuple = ()

    # Literal strings that must not appear.
    forbidden: tuple = ()

    # Regular expressions that must match.
    patterns: tuple = ()

    # Debugger command sequence.
    commands: tuple = ("c", "q")

    # Known defects that have not yet been corrected.
    known_failure: str = ""


# Common checks for CPU execution faults.
CPU_REQUIRED = (
    "EX716 CPU FATAL ERROR:",
    "Host source:",
    "CPU registers:",
    "Faulting Python instruction:",
    "Hardware stack:",
    "Guest source:",
    "Entering debugger due to fatal error.",
    "End Debugging.",
    "Terminating with status 1",
)

# Common checks for assembler faults.
ASM_REQUIRED = (
    "EX716 ASSEMBLER FATAL ERROR:",
    "Host source:",
    "Assembly source:",
    "Terminating with status 1",
)

# An assembler error must not invoke CPU diagnostics.
ASM_FORBIDDEN = (
    "CPU registers:",
    "Hardware stack:",
    "Instruction trace:",
    "Entering debugger due to fatal error.",
)

# Secondary diagnostic failures should not occur.
COMMON_FORBIDDEN = (
    "Diagnostic unavailable",
    "Secondary fatal error",
    "Traceback (most recent call last):",
)

# Host source line numbers must be generated dynamically.
HOST_PATTERN = (
    r"Host source: .*cpu_base\.py:\d+ \([^)]+\)"
)

def expected_full_stack_pattern():
    """
    Construct a regex matching the entire hardware stack.

    Validate:
        - All 253 entries are present.
        - Entries are reported in ascending index order.
        - Every entry has the correct value.
        - SFT and TOS are correctly identified.
        - The failed PUSH has not modified the stack.
    """

    lines = ["Hardware stack:"]

    for index in range(253):
        value = (0x1234 + index * 0x0101) & 0xffff

        suffix = ""

        if index == 251:
            suffix = " SFT"
        elif index == 252:
            suffix = " TOS"

        lines.append(
            f"  {index:03d}: {value:04x}{suffix}"
        )

    return re.escape("\n".join(lines))


TESTS = [

    TestCase(
        name="popnull_underflow",
        filename="error_tst.asm",
        required=CPU_REQUIRED + (
            "(optPOPNULL)",
            "00:0008 POPNULL",
            "Faulting instruction source: error_tst.asm:9",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 00 \(0 entries\)",
        ),
    ),

    TestCase(
        name="unknown_macro_original",
        filename="error_tst2.asm",
        required=ASM_REQUIRED + (
            "THIS_MACRO_DOES_NOT_EXIST",
            "error_tst2.asm:6",
        ),
        forbidden=ASM_FORBIDDEN,
        patterns=(HOST_PATTERN,),
    ),

    TestCase(
        name="push_overflow",
        filename="generated/error_push_overflow.asm",
        required=CPU_REQUIRED + (
            "00:02f7 PUSH",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: fd \(253 entries\)",
            r"(?i)overflow",
        ),
    ),

    TestCase(
        name="dup_overflow",
        filename="generated/error_dup_overflow.asm",
        required=CPU_REQUIRED + (
            "00:02f7 DUP",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: fd \(253 entries\)",
            r"(?i)overflow",
        ),
    ),

    TestCase(
        name="dup_empty",
        filename="generated/error_dup_empty.asm",
        required=CPU_REQUIRED + (
            "00:0000 DUP",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 00 \(0 entries\)",
        ),
        known_failure=(
            "optDUP does not currently reject an empty stack."
        ),
    ),

    TestCase(
        name="swp_underflow",
        filename="generated/error_swp_underflow.asm",
        required=CPU_REQUIRED + (
            "00:0003 SWP",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 01 \(1 entries\)",
        ),
    ),

    TestCase(
        name="adds_underflow",
        filename="generated/error_adds_underflow.asm",
        required=CPU_REQUIRED + (
            "00:0003 ADDS",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 01 \(1 entries\)",
        ),
    ),

    TestCase(
        name="subs_underflow",
        filename="generated/error_subs_underflow.asm",
        required=CPU_REQUIRED + (
            "00:0003 SUBS",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 01 \(1 entries\)",
        ),
    ),

    TestCase(
        name="unknown_macro_generated",
        filename="generated/error_unknown_macro.asm",
        required=ASM_REQUIRED + (
            "THIS_MACRO_DOES_NOT_EXIST",
        ),
        forbidden=ASM_FORBIDDEN,
        patterns=(HOST_PATTERN,),
    ),

    # Verify that quitting a normal debugger session
    # still returns a successful exit status.
    TestCase(
        name="normal_debugger_quit",
        filename="error_tst.asm",
        expected_exit=0,
        commands=("q",),
        required=(
            "End Debugging.",
        ),
        forbidden=(
            "FATAL ERROR:",
            "Terminating with status 1",
        ),
    ),
    # --------------------------------------------------------
    # Stage 1E.2: Additional error categories
    # --------------------------------------------------------

    TestCase(
        name="undefined_symbol",
        filename="generated/error_undefined_symbol.asm",
        required=(
            "SYMBOL_THAT_DOES_NOT_EXIST",
            "ERROR: refusing to execute with unresolved symbols",
        ),
        forbidden=ASM_FORBIDDEN,
    ),

    TestCase(
        name="invalid_directive",
        filename="generated/error_invalid_directive.asm",
        required=ASM_REQUIRED + (
            "Invalid debug directive",
            "^9",
        ),
        forbidden=ASM_FORBIDDEN,
        patterns=(HOST_PATTERN,),
    ),

    TestCase(
        name="missing_macro_argument",
        filename="generated/error_macro_argument.asm",
        required=ASM_REQUIRED + (
            "Missing argument for @PUSH",
        ),
        forbidden=ASM_FORBIDDEN,
        patterns=(HOST_PATTERN,),
    ),

    TestCase(
        name="invalid_opcode",
        filename="generated/error_invalid_opcode.asm",
        required=CPU_REQUIRED + (
            "00:0000",
            "0xff",
            "is invalid",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 00 \(0 entries\)",
        ),
    ),

    # --------------------------------------------------------
    # Stage 1E.3: Diagnostic accuracy
    # --------------------------------------------------------

    TestCase(
        name="stack_contents",
        filename="generated/error_stack_contents.asm",
        required=CPU_REQUIRED + (
            "00:02f7 PUSH",
            "Operand: dead",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: fd \(253 entries\)",
            expected_full_stack_pattern(),
        ),
    ),

    TestCase(
        name="immediate_operand",
        filename="generated/error_immediate_operand.asm",
        required=CPU_REQUIRED + (
            "00:0000 ADD (0x0f) length=3",
            "Operand: beef",
        ),
        forbidden=(
            "[I]",
            "[II]",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 00 \(0 entries\)",
        ),
    ),

    TestCase(
        name="indirect_operand",
        filename="generated/error_indirect_operand.asm",
        required=CPU_REQUIRED + (
            "00:0000 ADDI (0x11) length=3",
            "Operand: 0100",
            "[I]  000100: beef",
        ),
        forbidden=(
            "[II]",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 00 \(0 entries\)",
        ),
    ),

    TestCase(
        name="double_indirect_operand",
        filename="generated/error_double_indirect_operand.asm",
        required=CPU_REQUIRED + (
            "00:0000 ADDII (0x12) length=3",
            "Operand: 0100",
            "[I]  000100: 0200",
            "[II] 000200: cafe",
        ),
        patterns=(
            HOST_PATTERN,
            r"SP: 00 \(0 entries\)",
        ),
    ),
]


def run_test(test, args):
    """Execute one test and validate its results."""

    asm_file = TEST_DIR / test.filename

    if not asm_file.is_file():
        return "FAIL", [f"Missing file: {asm_file}"], 0.0

    command = [
        args.python,
        str(EMULATOR),
        test.filename,
    ]

    for debugger_command in test.commands:
        command.extend(["-e", debugger_command])

    start = time.monotonic()

    try:
        result = subprocess.run(
            command,
            cwd=TEST_DIR,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL,
            text=True,
            errors="replace",
            timeout=args.timeout,
        )

    except subprocess.TimeoutExpired as error:
        output = error.stdout or ""

        if isinstance(output, bytes):
            output = output.decode(errors="replace")

        log_path = LOG_DIR / f"{test.name}.log"
        log_path.write_text(output, encoding="utf-8")

        return (
            "FAIL",
            [f"Timeout after {args.timeout} seconds"],
            time.monotonic() - start,
        )

    except OSError as error:
        return (
            "FAIL",
            [f"Cannot execute emulator: {error}"],
            time.monotonic() - start,
        )

    elapsed = time.monotonic() - start
    output = result.stdout

    # Preserve complete output for subsequent inspection.
    log_path = LOG_DIR / f"{test.name}.log"

    log_path.write_text(
        f"Command: {command!r}\n"
        f"Exit status: {result.returncode}\n"
        f"Elapsed: {elapsed:.3f} seconds\n\n"
        + output,
        encoding="utf-8",
    )

    if args.verbose:
        print(f"\n--- {test.name} output ---")
        print(output)
        print("--- End output ---\n")

    failures = []

    if result.returncode != test.expected_exit:
        failures.append(
            f"Exit status: expected {test.expected_exit}, "
            f"received {result.returncode}"
        )

    # Use case-insensitive literal comparisons so changes
    # in hexadecimal capitalization do not break tests.
    normalized_output = output.casefold()

    for required in test.required:
        if required.casefold() not in normalized_output:
            failures.append(
                f"Missing required text: {required!r}"
            )

    for forbidden in COMMON_FORBIDDEN + test.forbidden:
        if forbidden.casefold() in normalized_output:
            failures.append(
                f"Unexpected text: {forbidden!r}"
            )

    for pattern in test.patterns:
        if re.search(pattern, output, re.IGNORECASE) is None:
            failures.append(
                f"Missing pattern: {pattern!r}"
            )

    if test.known_failure:
        if failures:
            # Recognize the specific existing DUP defect.
            # Do not hide unrelated emulator failures.
            if (
                result.returncode == 1
                and "00:0002 popnull" in normalized_output
                and "ex716 cpu fatal error:" in normalized_output
            ):
                return "XFAIL", [test.known_failure], elapsed

            return "FAIL", failures, elapsed

        return (
            "XPASS",
            ["Known defect appears to have been corrected."],
            elapsed,
        )

    if failures:
        return "FAIL", failures, elapsed

    return "PASS", [], elapsed


def main():
    parser = argparse.ArgumentParser(
        description="EX716 error-reporting regression tests"
    )

    parser.add_argument(
        "--verbose",
        action="store_true",
    )

    parser.add_argument(
        "--test",
        action="append",
        metavar="PATTERN",
        help="Select tests by name; may be repeated",
    )

    parser.add_argument(
        "--list",
        action="store_true",
    )

    parser.add_argument(
        "--timeout",
        type=float,
        default=30.0,
    )

    parser.add_argument(
        "--python",
        default="/usr/bin/python3",
    )

    parser.add_argument(
        "--no-generate",
        action="store_true",
    )

    args = parser.parse_args()

    selected = [
        test for test in TESTS
        if not args.test
        or any(
            pattern.casefold() in test.name.casefold()
            for pattern in args.test
        )
    ]

    if args.list:
        for test in selected:
            suffix = " [known failure]" if test.known_failure else ""
            print(f"{test.name}{suffix}")

        return 0

    if not selected:
        print("No matching tests.")
        return 2

    if not EMULATOR.is_file():
        print(f"Emulator not found: {EMULATOR}")
        return 2

    if not args.no_generate:
        generate_tests()

    LOG_DIR.mkdir(parents=True, exist_ok=True)

    counts = {
        "PASS": 0,
        "FAIL": 0,
        "XFAIL": 0,
        "XPASS": 0,
    }

    print("\nEX716 Error Reporting Regression")
    print("=" * 65)

    start = time.monotonic()

    for test in selected:
        status, details, elapsed = run_test(test, args)

        counts[status] += 1

        print(
            f"{status:5s} "
            f"{test.name:32s} "
            f"{elapsed:8.3f}s"
        )

        for detail in details:
            print(f"      {detail}")

    elapsed = time.monotonic() - start

    print("=" * 65)
    print(f"Tests executed : {len(selected)}")
    print(f"Passed         : {counts['PASS']}")
    print(f"Failed         : {counts['FAIL']}")
    print(f"Known failures : {counts['XFAIL']}")
    print(f"Unexpected pass: {counts['XPASS']}")
    print(f"Elapsed        : {elapsed:.3f} seconds")
    print(f"Logs           : {LOG_DIR}")

    if counts["FAIL"] or counts["XPASS"]:
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
