! __LIB_SCREEN_LOADED
M __LIB_SCREEN_LOADED 1
I common.mc
I screen.ref
# DEBUGSCREEN option:
# If defined, ANSI escape codes are replaced by "<ESC>["
# so debugging output shows literally instead of altering terminal.
#M DEBUGSCREEN

# -----------------------------
# Exported Symbols
# -----------------------------
# Screen management
G WinClear G WinResize G WinWidth G WinHeight G WinClearRect G WinEraseScrollback

# Cursor control
G WinCursor G WinHideCursor G WinShowCursor
G WinNorth G WinSouth G WinEast G WinWest

# Colors
G ColorReset G ColorFGSet G ColorBGSet

# Drawing
G WinPlot G WinBox

# Scrolling
G WinScrollRegion G WinResetScrollRegion
G WinScrollUp G WinScrollDown

# Text Effects
G WinUnderLineOn G WinUnderLineOff
G WinBoldOn G WinBoldOff

# Misc
G CISCODE

# -----------------------------
# Defaults
# -----------------------------
:WinWidth 80     # default until WinResize called
:WinHeight 24    # default until WinResize called

# CISCODE: start of ANSI escape sequences
:CISCODE
! DEBUGSCREEN
   $$27 "[" $$0
ENDBLOCK
? DEBUGSCREEN
   "<ESC>[" $$0
ENDBLOCK
? TAGGED_CALL_ABI
M WinSaveLeafReturn @POPI2 MacTmp1 MacTmp2
M WinRestoreLeafReturn @PUSHI2 MacTmp2 MacTmp1
ENDBLOCK
! TAGGED_CALL_ABI
M WinSaveLeafReturn @POPI MacTmp1
M WinRestoreLeafReturn @PUSHI MacTmp1
ENDBLOCK
# Keep the escape sequence with the code that prints it in segmented mode.
? DEBUGSCREEN
M WinCursorPrefix @PRT "<ESC>["
ENDBLOCK
! DEBUGSCREEN
M WinCursorPrefix @PRT "\e["
ENDBLOCK
# ----------------------------------------------------------------------
# Function: WinEraseScrollback
# Purpose: Clear any scroll back data out of buffer
# Inputs: (none)
# Outputs: (none)
# SideFX: Clear saved/scrollback lines
#-----------------------------------------------------------------------
@FUNCTION WinEraseScrollback
:WinEraseScrollback
@PRTS CISCODE @PRT "3J"
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function: WinClear
# Purpose : Reset terminal state and clear the screen.
# Inputs  : (none)
# Outputs : (none)
# SideFX  : Resets colors, moves cursor to (0,0), clears screen,
#           ensures cursor is visible.
# ----------------------------------------------------------------------
@FUNCTION WinClear
:WinClear
@PRTS CISCODE @PRT "0m"
@PRTS CISCODE @PRT "0;0H"
@PRTS CISCODE @PRT "2J"
@CALL WinShowCursor
@RET
@ENDFUNCTION
# ----------------------------------------------------------------------
# Function: WinCursor
# Purpose : Move cursor to (X, Y) on the screen.
# Inputs  : Stack → [X, Y] (X = column, Y = row)
# Outputs : (none)
# SideFX  : Emits ANSI cursor positioning code: CSI Y;XH
# ----------------------------------------------------------------------
@FUNCTION WinCursor
:WinCursor
@WinSaveLeafReturn
@WinCursorPrefix @PRTTOP @POPNULL
@PRT ";"
@PRTTOP @POPNULL
@PRT "H"
@WinRestoreLeafReturn
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function: WinHideCursor
# Purpose : Hide the cursor.
# Inputs  : (none)
# Outputs : (none)
# SideFX  : Emits ANSI CSI ?25l (cursor hidden)
# ----------------------------------------------------------------------
@FUNCTION WinHideCursor
:WinHideCursor
@PRTS CISCODE @PRT "?25l"
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function: WinShowCursor
# Purpose : Show the cursor.
# Inputs  : (none)
# Outputs : (none)
# SideFX  : Emits ANSI CSI ?25h (cursor visible)
# ----------------------------------------------------------------------
@FUNCTION WinShowCursor
:WinShowCursor
@PRTS CISCODE @PRT "?25h"
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function : WinPlot
# Purpose  : Draw a line between two points on the terminal, printing
#            the given string at each intermediate point.
# Inputs   : Stack → [X0, Y0, X1, Y1, StrPtr]
#            - X0, Y0 : starting coordinates
#            - X1, Y1 : ending coordinates
#            - StrPtr : pointer to string to print at each plotted point
# Outputs  : (none)
# SideFX   : 
#   - Uses WinCursor to move cursor at each step
#   - Emits StrPtr at every coordinate along the line
#   - Line drawing uses integer-only Bresenham algorithm
# Notes    :
#   - Handles all octants (any slope, any direction).
#   - Terminates when both X0=X1 and Y0=Y1 (end point reached).
#   - Uses local vars (DX, DY, SX, SY, ERR, E2, Direct) to track slope
#     and accumulated error.
#   - Main loop limited by hard cap (@PUSH 0x200 … @WHILE_NOTZERO)
#     to avoid infinite loops on degenerate cases.
# Algorithm basis:
#   DX = abs(X1-X0), DY = -abs(Y1-Y0)
#   ERR = DX + DY
#   while not at end:
#       plot(X0,Y0)
#       E2 = 2*ERR
#       if E2 >= DY: ERR += DY; X0 += SX
#       if E2 <= DX: ERR += DX; Y0 += SY
# ----------------------------------------------------------------------
@FUNCTION WinPlot
:WinPlot
@PUSHRETURN
@Locals
@Local StrPtr
@Local X0
@Local X1
@Local Y0
@Local Y1
@Local DX
@Local DY
@Local SX
@Local SY
@Local ERR
@Local E2
@Local Direct
@POPI StrPtr
@POPI Y1 @POPI X1 @POPI Y0 @POPI X0
#@PUSHI X0 @SHL @SHL @SHR @POPI X0
#@PUSHI X1 @SHL @SHL @SHR @POPI X1
@PUSHI X1 @SUBI X0 @POPI DX @ABSI DX @POPI DX

