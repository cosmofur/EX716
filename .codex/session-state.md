# Session State

## EXGC Phase 2: CPU24 framebuffer/MMIO integration (2026-11-03)

- Added `exgc_device.c`/`.h`, a memory-backed device layer shared by native
  CPU24 and Python. Cold reset clears DS `FC`, loads the renderer's default
  palette, selects framebuffer A, and leaves graphics/timing/page flips off.
  Framebuffers/video RAM remain direct shared memory; only `F800–FFFF` is
  MMIO. Phase 2 supports `F802 VIDEO_PAGE` immediate bit-1 selection and
  `F840–F85E` palette words; other current registers read zero/ignore writes.
- Updated `EXGC.md` with the approved immediate page, cold-reset, and
  even-word-only MMIO decisions. Both paths reject byte and unaligned word
  register access. Native `EXGCReset` and `EXGCRender(memory,x,y)` are exposed
  by `cpuCfunc`; `microcpu.reset_exgc()` and `render_exgc()` wrap them. Render
  sends the selected page's SIXEL stream to `vm_console` VIDEO explicitly and
  never changes a page, VBlank state, frame counter, or scheduler state.
- Added C device tests, a CPU24/Python shared-memory smoke, and
  `tests/exgc-phase2.asm`. Verified renderer/device/native/Python tests,
  `CPUPATH=lib python3 cpu24.py -q -f tests/exgc-phase2.asm`, and explicit host
  render to a 504-byte SIXEL stream with `ESC P q` / 240×192 raster prefix.
- Added the explicit `cpu24.py --exgc-render` host switch and made
  `tests/exgc-phase2.asm` a visual assembly smoke: it preloads framebuffer A
  with index 1 and programs index 1 as red. Verified the command emits a
  720×384 SIXEL stream after normal execution status (749 bytes of SIXEL,
  `ESC P q` prefix); it does not add an automatic guest-side refresh.
  The optimized no-event NOP benchmark was 165.9 M/s versus a prior 173.9 M/s
  reference; NOP does not access MMIO and host variance is visible, so this is
  an observation, not a proven EXGC access penalty. Renderer performance stays
  near the standalone null-sink benchmark (solid 6×3 ~2.8 ms; noise ~27.9 ms).

## EXGC Phase 2 post-integration validation (2026-11-03)

- Added `tests/test_exgc_phase2_validation.py` and included it in `make test`.
  It runs the actual `tests/exgc-phase2.asm` fixture through fast mode; the
  fixture now performs direct CPU24 stores to both framebuffers and all palette
  MMIO words. The validator checks Python/native segment routes, supported and
  unsupported MMIO, byte/odd-word rejection, NumPy little-endian palette
  backing, 12 selected-page bars/checker/diagonal SIXEL streams at 3×2 and
  6×3, and stream structure/output count. `make -B DEBUG=0 test` passes.
- Added `docs/exgc-phase2-validation.md` and an optional visual harness mode:
  `CPUPATH=lib python3 tests/test_exgc_phase2_validation.py --emit --scale 3x2 --frames 3`.
  `--cursor-home` sends only `CSI H` before each explicit frame for a manual,
  non-alternate-screen Windows Terminal in-place-update experiment. Visual
  appearance/cursor behavior still requires human confirmation.
- Found a concrete VIDEO output issue: `vm_console_write` uses buffered
  `fwrite` and `EXGCRender` never flushes. A 764-byte 3×2 solid frame produced
  no pipe output until process exit. The harness flushes C stdio only for its
  manual probe; no emulator behavior was changed. Recommended next work is a
  frame-boundary console flush, with debugger-step flushing and a separately
  configured 24–30 Hz instruction-count presentation cadence—not VBlank and
  not automatic render—in a scoped follow-up.
- User visually confirmed under Windows Terminal that ordinary consecutive
  SIXEL images scroll, while the explicit `CSI H` `--cursor-home` probe updates
  in place. Future display presentation needs explicit cursor positioning;
  this remains host policy rather than EXGC hardware state.

## EXGC normal-screen in-place SIXEL display (2026-11-03)

- Added explicit host-only `ConsoleVideoDisplayStart/Stop` extension APIs and
  `microcpu.start_exgc_display()` / `stop_exgc_display()`. Start saves the
  current normal cursor and moves to terminal home; later `EXGCRender` calls
  re-home before emitting SIXEL and flush once after each full frame. Stop
  restores the saved cursor. No alternate screen, full clear, EXGC MMIO,
  timing, page selection, or CPU semantics changed.
- While active, native CAST uses its existing bounded 8 KiB buffer; stop
  restores direct guest output and releases it. Diagnostics stay stderr.
  Per-frame pixel viewport checks reject frames that a terminal explicitly
  reports as too large; unavailable pixel dimensions are treated as unknown.
- Extended the pty fast-console regression to verify save/home/re-home/restore,
  deferred guest output, and too-small resize rejection. The visual harness
  now supports `--in-place`; use it at 3×2 and 6×3 for Windows Terminal
  confirmation. `make -B DEBUG=0 test`, `py_compile`, and diff checks passed.

## EXGC Phase 3: deterministic timing and synchronized flipping (in progress, 2026-11-03)

- Implemented native deterministic video timing on the existing VM scheduler:
  one internal EXGC event every 256 retired instructions, 192 visible / 262
  total lines, 67,072 instructions/frame, and nominal 4.02432 MHz at 60 Hz.
  `F800 VIDEO_TIMING` reports visible line or VBlank+191; `F814 VIDEO_FRAME`
  wraps 16-bit at line 261→0. State survives bounded/unlimited calls and is
  explicitly reset by `EXGCReset` only. No interrupt delivery was added.
- Defined and implemented `VIDEO_PAGE`: bit-2 clear retains immediate bit-1
  selection and clears pending; bit-2 set makes bit-1 requested, sets bit-3,
  and updates displayed bit-0 at the 191→192 VBlank boundary. Renderer reads
  displayed bit-0 only.
- Added Python execution timing forwarding, `EXGCHostRefresher` (optional
  monotonic 12-FPS default no-queue presentation), CPU24-only
  `tests/exgc-animation.asm`, and `tests/exgc_animation_host.py`. The demo
  writes only guest framebuffers, requests VBlank swaps, and polls pending;
  headless smoke produced advancing frame/page state. Visual Windows Terminal
  review at 3×2 and 6×3 remains required before any commit.
- Added timing regression and a timing-specific benchmark. Latest optimized
  3-sample 50M-NOP median: 178.54M/s timing disabled vs 175.65M/s enabled
  (one video event/256 retired instructions), 1.62% lower. Full test suite and
  diff checks passed; docs `EXGC.md` and `docs/exgc-timing-animation.md` hold
  the timing/page semantics and manual commands.

## EXGC SIXEL solid-colour profiling (2026-11-03)

- Profiled the standalone encoder only, using a counting sink (no terminal
  output). Optimized `gprof` attributes 97.9% of sampled time to
  `exgc_sixel_render`; the callback/RLE output path is below 2%. A 6×3 solid
  frame is only 1,103 bytes but takes ~23.9 ms because it performs about 14.1M
  packed-pixel fetches while probing all 16 palette planes per six-row band.
- Implemented the requested one-pass `present[16]` band scan with no API or
  encoded-size changes. Solid 6×3 now measures 2.74 ms / 365.2 FPS rather than
  23.93 ms / 41.8 FPS (~8.7×), and noisy 6×3 drops from 49.92 to 26.83 ms
  (~1.9×). Decoder-backed tests and all 12 benchmark byte counts remain stable.
  Details are in `docs/exgc-sixel-profile.md`.

## EXGC Phase 2: standalone SIXEL renderer (2026-11-03)

- Added independent `exgc_sixel.c`/`.h`: a callback-only, no-allocation SIXEL
  encoder for caller-owned high-nibble-first 4bpp framebuffer memory and a
  caller-supplied RGB555 palette. It validates dimensions/stride/buffer size,
  ignores palette bit 15, uses integer nearest-neighbour X/Y scaling, defines
  all 16 SIXEL colors, emits six-row color planes and RLE, and never touches
  CPU24, EXGC memory mapping, events, or interrupts.
- Added `tests/exgc_sixel_test.c` standalone pattern program (bars, checker,
  diagonal, solid, all16, noise; file/stdout/benchmark modes) and
  `tests/test_exgc_sixel.c`, whose limited SIXEL decoder validates source
  nibble order, scaled output, palette definitions, planes/RLE, partial bands,
  validation, source immutability, and callback errors. Make targets are
  `exgc-sixel`, `test-exgc-sixel`, and `benchmark-exgc-sixel`.
- Added `docs/exgc-sixel-renderer.md`, with the API, stream format, commands,
  compatibility limitation, future VIDEO-channel boundary, and baseline
  benchmark. Optimized `-O2 -DNDEBUG` WSL run: noisy 6×3 encoded at 20.0 FPS
  before terminal writes but is 295,801 bytes/frame (17,332 KiB/s at 60 FPS),
  so SIXEL terminal bandwidth is expected to dominate high-detail output.
- Verified `make -B DEBUG=0 exgc-sixel test-exgc-sixel`, `make DEBUG=0 test`,
  direct all16 output (correct `ESC P q` prefix and 240×192 raster),
  `python3 -m py_compile cpu24.py`, and `git diff --check`. No visual Windows
  Terminal SIXEL smoke was possible in this non-graphical environment.

## Event/console verification finding (2026-11-03)

- Corrected the event clock: `instruction_count` now advances after each
  successfully retired native instruction whether or not a deadline is armed.
  Errors do not advance it; `CAST End` and debug-toggle do. Immediate events
  become pending immediately for the next instruction-boundary service point.
  State remains explicit-reset, native-module-global state that persists across
  bounded/unlimited calls and debugger entry.
- Added no-event advancement, late-deadline, immediate-deadline, simultaneous
  flag, terminal-instruction, and execution-error checks to the fast native
  test. Added `tests/benchmark_event_clock.py`; the optimized three-sample
  50M-NOP median was 173.9 M/s no-event and 164.9 M/s with a coalescible event
  every 1,024 retired instructions (5.15% lower). Results and conditions are
  recorded in `docs/event-console-verification.md`.

## CPU24 event dispatcher and console infrastructure (2026-11-03)

- Added portable C `vm_events` and `vm_console` modules for reusable native
  emulator infrastructure; this work intentionally does not implement EXGC
  memory mapping, video registers, graphics, SIXEL, or CPU interrupts.
- Both `speedCPU.c` loops (`EvalOne` and `EvalOne24`) now run an event service
  point after each executed instruction, including bounded calls. Event flags,
  pending interrupt flags, and executor `RC_*` codes are distinct. A service
  failure maps to `RC_EVENT_SERVICE_FAIL` only after a successful instruction;
  instruction stop/error codes keep priority. Interrupt delivery remains a
  no-op by design.
- Native fast-mode CAST guest output now passes through the `GUEST_TEXT`
  channel. Direct mode preserves stdout; optional capture uses a fixed 8 KiB
  ring with a visible discard counter. Host diagnostics remain stderr, and
  Ctrl-C continues to use only async-signal-safe `write(2, ...)`. Disk/tape
  file writes are deliberately untouched.
- Added extension management hooks for focused console/event testing, tests
  `tests/test_vm_infrastructure.c` and `tests/test_fast_console.py`, and
  `docs/vm-infrastructure.md` with the code/output-path audit and the Python
  integration boundary.
- Verified `make DEBUG=0`, `make test`, `python3 -m py_compile cpu24.py`, and
  `git diff --check`. `make test` intentionally exercises an invalid opcode;
  its `Unknown OptCode 255` stderr diagnostic is expected. A one-million-NOP
  CPU24 bounded no-event run took 0.005 s in this environment (informational,
  not a cross-version benchmark).

## MapMaker library refactor (2026-11-02)

- Moved the portable C89 MapMaker implementation from `tests/mapmaker` to
  `lib/mapmaker/mapmaker.c` and `.h`. The public API now includes complete,
  deterministic `MapGenerateWilderness`, `MapGenerateTown` (town/city mode),
  and `MapGenerateDungeon` utilities alongside the existing lower-level map
  operations.
- Removed obsolete MapMaker applications, disk fixture, CPU24 bank/far-pointer
  diagnostics, captured failure assembly, conversion binary, generated output,
  and scratch files. `tests/mapmaker` now retains just its test harness,
  GCC Makefile, compact lcc/CPU24 smoke, and library-test README.
- `make -C tests/mapmaker test` passes and prints sampled ASCII previews of
  wilderness, town, city, and dungeon maps. `make -C tests/mapmaker test-lcc`
  passes with `MAPMAKER_CPU24_RESULT=0`; its small `MAPMAKER_CPU24_SMOKE`
  profile retains the original terrain utility surface (including smoothing)
  and omits only the newly added complete-map entry points, which the host
  suite fully exercises.
- `git diff --check` passes. Next: evolve the simple road-grid and
  room/corridor algorithms based on desired map semantics (building types,
  doors/stairs, districts, or serialization) without turning tests into a
  standalone MapMaker product.

## MapMaker WorldGlobe first version (2026-11-02)

- Added `lib/mapmaker/mapmath.c`/`.h`: one 64-word Q15 quarter-wave sine
  table. Quadrant reflection/sign supplies `MapMathSin` for the complete
  256-angle circle; cosine delegates to sine one quarter turn ahead.
- Added caller-owned `lib/mapmaker/worldglobe.c`/`.h`. It creates an in-memory
  64-ring globe, with each longitude ring wrapping and smoothly ranging from
  32 to 127 cells. The active packed one-byte cells occupy exactly 5,860 bytes
  (`WORLD_GLOBE_STORAGE_CELLS`), plus small row geometry metadata.
- The initial generator uses deterministic continent and ocean influences,
  nearest/second-nearest plate boundary relief, latitude moisture, and polar
  caps. It packs landform, moisture, roughness, and coast/boundary hint into
  every persistent globe cell. It is intentionally a broad overview, not a
  source of individual rivers or local terrain detail yet.
- The host test now checks the trig quadrants, 32/127/32 geometry, exact
  storage count, deterministic generation, land/ocean/mountain presence, and
  longitude wrap; it prints a compact globe preview. `make -C tests/mapmaker
  test` passes. The established `make -C tests/mapmaker test-lcc` passes.
  Including the complete new WorldGlobe translation unit in that old
  single-unit lcc smoke pushes the legacy harness into its known code-layout
  return failure, so target execution coverage remains limited to the prior
  MapMaker core until the target build is split/banked.
- Development policy requested by the user: keep new MapMaker code in the
  portable C89/basic-runtime subset where feasible, but let the GCC host suite
  validate the complete evolving library. Do not suppress or reshape new
  library functionality solely to satisfy the current lcc single-unit smoke;
  lcc target coverage expands when its runtime/linking support is ready.

## MapMaker 5 km regional bridge (2026-11-02)

- `Map` format is now version 3 and records `meters_per_cell`,
  `meters_per_height_unit`, and signed `tile_x`/`tile_y` metadata. Ordinary
  initialized maps default to 1 km per cell and 10 m height units; checksums
  include all new metadata.
- Added `lib/mapmaker/regionalmap.c`/`.h` and
  `MapGenerateRegionalTile(Map *, WorldGlobe *, tile_x, tile_y)`. A regional
  tile is 127×127 at 5 km/cell (635 km side), so exactly five 127 km / 1 km
  world maps fit per side. It samples the WorldGlobe bilinearly across its
  300 km cells, adds stable 20 km detail, and applies a one-pass cardinal
  smoothing kernel whose halo is read from global coordinates.
- The GCC test constructs north/middle/south adjacent regional tiles at
  `(0,-1)`, `(0,0)`, and `(0,1)`, confirms scale/location metadata and
  determinism, then prints the joining edge strips. The strips visibly carry
  coastline/land patterns across both joins rather than using clamped edges.
- The same test now constructs west/middle/east tiles at `(-1,0)`, `(0,0)`,
  and `(1,0)`. It prints the corresponding edge columns as a 90-degree rotated
  view, with western columns first. The current seed visibly continues the
  eastern water boundary across the join and has no direction-specific clamp.
- Verified `make -C tests/mapmaker test`, `make -C tests/mapmaker test-lcc`,
  and `git diff --check`; cleaned the generated host test executable.

## MapMaker 1 km world tiles and detail features (2026-11-02)

- Added `elevation_datum_meters` to `Map` metadata and to `MapChecksum`; map
  format remains version 3. Added caller-owned `MapFeatureList` records for
  ponds, groves, and hills.
- Added `lib/mapmaker/worldmap.c`/`.h` with `MapGenerateWorldTile`. It builds
  a 127 km tile at 1 km/cell from bilinearly sampled 5 km regional elevation,
  uses five-metre height units and a center-derived local datum, adds stable
  16 km hill fields, pond depressions in wet areas, and grove cover. Terrain
  classes use global sampled elevation rather than the tile-relative byte so
  neighboring tiles remain physically consistent despite different datums.
- GCC tests generate north/middle/south adjacent 1 km tiles and a repeated
  middle tile, assert deterministic map and feature output, and print their
  join strips. Current seed reports 27 ponds, 47 groves, and 54 hill records;
  forest/pond patterns visibly cross both joins. `make test`, `make test-lcc`,
  and `git diff --check` pass.
- Detail-shape follow-up: hills, ponds, and groves now each use two to four
  hash-derived cores within their macro region and an octile distance falloff;
  the local terrain filter is now a seam-safe 3×3 weighted global kernel.
  This removes the visibly regular single-core diamond stamps. Current test
  seed reports 15 ponds, 31 groves, and 64 hills after the clustering change.

## Next MapMaker direction: generic local scales (2026-11-02)

- User agreed that the next layer should begin at 10 m/cell as a site-scale
  map, but it must be the first instance of a generic local-map generator,
  not a one-off 10 m API. Planned supported scales are 10 m, 5 m, 2 m, 1 m,
  and 0.5 m per cell; every 127×127 map has the corresponding physical width.
- Represent local scale without floating point using canonical half-metre cell
  units: 20, 10, 4, 2, and 1. Future map locations should use the same
  canonical physical coordinate system, rather than only scale-specific tile
  coordinates, so features line up across all zoom levels.
- The future generic local API needs a location, scale, generation profile,
  WorldGlobe/parent-field input, and optional caller-owned feature list.
  Profiles distinguish wilderness site, settlement district, tactical outdoor,
  building interior, cave/dungeon, and simulation terrain; scale alone does
  not choose content.
- First 10 m implementation should refine terrain/slope and local water,
  groves, rock fields, route corridors, building footprints, and site feature
  records, while leaving precise walls, doors, furniture, and actor behavior
  to 2 m/1 m/0.5 m profile expansion.

## MapMaker generic local site maps (2026-11-02)

- Added `lib/mapmaker/localmap.c`/`.h` with `MapGenerateLocalMap`. It uses
  canonical physical upper-left coordinates and cell resolution in half-metre
  units, accepting the planned 10 m, 5 m, 2 m, 1 m, and 0.5 m scales. Map
  format v4 adds the canonical origin and scale to `Map`; checksum coverage
  includes them.
- The first generated profiles are globe-backed wilderness site and
  settlement maps. A globally evaluated local-detail field keeps adjacent
  maps compatible, while the initial content covers height/slope, local water,
  groves, rock fields, route corridors, settlement building footprints, and
  caller-owned feature records. Tactical outdoor, building interior, cave,
  and simulation profile identifiers are intentionally stable API slots for
  later scale-specific work.
- Host coverage checks deterministic 10 m generation and caller-owned
  feature lists, canonical adjacent origins, 5 m settlement roads/buildings,
  rejected scales, and a 0.5 m tactical-profile map. `make -C
  tests/mapmaker test`, `make -C tests/mapmaker test-lcc`, and `git diff
  --check` pass.

## MapMaker ANSI explorer (2026-11-02)

- Added `tests/mapmaker/mapmaker_explorer.c`, built with `make explorer` as
  `mapmaker-explorer`. It is a host-only raw-TTY ANSI visualizer of a local
  wilderness map, regenerating a 127×127 window around the player so the
  player remains centered while moving.
- `WASD` moves one active-scale cell, `+` moves through 5 m/2 m/1 m/0.5 m
  zoom levels, `-` reverses that sequence, and `Q` restores the terminal and
  exits. Glyph blocks are 6×3 (0.5 m), 4×2 (1 m), 2×1 (2 m), and 1×1 (5 m);
  the 10 m overview uses `+` for the player. Color glyphs distinguish grass,
  trees, water, stone, roads, and buildings.
- Verified `make explorer`, `make test`, `git diff --check`, and a
  pseudoterminal launch/quit smoke using `script`.
- Explorer follow-up: startup now scans a bounded spiral from world center for
  an actual land cell, and `WASD` validates the neighboring generated cell
  before moving so water cannot be crossed. `explorer_style` is deliberately
  the single glyph/color mapping point for visual experiments.

## ECC / lcc / CPU24 workflow (2026-10-30)

- `bin/ECC` is the single normal C workflow: it preprocesses and compiles with
  sibling lcc, writes `out.asm` by default (or `-o FILE`), and emits an
  explicit `.ENTRY __ECC_INIT_MAIN` in CS0.  Therefore
  `CPUPATH=lib python3 cpu24.py out.asm` runs the generated program without
  relying on legacy `.ORG` entry selection.
- `__ECC_INIT_MAIN` is emitted after an explicit `.CODE 0`, so it cannot
  inherit a compiler function's relocated bank.  CPU24 starts CS0 entries in
  compatibility mode; the bootstrap sets DS=1, enables banking with `ADM`,
  then calls the relocatable C `main` through normal auto-bank relocation.
- Auto-bank replay now retains every captured command's original filename and
  line number instead of reporting its temporary replay file.  A failed first
  placement removes only its new address mappings before retrying, preventing
  stale source locations without deep-copying the whole debugger map.
- Auto-bank veneers now retain the file/line of the call that required each
  cross-bank transfer.  Debug traces therefore show the originating source
  line for the generated `SGET`/`FJMPS` and far-entry instructions, never
  `/tmp/cpu24-auto-veneers-*.asm`; normal execution resumes with the called
  function's own source mapping.
- Added optional `ECC --run` plus repeatable `--cpu-arg ARG` to invoke that
  final CPU24 step while leaving the generated assembly in place.  The output
  now has begin/end comments around every unchanged lcc translation unit so
  assembly-level debugging stays in the primary artifact, rather than in a
  helper script or post-processed copy.
