# Read Line with Simple Editing
! __LIB_READLINE_LOADED
M __LIB_READLINE_LOADED
L string.ld

G ReadLine
G ReadLineInitHistory
G ReadLineSaveHistory
G ReadLineLoadHistory
G DeleteChar
G ReadLineDebugInput
:ReadLineDebugInput 0
=DEFAULT 0
=ESCKEY 1
=BRACKETKEY 2
=ARROWRIGHT 3
=ARROWLEFT 4
=ARROWUP 5
=ARROWDOWN 6
=FRONT 7
=BACK 8
=DELETE 9
=EOLKEY 10
=FAILURE 999
:CRSTRING 13       # Carrage Return String
:MVRIGHT "\e[C\0"
:MVLEFT  "\e[D\0"
:CLEAREND "\e[K\0"

#
# ReadLine(StrBuffer, MaxChar,History)
#  History can be zero in which case there is no history
#  Calling function must make sure buffers are larger enough
#  If First byte of StrPtr is not null, used as a pre-loaded string.
#
@FUNCTION ReadLine
:ReadLine
@PUSHRETURN
@Locals
     @Local StrPtr
     @Local MaxChar
     @Local HistoryBuff
     @Local InsertPoint
     @Local InChar
     @Local KeyChar
     @Local Limit
     @Local State
     @Local CurLength
     

     @POPI3 HistoryBuff MaxChar StrPtr
     @MA2V 0 Limit
     @MA2V DEFAULT State

     @PUSHII StrPtr @AND 0xff
     @IF_ZERO
        @MA2V 1 InsertPoint
        @MA2V 0 CurLength
     @ELSE
        @Call(V) strlen StrPtr
        @POPI CurLength
        @MV2V CurLength InsertPoint
        @INCI InsertPoint
        @PRTSI StrPtr
     @ENDIF
      @IF_EQ_AV 0 ReadLineDebugInput
        @TTYRAW
        @TTYNOECHO
     @ENDIF
     @MA2V 0 InChar
     @WHILE_NEQ_AV "\n\0" InChar
                @IF_EQ_AV 0 ReadLineDebugInput
           @READC InChar
        @ELSE
           @PUSHII ReadLineDebugInput
           @AND 0xff
           @POPI InChar
           @IF_EQ_AV 0 InChar
              @MA2V 10 InChar
           @ELSE
              @INCI ReadLineDebugInput
           @ENDIF
        @ENDIF
        @IF_EQ_AV "\r\0" InChar   @MA2V "\n\0" InChar @ENDIF
        @PUSHI InChar
        @AND 0xff
        @POPI KeyChar
        @IF_NEQ_AV 0 KeyChar
           @IF_EQ_AV "\e\0" KeyChar
              @MA2V ESCKEY State
              @JMP WHILE_CONTINUE
           @ENDIF
           @IF_EQ_AV ESCKEY State
              @IF_EQ_AV "[\0" KeyChar
                  @MA2V BRACKETKEY State
                  @JMP WHILE_CONTINUE
              @ENDIF
              #
              # Handle Lone ESC
           @ENDIF
           @IF_EQ_AV BRACKETKEY State
               @PUSHI KeyChar
               @SWITCH
               @CASE "A\0"
                  @MA2V ARROWUP State
                  @CBREAK
               @CASE "B\0"
                  @MA2V ARROWDOWN State
                  @CBREAK
               @CASE "C\0"
                  @MA2V ARROWRIGHT State
                  @CBREAK
               @CASE "D\0"
                  @MA2V ARROWLEFT State
                  @CBREAK
               @CDEFAULT
                  # Unsupported Function Key
                  @CBREAK
               @ENDCASE
               @POPNULL
           @ENDIF
           # Now handle Ctrl keys that also act as arrow keys
           @IF_EQ_AV 2 KeyChar @MA2V ARROWLEFT State  @ENDIF   # Ctrl B Back
           @IF_EQ_AV 6 KeyChar   @MA2V ARROWRIGHT State  @ENDIF  # Ctrl F Forwared
           @IF_EQ_AV 14 KeyChar @MA2V ARROWDOWN State  @ENDIF   # Ctrl P UP
           @IF_EQ_AV 17 KeyChar @MA2V ARROWUP State  @ENDIF   # Ctrl F Down
           @IF_EQ_AV 1 KeyChar @MA2V FRONT State  @ENDIF   # Ctrl A Front Line
           @IF_EQ_AV 5 KeyChar @MA2V BACK State  @ENDIF   # Ctrl E End Line
           #
           @IF_EQ_AV 8 KeyChar @MA2V DELETE State  @ENDIF   # Ctrl H or BS key
           @IF_EQ_AV 10 KeyChar @MA2V EOLKEY State  @ENDIF   # Ctrl H or BS key
           @IF_EQ_AV 13 KeyChar @MA2V EOLKEY State  @ENDIF   # Ctrl H or BS key                      
           
           @IF_EQ_AV 127 KeyChar  @MA2V DELETE State  @ENDIF   # Delete key

           @IF_EQ_AV DEFAULT State
              @Call(VVVV) InsertChar KeyChar StrPtr InsertPoint MaxChar
              @IF_ZERO
                 @POPNULL
                 @INCI InsertPoint
                 @Call(V) strlen StrPtr
                 @POPI CurLength
                 @Call(VV) RedrawLine StrPtr InsertPoint
              @ELSE
                 @PRTLN "Back Cmd:"
                 @POPNULL
              @ENDIF
              
           @ELSE
              @PUSHI State
              @SWITCH
              @CASE ARROWRIGHT
                    @PUSHI CurLength
                 @ADD 1
                 @IF_GE_V InsertPoint
                    @INCI InsertPoint
                    @PRTS MVRIGHT
                 @ENDIF
                 @POPNULL
                 @CBREAK
              @CASE ARROWLEFT
                 @PUSHI InsertPoint
                 @IF_GT_A 1
                    @DECI InsertPoint
                    @PRTS MVLEFT
                 @ENDIF
                 @POPNULL
                 @CBREAK
               @CASE FRONT
                 @MA2V 1 InsertPoint
                 @PRTS CRSTRING
                 @CBREAK
               @CASE BACK
                 @MV2V CurLength InsertPoint
                 @INCI InsertPoint
                 @PRTS CRSTRING
                 @PRTSI StrPtr
                 @CBREAK               
               @CASE ARROWUP
                 #Use the History, later
                 @CBREAK
               @CASE ARROWDOWN
                 #Use the History, later
                 @CBREAK
               @CASE DELETE
                 @PUSHI InsertPoint
                 @IF_GT_A 1
                    @Call(VV) DeleteChar StrPtr InsertPoint
                    @Call(V) strlen StrPtr
                    @POPI CurLength
                    @DECI InsertPoint
                    @Call(VV) RedrawLine StrPtr InsertPoint                                        
                 @ENDIF
                 @POPNULL
                 @CBREAK
               @CDEFAULT
                 @CBREAK
               @ENDCASE            
               @POPNULL
               @MA2V DEFAULT State
           @ENDIF
        @ENDIF
     :WHILE_CONTINUE
     @ENDWHILE
          @IF_EQ_AV 0 ReadLineDebugInput
        @TTYRAWOFF
        @TTYECHO
     @ENDIF
     @MA2V 0 ReadLineDebugInput

