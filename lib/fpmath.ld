! __LIB_FPMATH_LOADED
M __LIB_FPMATH_LOADED 1
L lmath.ld
########################
# Published functions
G FP32_UNPACK
G FP32_PACK
G SHIFT_RIGHT_JAM32
G FP32_NORMALIZE
G FP_ADD
G FP_SUB
G FP_MUL
G FP_DIV
G FP_CMP
G FP2S
G U32TOFP
G I32TOFP
G U16TOFP
G I16TOFP
G FPTOI32
G FPTOI32U
G S2FP_CODE
G S2FP
G FP_ABS
G FP_NEG
G FP_SGN
G FP_TRUNC
G FP_FLOOR
G FP_POLY
G FP_SCALE2
G FP_SQRT



G MUL24X24U
G FP32_EXTRACT_PRODUCT
G FP2S_NORMALIZE_DECIMAL
G CalculateFixedLength
G CalculateScientificLength
G FP2S_FORMAT_FIXED
G FP2S_FORMAT_SCIENTIFIC
G FP2S_ROUND_DIGITS
G FP2S_TRIM_DIGITS
G DIV24X24U


= FP_INVALID     0x0001
= FP_DIVZERO     0x0002
= FP_OVERFLOW    0x0004
= FP_UNDERFLOW   0x0008
= FP_INEXACT     0x0010
= ERROR_INVALID_INPUT -6
= ERROR_INVALID_DIGIT -5
= ERROR_INFINITY_CODE -4
= ERROR_NAN_CODE -3
= ERROR_INVALID_VALUE -2
= ERROR_INVALID_SIZE -1
= SPECIAL_VALUE 0xfffe
= FIXED 0x8000
= SCIENTIFIC 0x9000



:FP32_CONST_0      # Constant floating point 0
0 0
:FP32_CONST_TENTH  # Constant Floating point 0.1
0xcccd 0x3dcc
:FP32_CONST_1      # Constant floating point 1
0 0x3f80
:FP32_CONST_NEG1   # Constant floating point -1
0 0xbf80
:FP32_CONST_NEGZERO # Constant floating piint -0    # +0 is just 0
0 0x8000
:FP32_CONST_2      #  Constant floating point 2
0 0x4000
:FP32_CONST_HALF   #  Constant floating point 0.5
0 0x3f00
:FP32_CONST_10     # Constant floating point 10 
0 0x4120
:FP32_CONST_100    # Constant floating point 100
0 0x42c8
:FP32_CONST_10K    # Constant floating point 10,000
0x4000 0x461c
:FP32_CONST_POW8   # Constant floating point 10^8
0xbc20 0x4cbe
:FP32_CONST_POW16  # Constant floating point 10^16
0x1bca 0x5a0e
:FP32_CONST_POW32  # Constant floating point 10^32
0xc5ae 0x749d
:FP32_CONST_NAN    # Constant NaN for error cases
0x0000 0x7FC0
G FP32_CONST_0 G FP32_CONST_TENTH G FP32_CONST_1 G FP32_CONST_2
G FP32_CONST_HALF G FP32_CONST_10 G FP32_CONST_100 G FP32_CONST_10K
G FP32_CONST_POW8 G FP32_CONST_POW16 G FP32_CONST_POW32
:FP_Status 0
G FP_Status
G FP2S_CLEAR_WORKSPACE
G FP2S_EXTRACT_DIGITS

# ===========================================================
# Function : FP32_UNPACK
# Purpose  : Separate IEEE binary32 into sign, exponent,
#            and 24-bit significand.
# Inputs   : [ ... FP_Low FP_High ]
# Outputs  : [ ... Sign Exponent MantLow MantHigh ]
# ===========================================================
##############################
@FUNCTION FP32_UNPACK
# FPRE_UNPACK(LowWord,HighWord):(Sign, Exponent, MantLow, MantHigh)
:FP32_UNPACK
@PUSHRETURN
@Locals
   @Local LowWord
   @Local HighWord
   @Local Sign
   @Local Exponent
   @Local MantHigh

   @POPI2 HighWord LowWord

   @MA2V 0 Sign
   @MA2V 0 Exponent
   @MA2V 0 MantHigh

   @PUSHI HighWord
   @AND 0x8000
   @IF_NOTZERO
      @MA2V 1 Sign
   @ENDIF
   @POPNULL

   @PUSHI HighWord
   @AND 0x7f80        # Mask 8 bits from bits 0x6 to 0xe
   @SHRN 7
   @POPI Exponent

   @PUSHI HighWord
   @AND 0x7f
   @POPI MantHigh

   # Handle zero/subnormal exponent and reserved exponent
   @PUSHI Exponent
   @IF_NOTZERO
      @SUB 0xff
      @IF_NOTZERO
         @PUSHI MantHigh
         @OR 0x80        # normalize high bit to be always 1
         @POPI MantHigh
      @ENDIF
   @ENDIF
   @POPNULL

   @PUSHI4 Sign Exponent LowWord MantHigh
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ===========================================================
# Function : FP32_PACK
# Purpose  : Assemble IEEE binary32 from sign, exponent,
#            and 24-bit significand.
# Inputs   : [ ... Sign Exponent MantLow MantHigh ]
# Outputs  : [ ... FP_Low FP_High ]
# ===========================================================
@FUNCTION FP32_PACK
# FP32_PACK(Sign, Exponent, MantLow, MantHigh):(FP_Low,FP_High)
:FP32_PACK
@PUSHRETURN
@Locals
   @Local Sign
   @Local Exponent
   @Local MantLow
   @Local MantHigh
   @Local FP_High

   @POPI4 MantHigh MantLow Exponent Sign

   @MA2V 0 FP_High

   @IF_NEQ_AV 0 Sign
      @MA2V 0x8000 FP_High
   @ENDIF

   @PUSHI Exponent
   @AND 0xff
   @SHLN 7
   @ORI FP_High
   @POPI FP_High

   @PUSHI MantHigh
   @AND 0x7f
   @ORI FP_High
   @POPI FP_High

   @PUSHI2 MantLow FP_High
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ====================================================
# Function : FP32_NORMALIZE(Sign, Exponent, MantLow, MantHigh)
# Purpose: : Normalize the Floating point data to following
#            Exponent is signed and unbiased
#            MainLow/High contains 24 signficant bits plus GRS
#            Normal leading bit at position 26
#            Carry bit at posiiton 27
#            Minimum normal exponent -126
#            Maximum normal exponent +127
# Result:    Sign BiasedExponent Result Result+2
@FUNCTION FP32_NORMALIZE
:FP32_NORMALIZE
@PUSHRETURN
@Locals
   @Local Sign
   @Local Exponent
   @Local MantLow
   @Local MantHigh
   @Local BiasedExponent
   @Local32 Result
   @Local32 Fraction
   @Local Guard
   @Local Round
   @Local Sticky
   @Local TempJump
   @Local Shift

   @POPI4 MantHigh MantLow Exponent Sign

   @IF_EQ_AV 0 MantLow
      @IF_EQ_AV 0 MantHigh
         @MA2V 0 BiasedExponent
         @M32A2V $$$0 Result
         @JMP FP32_NORMALIZE_EXIT
      @ENDIF
   @ENDIF
   :Break2
   @WHEN
      @Call32(VA) CMP32U MantLow $$$0x8000000   # Mant32 >= ( 1<<27)
      @IF32_UGE
         @PUSH 1    # Continue Loop
      @ELSE
         @PUSH 0    # Break Loop
      @ENDIF
   @DO_NOTZERO
      @POPNULL
      @Call32(VA16) SHIFT_RIGHT_JAM32 MantLow 1
      @POP32I(V) MantLow
      @INCI Exponent
   @ENDWHEN
   @POPNULL   
   #
   @WHEN
      @Call32(VA) CMP32U MantLow $$$0x4000000  # Main32 < ( 1<<26)
      @IF32_ULT
         @PUSH 1
      @ELSE
         @PUSH 0
      @ENDIF
      @PUSHI Exponent
      @IF_LE_A -126
         @POPNULL    # Full test is AND Exponent > -126, so break if it is <= to it.
         @POPNULL
         @PUSH 0
      @ELSE
         @POPNULL
      @ENDIF
   @DO_NOTZERO
      @POPNULL   
      @Call32(V) SHL32_1 MantLow
      @POP32I(V) MantLow
      @DECI Exponent
   @ENDWHEN
   @POPNULL
   # Handle exponent overflow
   @PUSHI Exponent
   @IF_GT_A 127
      @POPNULL
      @MA2V 255 BiasedExponent
      @M32A2V $$$0 Result
      @JMP FP32_NORMALIZE_EXIT
   @ENDIF
   @POPNULL
   # Handle values below subnormal range
   @PUSHI Exponent
   @IF_LT_A -126
      @PUSH -126
      @SUBI Exponent
      @POPI Shift
      @Call32(VV16) SHIFT_RIGHT_JAM32 MantLow Shift 
      @POP32I(V) MantLow
      @MA2V -126 Exponent
   @ENDIF
   @POPNULL
   #
   # Round to nearest, ties on even

   # Fraction = Mant >> 3
   @Call32(VA16) SHR32 MantLow 3
   @POP32I(V) Fraction
   #
   # Guard = bit 2
   @PUSHI MantLow
   @AND 0x0004
   @SHRN 2
   @POPI Guard

   # Round = bit 1
   @PUSHI MantLow
   @AND 0x0002
   @SHRN 1
   @POPI Round

   # Sticky = bit 0
   @PUSHI MantLow
   @AND 0x0001
   @POPI Sticky

   # Compound IF
   # IF Guard == 1 and ( Round == 1 or Sticky == 1 or (Fraction32 & 1 ) == 1 )
   # Guard is bit 2.
   @PUSHI MantLow
   @AND 0x0004
   @IF_NOTZERO
      @POPNULL

      # Round, sticky, or retained LSB:
      # bits 1, 0, and 3.
      @PUSHI MantLow
      @AND 0x000B
      @IF_NOTZERO
         @Call32(VA) ADD32U Fraction $$$1
         @POP32I(V) Fraction
      @ENDIF
      @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
   #
   # Rounding may overflow the significand
   @Call32(VA) CMP32U Fraction $$$0x01000000
   @IF32_UGE
      @Call32(V) SHR32_1 Fraction
      @POP32I(V) Fraction
      @INCI Exponent
      @PUSHI Exponent
      @IF_GT_A 127
          @POPNULL
          @MA2V 255 BiasedExponent                
          @M32A2V $$$0 Result
          @JMP FP32_NORMALIZE_EXIT
      @ENDIF
      @POPNULL
   @ENDIF
   #
   # Normal or sub-normal
   @Call32(VA) CMP32U Fraction $$$0
   @IF32_EQ
      @MA2V 0 BiasedExponent
      @M32A2V $$$0 Result
      @JMP FP32_NORMALIZE_EXIT      
   @ENDIF
   @Call32(VA) CMP32U Fraction $$$0x800000
   @IF32_ULT
      @MA2V 0 BiasedExponent
  @ELSE
      @PUSHI Exponent
      @ADD 127
      @POPI BiasedExponent
  @ENDIF
  #
  # Return Results
  @M32V2V Fraction Result
:FP32_NORMALIZE_EXIT
  @PUSHI4 Sign BiasedExponent Result Result+2

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# 
#


