L heapmgr.ld
L string.ld
L lmath.ld

# FuncCalc - line oriented function calculator prototype in EX716 assembly.
#
# Implemented first slice:
#   NAME=number
#   NAME="visible ascii text"
#   NAME=OTHERVAR
#   PRINT(NAME), PRINT("text"), PRINT(123)
#   QUIT / EXIT
#
# Parser extension labels are kept explicit so expression parsing, DEFUN blocks,
# WHILE blocks, string slices, and builtin dispatch can be attached without
# changing the variable table/runtime storage model.
#
# Callable function map:
# function():void "Program entry; initializes runtime and enters the REPL."
# FCInit():void "Creates the heap, soft stack, and initial variable table."
# FCReadLine():[lineptr] "Allocates and reads one input line from the console."
# FCFreeString(ptr):void "Deletes a heap string/object when ptr is non-zero."
# FCHandleLine(inptr):void "Dispatches one REPL line to commands or a statement list."
# FCCollectBraceBlock(bodyptr):void "Collects and executes a multiline {...} block."
# FCCompileStatementList(inptr):[listptr] "Builds linked statement objects from a semicolon list."
# FCCompileStatement(src,len):[stmtptr] "Creates one statement object from a source slice."
# FCExecStatementList(listptr):void "Executes linked statements until end or RETURN."
# FCExecStatement(stmtptr):void "Executes one compiled statement object."
# FCBreakStatement(argptr):void "Requests exit from one or more active WHILE loops."
# FCContinueStatement():void "Skips the remainder of the current WHILE body."
# FCFreeStatementList(listptr):void "Frees linked statement objects and owned text."
# FCStatementLinkedToList(stmtptr):[listptr] "Moves linked statement nodes into a pointer list."
# FCExecCodeList(listptr):void "Executes statement nodes stored in a pointer list."
# FCFreeCodeList(listptr):void "Frees a pointer list of statement nodes and owned text."
# FCFindStatementSep(ptr):[sepptr] "Finds a top-level semicolon outside strings/grouping."
# FCHelpStatement():void "Prints the built-in help text."
# FCMemStatement():void "Prints variable table and heap memory statistics."
# FCMemPrintFrameVars(label,frameptr):void "Prints variables stored in one frame table."
# FCMemPrintTableVars(label,tableptr):void "Prints active variable names and values from one table."
# FCMemPrintValue(valueptr):void "Prints a compact diagnostic rendering of a stored value."
# FCCleanStatement(argptr):void "Deletes all variables or one named variable."
# FCListStatement(argptr):void "Temporarily compiles LIST name=statements into a stored list."
# FCExecListStatement(argptr):void "Temporarily executes a stored statement list variable."
# FCAssignStatement(inptr,localonly):void "Parses NAME=expression and stores the result."
# FCPrintStatement(inptr):void "Evaluates and prints an expression."
# FCEvalExpr(exprptr):void "Evaluates an expression into EvalType/EvalI32/EvalStr."
# FCParseLogicalOr(inptr):[newptr] "Parses logical OR expressions."
# FCParseLogicalAnd(inptr):[newptr] "Parses logical AND expressions."
# FCParseComparison(inptr):[newptr] "Parses signed comparisons."
# FCParseExpr(inptr):[newptr] "Parses additive numeric or string-concatenation expressions."
# FCParseTerm(inptr):[newptr] "Parses multiplicative numeric expressions."
# FCParseUnary(inptr):[newptr] "Parses unary negation."
# FCParsePrimary(inptr):[newptr] "Parses literals, variables, grouping, and calls."
# FCScanNumberEnd(ptr):[endptr] "Returns the first byte after a decimal integer."
# FCScanNameEnd(ptr):[endptr] "Returns the first byte after a name/function token."
# FCEvalAtom(exprptr):void "Compatibility wrapper for primary expression parsing."
# FCEvalFunctionCall(exprptr):[matched] "Compatibility wrapper for call parsing."
# FCFindCloseParen(openptr):[closeptr] "Finds the matching close parenthesis."
# FCFindArgComma(ptr):[commaptr] "Finds a top-level comma in an argument list."
# FCParseArgList(argptr):[arg...,argcount] "Parses call args and pushes value records plus count."
# FCPushEvalArg():[type,low,high,flags] "Transfers current Eval state into one stack arg record."
# FCReleaseArg(type,low,high,flags):void "Frees one parsed arg record if it owns heap storage."
# FCDiscardArgs(count):void "Releases count parsed arg records from the stack."
# FCDispatchLazyFunction(name,argptr,closeptr):[matched] "Dispatches lazy calls such as IF and BLOCK before eager arg parsing."
# FCDispatchFunctionParsed(name):[matched] "Dispatches a parsed-argument function call."
# FCDispatchUserFunctionParsed(name):[matched] "Placeholder hook for parsed DEFUN calls."
# FCDispatchBuiltinParsed(name):[matched] "Dispatches parsed-argument builtins."
# FCBuiltinAbsParsed(argcount):void "Evaluates parsed ABS argument."
# FCBuiltinMinParsed(argcount):void "Evaluates parsed MIN over one or more numeric args."
# FCBuiltinLenParsed(argcount):void "Evaluates parsed LEN argument."
# FCBuiltinValParsed(argcount):void "Evaluates parsed VAL argument."
# FCBuiltinStrParsed(argcount):void "Evaluates parsed STR$ argument."
# FCBuiltinChrParsed(argcount):void "Creates a one-byte string from an integer character code."
# FCBuiltinSplitParsed(argcount):void "Evaluates parsed SPLIT arguments."
# FCBuiltinWriteParsed(argcount):void "Writes one string without a trailing newline."
# FCBuiltinInputParsed(argcount):void "Reads and returns one line of text, with an optional prompt."
# FCBuiltinInputIntParsed(argcount):void "Reads and returns one signed integer, with an optional prompt."
# FCBuiltinGetKeyParsed(argcount):void "Returns one key; an optional numeric flag controls waiting."
# FCBuiltinTTYRawParsed(argcount):void "Enables persistent raw, no-echo terminal input mode."
# FCBuiltinTTYCookedParsed(argcount):void "Restores cooked, echoing terminal input mode."
# FCBuiltinGfxInitParsed(argcount):void "Enables graphics and selects a back page."
# FCBuiltinGfxClearParsed(argcount):void "Clears the active draw page to a palette index."
# FCBuiltinPixelParsed(argcount):void "Draws one palette-indexed pixel."
# FCBuiltinLineParsed(argcount):void "Draws a line between two pixel coordinates."
# FCBuiltinRectParsed(argcount):void "Draws an outline rectangle."
# FCBuiltinPaletteParsed(argcount):void "Sets one RGB555+transparency palette entry."
# FCBuiltinGfxFlipParsed(argcount):void "Requests a VBlank page flip and waits for it."
# FCBuiltinSpriteDefParsed(argcount):void "Packs hex pixel text into an EXGC pattern slot."
# FCBuiltinSpriteSetParsed(argcount):void "Sets a fixed sprite slot and makes it visible."
# FCBuiltinSpriteMoveParsed(argcount):void "Moves a fixed EXGC sprite slot."
# FCBuiltinSpriteHideParsed(argcount):void "Hides a fixed EXGC sprite slot."
# FCBuiltinSpriteFrameParsed(argcount):void "Changes a sprite's pattern slot."
# FCBuiltinSpriteAttrParsed(argcount):void "Sets visibility, flips, and rotation."
# FCBuiltinSpriteSizeParsed(argcount):void "Selects global 8x8 or 16x16 pattern size."
# FCBuiltinSpriteMagnifyParsed(argcount):void "Selects global 1x or 2x magnification."
# FCGraphicsArgValid(type,low,high,max):[valid] "Validates a nonnegative graphics integer."
# FCGraphicsPixelRaw(x,y,color):void "Writes one packed framebuffer pixel; ES must be FC."
# FCGraphicsClearRaw(color):void "Fills the selected framebuffer page; ES must be FC."
# FCGraphicsLineRaw(x1,y1,x2,y2,color):void "Draws an inclusive Bresenham line; ES must be FC."
# FCBuiltinIfLazy(argptr,closeptr):void "Evaluates lazy IF(condition,true,false)."
# FCBuiltinBlockLazy(argptr,closeptr):void "Executes a current-frame semicolon statement block."
# FCBuiltinWhileLazy(argptr,closeptr):void "Repeats a statement block while its numeric test is true."
# FCBuiltinForLazy(argptr,closeptr):void "Runs inline initialize, test, and body sections."
# FCBuiltinSwitchLazy(argptr,closeptr):void "Executes the first case equal to a selector, else default."
# FCCompileInlineBlock(start,end):[listptr] "Compiles a FOR section, stripping optional braces."
# FCExecInlineBlock(start,end):void "Compiles and executes one bounded statement section."
# FCBuiltinCommentParsed(argcount):void "Parses and discards COMMENT metadata arguments."
# FCDispatchFunction(name,argptr):[matched] "Dispatches builtins, then user hook."
# FCDispatchUserFunction(name,argptr):[matched] "Placeholder hook for DEFUN lookup."
# FCDispatchBuiltin(name,argptr):[matched] "Dispatches supported built-in functions."
# FCBuiltinAbs(argptr):void "Evaluates ABS(number)."
# FCBuiltinMin(argptr):void "Evaluates MIN(number,number)."
# FCBuiltinLen(argptr):void "Evaluates LEN(string)."
# FCBuiltinVal(argptr):void "Evaluates VAL(string)."
# FCBuiltinStr(argptr):void "Evaluates STR$(number)."
# FCBuiltinSplit(argptr):void "Evaluates SPLIT(string,start,stop)."
# FCBuiltinComment(argptr):void "Compatibility no-op COMMENT function."
# FCStoreEval(slot):void "Stores the current Eval value into a variable slot."
# FCStorePointerValue(slot,type,payload):void "Stores a pointer payload value into a variable slot."
# FCFindOrAllocSlot(name):[slot] "Finds or allocates in current frame or globals."
# FCFindSlot(name):[slot] "Finds current-frame variable first, then global frame."
# FCFindSlotInTable(table,name):[slot] "Finds an active variable slot in one table."
# FCFindOrAllocSlotInTable(table,name):[slot] "Finds or allocates a slot in one table."
# FCAllocSlotInTable(table):[slot,table] "Allocates a slot in one table, growing as needed."
# FCSymTableGrow(table):[tableptr] "Doubles a heap-backed variable table."
# FCValueFromEval():[valueptr] "Creates a heap value object from current Eval state."
# FCLoadValue(valueptr):void "Loads a heap value object into current Eval state."
# FCDeleteValue(valueptr):void "Deletes a heap value object and owned nested storage."
# FCReleaseEvalString():void "Frees the current temporary Eval string if owned."
# FCSubStringDup(src,len):[dst] "Copies len bytes from src into a new heap string."
# FCStringDup(src):[dst] "Duplicates a null-terminated string into heap storage."
# FCListNew(capacity):[listptr] "Creates a heap list of pointer slots plus terminator."
# FCListAppend(listptr,itemptr):[listptr] "Appends one pointer, growing the list if needed."
# FCListFree(listptr):void "Frees a heap list object but not its pointed-to items."
# FCListFreeItems(listptr):void "Frees every pointed-to item, then the list object."
# FCStrEq(left,right):[equal] "Returns true only when two strings match exactly."
# FCDeleteAllSlots():void "Deletes all active variable names and values."
# FCDeleteSlot(slot):void "Deletes one slot and compacts the active slot list."
# FCValidName(name):[valid] "Checks FuncCalc variable/function name syntax."
# FCValidNameTailChar(ptr):[valid] "Checks one non-leading name character."
# FCSkipWhite(ptr):[ptr] "Skips spaces and tabs."
# FCTrimRight(str):void "Trims trailing spaces and tabs in place."
# FCClearVarTable(table):void "Clears all slots in a variable table."
# FCParseStatementList(inptr):[listptr] "Compatibility wrapper for statement-list compilation."
# FCParseExpression(exprptr):void "Compatibility wrapper for expression evaluation."
# FCDefineFunction(argptr):void "Collects and stores a multiline DEFUN body."
# FCListFuncStatement(argptr):void "Prints stored function statement text for debugging."
# FCCallFuncStatement(argptr):void "Temporarily calls a stored function with parsed args."
# FCDebugStatement(argptr):void "Turns temporary function debug tracing ON or OFF."
# FCParamListFromText(paramptr):[listptr] "Builds a list of parameter-name strings."
# FCBindArgsToParams(funcptr,argcount):[ok] "Binds parsed call args to stored parameter names."
# FCInvokeFunction(funcptr,argcount):[ok] "Invokes a stored function using parsed args and leaves return in Eval."
# FCExprCleanupAdd(ptr):void "Adds one heap string/object to the expression cleanup pool."
# FCReleaseExprCleanup():void "Frees expression-scoped temporary strings."
# FCSetEvalFromArg(type,low,high,flags):void "Copies one parsed argument record into Eval storage."
# FCFramePush():[frameptr] "Creates a new local frame and makes it current."
# FCFramePop():void "Destroys the current local frame and restores the previous one."
# FCFrameCurrentTable():[tableptr] "Returns the active local table or zero."
# FCListGet(listptr,index):[itemptr] "Returns one pointer from a list by index."
# FCFuncObjectNew(arity,bodylist):[funcptr] "Creates a function object payload."
# FCFuncObjectRetain(funcptr):void "Increments a function object reference count."
# FCFuncObjectRelease(funcptr):void "Decrements a function object reference count and frees at zero."
# FCFuncObjectFree(funcptr):void "Frees a function object and owned body list."
# FCFuncObjectList(funcptr):void "Prints a function object body list."

=FC_INITIAL_SLOTS 20
=FC_NAME_LEN 8
=FC_TABLE_TOTAL 0
=FC_TABLE_ACTIVE 2
=FC_TABLE_SLOTBYTES 4
=FC_TABLE_HEADER 6
=FC_SLOT_HASH1 0
=FC_SLOT_HASH2 2
=FC_SLOT_FLAGS 4
=FC_SLOT_TYPE 6
=FC_SLOT_NAMEPTR 8
=FC_SLOT_VALUEPTR 10
=FC_SLOT_SIZE 12
=FC_SLOT_EMPTY 0
=FC_SLOT_ACTIVE 1
=FC_SLOT_DELETED 2
=FC_TYPE_EMPTY 0
=FC_TYPE_I32 1
=FC_TYPE_STR 2
=FC_TYPE_LIST 3
=FC_TYPE_FUNC 4
=FC_VAL_TYPE 0
=FC_VAL_LOW 2
=FC_VAL_HIGH 4
=FC_VAL_SIZE 6
=FC_VAL_FLAG_BORROW 0x0100
=FC_LIST_COUNT 0
=FC_LIST_CAPACITY 2
=FC_LIST_ITEMS 4
=FC_LIST_MINCAP 4
=FC_FUNC_REFCOUNT 0
=FC_FUNC_ARITY 2
=FC_FUNC_PARAMS 4
=FC_FUNC_BODY 6
=FC_FUNC_SIZE 8
=FC_FRAME_PREV 0
=FC_FRAME_TABLE 2
=FC_FRAME_SIZE 4
=FC_ARG_VAL 0
=FC_ARG_HEAP 1
=FC_STMT_NEXT 0
=FC_STMT_TYPE 2
=FC_STMT_TEXTPTR 4
=FC_STMT_AUXPTR 6
=FC_STMT_SIZE 8
=FC_STMT_ASSIGN 1
=FC_STMT_PRINT 2
=FC_STMT_EXPR 3
=FC_STMT_RETURN 4
=FC_STMT_LOCAL 5
=FC_STMT_BREAK 6
=FC_STMT_CONTINUE 7

? FUNCCALC_CPU24
::MainHeapID 0
::LinePtr 0
::QuitFlag 0
::EqPtr 0
::NamePtr 0
::ValuePtr 0
::FoundSlot 0
::FreeSlot 0
::VarTablePtr 0
::GlobalFramePtr 0
::CurrentFramePtr 0
::ValueObjPtr 0
::EvalType 0
::EvalI32 $$$0
::LeftI32 $$$0
::EvalStr 0
::EvalStrObj 0
::EvalStrOwned 0
::EvalValueFlags 0
::FCExprCleanupList 0
::ExprOpPtr 0
::FCArgEndPtr 0
::FCReturnFlag 0
::FCDebugFlag 0
::FCLoopDepth 0
::FCBreakDepth 0
::FCContinueFlag 0
::FCKeyInput 0
::FCGraphicsReady 0
::FCGraphicsDrawPage 0
::FCGraphicsSavedES 0
# FuncCalc has local scopes with more than the common 20 scratch slots.
::Var21 0
::Var22 0
::Var23 0
::Var24 0
::PrintBuff "00000000000\0"
::FcPrompt "FC> \0"
::FcContPrompt "... \0"
::MsgIntro "FuncCalc assembly prototype. QUIT exits.\0"
::MsgErr "ERR\0"
::MsgOk "OK\0"
::KwQuit "QUIT\0"
::KwExit "EXIT\0"
::KwPrint "PRINT\0"
::KwMem "MEM\0"
::KwMemVar "MEMVAR\0"
::KwClean "CLEAN\0"
::KwHelp "HELP\0"
::KwList "LIST\0"
::KwExec "EXEC\0"
::KwDefun "DEFUN\0"
::KwEndDef "ENDDEF\0"
::KwListFunc "LISTFUNC\0"
::KwCallFunc "CALLFUNC\0"
::KwDebug "DEBUG\0"
::MemGlobalsLabel "Globals\0"
::MemLocalsLabel "Locals\0"
::KwOn "ON\0"
::KwOff "OFF\0"
::MetaCommentA "COMMENT(0)\0"
::MetaCommentB ")\0"
::SemiText 0x003b
::KwAbs "ABS\0"
::KwMin "MIN\0"
::KwLen "LEN\0"
::KwVal "VAL\0"
::KwStr "STR$\0"
::KwChr "CHR$\0"
::KwSplit "SPLIT\0"
::KwWrite "WRITE\0"
::KwInput "INPUT\0"
::KwInputInt "INPUTINT\0"
::KwGetKey "GETKEY\0"
::KwTTYRaw "TTYRAW\0"
::KwTTYCooked "TTYCOOKED\0"
::KwGfxInit "GFXINIT\0"
::KwGfxClear "GCLEAR\0"
::KwPixel "PIXEL\0"
::KwLine "LINE\0"
::KwRect "RECT\0"
::KwPalette "PALETTE\0"
::KwGfxFlip "GFXFLIP\0"
::KwSpriteSize "SPRITESIZE\0"
::KwSpriteDef "SPRITEDEF\0"
::KwSpriteSet "SPRITESET\0"
::KwSpriteMove "SPRITEMOVE\0"
::KwSpriteHide "SPRITEHIDE\0"
::KwSpriteFrame "SPRITEFRAME\0"
::KwSpriteAttr "SPRITEATTR\0"
::KwSpriteMagnify "SPRITEMAGNIFY\0"
::KwComment "COMMENT\0"
::KwIf "IF\0"
::KwBlock "BLOCK\0"
::KwWhile "WHILE\0"
::KwFor "FOR\0"
::KwSwitch "SWITCH\0"
::KwTrue "TRUE\0"
::KwFalse "FALSE\0"
::KwReturn "RETURN\0"
::KwLocal "LOCAL\0"
::KwBreak "BREAK\0"
::KwContinue "CONTINUE\0"
ENDBLOCK
! FUNCCALC_CPU24
:MainHeapID 0
:LinePtr 0
:QuitFlag 0
:EqPtr 0
:NamePtr 0
:ValuePtr 0
:FoundSlot 0
:FreeSlot 0
:VarTablePtr 0
:GlobalFramePtr 0
:CurrentFramePtr 0
:ValueObjPtr 0
:EvalType 0
:EvalI32 0  0
:LeftI32 0 0
:EvalStr 0
:EvalStrObj 0
:EvalStrOwned 0
:EvalValueFlags 0
:FCExprCleanupList 0
:ExprOpPtr 0
:FCArgEndPtr 0
:FCReturnFlag 0
:FCDebugFlag 0
:FCLoopDepth 0
:FCBreakDepth 0
:FCContinueFlag 0
:FCKeyInput 0
:FCGraphicsReady 0
:FCGraphicsDrawPage 0
:FCGraphicsSavedES 0
:Var21 0
:Var22 0
:Var23 0
:Var24 0
:PrintBuff "00000000000\0"
:FcPrompt "FC> \0"
:FcContPrompt "... \0"
:MsgIntro "FuncCalc assembly prototype. QUIT exits.\0"
:MsgErr "ERR\0"
:MsgOk "OK\0"
:KwQuit "QUIT\0"
:KwExit "EXIT\0"
:KwPrint "PRINT\0"
:KwMem "MEM\0"
:KwMemVar "MEMVAR\0"
:KwClean "CLEAN\0"
:KwHelp "HELP\0"
:KwList "LIST\0"
:KwExec "EXEC\0"
:KwDefun "DEFUN\0"
:KwEndDef "ENDDEF\0"
:KwListFunc "LISTFUNC\0"
:KwCallFunc "CALLFUNC\0"
:KwDebug "DEBUG\0"
:MemGlobalsLabel "Globals\0"
:MemLocalsLabel "Locals\0"
:KwOn "ON\0"
:KwOff "OFF\0"
:MetaCommentA "COMMENT(0)\0"
:MetaCommentB ")\0"
:SemiText 0x003b
:KwAbs "ABS\0"
:KwMin "MIN\0"
:KwLen "LEN\0"
:KwVal "VAL\0"
:KwStr "STR$\0"
:KwChr "CHR$\0"
:KwSplit "SPLIT\0"
:KwWrite "WRITE\0"
:KwInput "INPUT\0"
:KwInputInt "INPUTINT\0"
:KwGetKey "GETKEY\0"
:KwTTYRaw "TTYRAW\0"
:KwTTYCooked "TTYCOOKED\0"
:KwGfxInit "GFXINIT\0"
:KwGfxClear "GCLEAR\0"
:KwPixel "PIXEL\0"
:KwLine "LINE\0"
:KwRect "RECT\0"
:KwPalette "PALETTE\0"
:KwGfxFlip "GFXFLIP\0"
:KwSpriteSize "SPRITESIZE\0"
:KwSpriteDef "SPRITEDEF\0"
:KwSpriteSet "SPRITESET\0"
:KwSpriteMove "SPRITEMOVE\0"
:KwSpriteHide "SPRITEHIDE\0"
:KwSpriteFrame "SPRITEFRAME\0"
:KwSpriteAttr "SPRITEATTR\0"
:KwSpriteMagnify "SPRITEMAGNIFY\0"
:KwComment "COMMENT\0"
:KwIf "IF\0"
:KwBlock "BLOCK\0"
:KwWhile "WHILE\0"
:KwFor "FOR\0"
:KwSwitch "SWITCH\0"
:KwTrue "TRUE\0"
:KwFalse "FALSE\0"
:KwReturn "RETURN\0"
:KwLocal "LOCAL\0"
:KwBreak "BREAK\0"
:KwContinue "CONTINUE\0"
ENDBLOCK
# Keep FuncCalc's large runtime out of the CS0 autobank veneer area. The
# imported core libraries already occupy CS0 and application data uses DS1;
# start the application in CS2 to keep code and data in separate banks.
.CODE 2
:Main .ENTRY Main
@FC_TARGET_ENTER
@CALL FCInit
@PRTS MsgIntro @PRTNL
@MA2V 0  QuitFlag
@PUSHI QuitFlag
@WHILE_ZERO
   @POPNULL
   @PRTSTR FcPrompt
   @CALL FCReadLine
   @POPI LinePtr
   @PUSHI LinePtr
   @CALL FCHandleLine
   @PUSHI LinePtr
   @CALL FCFreeString
   @PUSHI QuitFlag
@ENDWHILE
@POPNULL
@PRTLN "Bye."
@FC_TARGET_EXIT
@END

:FCInit
@FC_TARGET_HEAP_INIT
@CALL HeapDefineMemory
@POPI MainHeapID
@PUSHI MainHeapID @PUSH 246
@CALL HeapNewObject @IF_ULT_A 100 @PRTLN "Heap vars failed" @END @ENDIF
@POPI VarTablePtr
@PUSH FC_INITIAL_SLOTS @PUSHI VarTablePtr @ADD FC_TABLE_TOTAL @POPS
@PUSH 0 @PUSHI VarTablePtr @ADD FC_TABLE_ACTIVE @POPS
@PUSH FC_SLOT_SIZE @PUSHI VarTablePtr @ADD FC_TABLE_SLOTBYTES @POPS
@Call(V) FCClearVarTable VarTablePtr
@Call(VA) HeapNewObject MainHeapID FC_FRAME_SIZE @POPI GlobalFramePtr
@PUSH 0 @PUSHI GlobalFramePtr @ADD FC_FRAME_PREV @POPS
@PUSHI VarTablePtr @PUSHI GlobalFramePtr @ADD FC_FRAME_TABLE @POPS
@RET

:FCReadLine
@PUSHRETURN
@Locals
   @Local NewLine
@PUSHI MainHeapID @PUSH 255
@CALL HeapNewObject @IF_ULT_A 100 @PRTLN "Heap line failed" @END @ENDIF
@POPI NewLine
@READSI NewLine
@PUSHI NewLine
@EndLocals
@POPRETURN
@RET

:FCFreeString
@PUSHRETURN
@Locals
   @Local ptr
@POPI ptr
@PUSHI ptr
@IF_NOTZERO
   @POPNULL
   @Call(VV) HeapDeleteObject MainHeapID ptr @POPNULL
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCHandleLine
@PUSHRETURN
@Locals
   @Local inptr
   @Local cmdcopy
   @Local stmtlist
   @Local closeptr
@POPI inptr
@Call(V) FCSkipWhite inptr @POPI inptr
@Call(V) FCStringDup inptr @POPI cmdcopy
@Call(V) strUpCase cmdcopy
@Call(V) FCTrimRight cmdcopy
@PUSHII inptr @AND 0xff
@IF_EQ_A "{\0"
   @POPNULL
   @Call(VA) strfndc inptr "}\0" @POPI closeptr
   @PUSHI closeptr
   @IF_ZERO
      @POPNULL
      @PUSHI inptr @ADD 1 @CALL FCCollectBraceBlock
      @JMP FCHandleDone
   @ENDIF
   @POPNULL
@ELSE
   @POPNULL
@ENDIF
@PUSHII cmdcopy @AND 0xff
@IF_EQ_A "Q\0"
   @POPNULL
   @PUSHI cmdcopy @ADD 1 @PUSHS @AND 0xff
   @IF_EQ_A "U\0"
      @POPNULL
      @PUSHI cmdcopy @ADD 2 @PUSHS @AND 0xff
      @IF_EQ_A "I\0"
         @POPNULL
         @PUSHI cmdcopy @ADD 3 @PUSHS @AND 0xff
         @IF_EQ_A "T\0"
            @POPNULL
            @PUSHI cmdcopy @ADD 4 @PUSHS @AND 0xff
            @IF_ZERO
               @POPNULL @MA2V 1 QuitFlag @JMP FCHandleDone
            @ENDIF
            @POPNULL
         @ELSE
            @POPNULL
         @ENDIF
      @ELSE
         @POPNULL
      @ENDIF
   @ELSE
      @POPNULL
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@PUSHII cmdcopy @AND 0xff
@IF_EQ_A "E\0"
   @POPNULL
   @PUSHI cmdcopy @ADD 1 @PUSHS @AND 0xff
   @IF_EQ_A "X\0"
      @POPNULL
      @PUSHI cmdcopy @ADD 2 @PUSHS @AND 0xff
      @IF_EQ_A "I\0"
         @POPNULL
         @PUSHI cmdcopy @ADD 3 @PUSHS @AND 0xff
         @IF_EQ_A "T\0"
            @POPNULL
            @PUSHI cmdcopy @ADD 4 @PUSHS @AND 0xff
            @IF_ZERO
               @POPNULL @MA2V 1 QuitFlag @JMP FCHandleDone
            @ENDIF
            @POPNULL
         @ELSE
            @POPNULL
         @ENDIF
      @ELSE
         @POPNULL
      @ENDIF
   @ELSE
      @POPNULL
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@Call(VA) strcmp cmdcopy KwHelp
@IF_ZERO
   @POPNULL @CALL FCHelpStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VA) FCStrEq cmdcopy KwMemVar
@IF_NOTZERO
   @POPNULL @CALL FCMemVarStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VA) FCStrEq cmdcopy KwMem