@PUSHI Limit     
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION


# ====================================
# InsertChar(CharIn, StrPtr, InsertPoint, MaxChar)
     
@FUNCTION InsertChar
:InsertChar
@PUSHRETURN
@Locals
    @Local CharIn
    @Local StrPtr
    @Local InsertPoint
    @Local MaxChar
    @Local ReturnCode
    @Local Length
    @Local TempChar
    @Local Index
    @Local Jndex
    @Local MemMoveSrc
    @Local MemMoveDst
    @Local MemMoveLength


    @POPI4 MaxChar InsertPoint StrPtr CharIn

    @MA2V 0 ReturnCode   # Default return if nothing happens

    #
    @PUSHI MaxChar
    @IF_ULT_A 0
       @POPNULL
       @MA2V FAILURE ReturnCode
       @JMP InsertChar_EXIT
    @ENDIF
    @POPNULL
    #
    @PUSHI InsertPoint
    @IF_GE_V MaxChar
       @POPNULL
       @MA2V FAILURE ReturnCode
       @JMP InsertChar_EXIT
    @ENDIF
    @POPNULL
    #
    @Call(V) strlen StrPtr
    @POPI Length
    @IF_EQ_VV Length MaxChar
       @POPNULL
       @MA2V FAILURE ReturnCode
       @JMP InsertChar_EXIT
    @ENDIF
    #
    @PUSHI Length
    @ADD 2
    @IF_LE_V InsertPoint
       @POPNULL
       @MA2V FAILURE ReturnCode
       @JMP InsertChar_EXIT
    @ENDIF
    @POPNULL
    @PUSHI Length
    @ADD 2
    @IF_GE_V MaxChar
       @POPNULL
       @MA2V FAILURE ReturnCode
       @JMP InsertChar_EXIT
    @ENDIF
    @POPNULL    
    @PUSHI StrPtr
    @ADDI InsertPoint
    @POPI MemMoveDst

    @MV2V MemMoveDst MemMoveSrc
    @PUSHI MemMoveSrc
    @SUB 1
    @POPI MemMoveSrc

    @PUSHI Length
    @SUBI InsertPoint
    @ADD 2
    @POPI MemMoveLength

    @Call(VVV) memmove MemMoveDst MemMoveSrc MemMoveLength
    
    @PUSHI InsertPoint
    @ADDI StrPtr
    @SUB 1
    @POPI  InsertPoint
    @PUSHI CharIn
    @STOREBII InsertPoint
