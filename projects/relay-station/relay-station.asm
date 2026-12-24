# Relay Station. Run from the repo root with:
# CPUPATH=lib:projects/relay-station python3 cpu.py -q projects/relay-station/relay-station.asm
I common.mc
L softstack.ld
L screen.ld
L heapmgr.ld
L event.ld
L random.ld

=StartingCharges 2
=WalkClearSides 1
=PulseClearSides 2

=PlayerGlyph 64
=IdleGlyph 114
=AlertGlyph 82
=GrassColor 150
=WaterColor 25

I relay_map.ld
I relay_features.ld
I relay_levels.ld

=FrameSize MapCells+MapHeight+MapHeight+1
=LineSize 256
=PromptRow MapHeight+6

:Frame . Frame+FrameSize
:CommandLine . CommandLine+LineSize

# Each entry is glyph, foreground, background. Styles is indexed by glyph.
:Palette
   $$FloorGlyph         $$65  $$GrassColor
   $$TreeGlyph          $$22  $$GrassColor
   $$BoulderGlyph       $$248 $$238
   $$WallGlyph          $$244 $$236
   $$IdleGlyph          $$88  $$GrassColor
   $$AlertGlyph         $$124 $$GrassColor
   $$PlayerGlyph        $$228 $$22
   $$PickupGlyph        $$54  $$GrassColor
   $$ExitGlyph          $$24  $$GrassColor
   $$WaterGlyph         $$250 $$WaterColor
   $$DoorGlyph          $$179 $$94
   $$OpenDoorGlyph      $$94  $$GrassColor
   $$BridgeGlyph        $$223 $$WaterColor
   $$FirstConsoleGlyph  $$54  $$GrassColor
   $$SecondConsoleGlyph $$54  $$GrassColor
   $$SwitchGlyph        $$94  $$GrassColor
   $$0
:Styles . Styles+256

:LevelNumber 1
:LevelTitle 0
:CampaignSeed 0
:HasWeapon 0
:Charges 0
:Turn 0
:Finished 0
:Aiming 0
:Direction 0
:Candidate 0
:Key 0
:Message 0
:CharacterMode 0
:LineCursor CommandLine
:EditCursor CommandLine
:EditingLine 0

:BadLevelMessage "Choose L1, L2, or L3.\0"
:CampaignMessage "All levels cleared. R replays, L selects, K quits.\0"

:ClearMessage "\0"
:BlockedMessage "The way is blocked.\0"
:PickupMessage "You picked up a pulse tool with two charges.\0"
:NoWeaponMessage "Find the pulse tool first.\0"
:EmptyMessage "The pulse tool is out of charges.\0"
:AimMessage "Choose a direction to fire, or C to cancel.\0"
:HitMessage "Robot disabled.\0"
:MissMessage "The pulse hit cover.\0"
:LostMessage "A robot caught you. Press R to retry or K to quit.\0"
:WonMessage "Relay reached. N continues, R replays, K quits.\0"

:Main .Entry Main
   @CALL WinClear
   @CALL InitStyles
   @GETTIME @XORS @POPI CampaignSeed
   @TTYRAW
:Restart
   @CALL ResetLevel
:Redraw
   @CALL DrawLevel
:ReadCommand
   @CALL PollLevelClock @CMP 0 @POPNULL
   @JMPNZ Redraw
   @CompareValue CharacterMode 0 @JMPNZ ReadKey
   @CompareValue EditingLine 0 @JMPNZ ReadKey
   @PUSHII LineCursor @AND 0xff @POPI Key
   @JMPNZ ConsumeLineKey
   @MA2V 1 EditingLine
   @MA2V 0 CommandLine
   @MA2V CommandLine EditCursor
   @CALL DrawLinePrompt
   @JMP ReadKey
:ConsumeLineKey
   @INCI LineCursor
   @JMP HandleKey
