# Declare common Functions
#--------------------------------------
# ApplyOpt is helped with a calling macro to simplify the interface
# Call_ApplyOpt(OptCode, TypeCode, AVarLow, AVarHigh, BVarLow, BVarHigh, ResultType, ResultLow, ResultHigh)
#--------------------------------------
M Call_ApplyOpt \
   @PUSHI %1 @PUSHI %2 @PUSHI %3 @PUSHI %4 @PUSHI %5 @PUSHI %6 \
   @CALL ApplyOpt \
   @POPI %9 @POPI %8 @POPI %7
# Macro String Cleanup Helper @FreeIfString ( Type, Address )
M FreeIfString @IF_EQ_AV STRING_TYPE %1 \
    @Call(VV) HeapDeleteObject RunTimeHeap %2
# Macro to set BPCChanged whenever BPC being modified
M BasicBranchV @MV2V %1 BPC @MA2V 1 BPCChanged
M BasicBranchS @POPI BPC @MA2V 1 BPCChanged
M ValidateLineTarget \
   @IF_EQ_AV STRING_TYPE %1 \
      @Call(VV) HeapDeleteObject RunTimeHeap %2 @POPNULL \
      @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0 \
   @ENDIF \
   @IF_NEQ_AV INT_TYPE %1 \
      @IF_NEQ_AV LONG_TYPE %1 \
         @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0 \
      @ENDIF \
   @ENDIF \
   @IF_EQ_AV LONG_TYPE %1 \
      @IF_NEQ_AV 0 %3 @Call(AA) BasicRaiseError ERR_OUT_RANGE 0 @ENDIF \
   @ELSE \
      @PUSHI %2 @AND 0x8000 @IF_NOTZERO @Call(AA) BasicRaiseError ERR_OUT_RANGE 0 @ENDIF @POPNULL \
   @ENDIF \
   @IF_EQ_AV 0 %2 @Call(AA) BasicRaiseError ERR_OUT_RANGE 0 @ENDIF
#-----------------------------
# Basic Run Loop.
@FUNCTION BasicRun
:BasicRun
@PUSHRETURN
@Locals
   @Local Ptr
   
   @CALL RunTimeInit
   @IF_EQ_AV 0 ProgramLineCount
      @MA2V 0 BPC
   @ELSE
      @BasicBranchV LineTableBase
   @ENDIF
   @MA2V 0 BreakFlag        # Reset Break Flag of start of all RUNs
   
   @WHILE_NEQ_AV 0 BPC
#       @CALL BasicCheckBreak
       @PUSH 1
       @IF_NOTZERO
         @POPNULL       
       @CALL BasicCheckBPC
       @IF_ZERO
          @POPNULL
          @Call(AA) BasicRaiseError ERR_INTERNAL_FAULT 0
       @ELSE
          @POPNULL
       @ENDIF
         @MV2V BPC LRL
         @MA2V 0 BPCChanged

         @IF_NEQ_AV 0 Debug_Mode
            @PRT "EXEC LN="
            @PUSHII BPC @PRTTOP @POPNULL
            @PRT " BPC=" @PRTHEXI BPC
            @PRT " TOK=" @PUSHI BPC @ADD 2 @PUSHS @PUSHS @AND 0xff @PRTTOP @POPNULL
            @PRT " CHG=" @PRTHEXI BPCChanged
            @PRT " LOGIC=" @PRTHEXI LogicStackBase
            @PRT "/" @PRTHEXI LogicStackTop
            @PRT " SS=" @PRTHEXI __SS_SP
            @PRT " CS=" @SGET SegCS @PRTHEXTOP @POPNULL
            @PRT " DS=" @SGET SegDS @PRTHEXTOP @POPNULL
            @PRT " ES=" @SGET SegES @PRTHEXTOP @POPNULL
            @PRTNL
            @StackDump
         @ENDIF
         
         @Call(V) ExecuteLine BPC
         @IF_NEQ_AV RET_OK RET_CODE
           @MA2V 0 BPC
         @ELSE
           @IF_EQ_AV 0 BPCChanged
              @Call(V) NextLine BPC
              @POPI BPC
           @ENDIF
         @ENDIF
       @ELSE
         @POPNULL
         @PRT "Break"
         @MA2V 0 BPC         
       @ENDIF         
   @ENDWHILE
   @MA2V 0 RUN_ACTIVE

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#----------------------------------
# BasicCheckBPC(): Bool
# Validate BPC before ExecuteLine dereferences its line-table entry.
#----------------------------------
@FUNCTION BasicCheckBPC
:BasicCheckBPC
@PUSHRETURN
@Locals

   @IF_EQ_AV 0 BPC
      @PUSH 1
   @ELSE
      # Reject counts whose byte-size multiplication or end-address addition
      # could wrap the 16-bit line-table address range.
      @PUSHI ProgramLineCount
      @IF_UGT_A 0x3fff
         @POPNULL
         @PUSH 0
      @ELSE
         @POPNULL
         @PUSHI ProgramLineCount
         @SHL2
         @ADDI LineTableBase
         @POPI EndPtr
         @PUSHI EndPtr
         @IF_ULT_V LineTableBase
            @POPNULL
            @PUSH 0
         @ELSE
            @POPNULL
            @PUSHI BPC
            @IF_ULT_V LineTableBase
               @POPNULL
               @PUSH 0
            @ELSE
               @POPNULL
               @PUSHI BPC
               @IF_UGE_V EndPtr
                  @POPNULL
                  @PUSH 0
               @ELSE
                  @POPNULL
                  @PUSHI BPC
                  @SUBI LineTableBase
                  @AND 3
                  @IF_ZERO
                     @POPNULL
                     @PUSH 1
                  @ELSE
                     @POPNULL
                     @PUSH 0
                  @ENDIF
               @ENDIF
            @ENDIF
         @ENDIF
      @ENDIF
   @ENDIF

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#----------------------------------
# NextLine(LinePtr):NewLine
#----------------------------------
@FUNCTION NextLine
:NextLine
@PUSHRETURN
@Locals
    @Local LinePtr
    @Local EndPtr

    @POPI LinePtr

    @IF_EQ_AV RET_OK RET_CODE
        @PUSHI LinePtr
        @ADD 4
        @POPI LinePtr

        @PUSHI ProgramLineCount
        @SHL2
        @ADDI LineTableBase
        @POPI EndPtr

        @PUSHI LinePtr
        @IF_UGE_V EndPtr
            @POPNULL
            @PUSH 0
        @ELSE
            @POPNULL
            @PUSHI LinePtr
        @ENDIF
    @ELSE
        @PUSH 0
    @ENDIF

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-------------------------------
# ExecuteLine(LineTable Ptr)
#-------------------------------
@FUNCTION ExecuteLine
:ExecuteLine
@PUSHRETURN
@Locals
    @Local Ptr
    @Local NewLineNum
    @Local NewBPC
    @Local NoVal
    @Local EvalHigh
    @Local EvalType
    @Local CondLow
    @Local CondHigh
    @Local ReturnBPC
    @Local FramePtr
    @Local BlockLine
    @Local MarkerCode
    @Local LoopLine
    
    @ADD 2               # Tokenized Line starts at address at 2nd word
    @PUSHS
    @POPI Ptr

    @IF_EQ_AV RET_OK RET_CODE
#       @PUSHI Ptr @ADD 4 @POPI Ptr

       @PUSHII Ptr @AND 0xff

       @POPNULL
       @PUSHII Ptr @AND 0xff

       @WHILE_NEQ_A EOL_TOKEN                 
          @SWITCH
          @CASE PRINT_CODE
             @POPNULL
             @Call(V) PrintCommand Ptr
             @IF_ULT_A 100
                # Error state returnd, Systax issue
                @Call(AA) BasicRaiseError ERR_SYNTAX 0
             @ELSE
                @POPI Ptr
             @ENDIF
             @CBREAK
          @CASE INPUT_CODE
             @POPNULL
             @INCI Ptr
             @Call(V) ParseINPUT Ptr
             @IF_ULT_A 100
                @Call(AA) BasicRaiseError ERR_SYNTAX 0
             @ELSE
                @POPI Ptr
             @ENDIF
             @CBREAK
          @CASE END_CODE
             @POPNULL
             @MA2V RET_EOP RET_CODE
             @CBREAK
          @CASE DIM_CODE
             @POPNULL
             @INCI Ptr
             @Call(V) ParseDIM Ptr
             @IF_ULT_A 100
                @Call(AA) BasicRaiseError ERR_SYNTAX 0
             @ELSE
                @POPI Ptr
             @ENDIF
             @CBREAK
          @CASE LET_CODE
             # Let does nothing.
             @POPNULL
             @INCI Ptr
             @CBREAK
          @CASE VAR_TOKEN
             @POPNULL
             @Call(V) ParseLET Ptr
             @IF_ULT_A 100
                @Call(AA) BasicRaiseError ERR_SYNTAX 0
             @ELSE
                @POPI Ptr
             @ENDIF
             @CBREAK
          @CASE GOTO_CODE
             @POPNULL
             @INCI Ptr
             @Call(V) BasicEval Ptr
             @POPI4 Ptr EvalHigh NewLineNum EvalType
             @ValidateLineTarget EvalType NewLineNum EvalHigh
             @Call(V) FindLine NewLineNum
             @POPI NewBPC
             @IF_EQ_AV 0 NewBPC
                @PRT "Undefined Line Number: " @PRTI NewLineNum @PRTNL
                @Call(AA) BasicRaiseError ERR_UNDEF_LINE 0
             @ELSE
                @BasicBranchV NewBPC
             @ENDIF
             @CBREAK
          @CASE GOSUB_CODE
             @POPNULL
             @INCI Ptr
             @Call(V) BasicEval Ptr
             @POPI4 Ptr EvalHigh NewLineNum EvalType
             @ValidateLineTarget EvalType NewLineNum EvalHigh
             @Call(V) FindLine NewLineNum
             @POPI NewBPC
             @IF_EQ_AV 0 NewBPC
                @PRT "Undefined Line Number: " @PRTI NewLineNum @PRTNL
                @Call(AA) BasicRaiseError ERR_UNDEF_LINE 0
             @ELSE
                @Call(V) NextLine BPC
                @POPI ReturnBPC
                @Call(A) LogicStackPush LOGIC_FRAME_GOSUB
                @POPI FramePtr
                @IF_NEQ_AV 0 FramePtr
                   @FILL_AT_V FramePtr LOGIC_FRAME_OFF_RESUME_BPC ReturnBPC
                   @BasicBranchV NewBPC
                @ENDIF
             @ENDIF
             @CBREAK
          @CASE RETURN_CODE
             @POPNULL
             @INCI Ptr
             # RETURN discards unfinished frames in this subroutine, but
             # leaves the caller's frames below the GOSUB frame untouched.
             @CALL LogicStackReturnGosub
             @POPI ResumeBPC
             @POPI FramePtr
             @IF_EQ_AV 0 FramePtr
                @Call(AA) BasicRaiseError ERR_BAD_RETURN 0
             @ELSE
                @BasicBranchV ResumeBPC
             @ENDIF
             @CBREAK
          @CASE FOR_CODE
             @POPNULL
             @INCI Ptr
             @Call(V) ParseFOR Ptr
             @POPI Ptr
             @CBREAK
          @CASE NEXT_CODE
             @POPNULL
             @INCI Ptr
             @Call(V) HandleNEXT Ptr
             @POPI Ptr
             @CBREAK
          @CASE WHILE_CODE
             @POPNULL
             @MV2V BPC LoopLine
             @INCI Ptr
             @Call(V) BasicEval Ptr
             @POPI4 Ptr CondHigh CondLow NoVal
             @PUSHI CondHigh @PUSHI CondLow @ORS
             @IF_ZERO
                @POPNULL
                @CALL LogicStackTopFrame
                @POPI FramePtr
                @IF_NEQ_AV 0 FramePtr
                   @GET_FROM FramePtr LOGIC_FRAME_OFF_TYPE
                   @IF_EQ_A LOGIC_FRAME_WHILE
                      @POPNULL
                      @GET_FROM FramePtr LOGIC_FRAME_OFF_RESUME_BPC
                      @POPI ReturnBPC
                      @IF_EQ_VV LoopLine ReturnBPC
                         @Call(A) LogicStackPopType LOGIC_FRAME_WHILE
                         @POPI FramePtr
                      @ENDIF
                   @ELSE
                      @POPNULL
                   @ENDIF
                @ENDIF
                @Call(VAAA) FindBlockMarker LoopLine WHILE_CODE WEND_CODE 0
                @POPI MarkerCode
                @POPI BlockLine
                @IF_EQ_AV 0 BlockLine
                   @Call(AA) BasicRaiseError ERR_SYNTAX 0
                @ELSE
                   # No WHILE frame is active for an initially false loop.
                   # Resume after WEND so it cannot pop an outer frame.
                   @Call(V) NextLine BlockLine
                   @BasicBranchS
                @ENDIF
             @ELSE
                @POPNULL
                @CALL LogicStackTopFrame
                @POPI FramePtr
                @IF_NEQ_AV 0 FramePtr
                   @GET_FROM FramePtr LOGIC_FRAME_OFF_TYPE
                   @IF_EQ_A LOGIC_FRAME_WHILE
                      @POPNULL
                      @GET_FROM FramePtr LOGIC_FRAME_OFF_RESUME_BPC
                      @POPI ReturnBPC
                      @IF_NEQ_VV LoopLine ReturnBPC
                         @Call(A) LogicStackPush LOGIC_FRAME_WHILE
                         @POPI FramePtr
                         @IF_NEQ_AV 0 FramePtr
                            @FILL_AT_V FramePtr LOGIC_FRAME_OFF_RESUME_BPC LoopLine
                         @ENDIF
                      @ENDIF
                   @ELSE
                      @POPNULL
                      @Call(A) LogicStackPush LOGIC_FRAME_WHILE
                      @POPI FramePtr
                      @IF_NEQ_AV 0 FramePtr
                         @FILL_AT_V FramePtr LOGIC_FRAME_OFF_RESUME_BPC LoopLine
                      @ENDIF
                   @ENDIF
                @ELSE
                   @Call(A) LogicStackPush LOGIC_FRAME_WHILE
                   @POPI FramePtr
                   @IF_NEQ_AV 0 FramePtr
                      @FILL_AT_V FramePtr LOGIC_FRAME_OFF_RESUME_BPC LoopLine
                   @ENDIF
                @ENDIF
             @ENDIF
             @CBREAK
          @CASE WEND_CODE
             @POPNULL
             @CALL LogicStackTopFrame
             @POPI FramePtr
             @IF_EQ_AV 0 FramePtr
                @Call(AA) BasicRaiseError ERR_SYNTAX 0
             @ELSE
                @GET_FROM FramePtr LOGIC_FRAME_OFF_TYPE
                @IF_NEQ_A LOGIC_FRAME_WHILE
                   @Call(AA) BasicRaiseError ERR_SYNTAX 0
                @ELSE
                   @POPNULL
                   @GET_FROM FramePtr LOGIC_FRAME_OFF_RESUME_BPC
                   @BasicBranchS
                @ENDIF
             @ENDIF
             @CBREAK
          @CASE ELSE_CODE
             @POPNULL
             @Call(VAAA) FindBlockMarker BPC IF_CODE ENDIF_CODE 0
             @POPI MarkerCode
             @POPI BlockLine
             @IF_EQ_AV 0 BlockLine
                @Call(AA) BasicRaiseError ERR_SYNTAX 0
             @ELSE
                @BasicBranchV BlockLine
             @ENDIF
             @CBREAK
          @CASE ENDIF_CODE
             @POPNULL
             @INCI Ptr
             @CBREAK
          @CASE IF_CODE
             @POPNULL
             @INCI Ptr
             
             @Call(V) BasicEval Ptr
             @POPI4 Ptr CondHigh CondLow NoVal

             @PUSHII Ptr @AND 0xff
             @IF_NEQ_A THEN_CODE
                @Call(AA) BasicRaiseError ERR_SYNTAX 0
             @ENDIF
             @POPNULL
             @INCI Ptr             

             # THEN at end of the numbered line begins a block IF.
             @PUSHII Ptr @AND 0xff
             @IF_EQ_A EOL_TOKEN
                @POPNULL
                @PUSHI CondHigh
                @PUSHI CondLow
                @ORS
                @IF_ZERO
                   @POPNULL
                   @Call(VAAA) FindBlockMarker BPC IF_CODE ENDIF_CODE ELSE_CODE
                   @POPI MarkerCode
                   @POPI BlockLine
                   @IF_EQ_AV 0 BlockLine
                      @Call(AA) BasicRaiseError ERR_SYNTAX 0
                   @ELSE
                      # Continue after the matching ELSE/ENDIF marker.
                      @Call(V) NextLine BlockLine
                      @BasicBranchS
                   @ENDIF
                @ELSE
                   @POPNULL
                @ENDIF
                @JMP IF_DONE
             @ELSE
                @POPNULL
             @ENDIF

             @PUSHI CondHigh
             @PUSHI CondLow
             @ORS
             @IF_ZERO
                @POPNULL   # False Case just goto next line. Later we'll deal with commands
                @Call(V) SkipToEOL Ptr
                @POPI Ptr
             @ELSE
                # True Case
                @POPNULL

                @Call(V) BasicEval Ptr
                @POPI4 Ptr EvalHigh NewLineNum EvalType
                @ValidateLineTarget EvalType NewLineNum EvalHigh
                
                @Call(V) FindLine NewLineNum
                @POPI NewBPC
                @IF_EQ_AV 0 NewBPC
                   @PRT "Undefined Line Number: " @PRTI NewLineNum @PRTNL
                   @Call(AA) BasicRaiseError ERR_UNDEF_LINE 0
                @ELSE
                   @BasicBranchV NewBPC
                   @Call(V) SkipToEOL Ptr
                   @POPI Ptr
                @ENDIF
             @ENDIF
             :IF_DONE
             @CBREAK
          @CDEFAULT
             @POPNULL
             @Call(AA) BasicRaiseError ERR_SYNTAX 0
             @CBREAK
          @ENDCASE
          @IF_EQ_AV RET_OK RET_CODE
             @IF_EQ_AV 0 BPCChanged
                @PUSHII Ptr @AND 0xff
             @ELSE
                @PUSH EOL_TOKEN
             @ENDIF
          @ELSE
             @PUSH EOL_TOKEN
          @ENDIF
      @ENDWHILE
      @POPNULL
    @ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# FindBlockMarker(StartLine, OpenCode, CloseCode, AltCode): (LinePtr, Token)