@IF_NOTZERO
   @POPNULL @CALL FCMemStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VAA) strncmp cmdcopy KwClean 5
@IF_ZERO
   @POPNULL @PUSHI inptr @ADD 5 @CALL FCCleanStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VAA) strncmp cmdcopy KwDefun 5
@IF_ZERO
   @POPNULL @PUSHI inptr @ADD 5 @CALL FCDefineFunction @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VAA) strncmp cmdcopy KwListFunc 8
@IF_ZERO
   @POPNULL @PUSHI inptr @ADD 8 @CALL FCListFuncStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VAA) strncmp cmdcopy KwCallFunc 8
@IF_ZERO
   @POPNULL @PUSHI inptr @ADD 8 @CALL FCCallFuncStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VAA) strncmp cmdcopy KwDebug 5
@IF_ZERO
   @POPNULL @PUSHI inptr @ADD 5 @CALL FCDebugStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VAA) strncmp cmdcopy KwList 4
@IF_ZERO
   @POPNULL @PUSHI inptr @ADD 4 @CALL FCListStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(VAA) strncmp cmdcopy KwExec 4
@IF_ZERO
   @POPNULL @PUSHI inptr @ADD 4 @CALL FCExecListStatement @JMP FCHandleDone
@ENDIF
@POPNULL
@Call(V) FCCompileStatementList inptr @POPI stmtlist
@MA2V 0 FCReturnFlag
@Call(V) FCExecStatementList stmtlist
@Call(V) FCFreeStatementList stmtlist
:FCHandleDone
@Call(V) FCFreeString cmdcopy
@EndLocals
@POPRETURN
@RET

:FCCollectBraceBlock
@PUSHRETURN
@Locals
   @Local bodyptr
   @Local body
   @Local lineptr
   @Local closeptr
   @Local piece
   @Local piecelen
   @Local done
   @Local stmtlist
@POPI bodyptr
@Call(VA) HeapNewObject MainHeapID 2048 @POPI body
@PUSH 0 @POPII body
@Call(VV) strcat body bodyptr
@Call(VA) strcat body SemiText
@MA2V 0 done
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @PRTSTR FcContPrompt
   @CALL FCReadLine @POPI lineptr
   @Call(VA) strfndc lineptr "}\0" @POPI closeptr
   @PUSHI closeptr
   @IF_NOTZERO
      @POPNULL
      @PUSHI closeptr @SUBI lineptr @POPI piecelen
      @Call(VV) FCSubStringDup lineptr piecelen @POPI piece
      @Call(VV) strcat body piece
      @Call(V) FCFreeString piece
      @MA2V 1 done
   @ELSE
      @POPNULL
      @Call(VV) strcat body lineptr
      @Call(VA) strcat body SemiText
   @ENDIF
   @Call(V) FCFreeString lineptr
   @PUSHI done
@ENDWHILE
@POPNULL
@Call(V) FCCompileStatementList body @POPI stmtlist
@MA2V 0 FCReturnFlag
@Call(V) FCExecStatementList stmtlist
@Call(V) FCFreeStatementList stmtlist
@Call(VV) HeapDeleteObject MainHeapID body @POPNULL
@EndLocals
@POPRETURN
@RET


:FCHelpStatement
@PRTLN "Commands:"
@PRTLN "  NAME=number|string|expr"
@PRTLN "  PRINT expr"
@PRTLN "  MEM"
@PRTLN "  MEMVAR"
@PRTLN "  CLEAN [name]"
@PRTLN "  LIST name=stmt[;stmt]"
@PRTLN "  EXEC name"
@PRTLN "  DEFUN name(args)"
@PRTLN "  LISTFUNC name"
@PRTLN "  CALLFUNC name(args)"
@PRTLN "  DEBUG ON|OFF"
@PRTLN "  ABS(expr), MIN(expr,expr)"
@PRTLN "  < <= > >= && || return 1 or 0"
@PRTLN "  IF(cond,true,false), BLOCK(stmt[;stmt]) or {stmt;stmt}"
@PRTLN "  WHILE(test,stmt[;stmt]), LOCAL name=expr"
@PRTLN "  FOR({init},test,{stmt[;stmt]})"
@PRTLN "  SWITCH(value,case,stmt[,case,stmt],default)"
@PRTLN "  BREAK[(depth)], CONTINUE"
@PRTLN "  LEN(str), VAL(str), STR$(int), CHR$(code)"
@PRTLN "  SPLIT(str,start,stop)"
@PRTLN "  WRITE(str)"
@PRTLN "  INPUT([prompt]), INPUTINT([prompt])"
@PRTLN "  GETKEY([wait])"
@PRTLN "  TTYRAW(), TTYCOOKED()"
@PRTLN "  GFXINIT(), GCLEAR(color), PIXEL(x,y,color)"
@PRTLN "  LINE(x1,y1,x2,y2,color), RECT(x,y,w,h,color)"
@PRTLN "  PALETTE(index,rgb555), GFXFLIP()"
@PRTLN "  SPRITESIZE(8|16), SPRITEDEF(pattern,hexPixels)"
@PRTLN "  SPRITESET(slot,pattern,x,y), SPRITEMOVE(slot,x,y)"
@PRTLN "  SPRITEHIDE(slot), SPRITEFRAME(slot,pattern), SPRITEATTR(slot,flags)"
@PRTLN "  SPRITEMAGNIFY(1|2)"
@PRTLN "  COMMENT(str[,args])"
@PRTLN "  HELP"
@PRTLN "  QUIT"
@RET

:FCMemStatement
@PRT "MEM TotalSlots: "
@PUSHI VarTablePtr @ADD FC_TABLE_TOTAL @PUSHS @PRTTOP @POPNULL @PRTNL
@PRT "MEM ActiveSlots: "
@PUSHI VarTablePtr @ADD FC_TABLE_ACTIVE @PUSHS @PRTTOP @POPNULL @PRTNL
@PRT "MEM HeapAvailable: "
@Call(V) HeapAvailable MainHeapID @PRTTOP @POPNULL @PRTNL
@Call(AV) FCMemPrintFrameVars MemGlobalsLabel GlobalFramePtr
@PUSHI CurrentFramePtr
@IF_NOTZERO
   @POPNULL @Call(AV) FCMemPrintFrameVars MemLocalsLabel CurrentFramePtr
@ELSE
   @POPNULL @PRTLN "Locals: <none>"
@ENDIF
@Call(V) HeapListMap MainHeapID
@RET

:FCMemVarStatement
@Call(AV) FCMemPrintFrameVars MemGlobalsLabel GlobalFramePtr
@PUSHI CurrentFramePtr
@IF_NOTZERO
   @POPNULL @Call(AV) FCMemPrintFrameVars MemLocalsLabel CurrentFramePtr
@ELSE
   @POPNULL @PRTLN "Locals: <none>"
@ENDIF
@RET

:FCMemPrintFrameVars
@PUSHRETURN
@Locals
   @Local labelptr
   @Local frameptr
   @Local tableptr
@POPI frameptr
@POPI labelptr
@PUSHI frameptr
@IF_NOTZERO
   @POPNULL
   @PUSHI frameptr @ADD FC_FRAME_TABLE @PUSHS @POPI tableptr
   @Call(VV) FCMemPrintTableVars labelptr tableptr
@ELSE
   @POPNULL
   @PRTSI labelptr @PRTLN ": <none>"
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCMemPrintTableVars
@PUSHRETURN
@Locals
   @Local labelptr
   @Local tableptr
   @Local active
   @Local idx
   @Local slot
   @Local nameptr
   @Local valptr
@POPI tableptr
@POPI labelptr
@PRTSI labelptr @PRT " ActiveSlots: "
@PUSHI tableptr @ADD FC_TABLE_ACTIVE @PUSHS @PRTTOP @POPNULL @PRTNL
@PUSHI tableptr @ADD FC_TABLE_ACTIVE @PUSHS @POPI active
@PUSHI tableptr @ADD FC_TABLE_HEADER @POPI slot
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V active
   @POPNULL
   @PUSHI slot @ADD FC_SLOT_NAMEPTR @PUSHS @POPI nameptr
   @PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI valptr
   @PRT "  " @PRTSI nameptr @PRT " = "
   @Call(V) FCMemPrintValue valptr
   @PRTNL
   @PUSHI slot @ADD FC_SLOT_SIZE @POPI slot
   @INCI idx
   @PUSHI idx
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET

:FCMemPrintValue
@PUSHRETURN
@Locals
   @Local valptr
   @Local typev
   @Local low
   @Local high
   @Local payload
   @Local flags
@POPI valptr
@PUSHI valptr
@IF_ZERO
   @POPNULL @PRT "<null>"
   @JMP FCMemPrintValueDone
@ENDIF
@POPNULL
@PUSHII valptr @AND 0xff @POPI typev
@PUSHI typev
@SWITCH
   @CASE FC_TYPE_I32
      @POPNULL
      @PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI low
      @PUSHI valptr @ADD FC_VAL_HIGH @PUSHS @POPI high
      @Call(AVVA) i32tos PrintBuff low high 10
      @PRTS PrintBuff
      @CBREAK
   @CASE FC_TYPE_STR
      @POPNULL
      @PUSHII valptr @AND 0xff00 @POPI flags
      @PUSHI flags
      @IF_EQ_A FC_VAL_FLAG_BORROW
         @POPNULL
         @PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI payload
      @ELSE
         @POPNULL
         @PUSHI valptr @ADD 2 @POPI payload
      @ENDIF
      @PRTSI payload
      @CBREAK
   @CASE FC_TYPE_FUNC
      @POPNULL @PRT "<FUNC>" @CBREAK
   @CASE FC_TYPE_LIST
      @POPNULL @PRT "<LIST>" @CBREAK
   @CDEFAULT
      @POPNULL @PRT "<EMPTY>" @CBREAK
@ENDCASE
:FCMemPrintValueDone
@EndLocals
@POPRETURN
@RET

:FCCleanStatement
@PUSHRETURN
@Locals
   @Local argptr
   @Local slot
@POPI argptr
@Call(V) FCSkipWhite argptr @POPI argptr
@PUSHII argptr @AND 0xff
@IF_ZERO
   @POPNULL
   @CALL FCDeleteAllSlots
   @PRTLN "OK cleaned all"
   @JMP FCCleanDone
@ENDIF
@POPNULL
@Call(V) FCTrimRight argptr
@Call(V) FCFindSlot argptr @POPI slot
@PUSHI slot
@IF_ZERO
   @POPNULL
   @PRTLN "ERR no such variable"
@ELSE
   @POPNULL
   @Call(V) FCDeleteSlot slot
   @PRTLN "OK cleaned variable"
@ENDIF
:FCCleanDone
@EndLocals
@POPRETURN
@RET

:FCListStatement
@PUSHRETURN
@Locals
   @Local argptr
   @Local slot
   @Local linked
   @Local listptr
@POPI argptr
@Call(V) FCSkipWhite argptr @POPI argptr
@Call(VA) strfndc argptr "=\0" @POPI EqPtr
@PUSHI EqPtr
@IF_ZERO
   @POPNULL @PRTLN "ERR LIST expected name=statements"
   @JMP FCListStmtDone
@ENDIF
@POPNULL
@PUSHII EqPtr @AND 0xff00 @PUSHI EqPtr @POPS
@MV2V argptr NamePtr
@Call(V) FCTrimRight NamePtr
@Call(V) FCValidName NamePtr
@IF_ZERO
   @POPNULL @PRTLN "ERR bad name"
   @JMP FCListStmtDone
@ENDIF
@POPNULL
@Call(V) FCFindOrAllocSlot NamePtr @POPI slot
@PUSHI slot
@IF_ZERO
   @POPNULL @PRTLN "ERR variable table full"
   @JMP FCListStmtDone
@ENDIF
@POPNULL
@PUSHI EqPtr @ADD 1 @CALL FCSkipWhite @POPI argptr
@Call(V) FCCompileStatementList argptr @POPI linked
@Call(V) FCStatementLinkedToList linked @POPI listptr
@Call(VAV) FCStorePointerValue slot FC_TYPE_LIST listptr
@PRTS MsgOk @PRTNL
:FCListStmtDone
@EndLocals
@POPRETURN
@RET

:FCExecListStatement
@PUSHRETURN
@Locals
   @Local argptr
   @Local slot
   @Local valptr
   @Local typev
   @Local listptr
@POPI argptr
@Call(V) FCSkipWhite argptr @POPI argptr
@Call(V) FCTrimRight argptr
@Call(V) FCFindSlot argptr @POPI slot
@PUSHI slot
@IF_ZERO
   @POPNULL @PRTLN "ERR no such list"
   @JMP FCExecListDone
@ENDIF
@POPNULL
@PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI valptr
@PUSHII valptr @AND 0xff @POPI typev
@PUSHI typev
@IF_EQ_A FC_TYPE_LIST
   @POPNULL
   @PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI listptr
   @MA2V 0 FCReturnFlag
   @Call(V) FCExecCodeList listptr
@ELSE
   @POPNULL @PRTLN "ERR variable is not a list"
@ENDIF
:FCExecListDone
@EndLocals
@POPRETURN
@RET

:FCDefineFunction
@PUSHRETURN
@Locals
   @Local argptr
   @Local nameend
   @Local paren
   @Local endparen
   @Local param
   @Local arity
   @Local paramlist
   @Local lineptr
   @Local linecopy
   @Local body
   @Local lineno
   @Local done
   @Local linked
   @Local bodylist
   @Local funcptr
   @Local slot
@POPI argptr
@Call(V) FCSkipWhite argptr @POPI argptr
@Call(VA) strfndc argptr "(\0" @POPI paren
@PUSHI paren
@IF_ZERO
   @POPNULL @PRTLN "ERR DEFUN expected name(args)"
   @JMP FCDefineDone
@ENDIF
@POPNULL
@PUSHII paren @AND 0xff00 @PUSHI paren @POPS
@MV2V argptr NamePtr
@Call(V) FCTrimRight NamePtr
@Call(V) FCValidName NamePtr
@IF_ZERO
   @POPNULL @PRTLN "ERR bad name"
   @JMP FCDefineDone
@ENDIF
@POPNULL
@PUSHI paren @ADD 1 @POPI param
@Call(VA) strfndc param ")\0" @POPI endparen
@PUSHI endparen
@IF_ZERO
   @POPNULL @PRTLN "ERR DEFUN expected )"
   @JMP FCDefineDone
@ENDIF
@POPNULL
@PUSHII endparen @AND 0xff00 @PUSHI endparen @POPS
@Call(V) FCParamListFromText param @POPI paramlist
@PUSHI paramlist @ADD FC_LIST_COUNT @PUSHS @POPI arity
@Call(VA) HeapNewObject MainHeapID 2048 @POPI body
@PUSH 0 @POPII body
@MA2V 1 lineno
@MA2V 0 done
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @PRTSTR FcContPrompt
   @CALL FCReadLine @POPI lineptr
   @Call(V) FCStringDup lineptr @POPI linecopy
   @Call(V) strUpCase linecopy
   @Call(V) FCTrimRight linecopy
   @Call(VA) strcmp linecopy KwEndDef
   @IF_ZERO
      @POPNULL
      @MA2V 1 done
   @ELSE
      @POPNULL
      @Call(VA) strcat body MetaCommentA
      @Call(VA) strcat body SemiText
      @Call(VV) strcat body lineptr
      @Call(VA) strcat body SemiText
      @INCI lineno
   @ENDIF
   @Call(V) FCFreeString linecopy
   @Call(V) FCFreeString lineptr
   @PUSHI done
@ENDWHILE
@POPNULL
@Call(V) FCCompileStatementList body @POPI linked
@Call(V) FCStatementLinkedToList linked @POPI bodylist
@Call(VVV) FCFuncObjectNew arity paramlist bodylist @POPI funcptr
@Call(V) FCFindOrAllocSlot NamePtr @POPI slot
@PUSHI slot
@IF_ZERO
   @POPNULL
   @Call(V) FCFuncObjectFree funcptr
   @PRTLN "ERR variable table full"
@ELSE
   @POPNULL
   @Call(VAV) FCStorePointerValue slot FC_TYPE_FUNC funcptr
   @PRTS MsgOk @PRTNL
@ENDIF
@Call(V) FCFreeString body
:FCDefineDone
@EndLocals
@POPRETURN
@RET

:FCListFuncStatement
@PUSHRETURN
@Locals
   @Local argptr
   @Local slot
   @Local valptr
   @Local typev
   @Local funcptr
@POPI argptr
@Call(V) FCSkipWhite argptr @POPI argptr
@Call(V) FCTrimRight argptr
@Call(V) FCFindSlot argptr @POPI slot
@PUSHI slot
@IF_ZERO
   @POPNULL @PRTLN "ERR no such function"
   @JMP FCListFuncDone
@ENDIF
@POPNULL
@PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI valptr
@PUSHII valptr @AND 0xff @POPI typev
@PUSHI typev
@IF_EQ_A FC_TYPE_FUNC
   @POPNULL
   @PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI funcptr
   @Call(V) FCFuncObjectList funcptr
@ELSE
   @POPNULL @PRTLN "ERR variable is not a function"
@ENDIF
:FCListFuncDone
@EndLocals
@POPRETURN
@RET


:FCDebugStatement
@PUSHRETURN
@Locals
   @Local argptr
@POPI argptr
@Call(V) FCSkipWhite argptr @POPI argptr
@Call(V) FCStringDup argptr @POPI argptr
@Call(V) strUpCase argptr
@Call(V) FCTrimRight argptr
@Call(VA) strcmp argptr KwOn
@IF_ZERO
   @POPNULL
   @MA2V 1 FCDebugFlag
   @PRTLN "OK debug on"
   @JMP FCDebugDone
@ENDIF
@POPNULL
@Call(VA) strcmp argptr KwOff
@IF_ZERO
   @POPNULL
   @MA2V 0 FCDebugFlag
   @PRTLN "OK debug off"
@ELSE
   @POPNULL
   @PRTLN "ERR DEBUG expects ON or OFF"
@ENDIF
:FCDebugDone
@Call(V) FCFreeString argptr
@EndLocals
@POPRETURN
@RET

:FCCallFuncStatement
@PUSHRETURN
@Locals
   @Local argptr
   @Local paren
   @Local endparen
   @Local slot
   @Local valptr
   @Local typev
   @Local funcptr
   @Local argcount
   @Local ok
@POPI argptr
@Call(V) FCSkipWhite argptr @POPI argptr
@Call(VA) strfndc argptr "(\0" @POPI paren
@PUSHI paren
@IF_ZERO
   @POPNULL @PRTLN "ERR CALLFUNC expected name(args)"
   @JMP FCCallFuncDone
@ENDIF
@POPNULL
@PUSHII paren @AND 0xff00 @PUSHI paren @POPS
@MV2V argptr NamePtr
@Call(V) FCTrimRight NamePtr
@PUSHI paren @ADD 1 @POPI argptr
@Call(VA) strfndc argptr ")\0" @POPI endparen
@PUSHI endparen
@IF_ZERO
   @POPNULL @PRTLN "ERR CALLFUNC expected )"
   @JMP FCCallFuncDone
@ENDIF
@POPNULL
@Call(V) FCFindSlot NamePtr @POPI slot
@PUSHI slot
@IF_ZERO
   @POPNULL @PRTLN "ERR no such function"
   @JMP FCCallFuncDone
@ENDIF
@POPNULL
@PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI valptr
@PUSHII valptr @AND 0xff @POPI typev
@PUSHI typev
@IF_NEQ_A FC_TYPE_FUNC
   @POPNULL @PRTLN "ERR variable is not a function"
   @JMP FCCallFuncDone
@ENDIF
@POPNULL
@PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI funcptr
@Call(V) FCParseArgList argptr
@POPI argcount
@Call(VV) FCInvokeFunction funcptr argcount @POPI ok
@PUSHI ok
@IF_NOTZERO
   @POPNULL
   @PUSHI EvalType
   @IF_EQ_A FC_TYPE_I32
      @POPNULL
      @Call(AVVA) i32tos PrintBuff EvalI32 EvalI32+2 10
      @PRTS PrintBuff @PRTNL
   @ELSE
      @POPNULL
      @PUSHI EvalType
      @IF_EQ_A FC_TYPE_STR
         @POPNULL
         @PRTSI EvalStr @PRTNL
         @CALL FCReleaseEvalString
      @ELSE
         @POPNULL
      @ENDIF
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@CALL FCReleaseExprCleanup
:FCCallFuncDone
@EndLocals
@POPRETURN
@RET


:FCAssignStatement
@PUSHRETURN
@Locals
   @Local inptr
   @Local localonly
   @Local TargetSlot
   @Local tableptr
   @Local assignname
   @Local namelen
@POPI localonly
@POPI inptr
@MA2V 0 assignname
@Call(VA) strfndc inptr "=\0" @POPI EqPtr
@PUSHI EqPtr
@IF_ZERO
   @POPNULL @PRTLN "ERR expected assignment or PRINT"
   @JMP FCAssignDone
@ENDIF
@POPNULL
@PUSHI EqPtr @SUBI inptr @POPI namelen
@Call(VV) FCSubStringDup inptr namelen @POPI assignname
@MV2V assignname NamePtr
@PUSHI EqPtr @ADD 1 @CALL FCSkipWhite @POPI ValuePtr
@Call(V) FCTrimRight NamePtr
@PUSHI FCDebugFlag
@IF_NOTZERO
   @POPNULL
   @PRT "DBG ASSIGN name=" @PRTSI NamePtr @PRT " len=" @Call(V) strlen NamePtr @PRTTOP @POPNULL @PRTNL
@ELSE
   @POPNULL
@ENDIF
@Call(V) FCValidName NamePtr
@IF_ZERO
   @POPNULL @PRTLN "ERR bad name"
   @JMP FCAssignDone
@ENDIF
@POPNULL
@PUSHI localonly
@IF_NOTZERO
   @POPNULL
   @CALL FCFrameCurrentTable @POPI tableptr
   @PUSHI tableptr
   @IF_ZERO
      @POPNULL @PRTLN "ERR LOCAL outside function"
      @JMP FCAssignDone
   @ENDIF
   @POPNULL
   @Call(VV) FCFindOrAllocSlotInTable tableptr NamePtr @POPI TargetSlot
@ELSE
   @POPNULL
   @Call(V) FCFindOrAllocSlot NamePtr @POPI TargetSlot
@ENDIF
@PUSHI TargetSlot
@IF_ZERO
   @POPNULL @PRTLN "ERR variable table full"
   @JMP FCAssignDone
@ENDIF
@POPNULL
# Bind a new slot's name before expression evaluation. Recursive expression
# parsing shares temporary local registers, while the slot itself remains
# stable for the duration of this statement.
@PUSHI TargetSlot @ADD FC_SLOT_FLAGS @PUSHS
@IF_EQ_A FC_SLOT_ACTIVE
   @POPNULL
@ELSE
   @POPNULL
   @Call(V) FCStringDup assignname
   @PUSHI TargetSlot @ADD FC_SLOT_NAMEPTR @POPS
   @PUSH FC_SLOT_ACTIVE @PUSHI TargetSlot @ADD FC_SLOT_FLAGS @POPS
@ENDIF
@Call(V) FCEvalExpr ValuePtr
@MV2V assignname NamePtr
@Call(V) FCStoreEval TargetSlot
@CALL FCReleaseExprCleanup
@PUSHI CurrentFramePtr
@IF_ZERO
   @POPNULL
   @PRTS MsgOk @PRTNL
@ELSE
   @POPNULL
@ENDIF
:FCAssignDone
@Call(V) FCFreeString assignname
@EndLocals
@POPRETURN
@RET

:FCPrintStatement
@PUSHRETURN
@Locals
   @Local inptr
   @Local closeptr
@POPI inptr
@Call(V) FCSkipWhite inptr @POPI inptr
@Call(V) FCTrimRight inptr
@Call(V) FCEvalExpr inptr
@PUSHI EvalType
@SWITCH
   @CASE FC_TYPE_I32
      @POPNULL
      @Call(AVVA) i32tos PrintBuff EvalI32 EvalI32+2 10
      @PRTS PrintBuff @PRTNL
      @CBREAK
   @CASE FC_TYPE_STR
      @POPNULL
      @PRTSI EvalStr
      @PRTNL
      @CALL FCReleaseEvalString
      @CBREAK
   @CASE FC_TYPE_FUNC
      @POPNULL
      @PRTLN "<FUNC>"
      @CBREAK
   @CASE FC_TYPE_LIST
      @POPNULL
      @PRTLN "<LIST>"
      @CBREAK
   @CDEFAULT
      @POPNULL @PRTLN "ERR nothing to print" @CBREAK
@ENDCASE
@CALL FCReleaseExprCleanup
@EndLocals
@POPRETURN
@RET



:FCCompileStatementList
@PUSHRETURN
@Locals
   @Local inptr
   @Local sep
   @Local seglen
   @Local stmt
   @Local head
   @Local tail
   @Local done
@POPI inptr
@MA2V 0 head
@MA2V 0 tail
@MA2V 0 done
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCSkipWhite inptr @POPI inptr
   @Call(V) FCFindStatementSep inptr @POPI sep
   @PUSHI sep
   @IF_ZERO
      @POPNULL
      @Call(V) strlen inptr @POPI seglen
      @MA2V 1 done
   @ELSE
      @POPNULL
      @PUSHI sep @SUBI inptr @POPI seglen
   @ENDIF
   @PUSHI seglen
   @IF_NOTZERO
      @POPNULL
      @Call(VV) FCCompileStatement inptr seglen @POPI stmt
      @PUSHI stmt
      @IF_NOTZERO
         @POPNULL
         @PUSHI head
         @IF_ZERO
            @POPNULL
            @MV2V stmt head
            @MV2V stmt tail
         @ELSE
            @POPNULL
            @PUSHI stmt @PUSHI tail @ADD FC_STMT_NEXT @POPS
            @MV2V stmt tail
         @ENDIF
      @ELSE
         @POPNULL
      @ENDIF
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI done
   @IF_ZERO
      @POPNULL
      @PUSHI sep @ADD 1 @POPI inptr
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI head
@EndLocals
@POPRETURN
@RET

:FCCompileStatement
@PUSHRETURN
@Locals
   @Local src
   @Local len
   @Local text
   @Local typeptr
   @Local cmdcopy
   @Local stmt
   @Local typev
   @Local eqptr
   @Local nameend
@POPI len
@POPI src
@Call(VV) FCSubStringDup src len @POPI text
@Call(V) FCTrimRight text
@Call(V) FCSkipWhite text @POPI typeptr
@Call(V) FCStringDup typeptr @POPI cmdcopy
@Call(V) strUpCase cmdcopy
@MA2V FC_STMT_EXPR typev
@Call(VAA) strncmp cmdcopy KwBreak 5
@IF_ZERO
   @POPNULL
   @MA2V FC_STMT_BREAK typev
@ELSE
   @POPNULL
   @Call(VAA) strncmp cmdcopy KwContinue 8
   @IF_ZERO
      @POPNULL
      @MA2V FC_STMT_CONTINUE typev
   @ELSE
      @POPNULL
      @Call(VAA) strncmp cmdcopy KwPrint 5
      @IF_ZERO
         @POPNULL
         @MA2V FC_STMT_PRINT typev
      @ELSE
         @POPNULL
         @Call(VAA) strncmp cmdcopy KwReturn 6
         @IF_ZERO
            @POPNULL
            @MA2V FC_STMT_RETURN typev
         @ELSE
            @POPNULL
            @Call(VAA) strncmp cmdcopy KwLocal 5
            @IF_ZERO
               @POPNULL
               @MA2V FC_STMT_LOCAL typev
            @ELSE
               @POPNULL
               # Only NAME=... is an assignment. An '=' nested in lazy calls
               # must leave the outer statement classified as an expression.
               @Call(VA) strfndc typeptr "=\0" @POPI eqptr
               @PUSHI eqptr
               @IF_NOTZERO
                  @POPNULL
                  @Call(V) FCScanNameEnd typeptr @POPI nameend
                  @Call(V) FCSkipWhite nameend @POPI nameend
                  @PUSHI nameend
                  @IF_EQ_V eqptr
                     @MA2V FC_STMT_ASSIGN typev
                  @ENDIF
                  @POPNULL
               @ELSE
                  @POPNULL
               @ENDIF
            @ENDIF
         @ENDIF
      @ENDIF
   @ENDIF
