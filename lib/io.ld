# Some Helpfull IO funcitions.
! __LIB_IO_LOADED
M __LIB_IO_LOADED 1
I io.ref

L string.ld
M SIZESINCECOMMENT io.ld
G StrReadToChar
#
# StrReadToChar (StringPtr, Character as word, Length Limit)
# Reads from IO a string that ends with unique character rather than normal newline
#
@FUNCTION StrReadToChar
:StrReadToChar
   @PUSHRETURN
   @POPI SRCLimit
   @POPI SRCChar
   @POPI SRCStrPtr
   @PUSH 0 @POPII SRCStrPtr
:SRCReadNext
   @PUSHI SRCLimit @CMP 0 @POPNULL @JMPZ SRCDone
   @READC SRCReadCH
   @PUSHI SRCReadCH @AND 0xff00 @CMP 0 @POPNULL @JMPNZ SRCDone
   # A word store appends the character and writes the next terminator.
   @PUSHI SRCReadCH @AND 0xff @POPII SRCStrPtr
   @INCI SRCStrPtr @DECI SRCLimit
   @PUSHI SRCReadCH @CMPI SRCChar @POPNULL @JMPNZ SRCReadNext
:SRCDone
   @POPRETURN
   @RET
@ENDFUNCTION
::SRCLimit 0
::SRCChar 0
::SRCStrPtr 0
::SRCReadCH 0
ENDBLOCK
@SIZESINCE
ENDBLOCK