# Scans subsequent numbered lines. Open/close markers nest; AltCode is
# returned only at the current nesting level (use 0 when not needed).
#----------------------------------------
@FUNCTION FindBlockMarker
:FindBlockMarker
@PUSHRETURN
@Locals
   @Local StartLine
   @Local OpenCode
   @Local CloseCode
   @Local AltCode
   @Local LinePtr
   @Local EndPtr
   @Local TextPtr
   @Local Token
   @Local Depth
   @Local IsBlock
   @Local FoundLine
   @Local FoundToken

   @POPI AltCode
   @POPI CloseCode
   @POPI OpenCode
   @POPI StartLine

   @MA2V 0 Depth
   @MA2V 0 FoundLine
   @MA2V 0 FoundToken
   @PUSHI StartLine @ADD 4 @POPI LinePtr
   @PUSHI ProgramLineCount @SHL2 @ADDI LineTableBase @POPI EndPtr

   @PUSHI EndPtr
   @WHILE_UGT_V LinePtr
      @POPNULL
      @PUSHI LinePtr @ADD 2 @PUSHS @POPI TextPtr
      @PUSHII TextPtr @AND 0xff @POPI Token

      @IF_EQ_VV Token OpenCode
         @IF_EQ_AV IF_CODE OpenCode
            @Call(V) IsBlockIF LinePtr
            @IF_NOTZERO
               @POPNULL
               @INCI Depth
            @ELSE
               @POPNULL
            @ENDIF
         @ELSE
            @INCI Depth
         @ENDIF
      @ELSE
         @IF_EQ_VV Token CloseCode
            @IF_EQ_AV 0 Depth
               @MV2V LinePtr FoundLine
               @MV2V Token FoundToken
               @JMP FindBlockMarkerExit
            @ELSE
               @DECI Depth
            @ENDIF
         @ELSE
            @IF_NEQ_AV 0 AltCode
               @IF_EQ_VV Token AltCode
                  @IF_EQ_AV 0 Depth
                     @MV2V LinePtr FoundLine
                     @MV2V Token FoundToken
                     @JMP FindBlockMarkerExit
                  @ENDIF
               @ENDIF
            @ENDIF
         @ENDIF
      @ENDIF

      @PUSHI LinePtr @ADD 4 @POPI LinePtr
      @PUSHI EndPtr
   @ENDWHILE
   @POPNULL

:FindBlockMarkerExit
   @PUSHI FoundLine
   @PUSHI FoundToken
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#-----------------------------------------
# IsBlockIF(LinePtr): Bool
# A block IF has THEN as the final token on its line.
#----------------------------------------
@FUNCTION IsBlockIF
:IsBlockIF
@PUSHRETURN
@Locals
   @Local LinePtr
   @Local TextPtr
   @Local ScanPtr
   @Local Token
   @Local Length
   @Local IsBlock

   @POPI LinePtr
   @PUSHI LinePtr @ADD 2 @PUSHS @POPI TextPtr
   @PUSHI TextPtr @ADD 1 @POPI ScanPtr
   @MA2V 0 IsBlock

   @PUSH 1
   @WHILE_NOTZERO
      @POPNULL
      @PUSHII ScanPtr @AND 0xff @POPI Token
      @IF_EQ_AV THEN_CODE Token
         @INCI ScanPtr
         @PUSHII ScanPtr @AND 0xff
         @IF_EQ_A EOL_TOKEN
            @POPNULL
            @MA2V 1 IsBlock
         @ELSE
            @POPNULL
         @ENDIF
         @JMP IsBlockIFExit
      @ENDIF
      @IF_EQ_AV EOL_TOKEN Token
         @JMP IsBlockIFExit
      @ENDIF

      @INCI ScanPtr
      @PUSHI Token
      @IF_EQ_A STRING_TOKEN
         @POPNULL
         @JMP IsBlockIFSkipPayload
      @ENDIF
      @IF_INRANGE_AB INT_TOKEN LONG_TOKEN
         @POPNULL
         @JMP IsBlockIFSkipPayload
      @ENDIF
      @IF_EQ_A VAR_TOKEN
         @POPNULL
         @JMP IsBlockIFSkipPayload
      @ENDIF
      @POPNULL
      @JMP IsBlockIFNext

   :IsBlockIFSkipPayload
      @PUSHII ScanPtr @AND 0xff @POPI Length
      @PUSHI ScanPtr @ADD 1 @ADDI Length @POPI ScanPtr
   :IsBlockIFNext
      @PUSH 1
   @ENDWHILE
   @POPNULL

:IsBlockIFExit
   @PUSHI IsBlock
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#-----------------------------------------
# LogicStackPush(FrameType):FramePtr | 0
#----------------------------------------
@FUNCTION LogicStackPush
:LogicStackPush
@PUSHRETURN
@Locals
    @Local FrameType
    @Local FramePtr

    @POPI FrameType

    @PUSHI LogicStackTop
    @IF_UGE_A LOGIC_STACK_DEPTH
       @POPNULL
       @MA2V 0 FramePtr
       @Call(AA) BasicRaiseError ERR_STACK_OVERFLOW 0
    @ELSE
       @POPNULL
       @INDEXV_PTR LogicStackBase LogicStackTop LOGIC_FRAME_SIZE
       @POPI FramePtr
       @FILL_AT_V FramePtr LOGIC_FRAME_OFF_TYPE FrameType
       @INCI LogicStackTop
    @ENDIF

    @PUSHI FramePtr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# LogicStackTopFrame():FramePtr | 0
#----------------------------------------
@FUNCTION LogicStackTopFrame
:LogicStackTopFrame
@PUSHRETURN
@Locals
    @Local FramePtr
    @Local Index

    @IF_EQ_AV 0 LogicStackTop
       @MA2V 0 FramePtr
    @ELSE
       @PUSHI LogicStackTop
       @SUB 1
       @POPI Index
       @INDEXV_PTR LogicStackBase Index LOGIC_FRAME_SIZE
       @POPI FramePtr
    @ENDIF

    @PUSHI FramePtr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# LogicStackPopType(FrameType):FramePtr | 0
#----------------------------------------
@FUNCTION LogicStackPopType
:LogicStackPopType
@PUSHRETURN
@Locals
    @Local FrameType
    @Local FramePtr
    @Local ActualType

    @POPI FrameType

    @CALL LogicStackTopFrame
    @POPI FramePtr
    @IF_EQ_AV 0 FramePtr
       @MA2V 0 FramePtr
    @ELSE
       @GET_FROM FramePtr LOGIC_FRAME_OFF_TYPE
       @POPI ActualType
       @IF_EQ_VV ActualType FrameType
          @DECI LogicStackTop
       @ELSE
          @MA2V 0 FramePtr
       @ENDIF
    @ENDIF

    @PUSHI FramePtr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# SkipToEOL(Ptr):Ptr
#----------------------------------------
@FUNCTION SkipToEOL
:SkipToEOL
@PUSHRETURN
@Locals
    @Local Ptr
    @Local Token
    @Local Length

    @POPI Ptr

    @PUSHII Ptr @AND 0xff
    @WHILE_NEQ_A EOL_TOKEN
        @POPI Token
        @INCI Ptr
        # STRING, numeric, and variable tokens carry a byte length followed
        # by payload. EOL_TOKEN may occur inside that payload, so do not scan
        # payload bytes as tokens.
        @PUSHI Token
        @IF_EQ_A STRING_TOKEN
           @POPNULL
           @JMP SkipToEOLPayload
        @ENDIF
        @IF_INRANGE_AB INT_TOKEN LONG_TOKEN
           @POPNULL
           @JMP SkipToEOLPayload
        @ENDIF
        @IF_EQ_A VAR_TOKEN
           @POPNULL
           @JMP SkipToEOLPayload
        @ENDIF
        @POPNULL
        @JMP SkipToEOLNext

     :SkipToEOLPayload
        @PUSHII Ptr @AND 0xff @POPI Length
        @PUSHI Ptr @ADD 1 @ADDI Length @POPI Ptr

     :SkipToEOLNext
        @PUSHII Ptr @AND 0xff
    @ENDWHILE
    @POPNULL

    @PUSHI Ptr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# LogicStackReturnGosub(): (FramePtr, ResumeBPC) | (0, 0)
