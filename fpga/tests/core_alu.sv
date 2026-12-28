`timescale 1ns/1ps

module core_alu;

    // ========================================================
    // Clock and reset
    // ========================================================

    logic clk = 1'b0;
    logic reset = 1'b1;

    // Toggle the clock every 5 ns.
    // This produces a 100 MHz simulated clock.

    always #5 clk = ~clk;


    // ========================================================
    // CPU memory interface
    // ========================================================

    logic        mem_req;
    logic [1:0]  mem_op;
    logic [23:0] mem_addr;
    logic [15:0] mem_din;
    logic [15:0] mem_dout;
    logic        mem_ready;
    logic        mem_error;


    // ========================================================
    // CPU architectural state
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

    logic        stack_empty;
    logic        stack_full;


    // ========================================================
    // Testbench counters
    //
    // These are simulation variables, not CPU registers.
    // ========================================================

    integer passed = 0;
    integer failed = 0;

    integer cycle_count = 0;
    integer instruction_count = 0;

    integer read8_count = 0;
    integer read16_count = 0;
    integer write16_count = 0;


    // ========================================================
    // Instantiate the complete CPU
    // ========================================================

    cpu_core cpu (

        .clk          (clk),
        .reset        (reset),

        .mem_req      (mem_req),
        .mem_op       (mem_op),
        .mem_addr     (mem_addr),
        .mem_din      (mem_din),
        .mem_dout     (mem_dout),
        .mem_ready    (mem_ready),
        .mem_error    (mem_error),

        .instr_done   (instr_done),
        .fault        (fault),
        .fault_code   (fault_code),

        .ir           (ir),
        .pc           (pc),
        .cs           (cs),
        .ds           (ds),
        .es           (es),
        .flags        (flags),

        .tos          (tos),
        .sft          (sft),
        .sp           (sp),

        .stack_empty  (stack_empty),
        .stack_full   (stack_full)

    );


    // ========================================================
    // Instantiate memory with the assembled test program
    //
    // The paths are relative to the directory from which
    // vvp is executed. Run this test from fpga/.
    // ========================================================

    memory_bus #(

        .INIT_EVEN("build/core_alu_even.hex"),
        .INIT_ODD ("build/core_alu_odd.hex")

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
    // Memory transaction monitor
    //
    // A transaction is counted when both request and ready
    // are asserted at a rising clock edge.
    //
    // This allows us to verify that stack arithmetic does
    // not generate unnecessary memory accesses.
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
                    $fatal(1, "Unexpected memory operation");

            endcase

        end

    end


    // ========================================================
    // verify
    //
    // Case equality (===) ensures that an unknown value X
    // or a high-impedance value Z cannot accidentally pass.
    // ========================================================

    task automatic verify(

        input logic condition,
        input string description

    );

        begin

            if (condition === 1'b1) begin

                passed = passed + 1;
                $display("  PASS: %s", description);

            end else begin

                failed = failed + 1;
                $display("  FAIL: %s", description);

            end

        end

    endtask


    // ========================================================
    // tick
    //
    // Wait for the next rising clock edge, then wait 1 ns
    // for nonblocking assignments and combinational signals
    // to settle before examining the CPU state.
    // ========================================================

    task automatic tick;

        begin

            @(posedge clk);
            #1;

            cycle_count = cycle_count + 1;

        end

    endtask


    // ========================================================
    // execute_instruction
    //
    // Execute one instruction and compare its resulting
    // architectural state against the expected values.
    //
    // $sformatf constructs a formatted string, similar
    // to sprintf() in C.
    //
    // Unlike $display, it returns the string instead of
    // immediately printing it.
    // ========================================================

    task automatic execute_instruction(

        input string       name,
        input logic [7:0]  expected_ir,
        input logic [15:0] expected_pc,
        input logic [7:0]  expected_sp,
        input logic [15:0] expected_tos,
        input logic [15:0] expected_sft,
        input logic [7:0]  expected_flags,
        input integer      expected_cycles

    );

        integer start_cycle;
        integer elapsed;

        begin

            $display("");
            $display("Instruction: %s", name);

            start_cycle = cycle_count;

            // Always advance at least one clock.
            //
            // instr_done may still be asserted from
            // the preceding instruction.

            tick();

            while (!instr_done &&
                   !fault &&
                   ((cycle_count - start_cycle) < 100)) begin

                tick();

            end

            elapsed = cycle_count - start_cycle;

            verify(instr_done, "Instruction completed");
            verify(!fault, "No CPU fault");

            // Continuing after a timeout or fault would
            // make subsequent instruction tests invalid.

            if (!instr_done || fault) begin

                $fatal(1,
                    "Execution stopped: PC=%04h fault=%h",
                    pc, fault_code);

            end

            instruction_count = instruction_count + 1;


            // Verify instruction identity and PC.

            verify(ir == expected_ir,
                $sformatf("IR = %02h", expected_ir));

            verify(pc == expected_pc,
                $sformatf("PC = %04h", expected_pc));


            // Verify the hardware stack.

            verify(sp == expected_sp,
                $sformatf("SP = %0d", expected_sp));

            verify(tos == expected_tos,
                $sformatf("TOS = %04h", expected_tos));

            verify(sft == expected_sft,
                $sformatf("SFT = %04h", expected_sft));

            verify(stack_empty == (expected_sp == 0),
                "Stack empty indication");

            verify(stack_full == (expected_sp == 253),
                "Stack full indication");


            // Verify all eight architectural flag bits.

            verify(flags == expected_flags,
                $sformatf("FLAGS = %02h", expected_flags));


            // These instructions must not modify any
            // of the segment registers.

            verify(cs == 8'h00, "CS unchanged");
            verify(ds == 8'h00, "DS unchanged");
            verify(es == 8'h00, "ES unchanged");


            // Verify the expected instruction timing.

            verify(elapsed == expected_cycles,
                $sformatf("Execution cycles = %0d",
                          expected_cycles));


            // Display the actual architectural state.
            // This is useful when a comparison fails.

            $display(
                "  ACTUAL: PC=%04h SP=%0d TOS=%04h SFT=%04h FLAGS=%02h",
                pc, sp, tos, sft, flags
            );

        end

    endtask


    // ========================================================
    // Main test sequence
    // ========================================================

    initial begin

        // $test$plusargs checks for an optional argument
        // supplied to the simulator command line.
        //
        // vvp build/core_alu +vcd

        if ($test$plusargs("vcd")) begin

            $dumpfile("build/core_alu.vcd");
            $dumpvars(0, core_alu);

        end

        $display("");
        $display("========================================");
        $display("EX716 INTEGRATED ALU TEST");
        $display("========================================");


        // ----------------------------------------------------
        // Reset the CPU
        // ----------------------------------------------------

        reset = 1'b1;

        repeat (3) tick();

        cycle_count = 0;

        verify(pc == 16'h0000, "Reset PC");
        verify(sp == 8'h00, "Reset SP");
        verify(flags == 8'h00, "Reset FLAGS");
        verify(stack_empty, "Reset stack empty");
        verify(!fault, "Reset fault cleared");

        // Release reset on the falling edge so that
        // reset is stable before the next rising edge.

        @(negedge clk);
        reset = 1'b0;


        // ----------------------------------------------------
        // Execute the assembled program
        //
        // Arguments:
        //
        // name, IR, PC, SP, TOS, SFT, FLAGS, cycles
        //
        // Invalid TOS and SFT outputs are expected to
        // be masked to zero by hwstack.
        // ----------------------------------------------------

        execute_instruction(
            "NOP",
            8'h00, 16'h0001, 8'd0,
            16'h0000, 16'h0000, 8'h00, 7
        );

        execute_instruction(
            "PUSH 10",
            8'h01, 16'h0004, 8'd1,
            16'h000A, 16'h0000, 8'h00, 12
        );

        execute_instruction(
            "PUSH 3",
            8'h01, 16'h0007, 8'd2,
            16'h0003, 16'h000A, 8'h00, 12
        );

        // SFT - TOS = 10 - 3 = 7

        execute_instruction(
            "SUBS",
            8'h14, 16'h0008, 8'd1,
            16'h0007, 16'h0000, 8'h00, 7
        );

        execute_instruction(
            "DUP",
            8'h02, 16'h0009, 8'd2,
            16'h0007, 16'h0007, 8'h00, 7
        );

        execute_instruction(
            "PUSH 5",
            8'h01, 16'h000C, 8'd3,
            16'h0005, 16'h0007, 8'h00, 12
        );

        // SFT + TOS = 7 + 5 = 12
        //
        // This also exercises the refill of SFT from
        // the hardware stack's backing memory.

        execute_instruction(
            "ADDS",
            8'h10, 16'h000D, 8'd2,
            16'h000C, 16'h0007, 8'h00, 7
        );

        // SFT - TOS = 7 - 12 = -5
        //
        // Negative and borrow flags must be set.
        // Neither stack operand may be modified.

        execute_instruction(
            "CMPS",
            8'h0C, 16'h000E, 8'd2,
            16'h000C, 16'h0007, 8'h06, 7
        );

        // POPNULL must preserve FLAGS.

        execute_instruction(
            "POPNULL",
            8'h06, 16'h000F, 8'd1,
            16'h0007, 16'h0000, 8'h06, 7
        );

        execute_instruction(
            "POPNULL",
            8'h06, 16'h0010, 8'd0,
            16'h0000, 16'h0000, 8'h06, 7
        );


        // ----------------------------------------------------
        // Verify aggregate execution statistics
        // ----------------------------------------------------

        $display("");
        $display("Aggregate execution checks");

        verify(instruction_count == 10,
            "Ten instructions executed");

        verify(cycle_count == 85,
            "Total execution cycles = 85");

        verify(read8_count == 10,
            "Ten opcode fetches");

        verify(read16_count == 3,
            "Three immediate operand fetches");

        verify(write16_count == 0,
            "No memory writes");


        // ----------------------------------------------------
        // Final report
        // ----------------------------------------------------

        $display("");
        $display("========================================");
        $display("Instructions : %0d", instruction_count);
        $display("Clock cycles : %0d", cycle_count);
        $display("READ8        : %0d", read8_count);
        $display("READ16       : %0d", read16_count);
        $display("WRITE16      : %0d", write16_count);
        $display("----------------------------------------");
        $display("Passed       : %0d", passed);
        $display("Failed       : %0d", failed);
        $display("========================================");

        if (failed != 0)
            $fatal(1, "Integrated ALU test failed");

        $finish;

    end


    // ========================================================
    // Simulation watchdog
    //
    // Prevent an infinite simulation if the CPU controller
    // or memory interface becomes stuck.
    // ========================================================

    initial begin

        #100000;
        $fatal(1, "Simulation watchdog timeout");

    end

endmodule
