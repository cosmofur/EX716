I common.mc
.ORG 0

# Test case 1
# Operation: ADDS
# Initial stack depth: 1

# Establish nonzero FLAGS before testing.
# 0 - 1 sets negative and borrow.
@PUSH 0
@PUSH 1
@CMPS
@POPNULL
@POPNULL

# Establish required stack depth.
@PUSH 0x1234

# Instruction under test.
@ADDS