# Find the nearest GOSUB frame and discard it plus frames above it.
# A zero ResumeBPC is valid; FramePtr is the success indicator.
#----------------------------------------
@FUNCTION LogicStackReturnGosub
:LogicStackReturnGosub
@PUSHRETURN
@Locals
    @Local Index
    @Local FramePtr
    @Local FrameType
    @Local ResumeBPC

    @MV2V LogicStackTop Index
    @MA2V 0 FramePtr
    @MA2V 0 ResumeBPC

    @PUSHI Index
    @WHILE_NOTZERO
       @POPNULL
       @DECI Index
       @INDEXV_PTR LogicStackBase Index LOGIC_FRAME_SIZE
       @POPI FramePtr
       @GET_FROM FramePtr LOGIC_FRAME_OFF_TYPE
       @POPI FrameType
       @IF_EQ_AV LOGIC_FRAME_GOSUB FrameType
          @GET_FROM FramePtr LOGIC_FRAME_OFF_RESUME_BPC
          @POPI ResumeBPC
          @MV2V Index LogicStackTop
          @JMP LogicStackReturnGosubFound
       @ENDIF
       @PUSHI Index
    @ENDWHILE
    @POPNULL
    @MA2V 0 FramePtr

:LogicStackReturnGosubFound
    @PUSHI FramePtr
    @PUSHI ResumeBPC

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# ParseFOR(Ptr):Ptr
#----------------------------------------
@FUNCTION ParseFOR
:ParseFOR
@PUSHRETURN
@Locals
    @Local PtrIn
    @Local VarPtr
    @Local VarType
    @Local EvalType
    @Local LowWord
    @Local HighWord
    @Local LimitLow
    @Local LimitHigh
    @Local StepLow
    @Local StepHigh
    @Local StartLow
    @Local StartHigh
    @Local LoopActive
    @Local ResumeBPC
    @Local FramePtr
    @Local MarkerLine
    @Local MarkerToken

    @POPI PtrIn

    @Call(V) ParseVarName PtrIn
    @IF_ZERO
       @Call(AA) BasicRaiseError ERR_SYNTAX 0
    @ENDIF
    @POPI PtrIn
    @POPI VarPtr

    @PUSHI VarPtr @ADD VAROFF_TypeID
    @PUSHS
    @AND 0xf
    @POPI VarType
    @IF_EQ_AV STRING_TYPE VarType
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF
    @IF_EQ_AV FLOAT_TYPE VarType
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF

    @PUSHII PtrIn @AND 0xff
    @IF_NEQ_A "=\0"
       @Call(AA) BasicRaiseError ERR_SYNTAX 0
    @ENDIF
    @POPNULL
    @INCI PtrIn

    @Call(V) BasicEval PtrIn
    @POPI4 PtrIn HighWord LowWord EvalType
    @Call(VVVV) CoerceType VarType EvalType LowWord HighWord
    @POPI3 VarType HighWord LowWord
    @MV2V LowWord StartLow
    @MV2V HighWord StartHigh
    @Call(VAVVV) SetVarVal VarPtr 0 LowWord HighWord VarType
    @POPNULL

    @PUSHII PtrIn @AND 0xff
    @IF_NEQ_A TO_CODE
       @Call(AA) BasicRaiseError ERR_SYNTAX 0
    @ENDIF
    @POPNULL
    @INCI PtrIn

    @Call(V) BasicEval PtrIn
    @POPI4 PtrIn HighWord LimitLow EvalType
    @Call(VVVV) CoerceType VarType EvalType LimitLow HighWord
    @POPI3 VarType LimitHigh LimitLow

    @MA2V 1 StepLow
    @MA2V 0 StepHigh
    @PUSHII PtrIn @AND 0xff
    @IF_EQ_A STEP_CODE
       @POPNULL
       @INCI PtrIn
       @Call(V) BasicEval PtrIn
       @POPI4 PtrIn HighWord LowWord EvalType
       @Call(VVVV) CoerceType VarType EvalType LowWord HighWord
       @POPI3 VarType StepHigh StepLow
    @ELSE
       @POPNULL
    @ENDIF

    # A zero step cannot make progress and would otherwise leave RUN looping
    # forever. Reject it before creating a frame.
    @PUSHI StepLow
    @PUSHI StepHigh
    @ORS
    @IF_ZERO
       @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
    @ENDIF
    @POPNULL

    # Test the initial value before entering the body. If it is already
    # beyond the limit in the direction of travel, skip through the matching
    # NEXT without pushing a FOR frame.
    @IF_EQ_AV INT_TYPE VarType
       @Call(VVVV) BasicForStillActive16 StartLow LimitLow StepLow StepHigh
       @POPI LoopActive
    @ELSE
       @PUSHI StartLow
       @PUSHI StartHigh
       @PUSHI LimitLow
       @PUSHI LimitHigh
       @PUSHI StepLow
       @PUSHI StepHigh
       @CALL BasicForStillActive
       @POPI LoopActive
    @ENDIF

    @PUSHI LoopActive
    @IF_NOTZERO
       @POPNULL

       @Call(V) NextLine BPC
       @POPI ResumeBPC
       @Call(A) LogicStackPush LOGIC_FRAME_FOR
       @POPI FramePtr
       @IF_NEQ_AV 0 FramePtr
          @FILL_AT_V FramePtr LOGIC_FRAME_OFF_RESUME_BPC ResumeBPC
          @FILL_AT_V FramePtr LOGIC_FRAME_OFF_VARPTR VarPtr
          @FILL_AT_V FramePtr LOGIC_FRAME_OFF_VARTYPE VarType
          @FILL_AT_V FramePtr LOGIC_FRAME_OFF_LIMIT_LOW LimitLow
          @FILL_AT_V FramePtr LOGIC_FRAME_OFF_LIMIT_HIGH LimitHigh
          @FILL_AT_V FramePtr LOGIC_FRAME_OFF_STEP_LOW StepLow
          @FILL_AT_V FramePtr LOGIC_FRAME_OFF_STEP_HIGH StepHigh
       @ENDIF
    @ELSE
       @POPNULL
       @Call(VAAA) FindBlockMarker BPC FOR_CODE NEXT_CODE 0
       @POPI MarkerToken
       @POPI MarkerLine
       @IF_EQ_AV 0 MarkerLine
          @Call(AA) BasicRaiseError ERR_SYNTAX 0
       @ELSE
          @Call(V) NextLine MarkerLine
          @BasicBranchS
       @ENDIF
    @ENDIF

    @PUSHI PtrIn

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# HandleNEXT(Ptr):Ptr
#----------------------------------------
@FUNCTION HandleNEXT
:HandleNEXT
@PUSHRETURN
@Locals
    @Local PtrIn
    @Local FramePtr
    @Local VarPtr
    @Local NextVarPtr
    @Local VarType
    @Local CurLow
    @Local CurHigh
    @Local StepLow
    @Local StepHigh
    @Local LimitLow
    @Local LimitHigh
    @Local NewLow
    @Local NewHigh
    @Local KeepLooping
    @Local ResumeBPC

    @POPI PtrIn

    @CALL LogicStackTopFrame
    @POPI FramePtr
    @IF_EQ_AV 0 FramePtr
       @Call(AA) BasicRaiseError ERR_BAD_NEXT 0
    @ELSE
       @GET_FROM FramePtr LOGIC_FRAME_OFF_TYPE
       @IF_NEQ_A LOGIC_FRAME_FOR
          @Call(AA) BasicRaiseError ERR_BAD_NEXT 0
       @ENDIF
       @POPNULL
    @ENDIF

    @IF_NEQ_AV 0 FramePtr
       @GET_FROM FramePtr LOGIC_FRAME_OFF_VARPTR
       @POPI VarPtr
       @PUSHII PtrIn @AND 0xff
       @IF_EQ_A VAR_TOKEN
          @POPNULL
          @Call(V) ParseVarName PtrIn
          @POPI PtrIn
          @POPI NextVarPtr
          @IF_NEQ_VV NextVarPtr VarPtr
             @Call(AA) BasicRaiseError ERR_SYNTAX 0
          @ENDIF
       @ELSE
          @POPNULL
       @ENDIF

       @GET_FROM FramePtr LOGIC_FRAME_OFF_VARTYPE
       @POPI VarType
       @GET_FROM FramePtr LOGIC_FRAME_OFF_STEP_LOW
       @POPI StepLow
       @GET_FROM FramePtr LOGIC_FRAME_OFF_STEP_HIGH
       @POPI StepHigh
       @GET_FROM FramePtr LOGIC_FRAME_OFF_LIMIT_LOW
       @POPI LimitLow
       @GET_FROM FramePtr LOGIC_FRAME_OFF_LIMIT_HIGH
       @POPI LimitHigh

       @Call(VA) GetVarVal VarPtr 0
       @POPI CurHigh
       @POPI CurLow
       @IF_EQ_AV INT_TYPE VarType
          @PUSHI CurLow
          @PUSHI StepLow
          @ADDS
          @POPI NewLow
          @MA2V 0 NewHigh
          @Call(VVVV) BasicForStillActive16 NewLow LimitLow StepLow StepHigh
          @POPI KeepLooping
       @ELSE
          @Call(VVVV) BasicAdd32 CurLow CurHigh StepLow StepHigh
          @POPI2 NewHigh NewLow
          @PUSHI6 NewLow NewHigh LimitLow LimitHigh StepLow StepHigh
          @CALL BasicForStillActive
          @POPI KeepLooping
       @ENDIF
       @Call(VAVVV) SetVarVal VarPtr 0 NewLow NewHigh VarType
       @POPNULL
       @IF_NEQ_AV 0 KeepLooping
          @GET_FROM FramePtr LOGIC_FRAME_OFF_RESUME_BPC
          @POPI ResumeBPC
          @BasicBranchV ResumeBPC
       @ELSE
          @Call(A) LogicStackPopType LOGIC_FRAME_FOR
          @POPNULL
       @ENDIF
    @ENDIF

    @PUSHI PtrIn

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# BasicAdd32(ALow,AHigh,BLow,BHigh):(Low,High)
#----------------------------------------
@FUNCTION BasicAdd32
:BasicAdd32
@PUSHRETURN
@Locals
    @Local ALow
    @Local AHigh
    @Local BLow
    @Local BHigh

    @POPI4 BHigh BLow AHigh ALow
    @PUSH32I(V) ALow
    @PUSH32I(V) BLow
    @CALL ADD32S
    @POP32I(V) ALow
    @PUSHI ALow
    @PUSHI AHigh

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# BasicForStillActive16(ValueLow,LimitLow,StepLow,StepHigh):Bool
#----------------------------------------
@FUNCTION BasicForStillActive16
:BasicForStillActive16
@PUSHRETURN
@Locals
    @Local ValueLow
    @Local LimitLow
    @Local StepLow
    @Local StepHigh

    @POPI4 StepHigh StepLow LimitLow ValueLow

    @PUSHI StepLow
    @AND 0x8000
    @IF_ZERO
       @POPNULL
       @PUSHI ValueLow
       @IF_LE_V LimitLow
          @POPNULL
          @PUSH 1
       @ELSE
          @POPNULL
          @PUSH 0
       @ENDIF
    @ELSE
       @POPNULL
       @PUSHI ValueLow
       @IF_GE_V LimitLow
          @POPNULL
          @PUSH 1
       @ELSE
          @POPNULL
          @PUSH 0
       @ENDIF
    @ENDIF

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# BasicForStillActive(ValueLow,ValueHigh,LimitLow,LimitHigh,StepLow,StepHigh):Bool
#----------------------------------------
@FUNCTION BasicForStillActive
:BasicForStillActive
@PUSHRETURN
@Locals
    @Local ValueLow
    @Local ValueHigh
    @Local LimitLow
    @Local LimitHigh
    @Local StepLow
    @Local StepHigh

    @POPI6 StepHigh StepLow LimitHigh LimitLow ValueHigh ValueLow

    # Compare Value - Limit. Positive steps continue while <= 0.
    # Negative steps continue while >= 0.
    @Call32(VV) CMP32S ValueLow LimitLow
    @PUSHI StepHigh
    @AND 0x8000
    @IF_ZERO
       @POPNULL
       @IF32_NEG
          @PUSH 1
       @ELSE
          @IF32_ZERO
             @PUSH 1
          @ELSE
             @PUSH 0
          @ENDIF
       @ENDIF
    @ELSE
       @POPNULL
       @IF32_NEG
          @PUSH 0
       @ELSE
          @PUSH 1
       @ENDIF
    @ENDIF

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------
# PrintCommand(Ptr)
#-----------------------------------------
::PrintEvalString 0 * 16  # 32 bytes for FP2S output
@FUNCTION PrintCommand
:PrintCommand
@PUSHRETURN
@Locals
    @Local Ptr
    @Local EvalLow
    @Local EvalHigh
    @Local EvalType
    @Local NoNewLine

    @ADD 1
    @POPI Ptr
    @MA2V 0 NoNewLine


    @PUSHII Ptr @AND 0xff
    @WHILE_NEQ_A EOL_TOKEN
       @IF_EQ_A ",\0"
          # Comma's turn into spaces.
          @PRT "\t"
          @POPNULL
          @INCI Ptr
       @ELSE
          @IF_EQ_A ";\0"
             @POPNULL
             @MA2V 1 NoNewLine # If Line Ends before we do anything more printing, suppress linefeed
             @INCI Ptr
          @ELSE
             @POPNULL         
             @Call(V) BasicEval Ptr
             @POPI Ptr
             @POPI EvalHigh
             @POPI EvalLow
             @POPI EvalType

             @PUSHI EvalType
             @SWITCH
             @CASE INT_TYPE
                @PRTSGNI EvalLow
                @MA2V 0 NoNewLine
                @CBREAK
             @CASE LONG_TYPE
                @PUSHI EvalHigh
                @PRT32SignI EvalLow                
                @POPNULL
                @MA2V 0 NoNewLine
                @CBREAK
             @CASE FLOAT_TYPE
                @PUSHI2 EvalLow EvalHigh
                @PUSH PrintEvalString @PUSH 31 @CALL FP2S
                @POPNULL
                @PRTS PrintEvalString
                @MA2V 0 NoNewLine
                @CBREAK
             @CASE STRING_TYPE
                @PRTSI EvalLow
                @Call(VV) HeapDeleteObject RunTimeHeap EvalLow @IF_NOTZERO @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
                @POPNULL
                @MA2V 0 NoNewLine
                @CBREAK
             @CDEFAULT
                @Call(AA) BasicRaiseError ERR_SYNTAX 0
                @INCI Ptr
                @CBREAK
             @ENDCASE
             @POPNULL
          @ENDIF
       @ENDIF
       @PUSHII Ptr @AND 0xff
   @ENDWHILE
   @POPNULL
   @IF_EQ_AV 0 NoNewLine
      @PRTNL
   @ENDIF
   @PUSHI Ptr
   
   
   
   
   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#----------------------------------------
