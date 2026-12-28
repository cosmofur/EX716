`timescale 1ns/1ps

module alu_stack_limits #(

    // Select the test scenario at elaboration time.
    //
    // Override using:
    // -Palu_stack_limits.TEST_CASE=6

    parameter integer TEST_CASE = 0

);

    // ========================================================
    // Constants
    // ========================================================

    localparam integer MAX_STACK = 253;

    localparam logic [7:0] OP_PUSH    = 8'h01;
    localparam logic [7:0] OP_POPNULL = 8'h06;
    localparam logic [7:0] OP_CMPS    = 8'h0C;
    localparam logic [7:0] OP_ADDS    = 8'h10;
    localparam logic [7:0] OP_SUBS    = 8'h14;

    localparam logic [3:0] FAULT_UNDERFLOW = 4'h2;

    // ========================================================
    // Select BRAM initialization files.
    //
    // TEST_CASE is an elaboration-time constant.
    //
    // Use nested conditional expressions to select a filename
    // from a set of literal string constants.
    //
    // Icarus Verilog does not reliably support $sformatf()
    // when evaluating localparam constant expressions.
    //
    // Each conditional expression has the form:
    //
    //     condition ? true_value : false_value
    //
    // This is equivalent to the conditional operator in C.
    // Because TEST_CASE is constant, the selection is resolved
    // during elaboration, not during simulation.
    // ========================================================

    localparam INIT_EVEN =
        (TEST_CASE == 0) ? "build/alu_stack_0_even.hex" :
        (TEST_CASE == 1) ? "build/alu_stack_1_even.hex" :
        (TEST_CASE == 2) ? "build/alu_stack_2_even.hex" :
        (TEST_CASE == 3) ? "build/alu_stack_3_even.hex" :
        (TEST_CASE == 4) ? "build/alu_stack_4_even.hex" :
        (TEST_CASE == 5) ? "build/alu_stack_5_even.hex" :
        (TEST_CASE == 6) ? "build/alu_stack_6_even.hex" :
        (TEST_CASE == 7) ? "build/alu_stack_7_even.hex" :
        (TEST_CASE == 8) ? "build/alu_stack_8_even.hex" :
                          "build/alu_stack_X_even.hex";

    localparam INIT_ODD =
        (TEST_CASE == 0) ? "build/alu_stack_0_odd.hex" :
        (TEST_CASE == 1) ? "build/alu_stack_1_odd.hex" :
        (TEST_CASE == 2) ? "build/alu_stack_2_odd.hex" :
        (TEST_CASE == 3) ? "build/alu_stack_3_odd.hex" :
        (TEST_CASE == 4) ? "build/alu_stack_4_odd.hex" :
        (TEST_CASE == 5) ? "build/alu_stack_5_odd.hex" :
        (TEST_CASE == 6) ? "build/alu_stack_6_odd.hex" :
        (TEST_CASE == 7) ? "build/alu_stack_7_odd.hex" :
        (TEST_CASE == 8) ? "build/alu_stack_8_odd.hex" :
                          "build/alu_stack_X_odd.hex";


    // ========================================================
    // Clock and reset
    // ========================================================

    logic clk = 1'b0;
    logic reset = 1'b1;

    always #5 clk = ~clk;


    // ========================================================
    // Memory bus
    // ========================================================

    logic        mem_req;
    logic [1:0]  mem_op;
    logic [23:0] mem_addr;
    logic [15:0] mem_din;
    logic [15:0] mem_dout;
    logic        mem_ready;
    logic        mem_error;


    // ========================================================
    // Architectural CPU state
    // ========================================================

    logic        instr_done;
    logic        fault;
    logic [3:0]  fault_code;

    logic [7:0]  ir;
    logic [15:0] pc;

    logic [7:0]  cs;
    logic [7:0]  ds;
    logic [7:0]  es;
    logic [7:0]  flags;

    logic [15:0] tos;
    logic [15:0] sft;
    logic [7:0]  sp;

    logic stack_empty;
    logic stack_full;


    // ========================================================
    // Independent reference stack
    //
    // Unlike hwstack, this model does not use cached TOS
    // and SFT registers.
    //
    // It is a conventional array with a depth counter,
    // similar to the original Python emulator.
    // ========================================================

    logic [15:0] ref_stack [0:MAX_STACK-1];

    integer      ref_sp;
    logic [15:0] ref_pc;
    logic [7:0]  ref_flags;


    // ========================================================
    // Test scenario variables
    // ========================================================

    logic [7:0] test_opcode;

    integer initial_depth;
    integer index;

    logic [15:0] expected_result;
    logic [7:0]  expected_flags;

    logic [15:0] saved_tos;
    logic [15:0] saved_sft;
    logic [7:0]  saved_sp;
    logic [7:0]  saved_flags;


    // ========================================================
    // Test counters
    // ========================================================

    integer passed = 0;
    integer failed = 0;

    integer cycle_count = 0;
    integer instruction_count = 0;

    integer read8_count = 0;
    integer read16_count = 0;
    integer write16_count = 0;

    integer stack_write_count = 0;
    integer flags_write_count = 0;

    integer saved_stack_writes;
    integer saved_flags_writes;

    integer saved_read8;
    integer saved_read16;
    integer saved_write16;

    integer start_cycle;


    // ========================================================
    // CPU instance
    // ========================================================

    cpu_core cpu (

        .clk         (clk),
        .reset       (reset),

        .mem_req     (mem_req),
        .mem_op      (mem_op),
        .mem_addr    (mem_addr),
        .mem_din     (mem_din),
        .mem_dout    (mem_dout),
        .mem_ready   (mem_ready),
        .mem_error   (mem_error),

        .instr_done  (instr_done),
        .fault       (fault),
        .fault_code  (fault_code),

        .ir          (ir),
        .pc          (pc),
        .cs          (cs),
        .ds          (ds),
        .es          (es),
        .flags       (flags),

        .tos         (tos),
        .sft         (sft),
        .sp          (sp),

        .stack_empty (stack_empty),
        .stack_full  (stack_full)

    );


    // ========================================================
    // Memory instance
    // ========================================================

    memory_bus #(

        .INIT_EVEN(INIT_EVEN),
        .INIT_ODD (INIT_ODD)

    ) memory (

        .clk       (clk),
        .reset     (reset),

        .mem_req   (mem_req),
        .mem_op    (mem_op),
        .mem_addr  (mem_addr),
        .mem_din   (mem_din),
        .mem_dout  (mem_dout),
        .mem_ready (mem_ready),
        .mem_error (mem_error)

    );


    // ========================================================
    // verify
    //
    // Successful checks are counted silently.
    // Only failures are printed.
    //
    // This prevents the full-stack tests from generating
    // thousands of lines of PASS messages.
    // ========================================================

    task automatic verify(

        input logic condition,
        input string description

    );

        begin

            if (condition === 1'b1) begin

                passed = passed + 1;

            end else begin

                failed = failed + 1;

                $display(
                    "FAIL: %s PC=%04h SP=%0d",
                    description, pc, sp
                );

            end

        end

    endtask


    // ========================================================
    // Monitor memory transactions and register writes.
    //
    // cpu.stack_en and cpu.flags_load are hierarchical
    // references to internal signals within cpu_core.
    //
    // These are useful in simulation without having to
    // expose additional physical CPU output ports.
    // ========================================================

    always @(posedge clk) begin

        if (reset) begin

            read8_count       = 0;
            read16_count      = 0;
            write16_count     = 0;
            stack_write_count = 0;
            flags_write_count = 0;

        end else begin

            if (mem_req && mem_ready) begin

                verify(!mem_error, "Memory transaction valid");

                case (mem_op)

                    2'b00:
                        read8_count = read8_count + 1;

                    2'b01:
                        read16_count = read16_count + 1;

                    2'b10:
                        write16_count = write16_count + 1;

                    default:
                        $fatal(1, "Invalid memory operation");

                endcase

            end

            if (cpu.stack_en) begin

                stack_write_count = stack_write_count + 1;

                verify(!cpu.stack_overflow,
                    "No internal stack overflow");

                verify(!cpu.stack_underflow,
                    "No internal stack underflow");

                verify(!cpu.stack_index_error,
                    "No internal stack index error");

                verify(!cpu.stack_operation_error,
                    "No internal stack operation error");

            end

            if (cpu.flags_load)
                flags_write_count = flags_write_count + 1;

        end

    end


    // ========================================================
    // Generate the same distinctive stack values as Python.
    //
    // The 16-bit function return type automatically
    // truncates the result to its low 16 bits.
    // ========================================================

    function automatic logic [15:0] stack_value(

        input integer position

    );

        stack_value = 16'h1234 + position * 16'h0101;

    endfunction


    // ========================================================
    // Advance one clock
    // ========================================================

    task automatic tick;

        begin

            @(posedge clk);
            #1;

            cycle_count = cycle_count + 1;

        end

    endtask


    // ========================================================
    // Compare CPU state against independent reference model
    // ========================================================

    task automatic verify_state;

        logic [15:0] expected_tos;
        logic [15:0] expected_sft;

        begin

            expected_tos = 16'h0000;
            expected_sft = 16'h0000;

            if (ref_sp >= 1)
                expected_tos = ref_stack[ref_sp-1];

            if (ref_sp >= 2)
                expected_sft = ref_stack[ref_sp-2];

            verify(pc == ref_pc, "Reference PC");

            verify(sp == ref_sp, "Reference SP");

            verify(tos == expected_tos,
                $sformatf(
                    "Reference TOS expected=%04h actual=%04h",
                    expected_tos, tos
                ));

            verify(sft == expected_sft,
                $sformatf(
                    "Reference SFT expected=%04h actual=%04h",
                    expected_sft, sft
                ));

            verify(flags == ref_flags, "Reference FLAGS");

            verify(stack_empty == (ref_sp == 0),
                "Stack empty indication");

            verify(stack_full == (ref_sp == MAX_STACK),
                "Stack full indication");

            verify(cs == 8'h00, "CS unchanged");
            verify(ds == 8'h00, "DS unchanged");
            verify(es == 8'h00, "ES unchanged");

        end

    endtask


    // ========================================================
    // Reset CPU and reference model
    // ========================================================

    task automatic reset_cpu;

        begin

            @(negedge clk);
            reset = 1'b1;

            repeat (3) tick();

            ref_sp = 0;
            ref_pc = 16'h0000;
            ref_flags = 8'h00;

            cycle_count = 0;
            instruction_count = 0;

            verify_state();

            verify(!fault, "Reset clears fault");

            verify(fault_code == 4'h0,
                "Reset clears fault code");

            verify(!instr_done,
                "Reset clears instruction completion");

            @(negedge clk);
            reset = 1'b0;

        end

    endtask


    // ========================================================
    // Execute one successful instruction
    // ========================================================

    task automatic wait_instruction(

        input logic [7:0] expected_opcode,
        input integer expected_cycles

    );

        integer beginning;

        begin

            beginning = cycle_count;

            tick();

            while (!instr_done &&
                   !fault &&
                   ((cycle_count - beginning) < 100)) begin

                tick();

            end

            verify(instr_done, "Instruction completed");
            verify(!fault, "No CPU fault");

            if (!instr_done || fault) begin

                $fatal(
                    1,
                    "Unexpected execution failure PC=%04h fault=%h",
                    pc, fault_code
                );

            end

            verify(ir == expected_opcode,
                "Expected opcode");

            verify(
                (cycle_count - beginning) == expected_cycles,
                "Expected instruction timing"
            );

            instruction_count = instruction_count + 1;

        end

    endtask


    // ========================================================
    // Execute PUSH and update reference model
    // ========================================================

    task automatic execute_push(

        input logic [15:0] value

    );

        begin

            wait_instruction(OP_PUSH, 12);

            ref_stack[ref_sp] = value;

            ref_sp = ref_sp + 1;
            ref_pc = ref_pc + 16'd3;

            verify_state();

        end

    endtask


    // ========================================================
    // Execute POPNULL and update reference model
    // ========================================================

    task automatic execute_pop;

        begin

            wait_instruction(OP_POPNULL, 7);

            ref_sp = ref_sp - 1;
            ref_pc = ref_pc + 16'd1;

            verify_state();

        end

    endtask


    // ========================================================
    // Establish nonzero FLAGS with an empty stack.
    //
    // PUSH 0
    // PUSH 1
    // CMPS
    // POPNULL
    // POPNULL
    //
    // Final state:
    // PC    = 0009
    // SP    = 0
    // FLAGS = 06
    // ========================================================

    task automatic establish_flags;

        begin

            execute_push(16'h0000);
            execute_push(16'h0001);

            wait_instruction(OP_CMPS, 7);

            ref_pc = ref_pc + 16'd1;
            ref_flags = 8'h06;

            verify_state();

            execute_pop();
            execute_pop();

            verify(sp == 0, "Setup stack empty");
            verify(flags == 8'h06, "Setup FLAGS nonzero");

        end

    endtask


    // ========================================================
    // Main test sequence
    // ========================================================

    initial begin

        if (TEST_CASE < 0 || TEST_CASE > 8)
            $fatal(1, "Invalid TEST_CASE");

        if ($test$plusargs("vcd")) begin

            $dumpfile(
                $sformatf(
                    "build/alu_stack_%0d.vcd",
                    TEST_CASE
                )
            );

            $dumpvars(0, alu_stack_limits);

        end


        // ----------------------------------------------------
        // Select opcode and initial stack depth.
        // ----------------------------------------------------

        case (TEST_CASE)

            0, 1, 6: test_opcode = OP_ADDS;

            2, 3, 7: test_opcode = OP_SUBS;

            4, 5, 8: test_opcode = OP_CMPS;

            default:
                $fatal(1, "Invalid opcode selection");

        endcase

        if (TEST_CASE >= 6)
            initial_depth = MAX_STACK;
        else
            initial_depth = TEST_CASE % 2;


        $display("");
        $display("========================================");
        $display("EX716 ALU STACK BOUNDARY TEST");
        $display("========================================");
        $display("Test case     : %0d", TEST_CASE);
        $display("Opcode        : %02h", test_opcode);
        $display("Initial depth : %0d", initial_depth);
        $display("Even image    : %s", INIT_EVEN);
        $display("Odd image     : %s", INIT_ODD);


        // ----------------------------------------------------
        // Initialize CPU and establish FLAGS.
        // ----------------------------------------------------

        reset_cpu();

        establish_flags();


        // ----------------------------------------------------
        // Fill the stack to the required depth.
        // ----------------------------------------------------

        for (index = 0;
             index < initial_depth;
             index = index + 1) begin

            execute_push(stack_value(index));

        end

        $display("");
        $display(
            "Before operation: SP=%0d TOS=%04h SFT=%04h FLAGS=%02h",
            sp, tos, sft, flags
        );


        // ----------------------------------------------------
        // Save state and transaction counts.
        // ----------------------------------------------------

        saved_tos   = tos;
        saved_sft   = sft;
        saved_sp    = sp;
        saved_flags = flags;

        saved_stack_writes = stack_write_count;
        saved_flags_writes = flags_write_count;

        saved_read8   = read8_count;
        saved_read16  = read16_count;
        saved_write16 = write16_count;


        // ====================================================
        // UNDERFLOW TESTS
        // ====================================================

        if (initial_depth < 2) begin

            $display("Expecting stack underflow");

            start_cycle = cycle_count;

            tick();

            while (!fault &&
                   ((cycle_count - start_cycle) < 100)) begin

                verify(!instr_done,
                    "Faulting instruction not completed");

                tick();

            end

            verify(fault, "CPU entered fault state");

            if (!fault)
                $fatal(1, "Expected underflow did not occur");

            verify(!instr_done,
                "No instruction completion");

            verify(fault_code == FAULT_UNDERFLOW,
                "Correct underflow fault code");

            verify(ir == test_opcode,
                "Faulting opcode retained");

            verify(
                (cycle_count - start_cycle) == 6,
                "Underflow detected in six clocks"
            );

            // Opcode fetch advances PC, even though
            // execution subsequently fails.

            ref_pc = ref_pc + 16'd1;

            verify_state();

            verify(tos == saved_tos, "TOS preserved");
            verify(sft == saved_sft, "SFT preserved");
            verify(sp == saved_sp, "SP preserved");
            verify(flags == saved_flags, "FLAGS preserved");

            verify(
                stack_write_count == saved_stack_writes,
                "No stack write during fault"
            );

            verify(
                flags_write_count == saved_flags_writes,
                "No FLAGS write during fault"
            );

            verify(read8_count == saved_read8 + 1,
                "Only opcode fetched");

            verify(read16_count == saved_read16,
                "No operand fetch");

            verify(write16_count == saved_write16,
                "No memory write");


            // ------------------------------------------------
            // Verify the CPU remains halted.
            // ------------------------------------------------

            repeat (8) begin

                tick();

                verify(fault, "Fault remains asserted");

                verify(fault_code == FAULT_UNDERFLOW,
                    "Fault code remains stable");

                verify(!instr_done,
                    "CPU remains halted");

                verify(!mem_req,
                    "No memory request while halted");

                verify(!cpu.stack_en,
                    "No stack write while halted");

                verify(!cpu.flags_load,
                    "No FLAGS write while halted");

                verify_state();

            end

            verify(
                stack_write_count == saved_stack_writes,
                "No stack writes while halted"
            );

            verify(
                flags_write_count == saved_flags_writes,
                "No FLAGS writes while halted"
            );

            $display("Underflow and halt checks complete");

        end else begin

            // ================================================
            // FULL-STACK TESTS
            // ================================================

            $display("Expecting successful arithmetic");

            verify(stack_full, "Stack initially full");

            verify(tos == 16'h0F30,
                "Full stack TOS");

            verify(sft == 16'h0E2F,
                "Full stack SFT");


            // Expected values are explicit constants.
            // We do not duplicate the ALU implementation.

            case (test_opcode)

                OP_ADDS: begin

                    expected_result = 16'h1D5F;
                    expected_flags  = 8'h00;

                end

                OP_SUBS,
                OP_CMPS: begin

                    expected_result = 16'hFEFF;
                    expected_flags  = 8'h06;

                end

                default:
                    $fatal(1, "Unexpected arithmetic opcode");

            endcase


            wait_instruction(test_opcode, 7);

            ref_pc = ref_pc + 16'd1;
            ref_flags = expected_flags;

            if (test_opcode != OP_CMPS) begin

                // Remove the old TOS.
                //
                // Replace the old SFT with the result.

                ref_sp = ref_sp - 1;

                ref_stack[ref_sp-1] = expected_result;

                verify(
                    stack_write_count ==
                        saved_stack_writes + 1,
                    "Exactly one stack reduction"
                );

            end else begin

                verify(
                    stack_write_count == saved_stack_writes,
                    "CMPS does not write stack"
                );

            end

            verify(
                flags_write_count == saved_flags_writes + 1,
                "Exactly one FLAGS write"
            );

            verify_state();

            verify(read8_count == saved_read8 + 1,
                "Only opcode fetched");

            verify(read16_count == saved_read16,
                "No operand fetch");

            verify(write16_count == saved_write16,
                "No memory write");

            $display(
                "After operation : SP=%0d TOS=%04h SFT=%04h FLAGS=%02h",
                sp, tos, sft, flags
            );


            // ------------------------------------------------
            // Drain the complete stack.
            //
            // Each POP exposes the next backing-memory
            // entry, which is checked against ref_stack.
            // ------------------------------------------------

            $display("Draining and verifying entire stack");

            while (ref_sp > 0) begin

                execute_pop();

            end

            verify(stack_empty, "Final stack empty");
            verify(sp == 0, "Final SP zero");
            verify(flags == expected_flags,
                "POPNULL preserves FLAGS");

            $display("Complete stack drain verified");

        end


        // ----------------------------------------------------
        // Report results before resetting.
        // ----------------------------------------------------

        $display("");
        $display("Final PC      : %04h", pc);
        $display("Instructions  : %0d", instruction_count);
        $display("Clock cycles  : %0d", cycle_count);
        $display("READ8         : %0d", read8_count);
        $display("READ16        : %0d", read16_count);
        $display("WRITE16       : %0d", write16_count);

        verify(write16_count == 0, "No external memory writes");


        // ----------------------------------------------------
        // Verify reset recovery.
        // ----------------------------------------------------

        reset_cpu();

        execute_push(16'h0000);

        verify(!fault, "Successful execution after reset");


        // ----------------------------------------------------
        // Final report
        // ----------------------------------------------------

        $display("----------------------------------------");
        $display("Passed        : %0d", passed);
        $display("Failed        : %0d", failed);
        $display("========================================");

        if (failed != 0)
            $fatal(1, "ALU stack boundary test failed");

        $finish;

    end


    // ========================================================
    // Simulation watchdog
    // ========================================================

    initial begin

        #200000;

        $fatal(1, "Simulation watchdog timeout");

    end

endmodule