:ReadKey
   @READCNW Key
   @POLLSTATUS Key @CMP PollStatusNoInput @POPNULL
   @JMPZ ReadCommand
   @POLLSTATUS Key @CMP PollStatusData @POPNULL
   @JMPNZ Quit
   @CompareValue Key 3 @JMPZ Quit        # Ctrl+C
   @CompareValue Key 4 @JMPZ Quit        # Ctrl+D
   @CompareValue CharacterMode 0 @JMPZ EditLine
:HandleKey
   @CompareValue Key 27 @JMPZ CancelAim
   @PUSHI Key @OR 0x20 @POPI Key
   @CompareValue Key 107 @JMPZ Quit      # K
   @CompareValue Key 109 @JMPZ ToggleInput # M
   @CompareValue Key 114 @JMPZ Restart   # R
   @CompareValue Finished 0 @JMPNZ FinishedCommand
   @CompareValue Key 99 @JMPZ CancelAim # C
   @PUSHI Key @CALL DecodeDirection @POPI Direction
   @CompareValue Direction 0 @JMPNZ DirectionCommand
   @CompareValue Aiming 0 @JMPNZ ReadCommand
   @CompareValue Key 102 @JMPZ StartAim # F
   @CompareValue Key 46 @JMPZ WaitTurn  # .
   @JMP ReadCommand

:FinishedCommand
   @CompareValue Finished 2 @JMPNZ ReadCommand
   @CompareValue Key 110 @JMPNZ ReadCommand # N
   @CompareValue LevelNumber LevelCount @JMPZ ReadCommand
   @INCI LevelNumber
   @JMP Restart

:ToggleInput
   @PUSHI CharacterMode @XOR 1 @POPI CharacterMode
   @MA2V 0 EditingLine
   @MA2V 0 CommandLine
   @MA2V CommandLine LineCursor
   @JMP Redraw

:EditLine
   @CompareValue Key 13 @JMPZ SubmitLine
   @CompareValue Key 10 @JMPZ SubmitLine
   @CompareValue Key 8 @JMPZ EraseLineChar
   @CompareValue Key 127 @JMPZ EraseLineChar
   @CompareValue Key 21 @JMPZ ClearLineInput # Ctrl+U
   @CompareValue Key 32 @JMPN ReadCommand
   @CompareValue Key 127 @JMPN AppendLineChar
   @JMP ReadCommand
:AppendLineChar
   @CompareValue EditCursor CommandLine+LineSize-2 @JMPZ ReadCommand
   @PUSHI Key @STOREBII EditCursor
   @INCI EditCursor
   @PUSH 0 @STOREBII EditCursor
   @PRTCH Key
   @JMP ReadCommand
:EraseLineChar
   @CompareValue EditCursor CommandLine @JMPZ ReadCommand
   @DECI EditCursor
   @PUSH 0 @STOREBII EditCursor
   @PRT "\b \b"
   @JMP ReadCommand
:ClearLineInput
   @MA2V 0 CommandLine
   @MA2V CommandLine EditCursor
   @CALL DrawLinePrompt
   @JMP ReadCommand
:SubmitLine
   @MA2V 0 EditingLine
   @MA2V CommandLine LineCursor
   @PUSHI CommandLine @AND 0xff @OR 0x20 @CMP 108 @POPNULL # L
   @JMPNZ ReadCommand
   @CALL ParseLevel @CMP 0 @JMPZ BadLevel
   @POPI LevelNumber
   @JMP Restart
:BadLevel
   @POPNULL
   @MA2V BadLevelMessage Message
   @JMP Redraw

# ParseLevel() -> 1..LevelCount, or 0 for anything other than L plus 1-3 digits.
# Values above LevelCount cannot recover after any additional digit.
:ParseLevel
   @PUSHRETURN
   @Locals
   @Local Digit
   @Local Number
   @MA2V 0 Number
   @MA2V CommandLine+1 LineCursor
:LevelDigit
   @PUSHII LineCursor @AND 0xff @CMP 0
   @JMPZ LevelDigitsDone
   @SUB 48 @CMP 0 @JMPN InvalidLevelDigit
   @CMP 10 @JMPZ InvalidLevelDigit @JMPN AccumulateLevel
   @JMP InvalidLevelDigit