# ========================
# Function: SHIFT_RIGHT_JAM32(ValueLow, ValueHigh, Count):Value32
@FUNCTION SHIFT_RIGHT_JAM32
:SHIFT_RIGHT_JAM32
@PUSHRETURN
@Locals
   @Local Count
   @Local ValueLow
   @Local ValueHigh
   @Local Index
   @Local32 Mask
   @Local32 LostBits
   @Local32 Result


   @POPI3 Count ValueHigh ValueLow
   @M32V2V ValueLow Result

   @IF_NEQ_AV 0 Count
      @PUSHI Count
      @IF_GE_A 32
          @IF_NEQ_AV 0 ValueLow             
             @M32A2V $$$1 Result
          @ELSE
              @IF_NEQ_AV 0 ValueHigh
                 @M32A2V $$$1 Result
              @ENDIF
          @ENDIF
      @ELSE
          # Count has to be between 1 and 31
          # Effect Mask=(1 << Count) -1
          @M32A2V $$$2 Mask
          @ForIA2V Index 1 Count     # By starting at 1 loop will go for Count-1 steps
              @Call32(V) SHL32_1 Mask
              @POP32I(V) Mask
          @Next Index
          @Call32(VA) SUB32U Mask $$$1
          @POP32I(V) Mask
          #
          @Call32(VV) AND32 ValueLow Mask
          @POP32I(V) LostBits
          #
          @Call32(VV16) SHR32 ValueLow Count
          @POP32I(V) Result
          #
          @Call32(VA) CMP32U LostBits $$$0
          @IF32_NE
              @Call32(VA) OR32 Result $$$1
              @POP32I(V) Result
          @ENDIF
       @ENDIF
       @POPNULL
   @ENDIF
   @PUSH32I(V) Result
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ==================================================
# Function: FP_ADD
# Purpose : IEEE binary32 addition, round-to-nearest-even
# Inputs  : [ ... FP1_Low FP1_High FP2_Low FP2_High ]
# Outputs : [ ... Result_Low Result_High ]
# Notes   : FP32_NORMALIZE expects unbiased exponent and
#           27-bit significand (24 significand bits + 3 GRS bits).
#           Current provisional policy for NaN/Inf input:
#           set FP_INVALID and return +0.
# ==================================================
@FUNCTION FP_ADD
:FP_ADD
@PUSHRETURN
@Locals
    @Local32 FP1
    @Local32 FP2
    @Local Sign1
    @Local Sign2
    @Local Exp1
    @Local Exp2
    @Local32 Mant1
    @Local32 Mant2
    @Local32 Result
    @Local ResultSign
    @Local ResultExp
    @Local Shift

    # Consume the four input words. No operands remain on
    # the evaluation stack after these two pops.
    @POP32I(V) FP2
    @POP32I(V) FP1

    # Define a safe result for all early-exit paths.
    @M32A2V $$$0 Result
    @MA2V 0 ResultSign
    @MA2V 0 ResultExp

    # Unpack: Sign, biased exponent, 24-bit significand.
    @Call32(V) FP32_UNPACK FP1
    @POPI4 Mant1+2 Mant1 Exp1 Sign1
    @Call32(V) FP32_UNPACK FP2
    @POPI4 Mant2+2 Mant2 Exp2 Sign2

    # Provisional special-value handling: exponent 255.
    # @IF_EQ_AV tests locals directly; no evaluation-stack
    # Boolean is introduced.
    @IF_EQ_AV 255 Exp1
        @MA2V FP_INVALID FP_Status
        @JMP FP_ADD_QEXIT
    @ENDIF
    @IF_EQ_AV 255 Exp2
        @MA2V FP_INVALID FP_Status
        @JMP FP_ADD_QEXIT
    @ENDIF

    # Both zero: retain common sign, otherwise return +0
    # (round-to-nearest-even convention).
    @IF_EQ_AV 0 Mant1
        @IF_EQ_AV 0 Mant1+2
            @IF_EQ_AV 0 Mant2
                @IF_EQ_AV 0 Mant2+2
                    @IF_EQ_VV Sign1 Sign2
                        @MV2V Sign1 ResultSign
                    @ENDIF
                    @JMP FP_ADD_QEXIT
                @ENDIF
            @ENDIF
        @ENDIF
    @ENDIF

    # One zero: return the other operand without GRS
    # extension or normalization. FP32_PACK masks the
    # implicit leading significand bit for normal numbers.
    @IF_EQ_AV 0 Mant1
        @IF_EQ_AV 0 Mant1+2
            @M32V2V Mant2 Result
            @MV2V Sign2 ResultSign
            @MV2V Exp2 ResultExp
            @JMP FP_ADD_QEXIT
        @ENDIF
    @ENDIF
    @IF_EQ_AV 0 Mant2
        @IF_EQ_AV 0 Mant2+2
            @M32V2V Mant1 Result
            @MV2V Sign1 ResultSign
            @MV2V Exp1 ResultExp
            @JMP FP_ADD_QEXIT
        @ENDIF
    @ENDIF

    # Convert biased exponent to signed unbiased exponent.
    # For subnormals the effective exponent is -126.
    @IF_EQ_AV 0 Exp1
        @MA2V -126 Exp1
    @ELSE
        @PUSHI Exp1
        @SUB 127
        @POPI Exp1
    @ENDIF
    @IF_EQ_AV 0 Exp2
        @MA2V -126 Exp2
    @ELSE
        @PUSHI Exp2
        @SUB 127
        @POPI Exp2
    @ENDIF

    # Extend significands by 3 GRS positions BEFORE alignment.
    @Call32(VA16) SHL32 Mant1 3
    @POP32I(V) Mant1
    @Call32(VA16) SHL32 Mant2 3
    @POP32I(V) Mant2

    # Signed exponent difference. Shift > 0 means FP1 has
    # the larger exponent; Shift < 0 means FP2 does.
    @PUSHI Exp1
    @SUBI Exp2
    @POPI Shift

    # Result exponent starts at Exp1; change it only when
    # Exp2 is greater.
    @MV2V Exp1 ResultExp

    @PUSHI Shift
    @IF_GT_A 0
        # Exp1 > Exp2: align FP2 downward.
        @Call32(VV16) SHIFT_RIGHT_JAM32 Mant2 Shift
        @POP32I(V) Mant2
    @ELSE
        @IF_LT_A 0
            # Exp2 > Exp1: shift FP1 by -Shift.
            @PUSH 0
            @SUBI Shift
            @POPI Shift
            @Call32(VV16) SHIFT_RIGHT_JAM32 Mant1 Shift
            @POP32I(V) Mant1
            @MV2V Exp2 ResultExp
        @ENDIF
    @ENDIF
    @POPNULL               # Remove saved signed difference.

    # Equal signs: add magnitudes. Different signs: subtract
    # smaller aligned magnitude from larger aligned magnitude.
    @IF_EQ_VV Sign1 Sign2
        @Call32(VV) ADD32U Mant1 Mant2
        @POP32I(V) Result
        @MV2V Sign1 ResultSign
    @ELSE
        @Call32(VV) CMP32U Mant1 Mant2
        @IF32_UGT
            @Call32(VV) SUB32U Mant1 Mant2
            @POP32I(V) Result
            @MV2V Sign1 ResultSign
        @ELSE
            @IF32_ULT
                @Call32(VV) SUB32U Mant2 Mant1
                @POP32I(V) Result
                @MV2V Sign2 ResultSign
            @ELSE
                # Exact cancellation, round-to-nearest-even: +0.
                @M32A2V $$$0 Result
                @MA2V 0 ResultSign
                @MA2V 0 ResultExp
                @JMP FP_ADD_QEXIT
            @ENDIF
        @ENDIF
    @ENDIF

    # Normalize/round returns Sign, biased exponent,
    # significand low word, significand high word.
    @PUSHI4 ResultSign ResultExp Result Result+2
    @CALL FP32_NORMALIZE
    @POPI4 Result+2 Result ResultExp ResultSign

:FP_ADD_QEXIT
    # The only evaluation-stack output is the packed FP32.
    @PUSHI4 ResultSign ResultExp Result Result+2
    @CALL FP32_PACK
    @POP32I(V) Mant1
    @PUSH32I(V) Mant1
    @Call32(V) FP_SET_RESULT_FLAGS Mant1
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ============================================================
# FP_SUB - IEEE 754 binary32 subtraction
#
# Input stack:
#    A_Low, A_High, B_Low, B_High
#
# Output stack:
#    Result_Low, Result_High
#
# Computes A - B by calling FP_ADD(A, -B).
# ============================================================

@FUNCTION FP_SUB
:FP_SUB
@PUSHRETURN
@Locals
    @Local32 A
    @Local32 B

    @POP32I(V) B
    @POP32I(V) A

    # Negate B by toggling its sign bit.
    @PUSHI B+2
    @XOR 0x8000
    @POPI B+2

    # Reuse the complete FP_ADD implementation.
    @Call32(VV) FP_ADD A B
    
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ==========================================================
# FP_MUL - IEEE 754 binary32 multiplication
# Input: A_Low A_High B_Low B_High
# Output: Result_Low, Result_High
# Computers A*B
# ==========================================================
@FUNCTION FP_MUL
:FP_MUL
@PUSHRETURN
@Locals
   @Local32 AVal
   @Local32 BVal
   @Local SignA
   @Local ExpA
   @Local32 MantA
   @Local SignB
   @Local ExpB
   @Local32 MantB
   @Local SignR
   @Local ExpR
   @Local32 MantR
   @Local UnbiasedA
   @Local UnbiasedB
   @Local BiasedExpR

   @POP32I(V) BVal
   @POP32I(V) AVal

   # Unpack operands
   @Call32(V) FP32_UNPACK AVal
   @POP32I(V) MantA
   @POPI2 ExpA SignA
   @Call32(V) FP32_UNPACK BVal
   @POP32I(V) MantB
   @POPI2 ExpB SignB

   # Calculate Result Sign
   @PUSHI SignA
   @XORI SignB
   @POPI SignR

   # Handle Zero Operands

   @IF_EQ_AV 0 MantA
      @IF_EQ_AV 0 MantA+2
         @JMP FP32_MUL_ZERO
      @ENDIF
   @ENDIF
   @IF_EQ_AV 0 MantB
      @IF_EQ_AV 0 MantB+2
          @JMP FP32_MUL_ZERO
      @ENDIF
   @ENDIF

   # Calculate unbiased exponents
   @IF_EQ_AV 0 ExpA
      @MA2V -126 UnbiasedA
      @WHEN
        @PUSHI MantA+2  @AND 0x0080
        @CMP 0 @POPNULL
        @IF_ZFLAG @PUSH 1  @ELSE  @PUSH 0 @ENDIF
     @DO_NOTZERO
        @POPNULL
        @Call32(V) SHL32_1 MantA
        @POP32I(V) MantA
        @DECI UnbiasedA        
     @ENDWHEN
     @POPNULL
   @ELSE
      @PUSHI ExpA
      @SUB 127
      @POPI UnbiasedA
   @ENDIF
   @IF_EQ_AV 0 ExpB
      @MA2V -126 UnbiasedB
      @WHEN
         @PUSHI MantB+2 @AND 0x0080
         @CMP 0 @POPNULL
         @IF_ZFLAG @PUSH 1 @ELSE @PUSH 0 @ENDIF
      @DO_NOTZERO
         @POPNULL
         @Call32(V) SHL32_1 MantB
         @POP32I(V) MantB
         @DECI UnbiasedB
      @ENDWHEN
      @POPNULL
   @ELSE
      @PUSHI ExpB
      @SUB 127
      @POPI UnbiasedB
   @ENDIF
   
   @PUSHI UnbiasedA
   @ADDI UnbiasedB
   @POPI ExpR

   # Multiple MantA*MantB as 24x24 bit mul
   @Call32(VV) MUL24X24U MantA MantB
   @CALL FP32_EXTRACT_PRODUCT
   
   @ADDI ExpR         # ExpR = ExpR + ExpAdjust
   @POPI ExpR   
   @POP32I(V) MantR

   # Normalize and route to nearest.
   @PUSHI SignR
   @PUSHI ExpR
   @PUSH32I(V) MantR
   @CALL FP32_NORMALIZE
   :FP32_MUL_RETURN
   @CALL FP32_PACK
    @POP32I(V) MantR
    @PUSH32I(V) MantR
    @CALL FP_SET_RESULT_FLAGS
    @PUSH32I(V) MantR
@EndLocals
@POPRETURN
@RET
# Utility block to handle special case zero return.
:FP32_MUL_ZERO
   @PUSHI SignR
   @PUSH 0 @PUSH 0 @PUSH 0
   @JMP FP32_MUL_RETURN

   




