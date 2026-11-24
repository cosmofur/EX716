#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "worldgen_exgc.h"
#include "exgc_device.h"

static unsigned int get_pixel(const uint8_t *video, unsigned int x, unsigned int y)
{
    unsigned int value = video[y * 120U + x / 2U];
    return (x & 1U) ? value & 15U : value >> 4;
}

int main(void)
{
    static WorldGenCell storage[WORLDGEN_GLOBE_MAX_CELLS];
    static WorldGenMap tile;
    static uint8_t video[EXGC_SEGMENT_BYTES];
    WorldGenGlobe globe;
    ExgcCanvas canvas;
    unsigned int row, col, width, left, x;
    WorldGenCell cell;
    assert(WorldGenGlobeInitialize(&globe, storage, WORLDGEN_GLOBE_MAX_CELLS,
                                   0x12345678UL, WORLDGEN_PROFILE_EARTHLIKE));
    assert(WorldGenGlobeEstablishSeaLevel(&globe, -2));
    assert(WorldGenGlobeGenerateContinents(&globe, 4));
    assert(WorldGenGlobeGenerateRelief(&globe));
    exgc_device_reset(video, EXGC_SEGMENT_BYTES);
    ExgcCanvasInit(&canvas, video);
    ExgcCanvasClear(&canvas, 3);
    assert(get_pixel(video, 0, 0) == 3 && get_pixel(video, 239, 191) == 3);
    ExgcCanvasPixel(&canvas, 0, 0, 1);
    ExgcCanvasPixel(&canvas, 1, 0, 2);
    ExgcCanvasPixel(&canvas, 2, 0, 4);
    ExgcCanvasPixel(&canvas, 3, 0, 5);
    assert(video[0] == 0x12 && video[1] == 0x45);
    ExgcCanvasPixel(&canvas, 240, 0, 7);
    ExgcCanvasPixel(&canvas, 0, 192, 7);
    assert(video[0] == 0x12 && video[1] == 0x45);
    ExgcCanvasPalette(&canvas, 4, 0x4567);
    assert(video[EXGC_PALETTE_BASE + 8] == 0x67 &&
           video[EXGC_PALETTE_BASE + 9] == 0x45);
    WorldGenEXGCGlobe(&canvas, &globe);
    assert(get_pixel(video, 0, 0) == 0);
    assert(get_pixel(video, 120, 16) != 0);
    /* Each active globe cell is reflected in the expected surface band. */
    for (row = 0; row < WORLDGEN_GLOBE_ROWS; ++row) {
        unsigned int y = (row * 160U + 127U) / WORLDGEN_GLOBE_ROWS;
        width = WorldGenGlobeRowWidth(&globe, row);
        left = (240U - width * 224U / 128U) / 2U;
        for (col = 0; col < width; ++col) {
            unsigned int drawn = width * 224U / 128U;
            x = (col * drawn + width - 1U) / width;
            assert(WorldGenGlobeGetCell(&globe, row, col, &cell));
            if ((cell & WORLDGEN_CELL_SURFACE_MASK) == WORLDGEN_SURFACE_OCEAN)
                assert(get_pixel(video, left + x, 16U + y) == 2);
            else assert(get_pixel(video, left + x, 16U + y) >= 4);
        }
    }
    memset(&tile, 0, sizeof(tile));
    for (row = 0; row < 128; ++row) {
        for (col = 0; col < 128; ++col) {
            tile.cells[row * 128U + col] = col < 64U ? -4000 : 5000;
        }
    }
    WorldGenEXGCTile(&canvas, &tile);
    assert(get_pixel(video, 23, 0) == 0);
    assert(get_pixel(video, 24, 0) == 1);
    assert(get_pixel(video, 119, 0) == 1);
    assert(get_pixel(video, 120, 0) == 10);
    assert(get_pixel(video, 215, 191) == 10);
    assert(get_pixel(video, 216, 191) == 0);
    puts("WorldGen EXGC framebuffer tests passed");
    return 0;
}
