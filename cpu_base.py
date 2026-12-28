#!/usr/bin/env python3

# The thin cpu.py and cpu24.py entry points load this module with separate
# compatibility profiles.  These defaults keep direct imports of cpu_base
# equivalent to the CPU24 implementation.
CPU_PROFILE = globals().get("CPU_PROFILE", "cpu24")
LAUNCHER_FILE = globals().get("LAUNCHER_FILE", __file__)

import signal
import select
import numpy as np
import itertools
import sys
import os
try:
    import cpuCfunc
    HAS_CPUCFUNC = True
except ImportError:
    cpuCfunc = None
    HAS_CPUCFUNC = False
import re as re
import json
import atexit
try:
    import readline
    HAS_READLINE = True
except ImportError:
    readline = None
    HAS_READLINE = False
try:
    import readchar
    HAS_READCHAR = True
except ImportError:
    readchar = None
    HAS_READCHAR = False
import time
import bisect
import tempfile
import glob
import struct
import copy

try:
    import termios
    import tty
    import fcntl
    HAS_POSIX_TTY = True
except ImportError:
    termios = None
    tty = None
    fcntl = None
    HAS_POSIX_TTY = False

from contextlib import contextmanager
from collections import deque
from dataclasses import dataclass, field

@dataclass
class DynFunction:
    name: str
    body: list[str] = field(default_factory=list)
    uses: set[str] = field(default_factory=set)
    source_file: str = ""
    start_line: int = 0

from collections import defaultdict, deque


#import traceback


# Constants
CastPrintStr=1
CastPrintInt=2
CastPrintIntI=3
CastPrintSignI=4
CastPrintBinI=5
CastPrintChar=6
CastPrintStrI=11
CastPrintCharI=16
CastPrintHexI=17
CastPrintHexII=18
CastPrintErrMsg=19
CastSelectDisk=20
CastSeekDisk=21
CastWriteSector=22
CastSyncDisk=23
CastSelectDiskI=24
CastSeekDiskI=25
CastWriteSectorI=26
CastPrint32I=32
CastPrint32II=33
CastPrint32S=34
CastPrint32SignI=35
CastPrint32SignS=36
CastTapeWrite=40
CastTapeWriteI=41
CastEnd=99
CastDebugToggle=100
CastStackDump=102

PollReadIntI=1
PollReadStrI=2
PollReadCharI=3
PollSetNoEcho=4
PollSetEcho=5
PollReadCINoWait=6
PollSetRawCode=7
PollReSetRaw=8
PollTTYStateCode=9
PollStatusData=0
PollStatusEOF=1
PollStatusNoInput=2
PollStatusError=3
PollReadSector=22
PollReadTapeI=23
PollRewindTape=24
PollReadTime=25
PollReadSectorI=26
PollReadTape=27
DebugOut=sys.stderr
PrevPC=0
#  Error and Command codes sent between C and Python modules.
RC_END_PROGRAM=-1
RC_USER_HALT=-4
RC_DEBUG_TOGGLE=-11
RC_EVENT_SERVICE_FAIL=-12
RC_STACK_UNDERFLOW=-2
RC_STACK_OVERFLOW=-3
RC_INVALID_INPUT=-5
RC_DISK_SEEK_FAIL=-6
RC_DEVICE_READ_FAIL=-7
RC_DEVICE_MEM_FAIL=-8
RC_DEVICE_WRITE_FAIL=-9
RC_DEVICE_GENERAL_FAIL=-10

OPT_IFNDEF=1
OPT_IFDEF=2
OPT_IF_EQ=3
OPT_IF_NE=4
OPT_IF_LT=5
OPT_IF_GT=6

DBG_RUN      = 1   # emulator/runtime instruction trace: DissAsm per executed instruction
DBG_ASM      = 2   # assembler source/load/basic symbol trace
DBG_MACRO    = 3   # macro expansion before/after, brace expansion, % expansion
DBG_INTERNAL = 4   # stack frames, MacroVars, symbol history, low-level internals

MACRO_CONDITIONAL = {
    "!": OPT_IFNDEF,
    "?": OPT_IFDEF,
    "IFDEF": OPT_IFDEF,
    "IFNDEF": OPT_IFNDEF,
    "IF_EQ": OPT_IF_EQ,
    "IF_NE": OPT_IF_NE,
    "IF_LT": OPT_IF_LT,
    "IF_GT": OPT_IF_GT 
    }
#
# List of built in commands and how many arguments they take.
COMMAND_SPEC = {
    "ENDBLOCK":{"arity":0,"arg_kind":[]},
    "?": {"arity":1,"arg_kind":["word"]},
    "!": {"arity":1,"arg_kind":["word"]},
    "IFDEF": {"arity":1,"arg_kind":["word"]},
    "IFNDEF": {"arity":1,"arg_kind":["word"]},
    "IF_EQ": {"arity":2,"arg_kind":["word", "word"]},
    "IF_NE": {"arity":2,"arg_kind":["word","word"]},
    "IF_LT": {"arity":2,"arg_kind":["word","word"]},
    "IF_GT": {"arity":2,"arg_kind":["word","word"]},
    "I": {"arity":1,"arg_kind":["word"]},
    "L": {"arity":1,"arg_kind":["word"]},
    "D": {"arity":1,"arg_kind":["word"]},    
    "G": {"arity":1,"arg_kind":["word"]},
    "MF": {"arity":2,"arg_kind":["word","macro_token"]},
    "MA": {"arity":2,"arg_kind":["word"]},
    ".": {"arity":1,"arg_kind":["word"]},
    ".ORG": {"arity":1,"arg_kind":["word"]},
    ".CODE": {"arity":1,"arg_kind":["word"]},
    ".ENTRY": {"arity":1,"arg_kind":["word"]},
    ".DATA": {"arity":1,"arg_kind":["word"]},
    ".DATACOPY": {"arity":1,"arg_kind":["word"]},
    ".AUTO_BANK": {"arity":1,"arg_kind":["word"]},
    "AUTOBANK_CALL": {"arity":1,"arg_kind":["word"]},
    "JMP_TARGET_BANK": {"arity":1,"arg_kind":["word"]},
    "AUTOBANK_FUNCTION_BEGIN": {"arity":1,"arg_kind":["word"]},
    "AUTOBANK_FUNCTION_END": {"arity":1,"arg_kind":["word"]},
    ":": {"arity":-1,"arg_kind":["word"]},
    "=": {"arity":-2,"arg_kind":["word","equation"]},
    }

CPU24_ASSEMBLER_COMMANDS = {
    ".CODE", ".DATACOPY", ".AUTO_BANK", "AUTOBANK_CALL", "JMP_TARGET_BANK",
    "AUTOBANK_FUNCTION_BEGIN", "AUTOBANK_FUNCTION_END",
}
if CPU_PROFILE != "cpu24":
    for _command in CPU24_ASSEMBLER_COMMANDS:
        COMMAND_SPEC.pop(_command, None)

def dprint(level, *args, **kwargs):
    ctx = current_context
    if ctx is not None and ctx.Debug >= level:
        kwargs.setdefault("file", DebugOut)
        safeprint(*args, **kwargs)

def skip_ws(s, i=0):
    while i < len(s) and s[i].isspace():
        i += 1
    return i

if sys.platform == "win32":
    import msvcrt
    print("Windows Mode")
    def get_key():
        if msvcrt.kbhit():
            ch = msvcrt.getch()
            if ch in (b'\x00', b'\xe0'):   # special keys
                ch2 = msvcrt.getch()
                return 0x1000 | ch2[0]
            else:
                return ch[0]
        return None

    def setup_raw():
        # Windows: no setup needed, just use msvcrt
        return None

    def restore_tty(state):
        # Windows: nothing to restore
        pass

else:  # POSIX (Linux, macOS, Termux, etc.)

    def setup_raw(fd=None):
        if not HAS_POSIX_TTY or not sys.stdin.isatty():
            return None
        if fd is None:
            try:
                fd = sys.stdin.fileno()
            except (AttributeError, OSError):
                return None

        old_attrs = termios.tcgetattr(fd)
        old_flags = fcntl.fcntl(fd, fcntl.F_GETFL)

        new_attrs = termios.tcgetattr(fd)
        # iflag
        new_attrs[0] &= ~(termios.BRKINT | termios.ICRNL |
                          termios.INPCK | termios.ISTRIP | termios.IXON)
        # oflag
        new_attrs[1] &= ~termios.OPOST
        # cflag
        new_attrs[2] |= termios.CS8
        # lflag
        new_attrs[3] &= ~(termios.ICANON | termios.ECHO |
                          termios.IEXTEN | termios.ISIG)
        # cc
        new_attrs[6][termios.VMIN] = 0
        new_attrs[6][termios.VTIME] = 1   # 0.1s

        termios.tcsetattr(fd, termios.TCSANOW, new_attrs)
        fcntl.fcntl(fd, fcntl.F_SETFL, old_flags | os.O_NONBLOCK)
        return (fd, old_attrs, old_flags)

    def restore_tty(state):
        if state and HAS_POSIX_TTY:
            fd, old_attrs, old_flags = state
            termios.tcsetattr(fd, termios.TCSANOW, old_attrs)
            fcntl.fcntl(fd, fcntl.F_SETFL, old_flags)


    def get_key(fd=None):
        if fd is None:
            try:
                fd = sys.stdin.fileno()
            except (AttributeError, OSError):
                return None
        if CPU.char_queue:
            return ord(CPU.char_queue.pop(0))
        try:
            data = os.read(fd, 128)
            if not data:
                return -1
            chars = list(data.decode("latin-1"))
            CPU.char_queue.extend(chars)
        except BlockingIOError:
            return None
        except OSError:
            return -2

        return ord(CPU.char_queue.pop(0)) if CPU.char_queue else None            

#from pstats import SortKey

#from pathlib import Path


current_context = None



from dataclasses import dataclass
@dataclass
class SourceCommand:
    text: str
    filename: str
    resolved_filename: str
    line_num: int
    address: int
    origin: str="file"
    segments: list[str] | None = None
    tape_index: int | None = None

@dataclass
class ForwardRef:
    symbol: str
    address: int
    delta: int = 0
    file: str=""
    line:int | None=None
    relocation_addends: tuple = ()
    

def record_symbol_use(context, sym, addr, file=None, line=None):
    file = file or getattr(context, "CurrentSourceFile", "") or getattr(context, "ActiveFile", "")
    line = line or getattr(context, "CurrentSourceLine", 0) or getattr(context, "FileLineNum", None)

    context.UsedSymbols[sym] = context.UsedSymbols.get(sym, 0) + 1

    if not hasattr(context, "MissingSymbols"):
        context.MissingSymbols = {}

    entry = context.MissingSymbols.setdefault(sym, {"refs": []})
    entry["refs"].append((file, line, addr))


class AssemblerContext:
    def __init__(self):
        # Memory and address state
        self.address = 0
        self.dataaddress = 0
        self.highaddress = 0
        self.highwater = 0
        self.codehighaddress = 0
        self.Entry = 0
        self.EntryBank = 0
        self.EntryExplicit = False
        self.LegacyEntry = None
        self.LegacyEntryBank = 0
        self.CodeSegment = 0
        self.CodeAddresses = {0: 0}
        self.CodeLabelBanks = {}
        self.PreviousCodeLabelBanks = {}
        self.JumpBankReferences = []
        self.DataLabelBanks = {}
        self.RelocatableOutput = False
        self.RelocatableSymbols = {}
        self.ImageRelocations = {}
        self.RelocationNearBranches = set()
        self.DEFMEMSIZE = MAXPHYSMEM if CPU_PROFILE == "cpu24" else 0x10000
        self.InitialDS = 0
        self.DataCopyBank = None
        # Keep per-segment watermarks in a fixed bank-indexed table.  The
        # explicit 256 entries make automatic bank selection and placement
        # independent of whichever segment was assembled most recently.
        self.SegmentHighWater = [0] * 256
        self.TouchedBanks = [False] * 256
        # EXGC owns its MMIO/framebuffer bank; automatic code placement must
        # leave it available even when no guest bytes have been assembled
        # there yet.
        self.ReservedBanks = {0xFC} if CPU_PROFILE == "cpu24" else set()
        self.AutoBankVeneerActive = False
        self.DataByteLocations = set()
        self.CodeSegments = {0}
        self.DataSegments = set()
        self.AdminFlag = 0
        self.Fast = False
        self.CrossCheck = False
        self.DeviceHandle = None
        self.LoadDepth = 0
        # Shared FIFO for scripted commands, including nested debuggers.
        self.DebuggerCommands = deque()
        


        # Labels and variables
        self.FileLabels = {}
        self.GlobeLabels = {}
        self.FWORDLIST = []
        self.FBYTELIST = []
        self.DefinedSymbols = set()
        from collections import defaultdict
        self.UsedSymbols = defaultdict(int)
        self.GlobalDeclarations = (
            {"END__", "__CEND", "__DEND"}
            if CPU_PROFILE == "cpu24" else {"END__"}
        )
        self.GlobalDeclInfo={}
        self.StructStack = []
        self.UseRequested = set()
        self.KeepDynamicLibraries = False
        self.QuietAssemblyOutput = False
        self.DynamicLibraryTempFiles = []

        # Commands are recorded before expansion or mutation.  Automatic
        # banking will use this tape to replay a function transaction without
        # rewinding a physical source file.
        self.CommandTape = []
        self.CommandPosition = -1
        self.AutoBank = CPU_PROFILE == "cpu24"
        self.CodeModel = "auto" if CPU_PROFILE == "cpu24" else "near"
        self.FarCodeMode = 0
        self.FarCodeRelocations = []
        self.CodeBanksUsed = set()
        # Far entries plus caller stubs are emitted per cross-bank call/target
        # pair.  A 1 KiB tail is enough for simple probes but not a C runtime
        # such as MapMaker; reserve 8 KiB so placement accounts for them.
        self.AutoBankVeneerBytes = 8192
        self.AutoBankFunctions = {}
        self.AutoBankActiveFunction = None
        self.AutoBankFunctionHistory = []
        self.AutoBankCapture = None
        self.AutoBankCaptureEnabled = True
        self.AutoBankCallRelocations = []
        self.AutoBankVeneersEmitted = False
        # Per-tentative-function layout state.  It is meaningful only while
        # AutoBankActiveFunction is set; ordinary assembly retains its
        # established 16-bit address wrapping behavior.
        self.AutoBankOverflow = False
        self.AutoBankHighOffset = 0
        

        # Macro state
        # HIGH_BANK is an assembler-maintained numeric macro.  It is updated
        # whenever a segment directive selects a higher bank, so sources can
        # request the next free high bank with `.CODE HIGH_BANK+1`.
        self.HighBank = 0
        self.MacroData = ({
            "HIGH_BANK": "0",
            "CURRENT_CODE_BANK": "0",
            "CURRENT_DATA_BANK": "0",
        } if CPU_PROFILE == "cpu24" else {})
        self.MacroPCount = ({
            "HIGH_BANK": 0,
            "CURRENT_CODE_BANK": 0,
            "CURRENT_DATA_BANK": 0,
        } if CPU_PROFILE == "cpu24" else {})
        self.MacroVars = ['0'] * 64
        self.MacroBlockStack = []
        self.CurrentMacroID = None        

        self.varcntstack = [0] * 16
        self.varbaseSP = 0
        self.varbaseNext = 0
        self.ActiveMacro = False
        self.ActiveMacroName = ""
        self.MacroLine = ""
        self.backfill = ""

        # File and line tracking
        self.ActiveFile = ""
        self.ActiveResolvedFile = ""
        self.DeviceFile = 0
        self.FileLineNum = 0
        self.UniqueLineNum = 0
        self.LocalID = ""
        self.LORGFLAG = 0
        self.SkipBlock = 0
        self.AddressedLinesSeen = set()
        self.CurrentLineBeingParsed = 0
        self.LastLineText = ""

        # Data segment state
        self.ExpectData = 0
        self.DataSegment = -1
        self.EmittingData = False

        # Debug/Options
        self.Debug = 0
        self.GlobalOptCnt = 0
        # Runtime bank telemetry records the active segment registers once per
        # Python-emulated instruction, making far calls visible in the summary.
        self.BankCodeCounts = {}
        self.BankTransitions = {}
        self.BankDataSegments = set()
        self.BankExtraSegments = set()
        self._LastExecutionCS = None
        self.Remote = False
        self.watchpoints = []
        self.Monitor = []
        self.TraceTailSize = 0
        self.TraceTail = None

    def note_bank(self, bank):
        """Expose the highest selected assembly bank as HIGH_BANK."""
        bank = int(bank)
        if 0 <= bank < len(self.TouchedBanks):
            self.TouchedBanks[bank] = True
        if bank > self.HighBank:
            self.HighBank = bank
            self.MacroData["HIGH_BANK"] = str(bank)
            self.MacroPCount["HIGH_BANK"] = 0

    def record_command(self, command):
        """Assign a stable replay-tape position before command mutation."""
        if command.tape_index is None:
            command.tape_index = len(self.CommandTape)
            self.CommandTape.append(SourceCommand(
                text=command.text,
                filename=command.filename,
                resolved_filename=command.resolved_filename,
                line_num=command.line_num,
                address=command.address,
                origin=command.origin,
                segments=command.segments,
                tape_index=command.tape_index,
            ))
        self.CommandPosition = command.tape_index

    def record_execution_segments(self, cs, ds, es):
        """Record the segment registers used for one interpreted opcode."""
        cs, ds, es = int(cs), int(ds), int(es)
        self.BankCodeCounts[cs] = self.BankCodeCounts.get(cs, 0) + 1
        self.BankDataSegments.add(ds)
        self.BankExtraSegments.add(es)
        if self._LastExecutionCS is not None and self._LastExecutionCS != cs:
            edge = (self._LastExecutionCS, cs)
            self.BankTransitions[edge] = self.BankTransitions.get(edge, 0) + 1
        self._LastExecutionCS = cs

    def bank_execution_report(self):
        if not self.BankCodeCounts:
            return "Bank activity: unavailable (fast native execution)"
        code = ", ".join(
            f"CS{bank}={count}" for bank, count in sorted(self.BankCodeCounts.items()))
        data = ", ".join(str(bank) for bank in sorted(self.BankDataSegments))
        extra = ", ".join(str(bank) for bank in sorted(self.BankExtraSegments))
        transitions = ", ".join(
            f"{source}->{target}={count}"
            for (source, target), count in sorted(self.BankTransitions.items()))
        return (f"Bank activity: code [{code}]; DS [{data or '-'}]; "
                f"ES [{extra or '-'}]; CS transitions "
                f"[{transitions or '-'}]")
    def max_macro_arg_index(self,body):
        nums=[int(x) for x in re.findall(r"%([0-9]+)", body)]
        return max(nums, default=0)
        
    def define_macro(self, name, body, filename=None, resolved_filename=None, line_num=None):
        self.MacroData[name] = body
        self.MacroPCount[name] = self.max_macro_arg_index(body)

        if hasattr(self, "MacroDefInfo"):
            self.MacroDefInfo[name] = (filename, resolved_filename, line_num)
        dprint(DBG_MACRO, f"[DEFINE MACRO] {name} = {body!r}")

    def macro_or_label_exists(self, name):
        name = name.strip()

        if name in self.MacroData:
            return True

        lname = IsLocalVar(name, self)
        if lname in self.FileLabels:
            return True

        if name in self.GlobeLabels:
            return True

        return False
    
    def push_block(self, executing, block_type="UNKNOWN"):
        block= {
            "executing": executing,
            "else_seen": False,
            "id": self._next_block_id(),            
            "line": f"{current_context.ActiveFile}:{current_context.FileLineNum+1}",
            "type":block_type
            }
        self.MacroBlockStack.append(block)
        dprint(DBG_ASM,f"[MB PUSH] depth={len(self.MacroBlockStack):02d} "
                  f"id={block['id']} type={block['type']} exec={block['executing']} "
                  f"{block['line']}")
    def _next_block_id(self):
        if not hasattr(self, "_block_counter"):
            self._block_counter = 0
        self._block_counter += 1
        return self._block_counter

    def pop_block(self):
        if not self.MacroBlockStack:
            safeprint(f"[MB POP ERROR] EMPTY STACK @ {current_context.ActiveFile}:{current_context.FileLineNum+1}", file=DebugOut)
            CPU.raiseerror(f"100 ENDBLOCK without matching Start {current_context.ActiveFile}:{current_context.FileLineNum+1}")

        block = self.MacroBlockStack.pop()
        dprint(DBG_ASM,f"[MB POP ] depth={len(self.MacroBlockStack):02d} "
                  f"id={block['id']} type={block['type']} exec={block['executing']} "
                  f"(opened @ {block['line']}) "
                  f"-> closed @ {current_context.ActiveFile}:{current_context.FileLineNum+1}")
        dprint(DBG_MACRO,f"[MACRO Pop_Block]: {block}")

    
    def current_block(self):
        if not self.MacroBlockStack:
            return None
        return self.MacroBlockStack[-1]

    def parent_executing(self):
        return all(b["executing"] for b in self.MacroBlockStack[:-1])

    def is_executing(self):
        result = all(b["executing"] for b in self.MacroBlockStack)
        dprint(DBG_ASM, f"[MB EXEC?] depth={len(self.MacroBlockStack)} result={result} stack={self.MacroBlockStack}")
        return result

        
    def evaluate_condition(self, key, line, filename, CPU):
        spec = COMMAND_SPEC[key]
        consumed = len(key)

        args = []
        for kind in spec["arg_kind"]:
            consumed = skip_ws(line, consumed)

            if kind == "equation":
                arg, used = nextwordequation(line[consumed:])
            else:
                arg, used = nextwordplus(line[consumed:])

            if not arg:
                CPU.raiseerror(f"Missing argument for {key}")

            args.append(arg)
            consumed += used

        if key in ("?", "IFDEF"):
            result = self.macro_or_label_exists(args[0])
        elif key in ("!", "IFNDEF"):
            result = not self.macro_or_label_exists(args[0])
        elif key == "IF_EQ":
            result = self.eval_arg(args[0], filename, CPU) == self.eval_arg(args[1], filename, CPU)
        elif key == "IF_NE":
            result = self.eval_arg(args[0], filename, CPU) != self.eval_arg(args[1], filename, CPU)
        elif key == "IF_LT":
            result = self.eval_arg(args[0], filename, CPU) < self.eval_arg(args[1], filename, CPU)
        elif key == "IF_GT":
            result = self.eval_arg(args[0], filename, CPU) > self.eval_arg(args[1], filename, CPU)
        else:
            CPU.raiseerror(f"Unknown conditional {key}")

        return result, consumed

    def eval_arg(self, arg, filename, CPU):
        arg = expand_unquoted_text(arg, filename, self, CPU)

        try:
            value, used = FirstPassVal(
                arg,
                self,
                filename=filename,
                allow_braces=True,
            )
            if not arg[used:].strip():
                return value
        except Exception:
            pass

        return arg

    
path_root = os.path.abspath("lib")
sys.path.append(str(path_root))



MacroStack = []
breakpoints = []
tempbreakpoints = []
watchbreaks = {}
UniqueLineNum = 0
EchoFlag = False
UniqueID = 0
LastMLen = []


WW_EQUAL=1
WW_NOT_EQUAL=2
WW_B_EQUAL=3
WW_B_NOT_EQUAL=4

OPS = {
    WW_EQUAL:    lambda a, b: a==b,
    WW_NOT_EQUAL: lambda a, b: a!=b,
    WW_B_EQUAL:    lambda a, b: (a & 0xff) == (b & 0xff),
    WW_B_NOT_EQUAL:    lambda a, b: (a & 0xff) != (b & 0xff)
}


GLOBALFLAG = 1
LOCALFLAG = 2
MAXMEMSP = 0xffff
MAXPHYSMEM = 0x1000000
EXGC_SEGMENT = 0xfc
EXGC_BASE = EXGC_SEGMENT << 16
EXGC_MMIO_START = 0xf800
EXGC_VIDEO_PAGE = 0xf802
EXGC_VIDEO_MODE = 0xf804
EXGC_SPRITE_CONTROL = 0xf808
EXGC_VIDEO_TIMING = 0xf800
EXGC_VIDEO_FRAME = 0xf814
EXGC_PALETTE_BASE = 0xf840
EXGC_VISIBLE_SCANLINES = 192
EXGC_TOTAL_SCANLINES = 262
EXGC_INSTRUCTIONS_PER_SCANLINE = 256
EXGC_DEFAULT_PALETTE = (0x0000, 0x4210, 0x001f, 0x03ff,
                        0x7c00, 0x7c1f, 0x7fe0, 0x7fff,
                        0x2108, 0x6318, 0x021f, 0x03ff,
                        0x7c10, 0x7c1f, 0x7ff0, 0x7fff)
MAXHWSTACK = 0xff - 2


InDebugger = False

CPUPATH = os.getenv('CPUPATH')
JSONFNAME = "CPU.json"

if CPUPATH is None:
    CPUPATH = os.pathsep.join((".", "../lib/", "./lib/"))
for testpath in CPUPATH.split(os.pathsep):
    candidate_json = os.path.join(testpath, JSONFNAME)
    if os.path.exists(candidate_json):
        JSONFNAME = candidate_json
with open(JSONFNAME, "r") as openfile:
    SymToValMap = json.load(openfile)
OPTLIST = []
OPTSYM = []
OPTDICT = {}

# Instructions requiring the CPU24 architecture.
#
# PUSHB (63) is intentionally excluded from this set
# because it is supported by both CPU profiles.

CPU24_ONLY_OPCODES = frozenset(range(56, 63))

for opcode, mnemonic, size in SymToValMap:

    # Preserve compatibility with the classic CPU.
    if CPU_PROFILE != "cpu24":
        if opcode in CPU24_ONLY_OPCODES:
            continue

    mnemonic = mnemonic.encode(
        'ascii', 'ignore'
    ).decode('utf-8', 'ignore')

    OPTLIST.append(opcode)

    # OPTSYM is indexed by numeric opcode.
    #
    # Extend the list as necessary so that gaps
    # in opcode assignments do not cause subsequent
    # mnemonics to be assigned incorrect indices.

    while len(OPTSYM) <= opcode:
        OPTSYM.append("")

    OPTSYM[opcode] = mnemonic

    # Both mnemonic and numeric lookups reference
    # the same instruction definition.

    definition = [opcode, mnemonic, size]

    OPTDICT[mnemonic] = definition
    OPTDICT[str(opcode)] = definition

try:
    _fd = sys.stdin.fileno()
except (AttributeError, OSError):
    _fd = None
old_settings = None
_saved_attrs = None
if _fd is not None and HAS_POSIX_TTY and sys.stdin.isatty():
    old_settings = termios.tcgetattr(_fd)
    def restore_tty():
        try:
            termios.tcsetattr(_fd, termios.TCSADRAIN, old_settings)
        except Exception:
            pass
elif sys.platform == "win32":
    def restore_tty():
        pass
else:
    def restore_tty():
        pass






# --- Echo toggle only ---
def PollSetNoEchoFunc(arg=None):
    """Turn echo off, leave canonical mode as-is."""
    if _fd is None or not HAS_POSIX_TTY or not sys.stdin.isatty():
        return
    attrs = termios.tcgetattr(_fd)
    attrs[3] &= ~termios.ECHO
    termios.tcsetattr(_fd, termios.TCSANOW, attrs)

def PollSetEchoFunc(arg=None):
    """Turn echo back on, leave canonical mode as-is."""
    if _fd is None or not HAS_POSIX_TTY or not sys.stdin.isatty():
        return
    attrs = termios.tcgetattr(_fd)
    attrs[3] |= termios.ECHO
    termios.tcsetattr(_fd, termios.TCSANOW, attrs)

# --- Raw mode ---

_saved_attrs = None
_saved_flags = None
_poll_raw_active = False


def PollSetRawFunc(arg=None):
    """Put terminal into raw, non-blocking mode when supported."""
    global _saved_attrs, _saved_flags, _poll_raw_active

    if _fd is None or not HAS_POSIX_TTY or not sys.stdin.isatty():
        return

    if _saved_attrs is None:
        _saved_attrs = termios.tcgetattr(_fd)

    if _saved_flags is None:
        _saved_flags = fcntl.fcntl(_fd, fcntl.F_GETFL)

    tty.setraw(_fd)

    attrs = termios.tcgetattr(_fd)
    attrs[6][termios.VMIN] = 0
    attrs[6][termios.VTIME] = 1
    termios.tcsetattr(_fd, termios.TCSANOW, attrs)

    fcntl.fcntl(
        _fd,
        fcntl.F_SETFL,
        _saved_flags | os.O_NONBLOCK
    )
    _poll_raw_active = True

def PollReSetRawFunc(arg=None):
    """Restore terminal state from before PollSetRawFunc."""
    global _saved_attrs, _saved_flags, _poll_raw_active

    if not HAS_POSIX_TTY:
        return

    if _saved_attrs is None and _saved_flags is None:
        return

    try:
        # Discard unread terminal input while still in raw mode.
        termios.tcflush(_fd, termios.TCIFLUSH)

    except termios.error:
        # Flushing is best effort.
        pass

    finally:
        if _saved_attrs is not None:
            termios.tcsetattr(
                _fd,
                termios.TCSADRAIN,
                _saved_attrs
            )

        if _saved_flags is not None:
            fcntl.fcntl(
                _fd,
                fcntl.F_SETFL,
                _saved_flags
            )

        _saved_attrs = None
        _saved_flags = None
        _poll_raw_active = False
        

def PollTTYStateFunc(arg=None):
    print("PollTTYState")
    if _fd is None or not HAS_POSIX_TTY or not sys.stdin.isatty():
        print("TTY state is not available in this Python environment.")
        return
    attrs = termios.tcgetattr(_fd)
    iflag, oflag, cflag, lflag, ispeed, ospeed, cc = attrs
    print("iflag:", hex(iflag))
    print("oflag:", hex(oflag))
    print("cflag:", hex(cflag))
    print("lflag:", hex(lflag))
    print("cc[VMIN]:", cc[termios.VMIN], "cc[VTIME]:", cc[termios.VTIME])

    # Human-friendly summary
    print("ECHO:", bool(lflag & termios.ECHO))
    print("ICANON:", bool(lflag & termios.ICANON))
    print("ISIG:", bool(lflag & termios.ISIG))
    print("IEXTEN:", bool(lflag & termios.IEXTEN))

    

atexit.register(restore_tty)

_sigint_debugger_active = False

def shandler(signum, frame):
    global _sigint_debugger_active
    restore_tty()
    print("Ctrl-C\x1b[?1000l\x1b[?25h\n", flush=True)
    if _sigint_debugger_active:
        # Avoid recursively entering input() while the debugger is reading.
        raise SystemExit(130)
    _sigint_debugger_active = True
    debugger("",current_context)
    sys.exit(1)   # exit cleanly

signal.signal(signal.SIGINT, shandler)


def digitsonly(s):
    s=str(s)
    digits = ''.join(c for c in s if c.isdigit())
    return digits if digits else "0"


def create_new_filename(original_filename, new_extension):
    # Get the base filename without the extension
    base_filename = os.path.splitext(original_filename)[0]

    # Create the new filename by adding the new extension
    new_filename = f"{base_filename}.{new_extension}"

    return new_filename


def create_new_unique():
    global UniqueID,current_context,FileLineData
    UniqueID = UniqueID+1
    return "U_%06x_" % UniqueID
#    return "U_%06x%0x4_" % (UniqueID,current_context.address) 


def validatestr(instr, typecode):
    # When we call int() function we must first make sure the string passed if value for that
    # numeric base. We support hex, octal, binary and 'decimal'
    instr=instr.lower()
    if typecode == 16:
        alpha = "0123456789abcdefABCDEF-+x"
    elif typecode == 2:
        alpha = "01+-xb"
    elif typecode == 8:
        alpha = "01234567+-xo"
    elif typecode == 10:
        alpha = "0123456789+-"
    else:
        CPU.raiseerror(f"130 Unknown base typecode: {typecode}")
    for cc in instr:
        if not (cc in alpha):
            CPU.raiseerror("140 String %s is not valid for base %d" % (instr, typecode))
    return (int(instr, 0))

LocVarHist = {}
ActiveLabelHistoryUndoLog = None


class LabelHistoryUndoLog:
    """Record only label-history changes made by one tentative function."""

    def __init__(self):
        self.initial_lengths = {}
        self.closed_ranges = {}

    def record_append(self, name, history):
        self.initial_lengths.setdefault(name, len(history))

    def record_close(self, name, index, old_end):
        self.closed_ranges.setdefault((name, index), old_end)

    def rollback(self):
        global LocVarHist

        for (name, index), old_end in reversed(tuple(self.closed_ranges.items())):
            history = LocVarHist.get(name)
            if history is not None and index < len(history):
                history[index]["end"] = old_end

        for name, initial_length in self.initial_lengths.items():
            history = LocVarHist.get(name)
            if history is None:
                continue
            del history[initial_length:]
            if not history:
                del LocVarHist[name]



#def UpdateVarHistory(varname, value, address):
#   global LocVarHist
#    LocVarHist.setdefault(varname, []).append((int(value), int(address)))


def UpdateVarHistory(varname, value, address):
    global LocVarHist, ActiveLabelHistoryUndoLog

    address = int(address)
    value = int(value)

    history = LocVarHist.setdefault(varname, [])
    if ActiveLabelHistoryUndoLog is not None:
        ActiveLabelHistoryUndoLog.record_append(varname, history)

    # Lifetimes are scoped to one code bank. Close only the latest open
    # definition in this bank; an offset in another CS is unrelated.
    bank = address >> 16
    for index in range(len(history) - 1, -1, -1):
        previous = history[index]
        if (previous["start"] >> 16) != bank:
            continue
        if previous.get("end") == ((bank << 16) | 0xffff):
            if ActiveLabelHistoryUndoLog is not None:
                ActiveLabelHistoryUndoLog.record_close(
                    varname, index, previous.get("end")
                )
            previous["end"] = address - 1
        break

    history.append({
        "value": value,
        "start": address,
        "end": (bank << 16) | 0xffff,
    })
    dprint(DBG_INTERNAL,f"HIST {varname} value={value} address={address}")


def FindHistoricVal(varname, testaddress, context=None):
    global LocVarHist

    testaddress = int(testaddress)

    def in_range(entry):
        start = entry["start"]
        end = entry["end"]
        if testaddress < start:
            return False
        if end is not None and testaddress > end:
            return False
        return True

    # 1) Exact-name lookup, but active/in-range only.
    exact_history = LocVarHist.get(varname)
    if exact_history:
        candidates = [e for e in exact_history if in_range(e)]
        if candidates:
            best = max(candidates, key=lambda e: e["start"])
            return best["value"]

    # 2) Prefix/scoped lookup.
    prefix = f"{varname}__"
    candidates = []

    for name, history in LocVarHist.items():
        if not name.startswith(prefix):
            continue
        for entry in history:
            if in_range(entry):
                candidates.append(entry)

    if candidates:
        best = max(candidates, key=lambda e: e["start"])
        return best["value"]

    # 3) A library-scoped constant can be needed after execution has left the
    # source range where it was defined (for example, Stage 2 debugger work).
    # Resolve it only when every matching scoped definition has one value.
    scoped_values = set()
    for name, history in LocVarHist.items():
        if name.startswith(prefix):
            scoped_values.update(entry["value"] for entry in history)
    if len(scoped_values) == 1:
        return scoped_values.pop()

    # 4) Handle cases where it is not a declared global but has one history.
    if exact_history and len(exact_history) == 1:
        return exact_history[0]["value"]
    # 5) No active or unique value found.
    return None


def Sort_And_Combine_Labels(inboundtext):

    if isinstance(inboundtext, str):
        words = inboundtext.split()
    else:
        print("inbound text is not string:", inboundtext)
        return inboundtext


    processed_words = set()

    for word in words:
        if not word.startswith('__'):
            head_word = re.split('__', word)[0]
            processed_words.add(head_word)
    words = sorted(processed_words)
    groups = {
        "M": [],
        "other":[],
        }
    for word in words:
        if word.startswith("M."):
            groups["M"].append(word)
        else:
            groups["other"].append(word)
    for group in groups.values():
        group = sorted(set(group))
        group = list(set(group[:3]))
    groups["M"]=sorted(set(groups["M"]))
    groups["other"]=sorted(set(groups["other"]))
    return " ".join(groups["other"]+groups["M"])

