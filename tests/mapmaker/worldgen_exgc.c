/* WorldGen visualization using the EXGC 240x192, 4bpp framebuffer. */
#include "worldgen_exgc.h"
#include "worldgen_sprite_data.h"

/* The legacy full-tile/globe render uses the relief palette.  The close-up
 * sprite viewport switches to a compact terrain palette plus sprite colors. */
static const unsigned short terrain_palette[16] = {
    0x0000, 0x0069, 0x00ec, 0x0150,
    0x0922, 0x0da4, 0x1647, 0x1eca,
    0x2e86, 0x3eea, 0x4b4d, 0x57b1,
    0x4e94, 0x6318, 0x739c, 0x7fff
};
static const unsigned short sprite_terrain_palette[5] = {
    0x0000, 0x0069, 0x1647, 0x3eea, 0x6318
};

static void prepare(ExgcCanvas *canvas)
{
    unsigned int i;
    ExgcCanvasClear(canvas, 0);
    for (i = 0; i < 16; ++i) {
        ExgcCanvasPalette(canvas, i, terrain_palette[i]);
    }
}

static void prepare_sprite_view(ExgcCanvas *canvas)
{
    unsigned int i;
    ExgcCanvasClear(canvas, 0);
    for (i = 0; i < 5; ++i)
        ExgcCanvasPalette(canvas, i, sprite_terrain_palette[i]);
    for (i = 0; i < 11; ++i)
        ExgcCanvasPalette(canvas, i + 5U, worldgen_sprite_palette[i]);
}

static unsigned int terrain_color(WorldGenCell cell)
{
    unsigned int elevation = cell & WORLDGEN_CELL_VALUE_MASK;
    switch (cell & WORLDGEN_CELL_SURFACE_MASK) {
    case WORLDGEN_SURFACE_OCEAN:
        return 2; /* the current generator has no reliable bathymetry */
    case WORLDGEN_SURFACE_LAND:
        return 4 + (elevation < 16 ? 0 : elevation < 32 ? 1 : elevation < 48 ? 2 : 3);
    case WORLDGEN_SURFACE_HIGHLAND:
        return 8 + (elevation < 70 ? 0 : elevation < 85 ? 1 : elevation < 100 ? 2 : 3);
    case WORLDGEN_SURFACE_MOUNTAIN:
        return 12 + (elevation < 115 ? 0 : elevation < 145 ? 1 : elevation < 180 ? 2 : 3);
    default:
        return 0;
    }
}

static void map_elevation_range(const WorldGenMap *map, unsigned int view_x,
                                unsigned int view_y, unsigned int view_cells,
                                WorldGenElevation *minimum,
                                WorldGenElevation *maximum)
{
    unsigned int x, y;
    WorldGenElevation elevation;
    int found;

    found = 0;
    *minimum = 0;
    *maximum = 0;
    for (y = view_y; y < view_y + view_cells; ++y) {
        for (x = view_x; x < view_x + view_cells; ++x) {
            elevation = map->cells[y * WORLDGEN_MAP_WIDTH + x];
            if (elevation < 0) continue;
            if (!found || elevation < *minimum) *minimum = elevation;
            if (!found || elevation > *maximum) *maximum = elevation;
            found = 1;
        }
    }
}

static unsigned int map_elevation_color(WorldGenElevation elevation,
                                       WorldGenElevation minimum,
                                       WorldGenElevation maximum)
{
    int range;
    int shade;

    if (elevation < 0) {
        if (elevation <= -3000) return 1;
        if (elevation <= -500) return 2;
        return 3;
    }
    range = (int)maximum - (int)minimum;
    if (range == 0) return 9;
    shade = ((int)elevation - (int)minimum) * 11 / range;
    if (shade < 0) shade = 0;
    if (shade > 11) shade = 11;
    return 4U + (unsigned int)shade;
}

void WorldGenEXGCGlobe(ExgcCanvas *canvas, const WorldGenGlobe *globe)
{
    WorldGenEXGCGlobeView(canvas, globe, WORLDGEN_GLOBE_EQUATOR_WIDTH / 2U,
                          WORLDGEN_GLOBE_ROWS / 2U, 100U);
}