############# Notes on logic of using Parital sums to manage a required 48 bit multiply, require these extra bits to properly handle overflow.



   # We need to multiple as if we had 48 bit math, but we only have 32 bit math
   # So build up the higher words with partial products. so non is biggefr than 32 bits
   #  A = ( AHigh << 16) | ALow
   #  B = ( BHigh << 16) | BLow
   #  T0 = AL * BL    16x16=32 bits
   #  T1 = AH * BL    8x16=24 bits
   #  T2 = AL * BL    16x8=24 bits
   #  T3 = AH * BH    8x8 =16 bits
   #  P0 = low16(T0)
   #  Sum1 = high16(T0) + low16(T1) + low16(T2)
   #  P1 = low16(Sum1)
   #  Sum2 = high16(T1) + high16(T2) + T3 + high16(Sum1)
   #  P2 = low16(Sum2)
   # 48 bit result is P0:bits(0-15) P1:bits(16-31) P2:bits(32-47)
   #
   # TO support this will built two helper functions MUL24x24U and PROD48TO32

:FP32_MUL_EXIT


@ENDFUNCTION


# ================================
# Support: FP32_EXTRACT_PRODUCT
# Input: 48 bit product P0 P1 P2
# Output: MantLow MantHigh ExpAdjust
# Convert 48 bit unsigned significand product into a 27 bit extended mantissa
# ================================
# ==========================================
# Support: FP32_EXTRACT_PRODUCT
#
# Input:  P0 P1 P2 (48-bit product)
# Output: MantLow MantHigh ExpAdjust
#
# Converts a normalized 48-bit product into
# a 27-bit extended mantissa with sticky bit.
# ==========================================

@FUNCTION FP32_EXTRACT_PRODUCT
:FP32_EXTRACT_PRODUCT
@PUSHRETURN
@Locals
   @Local P0
   @Local P1
   @Local P2
   @Local ExpAdjust
   @Local Sticky
   @Local ShiftCount
   @Local StickyMask

   @POPI3 P2 P1 P0

   # Default: bit 46 set, bit 47 clear.
   # Total shift = 20 bits (16 + 4).
   @MA2V 0 ExpAdjust
   @MA2V 4 ShiftCount
   @MA2V 0x000F StickyMask

   # If bit 47 is set, shift 21 instead.
   @PUSHI P2
   @AND 0x8000

   @IF_NOTZERO
      @MA2V 1 ExpAdjust
      @MA2V 5 ShiftCount
      @MA2V 0x001F StickyMask
   @ENDIF
   @POPNULL

   # Calculate sticky from discarded bits.
   #
   # Original P0: all 16 bits discarded.
   # Original P1: lowest 4 or 5 bits discarded.

   @PUSHI P1
   @ANDI StickyMask
   @ORI P0

   @IF_NOTZERO
      @MA2V 1 Sticky
   @ELSE
      @MA2V 0 Sticky
   @ENDIF
   @POPNULL

   # Shift the upper 32 bits down by 16.
   @MV2V P1 P0
   @MV2V P2 P1

   # Shift remaining 4 or 5 bits.
   @Call32(VV16) SHR32 P0 ShiftCount
   @POP32I(V) P0

   # Jam discarded bits into bit 0.
   @PUSHI P0
   @ORI Sticky
   @POPI P0

   # Return 27-bit mantissa and adjustment.
   @PUSH32I(V) P0
   @PUSHI ExpAdjust

@EndLocals
@POPRETURN
@RET   
@ENDFUNCTION

# =================================
# Support: MUL24X24U
# Input: A_LOW, A_HIGH, B_LOW, B_HIGH
# Output: ProdLow, ProdMid, ProdHigh
# =================================
@FUNCTION MUL24X24U
:MUL24X24U
@PUSHRETURN
@Locals
   @Local32 AIn
   @Local32 BIn
   @Local32 T0
   @Local32 T1
   @Local32 T2
   @Local32 T3
   @Local32 Reg1
   @Local32 Reg2
   @Local P0
   @Local P1
   @Local P2

   @POP32I(V) BIn
   @POP32I(V) AIn

   # Before doing math make sure top word is zeroed in temp registers
   @MA2V 0 Reg1+2
   @MA2V 0 Reg2+2

   # T0 = AL * BL
   @MV2V AIn Reg1
   @MV2V BIn Reg2
   @Call32(VV) MUL32U Reg1 Reg2
   @POP32I(V) T0
   # T1 = AH*BL
   @MA2V 0 Reg1+2
   @MA2V 0 Reg2+2
   @MV2V AIn+2 Reg1
   @MV2V BIn Reg2
   @Call32(VV) MUL32U Reg1 Reg2
   @POP32I(V) T1
   # T2 = AL*BH
   @MA2V 0 Reg1+2
   @MA2V 0 Reg2+2
   @MV2V AIn Reg1
   @MV2V BIn+2 Reg2
   @Call32(VV) MUL32U Reg1 Reg2
   @POP32I(V) T2
   # T3 = AH*BH
   @MA2V 0 Reg1+2
   @MA2V 0 Reg2+2
   @MV2V AIn+2 Reg1
   @MV2V BIn+2 Reg2
   @Call32(VV) MUL32U Reg1 Reg2
   @POP32I(V) T3   
   #
   # We'll reused Reg1 and Reg2 to sum up the products
   #
   # P0=low16(T0)
   @MV2V T0 P0
   # Sum1 = High16(T0) + low16(T1) + Low16(T2)
   @MA2V 0 Reg1+2
   @MV2V T0+2 Reg1
   @MA2V 0 Reg2+2
   @MV2V T1 Reg2
   @Call32(VV) ADD32U Reg1 Reg2
   @POP32I(V) Reg1
   @MA2V 0 Reg2+2
   @MV2V T2 Reg2
   @Call32(VV) ADD32U Reg1 Reg2
   @POP32I(V) Reg1
   @MV2V Reg1 P1
   #
   # Sum2 = high16(T1)+high16(T2)+T3+high16(Sum1)
   @MV2V Reg1+2 Reg1     # Reg1==Sum1 we only need high word once now
   @MA2V 0 Reg1+2
   @Call32(VV) ADD32U Reg1 T3   # high16(sum1)+T3
   @POP32I(V) Reg1
   @MA2V 0 Reg2+2
   @MV2V T2+2 Reg2
   @Call32(VV) ADD32U Reg1 Reg2   # + high(T2)
   @POP32I(V) Reg1
   @MA2V 0 Reg2+2
   @MV2V T1+2 Reg2
   @Call32(VV) ADD32U Reg1 Reg2   # + high(T1)
   @POP32I(V) Reg1            
   @MV2V Reg1 P2           # P2=Low(Sum2)

   @PUSHI3 P0 P1 P2
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ===================================
# Support function: FP_SET_RESULT_FLAGS(ResultLow,ResultHigh)
# Sets the Flags32 soft register with the status of the most recent function
# ===================================
@FUNCTION FP_SET_RESULT_FLAGS
:FP_SET_RESULT_FLAGS
@PUSHRETURN
@Locals
   @Local32 Result

   @POP32I(V) Result

   @MA2V 0 Flags32
   # Flags32.Z
   @PUSHI Result+2
   @AND 0x7fff
   @ORI Result
   @IF_ZERO
      @PUSHI Flags32
      @OR Z32Flag
      @POPI Flags32
   @ENDIF
   @POPNULL
   #
   # Flags32.N
   @PUSHI Result+2
   @AND 0x8000
   @IF_NOTZERO
      @PUSHI Flags32
      @AND Z32Flag
      @IF_ZERO
         @PUSHI Flags32
         @OR N32Flag
         @POPI Flags32
      @ENDIF
      @POPNULL
   @ENDIF
   @POPNULL
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ==========================================
# FP_CMP: Compare floating point values
# Input: (a_low, a_high, b_low, b_high)
# output: ( --- ) Flags32 set
# ==========================================
@FUNCTION FP_CMP
:FP_CMP
@PUSHRETURN
@Locals
   @Local32 AVal
   @Local32 BVal
   @Local Neg_A
   @Local Neg_B

   @POP32I(V) BVal
   @POP32I(V) AVal

   # Capture old Sign flags
   @PUSHI AVal+2
   @AND 0x8000
   @POPI Neg_A
   @PUSHI BVal+2
   @AND 0x8000
   @POPI Neg_B
   #
   # Clear signs
   @PUSHI AVal+2
   @AND 0x7fff
   @POPI AVal+2
   @PUSHI BVal+2
   @AND 0x7fff
   @POPI BVal+2
   #
   @IF_NEQ_VV Neg_A Neg_B
      # Opposite signs.
      # handle +0 vs -0
      @PUSHI AVal
      @ORI AVal+2
      @ORI BVal
      @ORI BVal+2
      @IF_ZERO
         @MA2V Z32Flag Flags32
      @ELSE
         # Negative so A < B
         @IF_NEQ_AV 0 Neg_A
            @PUSH N32Flag
            @OR C32Flag
            @POPI Flags32
         @ELSE
            # Else A > B 
            @MA2V 0 Flags32
         @ENDIF
      @ENDIF
      @POPNULL
   @ELSE
      # Same sign cases
      @IF_NEQ_AV 0 Neg_A
          # Both Negative
          @Call32(VV) CMP32U BVal AVal
      @ELSE
          @Call32(VV) CMP32U AVal BVal
      @ENDIF
      # Convert unsigned borrow into signed negative
      @IF32_CARRY
         @PUSHI Flags32
         @OR N32Flag
         @POPI Flags32
      @ENDIF
  @ENDIF
            
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ==========================================================
# FP_DIV - IEEE 754 binary32 division
#
# Input:  A_Low A_High B_Low B_High
# Output: Result_Low Result_High
#
# Computes A / B
#
# Initial implementation:
#   - Finite normalized operands
#   - Zero numerator
#   - Zero divisor handled separately
#   - Subnormal and NaN/Infinity support to follow
# ==========================================================
@FUNCTION FP_DIV
:FP_DIV
@PUSHRETURN
@Locals
   @Local32 AVal
   @Local32 BVal

   @Local SignA
   @Local ExpA
   @Local32 MantA

   @Local SignB
   @Local ExpB
   @Local32 MantB

   @Local SignR
   @Local ExpR
   @Local32 MantR

   @Local UnbiasedA
   @Local UnbiasedB
   @Local ExpAdjust

   # Retrieve operands in reverse stack order.
   @POP32I(V) BVal
   @POP32I(V) AVal

   # Unpack numerator.
   @Call32(V) FP32_UNPACK AVal
   @POP32I(V) MantA
   @POPI2 ExpA SignA

   # Unpack denominator.
   @Call32(V) FP32_UNPACK BVal
   @POP32I(V) MantB
   @POPI2 ExpB SignB

   # Result sign = SignA XOR SignB.
   @PUSHI SignA
   @XORI SignB
   @POPI SignR

   # Check for zero numerator.
   @IF_EQ_AV 0 MantA
      @IF_EQ_AV 0 MantA+2
         @JMP FP32_DIV_ZERO_NUMERATOR
      @ENDIF
   @ENDIF

   # Check for zero denominator.
   @IF_EQ_AV 0 MantB
      @IF_EQ_AV 0 MantB+2
         @JMP FP32_DIV_ZERO_DENOMINATOR
      @ENDIF
   @ENDIF

   # Convert exponents to unbiased form.
   @IF_EQ_AV 0 ExpA
      @MA2V -126 UnbiasedA
   @ELSE
      @PUSHI ExpA
      @SUB 127
      @POPI UnbiasedA
   @ENDIF

   @IF_EQ_AV 0 ExpB
      @MA2V -126 UnbiasedB
   @ELSE
      @PUSHI ExpB
      @SUB 127
      @POPI UnbiasedB
   @ENDIF

   # Division exponent = ExpA - ExpB.
   @PUSHI UnbiasedA
   @SUBI UnbiasedB
   @POPI ExpR

   # Divide 24-bit significands.
   @Call32(VV) DIV24X24U MantA MantB

   # Helper returns:
   #   ExpAdjust (16-bit)
   #   Quotient  (32-bit)
   #
   # Stack: ExpAdjust, Quotient_Low, Quotient_High

   @POP32I(V) MantR
   @POPI ExpAdjust

   # Apply quotient normalization adjustment.
   @PUSHI ExpR
   @ADDI ExpAdjust
   @POPI ExpR

   # Normalize and round.
   @PUSHI SignR
   @PUSHI ExpR
   @PUSH32I(V) MantR
   @CALL FP32_NORMALIZE

   @JMP FP32_DIV_RETURN