:AccumulateLevel
   @POPI Digit
   @CompareValue LineCursor CommandLine+4 @JMPZ InvalidLevel
   @PUSHI Number @SHL @DUP @SHL2 @ADDS @ADDI Digit @POPI Number
   @CompareValue Number LevelCount+1 @JMPN NextLevelDigit
   @JMP InvalidLevel
:NextLevelDigit
   @INCI LineCursor
   @JMP LevelDigit
:LevelDigitsDone
   @POPNULL
   @PUSHI Number
   @JMP EndLevelParse
:InvalidLevelDigit
   @POPNULL
:InvalidLevel
   @PUSH 0
:EndLevelParse
   @MA2V 0 CommandLine
   @MA2V CommandLine LineCursor
   @EndLocals
   @POPRETURN
   @RET

:DrawLinePrompt
   @PUSHRETURN
   @PUSH 1 @PUSH PromptRow @CALL WinCursor
   @PRT "Line mode (Enter submits)> "
   @PRTS CommandLine @PRT "\e[J"
   @POPRETURN
   @RET

:DirectionCommand
   @CompareValue Aiming 0 @JMPNZ Fire
   @PUSHI PlayerTile @PUSHI Direction @PUSH WalkClearSides @PUSH Walkable @CALL OpenStep
   @CMP 0 @POPI Candidate
   @JMPZ BlockedMove
   @PUSHI Candidate @CALL RobotAt @CMP 0 @POPNULL
   @JMPNZ WalkIntoRobot
   @MV2V Candidate PlayerTile
   @MA2V ClearMessage Message
   @CALL EnterTerrain
   @PUSHI PlayerTile @CMPI PickupTile @POPNULL @JMPNZ AdvanceTurn
   @CompareValue HasWeapon 0 @JMPNZ AdvanceTurn
   @MA2V 1 HasWeapon
   @MA2V StartingCharges Charges
   @MA2V PickupMessage Message
   @JMP AdvanceTurn

:BlockedMove
   @MA2V BlockedMessage Message
   @JMP Redraw
:WalkIntoRobot
   @INCI Turn
   @JMP Caught
:WaitTurn
   @MA2V ClearMessage Message
   @JMP AdvanceTurn

:CancelAim
   @CompareValue Aiming 0 @JMPZ ReadCommand
   @MA2V 0 Aiming
   @MA2V ClearMessage Message
   @JMP Redraw
:StartAim
   @CompareValue HasWeapon 0 @JMPZ NoWeapon
   @CompareValue Charges 0 @JMPZ EmptyWeapon
   @MA2V 1 Aiming
   @MA2V AimMessage Message
   @JMP Redraw
:NoWeapon
   @MA2V NoWeaponMessage Message
   @JMP Redraw
:EmptyWeapon
   @MA2V EmptyMessage Message
   @JMP Redraw
:Fire
   @MA2V 0 Aiming
   @DECI Charges
   @PUSHI PlayerTile @PUSHI Direction @CALL FirePulse
   @POPI Message

:AdvanceTurn
   @INCI Turn
   @CALL StepRobots @CMP 0 @POPNULL
   @JMPNZ Caught
   @CALL FinishGateClose
   @PUSHI PlayerTile @CMPI ExitTile @POPNULL @JMPNZ Redraw
   @MA2V 2 Finished
   @MA2V WonMessage Message
   @CompareValue LevelNumber LevelCount @JMPNZ Redraw
   @MA2V CampaignMessage Message
   @JMP Redraw
:Caught
   @MA2V 1 Finished
   @MA2V LostMessage Message
   @JMP Redraw
:Quit
   @CALL ColorReset
   @PRT "\r\n"
   @TTYRAWOFF
   @END

# Regenerate the same level from the campaign seed on every retry.
:ResetLevel
   @PUSHRETURN
   @MA2V 0 HasWeapon
   @MA2V 0 Charges
   @MA2V 0 Turn
   @MA2V 0 Finished
   @MA2V 0 Aiming
   @CALL ResetMapFeatures
   @PUSHI CampaignSeed @ADDI LevelNumber @CALL rndsetseed
   @CALL MapBegin
   @CALL BuildLevel
   @CALL StartLevelClock
   @POPRETURN
   @RET

