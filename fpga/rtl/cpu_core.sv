// ============================================================
// EX716 CPU Core
//
// Integrates the CPU controller, register subsystem and
// hardware stack and ALU.
//
// The memory subsystem is external to this module.
//
// Phase 3 supported instructions:
//
//     NOP
//     PUSH
//     DUP
//     POPNULL
//     ADDS
//     SUBS
//     CMPS
//
// This module contains no independent sequential logic.
// All persistent CPU state is stored in its submodules.
// ============================================================

module cpu_core (

    input logic         clk,
    input logic         reset,

    // --------------------------------------------------------
    // External memory request interface
    // --------------------------------------------------------

    output logic        mem_req,
    output logic [1:0]  mem_op,
    output logic [23:0] mem_addr,
    output logic [15:0] mem_din,

    // --------------------------------------------------------
    // External memory response interface
    // --------------------------------------------------------

    input logic [15:0]  mem_dout,
    input logic         mem_ready,
    input logic         mem_error,

    // --------------------------------------------------------
    // Instruction execution diagnostics
    // --------------------------------------------------------

    output logic        instr_done,
    output logic        fault,
    output logic [3:0]  fault_code,

    // --------------------------------------------------------
    // Architectural state observation
    //
    // These outputs allow a testbench to inspect CPU state
    // without accessing internal module hierarchy.
    //
    // They are read-only observation signals.
    // --------------------------------------------------------

    output logic [7:0]  ir,
    output logic [15:0] pc,
    output logic [7:0]  cs,
    output logic [7:0]  ds,
    output logic [7:0]  es,
    output logic [7:0]  flags,

    // --------------------------------------------------------
    // Hardware stack observation
    // --------------------------------------------------------

    output logic [15:0] tos,
    output logic [15:0] sft,
    output logic [7:0]  sp,
    output logic        stack_empty,
    output logic        stack_full

);

    // ========================================================
    // Internal datapath signals
    //
    // These signals connect submodules but are not part of
    // the external CPU interface.
    //
    // A logic declaration does not necessarily create a
    // hardware register. Here these declarations represent
    // connections between instantiated hardware modules.
    // ========================================================
    
    // --------------------------------------------------------
    // ALU interface
    //
    // These signals connect the controller, combinational
    // ALU and architectural FLAGS register.
    // --------------------------------------------------------

    logic [15:0] alu_operand_a;
    logic [15:0] alu_operand_b;

    logic [3:0]  alu_operation;

    logic [15:0] alu_result;
    logic [3:0]  alu_flags_out;

    logic        flags_load;


    // --------------------------------------------------------
    // Instruction register controls
    // --------------------------------------------------------

    logic       ir_load;
    logic [7:0] ir_din;


    // --------------------------------------------------------
    // Program counter controls
    // --------------------------------------------------------

    logic pc_inc1;
    logic pc_inc2;


    // --------------------------------------------------------
    // Temporary register and its controls
    // --------------------------------------------------------

    logic [15:0] temp1;
    logic        temp1_load;
    logic [15:0] temp1_din;


    // --------------------------------------------------------
    // Hardware stack controls
    // --------------------------------------------------------

    logic        stack_en;
    logic [3:0]  stack_operation;
    logic [15:0] stack_din;


    // --------------------------------------------------------
    // Hardware stack indexed access
    //
    // Indexed access will be used by future instructions.
    //
    // For now, the index input is tied to zero.
    // --------------------------------------------------------

    logic [15:0] stack_dout;
    logic        stack_dout_valid;


    // --------------------------------------------------------
    // Hardware stack diagnostic signals
    //
    // The controller currently prevents invalid operations
    // using stack_empty and stack_full.
    //
    // These additional signals remain available for
    // simulation and future diagnostic handling.
    // --------------------------------------------------------

    logic stack_overflow;
    logic stack_underflow;
    logic stack_index_error;
    logic stack_operation_error;


    // ========================================================
    // CPU execution controller
    //
    // "controller" is the instance name.
    // "cpu_control" is the module type.
    //
    // Each named port connection has the form:
    //
    //     .module_port(local_signal)
    //
    // The connection is established during elaboration.
    // It is a permanent hardware connection, not a function
    // call or runtime parameter assignment.
    // ========================================================

    cpu_control controller (

        .clk             (clk),
        .reset           (reset),

        // Architectural register values

        .ir              (ir),
        .pc              (pc),
        .cs              (cs),
        .ds              (ds),
        .temp1           (temp1),

        // Instruction register controls

        .ir_load         (ir_load),
        .ir_din          (ir_din),

        // Program counter controls

        .pc_inc1         (pc_inc1),
        .pc_inc2         (pc_inc2),

        // Temporary register controls

        .temp1_load      (temp1_load),
        .temp1_din       (temp1_din),

        // Stack status

        .stack_empty     (stack_empty),
        .stack_full      (stack_full),

        // Stack controls

        .stack_en        (stack_en),
        .stack_operation (stack_operation),
        .stack_din       (stack_din),

        // Stack operands and depth

        .stack_tos     (tos),
        .stack_sft     (sft),
        .stack_sp      (sp),

        // ALU interface

        .alu_operand_a (alu_operand_a),
        .alu_operand_b (alu_operand_b),
        .alu_operation (alu_operation),
        .alu_result    (alu_result),

        // FLAGS register write enable

        .flags_load    (flags_load),

        // External memory interface

        .mem_req         (mem_req),
        .mem_op          (mem_op),
        .mem_addr        (mem_addr),
        .mem_din         (mem_din),

        .mem_dout        (mem_dout),
        .mem_ready       (mem_ready),
        .mem_error       (mem_error),

        // Execution diagnostics

        .instr_done      (instr_done),
        .fault           (fault),
        .fault_code      (fault_code)

    );


    // ========================================================
    // CPU register subsystem
    //
    // Register controls not yet implemented by the controller
    // are connected to constant zero values.
    //
    // These are fixed hardware connections.
    //
    // For example:
    //
    //     .pc_load(1'b0)
    //
    // disables direct PC loading until branch instructions
    // are implemented.
    //
    // Synthesis may optimize away registers and logic that
    // cannot currently change.
    // ========================================================

    cpu_regs registers (

        .clk         (clk),
        .reset       (reset),

        // Instruction register

        .ir_load     (ir_load),
        .ir_din      (ir_din),
        .ir          (ir),

        // Program counter

        .pc_load     (1'b0),
        .pc_din      (16'h0000),

        .pc_inc1     (pc_inc1),
        .pc_inc2     (pc_inc2),

        .pc          (pc),

        // Code segment register

        .cs_load     (1'b0),
        .cs_din      (8'h00),
        .cs          (cs),

        // Data segment register

        .ds_load     (1'b0),
        .ds_din      (8'h00),
        .ds          (ds),

        // Extra segment register

        .es_load     (1'b0),
        .es_din      (8'h00),
        .es          (es),

        // Arithmetic and control flags

        .flags_load (flags_load),
        .flags_din  (alu_flags_out),
        .flags       (flags),

        // Temporary operand register

        .temp1_load  (temp1_load),
        .temp1_din   (temp1_din),
        .temp1       (temp1)                        

    );


    // ========================================================
    // Hardware stack subsystem
    //
    // The stack receives operation controls from the CPU
    // controller.
    //
    // PUSH:
    //     stack_din supplies the value to be pushed.
    //
    // DUP:
    //     The stack internally duplicates TOS.
    //
    // POPNULL:
    //     The stack discards TOS and handles any required
    //     SFT promotion and backing memory refill.
    //
    // No external logic is needed to manage the internal
    // organization of the hardware stack.
    // ========================================================

    hwstack hardware_stack (

        .clk             (clk),
        .reset           (reset),

        // Operation controls

        .en              (stack_en),
        .operation       (stack_operation),
        .din             (stack_din),

        // Indexed access

        .index           (8'h00),
        .dout            (stack_dout),
        .dout_valid      (stack_dout_valid),

        // Architectural stack state

        .tos             (tos),
        .sft             (sft),
        .sp              (sp),

        // Stack status

        .empty           (stack_empty),
        .full            (stack_full),

        // Stack diagnostic outputs

        .overflow        (stack_overflow),
        .underflow       (stack_underflow),
        .index_error     (stack_index_error),
        .operation_error (stack_operation_error)

    );

    // ========================================================
    // Arithmetic Logic Unit
    //
    // This module is entirely combinational.
    //
    // It does not require a clock or reset signal.
    //
    // Its result and flags outputs continuously reflect
    // the selected operation and current input values.
    // ========================================================

    alu16 arithmetic_unit (

        .operand_a (alu_operand_a),
        .operand_b (alu_operand_b),

        .operation (alu_operation),

        .flags_in  (flags[3:0]),

        .result    (alu_result),
        .flags_out (alu_flags_out)

    );

endmodule