# VarTypeCharCheck(Chr)
# Returns the Type code for Ptr->Character
#----------------------------------------
@FUNCTION VarTypeCharCheck
:VarTypeCharCheck
@PUSHRETURN
@Locals
    @Local Ch

    @POPI Ch

    @PUSHI Ch @AND 0xff
    @SWITCH
    @CASE "%\0"
       @POPNULL
       @PUSH INT_TYPE
       @CBREAK
    @CASE "#\0"
       @POPNULL
       @PUSH LONG_TYPE
       @CBREAK
    @CASE "$\0"
       @POPNULL
       @PUSH STRING_TYPE
       @CBREAK
    @CASE "!\0"
       @POPNULL
       @PUSH FLOAT_TYPE
       @CBREAK
    @CDEFAULT
       @POPNULL
       @PUSH INT_TYPE
       @CBREAK
    @ENDCASE

    
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
 
       
    

#----------------------------------------
# ParseVarName(Ptr):((VarPtr,Updated_Ptr)|(0 0))
#----------------------------------------
@FUNCTION ParseVarName
:ParseVarName
@PUSHRETURN
@Locals
   @Local PtrIn
   @Local StrLen
   @Local VarType

   @POPI PtrIn

   @PUSHII PtrIn @AND 0xff
   @IF_EQ_A VAR_TOKEN
      @POPNULL

      @INCI PtrIn                    # skip token

      @PUSHII PtrIn @AND 0xff
      @POPI StrLen

      @INCI PtrIn                    # <-- CRITICAL FIX (skip length byte)

      # PtrIn now points to string

      @IF_EQ_AV 0 StrLen
         # Varialble failed to parse
         # Treat as syntax error
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @PUSHI PtrIn @ADDI StrLen @SUB 1
      @PUSHS @AND 0xff
      @CALL VarTypeCharCheck
      @POPI VarType

      # Lookup variable
      @Call(VV) VarFindByStr PtrIn StrLen

      @IF_ZERO
         @POPNULL
         @Call(VVVA) NewVar PtrIn StrLen  VarType 0
      @ENDIF

   @ELSE
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF

   @IF_ZERO
      # error → leave double 0
      @PUSH 0
   @ELSE
      # advance pointer past name
      @PUSHI PtrIn @ADDI StrLen
   @ENDIF

   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#----------------------------------------
# PromteType uses too many arguments for @Call(V..) so create
# special purpose macro.
# Call_PromoteType( LeftType,A-Low,A-High, RightType, B-Low,B-High, ResultType)
#
# Updates: A-Low, A-High and ResultType
# (RestultType, A-Low, A-High)
#----------------------------------------
M Call_PromoteType \
   @PUSHI6 %1 %2 %3 %4 %5 %6 \
   @CALL PromoteType \
   @POPI5 %6 %5 %3 %2 %7


#----------------------------------------
# PromoteType(A_Type, A_Low, A_High, B_Type, B_Low, B_High)
# Return:(ResultType, A_Low, A_High, B_Low, B_High)
#----------------------------------------
@FUNCTION PromoteType
:PromoteType
@PUSHRETURN
@Locals
   @Local A_Type
   @Local B_Type
   @Local A_Low
   @Local A_High
   @Local B_Low
   @Local B_High
   @Local ResultType

   @POPI6 B_High B_Low B_Type A_High A_Low A_Type

   # No auto conversion of strings, reject for assignments without VAL function
   @IF_EQ_AV STRING_TYPE A_Type
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
   @ENDIF
   
   @IF_EQ_AV STRING_TYPE B_Type
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
   @ENDIF
   
   # A float operand makes the whole arithmetic operation floating point.
   @MV2V A_Type ResultType
   @IF_EQ_AV FLOAT_TYPE A_Type
      @MA2V FLOAT_TYPE ResultType
   @ENDIF
   @IF_EQ_AV FLOAT_TYPE B_Type
      @MA2V FLOAT_TYPE ResultType
   @ENDIF
   @IF_EQ_AV FLOAT_TYPE ResultType
      @IF_NEQ_AV FLOAT_TYPE A_Type
         @IF_EQ_AV INT_TYPE A_Type
            @Call(V) I16TOFP A_Low
         @ELSE
            @Call32(V) I32TOFP A_Low
         @ENDIF
         @POP32I(V) A_Low
      @ENDIF
      @IF_NEQ_AV FLOAT_TYPE B_Type
         @IF_EQ_AV INT_TYPE B_Type
            @Call(V) I16TOFP B_Low
         @ELSE
            @Call32(V) I32TOFP B_Low
         @ENDIF
         @POP32I(V) B_Low
      @ENDIF
   @ELSE
      @IF_NEQ_VV A_Type B_Type
         @MA2V LONG_TYPE ResultType
      @ENDIF
      @IF_EQ_AV LONG_TYPE ResultType
         @IF_EQ_AV INT_TYPE A_Type @MA2V 0 A_High @ENDIF
         @IF_EQ_AV INT_TYPE B_Type @MA2V 0 B_High @ENDIF
      @ENDIF
   @ENDIF

   @PUSHI5 ResultType  A_Low A_High B_Low B_High

   
   
   
   
   
   
   
   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION


#-----------------------------------------
# CoerceType(TargeType, SourceType, LowWord, HighWord)
# For Assignment, makes sure Word is comptable with TargetTyp
#-----------------------------------------
@FUNCTION CoerceType
:CoerceType
@PUSHRETURN
@Locals
   @Local TargetType
   @Local SourceType
   @Local LowWord
   @Local HighWord

   @POPI4 HighWord LowWord SourceType TargetType
   
   @PUSHI TargetType
   @SWITCH
   @CASE INT_TYPE
      @PUSHI SourceType
      @SWITCH
      @CASE INT_TYPE
         @CBREAK     # Do nothing INT<->INT
      @CASE LONG_TYPE
         @IF_NEQ_AV 0 HighWord
            @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
         @ENDIF
         @MA2V 0 HighWord   # truncate
         @CBREAK
      @CASE STRING_TYPE     # At this time need fucnction to convert string to int.
         @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
         @CBREAK
      @CDEFAULT
         @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
         @CBREAK
      @ENDCASE
      @POPNULL
      @CBREAK
   @CASE LONG_TYPE
      @PUSHI SourceType
      @SWITCH
      @CASE INT_TYPE
         @MA2V 0 HighWord     # Widen
         @CBREAK
      @CASE LONG_TYPE
         @CBREAK   # Do nothing.
      @CASE STRING_TYPE     # At this time need fucnction to convert string to int.
         @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
         @CBREAK
      @CDEFAULT
         @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
         @CBREAK
      @ENDCASE
      @POPNULL
      @CBREAK
   @CASE FLOAT_TYPE
      @PUSHI SourceType
      @SWITCH
      @CASE FLOAT_TYPE
         @CBREAK
      @CASE INT_TYPE
         @Call(V) I16TOFP LowWord
         @POP32I(V) LowWord
         @CBREAK
      @CASE LONG_TYPE
         @Call32(V) I32TOFP LowWord
         @POP32I(V) LowWord
         @CBREAK
      @CDEFAULT
         @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
         @CBREAK
      @ENDCASE
      @POPNULL
      @CBREAK
   @CASE STRING_TYPE
      @IF_NEQ_AV STRING_TYPE SourceType
         @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
      @ENDIF
      @CBREAK
   @CDEFAULT
      @CBREAK
   @ENDCASE
   @POPNULL
#
   @PUSHI3 LowWord HighWord TargetType
   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
         
  