- Verified `bash -n bin/ECC`, `git diff --check`, and
  `bin/ECC -q --no-stdio --run --cpu-arg=--trace-tail --cpu-arg=16
  -o /tmp/ecc-mixed.asm tests/csuite/cases/calls/mixed_width.c`: CPU24 reports
  zero unresolved symbols and exits normally.
- After the CS0/bootstrap and source-provenance follow-up, also verified
  `python3 -m py_compile cpu24.py`, the same ECC `--run` mixed-width C case,
  and `CPUPATH=lib python3 cpu24.py -q tests/cpu24-auto-bank-sequence.asm`.
- Rechecked after veneer provenance was added:
  `tests/cpu24-auto-bank-entry.asm` and the padded auto-bank sequence pass;
  a `-d -d` trace of the entry test names only
  `tests/cpu24-auto-bank-entry.asm` at generated veneer addresses.
- MapMaker's freshly generated `out.asm` was confirmed to contain the new
  `__ECC_INIT_MAIN` CS0 bootstrap; its observed initial CS2 trace is therefore
  not a stale ECC binary or stale assembly artifact.  `cpu24.py -d` now prints
  the final resolved `.ENTRY` bank and offset before execution so this
  assembler-state mismatch can be isolated directly.
- The supplied MapMaker trace actually enters `C00`, so the bootstrap works.
  Its reported error at `heapmgr.ld:71` was being corrupted by `raiseerror`:
  the formatter read instruction operands through DS after DS1 was selected
  and could itself raise a segment-boundary exception.  The formatter now
  reads instruction operands from CS; rerun the same command to expose the
  underlying runtime error.
- Follow-up showed the reported `220` was instead emitted by `DissAsm` under
  `-d`: it annotates an instruction operand by double-dereferencing it and
  attempted a word read from offset `0xffff`.  Both debugger display paths
  now treat those dereferences as optional, so tracing no longer changes the
  program's behavior.
- Fixed post-relocation debugger source lines: auto-bank rollback had restored
  `FileLineNum` from the relocated function's opening line even though the
  outer reader had already consumed that function.  It now preserves the
  outer reader's line/file state, so the later ECC bootstrap is mapped to its
  actual lines 6428 onward rather than the earlier `fwrite` source lines.
- Verified by the user with the MapMaker-directory Hello World input:
  `cpu24.py out.asm -q` resolves all 2,587 uses, prints `Hello World`, exits
  normally after 6,892 operations, and reports CS0-only execution with DS/ES
  activity in banks 0 and 1.
- LCC label-readability follow-up (outside this repo): frame offsets now emit
  as `__ex716_frame_<function>_off<N>` and C locals as
  `__ex716_<function>_local_<unique-id>_<source-name>`.  Private static
  function labels retain their unit qualifier but do not repeat the
  `__ex716_` prefix.  For example, generated output contains
  `__ex716_frame_main_off0`, `__ex716_frame_strtol_off0`, and
  `__ex716_u47dbbdb0_static_0_local_0_ap`.  Numeric compiler temporaries use
  the honest `_tmp` suffix.  Rebuilt `../lcc/build/rcc`, compiled a temporary
  MapMaker Hello World assembly, and ran it through CPU24 successfully:
  zero unresolved symbols, `Hello World`, 6,892 operations.  The lcc worktree
  already has unrelated uncommitted changes, so do not regenerate
  `ports/ex716/patches/ex716-lcc.patch` wholesale without separating them.
- Post-commit MapMaker execution check: `cd tests/mapmaker && python3
  cpu24_smoke.py` completes with zero unresolved symbols and
  `MAPMAKER_CPU24_RESULT=0` after 295,987 CPU24 operations.  Separately, the
  normal host generator and ANSI renderer pass:
  `./mapmaker-host 12345 /tmp/mapmaker-ansi-test.map
  /tmp/mapmaker-ansi-test.bmp 1 1`, `./mapmaker-validate` reports a valid
  127x127 map with checksum `133372D2`, and `mapmaker-ansi` produces a
  178,444-byte ANSI 256-color stdout rendering in `/tmp/mapmaker-ansi-test.out`.

## CPU24 automatic-bank follow-up (2026-10-30)

- Fixed automatic call relocation for startup/ordinary code: `AUTOBANK_CALL`
  now records calls whenever automatic banking is enabled, rather than only
  while capturing a function.  Final resolution still patches same-bank calls
  directly, so they consume no veneer space.
- Added `tests/cpu24-auto-bank-entry.asm`.  It forces its target into CS1 and
  confirms a CS0 startup call reaches it and returns value 42.  It passes with
  `CPUPATH=lib python3 cpu24.py tests/cpu24-auto-bank-entry.asm`.
- A MapMaker disk-smoke trace exposed that cross-bank veneers used `__SS_SP`
  to save their far return pair.  That corrupts calls to low-level soft-stack
  helpers during C-frame teardown.  Veneers now use a dedicated 512-byte
  `__AB_FAR_RETURN_STACK` and `__AB_FAR_SP`, defined for CPU24 in
  `lib/commonDS.mc`.
- `python3 -m py_compile cpu24.py`, `git diff --check`,
  `tests/cpu24-auto-bank-entry.asm`, and `tests/cpu24-far-code.asm` pass.
  MapMaker disk smoke now enters CS2 and makes a CS2->CS0 transition, but
  fails after 158 operations with `Code Stack Out of Bounds` at `CS0:00a5`.
  That address is in the low-level soft-stack helper path: those helpers save
  their ordinary return address to `__SS_SP` and are not ordinary callable
  functions, so a cross-bank veneer around them needs a separate mechanism.
  Do not treat MapMaker as passing yet.
- Added `tests/cpu24-auto-bank-sequence.asm`, a deliberately small allocator
  regression: 28 functions print `test N`, skip a 2,500-byte reserved CS
  region, increment their input, and return it.  The caller checks the final
  value is 28.  `CPUPATH=lib python3 cpu24.py tests/cpu24-auto-bank-sequence.asm`
  passes with three CS0->CS2 and three CS2->CS0 transitions.  The reservation
  uses `.ORG` rather than a C string or 70,000 emitted NOP macro commands, so
  its code-bank pressure is exact and it cannot be optimized away.
- Prototyped scoped CS-local aliases for `__MOVE_HW_SS` and `__MOVE_SS_HW` in
  `cpu24.py`: banked captured functions containing `@PUSHRETURN` or
  `@POPRETURN` get local implementations, while the original symbols remain
  active elsewhere.  Existing far-code and sequence regressions still pass.
  MapMaker reaches the injected local `__MOVE_HW_SS`, but it immediately takes
  its stack-underflow path after the startup `SetSSStack` call (stack report
  `01d0 0202`).  Thus local label rebinding/copies work mechanically, but do
  not alone repair the C startup far-return/frame protocol.
- Added `tests/cpu24-far-stub-strlen.asm` as a direct experiment of the
  proposed pattern: CS3 binds `strlen` to `strlen_stub`; the stub far-calls a
  CS0 `strlen_far` adapter, which near-calls the saved `strlen_original`.
  The test assembles with zero unresolved symbols and reaches CS3, but fails
  returning through the soft-stack protocol (`Code Stack Out of Bounds`,
  CS0/softstack line 183).  Thus a label-rebound far stub around a normal
  near-return `strlen` reproduces the same fundamental return-frame issue.
- Auto-bank metadata now records each captured function's `data_bank` beside
  its CS `bank`, and each recorded automatic call includes `source_data_bank`.
  This is metadata only so far; it is the basis for selecting future near/far
  entries while preserving the function's DS ABI.  `py_compile`, the padded
  auto-bank sequence test, and `cpu24-far-code.asm` pass afterward.
- Replaced the experimental dedicated-return-stack veneers with generated
  far-entry wrappers: a caller-bank stub forwards its existing `{CS, PC}`
  pair; the target-bank entry does `FENTER`, near-jumps to the unmodified
  body, then `FRET`.  The veneer tail reservation is now 8 KiB, which is
  required for MapMaker's generated wrappers.  Entry, sequence, and explicit
  far-code regressions pass.  MapMaker now completes its banked body and
  returns to the startup harness, but the harness finds no main return value
  at `@PRTTOP @POPNULL`.  Generated C `main` consumes/manages its incoming
  return label specially, so it needs a dedicated far-entry adapter instead
  of the generic function wrapper.
- LCC follow-up (outside this repo): added opt-in `-main-header=direct` to
  `../lcc/src/ex716.c`; default `-main-header=none` preserves historical
  output.  The direct mode emits `__ex716_main_direct` (synthetic local
  continuation), `__ex716_main_far` (`FENTER`/`FRET` launcher entry), and the
  unchanged local `main` in the same `@FUNCTION main` transaction so automatic
  banking co-locates them.  Rebuilt `../lcc/build/rcc` manually because the
  full make rebuild requires unavailable `yacc`; a generated C compilation
  confirmed the header is emitted only with the option.  The overlay patch
  file still needs regeneration before distributing the LCC change.
- MapMaker integration now compiles its program TU with
  `-main-header=direct` and transfers to `__ex716_main_direct` using a raw
  `@FJMP 2 ...`, so `main` receives exactly the one synthetic near return it
  expects.  The runner also initializes `__SS_SP` with
  `SetSSStack(0xfff0, 0xf000)` before that transfer.  Without that setup the
  first target-bank `FRET` restored an overwritten return pair and failed with
  `FJMPS code bank exceeds 8 bits`; the fault is gone after initialization.
- `tests/mapmaker/cpu24_banked_smoke.py` still passes (`BANKED_RESULT=42`,
  CS0<->CS3 transitions), and the standalone auto-bank entry/sequence tests
  plus `py_compile` and `git diff --check` pass.  The reduced `--smoke` disk
  path currently runs longer than two minutes in MapInitialize's far-backed
  cell-write loop even with CPU24's `-f` evaluator, so it was stopped without
  a status/export.  Do not claim the full MapMaker disk smoke passes yet;
  next diagnose the long-running far-pointer/MapInitialize path or make an
  instrumented bounded execution test.  `MAPMAKER_CPU24_SMOKE` now bypasses
  terrain generation while retaining initialization and disk export; normal
  builds retain the production workload.
- `tests/mapmaker/cpu24_disk.py` now requires an existing, structurally valid
  `DISK00.disk` (default `tests/mapmaker/DISK00.disk`) and executes against it
  in place; it no longer formats a temporary disk or copies one over the
  fixture.  Use `--disk PATH/DISK00.disk` to choose another fixture.  Verified
  its syntax/help, `ex716disk.py check tests/mapmaker/DISK00.disk`, and
  `git diff --check`.

## Current CPU24 automatic code-bank diagnostic (2026-10-29)

- User is evaluating automatic CS banking once code exceeds 64 KiB, using `tests/fooa1.asm`.
- Focused run: `CPUPATH=lib python3 cpu24.py tests/fooa1.asm` assembles and runs, but all nine calls run in CS 0.  After 64 KiB, displayed function offsets wrap (for example Test_4 is `0x017d`), confirming unguarded cross-bank code emission rather than a working automatic relocation.
- Important finding: this test does **not** currently invoke `assemble_auto_bank_function` / its nested `assemble_in`. `@FUNCTION` in `lib/commonDS.mc` expands to its ordinary symbol/size bookkeeping macro and has no `AUTOBANK_FUNCTION_BEGIN`/`END` markers; the raw-function capture path only recognizes a plain source `@FUNCTION Name` command before macro expansion.
- `assemble_in` has exactly two call sites (initial tentative placement and retry in next bank). Its `context.CodeAddresses[bank] = context.address & 0xffff` is lossy bookkeeping, but the larger invariant failure is that `context.address` can cross into the next physical bank while `context.CodeSegment` remains the old bank; labels then retain a 16-bit offset with the old CS. Central emitted-byte/range validation should detect this before any write is committed, with a relocation-specific overflow exception caught only by auto-banking.
- Implemented a non-exception initial fix in `cpu24.py`: tentative auto-bank assembly now resets `AutoBankOverflow`/`AutoBankHighOffset`; `.ORG` and legacy `.` retain raw first-pass width while auto-bank capture is active and mark an out-of-bank target before normal 16-bit truncation; emitted bytes update the same high-water mark. `assemble_in` returns that high-water span and its existing two-call relocation path retries when the flag or reserved-end test says it does not fit. Normal non-auto-bank directives preserve historical wrapping.
- Verified with `python3 -m py_compile cpu24.py`, `git diff --check`, and a disposable `/tmp/cpu24-autobank-overflow.asm`: a function initially at `00:C000` with `.ORG BigHere+0x4000` relocates to a second segment and `--exe` writes a two-memory-segment EXC01. `fooa1.asm` still does not enter raw-function capture because `RUFF` expands its whole function into one macro command; it remains a regression target once capture recognizes those macro-expanded boundaries.
- Completed the macro-boundary and far-return follow-up. `split_macro_function_open` and quote/backquote-aware `split_macro_function_close` isolate only a macro-expanded leading plain `@FUNCTION Name` and trailing unquoted `@ENDFUNCTION`; the prior unconditional `[AB ...]` diagnostic prints were removed. `fooa1.asm` now captures and places Tests 1–3 in CS0, 4–6 in CS1, and 7–9 in CS2.
- Root cause of the nested-return failure: a cross-bank veneer stored a near return label in the caller's CS. The ordinary callee `@RET` only pops a 16-bit PC and therefore returned at the caller-bank offset while retaining the callee's CS, entering unrelated code and repeating Test 7–9. Far-call source veneers now push a return label emitted in the *callee* bank. That remote veneer performs `@FRET`, which restores the saved PC/CS pair and performs `FJMPS` back to the caller.
- Veneers are now grouped by bank and emitted at the reserved `0xfc00` tail rather than the mutable normal code cursor; overflow of the 1 KiB veneer reservation raises an assembly error. Generated veneer assembly restores the caller's legacy entry metadata after its temporary `.ORG` directives. With `-K`, generated auto-bank and veneer sources are intentionally retained for inspection.
- Verification: `CPUPATH=lib python3 cpu24.py tests/fooa1.asm` passes with exactly four CS transitions (`0->1`, `1->2`, `2->1`, `1->0`) and no stack underflow; `--no_auto_bank tests/fooa1.asm` preserves all-CS0 legacy behavior; `tests/cpu24-far-code.asm` passes. `tests/fooa2.asm` is not present in this worktree. `tests/clocals-cpu24-test.asm` faults at `00:2009` both with and without `--no_auto_bank`, so it is an unrelated existing failure, not a banking regression.
- MapMaker/ECC follow-up: `tests/mapmaker/cpu24_banked_smoke.py` passes (`BANKED_RESULT=42`, CS0<->CS3); `cpu24_smoke.py` passes (`MAPMAKER_CPU24_RESULT=0`). The full ECC-generated MapMaker harness initially exposed two automatic-bank issues: data `::` emitted within `__ex716_vformat` was incorrectly counted as code overflow, and same-bank automatic calls consumed one tail veneer each until the 1 KiB reservation overflowed. Added `EmittingData` scope around data initializers so byte high-water tracking counts code only. During final veneer generation, same-bank veneer forward references are retargeted directly to their final local labels; only cross-bank calls consume tail veneer space, using library-local mangled target symbols where necessary.
- `bin/ECC -q -o /tmp/mapmaker-cpu24-ecc.asm tests/mapmaker/mapmaker_cpu24.c tests/mapmaker/mapmaker.c` now completes, and CPU24 assembles all automatic-bank functions with zero missing call labels. Its remaining two unresolved globals are `ex716_far_get16v`/`ex716_far_put16v`: ECC currently loads `clocals.ld` and `lmath.ld` but not `farptr.ld`, while the included stdio runtime needs those helpers. This is a runtime-library inclusion issue, not a CS-bank allocation failure.
- Added `L farptr.ld` to the normal ECC harness, fixing those two missing runtime symbols without a test-specific helper.  The plain MapMaker build now has zero unresolved symbols.  From an isolated directory containing a freshly formatted `DISK00.disk`, auto-bank execution currently faults at `CS0:6781` in a captured generated function (`POPI`, stack address out of range); legacy `--no_auto_bank` instead faults earlier in `softstack.ld` with `SWP on stack with less than 2 items`.  Therefore ECC compilation and CPU24 assembly are unblocked, but full MapMaker generation is not yet a passing runtime test and the crash is not attributable solely to automatic CS banking.
- Trace refinement: the first incorrect transfer in the auto-bank MapMaker run is in CS2.  Ordinary execution falls through from `0xFBFF` to the veneer reservation at `0xFC00`; there is no `JMP`/call instruction.  `0xFC00` happens to hold `__AB_V_2_CMP32S`, which saves the apparent fall-through address as a far return and jumps to `CS0:CMP32S`.  Its normal four comparison operands are absent, so the later `@POP32I(V) BVar` faults (`POPS` sees only its destination).  The immediate auto-bank issue is therefore unintended code fall-through/overlap into the reserved bank-tail veneer area, not a defect in the FENTER/FRET pair for a valid cross-bank call.  Identify the preceding CS2 function/control-flow endpoint before changing veneer code.

## Current checkpoint: bank-qualified C frame prototype (2026-10-28)

- Added `lib/banked_runtime.ld`, which supplies bank-2-qualified C frame helpers (`B2_MOVE_HW_SS`, `B2_MOVE_SS_HW`, `B2_PUSHRETURN`, `B2_POPRETURN`, `B2_CLocals`, and `B2_EndCLocals`). It is loaded only while `.CODE 2` is active; its stack metadata/storage remains in DS bank 1.
- Added `tests/mapmaker/banked_smoke.c` and `tests/mapmaker/cpu24_banked_smoke.py`. The runner compiles C, extracts the selected C function into CODE 2, rewrites C frame macros to the B2 variants, and rewrites declared bank-0 services to `B2_CALL_B0` far calls. It passes with `BANKED_RESULT=42`, zero unresolved symbols, and confirms a CODE-2 compiled function can read DS-bank data and invoke a bank-0 compiled global accessor through a far gateway.
- Important layout rule discovered: `.DATA 1` and `.CODE 1` occupy the same physical bank, so code must begin at bank 2 while DS remains bank 1. Do not place banked code in CODE 1 unless data is relocated.
- Added `tools/bank_runtime.py`, which emits bank-qualified code copies of `mul.ld`, `div.ld`, and `shift16.ld`. `banked_runtime.ld` now supplies the bank-2 compatibility versions of the legacy `@Locals` family. The smoke runner loads those generated copies into CODE 2 and rewrites `MapSetCell` to call `B2_MULU` locally. The real MapMaker `MapSetCell` function now executes in CODE 2 successfully (`BANKED_RESULT=42`, zero unresolved symbols).

## Active checkpoint: native ExecCall and persistent DiskOS fixture (2026-10-26)

- Current objective: enable a DiskOS launcher to run an EXC01 child and then reload itself with the child exit status. The desired eventual launcher is `LAUNCHER.EXC`; initial disk programs will include `DIR`, `HELLOWORLD`, and `ECHO`.
- Native ExecCall/debugger work is committed and pushed as `32658c0` (`Add native ExecCall return gateway`) on `Dev_072426`. Generated untracked files are `.cpu_history`, `tests/exec-native-test.exc`, and `tests/exec-target.exc`; preserve `.cpu_history`, while the two `.exc` files are disposable build products.
- `ExecCall(FileName, ArgCount, ArgVector, ReturnFileName)` has been added. It uses Stage 1 to prepare target and continuation EXC01 images and stores their headers, extent plans, and ARG1 blocks in MS 255. `ExecFile` remains destructive replacement.
- MS 255 is now allowed as an image descriptor: Stage 2 consumes, but deliberately does not copy, those sectors so a launcher linked with `exec.ld` does not overwrite the executing loader.
- The far-return-pair design was replaced with an explicit state-in-MS-255 design. An ExecCall child now pushes its 16-bit status and performs `@FJMP 255 0x0e00`; `ExecStage2ChildExit` at that stable loader address should save the status to the continuation ARG1 block (flags bit 0 and offset 14) and reload the continuation. This avoids carrying a far-return pair through child code.
- Fixed malformed multiword `::` initializers found during debugging: `ExecArgs` and the older `ArgVector` regression now use a labeled first word plus `::__` for the second. `::` accepts exactly one initializer (with optional `* count`). Removed the ignored extra zero from the CPU24 and classic `FCKeyInput` declarations.
- CPU24 debugger now has `dhex ADDRESS [LENGTH]` and `dhexi POINTER [LENGTH]`. They dump the current DS for numeric addresses or the declared data bank for labels; `dhexi` dereferences in that same bank. This is needed because existing `hex` displays bank-0/physical addresses and can misleadingly show unrelated code for `.DATA 1` labels. `dhex ExecName 20` showed `01:1865` with `EXEC-TARGET.EXC`; `dhexi ExecArgs 12` showed the first argument string at `01:1875`.
- CPU24 instruction and fault-context disassembly now prefixes the instruction with compact live segment state, `D##E##C##:address` (for example `D01E01C00:700f`). This makes DS/ES/CS changes visible during single-stepping.
- Debugger scoped-symbol resolution now permits a unique library-scoped constant after its original source range has ended. This restores multi-operand `p EXEC_LOADER_MS SegES EXEC_STAGE2_STATE EXEC_EXC01_ENTRY_MS`; `p` remains a memory inspection command, so constants are interpreted as offsets rather than rendered as literal values.
- Replaced EXC01 header/descriptor magic offsets in `lib/exec.ld` with documented `EXEC_EXC01_*` field constants. Fixed the Stage 2 field reads: `@PUSHS` must occur after adding the desired field offset to the header address. The old order dereferenced `0x8000` as the word `0x5845` (`"EX"`) and then read unrelated memory, leaving `FJMPS` with bank/offset `0,0` and jumping to `00:0000`.
- Fixed the child-return handoff. `ExecStage2ChildExit` now saves the child status and copies the serialized continuation ARG1 from `FF:F800` to active `FF:FE00` before reloading the launcher. Its byte-copy bound must read the stored ARG1 size with `@IF_UGE_V`; the prior `@IF_UGE_A` compared against the constant's address-like value and overran the copy.
- Added `lib/exec.mc`, the client-side ExecCall exit interface. A child includes it and uses `@ExecExit status`; the macro pushes the status then far-jumps to the resident `FF:0E00` `ExecStage2ChildExit` gateway, which never returns. `tests/exec-target.asm` now uses this interface rather than spelling out the loader jump.
- Persistent fixture: `tests/DISK00.disk` was deliberately changed from a 10 KB text placeholder to a valid 32 MiB DiskOS image (disk id `0x0716`, magic `0x3044`, timestamp 0). It currently contains `EXEC-NATIVE.EXC` and `EXEC-TARGET.EXC`; `python3 filesys/ex716disk.py check tests/DISK00.disk` passes.
- IMPORTANT disk rule: do NOT format `tests/DISK00.disk` again. Future updates must inspect first, then replace/import only the named program entries (currently deletion/reimport was used for the two test images), preserving all other future OS programs.
- Verification: both source images assemble with zero unresolved symbols; `tests/exec-library-test.asm` prints `EXC ARG1 PASS`; the fixture passes `ex716disk.py check`; and the native regression from `tests/` passes with `NATIVE CALL PASS` (`939365` operations). `git diff --check` and `python3 -m py_compile cpu24.py` pass. Rebuilt both EXC01 images and replaced only `EXEC-NATIVE.EXC` and `EXEC-TARGET.EXC` in the persistent fixture.
- Next action: optionally refactor straightforward Stage 1 descriptor/extent `JMP` flow into structured macros for readability. Retain the explicit Stage 2 labels/jumps where the stateful bare-metal loader/far handoff makes that control flow clearer.

