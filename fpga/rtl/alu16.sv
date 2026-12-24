/*
 * alu16.sv
 *
 * EX716-24 16-bit Arithmetic Logic Unit.
 *
 * Implements the arithmetic and logical operations
 * directly supported by the EX716 instruction set.
 *
 * This module is entirely combinational:
 *   - No clock input.
 *   - No registers or stored state.
 *   - No memory accesses.
 *
 * The CPU execution controller supplies operands,
 * selects the operation, and captures the result
 * and updated flags.
 *
 * Flag behavior is derived from cpu_base.py.
 *
 * CMP shares the SUB operation. The CPU controller
 * suppresses result writeback for CMP instructions.
 */

module alu16 (
    input  logic [15:0] operand_a,
    input  logic [15:0] operand_b,

    // Internal ALU operation selector.
    input  logic [3:0] operation,

    // Existing CPU arithmetic flags.
    input  logic [3:0] flags_in,

    // Calculated arithmetic or logical result.
    output logic [15:0] result,

    // Updated arithmetic flags.
    output logic [3:0] flags_out
);

    /*
     * FLAG BIT POSITIONS
     *
     * localparam defines a fixed, typed constant.
     * It does not create a register or storage.
     *
     * These constants allow us to refer to flag
     * positions by name instead of numeric index.
     */

    localparam integer ZF = 0;  // Zero
    localparam integer NF = 1;  // Negative
    localparam integer CF = 2;  // Carry / borrow
    localparam integer OF = 3;  // Signed overflow

    /*
     * INTERNAL ALU OPERATION CODES
     *
     * Sized constant notation: width'base value.
     *
     * 4'h0 means a four-bit hexadecimal zero.
     *
     * These are internal hardware operation codes,
     * NOT the actual EX716 instruction opcodes.
     *
     * The instruction decoder will translate EX716
     * opcodes into these internal operation codes.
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
     * INTERNAL SIGNALS
     *
     * wide_result is a 17-bit arithmetic result.
     *
     * Bits 15:0 contain the normal 16-bit result.
     * Bit 16 contains carry or unsigned borrow.
     *
     * update_zn controls whether the current
     * operation recalculates Zero and Negative.
     *
     * These signals are combinational, not stored
     * in flip-flops.
     */

    logic [16:0] wide_result;
    logic        update_zn;

    /*
     * ALU COMBINATIONAL LOGIC
     *
     * always_comb describes combinational logic.
     * The outputs respond to changes in inputs
     * without waiting for a clock edge.
     *
     * Blocking assignments (=) allow subsequent
     * expressions within this block to use values
     * calculated earlier in the block.
     */

    always_comb begin

        /*
         * DEFAULT ASSIGNMENTS
         *
         * Establish a value for every output and
         * internal signal before selecting an
         * operation.
         *
         * This prevents accidental inference of
         * latches caused by incomplete assignments.
         *
         * By default, preserve the incoming flags
         * and do not recalculate Zero or Negative.
         */

        result      = operand_a;
        flags_out   = flags_in;
        wide_result = 17'h00000;
        update_zn   = 1'b0;

        /*
         * OPERATION SELECTION
         *
         * case selects behavior based on the
         * four-bit operation input.
         *
         * Similar to a C switch statement, except
         * there is no fall-through between cases.
         */

        case (operation)

            /*
             * ADDITION
             *
             * Zero-extend both operands to 17 bits
             * using concatenation:
             *
             *   {1'b0, operand_a}
             *
             * The extra bit captures unsigned carry.
             *
             * Signed overflow occurs when both
             * operands have the same sign but the
             * result has a different sign.
             */

            ALU_ADD: begin
                wide_result = {1'b0, operand_a}
                            + {1'b0, operand_b};

                result = wide_result[15:0];

                flags_out[CF] = wide_result[16];

                flags_out[OF] =
                    (operand_a[15] == operand_b[15])
                    &&
                    (result[15] != operand_a[15]);

                update_zn = 1'b1;
            end

            /*
             * SUBTRACTION / COMPARISON
             *
             * Calculate operand_a - operand_b.
             *
             * The extra bit of the zero-extended
             * subtraction indicates unsigned borrow.
             *
             * EX716 defines CF=1 when A < B.
             *
             * Signed overflow occurs when operands
             * have different signs and the result
             * sign differs from operand A.
             */

            ALU_SUB: begin
                wide_result = {1'b0, operand_a}
                            - {1'b0, operand_b};

                result = wide_result[15:0];

                flags_out[CF] = wide_result[16];

                flags_out[OF] =
                    (operand_a[15] != operand_b[15])
                    &&
                    (result[15] != operand_a[15]);

                update_zn = 1'b1;
            end

            /*
             * LOGICAL OPERATIONS
             *
             * &, | and ^ are bitwise operators.
             * They operate independently on each
             * corresponding pair of operand bits.
             *
             * EX716 clears Carry and Overflow for
             * these operations and recalculates
             * Zero and Negative.
             */

            ALU_AND: begin
                result = operand_a & operand_b;

                flags_out[CF] = 1'b0;
                flags_out[OF] = 1'b0;

                update_zn = 1'b1;
            end

            ALU_OR: begin
                result = operand_a | operand_b;

                flags_out[CF] = 1'b0;
                flags_out[OF] = 1'b0;

                update_zn = 1'b1;
            end

            ALU_XOR: begin
                result = operand_a ^ operand_b;

                flags_out[CF] = 1'b0;
                flags_out[OF] = 1'b0;

                update_zn = 1'b1;
            end

            /*
             * BITWISE INVERSION
             *
             * ~ inverts every bit of its operand.
             * This is one's complement, not
             * arithmetic negation.
             */

            ALU_INV: begin
                result = ~operand_a;

                flags_out[CF] = 1'b0;
                flags_out[OF] = 1'b0;

                update_zn = 1'b1;
            end

            /*
             * TWO'S COMPLEMENT
             *
             * Unary minus calculates arithmetic
             * negation modulo 65536.
             *
             * Equivalent to (~operand_a) + 1.
             *
             * EX716 explicitly clears CF and OF,
             * including when negating 0x8000.
             */

            ALU_COMP2: begin
                result = -operand_a;

                flags_out[CF] = 1'b0;
                flags_out[OF] = 1'b0;

                update_zn = 1'b1;
            end

            /*
             * LOGICAL SHIFT LEFT
             *
             * Concatenate the lower 15 operand bits
             * with a zero bit on the right.
             *
             * Old bit 15 becomes Carry.
             *
             * ZF, NF and OF remain unchanged.
             */

            ALU_SHL: begin
                result = {operand_a[14:0], 1'b0};

                flags_out[CF] = operand_a[15];
            end

            /*
             * LOGICAL SHIFT RIGHT
             *
             * Concatenate a zero bit on the left
             * with the upper 15 operand bits.
             *
             * Old bit 0 becomes Carry.
             *
             * This is a logical shift, not an
             * arithmetic sign-extending shift.
             */

            ALU_SHR: begin
                result = {1'b0, operand_a[15:1]};

                flags_out[CF] = operand_a[0];
            end

            /*
             * ROTATE LEFT THROUGH CARRY
             *
             * Old Carry becomes result bit 0.
             * Old operand bit 15 becomes new Carry.
             *
             * All other flags remain unchanged.
             */

            ALU_RLTC: begin
                result = {operand_a[14:0],
                          flags_in[CF]};

                flags_out[CF] = operand_a[15];
            end

            /*
             * ROTATE RIGHT THROUGH CARRY
             *
             * Old Carry becomes result bit 15.
             * Old operand bit 0 becomes new Carry.
             *
             * All other flags remain unchanged.
             */

            ALU_RRTC: begin
                result = {flags_in[CF],
                          operand_a[15:1]};

                flags_out[CF] = operand_a[0];
            end

            /*
             * UNDEFINED INTERNAL OPERATION
             *
             * Preserve operand A and existing flags.
             *
             * The CPU instruction decoder is
             * responsible for detecting invalid
             * EX716 instructions.
             */

            default: begin
                result    = operand_a;
                flags_out = flags_in;
            end

        endcase

        /*
         * COMMON ZERO AND NEGATIVE FLAG LOGIC
         *
         * Arithmetic and logical operations set
         * update_zn, requesting recalculation.
         *
         * Shifts and rotates leave update_zn clear,
         * preserving the original flag values.
         *
         * == produces a single-bit Boolean result.
         *
         * The Negative flag is simply bit 15 of
         * the truncated 16-bit result.
         */

        if (update_zn) begin
            flags_out[ZF] = (result == 16'h0000);
            flags_out[NF] = result[15];
        end

    end

endmodule