# InputPrintPromptString(Ptr):(Ptr)
# Ptr points at STRING_TOKEN. Prints the tokenized string and returns Ptr after it.
#-----------------------------------------
@FUNCTION InputPrintPromptString
:InputPrintPromptString
@PUSHRETURN
@Locals
   @Local PtrIn
   @Local Len
   @Local Ch

   @POPI PtrIn
   @PUSHII PtrIn @AND 0xff
   @IF_NEQ_A STRING_TOKEN
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF
   @POPNULL
   @INCI PtrIn
   @PUSHII PtrIn @AND 0xff
   @POPI Len
   @INCI PtrIn

   @PUSHI Len
   @WHILE_GT_A 0
      @POPNULL
      @PUSHII PtrIn @AND 0xff
      @POPI Ch
      @PUSHI Ch
      @PRTCHS
      @POPNULL
      @INCI PtrIn
      @DECI Len
      @PUSHI Len
   @ENDWHILE
   @POPNULL

   @PUSHI PtrIn
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# InputNextRawSegment(InPtr):(SegmentPtr, NextPtr, HasMore)
# Splits InputBuf-style raw text at comma. Leading spaces are skipped. The comma
# is replaced with NUL so SetVarVal can copy a simple string segment.
#-----------------------------------------
@FUNCTION InputNextRawSegment
:InputNextRawSegment
@PUSHRETURN
@Locals
   @Local PtrIn
   @Local SegmentPtr
   @Local ScanPtr
   @Local Ch
   @Local HasMore

   @POPI PtrIn

   @PUSHII PtrIn @AND 0xff
   @WHILE_EQ_A " \0"
      @POPNULL
      @INCI PtrIn
      @PUSHII PtrIn @AND 0xff
   @ENDWHILE
   @POPNULL

   @MV2V PtrIn SegmentPtr
   @MV2V PtrIn ScanPtr
   @MA2V 0 HasMore

   @PUSH 1
   @WHILE_NOTZERO
      @POPNULL
      @PUSHII ScanPtr @AND 0xff
      @POPI Ch
      @IF_EQ_AV 0 Ch
         @PUSH 0
      @ELSE
         @IF_EQ_AV ",\0" Ch
            @Call(VAA) EmitByte ScanPtr 0 1
            @POPNULL
            @POPNULL
            @INCI ScanPtr
            @MA2V 1 HasMore
            @PUSH 0
         @ELSE
            @INCI ScanPtr
            @PUSH 1
         @ENDIF
      @ENDIF
   @ENDWHILE
   @POPNULL

   @PUSHI3 SegmentPtr ScanPtr HasMore
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# InputSkipTokenSegment(Ptr):(Ptr)
# Advances token pointer to just after the next comma, or leaves it at EOL.
# Used when raw string input consumes text outside BasicEval.
#-----------------------------------------
@FUNCTION InputSkipTokenSegment
:InputSkipTokenSegment
@PUSHRETURN
@Locals
   @Local PtrIn
   @Local Tok
   @Local Len

   @POPI PtrIn
   @PUSH 1
   @WHILE_NOTZERO
      @POPNULL
      @PUSHII PtrIn @AND 0xff
      @POPI Tok
      @IF_EQ_AV EOL_TOKEN Tok
         @PUSH 0
      @ELSE
         @IF_EQ_AV ",\0" Tok
            @INCI PtrIn
            @PUSH 0
         @ELSE
            @PUSHI Tok
            @IF_INRANGE_AB STRING_TOKEN LONG_TOKEN
               @POPNULL
               @INCI PtrIn
               @PUSHII PtrIn @AND 0xff
               @POPI Len
               @INCI PtrIn
               @PUSHI PtrIn @ADDI Len @POPI PtrIn
            @ELSE
               @POPNULL
               @INCI PtrIn
            @ENDIF
            @PUSH 1
         @ENDIF
      @ENDIF
   @ENDWHILE
   @POPNULL
   @PUSHI PtrIn
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ParseFloatText(StrPtr):(Low, High, Status)
# Trim whitespace around a writable INPUT or VAL string for S2FP_CODE.
@FUNCTION ParseFloatText
:ParseFloatText
@PUSHRETURN
@Locals
   @Local StartPtr
   @Local ScanPtr
   @Local EndPtr
   @Local SavedChar

   @POPI StartPtr
   @LOADBII StartPtr @CALL IsWhiteSpace
   @WHILE_NOTZERO
      @POPNULL @INCI StartPtr @LOADBII StartPtr @CALL IsWhiteSpace
   @ENDWHILE
   @POPNULL

   @MV2V StartPtr ScanPtr
   @MV2V StartPtr EndPtr
   @LOADBII ScanPtr
   @WHILE_NOTZERO
      @CALL IsWhiteSpace
      @INCI ScanPtr
      @IF_ZERO @MV2V ScanPtr EndPtr @ENDIF
      @POPNULL
      @LOADBII ScanPtr
   @ENDWHILE
   @POPNULL

   @LOADBII EndPtr @POPI SavedChar
   @PUSH 0 @STOREBII EndPtr
   @Call(V) S2FP_CODE StartPtr
   @PUSHI SavedChar @STOREBII EndPtr
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ParseINPUT(Ptr):(Ptr)
# Console INPUT support:
#   INPUT A
#   INPUT A$
#   INPUT A, B, C$
#   INPUT "Prompt"; A
#   INPUT "Prompt", A
# Future file input is reserved as: INPUT #expr, vars...
#-----------------------------------------
@FUNCTION ParseINPUT
:ParseINPUT
@PUSHRETURN
@Locals
   @Local PtrIn
   @Local VarPtr
   @Local IndexVal
   @Local HasIndex
   @Local EvalLow
   @Local EvalHigh
   @Local EvalType
   @Local EvalPtr
   @Local VarType
   @Local FinalType
   @Local WorkBuf
   @Local ValuePtr
   @Local RawValuePtr
   @Local SegmentPtr
   @Local HasMoreInput
   @Local NeedPrompt
   @Local Tok

   @POPI PtrIn
   @MA2V 1 NeedPrompt

   # Reserve INPUT #... for later file/device input handling.
   @PUSHII PtrIn @AND 0xff
   @IF_EQ_A "#\0"
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF
   @POPNULL

   # Optional prompt string. Semicolon keeps the traditional '? ' prompt;
   # comma prints only the supplied prompt text.
   @PUSHII PtrIn @AND 0xff
   @IF_EQ_A STRING_TOKEN
      @POPNULL
      @Call(V) InputPrintPromptString PtrIn
      @POPI PtrIn

      @PUSHII PtrIn @AND 0xff
      @POPI Tok
      @IF_EQ_AV ";\0" Tok
         @INCI PtrIn
         @MA2V 1 NeedPrompt
      @ELSE
         @IF_EQ_AV ",\0" Tok
            @INCI PtrIn
            @MA2V 0 NeedPrompt
         @ELSE
            @Call(AA) BasicRaiseError ERR_SYNTAX 0
         @ENDIF
      @ENDIF
   @ELSE
      @POPNULL
   @ENDIF

   @IF_NEQ_AV 0 NeedPrompt
      @PRT "? "
   @ENDIF
   # READSI implementations may leave bytes after the typed text untouched.
   # Clear the full buffer so string input is always NUL-terminated.
   @Call(VAA) EmitByte InputBuf 0 INPUTBUF_SIZE
   @POPNULL @POPNULL
   @READSI InputBuf
   @PRTNL

   @MV2V InputBuf RawValuePtr

   @PUSH 1
   @WHILE_NOTZERO
      @POPNULL
      @MA2V 0 HasIndex
      @MA2V 0 IndexVal

      # Parse target variable.
      @Call(V) ParseVarName PtrIn
      @IF_ZERO
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @POPI PtrIn
      @POPI VarPtr

      @IF_EQ_AV 0 VarPtr
         @Call(AA) BasicRaiseError ERR_UNDEF_VAR 0
      @ENDIF

      # Optional array index.
      @PUSHII PtrIn @AND 0xff
      @IF_EQ_A "(\0"
         @POPNULL
         @INCI PtrIn
         @Call(V) BasicEval PtrIn
         @POPI4 PtrIn EvalHigh EvalLow EvalType

         @IF_NEQ_AV INT_TYPE EvalType
            @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
         @ENDIF
         @MV2V EvalLow IndexVal
         @MA2V 1 HasIndex

         @PUSHII PtrIn @AND 0xff
         @IF_NEQ_A ")\0"
            @Call(AA) BasicRaiseError ERR_SYNTAX 0
         @ENDIF
         @POPNULL
         @INCI PtrIn
      @ELSE
         @POPNULL
      @ENDIF

      # Get target variable type.
      @PUSHI VarPtr @ADD VAROFF_TypeID
      @PUSHS
      @AND 0xf
      @POPI VarType

      @Call(V) InputNextRawSegment RawValuePtr
      @POPI3 HasMoreInput RawValuePtr SegmentPtr

      @IF_EQ_AV STRING_TYPE VarType
         @MV2V SegmentPtr EvalLow
         @MA2V 0 EvalHigh
         @MA2V STRING_TYPE EvalType
      @ELSE
         @IF_EQ_AV FLOAT_TYPE VarType
            @Call(V) ParseFloatText SegmentPtr
            @POPI3 Tok EvalHigh EvalLow
            @IF_NEQ_AV 0 Tok
               @Call(AA) BasicRaiseError ERR_SYNTAX 0
            @ENDIF
            @MA2V FLOAT_TYPE EvalType
         @ELSE
            @Call(V) stoi SegmentPtr
            @POPI EvalLow
            @MA2V 0 EvalHigh
            @MA2V INT_TYPE EvalType
         @ENDIF
      @ENDIF

      @Call(VVVV) CoerceType VarType EvalType EvalLow EvalHigh
      @POPI3 FinalType EvalHigh EvalLow

      @IF_NEQ_AV 0 HasIndex
         @Call(VVVVV) SetVarVal VarPtr IndexVal EvalLow EvalHigh FinalType
      @ELSE
         @Call(VAVVV) SetVarVal VarPtr 0 EvalLow EvalHigh FinalType
      @ENDIF
      @POPNULL

      # Continue on comma, stop on EOL.
      @PUSHII PtrIn @AND 0xff
      @POPI Tok
      @IF_EQ_AV ",\0" Tok
         @INCI PtrIn
         @PUSH 1
      @ELSE
         @IF_EQ_AV EOL_TOKEN Tok
            @PUSH 0
         @ELSE
            @Call(AA) BasicRaiseError ERR_SYNTAX 0
         @ENDIF
      @ENDIF
   @ENDWHILE
   @POPNULL

   @PUSHI PtrIn
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ParseLET(Ptr):(Ptr)
#-----------------------------------------
@FUNCTION ParseLET
:ParseLET
@PUSHRETURN
@Locals
   @Local PtrIn
   @Local VarPtr
   @Local IndexVal
   @Local HasIndex
   @Local EvalLow
   @Local EvalHigh
   @Local EvalType
   @Local VarType
   @Local FinalType

   @POPI PtrIn
   
   @MA2V 0 HasIndex
   #-------------------------
   # Parse Variable
   #-------------------------
   @Call(V) ParseVarName PtrIn
   @IF_ZERO
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF

   @POPI PtrIn
   @POPI VarPtr

   @IF_EQ_AV 0 VarPtr
      @Call(AA) BasicRaiseError ERR_UNDEF_VAR 0
   @ENDIF

   #-------------------------
   # Optional Array Index
   #-------------------------
   @PUSHII PtrIn @AND 0xff
   @IF_EQ_A "(\0"
      @POPNULL

      @INCI PtrIn
      @Call(V) BasicEval PtrIn
      @POPI4 PtrIn EvalHigh EvalLow EvalType

      @IF_NEQ_AV INT_TYPE EvalType
         @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
      @ENDIF

      @MV2V EvalLow IndexVal
      @MA2V 1 HasIndex

      @PUSHII PtrIn @AND 0xff
      @IF_NEQ_A ")\0"
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @POPNULL

      @INCI PtrIn
      @PUSHII PtrIn @AND 0xff
   @ENDIF

   #-------------------------
   # Expect "="
   #-------------------------
   @IF_NEQ_A "=\0"
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF
   @POPNULL
   @INCI PtrIn

   #-------------------------
   # Evaluate RHS
   #-------------------------
   @Call(V) BasicEval PtrIn
   @POPI4 PtrIn EvalHigh EvalLow EvalType


   #-------------------------
   # Get Variable Type
   #-------------------------
   @PUSHI VarPtr @ADD VAROFF_TypeID
   @PUSHS
   @AND 0xf
   @POPI VarType

   #-------------------------
   # Type Checking
   #-------------------------   
   @Call(VVVV) CoerceType VarType EvalType EvalLow EvalHigh
   @POPI3 FinalType EvalHigh EvalLow


   #-------------------------
   # Assign Value
   #-------------------------
   @IF_NEQ_AV 0 HasIndex
      @Call(VVVVV) SetVarVal VarPtr IndexVal EvalLow EvalHigh FinalType
   @ELSE
      @Call(VAVVV) SetVarVal VarPtr 0 EvalLow EvalHigh FinalType
   @ENDIF
   @IF_EQ_AV STRING_TYPE FinalType
      @Call(VV) HeapDeleteObject RunTimeHeap EvalLow @IF_NOTZERO @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
      @POPNULL
   @ENDIF
   @POPNULL          # future error return code, now all errors to to raiseerrror

   #-------------------------
   # Return updated pointer
   #-------------------------
   @PUSHI PtrIn
   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# Format of token stream for DIM is
# DIM_CODE VAR_TOKEN Length_Byte String "("_TOKEN INTEGER ")"_TOKEN EOL
    
#-----------------------------------------
# ParseDIM(Ptr):(Ptr|0)
# ----------------------------------------
@FUNCTION ParseDIM
:ParseDIM
@PUSHRETURN
@Locals
   @Local PtrIn
   @Local DimSize
   @Local VarPtr
   @Local VarType
   @Local EvalType
   @Local ArrayMem
   @Local ArrayPtr

   @POPI PtrIn

   #-------------------------
   # Parse Variable
   #-------------------------
   @Call(V) ParseVarName PtrIn
   @IF_ZERO
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF

   @POPI PtrIn
   @POPI VarPtr
   #-------------------------
   # Expect "("
   #-------------------------
   @PUSHII PtrIn @AND 0xff
   @IF_NEQ_A "(\0"
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF
   @POPNULL

   @INCI PtrIn

   #-------------------------
   # Evaluate size expression
   #-------------------------
   @Call(V) BasicEval PtrIn

   @POPI PtrIn
   @POPI HighWord
   @POPI DimSize
   @POPI EvalType

   @IF_NEQ_AV INT_TYPE EvalType
      @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
   @ENDIF

   #-------------------------
   # Expect ")"
   #-------------------------
   @PUSHII PtrIn @AND 0xff
   @IF_NEQ_A ")\0"
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF
   @POPNULL
   @INCI PtrIn

   #-------------------------
   # Fetch the existing scalar type. ParseVarName creates a scalar descriptor
   # for a new name, so DIM can turn that descriptor into an array in place.
   #-------------------------
   @PUSHI VarPtr @ADD VAROFF_TypeID
   @PUSHS
   @AND 0x7
   @POPI VarType

   @IF_EQ_AV 0 DimSize
      @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
   @ENDIF

   # Allocate the array payload in words, with one leading word for its size.
   @PUSHI DimSize
   @IF_EQ_AV LONG_TYPE VarType
      @SHL
   @ENDIF
   @IF_EQ_AV FLOAT_TYPE VarType
      @SHL
   @ENDIF
   @SHL
   @ADD 2
   @POPI ArrayMem
   @Call(VV) HeapNewObject RunTimeHeap ArrayMem
   @IF_ULT_A 100
      @Call(AA) BasicRaiseError ERR_MEMORY 0
   @ENDIF
   @POPI ArrayPtr

   @PUSHI DimSize
   @POPII ArrayPtr
   @PUSHI ArrayPtr
   @PUSHI VarPtr @ADD VAROFF_Pay1
   @POPS
   @PUSHI VarType @OR 0x80
   @PUSHI VarPtr @ADD VAROFF_TypeID
   @POPS

   # Return updated pointer
   @PUSHI PtrIn
   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#------------------------------------------------
# BasicEval(Ptr):(type, Low, High, Ptr)
#------------------------------------------------
@FUNCTION BasicEvalModule
:BasicEval
@PUSHRETURN
@Locals
   @Local InPtr
   @Local TypeVal
   @Local CurrentType
   @Local LowWord
   @Local HighWord

    
   @POPI InPtr
   
   @Call(V) ParseLogical InPtr
   @POPI InPtr
   @POPI HighWord
   @POPI LowWord
   @POPI CurrentType

   @PUSHI CurrentType
   @PUSHI LowWord
   @PUSHI HighWord
   @PUSHI InPtr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION   
             

