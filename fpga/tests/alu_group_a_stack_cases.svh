localparam INIT_EVEN =
    (TEST_CASE == 0) ? "build/alu_group_a_stack_00_even.hex" :
    (TEST_CASE == 1) ? "build/alu_group_a_stack_01_even.hex" :
    (TEST_CASE == 2) ? "build/alu_group_a_stack_02_even.hex" :
    (TEST_CASE == 3) ? "build/alu_group_a_stack_03_even.hex" :
    (TEST_CASE == 4) ? "build/alu_group_a_stack_04_even.hex" :
    (TEST_CASE == 5) ? "build/alu_group_a_stack_05_even.hex" :
    (TEST_CASE == 6) ? "build/alu_group_a_stack_06_even.hex" :
    (TEST_CASE == 7) ? "build/alu_group_a_stack_07_even.hex" :
    (TEST_CASE == 8) ? "build/alu_group_a_stack_08_even.hex" :
    (TEST_CASE == 9) ? "build/alu_group_a_stack_09_even.hex" :
    (TEST_CASE == 10) ? "build/alu_group_a_stack_10_even.hex" :
    (TEST_CASE == 11) ? "build/alu_group_a_stack_11_even.hex" :
    (TEST_CASE == 12) ? "build/alu_group_a_stack_12_even.hex" :
    (TEST_CASE == 13) ? "build/alu_group_a_stack_13_even.hex" :
    (TEST_CASE == 14) ? "build/alu_group_a_stack_14_even.hex" :
    (TEST_CASE == 15) ? "build/alu_group_a_stack_15_even.hex" :
    (TEST_CASE == 16) ? "build/alu_group_a_stack_16_even.hex" :
    (TEST_CASE == 17) ? "build/alu_group_a_stack_17_even.hex" :
    (TEST_CASE == 18) ? "build/alu_group_a_stack_18_even.hex" :
    (TEST_CASE == 19) ? "build/alu_group_a_stack_19_even.hex" :
    (TEST_CASE == 20) ? "build/alu_group_a_stack_20_even.hex" :
    (TEST_CASE == 21) ? "build/alu_group_a_stack_21_even.hex" :
    (TEST_CASE == 22) ? "build/alu_group_a_stack_22_even.hex" :
    (TEST_CASE == 23) ? "build/alu_group_a_stack_23_even.hex" :
    (TEST_CASE == 24) ? "build/alu_group_a_stack_24_even.hex" :
    (TEST_CASE == 25) ? "build/alu_group_a_stack_25_even.hex" :
    (TEST_CASE == 26) ? "build/alu_group_a_stack_26_even.hex" :
    "build/alu_group_a_stack_XX_even.hex";
localparam INIT_ODD =
    (TEST_CASE == 0) ? "build/alu_group_a_stack_00_odd.hex" :
    (TEST_CASE == 1) ? "build/alu_group_a_stack_01_odd.hex" :
    (TEST_CASE == 2) ? "build/alu_group_a_stack_02_odd.hex" :
    (TEST_CASE == 3) ? "build/alu_group_a_stack_03_odd.hex" :
    (TEST_CASE == 4) ? "build/alu_group_a_stack_04_odd.hex" :
    (TEST_CASE == 5) ? "build/alu_group_a_stack_05_odd.hex" :
    (TEST_CASE == 6) ? "build/alu_group_a_stack_06_odd.hex" :
    (TEST_CASE == 7) ? "build/alu_group_a_stack_07_odd.hex" :
    (TEST_CASE == 8) ? "build/alu_group_a_stack_08_odd.hex" :
    (TEST_CASE == 9) ? "build/alu_group_a_stack_09_odd.hex" :
    (TEST_CASE == 10) ? "build/alu_group_a_stack_10_odd.hex" :
    (TEST_CASE == 11) ? "build/alu_group_a_stack_11_odd.hex" :
    (TEST_CASE == 12) ? "build/alu_group_a_stack_12_odd.hex" :
    (TEST_CASE == 13) ? "build/alu_group_a_stack_13_odd.hex" :
    (TEST_CASE == 14) ? "build/alu_group_a_stack_14_odd.hex" :
    (TEST_CASE == 15) ? "build/alu_group_a_stack_15_odd.hex" :
    (TEST_CASE == 16) ? "build/alu_group_a_stack_16_odd.hex" :
    (TEST_CASE == 17) ? "build/alu_group_a_stack_17_odd.hex" :
    (TEST_CASE == 18) ? "build/alu_group_a_stack_18_odd.hex" :
    (TEST_CASE == 19) ? "build/alu_group_a_stack_19_odd.hex" :
    (TEST_CASE == 20) ? "build/alu_group_a_stack_20_odd.hex" :
    (TEST_CASE == 21) ? "build/alu_group_a_stack_21_odd.hex" :
    (TEST_CASE == 22) ? "build/alu_group_a_stack_22_odd.hex" :
    (TEST_CASE == 23) ? "build/alu_group_a_stack_23_odd.hex" :
    (TEST_CASE == 24) ? "build/alu_group_a_stack_24_odd.hex" :
    (TEST_CASE == 25) ? "build/alu_group_a_stack_25_odd.hex" :
    (TEST_CASE == 26) ? "build/alu_group_a_stack_26_odd.hex" :
    "build/alu_group_a_stack_XX_odd.hex";