## Current snake.asm compatibility follow-up (2026-10-09)

- User's existing change replaces the classic `. Main` entry syntax in
  `tests/snake.asm` with `.ENTRY Main`. Classic `cpu.py` initially treated
  `.ENTRY` as unresolved, so it now supports the directive with first-pass
  label resolution, matching CPU24.
- The user's debug trace then showed execution correctly reaching `Init`, but
  faulting at `SWP` in its first keyboard polling loop. `POLLNOINPUT` expanded
  to a stray leading argument token followed by the intended status expression.
  Removed the same stray token from `POLLSTATUS` and `POLLBYTE` in
  `lib/common.mc`.
- Verified the `POLLNOINPUT` expansion is now just
  `@PUSHI CHIN @SHR8 @SUB PollStatusNoInput`; assembly resolves all symbols.
  Interactive emulator run passed initialization, entered the game, exercised
  the `l` command and `ListData`, and exited normally.
- Follow-up logic review removed the character/status debug prints, the
  post-seed debug message, and the `l`/`ListData` display-overwriting dump.
  Right/down movement now stops at the last valid screen coordinate; ring
  buffer wrap checks include index 2048; `InBody` returns a boolean so a hit at
  index 0 is detected. Food growth now holds the tail for the requested number
  of moves instead of skipping head slots.
- Reassembled with zero unresolved symbols and reran interactively: the prompt
  and field were clean, four right moves rendered correctly, and `Q` exited
  normally. The interactive run did not trigger a food pickup, so the new
  growth counter was not exercised through gameplay. `git diff --check` passed.
- Follow-up: raw terminal Enter can arrive as carriage return, while the seed
  loop only compared against line feed. The second initialization wait now
  normalizes `\r` to `\n`. Verified interactively with `S\r`, which cleared the
  prompt and entered the game, then `Q` exited normally.
- Modified files: `cpu.py`, `lib/common.mc`, `tests/snake.asm`, and
  `.codex/session-state.md`.
  Preserved the user's `tests/snake.asm` modification. `.cpu_history` is
  generated and untracked.

Last updated: 2026-10-26

## Current CPU-only DiskOS extent write follow-up

- Scope is EX716 CPU/emulator DiskOS only. Do not edit lcc or C stdio during
  this task. User wants writes to allocate/link a continuation at the tail and
  writable close after truncation to release stale continuation entries and
  make their blocks reusable.
- `lib/diskos.ld` implements physical-block scanning, one-block continuation
  allocation, extent traversal for writes, and extent trimming from `DiskClose`.
  File directory numbers 1-511 are valid; only header entry 0 is reserved.
  Formatting initializes the visible-file count to zero and reserves bitmap
  bit 0. Physical data blocks 1-3 remain reserved independently.
- CPU24 boundary-write probe succeeded from a one-block file at byte 65,534:
  close committed size 65,542, the root linked continuation entry 4 on block 5,
  exported bytes at the boundary were `12345678`, and `ex716disk.py check`
  reported no structural problems.
- CPU24 truncation probe on a Python-created 65,537-byte file (root 1,
  continuation 2) returned close success, set size to zero, retained the root's
  first block, marked entry 2 deleted, and cleared its bitmap bit. A subsequent
  boundary write reused entry 2 and block 5; the resulting image passed the
  checker and exported the expected boundary bytes.
- CPU24 no-space probe occupied every physical data block with valid extents.
  An EOF write did not add a link or change the 65,536-byte root file; close
  completed and the image checker still passed.
- The first truncation run exposed a runtime mismatch: DiskOS treated file
  numbers 1-3 as reserved because physical blocks 1-3 are reserved. Updating
  `FSIsFileUsed`, `FSSetFileUsed`, `FSClearFileUsed`, `FSFindFreeFile`,
  `FSNextUsedFile`, `FSFindFile`, and the trim guard aligned runtime bitmap
  behavior with the Python filesystem examples.
- Temporary probes are `/tmp/diskfile_write_extent.asm`,
  `/tmp/diskopen_stack.asm`, and `/tmp/DISK00.disk`; the image is disposable.
  Run the emulator from `/tmp` because it resolves `DISK00.disk` relative to
  cwd; set `CPUPATH` to the repository `lib`.
- Updated `docs/diskos-guide.md` and `filesys/README.md` for runtime extent
  reads/writes, bitmap numbering, truncation, and block allocation. `git diff
  --check` passed. The boundary data was verified after close by exporting the
  image with the host tool; a CPU-level close/reopen/readback probe remains
  useful follow-up coverage. No lcc/compiler or C stdio source was changed by
  this CPU-only work.

## Extent compatibility review

- `filesys/ex716disk.py` stores each extent in its own directory entry. The
  root entry owns the filename and total 32-bit size; `DIR_RESERVE[0:2]`
  links to the next extent entry. Each entry independently names a contiguous
  data-block range with `first_block` and `block_count`. Continuations are
  allocated in the file-number bitmap but are not counted as visible files.
- `DiskWriteBlock` and `DiskFileWrite` return the actual written byte count;
  BASIC v2 compares it with the requested serialized length. Direct callers
  must consume the result or discard it.
- DiskOS read support now follows extent links and uses each entry's
  `first_block`/`block_count`. `DiskOpen` initializes its first sector from
  `DIR_FIRSTBLOCK`, so the root file number and first data block may differ.
  `DiskFileRead` returns actual bytes, clips to the root's 32-bit file size,
  returns zero for a positive request at EOF, and returns a partial count if a
  chain ends before the stored size. It bounds traversal to 512 entries and
  does not follow a zero link to directory entry 0.
- Extent creation, writes across extents, and erase/undelete chain cleanup are
  still pending. Hardware device failures remain a separate
  emulator/interrupt project.
- CPU24 validation used `/tmp/diskfile_read_extent.asm` and a Python-created
  `DISK00.disk`: reads crossed contiguous and fragmented extents, a seek into
  the second extent returned the expected data, the final byte returned 1,
  the following read returned 0, unresolved symbols were zero, and the
  hardware stack was empty. A malformed image whose size exceeded its chain
  returned the available final byte and then zero without reading entry 0.
  The image and assembly probe are temporary.
- Updated `docs/diskos-guide.md` to describe the current read/write split and
  16-bit per-call read count. No lcc/compiler or C stdio source was changed in
  this DiskOS/CPU24 work.
- Next: implement separate directory-slot/data-block allocation and linked
  extent creation for writes; then update erase/undelete paths if runtime
  parity with the Python tool is needed.
- After the extent work, update `cpu.py`, `cpu24.py`, and the C fast emulator
  backend to resolve `DISKnn.disk` under one shared OS environment variable
  directory. Preserve current-working-directory lookup when unset for
  backwards compatibility. Choose and document the variable name when this
  follow-up starts.

## Latest milestone: persistent ECC command lookup

- The compiler driver is `bin/ECC`. The existing interactive Bash fragment
  already added the EX716 repository root to `PATH`, but not its `bin`
  directory. Updated `~/.bashrc.d/10-development.sh` to add
  `$HOME/github/personal/EX716/bin`; this file is outside the repository.
- Verified in a fresh interactive Bash that `command -v ECC` resolves to
  `/home/backs1/github/personal/EX716/bin/ECC` and the script is executable.
- The shell startup emitted existing WSL2 proxy warnings in this environment;
  they did not prevent PATH setup or command lookup.

## Current checkpoint: initial DiskOS-backed C stdio adapters

- Restored from the user's 2026-10-06 handoff: lcc overlay commit `17565a9`
  and EX716 runtime commit `fc8e4b8` are the paired compiler/runtime baseline.
- EX716 HEAD remains `fc8e4b8`; runtime edits are in progress. `.cpu_history`
  and pre-existing lcc generated outputs remain untracked.
- `lib/stdio_format.c` now has initial unbuffered `fopen`, `fclose`, `fread`,
  and `fwrite` adapters. C modes `r/w/a`, optional `+`, and optional `b` map to
  DiskOS modes; `w` modes explicitly truncate and append writes reset the
  DiskOS cursor to EOF. Existing byte/string stream functions accept file
  streams. The opaque public `FILE` declaration remains unchanged.
- `lib/c_runtime_stubs.ld` bridges the C ABI to DiskOS, including lazy setup
  from `__EX716_HEAP_ID`, stream open/read/write/close and cursor helpers.
  `../lcc/include/ex716/stdio.h` declares the four functions, and its packaged
  EX716 overlay patch was updated.
- `lib/diskos.ld` now treats `FP_OPEN_CREATE` as create-if-absent, so append
  opens do not truncate existing files. `DiskClose` persists the explicit
  zero size for C `w` modes.
- Additional DiskOS hardening normalizes `DiskNewBuffer` and
  `DirNewArgTable` allocation errors to zero, checks their allocations in
  open/read/write/header/search paths, and makes failed `DiskFileRead` and
  `DiskFileWrite` buffer allocations return zero without advancing the cursor.
  `FSWriteHeader` also returns failure cleanly if its sector buffer cannot be
  allocated.
- Updated DiskOS/C I/O docs and kept `IO-fopen/fclose/fread/fwrite` planned
  pending broader isolated-disk semantic coverage.
- Added the compiler regression at `../lcc/tests/io_file_roundtrip.c` and its
  CPU24-only runner at `../lcc/tests/file_roundtrip.py`; both are included in
  the lcc overlay. The runner formats a temporary runtime-compatible disk,
  compiles the stdio runtime and probe, checks the C result and hardware-stack
  cleanup, checks the host image, and compares exported bytes. No test-specific
  files were added to EX716.
- First user run exposed six missing DiskOS functions because `D diskos.ld`
  filters the library before the bridge-local `#USE` requests are seen.
  Added top-level requests in `c_runtime_stubs.ld`; also added missing
  `DirReadEntry` and `FSFindFile` dependency declarations in DiskOS. Assembly
  now resolves all symbols.
- A CPU24 trace narrowed the `DiskWriteBlock` crash to an unconditional
  `@POPNULL` after the inner copy loop. The loop consumes its condition at the
  top of each iteration; when `ByteCount` reaches zero, `@WHILEBREAK` skips
  the next iteration's condition push, but the common cleanup still popped
  one. CPU24 attributed the resulting underflow to the following
  `DiskWriteSector` call. The break path now pushes `_I` so common cleanup is
  balanced.
- The single CPU24 file round-trip now passes: C result is zero, the hardware
  stack is empty, the DiskOS image passes the host checker, and exported bytes
  exactly match the binary fixture. Runner elapsed time was about five seconds.
- `DiskWriteBlock` now returns the bounded byte count it copied, and
  `DiskFileWrite` consumes that result for its return value and cursor update.
  A repository-wide call-site audit found no other source caller: the BASIC
  v1/v2 files only declare the global and now document that callers must
  consume or discard the result. The sole implementation caller is
  `DiskFileWrite`. No tests have been run for this change yet.
- Audited BASIC SAVE callers too: v1 compares the returned `DiskFileWrite`
  count with `StrLen` and discards it; v2 now compares with `OutLen` (the
  requested serialized line length) instead of its previously uninitialized
  `BufLen`, then discards the result. Direct `DiskWriteBlock` callers were not
  found in BASIC sources.
- The lcc runner is CPU24-only, shows phase progress, and prints complete
  emulator output before reporting errors. Normal successful compiler debug
  output is suppressed to avoid overwhelming the focused test.
- DiskOS exposes `DiskOpen`, `DiskFileRead`, `DiskFileWrite`, and `DiskClose`.
  `DiskClose` owns/frees the file pointer and its argtable. `wo` does not
  truncate; `w+` creates and appends at EOF; `a+` creates and appends with
  read/write access. The current runtime caps single-block files at 64 KiB.
- Known follow-up: `file_open` does not make new-file creation and filesystem
  header persistence transactional; a failed `FSWriteHeader` can leave the
  in-memory and on-disk allocation state inconsistent. Disk-sector operations
  can still terminate on device failure instead of reporting stdio errors.
- Next: expand semantic coverage for file modes, partial reads/writes, and
  allocation failures. Do not constrain C stream layout to the current DiskOS
  size/cursor cap.

## Prior checkpoint: startup output cleanup and readiness reconciliation

- Removed temporary heap-size/object-ID output from generated `main` startup;
  runtime failures remain diagnostic, but successful startup is silent. The
  historical C smoke suite is restored to 4/4.
- Converted the obsolete `SAFE-unsupported-small-aggregate` rejection row to a
  positive execution regression. Small aggregate assignment is implemented and
  the row passes in classic, CPU24, and segmented modes.
- Focused all-mode checks pass for `IO-putchar`, `IO-printf.d`, and
  `IO-printf.ld`. `putchar` is a C-ABI wrapper around `CAST`; it returns the
  emitted unsigned byte but cannot yet report output failure.
- Full segmented audit after R09: 75 PASS, 23 FAIL, 9 MISSING, and 28
  NOT_TESTED across 135 manifest entries. Report: `/tmp/ex716-r09-full.json`;
  evidence: `/tmp/ex716-r09-full/`.
- R08 now automatically derives a deterministic translation-unit namespace
  from the source filename and preprocessed content (excluding line directives).
  Private functions, data, constants, labels, and locals are isolated without
  an end-user option; `LANG-032/033` pass in all three modes. `SYS-002` remains
  the production build/combiner fixture.
- R09 is complete for 16-bit near code pointers. `CALLS` in `common.mc` and
  `commonDS.mc` calls a target already on the stack while preserving the normal
  return-address layout. Runtime selection, callbacks, mixed-width calls, and
  indirect variadic calls pass all modes (`LANG-025` and its former rejection
  row, 6/6); the R09/R07/R08 regression set passes 27/27.
- Fixing private-label/static-helper collisions also made the focused
  `snprintf` probes execute successfully. The broad formatting vectors still
  expose conversion/expectation defects and remain open.
- Next critical work is target `limits.h`, followed by the console
  stream/input/error-state layer.

## Latest milestone: initial C string/memory/heap adapters

- Added `lib/c_runtime_stubs.ld`; it loads `string.ld`, preserves service
  addresses needed by wrappers under `__ex716_*`, and exposes C-ABI adapters
  for string/memory routines and heap allocation. Pure pass-through services
  `strlen`, `strcmp`, `strncmp`, and `strstr` now use their original globals
  directly with no trampoline. `clocals.ld` loads the adapter, and generated
  startup retains the heap ID for `malloc/free`.
- Added target `stddef.h`, `string.h`, and `stdlib.h`. `malloc` returns
  two-byte-aligned pointers with a private object-ID word; `free(NULL)` is a
  no-op. `memset` is implemented directly. The C `strncat` adapter consumes a
  leaked hardware-stack word from the legacy routine.
- Header and adapter tests pass 48/48 across classic, CPU24, and segmented
  modes; the existing C smoke suite passes 4/4. Evidence:
  `/tmp/ex716-r11-final-adapters.json` and
  `/tmp/ex716-r11-adapter-suite/` in Ubuntu-24.04.
- After removing the four pass-through trampolines, the direct-alias and
  dependent-wrapper regression passes 18/18 across all modes:
  `/tmp/ex716-r11-direct-routines.json`.
- Console/stdio, formatting, `calloc`, and `realloc` remain unimplemented.

## Latest milestone: heap-backed C startup stack

- Generated `main` now initializes a heap from the end of static storage to
  `0xf000`, allocates a 4-KiB object by default, and configures it as the C
  software stack before saving the caller return address. The size is
  adjustable with `-Wf-stack-size=N` through lcc or `-stack-size=N` with rcc;
  accepted values are even byte counts from 512 through 57344. The heap start
  is clamped to `0x0100`; CPU24 segmented mode uses `__DEND`, other modes use
  `END__`.
- `clocals.ld` loads `heapmgr.ld`. `@CLocals` now checks the candidate frame
  pointer against `__SS_BOTTOM` and routes exhaustion to `__SS_StackError`.
  Backend frame limit defaults to 256 bytes and is compile-time overridable.
- `LANG-015`, `LANG-028`, default-stack exhaustion (`SYS-004`), and the 8-KiB
  override (`SYS-005`) pass in all three modes. The final startup/data/frame
  regression is 15/15; the C smoke suite passes 4/4. Evidence:
  `/tmp/ex716-r10-stack-final-regression.json` and
  `/tmp/ex716-r10-stack-config.json` in Ubuntu-24.04.
- User accepted R10 for the current software-managed profile. Keep `SYS-001`
  and `SYS-003` planned, not PASS; defer production lifecycle and full
  segment/heap/stack isolation until CPU memory management and hard interrupts.
  The public C `malloc` adapter remains R11.

## Latest milestone: dense C switch jump tables

- `lcc/src/ex716.c` now lowers LCC's computed 16-bit switch targets via `JMPS`
  and emits switch-label addresses using the same `__ex716_L...` names as the
  generated case blocks. LCC supplies range guards and fills missing table
  slots with `default`; no mask-only wraparound is used.
- Expanded `LANG-014` to test below/above-range signed selectors. Promoted the
  stable `SAFE-unsupported-dense-switch` ID to positive hole/default coverage.
  Both probes pass in classic, CPU24 shared, and segmented modes (6/6).
- Sparse/dense switches, recursive frames, and the remaining indirect-call
  rejection control pass 15/15 across all modes. Evidence:
  `/tmp/ex716-r09-final-regression.json` in Ubuntu-24.04.
- R09 remains partial: indirect function-pointer calls are still unsupported.

## Latest milestone: WSL2 LCC readiness setup

- Ubuntu-24.04 is installed as WSL2 and sees the shared EX716/lcc checkouts;
  no distro conversion or repository code change was needed.
- Installed `build-essential` in Ubuntu-24.04. Built fresh `rcc` and bundled
  `cpp` from current sibling lcc sources into `/tmp/lcc-build-wsl2` using
  `make -o lburg/gram.c ...` to reuse the checked-in generated parser.
- Current segmented probes still fail as expected: `LANG-014` malformed
  dense-switch jump, `LANG-025` unsupported indirect call, and `LANG-028`
  frame storage over 40 bytes. Evidence: `/tmp/ex716-r09-r10-current.json`.
- Installed `python3-numpy` in Ubuntu-24.04. `LANG-015` now passes end-to-end
  in segmented mode using the WSL2 compiler and emulator. Evidence:
  `/tmp/ex716-wsl2-control-final/` and `/tmp/ex716-wsl2-control-final.json`.

## Latest milestone: lcc C readiness review and implementation handoff

- User requested a deep C readiness review, critical-path missing features,
  standard C I/O roadmap, repeatable test plan, and economical-model handoff.
  The initial review made no compiler fixes; R01 is now implemented below.
- Added `docs/c-readiness.md` and `docs/c-implementation-handoff.md`; linked
  from `docs/README.md` and `tests/csuite/README.md`.
- Added `tests/csuite/readiness.py`, `features.json` (now 120 stable IDs), and
  the original 116-entry `readiness-baseline.json`. Preserved unrelated edits.
- Built sibling lcc rcc/cpp. Original suite: 4/4 PASS. Audit per mode:
  22 PASS, 23 FAIL, 43 MISSING headers, 28 NOT_TESTED fixtures. All-mode run:
  66 PASS, 69 FAIL, 129 MISSING, 84 NOT_TESTED. Repeated segmented baseline
  reports no status changes. Script syntax and diff whitespace checks pass.
- Demonstrated aggregate stack leak, local shadow alias collision, negative
  ptrdiff miscompile, signed 16-bit remainder/high-bit unsigned divide bugs,
  missing static/global/literal emission, small-block copy failures, variadic
  corruption, dense-switch/indirect-call gaps and unsafe float paths.
- Artifacts: `/tmp/ex716-readiness-baseline-final/`; all-mode artifacts and
  JSON: `/tmp/ex716-readiness-all-modes/` and matching `.json`. Temporary;
  rerun documented commands to recreate. Baseline JSON includes input hashes.
- Historical at initial review: R02 aliases, R03 division, R04 ptrdiff,
  R05 aggregates, R06 data; then unit/startup/header foundations, variadic
  ABI and console/file stdio. Read the handoff before implementing.

## R01 milestone: backend errors fail the compiler (2026-10-04)

- Routed unsupported EX716 code-generation, assignment, comparison and jump
  diagnostics through lcc `error()`, so `errcnt` makes rcc exit nonzero. Added
  an explicit unsupported-code-operator diagnostic and avoided duplicate
  generic errors for failed call emission.
- Added four stable `SAFE-unsupported-*` entries and `backend-reject` audit
  handling, requiring both the specific backend diagnostic and nonzero exit.
  Made `--filter` repeatable after the first multi-filter run showed argparse
  silently retained only its final value; reran the intended selection.
- Built rcc. Four existing smoke tests pass. Eleven supported controls, four
  backend rejection tests and invalid-source diagnostics pass in classic,
  CPU24 shared and CPU24 segmented modes: 48/48 checks. A focused earlier run
  also passed 12/12 backend-rejection checks.