#------------------------------------------------
# ParseFactor(Inptr):(Type, Low, High, InPtr)
# Returns: LowWord, HighWord, Type, NewPtr
#------------------------------------------------
@FUNCTION ParseFactor
:ParseFactor
@PUSHRETURN
@Locals
   @Local InPtr
   @Local FieldLen
   @Local FPStatus
   @Local LowWord
   @Local HighWord
   @Local OutType
   @Local OperandType
   @Local VarPtr
   @Local NewIndex
   @Local StoreEnd
   @Local EndPtr
   @Local NullSpot
   @Local Selected
   @Local ArgCount

   @POPI InPtr

   @MA2V INT_TYPE OutType   # default

   @PUSHII InPtr @AND 0xff
   @SWITCH

   #-------------------------
   # Unary Minus
   #-------------------------
   @CASE "-\0"
      @INCI InPtr
      @Call(V) ParseFactor InPtr
      @POPI InPtr
      @POPI HighWord
      @POPI LowWord
      @POPI OutType
      @PUSHI OutType
      @SWITCH
      @CASE INT_TYPE
          @PUSHI LowWord
          @COMP2
          @POPI LowWord
          @MA2V 0 HighWord
          @CBREAK
      @CASE LONG_TYPE
          @Call32(V) COMP232 LowWord
          @POP32I(V) LowWord
          @CBREAK          
      @CASE FLOAT_TYPE
          @PUSHI HighWord @XOR 0x8000 @POPI HighWord
          @CBREAK
      @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
      @ENDCASE
      @POPNULL
      @CBREAK
   @CASE_RANGE FIRST_FUNC_CODE LAST_FUNC_CODE
      @POPI Selected
      @INCI InPtr
      @Call(V) ParseFunctionArgs InPtr
      @POPI ArgCount
      @POPI InPtr
      @Call(VV) EvalFunctionCall ArgCount Selected
      @POPI3 HighWord LowWord OutType
      @PUSH 0                 # Fill for POPNULL
      @CBREAK      
   @CASE NOT_TOKEN
      @INCI InPtr
      @Call(V) ParseFactor InPtr
      @POPI InPtr
      @POPI HighWord
      @POPI LowWord
      @POPI OperandType
      @MA2V INT_TYPE OutType
      # Dispatch using the evaluated operand type. OutType is the result
      # type and must not replace the type before the SWITCH.
      @PUSHI OperandType
      @SWITCH
      @CASE INT_TYPE
          @IF_EQ_AV 0 LowWord
             @MA2V 1 LowWord
          @ELSE
             @MA2V 0 LowWord
          @ENDIF
          @MA2V 0 HighWord
          @CBREAK
      @CASE LONG_TYPE
          @Call32(VA) CMP32S LowWord $$$0
          @IF32_ZERO
             @M32A2V $$$1 LowWord
          @ELSE
             @M32A2V $$$0 LowWord
          @ENDIF
          @CBREAK          
      @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
      @ENDCASE
      @POPNULL
      @CBREAK      

   #-------------------------
   # Parenthese
   #-------------------------
   @CASE "(\0"
      @INCI InPtr
      
      @Call(V) BasicEval InPtr
      @POPI InPtr
      @POPI HighWord
      @POPI LowWord
      @POPI OutType      
      # Expect ')'
      @PUSHII InPtr @AND 0xff
      @IF_NEQ_A ")\0"
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @POPNULL
      @INCI InPtr
      @CBREAK
   #-------------------------
   # INTEGER TOKEN
   #-------------------------
   @CASE INT_TOKEN
      @INCI InPtr

      # Read Digit field Length
      @PUSHII InPtr @AND 0xff
      @POPI FieldLen
      @INCI InPtr

      # EndPtr = First byte after numeric digit field.
      @PUSHI InPtr
      @ADDI FieldLen
      @POPI EndPtr


      # Temporarly Null Terminate the numeric text for stoi32
      @PUSHII EndPtr
      @POPI StoreEnd
      @PUSH 0
      @POPII EndPtr

      @Call(V) stoi32 InPtr


      # Restore original token stream word
      @PUSHI StoreEnd
      @POPII EndPtr

      # stoi32 returned Low/High word as normal
      @POPI HighWord
      @POPI LowWord

      #Default type is INT unless value or suffix forces LONG
      @MA2V INT_TYPE OutType

      @IF_NEQ_AV 0 HighWord
         @MA2V LONG_TYPE OutType
      @ENDIF

      @MV2V EndPtr InPtr
      # Optional long literal suffice 123#
      @PUSHII InPtr @AND 0xff
      @IF_EQ_A "#\0"
         @MA2V LONG_TYPE OutType
         @INCI InPtr
      @ENDIF
      @POPNULL
      @CBREAK
   #-------------------------
   # FLOAT TOKEN
   #-------------------------
   @CASE FLOAT_TOKEN
      @INCI InPtr
      @PUSHII InPtr @AND 0xff
      @POPI FieldLen
      @INCI InPtr
      @PUSHI InPtr
      @ADDI FieldLen
      @POPI EndPtr
      @PUSHII EndPtr
      @POPI StoreEnd
      @PUSH 0
      @POPII EndPtr
      @Call(V) S2FP_CODE InPtr
      @POPI FPStatus
      @POP32I(V) LowWord
      @PUSHI StoreEnd
      @POPII EndPtr
      @MV2V EndPtr InPtr
      @IF_NEQ_AV 0 FPStatus
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @MA2V FLOAT_TYPE OutType
      @CBREAK

   #-------------------------
   # STRING TOKEN
   #-------------------------
   @CASE STRING_TOKEN
      @INCI InPtr

      @Call(V) StrBasicToC InPtr

      @POPI2 StrLen LowWord

      @MA2V 0 HighWord
      
      @PUSHI InPtr
      @ADDI StrLen
      @ADD 1
      @POPI InPtr

      @MA2V STRING_TYPE OutType
      @CBREAK

   #-------------------------
   # VARIABLE TOKEN
   #-------------------------
   @CASE VAR_TOKEN
      @INCI InPtr
      @PUSHII InPtr @AND 0xff
      @POPI FieldLen
      @INCI InPtr

      @Call(VV) VarFindByStr InPtr FieldLen
      @POPI VarPtr

      @IF_EQ_AV 0 VarPtr
         @Call(AA) BasicRaiseError ERR_UNDEF_VAR 0
      @ENDIF

      @PUSHI InPtr
      @ADDI FieldLen
      @POPI InPtr

      #---------------------------------
      # Check for array indexing
      #---------------------------------
      @PUSHII InPtr @AND 0xff
      @IF_EQ_A "(\0"
         @POPNULL
         @INCI InPtr

         # Recursive indenx evaluation
         @Call(V) BasicEval InPtr

         # Pop in correct order
         @POPI4 InPtr HighWord LowWord OutType

         # Index must be INT
         @IF_NEQ_AV INT_TYPE OutType
            @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
         @ENDIF

         @MV2V LowWord NewIndex

         # Now fetch value from array
         @Call(VV) GetVarVal VarPtr NewIndex
         @POPI HighWord
         @POPI LowWord

         # Update OutType from variable
         @PUSHI VarPtr @ADD VAROFF_TypeID
         @PUSHS
         @AND 0xf
         @POPI OutType

         # Handle the String Case
         @IF_EQ_AV STRING_TYPE OutType
            @Call(V) StrDupHeap LowWord
            @POPI LowWord
            @MA2V 0 HighWord
         @ENDIF
            

         # Expect closing ')'
         @PUSHII InPtr @AND 0xff
         @IF_NEQ_A ")\0"
            @Call(AA) BasicRaiseError ERR_SYNTAX 0
         @ENDIF
         @POPNULL

         @INCI InPtr

      @ELSE

         @POPNULL
         # Scalar variable
         @Call(VV) GetVarVal VarPtr 0
         @POPI HighWord
         @POPI LowWord

         @PUSHI VarPtr @ADD VAROFF_TypeID
         @PUSHS
         @AND 0xf
         @POPI OutType        
         @IF_EQ_AV STRING_TYPE OutType
            @Call(V) StrDupHeap LowWord
            @POPI LowWord
            @MA2V 0 HighWord         
         @ENDIF
         
      @ENDIF

      @CBREAK

   #-------------------------
   # DEFAULT
   #-------------------------
   @CDEFAULT
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @CBREAK

   @ENDCASE
   @POPNULL
   #---------------------------------
   # Return stack: Low, High, Type, Ptr
   #---------------------------------
   @PUSHI4 OutType LowWord HighWord InPtr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#------------------------------
# ParseTerm(InPtr):(Type, Low, High,Ptr)
#------------------------------
@FUNCTION ParseTerm
:ParseTerm
@PUSHRETURN
@Locals
   @Local LeftLow
   @Local LeftHigh
   @Local LeftType
   @Local RightLow
   @Local RightHigh
   @Local RightType
   @Local InPtr
   @Local Operation
   @Local ResultType

   @POPI InPtr
   @Call(V) ParseFactor InPtr
   @POPI4  InPtr LeftHigh LeftLow LeftType

   @MV2V LeftType ResultType
   

   @WHEN
      @PUSHII InPtr @AND 0xff
      @SWITCH
         @CASE "*\0"
            @CBREAK
         @CASE "/\0"
            @CBREAK
         @CDEFAULT
            @POPNULL
            @PUSH 0
            @CBREAK
         @ENDCASE
      @DO_NOTZERO
         @POPI Operation
         @INCI InPtr
         @Call(V) ParseFactor InPtr
         @POPI4 InPtr RightHigh RightLow RightType

         @Call_PromoteType LeftType LeftLow LeftHigh RightType RightLow RightHigh ResultType
         @Call_ApplyOpt Operation ResultType LeftLow LeftHigh RightLow RightHigh LeftType LeftLow LeftHigh
                  
   @ENDWHEN
   @POPNULL
   @PUSHI4  LeftType LeftLow LeftHigh InPtr
   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#---------------------------------------
