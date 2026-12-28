I common.mc
.ORG 0

# Test case 0
# Operation: ADDS
# Initial stack depth: 0

# Establish nonzero FLAGS before testing.
# 0 - 1 sets negative and borrow.
@PUSH 0
@PUSH 1
@CMPS
@POPNULL
@POPNULL

# Establish required stack depth.

# Instruction under test.
@ADDS