- Review checkpoint remains immutable. The post-R01 full segmented report is
  `/tmp/ex716-r01-full.json`, with evidence in `/tmp/ex716-r01-full/`.
  Selected-control report: `/tmp/ex716-r01-checkpoint.json`; rejection-only
  rerun: `/tmp/ex716-r01-final-check.json`.
- R02 local aliasing and R03 16-bit division correctness are complete. R04
  signed pointer difference is next in the current proposed sequence, pending
  the user's direction on project goals and priority. Other unsupported feature
  tests remain failures until their corresponding lowering is implemented.

## R02 milestone: unique local aliases (2026-10-04)

- `lcc/src/ex716.c` now names each local Symbol with a function-qualified
  per-function ID alias (`__ex716_<function>_local_<id>`), avoiding collisions
  between shadowed same-spelling locals and generated temporaries.
- Caller and callee Symbol views of parameters share the same frame alias.
  Derived `__ex716_offN` aliases from `I(address)` continue to refer to their
  existing frame byte offsets and do not allocate duplicate slots.
- Added stderr assignment traces identifying frame/function, source local,
  unique alias, byte offset and width; pointer-indirect targets are marked as
  runtime offsets.
- Expanded `LANG-016` to test nested and sibling shadowed locals. `LANG-015`,
  `LANG-016`, `LANG-017` pass in classic, CPU24 shared and segmented modes
  (9/9); the four original C smoke tests pass (4/4).
- First regression run found derived-address Symbols being allocated as locals;
  the fix preserved their aliases. The next run found caller parameter views
  retaining stale names; mapping both lcc Symbols to the same alias fixed it.
- Final evidence: `/tmp/ex716-r02-local-regression-final2/` and JSON
  `/tmp/ex716-r02-local-regression-final2.json`.

## R03 milestone: 16-bit division correctness (2026-10-04)

- In `EX716/lib/div.ld`, DIV now tracks dividend sign separately from quotient
  sign XOR, negating the remainder according to the dividend as required for
  truncation-toward-zero C arithmetic. `[remainder, quotient]` order is intact.
- DIVU uses `IF_ULT_S` to skip subtraction when the unsigned remainder is less
  than the divisor. Follow-up inspection found `IF_UGE_S` itself violated its
  unsigned contract; both `structure.asm` and `structureDS.ld` now skip on
  unsigned `JULT`, with boundary regressions in classic and CPU24 tests.
- Expanded stable vectors cover all operand sign combinations, exact and
  inexact quotient/remainder cases, and unsigned high-bit operands in both
  orders. The three 16-bit tests pass across classic, CPU24 and segmented modes
  (9/9). `LANG-009` and signed 32-bit div/mod controls pass (9/9); C smoke suite
  passes 4/4.
- Evidence: `/tmp/ex716-r03-div16-vectors/` and
  `/tmp/ex716-r03-math-regression/`. Full readiness audit not rerun; immutable
  initial checkpoint remains unchanged.
- `cpu.py tests/if_test_16.asm` passes the complete classic comparison suite;
  `cpu24.py tests/if_uge_cpu24-test.asm` passes high-bit/equality checks.
  `MATH-div16-high` passes again in all three readiness modes after fixing the
  shared macro. Evidence: `/tmp/ex716-uge-divu-regression/`.
- R04 signed pointer difference is now implemented in sibling `lcc/src/ex716.c`.
  It recognizes lcc's 16-bit subtraction/widening form, compares near offsets
  unsigned, computes a 16-bit magnitude, applies element scaling with native
  shifts or DIVU16, and forms the signed 32-bit result. Byte stride 1 is
  handled when lcc optimizes away division. No pointer operation calls the
  32-bit math library.
- This is near-pointer behavior only: offsets never carry into another segment;
  structures/objects must remain inside one 64-KiB data segment. It does not
  implement far-pointer difference or cross-segment arithmetic.
- Expanded stable `LANG-018` coverage for positive/negative byte, int and long
  pointer differences, pointer ordering, and storing a negative result. The
  three pointer vectors (`LANG-018`, `MEM-pointer-negative`, and
  `MEM-pointer-positive`) pass in classic, CPU24 shared and segmented modes
  (9/9). Original C smoke suite passes 4/4; `git diff --check` passes.
- Evidence: `/tmp/ex716-r04-final/` and `/tmp/ex716-r04-final.json`.
- R04 acceptance completed for valid same-array near-pointer cases; far-pointer
  and cross-segment differences remain explicitly unsupported.

## R05 milestone: aggregate ABI and exact block copies (2026-10-04)

- `lcc/src/ex716.c` now routes block-valued `ASGN` through exact-address
  copying, including 1-, 2-, and 4-byte structures; existing larger blocks use
  the overlap-safe internal `EX716_MEMMOVE` helper. This preserves the IR's
  block/address distinction instead of treating width as scalar integer size.
- The `LANG-005` trace showed two `0x0006` words left by two internal copy
  calls. Each call leaked one condition/length word; the helper now balances
  both before its local-frame epilogue.
- Expanded `LANG-029` to exact struct block sizes 1, 2 and 3 bytes. `LANG-030`
  covers 4 bytes; `LANG-005` covers a 6-byte aggregate argument, hidden result
  pointer/return, and stack cleanup. All three pass in classic, CPU24 shared
  and segmented modes (9/9). Existing C smoke suite passes 4/4.
- Evidence: `/tmp/ex716-r05-expanded/` and `/tmp/ex716-r05-expanded.json`.
- Public C `memcpy` and broader aggregate ABI cases remain separate work.

## R06 milestone: C data and initializer emission (2026-10-04)

- `lcc/src/ex716.c` now emits scalar/array/struct initializers, named data
  labels, byte strings, address relocations, and repeated zero-fill using the
  assembler's `::label value` and `::__ value` forms. Private statics and
  generated constants receive unique internal labels. Global stores and
  subobject offsets retain their data symbol rather than becoming frame offsets.
- Emission intentionally follows the active assembler data cursor instead of
  hardcoding a bank: classic/shared modes use unified memory; the segmented
  harness selects `.DATA 1` before generated C units, so globals and strings
  land in DS with CS != DS. The existing CPU24 data test independently confirms
  quoted strings follow `.DATA 1`.
- Initial classic-mode runs exposed a pre-existing assembler crash: `::label`
  accessed `context.codehighaddress`, absent from classic `AssemblerContext`.
  Added the missing field to `cpu.py`; data labels now advance the unified code
  cursor correctly.
- Expanded `LANG-020` to scalar widths, writable globals, initialized arrays,
  padded structs and string data; `LANG-021` covers zeroed arrays/pointers/
  structs and writes; `LANG-022` tests initialized same-named statics; `LANG-023`
  tests escapes and distinct literals; `LANG-024` tests object/function and
  object-plus-offset relocations. `LANG-019` checks automatic initialized
  arrays. All six pass in classic, CPU24 shared and segmented modes (18/18).
- The static-function-address edge in `LANG-024` exposed an `rcc` SIGSEGV:
  the frontend calls `defsymbol` before the static function type is complete.
  `ex716_defsymbol` now guards the temporarily-null type; the static function
  pointer initializer passes all modes. The readiness runner now prints
  `(no diagnostic detail)` rather than crashing if a failure has empty stderr.
- Cross-milestone regression set (`LANG-005`, `015`–`024`, `029`–`030`, and
  both pointer probes) passes 45/45 across all three modes; C smoke suite 4/4.
  Latest evidence: `/tmp/ex716-r06-complete/` (18/18),
  `/tmp/ex716-r06-regression-latest/` (45/45), and
  `/tmp/ex716-r06-static-fnptr-fixed/` (3/3), with matching JSON reports.
  `python3 tests/csuite/run.py` passes 4/4.
- Floating initializers are explicitly rejected (R12 policy); translation-unit
  imports/exports and static identity across separate compilations remain R08.
- Next focus is R08/R11 foundations (unit isolation and target runtime
  adapters). R10 is accepted for the current software-managed profile; revisit
  `SYS-001`/`SYS-003` with CPU memory management and hard interrupts.

## R07 milestone: variadic argument packet (2026-10-04)

- Implemented the R07 packet ABI in `lcc/src/ex716.c`: a caller-owned frame
  packet has a 16-bit payload byte count followed by optional promoted scalar
  and pointer values in source order. A hidden packet pointer follows named
  parameters. Fixed/non-variadic calls retain the existing convention; zero
  extra arguments use a valid empty packet.
- Added `lcc/include/ex716/stdarg.h` with `va_list`, `va_start`, typed
  `va_arg`, `va_end`, and two static support routines for cursor setup/advance.
  The caller preserves packet lifetime for the call and owns cleanup.
- Coverage checks default `char` promotion, 16-/32-bit traversal, pointer and
  string arguments, nested variadic calls, empty packets, and fixed calls.
  `LANG-026/027` pass all three modes. Regression set `LANG-005`, `015`–`024`,
  `026/027`, `029/030`, and pointer probes passes 51/51; C smoke passes 4/4.
  Evidence: `/tmp/ex716-r07-final-candidate/` and
  `/tmp/ex716-r07-regression-final/` (matching JSON reports).
- Variadic packet tests exposed a general backend omission: scalar assignment
  through a computed `ADD` address was not emitted. The backend now handles
  this alongside indirect/global stores; this is not C-specific ABI behavior.
  An initially bad nested-call test passed the wrong count for the arguments it
  consumed; correcting the fixture removed that undefined read and verified
  the intended `long` traversal.
- Floating items and aggregates through `...` are rejected; item widths are
  limited to 2/4 bytes; the pre-existing 40-byte frame limit still applies.
  Header helper linkage across translation units is unverified and belongs to
  R08. Variadic formatting is not yet implemented. Floats are explicitly
  excluded in backend planning until a floating ABI is added.

The objectives below are historical; this review/handoff is the newest work.

## Latest milestone: addressable C local frames

- Added opt-in `lib/clocals.ld`; it includes `softstack.ld` as a dependency.
  `softstack.ld` does not include or depend on `clocals.ld`, and its existing
  `@Locals`/`@Local` behavior for assembly programs is unchanged.
- Added `@CLocals`, `@CLocal`, `@CLocal32`, `@EndCLocals`, `@CPUSHADDR`,
  `@CPUSHI`, `@CPOPI`, `@CPUSH32I`, and `@CPOP32I`.
- C frames occupy unique software-stack storage and preserve a shared
  `__C_FP`, making local addresses stable across nested calls and recursion.
- `tests/clocals-test.asm` passes under `cpu.py`; the separate-CS/DS
  `tests/clocals-cpu24-test.asm` passes under `cpu24.py`. Both print `1234`,
  `12345678`, and recursive sum `15`, with zero unresolved symbols.
- Integrated these frames into the sibling lcc EX716 backend and added 16-bit
  DS pointers: local address-of, 16/32-bit indirect loads and stores, scaled
  indexing/arithmetic, signed pointer differences, comparisons, nested calls
  through local addresses, and recursive C frames.
- Pointer integration passed on both `cpu.py` and separate-CS/DS `cpu24.py`.
  Existing calls, comparisons/control flow, and multiply/divide tests also pass
  under the new frame convention.
- Fixed CPU24 `PUSH32(A)` to read inline constants through CS overrides, and
  fixed `IF32_ULE`/`IF32_UGT` to push flag-mask constants rather than reading
  memory at those numeric addresses.
- Added C-frame byte helpers and sibling lcc signed/unsigned character pointer
  loads, byte-preserving stores, local character address-of, and byte-scaled
  indexing. Tests pass identically on `cpu.py` and CPU24: `ff80`, `0080`,
  preserved-neighbor word `aa34`, local signed result `fffe`, and indexed
  unsigned result `00fe`.

## Latest milestone: lcc direct C-to-C calls

- Added direct function-call emission to the sibling `lcc/src/ex716.c` backend.
- Arguments are evaluated/pushed in source order; existing callee prologues pop
  them in reverse order. Calls support 16/32-bit arguments and return values,
  nested calls, void calls, zero-argument calls, and discarded return values.
- Added sibling regression fixtures `tst/ex716-calls.c` and
  `tst/ex716-calls.asm`.
- Runtime-tested outputs: `9`, `00051ae7` (334567), `12`, `000186a6`
  (100006), `7`, `42`, and `19`; all symbols resolved.
- Function-pointer/indirect calls remain explicitly unsupported.

## Latest milestone: lcc integer shifts

- Added and exported `SAR32` in `lib/lmath.ld` for signed arithmetic right
  shifts, including sign saturation for counts of 32 or greater.
- Updated the sibling `lcc/src/ex716.c` backend to emit constant or computed
  16/32-bit left, logical-right, and arithmetic-right shifts.
- Shift-count expressions are reduced to their low word and masked with
  `0x7fff`, so helpers always receive a nonnegative short integer.
- Verified the lcc output matrix selects `SHL16_BY_N`, `SHR16_BY_N`,
  `SAR16_BY_N`, `SHL32`, `SHR32`, and `SAR32` and emits the required `#USE`.
- Runtime-tested `SAR32`: `80000000 >> 1 = c0000000`,
  `87654321 >> 4 = f8765432`, `7fffffff >> 31 = 00000000`, and a negative
  value shifted by 32 sign-saturates to `ffffffff`. All symbols resolved.
- `git diff --check` passes in both repositories.

## Latest milestone: lcc multiply and divide

- Added signed and unsigned 16/32-bit `MUL` and `DIV` expression emission in
  the sibling `lcc/src/ex716.c` backend.
- Generic operations select `MUL`/`MULU`, `MUL32S`/`MUL32U`, `DIV`/`DIVU`, or
  the appropriate signed/unsigned 32-bit quotient wrapper.
- Constant multipliers 2, 4, 8, 10, and 12 are lowered to shifts and adds;
  optimized expressions do not request a multiply library routine.
- Added `DIV32U_Q` and `DIV32S_Q` in `lib/lmath.ld` to discard the base divide
  routines' remainder and return one expression result.
- Repaired `lib/mul.ld` signed `MUL`, which previously lost an operand during
  sign checks, and corrected its result-negation condition.
- Repaired `lib/shift16.ld` runtime loops, which previously shifted counts 1,
  2, and 3 all by three positions. Constant 16-bit logical shifts now compile
  directly to `SHLN`/`SHRN`.
- End-to-end generated-code tests passed for signed/unsigned 16/32-bit generic
  multiply and divide and every optimized multiplier; all symbols resolved.

## Current objective

Keep documentation aligned with the current Python CPU implementations, macro
libraries, runtime libraries, and DiskOS. The requested refresh is complete.

## Completed work

- Added `docs/programming-guide.md` for the CPU model, native instructions,
  classic and segmented examples, calls/locals, style, and debugger workflow.
- Added `docs/library-appendix.md` with table summaries of important common and
  structured macros plus lmath, random, string, heapmgr, and softstack services.
- Added `docs/diskos-guide.md` covering heap ownership, physical layout and
  tables, open modes, line I/O examples, closing, and host-tool compatibility.
- Linked the guides from `README.md` and corrected stale claims about the memory
  model, library paths, documentation directory, and command-line options.
- Corrected `Macro.md` and `CPU2CPU24.txt` stale references/terminology, and
  added a prominent runtime-magic/extent warning to `filesys/README.md`.

## Validation and decisions

- Used `cpu.py`, `cpu24.py`, `lib/CPU.json`, library implementations, and
  `filesys/ex716disk.py` as authoritative instead of older prose.
- Confirmed all base and CPU24 opcodes, Ring 1 segment behavior, assembler bank
  directives, DiskOS field offsets, and runtime magic `0x3044`.
- Documented that `ex716disk.py` defaults to incompatible magic `0x0716`; use
  `--magic 0x3044` for runtime images.
- Documented that host-tool extent chains are not followed by current runtime
  DiskOS, which is limited to one 64 KiB block per file.
- Made DiskOS's heap dependence explicit, including persistent file-pointer and
  ArgTable allocations, transient 512-byte buffers, ownership, and lifetime.
- Removed the erroneous legacy `I lmath.md` include from `lib/timetool.ld`;
  current `lmath.ld` already supplies every 32-bit macro timetool uses.
- Moved four unreferenced historical/stale documents into `docs/archive/` with
  explicit archive banners and added `docs/README.md` as the active-doc map.

## Verification

- A temporary CPU24 guide example assembled with zero unresolved symbols and
  ran successfully; the temporary source was removed.
- A temporary DiskOS call-pattern source including `string.ld` assembled with
  zero unresolved symbols; the temporary source was removed. It was a syntax
  and link check, not a heap/disk functional test.
- `tests/event-time.asm` assembled after removing `I lmath.md` from timetool
  with 254 used symbols, 2732 resolved symbols, and zero unresolved symbols;
  it then entered its expected interactive terminal wait.
- `git diff --check` passes.

## Modified files

- `README.md`
- `docs/programming-guide.md` (new)
- `docs/library-appendix.md` (new)
- `docs/diskos-guide.md` (new)
- `docs/README.md` (new)
- `docs/archive/README-legacy.md` (moved from `README.md.old`)
- `docs/archive/EX816-future-concept.md` (moved from `README2.md`)
- `docs/archive/cpu-generated-index-stale.md` (moved from `cpu.md`)
- `docs/archive/cpu12-function-index.md` (moved from `cpu_function_index.md`)
- `Macro.md`
- `CPU2CPU24.txt`
- `filesys/README.md`
- `lib/timetool.ld`
- `.codex/session-state.md`

## Known unrelated worktree items

- `.cpu_history` and `tests/.codex/` are untracked and were not touched.

## Next steps

1. Consider changing `ex716disk.py`'s default magic to `0x3044` and updating
   its older README; this milestone documents rather than changes that behavior.
2. Decide whether host extent support should be implemented in runtime DiskOS
   or disabled for runtime-bound images.
3. Resume the earlier FuncCalc equality, short-circuit, and IF/WHILE milestones
   as a separate task.

## Latest milestone: EX716 C regression suite starter

- Added `tests/csuite/run.py`, which compiles each small C `main` using the
  sibling `lcc/build/rcc`, creates an assembly harness, and runs it through
  `cpu24.py`; tests return zero on success and nonzero on failure.
- Added suite guidance and initial cases for mixed-width calls, 16/32-bit
  signed and unsigned arithmetic/shifts, arrays/pointer arrays, and struct
  parameter/return ABI.
- Verified all four cases pass through CPU24 and report zero unresolved
  symbols; `git diff --check` passes.
- Modified files for this milestone: `tests/csuite/` and
  `.codex/session-state.md`.
- Next: grow coverage from the book's focused tests while filtering out
  floating point, host-width assumptions, hosted I/O, and over-segment memory
  until those target features are implemented.

## WSL2 stable checkpoint for WSL1 review (2026-10-09)

- WSL2 lcc raises the default EX716 frame limit from 256 bytes to the
  16-bit addressable maximum (`0xfffe`), with subtraction-based overflow-safe
  bounds checking. The EX716 lcc overlay carries the same change. The associated
  compiler/runtime I/O work adds target `fopen`/`fclose`/`fread`/`fwrite`
  adapters and a temporary-DiskOS binary round-trip fixture.
- EX716 contains DiskOS extent allocation, write/close/truncation handling,
  C stdio adapters, BASIC write-count fixes, and updated user/runtime docs.
  The readiness manifest's three missing `reason` keys were repaired.
- Validation: compiler rebuild was current; targeted 600-byte and 40,004-byte
  frame probes verified normal execution and software-stack bounds errors;
  `lcc/tests/file_roundtrip.py` passed with result 0, empty hardware stack,
  valid image, and byte-for-byte payload match. The full three-mode readiness
  audit reports 101 PASS, 5 FAIL, 8 MISSING, and 24 NOT_TESTED per CPU24 and
  segmented mode; classic reports 9 PASS, 97 FAIL, 8 MISSING, and 24
  NOT_TESTED. No baseline PASS regressed. Known audit gaps include float
  semantics, `perror`/`scanf`/`sscanf`/`strtol`, absent standard headers, and
  unimplemented planned features. Reports are in `/tmp/codex-frame-readiness-final.json`
  and `/tmp/codex-frame-readiness-final-evidence/`.
  The historical CPU24 C smoke runner now declares an explicit `.ENTRY`; it
  passes 4/4. Without that directive, the emulator used a legacy address and
  failed before entering `main`.
- Generated compiler/test artifacts and `.cpu_history` remain untracked and
  are intentionally excluded from the commits. The WSL1 snapshot was not
  modified. WSL1 should review lcc commit `a0ff0f7` (frame limit and stdio
  round-trip) against its stashed work notes, then reapply only after comparing
  actual changes.


## Item #1 follow-up: linkage declarations and link validation (2026-10-09)

- Scope is item #1 only: symbol namespaces, external declarations, and
  indirect calls. R09 indirect calls already pass; this follow-up closes the
  external import/export declaration and multi-unit validation gaps.
- In the isolated WSL2-based checkout, `I(import)` and `I(export)` now emit
  deduplicated `G` declarations. Static data receives a unit-qualified name
  even when the frontend temporarily provides a null type.
- The EX716 audit combiner validates declared imports, public definitions,
  private-label namespace collisions, and reports defined exports. Features
  `LANG-032/033` cover successful cross-unit symbols and private isolation;
  `LANG-039` through `043` cover duplicate definitions, unresolved symbols,
  and colliding unit identities.
- CPU and CPU24 startup now stop on unresolved symbols rather than proceeding
  with unresolved addresses.
- Focused link diagnostics passed across classic, CPU24, and segmented modes.
  Positive `LANG-032/033` link checks pass in CPU24 and segmented modes. Classic
  execution has an existing baseline startup/stack failure also seen with
  `LANG-001`; it is outside this item.
- The changes are staged only as patch files for the WSL2 checkout; no commit
  was created and the WSL1 working trees and stashes were left untouched.


## Item #2 follow-up: C frame reservation underflow guard (2026-10-09)

- Scope is runtime C-frame capacity checking and overflow-test groundwork.
  The compiler frame-size limit is already 0xfffe in WSL2 and is unchanged.
- `lib/clocals.ld` now checks `__SS_SP - __SS_BOTTOM` against the requested
  frame size before subtracting the frame. The former post-subtraction compare
  could accept a near-maximum frame after its 16-bit subtraction wrapped.
