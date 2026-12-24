`timescale 1ns/1ps

/*
 * alu_base.sv
 *
 * EX716-24 ALU regression testbench.
 *
 * Tests the native 16-bit arithmetic and logical
 * operations implemented by rtl/alu16.sv.
 *
 * This module is intended for simulation only.
 * It is not intended to be synthesized.
 *
 * Flag register layout:
 *
 *     Bit 3   Bit 2   Bit 1   Bit 0
 *       OF      CF      NF      ZF
 *
 * Subtraction sets CF when an unsigned borrow
 * occurs.
 *
 * Shifts and rotates preserve ZF, NF and OF.
 *
 * Logical operations and COMP2 clear CF and OF.
 */

module alu_base;

    /*
     * ALU INTERFACE SIGNALS
     *
     * These signals connect the testbench to
     * the ALU module being tested.
     *
     * The testbench drives the input signals
     * and observes the output signals.
     */

    logic [15:0] operand_a;
    logic [15:0] operand_b;
    logic [3:0]  operation;
    logic [3:0]  flags_in;

    logic [15:0] result;
    logic [3:0]  flags_out;

    /*
     * INTERNAL ALU OPERATION CODES
     *
     * These must match the constants defined
     * in rtl/alu16.sv.
     *
     * They are not EX716 instruction opcodes.
     */

    localparam logic [3:0] ALU_ADD   = 4'h0;
    localparam logic [3:0] ALU_SUB   = 4'h1;
    localparam logic [3:0] ALU_AND   = 4'h2;
    localparam logic [3:0] ALU_OR    = 4'h3;
    localparam logic [3:0] ALU_XOR   = 4'h4;
    localparam logic [3:0] ALU_INV   = 4'h5;
    localparam logic [3:0] ALU_COMP2 = 4'h6;
    localparam logic [3:0] ALU_SHL   = 4'h7;
    localparam logic [3:0] ALU_SHR   = 4'h8;
    localparam logic [3:0] ALU_RLTC  = 4'h9;
    localparam logic [3:0] ALU_RRTC  = 4'hA;

    /*
     * TEST STATISTICS
     *
     * integer declares a signed 32-bit variable.
     *
     * These counters exist only in the simulator.
     * They do not consume FPGA resources.
     */

    integer passed = 0;
    integer failed = 0;
    integer total  = 0;

    /*
     * DEVICE UNDER TEST (DUT)
     *
     * alu16 is the module type.
     * dut is the name of this particular instance.
     *
     * Named port connection syntax:
     *
     *     .module_port(local_signal)
     *
     * The name following the period belongs to
     * the instantiated module.
     *
     * The name inside parentheses belongs to
     * this testbench.
     */

    alu16 dut (
        .operand_a (operand_a),
        .operand_b (operand_b),
        .operation (operation),
        .flags_in  (flags_in),
        .result    (result),
        .flags_out (flags_out)
    );

    /*
     * CHECK TASK
     *
     * A task is similar to a procedure in C.
     *
     * Unlike a SystemVerilog function, a task
     * may contain simulation timing controls,
     * such as the #1 delay used below.
     *
     * automatic gives each invocation its own
     * local variables and argument storage.
     *
     * string is a SystemVerilog variable-length
     * string type, useful for test descriptions.
     */

    task automatic check(
        input string       description,
        input logic [3:0]  test_op,
        input logic [15:0] test_a,
        input logic [15:0] test_b,
        input logic [3:0]  test_flags,
        input logic [15:0] expected_result,
        input logic [3:0]  expected_flags
    );

        begin

            /*
             * Drive the ALU input signals.
             *
             * Blocking assignments (=) take
             * effect immediately in simulation.
             */

            operation = test_op;
            operand_a = test_a;
            operand_b = test_b;
            flags_in  = test_flags;

            /*
             * Allow combinational logic to settle.
             *
             * #1 advances simulation time by
             * one nanosecond, as specified by
             * the timescale directive.
             *
             * This does NOT imply that the
             * physical ALU has a 1 ns delay.
             */

            #1;

            total = total + 1;

            /*
             * Case equality (===) compares all
             * four possible logic states:
             *
             *     0, 1, X, Z
             *
             * An unknown or high-impedance bit
             * will therefore fail a comparison
             * against an expected 0 or 1.
             *
             * Ordinary equality (==) can return
             * an unknown value instead.
             */

            if ((result === expected_result) &&
                (flags_out === expected_flags)) begin

                passed = passed + 1;

                $display(
                    "Test %03d: PASS - %s",
                    total, description
                );

            end else begin

                failed = failed + 1;

                $display(
                    "Test %03d: FAIL - %s",
                    total, description
                );

                $display(
                    "  Operation:       %h",
                    operation
                );

                $display(
                    "  Operand A:       %04h",
                    operand_a
                );

                $display(
                    "  Operand B:       %04h",
                    operand_b
                );

                $display(
                    "  Flags in:        %04b",
                    flags_in
                );

                $display(
                    "  Actual result:   %04h",
                    result
                );

                $display(
                    "  Expected result: %04h",
                    expected_result
                );

                $display(
                    "  Actual flags:    %04b",
                    flags_out
                );

                $display(
                    "  Expected flags:  %04b",
                    expected_flags
                );

            end
        end

    endtask

    /*
     * MAIN TEST SEQUENCE
     *
     * An initial block executes once when
     * simulation begins.
     *
     * Unlike always_comb or always_ff, it
     * does not automatically repeat.
     *
     * Each call to check() advances simulation
     * time by 1 ns before returning.
     */

    initial begin

        /*
         * Generate a waveform file for GTKWave.
         *
         * $dumpfile specifies the output file.
         *
         * $dumpvars(0, alu_base) records signals
         * throughout the testbench hierarchy.
         *
         * The zero means unlimited hierarchy
         * depth, including the DUT.
         */

        $dumpfile("build/alu_base.vcd");
        $dumpvars(0, alu_base);

        $display("");
        $display("====================================");
        $display("EX716-24 ALU Regression Tests");
        $display("====================================");

        /*
         * CHECK ARGUMENT ORDER
         *
         * check(description, operation,
         *       A, B, flags_in,
         *       expected_result, expected_flags);
         *
         * Flag values are hexadecimal:
         *
         *   1 = ZF
         *   2 = NF
         *   4 = CF
         *   8 = OF
         *
         * Combinations are formed by OR'ing
         * the corresponding flag values.
         */

        /*
         * ADDITION TESTS
         */

        $display("");
        $display("--- ADD ---");

        check("Zero plus zero", ALU_ADD,
              16'h0000, 16'h0000, 4'hF,
              16'h0000, 4'h1);

        check("One plus one", ALU_ADD,
              16'h0001, 16'h0001, 4'hF,
              16'h0002, 4'h0);

        check("Ordinary addition", ALU_ADD,
              16'h1234, 16'h1111, 4'h0,
              16'h2345, 4'h0);

        check("Unsigned carry and zero", ALU_ADD,
              16'hFFFF, 16'h0001, 4'h0,
              16'h0000, 4'h5);

        check("Positive signed overflow", ALU_ADD,
              16'h7FFF, 16'h0001, 4'h0,
              16'h8000, 4'hA);

        check("Negative signed overflow", ALU_ADD,
              16'h8000, 16'h8000, 4'h0,
              16'h0000, 4'hD);

        check("Negative result without overflow", ALU_ADD,
              16'h8000, 16'h0001, 4'h0,
              16'h8001, 4'h2);

        check("Carry without signed overflow", ALU_ADD,
              16'hFFFF, 16'hFFFF, 4'h0,
              16'hFFFE, 4'h6);

        check("Opposite signs", ALU_ADD,
              16'h8000, 16'h7FFF, 4'h0,
              16'hFFFF, 4'h2);

        check("Maximum positive plus zero", ALU_ADD,
              16'h7FFF, 16'h0000, 4'hF,
              16'h7FFF, 4'h0);

        check("Negative plus positive gives zero", ALU_ADD,
              16'hFFFE, 16'h0002, 4'h0,
              16'h0000, 4'h5);

        check("Negative overflow with nonzero result", ALU_ADD,
              16'h8000, 16'hFFFF, 4'h0,
              16'h7FFF, 4'hC);

        /*
         * SUBTRACTION AND COMPARISON TESTS
         *
         * CMP uses the same ALU circuitry.
         * Suppression of result writeback will
         * be tested at the CPU controller level.
         */

        $display("");
        $display("--- SUB / CMP ---");

        check("Zero minus zero", ALU_SUB,
              16'h0000, 16'h0000, 4'hF,
              16'h0000, 4'h1);

        check("Ordinary subtraction", ALU_SUB,
              16'h1234, 16'h0034, 4'hF,
              16'h1200, 4'h0);

        check("Unsigned borrow", ALU_SUB,
              16'h0000, 16'h0001, 4'h0,
              16'hFFFF, 4'h6);

        check("Equal operands", ALU_SUB,
              16'h1234, 16'h1234, 4'hF,
              16'h0000, 4'h1);

        check("Negative signed overflow", ALU_SUB,
              16'h8000, 16'h0001, 4'h0,
              16'h7FFF, 4'h8);

        check("Positive overflow and borrow", ALU_SUB,
              16'h7FFF, 16'hFFFF, 4'h0,
              16'h8000, 4'hE);

        check("Negative result without borrow", ALU_SUB,
              16'hFFFF, 16'h0001, 4'h0,
              16'hFFFE, 4'h2);

        check("Borrow with positive result", ALU_SUB,
              16'h0000, 16'hFFFF, 4'h0,
              16'h0001, 4'h4);

        check("Borrow and signed overflow", ALU_SUB,
              16'h0000, 16'h8000, 4'h0,
              16'h8000, 4'hE);

        check("Maximum unsigned minus zero", ALU_SUB,
              16'hFFFF, 16'h0000, 4'hF,
              16'hFFFF, 4'h2);

        check("Opposite signs without overflow", ALU_SUB,
              16'h0001, 16'hFFFF, 4'h0,
              16'h0002, 4'h4);

        check("Minimum signed minus itself", ALU_SUB,
              16'h8000, 16'h8000, 4'hF,
              16'h0000, 4'h1);

        /*
         * BITWISE AND
         */

        $display("");
        $display("--- AND ---");

        check("AND complementary patterns", ALU_AND,
              16'hAAAA, 16'h5555, 4'hF,
              16'h0000, 4'h1);

        check("AND identical patterns", ALU_AND,
              16'hAAAA, 16'hAAAA, 4'hF,
              16'hAAAA, 4'h2);

        check("AND mask", ALU_AND,
              16'hABCD, 16'h00FF, 4'hF,
              16'h00CD, 4'h0);

        check("AND all ones", ALU_AND,
              16'hFFFF, 16'hFFFF, 4'hF,
              16'hFFFF, 4'h2);

        /*
         * BITWISE OR
         */

        $display("");
        $display("--- OR ---");

        check("OR complementary patterns", ALU_OR,
              16'hAAAA, 16'h5555, 4'hF,
              16'hFFFF, 4'h2);

        check("OR zero operands", ALU_OR,
              16'h0000, 16'h0000, 4'hF,
              16'h0000, 4'h1);

        check("OR positive patterns", ALU_OR,
              16'h1200, 16'h0034, 4'hF,
              16'h1234, 4'h0);

        check("OR sets sign bit", ALU_OR,
              16'h0001, 16'h8000, 4'hF,
              16'h8001, 4'h2);

        /*
         * BITWISE XOR
         */

        $display("");
        $display("--- XOR ---");

        check("XOR identical operands", ALU_XOR,
              16'h1234, 16'h1234, 4'hF,
              16'h0000, 4'h1);

        check("XOR complementary patterns", ALU_XOR,
              16'hAAAA, 16'h5555, 4'hF,
              16'hFFFF, 4'h2);

        check("XOR mask", ALU_XOR,
              16'hABCD, 16'hFFFF, 4'hF,
              16'h5432, 4'h0);

        check("XOR zero", ALU_XOR,
              16'h8000, 16'h0000, 4'hF,
              16'h8000, 4'h2);

        /*
         * BITWISE INVERSION
         *
         * Operand B is unused.
         */

        $display("");
        $display("--- INV ---");

        check("Invert zero", ALU_INV,
              16'h0000, 16'h0000, 4'hF,
              16'hFFFF, 4'h2);

        check("Invert all ones", ALU_INV,
              16'hFFFF, 16'h0000, 4'hF,
              16'h0000, 4'h1);

        check("Invert alternating bits", ALU_INV,
              16'hAAAA, 16'h0000, 4'hF,
              16'h5555, 4'h0);

        check("Invert minimum signed value", ALU_INV,
              16'h8000, 16'h0000, 4'hF,
              16'h7FFF, 4'h0);

        check("INV ignores operand B", ALU_INV,
              16'h1234, 16'hFFFF, 4'hF,
              16'hEDCB, 4'h2);

        /*
         * TWO'S COMPLEMENT
         */

        $display("");
        $display("--- COMP2 ---");

        check("Negate zero", ALU_COMP2,
              16'h0000, 16'h0000, 4'hF,
              16'h0000, 4'h1);

        check("Negate positive one", ALU_COMP2,
              16'h0001, 16'h0000, 4'hF,
              16'hFFFF, 4'h2);

        check("Negate negative one", ALU_COMP2,
              16'hFFFF, 16'h0000, 4'hF,
              16'h0001, 4'h0);

        check("Negate minimum signed, no OF", ALU_COMP2,
              16'h8000, 16'h0000, 4'hF,
              16'h8000, 4'h2);

        check("Negate maximum signed", ALU_COMP2,
              16'h7FFF, 16'hFFFF, 4'hF,
              16'h8001, 4'h2);

        /*
         * SHIFT LEFT
         *
         * Only CF changes.
         * Incoming CF does not enter the result.
         */

        $display("");
        $display("--- SHL ---");

        check("Shift zero", ALU_SHL,
              16'h0000, 16'h0000, 4'h0,
              16'h0000, 4'h0);

        check("Shift one", ALU_SHL,
              16'h0001, 16'h0000, 4'h0,
              16'h0002, 4'h0);

        check("Shift high bit into carry", ALU_SHL,
              16'h8000, 16'h0000, 4'h0,
              16'h0000, 4'h4);

        check("Shift all ones", ALU_SHL,
              16'hFFFF, 16'h0000, 4'h0,
              16'hFFFE, 4'h4);

        check("Shift sets sign but preserves NF", ALU_SHL,
              16'h4000, 16'h0000, 4'h0,
              16'h8000, 4'h0);

        check("SHL ignores incoming carry", ALU_SHL,
              16'h0001, 16'hFFFF, 4'hF,
              16'h0002, 4'hB);

        /*
         * SHIFT RIGHT
         *
         * Logical shift, not arithmetic shift.
         * Only CF changes.
         */

        $display("");
        $display("--- SHR ---");

        check("Shift zero", ALU_SHR,
              16'h0000, 16'h0000, 4'h0,
              16'h0000, 4'h0);

        check("Shift one into carry", ALU_SHR,
              16'h0001, 16'h0000, 4'h0,
              16'h0000, 4'h4);

        check("Shift two", ALU_SHR,
              16'h0002, 16'h0000, 4'h0,
              16'h0001, 4'h0);

        check("Logical shift of negative operand", ALU_SHR,
              16'h8000, 16'h0000, 4'h0,
              16'h4000, 4'h0);

        check("Shift all ones", ALU_SHR,
              16'hFFFF, 16'h0000, 4'h0,
              16'h7FFF, 4'h4);

        check("SHR ignores incoming carry", ALU_SHR,
              16'h0002, 16'hFFFF, 4'hF,
              16'h0001, 4'hB);

        /*
         * ROTATE LEFT THROUGH CARRY
         */

        $display("");
        $display("--- RLTC ---");

        check("Rotate zero, CF clear", ALU_RLTC,
              16'h0000, 16'h0000, 4'h0,
              16'h0000, 4'h0);

        check("Rotate zero, CF set", ALU_RLTC,
              16'h0000, 16'h0000, 4'h4,
              16'h0001, 4'h0);

        check("Rotate high bit into carry", ALU_RLTC,
              16'h8000, 16'h0000, 4'h0,
              16'h0000, 4'h4);

        check("Exchange high bit and carry", ALU_RLTC,
              16'h8000, 16'h0000, 4'h4,
              16'h0001, 4'h4);

        check("Rotate alternating pattern", ALU_RLTC,
              16'hAAAA, 16'h0000, 4'h0,
              16'h5554, 4'h4);

        check("Rotate alternating pattern with CF", ALU_RLTC,
              16'hAAAA, 16'h0000, 4'h4,
              16'h5555, 4'h4);

        check("Rotate all ones with CF", ALU_RLTC,
              16'hFFFF, 16'h0000, 4'hF,
              16'hFFFF, 4'hF);

        check("RLTC preserves Z, N and O", ALU_RLTC,
              16'h0000, 16'hFFFF, 4'hF,
              16'h0001, 4'hB);

        /*
         * ROTATE RIGHT THROUGH CARRY
         */

        $display("");
        $display("--- RRTC ---");

        check("Rotate zero, CF clear", ALU_RRTC,
              16'h0000, 16'h0000, 4'h0,
              16'h0000, 4'h0);

        check("Rotate zero, CF set", ALU_RRTC,
              16'h0000, 16'h0000, 4'h4,
              16'h8000, 4'h0);

        check("Rotate low bit into carry", ALU_RRTC,
              16'h0001, 16'h0000, 4'h0,
              16'h0000, 4'h4);

        check("Exchange low bit and carry", ALU_RRTC,
              16'h0001, 16'h0000, 4'h4,
              16'h8000, 4'h4);

        check("Rotate alternating pattern", ALU_RRTC,
              16'h5555, 16'h0000, 4'h0,
              16'h2AAA, 4'h4);

        check("Rotate alternating pattern with CF", ALU_RRTC,
              16'h5555, 16'h0000, 4'h4,
              16'hAAAA, 4'h4);

        check("Rotate all ones with CF", ALU_RRTC,
              16'hFFFF, 16'h0000, 4'hF,
              16'hFFFF, 4'hF);

        check("RRTC preserves Z, N and O", ALU_RRTC,
              16'h0000, 16'hFFFF, 4'hF,
              16'h8000, 4'hB);

        /*
         * FLAG PRESERVATION TESTS
         *
         * Deliberately test every possible
         * combination of incoming flags.
         *
         * SHL of 0x8000 always produces zero
         * with CF set.
         *
         * All other flag bits must be preserved.
         *
         * for is a procedural loop here.
         * Because this is an initial block
         * containing simulation tasks, the loop
         * executes sequentially in simulation.
         *
         * This is different from a synthesizable
         * combinational loop that describes
         * replicated hardware.
         */

        $display("");
        $display("--- FLAG PRESERVATION ---");

        for (integer f = 0; f < 16; f = f + 1) begin

            check(
                $sformatf("Preserve flags %04b", f[3:0]),
                ALU_SHL,
                16'h8000,
                16'h0000,
                f[3:0],
                16'h0000,
                (f[3:0] & 4'hB) | 4'h4
            );

        end

        /*
         * UNDEFINED INTERNAL OPERATIONS
         *
         * The ALU currently defines unused
         * operation selectors as pass-through.
         *
         * These are not valid EX716 opcodes.
         */

        $display("");
        $display("--- UNDEFINED OPERATIONS ---");

        for (integer op = 11; op < 16; op = op + 1) begin

            check(
                $sformatf("Undefined selector %h", op[3:0]),
                op[3:0],
                16'hABCD,
                16'h1234,
                4'hF,
                16'hABCD,
                4'hF
            );

        end

        /*
         * FINAL TEST REPORT
         */

        $display("");
        $display("====================================");
        $display("ALU Test Summary");
        $display("====================================");
        $display("Total:  %0d", total);
        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);
        $display("====================================");

        /*
         * $fatal terminates simulation with an
         * error status, allowing shell scripts
         * and Makefiles to detect test failures.
         *
         * $finish terminates simulation normally.
         */

        if (failed != 0)
            $fatal(1, "ALU regression tests failed");
        else
            $finish;

    end

endmodule