@ENDIF
@Call(VA) HeapNewObject MainHeapID FC_STMT_SIZE @POPI stmt
@PUSH 0 @PUSHI stmt @ADD FC_STMT_NEXT @POPS
@PUSHI typev @PUSHI stmt @ADD FC_STMT_TYPE @POPS
@PUSHI text @PUSHI stmt @ADD FC_STMT_TEXTPTR @POPS
@PUSH 0 @PUSHI stmt @ADD FC_STMT_AUXPTR @POPS
@Call(V) FCFreeString cmdcopy
@PUSHI stmt
@EndLocals
@POPRETURN
@RET

:FCExecStatementList
@PUSHRETURN
@Locals
   @Local stmt
   @Local nextstmt
@POPI stmt
@PUSHI stmt
@WHILE_NOTZERO
   @POPI stmt
   @PUSHI stmt @ADD FC_STMT_NEXT @PUSHS @POPI nextstmt
   @Call(V) FCExecStatement stmt
   @PUSHI FCReturnFlag @ORI FCBreakDepth @ORI FCContinueFlag
   @IF_NOTZERO
      @POPNULL
      @PUSH 0
   @ELSE
      @POPNULL
      @PUSHI nextstmt
   @ENDIF
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET

:FCExecStatement
@PUSHRETURN
@Locals
   @Local stmt
   @Local typev
   @Local text
   @Local runptr
   @Local workptr
@POPI stmt
@PUSHI stmt @ADD FC_STMT_TYPE @PUSHS @POPI typev
@PUSHI stmt @ADD FC_STMT_TEXTPTR @PUSHS @POPI text
@Call(V) FCSkipWhite text @POPI runptr
@PUSHI typev
@SWITCH
   @CASE FC_STMT_ASSIGN
      @POPNULL
      @Call(V) FCStringDup runptr @POPI workptr
      @Call(VA) FCAssignStatement workptr 0
      @Call(V) FCFreeString workptr
      @CBREAK
   @CASE FC_STMT_LOCAL
      @POPNULL
      @PUSHI runptr @ADD 5 @CALL FCSkipWhite @POPI runptr
      @Call(V) FCStringDup runptr @POPI workptr
      @Call(VA) FCAssignStatement workptr 1
      @Call(V) FCFreeString workptr
      @CBREAK
   @CASE FC_STMT_PRINT
      @POPNULL
      @PUSHI runptr @ADD 5 @CALL FCPrintStatement
      @CBREAK
   @CASE FC_STMT_RETURN
      @POPNULL
      @PUSHI runptr @ADD 6 @CALL FCEvalExpr
      @MA2V 1 FCReturnFlag
      @CBREAK
   @CASE FC_STMT_EXPR
      @POPNULL
      @Call(V) FCEvalExpr runptr
      @CALL FCReleaseEvalString
      @CBREAK
   @CASE FC_STMT_BREAK
      @POPNULL
      @PUSHI runptr @ADD 5 @CALL FCBreakStatement
      @CBREAK
   @CASE FC_STMT_CONTINUE
      @POPNULL
      @CALL FCContinueStatement
      @CBREAK
   @CDEFAULT
      @POPNULL
      @PRTLN "ERR bad statement"
      @CBREAK
@ENDCASE
@EndLocals
@POPRETURN
@RET

:FCBreakStatement
@PUSHRETURN
@Locals
   @Local argptr
   @Local depth
@POPI argptr
@PUSHI FCLoopDepth
@IF_ZERO
   @POPNULL
   @PRTLN "ERR BREAK outside WHILE"
   @JMP FCBreakStatementDone
@ENDIF
@POPNULL
@MA2V 1 depth
@Call(V) FCSkipWhite argptr @POPI argptr
@PUSHII argptr @AND 0xff
@IF_NOTZERO
   @POPNULL
   @PUSHII argptr @AND 0xff
   @IF_EQ_A "(\0"
      @POPNULL
      @INCI argptr
   @ELSE
      @POPNULL
   @ENDIF
   @Call(V) FCEvalExpr argptr
   @PUSHI EvalType
   @IF_NEQ_A FC_TYPE_I32
      @POPNULL
      @PRTLN "ERR BREAK depth expects number"
      @JMP FCBreakStatementDone
   @ENDIF
   @POPNULL
   @PUSHI EvalI32+2
   @IF_NOTZERO
      @POPNULL
      @PRTLN "ERR BREAK depth out of range"
      @JMP FCBreakStatementDone
   @ENDIF
   @POPNULL
   @MV2V EvalI32 depth
@ELSE
   @POPNULL
@ENDIF
@PUSHI depth
@IF_ULE_A 0
   @POPNULL
   @PRTLN "ERR BREAK depth out of range"
   @JMP FCBreakStatementDone
@ENDIF
@IF_UGT_V FCLoopDepth
   @POPNULL
   @PRTLN "ERR BREAK depth exceeds loop nesting"
   @JMP FCBreakStatementDone
@ENDIF
@POPNULL
@MV2V depth FCBreakDepth
:FCBreakStatementDone
@EndLocals
@POPRETURN
@RET

:FCContinueStatement
@PUSHI FCLoopDepth
@IF_ZERO
   @POPNULL
   @PRTLN "ERR CONTINUE outside WHILE"
@ELSE
   @POPNULL
   @MA2V 1 FCContinueFlag
@ENDIF
@RET

:FCFreeStatementList
@PUSHRETURN
@Locals
   @Local stmt
   @Local nextstmt
   @Local objptr
@POPI stmt
@PUSHI stmt
@WHILE_NOTZERO
   @POPI stmt
   @PUSHI stmt @ADD FC_STMT_NEXT @PUSHS @POPI nextstmt
   @PUSHI stmt @ADD FC_STMT_TEXTPTR @PUSHS @POPI objptr
   @PUSHI objptr
   @IF_NOTZERO
      @POPNULL
      @Call(VV) HeapDeleteObject MainHeapID objptr @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI stmt @ADD FC_STMT_AUXPTR @PUSHS @POPI objptr
   @PUSHI objptr
   @IF_NOTZERO
      @POPNULL
      @Call(VV) HeapDeleteObject MainHeapID objptr @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
   @Call(VV) HeapDeleteObject MainHeapID stmt @POPNULL
   @PUSHI nextstmt
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET

:FCStatementLinkedToList
@PUSHRETURN
@Locals
   @Local stmt
   @Local nextstmt
   @Local listptr
@POPI stmt
@Call(A) FCListNew 4 @POPI listptr
@PUSHI stmt
@WHILE_NOTZERO
   @POPI stmt
   @PUSHI stmt @ADD FC_STMT_NEXT @PUSHS @POPI nextstmt
   @PUSH 0 @PUSHI stmt @ADD FC_STMT_NEXT @POPS
   @Call(VV) FCListAppend listptr stmt @POPI listptr
   @PUSHI nextstmt
@ENDWHILE
@POPNULL
@PUSHI listptr
@EndLocals
@POPRETURN
@RET

:FCExecCodeList
@PUSHRETURN
@Locals
   @Local listptr
   @Local count
   @Local idx
   @Local itemslot
   @Local stmt
@POPI listptr
@PUSHI listptr @ADD FC_LIST_COUNT @PUSHS @POPI count
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V count
   @POPNULL
   @PUSHI idx @SHL @ADD FC_LIST_ITEMS @ADDI listptr @POPI itemslot
   @PUSHI itemslot @PUSHS @POPI stmt
   @Call(V) FCExecStatement stmt
   @PUSHI FCDebugFlag
   @IF_NOTZERO
      @POPNULL
      @PRT "DBG STMT type=" @PUSHI stmt @ADD FC_STMT_TYPE @PUSHS @PRTTOP @POPNULL
      @PRT " return=" @PUSHI FCReturnFlag @PRTTOP @POPNULL @PRTNL
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI FCReturnFlag @ORI FCBreakDepth @ORI FCContinueFlag
   @IF_NOTZERO
      @POPNULL
      @MV2V count idx
   @ELSE
      @POPNULL
      @INCI idx
   @ENDIF
   @PUSHI idx
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET

:FCFreeCodeList
@PUSHRETURN
@Locals
   @Local listptr
   @Local count
   @Local idx
   @Local itemslot
   @Local stmt
@POPI listptr
@PUSHI listptr
@IF_NOTZERO
   @POPNULL
   @PUSHI listptr @ADD FC_LIST_COUNT @PUSHS @POPI count
   @MA2V 0 idx
   @PUSHI idx
   @WHILE_LT_V count
      @POPNULL
      @PUSHI idx @SHL @ADD FC_LIST_ITEMS @ADDI listptr @POPI itemslot
      @PUSHI itemslot @PUSHS @POPI stmt
      @Call(V) FCFreeStatementList stmt
      @INCI idx
      @PUSHI idx
   @ENDWHILE
   @POPNULL
   @Call(VV) HeapDeleteObject MainHeapID listptr @POPNULL
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCFindStatementSep
@PUSHRETURN
@Locals
   @Local ptr
   @Local ch
   @Local depth
   @Local instr
   @Local result
   @Local done
@POPI ptr
@MA2V 0 depth
@MA2V 0 instr
@MA2V 0 result
@MA2V 0 done
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @PUSHII ptr @AND 0xff @POPI ch
   @PUSHI ch
   @IF_ZERO
      @POPNULL
      @MA2V 1 done
   @ELSE
      @POPNULL
      @PUSHI instr
      @IF_NOTZERO
         @POPNULL
         @PUSHI ch
         @IF_EQ_A "\"\0"
            @MA2V 0 instr
         @ENDIF
         @POPNULL
      @ELSE
         @POPNULL
         @PUSHI ch
         @IF_EQ_A "\"\0"
            @MA2V 1 instr
         @ENDIF
         @POPNULL
         @PUSHI ch
         @IF_EQ_A "(\0"
            @PUSHI depth @ADD 1 @POPI depth
         @ENDIF
         @POPNULL
         @PUSHI ch
         @IF_EQ_A "{\0"
            @PUSHI depth @ADD 1 @POPI depth
         @ENDIF
         @POPNULL
         @PUSHI ch
         @IF_EQ_A ")\0"
            @PUSHI depth
            @IF_NOTZERO
               @POPNULL
               @PUSHI depth @SUB 1 @POPI depth
            @ELSE
               @POPNULL
            @ENDIF
         @ENDIF
         @POPNULL
         @PUSHI ch
         @IF_EQ_A "}\0"
            @PUSHI depth
            @IF_NOTZERO
               @POPNULL
               @PUSHI depth @SUB 1 @POPI depth
            @ELSE
               @POPNULL
            @ENDIF
         @ENDIF
         @POPNULL
         @PUSHI ch
         @IF_EQ_A ";\0"
            @PUSHI depth
            @IF_ZERO
               @POPNULL
               @MV2V ptr result
               @MA2V 1 done
            @ELSE
               @POPNULL
            @ENDIF
         @ENDIF
         @POPNULL
         @PUSHI ch
         @IF_EQ_A "@\0"
            @PUSHI depth
            @IF_ZERO
               @POPNULL
               @MV2V ptr result
               @MA2V 1 done
            @ELSE
               @POPNULL
            @ENDIF
         @ENDIF
         @POPNULL
      @ENDIF
   @ENDIF
   @PUSHI done
   @IF_ZERO
      @POPNULL
      @INCI ptr
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI result
@EndLocals
@POPRETURN
@RET

# FCEvalExpr(exprptr) sets EvalType/EvalI32/EvalStr.
# Recursive descent entry point. Parse routines return the updated input pointer
# and leave the evaluated value in EvalType/EvalI32/EvalStr.
:FCEvalExpr
@PUSHRETURN
@Locals
   @Local expr
   @Local endptr
@POPI expr
@Call(V) FCParseLogicalOr expr @POPI endptr
@EndLocals
@POPRETURN
@RET

:FCParseLogicalOr
@PUSHRETURN
@Locals
   @Local inptr
   @Local ch
   @Local lefttruth
   @Local done
@POPI inptr
@MA2V 0 done
@Call(V) FCParseLogicalAnd inptr @POPI inptr
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCSkipWhite inptr @POPI inptr
   @PUSHII inptr @AND 0xff @POPI ch
   @PUSHI ch
   @IF_EQ_A "|\0"
      @POPNULL
      @PUSHI inptr @ADD 1 @PUSHS @AND 0xff
      @IF_EQ_A "|\0"
         @POPNULL
         @IF_NEQ_AV FC_TYPE_I32 EvalType
            @PRTLN "ERR || expects numbers"
            @MA2V FC_TYPE_EMPTY EvalType
            @MA2V 1 done
         @ELSE
            @MA2V 0 lefttruth
            @PUSHI EvalI32 @ORI EvalI32+2
            @IF_NOTZERO
               @MA2V 1 lefttruth
            @ENDIF
            @POPNULL
            @PUSHI inptr @ADD 2 @POPI inptr
            @Call(V) FCParseLogicalAnd inptr @POPI inptr
            @IF_NEQ_AV FC_TYPE_I32 EvalType
               @PRTLN "ERR || expects numbers"
               @MA2V FC_TYPE_EMPTY EvalType
               @MA2V 1 done
            @ELSE
               @PUSHI EvalI32 @ORI EvalI32+2 @ORI lefttruth
               @IF_NOTZERO
                  @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
               @ELSE
                  @MA2V 0 EvalI32 @MA2V 0 EvalI32+2
               @ENDIF
               @POPNULL
               @MA2V FC_TYPE_I32 EvalType
            @ENDIF
         @ENDIF
      @ELSE
         @POPNULL
         @MA2V 1 done
      @ENDIF
   @ELSE
      @POPNULL
      @MA2V 1 done
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI inptr
@EndLocals
@POPRETURN
@RET

:FCParseLogicalAnd
@PUSHRETURN
@Locals
   @Local inptr
   @Local ch
   @Local lefttruth
   @Local done
@POPI inptr
@MA2V 0 done
@Call(V) FCParseComparison inptr @POPI inptr
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCSkipWhite inptr @POPI inptr
   @PUSHII inptr @AND 0xff @POPI ch
   @PUSHI ch
   @IF_EQ_A "&\0"
      @POPNULL
      @PUSHI inptr @ADD 1 @PUSHS @AND 0xff
      @IF_EQ_A "&\0"
         @POPNULL
         @IF_NEQ_AV FC_TYPE_I32 EvalType
            @PRTLN "ERR && expects numbers"
            @MA2V FC_TYPE_EMPTY EvalType
            @MA2V 1 done
         @ELSE
            @MA2V 0 lefttruth
            @PUSHI EvalI32 @ORI EvalI32+2
            @IF_NOTZERO
               @MA2V 1 lefttruth
            @ENDIF
            @POPNULL
            @PUSHI inptr @ADD 2 @POPI inptr
            @Call(V) FCParseComparison inptr @POPI inptr
            @IF_NEQ_AV FC_TYPE_I32 EvalType
               @PRTLN "ERR && expects numbers"
               @MA2V FC_TYPE_EMPTY EvalType
               @MA2V 1 done
            @ELSE
               @PUSHI EvalI32 @ORI EvalI32+2
               @IF_NOTZERO
                  @PUSHI lefttruth
                  @IF_NOTZERO
                     @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
                  @ELSE
                     @MA2V 0 EvalI32 @MA2V 0 EvalI32+2
                  @ENDIF
                  @POPNULL
               @ELSE
                  @MA2V 0 EvalI32 @MA2V 0 EvalI32+2
               @ENDIF
               @POPNULL
               @MA2V FC_TYPE_I32 EvalType
            @ENDIF
         @ENDIF
      @ELSE
         @POPNULL
         @MA2V 1 done
      @ENDIF
   @ELSE
      @POPNULL
      @MA2V 1 done
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI inptr
@EndLocals
@POPRETURN
@RET

:FCParseComparison
@PUSHRETURN
@Locals
   @Local inptr
   @Local ch
   @Local nextch
   @Local op
   @Local oplen
   @Local leftlow
   @Local lefthigh
   @Local leftstr
   @Local strequal
   @Local done
@POPI inptr
@MA2V 0 done
@Call(V) FCParseExpr inptr @POPI inptr
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCSkipWhite inptr @POPI inptr
   @PUSHII inptr @AND 0xff @POPI ch
   @PUSHI inptr @ADD 1 @PUSHS @AND 0xff @POPI nextch
   @MA2V 0 op
   @MA2V 1 oplen
   @PUSHI ch
   @IF_EQ_A "<\0"
      @MA2V 1 op
      @IF_EQ_AV "=\0" nextch
         @MA2V 2 op
         @MA2V 2 oplen
      @ENDIF
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_EQ_A ">\0"
      @MA2V 3 op
      @IF_EQ_AV "=\0" nextch
         @MA2V 4 op
         @MA2V 2 oplen
      @ENDIF
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_EQ_A "=\0"
      @MA2V 5 op
      @IF_EQ_AV "=\0" nextch
         @MA2V 2 oplen
      @ENDIF
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_EQ_A "!\0"
      @IF_EQ_AV "=\0" nextch
         @MA2V 6 op
         @MA2V 2 oplen
      @ENDIF
   @ENDIF
   @POPNULL
   @PUSHI op
   @IF_ZERO
      @POPNULL
      @MA2V 1 done
   @ELSE
      @POPNULL
      @IF_EQ_AV FC_TYPE_STR EvalType
         @PUSHI op
         @IF_ULT_A 5
            @POPNULL
            @PRTLN "ERR string comparison expects = or !="
            @MA2V FC_TYPE_EMPTY EvalType
            @MA2V 1 done
         @ELSE
            @POPNULL
            @MV2V EvalStr leftstr
            @PUSHI inptr @ADDI oplen @POPI inptr
            @Call(V) FCParseExpr inptr @POPI inptr
            @IF_NEQ_AV FC_TYPE_STR EvalType
               @PRTLN "ERR string comparison expects strings"
               @MA2V FC_TYPE_EMPTY EvalType
               @MA2V 1 done
            @ELSE
               @Call(VV) FCStrEq leftstr EvalStr @POPI strequal
               @PUSHI op
               @IF_EQ_A 6
                  @POPNULL
                  @PUSHI strequal
                  @IF_ZERO
                     @POPNULL @MA2V 1 strequal
                  @ELSE
                     @POPNULL @MA2V 0 strequal
                  @ENDIF
               @ELSE
                  @POPNULL
               @ENDIF
               @MV2V strequal EvalI32 @MA2V 0 EvalI32+2
               @MA2V FC_TYPE_I32 EvalType
            @ENDIF
         @ENDIF
      @ELSE
      @IF_NEQ_AV FC_TYPE_I32 EvalType
         @PRTLN "ERR comparison expects numbers"
         @MA2V FC_TYPE_EMPTY EvalType
         @MA2V 1 done
      @ELSE
         @M32V2V EvalI32 leftlow
         @PUSHI inptr @ADDI oplen @POPI inptr
         @Call(V) FCParseExpr inptr @POPI inptr
         @IF_NEQ_AV FC_TYPE_I32 EvalType
            @PRTLN "ERR comparison expects numbers"
            @MA2V FC_TYPE_EMPTY EvalType
            @MA2V 1 done
         @ELSE
            @Call32(VV) CMP32S leftlow EvalI32
            @MA2V 0 EvalI32 @MA2V 0 EvalI32+2
            @PUSHI op
            @IF_EQ_A 1
               @IF32_LT
                  @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
               @ENDIF
            @ELSE
               @IF_EQ_A 2
                  @IF32_LE
                     @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
                  @ENDIF
               @ELSE
                  @IF_EQ_A 3
                     @IF32_GT
                        @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
                     @ENDIF
                  @ELSE
                     @IF_EQ_A 4
                        @IF32_GE
                           @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
                        @ENDIF
                     @ELSE
                        @IF_EQ_A 5
                           @IF32_EQ
                              @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
                           @ENDIF
                        @ELSE
                           @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
                           @IF32_EQ
                              @MA2V 0 EvalI32 @MA2V 0 EvalI32+2
                           @ENDIF
                        @ENDIF
                     @ENDIF
                  @ENDIF
               @ENDIF
            @ENDIF
            @POPNULL
            @MA2V FC_TYPE_I32 EvalType
         @ENDIF
      @ENDIF
      @ENDIF
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI inptr
@EndLocals
@POPRETURN
@RET

:FCParseExpr
@PUSHRETURN
@Locals
   @Local inptr
   @Local ch
   @Local op
   @Local leftlow
   @Local lefthigh
   @Local leftstr
   @Local leftobj
   @Local leftowned
   @Local rightstr
   @Local rightobj
   @Local rightowned
   @Local leftlen
   @Local rightlen
   @Local total
   @Local combined
   @Local rightdest
   @Local done
@POPI inptr
@MA2V 0 done
@Call(V) FCParseTerm inptr @POPI inptr
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCSkipWhite inptr @POPI inptr
   @PUSHII inptr @AND 0xff @POPI ch
   @MA2V 0 op
   @PUSHI ch
   @IF_EQ_A "+\0"
      @MV2V ch op
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_EQ_A "-\0"
      @MV2V ch op
   @ENDIF
   @POPNULL
   @PUSHI op
   @IF_ZERO
      @POPNULL
      @MA2V 1 done
   @ELSE
      @POPNULL
      @IF_EQ_AV FC_TYPE_STR EvalType
         @PUSHI op
         @IF_EQ_A "+\0"
            @POPNULL
            @MV2V EvalStr leftstr
            @MV2V EvalStrObj leftobj
            @MV2V EvalStrOwned leftowned
            # The right parser reuses Eval state. Keep an independent left
            # operand so chained concatenations retain their full prefix.
            @Call(V) FCStringDup leftstr @POPI leftstr
            @PUSHI leftowned
            @IF_NOTZERO
               @POPNULL
               @Call(VV) HeapDeleteObject MainHeapID leftobj @POPNULL
            @ELSE
               @POPNULL
            @ENDIF
            @MV2V leftstr leftobj
            @MA2V 1 leftowned
            @INCI inptr
            @Call(V) FCParseTerm inptr @POPI inptr
            @IF_NEQ_AV FC_TYPE_STR EvalType
               @PRTLN "ERR string concatenation expects strings"
               @PUSHI leftowned
               @IF_NOTZERO
                  @POPNULL
                  @Call(VV) HeapDeleteObject MainHeapID leftobj @POPNULL
               @ELSE
                  @POPNULL
               @ENDIF
               @CALL FCReleaseEvalString
               @MA2V FC_TYPE_EMPTY EvalType
               @MA2V 1 done
            @ELSE
               @MV2V EvalStr rightstr
               @MV2V EvalStrObj rightobj
               @MV2V EvalStrOwned rightowned
               @Call(V) strlen leftstr @POPI leftlen
               @Call(V) strlen rightstr @POPI rightlen
               @PUSHI leftlen @ADDI rightlen @POPI total
               @PUSHI MainHeapID @PUSHI total @ADD 1 @CALL HeapNewObject @POPI combined
               @Call(VVV) memcpy combined leftstr leftlen
               @PUSHI combined @ADDI leftlen @POPI rightdest
               @Call(VVV) memcpy rightdest rightstr rightlen
               @PUSHI combined @ADDI total @PUSHS @AND 0xff00
               @PUSHI combined @ADDI total @POPS
               @PUSHI leftowned
               @IF_NOTZERO
                  @POPNULL
                  @Call(VV) HeapDeleteObject MainHeapID leftobj @POPNULL
               @ELSE
                  @POPNULL
               @ENDIF
               @PUSHI rightowned
               @IF_NOTZERO
                  @POPNULL
                  @PUSHI rightobj
                  @IF_NEQ_V leftobj
                     @POPNULL
                     @Call(VV) HeapDeleteObject MainHeapID rightobj @POPNULL
                  @ELSE
                     @POPNULL
                  @ENDIF
               @ELSE
                  @POPNULL
               @ENDIF
               @MV2V combined EvalStr
               @MV2V combined EvalStrObj
               @MA2V 1 EvalStrOwned
               @MA2V 0 EvalValueFlags
               @MA2V 0 EvalI32
               @MA2V 0 EvalI32+2
               @MA2V FC_TYPE_STR EvalType
            @ENDIF
         @ELSE
            @POPNULL
            @PRTLN "ERR - expects numbers"
            @CALL FCReleaseEvalString
            @MA2V FC_TYPE_EMPTY EvalType
            @MA2V 1 done
         @ENDIF
      @ELSE
      @IF_NEQ_AV FC_TYPE_I32 EvalType
         @PRTLN "ERR expression expects numbers or strings"
         @MA2V FC_TYPE_EMPTY EvalType
         @MA2V 1 done
      @ELSE
         @M32V2V EvalI32 leftlow
         @INCI inptr
         @Call(V) FCParseTerm inptr @POPI inptr
         @IF_NEQ_AV FC_TYPE_I32 EvalType
            @PRTLN "ERR expression expects numbers"
            @MA2V FC_TYPE_EMPTY EvalType
            @MA2V 1 done
         @ELSE
            @PUSHI op
            @IF_EQ_A "+\0"
               @POPNULL
               @Call32(VV) ADD32S leftlow EvalI32
               @POP32I(V) EvalI32
            @ELSE
               @POPNULL
               @Call32(VV) SUB32S leftlow EvalI32
               @POP32I(V) EvalI32
            @ENDIF
            @MA2V FC_TYPE_I32 EvalType
         @ENDIF
      @ENDIF
      @ENDIF
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI inptr
@EndLocals
@POPRETURN
@RET

:FCParseTerm
@PUSHRETURN
@Locals
   @Local inptr
   @Local ch
   @Local op
   @Local leftlow
   @Local lefthigh
   @Local remlow
   @Local remhigh
   @Local done
@POPI inptr
@MA2V 0 done
@Call(V) FCParseUnary inptr @POPI inptr
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCSkipWhite inptr @POPI inptr
   @PUSHII inptr @AND 0xff @POPI ch
   @MA2V 0 op
   @PUSHI ch
   @IF_EQ_A "*\0"
      @MV2V ch op
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_EQ_A "/\0"
      @MV2V ch op
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_EQ_A "%\0"
      @MV2V ch op
   @ENDIF
   @POPNULL
   @PUSHI op
   @IF_ZERO
      @POPNULL
      @MA2V 1 done
   @ELSE
      @POPNULL
      @IF_NEQ_AV FC_TYPE_I32 EvalType
         @PRTLN "ERR term expects numbers"
         @MA2V FC_TYPE_EMPTY EvalType
         @MA2V 1 done
      @ELSE
         @M32V2V EvalI32 leftlow
         @INCI inptr
         @Call(V) FCParseUnary inptr @POPI inptr
         @IF_NEQ_AV FC_TYPE_I32 EvalType
            @PRTLN "ERR term expects numbers"
            @MA2V FC_TYPE_EMPTY EvalType
            @MA2V 1 done
         @ELSE
            @PUSHI op
            @IF_EQ_A "*\0"
               @POPNULL
               @Call32(VV) MUL32S leftlow EvalI32
               @POP32I(V) EvalI32
            @ELSE
               @POPNULL
               @PUSHI EvalI32 @ORI EvalI32+2
               @IF_ZERO
                  @POPNULL
                  @PRTLN "ERR divide by zero"
                  @MA2V FC_TYPE_EMPTY EvalType
                  @MA2V 1 done
               @ELSE
                  @POPNULL
                  @Call32(VV) DIV32S leftlow EvalI32
                  @POP32I(V) EvalI32
                  @POP32I(V) remlow
                  @PUSHI op
                  @IF_EQ_A "%\0"
                     @M32V2V remlow EvalI32
                  @ENDIF
                  @POPNULL
               @ENDIF
            @ENDIF
            @IF_EQ_AV 0 done
               @MA2V FC_TYPE_I32 EvalType
            @ENDIF
         @ENDIF
      @ENDIF
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI inptr
@EndLocals
@POPRETURN
@RET

:FCParseUnary
@PUSHRETURN
@Locals
   @Local inptr
@POPI inptr
@Call(V) FCSkipWhite inptr @POPI inptr
@PUSHII inptr @AND 0xff
@IF_EQ_A "-\0"
   @POPNULL
   @INCI inptr
   @Call(V) FCParseUnary inptr @POPI inptr
   @IF_EQ_AV FC_TYPE_I32 EvalType
      @Call32(V) COMP232 EvalI32
      @POP32I(V) EvalI32
      @MA2V FC_TYPE_I32 EvalType
   @ELSE
      @PRTLN "ERR - expects number"
      @MA2V FC_TYPE_EMPTY EvalType
   @ENDIF
@ELSE
   @POPNULL
   @Call(V) FCParsePrimary inptr @POPI inptr
@ENDIF
@PUSHI inptr
@EndLocals
@POPRETURN
@RET

:FCParsePrimary
@PUSHRETURN
@Locals
   @Local inptr
   @Local endptr
   @Local savech
   @Local slot
   @Local namecopy
   @Local closeptr
   @Local result
   @Local callend
