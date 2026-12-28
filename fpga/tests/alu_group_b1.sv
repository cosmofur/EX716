`timescale 1ns/1ps

module alu_group_b1;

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

        .INIT_EVEN("build/alu_group_b1_even.hex"),
        .INIT_ODD ("build/alu_group_b1_odd.hex")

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

            verify(!mem_error, "No memory error");

            case (mem_op)

                2'b00: read8_count   = read8_count + 1;
                2'b01: read16_count  = read16_count + 1;
                2'b10: write16_count = write16_count + 1;

                default:
                    $fatal(1, "Unexpected memory operation");

            endcase

        end

    end


    // Check stack errors at the committing edge, before the
    // controller changes its combinational control outputs.
    always @(posedge clk) begin
        if (!reset && cpu.stack_en) begin
            verify(!cpu.stack_overflow, "No stack overflow");
            verify(!cpu.stack_underflow, "No stack underflow");
            verify(!cpu.stack_index_error, "No stack index error");
            verify(!cpu.stack_operation_error, "No stack operation error");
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
        // vvp build/alu_group_b1 +vcd

        if ($test$plusargs("vcd")) begin

            $dumpfile("build/alu_group_b1.vcd");
            $dumpvars(0, alu_group_b1);

        end

        $display("");
        $display("========================================");
        $display("EX716 GROUP A ALU TEST");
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
        // Execute generated logical and unary test vectors.
        //
        // This include file contains calls to the existing
        // execute_instruction() task and aggregate checks.
        // ----------------------------------------------------

        `include "alu_group_b1_cases.svh"


        // ----------------------------------------------------
   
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