@PUSHI X0
@IF_LT_V X1
   @MA2V 1 SX
@ELSE
   @MA2V -1 SX
@ENDIF
@POPNULL
@PUSHI Y1 @SUBI Y0 @POPI DY @ABSI DY @COMP2 @POPI DY
@PUSHI Y0
@IF_LT_V Y1
   @MA2V 1 SY
@ELSE
   @MA2V -1 SY
@ENDIF
@POPNULL
@PUSHI DX @ADDI DY @POPI ERR
@PUSH 0x200  # Hard cap on iterations (0x200 = 512) prevents infinite loops
@WHILE_NOTZERO
   @PUSHI X0 @PUSHI Y0 @CALL WinCursor @PRTSI StrPtr
   @IF_EQ_VV X0 X1
      @IF_EQ_VV Y0 Y1
         @POPNULL @PUSH 0 @JMP WPEndLoop # Break
      @ENDIF
   @ENDIF

   @PUSHI ERR @SHL @POPI E2
   @PUSHI E2
   @IF_GE_V DY
      @POPNULL
      @IF_EQ_VV X0 X1
         @POPNULL @PUSH 0 @JMP WPEndLoop # Break
      @ENDIF
      @PUSHI ERR @ADDI DY @POPI ERR
      @PUSHI X0 @ADDI SX @POPI X0
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI E2
   @IF_LE_V DX
      @IF_EQ_VV Y0 Y1
         @POPNULL @PUSH 0 @JMP WPEndLoop # Break
      @ENDIF
      @PUSHI ERR @ADDI DX @POPI ERR
      @PUSHI Y0 @ADDI SY @POPI Y0
   @ENDIF
   @POPNULL
   @SUB 1
   :WPEndLoop
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function : WinResize
# Purpose  : Detect the current terminal window size (rows × columns).
# Inputs   : (none)
# Outputs  : Sets globals:
#              WinWidth  = detected column count (capped 5–80)
#              WinHeight = detected row count (capped 5–50)
# SideFX   :
#   - Uses ANSI “Device Status Report” (DSR, CSI 6n) to query cursor
#     position after moving to a far bottom-right coordinate.
#   - Requires TTY raw mode to read characters directly.
#   - Prompts user "<Hit Enter>" in DEBUGSCREEN mode.
# Notes    :
#   - Caps results to a safe maximum of 80×50 (minimum 5×5).
#   - Restores cursor with CSI "u".
#   - Uses TermInfoBuffer/TIBIndex to temporarily hold input chars.
#   - Skips normal logic in DEBUGSCREEN, returning dummy output.
# ----------------------------------------------------------------------