@POPI inptr
@Call(V) FCSkipWhite inptr @POPI inptr
@PUSHII inptr @AND 0xff
@SWITCH
   @CASE "\"\0"
      @POPNULL
      @INCI inptr
      @Call(VA) strfndc inptr "\"\0" @POPI endptr
      @PUSHI endptr
      @IF_NOTZERO
         @POPNULL
         @PUSHII endptr @POPI savech
         @PUSH 0 @POPII endptr
         @Call(V) FCStringDup inptr @POPI EvalStr
         @PUSHI savech @POPII endptr
         @PUSHI endptr @ADD 1 @POPI inptr
      @ELSE
         @POPNULL
         @Call(V) FCStringDup inptr @POPI EvalStr
         @Call(V) strlen inptr @ADDI inptr @POPI inptr
      @ENDIF
      @MV2V EvalStr EvalStrObj
      @MA2V 1 EvalStrOwned
      @MA2V FC_TYPE_STR EvalType
      @Call(V) FCExprCleanupAdd EvalStrObj
      @MA2V 0 EvalStrOwned
      @MA2V 0 EvalStrObj
      @CBREAK
   @CASE "(\0"
      @POPNULL
      @INCI inptr
      @Call(V) FCParseLogicalOr inptr @POPI inptr
      @Call(V) FCSkipWhite inptr @POPI inptr
      @PUSHII inptr @AND 0xff
      @IF_EQ_A ")\0"
         @POPNULL
         @INCI inptr
      @ELSE
         @POPNULL
         @PUSHI FCDebugFlag
         @IF_NOTZERO
            @POPNULL @PRT "DBG ERR group expected ) at " @PRTHEXI inptr @PRT " ch=" @PUSHII inptr @AND 0xff @PRTHEXTOP @POPNULL @PRTNL
         @ELSE
            @POPNULL
         @ENDIF
         @PRTLN "ERR expected )"
         @MA2V FC_TYPE_EMPTY EvalType
      @ENDIF
      @CBREAK
   @CASE "{\0"
      @POPNULL
      @INCI inptr
      @Call(VA) strfndc inptr "}\0" @POPI closeptr
      @PUSHI closeptr
      @IF_NOTZERO
         @POPNULL
         @Call(VV) FCBuiltinBlockLazy inptr closeptr
         @PUSHI closeptr @ADD 1 @POPI inptr
      @ELSE
         @POPNULL
         @PRTLN "ERR expected }"
         @MA2V FC_TYPE_EMPTY EvalType
      @ENDIF
      @CBREAK
   @CASE_RANGE "0\0" "9\0"
      @POPNULL
      @Call(V) FCScanNumberEnd inptr @POPI endptr
      @PUSHII endptr @POPI savech
      @PUSH 0 @POPII endptr
      @Call(V) stoi32 inptr @POP32I(V) EvalI32
      @PUSHI savech @POPII endptr
      @MV2V endptr inptr
      @MA2V 0 EvalStr
      @MA2V 0 EvalStrObj
      @MA2V 0 EvalStrOwned
      @MA2V FC_TYPE_I32 EvalType
      @CBREAK
   @CDEFAULT
      @POPNULL
      @Call(V) FCScanNameEnd inptr @POPI endptr
      @PUSHI endptr
      @IF_EQ_V inptr
         @POPNULL
         @PRTLN "ERR unknown atom"
         @MA2V FC_TYPE_EMPTY EvalType
      @ELSE
         @POPNULL
         @PUSHII endptr @POPI savech
         @PUSH 0 @POPII endptr
         @PUSHI endptr @ADD 1 @POPI ValuePtr
         @PUSHI savech @AND 0xff
         @IF_EQ_A "(\0"
            @POPNULL
            @Call(V) FCStringDup inptr @POPI namecopy
            @Call(V) strUpCase namecopy
            @PUSHI savech @POPII endptr
            @Call(V) FCFindCloseParen endptr @POPI closeptr
            @PUSHI closeptr
            @IF_NOTZERO
               @POPNULL
               @PUSHI FCDebugFlag
               @IF_NOTZERO
                  @POPNULL
                  @PRT "DBG CALL " @PRTSI namecopy @PRT " arg=" @PRTHEXI ValuePtr @PRT " close=" @PRTHEXI closeptr @PRTNL
               @ELSE
                  @POPNULL
               @ENDIF
               @Call(VVV) FCDispatchLazyFunction namecopy ValuePtr closeptr @POPI result
               @PUSHI result
               @IF_ZERO
                  @POPNULL
                  @Call(V) FCParseArgList ValuePtr
                  @MV2V FCArgEndPtr callend
                  @PUSHI namecopy @CALL FCDispatchFunctionParsed @POPI result
                  @MV2V callend inptr
               @ELSE
                  @POPNULL
                  @PUSHI closeptr @ADD 1 @POPI inptr
               @ENDIF
            @ELSE
               @POPNULL
               @PUSHI FCDebugFlag
               @IF_NOTZERO
                  @POPNULL @PRT "DBG ERR call expected ) name=" @PRTSI namecopy @PRT " open=" @PRTHEXI endptr @PRTNL
               @ELSE
                  @POPNULL
               @ENDIF
               @PRTLN "ERR expected )"
               @MA2V FC_TYPE_EMPTY EvalType
            @ENDIF
            @Call(V) FCFreeString namecopy
         @ELSE
            @POPNULL
            @Call(V) FCStringDup inptr @POPI namecopy
            @Call(V) strUpCase namecopy
            @Call(VA) strcmp namecopy KwTrue
            @IF_ZERO
               @POPNULL
               @MA2V FC_TYPE_I32 EvalType
               @MA2V 1 EvalI32 @MA2V 0 EvalI32+2
               @MV2V endptr inptr
            @ELSE
               @POPNULL
               @Call(VA) strcmp namecopy KwFalse
               @IF_ZERO
                  @POPNULL
                  @MA2V FC_TYPE_I32 EvalType
                  @MA2V 0 EvalI32 @MA2V 0 EvalI32+2
                  @MV2V endptr inptr
               @ELSE
                  @POPNULL
                  @Call(V) FCFindSlot inptr @POPI slot
                  @PUSHI slot
                  @IF_ZERO
                     @POPNULL
                     @PRTLN "ERR unknown atom"
                     @MA2V FC_TYPE_EMPTY EvalType
                  @ELSE
                     @POPNULL
                     @PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @CALL FCLoadValue
                     @MV2V endptr inptr
                  @ENDIF
               @ENDIF
            @ENDIF
            @PUSHI savech @POPII endptr
            @Call(V) FCFreeString namecopy
         @ENDIF
      @ENDIF
      @CBREAK
@ENDCASE
:FCParsePrimaryDone
@PUSHI inptr
@EndLocals
@POPRETURN
@RET

:FCScanNumberEnd
@PUSHRETURN
@Locals
   @Local ptr
   @Local ch
   @Local keepgoing
@POPI ptr
@MA2V 1 keepgoing
@PUSHI keepgoing
@WHILE_NOTZERO
   @POPNULL
   @PUSHII ptr @AND 0xff @POPI ch
   @MA2V 0 keepgoing
   @PUSHI ch
   @IF_UGE_A "0\0"
      @IF_ULE_A "9\0"
         @MA2V 1 keepgoing
      @ENDIF
   @ENDIF
   @POPNULL
   @PUSHI keepgoing
   @IF_NOTZERO
      @POPNULL
      @INCI ptr
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI keepgoing
@ENDWHILE
@POPNULL
@PUSHI ptr
@EndLocals
@POPRETURN
@RET

:FCScanNameEnd
@PUSHRETURN
@Locals
   @Local ptr
   @Local ch
   @Local keepgoing
@POPI ptr
@MA2V 1 keepgoing
@PUSHI keepgoing
@WHILE_NOTZERO
   @POPNULL
   @PUSHII ptr @AND 0xff @POPI ch
   @MA2V 0 keepgoing
   @PUSHI ch
   @IF_UGE_A "A\0"
      @IF_ULE_A "Z\0"
         @MA2V 1 keepgoing
      @ENDIF
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_UGE_A "a\0"
      @IF_ULE_A "z\0"
         @MA2V 1 keepgoing
      @ENDIF
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_UGE_A "0\0"
      @IF_ULE_A "9\0"
         @MA2V 1 keepgoing
      @ENDIF
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_EQ_A "_\0"
      @MA2V 1 keepgoing
   @ENDIF
   @POPNULL
   @PUSHI ch
   @IF_EQ_A "$\0"
      @MA2V 1 keepgoing
   @ENDIF
   @POPNULL
   @PUSHI keepgoing
   @IF_NOTZERO
      @POPNULL
      @INCI ptr
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI keepgoing
@ENDWHILE
@POPNULL
@PUSHI ptr
@EndLocals
@POPRETURN
@RET

# Compatibility hook for older call sites. New parsing goes through FCParsePrimary.
:FCEvalAtom
@PUSHRETURN
@Locals
   @Local expr
   @Local endptr
@POPI expr
@Call(V) FCParsePrimary expr @POPI endptr
@EndLocals
@POPRETURN
@RET

# FCEvalFunctionCall(exprptr): if expr is NAME(args), set Eval* and return 1.
# Kept for compatibility; the recursive parser dispatches function calls directly.
:FCEvalFunctionCall
@PUSHRETURN
@Locals
   @Local expr
   @Local endptr
   @Local result
@POPI expr
@MA2V FC_TYPE_EMPTY EvalType
@Call(V) FCParsePrimary expr @POPI endptr
@PUSHI EvalType
@IF_EQ_A FC_TYPE_EMPTY
   @POPNULL
   @MA2V 0 result
@ELSE
   @POPNULL
   @MA2V 1 result
@ENDIF
@PUSHI result
@EndLocals
@POPRETURN
@RET

:FCFindCloseParen
@PUSHRETURN
@Locals
   @Local openptr
   @Local ptr
   @Local depth
   @Local nextopen
   @Local nextclose
   @Local result
@POPI openptr
@MA2V 0 result
@MA2V 0 depth
@PUSHI openptr @ADD 1 @POPI ptr
:FCCloseScanLoop
@Call(VA) strfndc ptr 0x28 @POPI nextopen
@Call(VA) strfndc ptr 0x29 @POPI nextclose
@PUSHI nextclose
@IF_ZERO
   @POPNULL
   @JMP FCCloseDone
@ENDIF
@POPNULL
@PUSHI nextopen
@IF_NOTZERO
   @POPNULL
   @PUSHI nextopen
   @IF_ULT_V nextclose
      @POPNULL
      @PUSHI depth @ADD 1 @POPI depth
      @PUSHI nextopen @ADD 1 @POPI ptr
      @JMP FCCloseScanLoop
   @ENDIF
   @POPNULL
@ELSE
   @POPNULL
@ENDIF
@PUSHI depth
@IF_ZERO
   @POPNULL
   @MV2V nextclose result
   @JMP FCCloseDone
@ENDIF
@POPNULL
@PUSHI depth @SUB 1 @POPI depth
@PUSHI nextclose @ADD 1 @POPI ptr
@JMP FCCloseScanLoop
:FCCloseDone
@PUSHI result
@EndLocals
@POPRETURN
@RET

:FCFindArgComma
@PUSHRETURN
@Locals
   @Local ptr
   @Local depth
   @Local ch
   @Local result
@POPI ptr
@MA2V 0 result
@MA2V 0 depth
@PUSHII ptr @AND 0xff
@WHILE_NOTZERO
   @POPI ch
   @PUSHI ch
   @IF_EQ_A "(\0"
      @POPNULL
      @PUSHI depth @ADD 1 @POPI depth
   @ELSE
      @POPNULL
      @PUSHI ch
      @IF_EQ_A "{\0"
         @POPNULL
         @PUSHI depth @ADD 1 @POPI depth
      @ELSE
         @POPNULL
         @PUSHI ch
         @IF_EQ_A ")\0"
            @POPNULL
            @PUSHI depth
            @IF_NOTZERO
               @POPNULL
               @PUSHI depth @SUB 1 @POPI depth
            @ELSE
               @POPNULL
            @ENDIF
         @ELSE
            @POPNULL
            @PUSHI ch
            @IF_EQ_A "}\0"
               @POPNULL
               @PUSHI depth
               @IF_NOTZERO
                  @POPNULL
                  @PUSHI depth @SUB 1 @POPI depth
               @ELSE
                  @POPNULL
               @ENDIF
            @ELSE
               @POPNULL
               @PUSHI ch
               @IF_EQ_A ",\0"
                  @POPNULL
                  @PUSHI depth
                  @IF_ZERO
                     @POPNULL
                     @MV2V ptr result
                     @PUSH 0
                     @JMP FCFindArgCommaDone
                  @ENDIF
                  @POPNULL
               @ELSE
                  @POPNULL
               @ENDIF
            @ENDIF
         @ENDIF
      @ENDIF
   @ENDIF
   @PUSHI ptr @ADD 1 @POPI ptr
   @PUSHII ptr @AND 0xff
@ENDWHILE
:FCFindArgCommaDone
@POPNULL
@PUSHI result
@EndLocals
@POPRETURN
@RET


:FCParseArgList
@PUSHRETURN
@Locals
   @Local inptr
   @Local count
   @Local ch
   @Local done
@POPI inptr
@MA2V 0 count
@MA2V 0 done
@Call(V) FCSkipWhite inptr @POPI inptr
@PUSHII inptr @AND 0xff
@IF_EQ_A ")\0"
   @POPNULL
   @PUSHI inptr @ADD 1 @POPI FCArgEndPtr
   @PUSHI count
   @JMP FCParseArgListDone
@ENDIF
@POPNULL
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCParseLogicalOr inptr @POPI inptr
   @CALL FCPushEvalArg
   @INCI count
   @Call(V) FCSkipWhite inptr @POPI inptr
   @PUSHII inptr @AND 0xff @POPI ch
   @PUSHI ch
   @IF_EQ_A ",\0"
      @POPNULL
      @INCI inptr
   @ELSE
      @POPNULL
      @PUSHI ch
      @IF_EQ_A ")\0"
         @POPNULL
         @PUSHI inptr @ADD 1 @POPI FCArgEndPtr
         @MA2V 1 done
      @ELSE
         @POPNULL
         @PRTLN "ERR expected , or )"
         @MA2V 1 done
         @MV2V inptr FCArgEndPtr
      @ENDIF
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI count
:FCParseArgListDone
@EndLocals
@POPRETURN
@RET

:FCPushEvalArg
@PUSHRETURN
@Locals
   @Local argstr
   @Local argflag
@IF_EQ_AV FC_TYPE_STR EvalType
   @PUSHI EvalStrOwned
   @IF_NOTZERO
      @POPNULL
      @MV2V EvalStrObj argstr
      @MA2V FC_ARG_HEAP argflag
      @MA2V 0 EvalStrOwned
   @ELSE
      @POPNULL
      @MV2V EvalStr argstr
      @MA2V FC_ARG_VAL argflag
   @ENDIF
   @PUSH FC_TYPE_STR
   @PUSHI argstr
   @PUSH 0
   @PUSHI argflag
@ELSE
   @PUSH FC_TYPE_I32
   @PUSHI EvalI32
   @PUSHI EvalI32+2
   @PUSH FC_ARG_VAL
@ENDIF
@CALL FCReleaseEvalString
@EndLocals
@POPRETURN
@RET

:FCReleaseArg
@PUSHRETURN
@Locals
   @Local typev
   @Local low
   @Local high
   @Local flags
@POPI flags
@POPI high
@POPI low
@POPI typev
@PUSHI flags
@IF_EQ_A FC_ARG_HEAP
   @POPNULL
   @PUSHI low
   @IF_NOTZERO
      @POPNULL
      @Call(VV) HeapDeleteObject MainHeapID low @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET


:FCDispatchLazyFunction
@PUSHRETURN
@Locals
   @Local name
   @Local argptr
   @Local closeptr
   @Local result
@POPI closeptr
@POPI argptr
@POPI name
@MA2V 0 result
@Call(VA) strcmp name KwIf
@IF_ZERO
   @POPNULL
   @Call(VV) FCBuiltinIfLazy argptr closeptr
   @MA2V 1 result
   @JMP FCDispatchLazyFunctionDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwBlock
@IF_ZERO
   @POPNULL
   @Call(VV) FCBuiltinBlockLazy argptr closeptr
   @MA2V 1 result
   @JMP FCDispatchLazyFunctionDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwWhile
@IF_ZERO
   @POPNULL
   @Call(VV) FCBuiltinWhileLazy argptr closeptr
   @MA2V 1 result
   @JMP FCDispatchLazyFunctionDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwFor
@IF_ZERO
   @POPNULL
   @Call(VV) FCBuiltinForLazy argptr closeptr
   @MA2V 1 result
   @JMP FCDispatchLazyFunctionDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSwitch
@IF_ZERO
   @POPNULL
   @Call(VV) FCBuiltinSwitchLazy argptr closeptr
   @MA2V 1 result
   @JMP FCDispatchLazyFunctionDone
@ENDIF
@POPNULL
:FCDispatchLazyFunctionDone
@PUSHI result
@EndLocals
@POPRETURN
@RET

:FCBuiltinIfLazy
@PUSHRETURN
@Locals
   @Local argptr
   @Local closeptr
   @Local comma1
   @Local comma2
   @Local save1
   @Local save2
   @Local saveclose
   @Local branchptr
@POPI closeptr
@POPI argptr
@Call(V) FCFindArgComma argptr @POPI comma1
@PUSHI comma1
@IF_ZERO
   @POPNULL @PRTLN "ERR IF expects three args" @MA2V FC_TYPE_EMPTY EvalType @JMP FCBuiltinIfLazyDone
@ENDIF
@POPNULL
@Call(V) FCEvalExpr argptr
@PUSHI EvalType
@IF_NEQ_A FC_TYPE_I32
   @POPNULL @PRTLN "ERR IF condition expects number" @MA2V FC_TYPE_EMPTY EvalType @JMP FCBuiltinIfLazyDone
@ENDIF
@POPNULL
@CALL FCReleaseEvalString
@PUSHI comma1 @ADD 1 @POPI branchptr
@Call(V) FCFindArgComma branchptr @POPI comma2
@PUSHI FCDebugFlag
@IF_NOTZERO
   @POPNULL
   @PRT "DBG IF arg=" @PRTHEXI argptr @PRT " close=" @PRTHEXI closeptr @PRT " c1=" @PRTHEXI comma1 @PRT " c2=" @PRTHEXI comma2 @PRTNL
@ELSE
   @POPNULL
@ENDIF
@PUSHI comma2
@IF_ZERO
   @POPNULL @PRTLN "ERR IF expects three args" @MA2V FC_TYPE_EMPTY EvalType @JMP FCBuiltinIfLazyDone
@ENDIF
@POPNULL
# Lazy IF does not mutate shared statement text; expression parsing stops at commas/paren.
@PUSHI EvalI32 @ORI EvalI32+2
@IF_NOTZERO
   @POPNULL
   @PUSHI FCDebugFlag
   @IF_NOTZERO
      @POPNULL @PRT "DBG IF TRUE branch=" @PRTHEXI comma1 @PRTNL
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI comma1 @ADD 1 @POPI branchptr
   @Call(V) FCEvalExpr branchptr
@ELSE
   @POPNULL
   @PUSHI FCDebugFlag
   @IF_NOTZERO
      @POPNULL @PRT "DBG IF FALSE branch=" @PRTHEXI comma2 @PRTNL
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI comma2 @ADD 1 @POPI branchptr
   @Call(V) FCEvalExpr branchptr
@ENDIF
:FCBuiltinIfLazyDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinBlockLazy
@PUSHRETURN
@Locals
   @Local argptr
   @Local closeptr
   @Local saveclose
   @Local linked
   @Local listptr
@POPI closeptr
@POPI argptr
@PUSHII closeptr @POPI saveclose
@PUSH 0 @POPII closeptr
@MA2V 0 FCReturnFlag
@Call(V) FCCompileStatementList argptr @POPI linked
@Call(V) FCStatementLinkedToList linked @POPI listptr
@Call(V) FCExecCodeList listptr
@PUSHI FCReturnFlag
@IF_ZERO
   @POPNULL
   @MA2V FC_TYPE_EMPTY EvalType
@ELSE
   @POPNULL
@ENDIF
@MA2V 0 FCReturnFlag
@Call(V) FCFreeCodeList listptr
@PUSHI saveclose @POPII closeptr
@EndLocals
@POPRETURN
@RET

:FCBuiltinWhileLazy
@PUSHRETURN
@Locals
   @Local argptr
   @Local closeptr
   @Local comma
   @Local saveclose
   @Local savecomma
   @Local linked
   @Local listptr
   @Local bodyptr
   @Local done
@POPI closeptr
@POPI argptr
@MA2V 0 linked
@MA2V 0 listptr
@MA2V 0 done
@Call(V) FCFindArgComma argptr @POPI comma
@PUSHI comma
@IF_ZERO
   @POPNULL
   @PRTLN "ERR WHILE expects test,body"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinWhileLazyDone
@ENDIF
@POPNULL
@PUSHII closeptr @POPI saveclose
@PUSH 0 @POPII closeptr
@PUSHII comma @POPI savecomma
# FCEvalExpr must only see the test. Without a terminator at this comma it
# continues into the loop body and reports malformed expressions.
@PUSHII comma @AND 0xff00 @PUSHI comma @POPS
@PUSHI comma @ADD 1 @CALL FCSkipWhite @POPI bodyptr
@Call(V) FCCompileStatementList bodyptr @POPI linked
@Call(V) FCStatementLinkedToList linked @POPI listptr
@INCI FCLoopDepth
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCEvalExpr argptr
   @PUSHI EvalType
   @IF_NEQ_A FC_TYPE_I32
      @POPNULL
      @PRTLN "ERR WHILE test expects number"
      @MA2V FC_TYPE_EMPTY EvalType
      @MA2V 1 done
   @ELSE
      @POPNULL
      @PUSHI EvalI32 @ORI EvalI32+2
      @IF_ZERO
         @POPNULL
         @MA2V 1 done
      @ELSE
         @POPNULL
         @Call(V) FCExecCodeList listptr
         @PUSHI FCReturnFlag
         @IF_NOTZERO
            @MA2V 1 done
         @ENDIF
         @POPNULL
         @PUSHI FCBreakDepth
         @IF_NOTZERO
            @POPNULL
            @DECI FCBreakDepth
            @MA2V 1 done
         @ELSE
            @POPNULL
            @PUSHI FCContinueFlag
            @IF_NOTZERO
               @MA2V 0 FCContinueFlag
            @ENDIF
            @POPNULL
         @ENDIF
      @ENDIF
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@DECI FCLoopDepth
@PUSHI FCReturnFlag
@IF_ZERO
   @POPNULL
   @MA2V FC_TYPE_EMPTY EvalType
@ELSE
   @POPNULL
@ENDIF
@Call(V) FCFreeCodeList listptr
@PUSHI savecomma @POPII comma
@PUSHI saveclose @POPII closeptr
:FCBuiltinWhileLazyDone
@EndLocals
@POPRETURN
@RET

:FCCompileInlineBlock
@PUSHRETURN
@Locals
   @Local startptr
   @Local endptr
   @Local scanptr
   @Local stripbrace
   @Local textlen
   @Local text
   @Local linked
   @Local listptr
@POPI endptr
@POPI startptr
@Call(V) FCSkipWhite startptr @POPI startptr
@MA2V 0 stripbrace
@PUSHII startptr @AND 0xff
@IF_EQ_A "{\0"
   @POPNULL
   @INCI startptr
   @Call(V) FCSkipWhite startptr @POPI startptr
   @MA2V 1 stripbrace
@ELSE
   @POPNULL
@ENDIF
@MV2V endptr scanptr
@PUSHI scanptr
@WHILE_GT_V startptr
   @POPNULL
   @PUSHI scanptr @SUB 1 @PUSHS @AND 0xff
   @IF_EQ_A " \0"
      @POPNULL @DECI scanptr
   @ELSE
      @IF_EQ_A "\t\0"
         @POPNULL @DECI scanptr
      @ELSE
         @POPNULL @PUSH 0 @JMP FCInlineTrimDoneLoop
      @ENDIF
   @ENDIF
   @PUSHI scanptr
@ENDWHILE
:FCInlineTrimDoneLoop
@POPNULL
@PUSHI stripbrace
@IF_NOTZERO
   @POPNULL
   @PUSHI scanptr
   @IF_GT_V startptr
      @POPNULL
      @PUSHI scanptr @SUB 1 @PUSHS @AND 0xff
      @IF_EQ_A "}\0"
         @DECI scanptr
      @ENDIF
      @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@PUSHI scanptr @SUBI startptr @POPI textlen
@Call(VV) FCSubStringDup startptr textlen @POPI text
@Call(V) FCCompileStatementList text @POPI linked
@Call(V) FCStatementLinkedToList linked @POPI listptr
@Call(V) FCFreeString text
@PUSHI listptr
@EndLocals
@POPRETURN
@RET

:FCExecInlineBlock
@PUSHRETURN
@Locals
   @Local startptr
   @Local endptr
   @Local listptr
@POPI endptr
@POPI startptr
@Call(VV) FCCompileInlineBlock startptr endptr @POPI listptr
@Call(V) FCExecCodeList listptr
@Call(V) FCFreeCodeList listptr
@EndLocals
@POPRETURN
@RET

:FCBuiltinForLazy
@PUSHRETURN
@Locals
   @Local argptr
   @Local closeptr
   @Local comma1
   @Local comma2
   @Local condptr
   @Local condlen
   @Local condtext
   @Local bodyptr
   @Local initlist
   @Local bodylist
   @Local done
   @Local entered
@POPI closeptr
@POPI argptr
@MA2V 0 initlist
@MA2V 0 bodylist
@MA2V 0 condtext
@MA2V 0 done
@MA2V 0 entered
@Call(V) FCFindArgComma argptr @POPI comma1
@PUSHI comma1
@IF_ZERO
   @POPNULL
   @PRTLN "ERR FOR expects initialize,test,body"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinForLazyCleanup
@ENDIF
@POPNULL
@PUSHI comma1 @ADD 1 @CALL FCSkipWhite @POPI condptr
@Call(V) FCFindArgComma condptr @POPI comma2
@PUSHI comma2
@IF_ZERO
   @POPNULL
   @PRTLN "ERR FOR expects initialize,test,body"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinForLazyCleanup
@ENDIF
@POPNULL
@PUSHI FCDebugFlag
@IF_NOTZERO
   @POPNULL @PRT "DBG FOR commas=" @PRTHEXI comma1 @PRT "," @PRTHEXI comma2 @PRTNL
@ELSE
   @POPNULL
@ENDIF
@Call(VV) FCCompileInlineBlock argptr comma1 @POPI initlist
@PUSHI FCDebugFlag
@IF_NOTZERO
   @POPNULL @PRT "DBG FOR init=" @PRTHEXI initlist @PRTNL
@ELSE
   @POPNULL
@ENDIF
@PUSHI comma2 @SUBI condptr @POPI condlen
@Call(VV) FCSubStringDup condptr condlen @POPI condtext
@Call(V) FCTrimRight condtext
@PUSHI comma2 @ADD 1 @POPI bodyptr
@Call(VV) FCCompileInlineBlock bodyptr closeptr @POPI bodylist
@PUSHI FCDebugFlag
@IF_NOTZERO
   @POPNULL @PRT "DBG FOR test=" @PRTSI condtext @PRT " body=" @PRTHEXI bodylist @PRTNL
@ELSE
   @POPNULL
@ENDIF
@Call(V) FCExecCodeList initlist
@PUSHI FCReturnFlag
@IF_NOTZERO
   @POPNULL
   @JMP FCBuiltinForLazyCleanup
@ENDIF
@POPNULL
@INCI FCLoopDepth
@MA2V 1 entered
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCEvalExpr condtext
   @PUSHI EvalType
   @IF_NEQ_A FC_TYPE_I32
      @POPNULL
      @PRTLN "ERR FOR test expects number"
      @MA2V FC_TYPE_EMPTY EvalType
      @MA2V 1 done
   @ELSE
      @POPNULL
      @PUSHI EvalI32 @ORI EvalI32+2
      @IF_ZERO
         @POPNULL
         @MA2V 1 done
      @ELSE
         @POPNULL
         @Call(V) FCExecCodeList bodylist
         @PUSHI FCReturnFlag
         @IF_NOTZERO
            @MA2V 1 done
         @ENDIF
         @POPNULL
         @PUSHI FCBreakDepth
         @IF_NOTZERO
            @POPNULL
            @DECI FCBreakDepth
            @MA2V 1 done
         @ELSE
            @POPNULL
            @PUSHI FCContinueFlag
            @IF_NOTZERO
               @MA2V 0 FCContinueFlag
            @ENDIF
            @POPNULL
         @ENDIF
      @ENDIF
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
:FCBuiltinForLazyCleanup
@PUSHI entered
@IF_NOTZERO
   @POPNULL @DECI FCLoopDepth
