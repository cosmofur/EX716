/*
 * bram64k.sv
 *
 * EX716-24 internal segment-zero memory.
 *
 * Capacity:
 *     65536 bytes
 *
 * Organization:
 *     Two independent 32768-byte memory banks.
 *
 * Supports:
 *     Aligned 16-bit reads and writes
 *     Unaligned 16-bit reads and writes
 *     Little-endian word organization
 *     Address wrapping within the 64 KiB segment
 *     Optional initialization from hexadecimal files
 */

module bram64k #(

    /*
     * MODULE PARAMETERS
     *
     * The #(...) notation declares parameters
     * that can be supplied when this module
     * is instantiated.
     *
     * Unlike input signals, parameters are
     * constants established during elaboration.
     *
     * They cannot change while the hardware
     * is operating.
     *
     * These parameters specify filenames,
     * not hardware registers or input signals.
     *
     * An empty string disables initialization
     * for the corresponding memory bank.
     */

    parameter INIT_EVEN = "",
    parameter INIT_ODD  = ""

) (

    input logic clk,
    input logic en,
    input logic we,

    input logic [15:0] addr,
    input logic [15:0] din,

    output logic [15:0] dout

);

    /*
     * MEMORY BANKS
     *
     * Each bank contains 32768 entries,
     * with eight bits per entry.
     *
     * Even byte addresses reside in mem_even.
     * Odd byte addresses reside in mem_odd.
     */

    logic [7:0] mem_even [0:32767];
    logic [7:0] mem_odd  [0:32767];

    /*
     * OPTIONAL MEMORY INITIALIZATION
     *
     * An initial block executes once at
     * the beginning of simulation.
     *
     * For FPGA memory initialization,
     * supported synthesis tools interpret
     * this block as specifying the initial
     * contents of the physical memory.
     *
     * No CPU instructions are executed.
     * No memory write cycles are generated.
     *
     * $readmemh is a SystemVerilog system
     * task that reads hexadecimal values
     * from a text file into a memory array.
     *
     * The first value is loaded into array
     * element zero, the next into element
     * one, and so forth.
     *
     * The filenames are resolved by the
     * simulation or synthesis environment.
     */

    initial begin

        if (INIT_EVEN != "")
            $readmemh(INIT_EVEN, mem_even);

        if (INIT_ODD != "")
            $readmemh(INIT_ODD, mem_odd);

    end

    /*
     * INTERNAL ADDRESS AND DATA SIGNALS
     */

    logic [14:0] addr_even;
    logic [14:0] addr_odd;

    logic [7:0] dout_even;
    logic [7:0] dout_odd;

    logic [7:0] din_even;
    logic [7:0] din_odd;

    /*
     * Registered address parity.
     *
     * Remembers whether the address used
     * for the synchronous memory read
     * was even or odd.
     */

    logic addr_lsb_q;

    /*
     * BANK ADDRESS CALCULATION
     *
     * For an even address:
     *
     *     Both banks use addr / 2.
     *
     * For an odd address:
     *
     *     Odd bank uses addr / 2.
     *     Even bank uses addr / 2 + 1.
     *
     * The 15-bit result automatically
     * wraps at the end of each bank.
     */

    assign addr_odd = addr[15:1];

    assign addr_even =
        addr[15:1] + {14'b0, addr[0]};

    /*
     * WRITE DATA ROUTING
     *
     * The low byte of the word always
     * belongs at the requested address.
     *
     * The high byte belongs at the next
     * address, wrapping if necessary.
     */

    assign din_even =
        addr[0] ? din[15:8] : din[7:0];

    assign din_odd =
        addr[0] ? din[7:0] : din[15:8];

    /*
     * CAPTURE ADDRESS PARITY
     */

    always_ff @(posedge clk) begin

        if (en)
            addr_lsb_q <= addr[0];

    end

    /*
     * EVEN MEMORY BANK
     *
     * Synchronous read and write.
     *
     * Nonblocking assignments preserve
     * read-before-write behavior.
     */

    always_ff @(posedge clk) begin

        if (en) begin

            if (we)
                mem_even[addr_even] <= din_even;

            dout_even <= mem_even[addr_even];

        end

    end

    /*
     * ODD MEMORY BANK
     */

    always_ff @(posedge clk) begin

        if (en) begin

            if (we)
                mem_odd[addr_odd] <= din_odd;

            dout_odd <= mem_odd[addr_odd];

        end

    end

    /*
     * READ DATA ROUTING
     *
     * Reassemble the two bytes into a
     * little-endian 16-bit word.
     *
     * Use the registered address parity
     * because the memory read is synchronous.
     */

    assign dout = addr_lsb_q
                ? {dout_even, dout_odd}
                : {dout_odd, dout_even};

endmodule