void WorldGenEXGCGlobeView(ExgcCanvas *canvas, const WorldGenGlobe *globe,
                           unsigned int center_x, unsigned int center_y,
                           unsigned int zoom_percent)
{
    unsigned int y, x, row, width, column, world_x;
    unsigned int nx, ny, land_votes, ocean_votes, neighbor_width;
    WorldGenCell cell;
    WorldGenCell neighbor;
    long sample_y, sample_x;
    if (zoom_percent == 0U) zoom_percent = 100U;
    prepare(canvas);
    /* The viewport samples the wrapped longitude/latitude grid and expands
     * the 128x64 globe cells over the 224x160 map area. */
    for (y = 0; y < 160; ++y) {
        sample_y = (long)center_y + ((long)(2U * y) - 160L) * 64L * 100L /
                   (160L * (long)zoom_percent);
        if (sample_y < 0L) sample_y = 0L;
        if (sample_y >= (long)WORLDGEN_GLOBE_ROWS)
            sample_y = WORLDGEN_GLOBE_ROWS - 1L;
        row = (unsigned int)sample_y;
        width = WorldGenGlobeRowWidth(globe, row);
        for (x = 0; x < 224U; ++x) {
            sample_x = (long)center_x + ((long)(2U * x) - 224L) * 64L * 100L /
                       (224L * (long)zoom_percent);
            while (sample_x < 0L) sample_x += WORLDGEN_GLOBE_EQUATOR_WIDTH;
            while (sample_x >= (long)WORLDGEN_GLOBE_EQUATOR_WIDTH)
                sample_x -= WORLDGEN_GLOBE_EQUATOR_WIDTH;
            world_x = (unsigned int)sample_x;
            column = world_x * width / WORLDGEN_GLOBE_EQUATOR_WIDTH;
            if (!WorldGenGlobeGetCell(globe, row, column, &cell)) continue;

            /* The globe is intentionally low resolution, but drawing every
             * source cell as a hard rectangle makes coastlines look like
             * stair steps when the user zooms in. Resolve only mixed shore
             * neighborhoods with a small 3x3 land vote. This rounds corners
             * while leaving interiors and the underlying generated globe
             * untouched. Rows wrap in longitude and clamp at the poles. */
            land_votes = 0U;
            ocean_votes = 0U;
            for (ny = row == 0U ? 0U : row - 1U;
                 ny <= (row + 1U < WORLDGEN_GLOBE_ROWS ? row + 1U : row);
                 ++ny) {
                neighbor_width = WorldGenGlobeRowWidth(globe, ny);
                {
                    unsigned int row_column;
                    row_column = world_x * neighbor_width /
                                 WORLDGEN_GLOBE_EQUATOR_WIDTH;
                    for (nx = 0U; nx < 3U; ++nx) {
                        unsigned int neighbor_column;
                        int offset;
                        offset = (int)nx - 1;
                        neighbor_column =
                            (unsigned int)((int)row_column + offset);
                        if ((int)row_column + offset < 0)
                            neighbor_column = neighbor_width - 1U;
                        else if (neighbor_column >= neighbor_width)
                            neighbor_column = 0U;
                        if (!WorldGenGlobeGetCell(globe, ny, neighbor_column,
                                                  &neighbor)) continue;
                        if ((neighbor & WORLDGEN_CELL_SURFACE_MASK) ==
                            WORLDGEN_SURFACE_OCEAN) ++ocean_votes;
                        else ++land_votes;
                    }
                }
            }
            if (land_votes != 0U && ocean_votes != 0U) {
                if (land_votes > ocean_votes &&
                    (cell & WORLDGEN_CELL_SURFACE_MASK) == WORLDGEN_SURFACE_OCEAN)
                    cell = (WorldGenCell)((cell & WORLDGEN_CELL_VALUE_MASK) |
                                          WORLDGEN_SURFACE_LAND);
                else if (ocean_votes > land_votes &&
                    (cell & WORLDGEN_CELL_SURFACE_MASK) != WORLDGEN_SURFACE_OCEAN)
                    cell = (WorldGenCell)((cell & WORLDGEN_CELL_VALUE_MASK) |
                                          WORLDGEN_SURFACE_OCEAN);
            }
            ExgcCanvasPixel(canvas, 8U + x, 16U + y, terrain_color(cell));
        }
    }
}

static int settlement_anchor(const WorldGenHydrology *hydrology,
                             unsigned int index, unsigned long seed,
                             long *x, long *y)
{
    const WorldGenRiver *river;
    const WorldGenRiverPoint *point, *last;
    long flow_x, flow_y, length, side;
    if (hydrology == 0 || index >= hydrology->river_count) return 0;
    river = &hydrology->rivers[index];
    if (river->point_count == 0U ||
        river->first_point + river->point_count > hydrology->point_count)
        return 0;
    last = &hydrology->points[river->first_point + river->point_count - 1U];
    if (river->terminal == WORLDGEN_RIVER_END_SEA) {
        if (river->point_count < 2U) return 0;
        point = &hydrology->points[river->first_point +
                                   river->point_count - 2U];
    } else if (river->terminal == WORLDGEN_RIVER_END_POND) {
        point = last;
    } else return 0;
    *x = point->x_half_meters;
    *y = point->y_half_meters;
    if (river->terminal == WORLDGEN_RIVER_END_SEA) {
        flow_x = last->x_half_meters - point->x_half_meters;
        flow_y = last->y_half_meters - point->y_half_meters;
        length = (flow_x < 0L ? -flow_x : flow_x) +
                 (flow_y < 0L ? -flow_y : flow_y);
        if (length != 0L) {
            side = (seed & 1UL) != 0UL ? 1L : -1L;
            *x -= side * flow_y * 5000L / length;
            *y += side * flow_x * 5000L / length;
        }
    }
    return 1;
}