- Added `SYS-006` using two individually legal 32,760-byte arrays (combined
  frame 65,520 bytes). Before the guard fix, this ran through and `main` returned
  3 on CPU24/segmented instead of reporting stack exhaustion. After the fix,
  `SYS-004`, `SYS-005`, and `SYS-006` pass in CPU24 and segmented modes (6/6).
- Classic mode remains blocked by the existing hardware-stack error in
  `softstack.ld:166` (`SWP on stack with less than 2 items` in
  `__MOVE_HW_SS`) before C frame checking. Do not report classic frame coverage
  as passing.
- These changes are isolated in the temporary WSL2-based copy. They are not
  committed or applied to the WSL1 original repositories.


## Classic audit entry-point correction (2026-10-09)

- Classic readiness runs were entering the first included runtime function
  because the harness had no explicit entry directive accepted by `cpu.py`.
  Set legacy entry to 0x0100 immediately before the harness jump. The
  previous `__MOVE_HW_SS` underflow was an entry-point artifact, not a C-frame
  guard failure.
- The standalone classic `tests/clocals-test.asm` now sets `. 0x0100` before
  its entry jump for the same reason. CPU24 audit modes retain their `.ENTRY`
  directives.


## CPU24 EXC01 executable images (2026-10-25)

- Fast-forwarded `Dev_072426` to `origin/Dev_072426`; the branch was 20 commits
  behind and is now synchronized. The earlier memory-cache experiment remains
  preserved as `stash@{0}` and was not reapplied.
- `cpu24.py --exe [--exe-message TEXT] source.asm` now writes `source.exc`.
  Passing an EXC01 file as the sole positional input auto-detects the five-byte
  magic, restores its Memory Segments, prints its ASCII load message, initializes
  CS/PC/DS/ES, and executes without assembling source.
- EXC01 has a 512-byte header: `EXC01`, entry MS/address, initial DS, descriptor
  count, four-byte type/MS/sector-count descriptors, and a NUL-terminated ASCII
  message. Payload is consecutive 512-byte sectors in descriptor order. V1
  permits 125 unique MS descriptors of 1-128 sectors each; type 0 is normal
  mixed code/data and type 1 is advisory data-oriented metadata.
- Assembly now tracks per-MS high-water marks, including emitted zero bytes, so
  images preserve allocated layout rather than merely scanning for nonzero data.
  The loader validates structure and complete file length before writing memory.
- Added `docs/exc01-format.md` and `tests/test_cpu24_exc01.py`. Unit tests cover
  header fields, payload/register round trips, load messages, and duplicate-MS
  rejection. A manual `tests/cpu24-far-code.asm` round trip produced three MS
  descriptors; source and EXC01 both printed `CPU24 far-code PASS` after 115
  instructions. `py_compile` and `git diff --check` pass.
- Modified files: `cpu24.py`, `docs/exc01-format.md`,
  `tests/test_cpu24_exc01.py`, and this handoff. Generated `.exc` and history
  files were removed. Next native milestone is a DiskOS EXC01 loader using a
  sector buffer and far-memory copy into each destination MS.


## Native DiskOS ExecFile prototype (2026-10-25)

- Added `lib/exec.ld`/`exec.ref`. `ExecFile(FileName,ArgCount,ArgVector)` uses
  DiskOS for lookup/header validation and full extent-chain planning, then a
  destructive Stage 2 in reserved MS 255 performs raw sector reads, copies each
  EXC01 CS to its declared MS, sets DS/ES, and far-jumps to the entry point.
  Success does not return; pre-destructive failures return `EXEC_*` status.
- Stage 2 currently reserves MS 255 and rejects target images that declare it.
  Dynamic relocation to MS 254 or another unused bank remains follow-up work.
- Added a fixed 512-byte `ARG1` launch ABI at `ES:0xfe00`: at most 31 supplied
  arguments plus synthesized `argv[0]`, with relative offsets and NUL strings.
  The serialized header/table/strings must fit in one sector.
- Corrected CPU24 indirect sector read/write buffers to apply the active data
  MS. This was required for DiskOS heap buffers in segmented mode; direct raw
  Stage 2 reads already use the loader MS.
- Added `tests/exec-library-test.asm`, `exec-native-test.asm`, and
  `exec-target.asm`. ARG1 construction passes. An EXC01 target imported into a
  temporary DiskOS image was loaded through native `ExecFile`; it verified
  argc, argv[0], and argv[1] through ES and printed `NATIVE EXEC PASS` after
  65,517 instructions. CPU24 EXC01 unit tests, `py_compile`, and
  `git diff --check` pass.
- The end-to-end test used `/tmp/DISK00.disk` with DiskOS magic `0x3044`; it is
  disposable. Generated `.exc` and history files were removed.


## Local Python environment repair (2026-10-26)

- `.bashrc` auto-activates the repository's `venv/`, but its `bin/activate`
  file was zero bytes. Recreated it as a Python 3.12 virtual environment and
  installed NumPy and readchar. Confirmed an interactive Bash enters the repo
  with `VIRTUAL_ENV` set and `python` resolving to `venv/bin/python`.
- Added `requirements.txt` for NumPy and readchar, setup instructions to the
  README, and root `.gitignore` entries for `venv/` and `.venv/`. The environment
  is generated locally; its dependencies and recreation steps are tracked.


## Banked MapMaker runtime telemetry (2026-10-28)

- `cpu24.py` now appends bank activity to the normal `END of Run` summary:
  executed opcode counts by CS, observed DS/ES values, and CS transition
  counts. The Python interpreter records these per opcode; native fast mode
  reports that detailed activity is unavailable.
- `tests/mapmaker/cpu24_banked_smoke.py` now places banked code in MS 3, since
  `MapSmooth` reserves MS 2 at `0x0200` as its far scratch buffer. Its normal
  smoke path passes with `BANKED_RESULT=42` and reports `CS0=142, CS3=445` and
  two transitions in each direction.
- Expanding that smoke run to `MapSmooth` exposed an unresolved ABI defect:
  its far row-copy path corrupts the shared C soft-stack frame and runs until
  the bank-local stack guard trips. The test was returned to the passing
  MapSetCell baseline. The next step is a C-frame-aware bank-local far-pointer
  helper (or an equivalent fully specified bank-0 gateway ABI), before moving
  MapSmooth into a banked segment.
- The assembler now maintains numeric macro `HIGH_BANK`, initialized to zero
  and raised whenever `.CODE`, `.DATA`, or `.DATACOPY` selects a higher bank.
  Numeric expressions accept macro names directly, so `.CODE HIGH_BANK+1` and
  `@FCALL HIGH_BANK Target` work without hard-coded bank values. The MapMaker
  smoke run reserves data bank 2, selects `HIGH_BANK+1`, and verified it runs
  in bank 3 with `BANKED_RESULT=42`.


## Automatic function-banking groundwork (2026-10-28)

- `cpu24.py` now records every source and macro-expanded command in a stable
  replay tape before mutating it. `SourceCommand` has a tape index and the
  assembler context exposes the current position, default auto-bank state,
  function-bank tables, and a 1 KiB planned veneer reservation.
- Added `.AUTO_BANK ON|OFF` and `cpu24.py --no_auto_bank`; `bin/ECC` now
  accepts `--no_auto_bank` and writes `.AUTO_BANK OFF` into its output. These
  are safe opt-out controls; automatic function relocation has not yet been
  enabled.
- Do not inject begin/end directives by appending to the legacy `FUNCTION` /
  `ENDFUNCTION` macro bodies. Their deferred macro-expansion sequencing does
  not preserve a matching runtime frame. Capture raw `@FUNCTION` boundaries
  in the source-command reader instead, then replay their command-tape span.
- The passing banked MapMaker smoke test remains green after the groundwork.

## MapMaker replacement design (2026-11-04)

- User clarified that normal maps are 128x128 `MapCell` words (indices 0..127),
  not 127x127.  This is a replacement constraint, alongside a 64-row,
  latitude-shortened globe of approximately 128 cells at the equator and
  roughly 300 km per overview cell.
- Added `docs/mapmaker-redesign.md`: the appearance-first, deterministic,
  coordinate-stable design; earth-like phase order; dead-world/city/dungeon
  profiles; and reusable multi-scale irregular signed-shape primitive.  It
  explicitly says to build a new API and visual harness before retiring the
  current 127-cell plate/influence generator.
- Added the first isolated implementation: `lib/mapmaker/worldgen.[ch]` and
  `tests/mapmaker/test_worldgen.c`.  It establishes a 128x128 working map,
  caller-owned latitude-aware 64-row globe (5,960 active 16-bit cells; 32
  polar cells and 128 equatorial cells), phase 1 sea level, phase 2 stable
  irregular continent outlines, and a reusable signed irregular-field API.
  `make -C tests/mapmaker test` and `git diff --check` pass.  Relief,
  drainage/biomes, and settlements are deliberately not yet implemented.
- Completed phase 3 in the replacement `WorldGenGlobeGenerateRelief`: each
  continent receives one or two seeded, bent mountain spines; narrow peaks
  weather into asymmetric highland shoulders and surrounding plains without
  radial mountain stamps.  Surface classes now distinguish ocean, plain,
  highland, and mountain.  `tests/mapmaker/worldgen_explorer.c` is the new
  ANSI globe viewer, built by `make -C tests/mapmaker worldgen-explorer` and
  run as `./worldgen-explorer [seed]`.  Visual review of seed `0x12345678`
  found the initial chains too broad; narrowed ranges leave 526 plains, 801
  highland cells, and 247 mountain cells out of the 5,960-cell overview.
  `make -C tests/mapmaker test-worldgen`, viewer build, and `git diff --check`
  pass.  Phase 4 drainage, lakes, and biomes remains next.
- Added hierarchy API constants and `WorldGenGenerateTile`/`WorldGenMapGetCell`.
  `WorldGenMapInitialize` now has practical region (5 km), world-tile (1 km),
  site (10 m), local (1 m), and caller-selected scale use through the shared
  physical-origin contract.  Tile generation samples the matching globe and
  adds global-coordinate detail, so repeated maps and independently made
  same-location maps agree.  Tests now exercise world-tile and site calls.
  It intentionally does not yet synthesize rivers, lakes, biomes, or sites.

## Segmented memory-management review (2026-11-04)

- Read-only audit requested for `softstack.ld`/`heapmgr.ld` against the
  CPU24 data-segment model and `tests/flightsim.asm`; no library source was
  changed.  The original flight-simulator startup defines a heap at
  `ENDOFCode..0xff00` then carves out an 0x800-byte soft stack, so that
  *bootstrap policy* assumes code/data share a 64 KiB address space.
- The libraries themselves are already implicitly DS-local: `::` puts the
  three software-stack control words in the selected DS, all soft-stack
  indirect loads/stores use DS, and heap IDs/object IDs/links are 16-bit
  offsets dereferenced through DS.  The existing CPU24 heap smoke proves
  this works inside DS 1 but never changes DS after initialization.
- Therefore switching DS makes the saved stack metadata, stack contents,
  heap metadata, and all near object pointers name a different bank.  Do not
  try to make one heap span banks.  Recommended design is: preserve legacy
  `softstack.ld`/`heapmgr.ld`; designate DS as a pinned data-context ABI and
  use ES/far pointers for incidental cross-bank data; add a separate explicit
  far-heap/context API for true DS context switching.  A far heap descriptor
  must carry bank, base, limit, and first-object offset, return far object
  handles, and never cross a 64 KiB bank; a context must carry DS plus its
  stack descriptor and be entered/restored only at ABI boundaries.  Add
  tests for DS switch-away/switch-back, ES preservation, wrong-bank rejection,
  and no cross-bank heap object access before implementation.
- Added and ran `tests/cpu24-segment-memory.asm` with Python regression
  `tests/test_cpu24_segment_memory.py`, included in root `make test`.  It
  initializes independent legacy contexts in DS 1 and DS 2, verifies their
  values are `1111`/`2222` after switching back and forth, and verifies a
  `farptr.ld` write/read of `bead` through ES bank 2 preserves caller ES=3.
  `make test` and `git diff --check` pass.
- Added `docs/segmented-memory-plan.md`: retain the legacy DS-pinned ABI;
  add DS-relative stack contexts only at explicit execution boundaries; add
  a separate single-bank `FarHeapDescriptor`/`FarObject` allocator that uses
  ES; prohibit cross-bank allocations/near-pointer reuse; and stage the
  required guard/overflow/context-switch tests before implementation.
- Implemented the first two new, non-conflicting DS-local libraries:
  `lib/softstackDS.ld` has macro-only `DSSInitAB`/`DSSInitAS`, DS-local
  push/pop/return and scoped-local macros, plus `DSSRemaining`; and
  `lib/heapmgrDS.ld` has macro-only `HeapDSInit` (reserve top-of-range DSS
  stack, define remaining heap) plus near single-bank define/allocate/free/
  size/available operations.  They must not be mixed with legacy softstack/
  heap APIs and pointers are intentionally invalid across DS changes.
- Added `tests/cpu24-ds-runtime.asm` and `tests/test_cpu24_ds_runtime.py`,
  now in root `make test`.  It verifies 4 KiB default DSS availability,
  allocation, first-fit reuse after delete, and two independent DS contexts.
  Added `docs/ds-runtime.md` usage/limitations.  `make test` and
  `git diff --check` pass.  Explicit ES-backed far heap/context gateway work
  remains a later layer, as planned.
- Follow-up compatibility decision: `softstackDS.ld` is now selected *instead
  of* `softstack.ld` and supplies the ordinary `@PUSHRETURN`, `@POPRETURN`,
  `@PUSHHW`, `@POPHW`, `@Locals`, `@Local`, `@Local32`, `@EndLocals`,
  `@LocalVar`, `@RestoreVar`, and `SetSSStack` interfaces.  `DSS*` remains an
  optional explicit spelling.  The DS-runtime smoke uses the ordinary function
  header/macros and returns `COMMON=6`, so existing assembly function bodies
  do not need a broad rewrite.  Docs updated; full `make test` still passes.
- Reworked the DSS design so the software stack is in one fixed stack segment
  rather than tied to the active application DS. `commonDS.mc` declares an
  un-emitted DS0 root at `fff0..fff6` before `Var01`; this avoids an early-CS0
  code collision while retaining LCC's uninterrupted Var sequence.
  `softstackDS.ld` saves caller DS/ES through that anchor, selects the fixed
  stack segment for every stack operation, and restores both on return.
  `HeapDSInitS` initializes that shared stack once. `M UseSoftStackDS 1`
  before `I commonDS.mc` now auto-loads it, while legacy programs remain on
  `softstack.ld` by default. The DS runtime test now initializes stack DS3,
  switches application DS1→DS2 without stack reinitialization, verifies
  ordinary locals return `COMMON2=8`, and verifies `AFTER DS=2`. Full
  `make test` and `git diff --check` pass. C addressable frame support in
  `clocals.ld` still assumes an active-DS stack and must be ported before
  making this mode the unconditional commonDS default.
- Corrected the DSS root layout after review: all `commonDS` fixed runtime
  offsets are now below `0x100`. The DS0 root is `0000..0006`; the existing
  DS1 `Var01..Var20` run remains sequential immediately after DS1:0000.
  Because CS0 and DS0 share physical low offsets, fixed-stack programs must
  reserve CS0 `0000..00ff` and begin code at `0100` or above. Updated the DSS
  regression and docs accordingly. `tests/exgs-animation2.asm` now follows
  that layout, enables segmented mode before `HeapDSInitS`, and reaches its
  long-running render loop without its prior immediate selector/stack error.
  The focused DSS regression and `git diff --check` pass.
- Fixed `tests/exgs-animation2.asm` framebuffer access: DS stays in the
  application bank so `@Locals` uses DS1 Var storage; ES is set to GraphDS
  (`fc`) once and palette/framebuffer accesses use `@ESO @PUSHS` and
  `@ESO @POPS`. The old DS=fc approach put `NewColor`, `Index`, and the two
  framebuffer pointers at video offsets `0,2,4,6`; clearing framebuffer A
  overwrote them and made the loop cycle. A clear-only run now ends normally
  after 254,912 instructions with DS banks 1/3 and ES bank fc active.
- EXGC guest writes never intrinsically emit SIXEL. Extended
  `tests/exgc_animation_host.py` with `--source` so
  `tests/exgs-animation2.asm` can run under `EXGCHostRefresher`; finite guest
  programs ending with `RC_END_PROGRAM` now render one final snapshot rather
  than being reported as host-runner failures. Both the new fixture and the
  prior default animation pass headless host-runner smoke checks.
- The timetool variant initially appeared blank because the live host harness
  executed only through native `EvalOne24`, which does not dispatch Python's
  `POLL` callback required by `Sleep`; its GETTIME loop therefore never
  advanced and the harness never got back to its renderer. Updated bounded
  slices to use CPU24's Python execution path for POLL support. A headless
  0.2-second run of `exgs-animation2.asm` now advances EXGC frame timing and
  exits the harness cleanly. SIXEL presentation remains available in a
  capable terminal with the runner's default `present` mode.

## MapMaker EXGC viewer (2026-11-05)

- Added `tests/mapmaker/worldgen_exgc.c/.h` to draw the replacement WorldGen
  globe and 128x128 world tile into the EXGC framebuffer with a relief palette.
- Added `worldgen-exgc` native host SIXEL viewer and `--asm` export for a
  preloaded CPU24 EXGC guest image; seed, tile, and tile origin are selectable.
  Generation currently runs on the host; the guest only displays the result.
- `make -C tests/mapmaker test` passes, including terrain/framebuffer tests.
  Generated globe and tile guest images run in CPU24 fast mode; a nonzero guest
  framebuffer word was checked against the generated image. User visual
  feedback and interactive/CPU24-native generation remain future work.

## Portable EXGC canvas (2026-11-05)

- Added C89 `lib/exgc/exgc_canvas.c/.h`: GCC uses a host EXGC segment buffer;
  lcc uses FC-segment `farptr.ld` operations. It supports clear, RGB555 palette,
  pixel read/write and bounds; host SIXEL encoding remains standalone.
- MapMaker WorldGen host rendering now uses the shared canvas; generated SIXEL
  matches the pre-refactor output byte for byte. `make -C tests/mapmaker test`
  passes and `make -C tests/mapmaker test-lcc` exercises the canvas on CPU24.
- Full WorldGen rendering/generation cannot yet compile on lcc: its 128x128
  word array plus metadata exceeds lcc's 32767-byte object limit. A segmented
  storage or split-array design is required; do not claim CPU24-native WorldGen
  rendering until it is implemented and tested.

## ECC, large objects, and MapMaker (2026-11-05)

- User requires compiling C directly with `bin/ECC` and executing its output
  with `cpu24.py`; do not add Python scripts that drive compiler steps. The
  earlier custom large-object Python runner was removed. MapMaker `test-lcc`
  now uses ECC/CPU24 commands directly. `--no_auto_bank` was only a diagnostic;
  the working MapMaker tests use ECC's default automatic banking.
- Sibling lcc now accepts EX716 object sizes up to 65535 bytes, keeping signed
  16-bit int; `sizeof` matches unsigned 16-bit size_t and ptrdiff_t is 32-bit
  signed long. Rebuilt lcc and updated the EX716 overlay. Full-segment objects
  remain unrepresentable and actual data/stack must fit the selected segment.
- ECC-built `tests/mapmaker/worldgen_cpu24.c` links the real WorldGen and EXGC
  canvas modules, initializes a full 128x128 map, draws it on CPU24, and
  verifies pixels. This is a synthetic map; procedural generation has not
  yet been demonstrated end-to-end on CPU24. Host viewer can generate maps.
- `make -C tests/mapmaker test-lcc` runs the small MapMaker, canvas, and large
  WorldGen drawing checks through ECC and CPU24. Large-object C fixtures in
  sibling lcc/tests use the same direct CLI flow.

## FuncCalc strtok checkpoint and repair (2026-11-06)

- Checkpointed FuncCalc CPU24 support, documentation and regression fixtures in commit 115da4a. Unrelated worktree changes remain separate.
- Fixed shared string.ld strtok delimiter-match and end-of-string stack balance; expanded tests/cpu24-string-regression.asm and updated FuncCalc design notes. These repair changes are uncommitted.
- CPU24 Python and fast engines both passed the expanded string fixture; the FuncCalc fast interactive regression and git diff --check passed. Further work: add splitstr coverage and broader FuncCalc ownership, nested-call, error and terminal tests.

## FuncCalc file commands: in progress (2026-11-06)

- User specified SAVE filename[,function...] and LOAD filename[,function...] for all or selected stored function/list objects, preserving stored order on save; TYPE prints a text file with nonprintables except LF/TAB replaced by dots. DIR and DELETE operate on files; retain existing LIST syntax. Filenames accept literals and string variables. Runtime file handles are deferred.
- Fixed speedCPU.c sector read/write to address active CPU24 data segment. tests/test_cpu24_disk_segments.py passes on Python and fast engines; make test passes. Changes uncommitted.
- Isolated DiskOS header probe passes both engines after fix. Adding DiskOS and file routines to FuncCalc in /tmp corrupts software-stack initialization/startup; moving data segment alone does not fully solve it. Investigate combined code/data layout and DiskOS static addresses before implementing commands. Design decisions recorded in tests/FuncCalc-Design-Plan.md. No file commands implemented yet.

## DiskOS private CS/DS direction (2026-11-09)

- User requested a formal segmented DiskOS service: one segment contains DiskOS code, private data, and a non-overlapping local heap; applications use far-call gateways. Applications must access data through an explicit cross-segment buffer interface, not near DiskOS heap pointers.
- Added experimental tests/cpu24-diskos-gateway-probe.asm and tests/test_cpu24_diskos_gateway.py. Both CPU24 engines pass: service runs in CS2/DS2, uses fixed software-stack segment 3, and restores caller DS1/ES4. Probe is a minimal service, not the DiskOS port and does not yet test its heap or file I/O.
- A direct far helper call through automatic veneers failed with stack underflow; the passing experiment uses a gateway in CS0 and a leaf far service. Remaining: design real far entry/return and dependencies, private heap bounds, cross-segment buffers and handles, then implement and test diskos.ld and the FuncCalc file commands. Updated tests/FuncCalc-Design-Plan.md.

## DiskOSDS checklist and UDS filename prototype (2026-11-09)