@ELSE
   @POPNULL
@ENDIF
@PUSHI FCReturnFlag
@IF_ZERO
   @POPNULL @MA2V FC_TYPE_EMPTY EvalType
@ELSE
   @POPNULL
@ENDIF
@PUSHI initlist
@IF_NOTZERO
   @POPNULL @Call(V) FCFreeCodeList initlist
@ELSE
   @POPNULL
@ENDIF
@PUSHI bodylist
@IF_NOTZERO
   @POPNULL @Call(V) FCFreeCodeList bodylist
@ELSE
   @POPNULL
@ENDIF
@Call(V) FCFreeString condtext
@EndLocals
@POPRETURN
@RET

:FCBuiltinSwitchLazy
@PUSHRETURN
@Locals
   @Local argptr
   @Local closeptr
   @Local selectorend
   @Local cursor
   @Local caseend
   @Local resultptr
   @Local resultend
   @Local selecttype
   @Local selectlow
   @Local selecthigh
   @Local selectstr
   @Local matched
   @Local done
@POPI closeptr
@POPI argptr
@MA2V 0 done
@MA2V 0 matched
@Call(V) FCFindArgComma argptr @POPI selectorend
@PUSHI selectorend
@IF_ZERO
   @POPNULL
   @PRTLN "ERR SWITCH expects value,cases,default"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinSwitchLazyDone
@ENDIF
@POPNULL
@Call(V) FCEvalExpr argptr
@MV2V EvalType selecttype
@MV2V EvalI32 selectlow
@MV2V EvalI32+2 selecthigh
@MV2V EvalStr selectstr
@PUSHI selecttype
@IF_EQ_A FC_TYPE_I32
   @POPNULL
@ELSE
   @IF_EQ_A FC_TYPE_STR
      @POPNULL
   @ELSE
      @POPNULL
      @PRTLN "ERR SWITCH value expects number or string"
      @MA2V FC_TYPE_EMPTY EvalType
      @JMP FCBuiltinSwitchLazyDone
   @ENDIF
@ENDIF
@PUSHI selectorend @ADD 1 @CALL FCSkipWhite @POPI cursor
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(V) FCFindArgComma cursor @POPI caseend
   @PUSHI caseend
   @IF_ZERO
      @POPNULL
      @Call(VV) FCExecInlineBlock cursor closeptr
      @MA2V 1 done
   @ELSE
      @POPNULL
      @PUSHI caseend @ADD 1 @CALL FCSkipWhite @POPI resultptr
      @Call(V) FCFindArgComma resultptr @POPI resultend
      @PUSHI resultend
      @IF_ZERO
         @POPNULL
         @PRTLN "ERR SWITCH case missing statement or default"
         @MA2V FC_TYPE_EMPTY EvalType
         @MA2V 1 done
      @ELSE
         @POPNULL
         @Call(V) FCEvalExpr cursor
         @MA2V 0 matched
         @PUSHI EvalType
         @IF_EQ_V selecttype
            @POPNULL
            @PUSHI selecttype
            @IF_EQ_A FC_TYPE_I32
               @POPNULL
               @MA2V 1 matched
               @PUSHI EvalI32 @XORI selectlow
               @IF_NOTZERO
                  @MA2V 0 matched
               @ENDIF
               @POPNULL
               @PUSHI EvalI32+2 @XORI selecthigh
               @IF_NOTZERO
                  @MA2V 0 matched
               @ENDIF
               @POPNULL
            @ELSE
               @POPNULL
               @Call(VV) FCStrEq selectstr EvalStr @POPI matched
            @ENDIF
         @ELSE
            @POPNULL
         @ENDIF
         @PUSHI matched
         @IF_NOTZERO
            @POPNULL
            @Call(VV) FCExecInlineBlock resultptr resultend
            @MA2V 1 done
         @ELSE
            @POPNULL
            @PUSHI resultend @ADD 1 @CALL FCSkipWhite @POPI cursor
         @ENDIF
      @ENDIF
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
@PUSHI FCReturnFlag
@IF_ZERO
   @POPNULL @MA2V FC_TYPE_EMPTY EvalType
@ELSE
   @POPNULL
@ENDIF
:FCBuiltinSwitchLazyDone
@EndLocals
@POPRETURN
@RET

:FCDispatchFunctionParsed
@PUSHRETURN
@Locals
   @Local name
   @Local result
@POPI name
@MA2V 0 result
@Call(V) FCDispatchBuiltinParsed name @POPI result
@PUSHI result
@IF_ZERO
   @POPNULL
   @Call(V) FCDispatchUserFunctionParsed name @POPI result
@ELSE
   @POPNULL
@ENDIF
@PUSHI result
@EndLocals
@POPRETURN
@RET

:FCDispatchUserFunctionParsed
@PUSHRETURN
@Locals
   @Local name
   @Local argcount
   @Local slot
   @Local valptr
   @Local typev
   @Local funcptr
   @Local ok
@POPI name
@POPI argcount
@Call(V) FCFindSlot name @POPI slot
@PUSHI slot
@IF_ZERO
   @POPNULL
   @PRTLN "ERR unknown function"
   @Call(V) FCDiscardArgs argcount
   @MA2V FC_TYPE_EMPTY EvalType
   @PUSH 1
   @JMP FCDispatchUserFunctionParsedDone
@ENDIF
@POPNULL
@PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI valptr
@PUSHII valptr @AND 0xff @POPI typev
@PUSHI typev
@IF_NEQ_A FC_TYPE_FUNC
   @POPNULL
   @PRTLN "ERR variable is not a function"
   @Call(V) FCDiscardArgs argcount
   @MA2V FC_TYPE_EMPTY EvalType
   @PUSH 1
   @JMP FCDispatchUserFunctionParsedDone
@ENDIF
@POPNULL
@PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI funcptr
@Call(VV) FCInvokeFunction funcptr argcount @POPI ok
@PUSHI ok
:FCDispatchUserFunctionParsedDone
@EndLocals
@POPRETURN
@RET

:FCDispatchBuiltinParsed
@PUSHRETURN
@Locals
   @Local name
   @Local result
@POPI name
@MA2V 0 result
@Call(VA) strcmp name KwAbs
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinAbsParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwMin
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinMinParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwLen
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinLenParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwVal
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinValParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwStr
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinStrParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwChr
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinChrParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSplit
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSplitParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwWrite
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinWriteParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwInput
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinInputParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwInputInt
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinInputIntParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwGetKey
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinGetKeyParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwTTYRaw
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinTTYRawParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwTTYCooked
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinTTYCookedParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwGfxInit
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinGfxInitParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwGfxClear
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinGfxClearParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwPixel
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinPixelParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwLine
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinLineParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwRect
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinRectParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwPalette
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinPaletteParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwGfxFlip
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinGfxFlipParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSpriteSize
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSpriteSizeParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSpriteDef
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSpriteDefParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSpriteSet
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSpriteSetParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSpriteMove
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSpriteMoveParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSpriteHide
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSpriteHideParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSpriteFrame
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSpriteFrameParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSpriteAttr
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSpriteAttrParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSpriteMagnify
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinSpriteMagnifyParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwComment
@IF_ZERO
   @POPNULL
   @CALL FCBuiltinCommentParsed
   @MA2V 1 result
   @JMP FCDispatchBuiltinParsedDone
@ENDIF
@POPNULL
:FCDispatchBuiltinParsedDone
@PUSHI result
@EndLocals
@POPRETURN
@RET

:FCDispatchFunction
@PUSHRETURN
@Locals
   @Local name
   @Local argptr
   @Local result
@POPI argptr
@POPI name
@MA2V 0 result
@Call(VV) FCDispatchBuiltin name argptr @POPI result
@PUSHI result
@IF_ZERO
   @POPNULL
   @Call(VV) FCDispatchUserFunction name argptr @POPI result
@ELSE
   @POPNULL
@ENDIF
@PUSHI result
@EndLocals
@POPRETURN
@RET

:FCDispatchUserFunction
# Placeholder hook for the future DEFUN label table.
@POPNULL
@POPNULL
@PUSH 0
@RET

:FCDispatchBuiltin
@PUSHRETURN
@Locals
   @Local name
   @Local argptr
   @Local result
@POPI argptr
@POPI name
@MA2V 0 result
@Call(VA) strcmp name KwAbs
@IF_ZERO
   @POPNULL
   @Call(V) FCBuiltinAbs argptr
   @MA2V 1 result
   @JMP FCDispatchBuiltinDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwMin
@IF_ZERO
   @POPNULL
   @Call(V) FCBuiltinMin argptr
   @MA2V 1 result
   @JMP FCDispatchBuiltinDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwLen
@IF_ZERO
   @POPNULL
   @Call(V) FCBuiltinLen argptr
   @MA2V 1 result
   @JMP FCDispatchBuiltinDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwVal
@IF_ZERO
   @POPNULL
   @Call(V) FCBuiltinVal argptr
   @MA2V 1 result
   @JMP FCDispatchBuiltinDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwStr
@IF_ZERO
   @POPNULL
   @Call(V) FCBuiltinStr argptr
   @MA2V 1 result
   @JMP FCDispatchBuiltinDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwSplit
@IF_ZERO
   @POPNULL
   @Call(V) FCBuiltinSplit argptr
   @MA2V 1 result
   @JMP FCDispatchBuiltinDone
@ENDIF
@POPNULL
@Call(VA) strcmp name KwComment
@IF_ZERO
   @POPNULL
   @Call(V) FCBuiltinComment argptr
   @MA2V 1 result
   @JMP FCDispatchBuiltinDone
@ENDIF
@POPNULL
:FCDispatchBuiltinDone
@PUSHI result
@EndLocals
@POPRETURN
@RET


:FCDiscardArgs
@PUSHRETURN
@Locals
   @Local count
   @Local idx
@POPI count
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V count
   @POPNULL
   @CALL FCReleaseArg
   @INCI idx
   @PUSHI idx
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET

:FCBuiltinAbsParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
@POPI count
@PUSHI count
@IF_NEQ_A 1
   @POPNULL
   @PRTLN "ERR ABS expects one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinAbsParsedDone
@ENDIF
@POPNULL
@POPI4 flags high low typev
@PUSHI typev
@IF_EQ_A FC_TYPE_I32
   @POPNULL
   @MV2V low EvalI32
   @MV2V high EvalI32+2
   @PUSHI EvalI32+2 @AND 0x8000
   @IF_NOTZERO
      @POPNULL
      @Call32(V) COMP232 EvalI32
      @POP32I(V) EvalI32
   @ELSE
      @POPNULL
   @ENDIF
   @MA2V FC_TYPE_I32 EvalType
@ELSE
   @POPNULL
   @PRTLN "ERR ABS expects number"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
:FCBuiltinAbsParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinMinParsed
@PUSHRETURN
@Locals
   @Local count
   @Local idx
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local bestlow
   @Local besthigh
   @Local valid
@POPI count
@MA2V 1 valid
@PUSHI count
@IF_ZERO
   @POPNULL
   @PRTLN "ERR MIN expects args"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinMinParsedDone
@ENDIF
@POPNULL
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V count
   @POPNULL
   @POPI4 flags high low typev
   @PUSHI typev
   @IF_EQ_A FC_TYPE_I32
      @POPNULL
      @PUSHI idx
      @IF_ZERO
         @POPNULL
         @MV2V low bestlow
         @MV2V high besthigh
      @ELSE
         @POPNULL
         @Call32(VV) CMP32S low bestlow
         @IF32_LT
            @MV2V low bestlow
            @MV2V high besthigh
         @ENDIF
      @ENDIF
   @ELSE
      @POPNULL
      @PRTLN "ERR MIN expects numbers"
      @MA2V 0 valid
   @ENDIF
   @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
   @INCI idx
   @PUSHI idx
@ENDWHILE
@POPNULL
@PUSHI valid
@IF_NOTZERO
   @POPNULL
   @MV2V bestlow EvalI32
   @MV2V besthigh EvalI32+2
   @MA2V FC_TYPE_I32 EvalType
@ELSE
   @POPNULL
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
:FCBuiltinMinParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinLenParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
@POPI count
@PUSHI count
@IF_NEQ_A 1
   @POPNULL
   @PRTLN "ERR LEN expects one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinLenParsedDone
@ENDIF
@POPNULL
@POPI4 flags high low typev
@PUSHI typev
@IF_EQ_A FC_TYPE_STR
   @POPNULL
   @Call(V) strlen low @POPI EvalI32
   @MA2V 0 EvalI32+2
   @MA2V FC_TYPE_I32 EvalType
@ELSE
   @POPNULL
   @PRTLN "ERR LEN expects string"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
:FCBuiltinLenParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinValParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
@POPI count
@PUSHI count
@IF_NEQ_A 1
   @POPNULL
   @PRTLN "ERR VAL expects one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinValParsedDone
@ENDIF
@POPNULL
@POPI4 flags high low typev
@PUSHI typev
@IF_EQ_A FC_TYPE_STR
   @POPNULL
   @Call(V) stoi32 low @POP32I(V) EvalI32
   @MA2V FC_TYPE_I32 EvalType
@ELSE
   @POPNULL
   @PRTLN "ERR VAL expects string"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
:FCBuiltinValParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinStrParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
@POPI count
@PUSHI count
@IF_NEQ_A 1
   @POPNULL
   @PRTLN "ERR STR$ expects one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinStrParsedDone
@ENDIF
@POPNULL
@POPI4 flags high low typev
@PUSHI typev
@IF_EQ_A FC_TYPE_I32
   @POPNULL
   @MV2V low EvalI32
   @MV2V high EvalI32+2
   @Call(AVVA) i32tos PrintBuff EvalI32 EvalI32+2 10
   @Call(A) FCStringDup PrintBuff @POPI EvalStr
   @MV2V EvalStr EvalStrObj
   @MA2V 1 EvalStrOwned
   @MA2V FC_TYPE_STR EvalType
@ELSE
   @POPNULL
   @PRTLN "ERR STR$ expects number"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
:FCBuiltinStrParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinChrParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local charstr
@POPI count
@PUSHI count
@IF_NEQ_A 1
   @POPNULL
   @PRTLN "ERR CHR$ expects one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinChrParsedDone
@ENDIF
@POPNULL
@POPI4 flags high low typev
@PUSHI typev
@IF_NEQ_A FC_TYPE_I32
   @POPNULL
   @PRTLN "ERR CHR$ expects number"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinChrParsedRelease
@ENDIF
@POPNULL
@PUSHI high
@IF_NOTZERO
   @POPNULL
   @PRTLN "ERR CHR$ code must be 0..255"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinChrParsedRelease
@ENDIF
@POPNULL
@PUSHI low
@IF_UGE_A 256
   @POPNULL
   @PRTLN "ERR CHR$ code must be 0..255"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinChrParsedRelease
@ENDIF
@POPNULL
@PUSHI MainHeapID @PUSH 2 @CALL HeapNewObject @POPI charstr
@PUSHI low @POPII charstr
# @POPII writes the character byte and its zero high byte together. A second
# word store at charstr+1 would extend beyond this two-byte heap object.
@MV2V charstr EvalStr
@MV2V charstr EvalStrObj
@MA2V 1 EvalStrOwned
@MA2V FC_TYPE_STR EvalType
@MA2V 0 EvalI32
@MA2V 0 EvalI32+2
:FCBuiltinChrParsedRelease
@PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
:FCBuiltinChrParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinWriteParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
@POPI count
@PUSHI count
@IF_NEQ_A 1
   @POPNULL
   @PRTLN "ERR WRITE expects one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinWriteParsedDone
@ENDIF
@POPNULL
@POPI4 flags high low typev
@PUSHI typev
@IF_EQ_A FC_TYPE_STR
   @POPNULL
   @PRTSI low
@ELSE
   @POPNULL
   @PRTLN "ERR WRITE expects string"
@ENDIF
@MA2V FC_TYPE_EMPTY EvalType
@PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
:FCBuiltinWriteParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinSplitParsed
@PUSHRETURN
@Locals
   @Local count
   @Local type3
   @Local low3
   @Local high3
   @Local flags3
   @Local type2
   @Local low2
   @Local high2
   @Local flags2
   @Local type1
   @Local low1
   @Local high1
   @Local flags1
   @Local slen
   @Local start
   @Local stop
   @Local outlen
@POPI count
@PUSHI count
@IF_NEQ_A 3
   @POPNULL
   @PRTLN "ERR SPLIT expects three args"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinSplitParsedDone
@ENDIF
@POPNULL
@POPI4 flags3 high3 low3 type3
@POPI4 flags2 high2 low2 type2
@POPI4 flags1 high1 low1 type1
@PUSHI type1
@IF_EQ_A FC_TYPE_STR
   @POPNULL
   @PUSHI type2
   @IF_EQ_A FC_TYPE_I32
      @POPNULL
      @PUSHI type3
      @IF_EQ_A FC_TYPE_I32
         @POPNULL
         @MV2V low2 start
         @MV2V low3 stop
         @Call(V) strlen low1 @POPI slen
         @PUSHI start
         @IF_LT_A 1
            @POPNULL
            @Call(VA) FCSubStringDup low1 0 @POPI EvalStr
            @MV2V EvalStr EvalStrObj
            @JMP FCSplitParsedMade
         @ENDIF
         @POPNULL
         @PUSHI stop
         @IF_LT_V start
            @POPNULL
            @Call(VA) FCSubStringDup low1 0 @POPI EvalStr
            @MV2V EvalStr EvalStrObj
            @JMP FCSplitParsedMade
         @ENDIF
         @POPNULL
         @PUSHI start
         @IF_GT_V slen
            @POPNULL
            @Call(VA) FCSubStringDup low1 0 @POPI EvalStr
            @MV2V EvalStr EvalStrObj
            @JMP FCSplitParsedMade
         @ENDIF
         @POPNULL
         @PUSHI stop
         @IF_GT_V slen
            @POPNULL
            @MV2V slen stop
         @ELSE
            @POPNULL
         @ENDIF
         @PUSHI stop @SUBI start @ADD 1 @POPI outlen
         @PUSHI low1 @ADDI start @SUB 1 @PUSHI outlen @CALL FCSubStringDup @POPI EvalStr
         @MV2V EvalStr EvalStrObj
         :FCSplitParsedMade
         @MA2V 1 EvalStrOwned
         @MA2V FC_TYPE_STR EvalType
      @ELSE
         @POPNULL
         @PRTLN "ERR SPLIT indexes must be numbers"
         @MA2V FC_TYPE_EMPTY EvalType
      @ENDIF
   @ELSE
      @POPNULL
      @PRTLN "ERR SPLIT indexes must be numbers"
      @MA2V FC_TYPE_EMPTY EvalType
   @ENDIF
@ELSE
   @POPNULL
   @PRTLN "ERR SPLIT expects string"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@PUSHI type3 @PUSHI low3 @PUSHI high3 @PUSHI flags3 @CALL FCReleaseArg
@PUSHI type2 @PUSHI low2 @PUSHI high2 @PUSHI flags2 @CALL FCReleaseArg
@PUSHI type1 @PUSHI low1 @PUSHI high1 @PUSHI flags1 @CALL FCReleaseArg
:FCBuiltinSplitParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinCommentParsed
@JMP FCBuiltinCommentParsedBody

:FCBuiltinInputParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
@POPI count
@PUSHI count
@IF_GT_A 1
   @POPNULL
   @PRTLN "ERR INPUT expects zero or one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinInputParsedDone
@ENDIF
@POPNULL
@PUSHI count
@IF_EQ_A 1
   @POPNULL
   @POPI4 flags high low typev
   @PUSHI typev
   @IF_NEQ_A FC_TYPE_STR
      @POPNULL
      @PRTLN "ERR INPUT prompt expects string"
      @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
      @MA2V FC_TYPE_EMPTY EvalType
      @JMP FCBuiltinInputParsedDone
   @ENDIF
   @POPNULL
   @PRTSI low
   @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
@ELSE
   @POPNULL
@ENDIF
@CALL FCReadLine @POPI EvalStr
@MV2V EvalStr EvalStrObj
@MA2V 1 EvalStrOwned
@MA2V FC_TYPE_STR EvalType
@MA2V 0 EvalI32
@MA2V 0 EvalI32+2
:FCBuiltinInputParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinInputIntParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local lineptr
@POPI count
@PUSHI count
@IF_GT_A 1
   @POPNULL
   @PRTLN "ERR INPUTINT expects zero or one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinInputIntParsedDone
@ENDIF
@POPNULL
@PUSHI count
@IF_EQ_A 1
   @POPNULL
   @POPI4 flags high low typev
   @PUSHI typev
   @IF_NEQ_A FC_TYPE_STR
      @POPNULL
      @PRTLN "ERR INPUTINT prompt expects string"
      @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
      @MA2V FC_TYPE_EMPTY EvalType
      @JMP FCBuiltinInputIntParsedDone
   @ENDIF
   @POPNULL
   @PRTSI low
   @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
@ELSE
   @POPNULL
@ENDIF
@CALL FCReadLine @POPI lineptr
@Call(V) stoi32 lineptr @POP32I(V) EvalI32
@Call(V) FCFreeString lineptr
@MA2V FC_TYPE_I32 EvalType
@MA2V 0 EvalStr
@MA2V 0 EvalStrObj
@MA2V 0 EvalStrOwned
:FCBuiltinInputIntParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinGetKeyParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local waitflag
   @Local keylen
@POPI count
@MA2V 1 waitflag
@PUSHI count
@IF_GT_A 1
   @POPNULL
   @PRTLN "ERR GETKEY expects zero or one arg"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinGetKeyParsedDone
@ENDIF
@POPNULL
@PUSHI count
@IF_EQ_A 1
   @POPNULL
   @POPI4 flags high low typev
   @PUSHI typev
   @IF_NEQ_A FC_TYPE_I32
      @POPNULL
      @PRTLN "ERR GETKEY wait flag expects number"
      @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
      @MA2V FC_TYPE_EMPTY EvalType
      @JMP FCBuiltinGetKeyParsedDone
   @ENDIF
   @POPNULL
   @PUSHI low @ORI high @POPI waitflag
   @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
@ELSE
   @POPNULL
@ENDIF
@PUSHI waitflag
@IF_NOTZERO
   @POPNULL
   @READC FCKeyInput
@ELSE
   @POPNULL
   @READCNW FCKeyInput
@ENDIF
@MA2V 0 keylen
@PUSHI FCKeyInput @AND 0xff
@IF_NOTZERO
   @POPNULL
   @MA2V 1 keylen
@ELSE
   @POPNULL
@ENDIF
@PUSH FCKeyInput @PUSHI keylen @CALL FCSubStringDup @POPI EvalStr
@MV2V EvalStr EvalStrObj
@MA2V 1 EvalStrOwned
@MA2V FC_TYPE_STR EvalType
@MA2V 0 EvalI32
@MA2V 0 EvalI32+2
:FCBuiltinGetKeyParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinTTYRawParsed
@PUSHRETURN
@Locals
   @Local count
@POPI count
@PUSHI count
@IF_NOTZERO
   @POPNULL
   @PRTLN "ERR TTYRAW expects no args"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinTTYRawParsedDone
@ENDIF
@POPNULL
@TTYRAW
@TTYNOECHO
@MA2V FC_TYPE_EMPTY EvalType
:FCBuiltinTTYRawParsedDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinTTYCookedParsed
@PUSHRETURN
@Locals
   @Local count
@POPI count
@PUSHI count
@IF_NOTZERO
   @POPNULL
   @PRTLN "ERR TTYCOOKED expects no args"
   @Call(V) FCDiscardArgs count
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinTTYCookedParsedDone
@ENDIF
@POPNULL
@TTYRAWOFF
@TTYECHO
@MA2V FC_TYPE_EMPTY EvalType
:FCBuiltinTTYCookedParsedDone
@EndLocals
@POPRETURN
@RET

# Graphics primitives use ES=FC only for the duration of a device operation.
M FCG_MUL120I @PUSHI %1 @SHLN 3 @DUP @SHLN 4 @SWP @SUBS

:FCGraphicsEnter
@SGET SegES @POPI FCGraphicsSavedES
@PUSH 0xfc @SSET SegES
@RET

:FCGraphicsLeave
@PUSHI FCGraphicsSavedES @SSET SegES
@RET

# ArgValid(type,low,high,max) accepts a nonnegative integer <= max.
:FCGraphicsArgValid
@PUSHRETURN
@Locals
   @Local typev
   @Local low
   @Local high
   @Local max
   @POPI4 max high low typev
   @PUSHI typev
   @IF_EQ_A FC_TYPE_I32
      @POPNULL
      @PUSHI high
      @IF_ZERO
         @POPNULL
         @PUSHI low
         @IF_ULE_V max
            @POPNULL
            @PUSH 1
         @ELSE
            @POPNULL
            @PUSH 0
         @ENDIF
      @ELSE
         @POPNULL
         @PUSH 0
      @ENDIF
   @ELSE
      @POPNULL
      @PUSH 0
   @ENDIF
@EndLocals
@POPRETURN
@RET

# PixelRaw(x,y,color), caller has already checked bounds and selected ES=FC.
:FCGraphicsPixelRaw
@PUSHRETURN
@Locals
   @Local x
   @Local y
   @Local color
   @Local address
   @Local packed
   @POPI3 color y x
   @FCG_MUL120I y
   @PUSHI x @SHRN 1 @ADDS
   @ADDI FCGraphicsDrawPage
   @POPI address
   @PUSHI address @ESO @PUSHS @POPI packed
   @PUSHI x @AND 1
   @IF_ZERO
      @POPNULL
      @PUSH 0xff0f @ANDI packed
      @PUSHI color @AND 0x000f @SHLN 4 @ORS
   @ELSE
      @POPNULL
      @PUSH 0xfff0 @ANDI packed
      @PUSHI color @AND 0x000f @ORS
   @ENDIF
   @PUSHI address @ESO @POPS
@EndLocals
@POPRETURN
@RET

# ClearRaw(color), caller has already selected ES=FC.
:FCGraphicsClearRaw
@PUSHRETURN
@Locals
   @Local color
   @Local pattern
   @Local index
   @Local address
   @POPI color
   @PUSHI color @DUP @SHLN 4 @ORS @DUP @SHLN 8 @ORS @POPI pattern
   @MA2V FCGraphicsDrawPage address
   @ForIA2B index 0 0x2d00
      @PUSHI pattern @PUSHI address @ESO @POPS
      @INC2I address
   @Next index
@EndLocals
@POPRETURN
@RET

# LineRaw(x1,y1,x2,y2,color): integer Bresenham, inclusive endpoints.
:FCGraphicsLineRaw
@PUSHRETURN
@Locals
   @Local x1
   @Local y1
   @Local x2
   @Local y2
   @Local color
   @Local cx
   @Local cy
   @Local dx
   @Local dy
   @Local sx
   @Local sy
   @Local err
   @Local e2
   @POPI5 color y2 x2 y1 x1
   @MV2V x1 cx
   @MV2V y1 cy
   @PUSHI x2 @SUBI x1 @POPI dx
   @MA2V 1 sx
   @PUSHI dx
   @IF_NEG
      @POPNULL
      @PUSH 0 @SUBI dx @POPI dx
      @MA2V -1 sx
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI y2 @SUBI y1 @POPI dy
   @MA2V 1 sy
   @PUSHI dy
   @IF_NEG
      @POPNULL
      @PUSH 0 @SUBI dy @POPI dy
      @MA2V -1 sy
   @ELSE
      @POPNULL
   @ENDIF
   @PUSH 0 @SUBI dy @POPI dy
   @PUSHI dx @ADDI dy @POPI err
   :FCGraphicsLineLoop
   @Call(VVV) FCGraphicsPixelRaw cx cy color
   @PUSHI cx
   @IF_EQ_V x2
      @POPNULL
      @PUSHI cy
      @IF_EQ_V y2
         @POPNULL
         @JMP FCGraphicsLineDone
      @ELSE
         @POPNULL
      @ENDIF
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI err @SHLN 1 @POPI e2
   @PUSHI e2
   @IF_GE_V dy
      @POPNULL
      @PUSHI err @ADDI dy @POPI err
      @PUSHI cx @ADDI sx @POPI cx
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI e2
   @IF_LE_V dx
      @POPNULL
      @PUSHI err @ADDI dx @POPI err
      @PUSHI cy @ADDI sy @POPI cy
   @ELSE
      @POPNULL
   @ENDIF
   @JMP FCGraphicsLineLoop
   :FCGraphicsLineDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinGfxInitParsed
@PUSHRETURN
@Locals
   @Local count
@POPI count
@PUSHI count
@IF_ZERO
   @POPNULL
   @CALL FCGraphicsEnter
   @PUSH 0 @PUSH 0xf802 @ESO @POPS
   @PUSH 0x0040 @PUSH 0xf804 @ESO @POPS
   @MA2V 0x5a00 FCGraphicsDrawPage
   @MA2V 1 FCGraphicsReady
   @CALL FCGraphicsLeave
@ELSE
   @POPNULL
   @PRTLN "ERR GFXINIT expects no args"
   @Call(V) FCDiscardArgs count
@ENDIF
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET

:FCBuiltinGfxClearParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local valid
@POPI count
@PUSHI count
@IF_NEQ_A 1
   @POPNULL
   @PRTLN "ERR GCLEAR expects one color index"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinGfxClearDone
@ENDIF
@POPNULL
@POPI4 flags high low typev
@Call(VVVA) FCGraphicsArgValid typev low high 15 @POPI valid
@PUSHI valid
@IF_NOTZERO
   @POPNULL
   @PUSHI FCGraphicsReady
   @IF_NOTZERO
      @POPNULL
      @CALL FCGraphicsEnter
      @PUSHI low @CALL FCGraphicsClearRaw
      @CALL FCGraphicsLeave
   @ELSE
      @POPNULL
      @PRTLN "ERR call GFXINIT first"
   @ENDIF
@ELSE
   @POPNULL
   @PRTLN "ERR GCLEAR expects color 0..15"
@ENDIF
@PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
:FCBuiltinGfxClearDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET

:FCBuiltinPixelParsed
@PUSHRETURN
@Locals
   @Local count
   @Local type3
   @Local low3
   @Local high3
   @Local flags3
   @Local type2
   @Local low2
   @Local high2
   @Local flags2
   @Local type1
   @Local low1
   @Local high1
   @Local flags1
   @Local valid
@POPI count
@PUSHI count
@IF_NEQ_A 3
   @POPNULL
   @PRTLN "ERR PIXEL expects x,y,color"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinPixelDone
@ENDIF
@POPNULL
@POPI4 flags3 high3 low3 type3
@POPI4 flags2 high2 low2 type2
@POPI4 flags1 high1 low1 type1
@MA2V 1 valid
@Call(VVVA) FCGraphicsArgValid type1 low1 high1 239 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinPixelBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type2 low2 high2 191 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinPixelBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type3 low3 high3 15 @POPI valid
@PUSHI valid
@IF_ZERO
   @POPNULL
   :FCBuiltinPixelBadArgs
   @PRTLN "ERR PIXEL expects x 0..239, y 0..191, color 0..15"
@ELSE
   @POPNULL
   @PUSHI FCGraphicsReady
   @IF_NOTZERO
      @POPNULL
      @CALL FCGraphicsEnter
      @Call(VVV) FCGraphicsPixelRaw low1 low2 low3
      @CALL FCGraphicsLeave
   @ELSE
      @POPNULL
      @PRTLN "ERR call GFXINIT first"
   @ENDIF
@ENDIF
@PUSHI type3 @PUSHI low3 @PUSHI high3 @PUSHI flags3 @CALL FCReleaseArg
@PUSHI type2 @PUSHI low2 @PUSHI high2 @PUSHI flags2 @CALL FCReleaseArg
@PUSHI type1 @PUSHI low1 @PUSHI high1 @PUSHI flags1 @CALL FCReleaseArg
:FCBuiltinPixelDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET

:FCBuiltinLineParsed
@PUSHRETURN
@Locals
   @Local count
   @Local type5
   @Local low5
   @Local high5
   @Local flags5
   @Local type4
   @Local low4
   @Local high4
   @Local flags4
   @Local type3
   @Local low3
   @Local high3
   @Local flags3
   @Local type2
   @Local low2
   @Local high2
   @Local flags2
   @Local type1
   @Local low1
   @Local high1
   @Local flags1
   @Local valid
@POPI count
@PUSHI count
@IF_NEQ_A 5
   @POPNULL
   @PRTLN "ERR LINE expects x1,y1,x2,y2,color"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinLineDone
@ENDIF
@POPNULL
@POPI4 flags5 high5 low5 type5
@POPI4 flags4 high4 low4 type4
@POPI4 flags3 high3 low3 type3
@POPI4 flags2 high2 low2 type2
@POPI4 flags1 high1 low1 type1
@Call(VVVA) FCGraphicsArgValid type1 low1 high1 239 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinLineBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type2 low2 high2 191 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinLineBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type3 low3 high3 239 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinLineBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type4 low4 high4 191 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinLineBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type5 low5 high5 15 @POPI valid
@PUSHI valid
@IF_ZERO
   @POPNULL
   :FCBuiltinLineBadArgs
   @PRTLN "ERR LINE coordinates or color out of range"
@ELSE
   @POPNULL
   @PUSHI FCGraphicsReady
   @IF_NOTZERO
      @POPNULL
      @CALL FCGraphicsEnter
      @Call(VVVVV) FCGraphicsLineRaw low1 low2 low3 low4 low5
      @CALL FCGraphicsLeave
   @ELSE
      @POPNULL
      @PRTLN "ERR call GFXINIT first"
   @ENDIF
@ENDIF
@PUSHI type5 @PUSHI low5 @PUSHI high5 @PUSHI flags5 @CALL FCReleaseArg
@PUSHI type4 @PUSHI low4 @PUSHI high4 @PUSHI flags4 @CALL FCReleaseArg
@PUSHI type3 @PUSHI low3 @PUSHI high3 @PUSHI flags3 @CALL FCReleaseArg
@PUSHI type2 @PUSHI low2 @PUSHI high2 @PUSHI flags2 @CALL FCReleaseArg
@PUSHI type1 @PUSHI low1 @PUSHI high1 @PUSHI flags1 @CALL FCReleaseArg
:FCBuiltinLineDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET

:FCBuiltinRectParsed
@PUSHRETURN
@Locals
   @Local count
   @Local type5
   @Local low5
   @Local high5
   @Local flags5
   @Local type4
   @Local low4
   @Local high4
   @Local flags4
   @Local type3
   @Local low3
   @Local high3
   @Local flags3
   @Local type2
   @Local low2
   @Local high2
   @Local flags2
   @Local type1
   @Local low1
   @Local high1
   @Local flags1
   @Local valid
   @Local right
   @Local bottom
@POPI count
@PUSHI count
@IF_NEQ_A 5
   @POPNULL
   @PRTLN "ERR RECT expects x,y,width,height,color"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinRectDone
@ENDIF
@POPNULL
@POPI4 flags5 high5 low5 type5
@POPI4 flags4 high4 low4 type4
@POPI4 flags3 high3 low3 type3
@POPI4 flags2 high2 low2 type2
@POPI4 flags1 high1 low1 type1
@Call(VVVA) FCGraphicsArgValid type1 low1 high1 239 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type2 low2 high2 191 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type3 low3 high3 240 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type4 low4 high4 192 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid type5 low5 high5 15 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@PUSHI low3 @IF_ZERO @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@PUSHI low4 @IF_ZERO @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@PUSHI low1 @ADDI low3 @IF_UGT_A 240 @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@PUSHI low2 @ADDI low4 @IF_UGT_A 192 @POPNULL @JMP FCBuiltinRectBadArgs @ELSE @POPNULL @ENDIF
@PUSHI low1 @ADDI low3 @SUB 1 @POPI right
@PUSHI low2 @ADDI low4 @SUB 1 @POPI bottom
@PUSHI FCGraphicsReady
@IF_NOTZERO
   @POPNULL
   @CALL FCGraphicsEnter
   @Call(VVVVV) FCGraphicsLineRaw low1 low2 right low2 low5
   @Call(VVVVV) FCGraphicsLineRaw right low2 right bottom low5
   @Call(VVVVV) FCGraphicsLineRaw low1 bottom right bottom low5
   @Call(VVVVV) FCGraphicsLineRaw low1 low2 low1 bottom low5
   @CALL FCGraphicsLeave
@ELSE
   @POPNULL
   @PRTLN "ERR call GFXINIT first"
@ENDIF
@JMP FCBuiltinRectRelease
:FCBuiltinRectBadArgs
@PRTLN "ERR RECT dimensions or color out of range"
:FCBuiltinRectRelease
@PUSHI type5 @PUSHI low5 @PUSHI high5 @PUSHI flags5 @CALL FCReleaseArg
@PUSHI type4 @PUSHI low4 @PUSHI high4 @PUSHI flags4 @CALL FCReleaseArg
@PUSHI type3 @PUSHI low3 @PUSHI high3 @PUSHI flags3 @CALL FCReleaseArg
@PUSHI type2 @PUSHI low2 @PUSHI high2 @PUSHI flags2 @CALL FCReleaseArg
@PUSHI type1 @PUSHI low1 @PUSHI high1 @PUSHI flags1 @CALL FCReleaseArg
:FCBuiltinRectDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET

:FCBuiltinPaletteParsed
@PUSHRETURN
@Locals
   @Local count
   @Local indexType
   @Local indexLow
   @Local indexHigh
   @Local indexFlags
   @Local colorType
   @Local colorLow
   @Local colorHigh
   @Local colorFlags
   @Local valid
   @Local address
@POPI count
@PUSHI count
@IF_NEQ_A 2
   @POPNULL
   @PRTLN "ERR PALETTE expects index,rgb555"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinPaletteDone
@ENDIF
@POPNULL
@POPI4 colorFlags colorHigh colorLow colorType
@POPI4 indexFlags indexHigh indexLow indexType
@Call(VVVA) FCGraphicsArgValid indexType indexLow indexHigh 15 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinPaletteBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid colorType colorLow colorHigh 65535 @POPI valid
@PUSHI valid
@IF_ZERO
   @POPNULL
   :FCBuiltinPaletteBadArgs
   @PRTLN "ERR PALETTE expects index 0..15 and color 0..65535"
@ELSE
   @POPNULL
   @PUSHI FCGraphicsReady
   @IF_NOTZERO
      @POPNULL
      @PUSHI indexLow @SHL @ADD 0xf840 @POPI address
      @CALL FCGraphicsEnter
      @PUSHI colorLow @PUSHI address @ESO @POPS
      @CALL FCGraphicsLeave
   @ELSE
      @POPNULL
      @PRTLN "ERR call GFXINIT first"
   @ENDIF
@ENDIF
@PUSHI colorType @PUSHI colorLow @PUSHI colorHigh @PUSHI colorFlags @CALL FCReleaseArg
@PUSHI indexType @PUSHI indexLow @PUSHI indexHigh @PUSHI indexFlags @CALL FCReleaseArg
:FCBuiltinPaletteDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET

:FCBuiltinGfxFlipParsed
@PUSHRETURN
@Locals
   @Local count
@POPI count
@PUSHI count
@IF_ZERO
   @POPNULL
   @PUSHI FCGraphicsReady
   @IF_NOTZERO
      @POPNULL
      @CALL FCGraphicsEnter
      @PUSHI FCGraphicsDrawPage
      @IF_EQ_A 0x5a00
         @POPNULL
         @PUSH 0x0006 @PUSH 0xf802 @ESO @POPS
      @ELSE
         @POPNULL
         @PUSH 0x0004 @PUSH 0xf802 @ESO @POPS
      @ENDIF
      @PUSH 0xf802 @ESO @PUSHS @AND 0x0008
      @WHILE_NOTZERO
         @POPNULL
         @PUSH 0xf802 @ESO @PUSHS @AND 0x0008
      @ENDWHILE
      @POPNULL
      @PUSHI FCGraphicsDrawPage
      @IF_EQ_A 0x5a00
         @POPNULL
         @MA2V 0 FCGraphicsDrawPage
      @ELSE
         @POPNULL
         @MA2V 0x5a00 FCGraphicsDrawPage
      @ENDIF
      @CALL FCGraphicsLeave
   @ELSE
      @POPNULL
      @PRTLN "ERR call GFXINIT first"
   @ENDIF
@ELSE
   @POPNULL
   @PRTLN "ERR GFXFLIP expects no args"
   @Call(V) FCDiscardArgs count
@ENDIF
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET

# Sprite helpers address EXGC's fixed pattern and descriptor tables in segment
# FC. Sprite pixels are supplied as one hexadecimal digit per pixel.
@FUNCTION FCGraphicsHexNibble
:FCGraphicsHexNibble
@PUSHRETURN
@Locals
   @Local ch
@POPI ch
@PUSHI ch @IF_GE_A 48
   @POPNULL
   @PUSHI ch @IF_LE_A 57
      @POPNULL @PUSHI ch @SUB 48 @JMP FCGraphicsHexNibbleDone
   @ENDIF
   @POPNULL
@ELSE
   @POPNULL
@ENDIF
@PUSHI ch @IF_GE_A 65
   @POPNULL
   @PUSHI ch @IF_LE_A 70
      @POPNULL @PUSHI ch @SUB 55 @JMP FCGraphicsHexNibbleDone
   @ENDIF
   @POPNULL
@ELSE
   @POPNULL
@ENDIF
@PUSHI ch @IF_GE_A 97
   @POPNULL
   @PUSHI ch @IF_LE_A 102
      @POPNULL @PUSHI ch @SUB 87 @JMP FCGraphicsHexNibbleDone
   @ENDIF
   @POPNULL
@ELSE
   @POPNULL
@ENDIF
@PUSH -1
:FCGraphicsHexNibbleDone
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBuiltinSpriteMoveParsed
:FCBuiltinSpriteMoveParsed
@PUSHRETURN
@Locals
   @Local count
   @Local t1
   @Local l1
   @Local h1
   @Local f1
   @Local t2
   @Local l2
   @Local h2
   @Local f2
   @Local t3
   @Local l3
   @Local h3
   @Local f3
   @Local valid
   @Local address
@POPI count
@PUSHI count @IF_NEQ_A 3
   @POPNULL @PRTLN "ERR SPRITEMOVE expects slot,x,y"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinSpriteMoveDone
@ENDIF
@POPNULL
@POPI4 f3 h3 l3 t3
@POPI4 f2 h2 l2 t2
@POPI4 f1 h1 l1 t1
@Call(VVVA) FCGraphicsArgValid t1 l1 h1 31 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteMoveBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid t2 l2 h2 239 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteMoveBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid t3 l3 h3 191 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteMoveBadArgs @ELSE @POPNULL @ENDIF
@PUSHI FCGraphicsReady @IF_ZERO
   @POPNULL @PRTLN "ERR call GFXINIT first" @JMP FCBuiltinSpriteMoveRelease
@ELSE
   @POPNULL
@ENDIF
@CALL FCGraphicsSpriteAddress l1 @POPI address
@CALL FCGraphicsEnter
@PUSHI l2 @PUSHI address @ESO @POPS
@PUSHI l3 @PUSHI address @ADD 2 @ESO @POPS
@CALL FCGraphicsLeave
@JMP FCBuiltinSpriteMoveRelease
:FCBuiltinSpriteMoveBadArgs
@PRTLN "ERR SPRITEMOVE slot or coordinates out of range"
:FCBuiltinSpriteMoveRelease
@PUSHI t3 @PUSHI l3 @PUSHI h3 @PUSHI f3 @CALL FCReleaseArg
@PUSHI t2 @PUSHI l2 @PUSHI h2 @PUSHI f2 @CALL FCReleaseArg
@PUSHI t1 @PUSHI l1 @PUSHI h1 @PUSHI f1 @CALL FCReleaseArg
:FCBuiltinSpriteMoveDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBuiltinSpriteHideParsed
:FCBuiltinSpriteHideParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local valid
   @Local address
@POPI count
@PUSHI count @IF_NEQ_A 1
   @POPNULL @PRTLN "ERR SPRITEHIDE expects slot"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinSpriteHideDone
@ENDIF
@POPNULL
@POPI4 flags high low typev
@Call(VVVA) FCGraphicsArgValid typev low high 31 @POPI valid
@PUSHI valid @IF_ZERO
   @POPNULL @PRTLN "ERR SPRITEHIDE slot must be 0..31"
@ELSE
   @POPNULL
   @PUSHI FCGraphicsReady @IF_NOTZERO
      @POPNULL
      @CALL FCGraphicsSpriteAddress low @POPI address
      @CALL FCGraphicsEnter
      @PUSHI address @ADD 6 @ESO @PUSHS @AND 0xfffe
      @PUSHI address @ADD 6 @ESO @POPS
      @CALL FCGraphicsLeave
   @ELSE
      @POPNULL @PRTLN "ERR call GFXINIT first"
   @ENDIF
@ENDIF
@PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
:FCBuiltinSpriteHideDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBuiltinSpriteFrameParsed
:FCBuiltinSpriteFrameParsed
@PUSHRETURN
@Locals
   @Local count
   @Local t1
   @Local l1
   @Local h1
   @Local f1
   @Local t2
   @Local l2
   @Local h2
   @Local f2
   @Local valid
   @Local maxpattern
   @Local control
   @Local address
@POPI count
@PUSHI count @IF_NEQ_A 2
   @POPNULL @PRTLN "ERR SPRITEFRAME expects slot,pattern"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinSpriteFrameDone
@ENDIF
@POPNULL
@POPI4 f2 h2 l2 t2
@POPI4 f1 h1 l1 t1
@Call(VVVA) FCGraphicsArgValid t1 l1 h1 31 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteFrameBadArgs @ELSE @POPNULL @ENDIF
@PUSHI FCGraphicsReady @IF_ZERO
   @POPNULL @PRTLN "ERR call GFXINIT first" @JMP FCBuiltinSpriteFrameRelease
@ELSE
   @POPNULL
@ENDIF
@CALL FCGraphicsEnter
@PUSH 0xf808 @ESO @PUSHS @POPI control
@PUSHI control @AND 2 @IF_ZERO
   @POPNULL @MA2V 351 maxpattern
@ELSE
   @POPNULL @MA2V 87 maxpattern
@ENDIF
@CALL FCGraphicsLeave
@Call(VVVA) FCGraphicsArgValid t2 l2 h2 maxpattern @POPI valid
@PUSHI valid @IF_ZERO
   @POPNULL
   :FCBuiltinSpriteFrameBadArgs
   @PRTLN "ERR SPRITEFRAME slot or pattern out of range"
@ELSE
   @POPNULL
   @CALL FCGraphicsSpriteAddress l1 @POPI address
   @CALL FCGraphicsEnter
   @PUSHI l2 @PUSHI address @ADD 4 @ESO @POPS
   @CALL FCGraphicsLeave
@ENDIF
:FCBuiltinSpriteFrameRelease
@PUSHI t2 @PUSHI l2 @PUSHI h2 @PUSHI f2 @CALL FCReleaseArg
@PUSHI t1 @PUSHI l1 @PUSHI h1 @PUSHI f1 @CALL FCReleaseArg
:FCBuiltinSpriteFrameDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBuiltinSpriteAttrParsed
:FCBuiltinSpriteAttrParsed
@PUSHRETURN
@Locals
   @Local count
   @Local t1
   @Local l1
   @Local h1
   @Local f1
   @Local t2
   @Local l2
   @Local h2
   @Local f2
   @Local valid
   @Local address
@POPI count
@PUSHI count @IF_NEQ_A 2
   @POPNULL @PRTLN "ERR SPRITEATTR expects slot,flags"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinSpriteAttrDone
@ENDIF
@POPNULL
@POPI4 f2 h2 l2 t2
@POPI4 f1 h1 l1 t1
@Call(VVVA) FCGraphicsArgValid t1 l1 h1 31 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteAttrBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid t2 l2 h2 61 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteAttrBadArgs @ELSE @POPNULL @ENDIF
@PUSHI l2 @AND 2 @IF_NOTZERO
   @POPNULL @MA2V 0 valid
@ELSE
   @POPNULL
@ENDIF
@PUSHI valid @IF_ZERO
   @POPNULL
   :FCBuiltinSpriteAttrBadArgs
   @PRTLN "ERR SPRITEATTR flags use bits 0,2..5"
@ELSE
   @POPNULL
   @PUSHI FCGraphicsReady @IF_NOTZERO
      @POPNULL
      @CALL FCGraphicsSpriteAddress l1 @POPI address
      @CALL FCGraphicsEnter
      @PUSHI l2 @PUSHI address @ADD 6 @ESO @POPS
      @CALL FCGraphicsLeave
      @PUSHI l2 @AND 1 @IF_NOTZERO
         @POPNULL @Call(V) FCGraphicsEnableSprite l1
      @ELSE
         @POPNULL
      @ENDIF
   @ELSE
      @POPNULL @PRTLN "ERR call GFXINIT first"
   @ENDIF
@ENDIF
@PUSHI t2 @PUSHI l2 @PUSHI h2 @PUSHI f2 @CALL FCReleaseArg
@PUSHI t1 @PUSHI l1 @PUSHI h1 @PUSHI f1 @CALL FCReleaseArg
:FCBuiltinSpriteAttrDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCGraphicsSpriteAddress
:FCGraphicsSpriteAddress
@PUSHRETURN
@Locals
   @Local slot
@POPI slot
@PUSHI slot @SHLN 3 @ADD 0xe000
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCGraphicsEnableSprite
:FCGraphicsEnableSprite
@PUSHRETURN
@Locals
   @Local slot
   @Local control
   @Local active
@POPI slot
@CALL FCGraphicsEnter
@PUSH 0xf808 @ESO @PUSHS @POPI control
@PUSHI control @AND 0x3f00 @SHRN 8 @POPI active
@PUSHI slot @ADD 1
@IF_UGT_V active
   @POPNULL @PUSHI slot @ADD 1 @POPI active
@ELSE
   @POPNULL
@ENDIF
@PUSHI control @AND 0x00ff @OR 1
@PUSHI active @SHLN 8 @ORS
@PUSH 0xf808 @ESO @POPS
@PUSH 0x0050 @PUSH 0xf804 @ESO @POPS
@CALL FCGraphicsLeave
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBuiltinSpriteSetParsed
:FCBuiltinSpriteSetParsed
@PUSHRETURN
@Locals
   @Local count
   @Local t1
   @Local l1
   @Local h1
   @Local f1
   @Local t2
   @Local l2
   @Local h2
   @Local f2
   @Local t3
   @Local l3
   @Local h3
   @Local f3
   @Local t4
   @Local l4
   @Local h4
   @Local f4
   @Local valid
   @Local maxpattern
   @Local control
   @Local address
@POPI count
@PUSHI count @IF_NEQ_A 4
   @POPNULL
   @PRTLN "ERR SPRITESET expects slot,pattern,x,y"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinSpriteSetDone
@ENDIF
@POPNULL
@POPI4 f4 h4 l4 t4
@POPI4 f3 h3 l3 t3
@POPI4 f2 h2 l2 t2
@POPI4 f1 h1 l1 t1
@Call(VVVA) FCGraphicsArgValid t1 l1 h1 31 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteSetBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid t3 l3 h3 239 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteSetBadArgs @ELSE @POPNULL @ENDIF
@Call(VVVA) FCGraphicsArgValid t4 l4 h4 191 @POPI valid
@PUSHI valid @IF_ZERO @POPNULL @JMP FCBuiltinSpriteSetBadArgs @ELSE @POPNULL @ENDIF
@PUSHI FCGraphicsReady @IF_ZERO
   @POPNULL @PRTLN "ERR call GFXINIT first" @JMP FCBuiltinSpriteSetRelease
@ELSE
   @POPNULL
@ENDIF
@CALL FCGraphicsEnter
@PUSH 0xf808 @ESO @PUSHS @POPI control
@PUSHI control @AND 2
@IF_ZERO
   @POPNULL @MA2V 351 maxpattern
@ELSE
   @POPNULL @MA2V 87 maxpattern
@ENDIF
@CALL FCGraphicsLeave
@Call(VVVA) FCGraphicsArgValid t2 l2 h2 maxpattern @POPI valid
@PUSHI valid
@IF_ZERO
   @POPNULL
   :FCBuiltinSpriteSetBadArgs
   @PRTLN "ERR SPRITESET slot,pattern or coordinates out of range"
@ELSE
   @POPNULL
   @CALL FCGraphicsSpriteAddress l1 @POPI address
   @CALL FCGraphicsEnter
   @PUSHI l3 @PUSHI address @ESO @POPS
   @PUSHI l4 @PUSHI address @ADD 2 @ESO @POPS
   @PUSHI l2 @PUSHI address @ADD 4 @ESO @POPS
   @PUSH 1 @PUSHI address @ADD 6 @ESO @POPS
   @CALL FCGraphicsLeave
   @Call(V) FCGraphicsEnableSprite l1
@ENDIF
:FCBuiltinSpriteSetRelease
@PUSHI t4 @PUSHI l4 @PUSHI h4 @PUSHI f4 @CALL FCReleaseArg
@PUSHI t3 @PUSHI l3 @PUSHI h3 @PUSHI f3 @CALL FCReleaseArg
@PUSHI t2 @PUSHI l2 @PUSHI h2 @PUSHI f2 @CALL FCReleaseArg
@PUSHI t1 @PUSHI l1 @PUSHI h1 @PUSHI f1 @CALL FCReleaseArg
:FCBuiltinSpriteSetDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBuiltinSpriteSizeParsed
:FCBuiltinSpriteSizeParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local size
   @Local control
@POPI count
@PUSHI count @IF_EQ_A 1
   @POPNULL
   @POPI4 flags high low typev
   @Call(VVVA) FCGraphicsArgValid typev low high 16 @POPI size
   @PUSHI size @IF_ZERO
      @POPNULL @PRTLN "ERR SPRITESIZE expects 8 or 16" @JMP FCBuiltinSpriteSizeRelease
   @ELSE
      @POPNULL
   @ENDIF
   @MV2V low size
   @PUSHI size @IF_EQ_A 8
      @POPNULL @PUSH 0
   @ELSE
      @POPNULL
      @PUSHI size @IF_EQ_A 16
         @POPNULL @PUSH 1
      @ELSE
         @POPNULL @PUSH -1
      @ENDIF
   @ENDIF
   @POPI size
   @PUSHI size @IF_NEG
      @POPNULL
      @PRTLN "ERR SPRITESIZE expects 8 or 16"
   @ELSE
      @POPNULL
      @PUSHI FCGraphicsReady @IF_NOTZERO
         @POPNULL
         @CALL FCGraphicsEnter
         @PUSH 0xf808 @ESO @PUSHS @POPI control
         @PUSHI control @AND 0xfffd @OR 1
         @PUSHI size @IF_NOTZERO
            @POPNULL @OR 2
         @ELSE
            @POPNULL
         @ENDIF
         @PUSH 0xf808 @ESO @POPS
         @CALL FCGraphicsLeave
      @ELSE
         @POPNULL @PRTLN "ERR call GFXINIT first"
      @ENDIF
   @ENDIF
   :FCBuiltinSpriteSizeRelease
   @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
@ELSE
   @POPNULL
   @PRTLN "ERR SPRITESIZE expects one argument"
   @Call(V) FCDiscardArgs count
@ENDIF
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBuiltinSpriteMagnifyParsed
:FCBuiltinSpriteMagnifyParsed
@PUSHRETURN
@Locals
   @Local count
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local factor
   @Local control
@POPI count
@PUSHI count @IF_EQ_A 1
   @POPNULL
   @POPI4 flags high low typev
   @Call(VVVA) FCGraphicsArgValid typev low high 2 @POPI factor
   @PUSHI factor @IF_ZERO
      @POPNULL @PRTLN "ERR SPRITEMAGNIFY expects 1 or 2" @JMP FCBuiltinSpriteMagnifyRelease
   @ELSE
      @POPNULL
   @ENDIF
   @MV2V low factor
   @PUSHI factor @IF_EQ_A 1
      @POPNULL @PUSH 0
   @ELSE
      @POPNULL
      @PUSHI factor @IF_EQ_A 2
         @POPNULL @PUSH 1
      @ELSE
         @POPNULL @PUSH -1
      @ENDIF
   @ENDIF
   @POPI factor
   @PUSHI factor @IF_NEG
      @POPNULL @PRTLN "ERR SPRITEMAGNIFY expects 1 or 2"
   @ELSE
      @POPNULL
      @PUSHI FCGraphicsReady @IF_NOTZERO
         @POPNULL
         @CALL FCGraphicsEnter
         @PUSH 0xf808 @ESO @PUSHS @POPI control
         @PUSHI control @AND 0xfffb @OR 1
         @PUSHI factor @IF_NOTZERO
            @POPNULL @OR 4
         @ELSE
            @POPNULL
         @ENDIF
         @PUSH 0xf808 @ESO @POPS
         @CALL FCGraphicsLeave
      @ELSE
         @POPNULL @PRTLN "ERR call GFXINIT first"
      @ENDIF
   @ENDIF
   :FCBuiltinSpriteMagnifyRelease
   @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