:InsertChar_EXIT
    @PUSHI ReturnCode
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ==============================
# DeleteChar(StrPtr InsertPoint)
# Delete Character before InsertPoint
# ==============================
@FUNCTION DeleteChar
:DeleteChar
@PUSHRETURN
@Locals
   @Local StrPtr
   @Local InsertPoint
   @Local CurLength
   @Local MemMoveDst
   @Local MemMoveSrc
   @Local MemMoveLength

   @POPI2 InsertPoint StrPtr

   @DECI InsertPoint

   @PUSHII StrPtr @AND 0xff
   @IF_ZERO
      @POPNULL
      @JMP DeleteChar_EXIT
   @ENDIF
   @POPNULL
   @PUSHI InsertPoint
   @IF_LT_A 1
      @POPNULL
      @JMP DeleteChar_EXIT
   @ENDIF
   @POPNULL


   @Call(V) strlen StrPtr
   @POPI CurLength

   @PUSHI CurLength
   @IF_LT_V InsertPoint
      @POPNULL
      @JMP DeleteChar_EXIT
   @ENDIF
   @POPNULL   

   @PUSHI StrPtr
   @ADDI InsertPoint
   @POPI MemMoveSrc

   @PUSHI MemMoveSrc
   @SUB 1
   @POPI MemMoveDst

   @PUSHI CurLength
   @SUBI InsertPoint
   @ADD 1
   @POPI MemMoveLength

   @Call(VVV) memmove MemMoveDst MemMoveSrc MemMoveLength
:DeleteChar_EXIT   
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ====================================
# RedrawLine(StrPtr, InsertPoint)
#
# InsertPoint is one-based.
# Redraw the string, clear any remaining characters,
# and restore the visual cursor to InsertPoint.
#
@FUNCTION RedrawLine
:RedrawLine
@PUSHRETURN
@Locals
    @Local StrPtr
    @Local InsertPoint
    @Local MoveCount

    @POPI2 InsertPoint StrPtr

    @PRTS CRSTRING
    @PRTSI StrPtr
    @PRTS CLEAREND

    @Call(V) strlen StrPtr
    @SUBI InsertPoint
    @ADD 1
    @POPI MoveCount

    @WHILE_NEQ_AV 0 MoveCount
        @PRTS MVLEFT
        @DECI MoveCount
    @ENDWHILE

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# History Header, offsets from top of history memory store.
=HIST_SIZE 0
=HIST_MAXLINES HIST_SIZE+2
=HIST_COUNT HIST_MAXLINES+2
=HIST_DATASTART HIST_COUNT+2
=HIST_DATAEND HIST_DATASTART+2
=HIST_FLAGS HIST_DATAEND+2
=HIST_INDEX HIST_FLAGS+2
=HIST_HEADERSIZE HIST_INDEX+2
#
# Record Refrence
=HIST_REC_SIZE 0
=HIST_REC_STR  2
#
# Flags
=HIST_DEFAULT 0
=HIST_NOOVERWRITE 1

# Return Status Codes
=HIST_SUCCESS 0
=HIST_FULL 1
=HIST_TOOLARGE 2
=HIST_BADINDEX 3