# ----------------------------------------------------------
# Special case: numerator is zero
# ----------------------------------------------------------
:FP32_DIV_ZERO_NUMERATOR

   # Produce signed zero.
   @PUSHI SignR
   @PUSH 0
   @PUSH 0
   @PUSH 0
   @JMP FP32_DIV_RETURN

# ----------------------------------------------------------
# Special case: denominator is zero
# ----------------------------------------------------------
:FP32_DIV_ZERO_DENOMINATOR

   # Temporary behavior: signed infinity.
   # This is correct for finite nonzero / zero,
   # but 0/0 requires NaN handling.
   @PUSHI SignR
   @PUSH 255
   @PUSH 0
   @PUSH 0
   @JMP FP32_DIV_RETURN

# ----------------------------------------------------------
# Pack result, set flags, return.
# ----------------------------------------------------------
:FP32_DIV_RETURN

   @CALL FP32_PACK

   # Preserve packed result while setting flags.
   @POP32I(V) MantR
   @PUSH32I(V) MantR
   @CALL FP_SET_RESULT_FLAGS

   # Restore the result for the caller.
   @PUSH32I(V) MantR

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ================================
# Support: DIV24X24U
# Input: MantA, MantB
# Output: ExpAdjust Quotient
# ================================
@FUNCTION DIV24X24U
:DIV24X24U
@PUSHRETURN
@Locals
   @Local32 Dividend
   @Local32 Divisor
   @Local32 Quotient
   @Local32 Remainder
   @Local Bit
   @Local ExpAdjust
   @Local Index

   @POP32I(V) Divisor
   @POP32I(V) Dividend

   @Call32(VV) CMP32U Dividend Divisor

   @IF32_ULT
      @Call32(V) SHL32_1 Dividend
      @POP32I(V) Remainder
      @MA2V -1 ExpAdjust
   @ELSE
      @M32V2V Dividend Remainder
      @MA2V 0 ExpAdjust
   @ENDIF

   @M32A2V $$$0 Quotient

   @ForIA2B Index 0 27
      @Call32(V) SHL32_1 Quotient
      @POP32I(V) Quotient
      @Call32(VV) CMP32U Remainder Divisor
      @IF32_UGE
         @Call32(VV) SUB32U Remainder Divisor
         @POP32I(V) Remainder
         @Call32(VA) OR32 Quotient $$$1
         @POP32I(V) Quotient
      @ENDIF
      @IF_NEQ_AV 26 Index
         @Call32(V) SHL32_1 Remainder
         @POP32I(V) Remainder
      @ENDIF
   @Next Index

   @Call32(VA) CMP32U Remainder $$$0
   @IF32_NE
      @Call32(VA) OR32 Quotient $$$1
      @POP32I(V) Quotient
   @ENDIF

   @PUSHI ExpAdjust
   @PUSH32I(V) Quotient
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ===================================
# FP2S: (FP32, StrPtr, MaxLength)
# Return: >=0 number of characters in generated strng
#         -1 Insufficent buffer size, -2 Invalid buffer
# ===================================

# This is the workspace structure
:FPWorkSpace
=FPW_Digits 0
"012345678"   # Max 9 significate decimal digits
:Here
=FPW_DigitCount Here-FPWorkSpace
0
:Here
=FPW_Exponent10 Here-FPWorkSpace
0
:Here
=FPW_GuardDigit Here-FPWorkSpace
0
:Here
=FPW_Sticky Here-FPWorkSpace
0
:Here
=FPW_Size Here-FPWorkSpace



@FUNCTION FP2S
:FP2S
@PUSHRETURN
@Locals
    @Local32 FPIn
    @Local String
    @Local MaxStrSize
    @Local ReturnCode
    @Local Sign
    @Local Exponent
    @Local32 Fraction
    @Local DecExp
    @Local StrPtr
    @Local DigitCount
    @Local FormatMode
    @Local OutputLength

    @POPI2 MaxStrSize String
    @POP32I(V) FPIn

    # Validate
    @MA2V ERROR_INVALID_VALUE ReturnCode

    @IF_EQ_AV 0 String
       @JMP FP2S_EXIT
    @ENDIF

    @PUSHI MaxStrSize
    @IF_LT_A 2
       @POPNULL
       @MA2V ERROR_INVALID_SIZE ReturnCode
       @JMP FP2S_EXIT
    @ENDIF
    @POPNULL
    
    @PUSH 0
    @POPII String    # Null String

    # Classify Input
    @PUSHI FPIn+2
    @AND 0x8000
    @IF_NOTZERO  @MA2V 1 Sign @ELSE @MA2V 0 Sign @ENDIF
    @POPNULL

    @PUSHI FPIn+2
    @AND 0x7f80    # Bits 23:30 of high word
    @SHRN 7
    @POPI Exponent

    @PUSHI FPIn
    @POPI Fraction   # All of low word
    @PUSHI FPIn+2
    @AND 0x7f        # Bits 16:22 of high word
    @POPI Fraction+2

    @IF_EQ_AV 255 Exponent
       @Call32(VA) CMP32U Fraction $$$0
       @IF32_NE
          @MA2V ERROR_NAN_CODE ReturnCode
       @ELSE
          @MA2V ERROR_INFINITY_CODE ReturnCode
       @ENDIF
       @JMP FP2S_EXIT
    @ENDIF
    # Handle Zero
    @IF_EQ_AV 0 Exponent
       @Call32(VA) CMP32U Fraction $$$0
       @IF32_EQ
           @IF_NEQ_AV 0 Sign
              @MA2V 2 OutputLength
           @ELSE
              @MA2V 1 OutputLength
           @ENDIF
           @PUSHI OutputLength
           @ADD 1
           @IF_GT_V MaxStrSize
               @POPNULL
               @MA2V ERROR_INVALID_SIZE ReturnCode
               @JMP FP2S_EXIT
           @ENDIF
           @POPNULL
           @MV2V String StrPtr

           @IF_NEQ_AV 0 Sign
              @PUSH "-\0"
              @STOREBII StrPtr
             @INCI StrPtr
          @ENDIF
          @PUSH "0\0"
          @POPII StrPtr
          @MV2V OutputLength ReturnCode
          @JMP FP2S_EXIT
       @ENDIF
    @ENDIF
    
    # Clear Sign bit
    @PUSHI FPIn+2
    @AND 0x7fff
    @POPI FPIn+2

    # Normalize FPIn in range [1.0, 10.0)
    @Call32(V) FP2S_NORMALIZE_DECIMAL FPIn
    @POPI DecExp
    @POP32I(V) FPIn

    # Extrat significan decimal digits
    @Call(A) FP2S_CLEAR_WORKSPACE FPWorkSpace
    @Call32(VA16) FP2S_EXTRACT_DIGITS FPIn FPWorkSpace

    # Workspace countains upto 9 significan digits, digit count gurad digts, sticky flag

    @Call(A) FP2S_ROUND_DIGITS FPWorkSpace

    # If rounding may cause decimal exponent increase 9.999999 -> 1.00000E1
    @IF_NOTZERO
       @INCI DecExp
    @ENDIF
    @POPNULL

    # Remove Insignificat trailing zeros
    @Call(A) FP2S_TRIM_DIGITS FPWorkSpace

    @PUSHI FPWorkSpace+FPW_DigitCount
    @POPI DigitCount

    # Determin output format
    @Call(VV) CalculateFixedLength DigitCount DecExp

    @IF_LE_A 10
       @MA2V FIXED FormatMode
       @POPI OutputLength
    @ELSE
       @POPNULL
       @MA2V SCIENTIFIC FormatMode
       @Call(V) CalculateScientificLength DigitCount
       @POPI OutputLength
    @ENDIF

    @IF_NEQ_AV 0 Sign
       @INCI OutputLength
    @ENDIF
    
    # Validate output buffer
    @PUSHI OutputLength
    @ADD 1
    @IF_GT_V MaxStrSize
       @POPNULL
       @MA2V ERROR_INVALID_SIZE ReturnCode
       @JMP FP2S_EXIT
    @ENDIF
    @POPNULL

    # Generate output string
    @MV2V String StrPtr
    @IF_NEQ_AV 0 Sign
       @PUSH "-\0"
       @POPII StrPtr
       @INCI StrPtr
    @ENDIF
    
    @IF_EQ_AV FIXED FormatMode
       @Call(VVA) FP2S_FORMAT_FIXED StrPtr DecExp FPWorkSpace
    @ELSE
       @Call(VVA) FP2S_FORMAT_SCIENTIFIC StrPtr DecExp FPWorkSpace
    @ENDIF

    @MV2V OutputLength ReturnCode
    :FP2S_EXIT
    @PUSHI ReturnCode
@EndLocals
@POPRETURN
@RET    
@ENDFUNCTION




# ==========================================
# FP2S_CLEAR_WORKSPACE(FPWorkspace)
#
# Clears all 17 bytes of FPWorkspace.
#
# Arguments: None
# Returns:   0 (16-bit)
#
# Workspace:
#   FPW_Digits       9 bytes
#   FPW_DigitCount   2 bytes
#   FPW_Exponent10   2 bytes
#   FPW_GuardDigit   2 bytes
#   FPW_Sticky       2 bytes
# ==========================================

@FUNCTION FP2S_CLEAR_WORKSPACE
:FP2S_CLEAR_WORKSPACE
@PUSHRETURN
@Locals
    @Local Ptr
    @Local Count

    @POPI Ptr

    
    @ForIA2B Count 0 FPW_Size
        @PUSH 0
        @STOREBII Ptr
        @INCI Ptr
    @Next Count


    @EndLocals
    @POPRETURN
    @RET
@ENDFUNCTION
# ==================================================
# FP2S_EXTRACT_DIGITS(FPIn, WorkSpace)
# ==================================================
@FUNCTION FP2S_EXTRACT_DIGITS
:FP2S_EXTRACT_DIGITS
@PUSHRETURN
@Locals
   @Local32 FPIn
   @Local32 Low
   @Local WorkSpace
   @Local ShiftVal
   @Local ShiftRev
   @Local Index
   @Local Carry
   @Local DigitPtr
=High Low+2

   @POPI WorkSpace
   @POP32I(V) FPIn

   @PUSHI FPIn+2
   @SHRN 7
   @AND 0xff
   @SUB 122
   @POPI ShiftVal

   @MV2V FPIn Low
   @PUSHI FPIn+2
   @AND 0x7f
   @OR 0x80
   @POPI High

   # High = ( High << Shift) | (Low >> (16 - Shift))
   @PUSHI High
   @ForIA2V Index 0 ShiftVal
      @SHL
   @Next Index
   @PUSH 16
   @SUBI ShiftVal
   @POPI ShiftRev
   @PUSHI Low 
   @ForIA2V Index 0 ShiftRev
      @SHR
   @Next Index
   @ORS
   @POPI High
   # Low = Low << Shift
   @PUSHI Low
   @ForIA2V Index 0 ShiftVal
      @SHL
   @Next Index
   @POPI Low

   @PUSHI WorkSpace
   @ADD FPW_Digits
   @POPI DigitPtr
   
   @ForIA2B Index 0 9
      # Digits[index]=High>>12
      @PUSHI High
      @SHRN 12
      @STOREBII DigitPtr
      @INCI DigitPtr
      # High=High& 0xfff
      @PUSHI High
      @AND 0xfff @POPI High
      # Carry = ( Low >> 15) + (Low >> 13)
      @PUSHI Low
      @SHRN 13
      @DUP
      @SHRN 2
      @ADDS
      @POPI Carry
      # Low = Low * 10
      @PUSHI Low
      @SHL
      @DUP
      @SHLN 2
      @ADDS
      @IF_CARRY
          @INCI Carry
      @ENDIF
      @POPI Low
      #
      # High = High*10 + Carry
      @PUSHI High
      @SHL
      @DUP
      @SHLN 2
      @ADDS
      @ADDI Carry
      @POPI High
   @Next Index

   # DigitCount = 9
   @PUSH 9
   @PUSHI WorkSpace
   @ADD FPW_DigitCount
   @POPS
   # GuardDigit = High >> 12
   @PUSHI High
   @SHRN 12
   @PUSHI WorkSpace
   @ADD FPW_GuardDigit
   @POPS
   # Stick = (( High & 0xfff) | Low ) != 0
   @PUSHI High
   @AND 0xfff
   @ORI Low
   @IF_NOTZERO
      @POPNULL
      @PUSH 1
   @ELSE
      @POPNULL
      @PUSH 0
   @ENDIF

   @PUSHI WorkSpace
   @ADD FPW_Sticky
   @POPS
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
      

   
      