@ELSE
   @POPNULL
   @PRTLN "ERR SPRITEMAGNIFY expects one argument"
   @Call(V) FCDiscardArgs count
@ENDIF
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBuiltinSpriteDefParsed
:FCBuiltinSpriteDefParsed
@PUSHRETURN
@Locals
   @Local count
   @Local t1
   @Local l1
   @Local h1
   @Local f1
   @Local t2
   @Local l2
   @Local h2
   @Local f2
   @Local control
   @Local pixels
   @Local maxslot
   @Local slotbytes
   @Local valid
   @Local index
   @Local a
   @Local b
   @Local c
   @Local d
   @Local packed
   @Local address
@POPI count
@PUSHI count @IF_NEQ_A 2
   @POPNULL
   @PRTLN "ERR SPRITEDEF expects pattern,hexPixels"
   @Call(V) FCDiscardArgs count
   @JMP FCBuiltinSpriteDefDone
@ENDIF
@POPNULL
@POPI4 f2 h2 l2 t2
@POPI4 f1 h1 l1 t1
@PUSHI t2 @IF_EQ_A FC_TYPE_STR
   @POPNULL
   @PUSHI FCGraphicsReady @IF_NOTZERO
      @POPNULL
      @CALL FCGraphicsEnter
      @PUSH 0xf808 @ESO @PUSHS @POPI control
      @PUSHI control @AND 2
      @IF_ZERO
         @POPNULL @MA2V 64 pixels @MA2V 351 maxslot @MA2V 32 slotbytes
      @ELSE
         @POPNULL @MA2V 256 pixels @MA2V 87 maxslot @MA2V 128 slotbytes
      @ENDIF
      @Call(VVVA) FCGraphicsArgValid t1 l1 h1 maxslot @POPI valid
      @Call(V) strlen l2 @PUSHI pixels @IF_EQ_S
         @POPNULL @POPNULL
         @PUSHI valid @IF_NOTZERO
            @POPNULL
            # Reject all malformed pixels before changing the selected pattern.
            @MA2V 0 index
            @PUSHI index
            @WHILE_LT_V pixels
               @POPNULL
               @PUSHI l2 @ADDI index @PUSHS @AND 0xff
               @CALL FCGraphicsHexNibble @POPI a
               @PUSHI a @IF_NEG
                  @POPNULL @MA2V 0 valid @JMP FCBuiltinSpriteDefCheckDone
               @ELSE
                  @POPNULL
               @ENDIF
               @PUSHI l2 @ADDI index @ADD 1 @PUSHS @AND 0xff
               @CALL FCGraphicsHexNibble @POPI b
               @PUSHI b @IF_NEG
                  @POPNULL @MA2V 0 valid @JMP FCBuiltinSpriteDefCheckDone
               @ELSE
                  @POPNULL
               @ENDIF
               @PUSHI l2 @ADDI index @ADD 2 @PUSHS @AND 0xff
               @CALL FCGraphicsHexNibble @POPI c
               @PUSHI c @IF_NEG
                  @POPNULL @MA2V 0 valid @JMP FCBuiltinSpriteDefCheckDone
               @ELSE
                  @POPNULL
               @ENDIF
               @PUSHI l2 @ADDI index @ADD 3 @PUSHS @AND 0xff
               @CALL FCGraphicsHexNibble @POPI d
               @PUSHI d @IF_NEG
                  @POPNULL @MA2V 0 valid @JMP FCBuiltinSpriteDefCheckDone
               @ELSE
                  @POPNULL
               @ENDIF
               @INCI index @INCI index @INCI index @INCI index
               @PUSHI index
            @ENDWHILE
            @POPNULL
            :FCBuiltinSpriteDefCheckDone
            @PUSHI valid @IF_NOTZERO
               @POPNULL
               @PUSHI control @AND 2
               @IF_ZERO
                  @POPNULL @PUSHI l1 @SHLN 5 @ADD 0xb400 @POPI address
               @ELSE
                  @POPNULL @PUSHI l1 @SHLN 7 @ADD 0xb400 @POPI address
               @ENDIF
               @MA2V 0 index
               @PUSHI index
               @WHILE_LT_V pixels
                  @POPNULL
                  @PUSHI l2 @ADDI index @PUSHS @AND 0xff
                  @CALL FCGraphicsHexNibble @POPI a
                  @PUSHI l2 @ADDI index @ADD 1 @PUSHS @AND 0xff
                  @CALL FCGraphicsHexNibble @POPI b
                  @PUSHI l2 @ADDI index @ADD 2 @PUSHS @AND 0xff
                  @CALL FCGraphicsHexNibble @POPI c
                  @PUSHI l2 @ADDI index @ADD 3 @PUSHS @AND 0xff
                  @CALL FCGraphicsHexNibble @POPI d
                  @PUSHI c @SHLN 12 @PUSHI d @SHLN 8 @ORS
                  @PUSHI a @SHLN 4 @ORS @PUSHI b @ORS @POPI packed
                  @PUSHI packed @PUSHI address @ESO @POPS
                  @INCI address @INCI address
                  @INCI index @INCI index @INCI index @INCI index
                  @PUSHI index
               @ENDWHILE
               @POPNULL
            @ELSE
               @POPNULL @PRTLN "ERR SPRITEDEF pixels must be hex digits 0-F"
            @ENDIF
         @ELSE
            @POPNULL @PRTLN "ERR SPRITEDEF pattern slot out of range"
         @ENDIF
      @ELSE
         @POPNULL @POPNULL @PRTLN "ERR SPRITEDEF pixel count does not match sprite size"
      @ENDIF
      @CALL FCGraphicsLeave
   @ELSE
      @POPNULL @PRTLN "ERR call GFXINIT first"
   @ENDIF
@ELSE
   @POPNULL
   @PRTLN "ERR SPRITEDEF pixels must be a string"
@ENDIF
@PUSHI t2 @PUSHI l2 @PUSHI h2 @PUSHI f2 @CALL FCReleaseArg
@PUSHI t1 @PUSHI l1 @PUSHI h1 @PUSHI f1 @CALL FCReleaseArg
:FCBuiltinSpriteDefDone
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

:FCBuiltinCommentParsedBody
@PUSHRETURN
@Locals
   @Local count
@POPI count
@PUSHI count
@IF_ZERO
   @POPNULL
   @PRTLN "ERR COMMENT expects args"
@ELSE
   @POPNULL
   @Call(V) FCDiscardArgs count
@ENDIF
@MA2V FC_TYPE_EMPTY EvalType
@EndLocals
@POPRETURN
@RET

:FCBuiltinAbs
@PUSHRETURN
@Locals
   @Local argptr
@POPI argptr
@Call(V) FCEvalExpr argptr
@IF_EQ_AV FC_TYPE_I32 EvalType
   @PUSHI EvalI32+2 @AND 0x8000
   @IF_NOTZERO
      @POPNULL
      @Call32(V) COMP232 EvalI32
      @POP32I(V) EvalI32
   @ELSE
      @POPNULL
   @ENDIF
   @MA2V FC_TYPE_I32 EvalType
@ELSE
   @PRTLN "ERR ABS expects number"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCBuiltinMin
@PUSHRETURN
@Locals
   @Local argptr
   @Local comma
@POPI argptr
@Call(V) FCFindArgComma argptr @POPI comma
@PUSHI comma
@IF_ZERO
   @POPNULL
   @PRTLN "ERR MIN expects two args"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinMinDone
@ENDIF
@POPNULL
@PUSHII comma @AND 0xff00 @PUSHI comma @POPS
@Call(V) FCEvalExpr argptr
@IF_EQ_AV FC_TYPE_I32 EvalType
   @M32V2V EvalI32 LeftI32
   @PUSHI comma @ADD 1 @CALL FCEvalExpr
   @IF_EQ_AV FC_TYPE_I32 EvalType
      @Call32(VV) CMP32S LeftI32 EvalI32
      @IF32_LT
         @M32V2V LeftI32 EvalI32
      @ENDIF
      @MA2V FC_TYPE_I32 EvalType
   @ELSE
      @PRTLN "ERR MIN expects numbers"
      @MA2V FC_TYPE_EMPTY EvalType
   @ENDIF
@ELSE
   @PRTLN "ERR MIN expects numbers"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
:FCBuiltinMinDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinLen
@PUSHRETURN
@Locals
   @Local argptr
   @Local src
@POPI argptr
@Call(V) FCEvalExpr argptr
@IF_EQ_AV FC_TYPE_STR EvalType
   @PUSHI EvalStr @POPI src
   @Call(V) strlen src @POPI EvalI32
   @MA2V 0 EvalI32+2
   @CALL FCReleaseEvalString
   @MA2V FC_TYPE_I32 EvalType
@ELSE
   @PRTLN "ERR LEN expects string"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCBuiltinVal
@PUSHRETURN
@Locals
   @Local argptr
   @Local src
@POPI argptr
@Call(V) FCEvalExpr argptr
@IF_EQ_AV FC_TYPE_STR EvalType
   @PUSHI EvalStr @POPI src
   @Call(V) stoi32 src @POP32I(V) EvalI32
   @CALL FCReleaseEvalString
   @MA2V FC_TYPE_I32 EvalType
@ELSE
   @PRTLN "ERR VAL expects string"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCBuiltinStr
@PUSHRETURN
@Locals
   @Local argptr
@POPI argptr
@Call(V) FCEvalExpr argptr
@IF_EQ_AV FC_TYPE_I32 EvalType
   @Call(AVVA) i32tos PrintBuff EvalI32 EvalI32+2 10
   @Call(A) FCStringDup PrintBuff @POPI EvalStr
   @MV2V EvalStr EvalStrObj
   @MA2V 1 EvalStrOwned
   @MA2V FC_TYPE_STR EvalType
@ELSE
   @PRTLN "ERR STR$ expects number"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCBuiltinSplit
@PUSHRETURN
@Locals
   @Local argptr
   @Local comma1
   @Local comma2
   @Local src
   @Local srcowned
   @Local slen
   @Local start
   @Local stop
   @Local outlen
@POPI argptr
@Call(V) FCFindArgComma argptr @POPI comma1
@PUSHI comma1
@IF_ZERO
   @POPNULL
   @PRTLN "ERR SPLIT expects three args"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinSplitDone
@ENDIF
@POPNULL
@PUSHII comma1 @AND 0xff00 @PUSHI comma1 @POPS
@PUSHI comma1 @ADD 1 @POPI branchptr
@Call(V) FCFindArgComma branchptr @POPI comma2
@PUSHI comma2
@IF_ZERO
   @POPNULL
   @PRTLN "ERR SPLIT expects three args"
   @MA2V FC_TYPE_EMPTY EvalType
   @JMP FCBuiltinSplitDone
@ENDIF
@POPNULL
@PUSHII comma2 @AND 0xff00 @PUSHI comma2 @POPS
@Call(V) FCEvalExpr argptr
@IF_EQ_AV FC_TYPE_STR EvalType
   @PUSHI EvalStr @POPI src
   @PUSHI EvalStrOwned @POPI srcowned
   @Call(V) strlen src @POPI slen
   @MA2V 0 EvalStrOwned
   @PUSHI comma1 @ADD 1 @POPI branchptr
   @Call(V) FCEvalExpr branchptr
   @IF_EQ_AV FC_TYPE_I32 EvalType
      @PUSHI EvalI32 @POPI start
      @PUSHI comma2 @ADD 1 @POPI branchptr
   @Call(V) FCEvalExpr branchptr
      @IF_EQ_AV FC_TYPE_I32 EvalType
         @PUSHI EvalI32 @POPI stop
         @PUSHI start
         @IF_LT_A 1
            @POPNULL
            @Call(VA) FCSubStringDup src 0 @POPI EvalStr
            @MV2V EvalStr EvalStrObj
            @JMP FCSplitMade
         @ENDIF
         @POPNULL
         @PUSHI stop
         @IF_LT_V start
            @POPNULL
            @Call(VA) FCSubStringDup src 0 @POPI EvalStr
            @MV2V EvalStr EvalStrObj
            @JMP FCSplitMade
         @ENDIF
         @POPNULL
         @PUSHI start
         @IF_GT_V slen
            @POPNULL
            @Call(VA) FCSubStringDup src 0 @POPI EvalStr
            @MV2V EvalStr EvalStrObj
            @JMP FCSplitMade
         @ENDIF
         @POPNULL
         @PUSHI stop
         @IF_GT_V slen
            @POPNULL
            @MV2V slen stop
         @ELSE
            @POPNULL
         @ENDIF
         @PUSHI stop @SUBI start @ADD 1 @POPI outlen
         @PUSHI src @ADDI start @SUB 1 @PUSHI outlen @CALL FCSubStringDup @POPI EvalStr
         @MV2V EvalStr EvalStrObj
         :FCSplitMade
         @MA2V 1 EvalStrOwned
         @MA2V FC_TYPE_STR EvalType
      @ELSE
         @PRTLN "ERR SPLIT indexes must be numbers"
         @MA2V FC_TYPE_EMPTY EvalType
      @ENDIF
   @ELSE
      @PRTLN "ERR SPLIT indexes must be numbers"
      @MA2V FC_TYPE_EMPTY EvalType
   @ENDIF
   @PUSHI srcowned
   @IF_NOTZERO
      @POPNULL @Call(VV) HeapDeleteObject MainHeapID src @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
@ELSE
   @PRTLN "ERR SPLIT expects string"
   @MA2V FC_TYPE_EMPTY EvalType
@ENDIF
:FCBuiltinSplitDone
@EndLocals
@POPRETURN
@RET

:FCBuiltinComment
@POPNULL
@MA2V FC_TYPE_EMPTY EvalType
@RET

:FCStoreEval
@PUSHRETURN
@Locals
   @Local slot
   @Local oldval
   @Local newval
@POPI slot
@PUSHI slot @ADD FC_SLOT_FLAGS @PUSHS
@IF_EQ_A FC_SLOT_ACTIVE
   @POPNULL
@ELSE
   @POPNULL
   @Call(V) FCStringDup NamePtr
   @PUSHI slot @ADD FC_SLOT_NAMEPTR @POPS
   @PUSH FC_SLOT_ACTIVE @PUSHI slot @ADD FC_SLOT_FLAGS @POPS
@ENDIF
@PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI oldval
@PUSHI oldval
@IF_NOTZERO
   @POPNULL
   @Call(V) FCDeleteValue oldval
@ELSE
   @POPNULL
@ENDIF
@CALL FCValueFromEval @POPI newval
@PUSHI newval @PUSHI slot @ADD FC_SLOT_VALUEPTR @POPS
@PUSHI EvalType @PUSHI slot @ADD FC_SLOT_TYPE @POPS
@CALL FCReleaseEvalString
@EndLocals
@POPRETURN
@RET

:FCStorePointerValue
@PUSHRETURN
@Locals
   @Local slot
   @Local typev
   @Local payload
   @Local oldval
   @Local newval
@POPI payload
@POPI typev
@POPI slot
@PUSHI slot @ADD FC_SLOT_FLAGS @PUSHS
@IF_EQ_A FC_SLOT_ACTIVE
   @POPNULL
@ELSE
   @POPNULL
   @Call(V) FCStringDup NamePtr
   @PUSHI slot @ADD FC_SLOT_NAMEPTR @POPS
   @PUSH FC_SLOT_ACTIVE @PUSHI slot @ADD FC_SLOT_FLAGS @POPS
@ENDIF
@PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI oldval
@PUSHI oldval
@IF_NOTZERO
   @POPNULL
   @Call(V) FCDeleteValue oldval
@ELSE
   @POPNULL
@ENDIF
@Call(VA) HeapNewObject MainHeapID FC_VAL_SIZE @POPI newval
@PUSHI typev @POPII newval
@PUSHI payload @PUSHI newval @ADD FC_VAL_LOW @POPS
@PUSH 0 @PUSHI newval @ADD FC_VAL_HIGH @POPS
@PUSHI newval @PUSHI slot @ADD FC_SLOT_VALUEPTR @POPS
@PUSHI typev @PUSHI slot @ADD FC_SLOT_TYPE @POPS
@EndLocals
@POPRETURN
@RET

:FCFindOrAllocSlot
@PUSHRETURN
@Locals
   @Local name
   @Local tableptr
@POPI name
@Call(V) FCFindSlot name @POPI FoundSlot
@PUSHI FoundSlot
@IF_ZERO
   @POPNULL
   # New names are global by default. Existing locals (including parameters)
   # were already found above; LOCAL explicitly allocates in the frame table.
   @MV2V VarTablePtr tableptr
   @Call(VV) FCFindOrAllocSlotInTable tableptr name @POPI FoundSlot
@ELSE
   @POPNULL
@ENDIF
@PUSHI FoundSlot
@EndLocals
@POPRETURN
@RET

:FCFindSlot
@PUSHRETURN
@Locals
   @Local name
   @Local frameptr
   @Local tableptr
@POPI name
@MA2V 0 FoundSlot
@MV2V CurrentFramePtr frameptr
@PUSHI frameptr
@IF_NOTZERO
   @POPNULL
   @PUSHI frameptr @ADD FC_FRAME_TABLE @PUSHS @POPI tableptr
   @Call(VV) FCFindSlotInTable tableptr name @POPI FoundSlot
@ELSE
   @POPNULL
@ENDIF
@PUSHI FoundSlot
@IF_ZERO
   @POPNULL
   @PUSHI GlobalFramePtr
   @IF_NOTZERO
      @POPNULL
      @PUSHI GlobalFramePtr @ADD FC_FRAME_TABLE @PUSHS @POPI tableptr
   @ELSE
      @POPNULL
      @MV2V VarTablePtr tableptr
   @ENDIF
   @Call(VV) FCFindSlotInTable tableptr name @POPI FoundSlot
@ELSE
   @POPNULL
@ENDIF
@PUSHI FoundSlot
@EndLocals
@POPRETURN
@RET

:FCFindOrAllocSlotInTable
@PUSHRETURN
@Locals
   @Local tableptr
   @Local name
   @Local slot
   @Local newtable
@POPI name
@POPI tableptr
@Call(VV) FCFindSlotInTable tableptr name @POPI slot
@PUSHI slot
@IF_ZERO
   @POPNULL
   @Call(V) FCAllocSlotInTable tableptr @POPI2 newtable slot
   @PUSHI tableptr
   @IF_EQ_V VarTablePtr
      @POPNULL
      @MV2V newtable VarTablePtr
   @ELSE
      @POPNULL
   @ENDIF
   # HeapResizeObject may move a function's local table. Keep its frame
   # pointing at the relocated allocation before returning the new slot.
   @PUSHI CurrentFramePtr
   @IF_NOTZERO
      @POPNULL
      @PUSHI CurrentFramePtr @ADD FC_FRAME_TABLE @PUSHS
      @IF_EQ_V tableptr
         @POPNULL
         @PUSHI newtable @PUSHI CurrentFramePtr @ADD FC_FRAME_TABLE @POPS
      @ELSE
         @POPNULL
      @ENDIF
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI GlobalFramePtr
   @IF_NOTZERO
      @POPNULL
      @PUSHI GlobalFramePtr @ADD FC_FRAME_TABLE @PUSHS
      @IF_EQ_V tableptr
         @POPNULL
         @PUSHI newtable @PUSHI GlobalFramePtr @ADD FC_FRAME_TABLE @POPS
      @ELSE
         @POPNULL
      @ENDIF
   @ELSE
      @POPNULL
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@PUSHI slot
@EndLocals
@POPRETURN
@RET

:FCFindSlotInTable
@PUSHRETURN
@Locals
   @Local tableptr
   @Local name
   @Local idx
   @Local slot
   @Local active
   @Local result
@POPI name
@POPI tableptr
@MA2V 0 result
@PUSHI tableptr @ADD FC_TABLE_ACTIVE @PUSHS @POPI active
@PUSHI tableptr @ADD FC_TABLE_HEADER @POPI slot
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V active
   @POPNULL
   @PUSHI slot @ADD FC_SLOT_NAMEPTR @PUSHS @PUSHI name @CALL FCStrEq
   @IF_NOTZERO
      @POPNULL
      @MV2V slot result
      @PUSH 0
      @JMP FCFindTableDoneLoop
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI slot @ADD FC_SLOT_SIZE @POPI slot
   @INCI idx
   @PUSHI idx
@ENDWHILE
:FCFindTableDoneLoop
@POPNULL
@PUSHI result
@EndLocals
@POPRETURN
@RET

:FCAllocSlot
@PUSHRETURN
@Locals
   @Local slot
   @Local tableptr
@Call(V) FCAllocSlotInTable VarTablePtr @POPI2 tableptr slot
@MV2V tableptr VarTablePtr
@PUSHI slot
@EndLocals
@POPRETURN
@RET

:FCAllocSlotInTable
@PUSHRETURN
@Locals
   @Local tableptr
   @Local total
   @Local active
   @Local slot
   @Local offset
@POPI tableptr
@PUSHI tableptr @ADD FC_TABLE_TOTAL @PUSHS @POPI total
@PUSHI tableptr @ADD FC_TABLE_ACTIVE @PUSHS @POPI active
@PUSHI active
@IF_UGE_V total
   @POPNULL
   @Call(V) FCSymTableGrow tableptr @POPI tableptr
   @PUSHI tableptr
   @IF_ZERO
      @POPNULL
      @PUSH 0
      @PUSH 0
      @JMP FCAllocTableDone
   @ENDIF
   @POPNULL
   @PUSHI tableptr @ADD FC_TABLE_TOTAL @PUSHS @POPI total
   @PUSHI tableptr @ADD FC_TABLE_ACTIVE @PUSHS @POPI active
@ELSE
   @POPNULL
@ENDIF
@PUSHI active @SHL @SHL @POPI offset
@PUSHI active @SHL @SHL @SHL @ADDI offset @POPI offset
@PUSHI tableptr @ADD FC_TABLE_HEADER @ADDI offset @POPI slot
@PUSHI active @ADD 1 @PUSHI tableptr @ADD FC_TABLE_ACTIVE @POPS
@PUSH 0 @PUSHI slot @ADD FC_SLOT_HASH1 @POPS
@PUSH 0 @PUSHI slot @ADD FC_SLOT_HASH2 @POPS
@PUSH FC_SLOT_EMPTY @PUSHI slot @ADD FC_SLOT_FLAGS @POPS
@PUSH FC_TYPE_EMPTY @PUSHI slot @ADD FC_SLOT_TYPE @POPS
@PUSH 0 @PUSHI slot @ADD FC_SLOT_NAMEPTR @POPS
@PUSH 0 @PUSHI slot @ADD FC_SLOT_VALUEPTR @POPS
@PUSHI slot
@PUSHI tableptr
:FCAllocTableDone
@EndLocals
@POPRETURN
@RET

:FCSymTableGrow
@PUSHRETURN
@Locals
   @Local tableptr
   @Local oldtotal
   @Local newtotal
   @Local bytes
   @Local newtable
@POPI tableptr
@PUSHI tableptr @ADD FC_TABLE_TOTAL @PUSHS @POPI oldtotal
@PUSHI oldtotal @SHL @POPI newtotal
@PUSHI newtotal @SHL @SHL @POPI bytes
@PUSHI newtotal @SHL @SHL @SHL @ADDI bytes @POPI bytes
@PUSHI bytes @ADD FC_TABLE_HEADER @POPI bytes
@Call(VVV) HeapResizeObject MainHeapID tableptr bytes
@POPI newtable
@PUSHI newtable
@IF_ULT_A 100
   @POPNULL
   @PUSH 0
   @JMP FCSymTableGrowDone
@ENDIF
@POPNULL
@PUSHI newtotal @PUSHI newtable @ADD FC_TABLE_TOTAL @POPS
@PUSHI newtable
:FCSymTableGrowDone
@EndLocals
@POPRETURN
@RET

:FCValueFromEval
@PUSHRETURN
@Locals
   @Local valptr
   @Local strlenv
   @Local payload
@IF_EQ_AV FC_TYPE_STR EvalType
   @PUSHI EvalValueFlags
   @IF_EQ_A FC_VAL_FLAG_BORROW
      @POPNULL
      @Call(VA) HeapNewObject MainHeapID FC_VAL_SIZE @POPI valptr
      @PUSH FC_TYPE_STR @OR FC_VAL_FLAG_BORROW @POPII valptr
      @PUSHI EvalStr @PUSHI valptr @ADD FC_VAL_LOW @POPS
      @PUSH 0 @PUSHI valptr @ADD FC_VAL_HIGH @POPS
   @ELSE
      @POPNULL
      @Call(V) strlen EvalStr @ADD 1 @POPI strlenv
      @PUSHI MainHeapID @PUSHI strlenv @ADD 2 @CALL HeapNewObject
      @POPI valptr
      @PUSH FC_TYPE_STR @POPII valptr
      @PUSHI valptr @ADD 2 @POPI payload
      @Call(VVV) memcpy payload EvalStr strlenv
   @ENDIF
@ELSE
   @Call(VA) HeapNewObject MainHeapID FC_VAL_SIZE
   @POPI valptr
   @PUSHI EvalType @POPII valptr
   @PUSHI EvalI32 @PUSHI valptr @ADD FC_VAL_LOW @POPS
   @PUSHI EvalI32+2 @PUSHI valptr @ADD FC_VAL_HIGH @POPS
   @IF_EQ_AV FC_TYPE_FUNC EvalType
      @PUSHI EvalI32 @CALL FCFuncObjectRetain
   @ENDIF
@ENDIF
@PUSHI valptr
@EndLocals
@POPRETURN
@RET

:FCLoadValue
@PUSHRETURN
@Locals
   @Local valptr
   @Local typev
   @Local flags
@POPI valptr
@PUSHII valptr @AND 0xff @POPI typev
@PUSHII valptr @AND 0xff00 @POPI flags
@MV2V typev EvalType
@MV2V flags EvalValueFlags
@IF_EQ_AV FC_TYPE_STR EvalType
   @PUSHI flags
   @IF_EQ_A FC_VAL_FLAG_BORROW
      @POPNULL
      @PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI EvalStr
   @ELSE
      @POPNULL
      @PUSHI valptr @ADD 2 @POPI EvalStr
   @ENDIF
   @MA2V 0 EvalStrObj
   @MA2V 0 EvalStrOwned
   @MA2V 0 EvalI32
   @MA2V 0 EvalI32+2
@ELSE
   @PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI EvalI32
   @PUSHI valptr @ADD FC_VAL_HIGH @PUSHS @POPI EvalI32+2
   @MA2V 0 EvalStr
   @MA2V 0 EvalStrObj
   @MA2V 0 EvalStrOwned
   @MA2V 0 EvalValueFlags
@ENDIF
@EndLocals
@POPRETURN
@RET


:FCDeleteValue
@PUSHRETURN
@Locals
   @Local valptr
   @Local typev
   @Local payload
@POPI valptr
@PUSHI valptr
@IF_NOTZERO
   @POPNULL
   @PUSHII valptr @AND 0xff @POPI typev
   @PUSHI typev
   @IF_EQ_A FC_TYPE_LIST
      @POPNULL
      @PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI payload
      @Call(V) FCFreeCodeList payload
   @ELSE
      @POPNULL
      @PUSHI typev
      @IF_EQ_A FC_TYPE_FUNC
         @POPNULL
         @PUSHI valptr @ADD FC_VAL_LOW @PUSHS @POPI payload
         @Call(V) FCFuncObjectRelease payload
      @ELSE
         @POPNULL
      @ENDIF
   @ENDIF
   @Call(VV) HeapDeleteObject MainHeapID valptr @POPNULL
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCReleaseEvalString
@PUSHI EvalStrOwned
@IF_NOTZERO
   @POPNULL
   @PUSHI EvalStrObj
   @IF_NOTZERO
      @POPNULL
      @Call(VV) HeapDeleteObject MainHeapID EvalStrObj @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@MA2V 0 EvalStr
@MA2V 0 EvalStrObj
@MA2V 0 EvalStrOwned
@MA2V 0 EvalValueFlags
@RET

