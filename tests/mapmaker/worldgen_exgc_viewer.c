/* Native host viewer using the same EXGC device and SIXEL renderer as CPU24. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>
#include "worldgen_exgc.h"
#include "exgc_device.h"

#ifndef WORLDGEN_EXPLORER_DEFAULT
#define WORLDGEN_EXPLORER_DEFAULT 0
#endif

#define EXPLORER_MAX_RIVERS 64U
#define EXPLORER_MAX_RIVER_POINTS 32768U

static int write_output(void *context, const void *data, size_t length)
{
    FILE *output = (FILE *)context;
    return fwrite(data, 1, length, output) == length ? 0 : -1;
}

static int write_guest_assembly(const uint8_t *video)
{
    unsigned int offset;
    unsigned int value;
    puts("# Generated WorldGen EXGC framebuffer, palette and CPU24 entry.");
    puts(".DATA 0xfc");
    for (offset = 0; offset < EXGC_FRAMEBUFFER_BYTES; offset += 2) {
        value = (unsigned int)video[offset] | ((unsigned int)video[offset + 1] << 8);
        printf(offset == 0 ? "::MapPixels 0x%04x\n" : "::__ 0x%04x\n", value);
    }
    puts(".CODE 0\n.ORG 0x100\nI commonDS.mc\n:Main .ENTRY Main");
    puts("@PUSH 1 @SSET SegDS @PUSH 1 @ADM @PUSH 0xfc @SSET SegES");
    for (offset = 0; offset < 32; offset += 2) {
        value = (unsigned int)video[EXGC_PALETTE_BASE + offset] |
                ((unsigned int)video[EXGC_PALETTE_BASE + offset + 1] << 8);
        printf("@PUSH 0x%04x @PUSH 0x%04x @ESO @POPS\n", value,
               EXGC_PALETTE_BASE + offset);
    }
    puts("@END");
    return ferror(stdout) ? 1 : 0;
}

static struct termios saved_terminal;
static int terminal_raw;

static void restore_terminal(void)
{
    if (terminal_raw) (void)tcsetattr(0, TCSANOW, &saved_terminal);
    terminal_raw = 0;
    fputs("\033[0m\033[?25h\n", stdout);
    fflush(stdout);
}

static void print_distance(unsigned long meters)
{
    if (meters >= 1000UL) {
        if (meters % 1000UL >= 100UL)
            printf("%lu.%lukm", meters / 1000UL,
                   (meters % 1000UL) / 100UL);
        else
            printf("%lukm", meters / 1000UL);
    } else {
        printf("%lum", meters);
    }
}

static void print_distance_half(unsigned long half_meters)
{
    unsigned long whole_meters;
    whole_meters = half_meters / 2UL;
    if (half_meters % 2UL != 0UL && whole_meters < 1000UL)
        printf("%lu.5m", whole_meters);
    else
        print_distance(whole_meters);
}

static int viewer_city_anchor(const WorldGenHydrology *hydrology,
                              unsigned int index, unsigned long seed,
                              long *anchor_x, long *anchor_y)
{
    const WorldGenRiver *river;
    const WorldGenRiverPoint *land, *sea;
    long flow_x, flow_y, length, side;
    if (hydrology == 0 || index >= hydrology->river_count) return 0;
    river = &hydrology->rivers[index];
    if ((river->terminal != WORLDGEN_RIVER_END_SEA &&
         river->terminal != WORLDGEN_RIVER_END_POND) ||
        (river->terminal == WORLDGEN_RIVER_END_SEA &&
         river->point_count < 2U) ||
        river->point_count == 0U ||
        river->first_point + river->point_count > hydrology->point_count)
        return 0;
    sea = &hydrology->points[river->first_point + river->point_count - 1U];
    if (river->terminal == WORLDGEN_RIVER_END_POND) {
        *anchor_x = sea->x_half_meters;
        *anchor_y = sea->y_half_meters;
        return 1;
    }
    land = &hydrology->points[river->first_point + river->point_count - 2U];
    flow_x = sea->x_half_meters - land->x_half_meters;
    flow_y = sea->y_half_meters - land->y_half_meters;
    length = (flow_x < 0L ? -flow_x : flow_x) +
             (flow_y < 0L ? -flow_y : flow_y);
    if (length == 0L) return 0;
    side = (seed & 1UL) != 0UL ? 1L : -1L;
    *anchor_x = land->x_half_meters - side * flow_y * 5000L / length;
    *anchor_y = land->y_half_meters + side * flow_x * 5000L / length;
    return 1;
}

static int interactive_view(const uint8_t *video, ExgcCanvas *canvas,
                            const WorldGenGlobe *globe,
                            const WorldGenHydrology *hydrology,
                            WorldGenMap *map,
                            long *center_x_half_meters,
                            long *center_y_half_meters,
                            unsigned int *zoom_percent)
{
    struct termios raw;
    int key;
    unsigned int scale_half;
    unsigned int center_x;
    unsigned int center_y;
    unsigned int view_cells;
    unsigned int view_offset;
    unsigned int pond_count;
    unsigned int river_index;
    unsigned int city_index;
    long city_x_half, city_y_half;
    int town_active;
    long globe_row;
    long pan_step_half;
    long globe_width;
    if (tcgetattr(0, &saved_terminal) != 0) return 1;
    raw = saved_terminal;
    raw.c_lflag &= (tcflag_t)~(ICANON | ECHO);
    raw.c_cc[VMIN] = 1;
    raw.c_cc[VTIME] = 0;
    if (tcsetattr(0, TCSANOW, &raw) != 0) return 1;
    terminal_raw = 1;
    (void)atexit(restore_terminal);
    pond_count = 0U;
    city_index = hydrology->river_count;
    city_x_half = 0L;
    city_y_half = 0L;
    town_active = 0;
    for (river_index = 0U; river_index < hydrology->river_count;
         ++river_index) {
        if (hydrology->rivers[river_index].terminal ==
            WORLDGEN_RIVER_END_POND) ++pond_count;
        if (city_index == hydrology->river_count &&
            viewer_city_anchor(hydrology, river_index, globe->seed,
                               &city_x_half, &city_y_half))
            city_index = river_index;
    }
    fputs("\033[?25l", stdout);
    for (;;) {
        scale_half = (unsigned int)(60000000UL / *zoom_percent);
        if (scale_half == 0U) scale_half = 1U;
        globe_width = 128L * 600000L;
        while (*center_x_half_meters < 0L)
            *center_x_half_meters += globe_width;
        while (*center_x_half_meters >= globe_width)
            *center_x_half_meters -= globe_width;
        if (*zoom_percent >= 200U) {
            if (!WorldGenMapInitializeHalfMeter(map, globe->seed,
                                       globe->profile,
                                       WORLDGEN_LEVEL_WORLD_TILE, scale_half,
                                       *center_x_half_meters - 64L * scale_half,
                                       *center_y_half_meters - 64L * scale_half) ||
                !WorldGenGenerateTile(map, globe)) return 1;
            view_cells = scale_half <= 2U ? 32U :
                         scale_half <= 4U ? 64U : WORLDGEN_MAP_WIDTH;
            view_offset = (WORLDGEN_MAP_WIDTH - view_cells) / 2U;
            WorldGenEXGCTileViewportHydrology(canvas, map, hydrology,
                                               view_offset, view_offset,
                                               view_cells);
            if (town_active)
                WorldGenEXGCTownOverlay(canvas, map, view_offset, view_offset,
                                        view_cells, city_x_half, city_y_half,
                                        globe->seed, hydrology, city_index);
            printf("\033[H\033[2KMAP ");
            print_distance_half((unsigned long)view_cells * scale_half);
            putchar('x');
            print_distance_half((unsigned long)view_cells * scale_half);
            printf(" | ");
            print_distance_half(scale_half);
            printf("/cell | %s%s | %u rivers %u ponds | WASD +/- C town Q\n",
                   scale_half >= 20000U ? "GEOGRAPHY" :
                   scale_half >= 2000U ? "REGION" :
                   scale_half >= 200U ? "CITY SCALE" :
                   scale_half >= 60U ? "CITY DETAIL SCALE" :
                   scale_half >= 20U ? "STREET SCALE" :
                   scale_half >= 4U ? "BUILDING SCALE" : "SPRITE SCALE DEMO",
                   town_active ? " / SETTLEMENT" : "",
                   hydrology->river_count, pond_count);
        } else {
            view_cells = WORLDGEN_MAP_WIDTH;
            center_x = (unsigned int)(*center_x_half_meters / 600000L);
            globe_row = *center_y_half_meters / 300000L + 64L;
            if (globe_row < 0L) globe_row = 0L;
            if (globe_row >= (long)WORLDGEN_GLOBE_ROWS)
                globe_row = WORLDGEN_GLOBE_ROWS - 1L;
            center_y = (unsigned int)globe_row;
            WorldGenEXGCGlobeView(canvas, globe, center_x, center_y,
                                  *zoom_percent);
            WorldGenEXGCSettlementOverview(canvas, globe, hydrology,
                                           center_x, center_y, *zoom_percent);
            printf("\033[H\033[2KGLOBE ");
            print_distance(38400000UL * 100UL / *zoom_percent);
            putchar('x');
            print_distance(19200000UL * 100UL / *zoom_percent);
            printf(" | 300km/source cell | %u rivers %u ponds | "
                   "GEOGRAPHY | WASD +/- C town Q\n",
                   hydrology->river_count, pond_count);
        }
        if (exgc_device_render(video, 3, 2, write_output, stdout) != EXGC_SIXEL_OK ||
            fflush(stdout) != 0) return 1;
        key = getchar();
        if (key == 'q' || key == 'Q') break;
        if (key == 'c' || key == 'C') {
            if (!town_active) {
                long candidate_x, candidate_y, dx, dy, distance;
                long nearest_distance;
                unsigned int candidate_index;
                nearest_distance = 0x7fffffffL;
                for (candidate_index = 0U;
                     candidate_index < hydrology->river_count;
                     ++candidate_index) {
                    if (!viewer_city_anchor(hydrology, candidate_index,
                                            globe->seed, &candidate_x,
                                            &candidate_y)) continue;
                    dx = candidate_x - *center_x_half_meters;
                    while (dx < -38400000L) dx += 76800000L;
                    while (dx >= 38400000L) dx -= 76800000L;
                    dy = candidate_y - *center_y_half_meters;
                    distance = (dx < 0L ? -dx : dx) +
                               (dy < 0L ? -dy : dy);
                    if (distance < nearest_distance) {
                        nearest_distance = distance;
                        city_index = candidate_index;
                        city_x_half = candidate_x;
                        city_y_half = candidate_y;
                    }
                }
            }
            town_active = !town_active;
            if (town_active && city_index < hydrology->river_count) {
                *center_x_half_meters = city_x_half;
                *center_y_half_meters = city_y_half;
                *zoom_percent = 500000U; /* broad settlement view */
            } else if (!town_active) {
                *center_x_half_meters = 0L;
                *center_y_half_meters = 0L;
                *zoom_percent = 100U;
            }
        }
        pan_step_half = view_cells <= 64U ? 2L : (long)scale_half * 16L;
        if (key == '+' || key == '=') {
            if (*zoom_percent < 60000000U)
                *zoom_percent *= 2U;
            if (*zoom_percent > 60000000U) *zoom_percent = 60000000U;
        } else if (key == '-' || key == '_') {
            if (*zoom_percent > 100U) *zoom_percent /= 2U;
            if (*zoom_percent < 100U) *zoom_percent = 100U;
        } else if (key == 'a' || key == 'A')
            *center_x_half_meters -= pan_step_half;
        else if (key == 'd' || key == 'D')
            *center_x_half_meters += pan_step_half;
        else if (key == 'w' || key == 'W') {
            *center_y_half_meters -= pan_step_half;
            if (*center_y_half_meters < -19200000L)
                *center_y_half_meters = -19200000L;
        } else if (key == 's' || key == 'S') {
            *center_y_half_meters += pan_step_half;
            if (*center_y_half_meters > 19200000L)
                *center_y_half_meters = 19200000L;
        }
    }
    return 0;
}