static int settlement_screen_point(const WorldGenGlobe *globe,
                                   long world_x, long world_y,
                                   unsigned int center_x,
                                   unsigned int center_y,
                                   unsigned int zoom_percent,
                                   int *screen_x, int *screen_y)
{
    long row, column, delta_x;
    unsigned int row_width;
    while (world_x < 0L) world_x += 76800000L;
    while (world_x >= 76800000L) world_x -= 76800000L;
    row = (world_y + 19200000L) / 300000L;
    if (row < 0L || row >= (long)WORLDGEN_GLOBE_ROWS) return 0;
    row_width = WorldGenGlobeRowWidth(globe, (unsigned int)row);
    column = world_x * (long)row_width / 76800000L;
    delta_x = column - (long)center_x;
    while (delta_x < -64L) delta_x += 128L;
    while (delta_x >= 64L) delta_x -= 128L;
    *screen_x = 120 + (int)(delta_x * 192L * zoom_percent / 12800L);
    *screen_y = 96 + (int)((row - (long)center_y) *
                           160L * zoom_percent / 12800L);
    return *screen_x >= 8 && *screen_x < 232 &&
           *screen_y >= 16 && *screen_y < 176;
}

static int globe_screen_land(const WorldGenGlobe *globe, int screen_x,
                             int screen_y, unsigned int center_x,
                             unsigned int center_y,
                             unsigned int zoom_percent)
{
    long column, row;
    unsigned int row_width, world_column;
    WorldGenCell cell;
    if (screen_x < 8 || screen_x >= 232 || screen_y < 16 || screen_y >= 176)
        return 0;
    column = (long)center_x + ((long)(2 * (screen_x - 8) - 224) *
             64L * 100L) / (224L * (long)zoom_percent);
    while (column < 0L) column += 128L;
    while (column >= 128L) column -= 128L;
    row = (long)center_y + ((long)(2 * (screen_y - 16) - 160) *
          64L * 100L) / (160L * (long)zoom_percent);
    if (row < 0L || row >= (long)WORLDGEN_GLOBE_ROWS) return 0;
    row_width = WorldGenGlobeRowWidth(globe, (unsigned int)row);
    world_column = (unsigned int)column * row_width / 128U;
    if (!WorldGenGlobeGetCell(globe, (unsigned int)row, world_column, &cell))
        return 0;
    return (cell & WORLDGEN_CELL_SURFACE_MASK) != WORLDGEN_SURFACE_OCEAN;
}

static void settlement_road_line(ExgcCanvas *canvas,
                                 const WorldGenGlobe *globe,
                                 int x0, int y0, int x1, int y1,
                                 unsigned int center_x,
                                 unsigned int center_y,
                                 unsigned int zoom_percent)
{
    int x, y, dx, dy, sx, sy, error, twice;
    x = x0; y = y0;
    dx = x1 >= x0 ? x1 - x0 : x0 - x1;
    dy = y1 >= y0 ? y1 - y0 : y0 - y1;
    sx = x0 < x1 ? 1 : -1; sy = y0 < y1 ? 1 : -1;
    error = dx - dy;
    for (;;) {
        if (globe_screen_land(globe, x, y, center_x, center_y,
                              zoom_percent) && ((x + y) & 1) == 0)
            ExgcCanvasPixel(canvas, (unsigned int)x, (unsigned int)y, 15U);
        if (x == x1 && y == y1) break;
        twice = 2 * error;
        if (twice > -dy) { error -= dy; x += sx; }
        if (twice < dx) { error += dx; y += sy; }
    }
}