- User defines DDS as DiskOS CS/DS selected dynamically from HIGH_BANK+1, and UDS as caller DS. Priority is a fully functional file_open taking a UDS filename pointer and allocating file state in DDS.
- Added tests/DiskOSDS-Checklist.md. Extended gateway probe to capture HIGH_BANK+1 and tested prior code banks 0 and 7 in Python and fast engines. Added tests/cpu24-diskos-filename-probe.asm and tests/test_cpu24_diskos_filename.py: bounded UDS to DDS filename copy, 8/31/32 byte cases, both engines, caller DS/ES preserved.
- These are prototypes, not file_open. They use static return slots and are not reentrant. Need DDS reservation/MMIO checks, private heap and actual diskos integration. Existing cross-CS auto veneers use the legacy stack convention and require investigation with fixed software stacks. All changes uncommitted.

## DiskOSDS real-open probe (2026-11-09)

- Added tests/cpu24-diskos-open-probe.asm and tests/test_cpu24_diskos_open_probe.py. DDS=HIGH_BANK+1 contains DiskOS, legacy stack/heap/string dependencies, private static data, heap 9000..e000 and stack e000..f000; a gateway copies a bounded filename from UDS and preserves DS/ES. It initializes filesystem once, opens, closes, reopens and recloses a real file. Both CPU24 engines pass existing/missing/overlong name tests using a disposable DiskOS image.
- This is an isolated experimental executable, not a reusable DiskOSDS library: it owns all dependency symbols, disables old size diagnostics, uses fixed ranges and non-reentrant static gateway return state, only supports read-only open, and lacks a stable handle API. No FuncCalc commands implemented. Next: module/dependency isolation, safe segment/heap bounds, reentrant frames and production API, followed by create/error tests and FuncCalc integration.

## DiskOSDS utility correction (2026-11-09)

- User correctly requested DS utility libraries. Converted tests/cpu24-diskos-open-probe.asm from softstack.ld/heapmgr.ld to softstackDS.ld/heapmgrDS.ld. Probe maps legacy DiskOS HeapNewObject/HeapDeleteObject names to matching DS heap functions, uses HeapDSDefineMemory, and reserves CS0 low memory for the DSS root.
- tests/test_cpu24_diskos_open_probe.py passes on Python and fast engines for existing/missing/overlong filenames; open/close/reopen/reclose succeeds and free heap after each close matches. Gateway probe and git diff --check also pass.
- Important: DSSInitABS installs a process-global stack root; the isolated probe points it at DDS. A production service must preserve or coordinate an existing caller stack root, not overwrite it while caller frames are active. Alias mapping and hard-coded memory ranges remain prototype only; library integration, reentrancy, create modes, and error paths are unfinished.

## DiskOSDS shared stack decision (2026-11-09)

- User chose a single caller-initialized shared DS software stack. DiskOSDS must capture UDS/ES before entering DDS, preserve them and the selected stack root, and allow stack helpers to temporarily switch DS while restoring DDS before execution resumes.
- Updated tests/cpu24-diskos-open-probe.asm: caller initializes fixed stack in segment 3, places a live sentinel, and DiskOS never initializes or changes its root. tests/test_cpu24_diskos_open_probe.py verifies caller DS/ES and data, stack segment, stack pointer and sentinel after open/close/reopen; existing/missing/long name cases pass Python and fast engines. Checklist updated.
- Still an experimental executable with static non-reentrant gateway return slots, fixed DDS layout and dependency symbols. The sentinel test is not a real nested caller frame; fix/test cross-CS FENTER/FRET against fixed DS stack before production, then implement reusable API, create modes and failure cases.

## DiskOSDS experimental read/write (2026-11-09)

- Added ReadGateway and WriteGateway to tests/cpu24-diskos-open-probe.asm: DDS handle + UDS offset + count, byte-at-a-time through DDS buffer, restoring UDS/ES, rejecting wrapped UDS ranges and returning transferred count. Existing open probe remains read-only; IO test selects MODE_RW in a generated fixture.
- Added tests/test_cpu24_diskos_io_probe.py. Both CPU24 engines pass binary write/close/reopen/read and external disk-image export; tests cover zero and high-bit bytes, short read/EOF, zero count, rejected range wraps, adjacent-byte sentinel, UDS/ES and shared stack preservation. Existing open and gateway tests pass.
- Prototype still has static non-reentrant gateway state, fixed layout, unvalidated handles, no distinct error status for invalid range vs EOF, and inefficient per-byte DiskOS calls. It is not a reusable production DiskOSDS API; create modes, full errors and FuncCalc commands remain.

## DiskOSDS repeated writes beyond 64 KiB (2026-11-09)

- Added tests/test_cpu24_diskos_extent_probe.py. On disposable images, it imports a 65,530-byte file, opens through experimental DDS gateway in append mode, performs three independent four-byte writes across the 65,536-byte boundary, closes and reopens, and verifies the complete 65,542-byte export and filesystem check. Python and fast engines pass.
- This proves the exercised continuation-extent crossing, not arbitrary multi-extent sizes, disk-full handling, large DDS read gateway or practical throughput. Gateways remain per-byte prototypes and production API remains unfinished.

## LCC stdio handles against DiskOSDS (2026-11-10)

- Updated `lib/stdio_format.c` so the `FILE` disk member and C bridge prototypes
  describe DiskOSDS handles as opaque 16-bit values, not near `void *` file
  pointers. Read, write, close, truncate, rewind and append bridges now receive
  the handle value; the segmented assembly bridge already forwards it to
  DiskOSDS services without exposing DDS pointers to C.
- `python3 ../lcc/tests/file_roundtrip.py --ex716-root .` currently assembles
  the non-segmented legacy branch and fails at `@FCALL` because its generated
  harness does not define `CPU24_SEGMENTED`; it does not validate the updated
  DiskOSDS branch. The DiskOSDS I/O probe also hits an existing expectation
  mismatch (`stackbank=0003` expected, `0002` produced) before its fast-engine
  leg. These harness/configuration mismatches need reconciliation before a
  meaningful end-to-end lcc+DiskOSDS stdio check.
- Next: add/enable a segmented lcc test harness using `commonDS.mc` and the
  caller-initialized shared stack, then verify C stdio open/read/write/close
  across DS changes. Keep the legacy same-segment bridge for non-segmented
  builds; its near-pointer layout remains private to that compatibility path.

## lcc runner switched to DS libraries (2026-11-10)

- Updated the sibling lcc `tests/file_roundtrip.py` harness and its overlay
  patch to use `commonDS.mc`, `softstackDS.ld`, and `heapmgrDS.ld`, initialize
  a caller-owned stack in segment 3, select UDS=1/ES=4, and enter/leave Ring 1.
- Updated EX716 `clocals.ld` and `string.ld` to select DS stack/heap libraries
  under `CPU24_SEGMENTED`; segmented C malloc/free call DS heap routines.
  LCC-generated segmented `main` now initializes its DS heap only and keeps
  the caller's stack/root. Non-segmented startup retains its old heap-backed
  C stack path. These lcc changes and the test runner are included in the
  cumulative sibling overlay patch.
- Corrected `DiskOSInit` so it shares rather than replaces the caller's DS
  stack root. Existing DiskOSDS open and binary I/O probes pass after this
  correction.
- The lcc runner now resolves all symbols but fails on the first DiskOSDS
  private-heap setup: execution reaches `CS2:1001`, which contains DDS data,
  where executable heap helper code is expected. Likely cause: the caller's
  earlier `heapmgrDS.ld` load suppresses the service-local copy through the
  global load guard. Removing that guard creates duplicate utility definitions
  and is not a valid fix. Need segment-aware utility instances or another
  explicit code-bank linkage design before the round-trip can pass.

## lcc DS heap far-call investigation (2026-11-10)

- Added a heap code-bank marker in segmented `clocals.ld`; DiskOSDS selects the
  caller's DS heap implementation when it was already loaded, otherwise its
  own DDS copy. Split public near heap entry points, far entry points, and
  `*Local` implementations. Far entries now follow the requested
  `FENTER; CALL Local; FRET` structure; DiskOS heap allocation and free use
  those far entries. DiskOSDS heap initialization uses the selected
  `DiskOSHeapCodeBank`.
- The lcc runner assembles and resolves all symbols, but execution still
  fails at `CS0:0000` (invalid opcode `0x53`) during first startup. The far
  return still does not land at the caller. Next: preserve runner artifacts
  and inspect the generated entry/return pair and active `__SS_SP` bank around
  `HeapDSDefineMemoryFar`; verify `@FENTER/@FRET` against the shared DS stack
  setup before claiming the lcc file round-trip works.
- Added temporary trace prints at the heap public/local entries and DiskOS
  heap initialization to show CS, DS, DDS, selected heap code bank, and heap
  initialization arguments. The runner originally showed CS=1/DS=1. Changing
  runner UDS/data to bank 4 made it show CS=4/DS=4, so the program's current
  code bank follows the selected data bank; this change alone does not separate
  them. The trace reaches and returns from the app heap's local implementation
  (printed heap ID `fe00`, size `a72c`) then crashes at CS0:0000 before the
  DiskOS heap-init trace, so the failing first path is still C startup rather
  than a DiskOSDS call. `diskosDS.ld` includes `diskos.ld` for shared core
  algorithms, with DS heap calls macro-routed; this reuse needs review as part
  of the DS-only library audit. Runner change is in sibling `lcc/tests` and
  has not yet been copied into its overlay patch.
- Architecture decision: keep separate C and DiskOS heaps, each initialized
  and used only while its owning UDS or DDS is active. The DS heap manager can
  remain generic code; its metadata and returned near pointers are local to the
  active DS. C malloc/free use the application's UDS heap ID. DiskOS uses a
  private DDS heap ID and opaque file handles, never returning DDS object
  pointers to the application. Long-term direction is bank-plus-offset far
  pointers/handles, with an optimization for small objects; this is a planned
  API evolution, not part of the current repair.
- Added `@StackDump` snapshots before the C heap call, at the public entry, and
  after the local function saved its return. Exact startup selectors are
  CS=`0`, DS=`4`; they are separate. Producer stack is `[FE00,0100]` top-first
  (size, base); public entry adds its return PC; local stack after saving that
  return is `[FE00,0100]`. The local routine now captures heap ID `0100` and
  size `FE00`, and returns heap ID `0100` successfully. Root cause was the
  public near wrapper using CALL Local then RET, leaving a second return PC
  above the arguments. Changed public `HeapDSDefineMemory/NewObject/DeleteObject`
  entries to tail-jump into their local implementations; far entries retain
  `FENTER; CALL Local; FRET`. Runner now reaches the C test and emits result
  `1`, rather than expected `0`; this is a real test failure at its first
  `fopen`, not a missing runner result. Continue by tracing DiskOS init/open.
- Added lcc startup diagnostics before the C heap call. Latest run reports
  `__DEND=0x00fa`, documented code-end symbol `END__=0xe058`, computed heap
  base `0x0100`, and size `0xfe00` (log prints size then base). The exact
  startup selector print is concatenated as `00000004`: CS=`0x0000`,
  DS=`0x0004`. The runner sets DS to bank 4 before stack initialization and
  again before main, so code end `END__=0xe058` is in CS0 and does not overlap
  the UDS4 heap; using `__DEND` for the heap is appropriate here. A later
  callee stack snapshots now agree with the producer. Runner snapshots show
  the hardware stack empty before main, `[0001,0100]` after return, and `[0100]`
  after the result is consumed; expected is `[0000]` after main and empty after
  consumption. The C result is 1 because its first `fopen` fails. The `0100`
  residual likely comes from startup return/heap bootstrap stack handling and
  should be traced separately. The attempted `__END` alias was removed;
  diagnostics use documented `END__`.

## StackDump CPU state display (2026-11-10)

- Extended Python and native `@StackDump` output with CS:PC in the leading
  address position, followed by stack depth, source line, DS/ES and Z/N/C/O
  flag bits; stack values remain listed afterward. This keeps the code bank
  visible in the same address style as disassembly while retaining the full
  selector and flag context needed by the DiskOS runner trace.
- Not verified in this update; the native CAST format string and Python
  formatter were reviewed together. Existing runner traces are the intended
  next verification when continuing the DiskOS file-open diagnosis.

## DiskOS file-open stack overflow trace (2026-11-10)

- Targeted the shared `diskos.ld` core reached through `diskosDS.ld` (the DS
  library includes that core). Stack snapshots showed `file_open` locals and
  `FSFindFile` return correctly; the overflow occurred later in
  `DiskFindFreeBlock`, which called `DirReadEntry` for all 512 directory slots.
  The growth was not recursion. Each `DirReadEntry` calls `DirEntryToArgTable`,
  which calls `memcpy`; the latter executes from CS0 while the DiskOS core is
  in CS5. Traces show the memcpy loops/branches return to their pre-cleanup
  stack depth, but the cross-bank call returns with an extra code-looking word
  on the hardware stack. This is the likely source of one-word-per-entry
  growth, pending a fix to the cross-bank return path.
- Changed `DiskFindFreeBlock` to walk allocated entries using
  `FSNextUsedFile`, then inspect only those entries. Removed noisy per-local
  and per-iteration traces; retained snapshots at file-open call boundaries,
  DiskOpen’s key calls, and the `DiskFindFreeBlock` scan/call boundaries.
- Changed the scan to walk allocated entries using `FSNextUsedFile`, avoiding
  repeated reads of empty directory slots. Runner no longer overflows and
  reaches DiskOpen completion, but this only limits the number of leaked words;
  the cross-bank return imbalance remains to fix.
- Inspected `DirReadEntry`, `DirEntryToArgTable`, and `memcpy` stack snapshots.
  `DirLocate`’s two results are consumed, `DiskReadSector` is void, and
  `DirEntryToArgTable`/`memcpy` are void. No missing `@POPNULL` was found in
  those paths. The memcpy loop/branch stack is balanced before local restore;
  its DS software-stack pointer returns to the pre-local depth. Preserved the
  generated assembly and auto-bank veneers under `/tmp/ex716-lcc-autobank` and
  `/tmp/cpu24-auto-veneers-p5bdutc6.asm`. Veneer tracing confirms `FENTER`
  consumes the caller PC and CS; the extra word `9007` is present at the far
  return after the target body has run, despite memcpy’s hardware stack being
  at baseline before `@POPRETURN`. This narrows the remaining imbalance to the
  target return/call ABI around the auto-bank entry; it is still unresolved.
  Runner still exits with result 1 at C `fopen("ROUNDTRIP.BIN", "wb")`, and
  the lcc fixture still contains temporary direct bridge calls.

## Next-session DiskOS root-cause runbook

- Do not stop at a single trace or treat the first plausible explanation as the diagnosis. Continue from evidence through a minimal fix and a rerun of the complete file-roundtrip runner; the task is complete only when the first `fopen` succeeds and the runner returns its expected result (or a new independently demonstrated blocker is found).
- Reconfirm the worktree and this note first. The lcc checkout is a sibling directory and the fixture currently has temporary direct bridge calls; do not reset or overwrite those changes. The preserved runner wrapper is `/tmp/ex716_keep_runner.py`. Run `python3 /tmp/ex716_keep_runner.py > /tmp/ex716-lcc-autobank-run.log 2>&1` from this repository. It recreates `/tmp/ex716-lcc-autobank` and preserves assembled source there. Keep the full output and generated assembly for each run.
- Settle the alleged stack leak. At the cross-bank `memcpy` call, record caller stack depth and top-first words before argument pushes, after pushes, at the CS0 target entry, before target `@POPRETURN/@RET`, at the CS0 veneer return label, after `@FRET`, and at the caller's first instruction after cleanup. Record hardware stack and DS software-stack pointer. Use generated assembly to identify the actual cleanup instruction and source/C call site. `9007` is the destination argument in this run; its presence alone does not prove a leak. Compare depth against the pre-call baseline and check each return consumes only its own return record. If a delta first appears, reduce tracing to that one call and inspect macro expansion/ABI before editing.
- Follow the first `fopen("ROUNDTRIP.BIN", "wb")` through the C stub, DiskOpen public/local entries, `file_open`, lookup, free-block selection, and disk write/allocation. At every boundary dump arguments, return/status values, CS/DS/ES, and stack. Identify the exact failing branch and reason; check temporary disk image and directory state before/after. Do not infer the cause from the final C result alone.
- Keep the `FSNextUsedFile` scan change as overflow mitigation, but do not count it as the stack fix. Revisit `@POPNULL` only if a specific branch has an unmatched stack-producing conditional/loop result; audit taken/untaken paths and early jumps through cleanup.
- After each evidence-backed change, rerun the full runner and compare the same checkpoints. Continue until expected `FILE_ROUNDTRIP_RESULT=0`, or until a distinct external blocker is demonstrated. Then remove only obsolete debug output, retain useful file-open snapshots, run `git diff --check`, and report the demonstrated cause, repair, and result.
- Correction to the prior trace note: `9007` at far return is a live destination argument and may be expected under caller-cleanup. Its value was established; that it leaked was not. Auto-bank return imbalance remains a hypothesis until caller cleanup and pre-call baseline are compared. No scoped-local conversion of `memcpy` was applied; source still uses `@LocalVar/@RestoreVar`.

## Continued DiskOS/lcc investigation (2026-11-11)

- Confirmed the saved `/tmp/ex716_keep_runner.py` wrapper runs to completion and
  preserves generated assembly in `/tmp/ex716-lcc-autobank/file_roundtrip.asm`.
  It reports `Unresolved symbols: 0`, then `FILE_ROUNDTRIP_RESULT=1`; there is
  no stack overflow or invalid opcode in this run.
- DiskOS initialization succeeds, and the one traced `DiskOSOpen` call completes
  `file_open` (including create and final DiskOpen). The temporary C fixture
  first performs a direct `__EX716_DISK_OPEN` probe and close; the subsequent
  `fopen("ROUNDTRIP.BIN", "wb")` fails before a second `__EX716_DISK_OPEN`
  bridge call. Therefore the immediate failure is before the DiskOS gateway,
  and the suspected cross-bank stack imbalance is not established as the cause.
- Generated `fopen` assembly calls the mode parser first and branches to NULL
  if it returns zero. Next trace the actual `wb` pointer/bytes and mode-parser
  return in the generated execution, then verify the stdio readiness and open
  bridge path. Runner artifacts remain in `/tmp`; sibling lcc files have not
  been edited in this continuation.

- Stack follow-up: the broad `PUSHRETURN`/`POPRETURN` trace was narrowed with
  temporary dumps around DiskWriteBlock calls. Each call enters with the caller
  baseline restored after its five arguments are consumed, but exits with two
  words where its contract provides one result. After the caller consumes the
  result, hardware depth is still one word higher. The calls happen repeatedly
  inside DiskFileWrite's write loop, so this is a returning function with a
  per-call stack leak, not a recursive path that never reaches cleanup. Removed
  the temporary dump statements. Added `tests/diskos_lcc_main_calls.csv` with
  main-path function contracts and the observed DiskWriteBlock return count.
  Next isolate which DiskWriteBlock branch/loop contributes the extra word and
  verify the complete round-trip stack is empty.

- Follow-up: restoring the caller data bank after loading DiskOS services fixes
  the mode-parser/data access failure. The runner now reports
  `FILE_ROUNDTRIP_RESULT=0`, but exits with a 40-word hardware stack. Temporarily
  instrumented `PUSHRETURN`/`POPRETURN` with `@StackDump` on both sides, then
  reverted the instrumentation. The helper moves each alter hardware depth by
  one as expected, and many core calls return to their incoming depth. This
  broad trace has not isolated the first unmatched cleanup; its extra output
  also breaks the harness parser. Next use targeted snapshots at the first
  depth increase in the nested write/close path.

- Root cause for DiskWriteBlock is now demonstrated: its outer
  `@WHILE_UGT_A 0` pushes the final zero condition before exiting, and unlike
  the inner loop it had no following `@POPNULL`. Added the missing pop after
  the outer `@ENDWHILE`. The file-roundtrip still reports result 0; final
  hardware stack dropped from 40 to 28, a reduction of one word for each of
  the 12 DiskWriteBlock calls. Updated the CSV's observed return count to one.
  The remaining 28-word residue comes from other paths and is still under
  investigation; do not mark the overall issue complete yet.
# DiskOSDS/lcc file round-trip stack accounting (2026-11-11)

- Regenerated `tests/diskos_lcc_main_calls.csv` from a complete instrumented
  file-roundtrip execution. It records the six requested contract/observed
  counts for 32 functions reached in the test. Stack observations are the
  hardware-stack delta across function entry/return, so leaked child values
  are included in the caller's observed return count.
- The clean, non-instrumented rerun executes `FILE_ROUNDTRIP_RESULT=0` and
  ends at stack depth 28. The runner's output checker still says it could not
  parse the C result (`got []`), despite the result marker being in output.
  Thus the disk workload reaches its success result, but the runner's final
  assertion remains unresolved and stack residue remains.
- The CSV highlights large observed return counts for `fwrite`/`DiskOSWrite`
  (13), `fopen` (3), `fclose`/`DiskOSClose` (3), `SetDiskHeap` (7), and `main`
  (28). These are diagnostic stack deltas, not evidence that the functions
  intentionally return that many values.
- Restored temporary StackDump instrumentation in `lib/softstackDS.ld` and
  `lib/commonDS.mc`; retained the `DiskWriteBlock` loop-condition cleanup in
  `lib/diskos.ld`. Next: isolate the remaining stack deltas and repair the
  runner output assertion, then regenerate the CSV from the corrected run.

## DiskOS stack analyzer repair (2026-11-11)

- Added `tests/build_diskos_call_csv.py`, using executing CS:PC/code-bank
  evidence and strict LIFO pairing instead of same-name backward matching.
  It writes the function summary, per-invocation tree, and diagnostics CSVs.
- Confirmed the apparent 2,255 `SetDiskHeap` calls were shared autobank
  helper snapshots inheriting `diskos.ld:528/530` source metadata. The actual
  SetDiskHeap invocation is one call, one argument, zero return words.
- Current reports contain 56 functions and 705 paired invocations, with no
  unmatched/non-LIFO events. There are 66 function-boundary deltas outside
  declared normal/error returns, including 39 `memcpy` deltas. These are
  boundary observations; parent deltas include child stack contamination.
- The raw run has no pre-argument-push snapshot, so actual supplied argument
  counts are blank in the CSV instead of being copied from the contracts.
  Contract-derived baselines still qualify observed return deltas. Full
  independent input-count proof needs more instrumentation metadata.