def handle_data_label(line, filename, context, CPU):
    # line is already after the leading '::'
    label, used = nextword(line)
    if not label:
        CPU.raiseerror(f"150 Missing label in '::' directive {filename}:{context.FileLineNum}")

    rest = line[used:].lstrip()
    workingaddress = (
        context.dataaddress
        if context.DataSegment != -1
        else context.address
    )

    if label != "__":
        sym = IsLocalVar(label, context)
        logical_address = (
            workingaddress & 0xffff
            if context.DataSegment != -1
            else workingaddress
        )
        context.FileLabels[sym] = logical_address
        if context.RelocatableOutput:
            context.RelocatableSymbols[sym] = workingaddress >> 16
        if context.DataSegment != -1:
            context.DataLabelBanks[sym] = context.DataSegment
        context.DefinedSymbols.add(sym)

        if label in context.GlobalDeclarations:
            context.GlobeLabels[label] = logical_address
            if context.DataSegment != -1:
                context.DataLabelBanks[label] = context.DataSegment
            context.DefinedSymbols.add(label)

        UpdateVarHistory(sym, logical_address, context.address)

    if not rest:
        CPU.raiseerror(f"160 Missing initializer for '::' {label}")

    initializer, used = nextwordplus(rest)
    if not initializer:
        CPU.raiseerror(f"160 Missing initializer for '::' {label}")
    rest = rest[used:].lstrip()

    repeat = 1
    marker, marker_used = nextword(rest)
    if marker == "*":
        rest = rest[marker_used:].lstrip()
        count_expr, count_used = nextwordequation(rest)
        if not count_expr:
            CPU.raiseerror(f"170 Missing repeat count for '::' {label}")
        count_expr = expand_brace_refs(
            count_expr, filename, context, CPU, preserve_unresolved=False
        )
        repeat = DecodeStr(count_expr, workingaddress, CPU, True, context)
        if not isinstance(repeat, int):
            CPU.raiseerror(
                f"180 Repeat count '{count_expr}' must resolve on first pass "
                f"of '::' {label}"
            )
        if repeat < 0:
            CPU.raiseerror(
                f"190 Repeat count '{count_expr}' cannot be negative in '::' {label}"
            )
        rest = rest[count_used:].lstrip()

    source_initializer = initializer
    initializer = expand_brace_refs(
        initializer, filename, context, CPU, preserve_unresolved=True
    )
    old_emitting_data = context.EmittingData
    context.EmittingData = True
    try:
        for _ in range(repeat):
            workingaddress = DecodeStr(
                initializer, workingaddress, CPU, False, context,
                source_expression=source_initializer,
            )
    finally:
        context.EmittingData = old_emitting_data

    if context.DataSegment != -1:
        context.dataaddress = workingaddress
        if context.dataaddress > context.highaddress:
            context.highaddress = context.dataaddress
    else:
        context.address = workingaddress
        if context.address > context.codehighaddress:
            context.codehighaddress = context.address

    return rest


class InputFileData:
    def __init__(self):
        self.file_data={}  # map filenams to linenumber and memory
        self.address_map = {} # map address to filenames, line numbers)
        self.sorted_addresses = []

    def add_entry(self, filename, line_number, memory_address):
        if filename not in self.file_data:
            self.file_data[filename] = {}
        if line_number not in self.file_data[filename]:
            self.file_data[filename][line_number] = []
        self.file_data[filename][line_number].append(memory_address)
        if memory_address not in self.address_map:
            bisect.insort(self.sorted_addresses, memory_address)
        self.address_map[memory_address] = (filename, line_number)


    def get_line_info(self, memory_address, exact=False):
        if memory_address in self.address_map:
            return self.address_map[memory_address]
        if exact:
            return None
        pos=bisect.bisect_right(self.sorted_addresses, memory_address)
        if pos==0:
            return None
        nearest_lower_address = self.sorted_addresses[pos-1]
        if (nearest_lower_address >> 16) != (memory_address >> 16):
            return None
        return self.address_map[nearest_lower_address]

    def get_nearest_address(self, filename, line_number):
        matching_files = [
            afile for afile in self.file_data
            if line_number in self.file_data[afile]
        ]

        if filename not in self.file_data:
            if len(matching_files) > 1:
                print("Multiple Matches for Line:(%d) : Re-enter with one of the following." % line_number)
                for afile in matching_files:
                    addr = self.file_data[afile][line_number][0]
                    print("%s:%d:%04x" % (afile, line_number, addr))
                return None
            elif len(matching_files) == 1:
                filename = matching_files[0]
            else:
                return None

        lines = sorted(self.file_data[filename].keys())

        closest_line = None
        for ln in lines:
            if ln >= line_number:
                closest_line = ln
                break

        if closest_line is None:
            return None

        address = self.file_data[filename][closest_line][0]
        return (filename, closest_line, address)

FileLineData = InputFileData()

class EXGCDevice:
    """Memory-backed Phase 2 EXGC MMIO shared with native fast execution."""
    def __init__(self, memory):
        self.memory = memory
        self.timing_phase = 0
        self.scanline = 0
        self.frame = 0

    def _write_word(self, address, value):
        self.memory[address] = value & 0xff
        self.memory[address + 1] = (value >> 8) & 0xff

    def reset(self):
        self.memory[EXGC_BASE:EXGC_BASE + 0x10000] = 0
        for index, value in enumerate(EXGC_DEFAULT_PALETTE):
            address = EXGC_BASE + EXGC_PALETTE_BASE + index * 2
            self.memory[address] = value & 0xff
            self.memory[address + 1] = value >> 8
        self.timing_phase = 0
        self.scanline = 0
        self.frame = 0
        self._write_word(EXGC_BASE + EXGC_VIDEO_TIMING, 0)
        self._write_word(EXGC_BASE + EXGC_VIDEO_FRAME, 0)

    def advance_instruction(self):
        """Advance fallback timing; native timing is shared through cpuCfunc."""
        if CPU_PROFILE != "cpu24":
            return
        if HAS_CPUCFUNC:
            cpuCfunc.EXGCTimingAdvance(self.memory, 1)
            return
        self.timing_phase += 1
        if self.timing_phase != EXGC_INSTRUCTIONS_PER_SCANLINE:
            return
        self.timing_phase = 0
        self.scanline += 1
        if self.scanline == EXGC_VISIBLE_SCANLINES:
            page_address = EXGC_BASE + EXGC_VIDEO_PAGE
            page = int(self.memory[page_address]) | (int(self.memory[page_address + 1]) << 8)
            if page & 8:
                self._write_word(page_address, ((page >> 1) & 1) | (page & 2))
        if self.scanline >= EXGC_TOTAL_SCANLINES:
            self.scanline = 0
            self.frame = (self.frame + 1) & 0xffff
            self._write_word(EXGC_BASE + EXGC_VIDEO_FRAME, self.frame)
        timing = (0x8000 if self.scanline >= EXGC_VISIBLE_SCANLINES else 0)
        timing |= min(self.scanline, EXGC_VISIBLE_SCANLINES - 1)
        self._write_word(EXGC_BASE + EXGC_VIDEO_TIMING, timing)

    def _offset(self, address):
        if EXGC_BASE <= address < EXGC_BASE + 0x10000:
            return address - EXGC_BASE
        return None

    def read_word(self, address):
        offset = self._offset(address)
        if offset is None or offset < EXGC_MMIO_START:
            return None
        if offset & 1 or offset == 0xffff:
            raise ValueError("EXGC MMIO requires an even-aligned 16-bit access")
        if offset in (EXGC_VIDEO_TIMING, EXGC_VIDEO_FRAME, EXGC_VIDEO_MODE, EXGC_SPRITE_CONTROL):
            return int(self.memory[address]) | (int(self.memory[address + 1]) << 8)
        if offset == EXGC_VIDEO_PAGE:
            return (int(self.memory[address]) | (int(self.memory[address + 1]) << 8)) & 0x000b
        if EXGC_PALETTE_BASE <= offset < EXGC_PALETTE_BASE + 32:
            return int(self.memory[address]) | (int(self.memory[address + 1]) << 8)
        return 0

    def write_word(self, address, value):
        offset = self._offset(address)
        if offset is None or offset < EXGC_MMIO_START:
            return False
        if offset & 1 or offset == 0xffff:
            raise ValueError("EXGC MMIO requires an even-aligned 16-bit access")
        if offset == EXGC_VIDEO_PAGE:
            page = (int(value) >> 1) & 1
            if int(value) & 4:
                displayed = int(self.memory[address]) & 1
                self._write_word(address, displayed | (page << 1) | 8)
            else:
                self._write_word(address, page | (page << 1))
        elif offset == EXGC_VIDEO_MODE:
            # Graphics display and global sprite enables are implemented.
            # Other display modes and VIDEO_MODE bits remain reserved.
            self._write_word(address, int(value) & 0x0050)
        elif offset == EXGC_SPRITE_CONTROL:
            self._write_word(address, int(value) & 0x3f07)
        elif EXGC_PALETTE_BASE <= offset < EXGC_PALETTE_BASE + 32:
            self.memory[address] = int(value) & 0xff
            self.memory[address + 1] = (int(value) >> 8) & 0xff
        return True

    def byte_access(self, address):
        offset = self._offset(address)
        if offset is not None and offset >= EXGC_MMIO_START:
            raise ValueError("EXGC MMIO does not support byte accesses in Phase 2")


class EXGCHostRefresher:
    """Optional host-clock presentation policy for explicit EXGC rendering.

    It is intentionally outside device timing: callers run guest instructions,
    call poll(), and missed wall-clock deadlines collapse into one current-page
    render instead of accumulating a frame queue.
    """
    def __init__(self, cpu, fps=12.0, scale_x=3, scale_y=2):
        if fps <= 0:
            raise ValueError("EXGC refresh FPS must be positive")
        self.cpu = cpu
        self.interval = 1.0 / float(fps)
        self.scale_x = int(scale_x)
        self.scale_y = int(scale_y)
        self.next_deadline = None
        self.active = False

    def start(self):
        if not self.active:
            self.cpu.start_exgc_display()
            self.active = True
            self.next_deadline = time.monotonic()

    def poll(self):
        if not self.active or time.monotonic() < self.next_deadline:
            return False
        self.cpu.render_exgc(self.scale_x, self.scale_y)
        self.next_deadline = time.monotonic() + self.interval
        return True

    def stop(self):
        if self.active:
            self.cpu.stop_exgc_display()
            self.active = False
            self.next_deadline = None

def safeprint(*args, **kwargs):
    try:
        print(*args, **kwargs)
    except Exception as e:
        try:
            print("Logging failed: ", e)
        except:
            pass  # Fail completely silently


# I must admit it, I am not a 'natural' OO programmer.
# I learned to code back in the 'waterfall' days and to me using 'class' here
# just feels like fluff around good and true solid 'functions'
# I'd appologize for bad code, except I really don't want to, as I consider OO a
# handicap, and not a feature.
#
class microcpu:
    cpu_id_iter = itertools.count()
    DiskPtr = -1
    OPTDICTFUNC={}
    



    def __init__(self, origin, memsize):
        self.pc = origin
        # Host-only diagnostic context; never an architectural register.
        self._fault_instruction = None
        self.CS = 0
        self.DS = 0
        self.ES = 0
        self.SegmentMode = 0
        self.segment_override = None
        self.prefix_just_set = False
        self.flags = np.uint16(0)    # B0 = ZF, B1=NF, B2=CF, B3=OF
        self.identity = next(self.cpu_id_iter)
        self.hwstack = np.zeros(MAXHWSTACK, dtype=np.uint16)
        self.hwstacksp = 0
        self.memspace = np.zeros(memsize, dtype=np.uint8)
        self.exgc = EXGCDevice(self.memspace)
        if memsize >= MAXPHYSMEM:
            self.exgc.reset()
            if HAS_CPUCFUNC:
                cpuCfunc.EXGCReset(self.memspace)
        self.netqueue = []
        self.netapps = []
        self.hwtimer = 0
        self.simtime = False
        self.clocksec = 1000
        self.Last_Filename_used = None
        self.char_queue = []
        self.op_table=[
            self.optNOP, self.optPUSH, self.optDUP, self.optPUSHI, self.optPUSHII, self.optPUSHS, self.optPOPNULL, self.optSWP, self.optPOPI, self.optPOPII, self.optPOPS, self.optCMP, self.optCMPS, self.optCMPI, self.optCMPII, self.optADD, self.optADDS, self.optADDI, self.optADDII, self.optSUB, self.optSUBS, self.optSUBI, self.optSUBII, self.optOR, self.optORS, self.optORI, self.optORII, self.optAND, self.optANDS, self.optANDI, self.optANDII, self.optXOR, self.optXORS, self.optXORI, self.optXORII, self.optJMPZ, self.optJMPN, self.optJMPC, self.optJMPO, self.optJMP, self.optJMPI, self.optJMPS, self.optCAST, self.optPOLL, self.optRRTC, self.optRLTC, self.optSHR, self.optSHL, self.optINV, self.optCOMP2, self.optFCLR, self.optFSAV, self.optFLOD, self.optADM, self.optSCLR, self.optSRPT]
        
        self.op_size = [OPTDICT.get(str(i), (None, None, 1))[2] for i in range(256)]
        self.op_func = [getattr(self, "opt" + OPTDICT[str(i)][1], None)
                        if str(i) in OPTDICT else None
                        for i in range(256)]

    def insertbyte(self, location, value, context=None):
        global FileLineData

        if location < 0 or location >= len(self.memspace):
            self.raiseerror("190 Physical Address OverFlow %06x" % location)

        if context is not None:
            bank = (int(location) >> 16) & 0xff
            if not context.EmittingData:
                context.CodeBanksUsed.add(bank)
                context.CodeSegments.add(bank)
            else:
                context.DataSegments.add(bank)
            if 0 <= bank < len(context.SegmentHighWater):
                if (context.AutoBankVeneerActive and
                        bank != context.CodeSegment):
                    self.raiseerror(
                        "Automatic call code exceeds CS bank "
                        f"{context.CodeSegment:02x}"
                    )
            end_offset = (int(location) & 0xffff) + 1
            if 0 <= bank < len(context.SegmentHighWater):
                context.SegmentHighWater[bank] = max(
                    context.SegmentHighWater[bank], end_offset
                )
                context.TouchedBanks[bank] = True
            if (context.AutoBankActiveFunction is not None and
                    not context.EmittingData):
                function_bank = context.CodeSegment
                function_offset = int(location) - (function_bank << 16)
                context.AutoBankHighOffset = max(
                    context.AutoBankHighOffset, function_offset + 1
                )
                if function_offset < 0 or function_offset > 0xffff:
                    context.AutoBankOverflow = True
            src_file = getattr(context, "CurrentSourceFile", "") or context.ActiveFile
            src_line = getattr(context, "CurrentSourceLine", 0) or context.FileLineNum

            FileLineData.add_entry(src_file, src_line, location)

        if context is not None:
            if context.RelocatableOutput:
                context.ImageRelocations.pop(location, None)
                context.ImageRelocations.pop(location - 1, None)
                context.RelocationNearBranches.discard(location)
            if context.EmittingData:
                context.DataByteLocations.add(int(location))
            else:
                context.DataByteLocations.discard(int(location))
        self.memspace[location] = value & 0xff

    def patchbyte(self, location, value):
        """Patch an already-emitted byte without changing assembly metadata."""
        location = int(location)
        if location < 0 or location >= len(self.memspace):
            self.raiseerror("190 Physical Address OverFlow %06x" % location)
        self.memspace[location] = int(value) & 0xff

    def getwordmem(self, index):
        index = int(index)
        next_index = (index & 0xff0000) | ((index + 1) & 0xffff)
        return (int(self.memspace[index]) + (int(self.memspace[next_index]) << 8))

    def physical_address(self, segment, offset):
        return ((int(segment) & 0xff) << 16) | (int(offset) & 0xffff)

    def code_address(self, offset):
        segment = self.CS if self.SegmentMode else 0
        return self.physical_address(segment, offset)

    def active_data_segment(self):
        if not self.SegmentMode:
            return 0
        if self.segment_override is not None:
            return self.segment_override
        return self.DS

    def data_address(self, offset):
        return self.physical_address(self.active_data_segment(), offset)

    def dumpstack(self,stack):
        global FileLineData
        print("\nStack Dump:")
        for i in range(self.hwstacksp):
            val = stack[i]
            # If value looks like an address, try symbolic lookup
            tresult = FileLineData.get_line_info(val, False)
            if tresult and len(tresult) >= 2:
                print(f"{i:03}: {tresult[0]}:{tresult[1]}")
            else:
                print(f"{i:03}: 0x{val:04x}")

    def physical_code_location(self, address, bank=None):
        address = int(address)
        if address > MAXMEMSP:
            return address
        if bank is None:
            bank = self.CS if self.SegmentMode else 0
        return self.physical_address(bank, address)

    def FindWhatLineInfo(self, address, bank=None):
        global FileLineData
        tresult = FileLineData.get_line_info(
            self.physical_code_location(address, bank), False
        )
        if tresult is None or len(tresult) < 2:
            return None
        return tresult  # (filename, line)
    
    def FindWhatLine(self, address, bank=None, exact=False):
        global FileLineData
        physical = self.physical_code_location(address, bank)
        tresult = FileLineData.get_line_info(physical, exact)

        if tresult is None or len(tresult) < 2:
            if not exact:
                print(f"No good line match found for address {physical:06x}")
            return ""

        return "%s:%d" % tresult

    def FindAddressLine(self, line_info):
        global FileLineData
        if (":" in line_info):
            parts=line_info.split(":")
            OutFile = parts[0] if parts[0] else None
            self.Last_Filename_used = OutFile
            OutLine= int(digitsonly(parts[1]))
        else:
            OutFile=self.Last_Filename_used
            OutLine = int(digitsonly(line_info))
        return FileLineData.get_nearest_address(OutFile, OutLine)

    @staticmethod
    def _error_print(message):
        """Do not depend on safeprint or a functioning debug log."""
        for stream in (globals().get("DebugOut"), sys.stderr, sys.__stderr__):
            if stream is not None:
                try:
                    print(message, file=stream, flush=True)
                    return
                except Exception:
                    pass

    def _error_section(self, title, action):
        """A failed diagnostic must not suppress the remaining sections."""
        self._error_print(f"\n{title}:")
        try:
            action()
        except Exception as error:
            self._error_print(f"  Unavailable: {type(error).__name__}: {error}")

    def _error_dump_registers(self):
        for name, label, width in (("CS", "CS", 2), ("DS", "DS", 2),
                                   ("ES", "ES", 2), ("pc", "PC", 4),
                                   ("flags", "FLAGS", 2), ("hwstacksp", "SP", 2)):
            try:
                value = int(getattr(self, name))
                display = f"{value:0{width}x}"
                if name == "hwstacksp":
                    display += f" ({value} entries)"
                if name == "flags":
                    display += " [" + " ".join(
                        f"{n}={int(bool(value & m))}"
                        for n, m in (("Z", 1), ("N", 2), ("C", 4), ("O", 8))) + "]"
            except (AttributeError, TypeError, ValueError, OverflowError):
                display = "unavailable or invalid"
            self._error_print(f"  {label}: {display}")
        mode = getattr(self, "SegmentMode", None)
        self._error_print("  Segment mode: " + ("Unavailable" if mode is None else
                          "Enabled" if mode else "Disabled"))
        override = getattr(self, "segment_override", None)
        self._error_print("  Segment override: " + ("None" if override is None else f"{int(override):02x}"))

    def _error_dump_instruction(self):
        snapshot = getattr(self, "_fault_instruction", None)
        if snapshot is None:
            self._error_print("  No active Python instruction recorded.")
            return
        cs, pc, data_segment, opcode, operand = snapshot
        if opcode is None:
            self._error_print(f"  {cs:02x}:{pc:04x} (opcode fetch incomplete)")
            return
        name = OPTSYM[opcode] if opcode < len(OPTSYM) else f"OP{opcode:02x}"
        size = self.op_size[opcode]
        self._error_print(f"  {cs:02x}:{pc:04x} {name} (0x{opcode:02x}) length={size}")
        if size != 3 or operand is None:
            return
        self._error_print(f"  Operand: {operand:04x}")
        # Inspect RAM using the segment selected at instruction entry.
        # Values are diagnostic observations, not saved bus transactions.
        indirect = {"PUSHI", "PUSHII", "POPII", "CMPI", "CMPII",
                    "ADDI", "ADDII", "SUBI", "SUBII", "ORI", "ORII",
                    "ANDI", "ANDII", "XORI", "XORII", "JMPI"}
        double = {"PUSHII", "CMPII", "ADDII", "SUBII", "ORII", "ANDII", "XORII"}
        if name in indirect:
            addr = (data_segment << 16) | operand
            value = self.getwordmem(addr)
            self._error_print(f"  [I]  {addr:06x}: {value:04x} (raw memory at report time)")
            if name in double:
                addr = (data_segment << 16) | value
                value = self.getwordmem(addr)
                self._error_print(f"  [II] {addr:06x}: {value:04x} (raw memory at report time)")

    def _error_dump_stack(self):
        sp = int(self.hwstacksp)
        if not 0 <= sp <= min(MAXHWSTACK, len(self.hwstack)):
            raise ValueError(f"Invalid SP: {sp}; stack left unchanged")
        if sp == 0:
            self._error_print("  Empty")
        for index in range(sp):
            suffix = " TOS" if index == sp - 1 else " SFT" if index == sp - 2 else ""
            self._error_print(f"  {index:03d}: {int(self.hwstack[index]):04x}{suffix}")

    def _error_dump_source(self, context):
        snapshot = getattr(self, "_fault_instruction", None)
        if snapshot is not None:
            cs, pc, _, _, _ = snapshot
            # Exact mapping only: nearest-lower can identify unrelated data.
            source = self.FindWhatLine(pc, bank=cs, exact=True)
            self._error_print(f"  Faulting instruction source: {source or 'No exact source mapping'}")
        elif context is not None:
            filename = getattr(context, "CurrentSourceFile", "") or getattr(context, "ActiveFile", "?")
            line = getattr(context, "CurrentSourceLine", 0) or (getattr(context, "FileLineNum", -1) + 1)
            self._error_print(f"  Last assembly context: {filename}:{line} (not a runtime PC mapping)")
        else:
            self._error_print("  Not available")

    def _error_dump_trace(self, context):
        tail = getattr(context, "TraceTail", None)
        if tail is None:
            self._error_print("  Not available")
            return
        self._error_print(f"  {len(tail)} records, oldest first")
        for record in tail:
            try:
                self._error_print(
                    "  {cs:02x}:{pc:04x}->{next_pc:04x} {opname:<8} arg={argument:04x} "
                    "sp={sp:02x} top=[{stack}] DS={ds:02x} ES={es:02x}".format(**record))
                try:
                    info = self.FindWhatLineInfo(record["pc"], bank=record["cs"])
                    if info:
                        self._error_print(f"    {info[0]}:{info[1]}")
                except Exception as error:
                    self._error_print(f"    Source unavailable: {error}")
            except Exception as error:
                self._error_print(f"  Invalid trace record: {error}")

    @contextmanager
    def error_domain(self, domain):
        """Scope diagnostic classification to an operation, including nested calls."""
        previous = getattr(self, "_error_domain", "GENERAL")
        self._error_domain = domain
        try:
            yield
        finally:
            self._error_domain = previous

    def _error_dump_assembly_source(self, context):
        """Report assembler context without consulting the CPU's runtime PC."""
        if context is None:
            self._error_print("  Not available")
            return
        filename = getattr(context, "CurrentSourceFile", "") or getattr(context, "ActiveFile", "?")
        line = getattr(context, "CurrentSourceLine", 0) or (getattr(context, "FileLineNum", -1) + 1)
        self._error_print(f"  {filename}:{line}")

    def _capture_error_context(self, idcode, domain, location):
        """Capture reporting metadata before diagnostics or debugger entry.

        The emulator context is a reference, not a copy of guest memory.
        Host location is supplied by raiseerror so it identifies its caller.
        """
        message = str(idcode)
        if domain is None:
            domain = getattr(self, "_error_domain", "GENERAL")
        if domain not in ("ASSEMBLER", "CPU", "INTERNAL", "GENERAL"):
            domain = "GENERAL"
        return dict(message=message, domain=domain, location=location,
                    context=globals().get("current_context"))

    def _report_error(self, error):
        """Report diagnostics only; do not invoke the debugger or exit."""
        domain = error["domain"]
        context = error["context"]
        self._error_print(f"\nEX716 {domain} FATAL ERROR: {error['message']}")
        self._error_print(f"Host source: {error['location']}")
        if domain == "CPU":
            self._error_section("CPU registers", self._error_dump_registers)
            self._error_section("Faulting Python instruction", self._error_dump_instruction)
            self._error_section("Hardware stack", self._error_dump_stack)
            self._error_section("Guest source", lambda: self._error_dump_source(context))
            self._error_section("Instruction trace", lambda: self._error_dump_trace(context))
        elif domain == "ASSEMBLER":
            self._error_section("Assembly source", lambda: self._error_dump_assembly_source(context))
        elif domain == "INTERNAL" and sys.exc_info()[0] is not None:
            import traceback
            self._error_section("Python traceback", lambda: self._error_print(traceback.format_exc()))

    def _fatal_exit_status(self, error):
        """Process status is independent of legacy diagnostic numbers.

        1 = fatal operation failure; 99 = missing startup context.
        These are host process statuses, not architectural fault codes.
        """
        return 99 if error["context"] is None else 1

    def _handle_fatal_error(self, error):
        """Recovery policy: retain interactive CPU debugger behavior."""
        context = error["context"]
        if context is None:
            self._error_print("No emulator context; skipping debugger.")
        elif error["domain"] == "CPU":
            try:
                self._error_print("Entering debugger due to fatal error.")
                with self.error_domain("GENERAL"):
                    debugger("", context)
            except SystemExit as failure:
                # A debugger quit must not turn a fatal CPU fault into success.
                if failure.code not in (None, 0):
                    raise
            except Exception as failure:
                self._error_print(f"Debugger failed: {failure}")
        status = self._fatal_exit_status(error)
        self._error_print(f"Terminating with status {status}")
        raise SystemExit(status)

    def raiseerror(self, idcode, *, domain=None):
        """Coordinate capture, reporting and recovery; never return normally."""
        if getattr(self, "_reporting_error", False):
            self._error_print(f"Secondary fatal error: {idcode}")
            raise SystemExit(1)
        self._reporting_error = True
        try:
            caller = sys._getframe(1)
            location = f"{caller.f_code.co_filename}:{caller.f_lineno} ({caller.f_code.co_name})"
            del caller
            error = self._capture_error_context(idcode, domain, location)
            try:
                restore_tty()
            except Exception as failure:
                self._error_print(f"TTY restoration failed: {failure}")
            try:
                self._report_error(error)
            except Exception as failure:
                self._error_print(f"Error reporting failed: {failure}")
                self._error_print(f"Original fatal error: {error['message']}")
            self._handle_fatal_error(error)
            # Defensive fallback if a future recovery policy returns.
            raise SystemExit(self._fatal_exit_status(error))
        finally:
            self._reporting_error = False

    def lowbyte(self, invalue):
        invalue = int(invalue)
        return invalue & 0xff

    def highbyte(self, invalue):
        invalue = int(invalue)
        return ((invalue & 0xff00) >> 8)

    def fetchStack(self, address):
        sp=self.hwstacksp
        if sp == 0:
            self.raiseerror("200 Empty stack.")
        if address < 0 or address >= sp or address >= MAXHWSTACK:
            self.raiseerror("210 Stack address out of range.")
        index=sp - 1 - address
        return int(self.hwstack[index])

    def StoreAcum(self, address, value):
        # Saves at top of stack the Acum value. Does not change stack.
        # Address zero is always top, a given index >0 will try to save value at that stack depth
        sp = self.hwstacksp
        if sp ==0:
            self.raiseerror(
                "002 Empty stack.")
        if address < 0 or address >= sp or address >= MAXHWSTACK:
            self.raiseerror(
                "002 stack addres out of range.")
        index = sp - 1 - address
        self.hwstack[index] = value & 0xffff

    def getwordat(self, address):
        address = int(address)
        if address <= MAXMEMSP:
            address = self.data_address(address)
        if address < 0 or address >= len(self.memspace):
            self.raiseerror("220 Invalid Physical Address: %d, getwordat" % address)
        try:
            exgc_value = self.exgc.read_word(address)
        except ValueError as error:
            self.raiseerror("620 %s" % error)
        if exgc_value is not None:
            return exgc_value
        return self.getwordmem(address)

    def getbyteat(self, address):
        """Read one byte through DS (or the active segment override)."""
        address = int(address)
        if address <= MAXMEMSP:
            address = self.data_address(address)
        if address < 0 or address >= len(self.memspace):
            self.raiseerror("220 Invalid Physical Address: %d, getbyteat" % address)
        try:
            self.exgc.byte_access(address)
        except ValueError as error:
            self.raiseerror("620 %s" % error)
        return int(self.memspace[address])

    def putwordat(self, address, value):
        address = int(address)
        if address <= MAXMEMSP:
            address = self.data_address(address)
        if address < 0 or address >= len(self.memspace):
            self.raiseerror("230 Invalid Physical Address: %d, putwordat" % address)
        try:
            if self.exgc.write_word(address, value):
                return
        except ValueError as error:
            self.raiseerror("620 %s" % error)
        self.insertbyte(address, self.lowbyte(value))
        self.insertbyte((address & 0xff0000) | ((address + 1) & 0xffff),
                        self.highbyte(value))

    def reset_exgc(self):
        self.exgc.reset()
        if HAS_CPUCFUNC:
            cpuCfunc.EXGCReset(self.memspace)

    def render_exgc(self, scale_x=3, scale_y=2):
        if not HAS_CPUCFUNC:
            raise RuntimeError("EXGC rendering requires the cpuCfunc extension")
        return cpuCfunc.EXGCRender(self.memspace, int(scale_x), int(scale_y))

    def start_exgc_display(self):
        """Begin explicit normal-screen, in-place SIXEL presentation.

        This is host policy only: it saves the terminal cursor, uses home as
        the display origin, and buffers native guest CAST until stopped.
        """
        if not HAS_CPUCFUNC:
            raise RuntimeError("EXGC display requires the optional cpuCfunc extension")
        cpuCfunc.ConsoleVideoDisplayStart()

    def stop_exgc_display(self):
        """End explicit in-place SIXEL presentation and restore host output."""
        if not HAS_CPUCFUNC:
            raise RuntimeError("EXGC display requires the optional cpuCfunc extension")
        cpuCfunc.ConsoleVideoDisplayStop()

    def optNOP(self, count):
        return

    def optPUSH(self, invalue):
        sp = self.hwstacksp
        if sp >= len(self.hwstack):
            self.dumpstack(self.hwstack)
            self.raiseerror("240 MB Stack overflow, optpush")
        self.hwstack[sp] = invalue
        self.hwstacksp += 1

    def optDUP(self, address):
        sp = self.hwstacksp
        if sp >= len(self.hwstack):
            self.dumpstack(self.hwstack)
            self.raiseerror("250 MB Stack overflow, optpush")
        self.hwstack[sp] = self.hwstack[sp - 1]
        self.hwstacksp += 1

    def optPUSHI(self, address):
        sp = self.hwstacksp
        if sp >= len(self.hwstack):
            self.dumpstack(self.hwstack)
            self.raiseerror("260 MB Stack overflow, optPUSHI")
        if (address > MAXMEMSP):
            self.raiseerror("270 Invalid Address: %d, optPUSHI" % (address))
        self.hwstack[sp] = self.getwordat(address)
        self.hwstacksp += 1

    def optPUSHII(self, address):
        sp = self.hwstacksp
        if sp >= len(self.hwstack):
            self.dumpstack(self.hwstack)
            self.raiseerror("280 MB Stack overflow, optPUSHII")
        newaddress = self.getwordat(address)
        if (newaddress > MAXMEMSP):
            self.raiseerror(
                "010 Invalid Indirect Address: %d, optPUSHII" % (newaddress))
        self.hwstack[sp] = self.getwordat(newaddress)
        self.hwstacksp += 1

    def optPUSHS(self, address):
        # Since we are storing the result in the same stack spot as the address was, no need for overflow checks
        newaddress = self.fetchStack(0)
        self.StoreAcum(0, self.getwordat(newaddress))

    def optPUSHB(self, address):
        # Like PUSHS, but reads one byte instead of a word.
        newaddress = self.fetchStack(0)
        self.StoreAcum(0, self.getbyteat(newaddress))

    def optPOPNULL(self, address):
        sp = self.hwstacksp
        if sp < 1:
            self.raiseerror("300 Stack underflow, optPOPI")
        self.hwstacksp -= 1

    def optSWP(self, address):
        # We're not changing the sp level, so no need for tests.
        sp = self.hwstacksp
        if sp >= 2:
            # Pythonic swap
            self.hwstack[sp - 1], self.hwstack[sp - 2] = self.hwstack[sp - 2], self.hwstack[sp - 1]
        else:
            self.raiseerror("310 SWP on stack with less than 2 items.")

    def optPOPI(self, address):
        if (address > MAXMEMSP):
            self.raiseerror("320 Invalid Address: %d, optPOPI" % (address))
        sp = self.hwstacksp
        if sp < 1:
            self.raiseerror("330 Stack underflow, optPOPI")
        sp -= 1
        if sp >= len(self.hwstack):
            self.dumpstack(self.hwstack)
            self.raiseerror("340  MB Stack overflow, optPOPI")
        self.putwordat(address, self.hwstack[sp])
        self.hwstacksp -= 1

    def optPOPII(self, firstaddress):
        address = self.getwordat(firstaddress)
        if (address > MAXMEMSP):
            self.raiseerror(
                "016 Invalid Indirect Address: %d, optPOPII" % (address))
        sp = self.hwstacksp
        if sp < 1:
            self.raiseerror("350 Stack underflow, optPOPII")
        self.optPOPI(address)

    def optPOPS(self, notused):
        if self.hwstacksp < 1:
            self.raiseerror("360 Stack underflow, OptPOPS")
        newaddress = self.fetchStack(0)
        A1 = self.fetchStack(1)
        self.putwordat(newaddress, A1)
        self.hwstacksp -= 2

    def SetFlags(self, A1, WasSubt):
        global ZF, NF
        # Zero and Negative are based solely on the result
        ZF = 1 if (A1 & 0xffff) == 0 else 0
        NF = 1 if (A1 & 0x8000) != 0 else 0
        # Don’t touch CF/OF here, leave them for OverCarryTest
        self.flags = (ZF | (NF << 1))

    def OverCarryTest(self, a, b, c, IsSubtraction):
        global CF, OF
        CF = 0
        OF = 0

        a16 = a & 0xffff
        b16 = b & 0xffff
        c16 = c & 0xffff

        sa = (a16 & 0x8000) != 0
        sb = (b16 & 0x8000) != 0
        sc = (c16 & 0x8000) != 0

        if IsSubtraction:
            # Borrow: CF=1 if a < b
            CF = 1 if a16 < b16 else 0
            # Overflow if sign(a) != sign(b) and sign(result) != sign(a)
            if (sa != sb) and (sc != sa):
                OF = 1
        else:
            # Carry: CF=1 if unsigned sum exceeded 16 bits
            if (a16 + b16) > 0xFFFF:
                CF = 1
            # Overflow if sign(a) == sign(b) and sign(result) != sign(a)
            if (sa == sb) and (sc != sa):
                OF = 1

        # Merge into final flag word
        self.flags |= (CF << 2) | (OF << 3)

    def optCMP(self, asvalue):
        R1 = asvalue
        R2 = self.fetchStack(0)
        A1 = R2 - R1
        self.SetFlags(A1,1)
        self.OverCarryTest(R2, R1, A1, 1)

    def optCMPS(self, address):
        R1 = self.fetchStack(0)
        R2 = self.fetchStack(1)
        A1 = R2 - R1
        self.SetFlags(A1,1)
        self.OverCarryTest(R2, R1, A1, 1)

    def optCMPI(self, address):
        R1 = self.getwordat(address)
        R2 = self.fetchStack(0)
        A1 = R2 - R1
        self.SetFlags(A1,1)
        self.OverCarryTest(R2, R1, A1, 1)

    def optCMPII(self, address):
        if address > MAXMEMSP:
            self.raiseerror(
                "019 Invalid Address for CMP: %d, optCMPII" % (address))
        newaddress = self.getwordat(address)
        self.optCMPI(newaddress)

    def optADD(self, invalue):
        R1 = self.fetchStack(0)
        R2 = invalue
        A1 = R1 + R2
        self.SetFlags(A1,0)
        self.OverCarryTest(R1, R2, A1, 0)
        self.StoreAcum(0, A1)

    def optADDS(self, invalue):
        R1 = self.fetchStack(0)
        R2 = self.fetchStack(1)
        A1 = R1 + R2
        self.SetFlags(A1,0)
        self.OverCarryTest(R1, R2, A1, 0)
        self.hwstacksp -= 1
        self.StoreAcum(0, A1)

    def optADDI(self, address):
        if address > MAXMEMSP:
            self.raiseerror("370 Invalid Address: %d, optADDI" % (address))
        newaddress = self.getwordat(address)
        self.optADD(newaddress)

    def optADDII(self, address):
        if address > MAXMEMSP:
            self.raiseerror("380 Invalid Address: %d, optADDII" % (address))
        newaddress = self.getwordat(address)
        if (newaddress > MAXMEMSP):
            self.raiseerror("390 Invalid Address %d, optADDII" % (address))
        self.optADDI(newaddress)

    def optSUB(self, invalue):
        R2 = self.fetchStack(0)
        R1 = invalue
        A1 = R2 - R1
        self.SetFlags(A1,1)
        self.OverCarryTest(R2, R1, A1, 1)
        A1 = A1 & 0xffff
        self.StoreAcum(0, A1)

    def optSUBS(self, invalue):
        R1 = self.fetchStack(0)
        R2 = self.fetchStack(1)
        A1 = R2 - R1
        self.SetFlags(A1,1)
        self.OverCarryTest(R2,R1,A1,1)
        self.hwstacksp -= 1
        self.StoreAcum(0, A1)

    def optSUBI(self, address):
        R1 = self.getwordat(address)
        R2 = self.fetchStack(0)
        A1 = R2 - R1
        self.SetFlags(A1,1)
        self.OverCarryTest(R2,R1,A1,1)
        self.StoreAcum(0, A1 & 0xffff )

    def optSUBII(self, address):
        if address > MAXMEMSP:
            self.raiseerror("400 Invalid Address: %d, optSUBII" % (address))
        newaddress = self.getwordat(address)
        if (newaddress > MAXMEMSP):
            self.raiseerror("410 Invalid Address %d, optSUBII" % (address))
        self.optSUBI(newaddress)

    def optOR(self, ivalue):
        R1 = self.fetchStack(0)
        R2 = ivalue
        A1 = R1 | R2
        self.SetFlags(A1,0)
        A1 = A1 & 0xffff
        self.StoreAcum(0, A1)

    def optORS(self, ivalue):
        R1 = self.fetchStack(0)
        R2 = self.fetchStack(1)
        A1 = R1 | R2
        self.SetFlags(A1,0)
        A1 = A1 & 0xffff
        self.hwstacksp -= 1
        self.StoreAcum(0, A1)

    def optORI(self, address):
        if address > MAXMEMSP:
            self.raiseerror("420 Invalid Address: %d, optORI" % (address))
        newaddress = self.getwordat(address)
        self.optOR(newaddress)

    def optORII(self, address):
        if address > MAXMEMSP:
            self.raiseerror("430 Invalid Address: %d, optORII" % (address))
        newaddress = self.getwordat(address)
        if (newaddress > MAXMEMSP):
            self.raiseerror("440 Invalid Address %d, optORII" % (address))
        self.optORI(newaddress)

    def optAND(self, ivalue):
        R1 = self.fetchStack(0)
        R2 = ivalue
        A1 = R1 & R2
        self.SetFlags(A1,0)
        A1 = A1 & 0xffff
        self.StoreAcum(0, A1)

    def optANDS(self, ivalue):
        R1 = self.fetchStack(0)
        R2 = self.fetchStack(1)
        A1 = R1 & R2
        self.SetFlags(A1,0)
        A1 = A1 & 0xffff
        self.hwstacksp -= 1
        self.StoreAcum(0, A1)

    def optANDI(self, address):
        if address > MAXMEMSP:
            self.raiseerror("450 Invalid Address: %d, optANDI" % (address))
        newaddress = self.getwordat(address)
        self.optAND(newaddress)

    def optANDII(self, address):
        if address > MAXMEMSP:
            self.raiseerror("460 Invalid Address: %d, optANDII" % (address))
        newaddress = self.getwordat(address)
        if (newaddress > MAXMEMSP):
            self.raiseerror("470 Invalid Address %d, optANDII" % (address))
        self.optANDI(newaddress)
    def optXOR(self, ivalue):        
        R1 = self.fetchStack(0)
        R2 = ivalue & 0xffff
        A1 = (R1 ^ R2) & 0xffff
        self.SetFlags(A1,0)
        self.StoreAcum(0, A1)

    def optXORS(self, ivalue):
        R1 = self.fetchStack(0)
        R2 = self.fetchStack(1) & 0xffff
        A1 = (R1 ^ R2) & 0xffff
        self.SetFlags(A1,0)
        self.StoreAcum(0, A1)
        self.hwstacksp -= 1
        self.StoreAcum(0, A1)

    def optXORI(self, address):
        if address > MAXMEMSP:
            self.raiseerror("480 Invalid Address: %d, optORI" % (address))
        newaddress = self.getwordat(address)
        self.optXOR(newaddress)

    def optXORII(self, address):
        if address > MAXMEMSP:
            self.raiseerror("490 Invalid Address: %d, optORII" % (address))
        newaddress = self.getwordat(address)
        if (newaddress > MAXMEMSP):
            self.raiseerror("500 Invalid Address %d, optORII" % (address))
        self.optXORI(newaddress)

    def optJMPZ(self, address):
        if address > MAXMEMSP:
            self.raiseerror(
                "031 Invalid Address for Jump: %d, optJMPZ" % (address))
        if ((self.flags & 0x1) != 0):
            self.pc = address

    def optJMPN(self, address):
        if address > MAXMEMSP:
            self.raiseerror(
                "032 Invalid Address for Jump: %d, optJMPN" % (address))
        if ((self.flags & 0x2) != 0):
            self.pc = address

    def optJMPC(self, address):
        if address > MAXMEMSP:
            self.raiseerror(
                "033 Invalid Address for Jump: %d, optJMPC" % (address))
        if ((self.flags & 0x4) != 0):
            self.pc = address

    def optJMPO(self, address):
        if address > MAXMEMSP:
            self.raiseerror(
                "034 Invalid Address for Jump: %d, optJMPO" % (address))
        if ((self.flags & 0x8) != 0):
            self.pc = address

    def optJMP(self, address):
        if address > MAXMEMSP:
            self.raiseerror(
                "035 Invalid Address for Jump: %d, optJMP" % (address))
        self.pc = address

    def optJMPI(self, address):
        newaddress = self.getwordat(address)
        self.pc = newaddress

    def optJMPS(self,address):
        newaddress = self.fetchStack(0)
        self.hwstacksp -= 1
        self.pc = newaddress

    def optFJMPS(self, address):
        if not self.SegmentMode:
            self.raiseerror("589 FJMPS requires Ring 1")
        if self.hwstacksp < 2:
            self.raiseerror("590 FJMPS requires bank and offset on stack")
        newoffset = self.fetchStack(0)
        newsegment = self.fetchStack(1)
        if newsegment > 0xff:
            self.raiseerror("591 FJMPS code bank exceeds 8 bits")
        self.hwstacksp -= 2
        self.CS = int(newsegment)
        self.pc = int(newoffset)

    def optCAST(self, address):
        global Debug,  PrevPC
        address = self.data_address(address)
        bank_end = (address & 0xff0000) | 0xffff
        # for now it acts as the stdout write tool
        # if Acum is 0, it will print a small dump of the memory of address and the current Stack
        # if 1, it will print the null terminated string starting at address
        # if 2 it will print the 16bit integer value
        # if 3 it will print the value at the address given
        # if 4 it will print the signed value at the address given.
        # if 5 it will print the binary at the address given.
        # if 6 it will print just ascii code of lower byte of operand
        # 11 is like 1, but using indirect address [address]
        # 12 is like 2, but using indirect address [address]
        # 16 is like 6, but will priunt lower byte of value at [address]
        # 17 print 16b hex value at address
        # 18 print 16b hex value at [address]
        # 19 print 32bit int stored at 4 bytes starting at address
        # Disk Hardware Codes: A very primitive 'random IO Block' device, no filesystem, just addresses of 512 byte blocks.
        # 20 is selects Random Access storage device (disk) address is the ID of the device (disk 0 , disk 1 etc)
        # 21 is 'seek' identifies the record in the current disk.
        # 22 is 'write block' address points to a block of memory (512 bytes) that will be written to disk
        # 23 is sync, closes the device until the next write.
        # 32 Print 32 bit integer at address  (32 version of PRTI)
        # 33 print 32 bit integer at [address] (32 version of PRTII)

        if address >= (bank_end-11):
            self.raiseerror(
                "036 Insufficent space for Message Address at %d, optCAST %s:%d" % (address, filename, get_line_info(address)))
        cmd = self.fetchStack(0)
        if cmd == CastPrintStr:
            self.optPOPNULL(address)            
            i = address
            while self.memspace[i] != 0 and i < bank_end:
                c = self.memspace[i]
                if c == 0:
                    safeprint("Odd C is zero")
                if (c < 32 ) and c not in (7, 8, 9, 10, 13, 27, 30):                    
                    sys.stdout.write("%02x" % c)
                else:
                    sys.stdout.write(chr(c))
                i += 1
        if cmd == CastPrintErrMsg:
            self.optPOPNULL(address)            
            i = address
            while self.memspace[i] != 0 and i < bank_end:
                c = self.memspace[i]
                if c == 0:
                    safeprint("Odd C is zero")
                if (c < 32 or c > 127) and (c != 10 and c != 7 and c != 27 and c != 30 and c!=9 and c!=8 ):
                    safeprint("%02x" % c, file=DebugOut,end="")
                else:
                    safeprint("%c" % c, file=DebugOut, end="")
                i += 1        
        if cmd == CastPrintInt:
            self.optPOPNULL(address)            
            sys.stdout.write("%d" % (address & 0xffff) )
        if cmd == CastPrintIntI:
            self.optPOPNULL(address)
            v = self.getwordmem(address)
            sys.stdout.write("%d" % (v & 0xffff))
        if cmd == CastPrintSignI:
            self.optPOPNULL(address)            
            v = self.getwordmem(address)
            v = v & 0xffff
            if ( v & 0x8000):
                v = -((v - 1) ^ 0xffff)
            sys.stdout.write("%d" % v)
        if cmd == CastPrintBinI:
            v = self.getwordmem(address)
            sys.stdout.write("%s" % format(v, "016b"))
        if cmd == CastPrintChar:
            self.optPOPNULL(address)            
            v = self.memspace[address]
            sys.stdout.write(chr(v & 0xff))
        if cmd == CastPrintStrI:
            self.optPOPNULL(address)            
            # The pointer stored at address is a logical 16-bit offset in the
            # active data segment, not a physical bank-0 address.
            i = self.data_address(self.getwordmem(address))
            while i < bank_end and self.memspace[i] != 0:
                c = self.memspace[i]
                if (c < 32 ) and c not in (7, 8, 9, 10, 13, 27, 30):
                    sys.stdout.write("%02x" % c)
                else:
                    sys.stdout.write(chr(c))
                i += 1