void WorldGenEXGCSettlementOverview(ExgcCanvas *canvas,
                                    const WorldGenGlobe *globe,
                                    const WorldGenHydrology *hydrology,
                                    unsigned int center_x,
                                    unsigned int center_y,
                                    unsigned int zoom_percent)
{
    long anchors_x[64], anchors_y[64], delta_x, delta_y, distance;
    long nearest_distance[64];
    unsigned int nearest[64], i, j, count, k;
    int screen_x, screen_y, other_x, other_y;
    if (globe == 0 || hydrology == 0 || zoom_percent == 0U) return;
    count = 0U;
    for (i = 0U; i < hydrology->river_count && count < 64U; ++i) {
        if (settlement_anchor(hydrology, i, globe->seed, &anchors_x[count],
                              &anchors_y[count])) ++count;
    }
    for (i = 0U; i < count; ++i) {
        nearest[i] = count;
        nearest_distance[i] = 2000001L;
        for (j = 0U; j < count; ++j) {
            if (i == j) continue;
            delta_x = anchors_x[j] - anchors_x[i];
            while (delta_x < -38400000L) delta_x += 76800000L;
            while (delta_x >= 38400000L) delta_x -= 76800000L;
            delta_y = anchors_y[j] - anchors_y[i];
            distance = (delta_x < 0L ? -delta_x : delta_x) +
                       (delta_y < 0L ? -delta_y : delta_y);
            /* Connect each settlement to its nearest neighbor within 1,000 km. */
            if (distance < nearest_distance[i] && distance <= 2000000L) {
                nearest_distance[i] = distance;
                nearest[i] = j;
            }
        }
    }
    for (i = 0U; i < count; ++i) {
        j = nearest[i];
        if (j >= count || i > j || nearest[j] != i) continue;
        if (settlement_screen_point(globe, anchors_x[i], anchors_y[i],
                                    center_x, center_y, zoom_percent,
                                    &screen_x, &screen_y) &&
            settlement_screen_point(globe, anchors_x[j], anchors_y[j],
                                    center_x, center_y, zoom_percent,
                                    &other_x, &other_y))
            settlement_road_line(canvas, globe, screen_x, screen_y,
                                 other_x, other_y, center_x, center_y,
                                 zoom_percent);
    }
    for (i = 0U; i < count; ++i) {
        if (!settlement_screen_point(globe, anchors_x[i], anchors_y[i],
                                     center_x, center_y, zoom_percent,
                                     &screen_x, &screen_y)) continue;
        for (k = 0U; k < 5U; ++k) {
            int offset;
            offset = (int)k - 2;
            ExgcCanvasPixel(canvas, (unsigned int)screen_x,
                            (unsigned int)(screen_y + offset), 15U);
            ExgcCanvasPixel(canvas, (unsigned int)(screen_x + offset),
                            (unsigned int)screen_y, 15U);
        }
        ExgcCanvasPixel(canvas, (unsigned int)screen_x,
                        (unsigned int)screen_y, 10U);
    }
}

void WorldGenEXGCTile(ExgcCanvas *canvas, const WorldGenMap *map)
{
    unsigned int x, y, source_x, source_y;
    WorldGenElevation minimum, maximum;
    prepare(canvas);
    map_elevation_range(map, 0U, 0U, WORLDGEN_MAP_WIDTH,
                        &minimum, &maximum);
    for (y = 0; y < EXGC_CANVAS_HEIGHT; ++y) {
        source_y = y * WORLDGEN_MAP_HEIGHT / EXGC_CANVAS_HEIGHT;
        for (x = 0; x < 192; ++x) {
            source_x = x * WORLDGEN_MAP_WIDTH / 192U;
            ExgcCanvasPixel(canvas, 24 + x, y,
                  map_elevation_color(
                      map->cells[source_y * WORLDGEN_MAP_WIDTH + source_x],
                      minimum, maximum));
        }
    }
}

static unsigned int sprite_view_terrain_color(WorldGenElevation elevation,
                                             WorldGenElevation minimum,
                                             WorldGenElevation maximum)
{
    int range;
    int shade;

    if (elevation < 0) return 1;
    range = (int)maximum - (int)minimum;
    if (range == 0) return 3;
    shade = ((int)elevation - (int)minimum) * 2 / range;
    if (shade < 0) shade = 0;
    if (shade > 2) shade = 2;
    return 2U + (unsigned int)shade;
}

static void draw_placeholder_sprite(ExgcCanvas *canvas, unsigned int sprite,
                                    int x, int y, unsigned int size)
{
    unsigned int sx, sy, color;
    int px, py;
    for (sy = 0U; sy < size; ++sy) {
        for (sx = 0U; sx < size; ++sx) {
            color = worldgen_sprite_pixels[sprite][(sy * 16U / size) * 16U +
                                                    sx * 16U / size];
            if (color == 0U) continue;
            px = x + (int)sx;
            py = y + (int)sy;
            /* Keep sprites inside the map viewport.  The surrounding
             * framebuffer is the letterbox, not part of the world. */
            if (px >= 24 && py >= 0 && px < 216 && py < 192)
                ExgcCanvasPixel(canvas, (unsigned int)px, (unsigned int)py,
                                color);
        }
    }
}