# DecodeDirection(key) -> signed tile step, or 0 for other keys.
:DecodeDirection
   @SWP
   @CMP 119 @JMPZ DecodeNorth     # W
   @CMP 97  @JMPZ DecodeWest      # A
   @CMP 115 @JMPZ DecodeSouth     # S
   @CMP 100 @JMPZ DecodeEast      # D
   @CMP 113 @JMPZ DecodeNorthwest # Q
   @CMP 101 @JMPZ DecodeNortheast # E
   @CMP 122 @JMPZ DecodeSouthwest # Z
   @CMP 120 @JMPZ DecodeSoutheast # X
   @POPNULL @PUSH 0 @SWP @RET
:DecodeNorth
   @POPNULL @PUSH -32 @SWP @RET
:DecodeWest
   @POPNULL @PUSH -1 @SWP @RET
:DecodeSouth
   @POPNULL @PUSH MapWidth @SWP @RET
:DecodeEast
   @POPNULL @PUSH 1 @SWP @RET
:DecodeNorthwest
   @POPNULL @PUSH -33 @SWP @RET
:DecodeNortheast
   @POPNULL @PUSH -31 @SWP @RET
:DecodeSouthwest
   @POPNULL @PUSH 31 @SWP @RET
:DecodeSoutheast
   @POPNULL @PUSH 33 @SWP @RET

# OpenStep(tile, direction, clearSides, property) -> destination or 0.
# A diagonal also checks the specified number of adjoining tiles.
:OpenStep
   @PUSHRETURN
   @Locals
   @Local StepOrigin
   @Local StepTarget
   @Local ClearSidesNeeded
   @Local TileProperty
   @POPI TileProperty
   @POPI ClearSidesNeeded
   @SWP @DUP @POPI StepOrigin @ADDS @POPI StepTarget
   @PUSHI StepTarget @PUSHI TileProperty @CALL TileAllows @CMP 0 @POPNULL
   @JMPZ StepBlocked

   @PUSHI StepOrigin @XORI StepTarget
   @DUP @AND ColumnMask @POPNULL @JMPZ StepCardinal
   @AND RowMask @POPNULL @JMPZ StepOpen
   @PUSHI StepOrigin @AND RowMask
   @PUSHI StepTarget @AND ColumnMask @ORS
   @PUSHI TileProperty @CALL TileAllows
   @PUSHI StepTarget @AND RowMask
   @PUSHI StepOrigin @AND ColumnMask @ORS
   @PUSHI TileProperty @CALL TileAllows @ADDS @CMPI ClearSidesNeeded @POPNULL
   @JMPN StepBlocked
   @JMP StepOpen
:StepCardinal
   @POPNULL
:StepOpen
   @PUSHI StepTarget @JMP StepDone
:StepBlocked
   @PUSH 0
:StepDone
   @EndLocals
   @POPRETURN
   @RET

# RobotAt(tile) -> address of the matching position slot, or 0.
# Only walkable tiles are queried, so disabled robots at tile 0 are skipped.
:RobotAt
   @PUSHRETURN
   @Locals
   @Local SoughtTile
   @Local SoughtSlot
   @POPI SoughtTile
   @MA2V Robots SoughtSlot
:FindRobot
   @PUSHII SoughtSlot @CMPI SoughtTile @POPNULL
   @JMPZ FoundRobot
   @INC2I SoughtSlot
   @CompareValue SoughtSlot RobotsEnd @JMPNZ FindRobot
   @PUSH 0 @JMP RobotAtDone
:FoundRobot
   @PUSHI SoughtSlot
:RobotAtDone
   @EndLocals
   @POPRETURN
   @RET

# FirePulse(tile, direction) -> status message. Each ray ends at the first
# robot or opaque tile. Shooting happens before this turn's robot movement.
:FirePulse
   @PUSHRETURN
   @Locals
   @Local PulseStep
   @Local PulseTile
   @POPI PulseStep @POPI PulseTile