# ApplyOpt(OptCode, TypeCode, AVarLow,AVarHigh, BVarLow, BVarHigh):(Type,Low,High)
#---------------------------------------
@FUNCTION ApplyOpt
:ApplyOpt
@PUSHRETURN
@Locals
    @Local OptCode
    @Local TypeCode
    @Local AVarLow
    @Local AVarHigh
    @Local BVarLow
    @Local BVarHigh

    @POPI6 BVarHigh BVarLow AVarHigh AVarLow TypeCode OptCode

    @PUSHI OptCode
    @SWITCH
    @CASE "+\0"
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow @ADDI BVarLow
          @POPI AVarLow
          @MA2V 0 AVarHigh
          @CBREAK
       @CASE LONG_TYPE
          @Call32(VV) ADD32S AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CASE FLOAT_TYPE
          @Call32(VV) FP_ADD AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE "-\0"
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow @SUBI BVarLow
          @POPI AVarLow
          @MA2V 0 AVarHigh
          @CBREAK
       @CASE LONG_TYPE
          @Call32(VV) SUB32S AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CASE FLOAT_TYPE
          @Call32(VV) FP_SUB AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK      
    @CASE "*\0"
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @Call(VV) MUL AVarLow BVarLow
          @POPI AVarLow
          @MA2V 0 AVarHigh
          @CBREAK
       @CASE LONG_TYPE
          @Call32(VV) MUL32S AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CASE FLOAT_TYPE
          @Call32(VV) FP_MUL AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE "/\0"
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @IF_EQ_AV 0 BVarLow
              @Call(AA) BasicRaiseError ERR_DIV_ZERO 0
          @ENDIF
          @Call(VV) DIV AVarLow BVarLow
          @POPI AVarLow
          @POPNULL
          @MA2V 0 AVarHigh
          @CBREAK
       @CASE LONG_TYPE
          @Call32(AV) CMP32U $$$0 BVarLow
          @IF32_ZERO           # 32 bit library cms use 32 flag register not stack.
              @Call(AA) BasicRaiseError ERR_DIV_ZERO 0
          @ENDIF
          @Call32(VV) DIV32S AVarLow BVarLow
          @POP32I(V) AVarLow
          @POP32I(V) BVarLow
          @CBREAK
       @CASE FLOAT_TYPE
          @Call32(VV) FP_DIV AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE AND_TOKEN
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow @ANDI BVarLow
          @POPI AVarLow
          @MA2V 0 AVarHigh
          @CBREAK
       @CASE LONG_TYPE
          @Call32(VV) AND32 AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE OR_TOKEN
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow @ORI BVarLow
          @POPI AVarLow
          @MA2V 0 AVarHigh
          @CBREAK
       @CASE LONG_TYPE
          @Call32(VV) OR32 AVarLow BVarLow
          @POP32I(V) AVarLow
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE ">\0"
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow
          @IF_GT_V BVarLow
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @POPNULL
          @MA2V 0 AVarHigh
          # TypeCode must already be INT_TYPE to reach here.
          @CBREAK
       @CASE LONG_TYPE          
          @Call32(VV) CMP32S AVarLow BVarLow
          @IF32_GT
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @MA2V 0 AVarHigh
          @MA2V INT_TYPE TypeCode
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE GE_TOKEN
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow
          @IF_GE_V BVarLow
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @POPNULL
          @MA2V 0 AVarHigh
          # TypeCode must already be INT_TYPE to reach here.
          @CBREAK
       @CASE LONG_TYPE          
          @Call32(VV) CMP32S AVarLow BVarLow
          @IF32_GE
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @MA2V 0 AVarHigh
          @MA2V INT_TYPE TypeCode
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE "<\0"
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow
          @IF_LT_V BVarLow
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @POPNULL
          @MA2V 0 AVarHigh
          # TypeCode must already be INT_TYPE to reach here.
          @CBREAK
       @CASE LONG_TYPE          
          @Call32(VV) CMP32S AVarLow BVarLow
          @IF32_LT
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @MA2V 0 AVarHigh
          @MA2V INT_TYPE TypeCode
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE LE_TOKEN
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow
          @IF_LE_V BVarLow
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @POPNULL
          @MA2V 0 AVarHigh
          # TypeCode must already be INT_TYPE to reach here.
          @CBREAK
       @CASE LONG_TYPE          
          @Call32(VV) CMP32S AVarLow BVarLow
          @IF32_LE
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @MA2V 0 AVarHigh
          @MA2V INT_TYPE TypeCode
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
    @CASE NE_TOKEN
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow
          @IF_NEQ_V BVarLow
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @POPNULL
          @MA2V 0 AVarHigh
          @CBREAK
       @CASE LONG_TYPE
          @Call32(VV) CMP32S AVarLow BVarLow
          @IF32_EQ
             @MA2V 0 AVarLow
          @ELSE
             @MA2V 1 AVarLow
          @ENDIF
          @MA2V 0 AVarHigh
          @MA2V INT_TYPE TypeCode
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK
          
    @CASE "=\0"
       @PUSHI TypeCode
       @SWITCH
       @CASE INT_TYPE
          @PUSHI AVarLow
          @IF_EQ_V BVarLow
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @POPNULL
          @MA2V 0 AVarHigh
          # TypeCode must already be INT_TYPE to reach here.
          @CBREAK        
       @CASE LONG_TYPE
          @Call32(VV) CMP32S AVarLow BVarLow
          @IF32_EQ
             @MA2V 1 AVarLow
          @ELSE
             @MA2V 0 AVarLow
          @ENDIF
          @MA2V 0 AVarHigh
          @MA2V INT_TYPE TypeCode
          @CBREAK
       @CDEFAULT
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
          @CBREAK
       @ENDCASE
       @POPNULL
       @CBREAK    
    @CDEFAULT
       @Call(AA) BasicRaiseError ERR_SYNTAX 0
       @CBREAK
    @ENDCASE
    @POPNULL

    @PUSHI3 TypeCode AVarLow AVarHigh

    
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-----------------------------------------------
# ParseExpr(InPtr):(Type,LowWord,HighWord,InPtr)
#-----------------------------------------------
@FUNCTION ParseExpr
:ParseExpr
@PUSHRETURN
@Locals
    @Local InPtr
    @Local LeftLow
    @Local LeftHigh
    @Local LeftType
    @Local RightLow
    @Local RightHigh
    @Local RightType
    @Local ResultType
    @Local Operation
    @Local NewStrVal
    @Local LeftStrLen
    @Local RightStrLen
    @Local ReusultType
    @Local ResultLow
    @Local ResultHigh

    @POPI InPtr

    @Call(V) ParseTerm InPtr
    @POPI4 InPtr LeftHigh LeftLow LeftType

    @MV2V LeftType ResultType    
    @WHEN
       @PUSHII InPtr @AND 0xff
       @SWITCH
       @CASE "+\0"
          @CBREAK
       @CASE "-\0"
          @CBREAK
       @CDEFAULT
          @POPNULL
          @PUSH 0
          @CBREAK
       @ENDCASE
    @DO_NOTZERO
       @POPI Operation
       @INCI InPtr
       @Call(V) ParseTerm InPtr
       @POPI4 InPtr RightHigh RightLow RightType
       @IF_EQ_AV STRING_TYPE LeftType
           @IF_NEQ_AV "+\0" Operation
              # Not valid operation for string.
              @Call(AA) BasicRaiseError  ERR_SYNTAX 0
           @ENDIF              
           @IF_NEQ_AV STRING_TYPE RightType 
               # No Auto conversion of int to string, so type must match
               @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
           @ENDIF
           # Create a new Heap Object = the LEN of Left and Right +1
           @Call(V) strlen LeftLow
           @POPI LeftStrLen
           @Call(V) strlen RightLow
           @POPI RightStrLen
           @PUSHI RightStrLen
           @ADDI LeftStrLen
           @ADD 1
           @POPI NewStrVal
           @Call(VV) HeapNewObject RunTimeHeap NewStrVal
           @POPI ResultLow
           @MA2V 0 ResultHigh
           @MA2V STRING_TYPE ResultType
           @Call(VVV) memcpy ResultLow LeftLow LeftStrLen
           @PUSHI ResultLow @ADDI LeftStrLen @POPI NewStrVal  # Ptr to where RightStr Starts in result
           @Call(VVV) memcpy NewStrVal RightLow RightStrLen
           @PUSHI ResultLow @ADDI LeftStrLen @ADDI RightStrLen @POPI NewStrVal
           @Call(VAA) EmitByte NewStrVal  0 1
           @POPNULL @POPNULL
           #
           # Now clean up both Right and Left strings
           @Call(VV) HeapDeleteObject RunTimeHeap RightLow @IF_NOTZERO @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
           @POPNULL
           @Call(VV) HeapDeleteObject RunTimeHeap LeftLow @IF_NOTZERO @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
           @POPNULL
           # Now move all result to LEFT which is what the common return block uses.
           @MA2V 0 LeftHigh
           @MV2V ResultLow LeftLow
           @MA2V STRING_TYPE LeftType
       @ELSE
           @Call_PromoteType LeftType LeftLow LeftHigh RightType RightLow RightHigh ResultType
           @Call_ApplyOpt Operation ResultType LeftLow LeftHigh RightLow RightHigh LeftType LeftLow LeftHigh
           @MV2V LeftType ResultType
       @ENDIF
       @ENDWHEN
   @POPNULL
   @PUSHI4 LeftType LeftLow LeftHigh InPtr

   
   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#------------------------------
# ParseRelation(InPtr):(Type, Low, High,Ptr)
#------------------------------
@FUNCTION ParseRelation
:ParseRelation
@PUSHRETURN
@Locals
   @Local LeftLow
   @Local LeftHigh
   @Local LeftType
   @Local RightLow
   @Local RightHigh
   @Local RightType
   @Local InPtr
   @Local Operation
   @Local ResultType

   @POPI InPtr

   @Call(V) ParseExpr InPtr
   @POPI4 InPtr LeftHigh LeftLow LeftType

   @MV2V LeftType ResultType

   @WHEN
      @PUSHII InPtr @AND 0xff
      @SWITCH
         @CASE NE_TOKEN
            @CBREAK
         @CASE LE_TOKEN
            @CBREAK
         @CASE GE_TOKEN
            @CBREAK
         @CASE NE_TOKEN
            @CBREAK
         @CASE "=\0"
            @CBREAK
         @CASE ">\0"
            @CBREAK
         @CASE "<\0"
            @CBREAK
         @CDEFAULT
            @POPNULL
            @PUSH 0
            @CBREAK
         @ENDCASE
      @DO_NOTZERO
         @POPI Operation
         @INCI InPtr
         @Call(V) ParseExpr InPtr
         @POPI4 InPtr RightHigh RightLow RightType

         @Call_PromoteType  LeftType LeftLow LeftHigh RightType RightLow RightHigh ResultType
         @Call_ApplyOpt Operation ResultType LeftLow LeftHigh RightLow RightHigh LeftType LeftLow LeftHigh
         
   @ENDWHEN
   @POPNULL
   @PUSHI4 LeftType LeftLow LeftHigh InPtr

   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#------------------------------
# ParseLogical(InPtr):(Type, Low, High,Ptr)
#------------------------------
@FUNCTION ParseLogical
:ParseLogical
@PUSHRETURN
@Locals
   @Local LeftLow
   @Local LeftHigh
   @Local LeftType
   @Local RightLow
   @Local RightHigh
   @Local RightType
   @Local InPtr
   @Local Operation
   @Local ResultType


   @POPI InPtr

   @Call(V) ParseRelation InPtr
   @POPI4 InPtr LeftHigh LeftLow LeftType
   
   @MV2V LeftType ResultType

   @WHEN
      @PUSHII InPtr @AND 0xff
      @SWITCH
         @CASE AND_TOKEN
            @CBREAK
         @CASE OR_TOKEN
            @CBREAK
         @CDEFAULT
            @POPNULL
            @PUSH 0
            @CBREAK
         @ENDCASE
      @DO_NOTZERO
         @POPI Operation
         @INCI InPtr
         @Call(V) ParseRelation InPtr
         @POPI4 InPtr RightHigh RightLow RightType

         @Call_PromoteType LeftType LeftLow LeftHigh RightType RightLow RightHigh ResultType
         @Call_ApplyOpt Operation ResultType LeftLow LeftHigh RightLow RightHigh LeftType LeftLow LeftHigh
         
   @ENDWHEN
   @POPNULL
   @PUSHI4 LeftType LeftLow LeftHigh InPtr

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

#---------------------------------
# ParseFunctionArgs(InPtr):[Type Low High Flag [Type Low High Flag .. ] InPtr Count ]
@FUNCTION ParseFunctionArgs
:ParseFunctionArgs
@PUSHRETURN
@Locals
   @Local Count
   @Local HighVal
   @Local LowVal
   @Local Flag
   @Local TypeVal
   @Local InPtr
   @Local Index

   @POPI InPtr

   # Expect "("
   @PUSHII InPtr @AND 0xff
   @IF_NEQ_A "(\0"
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
   @ENDIF
   @POPNULL
   @INCI InPtr

   @MA2V 0 Count
   @PUSHII InPtr @AND 0xff
   @WHILE_NEQ_A ")\0"
      @POPNULL
      @INCI Count
      @Call(V) BasicEval InPtr
      @POPI4 InPtr HighVal LowVal TypeVal
      @PUSHI TypeVal @PUSHI LowVal @PUSHI HighVal
      @IF_EQ_AV STRING_TYPE TypeVal
         @PUSH FLAG_HEAP
      @ELSE
         @PUSH FLAG_VAL
      @ENDIF
      @PUSHII InPtr @AND 0xff
      @IF_EQ_A ",\0"
         @POPNULL
         @INCI InPtr
         @PUSHI InPtr
      @ELSE
         @IF_NEQ_A ")\0"
            @Call(AA) BasicRaiseError ERR_SYNTAX 0
        @ENDIF
      @ENDIF
   @ENDWHILE
@POPNULL
@INCI InPtr
@PUSHI InPtr
@PUSHI Count
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#---------------------------------
# EvalFunctionCall(ArgCount Selected .. [ arg values ]):()
#---------------------------------
@FUNCTION EvalFunctionCall
:EvalFunctionCall
@PUSHRETURN
@Locals
   @Local Count
   @Local Selected
   @Local TypeCode
   @Local HighWord
   @Local LowWord
   @Local FlagVal
   @Local TempStr
   @Local Position
   @Local LengthStr
   @Local NewPosition
   @Local OrigTempStr

   @POPI2 Selected Count

   @PUSHI Selected
   @SWITCH
   @CASE ABS_CODE
      @POPNULL
      @IF_NEQ_AV 1 Count
         # Not valid number arguments for ABS
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
     @JMP EFC_ABS_CODE
     @CBREAK
   @CASE STR_LEFT
     @POPNULL
     @IF_NEQ_AV 2 Count
         # Not valid number arguments for LEFT
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @JMP EFC_LEFT_CODE
      @CBREAK
   @CASE STR_RIGHT
      @POPNULL
      @IF_NEQ_AV 2 Count
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @JMP EFC_RIGHT_CODE
      @CBREAK
   @CASE STR_MID
      @POPNULL
      @IF_NEQ_AV 3 Count
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @JMP EFC_MID_CODE
      @CBREAK
   @CASE LEN_CODE
      @POPNULL
      @IF_NEQ_AV 1 Count
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @JMP EFC_LEN_CODE
      @CBREAK      
   @CASE VAL_CODE
      @POPNULL
      @IF_NEQ_AV 1 Count
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @JMP EFC_VAL_CODE
      @CBREAK
   @CASE STR_STR
      @POPNULL
      @IF_NEQ_AV 1 Count
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @JMP EFC_STR_CODE
      @CBREAK
   @CASE STR_CHR
      @POPNULL
      @IF_NEQ_AV 1 Count
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @JMP EFC_CHR_CODE
      @CBREAK
   @CASE STR_ASC
      @POPNULL
      @IF_NEQ_AV 1 Count
         @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @ENDIF
      @JMP EFC_ASC_CODE
      @CBREAK   
   @CDEFAULT
      # Unknown Function
      @POPNULL
      @Call(AA) BasicRaiseError ERR_SYNTAX 0
      @CBREAK
   @ENDCASE
   :EFCReturn
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
#-------------------------------
# Child Blocks for Function dispatch
#-------------------------------
         
