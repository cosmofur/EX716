`timescale 1ns/1ps

module alu_group_a_stack #(parameter integer TEST_CASE = 0);

    string test_name;
    logic [7:0] test_opcode, expected_flags;
    logic [15:0] expected_result;
    integer initial_depth;
    logic binary_op;
    `include "alu_group_a_stack_cases.svh"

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
                // Successful checks are counted silently.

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


    // Independent software-style reference stack. Unlike the RTL,
    // it has no TOS/SFT cache: index zero is the bottom of the stack.
    logic [15:0] ref_stack [0:252];
    integer ref_sp = 0;
    logic [15:0] ref_pc = 0;
    logic [7:0] ref_flags = 0;
    integer stack_commits = 0, flags_commits = 0;
    integer old_stack, old_flags, old_r8, old_r16, start_cycle;

    // Sample enables BEFORE the rising-edge updates settle.
    always @(posedge clk) begin
        if (reset) begin
            stack_commits = 0;
            flags_commits = 0;
        end else begin
            if (cpu.stack_en) stack_commits = stack_commits + 1;
            if (cpu.flags_load) flags_commits = flags_commits + 1;
        end
    end

    task automatic check_state;
        verify(pc == ref_pc, "PC matches reference");
        verify(sp == ref_sp, "SP matches reference");
        verify(tos == ((ref_sp >= 1) ? ref_stack[ref_sp-1] : 16'h0), "TOS matches reference");
        verify(sft == ((ref_sp >= 2) ? ref_stack[ref_sp-2] : 16'h0), "SFT matches reference");
        verify(flags == ref_flags, "FLAGS match reference");
        verify(stack_empty == (ref_sp == 0), "Empty indication");
        verify(stack_full == (ref_sp == 253), "Full indication");
        verify({cs,ds,es} == 24'h0, "Segments unchanged");
    endtask

    task automatic reset_cpu;
        @(negedge clk);
        reset = 1;
        repeat (3) tick();
        ref_sp = 0;
        ref_pc = 0;
        ref_flags = 0;
        cycle_count = 0;
        instruction_count = 0;
        check_state();
        verify(!fault && fault_code == 0 && !instr_done, "Reset clears execution status");
        @(negedge clk);
        reset = 0;
    endtask

    task automatic wait_instruction(input logic [7:0] opcode, input integer clocks);
        integer start;
        start = cycle_count;
        tick();
        while (!instr_done && !fault && cycle_count-start < 100) tick();
        if (instr_done !== 1'b1 || fault !== 1'b0)
            $fatal(1, "Unexpected stop PC=%h IR=%h fault=%h", pc, ir, fault_code);
        verify(ir == opcode, "Instruction opcode");
        verify(cycle_count-start == clocks, "Instruction timing");
        instruction_count = instruction_count + 1;
    endtask

    task automatic push_word(input logic [15:0] value);
        wait_instruction(8'h01, 12);
        ref_stack[ref_sp] = value;
        ref_sp = ref_sp + 1;
        ref_pc = ref_pc + 3;
        check_state();
    endtask

    task automatic pop_word;
        wait_instruction(8'h06, 7);
        ref_sp = ref_sp - 1;
        ref_pc = ref_pc + 1;
        check_state();
    endtask

    initial begin
        select_case();
        if ($test$plusargs("vcd")) begin
            $dumpfile($sformatf("build/alu_group_a_stack_%02d.vcd", TEST_CASE));
            $dumpvars(0, alu_group_a_stack);
        end
        $display("CASE %02d: %s SP=%0d", TEST_CASE, test_name, initial_depth);
        reset_cpu();

        // Establish N and C via 0 - 1 without changing the stack.
        push_word(0);
        push_word(1);
        wait_instruction(8'h0C, 7);
        ref_pc = ref_pc + 1;
        ref_flags = 8'h06;
        check_state();
        pop_word();
        pop_word();
        for (integer i=0; i<initial_depth; i=i+1)
            push_word(16'h1234 + i*16'h0101);

        old_stack = stack_commits;
        old_flags = flags_commits;
        old_r8 = read8_count;
        old_r16 = read16_count;
        start_cycle = cycle_count;
        $display("Before: SP=%0d TOS=%h SFT=%h FLAGS=%h", sp,tos,sft,flags);

        if (initial_depth < (binary_op ? 2 : 1)) begin
            // A fault may advance PC past the opcode, but must not
            // commit any stack or FLAGS update.
            tick();
            while (!fault && cycle_count-start_cycle < 100) begin
                verify(!instr_done, "Faulting instruction did not complete");
                tick();
            end
            verify(fault && fault_code == 4'h2, "Stack underflow fault");
            verify(!instr_done, "No instruction completion on fault");
            verify(ir == test_opcode, "Faulting opcode retained");
            verify(cycle_count-start_cycle == 6, "Underflow timing");
            ref_pc = ref_pc + 1;
            check_state();
            repeat (8) begin
                tick();
                check_state();
                verify(fault && fault_code == 4'h2, "Fault remains latched");
                verify(!instr_done && !mem_req && !cpu.stack_en && !cpu.flags_load, "Halted without side effects");
            end
            verify(stack_commits == old_stack, "No stack commits on fault");
            verify(flags_commits == old_flags, "No FLAGS commits on fault");
            verify(read8_count == old_r8+1 && read16_count == old_r16, "Only opcode fetched");
        end else begin
            // The expected ALU result comes from explicit test vectors,
            // not from a second implementation of the ALU algorithm.
            wait_instruction(test_opcode, 7);
            ref_pc = ref_pc + 1;
            if (binary_op) ref_sp = ref_sp - 1;
            ref_stack[ref_sp-1] = expected_result;
            ref_flags = expected_flags;
            check_state();
            verify(stack_commits == old_stack+1, "Exactly one stack commit");
            verify(flags_commits == old_flags+1, "Exactly one FLAGS commit");
            verify(read8_count == old_r8+1 && read16_count == old_r16, "Only opcode fetched");
            $display("After:  SP=%0d TOS=%h SFT=%h FLAGS=%h", sp,tos,sft,flags);
            // Every cached and backing-memory entry becomes visible
            // during this drain and is compared to the reference.
            while (ref_sp > 0) pop_word();
            $display("Complete stack drain verified");
        end
        verify(write16_count == 0, "No external memory writes");
        verify(read16_count == 2+initial_depth, "Total immediate reads");
        verify(read8_count == instruction_count + (initial_depth < (binary_op ? 2 : 1) ? 1 : 0), "Total opcode reads");
        $display("Final PC=%h Instructions=%0d Clocks=%0d READ8=%0d READ16=%0d WRITE16=%0d", pc,instruction_count,cycle_count,read8_count,read16_count,write16_count);
        // Reset recovery is checked after reporting program totals.
        reset_cpu();
        push_word(0);
        $display("Passed: %0d Failed: %0d", passed, failed);
        if (failed != 0) $fatal(1, "Group A boundary regression failed");
        $finish;
    end

    initial begin
        #200000;
        $fatal(1, "Simulation watchdog expired");
    end
endmodule