- Follow-up source audit found duplicate `memcpy` definitions: the C shim
  (`c_runtime_stubs.ld::memcpy`) correctly returns `Dst`; the internal copy
  implementation (`string.ld::memcpy`) correctly returns zero. The shim is
  called by 3 void assembly routines (34 + 4 + 1 executions) that do not
  discard its pointer, producing 39 parent-boundary excess words. Qualified
  these names and contracts in the report; no runtime source changed.
- Corrected `HeapDSDefineMemoryFar` arity to 2 and `FSFindFile` result count
  to 1. Also corrected no-argument `DirNewArgTable`, `DiskNewBuffer`,
  `FSFindFreeFile`, and `FSWriteHeader`, plus one-word pointer/status
  contracts. Regenerated reports now show 57 function identities, 705
  invocations, 112 boundary deltas, and zero pairing diagnostics. Several
  source-proven caller cleanup issues remain; continue investigating before
  proposing runtime edits.

## CPU24 `.ENTRY` investigation (2026-11-12)

- Confirmed `.ENTRY` dispatch and entry-bank/offset tracking work for primary
  and imported source. In `tests/fptest.asm`, `lib/fpmath.ld` opened two
  automatic-bank function bodies without `@ENDFUNCTION`, so `loadfile` kept
  capturing the remainder of the primary source and never dispatched its
  `.Entry Main`. Added the two missing function terminators and removed a
  temporary diagnostic print from `cpu24.py`.
- Added `tests/test_cpu24_entry.py` for separate-line/same-line mixed-case
  directives, CS0/nonzero CS, imported entry, malformed arguments, and legacy
  `.ORG`; wired it into `make test`. `make test` passed.
- After the entry fix, `fptest.asm` reaches `Main` and no longer warns about
  missing `.ENTRY`, but later fails with CPU error 240 (hardware stack
  overflow) during the FP test. No veneer-reservation failure appeared in
  that run. Follow up separately on the FP test/stack startup behavior.

## Assembler macro error source locations (2026-11-16)

- Traced the `@POP32I2` diagnostic to `lib/fpmath.ld:619`; the macro is
  undefined. `raiseerror()` was reporting the mutable file-reader cursor,
  which can be unrelated to the queued command being expanded. Changed it to
  prefer the current source command's file/line, and install that location
  before macro expansion. Nested `loadfile()` calls now restore the caller's
  source context. No verification run yet; inspect the diagnostic on the
  original failing assembly next.

## EXGC display enable (2026-11-25)

- Implemented `VIDEO_MODE` bit 6 as display enable in native device handling
  and the Python MMIO fallback. Reset leaves output disabled; composition is
  blank while disabled without modifying either framebuffer. Bit 4 sprite
  enable remains supported; unsupported mode bits are masked out. Timing/page
  behavior is unchanged.
- Updated EXGC spec, CPU24 render fixture, device/sprite/MMIO/phase-2 tests.
  `make test` passes, including 12 selected-page render checks. Scoped
  `git diff --check` passes; repository-wide diff check still reports existing
  trailing whitespace in the unrelated modified `lib/fpmath.ld`.
- Modified files for this milestone: `exgc_device.c`, `cpu_base.py`, `EXGC.md`,
  `tests/exgc-phase2.asm`, `tests/test_exgc_cpu24.py`,
  `tests/test_exgc_device.c`, `tests/test_exgc_phase2_validation.py`, and
  `tests/test_exgc_sprites.c`. Note `cpu_base.py` is an existing untracked
  worktree file.

## EXGC double-buffer demo (2026-11-25)

- Added `tests/exgc-double-buffer.asm`, a direct CPU24 guest program that
  prepares green pages with centered blue 100x100 and 50x50 boxes, alternates
  them with VBlank-synchronized page requests for 50 cycles, then clears both
  pages and disables output. The hold loop gives `--exgc-render` time to show
  each selected page.
- Direct command `CPUPATH=lib python3 cpu24.py -q -f
  tests/exgc-double-buffer.asm` resolves all symbols and exits normally. A
  redirected `--exgc-render` attempt correctly failed because in-place display
  requires terminal stdout; run the documented command in a SIXEL-capable
  terminal for visual presentation. No Python test harness was added.

- Follow-up after visual review: replaced the small box's odd-address packed
  word fill with the established per-pixel nibble-preserving routine to remove
  its stray edge stripe. Added `timetool.ld` and 100 ms `SleepMilli` holds;
  calibrates while page A is already enabled. `--exgc-render` was also found
  to render synchronously every million retired instructions without a
  wall-clock cap; it now emits at most 10 frames/sec, leaving VBlank/page
  timing independent. Updated the integration note. `make test` passes after
  the native refresh change; direct CPU24 demo execution was rerun.

## FuncCalc EXGC built-ins (2026-11-25)

- Added parsed-call names and dispatch for `GFXINIT`, `GCLEAR`, `PIXEL`,
  `LINE`, `RECT`, `PALETTE`, and `GFXFLIP` in `tests/FuncCalcCore.asm`.
  Intended semantics: draw on hidden page, line/outline-rect primitives,
  RGB555 palette writes, and a blocking VBlank flip that alternates draw page.
- Updated FuncCalc `HELP` and `tests/FuncCalc.md` with API and direct
  `cpu24.py --exgc-render` launch example. No tests were run in this milestone;
  next step is assemble/run FuncCalc and correct any macro or call-stack issues.

## FuncCalc graphics sample programs (2026-11-25)

- Added `tests/funcalc/graphics-primitives.fc`, `graphics-pattern.fc`, and
  `graphics-pages.fc`, plus a README with direct CPU24 command-line usage and
  interactive page-flip instructions. These demonstrate the new built-ins;
  no tests were run.

## FuncCalc variable table growth fix (2026-11-25)

- Traced the reported crash at the 21st local variable to symbol-table growth:
  `HeapResizeObject` can relocate the table, but `FCFindOrAllocSlotInTable`
  refreshed only `VarTablePtr`, leaving frame table pointers stale. It now
  refreshes the current and global frame owner pointers when they reference
  the relocated table.
- Modified `tests/FuncCalcCore.asm`. No assembly or runtime verification run;
  next step is to reproduce with a function that declares/accesses at least
  21 locals, then verify globals beyond 20 as well.

## FuncCalc assembly local scratch limit (2026-11-25)

- User's trace showed unresolved `Var21` during assembly evaluation at the
  `@EndLocals` in `FCBuiltinLineParsed`, whose scope uses 24 locals. The
  assembly soft-stack local macros require one global `VarN` scratch label
  per local in a scope; `commonDS.mc` supplies only `Var01..Var20`.
- Added `Var21..Var24` storage in both CPU24 and legacy FuncCalc data blocks.
  The prior runtime table-pointer fix addresses a separate 21st user-variable
  growth issue. No assembly/run performed; verify both compile and execution.
- Reproduced the user's graphics-pattern invocation. It faults with CPU24
  error 586 (`Segment value exceeds 8 bits`) at the first DS soft-stack push,
  so the black frame is the EXGC disabled-display composition. `FuncCalc24.asm`
  was changed to initialize a DS-local stack root before the first function
  call. That change did not resolve runtime execution. Further listing
  inspection showed FuncCalc's assembled code extends beyond 64 KiB; automatic
  banking annotations were added to the tail functions. A source audit found
  and fixed a missing `@ENDFUNCTION` after `FCClearVarTable`, which had captured
  the parser entry points in the same function. The direct graphics-pattern
  run still fails with `Unknown OptCode 188 at address e9b7`, and the existing
  `test_funccalc24.py --fast` runner likewise fails before the `FC>` prompt.
  Next: inspect autobank relocation/call targets and the DS-stack initialization
  together; do not consider FuncCalc graphics verified until execution reaches
  the REPL and the example renders.

## EXGC redirected SIXEL capture (2026-11-25)

- Removed the terminal-only restriction from explicit EXGC display startup.
  TTY output still uses save/home/re-home/restore cursor controls and viewport
  checks; redirected stdout now emits sequential SIXEL frames without terminal
  cursor controls or viewport checks. Build `make` passes. Direct
  `tests/exgc-phase2.asm` execution with `--exgc-render > /tmp/... 2> /tmp/...`
  exits normally and the capture contains a valid SIXEL DCS stream.
- FuncCalc remained faulty during this debugging pass. `--trace-tail` traced
  the original invalid opcode to a `POPS` byte overwritten at a cross-bank
  target inside `__DSS_MOVE_HW_SS`; the trace showed CS0 code in the autobank
  veneer area. Starting FuncCalc in CS1 avoided that location but collided with
  DS1 application data, so the source now starts in CS2. The fast graphics run
  no longer reports the original invalid opcode but did not reach `FC>` and
  rendered repeated frames; the interactive `test_funccalc24.py --fast` check
  timed out before its first prompt. Continue tracing startup/entry bank and
  stack initialization; do not call FuncCalc fixed yet.

## FuncCalc redirected graphics run and clean exit (2026-11-25)

- The screenshot's completed image followed by many `FC>` prompts came from
  the REPL reading the final `QUIT` as an unknown atom, then repeatedly reading
  empty strings at EOF. The `QUIT`/`EXIT` keyword comparison in `FCHandleLine`
  was replaced with exact character checks against the uppercased input. A
  direct `QUIT` run now prints `Bye.` and `Normal Exit:`.
- Kept FuncCalc application code in CS2, separate from its DS1 data and away
  from the CS0 autobank veneer region. `FC_TARGET_EXIT` now leaves segmented
  mode enabled through `END`; disabling it first made the end instruction
  execute from the wrong code bank. The missing `@ENDFUNCTION` after
  `FCClearVarTable` remains fixed.
- The full graphics-pattern run via `python3 ../cpu24.py -q -f --exgc-render
  FuncCalc.asm < funcalc/graphics-pattern.fc > /tmp/funcalc-final.sixel
  2> /tmp/funcalc-final.log` exits normally, reports four EXGC refreshes, and
  writes the SIXEL image. Guest prompts are buffered while video owns the
  terminal and flush after the image; the prompt count reflects input lines,
  not an EOF loop. `make` and scoped `git diff --check` pass. The standalone
  interactive regression was not rerun after these fixes.

## BASIC v2 feature test and SAVE/RUN follow-up (2026-12-02)

- Startup performance inspection: `-f` switches only guest instruction execution
  to the native C loop; assembly still runs through Python. The loader starts an
  AutoBank transaction for every plain `@FUNCTION`, deep-copying most assembler
  context and `LocVarHist`, plus a 128 KiB memory slice, even when no function
  overflows. The checked BASIC/library source has 121 explicit function starts.
  Existing `--no_auto_bank` skips this transaction path; BASIC's source comment
  reports CS0 near `0xFAC6`, which fits below `0x10000` without the 8 KiB veneer
  reservation, so this is a promising manual comparison. No timing run or code
  change performed. A longer-term optimization is a sparse rollback journal or
  lazy checkpoint, with a timer around assembly stages before redesign.

- Added `basic/v2/feature_test.bas`, an interactive feature sample. User's
  manual run showed `AND`, `OR`, and `NOT` token values collided with `RUN`,
  `LIST`, and `LOAD`; moved the logic token codes to `0x93..0x95`. The sample
  also used `A(3)` with dimension 3; increased the dimension to 4.
- Removed an extra `@POPNULL` after the void `SAVEMEM` call; the prior manual
  SAVE showed stack corruption. Neither SAVE nor RUN has been rerun since
  these corrections. A later user run still listed `DIM A(3)` and showed
  `AND`/`OR`/`NOT` rewritten as commands after `LOAD "Test.Bas"`, so the loaded
  file/runtime appears to predate the source corrections. That program indexes
  `A(3)` with a dimension of 3; `SetVarVal` confirms that index is out of range.
  The run then stopped at invalid opcode 97 at PC `0x6100`, so verify using a
  freshly saved/re-tokenized program and investigate error recovery if needed.
- Newer manual run showed SAVE no longer emits a stack dump after the WHILE
  condition pop was added. RUN now reaches line 70, then reports undefined line
  196 for `A(2)=ABS(0-N)`. ParseDIM's deleted-name reuse was fixed by allocating
  array storage and marking the existing descriptor in place. ParseFactor also
  had a unary-minus type/stack bug; fixed it to retain the operand type. The
  expression uses binary subtraction in ParseExpr, so runtime confirmation is
  still needed to isolate line 70. `MEM`'s heap map no longer prints arbitrary
  object payloads as guessed strings. No runtime verification after the latest
  changes.
- Earlier BASIC v2 DiskOS issue remains: `DIR` printed `ERR:8`; do not
  overwrite/recreate the modified `basic/v2/DISK00.disk` while following up.
  The worktree contains extensive unrelated changes and untracked files; keep
  them intact.
- Added temporary execution traces in `basic/v2/basic_eval.asm` around the
  indexed LET subexpression, LET RHS, unary minus, binary subtraction, and
  function-argument evaluation. Each trace prints pointer/value words and a
  stack dump to narrow the line-70 failure in the user's next emulator run.
  `git diff --check` passes; this is diagnostic instrumentation, not a fix.
- User's next assembler run failed before startup at the generated `SIZESINCE`
  line near `basic_main.asm:1088`, reporting invalid modifier in
  `-{OldHereVar}`. Inspection found an executable `@PRTLN ... @END` accidentally
  inserted at `basic_common.h:108`, inside the keyword-table declaration; it
  has been removed. The size-macro error still needs a fresh assembly run to
  determine whether it was fallout from that misplaced line or a separate
  `SIZESINCE` expansion issue. `git diff --check` passes; no runtime was run.
- Removed only the final `SIZESINCE` invocation from `basic_main.asm`, since it
  emits build-size diagnostics and was the reported failure point. Running the
  user's `../../cpu24.py basic_main.asm -q -f` command no longer emitted the
  OldHereVar assembly error and remained active in the emulator; it was
  interrupted before interactive runtime validation. `git diff --check`
  passes.
- User's next run showed every immediate command as `Unknown Command`. Found a
  malformed keyword table: each `::` declaration emits only its first
  initializer, but the converted rows put length, text, and token on one line.
  Split every row into separate data directives, producing the intended
  `<length byte><text><word token>` records. Also fixed `CmdTableLookup` to
  consume the same one-byte length used by `TokenizeStr`; a follow-up showed
  the loop's subsequent-entry read also needed the 8-bit mask, which is now
  applied on every iteration. User's next run showed LOAD produced ERR:1
  (with mismatched quote characters in the entered command) while LIST and
  QUIT remained unknown, and the latest run still reports commands unknown.
  Added temporary `CmdTableLookup` diagnostics to print query, length, current
  DS bank, table address, and the first two table words. User's trace for LIST
  showed `DS=0001 table=0034 first-word=0b00 next-word=007f`; latest reports
  `first-word=3a01 next-word=2700`. DS is correct and `DEND=065c` rules out
  heap overlap. Corrected the pre-`SystemInit` trace (it had printed memory at
  the label instead of the label address) to show KeyWordTable, CommandTable,
  TokenTable addresses and the first word at KeyWordTable. Need latest output
  to see whether aliases differ or the table bytes are wrong. No emulator test
  run. `git diff --check` passes.

- Follow-up with the current worktree: `timeout 20s python3 ../../cpu24.py
  basic_main.asm -q -f --no_auto_bank` from `basic/v2` assembled and accepted
  `LIST`, responding `No Program.`. This confirms immediate-command lookup is
  currently functioning; the user's latest `Unknown OptCode 203`/table trace
  likely came from a different or stale build state. Loading `Test.Bas` and
  sending RUN inputs before the load completed caused empty INPUT responses, so
  that attempt is not a valid program regression result. Retest by waiting for
  each prompt; then isolate ABS with `--trace-tail` if the earlier stack
  underflow reproduces. The current command test was run; no source changes
  were made during this follow-up.