int main(int argc, char **argv)
{
    static WorldGenCell storage[WORLDGEN_GLOBE_MAX_CELLS];
    static WorldGenMap tile;
    static WorldGenRiver rivers[EXPLORER_MAX_RIVERS];
    static WorldGenRiverPoint river_points[EXPLORER_MAX_RIVER_POINTS];
    static uint8_t video[EXGC_SEGMENT_BYTES];
    WorldGenGlobe globe;
    WorldGenHydrology hydrology;
    ExgcCanvas canvas;
    unsigned long seed = 0x12345678UL;
    long x = 6000000L, y = -1200000L;
    int tile_view = 0;
    int guest_assembly = 0;
    int interactive = WORLDGEN_EXPLORER_DEFAULT;
    long center_x_half_meters = 0L;
    long center_y_half_meters = 0L;
    unsigned int zoom_percent = 100U;
    int i;
    char *end;

    for (i = 1; i < argc; ++i) {
        if (strcmp(argv[i], "--asm") == 0) {
            guest_assembly = 1;
        } else if (strcmp(argv[i], "--tile") == 0) {
            tile_view = 1;
        } else if (strcmp(argv[i], "--interactive") == 0) {
            interactive = 1;
        } else if (strcmp(argv[i], "--origin") == 0 && i + 2 < argc) {
            x = strtol(argv[++i], &end, 0);
            if (*end != '\0' || end == argv[i]) goto usage;
            y = strtol(argv[++i], &end, 0);
            if (*end != '\0' || end == argv[i]) goto usage;
        } else if (strcmp(argv[i], "--seed") == 0 && i + 1 < argc) {
            seed = strtoul(argv[++i], &end, 0);
            if (*end != '\0' || end == argv[i]) goto usage;
        } else goto usage;
    }
    if (!WorldGenGlobeInitialize(&globe, storage, WORLDGEN_GLOBE_MAX_CELLS,
                                 seed, WORLDGEN_PROFILE_EARTHLIKE) ||
        !WorldGenGlobeEstablishSeaLevel(&globe, -2) ||
        !WorldGenGlobeGenerateContinents(&globe, 4U) ||
        !WorldGenGlobeGenerateRelief(&globe) ||
        !WorldGenHydrologyInitialize(&hydrology, rivers,
                                     EXPLORER_MAX_RIVERS, river_points,
                                     EXPLORER_MAX_RIVER_POINTS) ||
        !WorldGenGenerateHydrology(&hydrology, &globe)) {
        fputs("WorldGen globe generation failed\n", stderr);
        return 1;
    }
    exgc_device_reset(video, EXGC_SEGMENT_BYTES);
    ExgcCanvasInit(&canvas, video);
    if (tile_view) {
        if (!WorldGenMapInitialize(&tile, seed, WORLDGEN_PROFILE_EARTHLIKE,
                                   WORLDGEN_LEVEL_WORLD_TILE,
                                   WORLDGEN_WORLD_METERS_PER_CELL, x, y) ||
            !WorldGenGenerateTile(&tile, &globe)) {
            fputs("WorldGen tile generation failed\n", stderr);
            return 1;
        }
        WorldGenEXGCTileViewportHydrology(&canvas, &tile, &hydrology,
                                           0U, 0U, WORLDGEN_MAP_WIDTH);
    } else if (interactive) {
        if (interactive_view(video, &canvas, &globe, &hydrology, &tile,
                             &center_x_half_meters, &center_y_half_meters,
                             &zoom_percent)) return 1;
        return 0;
    } else WorldGenEXGCGlobe(&canvas, &globe);
    if (guest_assembly) return write_guest_assembly(video);
    if (exgc_device_render(video, 3, 2, write_output, stdout) != EXGC_SIXEL_OK ||
        fflush(stdout) != 0) {
        fputs("EXGC display output failed\n", stderr);
        return 1;
    }
    return 0;
usage:
    fprintf(stderr, "usage: %s [--seed number] [--tile [--origin x y]] [--asm] [--interactive]\n", argv[0]);
    return 2;
}