#            sys.stdout.write("%d" % address)
        if cmd == 12:
            self.optPOPNULL(address)            
            sys.stdout.write("%d" % self.getwordat(address))
        if cmd == CastPrintCharI:
            self.optPOPNULL(address)
            v = self.getwordmem(address)
            sys.stdout.write("%c" % chr(v))
        if cmd == CastPrintHexI:
            self.optPOPNULL(address)            
            v = self.getwordat(address)
            sys.stdout.write("%04x" % (v))
        if cmd == CastPrintHexII:
            self.optPOPNULL(address)            
            v = self.getwordat(self.getwordat(address))
            sys.stdout.write("%04x" % v)
        if current_context == None:
            self.optPOPNULL(address)            
            sys.stdout.write("<Stopped>")
            return
        context=current_context     # For readability
        if cmd == CastSelectDisk:            # 20
            self.optPOPNULL(address)            
            if context.DeviceHandle == None:
                context.DeviceHandle = "DISK%02d.disk" % address
            try:
                context.DeviceFile = open(context.DeviceHandle, "r+b")
                self.DiskPtr = 0
                context.DeviceFile.seek(0)
            except IOError:
                self.raiseerror(
                    "037 Error tying to open Random Device: %s" % context.DeviceHandle)
        if cmd == CastSelectDiskI:
            self.optPOPNULL(address)            
            v = self.getwordat(address)
            if context.DeviceHandle == None:
                context.DeviceHandle = "DISK%02d.disk" % v
            try:
#                safeprint("Device Handle: %s set:" % context.DeviceHandle)
                context.DeviceFile = open(context.DeviceHandle, "r+b")
                self.DiskPtr = 0
                context.DeviceFile.seek(0,0)
            except IOError:
                self.raiseerror(
                    "037 Error tying to open Random Device: %s" % context.DeviceHandle)
        if cmd == CastSeekDisk:
            self.optPOPNULL(address)            
            if context.DeviceHandle == None:
                self.raiseerror("510 Attempted to Seek without selecting Disk")
            self.DiskPtr = address*0x200
            context.DeviceFile.seek(self.DiskPtr)
        if cmd == CastSeekDiskI:
            self.optPOPNULL(address)            
            v = self.getwordat(address)
            if context.DeviceHandle == None:
                self.raiseerror("520 Attempted to Seek without selecting Disk")
            self.DiskPtr = v*0x200
            context.DeviceFile.seek(self.DiskPtr)
        if cmd == CastWriteSector:
            self.optPOPNULL(address)            
            if context.DeviceHandle == None:
                self.raiseerror("530 Attempted to write without selecting Disk")
            v = address
            if v < bank_end-0x1ff:
                block = self.memspace[v:v+512]
                context.DeviceFile.seek(self.DiskPtr)
                context.DeviceFile.write(bytes(block))
                self.DiskPtr += 0x200
                context.DeviceFile.flush()
            else:
                self.raiseerror(
                    "038 Attempted to write block larger than memory to storage")
        if cmd == CastWriteSectorI:
            self.optPOPNULL(address)            
            v = self.data_address(self.getwordat(address))
            if context.DeviceHandle == None:
                self.raiseerror("540 Attempted to write without selecting Disk")
            if v < bank_end-0x1ff:
                block = self.memspace[v:v+512]
                context.DeviceFile.seek(self.DiskPtr)
                context.DeviceFile.write(bytes(block))
                self.DiskPtr += 0x200
                context.DeviceFile.flush()
            else:
                self.raiseerror(
                    "038 Attempted to write block larger than memory to storage")
        if cmd == CastSyncDisk:
            self.optPOPNULL(address)            
            if context.DeviceHandle != None:
                context.DeviceFile.close()
                context.DeviceFile = open(context.DeviceHandle, "r+b")
        if cmd == CastPrint32I:
            self.optPOPNULL(address)            
            iaddr = address
            v = self.getwordat(iaddr) + (self.getwordat(iaddr + 2) << 16)
            v = v & 0xffffffff
            sys.stdout.write(f"{v}")
        if cmd == CastPrint32II:
            self.optPOPNULL(address)            
            iaddr = self.getwordat(address)
            v = self.getwordat(iaddr) + (self.getwordat(iaddr + 2) << 16)
            v = v & 0xffffffff
            sys.stdout.write(f"{v}")            
        if cmd == CastPrint32S:
            self.optPOPNULL(address)            
            hval=self.fetchStack(0) & 0xffff
            lval=self.fetchStack(1) & 0xffff
            v = (hval << 16) + lval
            v = v & 0xffffffff
            self.hwstacksp -= 2
            sys.stdout.write(f"{v}")
        if cmd == CastPrint32SignI:
            self.optPOPNULL(address)            
            iaddr = address
            v = self.getwordat(iaddr) + (self.getwordat(iaddr + 2) << 16)
            v = v & 0xffffffff
            if v & 0x80000000:
                v -= 0x100000000
            sys.stdout.write(f"{v}")
        if cmd == CastPrint32SignS:
            self.optPOPNULL(address)            
            hval=self.fetchStack(0) & 0xffff
            lval=self.fetchStack(1) & 0xffff
            v = (hval << 16) + lval
            v = v & 0xffffffff
            if v & 0x80000000:
                v -= 0x100000000            
            self.hwstacksp -= 1
            sys.stdout.write(f"{v}")
        if cmd == CastEnd:
            self.optPOPNULL(address)            
            safeprint("\nEND of Run:(%d Opts)" % current_context.GlobalOptCnt)
            if CPU_PROFILE == "cpu24":
                safeprint(current_context.bank_execution_report())
            # CAST End is architecturally retired before it terminates the
            # Python executor, matching the native event-clock rule.
            self.exgc.advance_instruction()
            sys.exit(address)
        if cmd == CastDebugToggle:
            self.optPOPNULL(address)            
            current_context.Debug = 0 if current_context.Debug else 1
        if cmd == CastStackDump:
            self.optPOPNULL(address)
            depth = int(self.hwstacksp)
            flags = int(self.flags)
            state = ("CS:%02x DS:%02x ES:%02x "
                     "Z%d N%d C%d O%d" % (
                         self.CS, self.DS, self.ES,
                         1 if flags & 0x01 else 0,
                         1 if flags & 0x02 else 0,
                         1 if flags & 0x04 else 0,
                         1 if flags & 0x08 else 0))
            if depth == 0:
                safeprint(" %02x:%04x:Stack:(empty):%s %s [---,---]" %
                          (self.CS, PrevPC, CPU.FindWhatLine(PrevPC), state),
                          file=DebugOut)
            else:
                safeprint(" %02x:%04x:Stack:(%d):%s %s [" %
                          (self.CS, PrevPC, depth, CPU.FindWhatLine(PrevPC), state),
                          file=DebugOut,end="")
                for i in range(depth):
                    val = self.fetchStack(i)
                    safeprint(" %04x" % val, file=DebugOut,end="")
                safeprint(" ]", file=DebugOut)
        if cmd == CastTapeWrite:
            self.optPOPNULL(address)            
            if context.DeviceHandle != None:
                v=address
                if v < bank_end-0x1ff:
                    block=self.memspace[v:v+512]
                    context.DeviceFile.write(bytes(block))
                    context.DeviceFile.flush()
                else:
                    self.raiseerror(
                        "039 Attempt to write from source memory past availabel memory")
        if cmd == CastTapeWriteI:
            self.optPOPNULL(address)            
            if context.DeviceHandle != None:
                v=self.getwordat(address)
                if v < bank_end-0x1ff:
                    block=self.memspace[v:v+512]
                    context.DeviceFile.write(bytes(block))
                    context.DeviceFile.flust()
                else:
                    self.raiseerror(
                        "039 Attempt to write from source memory past availabel memory")
        sys.stdout.flush()

    def optPOLL(self, address):
        address = self.data_address(address)
        bank_end = (address & 0xff0000) | 0xffff
        global Debug, EchoFlag
        # POLL is the Input funciton
        # Acum holds the funciton and parm holds either value or address
        # Acum,            Action
        # 1         Read in just digts or '-' for signed integer. Store at address
        # 2         Read line of text, linefeed replaced by null
        # 3         Read keybord character saved it as 16 bit value at address, no echo. Some See list for 'special' keys
        # 4         Set TTY no-echo
        # 5         Set TTY ech
        # 19        Read Time clock
        # 22        Requires Disk Device already initilized. Reads 512 Byte block from [address]
        # 25        Reads system time as seconds since 1970
        #
        if address >= (bank_end-11):
            self.raiseerror(
                "040 Insufficent space for Message Address at %d, optPOLL" % (address))
        cmd = self.fetchStack(0)
        if cmd == PollReadIntI:
            sys.stdout.flush()
            self.optPOPNULL(address)              # consume the POLL arg
            rawdata = sys.stdin.readline(256)
            justnum = ""
            for c in rawdata:
                if (c >= '0' and c <= '9') or (c == '-'):
                    justnum = justnum + c
            if (len(justnum) == 0):
                justnum="0"
            if int(justnum) < 65535 and int(justnum) >= -32767:
                CPU.putwordat(address, int(justnum))
            else:
                safeprint("Error: %s is not valid 16 bit number" % justnum,file=DebugOut)
                CPU.putwordat(address, 0)
        if cmd == PollReadStrI:
            sys.stdout.flush()
            self.optPOPNULL(address)
            rawdata = sys.stdin.readline(256)
            if rawdata == "":
                # READSI has no guest-visible EOF status. Stop the emulator
                # cleanly instead of returning an empty command forever to
                # interactive guest shells such as BASIC's MainLoop.
                raise SystemExit(0)
            i = address
            for c in rawdata:
                if ord(c) > 31:
                    c = ord(c)
                    self.putwordat(i, (c & 0xff))
                    i += 1
                    if (i > (bank_end-11)):
                        self.raiseerror(
                            "041 Insufficent space for Message Address at %d, optPOLL" % (i))
        if cmd == PollReadCharI:
            self.optPOPNULL(address)                 # consume POLL arg
            try:
                if not self.char_queue:
                    if sys.stdin.isatty() and HAS_READCHAR:
                        c = readchar.readkey()
                    else:
                        stream = getattr(sys.stdin, "buffer", sys.stdin)
                        c = stream.read(1)
                        if isinstance(c, bytes):
                            c = c.decode("latin-1")
                    if len(c) > 1:
                        self.char_queue = c[1:]
                        c = c[0]
                else:
                    c = self.char_queue[0]
                    self.char_queue = self.char_queue[1:]
                if not c or (c == "\x1a" and not _poll_raw_active):
                    result = PollStatusEOF << 8
                else:
                    result = ord(c) & 0xff
            except Exception:
                result = PollStatusError << 8
            self.putwordat(address, result)
        if cmd == PollReadCINoWait:
            self.optPOPNULL(address)                # consume POLL arg
            if self.char_queue:
                c = self.char_queue[0]
                self.char_queue = self.char_queue[1:]
            else:
                try:
                    k = get_key()
                except Exception:
                    k = -2
                if k is None:
                    result = PollStatusNoInput << 8
                    c = None
                elif k == -1:
                    result = PollStatusEOF << 8
                    c = None
                elif k == -2:
                    result = PollStatusError << 8
                    c = None
                elif isinstance(k, str):
                    if len(k) > 1:
                        c = k[0]
                        self.char_queue = k[1:]
                    else:
                        c = k
                elif isinstance(k, int):
                    c = chr(k & 0xff)
                else:
                    result = PollStatusError << 8
                    c = None
            if c is not None:
                if c == "\x1a" and not _poll_raw_active:
                    result = PollStatusEOF << 8
                else:
                    result = ord(c) & 0xff
            self.putwordat(address, result)
        if cmd == PollSetNoEcho:
            self.optPOPNULL(address)            
            PollSetNoEchoFunc()
        if cmd == PollSetEcho:
            self.optPOPNULL(address)
            PollSetEchoFunc()
        if cmd == PollSetRawCode:
            self.optPOPNULL(address)
            PollSetRawFunc()
        if cmd == PollReSetRaw:
            self.optPOPNULL(address)
            PollReSetRawFunc()
        if cmd == PollTTYStateCode:
            self.optPOPNULL(address)
            PollTTYStateFunc()
        if current_context == None:
            safeprint("CPU Stopped")
            return
        if cmd == PollReadSector:
            self.optPOPNULL(address)
            if current_context.DeviceHandle != None:
                v=address
                if v <= bank_end-0x1ff:
                    block = current_context.DeviceFile.read(512)
                    tidx = v
                    for i in block:
                        self.memspace[tidx] = int(i) & 0xff
                        tidx += 1
                else:
                    self.raiseerror(
                        "042 Attempted to read block with insuffient memory %04x < 0x4x" %(v,bank_end-0xff))
            else:
                self.raiseerror("042 No Disk selected before Read Block.")
        if cmd == PollReadSectorI:
            self.optPOPNULL(address)
            if current_context.DeviceHandle is not None:
                v = self.data_address(self.getwordmem(address))
                if v <= bank_end-0x1ff:
                    current_context.DeviceFile.seek(self.DiskPtr)
                    block = current_context.DeviceFile.read(512)
                    tidx = v
                    for i in block:
                        self.memspace[tidx] = int(i) & 0xff
                        tidx += 1
                else:
                    self.raiseerror(f"550 Attempted to read block with insuffient memory {v:04x} < {bank_end-0xff}")
        if cmd == PollReadTape:
            self.optPOPNULL(address)            
            if current_context.DeviceHandle is not None:
                v=address
                if v<= bank_end - 0x1ff:                
                    block=current_context.DeviceFile.read(512)
                    tidx=v
                    for i in block:
                        self.memspace[tidx] = int(i) & 0xff
                        tidx += 1
                else:
                    self.raiseerror(
                        "043 Attempt to read Tape Block with insufficent memory")
            else:
                self.raiseerror("042 No Tape selected before Read Block.")
        if cmd == PollReadTapeI:
            self.optPOPNULL(address)            
            if current_context.DeviceHandle is not None:
                v=self.getwordmem(address)
                block=current_context.DeviceFile.read(512)
                tidx=v
                if v<= bank_end-0x1ff:
                    for i in block:
                        self.memspace[tidx] = int(i) & 0xff
                        tidx += 1
                else:
                    self.raiseerror(
                        "043 Attempt to read Tape Block with insufficent memory")
            else:
                self.raiseerror("042 No Tape selected before Read Block.")
        if cmd == PollRewindTape:
            self.optPOPNULL(address)
            if current_context.DeviceHandle != None:
                current_context.DeviceFile.seek(0)
            else:
                self.raiseerror("042 No Tape selected before Rewind Operation.")

# PollReadTime should be reworked to write time to 32 bit block at address rather than stack.
        if cmd == PollReadTime:
            self.optPOPNULL(address)          # Most POLLs leave the Call CMD on stack to be poped.
            v32=int(time.time())              # But time returns 32bit value, so needs to do the popnull.
            v1=v32 & 0xffff
            v2=v32 >> 16
            self.optPUSH(v1)
            self.optPUSH(v2)

    def optRRTC(self, unused):
        # RRTC mean Rotate Right Through Carry
        # Means after rotation current CF becomes high bit, and previous low bit saves to CF
        R1 = self.fetchStack(0)
        # New Carry Flag from Right most bit
        NCF = (1 if (R1 & 1 != 0) else 0) << 2
        # Pull CF from flags and make it 1 | 0
        OCF = (1 if (self.flags & 0x04 != 0) else 0) << 15
        R1 = R1 >> 1 | OCF
        self.flags = (int(self.flags) & 0xfffb) | NCF
        self.StoreAcum(0, R1)

    def optRLTC(self, unused):
        # RLTC means Rotate Left Through Carry
        # After rotation current CF becomes low bit, and previous high bit saves to CF
        R1 = self.fetchStack(0)
        # New Carry Flag from Left Most bit
        NCF = (1 if (R1 & 0x08000 != 0) else 0) << 2
        # Pull CF from flags and make 1 | 0
        OCF = (1 if (self.flags & 0x04 != 0) else 0)
        R1 = (R1 << 1) | OCF
        self.flags = (int(self.flags) & 0x0b) | NCF
        self.StoreAcum(0, R1)

    def optSHR(self, unused):
        # SHR mean shift Right and set carry CF to equal current lowest bit
        
        R1 = self.fetchStack(0) & 0xFFFF
        NCF = 0x4 if (R1 & 0x0001) else 0
        R1 = (R1 >> 1) & 0xFFFF
        self.flags = (int(self.flags) & 0xfffb) | NCF
        self.StoreAcum(0, R1)
        
    def optSHL(self, unused):
        # SHL mean shift Left and set carry CF to equal current Highest bit
        R1 = self.fetchStack(0) & 0xFFFF
        NCF = 0x4 if (R1 & 0x8000) else 0  # carry in bit 2
        R1 = ((R1 << 1) & 0xFFFF)          # mask to 16 bits
        self.flags = (int(self.flags) & 0x0b) | NCF
        self.StoreAcum(0, R1)

    def optINV(self, address):
        R2 = self.fetchStack(0)
        A1 = ~R2
        self.SetFlags(A1,0)
        self.flags = self.flags & 0x3      # Only care about NF or ZF
        A1 = A1 & 0xffff
        self.StoreAcum(0, A1)

    def optCOMP2(self, address):
        R2 = self.fetchStack(0)
        A1 = ~R2 + 1
        self.SetFlags(A1,0)
        self.flags = self.flags & 0x3      # Only care about NF or ZF
        A1 = A1 & 0xffff
        self.StoreAcum(0, A1)

    def optFCLR(self, address):
        self.flags = 0

    def optFSAV(self, address):
        CPU.optPUSH( self.flags)

    def optFLOD(self, address):
        sp = self.hwstacksp
        if sp < 1:
            self.raiseerror("560 Stack underflow, OptFLOD")
        sp -= 1
        if sp >= len(self.hwstack):
            self.raiseerror("570 Stack overflow, optFLOD")
        self.flags = self.hwstack[sp]
        self.hwstacksp -= 1
    def optADM(self,address):
        if CPU_PROFILE != "cpu24":
            # Preserve the classic ADM protection toggle.  This is the
            # established non-segmented behavior, not CPU24's mode selector.
            global current_context
            if self.pc <= 0x4000:
                current_context.AdminFlag = ~current_context.AdminFlag
            return
        # Ring 1 prototype: consume the requested mode from TOS.
        if self.hwstacksp < 1:
            self.raiseerror("580 ADM requires mode on stack")
        mode = self.fetchStack(0)
        self.hwstacksp -= 1
        if mode == 0:
            self.SegmentMode = 0
            self.CS = self.DS = self.ES = 0
            self.segment_override = None
        elif mode == 1:
            self.SegmentMode = 1
            self.segment_override = None
        else:
            self.raiseerror("581 ADM mode must be 0 or 1")

    def optCSO(self, address):
        self.segment_override = self.CS if self.SegmentMode else 0
        self.prefix_just_set = True

    def optDSO(self, address):
        self.segment_override = self.DS if self.SegmentMode else 0
        self.prefix_just_set = True

    def optESO(self, address):
        self.segment_override = self.ES if self.SegmentMode else 0
        self.prefix_just_set = True

    def optSSO(self, address):
        self.raiseerror("582 SSO requires Ring 2")

    def optSGET(self, selector):
        registers = (self.CS, self.DS, self.ES)
        if selector < 0 or selector >= len(registers):
            self.raiseerror("583 Invalid segment selector")
        self.optPUSH(registers[selector])

    def optSSET(self, selector):
        if selector < 0 or selector > 2:
            self.raiseerror("584 Invalid segment selector")
        if self.hwstacksp < 1:
            self.raiseerror("585 SSET requires value on stack")
        value = self.fetchStack(0)
        self.hwstacksp -= 1
        if value > 0xff:
            self.raiseerror("586 Segment value exceeds 8 bits")
        if selector == 0:
            self.raiseerror("587 CS cannot be changed with SSET")
        if selector == 1:
            self.DS = value
        else:
            self.ES = value
    def optSCLR(self,address):
        # Empties Stack.
        self.hwstacksp=0
    def optSRPT(self,address):
        # Reports Stack size if < max-1 or -1 if >= max-1
        if self.hwstacksp <= 0xff:
            self.optPUSH(self.hwstacksp)
        elif self.hwstacksp == (0xff/2 - 3):
            self.optPUSH(-1)

    def evalpc(self, context, dosteps):
        """Establish CPU diagnostics for either execution backend."""
        with self.error_domain("CPU"):
            return self._evalpc_dispatch(context, dosteps)

    def _evalpc_dispatch(self, context, dosteps):
        """
        Main evaluate loop – dispatches to Python or C backend
        depending on context.Fast.
        """
        if context.CrossCheck:
            safeprint("Cross Check Mode: Both C and Python and compair results.")
            halted = False
            step_count = 0
            while not halted:
                # --- snapshot current state ---
                pc0, flags0 = self.pc, self.flags
                sp0 = self.hwstacksp
                mem0 = self.memspace[:]   # Main Memory snapshot
                mb0  = self.hwstack.copy()         # HW stack snapshot

                # --- run C version with its own copies ---
                memC = mem0[:]            # independent copy for C
                mbC  = mb0.copy()
                if CPU_PROFILE == "cpu24":
                    pcC, flagsC, spC, rcC, csC, dsC, esC, modeC, overrideC = cpuCfunc.EvalOne24(
                        memC, mbC, pc0, flags0, sp0, self.CS, self.DS, self.ES,
                        self.SegmentMode, self.segment_override if self.segment_override is not None else -1,
                        1, 0)
                else:
                    pcC, flagsC, spC, rcC = cpuCfunc.EvalOne(
                        memC, mbC, pc0, flags0, sp0, 1, 0)

                # --- run Python version with its own copies ---
                self.pc, self.flags, self.hwstacksp = pc0, flags0, sp0
                self.memspace = mem0[:]   # independent copy for Python
                self.hwstack       = mb0.copy()
                rcPy = self._evalpc_py(context, dosteps=1)

                pcPy, flagsPy, spPy = self.pc, self.flags, self.hwstacksp
                memPy, mbPy   = self.memspace, self.hwstack

                # --- compare results ---
                if pcC != pcPy:
                    print(f"[CrossCheck] Step {step_count}: PC mismatch "
                          f"Start={pc0:04x}, C_end={pcC:04x}, Py_end={pcPy:04x}")
                if flagsC != flagsPy:
                    print(f"[CrossCheck] Step {step_count}: Flags mismatch at PC={pc0:04x} "
                           f"C={flagsC:04x}, Py={flagsPy:04x}")
                if spC != spPy:
                    print(f"[CrossCheck] Step {step_count}: Stack pointer mismatch at PC={pc0:04x} "
                          f"C={spC}, Py={spPy}")
                for addr, (wC, wP) in enumerate(zip(memC, memPy)):
                    if wC != wP:
                        print(f"[CrossCheck] Step {step_count}: Memory mismatch at {addr:04x} "
                              f"C={wC:04x}, Py={wP:04x}")
                        break
                for spadd, (wC, wP) in enumerate(zip(mbC, mbPy)):
                    if wC != wP:
                        print(f"[CrossCheck] Step {step_count}: Stack mismatch at {spadd:02x} "
                              f"C={wC:04x}, Py={wP:04x}")
                        break
                # --- detect HALT or stop condition ---
                halted = (rcC == 0 or rcPy == 0)  # adjust condition to your return codes
        elif context.Fast:
            #safeprint("Fast Mode:")
            return self._evalpc_c(context, dosteps)
        else:
            return self._evalpc_py(context, dosteps)

    def _evalpc_c(self, context, dosteps):
        global PrevPC

        PrevPC = self.pc
        ReturnCode = 0

        def run_c(step_count, in_rc):
            if CPU_PROFILE != "cpu24":
                self.pc, self.flags, self.hwstacksp, rc = cpuCfunc.EvalOne(
                    self.memspace, self.hwstack, self.pc, self.flags,
                    self.hwstacksp, step_count, in_rc)
                return rc
            result = cpuCfunc.EvalOne24(
                self.memspace, self.hwstack, self.pc, self.flags,
                self.hwstacksp, self.CS, self.DS, self.ES,
                self.SegmentMode,
                self.segment_override if self.segment_override is not None else -1,
                step_count, in_rc)
            (self.pc, self.flags, self.hwstacksp, rc,
             self.CS, self.DS, self.ES, self.SegmentMode,
             self.segment_override) = result
            if self.segment_override < 0:
                self.segment_override = None
            return rc

        # --------------------------------------------------------------
        # Helper: single instruction step
        # --------------------------------------------------------------
        def step_one():
            nonlocal ReturnCode

            PrevPC = self.pc

            trace_tail = context.TraceTail
            if trace_tail is not None:
                trace_pc = self.pc & 0xffff
                physical_pc = self.code_address(trace_pc)
                trace_opcode = self.memspace[physical_pc]
                trace_size = self.op_size[trace_opcode]
                trace_argument = (
                    self.getwordmem(self.code_address(trace_pc + 1)) if trace_size == 3 else 0
                )
                trace_opname = (
                    OPTSYM[trace_opcode]
                    if trace_opcode < len(OPTSYM)
                    else f"OP{trace_opcode:02x}"
                )
                trace_cs, trace_ds, trace_es = self.CS, self.DS, self.ES

            # Optional debug disassembly
            if context.Debug >= DBG_RUN and trace_tail is None:
                DissAsm(self.pc, 1, self)
                context.GlobalOptCnt += 1

            ReturnCode = run_c(1, ReturnCode)

            if trace_tail is not None:
                trace_tail.append({
                    "pc": trace_pc,
                    "next_pc": self.pc & 0xffff,
                    "opname": trace_opname,
                    "argument": trace_argument & 0xffff,
                    "sp": self.hwstacksp,
                    "stack": " ".join(
                        f"{int(value):04x}"
                        for value in self.hwstack[
                            max(0, self.hwstacksp - 4):self.hwstacksp
                        ]
                    ),
                    "ds": trace_ds,
                    "es": trace_es,
                    "cs": trace_cs,
                })

            return ReturnCode

        # total steps to run (in normal mode)
        steps_remaining = dosteps if dosteps > 0 else None  # None = unlimited

        # --------------------------------------------------------------
        #  MAIN EXECUTION LOOP (state machine)
        #
        #  States:
        #    Debug mode       -> context.Debug > 0
        #    Normal mode      -> context.Debug == 0
        # --------------------------------------------------------------
        while True:

            # -------------------------------
            #    NORMAL MODE
            # -------------------------------
            if context.Debug == 0:
                # Unlimited normal execution: let C run until completion,
                # interruption, or a debug-toggle event.
                if steps_remaining is None:
                    ReturnCode = run_c(-1, ReturnCode)

                    if ReturnCode == -11:
                        context.Debug = 1
                        ReturnCode = 0
                        continue

                    if ReturnCode != 0:
                        break

                    # An unlimited call normally should not return zero unless the
                    # C executor intentionally yielded. If yielding is valid, continue.
                    continue

                # Finite multi-step execution
                if steps_remaining > 1:
                    batch = steps_remaining
                    ReturnCode = run_c(batch, ReturnCode)
                    context.GlobalOptCnt += batch

                    if ReturnCode == -11:
                        context.Debug = 1
                        ReturnCode = 0
                        continue

                    if ReturnCode != 0:
                        break

                    steps_remaining = 0
                    break

                # Exactly one finite step remains
                rc = step_one()

                if rc == -11:
                    context.Debug = 1
                    ReturnCode = 0
                    continue

                if rc != 0:
                    break

                steps_remaining -= 1
                if steps_remaining <= 0:
                    break

                continue
            # -------------------------------
            #    DEBUG MODE
            # -------------------------------
            else:
                rc = step_one()

                if rc == -11:
                    # toggle back to normal mode
                    context.Debug = 0
                    ReturnCode = 0
                    continue

                if rc != 0:
                    break

                # unlimited steps in debug mode
                # (normal "dosteps" does not apply unless restored after toggle)
                continue

        # --------------------------------------------------------------
        # Final exit code handler
        # --------------------------------------------------------------
        if ReturnCode not in (0, -11):
            self._handle_return_code(ReturnCode)

        return ReturnCode
    

    
    def _evalpc_py(self, context, dosteps):
        # Scope diagnostic state to this invocation, including debugger nesting.
        previous = getattr(self, "_fault_instruction", None)
        self._fault_instruction = None
        try:
            return self._evalpc_py_loop(context, dosteps)
        finally:
            self._fault_instruction = previous

    def _evalpc_py_loop(self, context, dosteps):
        global PrevPC

        pc = self.pc & 0xFFFF
        PrevPC = pc

        mem = self.memspace
        op_func = self.op_func
        op_size = self.op_size
        getwordat = self.getwordat
        raiseerror = self.raiseerror
        dissasm = DissAsm
        findline = self.FindWhatLine
        optcnt = context

        if dosteps == -1:
            while True:
                pc = self.pc & 0xffff
                PrevPC = pc                
                physical_pc = self.code_address(pc)
                cs = physical_pc >> 16
                data_segment = int(self.active_data_segment())
                self._fault_instruction = (cs, pc, data_segment, None, None)
                optcode = mem[physical_pc]
                self._fault_instruction = (cs, pc, data_segment, int(optcode), None)
                
                func = op_func[optcode]
                
                if func is None:
                    raiseerror(
                        f"046 Optcode {optcode:02x} at File {findline(pc)}, Address({pc:04x}), is invalid"
                    )

                if context.Debug >= DBG_RUN:
                    dissasm(pc, 1, self)

                if CPU_PROFILE == "cpu24":
                    context.record_execution_segments(self.CS, self.DS, self.ES)
                optcnt.GlobalOptCnt += 1

                size = op_size[optcode]
                next_pc = (pc + size) & 0xffff
                
                if size == 3:
                    argument = self.getwordmem(self.code_address(pc + 1))
                else:
                    argument = 0

                self._fault_instruction = (cs, pc, data_segment, int(optcode),
                                           int(argument) if size == 3 else None)
                self.pc = next_pc
                self.prefix_just_set = False
                if context.TraceTail is not None:
                    context.TraceTail.append({
                        "pc": pc, "next_pc": next_pc,
                        "opname": OPTSYM[optcode] if optcode < len(OPTSYM) else f"OP{optcode:02x}",
                        "argument": argument & 0xffff, "sp": self.hwstacksp,
                        "stack": " ".join(f"{int(value):04x}" for value in self.hwstack[max(0, self.hwstacksp - 4):self.hwstacksp]),
                        "ds": self.DS, "es": self.ES, "cs": self.CS,
                    })
                func(argument)
                self.exgc.advance_instruction()
                if context.TraceTail is not None:
                    context.TraceTail.append({
                        "pc": pc, "next_pc": self.pc & 0xffff,
                        "opname": OPTSYM[optcode] if optcode < len(OPTSYM) else f"OP{optcode:02x}",
                        "argument": argument & 0xffff, "sp": self.hwstacksp,
                        "stack": " ".join(f"{int(value):04x}" for value in self.hwstack[max(0, self.hwstacksp - 4):self.hwstacksp]),
                        "ds": self.DS, "es": self.ES, "cs": self.CS,
                    })
                if not self.prefix_just_set:
                    self.segment_override = None
                self._fault_instruction = None
        else:
            for _ in range(dosteps):
                pc = self.pc & 0xffff
                PrevPC = pc                
                physical_pc = self.code_address(pc)
                cs = physical_pc >> 16
                data_segment = int(self.active_data_segment())
                self._fault_instruction = (cs, pc, data_segment, None, None)
                optcode = mem[physical_pc]
                self._fault_instruction = (cs, pc, data_segment, int(optcode), None)
                
                func = op_func[optcode]
                
                if func is None:
                    raiseerror(
                        f"046 Optcode {optcode:02x} at File {findline(pc)}, Address({pc:04x}), is invalid"
                    )

                if context.Debug >= DBG_RUN:
                    dissasm(pc, 1, self)

                if CPU_PROFILE == "cpu24":
                    context.record_execution_segments(self.CS, self.DS, self.ES)
                optcnt.GlobalOptCnt += 1

                size = op_size[optcode]
                next_pc = (pc + size) & 0xffff
                
                if size == 3:
                    argument = self.getwordmem(self.code_address(pc + 1))
                else:
                    argument = 0

                self._fault_instruction = (cs, pc, data_segment, int(optcode),
                                           int(argument) if size == 3 else None)
                self.pc = next_pc
                self.prefix_just_set = False
                if context.TraceTail is not None:
                    context.TraceTail.append({
                        "pc": pc, "next_pc": next_pc,
                        "opname": OPTSYM[optcode] if optcode < len(OPTSYM) else f"OP{optcode:02x}",
                        "argument": argument & 0xffff, "sp": self.hwstacksp,
                        "stack": " ".join(f"{int(value):04x}" for value in self.hwstack[max(0, self.hwstacksp - 4):self.hwstacksp]),
                        "ds": self.DS, "es": self.ES, "cs": self.CS,
                    })
                func(argument)
                self.exgc.advance_instruction()
                if context.TraceTail is not None:
                    context.TraceTail.append({
                        "pc": pc, "next_pc": self.pc & 0xffff,
                        "opname": OPTSYM[optcode] if optcode < len(OPTSYM) else f"OP{optcode:02x}",
                        "argument": argument & 0xffff, "sp": self.hwstacksp,
                        "stack": " ".join(f"{int(value):04x}" for value in self.hwstack[max(0, self.hwstacksp - 4):self.hwstacksp]),
                        "ds": self.DS, "es": self.ES, "cs": self.CS,
                    })
                if not self.prefix_just_set:
                    self.segment_override = None
                self._fault_instruction = None
        return 0
    
    
    def _handle_return_code(self, code):
        if code == RC_END_PROGRAM:
            print("Normal Exit:")
            sys.exit(0)
        elif code == RC_STACK_UNDERFLOW:
            print(f"Stack Underflow: {self.pc:04x}")
            trace_tail = getattr(current_context, "TraceTail", None)
            if trace_tail:
                print(
                    "Instruction trace tail (oldest first; %d records):"
                    % len(trace_tail)
                )
                for record in trace_tail:
                    source = self.FindWhatLine(
                        record["pc"], bank=record.get("cs")
                    )
                    print(
                        "  {pc:04x}->{next_pc:04x} {opname:<8} arg={argument:04x} "
                        "sp={sp:02x} top=[{stack}] DS={ds:02x} ES={es:02x} "
                        "CS={cs:02x} {source}".format(
                            source=source or "", **record
                        )
                    )
        elif code == RC_STACK_OVERFLOW:
            print(f"Stack Overflow: {self.pc:04x}")
        elif code == RC_USER_HALT:
            print(f"^C at {self.pc:04x}")
            global _sigint_debugger_active
            _sigint_debugger_active = True
            try:
                debugger("", current_context)
            finally:
                _sigint_debugger_active = False
        elif code == RC_INVALID_INPUT:
            print(f"Non numeric User Input")
        elif code == RC_DISK_SEEK_FAIL:
            print(f"Failed to select track on device.")
        elif code == RC_DEVICE_READ_FAIL:
            print(f"Device hard read error.")
        elif code == RC_DEVICE_MEM_FAIL:
            print(f"Device requested invalid memory.")
        elif code == RC_DEVICE_WRITE_FAIL:
            print(f"Device hard write error.")
        elif code == RC_DEVICE_GENERAL_FAIL:
            print(f"Device Error (general)")
        elif code == RC_DEBUG_TOGGLE:
            print(f"Debug Toggle")
            current_context.Debug = 0 if current_context.Debug else 1 
        elif code == RC_EVENT_SERVICE_FAIL:
            print("Hardware event service failed")
        else:
            print("Return Code:", code)


