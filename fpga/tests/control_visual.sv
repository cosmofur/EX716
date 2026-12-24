`timescale 1ns/1ps

// ============================================================
// EX716 CPU Controller Visual Test
//
// Connect the actual CPU controller, register subsystem
// and memory bus to observe instruction execution.
//
// Program:
//     NOP
//     NOP
//     NOP
//     NOP
//     Undefined opcode (FF)
//
// Produces a VCD file for examination in GTKWave.
// ============================================================

module control_visual;

    // --------------------------------------------------------
    // Clock and reset
    // --------------------------------------------------------

    logic clk;
    logic reset;

    // --------------------------------------------------------
    // Architectural register outputs
    // --------------------------------------------------------

    logic [7:0]  ir;
    logic [15:0] pc;
    logic [7:0]  cs;
    logic [7:0]  ds;
    logic [7:0]  es;
    logic [7:0]  flags;
    logic [15:0] temp1;

    // --------------------------------------------------------
    // Controller-to-register control signals
    // --------------------------------------------------------

    logic       ir_load;
    logic [7:0] ir_din;

    logic pc_inc1;
    logic pc_inc2;

    // --------------------------------------------------------
    // CPU memory bus
    // --------------------------------------------------------

    logic        mem_req;
    logic [1:0]  mem_op;
    logic [23:0] mem_addr;
    logic [15:0] mem_din;
    logic [15:0] mem_dout;
    logic        mem_ready;
    logic        mem_error;

    // --------------------------------------------------------
    // Controller diagnostic signals
    // --------------------------------------------------------

    logic       instr_done;
    logic       fault;
    logic [3:0] fault_code;

    // Testbench-only instruction counter.
    //
    // This is not part of the CPU architecture.

    integer instruction_count;


    // ========================================================
    // CPU execution controller
    //
    // "controller" is the instance name.
    //
    // Each .port(signal) expression connects a module port
    // to a signal declared in this testbench.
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
    // CPU architectural registers
    //
    // Register controls not yet implemented by the
    // controller are connected to constant zero.
    //
    // For example:
    //
    //     .ds_load(1'b0)
    //
    // represents a physical connection to logic zero.
    // Consequently, DS cannot change after reset.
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

        .cs_load     (1'b0),
        .cs_din      (8'h00),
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
    // Initialize BRAM with the small test program.
    //
    // The memory_bus module internally instantiates bram64k.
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
    //
    // Toggle every 5 ns.
    // Full clock period = 10 ns (100 MHz simulated clock).
    //
    // This does not imply that the synthesized FPGA
    // implementation can operate at 100 MHz.
    // ========================================================

    initial clk = 1'b0;

    always #5 clk = ~clk;


    // ========================================================
    // Instruction completion monitor
    //
    // Wait for each rising edge, then delay one nanosecond
    // so that nonblocking register assignments have settled.
    //
    // This monitor is testbench code, not synthesized logic.
    // ========================================================

    always @(posedge clk) begin

        #1;

        if (reset) begin

            instruction_count = 0;

        end else if (instr_done) begin

            instruction_count = instruction_count + 1;

            $display(
                "Time=%0t Instruction=%0d PC=%04h IR=%02h",
                $time,
                instruction_count,
                pc,
                ir
            );

        end

    end


    // ========================================================
    // Main simulation sequence
    // ========================================================

    initial begin

        // Generate the GTKWave waveform file.

        $dumpfile("build/control_visual.vcd");

        // Dump signals throughout the testbench hierarchy.
        //
        // Limit depth to avoid dumping unnecessary
        // internal memory hierarchy.

        $dumpvars(2, control_visual);

        $display("========================================");
        $display("EX716 CPU CONTROLLER VISUAL TEST");
        $display("========================================");

        // Hold reset for three rising clock edges.

        reset = 1'b1;
        instruction_count = 0;

        repeat (3) @(posedge clk);

        // Release reset on a falling edge.
        //
        // This avoids changing reset at the same instant
        // that the hardware samples it.

        @(negedge clk);

        reset = 1'b0;

        // Wait until the CPU encounters opcode FF.

        wait (fault == 1'b1);

        #2;

        $display("----------------------------------------");
        $display("CPU entered fault state");
        $display("PC           = %04h", pc);
        $display("IR           = %02h", ir);
        $display("Fault code   = %01h", fault_code);
        $display("Instructions = %0d", instruction_count);

        // Continue for another five clocks so that
        // the halted state is visible in GTKWave.

        repeat (5) @(negedge clk);

        // Reset the processor again.
        //
        // BRAM contents are retained, so execution
        // should restart at address 0000.

        reset = 1'b1;

        repeat (3) @(negedge clk);

        reset = 1'b0;

        // Observe two more completed instructions.

        wait (instruction_count == 2);

        repeat (2) @(negedge clk);

        $display("========================================");
        $display("Visual simulation complete");
        $display("========================================");

        $finish;

    end


    // ========================================================
    // Simulation watchdog
    //
    // Prevent an infinite simulation if the controller
    // becomes stuck waiting for a memory response.
    // ========================================================

    initial begin

        #5000;

        $fatal(1, "Simulation timeout");

    end

endmodule