@FUNCTION WinResize
:WinResize
#
# Query the terminal for its current dimensions.
#
# Normally the terminal replies:
#
#     ESC [ <rows> ; <columns> R
#
# When debugging under a cooked terminal, enter:
#
#     E<Enter>
# or:
#     Q<Enter>
#
# That selects an emulated ANSI terminal with an 80x24 screen.
#
@PUSHRETURN
@Locals
    @Local TIBChar
    @Local CurVal
    @Local DebugKey
    @Local FakeScreen

    #
    # Do not enable raw mode here.
    #
    # During normal execution, the caller/event system may already have enabled
    # raw mode. During line-by-line debugging, leaving the terminal cooked permits
    # E<Enter> or Q<Enter> to be entered normally.
    #
    @TTYRAW

    @MA2V 0 DebugKey
    @MA2V 0 FakeScreen

    #
    # Save cursor, move beyond the largest supported screen, and request the
    # resulting cursor position.
    #
    @PRTS CISCODE
    @PRT  "s"

    @PRTS CISCODE
    @PRT  "999;999H"

    @PRTS CISCODE
    @PRT  "6n"

    #
    # Wait for either:
    #
    #   ESC       Beginning of a real terminal response
    #
    # or:
    #
    #   E<Enter>  Use the fake 80x24 ANSI screen
    #   Q<Enter>  Use the fake 80x24 ANSI screen
    #
    # DebugKey remembers E or Q until the terminating newline arrives.
    #
    @PUSH 1
    @WHILE_NOTZERO
        @POPNULL
        @READCNW TIBChar

        @PUSHI TIBChar
        @AND 0x00ff
        @SWITCH
        @CASE "\e\0"
           # ESC means most likely real ANSI terminal
           @POPNULL
           @MA2V 0 DebugKey
           @PUSH 0
           @CBREAK
        @CASE "E\0"
           # E is debug if followed by CR
           @POPNULL
           @MA2V 1 DebugKey
           @PUSH 1
           @CBREAK
        @CASE "e\0"
           # E is debug if followed by CR
           @POPNULL
           @MA2V 1 DebugKey
           @PUSH 1
           @CBREAK
        @CASE "\n\0"
           @POPNULL
           @IF_EQ_AV 1 DebugKey
              # Is debug so end look with LineFeed
              @MA2V 1 FakeScreen
              @PUSH 0
           @ELSE
              # Continue to look for valid pattern
              @PUSH 1
           @ENDIF
           @CBREAK
       @CDEFAULT
           @POPNULL
           @PUSH 1
           @CBREAK
       @ENDCASE
    @ENDWHILE
    @POPNULL
    #
    # Select either the debugger-friendly dimensions or parse the real response.
    #
    @PUSHI FakeScreen
    @IF_NOTZERO
        @POPNULL

        @MA2V 80 WinWidth
        @MA2V 24 WinHeight

        # Keep CISCODE as the real CSI prefix. Debug harnesses can render ESC[
        # as text externally without changing the terminal library global.

    @ELSE
        @POPNULL

        @MA2V 0 WinHeight
        @MA2V 0 WinWidth
        @MA2V 0 CurVal

        #
        # ESC has already been consumed. Ignore '[' and any unexpected characters,
        # accumulate the row value until ';', then accumulate the column value
        # until 'R'.
        #
        @PUSH 1
        @WHILE_NOTZERO
            @POPNULL
            @READC TIBChar

            @PUSHI TIBChar
            @AND 0x00ff

            @IF_INRANGE_AB "0\0" "9\0"
                @SUB "0\0"

                #
                # CurVal = CurVal * 10 + digit
                #
                @PUSHI CurVal
                @SHL
                @DUP
                @SHL
                @SHL
                @ADDS
                @ADDS
                @POPI CurVal

                @PUSH 1

            @ELSE
                @IF_EQ_A ";\0"
                    @POPNULL
                    @MV2V CurVal WinHeight
                    @MA2V 0 CurVal
                    @PUSH 1

                @ELSE
                    @IF_EQ_A "R\0"
                        @POPNULL
                        @MV2V CurVal WinWidth
                        @PUSH 0

                    @ELSE
                        @POPNULL
                        @PUSH 1
                    @ENDIF
                @ENDIF
            @ENDIF
        @ENDWHILE
        @POPNULL
    @ENDIF
    #
    # Restore the cursor. This is harmless in the fake-screen case and undoes the
    # save/move sequence sent before waiting for input.
    #
    @PRTS CISCODE
    @PRT  "u"

    #
    # Sanity limits supported by the window library.
    #