:PulseNext
   @PUSHI PulseTile @PUSHI PulseStep @PUSH PulseClearSides @PUSH Transparent @CALL OpenStep
   @CMP 0 @POPI PulseTile
   @JMPZ PulseMiss
   @PUSHI PulseTile @CALL RobotAt @CMP 0
   @JMPZ PulseContinue
   @PUSH 0 @SWP @POPS
   @PUSH HitMessage
   @JMP PulseDone
:PulseContinue
   @POPNULL
   @JMP PulseNext
:PulseMiss
   @PUSH MissMessage
:PulseDone
   @EndLocals
   @POPRETURN
   @RET

# CanSee(origin, target) -> 1 if the ray is clear.
# Error is proportional to the difference between times at which the ray
# crosses the next vertical and horizontal grid lines. At a corner crossing,
# terrain touching either edge blocks the ray.
:CanSee
   @PUSHRETURN
   @Locals
   @Local TargetTile
   @Local RayTile
   @Local RayXStep
   @Local RayYStep
   @Local TwiceDX
   @Local TwiceDY
   @Local RayError
   @POPI TargetTile @POPI RayTile

   @PUSHI TargetTile @AND ColumnMask
   @PUSHI RayTile @AND ColumnMask @SUBS
   @MA2V 1 RayXStep
   @CMP 0
   @IF_NEG
      @COMP2
      @MA2V -1 RayXStep
   @ENDIF
   @DUP @SHL @POPI TwiceDX
   @COMP2 @POPI RayError

   @PUSHI TargetTile @SHRN 5
   @PUSHI RayTile @SHRN 5 @SUBS
   @MA2V MapWidth RayYStep
   @CMP 0
   @IF_NEG
      @COMP2
      @MA2V -32 RayYStep
   @ENDIF
   @DUP @ADDI RayError @POPI RayError
   @SHL @POPI TwiceDY

:SightNext
   @PUSHI RayTile @CMPI TargetTile @POPNULL @JMPZ SightClear
   @CompareValue RayError 0 @JMPN SightX @JMPNZ SightY
   @PUSHI RayTile @ADDI RayXStep @PUSH Transparent @CALL TileAllows @CMP 0 @POPNULL
   @JMPZ SightBlocked
   @PUSHI RayTile @ADDI RayYStep @PUSH Transparent @CALL TileAllows @CMP 0 @POPNULL
   @JMPZ SightBlocked
   @PUSHI RayTile @ADDI RayYStep @POPI RayTile
   @PUSHI RayError @SUBI TwiceDX @POPI RayError
   @JMP SightX
:SightY
   @PUSHI RayTile @ADDI RayYStep @POPI RayTile
   @PUSHI RayError @SUBI TwiceDX @POPI RayError
   @JMP SightCheck
:SightX
   @PUSHI RayTile @ADDI RayXStep @POPI RayTile
   @PUSHI RayError @ADDI TwiceDY @POPI RayError
:SightCheck
   @PUSHI RayTile @PUSH Transparent @CALL TileAllows @CMP 0 @POPNULL
   @JMPNZ SightNext
:SightBlocked
   @PUSH 0 @JMP SightDone
:SightClear
   @PUSH 1
:SightDone
   @EndLocals
   @POPRETURN
   @RET

# StepRobots() -> 1 if the player was caught. Update in spawn order so a
# robot can follow through a tile vacated by an earlier robot this turn.
:StepRobots
   @PUSHRETURN
   @Locals
   @Local RobotSlot
   @Local OldRobotTile
   @MA2V Robots RobotSlot
:NextRobot
   @PUSHII RobotSlot @POPI OldRobotTile
   @CompareValue OldRobotTile 0 @JMPZ SkipRobot
   @PUSHI OldRobotTile @PUSHI PlayerTile @CALL CanSee @CMP 0 @POPNULL
   @JMPZ SkipRobot
   @PUSHI OldRobotTile @CALL ChaseStep
   @CMPI PlayerTile @POPII RobotSlot @JMPZ RobotsCaughtPlayer
