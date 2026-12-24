`timescale 1ns/1ps

/*
 * bram_init.sv
 *
 * Verify initialized BRAM contents through
 * the EX716 memory transaction controller.
 *
 * No memory writes are needed before
 * the initial read tests.
 */

module bram_init;

    logic clk;
    logic reset;

    logic        mem_req;
    logic [1:0]  mem_op;
    logic [23:0] mem_addr;
    logic [15:0] mem_din;

    logic [15:0] mem_dout;
    logic        mem_ready;
    logic        mem_error;

    localparam logic [1:0] MEM_READ8   = 2'b00;
    localparam logic [1:0] MEM_READ16  = 2'b01;
    localparam logic [1:0] MEM_WRITE16 = 2'b10;

    integer passed = 0;
    integer failed = 0;

    /*
     * Instantiate memory_bus with non-default
     * initialization parameters.
     *
     * memory_bus passes these parameters
     * through to its internal BRAM instance.
     */

    memory_bus #(

        .INIT_EVEN("build/init_test_even.hex"),
        .INIT_ODD("build/init_test_odd.hex")

    ) dut (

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

    initial clk = 1'b0;

    always #5 clk = ~clk;

    task automatic tick();

        @(posedge clk);
        #1;

    endtask

    /*
     * Execute one memory transaction
     * and verify the response.
     */

    task automatic access_memory(

        input logic [1:0] operation,
        input logic [23:0] address,
        input logic [15:0] write_data,
        input logic [15:0] expected,
        input string description

    );

        integer cycles;

        @(negedge clk);

        mem_op   = operation;
        mem_addr = address;
        mem_din  = write_data;
        mem_req  = 1'b1;

        cycles = 0;

        do begin

            tick();

            cycles = cycles + 1;

            if (cycles >= 32 &&
                mem_ready !== 1'b1)

                $fatal(1, "Memory timeout");

        end while (mem_ready !== 1'b1);

        if (mem_error === 1'b0 &&
            mem_dout === expected) begin

            passed = passed + 1;

            $display(
                "PASS: %s ADDR=%06h DATA=%04h",
                description, address, mem_dout
            );

        end else begin

            failed = failed + 1;

            $display(
                "FAIL: %s ADDR=%06h EXPECT=%04h ACTUAL=%04h ERROR=%b",
                description, address,
                expected, mem_dout, mem_error
            );

        end

        @(negedge clk);

        mem_req = 1'b0;

        tick();

        if (mem_ready !== 1'b0)
            $fatal(1, "Response failed to release");

    endtask

    initial begin

        if ($test$plusargs("vcd")) begin

            $dumpfile("build/bram_init.vcd");
            $dumpvars(0, bram_init);

        end

        reset    = 1'b1;
        mem_req  = 1'b0;
        mem_op   = MEM_READ16;
        mem_addr = 24'h000000;
        mem_din  = 16'h0000;

        repeat (2) tick();

        reset = 1'b0;

        tick();

        $display("");
        $display("====================================");
        $display("BRAM INITIALIZATION TESTS");
        $display("====================================");

        /*
         * GROUP 1
         *
         * Verify initialized aligned words.
         */

        access_memory(
            MEM_READ16, 24'h000000,
            16'h0000, 16'h3412,
            "First initialized word"
        );

        access_memory(
            MEM_READ16, 24'h000002,
            16'h0000, 16'h7856,
            "Second initialized word"
        );

        access_memory(
            MEM_READ16, 24'h000004,
            16'h0000, 16'hBC9A,
            "Third initialized word"
        );

        access_memory(
            MEM_READ16, 24'h000006,
            16'h0000, 16'hF0DE,
            "Fourth initialized word"
        );

        /*
         * GROUP 2
         *
         * Verify unaligned words and bytes.
         */

        access_memory(
            MEM_READ16, 24'h000001,
            16'h0000, 16'h5634,
            "Unaligned initialized word"
        );

        access_memory(
            MEM_READ8, 24'h000000,
            16'h0000, 16'h0012,
            "Initialized even byte"
        );

        access_memory(
            MEM_READ8, 24'h000001,
            16'h0000, 16'h0034,
            "Initialized odd byte"
        );

        /*
         * GROUP 3
         *
         * Verify the full address range.
         */

        access_memory(
            MEM_READ16, 24'h001000,
            16'h0000, 16'h0000,
            "Zero-filled memory"
        );

        access_memory(
            MEM_READ16, 24'h008000,
            16'h0000, 16'hCAFE,
            "Upper half initialized word"
        );

        access_memory(
            MEM_READ16, 24'h00FFFE,
            16'h0000, 16'hBEEF,
            "Last aligned initialized word"
        );

        access_memory(
            MEM_READ16, 24'h00FFFF,
            16'h0000, 16'h12BE,
            "Wrapped initialized word"
        );

        /*
         * GROUP 4
         *
         * Verify that initialized memory
         * remains writable.
         */

        access_memory(
            MEM_WRITE16, 24'h000000,
            16'hABCD, 16'h0000,
            "Overwrite initialized word"
        );

        access_memory(
            MEM_READ16, 24'h000000,
            16'h0000, 16'hABCD,
            "Read modified initialized word"
        );

        /*
         * GROUP 5
         *
         * Reset must not reload the original
         * initialization image.
         */

        @(negedge clk);

        reset = 1'b1;

        tick();

        reset = 1'b0;

        tick();

        access_memory(
            MEM_READ16, 24'h000000,
            16'h0000, 16'hABCD,
            "Modified word survives reset"
        );

        access_memory(
            MEM_READ16, 24'h00FFFF,
            16'h0000, 16'hCDBE,
            "Wrapped word reflects modification"
        );

        $display("");
        $display("====================================");
        $display("BRAM INITIALIZATION SUMMARY");
        $display("====================================");
        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);
        $display("====================================");

        if (failed != 0)
            $fatal(1, "Initialization tests failed");

        $finish;

    end

endmodule

