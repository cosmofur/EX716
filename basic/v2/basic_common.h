! BASIC_COMMONFLAG
M BASIC_COMMONFLAG 1

# Constants
=ARG_TYPE_NUM  0
=ARG_TYPE_STR 1
=ARG_TYPE_WORD 3
=ARG_WORDS  3
=FLAG_VAL 0  
=FLAG_HEAP 1
=RUNCODE 0xd0
=LISTCODE 0xd1
=LOADCODE 0xd2
=SAVECODE 0xd3
=NEWCODE 0xd4
=QUITCODE 0xd5
=DIRCODE 0xd6
=TYPECODE 0xd7
=RENAMECODE 0xd8
=DELETECODE 0xd9
=HELPCODE 0xda


#
# Keywords: Core Control 0x80-0x9f
=IF_CODE      0x80
=THEN_CODE    0x81
=ELSE_CODE    0x82
=FOR_CODE     0x83
=TO_CODE      0x84
=STEP_CODE    0x85
=NEXT_CODE    0x86
=WHILE_CODE   0x87
=WEND_CODE    0x88
=GOTO_CODE    0x89
=GOSUB_CODE   0x8a
=RETURN_CODE  0x8b
=LET_CODE     0x8c      # Match up keywords that also happen to be commands.
=DIM_CODE     0x8d
=END_CODE     0x8e
=STOP_CODE    0x8f
=PRINT_CODE   0x90
=MEM_CODE     0x91
=INPUT_CODE   0x92
# I/O & Filesystem
=OPEN_CODE     0xa0
=CLOSE_CODE    0xa1
=FREAD_CODE    0xa2
=FWRITE_CODE   0xa3
=FGET_CODE     0xa4
=FPUT_CODE     0xa5
=SEEK_CODE     0xa6
=EOF_CODE      0xa7
=PRINTF_CODE   0xa8
# Screen UI
=CLS_CODE       0xb0
=MOVE_CODE      0xb1
=MOVEXY_CODE    0xb2
=COLOR_CODE     0xb3
=COLORFG_CODE   0xb4
=COLORBG_CODE   0xb5
=CURSOR_CODE    0xb6
# Math / Functions
=FIRST_FUNC_CODE 0xc0
=SIN_CODE     0xc0
=COS_CODE     0xc1
=TAN_CODE     0xc2
=ATAN_CODE    0xc3
=ABS_CODE     0xc4
=SGN_CODE     0xc5
=INT_CODE     0xc6
=RND_CODE     0xc7
=LEN_CODE     0xc8
=VAL_CODE     0xc9
=STR_STR      0xca
=STR_LEFT     0xcb
=STR_RIGHT    0xcc
=STR_MID      0xcd
=STR_CHR      0xce
=STR_ASC      0xcf
=LAST_FUNC_CODE 0xcf

# Logic
# These tokens share KeyWordTable with immediate commands. Keep them out of
# the 0xd0-0xda command range so AND/OR/NOT survive tokenization in programs.
=AND_TOKEN    0x93
=OR_TOKEN     0x94
=NOT_TOKEN    0x95
=ENDIF_CODE   0x96
# Data Catagoty and Multi character tolkens
=STRING_TOKEN   0xe0
=VAR_TOKEN      0xe1
=LINE_REFERENCE 0xe4
=NE_TOKEN       0xe5
=LE_TOKEN       0xe6
=GE_TOKEN       0xe7
=INT_TOKEN      0xe9
=FLOAT_TOKEN    0xea
=LONG_TOKEN     0xeb

#

=EOL_TOKEN      0xfb

# TokenizeStr collects the full identifier before doing an exact-length
# table lookup, so keyword order does not determine longest-match behavior.
# Keep each entry's length, spelling, and token word together.