#====================================================
#Structure Helper Macros
#====================================================
# %1[%2] = %3   (%1 = StructurePtr, %2 = offset, %3 = value)
M FILL_AT_A @PUSH %3  @PUSHI %1 @ADD %2 @POPS
M FILL_AT_V @PUSHI %3 @PUSHI %1 @ADD %2 @POPS
M FILL_AT_S @PUSHI %1 @ADD %2 @POPS
M GET_FROM @PUSHI %1 @ADD %2 @PUSHS

# RLHistoryCount(HistPtr):Count
# Pushes the number of history entries onto the stack.
M RLHistoryCount     @GET_FROM %1 HIST_COUNT
M RLHistorySize      @GET_FROM %1 HIST_SIZE
M RLHistoryDataStart @GET_FROM %1 HIST_DATASTART
M RLHistoryDataEnd   @GET_FROM %1 HIST_DATAEND
M RLHistoryFlags     @GET_FROM %1 HIST_FLAGS
M RLHistorySetFlags  @FILL_AT_A %1 HIST_FLAGS %2

G HIST_SUCCESS G HIST_FULL G HIST_TOOLARGE G HIST_BADINDEX


# ====================================
# ReadLineInitHistory(MemPtr,HistMaxSize):HistPtr
# Output: HistPtr | 0
# Initilized History buffer with storage and meta data
# ====================================
@FUNCTION ReadLineInitHistory
:ReadLineInitHistory
@PUSHRETURN
@Locals
   @Local MemPtr
   @Local HistMaxSize

   @POPI2 HistMaxSize MemPtr

   @PUSHI HistMaxSize
   @IF_LE_A HIST_HEADERSIZE+80   # History needs a reasonable mininal size of 80 bytes + header, larger prefered.
      @POPNULL
      @PUSH 0      # zero if a fail return
   @ELSE
       @FILL_AT_V MemPtr HIST_SIZE HistMaxSize
       @FILL_AT_A MemPtr HIST_MAXLINES 0
       @FILL_AT_A MemPtr HIST_COUNT 0
       @FILL_AT_A MemPtr HIST_DATASTART 0       
       @PUSHI MemPtr @ADD HIST_HEADERSIZE
       @FILL_AT_S MemPtr HIST_DATAEND
       @FILL_AT_A MemPtr HIST_FLAGS 0
       @FILL_AT_A MemPtr HIST_INDEX 0
       @FILL_AT_A MemPtr HIST_HEADERSIZE 0
       @PUSHI MemPtr
    @ENDIF  
@EndLocals
@POPRETURN
@RET

# ====================================
# RLHistoryGet(HistPtr,Index):StrPtr
# Output: StrPtr | 0
# Return history entry by index, but also null if index is invalid
# ====================================
@FUNCTION RLHistoryGet
:RLHistoryGet
@PUSHRETURN
@Locals
   @Local HistPtr
   @Local Index
   @Local Walking
   @Local RecordPtr

   @POPI2 Index HistPtr

   @RLHistoryCount HistPtr
   @IF_UGT_V Index
      @POPNULL
      @RLHistoryDataStart HistPtr
      @POPI RecordPtr
      @ForIA2V Walking 0 Index
         @PUSHII RecordPtr
         @POPI RecordPtr
      @Next Walking
      @INC2I RecordPtr
      @PUSHI RecordPtr
   @ELSE
       @POPNULL
       @PUSH 0
   @ENDIF
@EndLocals
@POPRETURN
@RET

