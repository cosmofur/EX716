`timescale 1ns/1ps

module tb_bram64k;

    logic        clk = 0;
    logic        en = 0;
    logic        we = 0;
    logic [15:0] addr = 0;
    logic [15:0] din = 0;
    logic [15:0] dout;

    integer passed = 0;
    integer failed = 0;

    bram64k dut (
        .clk(clk),
        .en(en),
        .we(we),
        .addr(addr),
        .din(din),
        .dout(dout)
    );

    // 25 MHz clock.
    always #20 clk = ~clk;

    // Write a 16-bit word at any byte address.
    task automatic write_mem(
        input logic [15:0] address,
        input logic [15:0] value
    );

        // Present inputs on the falling clock edge.
        // This allows signals to settle before the
        // rising edge that performs the memory write.

        @(negedge clk);
        en   = 1;
        addr = address;
        din  = value;
        we   = 1'b1;

        @(posedge clk);
        #1;
    endtask

    task automatic check_mem(
        input logic [15:0] address,
        input logic [15:0] expected,
        input string description
    );
        @(negedge clk);
        en   = 1;
        addr = address;
        we   = 0;

        @(posedge clk);
        #1;

        if (dout === expected) begin
            passed++;
            $display("PASS: %s", description);
        end else begin
            failed++;
            $display(
                "FAIL: %s addr=%04h expected=%04h actual=%04h",
                description, address, expected, dout
            );
        end
    endtask

    initial begin

        $dumpfile("build/bram64k.vcd");
        $dumpvars(0, tb_bram64k);

        // Initialize test region.
        write_mem(16'h0000, 16'h0000);
        write_mem(16'h0002, 16'h0000);
        write_mem(16'hFFFE, 16'h0000);

        // Aligned word operations.
        write_mem(16'h0000, 16'h1234);
        check_mem(16'h0000, 16'h1234, "Aligned word");

        write_mem(16'h0002, 16'h5678);
        check_mem(16'h0002, 16'h5678, "Second aligned word");

        // Unaligned read.
        check_mem(16'h0001, 16'h7812, "Unaligned read");

        // Unaligned write.
        write_mem(16'h0001, 16'hABCD);
        check_mem(16'h0001, 16'hABCD, "Unaligned write");
        check_mem(16'h0000, 16'hCD34, "Adjacent lower word");
        check_mem(16'h0002, 16'h56AB, "Adjacent upper word");

        // Segment boundary wrapping.
        // Low byte EF is stored at FFFF
        // High byte BE wraps to 0000
        // Byte CD at 0001 remains unchanged.
        write_mem(16'hFFFF, 16'hBEEF);

        check_mem(16'hFFFF, 16'hBEEF, "Wrapped word");
        check_mem(16'hFFFE, 16'hEF00, "Last aligned word");
        check_mem(16'h0000, 16'hCDBE, "Wrapped high byte");

        // Check for upper address aliasing.
        write_mem(16'h8000, 16'hCAFE);
        check_mem(16'h8000, 16'hCAFE, "Upper half memory");
        check_mem(16'h0000, 16'hCDBE, "No address aliasing");

        // Disabled memory must not accept writes.
        @(negedge clk);
        en   = 0;
        addr = 16'h0000;
        din  = 16'hFFFF;
        we   = 2'b11;

        @(posedge clk);
        #1;

        check_mem(16'h0000, 16'hcdbe, "Disabled write");

        $display("");
        $display("============================");
        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);
        $display("============================");

        if (failed != 0)
            $fatal(1, "Memory regression failed");

        $finish;
    end

endmodule