#    @PUSHI WinWidth
#    @IF_GT_A 80
#        @POPNULL
#        @PUSH 80
#    @ENDIF
#    @IF_LT_A 5
#        @POPNULL
#        @PUSH 5
#    @ENDIF
#    @POPI WinWidth

#    @PUSHI WinHeight
#    @IF_GT_A 50
#        @POPNULL
#        @PUSH 50
#    @ENDIF
#    @IF_LT_A 5
#        @POPNULL
#        @PUSH 5
#    @ENDIF
#    @POPI WinHeight
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION


#
# Terminal identification used by the debugger fallback.
#

:TermInfoBuffer "                                                      " $$0
:TIBIndex 0
#
# ----------------------------------------------------------------------
# Function : ColorBGSet
# Purpose  : Set terminal background color (8-bit ANSI palette).
# Inputs   : Stack → [ColorID]
#            - ColorID: integer (0–255) selects background color.
# Outputs  : (none)
# SideFX   : Emits CSI "48;5;<ColorID>m" sequence.
# Notes    :
#   - Uses "48;5;" selector = background, 256-color mode.
#   - Requires terminal that supports xterm-256color or compatible.
#   - See table of color IDs below.
# ----------------------------------------------------------------------
:ColorID 0
@FUNCTION ColorBGSet
:ColorBGSet
@PUSHRETURN
@POPI ColorID
@PRTS CISCODE  @PRT "48;5;" @PRTI ColorID @PRT "m"
@POPRETURN
@RET
@ENDFUNCTION
# ---------------------------------------------------------------------
#    ANSI Color 'table'
#  The “256-color” ANSI palette splits into ranges:
#
#  0–7: Standard colors
# 0=black, 1=red, 2=green, 3=yellow, 4=blue, 5=magenta, 6=cyan, 7=white
#
# 8–15: Bright versions of the above
#
# 16–231: 6×6×6 color cube (216 colors)
#
# Formula: 16 + 36*r + 6*g + b where r,g,b ∈ [0–5]
#
# Example: 196 = pure red (r=5,g=0,b=0), 46 = bright green (r=0,g=5,b=0)
# 
# 232–255: Grayscale ramp (24 levels, black→white)
# ----------------------------------------------------------------------
# Function : ColorFGSet
# Purpose  : Set terminal foreground (text) color (8-bit ANSI palette).
# Inputs   : Stack → [ColorID]
#            - ColorID: integer (0–255) selects foreground color.
# Outputs  : (none)
# SideFX   : Emits CSI "38;5;<ColorID>m" sequence.
# Notes    :
#   - Uses "38;5;" selector = foreground, 256-color mode.
#   - Same color ID mapping as background.
# ----------------------------------------------------------------------
@FUNCTION ColorFGSet
:ColorFGSet
@PUSHRETURN
@POPI ColorID
@PRTS CISCODE @PRT "38;5;" @PRTI ColorID @PRT "m"
@POPRETURN
@RET
@ENDFUNCTION
# ----------------------------------------------------------------------
# Function : ColorReset
# Purpose  : Reset all text attributes to default.
# Inputs   : (none)
# Outputs  : (none)
# SideFX   : Emits CSI "0m" (clears colors, bold, underline, etc.)
# ----------------------------------------------------------------------
@FUNCTION ColorReset
:ColorReset
@PRTS CISCODE @PRT "0m"
@RET
@ENDFUNCTION
########################### Direction
# ----------------------------------------------------------------------
# Function : WinNorth
# Purpose  : Move the cursor up (north) by N cells.
# Inputs   : Stack → [N]
#            - N = number of rows to move upward
# Outputs  : (none)
# SideFX   : Emits CSI <N>A
# Example  : PUSH 5 CALL WinNorth   ; move up 5 rows
# ----------------------------------------------------------------------
# Function WinNorth()
@FUNCTION WinNorth
:WinNorth
@WinSaveLeafReturn
@WinCursorPrefix
@PRTTOP @POPNULL
@PRT "A"
@WinRestoreLeafReturn
@RET
# --
@ENDFUNCTION
#--------------------------------------------------------------------
# Function : WinSouth
# Purpose  : Move the cursor down (south) by N cells.
# Inputs   : Stack → [N]
#            - N = number of rows to move downward
# Outputs  : (none)
# SideFX   : Emits CSI <N>B
# Example  : PUSH 2 CALL WinSouth   ; move down 2 rows
# ----------------------------------------------------------------------
# Function WinSouth()
@FUNCTION WinSouth
:WinSouth
@WinSaveLeafReturn
@WinCursorPrefix
@PRTTOP @POPNULL
@PRT "B"
@WinRestoreLeafReturn
@RET
# --
@ENDFUNCTION
#--------------------------------------------------------------------
# Function : WinEast
# Purpose  : Move the cursor right (east) by N cells.
# Inputs   : Stack → [N]
#            - N = number of columns to move right
# Outputs  : (none)
# SideFX   : Emits CSI <N>C
# Example  : PUSH 10 CALL WinEast   ; move right 10 columns
# ----------------------------------------------------------------------
# Function WinEast()
@FUNCTION WinEast
:WinEast
@WinSaveLeafReturn
@WinCursorPrefix
@PRTTOP @POPNULL
@PRT "C"
@WinRestoreLeafReturn
@RET
# --
@ENDFUNCTION
#--------------------------------------------------------------------
# Function : WinWest
# Purpose  : Move the cursor left (west) by N cells.
# Inputs   : Stack → [N]
#            - N = number of columns to move left
# Outputs  : (none)
# SideFX   : Emits CSI <N>D
# Example  : PUSH 3 CALL WinWest    ; move left 3 columns
# ----------------------------------------------------------------------
# Function WinWest()
@FUNCTION WinWest
:WinWest
@WinSaveLeafReturn
@WinCursorPrefix
@PRTTOP @POPNULL
@PRT "D"
@WinRestoreLeafReturn
@RET
# --
@ENDFUNCTION
#--------------------------------------------------------------------
# Function : WinScrollRegion
# Purpose  : Define a scrolling region within the screen.
# Inputs   : Stack → [TopRow, BottomRow]
#            - TopRow    : first row of region (1-based)
#            - BottomRow : last row of region
# Outputs  : (none)
# SideFX   :
#   - Emits CSI <TopRow>;<BottomRow>r
#   - Constrains subsequent scrolling/up/down to this region only.
#   - Moves cursor to column 1 of TopRow after setting region.
# Notes    :
#   - Useful for status bars, split windows, or animation zones.
#   - Reset with WinResetScrollRegion.
# Example  : PUSH 5 PUSH 20 CALL WinScrollRegion
#            (restricts scrollable area to rows 5–20)
# ----------------------------------------------------------------------
#######################################
# Function WinScrollRegion(TopRow,BottomRow)
@FUNCTION WinScrollRegion
:WinScrollRegion
@PUSHRETURN
@Locals
@Local TopRow
@Local BottomRot
#
# Setting region CISCODE toprow# ; bottomrow# r
   @POPI BottomRow
   @POPI TopRow
   #
   @PRTS CISCODE
   @PRTI TopRow
   @PRT ";"
   @PRTI BottomRow
   @PRT "r"
   @PUSHI TopRow @PUSH 1 @CALL WinCursor
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# Save for future use in scroll right / letf
:TopRow 0
:BottomRow 0

