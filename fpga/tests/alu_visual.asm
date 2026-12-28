I common.mc

.ORG 0

# ----------------------------------------
# Basic stack operations
# ----------------------------------------

@NOP
@PUSH 0x1234
@DUP
@POPNULL
@POPNULL

# ----------------------------------------
# Binary arithmetic
# ----------------------------------------

@PUSH 0x000A
@PUSH 0x0003
@SUBS                  # 0007
@PUSH 0x0005
@ADDS                  # 000C
@PUSH 0x0010
@CMPS                  # FLAGS=06, stack unchanged
@POPNULL
@POPNULL

# ----------------------------------------
# Binary logical operations
# ----------------------------------------

@PUSH 0xF0F0
@PUSH 0x0FF0
@ANDS                  # 00F0

@PUSH 0x8001
@ORS                   # 80F1

@PUSH 0xFFFF
@XORS                  # 7F0E

@POPNULL

# ----------------------------------------
# Unary logical operations
# ----------------------------------------

@PUSH 0x00FF
@INV                   # FF00
@COMP2                 # 0100
@POPNULL

# ----------------------------------------
# Shifts and rotations
# ----------------------------------------

@PUSH 0x8001
@SHL                   # 0002, carry=1
@RLTC                  # 0005, carry=0
@SHR                   # 0002, carry=1
@RRTC                  # 8001, carry=0
@POPNULL

# ----------------------------------------
# Arithmetic overflow and flag retention
# ----------------------------------------

@PUSH 0x7FFF
@PUSH 0x0001
@ADDS                  # 8000, FLAGS=0A

@SHL                   # 0000, FLAGS=0E
@RLTC                  # 0001, FLAGS=0A
@INV                   # FFFE, FLAGS=02
@COMP2                 # 0002, FLAGS=00
@POPNULL

# ----------------------------------------
# Zero result
# ----------------------------------------

@PUSH 0xAAAA
@DUP
@XORS                  # 0000, FLAGS=01
@POPNULL

@NOP