:SkipRobot
   @INC2I RobotSlot
   @CompareValue RobotSlot RobotsEnd @JMPNZ NextRobot
   @PUSH 0 @JMP RobotsDone
:RobotsCaughtPlayer
   @PUSH 1
:RobotsDone
   @EndLocals
   @POPRETURN
   @RET

# ChaseStep(tile) -> new tile. Try the axis with farther to go first.
# If that step is blocked by terrain or another robot, try the other axis.
:ChaseStep
   @PUSHRETURN
   @Locals
   @Local FromTile
   @Local StepX
   @Local StepY
   @Local DistanceX
   @POPI FromTile

   @PUSHI PlayerTile @AND ColumnMask
   @PUSHI FromTile @AND ColumnMask @SUBS
   @MA2V 1 StepX
   @CMP 0 @JMPZ ChaseSameColumn @JMPN ChaseLeft
   @JMP SaveDistanceX
:ChaseSameColumn
   @MA2V 0 StepX @JMP SaveDistanceX
:ChaseLeft
   @MA2V -1 StepX @COMP2
:SaveDistanceX
   @POPI DistanceX

   @PUSHI PlayerTile @SHRN 5
   @PUSHI FromTile @SHRN 5 @SUBS
   @MA2V MapWidth StepY
   @CMP 0 @JMPZ ChaseSameRow @JMPN ChaseUp
   @JMP OrderSteps
:ChaseSameRow
   @MA2V 0 StepY @JMP OrderSteps
:ChaseUp
   @MA2V -32 StepY @COMP2
:OrderSteps
   @CMPI DistanceX @POPNULL
   @PUSHI StepY @PUSHI StepX
   @JMPN TryFirstStep @JMPZ TryFirstStep
   @SWP
:TryFirstStep
   @ADDI FromTile @CALL FreeRobotTile @CMP 0 @JMPNZ FirstStepWorks
   @POPNULL
   @ADDI FromTile @CALL FreeRobotTile @CMP 0 @JMPNZ ChaseDone
   @POPNULL @PUSHI FromTile @JMP ChaseDone
:FirstStepWorks
   @SWP @POPNULL
:ChaseDone
   @EndLocals
   @POPRETURN
   @RET

# FreeRobotTile(tile) -> tile if usable, 0 otherwise. The player's tile can
# be entered. A zero-distance step is rejected by RobotAt.
:FreeRobotTile
   @PUSHRETURN
   @DUP @PUSH Walkable @CALL TileAllows @CMP 0 @POPNULL
   @JMPZ OccupiedTile
   @DUP @CALL RobotAt @CMP 0 @POPNULL
   @JMPZ FreeTile
:OccupiedTile
   @POPNULL @PUSH 0
:FreeTile
   @POPRETURN
   @RET

# SetGlyph(tile, char) writes a byte into the printable frame. CR/LF takes
# two extra bytes per row even when raw input has disabled TTY output mapping.
:SetGlyph
   @PUSHRETURN
   @Locals
   @Local GlyphPointer
   @SWP @DUP @SHRN 5 @SHL @ADDS @ADD Frame @POPI GlyphPointer
   @STOREBII GlyphPointer
   @EndLocals
   @POPRETURN
   @RET

:DrawLevel
   @PUSHRETURN
   @Locals
   @Local DrawTile
   @Local DrawPointer
   @Local DrawSlot
   @Local DrawRobotTile
   @MA2V 0 DrawTile
   @MA2V Frame DrawPointer
:DrawTerrainByte
   @PUSHI DrawTile @ADD Terrain @PUSHS @STOREBII DrawPointer
   @INCI DrawPointer
   @INCI DrawTile
   @PUSHI DrawTile @AND ColumnMask @POPNULL
   @JMPNZ DrawTerrainByte
   @PUSH 13 @STOREBII DrawPointer
   @INCI DrawPointer
   @PUSH 10 @STOREBII DrawPointer
   @INCI DrawPointer
   @CompareValue DrawTile MapCells @JMPNZ DrawTerrainByte
   @PUSH 0 @STOREBII DrawPointer
   @CompareValue HasWeapon 0 @JMPZ DrawRobots
   @PUSH PickupTile @PUSH FloorGlyph @CALL SetGlyph