::KeyWordTable $$5
::__ "GOSUB"
::__ GOSUB_CODE
::__ $$3
::__ "RUN"
::__ RUNCODE
::__ $$4
::__ "LIST"
::__ LISTCODE
::__ $$4
::__ "LOAD"
::__ LOADCODE
::__ $$4
::__ "SAVE"
::__ SAVECODE
::__ $$3
::__ "NEW"
::__ NEWCODE
::__ $$4
::__ "QUIT"
::__ QUITCODE
::__ $$4
::__ "HELP"
::__ HELPCODE
::__ $$3
::__ "DIR"
::__ DIRCODE
::__ $$4
::__ "TYPE"
::__ TYPECODE
::__ $$6
::__ "RENAME"
::__ RENAMECODE
::__ $$6
::__ "DELETE"
::__ DELETECODE
::__ $$5
::__ "PRINT"
::__ PRINT_CODE
::__ $$5
::__ "INPUT"
::__ INPUT_CODE
::__ $$7
::__ "COLORBG"
::__ COLORBG_CODE
::__ $$7
::__ "COLORFG"
::__ COLORFG_CODE
::__ $$6
::__ "CURSOR"
::__ CURSOR_CODE
::__ $$6
::__ "MOVEXY"
::__ MOVEXY_CODE
::__ $$6
::__ "PRINTF"
::__ PRINTF_CODE
::__ $$6
::__ "FWRITE"
::__ FWRITE_CODE
::__ $$6
::__ "RETURN"
::__ RETURN_CODE
::__ $$5
::__ "COLOR"
::__ COLOR_CODE
::__ $$5
::__ "FREAD"
::__ FREAD_CODE
::__ $$5
::__ "CLOSE"
::__ CLOSE_CODE
::__ $$5
::__ "PRINT"
::__ PRINT_CODE
::__ $$5
::__ "WHILE"
::__ WHILE_CODE
::__ $$5
::__ "ENDIF"
::__ ENDIF_CODE
::__ $$4
::__ "ATAN"
::__ ATAN_CODE
::__ $$4
::__ "MOVE"
::__ MOVE_CODE
::__ $$4
::__ "SEEK"
::__ SEEK_CODE
::__ $$4
::__ "FPUT"
::__ FPUT_CODE
::__ $$4
::__ "FGET"
::__ FGET_CODE
::__ $$4
::__ "OPEN"
::__ OPEN_CODE
::__ $$4
::__ "STOP"
::__ STOP_CODE
::__ $$4
::__ "GOTO"
::__ GOTO_CODE
::__ $$4
::__ "WEND"
::__ WEND_CODE
::__ $$4
::__ "NEXT"
::__ NEXT_CODE
::__ $$4
::__ "STEP"
::__ STEP_CODE
::__ $$4
::__ "ELSE"
::__ ELSE_CODE
::__ $$4
::__ "THEN"
::__ THEN_CODE
::__ $$4
::__ "STR$"
::__ STR_STR
::__ $$3
::__ "ASC"
::__ STR_ASC
::__ $$4
::__ "CHR$"
::__ STR_CHR
::__ $$3
::__ "VAL"
::__ VAL_CODE
::__ $$3
::__ "LEN"
::__ LEN_CODE
::__ $$3
::__ "RND"
::__ RND_CODE
::__ $$3
::__ "INT"
::__ INT_CODE
::__ $$3
::__ "SGN"
::__ SGN_CODE
::__ $$3
::__ "ABS"
::__ ABS_CODE
::__ $$3
::__ "TAN"
::__ TAN_CODE
::__ $$3
::__ "COS"
::__ COS_CODE
::__ $$5
::__ "LEFT$"
::__ STR_LEFT
::__ $$6
::__ "RIGHT$"
::__ STR_RIGHT
::__ $$4
::__ "MID$"
::__ STR_MID
::__ $$3
::__ "SIN"
::__ SIN_CODE
::__ $$3
::__ "CLS"
::__ CLS_CODE
::__ $$3
::__ "EOF"
::__ EOF_CODE
::__ $$3
::__ "END"
::__ END_CODE
::__ $$3
::__ "DIM"
::__ DIM_CODE
::__ $$3
::__ "LET"
::__ LET_CODE
::__ $$3
::__ "FOR"
::__ FOR_CODE
::__ $$3
::__ "MEM"
::__ MEM_CODE
::__ $$2
::__ "TO"
::__ TO_CODE
::__ $$2
::__ "IF"
::__ IF_CODE
::__ $$2
::__ "<>"
::__ NE_TOKEN
::__ $$2
::__ "<="
::__ LE_TOKEN
::__ $$2
::__ "=<"
::__ LE_TOKEN
::__ $$2
::__ ">="
::__ GE_TOKEN
::__ $$2
::__ "=>"
::__ GE_TOKEN
::__ $$3
::__ "AND"
::__ AND_TOKEN
::__ $$2
::__ "OR"
::__ OR_TOKEN
::__ $$3
::__ "NOT"
::__ NOT_TOKEN
::__ $$6
::__ "String"
::__ STRING_TOKEN
::__ $$6
::__ "Symbol"
::__ VAR_TOKEN
::__ $$7
::__ "LineNum"
::__ LINE_REFERENCE
::__ $$8
::__ "FloatNum"
::__ FLOAT_TOKEN
::__ $$7
::__ "LongNum"
::__ LONG_TOKEN
::__ $$1
::__ "?"
::__ PRINT_CODE
::__ $$1
::__ "="
::__ "=\0"
::__ $$1
::__ "+"
::__ "+\0"
::__ $$1
::__ "-"
::__ "-\0"
::__ $$1
::__ "*"
::__ "*\0"
::__ $$1
::__ "/"
::__ "/\0"
::__ $$1
::__ "^"
::__ "^\0"
::__ $$1
::__ "("
::__ "(\0"
::__ $$1
::__ ")"
::__ ")\0"
::__ $$1
::__ "<"
::__ "<\0"
::__ $$1
::__ ">"
::__ ">\0"
::__ $$1
::__ ","
::__ ",\0"
::__ $$1
::__ ";"
::__ ";\0"
::__ $$1
::__ "#"
::__ "#\0"
::__ $$1
::__ "^"
::__ "^\0"
::__ 0
=CommandTable KeyWordTable
=TokenTable KeyWordTable
::BasicHelpText "HELP\nRUN\nLIST\nNEW\nQUIT\nSAVE \"filename\"\nLOAD \"filename\"\nDIR [\"pattern\"]\nTYPE \"filename\"\nDELETE \"filename\"\nRENAME \"old\" \"new\"\nMEM [ON|OFF]\n\0"
::BasicHelpText2 "PRINT [expression|string|variable] [,] [;] (? is PRINT)\nINPUT [\"prompt\"[;|,]] variable [, variable...]\nLET variable = expression|string (LET may be omitted)\nDIM variable(count)\nIF expression THEN line-number or block IF ... THEN / ELSE / ENDIF\nWHILE expression / WEND\nGOTO line-number\nGOSUB line-number\nRETURN\n\0"
::BasicHelpText3 "FOR variable = start TO limit [STEP increment]\nNEXT [variable]\nEND\nABS(number)\nLEFT$(string, length)\nRIGHT$(string, length)\nMID$(string, start, length)\nLEN(string)\nVAL(string)\nSTR$(number)\nCHR$(number)\nASC(string)\nOperators: + - * /, comparisons = <> < <= > >=, AND OR NOT\nArguments: [optional], | separates alternatives, ... repeats\n\0"
#
# Return Codes:
=RET_OK 0           # Program RAN OK
=RET_ERROR 1        # Some sort of Run time error occured
=RET_BREAK 2        # User or app triggered break
=RET_EOP 3          # END of Program
# Error Runtime
=ERR_NONE             0
=ERR_SYNTAX           1
=ERR_DIV_ZERO         2
=ERR_UNDEF_VAR        3
=ERR_TYPE_MISMATCH    4
=ERR_BAD_GOTO         5
=ERR_BAD_RETURN       6
=ERR_OUT_RANGE        7
=ERR_MEMORY           8
=ERR_UNDEF_LINE       9
=ERR_STACK_OVERFLOW   10
=ERR_BAD_NEXT         11
# Error Resource
=ERR_OUT_OF_MEMORY    1
=ERR_STRING_SPACE     2
=ERR_NO_FILE_HANDLES  3
# IO Errors
=ERR_FILE_NOT_FOUND   1
=ERR_FILE_OPEN_FAIL   2
=ERR_FILE_READ_FAIL   3
=ERR_FILE_WRITE_FAIL  4
# Internal Error
=ERR_INTERNAL_FAULT   1