static void draw_sprite_demo(ExgcCanvas *canvas, const WorldGenMap *map,
                             unsigned int view_x, unsigned int view_y,
                             unsigned int view_cells)
{
    long floor_x, floor_y;
    unsigned int row, column, size;
    long cell_x, cell_y;
    long pixel_x, pixel_y;

    if (map->cell_size_half_meters > 2U) return;
    size = (unsigned int)(4UL * 192UL /
                          (view_cells * map->cell_size_half_meters));
    if (size == 0U) return;
    /* A small, fixed 8 m square courtyard demonstrates 2 m sprite
     * footprints.  It is anchored at world origin and is only a visual
     * placeholder, not generated settlement content. */
    for (row = 0U; row < 4U; ++row) {
        for (column = 0U; column < 4U; ++column) {
            floor_x = -8L + (long)column * 4L;
            floor_y = -8L + (long)row * 4L;
            cell_x = (floor_x - map->origin_x_half_meters) /
                     (long)map->cell_size_half_meters;
            cell_y = (floor_y - map->origin_y_half_meters) /
                     (long)map->cell_size_half_meters;
            if (cell_x < 0L || cell_y < 0L) continue;
            pixel_x = 24L + (cell_x - (long)view_x) * 192L / view_cells;
            pixel_y = (cell_y - (long)view_y) * 192L / view_cells;
            draw_placeholder_sprite(canvas, WORLDGEN_SPRITE_FLOOR,
                                    (int)pixel_x, (int)pixel_y, size);
        }
    }
    {
        static const long object_x[4] = { -8L, 0L, -4L, 4L };
        static const long object_y[4] = { -8L, -8L, 2L, -4L };
        static const unsigned int object_id[4] = {
            WORLDGEN_SPRITE_DOOR, WORLDGEN_SPRITE_DOOR,
            WORLDGEN_SPRITE_PERSON_A, WORLDGEN_SPRITE_PERSON_B
        };
        unsigned int object;
        for (object = 0U; object < 4U; ++object) {
            cell_x = (object_x[object] - map->origin_x_half_meters) /
                     (long)map->cell_size_half_meters;
            cell_y = (object_y[object] - map->origin_y_half_meters) /
                     (long)map->cell_size_half_meters;
            pixel_x = 24L + (cell_x - (long)view_x) * 192L / view_cells;
            pixel_y = (cell_y - (long)view_y) * 192L / view_cells;
            draw_placeholder_sprite(canvas, object_id[object],
                                    (int)pixel_x, (int)pixel_y, size);
        }
    }
}

#ifndef __EX716__
static int clip_worldgen_line(double *x0, double *y0,
                              double *x1, double *y1)
{
    double dx, dy, p[4], q[4], t0, t1, ratio;
    unsigned int edge;

    dx = *x1 - *x0;
    dy = *y1 - *y0;
    p[0] = -dx; q[0] = *x0 - 24.0;
    p[1] = dx;  q[1] = 215.0 - *x0;
    p[2] = -dy; q[2] = *y0;
    p[3] = dy;  q[3] = 191.0 - *y0;
    t0 = 0.0;
    t1 = 1.0;
    for (edge = 0U; edge < 4U; ++edge) {
        if (p[edge] == 0.0) {
            if (q[edge] < 0.0) return 0;
        } else {
            ratio = q[edge] / p[edge];
            if (p[edge] < 0.0) {
                if (ratio > t1) return 0;
                if (ratio > t0) t0 = ratio;
            } else {
                if (ratio < t0) return 0;
                if (ratio < t1) t1 = ratio;
            }
        }
    }
    if (t1 < t0) return 0;
    *x1 = *x0 + t1 * dx;
    *y1 = *y0 + t1 * dy;
    *x0 += t0 * dx;
    *y0 += t0 * dy;
    return 1;
}

static int worldgen_round_pixel(double value)
{
    return value < 0.0 ? (int)(value - 0.5) : (int)(value + 0.5);
}

static int worldgen_pixel_is_land(const WorldGenMap *map,
                                  unsigned int view_x,
                                  unsigned int view_y,
                                  unsigned int view_cells, int x, int y)
{
    unsigned int cell_x, cell_y;
    WorldGenElevation elevation;

    if (x < 24 || x >= 216 || y < 0 || y >= 192) return 0;
    cell_x = view_x + (unsigned int)(x - 24) * view_cells / 192U;
    cell_y = view_y + (unsigned int)y * view_cells / 192U;
    if (!WorldGenMapGetCell(map, cell_x, cell_y, &elevation)) return 0;
    return elevation >= 0;
}

static void draw_worldgen_line(ExgcCanvas *canvas, const WorldGenMap *map,
                               unsigned int view_x, unsigned int view_y,
                               unsigned int view_cells, int x0, int y0,
                               int x1, int y1, unsigned int color,
                               unsigned int thickness)
{
    int dx, dy, sx, sy, error, twice, ox, oy, radius;
    int x, y, px, py;

    x = x0; y = y0;
    dx = x1 >= x0 ? x1 - x0 : x0 - x1;
    dy = y1 >= y0 ? y1 - y0 : y0 - y1;
    sx = x0 < x1 ? 1 : -1;
    sy = y0 < y1 ? 1 : -1;
    error = dx - dy;
    radius = (int)thickness / 2;
    for (;;) {
        for (oy = -radius; oy <= radius; ++oy) {
            for (ox = -radius; ox <= radius; ++ox) {
                px = x + ox; py = y + oy;
                /* Keep the river mouth at the actual coastline.  Hydrology
                 * routes are much coarser than close map tiles, so a route
                 * can contain ocean-side samples beyond the shoreline. */
                if (worldgen_pixel_is_land(map, view_x, view_y, view_cells,
                                           px, py))
                    ExgcCanvasPixel(canvas, (unsigned int)px,
                                    (unsigned int)py, color);
            }
        }
        if (x == x1 && y == y1) break;
        twice = 2 * error;
        if (twice > -dy) { error -= dy; x += sx; }
        if (twice < dx) { error += dx; y += sy; }
    }
}

