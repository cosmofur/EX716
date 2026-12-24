I common.mc
.ORG 0    # Testing the FPGA does not use the VARNN variables so start address at 0
# EX716 FPGA instruction regression
#
# Phase 2:
# NOP, PUSH, DUP, POPNULL
#
# No runtime libraries or software stack initialization.

@NOP
@PUSH 0x1234
@PUSH 0x5678
@DUP
@POPNULL
@POPNULL
@POPNULL

# Deliberate stack underflow.
@POPNULL
