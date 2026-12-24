`timescale 1ns/1ps

/*
 * memory_visual.sv
 *
 * Short memory bus demonstration for GTKWave.
 *
 * Generates a VCD file automatically.
 *
 * Demonstrates:
 *
 *     Aligned word writes
 *     Aligned word reads
 *     Byte reads
 *     Unaligned word reads
 *     Held requests
 *     Invalid segment access
 */

module memory_visual;

    logic clk;
    logic reset;

    logic        mem_req;
    logic [1:0]  mem_op;
    logic [23:0] mem_addr;
    logic [15:0] mem_din;

    logic [15:0] mem_dout;
    logic        mem_ready;
    logic        mem_error;

    /*
     * Testbench-only phase indicator.
     *
     * This is not part of the memory
     * controller hardware.
     *
     * GTKWave can translate these values
     * into descriptive text labels.
     */

    logic [3:0] phase;

    localparam logic [1:0] MEM_READ8   = 2'b00;
    localparam logic [1:0] MEM_READ16  = 2'b01;
    localparam logic [1:0] MEM_WRITE16 = 2'b10;

    memory_bus dut (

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

    /*
     * Continuous simulation clock.
     */

    initial clk = 1'b0;

    always #5 clk = ~clk;

    task automatic tick();

        @(posedge clk);
        #1;

    endtask

    /*
     * Perform one transaction.
     *
     * hold_cycles specifies how many
     * additional clock cycles the request
     * remains asserted after mem_ready.
     */

    task automatic access_memory(

        input logic [3:0]  phase_number,
        input logic [1:0]  operation,
        input logic [23:0] address,
        input logic [15:0] data,
        input integer      hold_cycles

    );

        integer cycles;

        /*
         * Change request signals at the
         * falling edge of the clock.
         *
         * This makes their setup relative
         * to the next rising edge especially
         * easy to see in GTKWave.
         */

        @(negedge clk);

        phase    = phase_number;
        mem_op   = operation;
        mem_addr = address;
        mem_din  = data;
        mem_req  = 1'b1;

        cycles = 0;

        do begin

            tick();

            cycles = cycles + 1;

            if (cycles >= 32 &&
                mem_ready !== 1'b1)

                $fatal(1, "Memory timeout");

        end while (mem_ready !== 1'b1);

        $display(
            "Phase=%h OP=%b ADDR=%06h DIN=%04h DOUT=%04h ERROR=%b",
            phase, mem_op, mem_addr,
            mem_din, mem_dout, mem_error
        );

        /*
         * Deliberately hold the request
         * if requested by the caller.
         */

        repeat (hold_cycles) tick();

        @(negedge clk);

        mem_req = 1'b0;

        tick();

        /*
         * Leave one additional idle cycle
         * between demonstration operations.
         */

        tick();

    endtask

    initial begin

        $dumpfile("build/memory_visual.vcd");
        $dumpvars(0, memory_visual);

        phase    = 4'h0;
        reset    = 1'b1;
        mem_req  = 1'b0;
        mem_op   = MEM_READ16;
        mem_addr = 24'h000000;
        mem_din  = 16'h0000;

        repeat (2) tick();

        reset = 1'b0;

        tick();

        /*
         * Initialize four adjacent bytes:
         *
         *     1000 = 34
         *     1001 = 12
         *     1002 = 78
         *     1003 = 56
         */

        access_memory(
            4'h1, MEM_WRITE16,
            24'h001000, 16'h1234, 0
        );

        access_memory(
            4'h2, MEM_WRITE16,
            24'h001002, 16'h5678, 0
        );

        /*
         * Aligned word read.
         * Expected result: 1234
         */

        access_memory(
            4'h3, MEM_READ16,
            24'h001000, 16'h0000, 0
        );

        /*
         * Even-address byte read.
         * Expected result: 0034
         */

        access_memory(
            4'h4, MEM_READ8,
            24'h001000, 16'h0000, 0
        );

        /*
         * Odd-address byte read.
         * Expected result: 0012
         */

        access_memory(
            4'h5, MEM_READ8,
            24'h001001, 16'h0000, 0
        );

        /*
         * Unaligned word read.
         * Expected result: 7812
         */

        access_memory(
            4'h6, MEM_READ16,
            24'h001001, 16'h0000, 0
        );

        /*
         * Hold a write request for four
         * additional clock cycles.
         *
         * Observe that bram_we is only
         * asserted during one access cycle.
         */

        access_memory(
            4'h7, MEM_WRITE16,
            24'h002000, 16'hBEEF, 4
        );

        /*
         * Verify held write.
         * Expected result: BEEF
         */

        access_memory(
            4'h8, MEM_READ16,
            24'h002000, 16'h0000, 0
        );

        /*
         * Unsupported external segment.
         *
         * Expected:
         *
         *     mem_ready = 1
         *     mem_error = 1
         *     bram_en   = 0
         */

        access_memory(
            4'h9, MEM_READ16,
            24'h011000, 16'h0000, 0
        );

        phase = 4'hA;

        repeat (3) tick();

        $display("Memory visualization complete");

        $finish;

    end

endmodule

