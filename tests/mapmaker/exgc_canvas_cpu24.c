/* Compile the same portable drawing library used by the GCC map viewer. */
#include <stdio.h>
#include "../../lib/exgc/exgc_canvas.c"

int main(void)
{
    static ExgcCanvas canvas;
    ExgcCanvasInit(&canvas, 0);
    ExgcCanvasPalette(&canvas, 4, 0x4567U);
    ExgcCanvasPixel(&canvas, 0, 0, 1);
    ExgcCanvasPixel(&canvas, 1, 0, 2);
    ExgcCanvasPixel(&canvas, 2, 0, 3);
    ExgcCanvasPixel(&canvas, 3, 0, 4);
    ExgcCanvasPixel(&canvas, 239, 191, 15);
    ExgcCanvasPixel(&canvas, 240, 0, 9);
    ExgcCanvasPixel(&canvas, 0, 192, 9);
    if (ExgcCanvasGetPixel(&canvas, 0, 0) != 1) return 1;
    if (ExgcCanvasGetPixel(&canvas, 1, 0) != 2) return 2;
    if (ExgcCanvasGetPixel(&canvas, 2, 0) != 3) return 3;
    if (ExgcCanvasGetPixel(&canvas, 3, 0) != 4) return 4;
    if (ExgcCanvasGetPixel(&canvas, 239, 191) != 15) return 5;
    if (canvas_read(&canvas, EXGC_CANVAS_PALETTE + 8) != 0x4567U) return 6;
    if (canvas_read(&canvas, 0) != 0x3412U) return 7;
    if (ExgcCanvasGetPixel(&canvas, 240, 0) != 0) return 8;
    putchar('O');
    putchar('K');
    putchar('\n');
    return 0;
}