# ----------------------------------------------------------------------
# Function : WinScrollUp
# Purpose  : Scroll text upward within the current scroll region.
# Inputs   : Stack → [NumLines]
#            - NumLines : number of rows to scroll up
# Outputs  : (none)
# SideFX   : 
#   - Emits CSI <NumLines>S
#   - Lines scrolled off top are discarded.
#   - Blank lines inserted at bottom of region.
# Example  : PUSH 3 CALL WinScrollUp   ; scroll up 3 rows
# ----------------------------------------------------------------------
########################################
# Function: WinScrollUp(NumLines)
@FUNCTION WinScrollUp
:WinScrollUp
@PUSHRETURN
@Locals
@Local NumLines
    @POPI NumLines
    @PRTS CISCODE
    @PRTI NumLines
    @PRT "S"
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ----------------------------------------------------------------------
# Function : WinResetScrollRegion
# Purpose  : Restore full-screen scrolling region.
# Inputs   : (none)
# Outputs  : (none)
# SideFX   : Emits CSI r
# Notes    :
#   - Resets scroll region to entire screen.
#   - Must be called when done with partial scroll areas.
# Example  : CALL WinResetScrollRegion
# ----------------------------------------------------------------------
########################################
# Function: WinResetScrollRegion
@FUNCTION WinResetScrollRegion
:WinResetScrollRegion
   @PRTS CISCODE
   @PRT "r"
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function : WinScrollDown
# Purpose  : Scroll text downward within the current scroll region.
# Inputs   : Stack → [NumLines]
#            - NumLines : number of rows to scroll down
# Outputs  : (none)
# SideFX   :
#   - Emits CSI <NumLines>T
#   - Lines scrolled off bottom are discarded.
#   - Blank lines inserted at top of region.
# Example  : PUSH 2 CALL WinScrollDown ; scroll down 2 rows
# ----------------------------------------------------------------------
########################################
# WinScrollDown(N): Scroll down N lines in current scroll region
@FUNCTION WinScrollDown
:WinScrollDown
@PUSHRETURN
@Locals
@Local NumLines
   @POPI NumLines
   @PRTS CISCODE
   @PRTI NumLines
   @PRT "T"
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function : WinScrollRight
# Purpose  : Scroll text right within the current scroll region.
# Inputs   : Stack → [NunComlums]
#            - NumLines : number of Columns to scroll Right
# Outputs  : (none)
# SideFX   :
#   - Emits CSI <NumLines>P
#   - Lines scrolled off right side are discard
# Example  : PUSH 2 CALL WinScrollRight ; scroll Right 2 columns
# ----------------------------------------------------------------------
########################################
@FUNCTION WinScrollRight
:WinScrollRight
@PUSHRETURN
@Locals
@Local NumLines
@Local Index
   @POPI NumLines
   @ForIV2V Index TopRow BottomRow
      @PUSHI WinWidth
      @PUSHI Index
      @CALL WinCursor
      @PRTS CISCODE
      @PRTI NumLines
      @PRT "@"
   @Next Index
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ----------------------------------------------------------------------
# Function : WinScrollLeft
# Purpose  : Scroll text right within the current scroll region.
# Inputs   : Stack → [NunComlums]
#            - NumLines : number of Columns to scroll Left
# Outputs  : (none)
# SideFX   :
#   - Emits CSI <NumLines>P
#   - Lines scrolled off right side are discard
# Example  : PUSH 2 CALL WinScrollLeft ; scroll Left 2 columns
# ----------------------------------------------------------------------
########################################
@FUNCTION WinScrollRight
:WinScrollRight
@PUSHRETURN
@Locals
@Local NumLines
@Local Index
   @POPI NumLines
   @ForIV2V Index TopRow BottomRow
      @PUSH 1
      @PUSHI Index
      @CALL WinCursor
      @PRTS CISCODE
      @PRTI NumLines
      @PRT "P"
   @Next Index
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
# ----------------------------------------------------------------------
# Function : WinUnderLineOn
# Purpose  : Enable underlining for subsequent printed text.
# Inputs   : (none)
# Outputs  : (none)
# SideFX   :
#   - Emits CSI 4m
#   - All following text will appear underlined until disabled.
# Example  : CALL WinUnderLineOn ; begin underlined output
# ----------------------------------------------------------------------
@FUNCTION WinUnderLineOn
:WinUnderLineOn
   @PRTS CISCODE
   @PRT "4m"
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function : WinUnderLineOff
# Purpose  : Disable underlining previously enabled by WinUnderLineOn.
# Inputs   : (none)
# Outputs  : (none)
# SideFX   :
#   - Emits CSI 24m
#   - Stops underlining without resetting other attributes.
# Example  : CALL WinUnderLineOff ; end underlined output
# ----------------------------------------------------------------------
@FUNCTION WinUnderLineOff
:WinUnderLineOff
   @PRTS CISCODE
   @PRT "24m"
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function : WinBoldOn
# Purpose  : Enable bold or high-intensity text output.
# Inputs   : (none)
# Outputs  : (none)
# SideFX   :
#   - Emits CSI 1m
# Example  : CALL WinBoldOn
# ----------------------------------------------------------------------
@FUNCTION WinBoldOn
:WinBoldOn
   @PRTS CISCODE
   @PRT "1m"
