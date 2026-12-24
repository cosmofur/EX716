`timescale 1ns/1ps

/*
 * memory_base.sv
 *
 * EX716-24 memory bus regression tests.
 *
 * Tests memory data, transaction timing,
 * request retention, address wrapping,
 * error handling and reset behavior.
 */

module memory_base;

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
     * Internal memory operation selectors.
     */

    localparam logic [1:0] MEM_READ8   = 2'b00;
    localparam logic [1:0] MEM_READ16  = 2'b01;
    localparam logic [1:0] MEM_WRITE16 = 2'b10;
    localparam logic [1:0] MEM_INVALID = 2'b11;

    integer tests_total  = 0;
    integer tests_passed = 0;
    integer tests_failed = 0;

    /*
     * Counts actual BRAM write cycles.
     *
     * This allows us to verify that holding
     * a write request does not repeatedly
     * write to memory.
     */

    integer bram_write_count = 0;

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
     * Free-running 100 MHz simulation clock.
     */

    initial clk = 1'b0;

    always #5 clk = ~clk;

    /*
     * Monitor physical BRAM write operations.
     *
     * dut.bram_en and dut.bram_we are
     * hierarchical references.
     *
     * They allow the testbench to examine
     * internal signals inside the DUT,
     * even though those signals are not
     * exposed through its module ports.
     *
     * This is useful for simulation and
     * verification.
     */

    always @(posedge clk) begin

        if (dut.bram_en && dut.bram_we)
            bram_write_count = bram_write_count + 1;

    end

    /*
     * Advance to the next rising edge,
     * then allow nonblocking assignments
     * to settle.
     */

    task automatic tick();

        @(posedge clk);
        #1;

    endtask

    /*
     * Verify a test condition.
     *
     * Unknown X or Z values count as failures.
     */

    task automatic verify(

        input logic condition,
        input string description

    );

        tests_total = tests_total + 1;

        if (condition === 1'b1) begin

            tests_passed = tests_passed + 1;
            $display("PASS: %s", description);

        end else begin

            tests_failed = tests_failed + 1;
            $display("FAIL: %s", description);

            $display(
                "  REQ=%b OP=%b ADDR=%06h DIN=%04h",
                mem_req, mem_op, mem_addr, mem_din
            );

            $display(
                "  READY=%b ERROR=%b DOUT=%04h STATE=%b",
                mem_ready, mem_error, mem_dout,
                dut.state_q
            );

        end

    endtask

    /*
     * Reset the memory transaction controller.
     *
     * Reset does NOT erase BRAM contents.
     */

    task automatic reset_bus();

        mem_req = 1'b0;
        reset   = 1'b1;

        tick();

        reset = 1'b0;

        verify(
            mem_ready === 1'b0 &&
            mem_error === 1'b0 &&
            mem_dout  === 16'h0000,
            "Memory bus reset to idle"
        );

    endtask

    /*
     * Execute a complete memory transaction.
     *
     * The task waits for mem_ready rather
     * than assuming a fixed memory latency.
     *
     * This same approach can be reused
     * when external SDRAM is implemented.
     *
     * A timeout prevents a broken memory
     * controller from hanging the simulation.
     */

    task automatic transaction(

        input logic [1:0]  operation,
        input logic [23:0] address,
        input logic [15:0] write_data,
        input logic [15:0] expected_data,
        input logic        expected_error,
        input string       description

    );

        integer cycles;

        mem_op   = operation;
        mem_addr = address;
        mem_din  = write_data;
        mem_req  = 1'b1;

        cycles = 0;

        /*
         * do...while executes its body
         * at least once.
         *
         * We must allow at least one clock
         * edge for the request to be accepted.
         */

        do begin

            tick();
            cycles = cycles + 1;

            if (cycles >= 32 &&
                mem_ready !== 1'b1)

                $fatal(
                    1,
                    "Memory transaction timeout: %s",
                    description
                );

        end while (mem_ready !== 1'b1);

        verify(

            mem_error === expected_error &&
            mem_dout  === expected_data,

            description

        );

        /*
         * Release the request.
         *
         * The controller must observe
         * mem_req low at a rising edge
         * before accepting another request.
         */

        mem_req = 1'b0;

        tick();

        verify(

            mem_ready === 1'b0 &&
            mem_error === 1'b0 &&
            mem_dout  === 16'h0000,

            $sformatf(
                "%s: response released",
                description
            )

        );

    endtask

    /*
     * Specialized transaction helpers.
     *
     * These reduce repetition in the
     * main test sequence.
     */

    task automatic write_word(

        input logic [23:0] address,
        input logic [15:0] value,
        input string description

    );

        transaction(
            MEM_WRITE16,
            address,
            value,
            16'h0000,
            1'b0,
            description
        );

    endtask

    task automatic read_word(

        input logic [23:0] address,
        input logic [15:0] expected,
        input string description

    );

        transaction(
            MEM_READ16,
            address,
            16'h0000,
            expected,
            1'b0,
            description
        );

    endtask

    task automatic read_byte(

        input logic [23:0] address,
        input logic [7:0] expected,
        input string description

    );

        transaction(
            MEM_READ8,
            address,
            16'h0000,
            {8'h00, expected},
            1'b0,
            description
        );

    endtask

    /*
     * MAIN TEST SEQUENCE
     */

    initial begin

        /*
         * Local variables used by the
         * main test sequence.
         */

        integer writes_before;

        if ($test$plusargs("vcd")) begin

            $dumpfile("build/memory_base.vcd");
            $dumpvars(0, memory_base);

        end

        reset    = 1'b0;
        mem_req  = 1'b0;
        mem_op   = MEM_READ16;
        mem_addr = 24'h000000;
        mem_din  = 16'h0000;

        $display("");
        $display("====================================");
        $display("EX716 MEMORY BUS TESTS");
        $display("====================================");

        /*
         * GROUP 1: RESET AND IDLE
         */

        $display("");
        $display("--- Reset and Idle ---");

        reset_bus();

        writes_before = bram_write_count;

        repeat (4) tick();

        verify(
            mem_ready === 1'b0,
            "No response without request"
        );

        verify(
            bram_write_count == writes_before,
            "No BRAM writes while idle"
        );

        /*
         * GROUP 2: ALIGNED WORD ACCESS
         *
         * Initialize memory before reading.
         * BRAM contents are otherwise undefined.
         */

        $display("");
        $display("--- Aligned Word Access ---");

        write_word(
            24'h001000, 16'h1234,
            "Write 1234 at 1000"
        );

        write_word(
            24'h001002, 16'h5678,
            "Write 5678 at 1002"
        );

        read_word(
            24'h001000, 16'h1234,
            "Read aligned word at 1000"
        );

        read_word(
            24'h001002, 16'h5678,
            "Read aligned word at 1002"
        );

        /*
         * GROUP 3: BYTE READS
         *
         * Memory layout is little-endian.
         *
         * Address 1000 = 34
         * Address 1001 = 12
         * Address 1002 = 78
         * Address 1003 = 56
         */

        $display("");
        $display("--- Byte Reads ---");

        read_byte(
            24'h001000, 8'h34,
            "Read byte at even address"
        );

        read_byte(
            24'h001001, 8'h12,
            "Read byte at odd address"
        );

        read_byte(
            24'h001002, 8'h78,
            "Read next even byte"
        );

        read_byte(
            24'h001003, 8'h56,
            "Read next odd byte"
        );

        /*
         * GROUP 4: UNALIGNED WORD ACCESS
         */

        $display("");
        $display("--- Unaligned Word Access ---");

        read_word(
            24'h001001, 16'h7812,
            "Unaligned word read"
        );

        write_word(
            24'h001001, 16'hABCD,
            "Unaligned word write"
        );

        read_word(
            24'h001001, 16'hABCD,
            "Read back unaligned word"
        );

        read_word(
            24'h001000, 16'hCD34,
            "Adjacent lower word preserved"
        );

        read_word(
            24'h001002, 16'h56AB,
            "Adjacent upper word preserved"
        );

        /*
         * GROUP 5: SEGMENT BOUNDARY WRAPPING
         *
         * A word at FFFF uses:
         *
         *     Low byte  at FFFF
         *     High byte at 0000
         *
         * It must not cross into segment 1.
         */

        $display("");
        $display("--- Segment Boundary Wrapping ---");

        write_word(
            24'h000000, 16'h1234,
            "Initialize beginning of segment"
        );

        write_word(
            24'h00FFFE, 16'h5678,
            "Initialize end of segment"
        );

        write_word(
            24'h00FFFF, 16'hBEEF,
            "Write word across segment boundary"
        );

        read_word(
            24'h00FFFF, 16'hBEEF,
            "Read wrapped word"
        );

        read_word(
            24'h00FFFE, 16'hEF78,
            "Verify last aligned word"
        );

        read_word(
            24'h000000, 16'h12BE,
            "Verify wrapped high byte"
        );

        read_byte(
            24'h00FFFF, 8'hEF,
            "Read byte at FFFF"
        );

        read_byte(
            24'h000000, 8'hBE,
            "Read byte at 0000"
        );

        /*
         * GROUP 6: UNSUPPORTED SEGMENTS
         *
         * These requests must report errors
         * without accessing segment-zero RAM.
         */

        $display("");
        $display("--- Unsupported Segments ---");

        writes_before = bram_write_count;

        transaction(
            MEM_READ16,
            24'h011000,
            16'h0000,
            16'h0000,
            1'b1,
            "Reject segment 1 read"
        );

        transaction(
            MEM_READ8,
            24'h801000,
            16'h0000,
            16'h0000,
            1'b1,
            "Reject segment 128 byte read"
        );

        transaction(
            MEM_WRITE16,
            24'hFF1000,
            16'hFFFF,
            16'h0000,
            1'b1,
            "Reject segment 255 write"
        );

        verify(
            bram_write_count == writes_before,
            "Unsupported segments cause no writes"
        );

        read_word(
            24'h001000, 16'hCD34,
            "Unsupported write did not alias BRAM"
        );

        /*
         * GROUP 7: INVALID OPERATION
         */

        $display("");
        $display("--- Invalid Operation ---");

        writes_before = bram_write_count;

        transaction(
            MEM_INVALID,
            24'h001000,
            16'hFFFF,
            16'h0000,
            1'b1,
            "Reject reserved memory operation"
        );

        verify(
            bram_write_count == writes_before,
            "Invalid operation causes no writes"
        );

        read_word(
            24'h001000, 16'hCD34,
            "Memory unchanged after invalid operation"
        );

        /*
         * GROUP 8: EXACT BRAM TIMING
         *
         * This group deliberately tests
         * the current controller's exact
         * clock-cycle behavior.
         */

        $display("");
        $display("--- Transaction Timing ---");

        mem_op   = MEM_READ16;
        mem_addr = 24'h001000;
        mem_req  = 1'b1;

        #1;

        verify(
            mem_ready === 1'b0,
            "Request does not complete asynchronously"
        );

        tick();

        verify(
            mem_ready === 1'b0 &&
            dut.bram_en === 1'b1,
            "First edge captures request"
        );

        tick();

        verify(
            mem_ready === 1'b1 &&
            mem_error === 1'b0 &&
            mem_dout  === 16'hCD34,
            "Second edge completes BRAM read"
        );

        verify(
            dut.bram_en === 1'b0,
            "BRAM disabled during response"
        );

        /*
         * Hold the response for three
         * additional clock cycles.
         */

        repeat (3) tick();

        verify(
            mem_ready === 1'b1 &&
            mem_dout  === 16'hCD34,
            "Read response remains stable"
        );

        mem_req = 1'b0;

        tick();

        verify(
            mem_ready === 1'b0,
            "Response clears after request release"
        );

        /*
         * GROUP 9: HELD WRITE REQUEST
         *
         * Holding mem_req high must not
         * execute the same write repeatedly.
         */

        $display("");
        $display("--- Held Write Request ---");

        writes_before = bram_write_count;

        mem_op   = MEM_WRITE16;
        mem_addr = 24'h002000;
        mem_din  = 16'hCAFE;
        mem_req  = 1'b1;

        tick();
        tick();

        verify(
            mem_ready === 1'b1 &&
            mem_error === 1'b0,
            "Held write completes"
        );

        repeat (5) tick();

        verify(
            mem_ready === 1'b1,
            "Write response remains asserted"
        );

        verify(
            bram_write_count == writes_before + 1,
            "Held request performs exactly one write"
        );

        mem_req = 1'b0;

        tick();

        read_word(
            24'h002000, 16'hCAFE,
            "Verify held write contents"
        );

        /*
         * GROUP 10: LATCHED TRANSACTION INPUTS
         *
         * Deliberately violate the normal
         * stable-input protocol after the
         * request has been captured.
         *
         * Verify that the controller uses
         * its latched transaction registers.
         */

        $display("");
        $display("--- Latched Transaction Inputs ---");

        write_word(
            24'h003002, 16'h2222,
            "Initialize alternate address"
        );

        mem_op   = MEM_WRITE16;
        mem_addr = 24'h003000;
        mem_din  = 16'h1111;
        mem_req  = 1'b1;

        tick();

        /*
         * Request has now been captured.
         * Change the external inputs.
         */

        mem_op   = MEM_READ8;
        mem_addr = 24'h003002;
        mem_din  = 16'hFFFF;

        tick();

        verify(
            mem_ready === 1'b1 &&
            mem_error === 1'b0,
            "Captured transaction completes"
        );

        mem_req = 1'b0;

        tick();

        read_word(
            24'h003000, 16'h1111,
            "Original address and data were latched"
        );

        read_word(
            24'h003002, 16'h2222,
            "Changed address was not accessed"
        );

        /*
         * GROUP 11: RESET DURING ACCESS
         *
         * Reset is asserted after the
         * write request has been captured
         * but before the BRAM write edge.
         */

        $display("");
        $display("--- Reset During Access ---");

        write_word(
            24'h004000, 16'hAAAA,
            "Initialize reset test location"
        );

        writes_before = bram_write_count;

        mem_op   = MEM_WRITE16;
        mem_addr = 24'h004000;
        mem_din  = 16'hBBBB;
        mem_req  = 1'b1;

        tick();

        reset = 1'b1;

        tick();

        verify(
            bram_write_count == writes_before,
            "Reset cancels pending BRAM write"
        );

        verify(
            mem_ready === 1'b0 &&
            mem_error === 1'b0,
            "Reset cancels pending transaction"
        );

        mem_req = 1'b0;
        reset   = 1'b0;

        tick();

        read_word(
            24'h004000, 16'hAAAA,
            "Cancelled write did not modify memory"
        );

        /*
         * GROUP 12: RESET DURING RESPONSE
         *
         * A completed write is not undone
         * by resetting the controller.
         */

        $display("");
        $display("--- Reset During Response ---");

        mem_op   = MEM_WRITE16;
        mem_addr = 24'h004002;
        mem_din  = 16'hDEAD;
        mem_req  = 1'b1;

        tick();
        tick();

        verify(
            mem_ready === 1'b1,
            "Write completed before reset"
        );

        reset = 1'b1;

        tick();

        verify(
            mem_ready === 1'b0,
            "Reset clears completed response"
        );

        mem_req = 1'b0;
        reset   = 1'b0;

        tick();

        read_word(
            24'h004002, 16'hDEAD,
            "Completed write survives reset"
        );

        /*
         * GROUP 13: MEMORY RETENTION
         */

        $display("");
        $display("--- Memory Retention ---");

        reset_bus();

        read_word(
            24'h001000, 16'hCD34,
            "Earlier memory survives controller reset"
        );

        read_word(
            24'h00FFFF, 16'hBEEF,
            "Wrapped word survives controller reset"
        );

        /*
         * FINAL REPORT
         */

        $display("");
        $display("====================================");
        $display("MEMORY BUS TEST SUMMARY");
        $display("====================================");
        $display("Total tests : %0d", tests_total);
        $display("Passed      : %0d", tests_passed);
        $display("Failed      : %0d", tests_failed);
        $display("BRAM writes : %0d", bram_write_count);
        $display("====================================");

        if (tests_failed != 0)

            $fatal(1, "Memory bus tests failed");

        else begin

            $display("ALL MEMORY BUS TESTS PASSED");
            $finish;

        end

    end

endmodule