def removecomments(inline):
    if not inline:
        return ""

    out = []
    inquote = False
    i = 0
    L = len(inline)

    while i < L:
        c = inline[i]

        if inquote and c == "\\":
            if i + 1 < L:
                out.append(c)
                out.append(inline[i + 1])
                i += 2
                continue
            out.append(c)
            break

        if c == '"':
            inquote = not inquote
            out.append(c)
            i += 1
            continue

        if not inquote and c == "#":
            break

        out.append(c)
        i += 1

    return "".join(out).rstrip()


def GetQuoted(inline):
    inquote = False
    outputtext = ""
    inescape = False
    qsize = 0
    maxlen = len(inline)


    while qsize < maxlen:
        c = inline[qsize]

        if not inquote:
            if c == '"':
                inquote = True
                qsize += 1
            else:
                # Not in a quote, and not a quote starter → invalid
                return (0, "")
            continue

        if inescape:
            escmap = {
                'n': '\n',
                't': '\t',
                'e': chr(27),
                '0': '\0',
                'b': '\b',
                'r': '\r',
                '"': '"',
                '\\': '\\'
            }
            outputtext += escmap.get(c, c)
            qsize += 1
            inescape = False
        elif c == '\\':
            inescape = True
            qsize += 1
        elif c == '"':
            qsize += 1  # count closing quote
            break
        else:
            outputtext += c
            qsize += 1
    return (qsize, outputtext)

def GetRawQuoted(inline):
    outputtext=""
    qsize=0
    maxlen=len(inline)
    while qsize < maxlen:
        c=inline[qsize]
        if c != "'":
            outputtext += c
            qsize += 1
        else:
            qsize += 1
            break
    return (qsize, outputtext)
        
def next_macro_arg(s):
    s2 = s.lstrip()
    skipped = len(s) - len(s2)

    if not s2:
        return "", skipped

    if s2[0] in ('"', "'"):
        q = s2[0]
        i = 1
        escape = False
        while i < len(s2):
            ch = s2[i]
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == q:
                i += 1
                return s2[:i], skipped + i
            i += 1
        return s2, skipped + len(s2)

    i = 0
    while i < len(s2) and not s2[i].isspace():
        i += 1

    return s2[:i], skipped + i

def next_macro_name_token(s):
    i = 0
    while i < len(s) and s[i].isspace():
        i += 1

    start = i
    paren = 0

    while i < len(s):
        ch = s[i]

        if ch.isspace():
            break

        if ch == "(":
            paren += 1
        elif ch == ")":
            if paren > 0:
                paren -= 1

        # semicolon ends token only outside parens
        if ch == ";" and paren == 0:
            break

        i += 1

    return s[start:i], i

def nextwordplus(ltext):
    if not ltext:
        return ("", 0)
    (result, rsize) = nextword(ltext)

    # Only extend if there is more text and previous token didn’t end cleanly
    if rsize < len(ltext) and ltext[rsize - 1] not in ' ,':
        while rsize < len(ltext) and ltext[rsize] in "+-":
            (nresult, nsize) = nextword(ltext[rsize:])
            if not nresult:
                break
            result += nresult
            rsize += nsize

    return (result, rsize)

def nextwordequation(line):
    pos = 0

    result, size = nextword(line[pos:])
    pos += size

    while True:
        rest = line[pos:].lstrip()
        if not rest:
            break

        op = rest[0]
        if op not in "+-*/":
            break

        pos += len(line[pos:]) - len(rest)  # skip whitespace
        pos += 1                            # consume operator

        token, size = nextword(line[pos:])
        result = result + op + token
        pos += size

    return result, pos

def nextword(ltext):
    maxlen = len(ltext)
    size = 0

    # Skip leading whitespace and commas
    while size < maxlen and ltext[size] in ' ,[]':
        size += 1

    if size >= maxlen:
        return ("", 0)

    c = ltext[size]

    # ----------------------------------------
    # Special single-character tokens
    # ----------------------------------------
    if c == ";":
        return (';', size + 1)

    # ----------------------------------------
    # Quoted strings
    # ----------------------------------------
    if c == '"':
        (qsize, qtext) = GetQuoted(ltext[size:])
        return ('"' + qtext + '"', size + qsize)

    if c == "'":
        (qsize, qtext) = GetRawQuoted(ltext[size+1:])
        return ("'" + qtext + "'", size + qsize + 2)

    # ----------------------------------------
    # NEW: Handle % constructs atomically
    # ----------------------------------------
    if c == '%':
        start = size

        if ltext[start:start+2] == "%(":
            end = find_matching_percent_paren(ltext, start)
            if end < 0:
                CPU.raiseerror(f"Unmatched %( ... %) in token: {ltext}")
            return ltext[start:end], end

        size += 1
        
        # Otherwise: %V, %S, %1, etc.

        # NEW: consume suffix (like _SKIP, _DoCase1, etc.)
        while size < maxlen and (ltext[size].isalnum() or ltext[size] == "_"):
            size += 1

        return (ltext[start:size], size)        

    # ----------------------------------------
    # Optional leading + or -
    # ----------------------------------------
    result = ""
    if c in "+-":
        result += c
        size += 1
        if size >= maxlen:
            return (result, size)

    # ----------------------------------------
    # Normal token consumption
    # ----------------------------------------
    while size < maxlen and ltext[size] not in " ,+-[];()":
        result += ltext[size]
        size += 1

    return (result, size)

def Str2Word(instr):
    # Both 32 and 16 bit string numbers have same rules just diffrent lengths.
    # So use the 32 bit code, but filter just the 16bit size out of it.
    Result = Str32Word(instr) & 0xffff
    return Result


def Str32Word(instr):
    # Support for 0x, hex, 0b for binary and Oo for ocatal as well as decimal by default
    global current_context
    result = 0

    if not isinstance(instr, str):
        return instr        # Already numberic just return as is.
    instr=instr.strip()
    if len(instr) < 3:
        # Too short to have a prefix, treat a pure decimal
        if instr.isdigit():
            result=int(instr)
        else:
            CPU.raiseerror("580 Short numeric string %s is not a valid decimal value" % instr)
    else:
        prefix=instr[:2].lower()
        if prefix == "0x":
            result = validatestr(instr,16)
        elif prefix == "0b":
            result = validatestr(instr, 2)
        elif prefix == "0o":
            result = validatestr(instr, 8)
        elif instr[0] == '"':  # Quoted character(s)
            result = ord(instr[1:2])
            if len(instr) > 3:
                result += ord(instr[2:3]) << 8
        elif instr[0].upper() in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
            if instr in current_context.FileLabels:
                result = current_context.FileLabels[instr]
            else:
                CPU.raiseerror("590 Use of fixed value(%s) as label before defined." % instr)
        else:
            if instr.isdigit():
                result = validatestr(instr, 10)
            elif all(c in "0123456789ABCDEFabcdef" for c in instr):
                safeprint("Ambiguous value '%s': Looks like hex, but missing 0x prefix." % instr)
                result = validatestr("0x"+instr,16)
            else:
                CPU.raiseerror("600 String %s is not a valid decimal value" % instr)

    return int(result) & 0xffffffff



def Str2Byte(instr):
    # Just use the Str2Word and keep the lowest byte
    return Str2Word(instr) & 0xff


def DissAsm(start, length, CPU, skip_nops=False):
    # The DissAsm is not really required for interpitation of the code, but is a usefull tool for debugging
    # The need for the CPU.json file is just used by this module, (and debugger) so a 'speed optimized'
    # version of the code would not need CPU.json at all.
    #
    global DebugOut, OPTDICT, InputFileData, current_context
    i = start

    context=current_context

    endstop=start+length
    P1=0
    PI=0
    PII=0
    bank = CPU.CS
    code_labels = {
        name: value for name, value in context.FileLabels.items()
        if context.CodeLabelBanks.get(name) == bank
    }
    label_offsets = {
        int(value) & 0xffff for value in code_labels.values()
        if isinstance(value, int)
    }
    while i < endstop:
        OUTLINE = ""
        FoundLabels = ""
        if i < 0 or i > 0xffff:
            safeprint(f"ERR: disassembly offset {i:#x} is outside CS{bank:02x}")
            break
        physical_i = CPU.physical_address(bank, i)
        optcode = CPU.memspace[physical_i]
        if skip_nops and physical_i in context.DataByteLocations:
            data_end = i
            while (data_end < endstop and data_end <= 0xffff and
                   CPU.physical_address(bank, data_end) in context.DataByteLocations and
                   data_end - i < 16):
                data_end += 1
            safeprint(
                f"DATA CS{bank:02X}:0x{i:04X} ({data_end - i} bytes)",
                file=DebugOut,
            )
            hexdump(physical_i, data_end - i, CPU)
            i = data_end
            continue
        if skip_nops and optcode == 0 and i not in label_offsets:
            nop_end = i
            while (nop_end < endstop and nop_end <= 0xffff and
                   nop_end not in label_offsets and
                   CPU.memspace[CPU.physical_address(bank, nop_end)] == 0):
                nop_end += 1
            if nop_end - i >= 4:
                safeprint(
                    f"... CS{bank:02X}:0x{i:04X}-0x{nop_end - 1:04X} "
                    f"({nop_end - i} NOPs)", file=DebugOut
                )
                i = nop_end
                continue
        if str(optcode) in OPTDICT:
            if (OPTDICT[str(optcode)][2] == 3):
                P1 = CPU.getwordmem(CPU.physical_address(bank, i + 1))
                # Debugger annotations use raw RAM, not MMIO transactions.
                PI = CPU.getwordmem(CPU.data_address(P1))
                PII = CPU.getwordmem(CPU.data_address(PI))
            else:
                P1=PI=PII=0              # For Byte size commands, there are no labels.
        ZF = 1 if CPU.flags & 1 else 0
        NF = 1 if CPU.flags & 2 else 0
        CF = 1 if CPU.flags & 4 else 0
        OF = 1 if CPU.flags & 8 else 0
        tos = -1
        sft = -1
        addr = 0 if CPU.hwstacksp < 1 else CPU.hwstacksp
        
        if CPU.hwstacksp == 0:
            addr = 0
        else:
            addr = CPU.hwstacksp
        DispRef = False
        # We are trying to find if the Direct value, Indirect and double indirect values are Labeled
        # File labels for current PC
        Group1 = getkeyfromval(i, code_labels).strip()
        FoundLabels += " " + Group1
        # File labels for existing optcode argument
        if P1 != 0:
            Group2=getkeyfromval(P1,context.FileLabels)
            FoundLabels += " " + Group2
        if PI != 0:
            Group3 = getkeyfromval(PI, context.FileLabels).strip()
            FoundLabels += " " + Group3
        FoundLabels=Sort_And_Combine_Labels(FoundLabels)
        # Avoid attributing unassembled zero-filled memory to the nearest
        # preceding source line.  Only annotate exact emitted-byte mappings.
        source_location = CPU.FindWhatLine(physical_i, exact=True)
        if source_location:
            FoundLabels = source_location + " " + FoundLabels

        if (optcode in OPTLIST):
            tos = f"{CPU.fetchStack(0):04x}" if CPU.hwstacksp > 0 else "----"
            sft = f"{CPU.fetchStack(1):04x}" if CPU.hwstacksp > 1 else "----"
            OUTLINE = "D%02xE%02xC%02x:%04x:%8s P1:%04x [I]:%04x [II]:%04x TOS[%s,%s] Z%1d N%1d C%1d O%1d SS(%d)" % (
                CPU.DS, CPU.ES, CPU.CS, i, OPTSYM[optcode], P1, PI, PII,
                tos, sft, ZF, NF, CF, OF, addr
            )
        if FoundLabels != "":
            OUTLINE += " # "+FoundLabels
        if not (optcode in OPTLIST):
            bestmatch = endstop
            for iaddr in code_labels.values():
                if isinstance(iaddr, int) and i < iaddr < bestmatch:
                    bestmatch = iaddr
            data_end = min(i + 16, bestmatch, endstop)
            if data_end <= i:
                data_end = min(i + 1, endstop)
            safeprint("DATA-Segment:")
            hexdump(physical_i, data_end - i, CPU)
            i = data_end
        else:
            i = i + OPTDICT[str(optcode)][2]
        rstring = ""
        # When debugging we might setup some Watchs for changes in known memory locations.
        if len(context.watchpoints) > 0:
            rstring = "Watch:"
            ii_list = sorted(context.watchpoints)
            for idx in range(0, len(ii_list), 1):
                ii = ii_list[idx]
                value = CPU.memspace[ii] | (CPU.memspace[ii+1].astype(int) << 8)
                rstring += f" {(ii >> 16) & 0xff:02x}:{ii & 0xffff:04x}:[{value:04x}]"

        safeprint("%s %s" % (OUTLINE, rstring),file=DebugOut)
    return i

def getkeyfromval(val, my_dict):
    global LocVarHist
    result = []
    prefered = []
    nresult = ""
    matchlimit = 0
    if val == 0:
        return ""       # Zero is specal case. It almost never a usefull linenumber
    for key in my_dict:
        if my_dict[key] == val:
            prefered.append(key)
    if prefered:
        m_entries = set()
        non_patterned_entries = set()
        f_entries = {}
        for s in prefered:
            if isinstance(s, tuple):
                s=s[0]
            if s.startswith('M.'):    # Macros
                match = re.match(r'(M\.[^\s]+)', s)
                if match:
                    m_entries.add(match.group(1))
            elif "M." not in s:   # simple labels case
                non_patterned_entries.add(s)
        sorted_non_patterned_entries = sorted(set(non_patterned_entries))
        m_entries = sorted(set(m_entries))
        # Limit to just 3 of each type
        result =  sorted_non_patterned_entries[:3] + list(m_entries[:3])
        return " ".join(result)
    else:
        return ""   # Empty set case
    return

def hexdump(startaddr, length, CPU, bank=None):
    """Dump a logical address range, optionally from an explicit memory bank."""
    endaddr = startaddr + length
    if bank is None:
        safeprint("Range is %04x to %04x" % (startaddr, endaddr))
    else:
        safeprint("Range is %02x:%04x to %02x:%04x" % (
            bank, startaddr, bank, endaddr
        ))

    base = startaddr & ~0xF  # Align down to 16-byte boundary

    header = "      " + " ".join(f"{x:02x}" for x in range(16)) + "  ASCII"
    safeprint(header)

    i = base
    while i < endaddr:
        hex_part = ""
        ascii_part = ""
        line_has_data = False

        for j in range(16):
            addr = i + j
            physical = (
                CPU.physical_address(bank, addr) if bank is not None else addr
            )
            if (addr < startaddr or addr >= endaddr
                    or physical >= len(CPU.memspace)):
                hex_part += "   "
                ascii_part += " "
            else:
                line_has_data = True
                byte = CPU.memspace[physical]
                hex_part += f"{byte:02x} "
                ascii_part += chr(byte) if 32 <= byte <= 126 else "_"

        if not line_has_data:
            break  # Don’t print blank rows after the range

        prefix = f"{bank:02x}:{i:04x}" if bank is not None else f"{i:04x}"
        safeprint(f"{prefix}: {hex_part} {ascii_part}")
        i += 16


# Allow use of the CPUPATH OS Enviroment variable to find library directories.

def fileonpath(filename):

    cpupath = os.environ.get("CPUPATH")
    if cpupath is None:
        cpupath = os.pathsep.join((".", "lib", "test", "."))
    else:
        cpupath = os.pathsep.join((".", cpupath))   # prepend cwd

    for testpath in cpupath.split(os.pathsep):
        candidate = os.path.join(testpath, filename)
        # Debugging
        # print("DEBUG trying", candidate)
        if os.path.exists(candidate):
            return candidate

    safeprint(f"Import Filename error, {filename} not found", file=DebugOut)
    sys.exit(-1)


def IsLocalVar(inlabel, context: AssemblerContext):

    # ---------------------------------------------
    # Internal / special symbols
    # ---------------------------------------------
    if inlabel.startswith("_"):
        return inlabel

    if inlabel.startswith("@"):
        return inlabel

    # ---------------------------------------------
    # Global symbols are NEVER mangled
    # (must use GlobalDeclarations, not GlobeLabels)
    # ---------------------------------------------
    if inlabel in context.GlobalDeclarations:
        return inlabel

    # ---------------------------------------------
    # Already mangled? Leave it alone
    # ---------------------------------------------
    if "___" in inlabel:
        return inlabel

    # ---------------------------------------------
    # Apply local mangling if in library context
    # ---------------------------------------------
    if context.LORGFLAG == LOCALFLAG:
        return f"{inlabel}___{context.LocalID}"

    return inlabel


def expand_brace_refs(text, filename, context, CPU, preserve_unresolved=True):
    """
    Universal {name} expansion.

    This should run after macro argument substitution, but before normal
    assembler command handling.

    Resolution order:
      1. MacroData symbolic value
      2. Historic/current label value
      3. Preserve unresolved {name}, unless preserve_unresolved=False
    """
    out = []
    i = 0
    inquote = False
    escaped = False

    while i < len(text):
        ch = text[i]

        if inquote:
            out.append(ch)

            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                inquote = False

            i += 1
            continue

        if ch == '"':
            inquote = True
            out.append(ch)
            i += 1
            continue

        if ch != "{":
            out.append(ch)
            i += 1
            continue

        start = i + 1
        j = start

        while j < len(text) and (
            text[j].isalnum()
            or text[j] == "_"
            or text[j] == "."
        ):
            j += 1

        if j >= len(text) or text[j] != "}":
            out.append(ch)
            i += 1
            continue

        name = text[start:j]
        resolved = None

        if name in context.MacroData:
            resolved = context.MacroData[name]
        elif name in context.GlobeLabels:
            resolved = context.GlobeLabels[name]
        else:
            resolved = FindHistoricVal(name, context.address, context)

        dprint(DBG_MACRO, f"[BRACE-EXPAND] {{{name}}} -> {resolved!r}")

        if resolved is not None:
            out.append(str(resolved))
        elif preserve_unresolved:
            out.append("{" + name + "}")
        else:
            out.append(name)

        i = j + 1

    return "".join(out)

def parse_percent_arg(line, filename, context, CPU):
    line2 = line.lstrip()
    skipped = len(line) - len(line2)

    word, size = nextwordequation(line2)
    if not word:
        CPU.raiseerror(f"Missing % function argument {filename}:{context.FileLineNum+1}")

    word = expand_unquoted_text(word, filename, context, CPU)

    try:
        value, used = FirstPassVal(
            word,
            context,
            filename=filename,
            allow_braces=True,
        )
        if not word[used:].strip():
            return str(value), skipped + size
    except Exception:
        pass

    return word, skipped + size

def expand_macro_pipeline(text, filename, context, CPU, do_stack_ops=True):
    if do_stack_ops:
        text = substitute_macro_stack_opts(text, filename, context, CPU)
    text = expand_percent_functions(text, filename, context, CPU)
    text = expand_unquoted_text(text, filename, context, CPU)
    return text



def substitute_macro_params_only(line, filename, context, CPU):
    i = 0
    out = []
    inquote = False
    escape = False

    while i < len(line):
        c = line[i]

        if escape:
            out.append(c)
            escape = False
            i += 1
            continue

        if c == "\\" and inquote:
            out.append(c)
            escape = True
            i += 1
            continue

        if c == '"':
            inquote = not inquote
            out.append(c)
            i += 1
            continue

        if c != "%" or inquote:
            out.append(c)
            i += 1
            continue

        # Saw %
        i += 1

        if i < len(line) and line[i].isdigit():
            start = i
            while i < len(line) and line[i].isdigit():
                i += 1
            n = int(line[start:i])
            base = context.varcntstack[context.varbaseSP]
            idx = base + n

            if idx >= len(context.MacroVars):
                CPU.raiseerror(f"052 Macro %{n} not defined")

            out.append(context.MacroVars[idx])
            continue

        # Preserve non-parameter % functions/ops for command-time handling.
        out.append("%")
        if i < len(line):
            out.append(line[i])
            i += 1

    return "".join(out)

def substitute_macro_stack_opts(line, filename, context, CPU):
    i = 0
    out = []
    inquote = False
    escape = False

    while i < len(line):
        c = line[i]

        if escape:
            out.append(c)
            escape = False
            i += 1
            continue

        if c == "\\" and inquote:
            out.append(c)
            escape = True
            i += 1
            continue

        if c == '"':
            inquote = not inquote
            out.append(c)
            i += 1
            continue

        if c != "%" or inquote:
            out.append(c)
            i += 1
            continue

        i += 1  # consume %

        op = line[i:i+1]

        if op == "S":
            val = context.MacroVars[context.varcntstack[context.varbaseSP]]
            MacroStack.append(val)
            i += 1
            continue

        if op == "P":
            if not MacroStack:
                CPU.raiseerror(f"049 Macro Reference Stack Underflow: {line}")
            MacroStack.pop()
            i += 1
            continue

        if op == "V":
            if not MacroStack:
                CPU.raiseerror(f"050 Macro Reference not in stack: {line}")
            out.append(MacroStack[-1])
            i += 1
            continue

        if op == "W":
            if len(MacroStack) < 2:
                CPU.raiseerror(f"051 Macro Reference Stack Underflow: {line}")
            out.append(MacroStack[-2])
            i += 1
            continue

        # Unknown % sequence: preserve it for expand_percent_functions().        
        out.append("%")
        if i < len(line):
            out.append(line[i])
            i += 1

    return "".join(out)

def expand_percent_functions(line, filename, context, CPU, scan_mode=False):
    saved_LastMLen = None
    if scan_mode:
        saved_LastMLen = list(LastMLen)

    try:
        return _expand_percent_functions(
            line, filename, context, CPU, scan_mode=scan_mode
        )
    finally:
        if scan_mode:
            LastMLen[:] = saved_LastMLen

def _expand_percent_functions(line, filename, context, CPU, scan_mode=False):
    i = 0
    out = []
    inquote = False
    escape = False

    while i < len(line):
        c = line[i]

        if escape:
            out.append(c)
            escape = False
            i += 1
            continue

        if c == "\\" and inquote:
            out.append(c)
            escape = True
            i += 1
            continue

        if c == '"':
            inquote = not inquote
            out.append(c)
            i += 1
            continue

        if c != "%" or inquote:
            out.append(c)
            i += 1
            continue

        if i >= len(line):
            out.append("%")
            break
        i += 1  # consume %
        if line[i:i+6] == "STRLEN":
            i += 6
            while i < len(line) and line[i].isspace():
                i += 1

            arg, used = nextwordplus(line[i:])
            if not arg:
                CPU.raiseerror("Missing argument for %STRLEN")

            arg = expand_unquoted_text(arg, filename, context, CPU)

            if arg.startswith('"') and arg.endswith('"'):
                _, arg = GetQuoted(arg)

            LastMLen.append(len(arg))
            i += used
            continue

        if line[i:i+3] == "LEN":
            if not LastMLen:
                CPU.raiseerror("610 Macro %STRLEN/%LEN stack underflow")
            out.append(str(LastMLen.pop()))
            i += 3
            continue

        if line[i:i+4] == "LINE":
            out.append(f'"{context.ActiveFile}:{context.FileLineNum+1}"')
            i += 4
            continue

        if line[i:i+3] == "AND":
            i += 3
            v1, used1 = parse_percent_arg(line[i:], filename, context, CPU)
            i += used1
            v2, used2 = parse_percent_arg(line[i:], filename, context, CPU)
            i += used2
            out.append(str(int(v1) & int(v2)))
            continue

        if line[i:i+2] == "OR":
            i += 2
            v1, used1 = parse_percent_arg(line[i:], filename, context, CPU)
            i += used1
            v2, used2 = parse_percent_arg(line[i:], filename, context, CPU)
            i += used2
            out.append(str(int(v1) | int(v2)))
            continue

        if line[i:i+5].upper() == "FIELD":
            i += 5
            v1, u1 = parse_percent_arg(line[i:], filename, context, CPU); i += u1
            v2, u2 = parse_percent_arg(line[i:], filename, context, CPU); i += u2
            v3, u3 = parse_percent_arg(line[i:], filename, context, CPU); i += u3

            mask = (1 << int(v2)) - 1
            out.append(str((int(v3) & mask) << int(v1)))
            continue

        if line[i:i+3].upper() == "BIT":
            i += 3
            v1, u1 = parse_percent_arg(line[i:], filename, context, CPU); i += u1
            v2, u2 = parse_percent_arg(line[i:], filename, context, CPU); i += u2
            out.append(str((int(v2) & 1) << int(v1)))
            continue

        # Unknown % function: preserve it.
        out.append("%")

    return "".join(out)

            



# Our two pass assembly is very limited on what it can handle on the 2nd pass.
# Basicly, if a value (with possible +/- modifier) does NOT take up a word of memory in the final
# code, and only is a 'value' used by the assembler. Then it CAN NOT be defered for a second pass.
# We need that 'word' of storage to hold temporary values that will later be replaed. All other
# values (such as when labels are themselves used a +/- modifiers) must resolve durring 1st pass.

def FirstPassVal(instr, context, filename=None, allow_braces=True,
                 preserve_width=False):
    original = instr

    dprint(DBG_INTERNAL, f"[FP IN] {original!r}")

    # First isolate only the expression being consumed.
    # The returned size must refer to the original input string.
    expr, size = nextwordequation(original)

    if not expr:
        CPU.raiseerror(
            f"055 Missing first-pass value "
            f"{context.ActiveFile}:{context.FileLineNum+1}"
        )

    dprint(DBG_INTERNAL,
           f"[FP RAW TOKEN] expr={expr!r} size={size} "
           f"rest={original[size:].lstrip()!r}")

    expanded_expr = expr

    if allow_braces:
        expanded_expr = expand_brace_refs(
            expr,
            filename or context.ActiveFile,
            context,
            CPU,
            preserve_unresolved=True
        )
        dprint(DBG_ASM,
               f"[FP BRACE TOKEN] {expr!r} -> {expanded_expr!r}")

    resolved = DecodeStr(expanded_expr, context.address, CPU, True, context)

    if resolved is None:
        CPU.raiseerror(
            "055 Line %s, %s can not use label that is not yet defined "
            "in first pass of assembler." %
            (context.GlobalOptCnt, expanded_expr)
        )

    dprint(DBG_INTERNAL,
           f"[FP OUT] expr={expr!r} expanded={expanded_expr!r} "
           f"resolved={resolved!r} size={size}")

    return (int(resolved) if preserve_width else Str2Word(resolved)), size

def parse_expression(expr):
    """
    Splits expression into (prefix, base_expr, modifiers[]).
    Example: '$$label+4-0x10' -> ('$$', 'label', ['+4', '-0x10'])
    """
    expr = expr.strip()
    prefix_match = re.match(r'^(\${1,3})', expr)
    prefix = prefix_match.group(1) if prefix_match else ''
    rest = expr[len(prefix):]

    tokens = []
    current = ''
    i = 0
    while i < len(rest):
        if rest[i] in '+-' and i > 0:
            tokens.append(current)
            current = rest[i]
        else:
            current += rest[i]
        i += 1
    tokens.append(current)

    base_expr = tokens[0]
    modifiers = tokens[1:]
    return prefix, base_expr, modifiers


