#ifndef EXGC_CANVAS_H
#define EXGC_CANVAS_H

/* Portable C89 guest drawing API for the EXGC 240x192 4bpp framebuffer.
 * GCC callers provide a 64 KiB EXGC segment buffer. CPU24 callers pass 0;
 * all accesses use explicit far operations to segment 0xfc. */
#define EXGC_CANVAS_WIDTH 240U
#define EXGC_CANVAS_HEIGHT 192U
#define EXGC_CANVAS_STRIDE 120U
#define EXGC_CANVAS_BYTES 23040U
#define EXGC_CANVAS_PALETTE 0xf840U

typedef struct ExgcCanvas {
#ifndef __EX716__
    unsigned char *segment;
#else
    unsigned short reserved;
#endif
} ExgcCanvas;

void ExgcCanvasInit(ExgcCanvas *canvas, unsigned char *segment);
void ExgcCanvasClear(ExgcCanvas *canvas, unsigned int color);
void ExgcCanvasPalette(ExgcCanvas *canvas, unsigned int index, unsigned int rgb555);
void ExgcCanvasPixel(ExgcCanvas *canvas, unsigned int x, unsigned int y, unsigned int color);
unsigned int ExgcCanvasGetPixel(ExgcCanvas *canvas, unsigned int x, unsigned int y);

#endif
