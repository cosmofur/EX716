# EXC01 executable format

EXC01 stores a finalized CPU24 memory image as a 512-byte header followed by
contiguous 512-byte payload sectors. Multibyte fields are little-endian.

## Header

| Offset | Size | Meaning |
|---:|---:|---|
| 0 | 5 | ASCII magic `EXC01` |
| 5 | 1 | Entry Memory Segment (initial `CS`) |
| 6 | 2 | Entry address |
| 8 | 1 | Initial `DS` (`ES` is initialized to the same MS) |
| 9 | 1 | Descriptor count, at most 125 |
| 10 | 4 × count | Descriptor table |
| following | variable | NUL-terminated ASCII loading message |
| remainder | variable | Zero padding through byte 511 |

Each descriptor contains a one-byte type, one-byte destination Memory Segment,
and a two-byte count of 512-byte sectors. Type 0 is a normal mixed code/data
image and type 1 marks a data-oriented image. Both load identically. Counts are
1 through 128, so every descriptor loads at offset zero and occupies at most
one 64 KiB Memory Segment. A Memory Segment may appear only once.

Payload sectors occur in descriptor order beginning at file offset 512. The
file has no trailing data: its size must be 512 plus 512 times the sum of all
descriptor sector counts.

## CPU24 usage

Assemble and write an executable beside the source:

```text
python3 cpu24.py --exe --exe-message "Loading program" program.asm
```

This creates `program.exc`. CPU24 recognizes EXC01 by its magic and executes it
without running the assembler:

```text
python3 cpu24.py program.exc
```

An EXC01 file contains no source map or symbols, so source-level debugger
features are available only when running the assembly source.

## EXC02 relocatable executables

Use `--relocatable` to assemble and write an EXC02 file. The host `cpu24.py`
loader can place the same file at different byte offsets without reassembling.

```text
python3 cpu24.py --relocatable program.asm
python3 cpu24.py --load-offset 0x0400 program.exc
```

The loader defaults to offset zero. A nonzero offset shifts all payloads by
that amount within their declared Memory Segments and adds it to the entry PC.
CS, DS, and ES keep their existing bank numbers. A payload must still fit in
its 64 KiB bank, including its sector padding. The loader rejects nonzero
offsets for EXC01 files, which carry no fixups.

EXC02 changes the magic to `EXC02` and adds a four-byte relocation count
after the existing descriptor table, before the message. At most 124 segment
descriptors fit. The relocation table starts at sector 1 and is zero-padded
to a sector boundary. The existing segment payloads follow it in descriptor
order. Each relocation record is five bytes and uses little-endian fields.

| Record offset | Size | Meaning |
|---:|---:|---|
| 0 | 1 | Descriptor index containing the word to patch |
| 1 | 2 | Byte offset of that word within its payload |
| 3 | 1 | Target descriptor index whose load base is added |
| 4 | 1 | Kind 0 for a 16-bit address, kind 1 for a near branch operand |

The assembler records 16-bit label operands, including forward references,
address aliases defined with `=`, and stored pointers. Plain numbers and
same-segment label differences remain constant. A kind 1 relocation requires
the same source and target descriptor. A far jump can use a kind 0 relocation
for its offset word because the current placement option keeps its bank
unchanged. Address-bearing byte and 32-bit fields and `.DATACOPY` are outside
this format version. Keep relocatable operands symbolic when writing macros.

The native DiskOS loader below accepts EXC01 only.

## Native DiskOS exec

`lib/exec.ld` provides a destructive native loader and a launcher-oriented
call/reload path:

```text
ExecFile(FileName, ArgCount, ArgVector):error
ExecCall(FileName, ArgCount, ArgVector, ReturnFileName):error
```

The supplied argument vector contains `ArgCount` near string pointers and does
not include `argv[0]`; the loader prepends `FileName`. Failure returns one of
the `EXEC_*` status constants. Success replaces the caller and never returns.

`ExecFile` succeeds by replacing the caller and never returns. `ExecCall`
prepares both its target and `ReturnFileName`, loads the target from reserved
MS 255, and reloads `ReturnFileName` when the target exits through the loader
gateway. It therefore also does not return directly to its original caller.

Stage 1 uses DiskOS to open each file, validate its EXC01 header and exact
file size, follow the complete extent chain, and construct a physical-sector
plan. Stage 2 runs from reserved MS 255, reads payload sectors through raw
disk operations, copies them into their destination Memory Segments, and
far-jumps to the entry point. MS 255 holds the active Stage 2
loader. A launcher that links `exec.ld` also carries that segment in its EXC01
payload; the loader consumes its payload sectors but deliberately does not
copy them over the active loader.

An `ExecCall` target is a callable program, not an `@END`-terminated image.
Include `exec.mc` and use `@ExecExit status` to exit. It pushes the 16-bit
status and far-jumps to the fixed resident-loader gateway at `255:0x0e00`.
The gateway stores the status, marks the continuation ARG1 block as returned,
and reloads the continuation image; it never returns to the child.

### ARG1 launch block

On entry to the replacement program, `ES` is 255 and `ES:0xfe00` contains one
512-byte launch area. Only the serialized portion is written; remaining bytes
are reserved. The executable starts with `CS:PC` and `DS` from EXC01.

| Offset | Size | Meaning |
|---:|---:|---|
| 0 | 4 | ASCII `ARG1` |
| 4 | 2 | Serialized size |
| 6 | 2 | `argc`, including synthesized `argv[0]` |
| 8 | 2 | Flags; bit 0 is set after an `ExecCall` child returns |
| 10 | 2 | Argument-offset table offset, currently 16 |
| 12 | 2 | String-area offset |
| 14 | 2 | Child exit status when flag bit 0 is set; otherwise zero |
| 16 | variable | `(argc + 1)` relative offsets; final entry is zero |
| following | variable | NUL-terminated argument strings |

At most 31 caller arguments are accepted, producing at most 32 entries after
`argv[0]` is added. The complete header, table, and strings must fit in 512
bytes. A C startup shim can copy these strings from ES into normal DS-relative
storage and then call `main(argc, argv)`.