# ============================================================
# FP2S_MANTISSA_TO_DECIMAL
#
# Input:  [ Mantissa(32) ]
# Output: FPW_Digits     numeric digits 0..9
#         FPW_DigitCount number of digits
# Return: 0
#
# Mantissa must be in range 0..0x00FFFFFF.
# ============================================================

@FUNCTION FP2S_MANTISSA_TO_DECIMAL
:FP2S_MANTISSA_TO_DECIMAL
@PUSHRETURN
@Locals
    @Local32 Mantissa
    @Local Ptr
    @Local Count
    @Local Digit

    @POP32I(V) Mantissa

    # Convert mantissa to ASCII in the digit workspace.
    @PUSH FPWorkSpace+FPW_Digits
    @PUSH32I(V) Mantissa
    @PUSH 10
    @CALL i32tos

    # Convert ASCII digits to numeric digits in place.
    @MA2V FPWorkSpace+FPW_Digits Ptr
    @MA2V 0 Count

    @PUSHII Ptr
    @AND 0xff
    @WHILE_NOTZERO
        @POPNULL

        @PUSHII Ptr
        @AND 0xff
        @SUB 0x30
        @POPI Digit

        @PUSHI Digit
        @STOREBII Ptr

        @INCI Ptr
        @INCI Count

        @PUSHII Ptr
        @AND 0xff
    @ENDWHILE
    @POPNULL

    @MV2V Count FPWorkSpace+FPW_DigitCount

    @EndLocals
    @POPRETURN
    @PUSH 0
    @RET
@ENDFUNCTION

# ====================================
# FP2S_NORMALIZE_DECIMAL(floatIn):(floatOut, DecExponent)
# Normaly a FP number based on base 10, return normalized mantissa and exponent
# Return:
#   FloatOut: FP32 in range [1.0, 10.0)
#   DecExp: signe 16 bit integer
# ====================================
# Get32OffSet(TableEntryAddress, Offset_Constant):(Stack:Low,High)
M Get32OffSet @PUSHI %1 @ADD %2 @PUSHS @PUSHI %1 @ADD %2+2 @PUSHS
M GetOffset @PUSHI %1 @ADD %2 @PUSHS
@FUNCTION FP2S_NORMALIZE_DECIMAL
:FP2S_NORMALIZE_DECIMAL
@PUSHRETURN
@Locals
    @Local32 FloatOut
    @Local32 Power
    @Local32 InversePower
    @Local Step
    @Local TblPtr
    @Local DecExp
    @Local Index

    @POP32I(V) FloatOut
    @MA2V 0 DecExp

    @MA2V PowerStepTable TblPtr

    @ForIA2B Index 0 6
        @Get32OffSet TblPtr 0
        @POP32I(V) Power
        @Get32OffSet TblPtr 4
        @POP32I(V) InversePower
        @GetOffset TblPtr 8
        @POPI Step
        @PUSHI TblPtr
        @ADD 10
        @POPI TblPtr

        @Call32(VV) FP_CMP FloatOut Power
        @IF32_GE
           @Call32(VV) FP_DIV FloatOut Power
           @POP32I(V) FloatOut
           @PUSHI DecExp
           @ADDI Step
           @POPI DecExp
        @ELSE
           @Call32(VV) FP_CMP FloatOut InversePower
           @IF32_LE
              @Call32(VV) FP_MUL FloatOut Power
              @POP32I(V) FloatOut
              @PUSHI DecExp
              @SUBI Step
              @POPI DecExp
           @ENDIF
        @ENDIF
    @Next Index
    # Final boundry condition
    @Call32(VV) FP_CMP FloatOut FP32_CONST_1
    @IF32_LT
        @Call32(VV) FP_MUL FloatOut FP32_CONST_10
        @POP32I(V) FloatOut
        @DECI DecExp
    @ENDIF

    @Call32(VV) FP_CMP FloatOut FP32_CONST_10
    @IF32_GE
        @Call32(VV) FP_DIV FloatOut FP32_CONST_10
        @POP32I(V) FloatOut
        @INCI DecExp
    @ENDIF
    @PUSH32I(V) FloatOut
    @PUSHI DecExp

@EndLocals
@POPRETURN

@RET

:PowerStepTable
# Positive Power  Inverse Power   Step
0xC5AE 0x749D     0xB11F 0x0A4F   32
0x1BCA 0x5A0E     0x9595 0x24E6   16
0xBC20 0x4CBE     0xCC77 0x322B    8
0x4000 0x461C     0xB717 0x38D1    4
0x0000 0x42C8     0xD70A 0x3C23    2
0x0000 0x4120     0xCCCD 0x3DCC    1

@ENDFUNCTION

# =============================================
# FP2S_ROUND_DIGITS(WorkSpace):(0:Decimal Exp Unchanged | 1: Rounding overflow)
# =============================================
@FUNCTION FP2S_ROUND_DIGITS
:FP2S_ROUND_DIGITS
@PUSHRETURN
@Locals
   @Local WorkSpace
   @Local Count
   @Local Guard
   @Local DigitPtr
   @Local ReturnVal

   @POPI WorkSpace

   @PUSHI WorkSpace @ADD FPW_GuardDigit @PUSHS
   @POPI Guard
   @PUSHI WorkSpace @ADD FPW_DigitCount @PUSHS
   @POPI Count

   # DigtPtr=Workspace + FPW_Digits+Count-1

   @PUSHI WorkSpace
   @ADD FPW_Digits   
   @ADDI Count
   @SUB 1
   @POPI DigitPtr

   @PUSHI Guard
   @IF_LT_A 5
      @POPNULL
      @MA2V 0 ReturnVal
      @JMP FP2S_ROUND_DIGITS_EXIT
   @ENDIF
   @POPNULL

   @IF_EQ_AV 5 Guard
      @PUSHI WorkSpace @ADD FPW_Sticky
      @PUSHS
      @IF_ZERO
         @POPNULL
         @PUSHII DigitPtr
         @AND 0x1
         @IF_ZERO
            @POPI ReturnVal
            @JMP FP2S_ROUND_DIGITS_EXIT
         @ENDIF
         @POPNULL
      @ELSE
         @POPNULL
      @ENDIF
   @ENDIF
   # Round upward propagating carrry if needed.
   @WHILE_NEQ_AV 0 Count
      @LOADBII DigitPtr
      @AND 0xff
      @IF_LT_A 9
         @ADD 1
         @STOREBII DigitPtr
         @MA2V 0 ReturnVal
         @JMP FP2S_ROUND_DIGITS_EXIT
      @ENDIF
      @POPNULL
      @PUSH 0
      @STOREBII DigitPtr
      @DECI DigitPtr
      @DECI Count
   @ENDWHILE
   # All digits were 9 so all 9's equal to 1
   # Make first digit = 1
   @PUSHI WorkSpace
   @ADD FPW_Digits
   @POPI DigitPtr
   @PUSH 1
   @STOREBII DigitPtr
   @MA2V 1 ReturnVal
   # Exit function
   :FP2S_ROUND_DIGITS_EXIT
   @PUSHI ReturnVal
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ==================================
# FP2S_TRIM_DIGITS(WorkSpace)
# Removes trailing zeros
# ==================================
@FUNCTION FP2S_TRIM_DIGITS
:FP2S_TRIM_DIGITS
@PUSHRETURN
@Locals
   @Local WorkSpace
   @Local Count
   @Local DigitPtr

   @POPI WorkSpace

   @PUSHI WorkSpace @ADD FPW_DigitCount @PUSHS
   @POPI Count

   @PUSHI WorkSpace
   @ADD FPW_Digits
   @ADDI Count
   @SUB 1
   @POPI DigitPtr

   @PUSHI Count
   @WHILE_GT_A 1
      @POPNULL
      @LOADBII DigitPtr
      @IF_NOTZERO
         @WHILEBREAK
      @ENDIF
      @POPNULL
      @DECI DigitPtr
      @DECI Count
      @PUSHI Count
  @ENDWHILE
  @POPNULL
  @PUSHI Count
  @PUSHI WorkSpace
  @ADD FPW_DigitCount
  @POPS
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ======================================
# CalculateFixedLength(DigitCount, DecExp)
# Returns lengfth of charactrers to represent the fixed point decimal notation
# ======================================
@FUNCTION CalculateFixedLength
:CalculateFixedLength
@PUSHRETURN
@Locals
   @Local DigitCount
   @Local DecExp
   @Local Position
   @Local Result

   @POPI2 DecExp DigitCount

   @PUSHI DecExp
   @ADD 1         # Decimal Point position
   @POPI Position
   @PUSHI Position
   @IF_LE_A 0
      @POPNULL
      @PUSH 2
      @SUBI Position
      @ADDI DigitCount
      @POPI Result
   @ELSE      
      @IF_GE_V DigitCount
         @POPI Result
      @ELSE
         @POPNULL
         @PUSHI DigitCount
         @ADD 1
         @POPI Result
      @ENDIF
   @ENDIF
   @PUSHI Result
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# =================================================
# CalculateScientificLength (DigitCount)
# =================================================
@FUNCTION CalculateScientificLength
:CalculateScientificLength
@PUSHRETURN

   # DigitCount is now TOS.

   @IF_GT_A 1
      @ADD 5
   @ELSE
      @ADD 4
   @ENDIF

@POPRETURN
@RET
@ENDFUNCTION
# =============================================
# FP2S_FORMAT_FIXED(StrPtr, DecExp, WorkSpace)
#
# Generate unsigned fixed-point decimal string.
# Output is NUL terminated.
# No return value.
#
# Caller must validate available buffer size.
# =============================================
@FUNCTION FP2S_FORMAT_FIXED
:FP2S_FORMAT_FIXED
@PUSHRETURN
@Locals
   @Local StrPtr
   @Local DecExp
   @Local WorkSpace
   @Local DigitPtr
   @Local Count
   @Local Position

   @POPI3 WorkSpace DecExp StrPtr

   # Retrieve significant digit count.

   @PUSHI WorkSpace
   @ADD FPW_DigitCount
   @PUSHS
   @POPI Count

   # Initialize digit source pointer.

   @PUSHI WorkSpace
   @ADD FPW_Digits
   @POPI DigitPtr

   # Position = DecExp + 1

   @PUSHI DecExp
   @ADD 1
   @POPI Position

   # Handle decimal point before significant digits.

   @PUSHI Position
   @IF_LE_A 0
      @POPNULL

      # Write leading "0."

      @PUSH "0."
      @POPII StrPtr
      @INC2I StrPtr

      # Insert leading fractional zeros.

      @PUSHI Position
      @WHILE_LT_A 0
         @POPNULL

         @PUSH "0\0"
         @STOREBII StrPtr
         @INCI StrPtr

         @INCI Position
         @PUSHI Position
      @ENDWHILE
      @POPNULL

   @ELSE
      @POPNULL
   @ENDIF

   # Copy significant digits, converting to ASCII.

   @WHILE_NEQ_AV 0 Count

      @LOADBII DigitPtr
      @AND 0xff
      @ADD "0\0"
      @STOREBII StrPtr

      @INCI DigitPtr
      @INCI StrPtr

      @DECI Count
      @DECI Position

      # Insert decimal point if more digits follow.

      @IF_EQ_AV 0 Position
         @IF_NEQ_AV 0 Count
            @PUSH ".\0"
            @STOREBII StrPtr
            @INCI StrPtr
         @ENDIF
      @ENDIF

   @ENDWHILE

   # Append trailing integer zeros.

   @PUSHI Position
   @WHILE_GT_A 0
      @POPNULL

      @PUSH "0\0"
      @STOREBII StrPtr
      @INCI StrPtr

      @DECI Position
      @PUSHI Position
   @ENDWHILE
   @POPNULL

   # NUL terminate output string.

   @PUSH 0
   @STOREBII StrPtr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION


# =============================================
# FP2S_FORMAT_SCIENTIFIC(StrPtr, DecExp, WorkSpace)
#
# Generate unsigned scientific notation string.
# Format: d.ddddddddE+dd
#
# Decimal point omitted when Count = 1.
# Exponent always has sign and two digits.
# Output is NUL terminated.
# No return value.
# =============================================
@FUNCTION FP2S_FORMAT_SCIENTIFIC
:FP2S_FORMAT_SCIENTIFIC
@PUSHRETURN
@Locals
   @Local StrPtr
   @Local DecExp
   @Local WorkSpace
   @Local DigitPtr
   @Local Count
   @Local Tens

   @POPI3 WorkSpace DecExp StrPtr

   # Retrieve significant digit count.

   @PUSHI WorkSpace
   @ADD FPW_DigitCount
   @PUSHS
   @POPI Count

   # Initialize digit source pointer.

   @PUSHI WorkSpace
   @ADD FPW_Digits
   @POPI DigitPtr

   # Write first significant digit.

   @LOADBII DigitPtr
   @ADD "0\0"
   @STOREBII StrPtr
   @INCI DigitPtr
   @INCI StrPtr
   @DECI Count

   # Write decimal point if more digits follow.

   @IF_NEQ_AV 0 Count
      @PUSH ".\0"
      @STOREBII StrPtr
      @INCI StrPtr

      # Copy remaining significant digits.

      @WHILE_NEQ_AV 0 Count
         @LOADBII DigitPtr
         @AND 0xff
         @ADD 0x30
         @STOREBII StrPtr
         @INCI DigitPtr
         @INCI StrPtr
         @DECI Count
      @ENDWHILE
   @ENDIF

   # Write exponent indicator.

   @PUSH "E\0"
   @STOREBII StrPtr
   @INCI StrPtr

   # Write exponent sign.

   @PUSHI DecExp
   @IF_LT_A 0
      @POPNULL

      @PUSH "-\0"
      @STOREBII StrPtr

      # DecExp = -DecExp

      @PUSH 0
      @SUBI DecExp
      @POPI DecExp
   @ELSE
      @POPNULL

      @PUSH "+\0"
      @STOREBII StrPtr
   @ENDIF
   @INCI StrPtr

   # Calculate exponent tens and units.
   # Avoid division and modulus functions.

   @MA2V 0 Tens

   @PUSHI DecExp
   @WHILE_GE_A 10
      @SUB 10
      @INCI Tens
   @ENDWHILE
   @POPI DecExp

   # Write exponent tens digit.

   @PUSHI Tens
   @ADD "0\0"
   @STOREBII StrPtr
   @INCI StrPtr

   # Write exponent units digit.

   @PUSHI DecExp
   @ADD "0\0"
   @STOREBII StrPtr
   @INCI StrPtr

   # NUL terminate output string.

   @PUSH 0
   @STOREBII StrPtr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION


# ====================================
# U32TOFP(Int value):FP
# Unsigned 32-bit Integer to FP
# Round to nearest, ties to even.
# ====================================
@FUNCTION U32TOFP
:U32TOFP
@PUSHRETURN
@Locals
    @Local32 Value
    @Local Exponent
    @Local32 Mantissa
    @Local Remainder
    @Local32 Result

    @POP32I(V) Value

    # Handle zero.
    @Call32(VA) CMP32U Value $$$0
    @IF32_EQ
       @M32A2V $$$0 Result
       @JMP U32TOFP_EXIT
    @ENDIF

    # Normalize to bit 31.
    @MA2V 31 Exponent

    # Skip 16 shifts when possible.
    @IF_EQ_AV 0 Value+2
       @MV2V Value Value+2
       @MA2V 0 Value
       @MA2V 15 Exponent
    @ENDIF

    @PUSHI Value+2
    @AND 0x8000
    @WHILE_ZERO
       @POPNULL

       @Call32(V) SHL32_1 Value
       @POP32I(V) Value
       @DECI Exponent

       @PUSHI Value+2
       @AND 0x8000
    @ENDWHILE
    @POPNULL

    # Extract 24-bit significand.
    @Call32(VA16) SHR32 Value 8
    @POP32I(V) Mantissa

    # Extract rounding bits.
    @PUSHI Value
    @AND 0xff
    @POPI Remainder

    # Round to nearest, ties to even.
    # Round if Remainder + (Mantissa & 1) > 128.
    @PUSHI Mantissa
    @AND 1
    @ADDI Remainder

    @IF_GT_A 0x80
       @POPNULL

       @Call32(VA) ADD32U Mantissa $$$1
       @POP32I(V) Mantissa

       # Handle rounding overflow.
       @IF_EQ_AV 0x0100 Mantissa+2
          @Call32(V) SHR32_1 Mantissa
          @POP32I(V) Mantissa
          @INCI Exponent
       @ENDIF
    @ELSE
       @POPNULL
    @ENDIF

    # Construct IEEE-754 binary32.
    @MV2V Mantissa Result

    @PUSHI Exponent
    @ADD 127
    @SHLN 7

    @PUSHI Mantissa+2
    @AND 0x007f
    @ORS
    @POPI Result+2

:U32TOFP_EXIT
    @PUSH32I(V) Result
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# =======================================
# I32TOFP(Value):FP
# Signed 32-bit Integer to FP
# =======================================
@FUNCTION I32TOFP
:I32TOFP
@PUSHRETURN
@Locals
   @Local32 Value

   @POP32I(V) Value

   @PUSHI Value+2
   @AND 0x8000
   @IF_NOTZERO
      @POPNULL

      # Convert negative integer to unsigned magnitude.
      @Call32(AV) SUB32U $$$0 Value
      @CALL U32TOFP

      # Set sign bit in returned high word.
      @OR 0x8000
   @ELSE
      @POPNULL

      # Positive integer requires no modification.
      @Call32(V) U32TOFP Value
   @ENDIF

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION      

# =======================================
# U16TOFP(Value):FP
# Unsigned 16-bit Integer to FP
# =======================================
@FUNCTION U16TOFP
:U16TOFP
@PUSHRETURN
    @PUSH 0
    @CALL U32TOFP
@POPRETURN
@RET
@ENDFUNCTION


# =======================================
# I16TOFP(Value):FP
# Signed 16-bit Integer to FP
# =======================================
@FUNCTION I16TOFP
:I16TOFP
@PUSHRETURN
    @DUP
    @AND 0x8000
    @IF_NOTZERO
       @POPNULL
       @PUSH 0xffff
    @ELSE
       @POPNULL
       @PUSH 0
    @ENDIF
    @CALL I32TOFP
@POPRETURN
@RET
@ENDFUNCTION

# ==========================================
# S2FP_CODE(StrPtr):(Result32,Status)
#
# String to IEEE-754 binary32 floating point.
#
# Status:
#    0                  Success
#    ERROR_INVALID_INPUT Invalid string
#    FP_OVERFLOW         Overflow
#    FP_UNDERFLOW        Underflow to zero
#
# Retain up to 9 significant decimal digits.
# Round discarded digits to nearest even.
# ==========================================

M S2FP_ADVANCE @INCI StrPtr @LOADBII StrPtr @POPI CurChar

@FUNCTION S2FP_CODE
:S2FP_CODE
@PUSHRETURN
@Locals

   @Local StrPtr
   @Local CurChar
   @Local32 Result
   @Local32 NumberPart
   @Local Sign
   @Local DigitCount
   @Local GuardDigit
   @Local Sticky
   @Local DecimalPointSeen
   @Local AnyMantissaDigitSeen
   @Local Scale10
   @Local Status

   @POPI StrPtr

   @M32A2V $$$0 Result
   @M32A2V $$$0 NumberPart

   @MA2V 1 Sign
   @MA2V 0 DigitCount
   @MA2V -1 GuardDigit
   @MA2V 0 Sticky
   @MA2V 0 DecimalPointSeen
   @MA2V 0 AnyMantissaDigitSeen
   @MA2V 0 Scale10
   @MA2V 0 Status

   @LOADBII StrPtr @POPI CurChar

   # Optional leading sign.

   @IF_EQ_AV "-\0" CurChar
      @MA2V -1 Sign
      @S2FP_ADVANCE
   @ELSE
      @IF_EQ_AV "+\0" CurChar
         @S2FP_ADVANCE
      @ENDIF
   @ENDIF

   # ======================================
   # Parse mantissa.
   #
   # Continue while CurChar is a digit
   # or decimal point.
   # ======================================

   @WHEN
      @PUSH 0
      @PUSHI CurChar
      @IF_INRANGE_AB "0\0" "9\0"
         @SWP @POPNULL @PUSH 1 @SWP
      @ELSE
         @IF_EQ_A ".\0"
            @SWP @POPNULL @PUSH 1 @SWP
         @ENDIF
      @ENDIF
      @POPNULL
   @DO_NOTZERO
      @POPNULL

      @IF_EQ_AV ".\0" CurChar
         @IF_NEQ_AV 0 DecimalPointSeen
            @MA2V ERROR_INVALID_INPUT Status
            @JMP S2FP_CODE_EXIT
         @ENDIF
         @MA2V 1 DecimalPointSeen
      @ELSE
         @MA2V 1 AnyMantissaDigitSeen

         @IF_NEQ_AV 0 DecimalPointSeen
            @DECI Scale10
         @ENDIF

         # Ignore leading zeros only.
         # Once DigitCount is nonzero, all
         # subsequent digits are significant.

         @PUSHI DigitCount
         @PUSHI CurChar
         @SUB "0\0"
         @ORS

         @IF_NOTZERO
            @POPNULL

            @PUSHI DigitCount
            @IF_LT_A 9
               @POPNULL
               @INCI DigitCount

               # NumberPart = NumberPart*10 + digit

               @Call32(VA) MUL32U NumberPart $$$10

               @PUSHI CurChar
               @SUB "0\0"
               @PUSH 0

               @CALL ADD32U
               @POP32I(V) NumberPart
            @ELSE
               @POPNULL
               @INCI Scale10

               @IF_EQ_AV -1 GuardDigit
                  @PUSHI CurChar
                  @SUB "0\0"
                  @POPI GuardDigit
               @ELSE
                  @IF_NEQ_AV "0\0" CurChar
                     @MA2V 1 Sticky
                  @ENDIF
               @ENDIF
            @ENDIF
         @ELSE
            @POPNULL
         @ENDIF
      @ENDIF

      @S2FP_ADVANCE
   @ENDWHEN
   @POPNULL

   @IF_EQ_AV 0 AnyMantissaDigitSeen
      @MA2V ERROR_INVALID_INPUT Status
      @JMP S2FP_CODE_EXIT
   @ENDIF

   # ======================================
   # Parse optional exponent.
   #
   # Reuse DecimalPointSeen for exponent sign.
   # Keep exponent magnitude on the stack.
   # Scale10 already contains mantissa scaling.
   # ======================================

   @MA2V 1 DecimalPointSeen

   @PUSH 0
   @IF_EQ_AV "e\0" CurChar
      @POPNULL @PUSH 1
   @ENDIF
   @IF_EQ_AV "E\0" CurChar
      @POPNULL @PUSH 1
   @ENDIF

   @IF_NOTZERO
      @POPNULL
      @S2FP_ADVANCE

      @IF_EQ_AV "-\0" CurChar
         @MA2V -1 DecimalPointSeen
         @S2FP_ADVANCE
      @ELSE
         @IF_EQ_AV "+\0" CurChar
            @S2FP_ADVANCE
         @ENDIF
      @ENDIF

      # At least one exponent digit required.

      @PUSHI CurChar
      @IF_INRANGE_AB "0\0" "9\0"
         @POPNULL
      @ELSE
         @POPNULL
         @MA2V ERROR_INVALID_INPUT Status
         @JMP S2FP_CODE_EXIT
      @ENDIF

      # Exponent accumulator remains on stack.

      @PUSH 0

      @WHEN
         @PUSHI CurChar
         @IF_INRANGE_AB "0\0" "9\0"
            @POPNULL @PUSH 1
         @ELSE
            @POPNULL @PUSH 0
         @ENDIF
      @DO_NOTZERO
         @POPNULL

         # Stack: Exponent

         @IF_LT_A 1000
            @PUSH 10
            @CALL MUL

            @PUSHI CurChar
            @SUB "0\0"
            @ADDS

            @IF_GT_A 1000
               @POPNULL @PUSH 1000
            @ENDIF
         @ENDIF

         @S2FP_ADVANCE
      @ENDWHEN
      @POPNULL

      # Stack: Exponent

      @IF_EQ_AV -1 DecimalPointSeen
         @COMP2
      @ENDIF

      @ADDI Scale10
      @POPI Scale10
   @ELSE
      @POPNULL
   @ENDIF

      # The entire input string must have been consumed.
   @IF_NEQ_AV 0 CurChar
      @MA2V ERROR_INVALID_INPUT Status
      @JMP S2FP_CODE_EXIT
   @ENDIF
   # ======================================
   # Zero requires no further conversion.
   # Sign is applied at common exit.
   # ======================================

   @IF_EQ_AV 0 DigitCount
      @JMP S2FP_CODE_EXIT
   @ENDIF

   # ======================================
   # Round retained decimal significand.
   #
   # Guard > 5: Round up.
   # Guard = 5: Round up if sticky or odd.
   # Guard < 5: Leave unchanged.
   #
   # Guard = -1 means no discarded digits.
   # ======================================

   @PUSHI GuardDigit
   @IF_GT_A 5
      @POPNULL
      @Call32(VA) ADD32U NumberPart $$$1
      @POP32I(V) NumberPart
   @ELSE
      @POPNULL

      @IF_EQ_AV 5 GuardDigit
         @PUSHI NumberPart
         @AND 1
         @PUSHI Sticky
         @ORS

         @IF_NOTZERO
            @POPNULL
            @Call32(VA) ADD32U NumberPart $$$1
            @POP32I(V) NumberPart
         @ELSE
            @POPNULL
         @ENDIF
      @ENDIF
   @ENDIF

   # Rounding may have increased the number
   # of retained significant digits from 9 to 10.

   @Call32(VA) CMP32U NumberPart $$$1000000000
   @IF32_EQ
      @INCI DigitCount
   @ENDIF

   # ======================================
   # Calculate decimal scaling.
   #
   # Scale10 = ExplicitExponent
   #         - FractionDigitCount
   #         + DroppedDigitCount
   # ======================================

   # Test decimal order without allocating
   # another local variable.

   @PUSHI Scale10
   @ADDI DigitCount
   @SUB 1

   @IF_GT_A 38
      @POPNULL
      @MA2V FP_OVERFLOW Status
      @JMP S2FP_CODE_EXIT
   @ENDIF

   @IF_LT_A -46
      @POPNULL
      @MA2V FP_UNDERFLOW Status
      @JMP S2FP_CODE_EXIT
   @ENDIF

   @POPNULL

   # ======================================
   # Convert integer significand to FP32.
   # ======================================

   @Call32(V) U32TOFP NumberPart
   @POP32I(V) Result

   # ======================================
   # Apply decimal scaling.
   # ======================================

   @PUSHI Scale10
   @WHILE_GT_A 0
      @POPNULL

      @Call32(VV) FP_MUL Result FP32_CONST_10
      @POP32I(V) Result

      @DECI Scale10
      @PUSHI Scale10
   @ENDWHILE
   @POPNULL

   @PUSHI Scale10
   @WHILE_LT_A 0
      @POPNULL

      @Call32(VV) FP_DIV Result FP32_CONST_10
      @POP32I(V) Result

      @INCI Scale10
      @PUSHI Scale10
   @ENDWHILE
   @POPNULL

   # ======================================
   # Check overflow.
   # Exponent field of 255.
   # ======================================

   @PUSHI Result+2
   @AND 0x7f80

   @IF_EQ_A 0x7f80
      @POPNULL
      @MA2V FP_OVERFLOW Status
      @JMP S2FP_CODE_EXIT
   @ENDIF
   @POPNULL

   # ======================================
   # Check underflow to zero.
   # ======================================

   @PUSHI Result
   @PUSHI Result+2
   @AND 0x7fff
   @ORS

   @IF_ZERO
      @POPNULL
      @MA2V FP_UNDERFLOW Status
   @ELSE
      @POPNULL
   @ENDIF

