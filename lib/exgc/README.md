# Portable EXGC canvas

`exgc_canvas.c` is a small C89 drawing interface for the EXGC 240x192,
4-bit framebuffer A and its RGB555 palette. It provides initialization,
clear, palette updates, individual pixel writes and pixel reads. Pixel colors
are palette indices 0..15; coordinates outside 240x192 are ignored (reads
return zero). Palette indices outside 0..15 are ignored. A clear affects only
framebuffer A, not page B, sprites, or other device state.

For a GCC host, pass `ExgcCanvasInit` a writable 65536-byte EXGC segment
buffer. This buffer uses exactly the same little-endian words and packed
pixels as the CPU24 device and can be passed to `exgc_device_render` for
SIXEL presentation. Initialize other device state separately if needed.

For lcc/CPU24, compile with `__EX716__` defined, pass a null segment pointer,
and include `farptr.ld` in the runtime. The canvas uses `ex716_far_get16`
and `ex716_far_put16` with explicit segment FC addresses. CPU24 near pointers
are never treated as host pointers. The caller must initialize the CPU24 C
runtime before using the canvas and select page A if another page is visible.
The current implementation prioritizes compatibility; each pixel performs a
far word read and write and bulk framebuffer access can be optimized later.

SIXEL is a host display transport; target software does not encode SIXEL.
The standalone `exgc_sixel.c` encoder and `exgc_device.c` compositor remain
shared by the host viewer and emulator, separate from the canvas interface.