# Set Var Types, not arrays
=INT_TYPE 0
=LONG_TYPE 1
=FLOAT_TYPE 2
=STRING_TYPE 3
# Var Stucture offsets
=VAROFF_Name 0
=VAROFF_TypeID 2
=VAROFF_Pay1 4
=VAROFF_Pay2 6
=VAROFF_Next 8
#
=MaxVarNameLen 10
# BASIC runtime logic stack. Each frame is LOGIC_FRAME_SIZE bytes.
=LOGIC_FRAME_GOSUB 1
=LOGIC_FRAME_FOR   2
=LOGIC_FRAME_WHILE 3
=LOGIC_FRAME_OFF_TYPE       0
=LOGIC_FRAME_OFF_RESUME_BPC 2
=LOGIC_FRAME_OFF_VARPTR     4
=LOGIC_FRAME_OFF_VARTYPE    6
=LOGIC_FRAME_OFF_LIMIT_LOW  8
=LOGIC_FRAME_OFF_LIMIT_HIGH 10
=LOGIC_FRAME_OFF_STEP_LOW   12
=LOGIC_FRAME_OFF_STEP_HIGH  14
=LOGIC_FRAME_SIZE           16
=LOGIC_STACK_DEPTH          32
=LOGIC_STACK_BYTES          512

#USE  ADD32S
#USE  AND32
#USE  COMP232
#USE  DIV32S
#USE  MUL32S
#USE  i32tos
#USE  SUB32S

#USE HeapDefineMemory
#USE HeapDeleteObject
#USE HeapListMap
#USE HeapAvailable
#USE HeapNewObject
#USE HeapResizeObject

  
#USE DirReadEntry
#USE DiskClose
#USE DiskOpen
#USE DiskSetFileName
#USE DiskFileReadLine
#USE DiskFileWrite
#USE DiskNewBuffer
#USE DirWriteRawEntry
#USE FSFindFile
#USE FSReadHeader
#USE FSClearFileUsed
#USE SetDiskHeap
#USE file_open_basic
#USE strncpy
#USE strcmp
#USE strfndc
##USE strstr
  

P Starting to define the #USE for string.ld
#USE  itos
#USE  memcpy
#USE  stoi32
#USE  stoifirst
#USE  strcpy
#USE  strlen
#USE  strncmp
#USE  ISAlphaNum
#USE  ISNumeric
#USE  stoi
P end ofdefinintions of #USE for string.ld  

G BasicPanic

ENDBLOCK

  