:S2FP_CODE_EXIT

   @IF_EQ_AV 0 Status
      # Apply sign, including negative zero.

      @IF_EQ_AV -1 Sign
         @PUSHI Result+2
         @OR 0x8000
         @POPI Result+2
      @ENDIF
   @ELSE
      @M32A2V $$$0 Result
   @ENDIF

   @PUSH32I(V) Result
   @PUSHI Status
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION        
# =================================
# S2FP(string):Float
# Simplified S2FP for most common use cases
# =================================
@FUNCTION S2FP
:S2FP
@PUSHRETURN
   @CALL S2FP_CODE
   @IF_NOTZERO
      @PRTLN "Floating Point Error"
      @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
@POPRETURN
@RET
@ENDFUNCTION
# ===================================
# FPTOINT_CORE(float Value):
#    (uint32 Magnitude, Sign16, Status16)
#
# Convert FP32 to unsigned integer magnitude.
# Truncate fractional bits toward zero.
# Sign is returned separately.
# Magnitude is zero on failure.
# ===================================
@FUNCTION FPTOINT_CORE
:FPTOINT_CORE
@PUSHRETURN
@Locals
    @Local32 Value
    @Local Sign
    @Local Exponent
    @Local32 Mantissa
    @Local ReturnCode
    @Local32 Magnitude
    @Local Limit

    @POP32I(V) Value

    @MA2V 0 ReturnCode
    @M32A2V $$$0 Magnitude

    @Call32(V) FP32_UNPACK Value
    @POPI4 Mantissa+2 Mantissa Exponent Sign

    # Reject Infinity and NaN.

    @IF_EQ_AV 255 Exponent
       @MA2V FP_INVALID ReturnCode
       @JMP FPTOINT_CORE_EXIT
    @ENDIF

    # Values with magnitude less than 1.0
    # truncate to zero.

    @PUSHI Exponent
    @IF_LT_A 127
       @POPNULL
       @JMP FPTOINT_CORE_EXIT
    @ENDIF

    # Values >= 2^32 cannot be represented.

    @IF_GT_A 158
       @POPNULL
       @MA2V FP_OVERFLOW ReturnCode
       @JMP FPTOINT_CORE_EXIT
    @ENDIF
    @POPNULL

    # Calculate shift relative to bit 23
    # of the significand.

    @PUSHI Exponent
    @SUB 150

    @IF_GE_A 0
       @POPI Limit
       @Call32(VV16) SHL32 Mantissa Limit
       @POP32I(V) Magnitude
    @ELSE
       @COMP2
       @POPI Limit
       @Call32(VV16) SHR32 Mantissa Limit
       @POP32I(V) Magnitude
    @ENDIF

:FPTOINT_CORE_EXIT
    @PUSH32I(V) Magnitude
    @PUSHI Sign
    @PUSHI ReturnCode

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# =================================
# FPTOI32(float Value):(int Result, int Status)
# =================================
@FUNCTION FPTOI32
:FPTOI32
@PUSHRETURN
@Locals
    @Local32 Value
    @Local Status
    @Local Sign

    @POP32I(V) Value

    @Call32(V) FPTOINT_CORE Value
    @POPI4 Status Sign Value+2 Value

    @IF_EQ_AV 0 Status
       @IF_EQ_AV 1 Sign
          @Call32(VA) CMP32U Value $$$0x80000000
          @IF32_UGT
             @MA2V FP_OVERFLOW Status
          @ELSE
             @Call32(V) COMP232 Value
             @POP32I(V) Value
          @ENDIF
       @ELSE
          @Call32(VA) CMP32U Value $$$0x7fffffff
          @IF32_UGT
             @MA2V FP_OVERFLOW Status
          @ENDIF
       @ENDIF
    @ENDIF
    @IF_NEQ_AV 0 Status
       @M32A2V $$$0 Value
    @ENDIF
    @PUSH32I(V) Value
    @PUSHI Status
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# =================================
# FPTOI32U(float Value):(int Result, int Status)
# =================================
@FUNCTION FPTOI32U
:FPTOI32U
@PUSHRETURN
@Locals
    @Local32 Value
    @Local Status
    @Local Sign

    @POP32I(V) Value

    @Call32(V) FPTOINT_CORE Value
    @POPI4 Status Sign Value+2 Value

    @IF_EQ_AV 0 Status
       @IF_NEQ_AV 0 Sign
          @Call32(VA) CMP32U Value $$$0
          @IF32_NEQ         
             @MA2V FP_OVERFLOW Status
          @ENDIF
       @ENDIF
    @ENDIF
    @IF_NEQ_AV 0 Status
       @M32A2V $$$0 Value    
    @ENDIF
    @PUSH32I(V) Value
    @PUSHI Status
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ============================
# FP_ABS(Value):|Value|
# ============================
@FUNCTION FP_ABS
:FP_ABS
@PUSHRETURN
@Locals
   @Local32 Value

   @POP32I(V) Value

   @PUSHI Value+2
   @AND 0x7fff
   @POPI Value+2

   @PUSH32I(V) Value

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ============================
# FP_NEG(Value):(-Value)
# ============================
@FUNCTION FP_NEG
:FP_NEG
@PUSHRETURN
@Locals
   @Local32 Value

   @POP32I(V) Value

   @PUSHI Value+2
   @XOR 0x8000
   @POPI Value+2

   @PUSH32I(V) Value
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ============================
# FP_SGN(Value):(16 bit 1 | 0 | -1 )
# ============================
@FUNCTION FP_SGN
:FP_SGN
@PUSHRETURN
@Locals
   @Local32 Value

   @POP32I(V) Value

   @PUSHI Value+2
   @AND 0x7fff
   @ORI Value
   
   @IF_ZERO
      @POPNULL
      @PUSH 0
   @ELSE
      @POPNULL
      @PUSHI Value+2
      @AND 0x8000
      @IF_NOTZERO
         @POPNULL
         @PUSH -1
      @ELSE
         @POPNULL
         @PUSH 1
      @ENDIF
   @ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# =============================
# FP_TRUNC(Value):Value
#
# Truncates toward zero.
# Preserves signed zero, infinity and NaN.
# =============================
@FUNCTION FP_TRUNC
:FP_TRUNC
@PUSHRETURN
@Locals
    @Local32 Value
    @Local32 Mantissa
    @Local Sign
    @Local Exp
    @Local Count

    @POP32I(V) Value

    @Call32(V) FP32_UNPACK Value
    @POPI4 Mantissa+2 Mantissa Exp Sign

    # Absolute value less than 1.0.
    # Preserve sign but clear all other bits.

    @PUSHI Exp
    @IF_LT_A 127
       @POPNULL

       @MA2V 0 Value
       @PUSHI Value+2
       @AND 0x8000
       @POPI Value+2

       @JMP FP_TRUNC_EXIT
    @ENDIF

    # Already integral, Infinity or NaN.
    # Return original value unchanged.

    @IF_GE_A 150
       @POPNULL
       @JMP FP_TRUNC_EXIT
    @ENDIF
    @POPNULL

    # Number of fractional bits to remove.

    @PUSH 150
    @SUBI Exp
    @POPI Count

    # Shift right to discard fractional bits.

    @Call32(VV16) SHR32 Mantissa Count
    @PUSHI Count
    # Shift left to restore alignment.
    @CALL SHL32

    @POP32I(V) Mantissa

    # Reconstruct floating-point value.

    @Call(VVVV) FP32_PACK Sign Exp Mantissa Mantissa+2
    @POP32I(V) Value