# ====================================
# RLHistoryAdd(HistPtr,StrPtr,Index)
# Output: History status code
#
# Index is zero based.
# Index == Count appends to logical list.
#
# New records are always allocated at DATAEND,
# regardless of their logical position.
# ====================================
@FUNCTION RLHistoryAdd
:RLHistoryAdd
@PUSHRETURN
@Locals
    @Local HistPtr
    @Local StrPtr
    @Local Index
    @Local NewLength
    @Local RecordSize
    @Local FreeSpace
    @Local ReturnCode
    @Local PrevEntry
    @Local NextEntry
    @Local NewEntry
    @Local NewStrPtr

    @POPI3 Index StrPtr HistPtr

    # --------------------------------
    # Validate insertion index.
    # Valid range is 0 through Count.
    # --------------------------------

    @RLHistoryCount HistPtr
    @IF_ULT_V Index
       @POPNULL
       @MA2V HIST_BADINDEX ReturnCode
       @JMP RLHistoryAdd_EXIT
    @ENDIF
    @POPNULL

    # --------------------------------
    # Calculate string and record size.
    # --------------------------------

    @Call(V) strlen StrPtr
    @ADD 1
    @POPI NewLength

    @PUSHI NewLength
    @ADD 2
    @POPI RecordSize

    # --------------------------------
    # Can this record ever fit?
    # --------------------------------

    @RLHistorySize HistPtr
    @SUB HIST_HEADERSIZE

    @IF_ULT_V RecordSize
       @POPNULL
       @MA2V HIST_TOOLARGE ReturnCode
       @JMP RLHistoryAdd_EXIT
    @ENDIF
    @POPNULL

    # --------------------------------
    # Calculate remaining free space.
    #
    # FreeSpace = Size - (DataEnd-HistPtr)
    # --------------------------------

    @RLHistoryDataEnd HistPtr
    @SUBI HistPtr
    @POPI FreeSpace

    @RLHistorySize HistPtr
    @SUBI FreeSpace
    @POPI FreeSpace

    @PUSHI FreeSpace
    @IF_ULT_V RecordSize
       @POPNULL
       @MA2V HIST_FULL ReturnCode
       @JMP RLHistoryAdd_EXIT
    @ENDIF
    @POPNULL

    # --------------------------------
    # Allocate new record at physical
    # end of history storage.
    # --------------------------------

    @RLHistoryDataEnd HistPtr
    @POPI NewEntry

    # --------------------------------
    # Determine previous and next
    # logical records.
    # --------------------------------

    @PUSHI Index
    @IF_ZERO
       @POPNULL

       # Inserting at head of list.
       # Includes insertion into empty list.

       @MA2V 0 PrevEntry
       @RLHistoryDataStart HistPtr
       @POPI NextEntry
    @ELSE
       @POPNULL

       # Find previous logical record.

       @DECI Index
       @Call(VV) RLHistoryGet HistPtr Index

       @IF_ZERO
          @POPNULL
          @MA2V HIST_BADINDEX ReturnCode
          @JMP RLHistoryAdd_EXIT
       @ENDIF

       # Convert string pointer to record pointer.

       @SUB 2
       @POPI PrevEntry

       # Save previous record's next pointer.

       @PUSHII PrevEntry
       @POPI NextEntry
    @ENDIF

    # --------------------------------
    # Initialize new record's link.
    # --------------------------------

    @PUSHI NextEntry
    @POPII NewEntry

    # --------------------------------
    # Copy string including NUL.
    # --------------------------------

    @PUSHI NewEntry
    @ADD 2
    @POPI NewStrPtr

    @Call(VVV) memmove NewStrPtr StrPtr NewLength

    # --------------------------------
    # Link new record into logical list.
    # --------------------------------

    @PUSHI PrevEntry
    @IF_ZERO
       @POPNULL

       # New record becomes head of list.

       @FILL_AT_V HistPtr HIST_DATASTART NewEntry
    @ELSE
       @POPNULL

       # Previous record points to new record.

       @PUSHI NewEntry
       @POPII PrevEntry
    @ENDIF

    # --------------------------------
    # Advance physical allocation pointer.
    # --------------------------------

    @RLHistoryDataEnd HistPtr
    @ADDI RecordSize
    @FILL_AT_S HistPtr HIST_DATAEND

    # --------------------------------
    # Increment record count.
    # --------------------------------

    @RLHistoryCount HistPtr
    @ADD 1
    @FILL_AT_S HistPtr HIST_COUNT

    @MA2V HIST_SUCCESS ReturnCode

:RLHistoryAdd_EXIT
    @PUSHI ReturnCode

@EndLocals
@POPRETURN
@RET

# ====================================
# RLHistoryAppend(HistPtr,StrPtr)
# Output: History status codes
# ====================================
@FUNCTION RLHistoryAppend
:RLHistoryAppend
@PUSHRETURN
@Locals
   @Local HistPtr
   @Local StrPtr
   @POPI2 StrPtr HistPtr

   @PUSHI HistPtr
   @RLHistoryCount HistPtr
   @ADD 1
   @CALL RLHistoryAdd
@EndLocals
@POPRETURN
@RET

