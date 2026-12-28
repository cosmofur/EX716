`timescale 1ns/1ps

// EX716 CPU demonstration testbench.
//
// Unlike the regression testbenches, this module does not
// contain expected results for individual instructions.
//
// It executes an assembled program, prints architectural
// state after each completed instruction, and optionally
// generates a VCD waveform for GTKWave.

module alu_visual #(

    // Parameters are constants selected when the simulation
    // is elaborated, rather than runtime variables.

    parameter INIT_EVEN = "build/alu_visual_even.hex",
    parameter INIT_ODD  = "build/alu_visual_odd.hex",

    parameter integer MAX_INSTRUCTIONS = 46,
    parameter integer MAX_CLOCKS = 10000

);

    // ----------------------------------------------------
    // Clock and reset
    // ----------------------------------------------------

    logic clk = 1'b0;
    logic reset = 1'b1;

    // Toggle every 5ns, producing a 100MHz simulation clock.

    always #5 clk = ~clk;

    // ----------------------------------------------------
    // CPU memory interface
    // ----------------------------------------------------

    logic        mem_req;
    logic [1:0]  mem_op;
    logic [23:0] mem_addr;
    logic [15:0] mem_din;
    logic [15:0] mem_dout;
    logic        mem_ready;
    logic        mem_error;

    // ----------------------------------------------------
    // CPU architectural state
    // ----------------------------------------------------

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

    // ----------------------------------------------------
    // Simulation bookkeeping
    //
    // These counters exist only in the testbench.
    // They are not part of the synthesized CPU.
    // ----------------------------------------------------

    integer instruction_count = 0;
    integer cycle_count = 0;

    // ----------------------------------------------------
    // CPU instance
    //
    // Retain the instance name "cpu" so existing GTKWave
    // configurations can be reused with minimal changes.
    // ----------------------------------------------------

    cpu_core cpu (
        .clk(clk),
        .reset(reset),

        .mem_req(mem_req),
        .mem_op(mem_op),
        .mem_addr(mem_addr),
        .mem_din(mem_din),
        .mem_dout(mem_dout),
        .mem_ready(mem_ready),
        .mem_error(mem_error),

        .instr_done(instr_done),
        .fault(fault),
        .fault_code(fault_code),

        .ir(ir),
        .pc(pc),
        .cs(cs),
        .ds(ds),
        .es(es),
        .flags(flags),

        .tos(tos),
        .sft(sft),
        .sp(sp),

        .stack_empty(stack_empty),
        .stack_full(stack_full)
    );

    // ----------------------------------------------------
    // Memory subsystem
    //
    // The initialization parameters are passed through
    // memory_bus to the internal BRAM module.
    // ----------------------------------------------------

    memory_bus #(
        .INIT_EVEN(INIT_EVEN),
        .INIT_ODD(INIT_ODD)
    ) memory (
        .clk(clk),
        .reset(reset),

        .mem_req(mem_req),
        .mem_op(mem_op),
        .mem_addr(mem_addr),
        .mem_din(mem_din),
        .mem_dout(mem_dout),
        .mem_ready(mem_ready),
        .mem_error(mem_error)
    );

    // ----------------------------------------------------
    // Main simulation procedure
    // ----------------------------------------------------

    initial begin

        // $test$plusargs checks for a command-line argument
        // supplied to vvp, in this case "+vcd".

        if ($test$plusargs("vcd")) begin
            $dumpfile("build/alu_visual.vcd");

            // Depth zero means recursively dump all signals
            // beneath the specified module hierarchy.

            $dumpvars(0, alu_visual);
        end

        $display("");
        $display("EX716 ALU DEMONSTRATION");
        $display("=======================");
        $display("");

        $display(" Num  Cycle  CS:PC    IR  SP  TOS   SFT   FLAGS");
        $display("------------------------------------------------");

        // Hold reset through three rising clock edges.

        repeat (3) @(posedge clk);

        // Release reset on the falling edge to avoid a
        // race with the CPU's rising-edge sequential logic.

        @(negedge clk);
        reset = 1'b0;

        while ((instruction_count < MAX_INSTRUCTIONS) &&
               (cycle_count < MAX_CLOCKS)) begin

            @(posedge clk);

            // Allow nonblocking assignments and subsequent
            // combinational logic to settle before sampling
            // the architectural state.

            #1;

            cycle_count = cycle_count + 1;

            if (fault) begin
                $fatal(1,
                    "CPU fault: code=%h PC=%h IR=%h",
                    fault_code, pc, ir);
            end

            if (instr_done) begin

                instruction_count = instruction_count + 1;

                $display(
                    "%4d  %5d  %02h:%04h  %02h  %3d  %04h  %04h  %02h",
                    instruction_count,
                    cycle_count,
                    cs,
                    pc,
                    ir,
                    sp,
                    tos,
                    sft,
                    flags
                );

            end

        end

        if (instruction_count < MAX_INSTRUCTIONS)
            $fatal(1, "Simulation clock limit exceeded");

        $display("");
        $display("========================================");
        $display("Instructions : %0d", instruction_count);
        $display("Clock cycles : %0d", cycle_count);
        $display("Final PC     : %04h", pc);
        $display("Final SP     : %0d", sp);
        $display("Final FLAGS  : %02h", flags);
        $display("========================================");

        $finish;

    end

endmodule

