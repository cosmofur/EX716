`include "ex716_opcodes.svh"

// ============================================================
// EX716 CPU Execution Controller
//
// Phase 1:
//     Instruction fetch
//     Instruction decoding
//     NOP execution
//     Memory error handling
//     Unsupported instruction handling
//
// This module controls the CPU datapath but does not contain
// the architectural registers, hardware stack or ALU.
//
// All architectural state changes are performed by the
// corresponding hardware modules on rising clock edges.
// ============================================================

module cpu_control (

    input logic clk,
    input logic reset,

    // --------------------------------------------------------
    // CPU register outputs
    //
    // These are the current values supplied by cpu_regs.
    // --------------------------------------------------------

    input logic [7:0]  ir,
    input logic [15:0] pc,
    input logic [7:0]  cs,

    // --------------------------------------------------------
    // CPU register control signals
    //
    // When ir_load is asserted, cpu_regs captures ir_din
    // on the next rising clock edge.
    //
    // pc_inc1 and pc_inc2 request increments of one or
    // two bytes respectively.
    // --------------------------------------------------------

    output logic       ir_load,
    output logic [7:0] ir_din,

    output logic       pc_inc1,
    output logic       pc_inc2,

    // --------------------------------------------------------
    // Memory bus request interface
    //
    // mem_req remains asserted until mem_ready is received.
    //
    // The address, operation and write data must remain
    // stable throughout the transaction.
    // --------------------------------------------------------

    output logic        mem_req,
    output logic [1:0]  mem_op,
    output logic [23:0] mem_addr,
    output logic [15:0] mem_din,

    // --------------------------------------------------------
    // Memory bus response interface
    // --------------------------------------------------------

    input logic [15:0] mem_dout,
    input logic        mem_ready,
    input logic        mem_error,

    // --------------------------------------------------------
    // Diagnostic outputs
    //
    // instr_done:
    //     Registered one-clock pulse following successful
    //     instruction execution.
    //
    // fault:
    //     CPU execution has stopped.
    //
    // fault_code:
    //     Reason for stopping execution.
    // --------------------------------------------------------

    output logic       instr_done,
    output logic       fault,
    output logic [3:0] fault_code

);

    // ========================================================
    // Memory operation selectors
    //
    // These values must agree with memory_bus.sv.
    //
    // They are internal hardware operation selectors,
    // not EX716 instruction opcodes.
    // ========================================================

    localparam logic [1:0] MEM_READ8   = 2'b00;
    localparam logic [1:0] MEM_READ16  = 2'b01;
    localparam logic [1:0] MEM_WRITE16 = 2'b10;


    // ========================================================
    // Diagnostic fault codes
    //
    // These are not architectural EX716 exceptions.
    //
    // Stack-related codes are reserved for subsequent
    // implementation phases.
    // ========================================================

    localparam logic [3:0] FAULT_NONE        = 4'h0;
    localparam logic [3:0] FAULT_OPCODE      = 4'h1;
    localparam logic [3:0] FAULT_UNDERFLOW   = 4'h2;
    localparam logic [3:0] FAULT_OVERFLOW    = 4'h3;
    localparam logic [3:0] FAULT_MEMORY      = 4'h4;
    localparam logic [3:0] FAULT_STATE       = 4'h5;


    // ========================================================
    // Controller state definitions
    //
    // typedef enum creates a named enumerated type.
    //
    // Each state is represented by a four-bit value.
    //
    // Explicit encodings make the states easier to examine
    // in simulation and GTKWave.
    //
    // Synthesis tools may choose a different physical
    // encoding when implementing the state machine.
    // ========================================================

    typedef enum logic [3:0] {

        STATE_FETCH_REQUEST = 4'h0,
        STATE_FETCH_WAIT    = 4'h1,
        STATE_FETCH_RELEASE = 4'h2,
        STATE_DECODE        = 4'h3,
        STATE_EXEC_NOP      = 4'h4,

        STATE_FAULT         = 4'hF

    } cpu_state_t;


    // ========================================================
    // Current and next state
    //
    // _q identifies the current registered value.
    // _d identifies the value presented to the register
    // for capture on the next rising clock edge.
    //
    // state_q is stored in flip-flops.
    // state_d is produced by combinational logic.
    // ========================================================

    cpu_state_t state_q;
    cpu_state_t state_d;

    logic       instr_done_d;
    logic [3:0] fault_code_d;


    // ========================================================
    // Sequential state storage
    //
    // This block contains the controller's persistent state.
    //
    // All nonblocking assignments (<=) take effect together
    // following the rising clock edge.
    //
    // Reset is synchronous.
    // ========================================================

    always_ff @(posedge clk) begin

        if (reset) begin

            state_q    <= STATE_FETCH_REQUEST;
            instr_done <= 1'b0;
            fault_code <= FAULT_NONE;

        end else begin

            state_q    <= state_d;
            instr_done <= instr_done_d;
            fault_code <= fault_code_d;

        end

    end


    // ========================================================
    // Fault status
    //
    // No separate flip-flop is required for fault.
    //
    // The CPU is considered faulted whenever its current
    // execution state is STATE_FAULT.
    // ========================================================

    assign fault = (state_q == STATE_FAULT);


    // ========================================================
    // Combinational execution controller
    //
    // This block determines:
    //
    //     1. The next controller state.
    //     2. Register control signals.
    //     3. Memory bus control signals.
    //     4. Instruction completion.
    //     5. Diagnostic fault codes.
    //
    // Default assignments are important.
    //
    // Every output must receive a value for every possible
    // execution path. Otherwise synthesis may infer
    // unintended storage elements (latches).
    // ========================================================

    always_comb begin

        // ----------------------------------------------------
        // Default next-state values
        //
        // Unless explicitly changed, remain in the current
        // execution state and preserve the fault code.
        //
        // instr_done defaults to zero, ensuring that an
        // instruction completion is a one-clock pulse.
        // ----------------------------------------------------

        state_d      = state_q;
        fault_code_d = fault_code;
        instr_done_d = 1'b0;


        // ----------------------------------------------------
        // Default register controls
        //
        // No register changes unless explicitly requested
        // by the active controller state.
        // ----------------------------------------------------

        ir_load = 1'b0;
        ir_din  = 8'h00;

        pc_inc1 = 1'b0;
        pc_inc2 = 1'b0;


        // ----------------------------------------------------
        // Default memory controls
        //
        // No memory transaction is requested.
        //
        // The default operation and address are harmless
        // because mem_req is not asserted.
        // ----------------------------------------------------

        mem_req  = 1'b0;
        mem_op   = MEM_READ8;
        mem_addr = 24'h000000;
        mem_din  = 16'h0000;


        // ----------------------------------------------------
        // Suppress all datapath activity during reset.
        //
        // The sequential block above performs the actual
        // state reset on the next rising clock edge.
        // ----------------------------------------------------

        if (!reset) begin

            case (state_q)

                // ============================================
                // FETCH_REQUEST
                //
                // Begin reading an instruction byte.
                //
                // {cs, pc} concatenates the eight-bit code
                // segment and sixteen-bit program counter
                // into a twenty-four-bit memory address.
                //
                // For example:
                //
                //     CS = 8'h12
                //     PC = 16'h3456
                //
                //     mem_addr = 24'h123456
                //
                // Equivalent C expression:
                //
                //     ((uint32_t)cs << 16) | pc
                // ============================================

                STATE_FETCH_REQUEST: begin

                    mem_req  = 1'b1;
                    mem_op   = MEM_READ8;
                    mem_addr = {cs, pc};

                    state_d = STATE_FETCH_WAIT;

                end


                // ============================================
                // FETCH_WAIT
                //
                // Keep the request asserted while waiting
                // for the memory subsystem.
                //
                // PC and CS remain unchanged, so mem_addr
                // remains stable throughout the request.
                //
                // On a successful response:
                //
                //     IR <- low byte of mem_dout
                //     PC <- PC + 1
                //
                // Both register changes occur together on
                // the next rising clock edge.
                // ============================================

                STATE_FETCH_WAIT: begin

                    mem_req  = 1'b1;
                    mem_op   = MEM_READ8;
                    mem_addr = {cs, pc};

                    if (mem_ready) begin

                        if (mem_error) begin

                            fault_code_d = FAULT_MEMORY;
                            state_d      = STATE_FAULT;

                        end else begin

                            ir_load = 1'b1;
                            ir_din  = mem_dout[7:0];

                            pc_inc1 = 1'b1;

                            state_d = STATE_FETCH_RELEASE;

                        end

                    end

                end


                // ============================================
                // FETCH_RELEASE
                //
                // mem_req is zero because of the default
                // assignment at the start of always_comb.
                //
                // The memory bus requires a rising clock
                // edge with mem_req deasserted before it
                // can accept another transaction.
                //
                // Wait here until mem_ready is also zero.
                // ============================================

                STATE_FETCH_RELEASE: begin

                    if (!mem_ready)
                        state_d = STATE_DECODE;

                end


                // ============================================
                // DECODE
                //
                // Examine the instruction register.
                //
                // OP_NOP is a preprocessor macro generated
                // from the authoritative CPU.json file.
                //
                // Additional instruction cases will be
                // added during subsequent phases.
                // ============================================

                STATE_DECODE: begin

                    case (ir)

                        `OP_NOP: begin

                            state_d = STATE_EXEC_NOP;

                        end

                        default: begin

                            fault_code_d = FAULT_OPCODE;
                            state_d      = STATE_FAULT;

                        end

                    endcase

                end


                // ============================================
                // EXEC_NOP
                //
                // NOP requires no additional architectural
                // state changes.
                //
                // PC was already incremented during fetch.
                //
                // Register instruction completion and
                // return to the instruction fetch state.
                // ============================================

                STATE_EXEC_NOP: begin

                    instr_done_d = 1'b1;

                    state_d = STATE_FETCH_REQUEST;

                end


                // ============================================
                // FAULT
                //
                // Stop all execution activity.
                //
                // The default control assignments disable
                // memory requests and register modifications.
                //
                // Remain here until reset.
                // ============================================

                STATE_FAULT: begin

                    state_d = STATE_FAULT;

                end


                // ============================================
                // Invalid controller state
                //
                // Defensive handling for an unexpected
                // state encoding.
                // ============================================

                default: begin

                    fault_code_d = FAULT_STATE;
                    state_d      = STATE_FAULT;

                end

            endcase

        end

    end

endmodule