def decode_token(token, curaddress, CPU,  JUSTRESULT, context: AssemblerContext):
    """
    Decodes a single token — either a literal or label.
    """

    token = token.strip()

    if "%" in token:
        dprint(DBG_INTERNAL,f"[TRACE decode_token] token='{token}' at {context.ActiveFile}:{context.FileLineNum}")

    if token == "":
        return("value",0)

    # Handle quoted string
    if token.startswith('"') and token.endswith('"'):
        if JUSTRESULT:
            safeprint("String Values can't be modified with offsets:%s" % (token), file=DebugOut)
            return 0
        for c in token[1:-1]:
            CPU.insertbyte(curaddress, ord(c), context)
            curaddress += 1
        return ("string", curaddress)

    # Determine base for numeric literal
    base = 10
    value = None
    if token.startswith(('0x', '0X')):
        base = 16
        token = token[2:]
    elif token.startswith(('0b', '0B')):
        base = 2
        token = token[2:]
    elif token.startswith(('0o', '0O')):
        base = 8
        token = token[2:]

    try:
        value = int(token, base)
        return ("value",value)
    except ValueError:
        pass  # not a numeric constant — try label

    # Numeric MF variables are valid in assembler expressions without brace
    # expansion.  This specifically lets segment directives use HIGH_BANK+1.
    macro_value = context.MacroData.get(token)
    if macro_value is not None:
        try:
            return ("value", int(str(macro_value), 0))
        except ValueError:
            pass

    # Determine if it's a label
    labelname = token
    modval = 0

    if labelname in context.FileLabels:
        return ("value", Str2Word(context.FileLabels[labelname]))

    if labelname in context.GlobeLabels:
        return ("value", Str2Word(context.GlobeLabels[labelname]))

    localkey = IsLocalVar(labelname, context)

    if localkey in context.FileLabels:
        return ("value", Str2Word(context.FileLabels[localkey]))

    # NEW: historical lookup
    value = FindHistoricVal(localkey, curaddress, context)
    if value is not None:
        return ("value", Str2Word(value))
    else:
        # Unresolved label — mark for second pass        
        newkey = localkey
        if not newkey:
            safeprint(f"Warning: Empty label; refreces at {context.ActiveFile}:{context.FileLineNum+1}",file=DebugOut)
            return("value",0)
        return ("unresolved",newkey)


def find_matching_percent_paren(text, start):
    """
    Given text[start:start+2] == "%(", return the index just after the
    matching "%)".

    Supports nested %( ... %) groups.

    Example:to l 
        text = "%(A+%(B%)%)"
        start = 0
        returns len(text)
    """
    if text[start:start+2] != "%(":
        cpu.raiseerror("find_matching_percent_paren called at non-%( position")

    depth = 1
    i = start + 2

    while i < len(text):
        if text[i:i+2] == "%(":
            depth += 1
            i += 2
        elif text[i:i+2] == "%)":
            depth -= 1
            i += 2
            if depth == 0:
                return i
        else:
            i += 1

    return -1

def expand_macro_assignment_value(value, filename, context, CPU):
    value = value.strip()

    # First resolve {MacroName} / {LabelName}
    value = expand_brace_refs(
        value,
        filename,
        context,
        CPU,
        preserve_unresolved=False,
    ).strip()

    # Evaluate arithmetic when explicitly requested.
    if value.startswith("%EVAL"):
        expr = value[len("%EVAL"):].strip()

        expr = expand_brace_refs(
            expr,
            filename,
            context,
            CPU,
            preserve_unresolved=False,
        ).strip()

        return str(DecodeStr(expr, context.address, CPU, True, context))

    return value

def find_matching_endr(line, start, CPU):
    """
    start points just after %REPEAT's count argument.
    Returns index of matching %ENDR start.
    """
    i = start
    depth = 1
    inquote = False
    escape = False

    while i < len(line):
        c = line[i]

        if escape:
            escape = False
            i += 1
            continue

        if c == "\\" and inquote:
            escape = True
            i += 1
            continue

        if c == '"':
            inquote = not inquote
            i += 1
            continue

        if not inquote and line.startswith("%REPEAT", i):
            depth += 1
            i += len("%REPEAT")
            continue

        if not inquote and line.startswith("%ENDR", i):
            depth -= 1
            if depth == 0:
                return i
            i += len("%ENDR")
            continue

        i += 1

    CPU.raiseerror(f"Unmatched %REPEAT in macro text: {line!r}")


def macro_stack_value(which):
    """
    Expand MacroStack references.

    %V = top of MacroStack
    %W = second item from top

    This assumes MacroStack is the global list you are already using.
    """
    global MacroStack

    if which == "V":
        if len(MacroStack) >= 1:
            return str(MacroStack[-1])
        return ""

    if which == "W":
        if len(MacroStack) >= 2:
            return str(MacroStack[-2])
        return ""

    return ""


def relocation_terms(expression, context):
    """Return the signed segment bases in an expression with known symbols."""
    _, base, modifiers = parse_expression(expression)
    operands = [("+", base)]
    operands.extend((term[0], term[1:]) for term in modifiers)
    terms = []
    for operator, token in operands:
        name = token.strip().removeprefix("{").removesuffix("}")
        if not name:
            continue
        symbol = name
        if name not in context.FileLabels and name not in context.GlobeLabels:
            symbol = IsLocalVar(name, context)
        bank = context.RelocatableSymbols.get(symbol)
        if bank is None:
            continue
        if name in context.MacroData:
            try:
                int(str(context.MacroData[name]), 0)
            except ValueError:
                pass
            else:
                continue
        terms.append((-1 if operator == "-" else 1, bank))
    return tuple(terms)


def relocation_target_bank(terms, CPU):
    coefficients = {}
    for sign, bank in terms:
        coefficients[bank] = coefficients.get(bank, 0) + sign
    bases = [(bank, count) for bank, count in coefficients.items() if count]
    if not bases:
        return None
    if len(bases) == 1 and bases[0][1] == 1:
        return bases[0][0]
    CPU.raiseerror("Relocatable address must depend on one positive segment base")


def DecodeStr(instr, curaddress, CPU, JUSTRESULT, context: AssemblerContext,
              source_expression=None):

    # Direct string handling (base case, no parsing)
    if ((instr.startswith('"') and instr.endswith('"')) or (instr.startswith("'") and instr.endswith("'"))) and not JUSTRESULT:
        midtext = instr[1:-1]
        for c in midtext:
            CPU.insertbyte(curaddress, int(ord(c)) & 0xff, context)
            curaddress += 1
        return curaddress

    elif instr.startswith('"') and JUSTRESULT:
        safeprint("String values can't be modified or used as numeric results", file=DebugOut)
        return 0

    #----------------------------------------
    # Parse expression
    #----------------------------------------
    prefix, base_token, modifiers = parse_expression(instr)
    terms = ()
    if context.RelocatableOutput and not JUSTRESULT:
        terms = relocation_terms(source_expression or instr, context)

    #----------------------------------------
    # Detect deferred label + delta case
    #----------------------------------------
    if not JUSTRESULT and prefix in ('', '$'):

        base_result = decode_token(base_token, curaddress, CPU, True, context)

        # If unresolved symbol -> defer
        if isinstance(base_result, tuple) and base_result[0] == "unresolved":
            raw_label = base_result[1]

            # Ensure proper scoping (safe even if already scoped)
#            resolved_label = IsLocalVar(raw_label, context)
            resolved_label = raw_label
            delta = 0
            for mod in modifiers:
                op = mod[0]
                token = mod[1:].strip()

                sign = 1 if op == '+' else -1

                val = decode_token(token, curaddress, CPU, True, context)

                if not isinstance(val, tuple) or val[0] != "value":
                    CPU.raiseerror(f"660 Invalid modifier in expression: {mod}")

                delta += sign * val[1]

    
            # Store for second pass (symbol, address, delta)

            context.FWORDLIST.append(
                ForwardRef(
                    symbol=resolved_label,
                    address=curaddress,
                    delta=delta,
                    file=context.ActiveFile,
                    line=context.FileLineNum,
                    relocation_addends=terms,
                )
            )
            
            dprint(DBG_ASM,f"REF {resolved_label} at addr {curaddress:04x} with delta {delta} from {context.ActiveFile}:{context.FileLineNum}")
            

            # Reserve space (word = 2 bytes)
            CPU.insertbyte(curaddress, 0, context)
            CPU.insertbyte(curaddress+1, 0, context)  

            curaddress += 2

            if context.highwater < curaddress:
                context.highwater = curaddress

            return curaddress

    #----------------------------------------
    # Evaluate base token normally
    #----------------------------------------
    base_result = decode_token(base_token, curaddress, CPU, JUSTRESULT, context)


    if not isinstance(base_result, tuple):
        CPU.raiseerror(f"670 Internal error: decode_token returned non-tuple: {base_result}")

    if base_result[0] == "value":
        result = base_result[1]

    elif base_result[0] == "string":
        return base_result[1]

    elif base_result[0] == "unresolved":
        CPU.raiseerror(f"680 Internal error: unresolved symbol '{base_result[1]}' reached evaluation stage")
    else:
        CPU.raiseerror(f"690 Unknown token type: {base_result[0]}")


    #----------------------------------------
    # Apply modifiers
    #----------------------------------------
    for mod in modifiers:
        sign = 1 if mod[0] == '+' else -1
        token=mod[1:].strip()
        base_mod = decode_token(token, curaddress, CPU, JUSTRESULT, context)

        if not isinstance(base_mod, tuple) or base_mod[0] != "value":
            CPU.raiseerror(f"700 Invalid Modifier in expression: {mod}")
        result += sign * base_mod[1]

    #----------------------------------------
    # Return result only (no write)
    #----------------------------------------
    if JUSTRESULT:
        return result

    #----------------------------------------
    # Memory writing based on prefix
    #----------------------------------------
    # $$ => byte (8bit)
    # $$$ => long (32bit)
    # $ or none => word (16 bit, default)
    assert prefix in ('', '$', '$$', '$$$'), f"Unexpected size prefix: {prefix}"
    target_bank = relocation_target_bank(terms, CPU) if terms else None
    if target_bank is not None and prefix not in ('', '$'):
        CPU.raiseerror("Relocatable addresses must be emitted as 16-bit words")

    if prefix == '$$':
        CPU.insertbyte(curaddress, result & 0xff, context)
        curaddress += 1

    elif prefix == '$$$':
        CPU.insertbyte(curaddress, result & 0xff, context)
        CPU.insertbyte(curaddress+1, (result  >> 8 ) & 0xff, context)
        CPU.insertbyte(curaddress+2, (result >> 16) & 0xff, context)
        CPU.insertbyte(curaddress+3, (result >> 24) & 0xff, context)        
        curaddress += 4

    else:  # default or $
        CPU.insertbyte(curaddress, result & 0xff, context)
        CPU.insertbyte(curaddress+1, (result >> 8)  & 0xff, context)        
        if target_bank is not None:
            context.ImageRelocations[curaddress] = target_bank
        curaddress += 2

    if context.highwater < curaddress:
        context.highwater = curaddress

    return curaddress


def IsCompilerGenerated(sym):
    return (
        sym.startswith("_J_") or
        sym.startswith("_U_") or
        sym.startswith("__")
    )

def FinalSymbolReport(context):
    
    print("\n=== Symbol Resolution Report ===")

    # -----------------------------------------
    # Build final symbol sets
    # -----------------------------------------
    defined = set(context.GlobeLabels.keys())   # keep for reporting only
    declared = context.GlobalDeclarations
    used = set(context.UsedSymbols.keys())
    resolved = getattr(context, "ResolvedSymbols", set())

    unresolved = used - resolved

    undefined_globals = sorted(sym for sym in unresolved if sym in declared)
    missing_symbols = sorted(sym for sym in unresolved if sym not in declared)
    print("DEBUG:",
      "used=", len(used),
      "resolved=", len(resolved),
      "unresolved=", len(unresolved))


    # -----------------------------------------
    # Declared globals not defined
    # -----------------------------------------
    if undefined_globals:
        print("\n=== Declared Global but NOT Defined ===")

        for sym in undefined_globals:
            count = context.UsedSymbols.get(sym, 0)
            print(f"  {sym}  (used {count} times)")

            # Show where it was declared
            if hasattr(context, "GlobalDeclInfo") and sym in context.GlobalDeclInfo:
                file, line = context.GlobalDeclInfo[sym]
                print(f"     declared at {file}:{line}")
    # -----------------------------------------
    # Missing symbols (likely missing @USE)
    # -----------------------------------------
    if missing_symbols:
        print("\n=== Missing Symbols ===")

        for sym in missing_symbols:
            count = context.UsedSymbols.get(sym, 0)
            refs = context.MissingSymbols.get(sym, {}).get("refs", [])

            print(f"\n  {sym}  (used {count} times)")

            if not refs:
                print("     no reference locations recorded")
                continue

            print("     References:")
            print("       #   Address  Source")
            print("       --  -------  ------------------------------")

            for idx, (file, line, addr) in enumerate(refs[:5], start=1):
                loc = f"{file}:{line}" if line is not None else str(file)
                print(f"       {idx:<2}  {addr:#06x}   {loc}")

            if len(refs) > 5:
                print(f"       ... {len(refs) - 5} more")


    # -----------------------------------------
    # Summary
    # -----------------------------------------
    print("\n=== Summary ===")
    print(f"  Defined symbols   : {len(defined)}")
    print(f"  Used symbols      : {len(used)}")
    print(f"  Unresolved symbols: {len(unresolved)}")

    if not unresolved:
        print("  ✔ All symbols resolved")            
    return len(unresolved)






def is_macro_word_at(s, i, word):
    if not s.startswith(word, i):
        return False

    before_ok = (
        i == 0
        or s[i - 1].isspace()
        or s[i - 1] == ";"
    )

    after = i + len(word)
    after_ok = (
        after >= len(s)
        or s[after].isspace()
        or s[after] == ";"
    )

    return before_ok and after_ok


def expand_macro_control(line, filename, context, CPU, scan_mode=False):
    i = 0
    out = []
    inquote = False
    escaped = False

    while i < len(line):
        ch = line[i]

        if inquote:
            out.append(ch)

            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                inquote = False

            i += 1
            continue

        if ch == '"':
            inquote = True
            out.append(ch)
            i += 1
            continue

        if not is_macro_word_at(line, i, "%REPEAT"):
            out.append(ch)
            i += 1
            continue

        # Found %REPEAT
        i += len("%REPEAT")

        count_val, used = parse_percent_arg(line[i:], filename, context, CPU)
        i += used

        count = int(count_val)
        if count < 0:
            CPU.raiseerror(f"%REPEAT count cannot be negative: {count}")

        body_start = i
        endr_start = find_matching_endr(line, body_start, CPU)

        body = line[body_start:endr_start]

        # Expand nested %REPEAT inside the body.
        body = expand_macro_control(body, filename, context, CPU, scan_mode=scan_mode)

        for _ in range(count):
            out.append(body)

        i = endr_start + len("%ENDR")

    return "".join(out)


def split_at_semicolon_outside_quotes(text):
    buf = []
    inquote = False
    inbackq = False
    escape = False

    for i, ch in enumerate(text):
        if escape:
            buf.append(ch)
            escape = False
            continue

        if ch == "\\":
            buf.append(ch)
            escape = True
            continue

        if ch == '"' and not inbackq:
            buf.append(ch)
            inquote = not inquote
            continue

        if ch == "`" and not inquote:
            buf.append(ch)
            inbackq = not inbackq
            continue

        if ch == ";" and not inquote and not inbackq:
            return "".join(buf).strip(), text[i + 1:].lstrip()

        buf.append(ch)

    return "".join(buf).strip(), ""

def enqueue_front(cmdq, cmd, text, context, origin=None):
    text = (text or "").strip()
    if not text:
        return
#    print(f"[LINE] {cmd.filename}:{cmd.line_num} : {text:.20}")
    for newcmd in reversed(split_source_commands(
        text,
        cmd.filename,
        cmd.resolved_filename,
        cmd.line_num,
        context.address,
        origin=origin or cmd.origin,
    )):
        cmdq.appendleft(newcmd)
def handle_skipped_command(line, key, size, context, CPU):
    if key == "ENDBLOCK":
        context.pop_block()
        return line[size:].strip()

    if key in MACRO_CONDITIONAL:
        _result, consumed = context.evaluate_condition(
            key, line, context.ActiveFile, CPU
            )
        context.push_block(executing=False, block_type=key)
        return line[consumed:].strip()
    
    # A skipped label may have ENDBLOCK after it:
    #   :_U_xxx_ENDIF ENDBLOCK
    # We must discard the label but keep the tail.
    if key.startswith(":"):
        return line[size:].strip()

    # Ordinary skipped command:
    # discard the whole command up to top-level semicolon.
    _, rest = split_at_semicolon_outside_quotes(line)
    return rest.strip()


def expand_unquoted_text(body, filename, context, CPU):
    out = []

    in_cmd_quote = False
    in_double_quote = False
    in_single_quote = False
    escape = False

    i = 0
    n = len(body)

    while i < n:
        ch = body[i]

        # Preserve escaped char literally inside normal text/quotes.
        if escape:
            out.append("\\" + ch)
            escape = False
            i += 1
            continue

        if ch == "\\":
            escape = True
            i += 1
            continue

        # Backquote protects macro expansion.
        if ch == "`" and not in_double_quote and not in_single_quote:
            in_cmd_quote = not in_cmd_quote
            # First pass: remove the protection quotes from stored expansion.
            i += 1
            continue

        if ch == '"' and not in_single_quote and not in_cmd_quote:
            in_double_quote = not in_double_quote
            out.append(ch)
            i += 1
            continue

        if ch == "'" and not in_double_quote and not in_cmd_quote:
            in_single_quote = not in_single_quote
            out.append(ch)
            i += 1
            continue

        # Quoted/protected text passes through unchanged.
        if in_cmd_quote or in_double_quote or in_single_quote:
            out.append(ch)
            i += 1
            continue

        # Expand macro invocation.
        if ch == "@":
            rest = body[i:]
            expanded = expand_macro_invocation_text(
                rest,
                filename,
                context,
                CPU,
                append_rest=False)
            consumed = consumed_one_source_command(rest, context, CPU)
            out.append(expanded)
            i += consumed
            continue

        # Otherwise copy normal text unchanged.
        out.append(ch)
        i += 1

    if in_cmd_quote:
        CPU.raiseerror(f"Unclosed backquote in macro text {filename}")
    if in_double_quote:
        CPU.raiseerror(f"Unclosed double quote in macro text {filename}")
    if in_single_quote:
        CPU.raiseerror(f"Unclosed single quote in macro text {filename}")

    return "".join(out).strip()            


def expand_macro_invocation(cmd, context, CPU, scan_mode=False):
    return expand_macro_invocation_text(
        removecomments(cmd.text).strip(),
        cmd.filename,
        context,
        CPU,
        scan_mode=scan_mode,
    )


def expand_macro_invocation_text(line, filename, context, CPU, append_rest=True, scan_mode=False):
    key, used = next_macro_name_token(line)
    if not key.startswith("@"):
        CPU.raiseerror(f"Expected macro invocation, got {key!r}")

    macro_name = key[1:]

    if macro_name not in context.MacroData:
        CPU.raiseerror(f"Unknown Macro @{macro_name}")

    body = context.MacroData[macro_name]
    argc = context.MacroPCount.get(macro_name, 0)

    args = []
    rest = line[used:].lstrip()

    dprint(DBG_MACRO, f"[MACRO INVOKE] key={key!r} used={used} macro_name={macro_name!r} rest={rest!r}")

    for _ in range(argc):
        arg, n = next_macro_arg(rest)
        if not arg:
            CPU.raiseerror(f"Missing argument for @{macro_name}")
        args.append(arg)
        rest = rest[n:].lstrip()

    old_varbaseSP = context.varbaseSP
    old_varbaseNext = context.varbaseNext

    base = context.varbaseNext
    context.varbaseSP += 1
    context.varcntstack[context.varbaseSP] = base

    context.MacroVars[base] = create_new_unique()
    for n, arg in enumerate(args, start=1):
        context.MacroVars[base + n] = arg

    context.varbaseNext = base + argc + 1
    # Do NOT expand {name} here.
    # A macro body may contain multiple semicolon-separated commands where an
    # earlier command changes a macro symbol used by a later command:
    #
    #   MF __LocalNum {VarCount} ; @LocalVar %1 {__LocalNum}
    #
    # Expanding braces across the whole body would see the old __LocalNum value.
    # Brace expansion belongs in command execution, after semicolon splitting.
    try:
        # 1. Invocation-local %0, %1, %2... substitution only.
        #    This is safe to do across the whole macro body because these values
        #    belong to this macro invocation frame and do not change command-by-command.
        expanded = substitute_macro_params_only(body, filename, context, CPU)
        # 2. Percent functions are invocation-time/template-time features.
        #    Be careful: functions that depend on mutable macro symbols should not
        #    force brace expansion across the whole body.
        expanded = expand_percent_functions(expanded, filename, context, CPU, scan_mode=scan_mode)
        # 3. Macro control expansion, e.g. %REPEAT/%ENDR.
        #    This may duplicate text, but should preserve {name} references inside
        #    each repeated command so they resolve when each command is executed.
        expanded = expand_macro_control(expanded, filename, context, CPU, scan_mode=scan_mode)
    finally:
        context.varbaseSP = old_varbaseSP
        context.varbaseNext = old_varbaseNext

    if rest and append_rest:
        expanded = expanded + " " + rest

    return expanded
def read_backquoted_body(text):
    """
    text must start with `.
    Returns (body_without_outer_backquotes, chars_consumed).

    Backslash may escape a backquote inside the body.
    Double-quoted strings are preserved and may contain backquotes.
    """
    if not text.startswith("`"):
        CPU.raiseerror("read_backquoted_body called on non-backquoted text")

    out = []
    i = 1
    in_dquote = False
    escaped = False

    while i < len(text):
        c = text[i]

        if escaped:
            out.append(c)
            escaped = False
            i += 1
            continue

        if c == "\\":
            out.append(c)
            escaped = True
            i += 1
            continue

        if c == '"':
            in_dquote = not in_dquote
            out.append(c)
            i += 1
            continue

        if c == "`" and not in_dquote:
            return "".join(out), i + 1

        out.append(c)
        i += 1

    CPU.raiseerror(f"Unterminated backquoted macro body: {text!r}")

def read_next_source_command(infile, filename, wfilename, context, CPU):
    """
    Read one logical source command from infile.

    Rules:
      - Physical lines may continue with trailing backslash.
      - Comments are removed before checking for continuation.
      - Blank/comment-only lines are skipped.
      - Returned object is a SourceCommand.
      - Returns None at EOF.
    """

    parts = []
    start_line_num = None

    while True:
        raw = infile.readline()
        physical_line_num = context.FileLineNum + 1
        context.FileLineNum = physical_line_num        
        dprint(DBG_MACRO, F"[DEBUG READ_LINE] {context.ActiveFile}:{context.FileLineNum}):\" {raw.rstrip()}\" len({len(raw.rstrip())})")
        if raw == "":
            if not parts:
                return None

            text = " ".join(parts).strip()
            return SourceCommand(
                text=text,
                filename=filename,
                resolved_filename=wfilename,
                line_num=start_line_num,
                address=context.address,
                origin="file",
            )


        line = raw.rstrip("\n\r")

        # Strip comments before continuation handling.
        directive, dargs = ParseDynDirective(line)
        if directive == "USE":
            context.UseRequested.update(ParseUseList(dargs))
            line=None
        line = removecomments(line).rstrip()

        if not line:
            if parts:
                continue
            continue

        if start_line_num is None:
            start_line_num = context.FileLineNum

        if line.endswith("\\"):
            parts.append(line[:-1].rstrip())
            continue

        parts.append(line)

        text = " ".join(parts).strip()
        if not text:
            parts = []
            start_line_num = None
            continue
        return SourceCommand(
            text=text,
            filename=filename,
            resolved_filename=wfilename,
            line_num=start_line_num,
            address=context.address,
            origin="file",
        )

def parse_macro_definition_command(line, key, size, cmdq=None):
    rest = line[size:].lstrip()

    macro_name, used = next_macro_name_token(rest)
    if not macro_name:
        CPU.raiseerror(f"{key} missing macro name: {line!r}")
    
    rest = rest[used:].lstrip()
    bt = -1
    inquote = False
    escaped = False

    for i, ch in enumerate(rest):
        if inquote:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                inquote = False
            continue

        if ch == '"':
            inquote = True
            continue

        if ch == "`":
            bt = i
            break

    if bt >= 0:
        prefix = rest[:bt].strip()
        macro_body, used = read_backquoted_body(rest[bt:])
        tail = rest[bt + used:].lstrip()

        if tail.startswith(";"):
            tail = tail[1:].lstrip()

        if prefix:
            macro_body = prefix + " " + macro_body

        return macro_name, macro_body.strip(), tail.strip()

    macro_body, tail = split_at_semicolon_outside_quotes(rest)
    return macro_name, macro_body.strip(), tail.strip()

    
# Load file is also the effective main loop for the assembler
# def loadfile(filename, offset, CPU, LorgFlag,  LocalID, context: AssemblerContext):

def auto_bank_function_name(line):
    """Return a plain @FUNCTION name, excluding special FUNCTION(F) wrappers."""
    match = re.match(r"^@FUNCTION\s+([A-Za-z_][A-Za-z0-9_]*)\s*$", line.strip())
    return match.group(1) if match else None


def split_macro_function_open(line):
    """Split a macro-expanded leading plain @FUNCTION from its body."""
    match = re.match(
        r"^@FUNCTION\s+([A-Za-z_][A-Za-z0-9_]*)(?=\s|$)", line
    )
    if match is None or match.end() == len(line):
        return None
    return line[:match.end()], line[match.end():].strip()


def split_macro_function_close(line):
    """Split an unquoted trailing @ENDFUNCTION from a macro-expanded body."""
    in_double = in_single = in_backquote = escaped = False
    token = "@ENDFUNCTION"
    index = 0
    while index < len(line):
        char = line[index]
        if escaped:
            escaped = False
            index += 1
            continue
        if char == "\\":
            escaped = True
            index += 1
            continue
        if char == "`" and not in_double and not in_single:
            in_backquote = not in_backquote
            index += 1
            continue
        if not in_backquote and char == '"' and not in_single:
            in_double = not in_double
            index += 1
            continue
        if not in_backquote and char == "'" and not in_double:
            in_single = not in_single
            index += 1
            continue
        if (not in_double and not in_single and not in_backquote and
                line.startswith(token, index) and
                (index == 0 or line[index - 1].isspace()) and
                (index + len(token) == len(line) or
                 line[index + len(token)].isspace()) and
                not line[index + len(token):].strip()):
            if index:
                return line[:index].rstrip(), token
            return None
        index += 1
    return None


def clone_source_command(command):
    return SourceCommand(
        text=command.text,
        filename=command.filename,
        resolved_filename=command.resolved_filename,
        line_num=command.line_num,
        address=command.address,
        origin=command.origin,
        segments=command.segments,
        tape_index=command.tape_index,
    )


def auto_bank_context_snapshot(context):
    """Copy rollback state without duplicating the immutable command tape.

    The tape is deliberately append-only and is retained across a rollback so
    a label can continue to have distinct meanings at its individual tape
    positions.  Including it in every function checkpoint made assembly grow
    quadratically with library size.
    """
    return {
        key: copy.deepcopy(value)
        for key, value in context.__dict__.items()
        if key not in {"CommandTape", "CommandPosition", "AutoBankCapture",
                       "PreviousCodeLabelBanks", "JumpBankReferences"}
    }


def restore_auto_bank_checkpoint(transaction, CPU, context):
    """Restore a failed tentative function without flattening label history."""
    global FileLineData, LocVarHist, UniqueID, ActiveLabelHistoryUndoLog

    tape = context.CommandTape
    position = context.CommandPosition
    previous_code_banks = context.PreviousCodeLabelBanks
    jump_references = context.JumpBankReferences
    del jump_references[transaction["jump_reference_start"]:]
    # The function's transaction snapshot was taken at its opening command,
    # but the outer source reader has advanced through the complete function
    # before a failed tentative placement is rolled back.  Its physical line
    # counter is not assembly state and must not jump back to the function
    # header, or all following source locations are shifted in the debugger.
    outer_file_line_num = context.FileLineNum
    outer_active_file = context.ActiveFile
    outer_active_resolved_file = context.ActiveResolvedFile
    context.__dict__.clear()
    context.__dict__.update(copy.deepcopy(transaction["context_state"]))
    context.CommandTape = tape
    context.CommandPosition = position
    context.AutoBankCapture = None
    context.PreviousCodeLabelBanks = previous_code_banks
    context.JumpBankReferences = jump_references
    context.FileLineNum = outer_file_line_num
    context.ActiveFile = outer_active_file
    context.ActiveResolvedFile = outer_active_resolved_file
    label_history_log = transaction.get("label_history_log")
    if label_history_log is not None:
        label_history_log.rollback()
    ActiveLabelHistoryUndoLog = None
    # The first placement may have emitted source-address mappings before it
    # overflowed.  They describe discarded bytes, so do not leave them in the
    # debugger after replaying the function in its final bank.
    preserved_addresses = transaction["file_line_addresses"]
    FileLineData.address_map = {
        address: source
        for address, source in FileLineData.address_map.items()
        if address in preserved_addresses
    }
    FileLineData.sorted_addresses = sorted(FileLineData.address_map)
    FileLineData.file_data = {}
    for address, (filename, line_number) in FileLineData.address_map.items():
        FileLineData.file_data.setdefault(filename, {}).setdefault(
            line_number, []
        ).append(address)
    UniqueID = transaction["unique_id"]
    start = transaction["memory_start"]
    CPU.memspace[start:start + len(transaction["memory"])] = transaction["memory"]


def assemble_auto_bank_function(transaction, CPU, context):
    """Tentatively assemble one captured function, relocating it on overflow."""
    global UniqueID, ActiveLabelHistoryUndoLog

    def assemble_in(bank, offset):
        old_capture = context.AutoBankCaptureEnabled
        old_active = context.AutoBankActiveFunction
        context.AutoBankCaptureEnabled = False
        context.AutoBankActiveFunction = {
            "name": transaction["name"],
            "bank": bank,
            "data_bank": context.DataSegment,
            "address": (bank << 16) | offset,
        }
        context.CodeSegment = bank
        context.MacroData["CURRENT_CODE_BANK"] = str(bank)
        context.MacroPCount["CURRENT_CODE_BANK"] = 0
        context.CodeSegments.add(bank)
        context.address = (bank << 16) | offset
        context.CodeAddresses[bank] = offset
        context.AutoBankOverflow = False
        context.AutoBankHighOffset = offset
        with tempfile.NamedTemporaryFile(
                mode="w", suffix=".asm", prefix="cpu24-autobank-", delete=False) as source:
            source.write("\n".join(command.text for command in transaction["commands"]))
            source.write("\n")
            source_name = source.name
        try:
            # The temporary file makes relocation replay simple, but it must
            # not become the debugger's source.  Its physical lines are one
            # for one with the captured commands, so restore their original
            # provenance as they are read below.
            loadfile(source_name, context.address, CPU, context.LORGFLAG,
                     context.LocalID, context,
                     source_line_map=transaction["commands"])
        finally:
            if context.KeepDynamicLibraries:
                print(f"Keeping auto-bank assembly: {source_name}")
            else:
                os.unlink(source_name)
            context.AutoBankCaptureEnabled = old_capture
            context.AutoBankActiveFunction = old_active
        context.AutoBankHighOffset = max(
            context.AutoBankHighOffset,
            context.address - (bank << 16),
        )
        context.CodeAddresses[bank] = context.address & 0xffff
        return context.AutoBankHighOffset - offset

    start_bank = transaction["bank"]
    start_offset = transaction["offset"]
    usable_end = 0x10000 - context.AutoBankVeneerBytes
    label_history_log = LabelHistoryUndoLog()
    transaction["label_history_log"] = label_history_log
    ActiveLabelHistoryUndoLog = label_history_log
    try:
        size = assemble_in(start_bank, start_offset)
    except BaseException:
        ActiveLabelHistoryUndoLog = None
        raise
    if (context.AutoBankOverflow or
            start_offset + size > usable_end):
        restore_auto_bank_checkpoint(transaction, CPU, context)
        next_bank = max(context.HighBank + 1, start_bank + 1)
        while next_bank <= 0xff and (
                next_bank in context.DataSegments or
                next_bank in context.CodeSegments or
                next_bank in context.ReservedBanks or
                context.TouchedBanks[next_bank]):
            next_bank += 1
        if next_bank > 0xff:
            CPU.raiseerror("Automatic code banking exhausted all CS banks")
        context.note_bank(next_bank)
        size = assemble_in(next_bank, 0)
        if context.AutoBankOverflow or size > usable_end:
            CPU.raiseerror(
                f"Function {transaction['name']} is {size} bytes and cannot fit "
                f"in one auto-bank code segment"
            )
        start_bank = next_bank
        start_offset = 0
    else:
        # The tentative placement fit. Its label changes are now permanent.
        ActiveLabelHistoryUndoLog = None

    function_name = transaction["name"]
    function_symbol = IsLocalVar(function_name, context)
    symbol_bank = context.CodeLabelBanks.get(function_symbol)
    symbol_offset = context.FileLabels.get(
        function_symbol, context.GlobeLabels.get(function_name)
    )
    previous_function = context.AutoBankFunctions.get(function_name)

    # A conditionally omitted/empty duplicate definition can be captured in a
    # later bank without emitting its label or body. Do not let that empty
    # placement replace the real function's bank metadata.
    if (size == 0 and previous_function is not None and
            previous_function.get("size", 0) > 0 and
            symbol_bank == previous_function.get("bank")):
        function_info = previous_function
    else:
        function_info = {
            "bank": start_bank,
            "data_bank": context.DataSegment,
            "offset": start_offset,
            "size": size,
            "tape_start": transaction["tape_start"],
            "tape_end": transaction["tape_end"],
        }
        # The emitted label is authoritative. A stale/empty transaction must
        # never publish a different bank from the symbol calls will resolve.
        if symbol_bank is not None and symbol_bank != start_bank:
            function_info["bank"] = symbol_bank
            if symbol_offset is not None:
                function_info["offset"] = Str2Word(symbol_offset)

    context.AutoBankFunctions[function_name] = function_info
    context.AutoBankFunctionHistory.append(function_info)


def loadfile(filename, offset, CPU, LorgFlag, LocalID, context: AssemblerContext,
             source_line_map=None):
    """Scope assembler diagnostics, including debugger loads and includes."""
    with CPU.error_domain("ASSEMBLER"):
        return _loadfile_impl(filename, offset, CPU, LorgFlag, LocalID, context,
                              source_line_map=source_line_map)


