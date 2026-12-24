/*
 * cpu_regs.sv
 *
 * EX716-24 CPU register subsystem.
 *
 * Architectural registers:
 *
 *     PC      16 bits   Program Counter
 *     CS       8 bits   Code Segment
 *     DS       8 bits   Data Segment
 *     ES       8 bits   Extended Segment
 *     FLAGS    8 bits   Processor Flags
 *
 * Internal execution registers:
 *
 *     IR       8 bits   Current Instruction
 *     TEMP1   16 bits   Temporary Storage
 *
 * All stored registers are initialized to
 * zero by a synchronous reset.
 *
 * Each register has an independent load
 * enable, allowing multiple registers to
 * be updated on the same clock edge.
 *
 * Ring 0 implementation:
 *
 *     FLAGS[3:0] = Arithmetic flags
 *     FLAGS[4]   = ADM (future Ring 1)
 *     FLAGS[5]   = IE  (future Ring 2)
 *     FLAGS[7:6] = Reserved
 *
 * Only the arithmetic flags are writable
 * in this implementation.
 */

module cpu_regs (

    input logic clk,
    input logic reset,

    /*
     * Instruction Register
     *
     * Holds the current 8-bit instruction
     * opcode while it is being executed.
     */

    input  logic       ir_load,
    input  logic [7:0] ir_din,
    output logic [7:0] ir,

    /*
     * Program Counter
     *
     * Holds the 16-bit offset within the
     * current code segment.
     *
     * Supports loading a new address or
     * advancing by one or two bytes.
     */

    input  logic        pc_load,
    input  logic        pc_inc1,
    input  logic        pc_inc2,
    input  logic [15:0] pc_din,
    output logic [15:0] pc,

    /*
     * Code Segment Register
     */

    input  logic       cs_load,
    input  logic [7:0] cs_din,
    output logic [7:0] cs,

    /*
     * Data Segment Register
     */

    input  logic       ds_load,
    input  logic [7:0] ds_din,
    output logic [7:0] ds,

    /*
     * Extended Segment Register
     */

    input  logic       es_load,
    input  logic [7:0] es_din,
    output logic [7:0] es,

    /*
     * Processor Flags
     *
     * Note the difference in width between
     * flags_din and flags.
     *
     * The input is only four bits wide.
     * Ordinary flag writes cannot modify
     * the upper four processor control bits.
     */

    input  logic       flags_load,
    input  logic [3:0] flags_din,
    output logic [7:0] flags,

    /*
     * Temporary Register
     *
     * Internal 16-bit storage for operands,
     * indirect addresses and intermediate
     * instruction execution results.
     */

    input  logic        temp1_load,
    input  logic [15:0] temp1_din,
    output logic [15:0] temp1

);

    /*
     * INTERNAL FLAG STORAGE
     *
     * Only the four arithmetic flags require
     * physical flip-flops at present.
     *
     * The _q suffix conventionally identifies
     * the stored output of a register.
     */

    logic [3:0] alu_flags_q;

    /*
     * PROTECTED PROCESSOR CONTROL FLAGS
     *
     * These are currently constant signals,
     * not writable registers.
     *
     * Future implementations will replace
     * these constant assignments with
     * independently controlled flip-flops.
     */

    logic adm;
    logic ie;

    assign adm = 1'b0;
    assign ie  = 1'b0;

    /*
     * Construct the externally visible
     * eight-bit flag register.
     *
     * Concatenation places the leftmost
     * element in the most significant bits.
     *
     *     Bits 7:6 = Reserved
     *     Bit  5   = Interrupt Enabled
     *     Bit  4   = Administrative Mode
     *     Bits 3:0 = ALU flags
     *
     * This is a wiring operation. It does
     * not require a clock or additional
     * register storage.
     */

    assign flags = {
        2'b00,
        ie,
        adm,
        alu_flags_q
    };

    /*
     * INSTRUCTION REGISTER
     *
     * Reset has priority over loading.
     *
     * When neither reset nor ir_load is
     * asserted, the register retains its
     * previous value.
     */

    always_ff @(posedge clk) begin

        if (reset)
            ir <= 8'h00;

        else if (ir_load)
            ir <= ir_din;

    end

    /*
     * PROGRAM COUNTER
     *
     * Priority, highest to lowest:
     *
     *     1. Reset
     *     2. Load new address
     *     3. Increment by two
     *     4. Increment by one
     *     5. Retain current value
     *
     * The PC is exactly 16 bits wide.
     *
     * Any carry beyond bit 15 is discarded.
     * Therefore incrementing the PC wraps
     * within the current code segment.
     *
     * CS is never modified by PC arithmetic.
     *
     * Examples:
     *
     *     FFFF + 1 = 0000
     *     FFFE + 2 = 0000
     *     FFFF + 2 = 0001
     */

    always_ff @(posedge clk) begin

        if (reset)
            pc <= 16'h0000;

        else if (pc_load)
            pc <= pc_din;

        else if (pc_inc2)
            pc <= pc + 16'd2;

        else if (pc_inc1)
            pc <= pc + 16'd1;

    end

    /*
     * CODE SEGMENT REGISTER
     */

    always_ff @(posedge clk) begin

        if (reset)
            cs <= 8'h00;

        else if (cs_load)
            cs <= cs_din;

    end

    /*
     * DATA SEGMENT REGISTER
     */

    always_ff @(posedge clk) begin

        if (reset)
            ds <= 8'h00;

        else if (ds_load)
            ds <= ds_din;

    end

    /*
     * EXTENDED SEGMENT REGISTER
     */

    always_ff @(posedge clk) begin

        if (reset)
            es <= 8'h00;

        else if (es_load)
            es <= es_din;

    end

    /*
     * ARITHMETIC FLAG REGISTER
     *
     * Bit 0 = ZF  Zero
     * Bit 1 = NF  Negative
     * Bit 2 = CF  Carry/Borrow
     * Bit 3 = OF  Signed Overflow
     *
     * flags_din can originate from either:
     *
     *     - ALU flags_out
     *     - Lower four bits of a stack word
     *
     * The execution controller will select
     * the appropriate source.
     *
     * There is deliberately no connection
     * between flags_din and ADM or IE.
     */

    always_ff @(posedge clk) begin

        if (reset)
            alu_flags_q <= 4'h0;

        else if (flags_load)
            alu_flags_q <= flags_din;

    end

    /*
     * TEMPORARY REGISTER
     */

    always_ff @(posedge clk) begin

        if (reset)
            temp1 <= 16'h0000;

        else if (temp1_load)
            temp1 <= temp1_din;

    end

endmodule