@RET
@ENDFUNCTION

# ----------------------------------------------------------------------
# Function : WinBoldOff
# Purpose  : Disanable bold or high-intensity text output.
# Inputs   : (none)
# Outputs  : (none)
# SideFX   :
#   - Emits CSI 1m
# Example  : CALL WinBoldOn
# ----------------------------------------------------------------------
@FUNCTION WinBoldOff
:WinBoldOff
   @PRTS CISCODE
   @PRT "22m"
@RET
@ENDFUNCTION


# ----------------------------------------------------------------------
# Function : WinBox
# Purpose  : Draw an ASCII box on the screen.
# Inputs   : Stack → [X1, Y1, X2, Y2]
#            - X1, Y1 : top-left corner (col, row)
#            - X2, Y2 : bottom-right corner (col, row)
# Outputs  : (none)
# SideFX   :
#   - Prints characters directly on screen:
#       '-' for top/bottom edges
#       '|' for side edges
#       '+' for corners
#   - Uses WinCursor for positioning each character.
# Notes    :
#   - Coordinates are inclusive; box spans full rectangle.
#   - Works well if given coordinates just outside a WinScrollRegion,
#     creating a “frame” effect around the region.
# Example  :
#   PUSH 5 PUSH 3 PUSH 40 PUSH 10 CALL WinBox
#   (draws box from (5,3) to (40,10))
# ----------------------------------------------------------------------
#######################################
# WinBox(x1,y1,x2,y2)
# Draw in ANSI a 'box' on the screen.
G BOXFONT
:BOXFONT "-\0|\0+\0=\0!\0o\0 \0 \0 \0"
G BOXMODE
:BOXMODE 0        # Default line, 1=alt lines, 2=erase mode.
@FUNCTION WinBox
:WinBox
@PUSHRETURN
@Locals
@Local X1
@Local Y1
@Local X2
@Local Y2
@Local Index
@Local BoxChars
@Local HLine
@Local VLine
@Local Corner

