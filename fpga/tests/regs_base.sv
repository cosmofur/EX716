`timescale 1ns/1ps

/*
 * regs_base.sv
 *
 * EX716-24 CPU register subsystem testbench.
 *
 * Tests:
 *
 *     Register initialization
 *     Independent register loading
 *     Concurrent register loading
 *     Register retention
 *     PC increment operations
 *     PC segment boundary wrapping
 *     PC control priority
 *     Arithmetic flag combinations
 *     Protected processor control flags
 *     Synchronous reset priority
 *
 * Optional waveform generation:
 *
 *     vvp build/regs_base +vcd
 */

module regs_base;

    /*
     * DUT input signals.
     *
     * DUT = Device Under Test.
     *
     * These signals are driven by the
     * testbench rather than by a CPU
     * execution controller.
     */

    logic clk;
    logic reset;

    logic       ir_load;
    logic [7:0] ir_din;

    logic        pc_load;
    logic        pc_inc1;
    logic        pc_inc2;
    logic [15:0] pc_din;

    logic       cs_load;
    logic [7:0] cs_din;

    logic       ds_load;
    logic [7:0] ds_din;

    logic       es_load;
    logic [7:0] es_din;

    logic       flags_load;
    logic [3:0] flags_din;

    logic        temp1_load;
    logic [15:0] temp1_din;

    /*
     * DUT output signals.
     */

    logic [7:0]  ir;
    logic [15:0] pc;
    logic [7:0]  cs;
    logic [7:0]  ds;
    logic [7:0]  es;
    logic [7:0]  flags;
    logic [15:0] temp1;

    /*
     * Construct the 24-bit instruction
     * address for testing segment isolation.
     *
     * This is testbench wiring, not an
     * additional register in the DUT.
     */

    logic [23:0] instruction_address;

    assign instruction_address = {cs, pc};

    /*
     * Test counters.
     */

    integer tests_passed = 0;
    integer tests_failed = 0;
    integer tests_total  = 0;

    /*
     * Instantiate the CPU register module.
     *
     * Named port connections use:
     *
     *     .module_port(testbench_signal)
     */

    cpu_regs dut (

        .clk(clk),
        .reset(reset),

        .ir_load(ir_load),
        .ir_din(ir_din),
        .ir(ir),

        .pc_load(pc_load),
        .pc_inc1(pc_inc1),
        .pc_inc2(pc_inc2),
        .pc_din(pc_din),
        .pc(pc),

        .cs_load(cs_load),
        .cs_din(cs_din),
        .cs(cs),

        .ds_load(ds_load),
        .ds_din(ds_din),
        .ds(ds),

        .es_load(es_load),
        .es_din(es_din),
        .es(es),

        .flags_load(flags_load),
        .flags_din(flags_din),
        .flags(flags),

        .temp1_load(temp1_load),
        .temp1_din(temp1_din),
        .temp1(temp1)

    );

    /*
     * FREE-RUNNING CLOCK
     *
     * Unlike the manually pulsed clock in
     * the stack regression, this clock runs
     * continuously throughout the test.
     *
     * #5 introduces a simulation delay
     * of five nanoseconds.
     *
     * The complete clock period is 10 ns,
     * equivalent to 100 MHz.
     *
     * This does not establish that the
     * synthesized hardware can run at
     * 100 MHz. It is only simulation timing.
     */

    initial clk = 1'b0;

    always #5 clk = ~clk;

    /*
     * DISABLE ALL REGISTER CONTROLS
     *
     * This task does not modify the data
     * inputs or stored register values.
     *
     * It only disables register updates.
     */

    task automatic disable_controls();

        begin

            ir_load    = 1'b0;

            pc_load    = 1'b0;
            pc_inc1    = 1'b0;
            pc_inc2    = 1'b0;

            cs_load    = 1'b0;
            ds_load    = 1'b0;
            es_load    = 1'b0;

            flags_load = 1'b0;
            temp1_load = 1'b0;

        end

    endtask

    /*
     * WAIT FOR NEXT REGISTER UPDATE
     *
     * @(posedge clk) suspends execution
     * until the next rising clock edge.
     *
     * The additional #1 delay allows the
     * DUT's nonblocking assignments and
     * continuous assignments to settle
     * before checking the outputs.
     */

    task automatic tick();

        begin

            @(posedge clk);
            #1;

        end

    endtask

    /*
     * VERIFY A TEST CONDITION
     *
     * A task is similar to a procedural
     * function in C, but unlike a Verilog
     * function, it may contain timing
     * controls and simulation delays.
     *
     * The automatic keyword gives each
     * invocation its own local storage.
     *
     * The === operator is case equality.
     * It compares X and Z states explicitly.
     *
     * An unknown condition must not be
     * counted as a successful test.
     */

    task automatic verify(

        input logic  condition,
        input string description

    );

        begin

            tests_total = tests_total + 1;

            if (condition === 1'b1) begin

                tests_passed = tests_passed + 1;

                $display(
                    "PASS: %s",
                    description
                );

            end else begin

                tests_failed = tests_failed + 1;

                $display(
                    "FAIL: %s",
                    description
                );

                $display(
                    "  IR=%02h PC=%04h CS=%02h DS=%02h",
                    ir, pc, cs, ds
                );

                $display(
                    "  ES=%02h FLAGS=%02h TEMP1=%04h",
                    es, flags, temp1
                );

            end

        end

    endtask

    /*
     * VERIFY COMPLETE REGISTER STATE
     *
     * This checks all seven registers
     * against explicitly supplied values.
     *
     * It is particularly useful for
     * verifying that an operation affecting
     * one register does not accidentally
     * modify another.
     */

    task automatic verify_registers(

        input logic [7:0]  expected_ir,
        input logic [15:0] expected_pc,
        input logic [7:0]  expected_cs,
        input logic [7:0]  expected_ds,
        input logic [7:0]  expected_es,
        input logic [7:0]  expected_flags,
        input logic [15:0] expected_temp1,

        input string description

    );

        begin

            verify(

                (ir    === expected_ir)    &&
                (pc    === expected_pc)    &&
                (cs    === expected_cs)    &&
                (ds    === expected_ds)    &&
                (es    === expected_es)    &&
                (flags === expected_flags) &&
                (temp1 === expected_temp1),

                description

            );

        end

    endtask

    /*
     * LOAD PROGRAM COUNTER
     *
     * This helper simplifies the PC
     * boundary and increment tests.
     */

    task automatic load_pc(

        input logic [15:0] value

    );

        begin

            disable_controls();

            pc_din  = value;
            pc_load = 1'b1;

            tick();

            disable_controls();

        end

    endtask

    /*
     * MAIN TEST SEQUENCE
     *
     * An initial block executes once
     * when simulation begins.
     *
     * This is testbench procedural code,
     * not synthesizable CPU hardware.
     */

    initial begin

        /*
         * Optional VCD waveform output.
         */

        if ($test$plusargs("vcd")) begin

            $dumpfile("build/regs_base.vcd");
            $dumpvars(0, regs_base);

        end

        $display("");
        $display("====================================");
        $display("EX716 CPU REGISTER TESTS");
        $display("====================================");

        /*
         * Initialize testbench inputs.
         */

        reset = 1'b0;

        disable_controls();

        ir_din    = 8'h00;
        pc_din    = 16'h0000;
        cs_din    = 8'h00;
        ds_din    = 8'h00;
        es_din    = 8'h00;
        flags_din = 4'h0;
        temp1_din = 16'h0000;

        /*
         * GROUP 1: INITIAL RESET
         */

        $display("");
        $display("--- Initial Reset ---");

        reset = 1'b1;

        tick();

        verify_registers(

            8'h00,
            16'h0000,
            8'h00,
            8'h00,
            8'h00,
            8'h00,
            16'h0000,

            "All registers reset to zero"

        );

        verify(

            instruction_address === 24'h000000,

            "Reset instruction address is 000000"

        );

        reset = 1'b0;

        /*
         * GROUP 2: INDEPENDENT REGISTER LOADS
         *
         * Load one register at a time.
         * Verify that every other register
         * retains its previous value.
         */

        $display("");
        $display("--- Independent Register Loads ---");

        ir_din  = 8'hA5;
        ir_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hA5, 16'h0000,
            8'h00, 8'h00, 8'h00,
            8'h00, 16'h0000,

            "Load IR independently"

        );

        pc_din  = 16'h1234;
        pc_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hA5, 16'h1234,
            8'h00, 8'h00, 8'h00,
            8'h00, 16'h0000,

            "Load PC independently"

        );

        cs_din  = 8'h12;
        cs_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hA5, 16'h1234,
            8'h12, 8'h00, 8'h00,
            8'h00, 16'h0000,

            "Load CS independently"

        );

        ds_din  = 8'h34;
        ds_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hA5, 16'h1234,
            8'h12, 8'h34, 8'h00,
            8'h00, 16'h0000,

            "Load DS independently"

        );

        es_din  = 8'h56;
        es_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hA5, 16'h1234,
            8'h12, 8'h34, 8'h56,
            8'h00, 16'h0000,

            "Load ES independently"

        );

        flags_din  = 4'hB;
        flags_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hA5, 16'h1234,
            8'h12, 8'h34, 8'h56,
            8'h0B, 16'h0000,

            "Load arithmetic flags independently"

        );

        temp1_din  = 16'hBEEF;
        temp1_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hA5, 16'h1234,
            8'h12, 8'h34, 8'h56,
            8'h0B, 16'hBEEF,

            "Load TEMP1 independently"

        );

        /*
         * GROUP 3: REGISTER RETENTION
         *
         * Change every data input without
         * enabling any register loads.
         *
         * None of the stored register
         * values should change.
         */

        $display("");
        $display("--- Register Retention ---");

        ir_din    = 8'hFF;
        pc_din    = 16'hFFFF;
        cs_din    = 8'hFF;
        ds_din    = 8'hFF;
        es_din    = 8'hFF;
        flags_din = 4'hF;
        temp1_din = 16'hFFFF;

        /*
         * repeat executes the following
         * statement a fixed number of times.
         */

        repeat (4) tick();

        verify_registers(

            8'hA5, 16'h1234,
            8'h12, 8'h34, 8'h56,
            8'h0B, 16'hBEEF,

            "Disabled registers retain their values"

        );

        /*
         * GROUP 4: CONCURRENT REGISTER LOADS
         *
         * Assert every load enable before
         * the same rising clock edge.
         */

        $display("");
        $display("--- Concurrent Register Loads ---");

        ir_din    = 8'hC3;
        pc_din    = 16'h2000;
        cs_din    = 8'hAB;
        ds_din    = 8'hCD;
        es_din    = 8'hEF;
        flags_din = 4'h5;
        temp1_din = 16'hCAFE;

        ir_load    = 1'b1;
        pc_load    = 1'b1;
        cs_load    = 1'b1;
        ds_load    = 1'b1;
        es_load    = 1'b1;
        flags_load = 1'b1;
        temp1_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hC3, 16'h2000,
            8'hAB, 8'hCD, 8'hEF,
            8'h05, 16'hCAFE,

            "All registers load on the same edge"

        );

        verify(

            instruction_address === 24'hAB2000,

            "Combined CS:PC address"

        );

        /*
         * GROUP 5: PC INCREMENT OPERATIONS
         */

        $display("");
        $display("--- PC Increment Operations ---");

        pc_inc1 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h2001,

            "PC increment by one"

        );

        pc_inc2 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h2003,

            "PC increment by two"

        );

        /*
         * Hold increment enable across
         * several clock cycles.
         */

        pc_inc1 = 1'b1;

        repeat (5) tick();

        disable_controls();

        verify(

            pc === 16'h2008,

            "Five consecutive PC increments"

        );

        /*
         * GROUP 6: PC BOUNDARY WRAPPING
         */

        $display("");
        $display("--- PC Boundary Wrapping ---");

        load_pc(16'hFFFF);

        pc_inc1 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h0000,

            "FFFF + 1 wraps to 0000"

        );

        verify(

            cs === 8'hAB,

            "CS unchanged after PC increment overflow"

        );

        verify(

            instruction_address === 24'hAB0000,

            "Instruction address wraps within segment"

        );

        load_pc(16'hFFFE);

        pc_inc2 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h0000,

            "FFFE + 2 wraps to 0000"

        );

        load_pc(16'hFFFF);

        pc_inc2 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h0001,

            "FFFF + 2 wraps to 0001"

        );

        verify(

            instruction_address === 24'hAB0001,

            "Segment isolation after two-byte increment"

        );

        /*
         * GROUP 7: PC CONTROL PRIORITY
         *
         * These combinations should not
         * normally be generated by the
         * execution controller.
         *
         * Nevertheless, the hardware
         * defines deterministic behavior.
         */

        $display("");
        $display("--- PC Control Priority ---");

        load_pc(16'h1000);

        pc_inc1 = 1'b1;
        pc_inc2 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h1002,

            "Increment two overrides increment one"

        );

        pc_din  = 16'h3456;
        pc_load = 1'b1;
        pc_inc1 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h3456,

            "PC load overrides increment one"

        );

        pc_din  = 16'h789A;
        pc_load = 1'b1;
        pc_inc2 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h789A,

            "PC load overrides increment two"

        );

        pc_din  = 16'h4321;
        pc_load = 1'b1;
        pc_inc1 = 1'b1;
        pc_inc2 = 1'b1;

        tick();
        disable_controls();

        verify(

            pc === 16'h4321,

            "PC load overrides both increments"

        );

        /*
         * GROUP 8: INSTRUCTION FETCH
         *
         * Simulate the simultaneous loading
         * of an instruction opcode and
         * advancing the program counter.
         */

        $display("");
        $display("--- Instruction Fetch Simulation ---");

        load_pc(16'h3000);

        ir_din  = 8'h76;
        ir_load = 1'b1;
        pc_inc1 = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'h76, 16'h3001,
            8'hAB, 8'hCD, 8'hEF,
            8'h05, 16'hCAFE,

            "Fetch opcode and increment PC concurrently"

        );

        /*
         * Simulate fetching a 16-bit
         * instruction operand.
         */

        temp1_din  = 16'h5678;
        temp1_load = 1'b1;
        pc_inc2    = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'h76, 16'h3003,
            8'hAB, 8'hCD, 8'hEF,
            8'h05, 16'h5678,

            "Fetch word operand and increment PC"

        );

        /*
         * GROUP 9: FAR ADDRESS LOAD
         *
         * Simultaneously load CS and PC.
         *
         * This models the register update
         * required by a far jump.
         */

        $display("");
        $display("--- Far Address Load ---");

        cs_din  = 8'h42;
        pc_din  = 16'h9876;

        cs_load = 1'b1;
        pc_load = 1'b1;

        tick();
        disable_controls();

        verify(

            instruction_address === 24'h429876,

            "Simultaneous CS and PC load"

        );

        /*
         * GROUP 10: ALL FLAG COMBINATIONS
         *
         * Test every possible four-bit
         * arithmetic flag combination.
         *
         * The for loop declares a local
         * integer named i.
         *
         * i[3:0] selects the lowest four
         * bits of that integer.
         *
         * $sformatf constructs a formatted
         * string, similar to sprintf in C.
         */

        $display("");
        $display("--- Arithmetic Flag Combinations ---");

        for (integer i = 0; i < 16; i = i + 1) begin

            flags_din  = i[3:0];
            flags_load = 1'b1;

            tick();
            disable_controls();

            verify(

                flags === {4'h0, i[3:0]},

                $sformatf(
                    "Arithmetic flags = %01h",
                    i[3:0]
                )

            );

            verify(

                flags[7:4] === 4'h0,

                $sformatf(
                    "Protected flags remain zero (%01h)",
                    i[3:0]
                )

            );

        end

        /*
         * Verify that changing the flag
         * input without enabling the load
         * does not change stored flags.
         */

        flags_din = 4'h0;

        tick();

        verify(

            flags === 8'h0F,

            "Arithmetic flags retain stored value"

        );

        /*
         * GROUP 11: MAXIMUM REGISTER VALUES
         */

        $display("");
        $display("--- Maximum Register Values ---");

        ir_din    = 8'hFF;
        pc_din    = 16'hFFFF;
        cs_din    = 8'hFF;
        ds_din    = 8'hFF;
        es_din    = 8'hFF;
        flags_din = 4'hF;
        temp1_din = 16'hFFFF;

        ir_load    = 1'b1;
        pc_load    = 1'b1;
        cs_load    = 1'b1;
        ds_load    = 1'b1;
        es_load    = 1'b1;
        flags_load = 1'b1;
        temp1_load = 1'b1;

        tick();
        disable_controls();

        verify_registers(

            8'hFF, 16'hFFFF,
            8'hFF, 8'hFF, 8'hFF,
            8'h0F, 16'hFFFF,

            "All writable register bits can be set"

        );

        verify(

            instruction_address === 24'hFFFFFF,

            "Maximum 24-bit instruction address"

        );

        /*
         * GROUP 12: SYNCHRONOUS RESET
         *
         * Assert reset at the falling
         * clock edge.
         *
         * Verify that register contents
         * remain unchanged before the
         * next rising clock edge.
         */

        $display("");
        $display("--- Synchronous Reset and Priority ---");

        @(negedge clk);

        reset = 1'b1;

        #1;

        verify_registers(

            8'hFF, 16'hFFFF,
            8'hFF, 8'hFF, 8'hFF,
            8'h0F, 16'hFFFF,

            "Reset does not act before rising edge"

        );

        /*
         * Assert every possible register
         * update control while reset is
         * active.
         */

        ir_load    = 1'b1;
        pc_load    = 1'b1;
        pc_inc1    = 1'b1;
        pc_inc2    = 1'b1;
        cs_load    = 1'b1;
        ds_load    = 1'b1;
        es_load    = 1'b1;
        flags_load = 1'b1;
        temp1_load = 1'b1;

        tick();

        verify_registers(

            8'h00, 16'h0000,
            8'h00, 8'h00, 8'h00,
            8'h00, 16'h0000,

            "Reset overrides all register controls"

        );

        /*
         * Verify that reset continues
         * to override the active controls.
         */

        tick();

        verify_registers(

            8'h00, 16'h0000,
            8'h00, 8'h00, 8'h00,
            8'h00, 16'h0000,

            "Registers remain zero while reset active"

        );

        reset = 1'b0;

        disable_controls();

        tick();

        verify_registers(

            8'h00, 16'h0000,
            8'h00, 8'h00, 8'h00,
            8'h00, 16'h0000,

            "Registers retain reset state"

        );

        /*
         * FINAL TEST REPORT
         */

        $display("");
        $display("====================================");
        $display("CPU REGISTER TEST SUMMARY");
        $display("====================================");
        $display("Total tests : %0d", tests_total);
        $display("Passed      : %0d", tests_passed);
        $display("Failed      : %0d", tests_failed);
        $display("====================================");

        if (tests_failed != 0)
            $fatal(1, "CPU register tests failed");

        else begin

            $display("ALL CPU REGISTER TESTS PASSED");
            $finish;

        end

    end

endmodule