# ====================================
# RLHistoryRemove(HistPtr,Index)
# Output: History status code
#
# Remove a logical history record and
# compact the physical history storage.
# ====================================
@FUNCTION RLHistoryRemove
:RLHistoryRemove
@PUSHRETURN
@Locals
    @Local HistPtr
    @Local Index
    @Local MoveSize
    @Local MoveSource
    @Local ReturnCode
    @Local ToDeleteStr
    @Local ToDeleteRec
    @Local ToDeleteLen
    @Local PrevRecord
    @Local WalkRecords
    @Local NextRecord

    @POPI2 Index HistPtr

    # --------------------------------
    # Locate record to delete.
    # Also validates Index.
    # --------------------------------

    @Call(VV) RLHistoryGet HistPtr Index
    @IF_ZERO
       @POPNULL
       @MA2V HIST_BADINDEX ReturnCode
       @JMP RLHistoryRemove_EXIT
    @ENDIF

    @DUP
    @POPI ToDeleteStr
    @SUB 2
    @POPI ToDeleteRec

    @Call(V) strlen ToDeleteStr
    @ADD 3
    @POPI ToDeleteLen

    # --------------------------------
    # Get successor of deleted record.
    # --------------------------------

    @PUSHII ToDeleteRec
    @POPI NextRecord

    # --------------------------------
    # Unlink record from logical list.
    # --------------------------------

    @PUSHI Index
    @IF_ZERO
       @POPNULL

       # Removing first logical record.

       @FILL_AT_V HistPtr HIST_DATASTART NextRecord
    @ELSE
       @POPNULL

       # Locate preceding logical record.

       @DECI Index
       @Call(VV) RLHistoryGet HistPtr Index
       @SUB 2
       @POPI PrevRecord

       # Bypass deleted record.

       @PUSHI NextRecord
       @POPII PrevRecord
    @ENDIF

    # --------------------------------
    # Walk entire remaining logical list.
    #
    # Adjust pointers targeting records
    # physically beyond deleted record.
    #
    # Continue traversal using ORIGINAL
    # addresses until compaction is done.
    # --------------------------------

    @RLHistoryDataStart HistPtr
    @POPI WalkRecords

    @PUSHI WalkRecords
    @WHILE_NOTZERO
       @POPNULL

       # Save original next pointer.

       @PUSHII WalkRecords
       @POPI NextRecord

       # Adjust link if target will move.

       @PUSHI NextRecord
       @IF_UGT_V ToDeleteRec
          @SUBI ToDeleteLen
          @POPII WalkRecords
       @ELSE
          @POPNULL
       @ENDIF

       # Continue using original pointer.

       @MV2V NextRecord WalkRecords
       @PUSHI WalkRecords
    @ENDWHILE
    @POPNULL

    # --------------------------------
    # Adjust head pointer if necessary.
    # --------------------------------

    @RLHistoryDataStart HistPtr
    @IF_UGT_V ToDeleteRec
       @SUBI ToDeleteLen
       @FILL_AT_S HistPtr HIST_DATASTART
    @ELSE
       @POPNULL
    @ENDIF

    # --------------------------------
    # Calculate compaction source.
    # --------------------------------

    @PUSHI ToDeleteRec
    @ADDI ToDeleteLen
    @POPI MoveSource

    # --------------------------------
    # Calculate number of bytes to move.
    # --------------------------------

    @RLHistoryDataEnd HistPtr
    @SUBI MoveSource
    @POPI MoveSize

    # --------------------------------
    # Compact physical storage.
    # Skip if deleting physical tail.
    # --------------------------------

    @PUSHI MoveSize
    @IF_NOTZERO
       @POPNULL
       @Call(VVV) memmove ToDeleteRec MoveSource MoveSize
    @ELSE
       @POPNULL
    @ENDIF

    # --------------------------------
    # Update allocation boundary.
    # --------------------------------

    @RLHistoryDataEnd HistPtr
    @SUBI ToDeleteLen
    @FILL_AT_S HistPtr HIST_DATAEND

    # --------------------------------
    # Decrement record count.
    # --------------------------------

    @RLHistoryCount HistPtr
    @SUB 1
    @FILL_AT_S HistPtr HIST_COUNT

    @MA2V HIST_SUCCESS ReturnCode

:RLHistoryRemove_EXIT
    @PUSHI ReturnCode

@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
