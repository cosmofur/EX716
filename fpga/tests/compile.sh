#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$(realpath "$0")")/.."

mkdir -p build

# First argument is the testbench name.
TEST="${1:?Usage: compile.sh TESTBENCH [iverilog options]}"
shift

# Common CPU and memory source files.
RTL_SOURCES=(
    rtl/cpu_core.sv
    rtl/cpu_control.sv
    rtl/cpu_regs.sv
    rtl/hwstack.sv
    rtl/alu16.sv
    rtl/memory_bus.sv
    memory/bram64k.sv
)

# Compile, passing any additional arguments to iverilog.
iverilog -g2012 \
    -I rtl \
    -I tests \
    -s "$TEST" \
    -o "build/$TEST" \
    "$@" \
    "${RTL_SOURCES[@]}" \
    "tests/$TEST.sv"
echo
echo "Next step is to run \'vvp build/$1\'"
echo