:FCSubStringDup
@PUSHRETURN
@Locals
   @Local src
   @Local len
   @Local dst
   @Local endptr
@POPI len
@POPI src
@PUSHI MainHeapID @PUSHI len @ADD 1 @CALL HeapNewObject
@POPI dst
@Call(VVV) strncpy dst src len
@PUSHI dst @ADDI len @POPI endptr
@PUSHII endptr @AND 0xff00 @PUSHI endptr @POPS
@PUSHI dst
@EndLocals
@POPRETURN
@RET

:FCStringDup
@PUSHRETURN
@Locals
   @Local src
   @Local dst
   @Local len
@POPI src
@Call(V) strlen src @ADD 1 @POPI len
@Call(VV) HeapNewObject MainHeapID len
@POPI dst
@Call(VVV) memcpy dst src len
@PUSHI dst
@EndLocals
@POPRETURN
@RET


:FCFramePush
@PUSHRETURN
@Locals
   @Local frameptr
   @Local tableptr
@Call(VA) HeapNewObject MainHeapID FC_FRAME_SIZE @POPI frameptr
@PUSHI CurrentFramePtr @PUSHI frameptr @ADD FC_FRAME_PREV @POPS
@PUSHI MainHeapID @PUSH 246 @CALL HeapNewObject @POPI tableptr
@PUSH FC_INITIAL_SLOTS @PUSHI tableptr @ADD FC_TABLE_TOTAL @POPS
@PUSH 0 @PUSHI tableptr @ADD FC_TABLE_ACTIVE @POPS
@PUSH FC_SLOT_SIZE @PUSHI tableptr @ADD FC_TABLE_SLOTBYTES @POPS
@Call(V) FCClearVarTable tableptr
@PUSHI tableptr @PUSHI frameptr @ADD FC_FRAME_TABLE @POPS
@MV2V frameptr CurrentFramePtr
@PUSHI frameptr
@EndLocals
@POPRETURN
@RET

:FCFramePop
@PUSHRETURN
@Locals
   @Local frameptr
   @Local tableptr
   @Local prevptr
@MV2V CurrentFramePtr frameptr
@PUSHI frameptr
@IF_NOTZERO
   @POPNULL
   @PUSHI frameptr @ADD FC_FRAME_PREV @PUSHS @POPI prevptr
   @PUSHI frameptr @ADD FC_FRAME_TABLE @PUSHS @POPI tableptr
   @PUSHI tableptr
   @IF_NOTZERO
      @POPNULL
      @Call(V) FCDeleteAllSlotsInTable tableptr
      @Call(VV) HeapDeleteObject MainHeapID tableptr @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
   @Call(VV) HeapDeleteObject MainHeapID frameptr @POPNULL
   @MV2V prevptr CurrentFramePtr
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET

:FCFrameCurrentTable
@PUSHRETURN
@Locals
   @Local frameptr
   @Local tableptr
@MV2V CurrentFramePtr frameptr
@MA2V 0 tableptr
@PUSHI frameptr
@IF_NOTZERO
   @POPNULL
   @PUSHI frameptr @ADD FC_FRAME_TABLE @PUSHS @POPI tableptr
@ELSE
   @POPNULL
@ENDIF
@PUSHI tableptr
@EndLocals
@POPRETURN
@RET


:FCDeleteAllSlotsInTable
@PUSHRETURN
@Locals
   @Local tableptr
   @Local active
   @Local idx
   @Local slot
   @Local objptr
@POPI tableptr
@PUSHI tableptr @ADD FC_TABLE_ACTIVE @PUSHS @POPI active
@PUSHI tableptr @ADD FC_TABLE_HEADER @POPI slot
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V active
   @POPNULL
   @PUSHI slot @ADD FC_SLOT_NAMEPTR @PUSHS @POPI objptr
   @PUSHI objptr
   @IF_NOTZERO
      @POPNULL @Call(VV) HeapDeleteObject MainHeapID objptr @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI objptr
   @PUSHI objptr
   @IF_NOTZERO
      @POPNULL @Call(V) FCDeleteValue objptr
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI slot @ADD FC_SLOT_SIZE @POPI slot
   @INCI idx
   @PUSHI idx
@ENDWHILE
@POPNULL
@PUSH 0 @PUSHI tableptr @ADD FC_TABLE_ACTIVE @POPS
@EndLocals
@POPRETURN
@RET


:FCDeleteAllSlots
@PUSHRETURN
@Locals
   @Local active
   @Local idx
   @Local slot
   @Local objptr
@PUSHI VarTablePtr @ADD FC_TABLE_ACTIVE @PUSHS @POPI active
@PUSHI VarTablePtr @ADD FC_TABLE_HEADER @POPI slot
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V active
   @POPNULL
   @PUSHI slot @ADD FC_SLOT_NAMEPTR @PUSHS @POPI objptr
   @PUSHI objptr
   @IF_NOTZERO
      @POPNULL @Call(VV) HeapDeleteObject MainHeapID objptr @POPNULL
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI objptr
   @PUSHI objptr
   @IF_NOTZERO
      @POPNULL @Call(V) FCDeleteValue objptr
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI slot @ADD FC_SLOT_SIZE @POPI slot
   @INCI idx
   @PUSHI idx
@ENDWHILE
@POPNULL
@PUSH 0 @PUSHI VarTablePtr @ADD FC_TABLE_ACTIVE @POPS
@EndLocals
@POPRETURN
@RET

:FCDeleteSlot
@PUSHRETURN
@Locals
   @Local slot
   @Local objptr
   @Local active
   @Local lastslot
   @Local offset
@POPI slot
@PUSHI slot @ADD FC_SLOT_NAMEPTR @PUSHS @POPI objptr
@PUSHI objptr
@IF_NOTZERO
   @POPNULL @Call(VV) HeapDeleteObject MainHeapID objptr @POPNULL
@ELSE
   @POPNULL
@ENDIF
@PUSHI slot @ADD FC_SLOT_VALUEPTR @PUSHS @POPI objptr
@PUSHI objptr
@IF_NOTZERO
   @POPNULL @Call(V) FCDeleteValue objptr
@ELSE
   @POPNULL
@ENDIF
@PUSHI VarTablePtr @ADD FC_TABLE_ACTIVE @PUSHS @POPI active
@PUSHI active @SUB 1 @POPI active
@PUSHI active @SHL @SHL @POPI offset
@PUSHI active @SHL @SHL @SHL @ADDI offset @POPI offset
@PUSHI VarTablePtr @ADD FC_TABLE_HEADER @ADDI offset @POPI lastslot
@PUSHI slot
@IF_NEQ_V lastslot
   @POPNULL
   @Call(VVA) memcpy slot lastslot FC_SLOT_SIZE
@ELSE
   @POPNULL
@ENDIF
@PUSH 0 @PUSHI lastslot @ADD FC_SLOT_HASH1 @POPS
@PUSH 0 @PUSHI lastslot @ADD FC_SLOT_HASH2 @POPS
@PUSH FC_SLOT_EMPTY @PUSHI lastslot @ADD FC_SLOT_FLAGS @POPS
@PUSH FC_TYPE_EMPTY @PUSHI lastslot @ADD FC_SLOT_TYPE @POPS
@PUSH 0 @PUSHI lastslot @ADD FC_SLOT_NAMEPTR @POPS
@PUSH 0 @PUSHI lastslot @ADD FC_SLOT_VALUEPTR @POPS
@PUSHI active @PUSHI VarTablePtr @ADD FC_TABLE_ACTIVE @POPS
@EndLocals
@POPRETURN
@RET

@FUNCTION FCFuncObjectNew
:FCFuncObjectNew
@PUSHRETURN
@Locals
   @Local arity
   @Local paramlist
   @Local bodylist
   @Local funcptr
@POPI bodylist
@POPI paramlist
@POPI arity
@Call(VA) HeapNewObject MainHeapID FC_FUNC_SIZE @POPI funcptr
@PUSH 1 @PUSHI funcptr @ADD FC_FUNC_REFCOUNT @POPS
@PUSHI arity @PUSHI funcptr @ADD FC_FUNC_ARITY @POPS
@PUSHI paramlist @PUSHI funcptr @ADD FC_FUNC_PARAMS @POPS
@PUSHI bodylist @PUSHI funcptr @ADD FC_FUNC_BODY @POPS
@PUSHI funcptr
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCFuncObjectRetain
:FCFuncObjectRetain
@PUSHRETURN
@Locals
   @Local funcptr
   @Local refcount
@POPI funcptr
@PUSHI funcptr
@IF_NOTZERO
   @POPNULL
   @PUSHI funcptr @ADD FC_FUNC_REFCOUNT @PUSHS @POPI refcount
   @INCI refcount
   @PUSHI refcount @PUSHI funcptr @ADD FC_FUNC_REFCOUNT @POPS
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCFuncObjectRelease
:FCFuncObjectRelease
@PUSHRETURN
@Locals
   @Local funcptr
   @Local refcount
@POPI funcptr
@PUSHI funcptr
@IF_NOTZERO
   @POPNULL
   @PUSHI funcptr @ADD FC_FUNC_REFCOUNT @PUSHS @POPI refcount
   @PUSHI refcount
   @IF_GT_A 1
      @POPNULL
      @DECI refcount
      @PUSHI refcount @PUSHI funcptr @ADD FC_FUNC_REFCOUNT @POPS
   @ELSE
      @POPNULL
      @Call(V) FCFuncObjectFree funcptr
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCFuncObjectFree
:FCFuncObjectFree
@PUSHRETURN
@Locals
   @Local funcptr
   @Local bodylist
@POPI funcptr
@PUSHI funcptr
@IF_NOTZERO
   @POPNULL
   @PUSHI funcptr @ADD FC_FUNC_BODY @PUSHS @POPI bodylist
   @PUSHI bodylist
   @IF_NOTZERO
      @POPNULL
      @Call(V) FCFreeCodeList bodylist
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI funcptr @ADD FC_FUNC_PARAMS @PUSHS @POPI bodylist
   @PUSHI bodylist
   @IF_NOTZERO
      @POPNULL
      @Call(V) FCListFreeItems bodylist
   @ELSE
      @POPNULL
   @ENDIF
   @Call(VV) HeapDeleteObject MainHeapID funcptr @POPNULL
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCFuncObjectList
:FCFuncObjectList
@PUSHRETURN
@Locals
   @Local funcptr
   @Local bodylist
   @Local arity
@POPI funcptr
@PUSHI funcptr @ADD FC_FUNC_ARITY @PUSHS @POPI arity
@PRT "FUNC Args: "
@PUSHI arity @PRTTOP @POPNULL @PRTNL
@PUSHI funcptr @ADD FC_FUNC_PARAMS @PUSHS @CALL FCListStringList
@PUSHI funcptr @ADD FC_FUNC_BODY @PUSHS @POPI bodylist
@Call(V) FCListCodeList bodylist
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCListStringList
:FCListStringList
@PUSHRETURN
@Locals
   @Local listptr
   @Local count
   @Local idx
   @Local itemslot
   @Local text
@POPI listptr
@PUSHI listptr
@IF_NOTZERO
   @POPNULL
   @PUSHI listptr @ADD FC_LIST_COUNT @PUSHS @POPI count
   @MA2V 0 idx
   @PUSHI idx
   @WHILE_LT_V count
      @POPNULL
      @PUSHI idx @SHL @ADD FC_LIST_ITEMS @ADDI listptr @POPI itemslot
      @PUSHI itemslot @PUSHS @POPI text
      @PRT "ARG "
      @PUSHI idx @ADD 1 @PRTTOP @POPNULL
      @PRT ": "
      @PRTSI text
      @PRTNL
      @INCI idx
      @PUSHI idx
   @ENDWHILE
   @POPNULL
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCListCodeList
:FCListCodeList
@PUSHRETURN
@Locals
   @Local listptr
   @Local count
   @Local idx
   @Local itemslot
   @Local stmt
   @Local text
@POPI listptr
@PUSHI listptr @ADD FC_LIST_COUNT @PUSHS @POPI count
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V count
   @POPNULL
   @PUSHI idx @SHL @ADD FC_LIST_ITEMS @ADDI listptr @POPI itemslot
   @PUSHI itemslot @PUSHS @POPI stmt
   @PUSHI stmt @ADD FC_STMT_TEXTPTR @PUSHS @POPI text
   @PRTSI text
   @PRTNL
   @INCI idx
   @PUSHI idx
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCParamListFromText
:FCParamListFromText
@PUSHRETURN
@Locals
   @Local paramptr
   @Local cur
   @Local sep
   @Local seglen
   @Local listptr
   @Local itemptr
   @Local done
@POPI paramptr
@Call(A) FCListNew 4 @POPI listptr
@Call(V) FCSkipWhite paramptr @POPI cur
@PUSHII cur @AND 0xff
@IF_ZERO
   @POPNULL
   @JMP FCParamListDone
@ENDIF
@POPNULL
@MA2V 0 done
@PUSHI done
@WHILE_ZERO
   @POPNULL
   @Call(VA) strfndc cur ",\0" @POPI sep
   @PUSHI sep
   @IF_ZERO
      @POPNULL
      @Call(V) strlen cur @POPI seglen
      @MA2V 1 done
   @ELSE
      @POPNULL
      @PUSHI sep @SUBI cur @POPI seglen
   @ENDIF
   @Call(VV) FCSubStringDup cur seglen @POPI itemptr
   @Call(V) FCTrimRight itemptr
   @Call(V) FCValidName itemptr
   @IF_ZERO
      @POPNULL
      @PRTLN "ERR bad parameter"
   @ELSE
      @POPNULL
      @Call(VV) FCListAppend listptr itemptr @POPI listptr
   @ENDIF
   @PUSHI done
   @IF_ZERO
      @POPNULL
      @PUSHI sep @ADD 1 @POPI cur
      @Call(V) FCSkipWhite cur @POPI cur
   @ELSE
      @POPNULL
   @ENDIF
   @PUSHI done
@ENDWHILE
@POPNULL
:FCParamListDone
@PUSHI listptr
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCInvokeFunction
:FCInvokeFunction
@PUSHRETURN
@Locals
   @Local funcptr
   @Local argcount
   @Local ok
   @Local returnstr
@POPI argcount
@POPI funcptr
@MA2V 0 ok
@MA2V 0 returnstr
@CALL FCFramePush @POPNULL
@Call(VV) FCBindArgsToParams funcptr argcount @POPI ok
@PUSHI ok
@IF_NOTZERO
   @POPNULL
   @MA2V 0 FCReturnFlag
   @PUSHI funcptr @ADD FC_FUNC_BODY @PUSHS @CALL FCExecCodeList
   @PUSHI FCReturnFlag
   @IF_ZERO
      @POPNULL
      @MA2V FC_TYPE_EMPTY EvalType
   @ELSE
      @POPNULL
      # A returned local string lives in the frame that is about to be freed.
      # Detach it before FCFramePop so callers receive a valid value.
      @IF_EQ_AV FC_TYPE_STR EvalType
         @Call(V) FCStringDup EvalStr @POPI returnstr
         @CALL FCReleaseEvalString
         @MV2V returnstr EvalStr
         @MV2V returnstr EvalStrObj
         @MA2V 1 EvalStrOwned
         @MA2V 0 EvalValueFlags
      @ENDIF
   @ENDIF
   @MA2V 0 FCReturnFlag
@ELSE
   @POPNULL
@ENDIF
@CALL FCFramePop
@PUSHI ok
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCExprCleanupAdd
:FCExprCleanupAdd
@PUSHRETURN
@Locals
   @Local objptr
@POPI objptr
@PUSHI objptr
@IF_NOTZERO
   @POPNULL
   @PUSHI FCExprCleanupList
   @IF_ZERO
      @POPNULL
      @Call(A) FCListNew 4 @POPI FCExprCleanupList
   @ELSE
      @POPNULL
   @ENDIF
   @Call(VV) FCListAppend FCExprCleanupList objptr @POPI FCExprCleanupList
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCReleaseExprCleanup
:FCReleaseExprCleanup
@PUSHRETURN
@PUSHI FCExprCleanupList
@IF_NOTZERO
   @POPNULL
   @Call(V) FCListFreeItems FCExprCleanupList
   @MA2V 0 FCExprCleanupList
@ELSE
   @POPNULL
@ENDIF
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCBindArgsToParams
:FCBindArgsToParams
@PUSHRETURN
@Locals
   @Local funcptr
   @Local argcount
   @Local arity
   @Local params
   @Local tableptr
   @Local idx
   @Local paramname
   @Local slot
   @Local typev
   @Local low
   @Local high
   @Local flags
   @Local ok
@POPI argcount
@POPI funcptr
@MA2V 0 ok
@PUSHI funcptr @ADD FC_FUNC_ARITY @PUSHS @POPI arity
@PUSHI funcptr @ADD FC_FUNC_PARAMS @PUSHS @POPI params
@PUSHI argcount
@IF_NEQ_V arity
   @POPNULL
   @PRTLN "ERR wrong arg count"
   @Call(V) FCDiscardArgs argcount
   @JMP FCBindArgsDone
@ENDIF
@POPNULL
@CALL FCFrameCurrentTable @POPI tableptr
@PUSHI tableptr
@IF_ZERO
   @POPNULL
   @PRTLN "ERR no local frame"
   @Call(V) FCDiscardArgs argcount
   @JMP FCBindArgsDone
@ENDIF
@POPNULL
@MV2V arity idx
@PUSHI idx
@WHILE_NOTZERO
   @POPNULL
   @DECI idx
   @POPI flags
   @POPI high
   @POPI low
   @POPI typev
   @Call(VV) FCListGet params idx @POPI paramname
   @Call(VV) FCFindOrAllocSlotInTable tableptr paramname @POPI slot
   @PUSHI slot
   @IF_ZERO
      @POPNULL
      @PRTLN "ERR local table full"
      @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
      @Call(V) FCDiscardArgs idx
      @JMP FCBindArgsDone
   @ENDIF
   @POPNULL
   @MV2V paramname NamePtr
   @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCSetEvalFromArg
   @Call(V) FCStoreEval slot
   @PUSHI typev
   @IF_EQ_A FC_TYPE_STR
      @POPNULL
      @PUSHI flags
      @IF_EQ_A FC_ARG_HEAP
         @POPNULL
         @Call(V) FCExprCleanupAdd low
      @ELSE
         @POPNULL
      @ENDIF
   @ELSE
      @POPNULL
      @PUSHI typev @PUSHI low @PUSHI high @PUSHI flags @CALL FCReleaseArg
   @ENDIF
   @PUSHI idx
@ENDWHILE
@POPNULL
@MA2V 1 ok
:FCBindArgsDone
@PUSHI ok
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCSetEvalFromArg
:FCSetEvalFromArg
@PUSHRETURN
@Locals
   @Local typev
   @Local low
   @Local high
   @Local flags
@POPI flags
@POPI high
@POPI low
@POPI typev
@MV2V typev EvalType
@PUSHI typev
@IF_EQ_A FC_TYPE_STR
   @POPNULL
   @MV2V low EvalStr
   @MA2V 0 EvalStrObj
   @MA2V 0 EvalStrOwned
   @MA2V FC_VAL_FLAG_BORROW EvalValueFlags
   @MA2V 0 EvalI32
   @MA2V 0 EvalI32+2
@ELSE
   @POPNULL
   @MV2V low EvalI32
   @MV2V high EvalI32+2
   @MA2V 0 EvalStr
   @MA2V 0 EvalStrObj
   @MA2V 0 EvalStrOwned
   @MA2V 0 EvalValueFlags
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCListGet
:FCListGet
@PUSHRETURN
@Locals
   @Local listptr
   @Local index
   @Local count
   @Local itemslot
@POPI index
@POPI listptr
@PUSHI listptr @ADD FC_LIST_COUNT @PUSHS @POPI count
@PUSHI index
@IF_ULT_V count
   @POPNULL
   @PUSHI index @SHL @ADD FC_LIST_ITEMS @ADDI listptr @POPI itemslot
   @PUSHI itemslot @PUSHS
@ELSE
   @POPNULL
   @PUSH 0
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCListNew
:FCListNew
@PUSHRETURN
@Locals
   @Local capacity
   @Local bytes
   @Local listptr
@POPI capacity
@PUSHI capacity
@IF_LT_A FC_LIST_MINCAP
   @POPNULL
   @MA2V FC_LIST_MINCAP capacity
@ELSE
   @POPNULL
@ENDIF
@PUSHI capacity @ADD 1 @SHL @ADD FC_LIST_ITEMS @POPI bytes
@Call(VV) HeapNewObject MainHeapID bytes @POPI listptr
@PUSH 0 @PUSHI listptr @ADD FC_LIST_COUNT @POPS
@PUSHI capacity @PUSHI listptr @ADD FC_LIST_CAPACITY @POPS
@PUSH 0 @PUSHI listptr @ADD FC_LIST_ITEMS @POPS
@PUSHI listptr
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCListAppend
:FCListAppend
@PUSHRETURN
@Locals
   @Local listptr
   @Local itemptr
   @Local count
   @Local capacity
   @Local newcap
   @Local bytes
   @Local itemslot
   @Local newlist
@POPI itemptr
@POPI listptr
@PUSHI listptr @ADD FC_LIST_COUNT @PUSHS @POPI count
@PUSHI listptr @ADD FC_LIST_CAPACITY @PUSHS @POPI capacity
@PUSHI count
@IF_UGE_V capacity
   @POPNULL
   @PUSHI capacity @SHL @POPI newcap
   @PUSHI newcap @ADD 1 @SHL @ADD FC_LIST_ITEMS @POPI bytes
   @Call(VVV) HeapResizeObject MainHeapID listptr bytes @POPI newlist
   @PUSHI newlist
   @IF_ULT_A 100
      @POPNULL
      @PUSH 0
      @JMP FCListAppendDone
   @ENDIF
   @POPNULL
   @MV2V newlist listptr
   @MV2V newcap capacity
   @PUSHI capacity @PUSHI listptr @ADD FC_LIST_CAPACITY @POPS
@ELSE
   @POPNULL
@ENDIF
@PUSHI count @SHL @ADD FC_LIST_ITEMS @ADDI listptr @POPI itemslot
@PUSHI itemptr @PUSHI itemslot @POPS
@INCI count
@PUSHI count @PUSHI listptr @ADD FC_LIST_COUNT @POPS
@PUSHI count @SHL @ADD FC_LIST_ITEMS @ADDI listptr @POPI itemslot
@PUSH 0 @PUSHI itemslot @POPS
@PUSHI listptr
:FCListAppendDone
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCListFree
:FCListFree
@PUSHRETURN
@Locals
   @Local listptr
@POPI listptr
@PUSHI listptr
@IF_NOTZERO
   @POPNULL
   @Call(VV) HeapDeleteObject MainHeapID listptr @POPNULL
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCListFreeItems
:FCListFreeItems
@PUSHRETURN
@Locals
   @Local listptr
   @Local count
   @Local idx
   @Local itemslot
   @Local itemptr
@POPI listptr
@PUSHI listptr
@IF_NOTZERO
   @POPNULL
   @PUSHI listptr @ADD FC_LIST_COUNT @PUSHS @POPI count
   @MA2V 0 idx
   @PUSHI idx
   @WHILE_LT_V count
      @POPNULL
      @PUSHI idx @SHL @ADD FC_LIST_ITEMS @ADDI listptr @POPI itemslot
      @PUSHI itemslot @PUSHS @POPI itemptr
      @PUSHI itemptr
      @IF_NOTZERO
         @POPNULL
         @Call(VV) HeapDeleteObject MainHeapID itemptr @POPNULL
      @ELSE
         @POPNULL
      @ENDIF
      @INCI idx
      @PUSHI idx
   @ENDWHILE
   @POPNULL
   @Call(VV) HeapDeleteObject MainHeapID listptr @POPNULL
@ELSE
   @POPNULL
@ENDIF
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCStrEq
:FCStrEq
@PUSHRETURN
@Locals
   @Local left
   @Local right
   @Local leftlen
   @Local rightlen
   @Local result
@POPI right
@POPI left
@MA2V 0 result
@Call(V) strlen left @POPI leftlen
@Call(V) strlen right @POPI rightlen
@PUSHI leftlen
@IF_EQ_V rightlen
   @POPNULL
   @Call(VV) strcmp left right
   @IF_ZERO
      @POPNULL
      @MA2V 1 result
   @ELSE
      @POPNULL
   @ENDIF
@ELSE
   @POPNULL
@ENDIF
@PUSHI result
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCValidName
:FCValidName
@PUSHRETURN
@Locals
   @Local name
   @Local len
@POPI name
@Call(V) strlen name @POPI len
@PUSHI len
@IF_ZERO
   @POPNULL @PUSH 0  @JMP FCValidDone
@ENDIF
@IF_GT_A FC_NAME_LEN
   @POPNULL @PUSH 0  @JMP FCValidDone
@ENDIF
@POPNULL
@PUSH 1
:FCValidDone
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCValidNameTailChar
:FCValidNameTailChar
@SWP
@IF_GE_A "A\0" @IF_LE_A "Z\0" @POPNULL @PUSH 1 @RET @ENDIF @ENDIF
@IF_GE_A "a\0" @IF_LE_A "z\0" @POPNULL @PUSH 1 @RET @ENDIF @ENDIF
@IF_GE_A "0\0" @IF_LE_A "9\0" @POPNULL @PUSH 1 @RET @ENDIF @ENDIF
@IF_EQ_A "_\0" @POPNULL @PUSH 1 @RET @ENDIF
@POPNULL @PUSH 0
@RET
@ENDFUNCTION

@FUNCTION FCSkipWhite
:FCSkipWhite
@PUSHRETURN
@Locals
   @Local ptr
@POPI ptr
@PUSHII ptr @AND 0xff
@WHILE_NOTZERO
   @IF_EQ_A " \0"
      @POPNULL @INCI ptr @PUSHII ptr @AND 0xff
   @ELSE
      @IF_EQ_A "\t\0"
         @POPNULL @INCI ptr @PUSHII ptr @AND 0xff
      @ELSE
         @POPNULL @PUSH 0
      @ENDIF
   @ENDIF
@ENDWHILE
@POPNULL
@PUSHI ptr
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCTrimRight
:FCTrimRight
@PUSHRETURN
@Locals
   @Local str
   @Local end
@POPI str
@Call(V) strlen str @ADDI str @POPI end
@PUSHI end
@WHILE_GT_V str
   @POPNULL
   @DECI end
   @PUSHII end @AND 0xff
   @IF_EQ_A " \0"
      @POPNULL @PUSH 0  @POPII end
   @ELSE
      @IF_EQ_A "\t\0"
         @POPNULL @PUSH 0  @POPII end
      @ELSE
         @POPNULL @MV2V str end
      @ENDIF
   @ENDIF
   @PUSHI end
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCClearVarTable
:FCClearVarTable
@PUSHRETURN
@Locals
   @Local table
   @Local idx
   @Local slot
   @Local total
@POPI table
@PUSHI table @ADD FC_TABLE_TOTAL @PUSHS @POPI total
@PUSHI table @ADD FC_TABLE_HEADER @POPI slot
@MA2V 0 idx
@PUSHI idx
@WHILE_LT_V total
   @POPNULL
   @PUSH 0 @PUSHI slot @ADD FC_SLOT_HASH1 @POPS
   @PUSH 0 @PUSHI slot @ADD FC_SLOT_HASH2 @POPS
   @PUSH FC_SLOT_EMPTY @PUSHI slot @ADD FC_SLOT_FLAGS @POPS
   @PUSH FC_TYPE_EMPTY @PUSHI slot @ADD FC_SLOT_TYPE @POPS
   @PUSH 0 @PUSHI slot @ADD FC_SLOT_NAMEPTR @POPS
   @PUSH 0 @PUSHI slot @ADD FC_SLOT_VALUEPTR @POPS
   @PUSHI slot @ADD FC_SLOT_SIZE @POPI slot
   @INCI idx
   @PUSHI idx
@ENDWHILE
@POPNULL
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

# Future block parser entry points for the requested complete language:
@FUNCTION FCParseStatementList
:FCParseStatementList
@PUSHRETURN
@Locals
   @Local inptr
   @Local listptr
@POPI inptr
@Call(V) FCCompileStatementList inptr @POPI listptr
@PUSHI listptr
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION

@FUNCTION FCParseExpression
:FCParseExpression
@PUSHRETURN
@Locals
   @Local exprptr
@POPI exprptr
@Call(V) FCEvalExpr exprptr
@EndLocals
@POPRETURN
@RET
@ENDFUNCTION
