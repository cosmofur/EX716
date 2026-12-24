`timescale 1ns/1ps

`include "ex716_opcodes.svh"

// ============================================================
// EX716 CPU Controller Regression Test
//
// Integrated testing of:
//
//     cpu_control
//     cpu_regs
//     memory_bus
//     bram64k
//
// Program image:
//
//     00:0000    00    NOP
//     00:0001    00    NOP
//     00:0002    00    NOP
//     00:0003    00    NOP
//     00:0004    FF    Undefined opcode
//
// Optional waveform generation:
//
//     vvp build/control_base +vcd
// ============================================================

module control_base;

    // --------------------------------------------------------
    // Expected controller state encodings.
    //
    // These are independent testbench constants.
    // They allow us to verify the implementation against
    // its expected behavior.
    // --------------------------------------------------------

    localparam logic [3:0] FETCH_REQUEST = 4'h0;
    localparam logic [3:0] FETCH_WAIT    = 4'h1;
    localparam logic [3:0] FETCH_RELEASE = 4'h2;
    localparam logic [3:0] DECODE        = 4'h3;
    localparam logic [3:0] EXEC_NOP      = 4'h4;
    localparam logic [3:0] FAULT_STATE   = 4'hF;

    localparam logic [3:0] FAULT_NONE   = 4'h0;
    localparam logic [3:0] FAULT_OPCODE = 4'h1;
    localparam logic [3:0] FAULT_MEMORY = 4'h4;

    localparam logic [1:0] MEM_READ8 = 2'b00;


    // --------------------------------------------------------
    // Clock and reset
    // --------------------------------------------------------

    logic clk;
    logic reset;


    // --------------------------------------------------------
    // Architectural registers
    // --------------------------------------------------------

    logic [7:0]  ir;
    logic [15:0] pc;
    logic [7:0]  cs;
    logic [7:0]  ds;
    logic [7:0]  es;
    logic [7:0]  flags;
    logic [15:0] temp1;


    // --------------------------------------------------------
    // Register control signals
    // --------------------------------------------------------

    logic       ir_load;
    logic [7:0] ir_din;

    logic pc_inc1;
    logic pc_inc2;


    // --------------------------------------------------------
    // Testbench-only register controls.
    //
    // These allow us to establish architectural conditions
    // that the current instruction subset cannot create.
    //
    // They are not additions to the CPU controller.
    // --------------------------------------------------------

    logic       test_cs_load;
    logic [7:0] test_cs_din;


    // --------------------------------------------------------
    // Memory bus
    // --------------------------------------------------------

    logic        mem_req;
    logic [1:0]  mem_op;
    logic [23:0] mem_addr;
    logic [15:0] mem_din;
    logic [15:0] mem_dout;
    logic        mem_ready;
    logic        mem_error;


    // --------------------------------------------------------
    // Diagnostic outputs
    // --------------------------------------------------------

    logic       instr_done;
    logic       fault;
    logic [3:0] fault_code;


    // --------------------------------------------------------
    // Testbench accounting
    //
    // These integer variables are simulation bookkeeping,
    // not hardware registers in the synthesized CPU.
    // --------------------------------------------------------

    integer passed;
    integer failed;
    integer cycle_count;
    integer instruction_count;
    integer fetch_count;


    // ========================================================
    // CPU controller
    // ========================================================

    cpu_control controller (

        .clk         (clk),
        .reset       (reset),

        .ir          (ir),
        .pc          (pc),
        .cs          (cs),

        .ir_load     (ir_load),
        .ir_din      (ir_din),

        .pc_inc1     (pc_inc1),
        .pc_inc2     (pc_inc2),

        .mem_req     (mem_req),
        .mem_op      (mem_op),
        .mem_addr    (mem_addr),
        .mem_din     (mem_din),

        .mem_dout    (mem_dout),
        .mem_ready   (mem_ready),
        .mem_error   (mem_error),

        .instr_done  (instr_done),
        .fault       (fault),
        .fault_code  (fault_code)

    );


    // ========================================================
    // CPU registers
    // ========================================================

    cpu_regs registers (

        .clk         (clk),
        .reset       (reset),

        .ir_load     (ir_load),
        .ir_din      (ir_din),
        .ir          (ir),

        .pc_load     (1'b0),
        .pc_inc1     (pc_inc1),
        .pc_inc2     (pc_inc2),
        .pc_din      (16'h0000),
        .pc          (pc),

        .cs_load     (test_cs_load),
        .cs_din      (test_cs_din),
        .cs          (cs),

        .ds_load     (1'b0),
        .ds_din      (8'h00),
        .ds          (ds),

        .es_load     (1'b0),
        .es_din      (8'h00),
        .es          (es),

        .flags_load  (1'b0),
        .flags_din   (4'h0),
        .flags       (flags),

        .temp1_load  (1'b0),
        .temp1_din   (16'h0000),
        .temp1       (temp1)

    );


    // ========================================================
    // Memory subsystem
    //
    // Reuse the initialization files from control_visual.
    // ========================================================

    memory_bus #(

        .INIT_EVEN("build/control_visual_even.hex"),
        .INIT_ODD ("build/control_visual_odd.hex")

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
    // Clock generator
    // ========================================================

    initial clk = 1'b0;

    always #5 clk = ~clk;


    // ========================================================
    // Verification task
    //
    // "string" is a SystemVerilog variable-length string type.
    //
    // "automatic" gives each task invocation its own local
    // storage, similar to local variables in a C function.
    //
    // Case equality (===) ensures that an unknown value
    // cannot accidentally be interpreted as a successful
    // test.
    // ========================================================

    task automatic verify (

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
    // Advance one clock cycle.
    //
    // Wait for the rising edge, then allow one nanosecond
    // for nonblocking assignments and combinational logic
    // to settle.
    //
    // Tests performed after tick() examine the newly
    // committed hardware state.
    // ========================================================

    task automatic tick;

        begin

            @(posedge clk);

            #1;

            cycle_count = cycle_count + 1;

        end

    endtask


    // ========================================================
    // Reset the processor.
    //
    // Drive reset on a falling edge to avoid a race with
    // the synchronous register logic.
    //
    // Return with reset still asserted.
    // ========================================================

    task automatic reset_cpu;

        begin

            @(negedge clk);

            reset = 1'b1;

            test_cs_load = 1'b0;
            test_cs_din  = 8'h00;

            repeat (3)
                tick();

            cycle_count = 0;

        end

    endtask


    // ========================================================
    // Release reset.
    // ========================================================

    task automatic release_reset;

        begin

            @(negedge clk);

            reset = 1'b0;

            #1;

        end

    endtask


    // ========================================================
    // Verify architectural reset state.
    // ========================================================

    task automatic verify_reset;

        begin

            verify(pc == 16'h0000,
                   "Reset PC");

            verify(cs == 8'h00,
                   "Reset CS");

            verify(ds == 8'h00,
                   "Reset DS");

            verify(es == 8'h00,
                   "Reset ES");

            verify(ir == 8'h00,
                   "Reset IR");

            verify(flags == 8'h00,
                   "Reset flags");

            verify(temp1 == 16'h0000,
                   "Reset TEMP1");

            verify(!instr_done,
                   "Reset instruction completion");

            verify(!fault,
                   "Reset fault status");

            verify(fault_code == FAULT_NONE,
                   "Reset fault code");

            verify(!mem_req,
                   "Memory request suppressed during reset");

            verify(!mem_ready,
                   "Memory controller reset");

            verify(controller.state_q == FETCH_REQUEST,
                   "Controller reset state");

        end

    endtask


    // ========================================================
    // Verify one complete NOP instruction.
    //
    // This task explicitly follows all seven clock cycles
    // of the current implementation.
    //
    // expected_pc is the PC before fetching the instruction.
    // ========================================================

    task automatic execute_nop (

        input logic [15:0] expected_pc

    );

        integer start_cycle;

        begin

            start_cycle = cycle_count;

            $display("");
            $display("NOP at 00:%04h", expected_pc);

            // ------------------------------------------------
            // Before clock 1:
            //
            // CPU presents its memory request.
            // ------------------------------------------------

            verify(controller.state_q == FETCH_REQUEST,
                   "Initial FETCH_REQUEST state");

            verify(pc == expected_pc,
                   "Initial PC");

            verify(mem_req,
                   "Fetch request asserted");

            verify(mem_op == MEM_READ8,
                   "Fetch uses READ8");

            verify(mem_addr == {8'h00, expected_pc},
                   "Correct fetch address");

            verify(!mem_ready,
                   "No stale memory response");


            // ------------------------------------------------
            // Clock 1:
            //
            // Memory controller captures the request.
            // BRAM access is enabled.
            // ------------------------------------------------

            tick();

            verify(controller.state_q == FETCH_WAIT,
                   "Enter FETCH_WAIT");

            verify(mem_req && !mem_ready,
                   "Request held while waiting");

            verify(mem_addr == {8'h00, expected_pc},
                   "Address stable during wait");

            verify(memory.bram_en,
                   "BRAM access enabled");

            verify(pc == expected_pc,
                   "PC unchanged during wait");

            verify(!instr_done,
                   "No premature instruction completion");


            // ------------------------------------------------
            // Clock 2:
            //
            // BRAM returns data.
            // Combinational register controls become active.
            // ------------------------------------------------

            tick();

            verify(mem_ready && !mem_error,
                   "Successful memory response");

            verify(mem_req,
                   "Request held through response");

            verify(mem_addr == {8'h00, expected_pc},
                   "Address stable through response");

            verify(mem_dout == 16'h0000,
                   "NOP opcode returned");

            verify(ir_load && pc_inc1,
                   "IR load and PC increment requested");

            verify(!pc_inc2,
                   "No two-byte increment");

            verify(pc == expected_pc,
                   "PC not yet incremented");

            verify(!memory.bram_en,
                   "BRAM access completed");


            // ------------------------------------------------
            // Clock 3:
            //
            // CPU registers capture the opcode and new PC.
            // Memory request is released.
            // ------------------------------------------------

            tick();

            verify(controller.state_q == FETCH_RELEASE,
                   "Enter FETCH_RELEASE");

            verify(ir == `OP_NOP,
                   "NOP captured in IR");

            verify(pc == expected_pc + 16'd1,
                   "PC incremented exactly once");

            verify(!mem_req,
                   "Memory request released");

            verify(mem_ready,
                   "Response retained until release edge");

            verify(!ir_load && !pc_inc1,
                   "Register controls deasserted");


            // ------------------------------------------------
            // Clock 4:
            //
            // Memory controller observes released request.
            // ------------------------------------------------

            tick();

            verify(!mem_ready,
                   "Memory response cleared");

            verify(!mem_req,
                   "Request remains released");

            verify(controller.state_q == FETCH_RELEASE,
                   "Release state retained");


            // ------------------------------------------------
            // Clock 5:
            //
            // Instruction decoding.
            // ------------------------------------------------

            tick();

            verify(controller.state_q == DECODE,
                   "Enter DECODE");

            verify(!instr_done,
                   "Instruction not yet complete");


            // ------------------------------------------------
            // Clock 6:
            //
            // NOP execution state.
            // ------------------------------------------------

            tick();

            verify(controller.state_q == EXEC_NOP,
                   "Enter EXEC_NOP");

            verify(!instr_done,
                   "Completion not yet registered");


            // ------------------------------------------------
            // Clock 7:
            //
            // Instruction completes.
            // Next fetch request becomes active.
            // ------------------------------------------------

            tick();

            verify(instr_done,
                   "Instruction completion asserted");

            verify(controller.state_q == FETCH_REQUEST,
                   "Return to FETCH_REQUEST");

            verify(pc == expected_pc + 16'd1,
                   "Final PC correct");

            verify(mem_req,
                   "Next fetch request active");

            verify(!fault,
                   "No execution fault");

            verify(fault_code == FAULT_NONE,
                   "No diagnostic fault code");

            verify(cycle_count - start_cycle == 7,
                   "NOP requires exactly seven clocks");


            // NOP must not modify other registers.

            verify(cs == 8'h00 &&
                   ds == 8'h00 &&
                   es == 8'h00 &&
                   flags == 8'h00 &&
                   temp1 == 16'h0000,
                   "Other registers unchanged");

        end

    endtask


    // ========================================================
    // Wait for a CPU fault.
    //
    // The bounded loop prevents the test from waiting
    // indefinitely if fault handling is broken.
    // ========================================================

    task automatic wait_for_fault;

        integer timeout;

        begin

            timeout = 0;

            while (!fault && timeout < 32) begin

                tick();

                timeout = timeout + 1;

            end

            verify(fault,
                   "CPU entered fault state");

        end

    endtask


    // ========================================================
    // Verify that a fault remains persistent.
    //
    // No further architectural or memory activity should
    // occur until the processor is reset.
    // ========================================================

    task automatic verify_halted (

        input logic [15:0] expected_pc,
        input logic [7:0]  expected_ir,
        input logic [3:0]  expected_fault

    );

        begin

            repeat (8) begin

                tick();

                verify(
                    fault &&
                    fault_code == expected_fault &&
                    controller.state_q == FAULT_STATE &&
                    pc == expected_pc &&
                    ir == expected_ir &&
                    !mem_req &&
                    !instr_done &&
                    !ir_load &&
                    !pc_inc1 &&
                    !pc_inc2 &&
                    !memory.bram_en,
                    "Faulted CPU remains halted"
                );

            end

            verify(!mem_ready,
                   "Memory bus returned to idle");

        end

    endtask


    // ========================================================
    // Continuous transaction monitor
    //
    // This monitor samples signals immediately before
    // sequential register updates at each rising edge.
    //
    // It verifies request stability independently of the
    // explicit instruction timing tests.
    // ========================================================

    logic previous_req;
    logic previous_ready;
    logic previous_done;

    logic [23:0] previous_addr;
    logic [1:0]  previous_op;
    logic [15:0] previous_din;

    always @(posedge clk) begin

        if (reset) begin

            previous_req   = 1'b0;
            previous_ready = 1'b0;
            previous_done  = 1'b0;

            previous_addr = 24'h000000;
            previous_op   = 2'b00;
            previous_din  = 16'h0000;

            instruction_count = 0;
            fetch_count       = 0;

        end else begin

            // An outstanding request cannot be withdrawn
            // or modified before a response is received.

            if (previous_req && !previous_ready) begin

                if (mem_req !== 1'b1 ||
                    mem_addr !== previous_addr ||
                    mem_op !== previous_op ||
                    mem_din !== previous_din) begin

                    failed = failed + 1;

                    $display(
                        "FAIL: Memory request changed before response"
                    );

                end

            end


            // A completed transaction must be followed
            // by a released request.

            if (previous_req && previous_ready) begin

                if (mem_req !== 1'b0) begin

                    failed = failed + 1;

                    $display(
                        "FAIL: Memory request not released"
                    );

                end

            end


            // Completion must not remain asserted across
            // consecutive clock cycles.

            if (previous_done && instr_done) begin

                failed = failed + 1;

                $display(
                    "FAIL: Instruction completion pulse too long"
                );

            end


            // Count successful and unsuccessful fetches.

            if (mem_req && mem_ready)
                fetch_count = fetch_count + 1;

            if (instr_done)
                instruction_count = instruction_count + 1;


            // Save signals for comparison at the next edge.

            previous_req   = mem_req;
            previous_ready = mem_ready;
            previous_done  = instr_done;

            previous_addr = mem_addr;
            previous_op   = mem_op;
            previous_din  = mem_din;

        end

    end


    // ========================================================
    // Main regression sequence
    // ========================================================

    initial begin

        passed = 0;
        failed = 0;

        cycle_count       = 0;
        instruction_count = 0;
        fetch_count       = 0;

        reset = 1'b1;

        test_cs_load = 1'b0;
        test_cs_din  = 8'h00;


        // Optional waveform generation.
        //
        // $test$plusargs examines simulation command-line
        // arguments beginning with a plus sign.

        if ($test$plusargs("vcd")) begin

            $dumpfile("build/control_base.vcd");
            $dumpvars(2, control_base);

        end


        $display("========================================");
        $display("EX716 CPU CONTROLLER REGRESSION");
        $display("========================================");


        // ----------------------------------------------------
        // Group 1: Reset
        // ----------------------------------------------------

        $display("");
        $display("GROUP 1: Initial reset");

        reset_cpu();

        verify_reset();

        release_reset();


        // ----------------------------------------------------
        // Group 2: Sequential NOP execution
        // ----------------------------------------------------

        $display("");
        $display("GROUP 2: Sequential NOP execution");

        execute_nop(16'h0000);
        execute_nop(16'h0001);
        execute_nop(16'h0002);
        execute_nop(16'h0003);

        verify(cycle_count == 28,
               "Four NOPs require 28 clocks");


        // ----------------------------------------------------
        // Group 3: Unsupported opcode
        // ----------------------------------------------------

        $display("");
        $display("GROUP 3: Unsupported opcode");

        wait_for_fault();

        verify(fault_code == FAULT_OPCODE,
               "Unsupported opcode fault code");

        verify(ir == 8'hFF,
               "Undefined opcode captured in IR");

        verify(pc == 16'h0005,
               "PC advanced past undefined opcode");

        verify(instruction_count == 4,
               "Exactly four instructions completed");

        verify(fetch_count == 5,
               "Exactly five opcode fetches");

        verify(!instr_done,
               "Faulting instruction did not complete");

        verify_halted(
            16'h0005,
            8'hFF,
            FAULT_OPCODE
        );


        // ----------------------------------------------------
        // Group 4: Reset recovery
        // ----------------------------------------------------

        $display("");
        $display("GROUP 4: Reset recovery");

        reset_cpu();

        verify_reset();

        release_reset();

        execute_nop(16'h0000);
        execute_nop(16'h0001);

        verify(cycle_count == 14,
               "Execution restarted with correct timing");


        // ----------------------------------------------------
        // Group 5: Memory fault
        //
        // Reset again, then use a testbench-only CS load
        // to establish an unsupported memory segment.
        //
        // The first fetch after reset is still a valid NOP.
        // Load CS during its EXEC_NOP state, when no memory
        // transaction is active.
        //
        // The subsequent fetch will target 01:0001.
        // ----------------------------------------------------

        $display("");
        $display("GROUP 5: Memory fault");

        reset_cpu();

        release_reset();

        // Advance to EXEC_NOP, immediately before the
        // first instruction completes.

        repeat (6)
            tick();

        verify(controller.state_q == EXEC_NOP,
               "Ready to inject invalid code segment");

        verify(!mem_req && !mem_ready,
               "No outstanding memory transaction");

        @(negedge clk);

        test_cs_load = 1'b1;
        test_cs_din  = 8'h01;

        // Complete NOP and load the test code segment.

        tick();

        verify(cs == 8'h01,
               "Test code segment loaded");

        verify(mem_addr == 24'h010001,
               "Fetch targets unsupported segment");

        verify(instr_done,
               "First NOP completed");

        @(negedge clk);

        test_cs_load = 1'b0;

        wait_for_fault();

        verify(fault_code == FAULT_MEMORY,
               "Memory error fault code");

        verify(pc == 16'h0001,
               "Failed fetch did not increment PC");

        verify(ir == `OP_NOP,
               "Failed fetch did not modify IR");

        verify(!instr_done,
               "Failed fetch did not complete instruction");

        verify(instruction_count == 1,
               "Only first NOP completed");

        verify_halted(
            16'h0001,
            `OP_NOP,
            FAULT_MEMORY
        );


        // ----------------------------------------------------
        // Group 6: Recovery from memory fault
        // ----------------------------------------------------

        $display("");
        $display("GROUP 6: Memory fault recovery");

        reset_cpu();

        verify_reset();

        release_reset();

        execute_nop(16'h0000);


        // ----------------------------------------------------
        // Final results
        // ----------------------------------------------------

        $display("");
        $display("========================================");
        $display("REGRESSION RESULTS");
        $display("========================================");
        $display("Passed : %0d", passed);
        $display("Failed : %0d", failed);
        $display("Total  : %0d", passed + failed);
        $display("========================================");

        if (failed != 0)
            $fatal(1, "CPU controller regression failed");

        $display("ALL CPU CONTROLLER TESTS PASSED");

        $finish;

    end


    // ========================================================
    // Simulation watchdog
    // ========================================================

    initial begin

        #20000;

        $fatal(1, "CPU controller regression timeout");

    end

endmodule

