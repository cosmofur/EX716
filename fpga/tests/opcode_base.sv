`timescale 1ns/1ps

// Include the automatically generated instruction definitions.
//
// The compiler's -I rtl option specifies the directory
// in which to search for this header file.

`include "ex716_opcodes.svh"

module opcode_base;

    // No clock is required for this testbench.
    // We are testing compile-time constants rather
    // than sequential or combinational hardware.

    initial begin

        $display("========================================");
        $display("EX716 OPCODE DEFINITION TEST");
        $display("========================================");

        // ----------------------------------------
        // Original EX716 instruction definitions
        // ----------------------------------------
        //
        // The !== operator is the SystemVerilog
        // case inequality operator. Unlike !=,
        // it also detects unknown (X) and
        // high-impedance (Z) bit values.
        //
        // $fatal terminates the simulation with
        // an error status if a test fails.

        if (`OP_NOP !== 8'h00)
            $fatal(1, "NOP opcode incorrect");

        if (`OP_PUSH !== 8'h01)
            $fatal(1, "PUSH opcode incorrect");

        if (`OP_DUP !== 8'h02)
            $fatal(1, "DUP opcode incorrect");

        if (`OP_POPNULL !== 8'h06)
            $fatal(1, "POPNULL opcode incorrect");

        if (`OP_CMPS !== 8'h0C)
            $fatal(1, "CMPS opcode incorrect");

        if (`OP_ADDS !== 8'h10)
            $fatal(1, "ADDS opcode incorrect");

        if (`OP_SUBS !== 8'h14)
            $fatal(1, "SUBS opcode incorrect");

        // ----------------------------------------
        // CPU24 extended instruction definitions
        // ----------------------------------------

        if (`OP_CSO !== 8'h38)
            $fatal(1, "CSO opcode incorrect");

        if (`OP_SGET !== 8'h3C)
            $fatal(1, "SGET opcode incorrect");

        if (`OP_FJMPS !== 8'h3E)
            $fatal(1, "FJMPS opcode incorrect");

        if (`OP_PUSHB !== 8'h3F)
            $fatal(1, "PUSHB opcode incorrect");

        // ----------------------------------------
        // Instruction length definitions
        // ----------------------------------------
        //
        // Length includes the opcode byte.
        //
        // 1 = opcode only
        // 3 = opcode plus 16-bit operand
        //
        // Two bits are sufficient to represent
        // either instruction length.

        if (`LEN_NOP !== 2'd1)
            $fatal(1, "NOP length incorrect");

        if (`LEN_PUSH !== 2'd3)
            $fatal(1, "PUSH length incorrect");

        if (`LEN_SGET !== 2'd3)
            $fatal(1, "SGET length incorrect");

        if (`LEN_PUSHB !== 2'd1)
            $fatal(1, "PUSHB length incorrect");

        // All checks completed successfully.

        $display("PASS: All 15 opcode definition checks");
        $display("========================================");

        $finish;

    end

endmodule