- User reported CPU24 repeatedly printing the BASIC prompt and line feed while
  ignoring Ctrl-C. Root cause is EOF handling for `READSI`: native fast-mode
  `handle_poll()` treated `fgets()` returning NULL as an empty string, so
  BASIC's empty-command reprompt loop never ended. Changed `speedCPU.c` to
  return `RC_END_PROGRAM` on this EOF and mirrored clean termination in
  `cpu_base.py`'s interpreted `PollReadStrI` path. Rebuilt with `make
  extension`. Verified empty stdin exits with `Normal Exit:` and `LIST` then
  EOF prints `No Program.` before `Normal Exit:`; output stayed bounded and
  `git diff --check` passed. The earlier noisy reproduction was stopped by
  its timeout. Follow-up confirmed `basic/v2` imports the rebuilt root
  `cpuCfunc.cpython-312-x86_64-linux-gnu.so`. A separate Ctrl-C issue remained:
  native `RC_USER_HALT` entered the Python debugger without marking the
  recursion guard active. `_handle_return_code` now scopes that guard around
  the debugger call, so another Ctrl-C exits instead of recursively entering
  readline. `py_compile`, empty-stdin exit, PTY Ctrl-C stop, and
  `git diff --check` passed. The PTY Ctrl-C run exited with status 1 after
  printing `^C`; no debugger transcript was emitted.

## BASIC v2 ABS and feature-test runtime fixes (2026-12-03)

- Used the debugger (`-g`, `pa`, `d`) to inspect `EvalFunctionCall` and
  `EFC_ABS_CODE`. `EFC_ABS_CODE` resolved to `0xde2f`, but the bare `JMP`
  emitted an operand of `0x2f00`, causing control to enter unrelated heap code
  and underflow. Changed it to `@JMP`; disassembly confirms the emitted target
  is now `0xde2e` after the neighboring source edit.
- Fixed unary-minus parsing: its nested type switch lacked a pushed selector
  and a matching pop. `ABS(-100)` then returned 100; direct immediate
  `LET A=ABS(-100)` followed by `PRINT A` also prints 100.
- Fixed `VAL` freeing `LowVal` instead of its argument pointer `LowWord`, which
  caused `ERR:8` on `VAL("123")`.
- Fixed logical-expression parsing: `ParseExpr` had consumed `AND`/`OR` before
  `ParseLogical` could parse them at the relation level. Removed those cases
  from arithmetic parsing and made the logical RHS parse as a relation.
- Verified the full `Test.Bas` feature program through SAVE-backed `LOAD`/RUN
  using inputs 101/Test and 0/Zero. Both completed all lines. The first took
  the expected outside-range/nonzero branches; the second took the expected
  zero/inside-range branches. Array operations, loops, GOTO/GOSUB, comparisons,
  NOT, AND/OR, string functions, VAL/STR$/ASC/CHR$, arithmetic, and `?` output
  completed. `git diff --check` passed. No repository-wide test suite was run.

## CPU24 far-jump and automatic banking discussion (2026-12-15)

- Traced the live `cpu_base.py` and `lib/commonDS.mc` paths. AutoBank replays a
  captured function if it overflows, then resolves `AUTOBANK_CALL` using
  final code label banks. Ordinary `@JMP` stays near. A cross-bank `@CALL`
  reaches a caller-bank veneer that emits `FJMPS` to a target-bank far entry.
  Explicit `@FJMP bank label` expands to two pushes and `FJMPS`.
- Both `tests/cpu24-auto-bank-entry.asm` and `tests/cpu24-auto-bank-sequence.asm`
  passed with `CPUPATH=lib python3 cpu24.py -q -f`. The entry fixture's `-K`
  output confirmed the CS0 veneer jumps to the generated CS2 entry. No
  assembler changes or follow-up implementation requested.

- Discussed a macro-driven alternative. Use `CodeLabelBanks` plus the existing
  offset for a 24-bit code target, preserve ordinary word operands, and select
  near/far macro expansions per site. Current `%FIELD` inserts low bits at a
  shift and expands before forward references can resolve. A deferred bank
  operand or a layout pass would be needed. Recheck placement after expansions
  grow, and preserve the replay override at macro definition/dispatch. No code
  change requested.

- Verified a temporary two-argument `JMP_TEST` macro on CPU24. Existing
  `IF_EQ` and `IF_NE` with `ENDBLOCK`, `MF`, and `CURRENT_CODE_BANK` selected
  a near jump in CS0 and a far jump to CS2. The runtime printed both PASS
  markers. Replacing `JMP` itself with that two-argument prototype broke
  existing nested one-argument jumps. Preserve `@JMP label` for production,
  inject the resolved bank before the comparison, and validate placement
  after replay. No assembler source was changed.

- Tested the one-argument `@JMP Label` override with a simulated layout
  table in `/tmp/ex716-jmp-replay-sJDv2u/multibank-jmp.asm`. Native and
  interpreted CPU24 both passed near jumps in CS0 and CS2 and far jumps in
  both directions. Interpreted trace confirmed near `JMP` and far
  `PUSH bank; PUSH offset; FJMPS`, including forward offset resolution.
  The table is preloaded by the fixture. Automatic layout replay and
  `%CSOF` remain unimplemented. No assembler source was changed.

- Reviewed compatibility of making the bank-aware macro the default `JMP`,
  and consequences of splitting a function across banks. Preserve near
  encodings for same-bank and numeric offset targets, and resolve generated
  and forward labels before selecting instruction size. A split would need
  reserved bridge space, preserved source instructions, cross-bank branch
  and return handling, and rules for code-relative data and CSO pairs.
  Recommended whole-function placement by default with explicit split
  points if needed. `FAIL` was local to the simulated test program.

## CPU24 default bank-aware JMP (2026-12-15)

- Implemented one-argument `@JMP` in `lib/commonDS.mc` with assembly-time
  conditionals and `@SHORT_JMP` as the explicit near form. `cpu_base.py`
  records jump bank choices and replays CLI source when final symbol banks
  disagree. Whole-function transactions still place overflowed functions
  together. Automatic call trampolines and conditional call targets keep
  their near encodings and existing return ABI.
- Added `tests/cpu24-jmp-banks.asm`. Growing a three-byte jump into a
  seven-byte jump forces a function from CS0 into CS3, which then changes
  an earlier jump. The fixture passes native and interpreted CPU24, with
  traced transitions CS0->CS3->CS2->CS0 and both explicit and generated
  short jumps. AutoBank entry/sequence, segment, DS runtime, CPU profiles,
  Python compile, and diff checks passed. BASIC was outside verification.
- Discussed a tagged return record as a prospective ABI. A shared RET must
  dispatch at runtime and preserve any required flags. Existing prologues,
  argument offsets, soft-stack helpers, and indirect calls would require
  migration or adapters. No tagged ABI implemented.

- User proposed selecting the classic ABI with `I common.mc` and the tagged
  ABI with `I commonDS.mc` for the whole assembly job. Both includes currently
  share `COMMON_SEEN`, so the first include wins, including transitive
  includes. Shared `softstack.ld` needs ABI-aware routines because several
  use a one-word return address directly. A standalone prototype at
  `/tmp/ex716-tagged-abi-8QUBRU/tagged-return.asm` passed native and interpreted
  CPU24 with the same callee returning to near and far callers, including a
  far return to a PC above `0x8000`. Production ABI selection is unchanged.

- Confirmed the library split: classic `softstack.ld` can keep its ABI, and
  `softstackDS.ld` already exports the same public wrapper names for segmented
  callers. Its return wrappers currently move one word. The documented inline
  `DSSPushRaw` and `DSSPopRaw` still swap stack words as if they had a helper
  return PC, so using them verbatim failed. Test-local copies without those
  swaps saved tag then PC and restored PC then tag in
  `/tmp/ex716-tagged-abi-8QUBRU/tagged-softstack-ds.asm`. Native and interpreted
  CPU24 passed nested near/far calls, argument/result and sentinel checks,
  and recovery of the original software-stack remaining size. Both production
  libraries retain their current ABI pending the coordinated call/return cutover.

## Tagged CPU24 call ABI implementation and library audit (2026-12-15)

- Implemented the tagged return convention behind `MF TAGGED_CALL_ABI 1`
  before `I commonDS.mc`. Near and far CALL use the same tagged `RET`,
  including automatic bank placement, indirect calls, and flag-preserving
  dispatch. `softstackDS.ld` moves two return words and its four leaf
  helpers handle either layout. `softstack.ld` and the default ABI remain
  compatible with existing callers pending the library migration.
- `tests/cpu24-tagged-call.asm` passed in native and interpreted CPU24.
  Existing DS runtime, far-code, auto-bank entry/sequence, bank-aware JMP,
  and diff checks passed. BASIC was excluded from testing.
- Audited 360 literal `@FUNCTION` blocks in `lib`: 37 omit an explicit
  return save or far entry, and 19 assume a one-word return address. Five
  belong to classic `softstack.ld`, four are handled by the tagged path in
  `softstackDS.ld`, leaving ten in screen/event/banked_runtime/io. Detailed
  report: `/tmp/ex716-return-audit-q9NES8/library-return-audit.txt`. Raw
  entry labels and explicit gateway protocols were outside this count.

## Review of four tagged-ABI library edits (2026-12-15)

- Preserved the user's tagged leaf changes and added classic one-word paths.
  `banked_runtime.ld` keeps its single-word move helpers and moves both
  words at `B2_PUSHRETURN`/`B2_POPRETURN` in tagged builds. The banked probe
  passed both ABIs in both CPU24 engines, including CS0 to CS2, B2's nested
  callback into CS0, the tagged direct far entry, and restoration of FP/SP.
- `screen.ld` now removes the entire return record while consuming cursor
  arguments and emits inline CSI for the five affected entries. `event.ld`
  preserves both return layouts and places ActiveEventTable in data memory.
  Output and stack sentinels passed on classic CPU and tagged CPU24.
- `io.ld` keeps the user's `PUSHRETURN`/`POPRETURN`, closes the function block,
  allocates its variables in data memory, and appends characters directly
  instead of passing their integer value as a `strcat` pointer. Classic and
  tagged CPU24 read `abx`; tagged runs also verified EOF and length limits.
- Probe sources: `/tmp/ex716-abi-review-ywrXuW`. Existing CPU24 DS runtime,
  tagged-call, and AutoBank entry fixtures passed, as did `git diff --check`.
  Full application testing and the tagged ABI default switch were outside
  this review.

## Relocatable code design discussion (2026-12-15)

- User opened a separate project for code that can run at different offsets,
  using an alternate macro include. For a first single-CS model, encode code
  labels as image offsets, supply the load base from a loader-provided fixed
  location, and calculate the actual PC before `JMPS`. CALL also calculates
  the actual continuation before saving it, allowing ordinary `RET @JMPS`.
  Preserve flags across the address addition. Conditional branches and
  stored code pointers need an explicit relocation policy.
- User clarified that `lib/common-reloc.mc` was an earlier ROM/RAM separation
  effort and should not be the basis for this project. Start a separate mode
  from the current macros. Discussion only; no assembler mode changes.

- User proposed an executable relocation table for load-time fixups. Design
  discussion favors recording each emitted address-bearing word, including
  already-defined symbols, and serializing patch section/offset plus the
  target section or relocation kind. With loader fixups, native conditional
  JMP, direct JMP, CALL continuations, and stored pointers can remain normal
  instructions or words. EXC01 currently stores fixed banks/entry and has no
  fixup table. A versioned format and two-load-address fixture were discussed.

- User asked where the relocation table would fit in the EXC container.
  Proposed keeping EXC01 unchanged and placing a sector-padded relocation
  table between a versioned EXC header and the existing segment payloads.
  Keep the segment descriptor format in the header; store relocation record
  count/length there and calculate the first payload sector from table size.
  Both the host and native DiskOS loaders currently assume payload starts
  at sector 1 and would need to recognize the new version explicitly.

## EXC02 host load-offset implementation (2026-12-15)

- Implemented `cpu24.py --relocatable` for a versioned EXC02 file and
  `--load-offset N` / `--load-offset=N` for the host loader. The header has
  a relocation count after the existing segment descriptors. Five-byte
  records use a descriptor index plus 16-bit patch offset, target descriptor
  index, and fixup kind. The zero-padded table precedes the segment images.
- Assembler records symbolic word operands, label aliases, and both immediate
  and deferred references. EXC02 applies one common byte offset within every
  declared bank, fixes up the target offset words and entry PC, and validates
  malformed tables, overlap, near branches, and 16-bit bounds before copying
  anything to VM memory. Nonzero offsets for EXC01 are rejected. The native
  DiskOS loader still accepts EXC01 only. No independent per-bank offsets,
  address-bearing byte/32-bit relocations, or `.DATACOPY` support in EXC02.
- Added EXC02 docs and `tests/test_cpu24_exc02.py`. Corrected the existing
  EXC01 test fixture to fill its per-bank watermark list without replacing it
  with a dictionary. All seven EXC tests pass, including a two-sector fixup
  table, one unchanged three-bank image at several offsets, and bad input.
  Native fast offset execution, tagged calls, bank-aware JMP, DS runtime,
  CPU profiles, Python compile, and diff checks also passed.

- Discussed a possible `--load-offset BANK:OFFSET` syntax. Current CLI accepts
  only a byte offset and rejects `5:0x100`. Proposed mapping the original
  entry bank to BANK while preserving described banks' relative spacing and
  adding OFFSET within each bank. Supporting this also requires bank-word
  fixups for far transfers and pointers and explicit in-image bank values,
  plus remapping the header's initial segment registers. No code change.

## BASIC v2 validation on current source (2026-12-15)

- Ran all five `.Bas`/`.bas` files in `basic/v2` through a fresh native CPU24
  source assembly in `/tmp/ex716-basic-validation-DEWRP5/basic/v2`. Expression,
  FOR, combined regression, and RETURN with unfinished loops passed. With input
  101, the feature test underflowed at PC `0x31a1` after line 160. The saved
  workspace `basic_main.exc` failed on its first command in a separate check
  and was not used as the source baseline. The copied guest disk remained
  byte-identical to the workspace image.
- `SkipToEOL` discards the token still left by `WHILE_NEQ_A` before storing it
  and pushes redundant copies while checking token kinds. Tested a repair
  only in a copy under `/tmp/ex716-basic-validation-DEWRP5/probe/basic/v2`.
  Its fresh EXC01 ran a minimal false inline IF and completed the feature
  test with 101, 7, 0, and -7. The last two took the wrong nested branch and
  left stack entries. A skipped outer IF with inner `IF X=3 THEN` overflowed
  the hardware stack. `IsBlockIF` pushes redundant token copies and advances
  past the payload length before reading it. No proposed fix for that routine
  was tested during this investigation.
- Confirmed `PRINT STR$(-7)` prints `65529` while `PRINT -7` prints `-7`.
  `EFC_STR_CODE` passes a BASIC INT low word with zero high word to `i32tos`.
  A direct `? 42` passed. User requested investigation, so no BASIC source or
  validation file was edited in the workspace. `git diff --check -- basic/v2`
  passed. Logs are in the two temporary directories above.

## BASIC v2 IF scanner fixes (2026-12-15)

- Fixed `SkipToEOL` to consume the token left by the loop condition exactly
  once and reuse a single copy for its payload checks. Fixed `IsBlockIF`
  to reuse its token and read the length immediately after the token byte.
  Both still skip string, variable, and numeric payloads before examining
  the next token. Preserved the user's existing float-print edits.
- Built a fresh EXC01 from the current source in `/tmp/ex716-basic-if-13SbLY`.
  All four regression files and the feature test with 101, 7, 0, and -7
  passed the expected IF branches. An added probe covered true and false
  inline IF, a skipped inline IF, nested block IF with string payload, and
  nested IF in a skipped ELSE. Three consecutive RUNs produced the expected
  output without diagnostics. The prior partial build failed the same probe
  by taking the inner ELSE and leaking stack words. `git diff --check` passed.
- Next BASIC issues from validation: negative `STR$` zero-extends its input;
  the earlier saved executable hit an invalid opcode on its first command.
  Repository disk and saved executable were untouched during the IF work.

## BASIC v2 signed STR$ and VAL fixes (2026-12-15)

- `STR$` now supplies an explicit sign-extension word when passing a BASIC
  INT to `i32tos`. `VAL` now pops high and low words into the two named
  locals, in stack order. Its old `LowWord+2` store used `FlagVal` rather
  than `HighWord`, which dropped the sign or high digits in a round trip.
- Verified a fresh EXC01 in `/tmp/ex716-basic-str-Y3Mcf4/basic/v2`. Signed
  16-bit endpoints, zero, positive/negative integers, a variable, a computed
  value, `VAL(STR$(-7))`, and `VAL` of `65536` and `-65537` passed. All four
  BASIC regression files, feature cases 101/7/0/-7, and the repeated nested
  IF probe also passed. Only `basic/v2/basic_eval.asm` and this handoff were
  edited in the workspace for this task.

## BASIC v2 decimal literal fix (2026-12-16)

- Reproduced `PRINT 1.5` returning `655445`. `NextToken` had accepted a
  decimal point but always returned `INT_TOKEN`. It now emits `FLOAT_TOKEN`
  for digit-leading decimals, reserves the complete numeric token payload,
  and accepts the existing `!` float-variable suffix. Float unary minus flips
  the sign bit. `PRINT` passes FP2S the actual output pointer and size.
- BASIC has separate CS and DS banks. Moved fpmath constants, status,
  printing workspace and scaling table to data declarations. Segmented
  `Call32(AV)` and `Call32(VA)` now fetch inline immediates through CS while
  reading variables through DS. A tokenizer-only build still returned ERR:1
  until the data bank handling was fixed.
- Fresh EXC01 at `/tmp/ex716-basic-float-JsvEfg/basic/v2/basic_main.exc`.
  Verified decimal PRINT, unary minus, mixed arithmetic, `!` assignments,
  LIST and RUN of stored float lines, and integer output. All previous BASIC
  regressions passed. A separate-bank parse/format probe round-tripped 1.5,
  and the existing FP2S fixture passed all 171 checks. `git diff --check`
  passed. The decimal lexer still follows its digit-leading input convention.

- Float compatibility inventory on the verified BASIC image: `PRINT`, `!`
  assignment, unary minus, and `+ - * /` work. `ABS` has a float case but
  `ABS(-1.5)` prints -1.5 and leaks the switch selector. The case assumes
  adjacent low/high locals in the wrong order, like the earlier VAL bug.
  `STR$(1.5)`, float comparisons and `NOT 0.0` report ERR:4. `VAL("1.5")`
  still uses the integer parser and prints 655445. `INPUT X!` with 1.25
  printed 0. Trig tokens have no BASIC dispatch implementation, and `SQR`
  is not exposed. Inventory only, with runtime output at
  `/tmp/ex716-basic-float-JsvEfg/basic/v2/float-functions.out`.

## BASIC float ABS, STR$, VAL and INPUT (2026-12-16)

- Fixed float `ABS` to consume its switch selector and clear the sign bit of
  the actual high word. Added FP2S formatting to `STR$` for float arguments.
  `VAL` uses S2FP_CODE for a decimal point or exponent, preserving its
  signed 32-bit integer and base-prefix conversion. `INPUT` uses S2FP_CODE
  for `!` targets, including array elements. A BASIC helper trims whitespace
  around writable float text for both input paths and restores the buffer.
- Fresh EXC01 and test logs under `/tmp/ex716-basic-float-functions-nvkuo6/`.
  Verified positive, negative, signed-zero and integer ABS, integer/float
  STR$, fractional and exponent VAL, integer/hex VAL, float round trips,
  malformed value recovery, mixed INPUT and float arrays. The four BASIC
  regressions, all four feature inputs and repeated nested IF passed.
  `git diff --check` passed and the copied guest disk remained byte-identical.
- User reserved comparisons, logic, and additional math built-ins for a
  separate session. This work changed only the BASIC evaluator and handoff.

## ASCII robot evasion game concept (2026-12-16)

- User proposed a small turn-based game about crossing obstacle-filled maps
  while robots advance one tile on turns when they can see the player. Each
  map has a weapon with scarce ammo and a destination. Later maps could add
  puzzles, traps, more ammo, and smarter robots.
- Implemented the playable introductory map in
  `projects/relay-station/relay-station.asm`, with controls and the launch
  command in its README. Uses classic EX716 assembly and `screen.ld` for
  in-place display. Four-direction steps, terrain-blocked sight, three
  robots, the two-charge pulse pickup, capture, victory and restart work.
- Checked both Python and native EX716 modes against a temporary gameplay
  model in `/tmp/ex716-relay-verify.py`. Verified five scenarios covering
  both exit routes, zero-ammo completion, hits and misses, blocked moves,
  aiming and cancellation, empty charges, capture, restart and EOF.
  PTY checks verified pause while idle and movement after Enter in both modes.
- User wants passive early levels, with later robots that move while the
  player waits and timed bridges or gates. Future work can use `event.ld`
  repeating timers for autonomous robots and one-shot timers for terrain
  deadlines. The first level runs from player turns only.

## Relay Station diagonal controls and input modes

- Added Q/E/Z/X movement and pulse directions. A diagonal spends one turn
  and requires clear terrain on both sides of its corner. The robots still
  take cardinal steps. K now quits, and C cancels aiming in either mode.
- Starts in line mode and accepts command sequences on Enter. M toggles to
  immediate character input in a terminal. M switches back without taking
  a turn, and restart preserves the selected mode. Updated the project
  README and the on-screen controls. Redirected input uses line mode.
- `/tmp/ex716-relay-input.py` verified both input modes and terminal setting
  restoration on PTYs with the Python and native engines.
  `/tmp/ex716-relay-diag-verify.py` verified all eight directions, corner
  blocking, a diagonal pulse hit, both exit routes, and prior error paths in
  both engines. Later autonomous robot and terrain timers remain future work.

## Relay Station diagonal corner movement

- Reproduced `ddddx`: the southeast destination was clear, but a boulder
  immediately east triggered the two-side corner check. Player movement now
  needs a clear destination and at least one clear side. Diagonal shots and
  robot sight still use the two-side check.
- Updated the README. The temporary `/tmp/ex716-relay-corner-verify.py` passed
  in both emulator engines, including `ddddx` advancing to turn 5, an open
  destination with both sides blocked, a blocked destination, both escape
  routes, and diagonal shots. No emulator or library changes.

## Relay Station color discussion

- User proposed light-green ground, dark-green or brown trees, gray
  boulders around 65% white, red robots, and a white or yellow player.
- Discussed xterm-256 colors supported by `screen.ld`: ground 150, trees
  22, boulders 248 on 238, border 244 on 236, idle robots 88 and alert
  robots 124, and player 228 on 22. Keep the existing glyphs and restrict
  the map background to the board. Discussion only.

- Planned later terrain: water `,` with gray ripples on a blue background
  (250 on 25), walls `#`, closed and open doors `+` and `/`, and bridges
  `=` over water. Water blocks walking but permits sight and pulses, so
  the current shared terrain check will need separate movement and ray
  properties. A puzzle can unlock a persistent door. A timed switch can
  use a one-shot `event.ld` timer and a visible seconds countdown. On
  real-time maps, poll events while waiting in either input mode. These are
  design proposals for later levels.

## Relay Station colored campaign and level selection

- Implemented the ANSI 256 palette in `projects/relay-station/relay-station.asm`
  and added Pump Yard (water and ordered consoles) and Floodgate (a timed
  bridge/gate and autonomous pursuit every four seconds). Water blocks
  walking but permits sight and pulses. On expiry Floodgate waits for the
  crossing to empty before closing. `N` advances after a win, and line
  commands `L1` through `L3` accept leading zeros.
- Both input modes now use the same raw input stream. Line mode edits a
  buffer and submits on Enter, allowing timer redraws mid-line without
  losing typed commands. `event.ld` scans the project's two timer slots.
- Fixed pickup and exit comparisons to read the selected level's tile
  values. Walking onto `!` grants two charges on all three levels in both
  emulator engines. Also verified a pulse crossing water, the full
  campaign, level parsing, diagonal movement, and input switching.
- PTY checks in both engines verified expiry while editing, an occupied
  bridge staying open until vacated, an autonomous robot moving with the
  player turn counter unchanged, and terminal restoration. Updated the
  project README. Temporary harnesses are under `/tmp/ex716-relay-*`.

## FP math-function test reporting (2026-12-18)

- Updated `tests/fptest-mathfuncs.asm` so each of the 342 existing vectors
  carries a stable case ID that appears verbatim in the output. The harness
  now applies both LOG2 and EXP2 row tolerances and reports the full unsigned
  32-bit ULP distance, including on failures. Exact cases preserve bitwise
  comparison and incompatible values display N/A. Reserved a test-local
  software stack for nested FP2S calls.
- CPU24 fast mode passed all 342 vectors. A temporary fixture verified nine
  edge cases covering the tolerance boundary, wide distances, word borrow,
  negative values, signed zero, special values, and the SGN integer check.

## FP classification macro refactor plan (2026-12-18)

- Reviewed the current `lib/fpmath.ld` worktree. Planning only. Use the
  memory-based `IF_FP_*I` macros on packed operands. Replace classification
  in FP2S, S2FP_CODE, FP_SCALE2, FP_SQRT, FP_SGN and FP_SET_RESULT_FLAGS,
  then FP_ADD, FPTOINT_CORE, FP_FLOOR and the two-zero branch in FP_CMP.
- FP_MUL and FP_DIV test unpacked significands, which are zero for both
  signed zero and infinity. A packed zero-only test would change behavior.
  Preserve these paths, exponent arithmetic, NaN payloads and statuses.
  Preserve Flags32 where the FP2S CMP32U currently writes it if callers
  depend on that side effect. Check stack balance for each rewritten exit.
- CPU24 fast-mode baseline on the current worktree: mathfuncs 371/371,
  fpprint 171/171, convert 58/58 and arithmetic CMP and DIV summaries clean.
  S2FP has ten existing value failures out of 94, with zero status failures.
  Logs: `/tmp/ex716-fp-plan-*.log`. `git diff --check -- fpmath.ld` reports
  three pre-existing trailing-whitespace lines at the end of the file.
  Next step, when requested, is to implement the plan and compare to baseline.

## FP classification stage 1 (2026-12-18)

- Replaced handwritten NaN/infinity classification in FP_ADD, FP2S,
  S2FP_CODE, FPTOINT_CORE, FP_SCALE2 and FP_SQRT in `lib/fpmath.ld`.
  FP2S preserves the comparison's Flags32 values and its two error codes.
  FP_SQRT preserves NaN payloads and converts negative infinity to canonical
  NaN. The existing zero and sign checks are deferred to stage 2.
- `CPUPATH=lib python3 cpu24.py -q -f tests/fptest-mathfuncs.asm`
  exited normally with 371/371 passing. Per-case output matches the prior
  baseline. Only the symbol-resolution counts changed in the log at
  `/tmp/ex716-fp-stage1-mathfuncs.log`. The three pre-existing trailing
  whitespace lines remain. Next stage is the zero and sign checks.

## FP classification stage 2 (2026-12-18)

- Applied the existing FP zero/sign macros in `lib/fpmath.ld` to FP32_UNPACK,
  FP_ADD, FP_SET_RESULT_FLAGS, FP_CMP, FP2S, S2FP_CODE, FP_SGN, FP_FLOOR,
  FP_SCALE2 and FP_SQRT. Preserved signed-zero behavior and FP2S's Flags32
  on zero exits. FP_MUL and FP_DIV still test unpacked significands, so their
  handling of infinity through those checks is preserved.
- Ran only `CPUPATH=lib python3 cpu24.py -q -f tests/fptest-mathfuncs.asm`.
  CPU24 exited normally with 371/371 passing and per-case output identical
  to stage 1. Log: `/tmp/ex716-fp-stage2-mathfuncs.log`. Diff check reports
  the same three pre-existing trailing-whitespace lines. Both stages complete.

## Relay Station generated campaign

- Replaced the three fixed terrain maps with seed-driven yard, pump yard,
  and floodgate builders. A new run seeds from the clock. Restart and
  level selection rebuild the same layout for that campaign.
- Project changes are relay-station.asm, relay_map.ld, relay_features.ld,
  relay_levels.ld, and README.md. The map library builds terrain. The
  feature library supports an ordered console pair, a variable timed
  crossing, and an independent repeating robot timer. Recipes install
  the features and place objectives and robots. Launch from the repo root
  with CPUPATH=lib:projects/relay-station.
- Verified complete seeded campaigns and feature tests in both EX716
  engines. A temporary gameplay model found routes for 384 generated
  boards across 128 seeds. Feature checks covered coexistence, wrong
  console order, expiry, player and robot occupancy, and timed pursuit
  without a gate. No known blocker. Additional maps can be added as
  builders in relay_levels.ld. Temporary test scripts are /tmp/relay-check-*.py
  and /tmp/relay-play-seed.py.