static void draw_worldgen_pond(ExgcCanvas *canvas, int cx, int cy,
                               unsigned int radius)
{
    int x, y, left, top, right, bottom;
    long dx, dy;
    if (radius > 192U) {
        for (y = 0; y < 192; ++y)
            for (x = 24; x < 216; ++x)
                ExgcCanvasPixel(canvas, (unsigned int)x, (unsigned int)y, 1U);
        return;
    }
    left = cx - (int)radius; right = cx + (int)radius;
    top = cy - (int)radius; bottom = cy + (int)radius;
    if (left < 24) left = 24;
    if (right >= 216) right = 215;
    if (top < 0) top = 0;
    if (bottom >= 192) bottom = 191;
    for (y = top; y <= bottom; ++y) {
        for (x = left; x <= right; ++x) {
            dx = (long)x - cx;
            dy = (long)y - cy;
            if (dx * dx + dy * dy <= (long)radius * radius &&
                x >= 24 && x < 216 && y >= 0 && y < 192)
                ExgcCanvasPixel(canvas, (unsigned int)x, (unsigned int)y, 1U);
        }
    }
}

static void draw_worldgen_hydrology(ExgcCanvas *canvas,
                                    const WorldGenMap *map,
                                    const WorldGenHydrology *hydrology,
                                    unsigned int view_x,
                                    unsigned int view_y,
                                    unsigned int view_cells)
{
    unsigned int river_index, segment, wrap, thickness, swamp_thickness;
    unsigned int first, count;
    long left, top, width, height, wx0, wx1, wy0, wy1;
    long offset, minimum_x, maximum_x, minimum_y, maximum_y;
    double x0, y0, x1, y1;
    int px0, py0, px1, py1;
    const WorldGenRiver *river;
    const WorldGenRiverPoint *point0, *point1;

    if (hydrology == 0 || map->cell_size_half_meters == 0U ||
        view_cells == 0U) return;
    left = map->origin_x_half_meters +
           (long)view_x * map->cell_size_half_meters;
    top = map->origin_y_half_meters +
          (long)view_y * map->cell_size_half_meters;
    width = (long)view_cells * map->cell_size_half_meters;
    height = width;
    for (river_index = 0U; river_index < hydrology->river_count;
         ++river_index) {
        river = &hydrology->rivers[river_index];
        first = river->first_point;
        count = river->point_count;
        if (count == 0U || first + count > hydrology->point_count) continue;
        thickness = (unsigned int)((unsigned long)river->width_half_meters *
                                   192UL / (unsigned long)width);
        if (thickness == 0U) thickness = 1U;
        if (thickness > 48U) thickness = 48U;
        swamp_thickness = thickness * 3U;
        if (swamp_thickness > 64U) swamp_thickness = 64U;
        for (segment = 1U; segment < count; ++segment) {
            point0 = &hydrology->points[first + segment - 1U];
            point1 = &hydrology->points[first + segment];
            for (wrap = 0U; wrap < 5U; ++wrap) {
                offset = ((long)wrap - 2L) * 76800000L;
                wx0 = point0->x_half_meters + offset;
                wx1 = point1->x_half_meters + offset;
                wy0 = point0->y_half_meters;
                wy1 = point1->y_half_meters;
                minimum_x = wx0 < wx1 ? wx0 : wx1;
                maximum_x = wx0 > wx1 ? wx0 : wx1;
                minimum_y = wy0 < wy1 ? wy0 : wy1;
                maximum_y = wy0 > wy1 ? wy0 : wy1;
                if (maximum_x < left || minimum_x > left + width ||
                    maximum_y < top || minimum_y > top + height)
                    continue;
                x0 = 24.0 + (double)(wx0 - left) * 192.0 / (double)width;
                x1 = 24.0 + (double)(wx1 - left) * 192.0 / (double)width;
                y0 = (double)(wy0 - top) * 192.0 / (double)height;
                y1 = (double)(wy1 - top) * 192.0 / (double)height;
                if (!clip_worldgen_line(&x0, &y0, &x1, &y1)) continue;
                px0 = worldgen_round_pixel(x0);
                py0 = worldgen_round_pixel(y0);
                px1 = worldgen_round_pixel(x1);
                py1 = worldgen_round_pixel(y1);
                if ((point0->flags & WORLDGEN_FEATURE_SWAMP) != 0U ||
                    (point1->flags & WORLDGEN_FEATURE_SWAMP) != 0U)
                    draw_worldgen_line(canvas, map, view_x, view_y,
                                       view_cells, px0, py0, px1, py1, 3U,
                                       swamp_thickness);
                draw_worldgen_line(canvas, map, view_x, view_y, view_cells,
                                   px0, py0, px1, py1, 1U,
                                   thickness);
            }
        }
        if (river->terminal == WORLDGEN_RIVER_END_POND) {
            for (wrap = 0U; wrap < 5U; ++wrap) {
                offset = ((long)wrap - 2L) * 76800000L;
                wx0 = river->mouth_x_half_meters + offset;
                wy0 = river->mouth_y_half_meters;
                if (wx0 < left - (long)river->pond_radius_half_meters ||
                    wx0 > left + width + (long)river->pond_radius_half_meters ||
                    wy0 < top - (long)river->pond_radius_half_meters ||
                    wy0 > top + height + (long)river->pond_radius_half_meters)
                    continue;
                px0 = worldgen_round_pixel(24.0 +
                       (double)(wx0 - left) * 192.0 / (double)width);
                py0 = worldgen_round_pixel(
                       (double)(wy0 - top) * 192.0 / (double)height);
                thickness = (unsigned int)((unsigned long)river->pond_radius_half_meters *
                                           192UL / (unsigned long)width);
                draw_worldgen_pond(canvas, px0, py0, thickness);
            }
        }
    }
}
#endif