@POPI Y2 @POPI X2 @POPI Y1 @POPI X1
@QuickMinI X1 X2
@QuickMinI Y1 Y2
@IF_EQ_AV 0 BOXMODE
   @MA2V BOXFONT BoxChars
@ELSE
   @PUSH BOXFONT @ADD 6
   @POPI BoxChars
@ENDIF
@PUSHI BoxChars @POPI HLine
@PUSHI BoxChars @ADD 2 @POPI VLine
@PUSHI BoxChars @ADD 4 @POPI Corner


@PUSHI X1 @PUSHI Y1 @CALL WinCursor
@ForIV2V Index X1 X2
  @PRTSI HLine
@Next Index
@PUSHI X1 @PUSHI Y2 @CALL WinCursor
@ForIV2V Index X1 X2
  @PRTSI HLine
@Next Index
@PUSHI X1 @PUSHI Y1 @CALL WinCursor
@ForIV2V Index Y1 Y2
   @PUSHI X1 @PUSHI Index @CALL WinCursor @PRTSI VLine
   @PUSHI X2 @PUSHI Index @CALL WinCursor @PRTSI VLine
@Next Index
@PUSHI X1 @PUSHI Y1 @CALL WinCursor @PRTSI Corner
@PUSHI X2 @PUSHI Y1 @CALL WinCursor @PRTSI Corner
@PUSHI X1 @PUSHI Y2 @CALL WinCursor @PRTSI Corner
@PUSHI X2 @PUSHI Y2 @CALL WinCursor @PRTSI Corner
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION


# ----------------------------------------------------------------------
################################################################
# WinClearRect(X1,Y1,X2,Y2)
#
# Clear an inclusive rectangular screen region by printing
# spaces. Coordinates are normalized before use.
################################################################
@FUNCTION WinClearRect
:WinClearRect
@PUSHRETURN
@Locals
    @Local X1
    @Local Y1
    @Local X2
    @Local Y2
    @Local X
    @Local Y

    @POPI4 Y2 X2 Y1 X1

    @QuickMinI X1 X2
    @QuickMinI Y1 Y2

    @MV2V Y1 Y

    @ForIV2V Y Y1 Y2
        @Call(VV) WinCursor X1 Y
        @ForIV2V X X1 X2
            @PRT " "
        @Next X
    @Next Y
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION




M SIZESINCECOMMENT screen.ld
@SIZESINCE
:ENDSCREEN
ENDBLOCK
