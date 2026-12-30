#!/usr/bin/env bash

# EX716 FPGA CPU core regression test runner.
#
# Usage:
#   tests/run_core_tests.sh
#   tests/run_core_tests.sh core_base
#   tests/run_core_tests.sh core_base alu_group_a
#   tests/run_core_tests.sh alu_group_a 3
#
# If no arguments are supplied, run the default regression suites.
# An optional numeric argument selects a specific TEST_CASE.

set -euo pipefail

# Locate the FPGA root directory relative to this script.
# This allows the script to be executed from any directory.

cd "$(dirname "$(realpath "$0")")/.."

mkdir -p build

# Common RTL source files required by CPU core testbenches.

RTL_SOURCES=(
    rtl/cpu_core.sv
    rtl/cpu_control.sv
    rtl/cpu_regs.sv
    rtl/hwstack.sv
    rtl/alu16.sv
    rtl/memory_bus.sv
    memory/bram64k.sv
)

# Default regression suites.
# Extend this list as additional instruction groups are completed.

DEFAULT_SUITES=(
    core_base
    alu_group_a
    alu_group_b1
    alu_group_b2
)

run_test()
{
    local suite="$1"
    local test_case="${2:-}"
    local output="build/${suite}"
    local -a parameters=()

    if [[ ! -f "tests/${suite}.sv" ]]; then
        echo "ERROR: Testbench tests/${suite}.sv not found."
        return 1
    fi

    # Optionally override the testbench TEST_CASE parameter.

    if [[ -n "$test_case" ]]; then
        parameters+=("-P${suite}.TEST_CASE=${test_case}")
        output="${output}_${test_case}"
    fi

    echo
    echo "========================================"
    echo "Compiling: ${suite}"
    echo "========================================"

    iverilog -g2012 \
        -I rtl \
        -I tests \
        -s "$suite" \
        "${parameters[@]}" \
        -o "$output" \
        "${RTL_SOURCES[@]}" \
        "tests/${suite}.sv"

    echo
    echo "========================================"
    echo "Running: ${suite}"
    echo "========================================"

    vvp "$output"
}

# Use the default suites when no arguments are provided.

if [[ $# -eq 0 ]]; then
    set -- "${DEFAULT_SUITES[@]}"
fi

# Process each requested suite and its optional TEST_CASE.

while [[ $# -gt 0 ]]; do

    suite="$1"
    shift

    test_case=""

    if [[ $# -gt 0 && "$1" =~ ^[0-9]+$ ]]; then
        test_case="$1"
        shift
    fi

    run_test "$suite" "$test_case"

done

echo
echo "========================================"
echo "All requested simulations completed."
echo "========================================"
