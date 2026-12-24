`timescale 1ns/1ps
`include "ex716_opcodes.svh"

// ============================================================
// EX716 Integrated CPU Regression
//
// Executes an actual program assembled by cpu24.py.
//
// The CPU and memory subsystem are connected through their
// normal external interfaces.
//
// No instruction or operand values are injected directly
// into the CPU.
//
// Program:
//
// Address  Instruction
// 0000     NOP
// 0001     PUSH 0x1234
// 0004     PUSH 0x5678
// 0007     DUP
// 0008     POPNULL
// 0009     POPNULL
// 000A     POPNULL
// 000B     POPNULL       (deliberate underflow)
//
// ============================================================

module core_base;

    // --------------------------------------------------------
    // Clock and reset
    // --------------------------------------------------------

    logic clk;
    logic reset;

    initial clk = 1'b0;

    // Toggle every 5 ns, producing a 100 MHz simulation clock.
    // This does not establish the actual FPGA operating speed.

    always #5 clk = ~clk;


    // --------------------------------------------------------
    // CPU memory interface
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
    //
    // These are simulation variables, not CPU hardware.
    // --------------------------------------------------------

    integer passed;
    integer failed;
    integer cycle_count;

    integer read8_count;
    integer read16_count;
    integer write16_count;

    integer instruction_count;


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
    //
    // Initialize segment zero using the assembled program.
    // ========================================================

    memory_bus #(

        .INIT_EVEN("build/core_base_even.hex"),
        .INIT_ODD ("build/core_base_odd.hex")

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
    // Test assertion task
    //
    // A task is similar to a procedure in C.
    //
    // The string argument contains the description of the
    // condition being tested.
    //
    // === is case equality. Unlike ordinary ==, it allows
    // us to explicitly detect unknown X and high impedance Z
    // values rather than accidentally accepting them.
    // ========================================================

    task automatic verify(

        input logic condition,
        input string description

    );

        begin

            if (condition === 1'b1) begin

                passed = passed + 1;

                $display("PASS: %s", description);

            end else begin

                failed = failed + 1;

                $display("FAIL: %s", description);

            end

        end

    endtask


    // ========================================================
    // Advance simulation by one clock cycle.
    //
    // The #1 delay allows nonblocking register assignments
    // and combinational logic to settle before inspection.
    // ========================================================

    task automatic tick;

        begin

            @(posedge clk);

            #1;

            cycle_count = cycle_count + 1;

        end

    endtask


    // ========================================================
    // Memory transaction monitor
    //
    // A completed transaction is counted at the rising
    // clock edge where both mem_req and mem_ready are high.
    //
    // The controller consumes the response at this edge.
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

                default: begin

                    $display("Unexpected memory operation");

                    failed = failed + 1;

                end

            endcase

        end

    end


    // ========================================================
    // Reset CPU and memory controller.
    //
    // BRAM program contents are not modified by reset.
    // ========================================================

    task automatic reset_cpu;

        begin

            @(negedge clk);

            reset = 1'b1;

            repeat (3) tick();

            cycle_count       = 0;
            instruction_count = 0;

            verify(pc == 16'h0000, "Reset PC");
            verify(cs == 8'h00,    "Reset CS");
            verify(ds == 8'h00,    "Reset DS");
            verify(es == 8'h00,    "Reset ES");
            verify(ir == 8'h00,    "Reset IR");
            verify(flags == 8'h00, "Reset FLAGS");

            verify(sp == 8'h00,    "Reset SP");
            verify(tos == 16'h0,   "Reset TOS");
            verify(sft == 16'h0,   "Reset SFT");

            verify(stack_empty,    "Reset stack empty");
            verify(!stack_full,    "Reset stack not full");

            verify(!fault,         "Reset fault clear");
            verify(fault_code == 4'h0,
                   "Reset fault code");

            verify(!instr_done,    "Reset instruction done");
            verify(!mem_req,       "Reset memory request");
            verify(!mem_ready,     "Reset memory ready");

            @(negedge clk);

            reset = 1'b0;

            #1;

        end

    endtask


    // ========================================================
    // Execute and verify one instruction.
    //
    // expected_cycles is the number of clocks required by
    // this instruction, not the cumulative clock count.
    //
    // The while loop is testbench software. It does not
    // describe a synthesizable hardware loop.
    //
    // The 100-cycle limit prevents a stalled CPU from
    // hanging the regression indefinitely.
    // ========================================================

    task automatic execute_instruction(

        input string       name,
        input logic [7:0]  expected_ir,
        input logic [15:0] expected_pc,
        input logic [7:0]  expected_sp,
        input logic [15:0] expected_tos,
        input logic [15:0] expected_sft,
        input integer      expected_cycles

    );

        integer elapsed;

        begin

            elapsed = 0;

            $display("");
            $display("====================================");
            $display("Executing %s", name);
            $display("====================================");

            // Always advance at least one clock.
            //
            // instr_done may still be high from the
            // preceding instruction when this task starts.

            tick();

            elapsed = elapsed + 1;

            while (!instr_done && !fault && elapsed < 100) begin

                tick();

                elapsed = elapsed + 1;

            end

            verify(instr_done,
                   "Instruction completed");

            verify(!fault,
                   "No CPU fault");

            if (fault || !instr_done) begin

                $fatal(1, "Unexpected execution failure");

            end

            instruction_count = instruction_count + 1;

            $display(
                "IR=%02h PC=%04h SP=%0d TOS=%04h SFT=%04h",
                ir, pc, sp, tos, sft
            );

            $display(
                "Instruction clocks=%0d Total clocks=%0d",
                elapsed, cycle_count
            );

            verify(ir == expected_ir, "Instruction register");
            verify(pc == expected_pc, "Program counter");
            verify(sp == expected_sp, "Stack depth");

            verify(tos == expected_tos, "Top of stack");
            verify(sft == expected_sft, "Second from top");

            verify(elapsed == expected_cycles,
                   "Instruction cycle count");

            verify(stack_empty == (expected_sp == 0),
                   "Stack empty status");

            verify(stack_full == (expected_sp == 253),
                   "Stack full status");

            // None of our current instructions modify
            // segment registers or arithmetic flags.

            verify(cs == 8'h00,    "CS unchanged");
            verify(ds == 8'h00,    "DS unchanged");
            verify(es == 8'h00,    "ES unchanged");
            verify(flags == 8'h00, "FLAGS unchanged");

            verify(!cpu.stack_overflow,
                   "No hardware stack overflow");

            verify(!cpu.stack_underflow,
                   "No hardware stack underflow");

            verify(!cpu.stack_operation_error,
                   "No hardware stack operation error");

        end

    endtask


    // ========================================================
    // Main regression sequence
    // ========================================================

    initial begin

        passed = 0;
        failed = 0;

        reset = 1'b1;

        // Optional waveform generation:
        //
        //     vvp build/core_base +vcd

        if ($test$plusargs("vcd")) begin

            $dumpfile("build/core_base.vcd");
            $dumpvars(0, core_base);

        end


        // ----------------------------------------------------
        // Test 1: Initial reset
        // ----------------------------------------------------

        reset_cpu();


        // ----------------------------------------------------
        // Test 2: Execute assembled program
        //
        // Invalid TOS and SFT outputs are expected to be
        // zero because hwstack masks unused stack registers.
        // ----------------------------------------------------

        execute_instruction(
            "NOP",
            `OP_NOP,
            16'h0001,
            8'd0,
            16'h0000,
            16'h0000,
            7
        );

        execute_instruction(
            "PUSH 0x1234",
            `OP_PUSH,
            16'h0004,
            8'd1,
            16'h1234,
            16'h0000,
            12
        );

        execute_instruction(
            "PUSH 0x5678",
            `OP_PUSH,
            16'h0007,
            8'd2,
            16'h5678,
            16'h1234,
            12
        );

        execute_instruction(
            "DUP",
            `OP_DUP,
            16'h0008,
            8'd3,
            16'h5678,
            16'h5678,
            7
        );

        execute_instruction(
            "POPNULL",
            `OP_POPNULL,
            16'h0009,
            8'd2,
            16'h5678,
            16'h1234,
            7
        );

        execute_instruction(
            "POPNULL",
            `OP_POPNULL,
            16'h000A,
            8'd1,
            16'h1234,
            16'h0000,
            7
        );

        execute_instruction(
            "POPNULL",
            `OP_POPNULL,
            16'h000B,
            8'd0,
            16'h0000,
            16'h0000,
            7
        );


        // ----------------------------------------------------
        // Test 3: Program execution totals
        // ----------------------------------------------------

        verify(instruction_count == 7,
               "Seven completed instructions");

        verify(cycle_count == 59,
               "Total execution clocks");

        verify(read8_count == 7,
               "Seven opcode fetches");

        verify(read16_count == 2,
               "Two immediate operand fetches");

        verify(write16_count == 0,
               "No memory writes");


        // ----------------------------------------------------
        // Test 4: Deliberate stack underflow
        // ----------------------------------------------------

        $display("");
        $display("====================================");
        $display("Testing stack underflow");
        $display("====================================");

        begin : underflow_test

            integer elapsed;

            elapsed = 0;

            tick();

            elapsed = elapsed + 1;

            while (!fault && elapsed < 100) begin

                tick();

                elapsed = elapsed + 1;

            end

            verify(fault,
                   "CPU entered fault state");

            verify(fault_code == 4'h2,
                   "Stack underflow fault code");

            verify(!instr_done,
                   "Faulting instruction not completed");

            verify(ir == `OP_POPNULL,
                   "Faulting opcode");

            verify(pc == 16'h000C,
                   "PC after faulting opcode fetch");

            verify(sp == 8'h00,
                   "Stack depth unchanged");

            verify(tos == 16'h0000,
                   "TOS unchanged");

            verify(sft == 16'h0000,
                   "SFT unchanged");

            verify(stack_empty,
                   "Stack remains empty");

            verify(elapsed == 6,
                   "Underflow detection clocks");

            verify(cycle_count == 65,
                   "Total clocks including fault");

            verify(read8_count == 8,
                   "Eight opcode fetches");

            verify(read16_count == 2,
                   "Operand fetch count unchanged");

            verify(write16_count == 0,
                   "No memory writes during fault");

            verify(!mem_req,
                   "Memory request inactive");

        end


        // ----------------------------------------------------
        // Test 5: Fault state remains stable
        // ----------------------------------------------------

        repeat (8) begin

            tick();

            verify(fault,
                   "Fault remains asserted");

            verify(fault_code == 4'h2,
                   "Fault code remains stable");

            verify(!instr_done,
                   "No instruction completion while halted");

            verify(!mem_req,
                   "No memory request while halted");

            verify(pc == 16'h000C,
                   "PC remains stable");

            verify(sp == 8'h00,
                   "Stack remains stable");

        end


        // ----------------------------------------------------
        // Test 6: Reset recovery
        //
        // Verify that reset clears the fault and that the
        // original BRAM program can execute again.
        // ----------------------------------------------------

        reset_cpu();

        execute_instruction(
            "NOP after reset",
            `OP_NOP,
            16'h0001,
            8'd0,
            16'h0000,
            16'h0000,
            7
        );

        execute_instruction(
            "PUSH after reset",
            `OP_PUSH,
            16'h0004,
            8'd1,
            16'h1234,
            16'h0000,
            12
        );


        // ----------------------------------------------------
        // Final regression results
        // ----------------------------------------------------

        $display("");
        $display("====================================");
        $display("CORE REGRESSION RESULTS");
        $display("====================================");
        $display("Passed : %0d", passed);
        $display("Failed : %0d", failed);
        $display("Total  : %0d", passed + failed);
        $display("====================================");

        if (failed != 0) begin

            $fatal(1, "CPU CORE REGRESSION FAILED");

        end else begin

            $display("ALL CPU CORE TESTS PASSED");

        end

        $finish;

    end


    // --------------------------------------------------------
    // Global simulation watchdog
    // --------------------------------------------------------

    initial begin

        #100000;

        $fatal(1, "CPU core regression timeout");

    end

endmodule
