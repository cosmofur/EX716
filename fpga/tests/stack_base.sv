`timescale 1ns/1ps

/*
 * stack_base.sv
 *
 * EX716-24 hardware stack regression tests.
 *
 * Device under test:
 *     rtl/hwstack.sv
 *
 * Reference implementation:
 *     Conventional 253-word indexed array.
 *
 * The reference model deliberately does not
 * reproduce the physical implementation of
 * the hardware stack.
 *
 * This allows us to compare two different
 * implementations of the same architecture.
 */

module stack_base;

    localparam integer MAX_DEPTH = 253;

    /*
     * INTERNAL STACK OPERATION SELECTORS
     *
     * Must match rtl/hwstack.sv.
     *
     * These are not EX716 instruction opcodes.
     */

    localparam logic [3:0] STACK_NOP     = 4'h0;
    localparam logic [3:0] STACK_PUSH    = 4'h1;
    localparam logic [3:0] STACK_POP     = 4'h2;
    localparam logic [3:0] STACK_REPLACE = 4'h3;
    localparam logic [3:0] STACK_DUP     = 4'h4;
    localparam logic [3:0] STACK_SWAP    = 4'h5;
    localparam logic [3:0] STACK_REDUCE  = 4'h6;
    localparam logic [3:0] STACK_CLEAR   = 4'h7;

    /*
     * DEVICE INTERFACE
     */

    logic clk = 1'b0;
    logic reset = 1'b0;
    logic en = 1'b0;

    logic [3:0]  operation = STACK_NOP;
    logic [15:0] din = 16'h0000;
    logic [7:0]  index = 8'd0;

    logic [15:0] tos;
    logic [15:0] sft;
    logic [15:0] dout;
    logic        dout_valid;

    logic [7:0] sp;

    logic empty;
    logic full;

    logic overflow;
    logic underflow;
    logic index_error;
    logic operation_error;

    /*
     * DEVICE UNDER TEST
     */

    hwstack dut (
        .clk             (clk),
        .reset           (reset),
        .en              (en),
        .operation       (operation),
        .din             (din),
        .index           (index),
        .tos             (tos),
        .sft             (sft),
        .dout            (dout),
        .dout_valid      (dout_valid),
        .sp              (sp),
        .empty           (empty),
        .full            (full),
        .overflow        (overflow),
        .underflow       (underflow),
        .index_error     (index_error),
        .operation_error (operation_error)
    );

    /*
     * REFERENCE STACK
     *
     * This is simulation-only storage.
     *
     * It behaves like the Python emulator:
     *
     *     ref_mem[0]          = bottom word
     *     ref_mem[ref_sp - 1] = top word
     *
     * Unlike the DUT, it has no dedicated
     * TOS or SFT registers.
     *
     * ref_sp is an integer rather than an
     * 8-bit register. This avoids reproducing
     * possible hardware arithmetic wrap bugs
     * in the reference implementation.
     */

    logic [15:0] ref_mem [0:MAX_DEPTH-1];

    integer ref_sp = 0;

    /*
     * TEST STATISTICS
     *
     * total counts individual assertions.
     *
     * transactions counts the number of
     * requested stack operations.
     *
     * One transaction may produce hundreds
     * of individual assertions when the
     * stack is nearly full.
     */

    integer total        = 0;
    integer passed       = 0;
    integer failed       = 0;
    integer transactions = 0;

    /*
     * RANDOM TEST CONFIGURATION
     *
     * A fixed seed makes the randomized
     * operation sequence reproducible.
     *
     * This uses a small deterministic
     * pseudo-random generator instead of
     * relying on simulator-specific random
     * number sequences.
     */

    localparam integer RANDOM_TESTS = 2000;

    logic [31:0] rng_state = 32'h71624ACE;

    /*
     * RANDOM TEST VARIABLES
     */

    logic [31:0] random_word;
    logic [3:0]  random_op;
    logic [15:0] random_data;
    logic [7:0]  random_index;
    logic        random_enable;

    /*
     * PSEUDO-RANDOM NUMBER GENERATOR
     *
     * function differs from task in that
     * a function returns a value and cannot
     * contain simulation timing delays.
     *
     * This is a 32-bit xorshift generator.
     *
     * Each invocation updates rng_state
     * and returns its new value.
     *
     * All arithmetic is limited to 32 bits.
     *
     * This generator is suitable for
     * reproducible test data, not security.
     */

    function automatic logic [31:0] next_random();

        logic [31:0] x;

        begin

            x = rng_state;

            x = x ^ (x << 13);
            x = x ^ (x >> 17);
            x = x ^ (x << 5);

            rng_state = x;

            return x;

        end

    endfunction

    /*
     * ASSERTION TASK
     *
     * A common task for reporting individual
     * test results.
     *
     * Passing tests are counted silently.
     *
     * This avoids printing hundreds of
     * thousands of PASS messages.
     *
     * condition must be exactly 1.
     *
     * Unknown (X) or high impedance (Z)
     * values are treated as failures.
     */

    task automatic verify(
        input logic condition,
        input string description
    );

        begin

            total = total + 1;

            if (condition === 1'b1) begin

                passed = passed + 1;

            end else begin

                failed = failed + 1;

                $display(
                    "FAIL: Transaction %0d: %s",
                    transactions,
                    description
                );

                $display(
                    "  Operation: %h  Enable: %b",
                    operation, en
                );

                $display(
                    "  Input: %04h  Index: %0d",
                    din, index
                );

                $display(
                    "  DUT SP: %0d  REF SP: %0d",
                    sp, ref_sp
                );

                $display(
                    "  TOS: %04h  SFT: %04h",
                    tos, sft
                );

                $display(
                    "  Time: %0t",
                    $time
                );

                /*
                 * Stop if a defect produces
                 * excessive cascading failures.
                 */

                if (failed >= 20)
                    $fatal(1, "Too many failures");

            end

        end

    endtask

    /*
     * CLOCK PULSE
     *
     * Unlike our ALU, the stack is sequential
     * hardware and requires clock edges.
     *
     * We generate the clock manually rather
     * than running a free-running oscillator.
     *
     * This allows indexed reads and extensive
     * comparisons between clock edges.
     *
     * The task advances simulation time by
     * 10 ns:
     *
     *     4 ns before rising edge
     *     5 ns high
     *     1 ns after falling edge
     *
     * These are simulation timings, not
     * physical FPGA timing measurements.
     */

    task automatic clock_pulse();

        begin

            #4;
            clk = 1'b1;

            #5;
            clk = 1'b0;

            #1;

        end

    endtask

    /*
     * VERIFY STACK STATUS
     *
     * Compare the externally visible
     * stack pointer, flags and registers
     * against the reference implementation.
     */

    task automatic verify_status();

        logic [15:0] expected_tos;
        logic [15:0] expected_sft;

        begin

            expected_tos = 16'h0000;
            expected_sft = 16'h0000;

            if (ref_sp >= 1)
                expected_tos = ref_mem[ref_sp - 1];

            if (ref_sp >= 2)
                expected_sft = ref_mem[ref_sp - 2];

            verify(
                sp === ref_sp[7:0],
                "Stack pointer"
            );

            verify(
                empty === (ref_sp == 0),
                "Empty status"
            );

            verify(
                full === (ref_sp == MAX_DEPTH),
                "Full status"
            );

            verify(
                tos === expected_tos,
                $sformatf(
                    "TOS actual=%04h expected=%04h",
                    tos, expected_tos
                )
            );

            verify(
                sft === expected_sft,
                $sformatf(
                    "SFT actual=%04h expected=%04h",
                    sft, expected_sft
                )
            );

        end

    endtask

    /*
     * VERIFY ONE INDEXED READ
     *
     * Reads do not require a clock edge.
     *
     * Setting en to zero ensures that
     * the shared memory port is not being
     * used for a register refill.
     *
     * The reference address calculation
     * matches fetchStack() in cpu_base.py:
     *
     *     physical = SP - 1 - index
     */

    task automatic verify_index(
        input integer logical_index
    );

        logic [15:0] expected_data;

        begin

            en = 1'b0;

            index = logical_index[7:0];

            #1;

            if ((logical_index >= 0) &&
                (logical_index < ref_sp)) begin

                expected_data =
                    ref_mem[ref_sp - 1 - logical_index];

                verify(
                    dout_valid === 1'b1,
                    $sformatf(
                        "Valid indexed read: %0d",
                        logical_index
                    )
                );

                verify(
                    dout === expected_data,
                    $sformatf(
                        "Index %0d: actual=%04h expected=%04h",
                        logical_index,
                        dout,
                        expected_data
                    )
                );

            end else begin

                verify(
                    dout_valid === 1'b0,
                    $sformatf(
                        "Invalid indexed read: %0d",
                        logical_index
                    )
                );

                verify(
                    dout === 16'h0000,
                    "Invalid indexed read returns zero"
                );

            end

        end

    endtask

    /*
     * VERIFY COMPLETE STACK
     *
     * Compare every valid logical word.
     *
     * Also check the first invalid index
     * and the highest possible 8-bit index.
     *
     * This verifies that inaccessible
     * physical storage cannot leak through
     * the indexed read interface.
     *
     * No clock edges occur during these
     * comparisons.
     */

    task automatic verify_stack();

        begin

            verify_status();

            for (integer i = 0;
                 i < ref_sp;
                 i = i + 1) begin

                verify_index(i);

            end

            verify_index(ref_sp);
            verify_index(255);

        end

    endtask

    /*
     * EXECUTE ONE STACK TRANSACTION
     *
     * This is the primary testbench task.
     *
     * It performs five steps:
     *
     * 1. Determine expected error conditions.
     * 2. Drive the hardware input signals.
     * 3. Verify combinational error outputs.
     * 4. Execute one clock pulse.
     * 5. Compare the resulting stack against
     *    the independent reference model.
     */

    task automatic execute(
        input logic [3:0]  test_op,
        input logic [15:0] test_data,
        input logic [7:0]  test_index,
        input logic        test_enable
    );

        logic expected_overflow;
        logic expected_underflow;
        logic expected_index_error;
        logic expected_operation_error;

        logic [15:0] temporary;

        begin

            transactions = transactions + 1;

            /*
             * Determine expected errors using
             * only the reference stack depth.
             */

            expected_overflow        = 1'b0;
            expected_underflow       = 1'b0;
            expected_index_error     = 1'b0;
            expected_operation_error = 1'b0;

            if (test_enable) begin

                case (test_op)

                    STACK_NOP,
                    STACK_CLEAR: begin
                    end

                    STACK_PUSH: begin

                        if (ref_sp >= MAX_DEPTH)
                            expected_overflow = 1'b1;

                    end

                    STACK_POP: begin

                        if (ref_sp == 0)
                            expected_underflow = 1'b1;

                    end

                    STACK_REPLACE: begin

                        if (ref_sp == 0)
                            expected_underflow = 1'b1;

                        else if (test_index >= ref_sp)
                            expected_index_error = 1'b1;

                    end

                    STACK_DUP: begin

                        if (ref_sp == 0)
                            expected_underflow = 1'b1;

                        else if (ref_sp >= MAX_DEPTH)
                            expected_overflow = 1'b1;

                    end

                    STACK_SWAP,
                    STACK_REDUCE: begin

                        if (ref_sp < 2)
                            expected_underflow = 1'b1;

                    end

                    default: begin

                        expected_operation_error = 1'b1;

                    end

                endcase

            end

            /*
             * Drive DUT inputs.
             */

            operation = test_op;
            din       = test_data;
            index     = test_index;
            en        = test_enable;

            #1;

            /*
             * Check errors BEFORE the clock.
             *
             * These outputs are combinational.
             *
             * Checking after the clock could
             * observe different conditions
             * because SP may have changed.
             */

            verify(
                overflow === expected_overflow,
                "Overflow indication"
            );

            verify(
                underflow === expected_underflow,
                "Underflow indication"
            );

            verify(
                index_error === expected_index_error,
                "Index error indication"
            );

            verify(
                operation_error === expected_operation_error,
                "Operation error indication"
            );

            /*
             * Verify that the hardware state
             * has not changed before the clock.
             */

            verify_status();

            /*
             * Commit the hardware operation.
             */

            clock_pulse();

            /*
             * Disable further modifications.
             */

            en = 1'b0;

            /*
             * Update the reference stack.
             *
             * Blocking assignments (=) are
             * intentional here.
             *
             * This is a sequential software
             * model, not a description of
             * physical clocked registers.
             */

            if (test_enable &&
                !expected_overflow &&
                !expected_underflow &&
                !expected_index_error &&
                !expected_operation_error) begin

                case (test_op)

                    STACK_NOP: begin
                    end

                    STACK_PUSH: begin

                        ref_mem[ref_sp] = test_data;

                        ref_sp = ref_sp + 1;

                    end

                    STACK_POP: begin

                        ref_sp = ref_sp - 1;

                    end

                    STACK_REPLACE: begin

                        ref_mem[ref_sp - 1 - test_index]
                            = test_data;

                    end

                    STACK_DUP: begin

                        ref_mem[ref_sp]
                            = ref_mem[ref_sp - 1];

                        ref_sp = ref_sp + 1;

                    end

                    STACK_SWAP: begin

                        temporary =
                            ref_mem[ref_sp - 1];

                        ref_mem[ref_sp - 1] =
                            ref_mem[ref_sp - 2];

                        ref_mem[ref_sp - 2] =
                            temporary;

                    end

                    STACK_REDUCE: begin

                        ref_sp = ref_sp - 1;

                        ref_mem[ref_sp - 1]
                            = test_data;

                    end

                    STACK_CLEAR: begin

                        ref_sp = 0;

                    end

                    default: begin
                    end

                endcase

            end

            /*
             * Allow combinational outputs
             * to settle after the clock.
             */

            #1;

            /*
             * Error outputs must disappear
             * when the operation is disabled.
             */

            verify(
                {overflow,
                 underflow,
                 index_error,
                 operation_error} === 4'b0000,
                "Disabled operation clears errors"
            );

            /*
             * Compare the complete hardware
             * stack with the reference model.
             */

            verify_stack();

        end

    endtask

    /*
     * RESET TEST
     *
     * Reset must override any requested
     * operation, including a valid PUSH.
     *
     * Reset is synchronous, so the stack
     * changes only at the rising edge.
     */

    task automatic reset_stack();

        begin

            en        = 1'b1;
            operation = STACK_PUSH;
            din       = 16'hDEAD;

            reset = 1'b1;

            #1;

            verify(
                {overflow,
                 underflow,
                 index_error,
                 operation_error} === 4'b0000,
                "Reset suppresses errors"
            );

            verify(
                dout_valid === 1'b0,
                "Indexed reads invalid during reset"
            );

            clock_pulse();

            ref_sp = 0;

            en    = 1'b0;
            reset = 1'b0;

            #1;

            verify_stack();

        end

    endtask

    /*
     * SHARED READ PORT TEST
     *
     * When POP or REDUCE requires a refill,
     * the backing-memory read port is busy.
     *
     * TOS and SFT must remain readable.
     *
     * An indexed read of a deeper word
     * must report dout_valid = 0.
     *
     * This task checks arbitration without
     * actually committing the operation.
     */

    task automatic verify_arbitration(
        input logic [3:0] test_op
    );

        begin

            if (ref_sp < 3)
                $fatal(1, "Arbitration requires SP >= 3");

            operation = test_op;
            en        = 1'b1;
            index     = 8'd2;

            #1;

            verify(
                dout_valid === 1'b0,
                "Refill blocks indexed backing read"
            );

            verify(
                dout === 16'h0000,
                "Blocked backing read returns zero"
            );

            index = 8'd0;

            #1;

            verify(
                dout_valid === 1'b1,
                "TOS remains readable during refill"
            );

            verify(
                dout === ref_mem[ref_sp - 1],
                "TOS value during refill"
            );

            index = 8'd1;

            #1;

            verify(
                dout_valid === 1'b1,
                "SFT remains readable during refill"
            );

            verify(
                dout === ref_mem[ref_sp - 2],
                "SFT value during refill"
            );

            /*
             * Cancel the operation before
             * any rising clock edge occurs.
             */

            en = 1'b0;

            #1;

            verify_stack();

        end

    endtask

    /*
     * MAIN TEST SEQUENCE
     */

    initial begin

        /*
         * Waveform recording is optional.
         *
         * Enable using:
         *
         *     vvp build/stack_base +vcd
         *
         * $test$plusargs checks for a
         * command-line simulation option.
         *
         * Recording is disabled by default
         * because full-stack verification
         * generates many signal transitions.
         */

        if ($test$plusargs("vcd")) begin

            $dumpfile("build/stack_base.vcd");
            $dumpvars(0, stack_base);

        end

        $display("");
        $display("====================================");
        $display("EX716-24 Hardware Stack Tests");
        $display("====================================");

        /*
         * GROUP 1: RESET AND EMPTY STACK
         */

        $display("");
        $display("--- RESET AND EMPTY STACK ---");

        reset_stack();

        execute(STACK_NOP,     16'h0000, 8'd0, 1'b1);
        execute(STACK_POP,     16'h0000, 8'd0, 1'b1);
        execute(STACK_DUP,     16'h0000, 8'd0, 1'b1);
        execute(STACK_SWAP,    16'h0000, 8'd0, 1'b1);
        execute(STACK_REDUCE,  16'h1234, 8'd0, 1'b1);
        execute(STACK_REPLACE, 16'h1234, 8'd0, 1'b1);
        execute(STACK_CLEAR,   16'h0000, 8'd0, 1'b1);

        /*
         * GROUP 2: SHALLOW STACK TRANSITIONS
         *
         * Exercise transitions through
         * SP = 0, 1, 2, 3 and 4.
         */

        $display("");
        $display("--- SHALLOW STACK TRANSITIONS ---");

        execute(STACK_PUSH, 16'h1111, 8'd0, 1'b1);

        /*
         * Operations requiring two words
         * must fail at depth one.
         */

        execute(STACK_SWAP,   16'h0000, 8'd0, 1'b1);
        execute(STACK_REDUCE, 16'h9999, 8'd0, 1'b1);

        execute(STACK_PUSH, 16'h2222, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h3333, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h4444, 8'd0, 1'b1);

        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);
        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);
        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);
        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);

        /*
         * GROUP 3: DUP
         */

        $display("");
        $display("--- DUP ---");

        execute(STACK_PUSH, 16'h1234, 8'd0, 1'b1);

        // DUP at depth one.
        execute(STACK_DUP, 16'hFFFF, 8'd0, 1'b1);

        // DUP at depth two requires a spill.
        execute(STACK_DUP, 16'hFFFF, 8'd0, 1'b1);

        execute(STACK_PUSH, 16'hABCD, 8'd0, 1'b1);

        // DUP with existing backing words.
        execute(STACK_DUP, 16'hFFFF, 8'd0, 1'b1);

        execute(STACK_CLEAR, 16'h0000, 8'd0, 1'b1);

        /*
         * GROUP 4: SWAP
         */

        $display("");
        $display("--- SWAP ---");

        execute(STACK_PUSH, 16'h1111, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h2222, 8'd0, 1'b1);

        execute(STACK_SWAP, 16'h0000, 8'd0, 1'b1);
        execute(STACK_SWAP, 16'h0000, 8'd0, 1'b1);

        execute(STACK_PUSH, 16'h3333, 8'd0, 1'b1);

        execute(STACK_SWAP, 16'h0000, 8'd0, 1'b1);

        /*
         * GROUP 5: INDEXED REPLACEMENT
         */

        $display("");
        $display("--- INDEXED REPLACEMENT ---");

        execute(STACK_PUSH, 16'h4444, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h5555, 8'd0, 1'b1);

        // Replace TOS.
        execute(STACK_REPLACE, 16'hAAAA, 8'd0, 1'b1);

        // Replace SFT.
        execute(STACK_REPLACE, 16'hBBBB, 8'd1, 1'b1);

        // Replace first backing word.
        execute(STACK_REPLACE, 16'hCCCC, 8'd2, 1'b1);

        // Replace bottom word.
        execute(STACK_REPLACE, 16'hDDDD, 8'd4, 1'b1);

        // Reject invalid indices.
        execute(STACK_REPLACE, 16'hFFFF, 8'd5,   1'b1);
        execute(STACK_REPLACE, 16'hFFFF, 8'd255, 1'b1);

        /*
         * GROUP 6: READ PORT ARBITRATION
         */

        $display("");
        $display("--- READ PORT ARBITRATION ---");

        verify_arbitration(STACK_POP);
        verify_arbitration(STACK_REDUCE);

        /*
         * GROUP 7: REDUCE
         *
         * Simulate ALU results without
         * requiring an actual ALU instance.
         */

        $display("");
        $display("--- REDUCE ---");

        execute(STACK_REDUCE, 16'h0001, 8'd0, 1'b1);
        execute(STACK_REDUCE, 16'h0002, 8'd0, 1'b1);
        execute(STACK_REDUCE, 16'h0003, 8'd0, 1'b1);
        execute(STACK_REDUCE, 16'h0004, 8'd0, 1'b1);

        // Only one word remains.
        execute(STACK_REDUCE, 16'hFFFF, 8'd0, 1'b1);

        execute(STACK_CLEAR, 16'h0000, 8'd0, 1'b1);

        /*
         * GROUP 8: TWO CONSECUTIVE POPS
         *
         * Models the stack consumption
         * required by the POPS instruction.
         *
         * No dedicated POP2 operation exists.
         */

        $display("");
        $display("--- CONSECUTIVE POPS ---");

        execute(STACK_PUSH, 16'h1111, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h2222, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h3333, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h4444, 8'd0, 1'b1);

        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);
        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);

        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);
        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);

        /*
         * GROUP 9: DISABLED OPERATIONS
         *
         * Every operation must leave state
         * unchanged when en is zero.
         */

        $display("");
        $display("--- DISABLED OPERATIONS ---");

        execute(STACK_PUSH, 16'h1234, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h5678, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'hABCD, 8'd0, 1'b1);

        for (integer op = 0; op < 16; op = op + 1) begin

            execute(
                op[3:0],
                16'hDEAD,
                8'd0,
                1'b0
            );

        end

        /*
         * GROUP 10: RESERVED OPERATIONS
         */

        $display("");
        $display("--- RESERVED OPERATIONS ---");

        for (integer op = 8; op < 16; op = op + 1) begin

            execute(
                op[3:0],
                16'hDEAD,
                8'd0,
                1'b1
            );

        end

        /*
         * GROUP 11: CLEAR AND RESET
         */

        $display("");
        $display("--- CLEAR AND RESET ---");

        execute(STACK_CLEAR, 16'h0000, 8'd0, 1'b1);

        // Old backing data must not reappear.
        execute(STACK_PUSH, 16'h9999, 8'd0, 1'b1);

        execute(STACK_PUSH, 16'h8888, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h7777, 8'd0, 1'b1);

        reset_stack();

        execute(STACK_PUSH, 16'h0000, 8'd0, 1'b1);

        /*
         * A valid zero must be distinguishable
         * from an invalid indexed read.
         */

        verify_index(0);
        verify_index(1);

        execute(STACK_CLEAR, 16'h0000, 8'd0, 1'b1);

        /*
         * GROUP 12: FULL CAPACITY
         *
         * Fill every physical stack location.
         *
         * Each word has a unique value:
         *
         *     0x1000 through 0x10FC
         *
         * Distinct values help expose address
         * aliasing and ordering errors.
         */

        $display("");
        $display("--- FULL CAPACITY ---");

        for (integer i = 0;
             i < MAX_DEPTH;
             i = i + 1) begin

            execute(
                STACK_PUSH,
                16'h1000 + i[15:0],
                8'd0,
                1'b1
            );

        end

        verify(
            sp === 8'd253,
            "Maximum stack depth"
        );

        verify(
            full === 1'b1,
            "Full indication at maximum depth"
        );

        $display("Filled all %0d stack words", MAX_DEPTH);

        /*
         * Overflow must not overwrite
         * any existing word.
         */

        execute(STACK_PUSH, 16'hFFFF, 8'd0, 1'b1);
        execute(STACK_DUP,  16'h0000, 8'd0, 1'b1);

        /*
         * Replace the extreme valid entries.
         */

        execute(STACK_REPLACE, 16'hAAAA, 8'd0,   1'b1);
        execute(STACK_REPLACE, 16'hBBBB, 8'd1,   1'b1);
        execute(STACK_REPLACE, 16'hCCCC, 8'd2,   1'b1);
        execute(STACK_REPLACE, 16'hDDDD, 8'd251, 1'b1);
        execute(STACK_REPLACE, 16'hEEEE, 8'd252, 1'b1);

        /*
         * The first invalid address is 253.
         */

        execute(STACK_REPLACE, 16'hFFFF, 8'd253, 1'b1);

        /*
         * POP followed by PUSH at the
         * capacity boundary.
         */

        execute(STACK_POP,  16'h0000, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'hFACE, 8'd0, 1'b1);

        /*
         * GROUP 13: COMPLETE STACK DRAIN
         *
         * Pop every word.
         *
         * Every POP checks the entire
         * remaining stack against the
         * reference model.
         */

        $display("");
        $display("--- COMPLETE STACK DRAIN ---");

        for (integer i = MAX_DEPTH;
             i > 0;
             i = i - 1) begin

            execute(
                STACK_POP,
                16'h0000,
                8'd0,
                1'b1
            );

        end

        verify(
            empty === 1'b1,
            "Empty after complete drain"
        );

        execute(STACK_POP, 16'h0000, 8'd0, 1'b1);

        $display("Drained all %0d stack words", MAX_DEPTH);

        /*
         * GROUP 14: CLEAR A FULL STACK
         */

        $display("");
        $display("--- CLEAR FULL STACK ---");

        for (integer i = 0;
             i < MAX_DEPTH;
             i = i + 1) begin

            execute(
                STACK_PUSH,
                16'h8000 + i[15:0],
                8'd0,
                1'b1
            );

        end

        execute(STACK_CLEAR, 16'h0000, 8'd0, 1'b1);

        execute(STACK_PUSH, 16'h1357, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'h2468, 8'd0, 1'b1);
        execute(STACK_PUSH, 16'hABCD, 8'd0, 1'b1);

        /*
         * GROUP 15: RANDOMIZED TRANSACTIONS
         *
         * Weighted operation selection.
         *
         * PUSH is intentionally more frequent
         * than POP so the stack tends to grow.
         *
         * Otherwise frequent CLEAR operations
         * and underflow would keep most random
         * tests near an empty stack.
         */

        $display("");
        $display("--- RANDOMIZED TRANSACTIONS ---");

        for (integer i = 0;
             i < RANDOM_TESTS;
             i = i + 1) begin

            random_word = next_random();

            case (random_word[3:0])

                4'h0,
                4'h1,
                4'h2,
                4'h3,
                4'h4,
                4'h5: random_op = STACK_PUSH;

                4'h6,
                4'h7,
                4'h8: random_op = STACK_POP;

                4'h9: random_op = STACK_DUP;

                4'hA: random_op = STACK_SWAP;

                4'hB,
                4'hC: random_op = STACK_REPLACE;

                4'hD: random_op = STACK_REDUCE;

                4'hE: random_op = STACK_NOP;

                4'hF: random_op = STACK_CLEAR;

            endcase

            random_word = next_random();
            random_data = random_word[15:0];

            random_word = next_random();

            /*
             * Alternate between valid indices
             * and unrestricted 8-bit indices.
             *
             * % is the remainder operator,
             * as in C.
             *
             * Modulo is used only in this
             * simulation testbench.
             */

            if ((ref_sp > 0) && random_word[8]) begin

                random_index =
                    random_word[7:0] % ref_sp;

            end else begin

                random_index = random_word[7:0];

            end

            /*
             * Disable approximately one in
             * sixteen randomly selected
             * operations.
             */

            random_enable =
                (random_word[15:12] != 4'h0);

            execute(
                random_op,
                random_data,
                random_index,
                random_enable
            );

            if (((i + 1) % 500) == 0) begin

                $display(
                    "Random transactions completed: %0d",
                    i + 1
                );

            end

        end

        /*
         * Finish with a known empty state.
         */

        execute(STACK_CLEAR, 16'h0000, 8'd0, 1'b1);

        /*
         * FINAL REPORT
         */

        $display("");
        $display("====================================");
        $display("Hardware Stack Test Summary");
        $display("====================================");

        $display("Transactions: %0d", transactions);
        $display("Assertions:   %0d", total);
        $display("Passed:       %0d", passed);
        $display("Failed:       %0d", failed);

        $display("====================================");

        if (failed != 0)
            $fatal(1, "Hardware stack regression failed");
        else
            $finish;

    end

endmodule