task automatic select_case;
    case (TEST_CASE)
        0: begin test_name="ANDS"; test_opcode=8'h1C; initial_depth=0; binary_op=1'b1; expected_result=16'h0000; expected_flags=8'h00; end
        1: begin test_name="ANDS"; test_opcode=8'h1C; initial_depth=1; binary_op=1'b1; expected_result=16'h0000; expected_flags=8'h00; end
        2: begin test_name="ANDS"; test_opcode=8'h1C; initial_depth=253; binary_op=1'b1; expected_result=16'h0E20; expected_flags=8'h00; end
        3: begin test_name="ORS"; test_opcode=8'h18; initial_depth=0; binary_op=1'b1; expected_result=16'h0000; expected_flags=8'h00; end
        4: begin test_name="ORS"; test_opcode=8'h18; initial_depth=1; binary_op=1'b1; expected_result=16'h0000; expected_flags=8'h00; end
        5: begin test_name="ORS"; test_opcode=8'h18; initial_depth=253; binary_op=1'b1; expected_result=16'h0F3F; expected_flags=8'h00; end
        6: begin test_name="XORS"; test_opcode=8'h20; initial_depth=0; binary_op=1'b1; expected_result=16'h0000; expected_flags=8'h00; end
        7: begin test_name="XORS"; test_opcode=8'h20; initial_depth=1; binary_op=1'b1; expected_result=16'h0000; expected_flags=8'h00; end
        8: begin test_name="XORS"; test_opcode=8'h20; initial_depth=253; binary_op=1'b1; expected_result=16'h011F; expected_flags=8'h00; end
        9: begin test_name="INV"; test_opcode=8'h30; initial_depth=0; binary_op=1'b0; expected_result=16'hEDCB; expected_flags=8'h02; end
        10: begin test_name="INV"; test_opcode=8'h30; initial_depth=1; binary_op=1'b0; expected_result=16'hEDCB; expected_flags=8'h02; end
        11: begin test_name="INV"; test_opcode=8'h30; initial_depth=253; binary_op=1'b0; expected_result=16'hF0CF; expected_flags=8'h02; end
        12: begin test_name="COMP2"; test_opcode=8'h31; initial_depth=0; binary_op=1'b0; expected_result=16'hEDCC; expected_flags=8'h02; end
        13: begin test_name="COMP2"; test_opcode=8'h31; initial_depth=1; binary_op=1'b0; expected_result=16'hEDCC; expected_flags=8'h02; end
        14: begin test_name="COMP2"; test_opcode=8'h31; initial_depth=253; binary_op=1'b0; expected_result=16'hF0D0; expected_flags=8'h02; end
        15: begin test_name="SHL"; test_opcode=8'h2F; initial_depth=0; binary_op=1'b0; expected_result=16'h2468; expected_flags=8'h02; end
        16: begin test_name="SHL"; test_opcode=8'h2F; initial_depth=1; binary_op=1'b0; expected_result=16'h2468; expected_flags=8'h02; end
        17: begin test_name="SHL"; test_opcode=8'h2F; initial_depth=253; binary_op=1'b0; expected_result=16'h1E60; expected_flags=8'h02; end
        18: begin test_name="SHR"; test_opcode=8'h2E; initial_depth=0; binary_op=1'b0; expected_result=16'h091A; expected_flags=8'h02; end
        19: begin test_name="SHR"; test_opcode=8'h2E; initial_depth=1; binary_op=1'b0; expected_result=16'h091A; expected_flags=8'h02; end
        20: begin test_name="SHR"; test_opcode=8'h2E; initial_depth=253; binary_op=1'b0; expected_result=16'h0798; expected_flags=8'h02; end
        21: begin test_name="RLTC"; test_opcode=8'h2D; initial_depth=0; binary_op=1'b0; expected_result=16'h2469; expected_flags=8'h02; end
        22: begin test_name="RLTC"; test_opcode=8'h2D; initial_depth=1; binary_op=1'b0; expected_result=16'h2469; expected_flags=8'h02; end
        23: begin test_name="RLTC"; test_opcode=8'h2D; initial_depth=253; binary_op=1'b0; expected_result=16'h1E61; expected_flags=8'h02; end
        24: begin test_name="RRTC"; test_opcode=8'h2C; initial_depth=0; binary_op=1'b0; expected_result=16'h891A; expected_flags=8'h02; end
        25: begin test_name="RRTC"; test_opcode=8'h2C; initial_depth=1; binary_op=1'b0; expected_result=16'h891A; expected_flags=8'h02; end
        26: begin test_name="RRTC"; test_opcode=8'h2C; initial_depth=253; binary_op=1'b0; expected_result=16'h8798; expected_flags=8'h02; end
        default: $fatal(1, "Invalid TEST_CASE");
    endcase
endtask
