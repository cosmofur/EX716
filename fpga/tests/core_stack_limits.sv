`timescale 1ns/1ps
`include "ex716_opcodes.svh"

// ============================================================
// EX716 Integrated CPU Stack Boundary Regression
//
// TEST_CASE:
//
//     0 = PUSH overflow
//     1 = DUP overflow
//     2 = Full stack drain followed by DUP underflow
//
// Each program is assembled using the EX716 assembler.
//
// No CPU internal state is modified by the testbench.
// All stack modifications occur through actual instructions.
// ============================================================

module core_stack_limits #(

    // A parameter is a constant selected during elaboration.
    // It cannot change while the simulation is running.

    parameter integer TEST_CASE = 0

);

    localparam integer STACK_CAPACITY = 253;

    // --------------------------------------------------------
    // Select BRAM initialization files.
    //
    // These conditional expressions are evaluated using the
    // constant TEST_CASE parameter.
    //
    // They do not create runtime hardware multiplexers.
    // --------------------------------------------------------

    localparam INIT_EVEN =
        (TEST_CASE == 0) ? "build/stack_push_overflow_even.hex" :
        (TEST_CASE == 1) ? "build/stack_dup_overflow_even.hex" :
                          "build/stack_drain_even.hex";

    localparam INIT_ODD =
        (TEST_CASE == 0) ? "build/stack_push_overflow_odd.hex" :
        (TEST_CASE == 1) ? "build/stack_dup_overflow_odd.hex" :
                          "build/stack_drain_odd.hex";


    // --------------------------------------------------------
    // Clock and reset
    // --------------------------------------------------------

    logic clk;
    logic reset;

    initial clk = 1'b0;

    always #5 clk = ~clk;


    // --------------------------------------------------------
    // Memory interface
    // --------------------------------------------------------

    logic        mem_req;
    logic [1:0]  mem_op;
    logic [23:0] mem_addr;
    logic [15:0] mem_din;

    logic [15:0] mem_dout;
    logic        mem_ready;
    logic        mem_error;


    // --------------------------------------------------------
    // CPU diagnostic interface
    // --------------------------------------------------------

    logic       instr_done;
    logic       fault;
    logic [3:0] fault_code;


    // --------------------------------------------------------
    // Architectural state
    // --------------------------------------------------------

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


    // --------------------------------------------------------
    // Testbench counters
    // --------------------------------------------------------

    integer passed;
    integer failed;
    integer cycle_count;
    integer instruction_count;

    integer read8_count;
    integer read16_count;
    integer write16_count;


    // --------------------------------------------------------
    // Independent reference stack.
    //
    // Unlike the hardware implementation, this is simply
    // an array of 253 words and an integer stack pointer.
    //
    // Keeping the reference model structurally different
    // from the RTL helps detect implementation errors.
    //
    // ref_stack[0] is the bottom of the stack.
    //
    // ref_sp is the number of valid entries.
    // --------------------------------------------------------

    logic [15:0] ref_stack [0:STACK_CAPACITY-1];

    integer ref_sp;

    logic [15:0] ref_pc;


    // ========================================================
    // CPU under test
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
    // Memory subsystem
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
    // Generate expected stack values.
    //
    // Equivalent Python expression:
    //
    // (0x1234 + index * 0x0101) & 0xFFFF
    //
    // Assignment to the 16-bit function result automatically
    // truncates the result to 16 bits.
    // ========================================================

    function automatic logic [15:0] stack_value(

        input integer index

    );

        stack_value = 16'h1234 + index * 16'h0101;

    endfunction


    // ========================================================
    // Test assertion
    //
    // Successful checks are counted but not individually
    // displayed, since this regression performs thousands
    // of checks.
    // ========================================================

    task automatic verify(

        input logic condition,
        input string description

    );

        if (condition === 1'b1) begin

            passed = passed + 1;

        end else begin

            failed = failed + 1;

            $display(
                "FAIL: %s PC=%04h SP=%0d cycle=%0d",
                description, pc, sp, cycle_count
            );

        end

    endtask


    // ========================================================
    // Advance one clock cycle.
    // ========================================================

    task automatic tick;

        @(posedge clk);

        #1;

        cycle_count = cycle_count + 1;

    endtask


    // ========================================================
    // Memory transaction monitor
    // ========================================================

    always @(posedge clk) begin

        if (reset) begin

            read8_count   = 0;
            read16_count  = 0;
            write16_count = 0;

        end else if (mem_req && mem_ready) begin

            case (mem_op)

                2'b00: read8_count   = read8_count + 1;
                2'b01: read16_count  = read16_count + 1;
                2'b10: write16_count = write16_count + 1;

                default:

                    verify(1'b0, "Invalid memory operation");

            endcase

            verify(!mem_error, "Successful memory response");

        end

    end


    // ========================================================
    // Check hardware stack control signals.
    //
    // These signals are combinational, so inspect them
    // at the clock edge where an operation is performed.
    //
    // Checking only after instr_done could miss a temporary
    // error signal that disappeared after the clock edge.
    // ========================================================

    always @(posedge clk) begin

        if (!reset && cpu.stack_en) begin

            verify(!cpu.stack_overflow,
                   "Unexpected hardware overflow");

            verify(!cpu.stack_underflow,
                   "Unexpected hardware underflow");

            verify(!cpu.stack_index_error,
                   "Unexpected hardware index error");

            verify(!cpu.stack_operation_error,
                   "Unexpected hardware operation error");

        end

    end


    // ========================================================
    // Compare CPU architectural state with reference model.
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

            verify(pc == ref_pc, "Program counter");

            verify(sp == ref_sp, "Stack pointer");

            verify(tos == expected_tos, "TOS");

            verify(sft == expected_sft, "SFT");

            verify(stack_empty == (ref_sp == 0),
                   "Stack empty status");

            verify(stack_full ==
                   (ref_sp == STACK_CAPACITY),
                   "Stack full status");

            verify(cs == 8'h00, "CS unchanged");
            verify(ds == 8'h00, "DS unchanged");
            verify(es == 8'h00, "ES unchanged");

            verify(flags == 8'h00, "FLAGS unchanged");

        end

    endtask


    // ========================================================
    // Reset CPU and reference model.
    // ========================================================

    task automatic reset_cpu;

        begin

            @(negedge clk);

            reset = 1'b1;

            repeat (3) tick();

            cycle_count       = 0;
            instruction_count = 0;

            ref_sp = 0;
            ref_pc = 16'h0000;

            verify_state();

            verify(ir == 8'h00, "Reset IR");

            verify(!fault, "Reset fault clear");

            verify(fault_code == 4'h0,
                   "Reset fault code");

            verify(!instr_done, "Reset instruction done");

            verify(!mem_req, "Reset memory request");

            verify(!mem_ready, "Reset memory ready");

            @(negedge clk);

            reset = 1'b0;

            #1;

        end

    endtask


    // ========================================================
    // Wait for a successful instruction.
    //
    // Advance at least one clock to avoid observing the
    // instr_done pulse from the previous instruction.
    // ========================================================

    task automatic wait_instruction(

        input logic [7:0] expected_opcode,
        input integer expected_cycles

    );

        integer elapsed;

        begin

            elapsed = 0;

            do begin

                tick();

                elapsed = elapsed + 1;

            end while (

                !instr_done &&
                !fault &&
                elapsed < 100

            );

            if (fault || !instr_done) begin

                $fatal(
                    1,
                    "Unexpected fault or timeout PC=%04h SP=%0d",
                    pc, sp
                );

            end

            instruction_count = instruction_count + 1;

            verify(ir == expected_opcode,
                   "Executed opcode");

            verify(elapsed == expected_cycles,
                   "Instruction cycle count");

            verify(!fault, "No CPU fault");

            verify(fault_code == 4'h0,
                   "Fault code clear");

        end

    endtask


    // ========================================================
    // Execute PUSH and update reference model.
    // ========================================================

    task automatic execute_push(

        input logic [15:0] value

    );

        begin

            wait_instruction(`OP_PUSH, 12);

            // Reference implementation of PUSH.

            ref_stack[ref_sp] = value;

            ref_sp = ref_sp + 1;

            ref_pc = ref_pc + 16'd3;

            verify_state();

        end

    endtask


    // ========================================================
    // Execute POPNULL and update reference model.
    // ========================================================

    task automatic execute_pop;

        begin

            wait_instruction(`OP_POPNULL, 7);

            // Reference implementation of POPNULL.

            ref_sp = ref_sp - 1;

            ref_pc = ref_pc + 16'd1;

            verify_state();

        end

    endtask


    // ========================================================
    // Execute an instruction expected to fault.
    //
    // The instruction opcode is fetched, advancing PC.
    //
    // The reference stack is deliberately not modified.
    // ========================================================

    task automatic expect_fault(

        input logic [7:0] expected_opcode,
        input logic [3:0] expected_fault

    );

        integer elapsed;

        integer previous_read8;
        integer previous_read16;
        integer previous_write16;

        begin

            elapsed = 0;

            previous_read8   = read8_count;
            previous_read16  = read16_count;
            previous_write16 = write16_count;

            do begin

                tick();

                elapsed = elapsed + 1;

                verify(!instr_done,
                       "Faulting instruction not completed");

            end while (!fault && elapsed < 100);

            verify(fault, "Expected CPU fault");

            verify(fault_code == expected_fault,
                   "Expected fault code");

            verify(ir == expected_opcode,
                   "Faulting opcode");

            verify(elapsed == 6,
                   "Fault detection clocks");

            // Only the opcode fetch should have occurred.

            ref_pc = ref_pc + 16'd1;

            verify_state();

            verify(read8_count == previous_read8 + 1,
                   "Fault opcode fetched");

            verify(read16_count == previous_read16,
                   "No operand fetch during fault");

            verify(write16_count == previous_write16,
                   "No memory write during fault");

            verify(!mem_req,
                   "Memory request inactive after fault");

            $display(
                "Expected fault: code=%0d IR=%02h PC=%04h SP=%0d",
                fault_code, ir, pc, sp
            );

        end

    endtask


    // ========================================================
    // Main regression sequence
    // ========================================================

    initial begin

        passed = 0;
        failed = 0;

        cycle_count = 0;

        reset = 1'b1;

        if (TEST_CASE < 0 || TEST_CASE > 2)
            $fatal(1, "Invalid TEST_CASE");


        // Optional waveform generation.

        if ($test$plusargs("vcd")) begin

            $dumpfile(
                $sformatf(
                    "build/core_stack_limits_%0d.vcd",
                    TEST_CASE
                )
            );

            $dumpvars(0, core_stack_limits);

        end


        $display("");
        $display("====================================");
        $display("EX716 STACK BOUNDARY REGRESSION");
        $display("====================================");
        $display("TEST_CASE: %0d", TEST_CASE);
        $display("Even bank: %s", INIT_EVEN);
        $display("Odd bank : %s", INIT_ODD);


        // ----------------------------------------------------
        // Reset
        // ----------------------------------------------------

        reset_cpu();


        // ----------------------------------------------------
        // Fill all 253 stack entries.
        //
        // The for loop is simulation software, not RTL.
        // ----------------------------------------------------

        $display("Filling hardware stack...");

        for (integer i = 0; i < STACK_CAPACITY; i++) begin

            execute_push(stack_value(i));

            if (((i+1) % 32) == 0 ||
                (i+1) == STACK_CAPACITY) begin

                $display(
                    "PUSH progress: SP=%0d TOS=%04h SFT=%04h",
                    sp, tos, sft
                );

            end

        end


        // ----------------------------------------------------
        // Verify full stack state.
        // ----------------------------------------------------

        verify(sp == 8'hFD, "Maximum stack depth");

        verify(tos == 16'h0F30, "Full stack TOS");

        verify(sft == 16'h0E2F, "Full stack SFT");

        verify(pc == 16'h02F7, "Full stack PC");

        verify(stack_full, "Stack full asserted");

        verify(!stack_empty, "Stack not empty");

        verify(cycle_count == 3036,
               "Full stack execution clocks");

        verify(instruction_count == 253,
               "253 completed PUSH instructions");

        verify(read8_count == 253,
               "253 opcode fetches");

        verify(read16_count == 253,
               "253 immediate operand fetches");

        verify(write16_count == 0,
               "No memory writes");


        // ----------------------------------------------------
        // Select test-specific execution sequence.
        // ----------------------------------------------------

        case (TEST_CASE)

            // ------------------------------------------------
            // Test 0: PUSH overflow
            // ------------------------------------------------

            0: begin

                $display("Testing PUSH overflow...");

                expect_fault(`OP_PUSH, 4'h3);

            end


            // ------------------------------------------------
            // Test 1: DUP overflow
            // ------------------------------------------------

            1: begin

                $display("Testing DUP overflow...");

                expect_fault(`OP_DUP, 4'h3);

            end


            // ------------------------------------------------
            // Test 2: Drain stack, then DUP underflow.
            //
            // Every backing RAM word must eventually be
            // promoted through SFT and TOS.
            // ------------------------------------------------

            2: begin

                $display("Draining hardware stack...");

                for (
                    integer i = STACK_CAPACITY;
                    i > 0;
                    i--
                ) begin

                    execute_pop();

                    if ((sp % 32) == 0) begin

                        $display(
                            "POP progress: SP=%0d TOS=%04h SFT=%04h",
                            sp, tos, sft
                        );

                    end

                end

                verify(stack_empty, "Stack completely drained");

                verify(!stack_full, "Stack no longer full");

                verify(sp == 8'h00, "Empty stack pointer");

                verify(pc == 16'h03F4, "PC after draining");

                verify(instruction_count == 506,
                       "506 completed instructions");

                verify(cycle_count == 4807,
                       "Fill and drain execution clocks");

                $display("Testing DUP underflow...");

                expect_fault(`OP_DUP, 4'h2);

            end

        endcase


        // ----------------------------------------------------
        // Verify final execution totals.
        // ----------------------------------------------------

        if (TEST_CASE == 2) begin

            verify(cycle_count == 4813,
                   "Drain test total clocks");

            verify(read8_count == 507,
                   "Drain test opcode count");

            verify(instruction_count == 506,
                   "Drain test completed instructions");

            verify(pc == 16'h03F5,
                   "Drain test final PC");

        end else begin

            verify(cycle_count == 3042,
                   "Overflow test total clocks");

            verify(read8_count == 254,
                   "Overflow test opcode count");

            verify(instruction_count == 253,
                   "Overflow test completed instructions");

            verify(pc == 16'h02F8,
                   "Overflow test final PC");

        end

        verify(read16_count == 253,
               "Final operand fetch count");

        verify(write16_count == 0,
               "Final memory write count");


        // ----------------------------------------------------
        // Fault stability
        // ----------------------------------------------------

        repeat (8) begin

            tick();

            verify(fault, "Persistent fault state");

            verify(
                fault_code == ((TEST_CASE == 2) ? 4'h2 : 4'h3),
                "Persistent fault code"
            );

            verify(!instr_done,
                   "No instruction completion while halted");

            verify(!mem_req,
                   "No memory request while halted");

            verify(!cpu.stack_en,
                   "No stack operation while halted");

            verify_state();

        end


        // ----------------------------------------------------
        // Reset recovery.
        //
        // All three programs begin with the same PUSH.
        // ----------------------------------------------------

        $display("Testing reset recovery...");

        reset_cpu();

        execute_push(stack_value(0));


        // ----------------------------------------------------
        // Final regression report
        // ----------------------------------------------------

        $display("");
        $display("====================================");
        $display("STACK LIMITS REGRESSION RESULTS");
        $display("====================================");
        $display("Test   : %0d", TEST_CASE);
        $display("Passed : %0d", passed);
        $display("Failed : %0d", failed);
        $display("Total  : %0d", passed + failed);
        $display("====================================");

        if (failed != 0)
            $fatal(1, "STACK LIMITS REGRESSION FAILED");

        $display("ALL STACK LIMITS TESTS PASSED");

        $finish;

    end


    // --------------------------------------------------------
    // Global watchdog.
    //
    // 200,000 ns = 20,000 simulation clock cycles.
    // --------------------------------------------------------

    initial begin

        #200000;

        $fatal(1, "Stack limits regression timeout");

    end

endmodule