def _loadfile_impl(filename, offset, CPU, LorgFlag, LocalID, context: AssemblerContext,
                   source_line_map=None):
    global FileLineData

    context.LoadDepth += 1

    old_lorgflag = context.LORGFLAG
    old_localid = context.LocalID

    context.LORGFLAG = LorgFlag
    context.LocalID = LocalID
    PreviousLineNumber = context.FileLineNum
    previous_source_file = getattr(context, "CurrentSourceFile", "")
    previous_source_line = getattr(context, "CurrentSourceLine", 0)
    context.FileLineNum = 0

    try:
        context.address = offset        
        cmdq = deque()

        wfilename = fileonpath(filename)  # uses CPUPATH env to find matches if not cwd

        with open(wfilename, "r") as infile:
            while True:
                # If no pending command, read more physical source.
                if not cmdq:
                    cmds = read_next_source_command(infile, filename, wfilename, context, CPU)
                    if not cmds :
                        break
                    if isinstance(cmds, list):
                        loaded_commands = cmds
                    else:
                        loaded_commands = [cmds]

                    # Auto-bank replay writes captured logical commands to a
                    # temporary file.  Keep its line layout as an internal
                    # transport detail: emitted addresses and debugger source
                    # navigation must continue to name the original file and
                    # line, including macro expansions derived from it.
                    if source_line_map is not None:
                        remapped_commands = []
                        for loaded in loaded_commands:
                            source_index = loaded.line_num - 1
                            if (loaded.origin == "file" and
                                    0 <= source_index < len(source_line_map)):
                                original = source_line_map[source_index]
                                loaded = SourceCommand(
                                    text=loaded.text,
                                    filename=original.filename,
                                    resolved_filename=original.resolved_filename,
                                    line_num=original.line_num,
                                    address=loaded.address,
                                    origin=loaded.origin,
                                )
                            remapped_commands.append(loaded)
                        loaded_commands = remapped_commands
                    cmdq.extend(loaded_commands)
                cmd = cmdq.popleft()
                context.record_command(cmd)
                line = removecomments(cmd.text).strip()
                if not line:
                    continue                

                # A plain @FUNCTION block is assembled as one transaction.
                # Store raw commands so macro expansion and reused labels are
                # replayed in their original order if the function is moved.
                capture = context.AutoBankCapture
                if capture is not None and cmd.origin == "macro":
                    split = split_macro_function_close(line)
                    if split is not None:
                        body, closing = split
                        enqueue_front(cmdq, cmd, closing, context, origin="macro")
                        line = body
                        cmd.text = body
                if capture is not None:
                    capture["commands"].append(clone_source_command(cmd))
                    if line == "@ENDFUNCTION":
                        capture["tape_end"] = context.CommandPosition
                        context.AutoBankCapture = None
                        assemble_auto_bank_function(capture, CPU, context)
                    continue
                if (
                    context.AutoBank
                    and context.AutoBankCaptureEnabled
                    and cmd.origin == "macro"
                ):
                    split = split_macro_function_open(line)
                    if split is not None:
                        header, remainder = split
                        enqueue_front(cmdq, cmd, remainder, context, origin="macro")
                        line = header
                        cmd.text = header
                function_name = auto_bank_function_name(line)
                if (context.AutoBank and context.AutoBankCaptureEnabled and
                        function_name is not None):
                    bank = context.CodeSegment
                    memory_start = bank << 16
                    context.AutoBankCapture = {
                        "name": function_name,
                        "bank": bank,
                        "offset": context.address & 0xffff,
                        "tape_start": context.CommandPosition,
                        "jump_reference_start": len(context.JumpBankReferences),
                        "commands": [clone_source_command(cmd)],
                        "context_state": auto_bank_context_snapshot(context),
                        "file_line_addresses": set(FileLineData.address_map),
                        "unique_id": UniqueID,
                        "memory_start": memory_start,
                        "memory": CPU.memspace[memory_start:memory_start + 0x20000].copy(),
                    }
                    continue

                context.ActiveFile = cmd.filename
                context.ActiveResolvedFile = cmd.resolved_filename
                # Macro expansion and conditional handling can fail before
                # execute_assembler_command installs its source location.
                # Keep the command's immutable tape location available to
                # diagnostics instead of relying on the reader's advanced
                # physical-line cursor.
                context.CurrentSourceFile = cmd.filename
                context.CurrentSourceLine = cmd.line_num

                key, size = nextwordplus(line)
                if not key:
                    continue
                
                dprint(DBG_ASM,
                       f"[CMD] exec={context.is_executing()} "
                       f"depth={len(context.MacroBlockStack)} "
                       f"addr={context.address:04x} "
                       f"line={context.ActiveFile}:{context.FileLineNum} "
                       f"cmd={line!r}"
                       )

                # 1. Skipped conditional body.
                # Still parse only control structure commands so nesting stays balanced.
                if not context.is_executing():
                    if key.startswith("@"):
                        expanded = expand_macro_invocation(cmd, context, CPU, scan_mode=True)
                        enqueue_front(cmdq, cmd, expanded, context, origin="macro-scan")
                        continue

                    rest = handle_skipped_command(line, key, size, context, CPU)
                    enqueue_front(cmdq, cmd, rest, context)
                    continue
                # 2. Conditional close.
                if key == "ENDBLOCK":
                    context.pop_block()
                    enqueue_front(cmdq, cmd, line[size:].strip(), context)
                    continue

                # 3. Conditional open.
                if key in MACRO_CONDITIONAL:
                    result, consumed = context.evaluate_condition(key, line, cmd.filename, CPU)
                    context.push_block(executing=result, block_type=key)
                    enqueue_front(cmdq, cmd, line[consumed:].strip(), context)
                    continue
                # 4. M Declarations:
                if key == "M":
                    macro_name, macro_body, rest = parse_macro_definition_command(
                        line, key, size, cmdq
                    )
                    context.define_macro(
                        macro_name,
                        macro_body,
                        cmd.filename,
                        cmd.resolved_filename,
                        cmd.line_num,
                    )

                    enqueue_front(cmdq, cmd, rest, context)
                    continue
                line = substitute_macro_stack_opts(line, cmd.filename, context, CPU)
                line = line.strip()
                if not line:
                    continue
                cmd.text = line

                key, size = nextwordplus(line)
                if not key:
                    continue


                # 5. Macro invocation.
                if key.startswith("@"):
                    expanded = expand_macro_invocation(cmd, context, CPU)
                    dprint(DBG_MACRO, f"[AT EXPAND] {line!r} -> {expanded!r}")
                    enqueue_front(cmdq, cmd, expanded, context, origin="macro")
                    continue

                # 6. Everything else is an assembler/meta command:
                # M, MF, =, :, P, I, L, raw opcode/data, etc.
                context.CurrentSourceFile = cmd.filename
                context.CurrentSourceLine = cmd.line_num
                try:
                    rest = execute_assembler_command(cmd, CPU, context)
                finally:
                    context.CurrentSourceFile = ""
                    context.CurrentSourceLine = 0
#                tail = execute_assembler_command(cmd, CPU, context)
                enqueue_front(cmdq, cmd, rest, context)
                continue
                        
    finally:
        context.LoadDepth -= 1
        context.LORGFLAG = old_lorgflag
        context.LocalID = old_localid
        context.CurrentSourceFile = previous_source_file
        context.CurrentSourceLine = previous_source_line
    if context.LoadDepth == 0:
        resolve_all_forward_references(context, CPU)
        
    context.FileLineNum=PreviousLineNumber
    
    return context.address

def longest_prefix_match(s,d):
    for key in sorted(d.keys(), key=len, reverse=True):
        if s.startswith(key):
            return key
    return None

def consumed_one_source_command(line, context, CPU=None):
    i = skip_ws(line, 0)
    if i >= len(line):
        return i

    key, kused = nextwordplus(line[i:])
    if not key:
        return i

    # @macro
    if key.startswith("@"):
        macro_name = key[1:]
        if macro_name not in context.MacroPCount:
            if CPU:
                CPU.raiseerror(f"Unknown macro @{macro_name}")
            return i + kused

        used = i + kused
        for _ in range(context.MacroPCount[macro_name]):
            used = skip_ws(line, used)
            arg, n = next_macro_arg(line[used:])
            if not arg:
                if CPU:
                    CPU.raiseerror(f"Missing argument for @{macro_name}")
                return used
            used += n
        return used

    # built-in
    match = longest_prefix_match(line[i:], COMMAND_SPEC)
    if match is None:
        return i + kused

    spec = COMMAND_SPEC[match]
    used = i + len(match)
    arg_kinds = list(spec.get("arg_kind", []))

    if spec.get("arity", 0) < 0:
        attached = line[used:]
        if attached and not attached[0].isspace():
            _, au = nextword(attached)
            used += au
            arg_kinds = arg_kinds[1:]

    for kind in arg_kinds:
        used = skip_ws(line, used)

        if kind == "equation":
            arg, n = nextwordequation(line[used:])
        else:
            arg, n = nextwordplus(line[used:])

        if not arg:
            if CPU:
                CPU.raiseerror(f"Missing {kind} argument after {match}")
            return used

        used += n

    return used

def split_source_commands(text, filename, resolved_filename, line_num, address, origin="file"):
    """
    Split expanded source text into SourceCommand objects.

    Semicolon is a command separator only when not inside:
      - double quotes: "..."
      - single quotes: '...'
      - backquote macro-protection: `...`

    Backquotes are preserved here. They are macro-expansion syntax, not
    source-command separators.
    """
    out = []
    buf = []

    in_double = False
    in_single = False
    in_backquote = False
    escape = False

    text = text.replace("ENDMACENDMAC", " ; ")

    def flush():
        s = "".join(buf).strip()
        buf.clear()
        if s:
            out.append(SourceCommand(
                text=s,
                filename=filename,
                resolved_filename=resolved_filename,
                line_num=line_num,
                address=address,
                origin=origin,
            ))

    for ch in text:
        if escape:
            buf.append(ch)
            escape = False
            continue

        if ch == "\\":
            buf.append(ch)
            escape = True
            continue

        if ch == "`" and not in_single and not in_double:
            buf.append(ch)
            in_backquote = not in_backquote
            continue

        if not in_backquote:
            if ch == '"' and not in_single:
                buf.append(ch)
                in_double = not in_double
                continue

            if ch == "'" and not in_double:
                buf.append(ch)
                in_single = not in_single
                continue

        if ch == ";" and not in_double and not in_single and not in_backquote:
            flush()
            continue

        buf.append(ch)

    flush()
    return out

def set_code_address(raw_offset, context):
    """Set a code location, retaining auto-bank layout overflow information."""
    raw_offset = int(raw_offset)

    if context.AutoBankActiveFunction is not None:
        context.AutoBankHighOffset = max(
            context.AutoBankHighOffset, raw_offset
        )
        if raw_offset < 0 or raw_offset > 0xffff:
            context.AutoBankOverflow = True

    # Keep the historical 16-bit directive behavior outside an automatically
    # relocated function.
    offset = Str2Word(raw_offset)
    context.address = (context.CodeSegment << 16) | offset
    context.CodeAddresses[context.CodeSegment] = offset
    return offset


def execute_assembler_command(cmd, CPU, context):
    
    line = cmd.text.strip()
    filename = cmd.filename

    if not line:
        return

    context.ActiveFile = cmd.filename
    context.ActiveResolvedFile = cmd.resolved_filename

    key, size = nextwordplus(line)
    rest = line[size:].lstrip()
    IsOneChar = len(key) == 1

    if (CPU_PROFILE != "cpu24" and
            key.upper() in CPU24_ASSEMBLER_COMMANDS):
        CPU.raiseerror(f"{key} is only available in CPU24 mode")

    if key[0] == "^":
        if len(key) > 1 and  key[1] >= "0" and key[1] <= "4":
            context.Debug=int(key[1])
            dprint(DBG_ASM,f"[DEBUG LEVEL] {context.Debug}")                    
            return rest
        CPU.raiseerror(f"Invalid debug directive {key!r}")

    if key.startswith("::"):
        if len(key) > 2:
            rest = key[2:] + (" " + rest if rest else "")
        return handle_data_label(rest, filename, context, CPU)

    if key[0] == ":":
        # Supports both ":FOO" and ": FOO"
        if len(key) > 1:
            DestKey = key[1:]
            used = 0
        else:
            DestKey, used = nextword(rest)
            if not DestKey:
                CPU.raiseerror(
                    f"Missing label name after ':' {filename}:{cmd.line_num}"
                )

        SrcPhysical = context.address
        SrcVal = SrcPhysical & 0xffff

        dprint(
            DBG_INTERNAL,
            f"[LABEL] {DestKey} address={context.address:04x} "
            f"file={context.ActiveFile}"
        )

        newitem = IsLocalVar(DestKey, context)

        auto_label = f"F.{filename}:{context.FileLineNum}"
        context.FileLabels.pop(auto_label, None)

        context.FileLabels[newitem] = SrcVal
        context.CodeLabelBanks[newitem] = context.CodeSegment
        if context.RelocatableOutput:
            context.RelocatableSymbols[newitem] = context.CodeSegment
        context.DefinedSymbols.add(newitem)

        if DestKey in context.GlobalDeclarations:
            context.GlobeLabels[DestKey] = SrcVal
            context.CodeLabelBanks[DestKey] = context.CodeSegment
            context.DefinedSymbols.add(DestKey)
            dprint(DBG_ASM, f"[LABEL] {DestKey} = {SrcVal:04x}")

        UpdateVarHistory(newitem, SrcVal, SrcPhysical)

        dprint(
            DBG_ASM,
            f"DEF ':' {DestKey} -> {newitem} = {SrcVal:#04x} "
            f"{context.ActiveFile}:{context.FileLineNum}"
        )

        return rest[used:].lstrip()
    
    elif key[0] == "=":
        if len(key) > 1:
            DestKey = key[1:]
            expr = rest
            dest_used = 0
        else:
            DestKey, dest_used = nextword(rest)
            expr = rest[dest_used:].lstrip()

        if not DestKey:
            CPU.raiseerror(
                f"Missing destination in '=' directive {filename}:{context.FileLineNum}"
            )

        if not expr:
            CPU.raiseerror(
                f"Missing expression in '=' directive for {DestKey} "
                f"{filename}:{context.FileLineNum}"
            )

        dprint(DBG_INTERNAL, f"[= EVAL IN] DestKey={DestKey!r} expr={expr!r}")

        expanded_expr = expand_macro_pipeline(expr, filename, context, CPU)

        value, expr_used = FirstPassVal(
            expanded_expr,
            context,
            filename=filename,
            allow_braces=True
        )

        newitem = IsLocalVar(DestKey, context)
        context.FileLabels[newitem] = value
        if context.RelocatableOutput:
            terms = relocation_terms(expanded_expr[:expr_used], context)
            bank = relocation_target_bank(terms, CPU)
            if bank is None:
                context.RelocatableSymbols.pop(newitem, None)
            else:
                context.RelocatableSymbols[newitem] = bank
        context.DefinedSymbols.add(newitem)
        UpdateVarHistory(newitem, value, context.address)

        dprint(
            DBG_ASM,
            f"DEF '=' {DestKey} -> {newitem} @ {value} "
            f"{context.ActiveFile}:{context.FileLineNum}"
        )

        trailing = expanded_expr[expr_used:].strip()
        return trailing
    elif (key == ".") and context.Entry == 0:
        if not rest:
            CPU.raiseerror(f"Missing address for {key} {filename}:{context.FileLineNum}")

        value, used = FirstPassVal(
            rest,
            context,
            filename=filename,
            allow_braces=True,
            preserve_width=True,
        )

        trailing = rest[used:].lstrip()
        if trailing:
            CPU.raiseerror(
                f"Unexpected trailing text after {key}: {trailing!r} "
                f"{filename}:{context.FileLineNum}"
            )

        offset = set_code_address(value, context)
        context.LegacyEntry = offset
        context.LegacyEntryBank = context.CodeSegment
        return

    elif (key == ".") and context.Entry != 0:
        if not rest:
            CPU.raiseerror(f"Missing address for {key} {filename}:{context.FileLineNum}")

        value, used = FirstPassVal(
            rest,
            context,
            filename=filename,
            allow_braces=True,
            preserve_width=True,
        )

        trailing = rest[used:].lstrip()
        if trailing:
            CPU.raiseerror(
                f"Unexpected trailing text after {key}: {trailing!r} "
                f"{filename}:{context.FileLineNum}"
            )

        set_code_address(value, context)
        return
    
    elif key.upper() == ".ORG":
        if not rest:
            CPU.raiseerror(f"Missing address for {key} {filename}:{context.FileLineNum}")

        value, used = FirstPassVal(
            rest,
            context,
            filename=filename,
            allow_braces=True,
            preserve_width=True,
        )

        trailing = rest[used:].lstrip()

        offset = set_code_address(value, context)
        context.LegacyEntry = offset
        context.LegacyEntryBank = context.CodeSegment
        return trailing
    elif key.upper() == ".CODE":
        if not rest:
            CPU.raiseerror(f"Missing bank for .CODE {filename}:{context.FileLineNum}")
        value, used = FirstPassVal(
            rest, context, filename=filename, allow_braces=True
        )
        trailing = rest[used:].lstrip()
        if trailing:
            CPU.raiseerror(
                f"Unexpected trailing text after .CODE: {trailing!r} "
                f"{filename}:{context.FileLineNum}"
            )
        value = Str2Word(value)
        if value > 0xff:
            CPU.raiseerror(
                f".CODE bank must be 0..255, got {value} "
                f"{filename}:{context.FileLineNum}"
            )
        context.CodeAddresses[context.CodeSegment] = context.address & 0xffff
        context.CodeSegment = value
        context.MacroData["CURRENT_CODE_BANK"] = str(value)
        context.MacroPCount["CURRENT_CODE_BANK"] = 0
        context.CodeSegments.add(value)
        context.note_bank(value)
        offset = context.CodeAddresses.get(value, 0)
        context.address = (value << 16) | offset
        return ""

    elif key.upper() == ".ENTRY":
        if not rest:
            CPU.raiseerror(f"Missing target for .ENTRY {filename}:{context.FileLineNum}")
        target, used = nextwordequation(rest)
        trailing = rest[used:].lstrip()
        if trailing:
            CPU.raiseerror(
                f"Unexpected trailing text after .ENTRY: {trailing!r} "
                f"{filename}:{context.FileLineNum}"
            )
        expanded = expand_brace_refs(
            target, filename, context, CPU, preserve_unresolved=False
        )
        value = DecodeStr(expanded, context.address, CPU, True, context)
        if not isinstance(value, int):
            CPU.raiseerror(f".ENTRY target must resolve on first pass: {target}")
        symbol = IsLocalVar(target, context)
        context.Entry = Str2Word(value)
        context.EntryBank = context.CodeLabelBanks.get(
            symbol, context.CodeLabelBanks.get(target, context.CodeSegment)
        )
        context.EntryExplicit = True
        dprint(
            DBG_RUN,
            f"Entry selected: {context.EntryBank:02x}:{context.Entry:04x} "
            f"from {target} at {filename}:{context.FileLineNum}",
        )
        return ""

    elif key.upper() == ".DATA":
        if not rest:
            CPU.raiseerror(f"Missing address for .DATA {filename}:{context.FileLineNum}")

        value, used = FirstPassVal(
            rest,
            context,
            filename=filename,
            allow_braces=True,
        )

        rest2 = rest[used:].lstrip()
        if rest2:
            CPU.raiseerror(
                f"Unexpected trailing text after .DATA: {rest2!r} "
                f"{filename}:{context.FileLineNum}"
            )

        value = Str2Word(value)
        if value > 0xff:
            CPU.raiseerror(
                f".DATA bank must be 0..255, got {value} "
                f"{filename}:{context.FileLineNum}"
            )
        context.DataSegment = value
        context.MacroData["CURRENT_DATA_BANK"] = str(value)
        context.MacroPCount["CURRENT_DATA_BANK"] = 0
        context.DataSegments.add(value)
        context.note_bank(value)
        context.InitialDS = value
        context.dataaddress = value << 16
        return ""
    elif key.upper() == ".DATACOPY":
        if not rest:
            CPU.raiseerror(f"Missing bank for .DATACOPY {filename}:{context.FileLineNum}")
        value, used = FirstPassVal(
            rest,
            context,
            filename=filename,
            allow_braces=True,
        )
        trailing = rest[used:].lstrip()
        if trailing:
            CPU.raiseerror(
                f"Unexpected trailing text after .DATACOPY: {trailing!r} "
                f"{filename}:{context.FileLineNum}"
            )
        value = Str2Word(value)
        if value == 0 or value > 0xff:
            CPU.raiseerror(
                f".DATACOPY bank must be 1..255, got {value} "
                f"{filename}:{context.FileLineNum}"
            )
        context.DataCopyBank = value
        context.InitialDS = value
        context.note_bank(value)
        return ""
    elif key.upper() == ".AUTO_BANK":
        mode, used = nextword(rest)
        if mode.upper() not in {"ON", "OFF"}:
            CPU.raiseerror(
                f".AUTO_BANK requires ON or OFF, got {mode!r} "
                f"{filename}:{context.FileLineNum}"
            )
        trailing = rest[used:].lstrip()
        if trailing:
            CPU.raiseerror(
                f"Unexpected trailing text after .AUTO_BANK: {trailing!r} "
                f"{filename}:{context.FileLineNum}"
            )
        context.AutoBank = mode.upper() == "ON"
        return ""
    elif key == "AUTOBANK_FUNCTION_BEGIN":
        name, used = nextword(rest)
        if not name:
            CPU.raiseerror(f"AUTOBANK_FUNCTION_BEGIN missing name {filename}:{context.FileLineNum}")
        if context.AutoBankActiveFunction is not None:
            CPU.raiseerror(
                f"Nested auto-bank function {name!r} inside "
                f"{context.AutoBankActiveFunction['name']!r}"
            )
        context.AutoBankActiveFunction = {
            "name": name,
            "tape_start": context.CommandPosition,
            "bank": context.CodeSegment,
            "data_bank": context.DataSegment,
            "address": context.address,
        }
        return rest[used:].lstrip()
    elif key == "AUTOBANK_FUNCTION_END":
        expanded_rest = expand_brace_refs(
            rest, filename, context, CPU, preserve_unresolved=False
        )
        name, used = nextword(expanded_rest)
        active = context.AutoBankActiveFunction
        # FUNCTION's deferred macro body can reach us with the symbolic
        # __FUNC_LAST token still intact.  The active transaction is the
        # authoritative name in that case.
        if active is None or (name != "__FUNC_LAST" and active["name"] != name):
            CPU.raiseerror(
                f"AUTOBANK_FUNCTION_END {name!r} does not match active function"
            )
        active["tape_end"] = context.CommandPosition
        active["end_address"] = context.address
        active["size"] = context.address - active["address"]
        context.AutoBankFunctions.setdefault(name, []).append(active)
        context.AutoBankFunctionHistory.append(active)
        context.AutoBankActiveFunction = None
        return expanded_rest[used:].lstrip()
    elif key == "JMP_TARGET_BANK":
        target, used = nextwordplus(rest)
        if not target:
            CPU.raiseerror(f"JMP_TARGET_BANK missing target {filename}:{cmd.line_num}")
        target = expand_brace_refs(target, filename, context, CPU)
        _, name, _ = parse_expression(target)
        source_bank = context.CodeSegment
        target_bank = source_bank
        # Numeric offsets and numeric macro operands are relative to CS.
        # Only symbols with a code label can require a different bank.
        if name and name not in context.MacroData:
            symbol = IsLocalVar(name, context)
            current = context.CodeLabelBanks
            previous = context.PreviousCodeLabelBanks
            target_bank = current.get(name, current.get(
                symbol, previous.get(name, previous.get(symbol, source_bank))
            ))
            context.JumpBankReferences.append((name, symbol, source_bank, target_bank))
        context.MacroData["JMP_TARGET_CODE_BANK"] = str(target_bank)
        context.MacroPCount["JMP_TARGET_CODE_BANK"] = 0
        return rest[used:].lstrip()

    elif key == "AUTOBANK_CALL":
        target, used = nextword(rest)
        if not target:
            CPU.raiseerror(f"AUTOBANK_CALL missing target {filename}:{context.FileLineNum}")
        return_label = create_new_unique()
        if context.FarCodeMode:
            target_symbol = IsLocalVar(target, context)
            # SGET SegCS; PUSH return; PUSH bank; PUSH target; FJMPS.
            # The bank operand is patched after automatic function placement.
            bank_operand = int(context.address) + 7
            context.FarCodeRelocations.append({
                "target": target,
                "target_symbol": target_symbol,
                "bank_operand": bank_operand,
                "source_file": context.ActiveFile,
                "source_line": context.FileLineNum,
            })
            return (
                f"@SGET SegCS ; @PUSH ${return_label} ; @PUSH 0 ; "
                f"@PUSH {target} ; @FJMPS ; :{return_label} " +
                rest[used:].lstrip()
            )
        # Calls in startup/ordinary code can target a function that is later
        # relocated into another CS bank just as calls inside a captured
        # function can.  Record every automatic-banking call; final veneer
        # generation retargets same-bank calls directly, so this does not
        # consume tail space for ordinary local calls.
        if not context.AutoBank:
            return (f"@PUSH ${return_label} ; $$JMP {target} ; "
                    f":{return_label} " + rest[used:].lstrip())

        target_symbol = IsLocalVar(target, context)
        safe_target = re.sub(r"[^A-Za-z0-9_]", "_", target_symbol)
        veneer = f"__AB_V_{context.CodeSegment}_{safe_target}"
        context.AutoBankCallRelocations.append({
            "source_bank": context.CodeSegment,
            "source_data_bank": (context.AutoBankActiveFunction or {}).get(
                "data_bank", context.DataSegment
            ),
            "target": target,
            "target_symbol": target_symbol,
            "veneer": veneer,
            "function": (context.AutoBankActiveFunction or {}).get("name"),
            "tape": context.CommandPosition,
            "source_file": (getattr(context, "CurrentSourceFile", "") or
                            context.ActiveFile),
            "source_resolved_file": context.ActiveResolvedFile,
            "source_line": (getattr(context, "CurrentSourceLine", 0) or
                            context.FileLineNum),
        })
        return (f"@PUSH ${return_label} ; $$JMP {veneer} ; "
                f":{return_label} " + rest[used:].lstrip())
    elif key == "D":
        origfilename, used = nextword(rest)
        if not origfilename:
            CPU.raiseerror(f"Missing filename for D directive {filename}:{context.FileLineNum}")

        newfilename = None

        hold_file = context.ActiveFile
        hold_resolved = context.ActiveResolvedFile
        hold_line = context.FileLineNum

        try:
            newfilename = FilterLibrary(origfilename, context)
        
            # The temporary filename changes when jump layout is replayed.
            local_source = origfilename if CPU_PROFILE == "cpu24" else newfilename
            new_local_id = f"{context.UniqueLineNum}:{local_source}"

            context.highaddress = context.address = loadfile(
                newfilename,
                context.address,
                CPU,
                LOCALFLAG,
                new_local_id,
                context,
            )
        finally:
            if newfilename:
                FilterLibraryCleanUp(newfilename, context)
        
            context.ActiveFile = hold_file
            context.ActiveResolvedFile = hold_resolved
            context.FileLineNum = hold_line
        
        return rest[used:].lstrip()

        

    elif key == "L":
        newfilename, used = nextword(rest)
        if not newfilename:
            CPU.raiseerror(f"Missing filename for L directive {filename}:{context.FileLineNum}")

        hold_file = context.ActiveFile
        hold_resolved = context.ActiveResolvedFile
        hold_line = context.FileLineNum
        new_local_id = f"{context.UniqueLineNum}:{newfilename}"

        context.highaddress = context.address = loadfile(
            newfilename,
            context.address,
            CPU,
            LOCALFLAG,
            new_local_id,
            context,
        )

        context.ActiveFile = hold_file
        context.ActiveResolvedFile = hold_resolved
        return rest[used:].lstrip()

    elif key == "I":
        # Include a file in the current/global label context.
        newfilename, used = nextword(rest)
        if not newfilename:
            CPU.raiseerror(
                f"Missing filename for I directive "
                f"{cmd.filename}:{cmd.line_num}"
            )

        hold_file = context.ActiveFile
        hold_resolved_file = context.ActiveResolvedFile
        save_lorgflag = context.LORGFLAG
        save_localid = context.LocalID
        
        context.highaddress = context.address = loadfile(
            newfilename,
            context.address,
            CPU,
            GLOBALFLAG,
            context.LocalID,
            context,
        )

        context.LORGFLAG = save_lorgflag
        context.LocalID = save_localid
        context.ActiveFile = hold_file
        context.ActiveResolvedFile = hold_resolved_file
        return rest[used:].lstrip()

    elif key == "P":        
        # Assembly-time debug print.
        body, tail = split_at_semicolon_outside_quotes(rest)

        body = expand_macro_pipeline(body, filename, context, CPU)

        before_brace = body
        nline = expand_brace_refs(
            body,
            filename,
            context,
            CPU,
            preserve_unresolved=True,
        )

        dprint(DBG_MACRO, f"[P BRACE] {before_brace} -> {nline}")
        if not context.QuietAssemblyOutput:
            safeprint(nline.strip())

        return tail
    elif key == "MA":
        # Append one token to an existing macro.
        macro_name, nsize = nextword(rest)
        if not macro_name:
            CPU.raiseerror("MA missing macro name")

        tail = rest[nsize:].lstrip()
        value, vsize = nextword(tail)
        if not value:
            CPU.raiseerror(f"MA {macro_name} missing value")

        oldval = context.MacroData.get(macro_name, "")
        newval = (oldval + " " + value).strip()

        context.MacroData[macro_name] = newval
        context.MacroPCount[macro_name] = 0
        return tail[vsize:].lstrip()

    elif key == "MF":
        macro_name, nsize = nextword(rest)
        if not macro_name:
            CPU.raiseerror("MF missing macro name")

        tail = rest[nsize:].lstrip()
        value_text, vsize = nextwordplus(tail)
        if value_text == "%EVAL":
            expr_tail = tail[vsize:].lstrip()
            expr, esize = nextwordplus(expr_tail)
            if not expr:
                CPU.raiseerror(f"MF {macro_name} missing %EVAL expression")
            value_text = "%EVAL" + expr
            rest_after= expr_tail[esize:].lstrip()
        else:
            rest_after = tail[vsize:].lstrip()
        
        
        if not value_text:
            CPU.raiseerror(f"MF {macro_name} missing value")
        
        value = expand_macro_assignment_value(value_text, filename, context, CPU)
        if value == '""':
            CPU.raiseerror(f"MF {macro_name} missing value")

        if value == '""':
            context.MacroData.pop(macro_name, None)
            context.MacroPCount.pop(macro_name, None)
        else:
            context.define_macro(macro_name,
                             value,
                             context.ActiveFile,
                             context.ActiveResolvedFile,
                             context.FileLineNum)

        return rest_after

    elif key == "G":
        gkey, gsize = nextword(rest)
        if not gkey:
            CPU.raiseerror(
                f"Global declaration missing symbol "
                f"{context.ActiveFile}:{context.FileLineNum}"
            )

        if not hasattr(context, "GlobalDeclInfo"):
            context.GlobalDeclInfo = {}

        if gkey in context.GlobalDeclarations:
            first = context.GlobalDeclInfo.get(gkey, "<unknown>")
            dprint(
                DBG_ASM,
                f"WARNING: duplicate global declaration of {gkey} "
                f"(first at {first}, again at "
                f"{context.ActiveFile}:{context.FileLineNum})"
            )
        else:
            dprint(
                DBG_ASM,
                f"[GLOBAL] {gkey} declared at "
                f"{context.ActiveFile}:{context.FileLineNum}"
            )

        context.GlobalDeclarations.add(gkey)
        context.GlobalDeclInfo[gkey] = (
            context.ActiveFile,
            context.FileLineNum,
        )

        return rest[gsize:].lstrip()

    else:
        # Raw data / opcode / label expression.
        # DecodeStr consumes one already-split command token.
        context.CurrentLineBeingParsed = context.FileLineNum

        if context.address > context.highaddress:
            context.highaddress = context.address

        if not key:
            return rest.lstrip()

        if context.ExpectData > 0:
            prevval = context.dataaddress
            raw_key = key
            key = expand_brace_refs(
                key,
                filename,
                context,
                CPU,
                preserve_unresolved=True,
            )
            dprint(DBG_INTERNAL,f"[RAW BRACE] {raw_key!r} -> {key!r}")


            context.dataaddress = DecodeStr(
                key,
                context.dataaddress,
                CPU,
                False,
                context,
                source_expression=raw_key,
            )

            context.ExpectData -= context.dataaddress - prevval

            if context.ExpectData < 0:
                CPU.raiseerror(
                    f"Too much data supplied for reserved data block "
                    f"{context.ActiveFile}:{context.FileLineNum}"
                )

            if context.dataaddress > context.highaddress:
                context.highaddress = context.dataaddress
        else:
            raw_key = key
            key = expand_brace_refs(
                key,
                filename,
                context,
                CPU,
                preserve_unresolved=True,
                )
            dprint(DBG_INTERNAL,f"[RAW BRACE] {raw_key!r} -> {key!r}")
            address = context.address
            context.address = DecodeStr(
                key,
                context.address,
                CPU,
                False,
                context,
                source_expression=raw_key,
            )
            if context.RelocatableOutput and key in (
                    "$$JMP", "$$JMPZ", "$$JMPN", "$$JMPC", "$$JMPO"):
                context.RelocationNearBranches.add(address)
            if context.address > context.codehighaddress:
                context.codehighaddress = context.address
            if context.dataaddress > context.highaddress:
                context.highaddress = context.dataaddress

        return rest.lstrip()

def emit_auto_bank_veneers(context, CPU):
    """Emit one caller-bank veneer per recorded automatic function call."""
    if (not context.AutoBank or not context.AutoBankCallRelocations or
            context.AutoBankVeneersEmitted):
        return
    # Mark this before loading the generated source: a top-level generated
    # load also runs final resolution when it returns.
    context.AutoBankVeneersEmitted = True

    veneers = {}
    veneer_origins = {}
    for relocation in context.AutoBankCallRelocations:
        target = relocation["target"]
        target_symbol = relocation.get("target_symbol", target)
        target_info = context.AutoBankFunctions.get(target)
        # Resolve from the final emitted code label first. Function placement
        # metadata can have duplicate/empty definitions; it must not turn a
        # cross-bank call into a near jump in the caller's bank.
        target_bank = context.CodeLabelBanks.get(
            target_symbol, context.CodeLabelBanks.get(target)
        )
        if target_bank is None and target_info is not None:
            target_bank = target_info["bank"]

        if target_bank == relocation["source_bank"]:
            # The call site was initially assembled as a jump to a veneer so
            # a later function relocation could still change banks.  Once
            # placement is final, a same-bank call needs no veneer at all.
            for ref in context.FWORDLIST:
                if ref.symbol == relocation["veneer"]:
                    ref.symbol = target_symbol
            continue

        veneer_key = (relocation["source_bank"], target_symbol)
        veneers[veneer_key] = relocation["veneer"]
        veneer_origins.setdefault(veneer_key, relocation)

    # Keep generated instructions attributable to the original call site.
    # The source file is especially important when a C function has been
    # relocated: the generated veneer has no useful standalone source file.
    def veneer_source(relocation):
        return SourceCommand(
            text="",
            filename=relocation.get("source_file") or "<auto-bank veneer>",
            resolved_filename=(relocation.get("source_resolved_file") or
                               relocation.get("source_file") or
                               "<auto-bank veneer>"),
            line_num=relocation.get("source_line") or 1,
            address=0,
        )

    veneer_lines = {}
    far_entries = {}
    for (source_bank, target_symbol), veneer in sorted(veneers.items()):
        origin = veneer_origins[(source_bank, target_symbol)]
        source = veneer_source(origin)
        target = origin["target"]
        target_info = context.AutoBankFunctions.get(target)
        bank_lines = veneer_lines.setdefault(source_bank, [])
        bank_lines.append((f":{veneer}", source))
        key = re.sub(r"[^A-Za-z0-9_]", "_", target)
        target_bank = context.CodeLabelBanks.get(
            target_symbol, context.CodeLabelBanks.get(target)
        )
        if target_bank is None and target_info is not None:
            target_bank = target_info["bank"]
        if target_bank is None:
            # Some library-scoped forward references have no published code
            # bank at this point.  Retain the historical direct near jump for
            # those until their placement metadata can be published.
            bank_lines.append((f"$$JMP {target_symbol}", source))
            continue
        far_entry = f"__AB_ENTRY_{target_bank}_{key}"
        far_entries[(target_bank, target_symbol)] = far_entry
        # The caller already has its ordinary near return PC on the hardware
        # stack.  Add its CS and tail-jump to a target-bank far entry.  FENTER
        # there receives the standard [source CS, return PC] pair, runs the
        # unchanged near body, and FRET returns directly to this call site.
        bank_lines.extend((
            ("@SGET SegCS", source), ("@SWP", source),
            (f"@PUSH {target_bank}", source), (f"@PUSH {far_entry}", source),
            ("@FJMPS", source),
        ))

    return_sources = {}
    for (target_bank, target_symbol), far_entry in sorted(far_entries.items()):
        origin = next(
            origin for key, origin in veneer_origins.items()
            if key[1] == target_symbol
        )
        source = veneer_source(origin)
        near_return = f"__AB_ENTRY_RETURN_{target_bank}"
        return_sources.setdefault(target_bank, source)
        veneer_lines.setdefault(target_bank, []).extend((
            (f":{far_entry}", source), ("@FENTER", source),
            (f"@PUSH ${near_return}", source), (f"$$JMP {target_symbol}", source),
        ))

    # FRET uses the saved frame to select the caller. Its code is identical
    # for every callee in the bank, so they can all return through one copy.
    for target_bank, source in return_sources.items():
        near_return = f"__AB_ENTRY_RETURN_{target_bank}"
        veneer_lines[target_bank].extend((
            (f":{near_return}", source), ("@FRET", source),
        ))

    veneer_starts = {}
    for bank in veneer_lines:
        veneer_starts[bank] = max(
            context.SegmentHighWater[bank],
            context.CodeAddresses.get(bank, 0) & 0xffff,
        )
        if veneer_starts[bank] >= 0x10000:
            CPU.raiseerror(
                f"No room for automatic call code in CS bank {bank:02x}"
            )

    lines = []
    source_line_map = []
    for bank in sorted(veneer_lines):
        directive_source = veneer_lines[bank][0][1]
        lines.extend((
            f".CODE {bank}",
            f".ORG 0x{veneer_starts[bank]:04X}",
        ))
        source_line_map.extend((directive_source, directive_source))
        for line, source in veneer_lines[bank]:
            lines.append(line)
            source_line_map.append(source)

    old_capture = context.AutoBankCaptureEnabled
    old_active = context.AutoBankActiveFunction
    old_veneer_active = context.AutoBankVeneerActive
    old_segment = context.CodeSegment
    old_address = context.address
    old_legacy_entry = context.LegacyEntry
    old_legacy_entry_bank = context.LegacyEntryBank
    context.AutoBankCaptureEnabled = False
    context.AutoBankActiveFunction = None
    context.AutoBankVeneerActive = True
    with tempfile.NamedTemporaryFile(
            mode="w", suffix=".asm", prefix="cpu24-auto-veneers-", delete=False) as source:
        source.write("\n".join(lines))
        source.write("\n")
        source_name = source.name
    try:
        loadfile(source_name, context.address, CPU, context.LORGFLAG,
                 context.LocalID, context, source_line_map=source_line_map)
        for bank in veneer_lines:
            if context.SegmentHighWater[bank] < veneer_starts[bank]:
                CPU.raiseerror(
                    f"Automatic call code wrapped past CS bank {bank:02x}"
                )
    finally:
        if context.KeepDynamicLibraries:
            print(f"Keeping auto-bank veneer assembly: {source_name}")
        else:
            os.unlink(source_name)
        context.AutoBankCaptureEnabled = old_capture
        context.AutoBankActiveFunction = old_active
        context.AutoBankVeneerActive = old_veneer_active
        context.CodeSegment = old_segment
        context.MacroData["CURRENT_CODE_BANK"] = str(old_segment)
        context.MacroPCount["CURRENT_CODE_BANK"] = 0
        context.address = old_address
        context.LegacyEntry = old_legacy_entry
        context.LegacyEntryBank = old_legacy_entry_bank


