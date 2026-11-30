#ifndef WORLDGEN_EXGC_H
#define WORLDGEN_EXGC_H

#include "exgc_canvas.h"
#include "worldgen.h"

/* Draw WorldGen data into the canvas framebuffer and palette. */
void WorldGenEXGCGlobe(ExgcCanvas *canvas, const WorldGenGlobe *globe);
void WorldGenEXGCGlobeView(ExgcCanvas *canvas, const WorldGenGlobe *globe,
                           unsigned int center_x, unsigned int center_y,
                           unsigned int zoom_percent);
void WorldGenEXGCSettlementOverview(ExgcCanvas *canvas,
                                    const WorldGenGlobe *globe,
                                    const WorldGenHydrology *hydrology,
                                    unsigned int center_x,
                                    unsigned int center_y,
                                    unsigned int zoom_percent);
void WorldGenEXGCTile(ExgcCanvas *canvas, const WorldGenMap *map);
void WorldGenEXGCTileViewport(ExgcCanvas *canvas, const WorldGenMap *map,
                              unsigned int view_x, unsigned int view_y,
                              unsigned int view_cells);
void WorldGenEXGCTileViewportHydrology(ExgcCanvas *canvas,
                                      const WorldGenMap *map,
                                      const WorldGenHydrology *hydrology,
                                      unsigned int view_x,
                                      unsigned int view_y,
                                      unsigned int view_cells);
void WorldGenEXGCTownOverlay(ExgcCanvas *canvas, const WorldGenMap *map,
                             unsigned int view_x, unsigned int view_y,
                             unsigned int view_cells, long city_x_half,
                             long city_y_half, unsigned long seed,
                             const WorldGenHydrology *hydrology,
                             unsigned int river_index);

#endif
