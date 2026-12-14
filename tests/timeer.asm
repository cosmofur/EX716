I commonDS.mc
L softstackDS.ld
:Index1 0
:Index2 0
.CODE 0
:Main .Entry Main
@PUSH 1
@ADM
@ForIA2B Index1 0 10
  @ForIA2B Index2 0 32
     @CALL FakeFar
  @Next Index2
@Next Index1
@END
.CODE 1
. 0x4000
@FUNCTION FakeFar
:FakeFar
@PRT "."
@RET
@ENDFUNCTION