void WorldGenEXGCTileViewport(ExgcCanvas *canvas, const WorldGenMap *map,
                              unsigned int view_x, unsigned int view_y,
                              unsigned int view_cells)
{
    WorldGenEXGCTileViewportHydrology(canvas, map, 0, view_x, view_y,
                                      view_cells);
}

void WorldGenEXGCTileViewportHydrology(ExgcCanvas *canvas,
                                      const WorldGenMap *map,
                                      const WorldGenHydrology *hydrology,
                                      unsigned int view_x,
                                      unsigned int view_y,
                                      unsigned int view_cells)
{
    unsigned int x, y, source_x, source_y;
    WorldGenElevation minimum, maximum;
#ifdef __EX716__
    (void)hydrology;
#endif
    if (view_cells == 0U || view_x + view_cells > WORLDGEN_MAP_WIDTH ||
        view_y + view_cells > WORLDGEN_MAP_HEIGHT)
        return;
    map_elevation_range(map, view_x, view_y, view_cells, &minimum, &maximum);
    if (view_cells <= 64U) prepare_sprite_view(canvas);
    else prepare(canvas);
    /* Render a movable square crop; at close scale this is 32x32 of the
     * 128x128 data map, magnified to the 192x192 framebuffer region. */
    for (y = 0; y < EXGC_CANVAS_HEIGHT; ++y) {
        source_y = view_y + y * view_cells / EXGC_CANVAS_HEIGHT;
        for (x = 0; x < 192; ++x) {
            source_x = view_x + x * view_cells / 192U;
            if (view_cells <= 64U)
                ExgcCanvasPixel(canvas, 24 + x, y,
                    sprite_view_terrain_color(map->cells[
                        source_y * WORLDGEN_MAP_WIDTH + source_x],
                        minimum, maximum));
            else
                ExgcCanvasPixel(canvas, 24 + x, y,
                    map_elevation_color(map->cells[
                        source_y * WORLDGEN_MAP_WIDTH + source_x],
                        minimum, maximum));
        }
    }
#ifndef __EX716__
    draw_worldgen_hydrology(canvas, map, hydrology, view_x, view_y,
                            view_cells);
#endif
    if (view_cells <= 64U)
        draw_sprite_demo(canvas, map, view_x, view_y, view_cells);
}