:FP_TRUNC_EXIT
    @PUSH32I(V) Value

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ===============================
# FP_FLOOR(Value):Value
# Rounds towards negative infinity.
# ===============================
@FUNCTION FP_FLOOR
:FP_FLOOR
@PUSHRETURN
@Locals
    @Local32 Value
    @Local32 Result

    @POP32I(V) Value

    @Call32(V) FP_TRUNC Value
    @POP32I(V) Result

    @PUSHI Result+2
    @AND 0x8000
    @IF_NOTZERO
       @POPNULL

       @Call32(VV) CMP32U Value Result
       @IF32_NEQ
          @Call32(VV) FP_SUB Result FP32_CONST_1
          @POP32I(V) Result
       @ENDIF
    @ELSE
       @POPNULL
    @ENDIF

    @PUSH32I(V) Result
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ====================================
# FP_POLY(Float32 Value, Ptr CoeffArray, Count):Float32 Result
#
# Polynomial general purpose function.
# P(X) = a0 + a1*X + a2*X^2 + ... + aN*X^N
#
# CoeffArray is ordered from a0 to aN.
# Count is the number of coefficients.
# Count=0 returns floating point zero.
#
# Uses Horner's method.
# ====================================

M DEC4I @PUSHI %1 @SUB 4 @POPI %1

@FUNCTION FP_POLY
:FP_POLY
@PUSHRETURN
@Locals
   @Local32 XVal
   @Local32 Result
   @Local CoeffArray
   @Local Count
   @Local CoeffPtr
   @Local Index

   @POPI4 Count CoeffArray XVal+2 XVal

   # Handle empty polynomial.

   @IF_EQ_AV 0 Count
      @MA2V 0 Result
      @MA2V 0 Result+2
      @JMP FP_POLY_EXIT
   @ENDIF

   # Address of highest degree coefficient.
   # CoeffPtr = CoeffArray + (Count-1)*4

   @PUSHI Count
   @SUB 1
   @SHLN 2
   @ADDI CoeffArray
   @POPI CoeffPtr

   # Initialize Result with highest coefficient.

   @PUSHI CoeffPtr
   @PUSH4S
   @POP32I(V) Result
   # Constant polynomial requires no arithmetic.

   @IF_EQ_AV 1 Count
      @JMP FP_POLY_EXIT
   @ENDIF

   # Process remaining coefficients.

   @PUSHI Count
   @SUB 1

   @ForIA2S Index 0
       @DEC4I CoeffPtr

       @Call32(VV) FP_MUL Result XVal
       
       @PUSHI CoeffPtr       
       @PUSH4S
       @CALL FP_ADD
       @POP32I(V) Result

   @Next Index

:FP_POLY_EXIT
   @PUSH32I(V) Result

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ====================================
# FP_SCALE2(Float32 Value, Int16 Power):Float32 Result
#
# Result = Value * 2^Power
#
# Power is a signed 16-bit integer.
#
# Preserves signed zero, infinity and NaN.
# Overflow returns signed infinity.
# Underflow returns subnormal or signed zero.
# Rounding is nearest, ties to even.
# ====================================

@FUNCTION FP_SCALE2
:FP_SCALE2
@PUSHRETURN
@Locals
    @Local32 Value
    @Local32 Mantissa
    @Local Power
    @Local Sign
    @Local Exp
    @Local NewExp

    @POPI Power
    @POP32I(V) Value

    # Scaling by zero powers requires no work.

    @IF_EQ_AV 0 Power
        @JMP FP_SCALE2_EXIT
    @ENDIF

    # Extract the biased exponent.

    @PUSHI Value+2
    @AND 0x7f80
    @SHRN 7
    @POPI Exp

    # Infinity and NaN remain unchanged.

    @IF_EQ_AV 255 Exp
        @JMP FP_SCALE2_EXIT
    @ENDIF

    # Preserve positive and negative zero.

    @PUSHI Value+2
    @AND 0x7fff
    @ORI Value
    @IF_ZERO
        @POPNULL
        @JMP FP_SCALE2_EXIT
    @ENDIF
    @POPNULL

    # Bound Power before exponent arithmetic.
    # Prevent signed 16-bit exponent overflow.
    #
    # Any nonzero finite value scaled by 2^277
    # or greater must overflow.
    #
    # Any finite value scaled by 2^-278
    # or smaller must round to zero.

    @PUSHI Power
    @IF_GE_A 277
        @POPNULL
        @JMP FP_SCALE2_INFINITY
    @ENDIF
    @IF_LE_A -278
        @POPNULL
        @MA2V 0 Value
        @PUSHI Value+2
        @AND 0x8000
        @POPI Value+2
        @JMP FP_SCALE2_EXIT
    @ENDIF
    @POPNULL

    # Subnormal input requires normalization.

    @IF_EQ_AV 0 Exp
        @JMP FP_SCALE2_GENERAL
    @ENDIF

    # Calculate the new biased exponent.

    @PUSHI Exp
    @ADDI Power
    @POPI NewExp

    # Check for overflow.

    @PUSHI NewExp
    @IF_GE_A 255
        @POPNULL
        @JMP FP_SCALE2_INFINITY
    @ENDIF

    # Subnormal output requires normalization.

    @IF_LE_A 0
        @POPNULL
        @JMP FP_SCALE2_GENERAL
    @ENDIF
    @POPNULL

    # ====================================
    # Fast path: Normal to normal.
    #
    # Preserve sign and fraction.
    # Replace only the exponent field.
    # ====================================

    @PUSHI Value+2
    @AND 0x807f

    @PUSHI NewExp
    @SHLN 7
    @ORS

    @POPI Value+2

    @JMP FP_SCALE2_EXIT

    # ====================================
    # General path.
    #
    # Use existing unpack, normalize and pack
    # functions to handle subnormal values.
    # ====================================

:FP_SCALE2_GENERAL

    @Call32(V) FP32_UNPACK Value
    @POPI4 Mantissa+2 Mantissa Exp Sign

    # Convert biased exponent to unbiased.
    #
    # Subnormal values use an effective
    # exponent of -126, not -127.

    @IF_EQ_AV 0 Exp
        @MA2V -126 Exp
    @ELSE
        @PUSHI Exp
        @SUB 127
        @POPI Exp
    @ENDIF

    # Apply requested scaling.

    @PUSHI Exp
    @ADDI Power
    @POPI Exp

    # Extend mantissa to include GRS bits.
    # FP32_NORMALIZE expects the normal
    # leading bit at bit position 26.

    @Call32(VA16) SHL32 Mantissa 3
    @POP32I(V) Mantissa

    # Normalize and round.

    @PUSHI4 Sign Exp Mantissa Mantissa+2
    @CALL FP32_NORMALIZE
    @CALL FP32_PACK
    @POP32I(V) Value

    @JMP FP_SCALE2_EXIT

    # ====================================
    # Signed infinity.
    # ====================================

:FP_SCALE2_INFINITY

    @MA2V 0 Value
    @PUSHI Value+2
    @AND 0x8000
    @OR 0x7f80
    @POPI Value+2

    @JMP FP_SCALE2_EXIT

    # ====================================
    # Signed zero.
    # ====================================

:FP_SCALE2_EXIT

    @PUSH32I(V) Value

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

      
 # =================================
# FP_SQRT(Float32 Value):Float32
#
# Binary digit-by-digit square root.
# Generates 24 significand bits
# plus guard, round and sticky bits.
# =================================

@FUNCTION FP_SQRT
:FP_SQRT
@PUSHRETURN
@Locals
   @Local32 Value
   @Local Sign
   @Local Exponent
   @Local32 Mantissa
   @Local32 Root
   @Local32 Remainder
   @Local32 Trial
   @Local Index

   @POP32I(V) Value

   @Call32(V) FP32_UNPACK Value
   @POPI4 Mantissa+2 Mantissa Exponent Sign

   # ---------------------------------
   # Infinity and NaN
   # ---------------------------------

   @IF_EQ_AV 255 Exponent

      # Nonzero fraction indicates NaN.
      # Preserve original NaN payload.

      @PUSHI Mantissa+2
      @AND 0x007f
      @ORI Mantissa
      @IF_NOTZERO
         @POPNULL
         @PUSH32I(V) Value
         @JMP FP_SQRT_EXIT
      @ENDIF
      @POPNULL

      # Negative infinity is invalid.

      @IF_NEQ_AV 0 Sign
         @M32V2V FP32_CONST_NAN Value
      @ENDIF

      @PUSH32I(V) Value
      @JMP FP_SQRT_EXIT
   @ENDIF

   # ---------------------------------
   # Preserve signed zero.
   # ---------------------------------

   @PUSHI Value+2
   @AND 0x7fff
   @ORI Value
   @IF_ZERO
      @POPNULL
      @PUSH32I(V) Value
      @JMP FP_SQRT_EXIT
   @ENDIF
   @POPNULL

   # ---------------------------------
   # Negative finite input.
   # ---------------------------------

   @IF_NEQ_AV 0 Sign
      @M32V2V FP32_CONST_NAN Value
      @PUSH32I(V) Value
      @JMP FP_SQRT_EXIT
   @ENDIF

   # ---------------------------------
   # Convert to unbiased exponent.
   # Normalize subnormal input.
   # ---------------------------------

   @IF_EQ_AV 0 Exponent
      @MA2V -126 Exponent

      @WHEN
         @PUSHI Mantissa+2
         @AND 0x0080
      @DO_ZERO
         @POPNULL

         @Call32(V) SHL32_1 Mantissa
         @POP32I(V) Mantissa
         @DECI Exponent

      @ENDWHEN
      @POPNULL
   @ELSE
      @PUSHI Exponent
      @SUB 127
      @POPI Exponent
   @ENDIF

   # ---------------------------------
   # Make exponent even.
   # ---------------------------------

   @PUSHI Exponent
   @AND 1
   @IF_NOTZERO
      @POPNULL

      @Call32(V) SHL32_1 Mantissa
      @POP32I(V) Mantissa
      @DECI Exponent

   @ELSE
      @POPNULL
   @ENDIF

   # ---------------------------------
   # Divide signed exponent by two.
   # Explicitly preserve sign bit.
   # ---------------------------------

   @PUSHI Exponent
   @AND 0x8000

   @PUSHI Exponent
   @SHR
   @ORS

   @POPI Exponent

   # ---------------------------------
   # Align mantissa bit stream.
   # ---------------------------------

   @Call32(VA16) SHL32 Mantissa 7
   @POP32I(V) Mantissa

   @M32A2V $$$0 Root
   @M32A2V $$$0 Remainder

   # ---------------------------------
   # Generate 27 root bits.
   # ---------------------------------

   @ForIA2B Index 0 27

      # Remainder <<= 2

      @Call32(VA16) SHL32 Remainder 2
      @POP32I(V) Remainder

      # Transfer next two mantissa bits.

      @PUSHI Mantissa+2
      @AND 0x8000
      @IF_NOTZERO
         @PUSHI Remainder
         @OR 2
         @POPI Remainder
      @ENDIF
      @POPNULL

      @PUSHI Mantissa+2
      @AND 0x4000
      @IF_NOTZERO
         @PUSHI Remainder
         @OR 1
         @POPI Remainder
      @ENDIF
      @POPNULL

      @Call32(VA16) SHL32 Mantissa 2
      @POP32I(V) Mantissa

      # Root <<= 1

      @Call32(V) SHL32_1 Root
      @POP32I(V) Root

      # Trial = (Root << 1) + 1

      @Call32(V) SHL32_1 Root
      @POP32I(V) Trial
      @INCI Trial

      # Generate next root bit.

      @Call32(VV) CMP32U Remainder Trial
      @IF32_UGE
         @Call32(VV) SUB32U Remainder Trial
         @POP32I(V) Remainder
         @INCI Root
      @ENDIF

   @Next Index

   # ---------------------------------
   # Generate final sticky bit.
   # ---------------------------------

   @PUSHI Remainder+2
   @ORI Remainder
   @IF_NOTZERO
      @PUSHI Root
      @OR 1
      @POPI Root
   @ENDIF
   @POPNULL

   # ---------------------------------
   # Round and pack final result.
   # ---------------------------------

   @Call(AVVV) FP32_NORMALIZE 0 Exponent Root Root+2
   @CALL FP32_PACK

:FP_SQRT_EXIT
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
   
   

  
ENDBLOCK
