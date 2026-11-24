/* Compile the real WorldGen map initialization and access functions with ECC. */
#include <stdio.h>
#include "worldgen.h"
#include "worldgen_exgc.h"

static WorldGenMap map;

int main(void)
{
    WorldGenElevation elevation;
    ExgcCanvas canvas;
    if (sizeof(map) <= 32767UL) return 1;
    if (!WorldGenMapInitialize(&map, 1234UL, WORLDGEN_PROFILE_EARTHLIKE,
                               WORLDGEN_LEVEL_WORLD_TILE, 1000U, 0L, 0L)) return 2;
    map.cells[0] = -4000;
    map.cells[WORLDGEN_MAP_CELLS - 1U] = 5000;
    if (!WorldGenMapGetCell(&map, 0, 0, &elevation) ||
        elevation != -4000) return 3;
    if (!WorldGenMapGetCell(&map, 127, 127, &elevation) ||
        elevation != 5000) return 4;
    ExgcCanvasInit(&canvas, 0);
    WorldGenEXGCTile(&canvas, &map);
    if (ExgcCanvasGetPixel(&canvas, 24, 0) != 1) return 5;
    if (ExgcCanvasGetPixel(&canvas, 215, 191) != 10) return 6;
    putchar('O');
    putchar('K');
    putchar('\n');
    return 0;
}
