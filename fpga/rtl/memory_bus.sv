/*
 * memory_bus.sv
 *
 * EX716-24 memory transaction controller.
 *
 * Provides a uniform CPU-facing interface
 * to internal and external memory devices.
 *
 * Initial implementation:
 *
 *     Segment 0     : Internal BRAM64K
 *     Segments 1-255: Not implemented
 *
 * Supported operations:
 *
 *     READ8   : Read zero-extended byte
 *     READ16  : Read 16-bit word
 *     WRITE16 : Write 16-bit word
 *
 * Memory addresses are byte addresses.
 *
 * Unaligned word accesses and wrapping
 * within segment zero are handled by
 * the underlying BRAM64K module.
 */

module memory_bus #(
     /*
     * Pass optional boot memory filenames
     * through to the internal BRAM module.
     */

    parameter INIT_EVEN = "",
    parameter INIT_ODD  = ""

    ) (

    input logic clk,
    input logic reset,

    /*
     * CPU transaction request interface.
     */

    input logic        mem_req,
    input logic [1:0]  mem_op,
    input logic [23:0] mem_addr,
    input logic [15:0] mem_din,

    /*
     * CPU transaction response interface.
     */

    output logic [15:0] mem_dout,
    output logic        mem_ready,
    output logic        mem_error

);

    /*
     * MEMORY OPERATION SELECTORS
     *
     * These are internal bus operations,
     * not CPU instruction opcodes.
     */

    localparam logic [1:0] MEM_READ8   = 2'b00;
    localparam logic [1:0] MEM_READ16  = 2'b01;
    localparam logic [1:0] MEM_WRITE16 = 2'b10;

    /*
     * MEMORY CONTROLLER STATES
     *
     * typedef creates a named data type.
     *
     * enum defines a set of named values
     * that can be stored in that type.
     *
     * logic [1:0] specifies the underlying
     * two-bit representation.
     *
     * This is similar to a C enumeration,
     * except that we explicitly specify
     * its hardware storage width.
     */

    typedef enum logic [1:0] {

        STATE_IDLE     = 2'b00,
        STATE_ACCESS   = 2'b01,
        STATE_RESPONSE = 2'b10

    } mem_state_t;

    /*
     * State register.
     *
     * Holds the current position in the
     * memory transaction sequence.
     */

    mem_state_t state_q;

    /*
     * TRANSACTION REGISTERS
     *
     * Capture the incoming request so
     * that the memory operation uses
     * stable address and data values.
     *
     * Only the lower 16 address bits
     * need to be stored for BRAM64K.
     *
     * The segment number is checked
     * before entering STATE_ACCESS.
     */

    logic [1:0]  op_q;
    logic [15:0] addr_q;
    logic [15:0] din_q;

    /*
     * INTERNAL BRAM INTERFACE
     *
     * These signals connect the memory
     * controller to our existing BRAM64K
     * module.
     */

    logic        bram_en;
    logic        bram_we;
    logic [15:0] bram_dout;

    /*
     * BRAM MODULE INSTANTIATION
     *
     * This creates an instance of the
     * previously implemented BRAM64K
     * hardware inside memory_bus.
     *
     * It is not a function call.
     *
     * The two modules exist concurrently
     * and communicate through signals.
     */
     bram64k #(

         .INIT_EVEN(INIT_EVEN),
         .INIT_ODD(INIT_ODD)

       ) internal_bram (

        .clk(clk),
        .en(bram_en),
        .we(bram_we),
        .addr(addr_q),
        .din(din_q),
        .dout(bram_dout)

    );

    /*
     * BRAM CONTROL SIGNALS
     *
     * Enable BRAM only during the access
     * state.
     *
     * Because the state changes on the
     * rising clock edge, BRAM receives
     * exactly one enabled clock edge
     * for each accepted transaction.
     *
     * Reset inhibits any pending write.
     */

    assign bram_en =

        (state_q == STATE_ACCESS) && !reset;

    assign bram_we =

        bram_en && (op_q == MEM_WRITE16);

    /*
     * TRANSACTION RESPONSE
     *
     * A response is valid only when the
     * controller is in STATE_RESPONSE.
     */

    assign mem_ready =

        (state_q == STATE_RESPONSE);

    /*
     * READ DATA SELECTION
     *
     * BRAM64K always returns a 16-bit
     * word starting at the requested
     * byte address.
     *
     * For READ8, the requested byte
     * occupies bits 7:0.
     *
     * The upper eight bits are replaced
     * with zeros.
     *
     * Read data is not valid outside
     * a successful response.
     */

    always_comb begin

        mem_dout = 16'h0000;

        if (mem_ready && !mem_error) begin

            case (op_q)

                MEM_READ8:

                    mem_dout = {
                        8'h00,
                        bram_dout[7:0]
                    };

                MEM_READ16:

                    mem_dout = bram_dout;

                default:

                    mem_dout = 16'h0000;

            endcase

        end

    end

    /*
     * MEMORY TRANSACTION STATE MACHINE
     *
     * This clocked block implements
     * both the state transitions and
     * transaction register updates.
     *
     * Each case describes what happens
     * at the next rising clock edge
     * while the controller occupies
     * that state.
     */

    always_ff @(posedge clk) begin

        if (reset) begin

            state_q   <= STATE_IDLE;

            op_q      <= 2'b00;
            addr_q    <= 16'h0000;
            din_q     <= 16'h0000;

            mem_error <= 1'b0;

        end else begin

            case (state_q)

                /*
                 * IDLE
                 *
                 * Wait for the CPU to
                 * request a transaction.
                 */

                STATE_IDLE: begin

                    mem_error <= 1'b0;

                    if (mem_req) begin

                        /*
                         * Capture transaction
                         * information.
                         */

                        op_q   <= mem_op;
                        addr_q <= mem_addr[15:0];
                        din_q  <= mem_din;

                        /*
                         * Check for an
                         * unsupported segment.
                         */

                        if (mem_addr[23:16] != 8'h00) begin

                            mem_error <= 1'b1;
                            state_q   <= STATE_RESPONSE;

                        end

                        /*
                         * Check for an
                         * unsupported operation.
                         */

                        else if (mem_op == 2'b11) begin

                            mem_error <= 1'b1;
                            state_q   <= STATE_RESPONSE;

                        end

                        /*
                         * Valid internal BRAM
                         * transaction.
                         */

                        else begin

                            state_q <= STATE_ACCESS;

                        end

                    end

                end

                /*
                 * ACCESS
                 *
                 * bram_en is asserted
                 * throughout this state.
                 *
                 * At this rising edge,
                 * BRAM performs its
                 * synchronous read or
                 * write operation.
                 *
                 * The state then advances
                 * to RESPONSE.
                 */

                STATE_ACCESS: begin

                    state_q <= STATE_RESPONSE;

                end

                /*
                 * RESPONSE
                 *
                 * mem_ready remains high.
                 *
                 * The CPU can capture
                 * the returned data.
                 *
                 * Do not accept another
                 * request until mem_req
                 * has been deasserted.
                 */

                STATE_RESPONSE: begin

                    if (!mem_req) begin

                        mem_error <= 1'b0;
                        state_q   <= STATE_IDLE;

                    end

                end

                /*
                 * Recover from an invalid
                 * state encoding.
                 */

                default: begin

                    state_q   <= STATE_IDLE;
                    mem_error <= 1'b0;

                end

            endcase

        end

    end

endmodule