/* Integer-only settlement sketch anchored in stable half-metre coordinates. */
void WorldGenEXGCTownOverlay(ExgcCanvas *canvas, const WorldGenMap *map,
                             unsigned int view_x, unsigned int view_y,
                             unsigned int view_cells, long city_x_half,
                             long city_y_half, unsigned long seed,
                             const WorldGenHydrology *hydrology,
                             unsigned int river_index)
{
    unsigned int x, y, rings, ring, cell_x, cell_y;
    long width, left, top, wx, wy, dx, dy, u, v, au, av, radius;
    long gx, gy, modx, mody;
    long rx0, ry0, rdx, rdy, rlength, cross, center_cross, bank_side;
    unsigned long hash;
    unsigned int color;
    const WorldGenRiver *river;
    const WorldGenRiverPoint *river_start, *river_end;
    if (map == 0 || view_cells == 0U || map->cell_size_half_meters == 0U)
        return;
    ExgcCanvasPalette(canvas, 5U, 0x1ce7U);
    ExgcCanvasPalette(canvas, 6U, 0x2f2aU);
    ExgcCanvasPalette(canvas, 7U, 0x3f6dU);
    ExgcCanvasPalette(canvas, 8U, 0x4fafU);
    ExgcCanvasPalette(canvas, 9U, 0x0000U);
    ExgcCanvasPalette(canvas, 10U, 0x7fffU);
    ExgcCanvasPalette(canvas, 11U, 0x5ef7U);
    width = (long)view_cells * map->cell_size_half_meters;
    left = map->origin_x_half_meters +
           (long)view_x * map->cell_size_half_meters;
    top = map->origin_y_half_meters +
          (long)view_y * map->cell_size_half_meters;
    bank_side = 0L;
    rdx = 0L; rdy = 0L; rlength = 0L;
    if (hydrology != 0 && river_index < hydrology->river_count) {
        river = &hydrology->rivers[river_index];
        if (river->point_count > 1U &&
            river->first_point + river->point_count <= hydrology->point_count) {
            river_start = &hydrology->points[river->first_point +
                                             river->point_count - 2U];
            river_end = &hydrology->points[river->first_point +
                                           river->point_count - 1U];
            rx0 = river_start->x_half_meters;
            ry0 = river_start->y_half_meters;
            rdx = (river_end->x_half_meters - rx0) / 100L;
            rdy = (river_end->y_half_meters - ry0) / 100L;
            rlength = (rdx < 0L ? -rdx : rdx) +
                      (rdy < 0L ? -rdy : rdy);
            center_cross = ((city_x_half - rx0) / 100L) * rdy -
                           ((city_y_half - ry0) / 100L) * rdx;
            if (center_cross < 0L) bank_side = -1L;
            else if (center_cross > 0L) bank_side = 1L;
        }
    }
    rings = 2U + (unsigned int)((seed >> 4) % 3UL);
    for (y = 0U; y < 192U; ++y) {
        wy = top + (long)y * width / 192L;
        for (x = 0U; x < 192U; ++x) {
            wx = left + (long)x * width / 192L;
            if (bank_side != 0L && rlength != 0L) {
                cross = ((wx - rx0) / 100L) * rdy -
                        ((wy - ry0) / 100L) * rdx;
                /* Leave a 300 m open riverbank corridor and keep all
                 * settlement blocks on the selected bank. */
                if (cross * bank_side <= 3L * rlength) continue;
            }
            cell_x = (unsigned int)((wx - map->origin_x_half_meters) /
                                    (long)map->cell_size_half_meters);
            cell_y = (unsigned int)((wy - map->origin_y_half_meters) /
                                    (long)map->cell_size_half_meters);
            if (cell_x >= WORLDGEN_MAP_WIDTH || cell_y >= WORLDGEN_MAP_HEIGHT ||
                map->cells[cell_y * WORLDGEN_MAP_WIDTH + cell_x] < 0)
                continue;
            dx = wx - city_x_half; dy = wy - city_y_half;
            u = (dx * 7L + dy * 3L) / 8L;
            v = (dy * 7L - dx * 3L) / 8L;
            au = u < 0L ? -u : u; av = v < 0L ? -v : v;
            radius = au + av;
            if (radius < 320L) color = 5U;
            else if (radius < 1100L) color = 6U;
            else if (radius < 3400L) color = 7U;
            else if (radius < 6200L) color = 8U;
            else continue;
            hash = (unsigned long)(u / 180L + 4096L) * 2654435761UL ^
                   (unsigned long)(v / 180L + 4096L) * 2246822519UL;
            if (radius > 4800L && hash % 11UL == 0UL) continue;
            ExgcCanvasPixel(canvas, 24U + x, y, color);
            for (ring = 0U; ring < rings; ++ring) {
                long target;
                target = 700L + (long)ring * 1050L;
                if ((radius > target - 24L && radius < target + 24L) ||
                    (au > target - 24L && au < target + 24L &&
                     av < target / 2L))
                    ExgcCanvasPixel(canvas, 24U + x, y, 9U);
            }
            if (au < 2600L &&
                (u % 400L < 18L || v % 400L < 18L) &&
                hash % 7UL != 0UL)
                ExgcCanvasPixel(canvas, 24U + x, y, 9U);
            gx = u / 180L; gy = v / 180L;
            modx = u % 180L; mody = v % 180L;
            if (modx < 0L) modx += 180L;
            if (mody < 0L) mody += 180L;
            if ((modx < 22L || modx > 158L) &&
                (mody < 30L || mody > 150L)) {
                hash = (unsigned long)(gx + 32768L) * 2654435761UL ^
                       (unsigned long)(gy + 32768L) * 2246822519UL ^ seed;
                if (hash % 5UL != 0UL)
                    ExgcCanvasPixel(canvas, 24U + x, y,
                        radius < 550L && hash % 17UL == 0UL ? 10U : 11U);
            }
            /* A smaller roadside settlement joined by a winding arterial. */
            dx = u - 9000L; dy = v;
            if (seed % 20UL != 0UL && dx > -1400L && dx < 1400L &&
                dy - dx / 9L > -20L && dy - dx / 9L < 20L)
                ExgcCanvasPixel(canvas, 24U + x, y, 9U);
            if (dx > -900L && dx < 900L && dy % 500L < 22L &&
                dy % 500L > -22L)
                ExgcCanvasPixel(canvas, 24U + x, y, 9U);
        }
    }
}