:DrawRobots
   @MA2V Robots DrawSlot
:DrawNextRobot
   @PUSHII DrawSlot @POPI DrawRobotTile
   @CompareValue DrawRobotTile 0 @JMPZ DrawSkipRobot
   @PUSHI DrawRobotTile @PUSHI PlayerTile @CALL CanSee @CMP 0 @POPNULL
   @PUSHI DrawRobotTile
   @JMPZ DrawIdleRobot
   @PUSH AlertGlyph @JMP DrawRobotGlyph
:DrawIdleRobot
   @PUSH IdleGlyph
:DrawRobotGlyph
   @CALL SetGlyph
:DrawSkipRobot
   @INC2I DrawSlot
   @CompareValue DrawSlot RobotsEnd @JMPNZ DrawNextRobot
   @PUSHI PlayerTile @PUSH PlayerGlyph @CALL SetGlyph

   @PUSH 1 @PUSH 1 @CALL WinCursor
   @PRTSI LevelTitle
   @PRT "   L" @PRTI LevelNumber @PRT "   Turn " @PRTI Turn
   @PRT "   Charges " @PRTI Charges
   @IF_NEQ_AV 0 GateRemaining
      @PRT "   Crossing " @PRTI GateRemaining @PRT "s"
   @ENDIF
   @PRT "\e[K\r\n"
   @CALL DrawColoredFrame
   @PRT "O boulders  T trees  r/R robots  ! tool  > relay  , water  + door  = bridge\r\n"
   @PRT "WASD/QEZX move   . wait   F+direction fire   C cancel\r\n"
   @PRT "M input mode   L1-L3 select (line mode)   R restart   K quit\r\n"
   @PRTSI Message @PRT "\e[K\r\n"
   @IF_NEQ_AV 0 CharacterMode
      @PRT "Character mode (keys act immediately)\e[J\r\n"
   @ELSE
      @IF_NEQ_AV 0 EditingLine
         @CALL DrawLinePrompt
      @ENDIF
   @ENDIF
   @EndLocals
   @POPRETURN
   @RET

# Convert the sparse glyph palette to an indexed style table once.
:InitStyles
   @PUSHRETURN
   @Locals
   @Local PaletteEntry
   @Local StyleDestination
   @MA2V Palette PaletteEntry
:NextPaletteEntry
   @PUSHII PaletteEntry @AND 0xff @CMP 0 @JMPZ StylesDone
   @SHL @ADD Styles @POPI StyleDestination
   @INCI PaletteEntry
   @PUSHII PaletteEntry @POPII StyleDestination
   @INC2I PaletteEntry
   @JMP NextPaletteEntry
:StylesDone
   @POPNULL
   @EndLocals
   @POPRETURN
   @RET

# Keep the frame as plain glyphs. Select colors only when the tile style
# changes, and reset before drawing the HUD text.
:DrawColoredFrame
   @PUSHRETURN
   @Locals
   @Local ColorCursor
   @Local ColorGlyph
   @Local CurrentStyle
   @Local NextStyle
   @MA2V Frame ColorCursor
   @MA2V -1 CurrentStyle
:NextColorGlyph
   @PUSHII ColorCursor @AND 0xff @CMP 0 @POPI ColorGlyph
   @JMPZ FrameColorsDone
   @CompareValue ColorGlyph 32 @JMPN EmitColorGlyph
   @PUSHI ColorGlyph @SHL @ADD Styles @PUSHS @CMPI CurrentStyle @POPI NextStyle
   @JMPZ EmitColorGlyph
   @MV2V NextStyle CurrentStyle
   @PUSHI NextStyle @AND 0xff @CALL ColorFGSet
   @PUSHI NextStyle @SHR8 @CALL ColorBGSet
:EmitColorGlyph
   @PRTCH ColorGlyph
   @INCI ColorCursor
   @JMP NextColorGlyph
:FrameColorsDone
   @CALL ColorReset
   @EndLocals
   @POPRETURN
   @RET