def resolve_all_forward_references(context, CPU):
    #
    #
    # --------------------------------------------------
    if CPU_PROFILE == "cpu24" and not context.FarCodeMode:
        emit_auto_bank_veneers(context, CPU)
    # Resolve forward references (FWORDLIST)
    # --------------------------------------------------

    if CPU_PROFILE == "cpu24":
        # Publish independent logical high-water marks for code and fixed data.
        # END__ remains the legacy spelling for code end; __CEND is its DS alias.
        code_end_address = max(context.codehighaddress, context.address)
        code_end = code_end_address & 0xffff
        data_end = context.dataaddress & 0xffff if context.DataSegment != -1 else code_end
        end_symbols = (("END__", code_end), ("__CEND", code_end),
                       ("__DEND", data_end))
        if context.RelocatableOutput:
            code_bank = code_end_address >> 16
            context.RelocatableSymbols.update({
                "END__": code_bank,
                "__CEND": code_bank,
                "__DEND": context.DataSegment if context.DataSegment != -1 else code_bank,
            })
    else:
        # Preserve the original single END__ marker and high-water calculation.
        end_address = max(
            context.highwater, context.highaddress, context.address,
            context.dataaddress if context.DataSegment >= 0 else 0,
        )
        end_symbols = (("END__", end_address),)
    for symbol, value in end_symbols:
        context.GlobeLabels[symbol] = value
        context.FileLabels[symbol] = value
        context.DefinedSymbols.add(symbol)
        LocVarHist[symbol] = [{"value": value, "start": 0, "end": None}]

    # Ensure tracking structures exist
    if not hasattr(context, "UsedSymbols"):
        from collections import defaultdict
        context.UsedSymbols = defaultdict(int)

    if not hasattr(context, "MissingSymbols"):
        context.MissingSymbols = {}

    if not hasattr(context, "ResolvedSymbols"):
        context.ResolvedSymbols = set()

    # --------------------------------------------------
    # Resolve forward references
    # --------------------------------------------------

    for ref in context.FWORDLIST:
        key = ref.symbol
        vaddress = ref.address

        found = key in context.GlobeLabels
        val = context.GlobeLabels[key] if found else None
        dprint(DBG_INTERNAL,f"[CHECK] addr={vaddress:04x} symbol={key} found={found} value={val}")

            # Track usage
        if not IsCompilerGenerated(key):
            record_symbol_use(context, key, vaddress, file=ref.file, line=ref.line)

        resolved = False

        # --------------------------------------------------
        # Try resolving from local labels
        # --------------------------------------------------
        if key in context.FileLabels:
            v = Str2Word(context.FileLabels[key])
            resolved = True

        # --------------------------------------------------
        # Try resolving from global labels
        # --------------------------------------------------
        elif key in context.GlobeLabels:
            v = Str2Word(context.GlobeLabels[key])
            resolved = True

        # --------------------------------------------------
        # If resolved, write to memory
        # --------------------------------------------------
        if resolved:
            context.ResolvedSymbols.add(key) 

            if ref.delta:
                v = v + Str2Word(ref.delta)
            CPU.patchbyte(int(vaddress), CPU.lowbyte(v))
            CPU.patchbyte(int(vaddress+1), CPU.highbyte(v))
            if context.RelocatableOutput:
                terms = ref.relocation_addends
                bank = context.RelocatableSymbols.get(key)
                if bank is not None:
                    terms += ((1, bank),)
                target_bank = relocation_target_bank(terms, CPU)
                if target_bank is not None:
                    context.ImageRelocations[vaddress] = target_bank
                else:
                    context.ImageRelocations.pop(vaddress, None)

    if context.FarCodeMode:
        for relocation in context.FarCodeRelocations:
            target = relocation["target_symbol"]
            bank = context.CodeLabelBanks.get(target)
            if bank is None:
                bank = context.CodeLabelBanks.get(relocation["target"])
            if bank is None:
                CPU.raiseerror(
                    f"Unresolved far-call code bank for {target} "
                    f"{relocation['source_file']}:{relocation['source_line']}"
                )
            address = int(relocation["bank_operand"])
            CPU.patchbyte(address, int(bank) & 0xff)
            CPU.patchbyte(address + 1, (int(bank) >> 8) & 0xff)

        if context.address > context.highaddress:
            context.highaddress = context.address
        if context.dataaddress > context.highaddress:
            context.highaddress = context.dataaddress

def debugger(passline, context: AssemblerContext):
    global InDebugger, breakpoints, tempbreakpoints, EchoFlag, watchbreaks
    # Explicit commands are appended once; nested calls with an empty
    # passline consume the remaining commands from the same context.
    if passline:
        context.DebuggerCommands.extend(
            [passline] if isinstance(passline, str) else passline
        )
    class BankedAddress(int):
        """An integer physical address that retains explicit BANK: notation."""

    startrange = 0
    stoprange = 0
    redoword = "Null"
    InDebugger = True
    size = 0
    cmdword = ""

    def code_target(value, raw=None):
        if isinstance(value, BankedAddress) or int(value) > 0xffff:
            return int(value) & 0xffffff
        bank = CPU.CS if CPU.SegmentMode else 0
        if raw:
            symbol = IsLocalVar(raw, context)
            bank = context.CodeLabelBanks.get(
                symbol, context.CodeLabelBanks.get(raw, bank)
            )
        return CPU.physical_address(bank, value)

    def data_target(value, raw=None):
        if isinstance(value, BankedAddress) or int(value) > 0xffff:
            return int(value) & 0xffffff
        bank = CPU.active_data_segment()
        if raw:
            symbol = IsLocalVar(raw, context)
            bank = context.DataLabelBanks.get(
                symbol, context.DataLabelBanks.get(raw, bank)
            )
        return CPU.physical_address(bank, value)

    def banked_address(raw):
        """Resolve BANK:ADDRESS or BANK:SYMBOL to a physical address."""
        bank_text, address_text = raw.split(":", 1)
        try:
            bank = int(bank_text, 0)
        except ValueError:
            bank = int(bank_text, 10)
        if not 0 <= bank <= 0xff:
            raise ValueError("data bank must be 0..255")
        try:
            offset = int(address_text, 0)
        except ValueError:
            try:
                offset = int(address_text, 10)
            except ValueError:
                offset = FindHistoricVal(
                    address_text, CPU.code_address(CPU.pc), context
                )
            if offset is None:
                raise ValueError(f"unknown address or symbol: {address_text}")
        if not 0 <= offset <= 0xffff:
            raise ValueError("data offset must be 0..65535")
        return BankedAddress(CPU.physical_address(bank, offset))

    def set_code_target(value, raw=None):
        physical = code_target(value, raw)
        CPU.CS = (physical >> 16) & 0xff
        if CPU.CS != 0:
            CPU.SegmentMode = 1
        CPU.pc = physical & 0xffff
        return physical

    # Main Loop of debugger
    while True:
        sys.stdout.write(f"{CPU.CS:02x}:{CPU.pc:04x}> ")
        _fd = sys.stdin.fileno()
        if EchoFlag:
            restore_tty()
            safeprint("\x1b[?1000l\x1b[?25h\n")
            EchoFlag=False
        else:
            sys.stdout.write(">>")
        sys.stdout.flush()
        if context.DebuggerCommands:
            safeprint("processing %s\n" % list(context.DebuggerCommands))
            # Consume before dispatch: a command may enter a nested debugger.
            cmdline = context.DebuggerCommands.popleft()
        else:
            cmdline = input()
        # To file redirection from 'scipted debug files' we also allow possible comments in those files.
        cmdline = removecomments(cmdline).strip()
        if cmdline != "":
            (cmdword, size) = nextword(cmdline)
        cmdline = cmdline[size:]
        stepnumber = 1
        doexec = False
        arglist = []
        rawlist = []
        argcnt = 0
        arg_parse_failed = False
        (thisword, size) = nextword(cmdline)
        cmdline = cmdline[size:]
        varval = 0
        best_score = 0
        best_match = None
        if cmdword.upper() == "REM":
            thisword=" "
        while thisword != "":            
            rawlist.append(thisword)
            if re.fullmatch(r"(?:\d+|0[xX][0-9a-fA-F]+):.+", thisword):
                # Normalize BANK:ADDRESS and BANK:SYMBOL once for all commands.
                try:
                    arglist.append(banked_address(thisword))
                except (ValueError, TypeError) as error:
                    safeprint(f"ERR: Invalid banked address {thisword}: {error}")
                    arglist.append(0)
                    arg_parse_failed = True
                argcnt += 1
            elif not looks_numeric(thisword) and (thisword[0].isalpha() or thisword[0] == "_"):
                varval = FindHistoricVal(
                    thisword, CPU.code_address(CPU.pc), context
                )
                if varval != None:
                    arglist.append(varval)
                    argcnt += 1
            else:
                Signval=0
                if thisword[0] in "+-":
                    # Handle case where user did label+/-value
                    Signval=1 if thisword[0]=="+" else -1
                    thisword=thisword[1:]
                # Convert to 16 bit number allow 0x formats
                thisword = Str2Word(thisword)
                if Signval != 0:
                    if arglist: # check to make sure arglist is not empty (args start with +/- value)
                        arglist[argcnt - 1]=arglist[argcnt - 1]+(Signval*thisword)
                    else:
                        # Handle the odd case where first argument is +/- value
                        arglist.append(thisword * Signval)
                        argcnt += 1
                else:
                    arglist.append(thisword)
                    argcnt += 1
            (thisword, size) = nextword(cmdline)
            if cmdword.upper() == "BWHEN" and thisword in ("==","!=","b==","b!="):
                rawlist.append(thisword)
                thisword="0"
            cmdline = cmdline[size:]
# at this point cmdword == a possible comand and arglist is a group of 16b numbers if any given.
        if arg_parse_failed:
            continue
        if cmdword == "Null":
            # Do nothing
            continue
        if cmdword == "d":
            saved_cs = CPU.CS
            banked_start = argcnt > 0 and isinstance(arglist[0], BankedAddress)
            if argcnt > 0:
                if banked_start:
                    physical_start = int(arglist[0]) & 0xffffff
                    CPU.CS = (physical_start >> 16) & 0xff
                    startrange = physical_start & 0xffff
                else:
                    startrange = int(arglist[0])
                length = 3
            else:
                startrange = stoprange if stoprange != 0 else CPU.pc
                length = 42 if stoprange == 0 else 3
            if argcnt > 1:
                if banked_start:
                    if isinstance(arglist[1], BankedAddress):
                        end_physical = int(arglist[1]) & 0xffffff
                        length = end_physical - int(arglist[0])
                    else:
                        length = int(arglist[1])
                else:
                    # Preserve the original unbanked start/end-address form.
                    length = int(arglist[1]) - startrange
            if length < 0 or length > 0x10000 - startrange:
                CPU.CS = saved_cs
                safeprint("ERR: disassembly range crosses the code segment boundary")
                continue
            stoprange = startrange + length
            safeprint("Range of DissAsmby %02x:%04x - %02x:%04x" %
                      (CPU.CS, startrange, CPU.CS, stoprange))
            DissAsm(startrange, length, CPU)
            CPU.CS = saved_cs
            continue
        if cmdword == "ps":
            depth = CPU.hwstacksp

            if depth == 0:
                safeprint("Empty Stack")
                continue

            safeprint(f"HW Stack Depth: {depth}\n")
            safeprint("Idx Value   Mem[v]  Mem[Mem[v]]")
            safeprint("-------------------------------")

            for idx in range(0, min(depth, 64)):

                v = CPU.fetchStack(idx)

                mem1 = None
                mem2 = None

                if 0 < v < (len(CPU.memspace) - 2):
                    mem1 = CPU.getwordat(v)

                    if 0 < mem1 < (len(CPU.memspace) - 2):
                        mem2 = CPU.getwordat(mem1)

                mem1_str = f"{mem1:04x}" if mem1 is not None else "----"
                mem2_str = f"{mem2:04x}" if mem2 is not None else "----"

                tos_marker = " <- TOS" if idx == 0 else ""

                safeprint(
                    f"{CPU.hwstacksp-idx:3d} {v:04x}    {mem1_str:>4}    {mem2_str:>4}{tos_marker}"
                )
            continue
        if cmdword == "spush":
            if argcnt > 0:
                if (CPU.hwstacksp > len(self.hwstack)):
                    safeprint("Stack full")
                    continue
                if (arglist[0] & 0xfffff) < 0xffff:
                    CPU.optPUSH(arglist[0])
                else:
                    safeprint("Invalid number:")
                continue
            else:
                safeprint("Need an argument")
                continue
        if cmdword == "spop":
            if argcnt == 0:
                safeprint("POPNULL")
                CPU.optPOPNULL(0)
                continue
            else:
                if (arglist[0] & 0xfffff) > 0xffff:
                    safeprint("Not valid address:")
                    continue
                CPU.optPOPI(arglist[0])
                continue
        if cmdword == "range":
            if argcnt >= 2:
                startv = int(arglist[0])
                stopv = int(arglist[1]) + 1
                if stopv < startv:
                    stopv = startv + stopv + 1
                for v in range(startv, stopv):
                   SInfo = "%04x:" % v
                   SInfo = SInfo+"[%02x]" % CPU.getwordat(v)
                   SInfo = SInfo+"[[%02x]]" % CPU.getwordat(CPU.getwordat(v))
                   SInfo += "  "
                   for ci in ("'",
                           v & 0xff,
                           (v >> 8) &0xff,
                           "'","[","'",
                           CPU.getwordat(v) & 0xff,
                           (CPU.getwordat(v) >> 8) & 0xff,
                           "'","]","[","[","'",
                           CPU.getwordat(CPU.getwordat(v)) & 0xff,
                           (CPU.getwordat(CPU.getwordat(v))>>8) & 0xff,
                           "'","]","]"):
                       if isinstance(ci, int):
                           c=ci
                       else:
                           c=ord(ci)
                       if ((c != 0x7f) & (((c & 0xc0) == 0x40) | ((c & 0xe0) == 0x20))):
                           SInfo += "%c" % c
                       else:
                           SInfo += "_"
                   safeprint(SInfo)
            else:
                safeprint("ERR: Need to specify what Range print")
            continue
        if cmdword == "p":
            if argcnt > 0:
                # For each argument, print that address independently.
                for index, arg in enumerate(arglist):
                    raw = rawlist[index] if index < len(rawlist) else None
                    try:
                        if isinstance(arg, BankedAddress) or int(arg) > 0xffff:
                            physical = int(arg) & 0xffffff
                            v = physical & 0xffff
                        elif isinstance(arg, int):
                            v = int(arg)
                            physical = data_target(v, raw)
                        else:
                            v = int(arg, 0)    # string with base auto-detect
                            physical = data_target(v, raw)
                    except Exception as e:
                        safeprint(f"ERR: Invalid address: {arg} ({e})")
                        continue

                    bank = (physical >> 16) & 0xff
                    SInfo = f"{bank:02x}:{v:04x}:"
                    w1 = CPU.getwordmem(physical)
                    indirect = CPU.physical_address(bank, w1)
                    w2 = CPU.getwordmem(indirect)

                    SInfo += "[%02x]" % w1
                    SInfo += "[[%02x]]" % w2
                    SInfo += "  "

                    # Use your original char-display logic
                    char_items = (
                        "'", v & 0xff, (v >> 8) & 0xff, "'",
                        "[",
                        "'", w1 & 0xff, (w1 >> 8) & 0xff, "'", "]",
                        "[",
                        "[", "'", w2 & 0xff, (w2 >> 8) & 0xff, "'", "]", "]"
                    )

                    for ci in char_items:
                        if isinstance(ci, int):
                            c = ci
                        else:
                            c = ord(ci)

                        # Your printable-char detection
                        if ((c != 0x7f) & (((c & 0xc0) == 0x40) |
                                           ((c & 0xe0) == 0x20))):
                            SInfo += "%c" % c
                        else:
                            SInfo += "_"

                    safeprint(SInfo)

                continue

            # no args
            safeprint("ERR: Need to specify one or more addresses")
            continue
        if cmdword == "pm":
            matches = []

            for key, body in context.MacroData.items():
                body_str = str(body)
                argc = context.MacroPCount.get(key, 0)

                if not rawlist or any(
                        re.search(pattern, key) or re.search(pattern, body_str)
                    for pattern in rawlist
                ):
                    matches.append((key, argc, body_str))

            if not matches:
                safeprint("No matching macros.\n")
                continue

            for key, argc, body in matches:
                safeprint(f"{key}({argc})")
                safeprint("Body: ",end="")
                safeprint(body)

            continue

        if cmdword == "pa":
            # Filter labels
            filtered_labels = {
                key: value for key, value in context.FileLabels.items()
                if not IsCompilerGenerated(key) 
                and not key.startswith("F.")
                and not key.startswith("M.")
            }

            rows = []

            for key, value in filtered_labels.items():
                value_str = str(value)
                if not rawlist or any(
                        re.search(pattern, key) or re.search(pattern, value_str)
                    for pattern in rawlist
                ):
                    active = "Y" if IsLabelActive(key, CPU.code_address(CPU.pc)) else "N"
                    rows.append((key, f"{int(value):04x}", active))

            # Determine column widths
            name_width  = max(len("Name"),  max(len(k) for k, _, _ in rows)) if rows else len("Name")
            value_width = max(len("Value"), max(len(v) for _, v, _ in rows)) if rows else len("Value")
            act_width   = len("Active")

            # Build the table
            table = (
                f"| {'Name'.ljust(name_width)} | "
                f"{'Value'.ljust(value_width)} | "
                f"{'Active'.ljust(act_width)} |\n"
            )
            table += (
                f"|{'-'*(name_width+2)}|"
                f"{'-'*(value_width+2)}|"
                f"{'-'*(act_width+2)}|\n"
            )

            for k, v, a in rows:
                table += (
                    f"| {k.ljust(name_width)} | "
                    f"{v.ljust(value_width)} | "
                    f"{a.ljust(act_width)} |\n"
                )

            safeprint(table)
            continue

        if cmdword == "m":
             if argcnt >= 1:
                 maddr = arglist[0]
                 if argcnt >= 2:
                     # This is case where 'm' command was followed by an address and
                     # a series of 1 or more word integers on same line.
                     for iad in arglist[1:]:
                         mvalue = Str2Byte(iad)
                         CPU.insertbyte(maddr, mvalue & 0xff, context)
                         mvalue = int(iad) >> 8
                         CPU.insertbyte(maddr, mvalue & 0xff, context)                        
                         maddr += 2
                         DissAsm(int(arglist[0]), 1, CPU)
                 else:
                     # Start sub-command mode
                     cmdline = "NONE"
                     sys.stdout.write("Key: ")
                     sys.stdout.write("### is decimal 0-9 ")
                     sys.stdout.write(
                         "Prepend 0x, 0o or 0b for hex, octal or binary format\n")
                     sys.stdout.write(
                         "By default 16 bit integer, prepend $$ for 8 bit bytes or $$$ for 32 bit words\n")
                     sys.stdout.write(
                         "8 bit ascii codes can be entered using double quotes\n")
                     sys.stdout.write(
                         "Use '.' on line byself to exit back to main mode.\n\n")
                     while cmdline != "BREAK":
                         sys.stdout.write("%04x[b%02x,b%02x]: " % (
                             maddr, CPU.memspace[maddr], CPU.memspace[(maddr+1) & 0xffff]))
                         sys.stdout.flush()
 #                  cmdline = sys.stdin.readline(256)
                         cmdline = input()
                         cmdline = removecomments(cmdline).strip()
                         L=nextword(cmdline)
                         while len(cmdline) > 0 and cmdline != "BREAK":
                             L=nextword(cmdline)
                             if L[0] == "":
                                 # empty command means just move forward one byte
                                 maddr += 1
                                 cmdline=""
                                 L=("",0)
                                 continue
                             if cmdline != ".":
                                 if (L[0][0:1] == '"'):
                                     (quotesize, quotetext) = GetQuoted(cmdline)
                                     for iii in range(0, len(quotetext)):
                                         CPU.insertbyte(maddr, ord(quotetext[iii]) & 0xff , context)
                                         maddr += 1
                                     cmdline=cmdline[L[1]:]
                                     L=("",0)
                                     continue
                                 if len(L[0]) == 1 and L[0][0:1] >= "0" and L[0][0:1] <= "9":
                                     newval = int(L[0])
                                     # Single digit number must be b10
                                     CPU.insertbyte(maddr, newval &0xff , context)
                                     maddr += 1
                                     # high byte has to be zero
                                     CPU.insertbyte(maddr, 0 , context)                                    
                                     maddr += 1
                                     cmdline=cmdline[L[1]:]
                                     L=("",L[1])
                                     continue
                                 else:
                                     startnum = 0
                                     expectsize = 2       # Number of bytes in value
                                     if L[0][0:3] == "$$$":
                                         expectsize = 4
                                         startnum = 3
                                 if L[0][0:2] == "$$":
                                     expectsize = 1
                                     startnum = 2
                                 elif L[0][0:1] == "$":
                                     startnum = 1
                                 try:
                                     if expectsize != 4:
                                         cmdline=cmdline[L[1]:]
                                         L=nextword(L[0][startnum:])
                                         if (L[0] in context.FileLabels.keys()):
                                             newval = Str2Word(
                                                 context.FileLabels[L[0]])
                                         else:
                                             newval = Str2Word(
                                                 L[0])
                                     else:
                                         newval = int(L[0][startnum:])
                                     for iii in range(0, expectsize):
                                         CPU.insertbyte(maddr, newval & 0xff, context)
                                         newval = newval >> 8
                                         maddr += 1
                                     cmdline=cmdline[L[1]:]
                                     L=("",0)
                                     continue
                                 except:
                                     safeprint("Input %s not valid" % cmdline)
                                     cmdline=""
                                 L=("",0)
                                 continue
                             else:
                                 cmdline = "BREAK"
                                 cmdword = ""
                                 L=("",0)
                                 safeprint("End Modify")
                                 break
        if cmdword == "l":
            startaddr = None
            stopaddr = None
            if argcnt > 0 or len(rawlist) > 0:
                tresult = CPU.FindAddressLine(rawlist[0])
                if tresult is None:
                    safeprint("Start line not valid or is ambiguous: %s" % rawlist[0])
                else:
                    (_, _, startaddr)=tresult
                if argcnt > 1:
                    tresult=CPU.FindAddressLine(rawlist[1])
                    if tresult != None:
                        (_, _, stopaddr)=tresult
            else:
                startaddr = CPU.pc  # Default to current PC
                stopaddr = (startaddr + 3) & 0xfffe

            # If only start address found, compute default end
            if startaddr is not None and stopaddr is None:
                stopaddr = (startaddr + 3) & 0xffff

                # Validate range
            if startaddr is not None and stopaddr is not None:
                if stopaddr < startaddr:
                    stopaddr = startaddr + abs(stopaddr)
                elif stopaddr == startaddr:
                    stopaddr = (startaddr + 3) & 0xffff
                print(f"Best Match: {startaddr:04x}")
                DissAsm(startaddr, stopaddr - startaddr, CPU)
            else:
                safeprint("Multiple Matches.")
            continue
        if cmdword == "hex":
            if argcnt > 0:
                arglist[0]=int(arglist[0], 0) if isinstance(arglist[0], str) else arglist[0]
                explicit_bank = isinstance(arglist[0], BankedAddress) or int(arglist[0]) > 0xffff
                if argcnt == 1:
                    startv = (arglist[0] & 0xffff) if explicit_bank else arglist[0]
                    length = 16
                else:
                    arglist[1]=int(arglist[1], 0) if isinstance(arglist[1], str) else arglist[1]
                    startv = (arglist[0] & 0xffff) if explicit_bank else arglist[0]
                    length = arglist[1]
                if length < 0:
                    length = 0  # Avoid negatives
                hexdump(startv, length, CPU, bank=(arglist[0] >> 16) & 0xff if explicit_bank else None)
            else:
                safeprint("ERR: Need to specify what to print")
            continue
        if cmdword in ("dhex", "dhexi", "hexi"):
            if rawlist:
                explicit_bank = arglist and (isinstance(arglist[0], BankedAddress) or arglist[0] > 0xffff)
                if explicit_bank:
                    source = int(arglist[0]) & 0xffffff
                    bank = (source >> 16) & 0xff
                    startv = source & 0xffff
                    length = (
                        int(arglist[1], 0)
                        if len(arglist) > 1 and isinstance(arglist[1], str)
                        else int(arglist[1]) if len(arglist) > 1 else 16
                    )
                elif argcnt > 0:
                    startv = int(arglist[0], 0) if isinstance(arglist[0], str) else arglist[0]
                    source = data_target(startv, rawlist[0])
                    bank = (source >> 16) & 0xff
                    if argcnt == 1:
                        length = 16
                    else:
                        length = int(arglist[1], 0) if isinstance(arglist[1], str) else arglist[1]
                else:
                    safeprint("ERR: Need data address and optional length")
                    continue
                if cmdword in ("dhexi", "hexi"):
                    bank = (source >> 16) & 0xff
                    startv = CPU.getwordmem(source)
                if length < 0:
                    length = 0
                hexdump(startv, length, CPU, bank=bank)
            else:
                safeprint("ERR: Need data address and optional length")
            continue
        if cmdword == "n":
            stepcnt = 1
            stoprange = 0
            if argcnt > 0:
                stepcnt = arglist[0]
            for i in range(stepcnt):
                oldpc=CPU.code_address(CPU.pc)
                CPU.evalpc(context,1)
                DissAsm(CPU.pc, 1, CPU)
                if watchbreaks:
                    for addr1, (value1, oper1) in watchbreaks.items():
                        if OPS[oper1](CPU.getwordat(addr1), value1):
                            safeprint("Watch Point(n) Triggered CPU:%04x Memory:%04x TestVal:%04x Now %04x" % (CPU.pc,addr1,value1,CPU.getwordat(addr1)))
                            tempbreakpoints.append(oldpc)
                            break
                current_location = CPU.code_address(CPU.pc)
                if oldpc in breakpoints or oldpc in tempbreakpoints:
                    safeprint(f"Break Point {CPU.CS:02x}:{CPU.pc:04x}")
                    if current_location in tempbreakpoints:
                        tempbreakpoints.remove(current_location)
                    break                
            continue
        if cmdword == "s":

            CurrentAddress = CPU.pc
            OriginalAddress = CurrentAddress

            info = CPU.FindWhatLineInfo(CurrentAddress)
            if info is None:
                OriginalFile = None
                OriginalLine = None
            else:
                OriginalFile, OriginalLine = info

            is_call = False
            StateCtrl = 0

            if "PUSH" in OPTDICT:
                PUSHCODE = OPTDICT["PUSH"][0]
                JMPCODE = OPTDICT["JMP"][0]

                # At this time we'll not worry about CALLZ and CALLNZ as they are rare.
                while CPU.pc <= 0xffff:
                    # We only care about JMP if the previous call was PUSH addr.
                    physical_pc = CPU.code_address(CPU.pc)
                    if CPU.memspace[physical_pc] != JMPCODE and StateCtrl == 1:
                        StateCtrl = 0

                    if CPU.memspace[physical_pc] == JMPCODE and StateCtrl == 1:
                        is_call = True
                        StateCtrl = 0

                    if CPU.memspace[physical_pc] == PUSHCODE:
                        PossAddress = CPU.getwordmem(CPU.code_address(CPU.pc + 1))
                        if CPU.pc <= PossAddress <= CPU.pc + 12:
                            StateCtrl = 1

                    if is_call:
                        # We are doing a call; run until the pushed return address.
                        while PossAddress != CPU.pc:
                            CPU.evalpc(context, 1)

                        is_call = False
                        StateCtrl = 0

                    else:
                        info = CPU.FindWhatLineInfo(CPU.pc)

                        # If there is no source-line mapping, fall back to one opcode step.
                        if OriginalLine is None or info is None:
                            CPU.evalpc(context, 1)
                            DissAsm(CPU.pc, 1, CPU)
                            break

                        ThisFile, ThisLine = info

                        if ThisFile != OriginalFile or ThisLine != OriginalLine:
                            DissAsm(CPU.pc, 1, CPU)
                            break

                        CPU.evalpc(context, 1)

        if cmdword == "c":
            stoprange = 0
#            DissAsm(CPU.pc, 1, CPU)
            AtLeastOne = 1
            while CPU.pc <= 0xfffe:
                if watchbreaks:
                    for addr1, (value1, oper1) in watchbreaks.items():
                        if OPS[oper1](CPU.getwordat(addr1), value1):
                            safeprint("Watch Point(c) Triggered CPU:%04x Memory:%04x TestVal:%04x Now %04x" % (CPU.pc,addr1,value1,CPU.getwordat(addr1)))
                            tempbreakpoints.append(CPU.code_address(CPU.pc))
                            break
                current_location = CPU.code_address(CPU.pc)
                if (current_location in breakpoints or current_location in tempbreakpoints) and AtLeastOne != 1:
                    safeprint(f"Break Point {CPU.CS:02x}:{CPU.pc:04x}")
                    if current_location in tempbreakpoints:
                        tempbreakpoints.remove(current_location)
                    DissAsm(CPU.pc, 1, CPU)
                    break                
                AtLeastOne = 0
                context.GlobalOptCnt += 1
                CPU.evalpc(context,1)
        if cmdword == "r":
            stoprange = 0
            if argcnt < 1:
                CPU.CS = context.EntryBank
                CPU.pc = context.Entry
                CPU.hwstacksp = 0
                safeprint(f"PC set to {CPU.CS:02x}:{CPU.pc:04x}")
                CPU.flags = 0
            else:
                set_code_target(arglist[0], rawlist[0] if rawlist else None)
                CPU.address = CPU.pc
                safeprint(f"PC set to {CPU.CS:02x}:{CPU.pc:04x}")
            CPU.flags = 0
            CPU.hwstacksp = 0
            continue
        if cmdword == "g":
            stoprange = 0
            if argcnt < 1:
                safeprint("Need to provide an address to go to.")
                cmdword = "Null"
                continue
            set_code_target(arglist[0], rawlist[0] if rawlist else None)
            safeprint(f"PC set to {CPU.CS:02x}:{CPU.pc:04x}")
            continue
        if cmdword == "tb":
            if argcnt < 1:
                cmdword = "b"
            else:
                for index, ii in enumerate(arglist):
                    raw = rawlist[index] if index < len(rawlist) else None
                    tempbreakpoints.append(code_target(ii, raw))
                continue
        if cmdword == "b":
            if argcnt < 1:
                if len(breakpoints) == 0:
                    safeprint("No break points set")
                else:
                    safeprint("Break Points:")
                    for ii in breakpoints:
                        safeprint(f"{(int(ii) >> 16) & 0xff:02x}:{int(ii) & 0xffff:04x}")
                if len(tempbreakpoints) != 0:
                    for ii in tempbreakpoints:
                        safeprint(f"Temp Break:{(int(ii) >> 16) & 0xff:02x}:{int(ii) & 0xffff:04x}")
            else:
                for index, ii in enumerate(arglist):
                    raw = rawlist[index] if index < len(rawlist) else None
                    breakpoints.append(code_target(ii, raw))
            continue

        if cmdword == "cb":
            safeprint("Clearing Breakpoints")
            breakpoints = []
            continue
        if cmdword == "bwhen":
            if argcnt == 0:
                for addr,(value, oper1) in watchbreaks.items():
                    OSTR=""
                    Omask=0xffff
                    if oper1==WW_EQUAL:
                        OSTR="=="
                    elif oper1 == WW_NOT_EQUAL:
                        OSTR="!="
                    elif oper1 == WW_B_EQUAL:
                        OSTR="Byte =="
                        Omask=0xff
                    elif oper1==WW_B_NOT_EQUAL:
                        OSTR="Byte !="
                        Omask=0xff
                    safeprint("Break when:[%04x] %s %04x" % (addr, OSTR, value & Omask))
                continue
            if argcnt < 2:
                safeprint("Break When requires add cond val, cond={==,!=,b==,b!=}",argcnt)
            else:
                # Format is address test value
                Oaddr=data_target(arglist[0], rawlist[0] if rawlist else None)
                value=arglist[2]
                OSTR=rawlist[1]
                if OSTR=="==":
                    OVal=WW_EQUAL                    
                elif OSTR=="!=":
                    OVal=WW_NOT_EQUAL
                elif OSTR=="b==":
                    OVal=WW_B_EQUAL
                    value=value & 0xff
                elif OSTR=="b!=":
                    OVal=WW_B_NOT_EQUAL
                    value=value & 0xff                    
                else:
                    safeprint("Not a valid watch test, use == != b== or b!= only")
                    continue
                watchbreaks[Oaddr]=(value,OVal)
        if cmdword=="clearwhen":
            safeprint("Clearing watch points")
            watchbreaks={}
        if cmdword == "w":
            if argcnt < 1:
                safeprint(context.watchpoints)
            else:
                for index, ii in enumerate(arglist):
                    raw = rawlist[index] if index < len(rawlist) else None
                    context.watchpoints.append(data_target(ii, raw))
        if cmdword == "cw":
            safeprint("Clearing watchs")
            context.watchpoints.clear()
        if cmdword == "tty":
            safeprint("Resetting Terminal")
            PollReSetRawFunc()
            PollSetEchoFunc()
            continue            
        if cmdword == "L":
            if argcnt < 1:
                sys.stdout.write("Filename: ")
                ii = input()
            else:
                ii=arglist[0]
            if os.path.exists(ii):
                oldfilename = context.ActiveFile
                NewLocalID = str(context.UniqueLineNum)+ii
                context.highaddress = \
                    loadfile(ii, 0, CPU , LOCALFLAG, NewLocalID, context)
                context.ActiveFile = oldfilename
            else:
                safeprint("File: %s Not found" % ii)
            continue
        if cmdword == "I":
            if argcnt < 1:
                sys.stdout.write("Filename: ")
                ii = input()
            else:
                ii=arglist[0]
            if os.path.exists(ii):
                oldfilename = context.ActiveFile
                NewLocalID = str(context.UniqueLineNum)+ii
                context.highaddress = \
                    loadfile(ii, 0, CPU , GLOBALFLAG, NewLocalID, context)
                context.ActiveFile = oldfilename
            else:
                safeprint("File: %s Not found" % ii)
            continue
        if cmdword == "q":
            safeprint("End Debugging.")
            restore_tty()
            print("\x1b[?1000l\x1b[?25h\n")
            sys.exit(0)
        if cmdword == "ttyreset":
            PollReSetRawFunc()
            PollSetEchoFunc()
        if cmdword == "ttyraw":
            PollSetRawFunc()
        if cmdline[0:4] == "REM ":
            # Allow Comments in debugger commands.
            cmdline=""
            cmdword == ""
            continue
        if cmdword == "h":
            help_commands = [
                ##123456789A123456789B123456789C12345   Linit help text to 35 chars per colum
                ("b", "break points"),
                ("c", "continue [ $1 steps ]"),
                ("cb", "clear breakpoints"),
                ("cw", "clear watches"),                
                ("d", "DissAsm $1 $2"),
                ("g","goto $1"),
                ("h", "this test"),
                ("hex", "Dump physical or BANK:ADDRESS memory"),
                ("dhex", "Dump DS/label-bank or BANK:ADDRESS memory"),
                ("hexi", "Dereference in data bank, then dump"),
                ("dhexi", "Dereference in data bank, then dump"),
                ("l", "DissAsm from line"),
                ("m", "modify or edit memory"),
                ("n", "Do one step"),
                ("p", "print values $1"),
                ("pa", "Search for lables"),
                ("ps", "Print HW Stack"),
                ("q", "quit debugger"),
                ("r", "reset"),
                ("range","print range of memory"),
                ("spush","Push $1 to Stack"),
                ("spop","POPNULL stack, [dest]"),                
                ("ttyreset","Resets terminal ."),
                ("ttyraw","Sets terminal raw mode.",),
                ("w", "watch $1"),
                ("bwhen","adr ? val, == != b== b!="),
                ("clearwhen","null bwhen"),
                ("REM", "Debug Comment")
            ]
            help_commands.sort(key=lambda x: x[0])
            num_columns = 2
            half = (len(help_commands) + 1) // num_columns
            col1 = help_commands[:half]
            col2 = help_commands[half:]

            # Pad second column if needed
            if len(col2) < len(col1):
                col2.append(("", ""))

            # Format and print
            cmd_width  = max(len(cmd) for cmd, _ in help_commands)
            desc_width = max(len(desc) for _, desc in help_commands)
            safeprint("Debug Mode Commands:")
            for left, right in zip(col1, col2):
                safeprint(
                    f"{left[0]:<{cmd_width}} - {left[1]:<{desc_width}}    "
                    f"{right[0]:<{cmd_width}} - {right[1]:<{desc_width}}"
                    )
        continue

