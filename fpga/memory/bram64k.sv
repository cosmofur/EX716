/*
 * bram64k.sv
 *
 * EX716-24 internal segment-zero memory.
 *
 * Capacity:       64 KiB
 * Address width:  16 bits
 * Address unit:   Byte
 * Transfer width: 16 bits (word)
 * Byte order:     Little-endian
 *
 * All reads and writes transfer two consecutive bytes.
 * Word operations may begin at any byte address.
 *
 * Addresses wrap within the segment. A word access
 * at FFFF accesses bytes FFFF and 0000.
 *
 * Two independent 32K x 8-bit memory banks allow
 * aligned and unaligned word operations to complete
 * in a single memory clock cycle.
 */

module bram64k (
    input  logic        clk,   // System clock
    input  logic        en,    // Memory operation enable
    input  logic        we,    // Write enable: 0=read, 1=write
    input  logic [15:0] addr,  // Byte address within segment
    input  logic [15:0] din,   // Incoming 16-bit data
    output logic [15:0] dout   // Outgoing 16-bit data
);

    /*
     * MEMORY BANKS
     *
     * [7:0] defines the eight bits of each byte,
     * numbered from most to least significant.
     *
     * [0:32767] defines the array element indices.
     *
     * mem_even[n] stores logical byte address 2*n.
     * mem_odd[n]  stores logical byte address 2*n+1.
     *
     * Yosys infers dedicated FPGA block RAM from
     * the clocked memory operations below.
     */

    logic [7:0] mem_even [0:32767];
    logic [7:0] mem_odd  [0:32767];

    /*
     * INTERNAL SIGNALS
     *
     * Each bank has its own 15-bit address,
     * 8-bit data input and 8-bit data output.
     *
     * Both banks share the external clock,
     * memory enable and write enable signals.
     */

    logic [14:0] addr_even;
    logic [14:0] addr_odd;

    logic [7:0] dout_even;
    logic [7:0] dout_odd;

    logic [7:0] din_even;
    logic [7:0] din_odd;

    // Registered least significant address bit.
    // The suffix _q denotes the stored output
    // of a flip-flop, conventionally called Q.

    logic addr_lsb_q;

    /*
     * BANK ADDRESS CALCULATION
     *
     * assign defines a continuous relationship
     * between signals. No clock edge is required.
     *
     * addr[15:1] selects the upper 15 address bits,
     * equivalent to an unsigned right shift by one.
     *
     * Sized constant notation: width'base value
     *   14'b0 = fourteen binary zero bits.
     *
     * Curly braces concatenate bit vectors.
     * {14'b0, addr[0]} constructs a 15-bit value
     * containing either zero or one.
     *
     * Equivalent C expressions:
     *
     * addr_odd  = addr >> 1;
     * addr_even = ((addr >> 1) + (addr & 1)) & 0x7FFF;
     *
     * When the starting address is odd, the even
     * bank must access the next index.
     *
     * Overflow of the 15-bit result is discarded,
     * implementing segment-local wrapping.
     */

    assign addr_odd  = addr[15:1];
    assign addr_even = addr[15:1] + {14'b0, addr[0]};

    /*
     * WRITE DATA ROUTING
     *
     * Conditional operator:
     *   condition ? true_value : false_value
     *
     * If the starting address is odd, the low byte
     * goes to the odd bank and the high byte goes
     * to the even bank.
     *
     * If the address is even, the opposite applies.
     *
     * These assignments synthesize into multiplexers.
     * Both banks always receive data, but only store
     * it when en and we are asserted at a clock edge.
     */

    assign din_even = addr[0] ? din[15:8] : din[7:0];
    assign din_odd  = addr[0] ? din[7:0]  : din[15:8];

    /*
     * REGISTERED ADDRESS PARITY
     *
     * always_ff describes clocked sequential logic.
     * posedge clk means the rising edge of the clock.
     *
     * <= is a nonblocking assignment.
     *
     * Capture the address parity at the same clock
     * edge that captures the memory read outputs.
     *
     * This keeps the output byte ordering synchronized
     * with the memory transaction that produced it.
     *
     * If en is zero, retain the previous value.
     */

    always_ff @(posedge clk) begin
        if (en)
            addr_lsb_q <= addr[0];
    end

    /*
     * EVEN BYTE MEMORY BANK
     *
     * At each rising clock edge, if en is asserted:
     *
     *   If we is asserted, write the selected byte.
     *   Capture the selected byte into dout_even.
     *
     * Nonblocking assignments implement read-before-
     * write behavior in the RTL simulation.
     *
     * If en is zero, retain memory and output state.
     */

    always_ff @(posedge clk) begin
        if (en) begin
            if (we)
                mem_even[addr_even] <= din_even;

            dout_even <= mem_even[addr_even];
        end
    end

    /*
     * ODD BYTE MEMORY BANK
     *
     * Operates concurrently with the even bank.
     * Both banks use the same external write enable.
     */

    always_ff @(posedge clk) begin
        if (en) begin
            if (we)
                mem_odd[addr_odd] <= din_odd;

            dout_odd <= mem_odd[addr_odd];
        end
    end

    /*
     * READ DATA ASSEMBLY
     *
     * Concatenation: {high_byte, low_byte}
     *
     * Use the registered address parity rather than
     * the current address to restore byte ordering.
     *
     * Odd starting address:
     *   High byte = even bank
     *   Low byte  = odd bank
     *
     * Even starting address:
     *   High byte = odd bank
     *   Low byte  = even bank
     *
     * This is combinational logic and does not
     * require an additional clock cycle.
     */

    assign dout = addr_lsb_q
                ? {dout_even, dout_odd}
                : {dout_odd, dout_even};

endmodule