######### ABS
:EFC_ABS_CODE
    @POPI4 FlagVal HighWord LowWord TypeCode
    @PUSHI TypeCode
    @SWITCH
    @CASE INT_TYPE
       @POPNULL
       @PUSHI LowWord
       @AND 0x8000
       @IF_NOTZERO
          @POPNULL
          @PUSHI LowWord
          @COMP2
          @POPI LowWord
       @ELSE
          @POPNULL
       @ENDIF
       @MA2V 0 HighWord
       @PUSH INT_TYPE
       @PUSHI LowWord
       @PUSHI HighWord
       @CBREAK
    @CASE LONG_TYPE
       @POPNULL
       @PUSHI HighWord
       @AND 0x8000            
       @IF_NOTZERO
          @POPNULL
          @Call(VV) COMP232 LowWord HighWord
          @POPI2 HighWord LowWord
       @ELSE
          @POPNULL
       @ENDIF
       @PUSH LONG_TYPE
       @PUSHI LowWord
       @PUSHI HighWord
       @CBREAK
    @CASE FLOAT_TYPE
       @POPNULL
       @PUSH FLOAT_TYPE
       @PUSHI LowWord
       @PUSHI HighWord @AND 0x7fff
       @CBREAK
    @CDEFAULT
       # Not a valid type fo ABS
       @POPNULL
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
       @CBREAK
    @ENDCASE
@JMP EFCReturn
########### LEFT

:EFC_LEFT_CODE
    # Pop length argument
    @POPI4 FlagVal HighWord Position TypeCode
    @IF_NEQ_AV INT_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF

    # Pop string argument
    @POPI4 FlagVal HighWord TempStr TypeCode
    @IF_NEQ_AV STRING_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF

    # Reject negative lengths
    @PUSHI Position
    @AND 0x8000
    @IF_NOTZERO
       @POPNULL
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ELSE
       @POPNULL
    @ENDIF

    # Alloc length = Position + 1
    @PUSHI Position
    @ADD 1
    @POPI LowWord        # reuse LowWord as AllocLen temporarily
    @PUSHI LowWord
    @IF_INRANGE_AB 1 254
       @POPNULL
       @Call(VV) HeapNewObject RunTimeHeap LowWord @IF_ULT_A 100 @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
       @POPI LowWord     # LowWord = new string ptr

       @Call(VVV) memcpy LowWord TempStr Position

       @PUSHI LowWord
       @ADDI Position
       @POPI HighWord    # temp address for terminator

       @Call(VAA) EmitByte HighWord 0 1

       @POPNULL @POPNULL
          
       @Call(VV) HeapDeleteObject RunTimeHeap TempStr @IF_NOTZERO @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
       @POPNULL

       @MA2V 0 HighWord
       @PUSH STRING_TYPE
       @PUSHI LowWord
       @PUSHI HighWord
    @ELSE
       @POPNULL
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF

@JMP EFCReturn


############ RIGHT$
:EFC_RIGHT_CODE
    # Pop length argument: Type, Low, High, Flag
    @POPI4 FlagVal HighWord LengthStr TypeCode
    @IF_NEQ_AV INT_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF

    # Pop string argument: Type, Low, High, Flag
    @POPI4 FlagVal HighWord TempStr TypeCode
    @IF_NEQ_AV STRING_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF

    # Preserve original source pointer for possible deletion.
    @MV2V TempStr OrigTempStr

    # Reject negative lengths.
    @PUSHI LengthStr
    @AND 0x8000
    @IF_NOTZERO
       @POPNULL
       @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
    @ELSE
       @POPNULL
    @ENDIF

    # Position = strlen(source)
    @Call(V) strlen TempStr
    @POPI Position

    # LengthStr = min(requested length, source length)
    @PUSHI LengthStr
    @IF_GT_V Position
       @MV2V Position LengthStr
    @ENDIF
    @POPNULL    

    # NewPosition = source length - copy length
    @PUSHI Position
    @SUBI LengthStr
    @POPI NewPosition

    # Allocate result: copy length + null
    @PUSHI LengthStr
    @ADD 1
    @POPI LowWord              # LowWord temporarily holds allocation size

    @PUSHI LowWord
    @IF_INRANGE_AB 1 255
       @POPNULL
    @ELSE
       @POPNULL
       @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
    @ENDIF

    @Call(VV) HeapNewObject RunTimeHeap LowWord
    @IF_ULT_A 100
       @Call(AA) BasicRaiseError ERR_MEMORY 0
    @ENDIF
    @POPI LowWord              # LowWord now holds destination pointer

    # TempStr = source + NewPosition
    @PUSHI TempStr
    @ADDI NewPosition
    @POPI TempStr

    # Copy LengthStr bytes.
    @Call(VVV) memcpy LowWord TempStr LengthStr

    # Null terminate at LowWord + LengthStr.
    @PUSHI LowWord
    @ADDI LengthStr
    @POPI HighWord             # HighWord temporarily holds null address
    @Call(VAA) EmitByte HighWord 0 1
    @POPNULL @POPNULL

    @Call(VV) HeapDeleteObject RunTimeHeap OrigTempStr
    @IF_NOTZERO
        @Call(AA) BasicRaiseError ERR_MEMORY 0
    @ENDIF
    @POPNULL
    # Return STRING_TYPE, result ptr, high=0, flag=temp heap
    @MA2V 0 HighWord
    @PUSH STRING_TYPE
    @PUSHI LowWord
    @PUSHI HighWord

@JMP EFCReturn
################# MID$
:EFC_MID_CODE
    # Pop length argument: Type, Low, High, Flag
    @POPI4 FlagVal HighWord LengthStr TypeCode
    @IF_NEQ_AV INT_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF
    # Pop Postion argument: Type, Low, High, Flag
    @POPI4 FlagVal HighWord Position TypeCode
    @IF_NEQ_AV INT_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF
    # Pop string argument: Type, Low, High, Flag
    @POPI4 FlagVal HighWord TempStr TypeCode
    @IF_NEQ_AV STRING_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF

    @MV2V TempStr OrigTempStr

    # Neigther postion or length can be negative.
    @PUSHI LengthStr
    @AND 0x8000
    @IF_NOTZERO
       @POPNULL
       @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
    @ELSE
       @POPNULL
    @ENDIF
    @PUSH Position
    @AND 0x8000
    @IF_NOTZERO
       @POPNULL
       @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
    @ELSE
       @POPNULL
    @ENDIF    
#
    # Now test if ranges makes sense.
    @Call(V) strlen TempStr
    @POPI HighWord                 # High Word will be input string length

    # First is Position larger than string length?
    @PUSHI Position
    @IF_GT_V HighWord
         @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
    @ENDIF
    # Next handle case if Postion+LengthStr > String_Length
    @ADDI LengthStr
    @IF_GT_V HighWord
        # Don't error just truncate LengthStr to real length
        @POPNULL
        @PUSHI HighWord
        @SUBI LengthStr
        @POPI LengthStr
    @ELSE
        @POPNULL
    @ENDIF
    #
    # Now Create new string LengthStr+1
    @PUSHI LengthStr
    @ADD 1
    @POPI LowWord              # LowWord temp hold size+null bytes
    @Call(VV) HeapNewObject RunTimeHeap LowWord
    @IF_ULT_A 100
       @Call(AA) BasicRaiseError ERR_MEMORY 0
    @ENDIF
    @POPI LowWord

    # TempStr = Source + Position
    @PUSHI TempStr
    @ADDI Position
    @SUB 1
    @POPI TempStr
    #
    # Copy LengthStr bytes
    @Call(VVV) memcpy LowWord TempStr LengthStr
    #
    # Null end byte
    @PUSHI LowWord
    @ADDI LengthStr
    @POPI HighWord           # Temp holds null address
    @Call(VAA) EmitByte HighWord 0 1
    @POPNULL @POPNULL
    @Call(VV) HeapDeleteObject RunTimeHeap OrigTempStr
    @IF_NOTZERO
        @Call(AA) BasicRaiseError ERR_MEMORY 0
    @ENDIF
    @POPNULL
    @MA2V 0 HighWord
    @PUSH STRING_TYPE
    @PUSHI LowWord
    @PUSHI HighWord
@JMP EFCReturn
########################### LEN
:EFC_LEN_CODE
    # Pop String argument: Type
    @POPI4 FlagVal HighWord LowWord TypeCode
    @IF_NEQ_AV STRING_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF
    @Call(V) strlen LowWord
    @POPI LowWord
    @MA2V 0 HighWord
    @PUSH INT_TYPE
    @PUSHI LowWord
    @PUSHI HighWord
@JMP EFCReturn
############################ VAL
:EFC_VAL_CODE
    # Pop String argument: Type
    @POPI4 FlagVal HighWord LowWord TypeCode
    @IF_NEQ_AV STRING_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF
    @MV2V LowWord TempStr
    @MV2V LowWord Position
    # Skip whitespace, the optional sign, and decimal digits. A point or
    # exponent marker selects floating point. Base prefixes stay with stoi32.
    @LOADBII Position @CALL IsWhiteSpace
    @WHILE_NOTZERO
       @POPNULL @INCI Position @LOADBII Position @CALL IsWhiteSpace
    @ENDWHILE
    @POPNULL
    @LOADBII Position
    @IF_EQ_A "+\0" @INCI Position @ENDIF
    @IF_EQ_A "-\0" @INCI Position @ENDIF
    @POPNULL
    @Call(V) ISNumeric Position
    @WHILE_NOTZERO
       @POPNULL @INCI Position @Call(V) ISNumeric Position
    @ENDWHILE
    @POPNULL
    @LOADBII Position @POPI Position
    @MA2V LONG_TYPE TypeCode
    @IF_EQ_AV ".\0" Position @MA2V FLOAT_TYPE TypeCode @ENDIF
    @IF_EQ_AV "E\0" Position @MA2V FLOAT_TYPE TypeCode @ENDIF
    @IF_EQ_AV "e\0" Position @MA2V FLOAT_TYPE TypeCode @ENDIF
    @MA2V 0 FlagVal
    @IF_EQ_AV FLOAT_TYPE TypeCode
       @Call(V) ParseFloatText TempStr
       @POPI3 FlagVal HighWord LowWord
    @ELSE
       @Call(V) stoi32 TempStr
       @POPI2 HighWord LowWord
    @ENDIF
    @Call(VV) HeapDeleteObject RunTimeHeap TempStr
    @IF_NOTZERO @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF @POPNULL
    @IF_NEQ_AV 0 FlagVal
       @Call(AA) BasicRaiseError ERR_SYNTAX 0
    @ENDIF
    @PUSHI TypeCode
    @PUSHI LowWord
    @PUSHI HighWord
@JMP EFCReturn
############################ CHR$
:EFC_CHR_CODE
    # Pop String argument: Type
    @POPI4 FlagVal HighWord LowWord TypeCode
    @IF_NEQ_AV INT_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF
    # Char is 2 character long string, ascii code + null
    @Call(VA) HeapNewObject RunTimeHeap 2 @IF_ULT_A 100 @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
    @POPI TempStr
    @PUSHI LowWord @AND 0xff # We only support 8 bit ascii, this will be equal to char and null
    @POPII TempStr
    @PUSH STRING_TYPE
    @PUSHI TempStr
    @PUSH 0    
@JMP EFCReturn
############################ STR$
:EFC_STR_CODE
    # Pop String argument: Type
    @POPI4 FlagVal HighWord LowWord TypeCode
    @IF_EQ_AV FLOAT_TYPE TypeCode
       @Call(VA) HeapNewObject RunTimeHeap 32 @IF_ULT_A 100 @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
       @POPI TempStr
       @PUSHI2 LowWord HighWord @PUSHI TempStr @PUSH 32 @CALL FP2S
       @IF_LT_A 0
          @POPNULL
          @Call(VV) HeapDeleteObject RunTimeHeap TempStr @POPNULL
          @Call(AA) BasicRaiseError ERR_OUT_RANGE 0
       @ENDIF
       @POPNULL
    @ELSE
       @IF_NEQ_AV INT_TYPE TypeCode
          @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
       @ENDIF
       @Call(VA) HeapNewObject RunTimeHeap 12 @IF_ULT_A 100 @Call(AA) BasicRaiseError ERR_MEMORY 0 @ENDIF
       @POPI TempStr
       # Sign-extend the BASIC INT for the 32-bit decimal formatter.
       @PUSHI TempStr
       @PUSHI LowWord
       @IF_LT_A 0
          @PUSH 0xffff
       @ELSE
          @PUSH 0
       @ENDIF
       @PUSH 10
       @CALL i32tos
    @ENDIF
    @PUSH STRING_TYPE
    @PUSHI TempStr
    @PUSH  0    
@JMP EFCReturn
############################# ASC
:EFC_ASC_CODE
    # Pop String argument: Type
    @POPI4 FlagVal HighWord LowWord TypeCode
    @IF_NEQ_AV STRING_TYPE TypeCode
       @Call(AA) BasicRaiseError ERR_TYPE_MISMATCH 0
    @ENDIF
    @PUSHII LowWord @AND 0xff
    @Call(VV) HeapDeleteObject RunTimeHeap LowWord
    @IF_NOTZERO  @Call(AA) BasicRaiseError ERR_MEMORY 0 @ELSE POPNULL @ENDIF
    @POPI LowWord
    @PUSH INT_TYPE
    @PUSHI LowWord
    @PUSH 0
@JMP EFCReturn
    
    

    
    


@ENDFUNCTION

