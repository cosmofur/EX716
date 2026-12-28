I common.mc
.ORG 0

# Initial integrated ALU regression

@NOP

@PUSH 10
@PUSH 3

# 10 - 3 = 7
@SUBS

# Stack now contains 7
@DUP

@PUSH 5

# 7 + 5 = 12
@ADDS

# Compare 7 - 12 = -5
# Stack must remain unchanged
@CMPS

@POPNULL
@POPNULL