def looks_numeric(tok: str) -> bool:
    if not tok:
        return False

    # handle leading sign
    if tok[0] in "+-":
        tok = tok[1:]
        if not tok:
            return False

    # hex forms
    if tok.startswith(("0x", "0X")):
        return tok[2:].isdigit()

    if tok.startswith("$"):
        return tok[1:].isdigit()

    # decimal
    return tok.isdigit()



def IsLabelActive(name, pc):
    history = LocVarHist.get(name)
    if not history:
        return False

    for entry in history:
        start = entry["start"]
        end = entry["end"]
        if pc >= start and (end is None or pc <= end):
            return True

    return False
#    context.UseRequested = []
def ResolveUses(functions, root_uses):
    selected = set()
    pending = list(root_uses)

    while pending:
        name = pending.pop()

        if name in selected:
            continue

        func = functions.get(name)
        if func is None:
            continue

        selected.add(name)

        for dep in func.uses:
            if dep not in selected:
                pending.append(dep)

    return selected
def ParseDynDirective(line):
    s = line.strip()

    if not s:
        return None, ""

    if s.startswith("#"):
        s = s[1:].lstrip()
        parts = s.split(None, 1)
        key = parts[0].upper() if parts else ""
        argstr = parts[1] if len(parts) > 1 else ""

        if key == "USE":
            return "USE", argstr

        return None, ""

    if s.startswith("@"):
        parts = s.split(None, 1)
        key = parts[0].upper()
        argstr = parts[1] if len(parts) > 1 else ""

        if key in ("@FUNCTION", "@ENDFUNCTION"):
            return key[1:], argstr   # return FUNCTION / ENDFUNCTION

    return None, ""

def ParseUseList(argstr):
    result = []

    for part in argstr.replace(",", " ").split():
        name = part.strip()
        if name:
            result.append(name)

    return result

# Scan file for UseRequested rules and create new temp file based filtered rules
# Returns new filename thats result of filtering input filename.

def FilterLibrary(origfilename, context):
    functions = {}
    function_order = []
    global_body = []
    chunks = []
    global_chunk = []

    def flush_global():
        nonlocal global_chunk
        if global_chunk:
            chunks.append(("global", global_chunk))
            global_chunk = []
        


    newfilename = CreateTempFilename(origfilename)
    context.DynamicLibraryTempFiles.append(newfilename)

    current = None

    wfilename = fileonpath(origfilename)

    with open(wfilename) as f:
        for lineno, line in enumerate(f, start=1):
            directive, args = ParseDynDirective(line)

            if directive == "FUNCTION":
                name = args.split()[0]
                flush_global()                

                current = DynFunction(
                    name=name,
                    source_file=wfilename,
                    start_line=lineno,
                )

                functions[name] = current
                function_order.append(name)
                chunks.append(("function",name))                
                current.body.append(line)
                continue

            if directive == "ENDFUNCTION":
                if current is not None:
                    current.body.append(line)
                    current = None
                else:
                    global_body.append(line)
                continue

            if directive == "USE":
                names = ParseUseList(args)

                if current is None:
                    context.UseRequested.update(names)
                else:
                    current.uses.update(names)

                continue

            if current is not None:
                current.body.append(line)
            else:
                global_chunk.append(line)


    flush_global()

    selected = ResolveUses(functions, context.UseRequested)
    with open(newfilename, "w") as out:
        out.write(f"# Dynamic library generated from {origfilename}\n")
        for kind, data in chunks:
            if kind == "global":
                out.writelines(data)
            elif kind == "function":
                name = data
                if name in selected:
                    func = functions[name]
                    out.write(f"\n# DYNAMIC FUNCTION {name} from {func.source_file}:{func.start_line}\n")
                    out.writelines(func.body)
                    out.write(f"# END DYNAMIC FUNCTION {name}\n")

    return newfilename        

def FilterLibraryCleanUp(filename, context):
    if not filename:
        return

    if getattr(context, "KeepDynamicLibraries", False):
        return

    try:
        os.remove(filename)
        if hasattr(context, "DynamicLibraryTempFiles"):
            try:
                context.DynamicLibraryTempFiles.remove(filename)
            except ValueError:
                pass
    except FileNotFoundError:
        pass
    except OSError as e:
        print(f"Warning: could not remove dynamic library temp file {filename}: {e}")


def FilterLibraryExitCleanUp(context):
    if getattr(context, "KeepDynamicLibraries", False):
        return

    for filename in list(getattr(context, "DynamicLibraryTempFiles", [])):
        FilterLibraryCleanUp(filename, context)


def PruneOldDynamicLibraries(origfilename):
    base = os.path.basename(origfilename)
    pattern = os.path.join(tempfile.gettempdir(), f"dynlib_{base}_*.ld")

    for filename in glob.glob(pattern):
        try:
            os.remove(filename)
        except FileNotFoundError:
            pass
        except OSError as e:
            print(f"Warning: could not remove old dynamic library temp file {filename}: {e}")


def CreateTempFilename(origfilename):
    base = os.path.basename(origfilename)

    PruneOldDynamicLibraries(origfilename)

    fd, path = tempfile.mkstemp(
        prefix=f"dynlib_{base}_",
        suffix=".ld",
        text=True,
    )

    os.close(fd)
    return path


EXC01_MAGIC = b"EXC01"
EXC02_MAGIC = b"EXC02"
EXC01_HEADER_SIZE = 512
EXC01_DESCRIPTOR_SIZE = 4
EXC01_MAX_DESCRIPTORS = 125
EXC01_TYPE_CODE = 0
EXC01_TYPE_DATA = 1
EXC02_RELOCATION = struct.Struct("<BHBB")
EXC02_ADD16 = 0
EXC02_NEAR16 = 1


def exc_magic(filename):
    try:
        with open(filename, "rb") as stream:
            return stream.read(len(EXC01_MAGIC))
    except OSError:
        return b""


def is_exc01_file(filename):
    return exc_magic(filename) == EXC01_MAGIC


def exc01_descriptors(context):
    """Return (type, memory segment, 512-byte count) records."""
    high_water = {
        bank: int(size)
        for bank, size in enumerate(context.SegmentHighWater)
        if size
    }

    # The entry point and initial DS must name loadable Memory Segments even
    # when their allocated bytes happen to be all zero.
    high_water[context.EntryBank] = max(
        high_water.get(context.EntryBank, 0), context.Entry + 1
    )
    high_water[context.InitialDS] = max(high_water.get(context.InitialDS, 0), 1)

    if context.DataCopyBank is not None:
        copy_length = context.codehighaddress & 0xffff
        high_water[context.DataCopyBank] = max(
            high_water.get(context.DataCopyBank, 0), copy_length
        )

    descriptors = []
    for bank in sorted(high_water):
        byte_count = int(high_water[bank])
        if not 0 <= bank <= 0xff:
            raise ValueError(f"EXC01 Memory Segment is out of range: {bank}")
        if not 1 <= byte_count <= 0x10000:
            raise ValueError(
                f"EXC01 Memory Segment {bank} has invalid size {byte_count}"
            )
        sector_count = (byte_count + 511) // 512
        record_type = (
            EXC01_TYPE_CODE
            if bank in context.CodeSegments or bank == context.EntryBank
            else EXC01_TYPE_DATA
        )
        descriptors.append((record_type, bank, sector_count))

    if len(descriptors) > EXC01_MAX_DESCRIPTORS:
        raise ValueError(
            f"EXC01 supports at most {EXC01_MAX_DESCRIPTORS} descriptors; "
            f"program needs {len(descriptors)}"
        )
    return descriptors


def exc02_relocation_table(context, descriptors):
    indices = {bank: index for index, (_, bank, _) in enumerate(descriptors)}
    table = bytearray()
    for address, target_bank in sorted(context.ImageRelocations.items()):
        source_bank, offset = divmod(address, 0x10000)
        if source_bank not in indices or target_bank not in indices:
            raise ValueError(f"relocation at {source_bank:02x}:{offset:04x} names an unloaded segment")
        if offset + 2 > context.SegmentHighWater[source_bank]:
            raise ValueError(f"relocation at {source_bank:02x}:{offset:04x} exceeds its segment")
        kind = EXC02_ADD16
        if address - 1 in context.RelocationNearBranches:
            if source_bank != target_bank:
                raise ValueError(f"near branch at {source_bank:02x}:{offset - 1:04x} crosses code banks")
            kind = EXC02_NEAR16
        table.extend(EXC02_RELOCATION.pack(indices[source_bank], offset,
                                           indices[target_bank], kind))
    return table


def write_exc(filename, message, CPU, context, *, relocatable=False):
    descriptors = exc01_descriptors(context)
    magic = EXC02_MAGIC if relocatable else EXC01_MAGIC
    version = magic.decode("ascii")
    if relocatable and context.DataCopyBank is not None:
        raise ValueError("EXC02 does not support .DATACOPY")
    if relocatable and len(descriptors) == EXC01_MAX_DESCRIPTORS:
        raise ValueError("EXC02 supports at most 124 segment descriptors")
    relocations = exc02_relocation_table(context, descriptors) if relocatable else b""
    try:
        message_bytes = message.encode("ascii")
    except UnicodeEncodeError as exc:
        raise ValueError(f"{version} loading message must contain only ASCII") from exc
    if b"\0" in message_bytes:
        raise ValueError(f"{version} loading message cannot contain a NUL byte")

    table_end = 10 + len(descriptors) * EXC01_DESCRIPTOR_SIZE
    message_offset = table_end + (4 if relocatable else 0)
    if message_offset + len(message_bytes) + 1 > EXC01_HEADER_SIZE:
        available = EXC01_HEADER_SIZE - message_offset - 1
        raise ValueError(
            f"{version} loading message is too long; maximum is {available} bytes "
            f"for {len(descriptors)} descriptors"
        )

    header = bytearray(EXC01_HEADER_SIZE)
    header[0:5] = magic
    header[5] = context.EntryBank & 0xff
    struct.pack_into("<H", header, 6, context.Entry & 0xffff)
    header[8] = context.InitialDS & 0xff
    header[9] = len(descriptors)
    offset = 10
    for record_type, bank, sector_count in descriptors:
        header[offset] = record_type
        header[offset + 1] = bank
        struct.pack_into("<H", header, offset + 2, sector_count)
        offset += EXC01_DESCRIPTOR_SIZE
    if relocatable:
        struct.pack_into("<I", header, table_end, len(relocations) // EXC02_RELOCATION.size)
    header[message_offset:message_offset + len(message_bytes)] = message_bytes

    with open(filename, "wb") as stream:
        stream.write(header)
        stream.write(relocations)
        stream.write(bytes(-len(relocations) % EXC01_HEADER_SIZE))
        for _, bank, sector_count in descriptors:
            start = bank << 16
            size = sector_count * 512
            stream.write(CPU.memspace[start:start + size].tobytes())

    return descriptors


def write_exc01(filename, message, CPU, context):
    return write_exc(filename, message, CPU, context)


def load_exc(filename, CPU, context, *, load_offset=0, expected_magic=None):
    with open(filename, "rb") as stream:
        image = bytearray(stream.read())

    if len(image) < EXC01_HEADER_SIZE:
        raise ValueError("EXC file is shorter than its 512-byte header")
    header = image[:EXC01_HEADER_SIZE]
    magic = bytes(header[:5])
    if expected_magic is not None and magic != expected_magic:
        raise ValueError(f"not an {expected_magic.decode('ascii')} executable")
    if magic not in (EXC01_MAGIC, EXC02_MAGIC):
        raise ValueError("not an EXC01 or EXC02 executable")
    relocatable = magic == EXC02_MAGIC
    version = magic.decode("ascii")
    if not 0 <= load_offset <= 0xffff:
        raise ValueError("load offset must be between 0 and 0xffff")
    if load_offset and not relocatable:
        raise ValueError("EXC01 has no relocation table; rebuild with --relocatable")

    entry_bank = header[5]
    entry_address = struct.unpack_from("<H", header, 6)[0]
    initial_ds = header[8]
    descriptor_count = header[9]
    max_descriptors = EXC01_MAX_DESCRIPTORS - int(relocatable)
    if descriptor_count > max_descriptors:
        raise ValueError(
            f"{version} descriptor count {descriptor_count} exceeds {max_descriptors}"
        )

    table_end = 10 + descriptor_count * EXC01_DESCRIPTOR_SIZE
    relocation_count = struct.unpack_from("<I", header, table_end)[0] if relocatable else 0
    message_offset = table_end + (4 if relocatable else 0)
    message_end = header.find(b"\0", message_offset)
    if message_end < 0:
        raise ValueError(f"{version} loading message is not NUL terminated")
    try:
        message = header[message_offset:message_end].decode("ascii")
    except UnicodeDecodeError as exc:
        raise ValueError(f"{version} loading message is not ASCII") from exc
    if any(header[message_end + 1:]):
        raise ValueError(f"{version} header padding after the message is not zero")

    descriptors = []
    seen_banks = set()
    relocation_size = relocation_count * EXC02_RELOCATION.size
    relocation_end = EXC01_HEADER_SIZE + relocation_size
    payload_start = relocation_end + (-relocation_size % EXC01_HEADER_SIZE)
    payload_end = payload_start
    payload_offsets = []
    for index in range(descriptor_count):
        offset = 10 + index * EXC01_DESCRIPTOR_SIZE
        record_type = header[offset]
        bank = header[offset + 1]
        sector_count = struct.unpack_from("<H", header, offset + 2)[0]
        if record_type not in (EXC01_TYPE_CODE, EXC01_TYPE_DATA):
            raise ValueError(
                f"{version} descriptor {index} has unsupported type {record_type}"
            )
        if not 1 <= sector_count <= 128:
            raise ValueError(
                f"{version} descriptor {index} has invalid sector count {sector_count}"
            )
        if bank in seen_banks:
            raise ValueError(f"{version} Memory Segment {bank} is described twice")
        if load_offset + sector_count * 512 > 0x10000:
            raise ValueError(f"segment {bank:02x} does not fit at load offset {load_offset:#06x}")
        seen_banks.add(bank)
        descriptors.append((record_type, bank, sector_count))
        payload_offsets.append(payload_end)
        payload_end += sector_count * 512

    if len(image) != payload_end:
        raise ValueError(
            f"{version} file size is {len(image)} bytes; expected {payload_end}"
        )
    if any(image[relocation_end:payload_start]):
        raise ValueError("EXC02 relocation table padding is not zero")
    descriptor_by_bank = {bank: (kind, count) for kind, bank, count in descriptors}
    if entry_bank not in descriptor_by_bank:
        raise ValueError(f"{version} entry MS {entry_bank} is not present")
    if descriptor_by_bank[entry_bank][0] != EXC01_TYPE_CODE:
        raise ValueError(f"{version} entry MS {entry_bank} is not a code descriptor")
    if entry_address >= descriptor_by_bank[entry_bank][1] * 512:
        raise ValueError(
            f"{version} entry address {entry_bank:02x}:{entry_address:04x} "
            "is outside its loaded image"
        )
    if initial_ds not in descriptor_by_bank:
        raise ValueError(f"{version} initial DS {initial_ds} is not present")

    patched = set()
    load_bases = [load_offset] * len(descriptors)
    for index in range(relocation_count):
        position = EXC01_HEADER_SIZE + index * EXC02_RELOCATION.size
        source, offset, target, kind = EXC02_RELOCATION.unpack_from(image, position)
        if source >= len(descriptors) or target >= len(descriptors):
            raise ValueError(f"EXC02 relocation {index} names an invalid segment")
        if kind not in (EXC02_ADD16, EXC02_NEAR16):
            raise ValueError(f"EXC02 relocation {index} has unsupported kind {kind}")
        if kind == EXC02_NEAR16 and source != target:
            raise ValueError(f"EXC02 relocation {index} is a near branch across code banks")
        if offset + 2 > descriptors[source][2] * 512:
            raise ValueError(f"EXC02 relocation {index} is outside its segment")
        site = payload_offsets[source] + offset
        if site in patched or site + 1 in patched:
            raise ValueError(f"EXC02 relocation {index} overlaps another relocation")
        patched.update((site, site + 1))
        value = struct.unpack_from("<H", image, site)[0] + load_bases[target]
        if value > 0xffff:
            raise ValueError(f"EXC02 relocation {index} overflows a 16-bit address")
        struct.pack_into("<H", image, site, value)

    for (record_type, bank, sector_count), payload_offset in zip(descriptors, payload_offsets):
        size = sector_count * 512
        start = (bank << 16) + load_offset
        CPU.memspace[start:start + size] = np.frombuffer(
            image[payload_offset:payload_offset + size], dtype=np.uint8
        )
        context.SegmentHighWater[bank] = load_offset + size
        context.TouchedBanks[bank] = True
        if record_type == EXC01_TYPE_CODE:
            context.CodeSegments.add(bank)
        else:
            context.DataSegments.add(bank)

    entry_address += load_offset
    context.Entry = entry_address
    context.EntryBank = entry_bank
    context.EntryExplicit = True
    context.InitialDS = initial_ds
    CPU.CS = entry_bank
    CPU.DS = initial_ds
    CPU.ES = initial_ds
    # CS0 is the compatibility boot mode.  A program that needs banked
    # data/code explicitly enables Ring 1 with ADM after it starts.
    CPU.SegmentMode = int(entry_bank != 0)
    CPU.pc = entry_address
    if message:
        safeprint(message)
    safeprint(f"Loaded {version} executable: {filename}")
    return descriptors


def load_exc01(filename, CPU, context):
    return load_exc(filename, CPU, context, expected_magic=EXC01_MAGIC)


def save_readline_history(histfile):
    try:
        readline.write_history_file(histfile)
    except OSError:
        pass


def assemble_input_files(files, CPU, context):
    """Keep assembler classification active between individual file loads."""
    with CPU.error_domain("ASSEMBLER"):
        return _assemble_input_files_impl(files, CPU, context)


def _assemble_input_files_impl(files, CPU, context):
    """Replay CPU24 source when final placement changes a jump encoding."""
    global FileLineData, UniqueID

    if CPU_PROFILE == "cpu24":
        initial_context = copy.deepcopy(context.__dict__)
        initial_line_data = copy.deepcopy(FileLineData)
        initial_history = copy.deepcopy(LocVarHist)
        initial_macro_stack = MacroStack[:]
        initial_macro_lengths = LastMLen[:]
        initial_unique_id = UniqueID

    seen_layouts = set()
    while True:
        end_address = 0
        for filename in files:
            end_address = loadfile(filename, end_address, CPU, GLOBALFLAG,
                                   filename, context)

        final_banks = context.CodeLabelBanks
        if all(final_banks.get(name, final_banks.get(symbol, source)) == emitted
               for name, symbol, source, emitted in context.JumpBankReferences):
            return end_address

        layout = frozenset(final_banks.items())
        if layout in seen_layouts:
            CPU.raiseerror("CPU24 jump sizes and code-bank placement did not converge")
        seen_layouts.add(layout)

        FilterLibraryExitCleanUp(context)
        context.__dict__.clear()
        context.__dict__.update(copy.deepcopy(initial_context))
        context.PreviousCodeLabelBanks = final_banks
        CPU.memspace.fill(0)
        FileLineData = copy.deepcopy(initial_line_data)
        LocVarHist.clear()
        LocVarHist.update(copy.deepcopy(initial_history))
        MacroStack[:] = initial_macro_stack
        LastMLen[:] = initial_macro_lengths
        UniqueID = initial_unique_id


def main():
    global CPU,  DebugOut, current_context



    context = AssemblerContext()
    current_context = context        # GLobal for the functions that are too deeep to pass context too.
    if CPU_PROFILE == "cpu24":
        context.define_macro("CPU24", "1", LAUNCHER_FILE, LAUNCHER_FILE, 0)
        context.MacroData["FAR_CODE_MODE"] = "0"
        context.MacroPCount["FAR_CODE_MODE"] = 0
    context.DEFMEMSIZE = MAXPHYSMEM if CPU_PROFILE == "cpu24" else 0x10000
    CPU = microcpu(0, context.DEFMEMSIZE)
    context.address = 0
    context.ActiveFile = "start.ld"
    context.LocalID = "main"
    context.LORGFLAG = 0
    context.SkipBlock = 0
    context.Remote = False
    context.watchword = []

    CPU.pc = 0




    ListOut = False
    skipone = False
    prpcmd = 0
    files = []
    OptCodeFlag = False
    BinaryOutFlag = False
    ExecutableOutFlag = False
    ExecutableMessage = ""
    load_offset_arg = None
    EXGCRenderFlag = False
    UseDebugger = False
    breakafter = ()

    histfile = os.environ.get(
        "CPU_HISTORY_FILE",
        os.path.join(os.path.dirname(os.path.abspath(LAUNCHER_FILE)), ".cpu_history"),
    )
    if HAS_READLINE:
        try:
            readline.read_history_file(histfile)
            # default history len is -1 (infinite), which may grow unruly
            readline.set_history_length(1000)
        except (FileNotFoundError, OSError):
            pass

        atexit.register(save_readline_history, histfile)
    atexit.register(FilterLibraryExitCleanUp, context)
    firstcmd=[]
    for i, arg in enumerate(sys.argv[1:]):
        if skipone:
            skipone = False
            if prpcmd == 1:
                current_context.watchword.append(Str2Word(arg))
                safeprint("New Watchword %s" % (current_context.watchword))
            if prpcmd == 2:
                breakafter.append(Str2Word(arg))
            if prpcmd == 3:
               firstcmd+=[arg]
            if prpcmd == 4:
                context.Monitor.append(Str2Word(arg))                
            if prpcmd == 5:
                ExecutableMessage = arg
            if prpcmd == 6:
                try:
                    context.TraceTailSize = int(arg)
                except ValueError:
                    safeprint("--trace-tail requires a positive integer", file=DebugOut)
                    sys.exit(1)
            if prpcmd == 7:
                load_offset_arg = arg
        else:
            if arg == "-d":
                context.Debug = min(context.Debug + 1, DBG_INTERNAL)
            elif arg == "-i":
                Skipone=True
                prpcmd=4                
            elif arg == "-l":
                ListOut = True
            elif arg == "-g":
                UseDebugger = True
                DebugOut=sys.stdout
            elif arg == "-q":
                context.QuietAssemblyOutput = True
                print("Quiet Mode:")
            elif arg == "-K":
                context.KeepDynamicLibraries = True
            elif arg == "-f":
                if not HAS_CPUCFUNC:
                    safeprint("Fast mode requires the optional cpuCfunc extension. Run make to build it.", file=DebugOut)
                    sys.exit(1)
                context.Fast = True
            elif arg == "-X":
                if not HAS_CPUCFUNC:
                    safeprint("Cross-check mode requires the optional cpuCfunc extension. Run make to build it.", file=DebugOut)
                    sys.exit(1)
                context.CrossCheck = True
            elif arg == "-c":
                OptCodeFlag = True
                safeprint("Optcode flag set")
            elif arg == "-O":
                BinaryOutFlag = True
            elif arg == "--exe" and CPU_PROFILE == "cpu24":
                ExecutableOutFlag = True
            elif arg == "--relocatable" and CPU_PROFILE == "cpu24":
                ExecutableOutFlag = True
                context.RelocatableOutput = True
            elif arg == "--load-offset" and CPU_PROFILE == "cpu24":
                skipone = True
                prpcmd = 7
            elif arg.startswith("--load-offset=") and CPU_PROFILE == "cpu24":
                load_offset_arg = arg.partition("=")[2]
            elif arg == "--exe-message" and CPU_PROFILE == "cpu24":
                skipone = True
                prpcmd = 5
            elif arg == "--trace-tail" and CPU_PROFILE == "cpu24":
                skipone = True
                prpcmd = 6
            elif arg == "--exgc-render" and CPU_PROFILE == "cpu24":
                if not HAS_CPUCFUNC:
                    safeprint("EXGC rendering requires the optional cpuCfunc extension. Run make to build it.", file=DebugOut)
                    sys.exit(1)
                EXGCRenderFlag = True
            elif arg == "--no_auto_bank" and CPU_PROFILE == "cpu24":
                context.AutoBank = False
            elif arg.startswith("--code-model=") and CPU_PROFILE == "cpu24":
                model = arg.partition("=")[2].lower()
                if model not in {"auto", "near", "far"}:
                    safeprint("--code-model must be auto, near, or far")
                    sys.exit(1)
                context.CodeModel = model
            elif arg == "-w":
                skipone = True
                prpcmd = 1
            elif arg == "-b":
                skipone = True
                prpcmd = 2
            elif arg == "-e":
                prpcmd = 3
                skipone = True
                UseDebugger = True
#                DebugOut=sys.stdout
            elif arg == "-h":
                help_text = (
                    "-d Debug Assembly and Run\n-d more debugging info.\n-l List Src\n"
                    "-g Run interactive debugger\n-K Keep generated dynamic library temp files\n"
                    "-q Quiet assembly-time P messages\n-c Hex Dump of Assembly\n"
                    "-O Binary Dump of Assembly\n"
                )
                if CPU_PROFILE == "cpu24":
                    help_text += (
                        "--exe Write an EXC01 executable\n"
                        "--relocatable Write an EXC02 executable with load-time fixups\n"
                        "--load-offset N Load an EXC02 at byte offset N in its banks\n"
                        "--exe-message TEXT Set its load-time message\n"
                        "--trace-tail N Dump the last N executed instructions on a fatal error\n"
                        "--exgc-render Explicitly render selected EXGC page after normal execution\n"
                        "--no_auto_bank Disable automatic function banking\n"
                    )
                help_text += (
                    "-w Add Watch Address to debug listing\n-b Set Breakpoint to debugger\n"
                    "-f Run with Fash Emulation\n-h help, this listing\n"
                    "-X debugging mode compare Python and C emulations\n"
                    "-e 'command' pass to debugger"
                )
                safeprint(help_text)
            elif arg[0] >= "0" and arg[0] <= "9":
                breakafter += (arg)
            else:
                files.append(arg)
#    Entry = 0
    if CPU_PROFILE == "cpu24":
        context.FarCodeMode = int(context.CodeModel == "far")
        context.MacroData["FAR_CODE_MODE"] = str(context.FarCodeMode)
        context.MacroPCount["FAR_CODE_MODE"] = 0
        if context.CodeModel == "near":
            context.AutoBank = False
        else:
            context.AutoBank = True
    maxusedmem = 0
    exc_loaded = False
    if skipone and prpcmd == 7:
        safeprint("ERROR: --load-offset requires an integer")
        sys.exit(1)
    exc_inputs = [filename for filename in files
                  if exc_magic(filename) in (EXC01_MAGIC, EXC02_MAGIC)]
    if ExecutableOutFlag and not files:
        safeprint("ERROR: executable output requires assembly source")
        sys.exit(1)
    load_offset = 0
    if load_offset_arg is not None:
        try:
            load_offset = int(load_offset_arg, 0)
        except ValueError:
            safeprint("ERROR: --load-offset requires an integer")
            sys.exit(1)
        if not exc_inputs:
            safeprint("ERROR: --load-offset requires an EXC executable input")
            sys.exit(1)
    if exc_inputs:
        if CPU_PROFILE != "cpu24":
            safeprint("ERROR: EXC executables require CPU24 mode")
            sys.exit(1)
        if len(files) != 1:
            safeprint("ERROR: an EXC executable must be the only input file")
            sys.exit(1)
        if ExecutableOutFlag:
            safeprint("ERROR: executable output requires assembly source")
            sys.exit(1)
        try:
            load_exc(files[0], CPU, context, load_offset=load_offset)
        except (OSError, ValueError) as exc:
            safeprint(f"ERROR: cannot load EXC executable: {exc}")
            sys.exit(1)
        maxusedmem = max(context.SegmentHighWater)
        exc_loaded = True
    else:
        maxusedmem = assemble_input_files(files, CPU, context)
        unresolved = FinalSymbolReport(context)
        if unresolved:
            safeprint("ERROR: refusing to execute with unresolved symbols")
            sys.exit(1)

    context.GlobalOptCnt = 0
    if context.TraceTailSize:
        if context.TraceTailSize < 1:
            safeprint("--trace-tail requires a positive integer", file=DebugOut)
            sys.exit(1)
        context.TraceTail = deque(maxlen=context.TraceTailSize)

    if len(files) == 0:
        # if no files given then drop to debugger for machine lang tests.
        # Default to common.mc to provide base macros
        maxusedmem = \
            loadfile("common.mc", maxusedmem, CPU, GLOBALFLAG, "common.mc",  context)
        unresolved = FinalSymbolReport(context)
        if unresolved:
            safeprint("ERROR: refusing to execute with unresolved symbols")
            sys.exit(1)
        
        UseDebugger = True
    if OptCodeFlag:
        # Write the 'compiled' code as a hex dump file.
        newfile = create_new_filename(files[0], "hex")
        f = open(newfile, "w")
        f.write("# BIN(%s,%s,%s\n. 0\n" % (files, CPU.pc, len(CPU.memspace)))
        toplimit = len(CPU.memspace)
        for i in range(len(CPU.memspace)-1, 1, -1):
            if CPU.memspace[i] != 0:
                break
            toplimit -= 1
        i = 0
        zerocount = 0
        while (i < toplimit):
            if (CPU.memspace[i] == 0):
                zerostart = i
                while (CPU.memspace[i] == 0 and i < toplimit):
                    zerocount += 1
                    i += 1
                if zerocount < 10:
                    # If zero count is < 10 then just print it out
                    for j in range(0, zerocount):
                        f.write("$$0x%01x " % 0)
                        if (((j + zerostart + 1) % 16) == 0):
                            f.write("# %04x - %04x\n" %
                                    (j + zerostart - 0xf, i))
                    zerocount = 0
                    continue
                else:
                    # More than 10 zerros, just set new '.' spot
                    f.write(
                        "\n# Skipping zero block size: 0x%04x\n. 0x%04x\n" % (zerocount, i))
                    zerocount = 0
                    continue   # We already inc'ed i so skip the common one.
            else:
                # Not a zero, so just write normally
                v = CPU.memspace[i]
                f.write("$$0x%02x " % v)
                if (((i + 1) % 16) == 0):
                    f.write("# %04x - %04x\n" % (i-0xf, i))
            i += 1
        f.write("\n#End Memory:\n")

        for gkey in context.GlobeLabels:
            if gkey in context.FileLabels:
                f.write("=%s %s\nG %s\n" % (gkey, context.FileLabels[gkey], gkey))
        f.write("\n# Set Entry:\n.ENTRY 0x%04x\n" % (context.Entry))
        f.close()
        sys.exit()
    if BinaryOutFlag:
        newfile = create_new_filename(files[0], "bin")
        f = open(newfile, "wb")
        limiter = len(CPU.memspace)
        for i in range(len(CPU.memspace)-1, 1, -1):
            if CPU.memspace[i] != 0:
                break
            limiter -= 1
        filler = 0x100 - (limiter % 0x100)
        safeprint("Writeing Binary Output from %s with spacer of %s" %
              (limiter, filler))
        for i in range(0, limiter):
            cval = ((CPU.memspace[i]) & 0xff)
            f.write(''.join(chr(cval)).encode('charmap'))
        for i in range(0, filler):
            f.write('\0'.encode('charmap'))
        f.close()
        sys.exit()
    i = 0
    SP = -1
    if not exc_loaded:
        if context.DataCopyBank is not None:
            copy_length = context.codehighaddress & 0xffff
            copy_base = context.DataCopyBank << 16
            CPU.memspace[copy_base:copy_base + copy_length] = CPU.memspace[:copy_length]
            context.SegmentHighWater[context.DataCopyBank] = max(
                context.SegmentHighWater[context.DataCopyBank], copy_length
            )
            context.TouchedBanks[context.DataCopyBank] = True
            context.DataSegments.add(context.DataCopyBank)
        if CPU_PROFILE == "cpu24" and not context.EntryExplicit:
            if context.LegacyEntry is not None:
                context.Entry = context.LegacyEntry
                context.EntryBank = context.LegacyEntryBank
            safeprint(
                "Warning: no .ENTRY directive; using legacy .ORG entry "
                f"{context.EntryBank:02x}:{context.Entry:04x}"
            )

        CPU.DS = context.InitialDS
        CPU.ES = context.InitialDS
        CPU.CS = context.EntryBank
        # A CS0 entry deliberately starts in cpu.py-compatible mode even if
        # the image also contains banked data or later code banks.  Its CS0
        # bootstrap selects DS/ES and enables Ring 1 with ADM when ready.
        CPU.SegmentMode = int(context.EntryBank != 0)
        CPU.pc = context.Entry

    if ExecutableOutFlag:
        newfile = create_new_filename(files[0], "exc")
        version = "EXC02" if context.RelocatableOutput else "EXC01"
        try:
            descriptors = write_exc(
                newfile, ExecutableMessage, CPU, context, relocatable=context.RelocatableOutput
            )
        except (OSError, ValueError) as exc:
            safeprint(f"ERROR: cannot write {version} executable: {exc}")
            sys.exit(1)
        safeprint(
            f"Wrote {version} executable: {newfile} "
            f"({len(descriptors)} Memory Segments)"
        )
        sys.exit()
    if context.Debug > 1:
        dprint(DBG_ASM,"Start of Run: Debug: %s: Watch: %s" % (context.Debug, context.watchword))
    if ListOut:
        # Keep the listing inside each 16-bit CS window.  maxusedmem is a
        # physical high-water mark and cannot be used as one flat CS offset.
        active_bank = context.CodeSegment
        context.CodeAddresses[active_bank] = max(
            context.CodeAddresses.get(active_bank, 0), context.address & 0xffff
        )
        old_cs = CPU.CS
        for bank in sorted(context.CodeSegments):
            code_end = max(
                context.SegmentHighWater[bank],
                context.CodeAddresses.get(bank, 0),
                context.Entry + 1 if bank == context.EntryBank else 0,
            )
            code_end = min(int(code_end), 0x10000)
            if code_end <= 0:
                continue
            CPU.CS = bank
            safeprint(
                f"\n===== CS{bank:02X} 0x0000-0x{code_end - 1:04X} =====",
                file=DebugOut,
            )
            DissAsm(0, code_end, CPU, skip_nops=True)
        CPU.CS = old_cs
    elif UseDebugger:
        debugger(firstcmd,context)

    else:
        if EXGCRenderFlag:
            CPU.start_exgc_display()
            cpuCfunc.EXGCAutoRefresh(CPU.memspace, True)

        try:
            CPU.evalpc(context, -1)
        finally:
            if EXGCRenderFlag:
                cpuCfunc.EXGCAutoRefresh(CPU.memspace, False)
                try:
                    CPU.render_exgc()
                finally:
                    CPU.stop_exgc_display()
if __name__ == '__main__':
    main()

    print("OK")
    if _fd is not None and HAS_POSIX_TTY and sys.stdin.isatty():
        try:
            new = termios.tcgetattr(_fd)
            new[3] = new[3] | termios.ECHO   # turn echo back on
            termios.tcsetattr(_fd, termios.TCSADRAIN, new)
        except termios.error:
            safeprint("TTY Error: Unable to restore echo")
############################################
