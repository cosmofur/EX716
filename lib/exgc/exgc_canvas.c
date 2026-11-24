#include "exgc_canvas.h"
#ifdef __EX716__
#include <farptr.h>
#endif

static unsigned int canvas_read(ExgcCanvas *canvas, unsigned int offset)
{
#ifdef __EX716__
    ex716_far_ptr address = EX716_FAR_PTR(0xfcU, 0U);
    (void)canvas;
    address.offset = (unsigned short)offset;
    return ex716_far_get16(&address);
#else
    return (unsigned int)canvas->segment[offset] |
           ((unsigned int)canvas->segment[offset + 1U] << 8);
#endif
}

static void canvas_write(ExgcCanvas *canvas, unsigned int offset, unsigned int value)
{
#ifdef __EX716__
    ex716_far_ptr address = EX716_FAR_PTR(0xfcU, 0U);
    (void)canvas;
    address.offset = (unsigned short)offset;
    ex716_far_put16(&address, (unsigned short)value);
#else
    canvas->segment[offset] = (unsigned char)value;
    canvas->segment[offset + 1U] = (unsigned char)(value >> 8);
#endif
}

void ExgcCanvasInit(ExgcCanvas *canvas, unsigned char *segment)
{
#ifdef __EX716__
    (void)segment;
    canvas->reserved = 0;
#else
    canvas->segment = segment;
#endif
}

void ExgcCanvasClear(ExgcCanvas *canvas, unsigned int color)
{
    unsigned int offset, pair, value;
    pair = color & 15U;
    pair |= pair << 4;
    value = pair | (pair << 8);
    for (offset = 0; offset < EXGC_CANVAS_BYTES; offset += 2U)
        canvas_write(canvas, offset, value);
}

void ExgcCanvasPalette(ExgcCanvas *canvas, unsigned int index, unsigned int rgb555)
{
    if (index < 16U) canvas_write(canvas, EXGC_CANVAS_PALETTE + index * 2U, rgb555);
}

static unsigned int pixel_shift(unsigned int x)
{
    /* Two little-endian bytes, each holding its left pixel in the high nibble. */
    return ((x & 2U) ? 8U : 0U) + ((x & 1U) ? 0U : 4U);
}

void ExgcCanvasPixel(ExgcCanvas *canvas, unsigned int x, unsigned int y, unsigned int color)
{
    unsigned int offset, shift, value;
    if (x >= EXGC_CANVAS_WIDTH || y >= EXGC_CANVAS_HEIGHT) return;
    offset = y * EXGC_CANVAS_STRIDE + (x / 4U) * 2U;
    shift = pixel_shift(x);
    value = canvas_read(canvas, offset);
    value = (value & ~(15U << shift)) | ((color & 15U) << shift);
    canvas_write(canvas, offset, value);
}

unsigned int ExgcCanvasGetPixel(ExgcCanvas *canvas, unsigned int x, unsigned int y)
{
    unsigned int offset;
    if (x >= EXGC_CANVAS_WIDTH || y >= EXGC_CANVAS_HEIGHT) return 0;
    offset = y * EXGC_CANVAS_STRIDE + (x / 4U) * 2U;
    return (canvas_read(canvas, offset) >> pixel_shift(x)) & 15U;
}
