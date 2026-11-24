#include "worldgen.h"
#include "mapmath.h"

#define WORLDGEN_WORLD_WIDTH_HALF_METERS 76800000L

static unsigned long worldgen_u32(unsigned long value)
{
    return value & 0xffffffffUL;
}

static unsigned long worldgen_hash(unsigned long seed, unsigned long domain,
                                   long x, long y)
{
    unsigned long value;

    value = worldgen_u32(seed ^ domain);
    value = worldgen_u32(value ^ worldgen_u32((unsigned long)x) *
                         2246822519UL);
    value = worldgen_u32(value ^ worldgen_u32((unsigned long)y) *
                         3266489917UL);
    value = worldgen_u32(value ^ (value >> 13));
    value = worldgen_u32(value * 1274126177UL);
    return worldgen_u32(value ^ (value >> 16));
}

static int worldgen_abs(int value)
{
    return value < 0 ? -value : value;
}

static int worldgen_clamp(int value, int low, int high)
{
    if (value < low) return low;
    if (value > high) return high;
    return value;
}

static long worldgen_floor_divide(long value, long divisor)
{
    if (value >= 0L) return value / divisor;
    return -(((-value) + divisor - 1L) / divisor);
}

static int worldgen_octile(long first_x, long first_y, long second_x,
                           long second_y)
{
    int x_distance;
    int y_distance;
    int smaller;

    x_distance = worldgen_abs((int)(first_x - second_x));
    y_distance = worldgen_abs((int)(first_y - second_y));
    smaller = x_distance < y_distance ? x_distance : y_distance;
    return (x_distance > y_distance ? x_distance : y_distance) + smaller / 2;
}

static int worldgen_noise(unsigned long seed, unsigned long domain,
                          long x, long y)
{
    return (int)((worldgen_hash(seed, domain, x, y) >> 24) & 255UL) - 128;
}

static int worldgen_smooth_noise(unsigned long seed, unsigned long domain,
                                 long x, long y, unsigned int period)
{
    long cell_x;
    long cell_y;
    unsigned int fraction_x;
    unsigned int fraction_y;
    int top;
    int bottom;
    int first;
    int second;

    cell_x = x / (long)period;
    cell_y = y / (long)period;
    if (x < 0 && x % (long)period != 0) --cell_x;
    if (y < 0 && y % (long)period != 0) --cell_y;
    fraction_x = (unsigned int)(x - cell_x * (long)period);
    fraction_y = (unsigned int)(y - cell_y * (long)period);
    first = worldgen_noise(seed, domain, cell_x, cell_y);
    second = worldgen_noise(seed, domain, cell_x + 1L, cell_y);
    top = (first * (int)(period - fraction_x) + second * (int)fraction_x) /
          (int)period;
    first = worldgen_noise(seed, domain, cell_x, cell_y + 1L);
    second = worldgen_noise(seed, domain, cell_x + 1L, cell_y + 1L);
    bottom = (first * (int)(period - fraction_x) + second * (int)fraction_x) /
             (int)period;
    return (top * (int)(period - fraction_y) + bottom * (int)fraction_y) /
           (int)period;
}

static unsigned int worldgen_perlin_fade(unsigned int fraction)
{
    unsigned int square;

    square = fraction * fraction / 256U;
    return square * (768U - 2U * fraction) / 256U;
}

static int worldgen_perlin_gradient(unsigned long seed, unsigned long domain,
                                    long lattice_x, long lattice_y,
                                    int offset_x, int offset_y)
{
    unsigned int gradient;
    int x_component;
    int y_component;

    gradient = (unsigned int)(worldgen_hash(seed, domain, lattice_x,
                                             lattice_y) & 7UL);
    x_component = 0;
    y_component = 0;
    switch (gradient) {
    case 0U: x_component = 256; break;
    case 1U: x_component = -256; break;
    case 2U: y_component = 256; break;
    case 3U: y_component = -256; break;
    case 4U: x_component = 181; y_component = 181; break;
    case 5U: x_component = -181; y_component = 181; break;
    case 6U: x_component = 181; y_component = -181; break;
    default: x_component = -181; y_component = -181; break;
    }
    return (x_component * offset_x + y_component * offset_y) / 256;
}

static int worldgen_perlin_lerp(int first, int second,
                                unsigned int fraction)
{
    return first + (second - first) * (int)fraction / 256;
}

/* Fixed-point 2D gradient Perlin noise. Longitude wraps exactly around the
 * world, so every octave joins at the date line without a special seam pass. */
static int worldgen_perlin_noise(unsigned long seed, unsigned long domain,
                                 long x, long y, unsigned int period)
{
    long cell_x;
    long cell_y;
    long lattice_width;
    long x0;
    long x1;
    unsigned int fraction_x;
    unsigned int fraction_y;
    unsigned int fade_x;
    unsigned int fade_y;
    int top;
    int bottom;
    int value00;
    int value10;
    int value01;
    int value11;

    if (period == 0U) return 0;
    x %= WORLDGEN_WORLD_WIDTH_HALF_METERS;
    if (x < 0L) x += WORLDGEN_WORLD_WIDTH_HALF_METERS;
    cell_x = x / (long)period;
    cell_y = worldgen_floor_divide(y, (long)period);
    lattice_width = WORLDGEN_WORLD_WIDTH_HALF_METERS / (long)period;
    x0 = cell_x % lattice_width;
    x1 = (x0 + 1L) % lattice_width;
    if (period >= 256U) {
        fraction_x = (unsigned int)((x - cell_x * (long)period) /
                                    ((long)period / 256L));
        fraction_y = (unsigned int)((y - cell_y * (long)period) /
                                    ((long)period / 256L));
    } else {
        fraction_x = (unsigned int)((x - cell_x * (long)period) * 256L /
                                    (long)period);
        fraction_y = (unsigned int)((y - cell_y * (long)period) * 256L /
                                    (long)period);
    }
    if (fraction_x > 255U) fraction_x = 255U;
    if (fraction_y > 255U) fraction_y = 255U;
    fade_x = worldgen_perlin_fade(fraction_x);
    fade_y = worldgen_perlin_fade(fraction_y);

    value00 = worldgen_perlin_gradient(seed, domain, x0, cell_y,
                                        (int)fraction_x, (int)fraction_y);
    value10 = worldgen_perlin_gradient(seed, domain, x1, cell_y,
                          (int)fraction_x - 256, (int)fraction_y);
    value01 = worldgen_perlin_gradient(seed, domain, x0, cell_y,
                          (int)fraction_x, (int)fraction_y - 256);
    value11 = worldgen_perlin_gradient(seed, domain, x1, cell_y,
                          (int)fraction_x - 256, (int)fraction_y - 256);
    top = worldgen_perlin_lerp(value00, value10, fade_x);
    bottom = worldgen_perlin_lerp(value01, value11, fade_x);
    return worldgen_perlin_lerp(top, bottom, fade_y);
}

int WorldGenIrregularField(unsigned long seed, unsigned long domain,
                           long x, long y, long center_x, long center_y,
                           unsigned int radius, unsigned int aspect_percent)
{
    long adjusted_x;
    int distance;
    int edge;

    if (radius == 0U || aspect_percent == 0U)
        return -32767;
    adjusted_x = ((x - center_x) * 100L) / (long)aspect_percent + center_x;
    distance = worldgen_octile(adjusted_x, y, center_x, center_y);
    edge = worldgen_smooth_noise(seed, domain, x, y, radius / 3U + 3U) / 8;
    edge += worldgen_smooth_noise(seed, domain + 1UL, x, y,
                                  radius / 7U + 2U) / 20;
    return (int)radius - distance + edge;
}

/* Elevation is a sum of fixed world-space Perlin bands. A band fades in as
 * cells become half its wavelength; broad land shape therefore persists
 * while each 2x zoom step reveals a shorter band. */
static int worldgen_elevation_field(unsigned long seed, long world_x,
                                    long world_y,
                                    unsigned int cell_size_half_meters)
{
    static const unsigned int periods[24] = {
        19200000U, 9600000U, 4800000U, 2400000U, 1200000U,
        600000U, 300000U, 150000U, 75000U, 37500U, 18750U, 9375U,
        4800U, 2400U, 1200U, 600U, 300U, 150U, 75U, 48U, 24U, 12U,
        6U, 3U
    };
    static const int amplitudes[24] = {
        5000, 2500, 1200, 600, 300, 150, 75, 38, 20, 10, 5, 3,
        2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
    };
    unsigned int octave;
    unsigned int period;
    unsigned int fade;
    int detail;
    int sample;

    detail = 0;
    for (octave = 0U; octave < 24U; ++octave) {
        period = periods[octave];
        if (cell_size_half_meters >= period) continue;
        if (cell_size_half_meters * 2U <= period)
            fade = 1000U;
        else
            fade = (period - cell_size_half_meters) * 2000U / period;
        sample = worldgen_perlin_noise(seed, 0x54455252UL + octave * 2UL,
                                       world_x, world_y, period);
        detail += sample * amplitudes[octave] * (int)fade / 256000;
    }
    return detail;
}

static unsigned int worldgen_index(const WorldGenGlobe *globe,
                                   unsigned int row, unsigned int column)
{
    return (unsigned int)(globe->row_start[row] +
                          column % WORLDGEN_GLOBE_EQUATOR_WIDTH);
}

static long worldgen_globe_x(unsigned int column)
{
    return (long)column * 600000L + 300000L;
}

static long worldgen_globe_y(unsigned int row)
{
    return ((long)row - 64L) * 300000L + 150000L;
}

int WorldGenMapInitialize(WorldGenMap *map, unsigned long seed,
                          unsigned short profile, unsigned short level,
                          unsigned short meters_per_cell,
                          long origin_x_meters, long origin_y_meters)
{
    unsigned int index;

    if (map == 0 || meters_per_cell == 0U ||
        (profile != WORLDGEN_PROFILE_EARTHLIKE &&
         profile != WORLDGEN_PROFILE_DEAD))
        return 0;
    map->seed = seed;
    map->profile = profile;
    map->level = level;
    map->meters_per_cell = meters_per_cell;
    map->cell_size_half_meters = (unsigned int)meters_per_cell * 2U;
    map->origin_x_meters = origin_x_meters;
    map->origin_y_meters = origin_y_meters;
    map->origin_x_half_meters = origin_x_meters * 2L;
    map->origin_y_half_meters = origin_y_meters * 2L;
    for (index = 0U; index < WORLDGEN_MAP_CELLS; ++index)
        map->cells[index] = WORLDGEN_ELEVATION_UNSET;
    return 1;
}

int WorldGenMapInitializeHalfMeter(WorldGenMap *map, unsigned long seed,
                                   unsigned short profile,
                                   unsigned short level,
                                   unsigned int cell_size_half_meters,
                                   long origin_x_half_meters,
                                   long origin_y_half_meters)
{
    unsigned int index;

    if (map == 0 || cell_size_half_meters == 0U ||
        (profile != WORLDGEN_PROFILE_EARTHLIKE &&
         profile != WORLDGEN_PROFILE_DEAD))
        return 0;
    map->seed = seed;
    map->profile = profile;
    map->level = level;
    map->cell_size_half_meters = cell_size_half_meters;
    map->meters_per_cell = (unsigned short)((cell_size_half_meters + 1U) / 2U);
    map->origin_x_half_meters = origin_x_half_meters;
    map->origin_y_half_meters = origin_y_half_meters;
    map->origin_x_meters = origin_x_half_meters / 2L;
    map->origin_y_meters = origin_y_half_meters / 2L;
    for (index = 0U; index < WORLDGEN_MAP_CELLS; ++index)
        map->cells[index] = WORLDGEN_ELEVATION_UNSET;
    return 1;
}

#define WORLDGEN_RIVER_STEP_HALF_METERS 60000L
#define WORLDGEN_RIVER_MAX_STEPS 512U
#define WORLDGEN_WORLD_HEIGHT_HALF_METERS 19200000L
#define WORLDGEN_RIVER_SOURCE_DOMAIN 0x52495653UL

static long worldgen_abs_long(long value)
{
    return value < 0L ? -value : value;
}

static long worldgen_longitude_distance(long first, long second)
{
    long distance;
    distance = worldgen_abs_long(first - second) %
               WORLDGEN_WORLD_WIDTH_HALF_METERS;
    if (distance > WORLDGEN_WORLD_WIDTH_HALF_METERS / 2L)
        distance = WORLDGEN_WORLD_WIDTH_HALF_METERS - distance;
    return distance;
}

static int worldgen_sample_terrain(const WorldGenGlobe *globe, long x,
                                   long y, int *height,
                                   unsigned int *surface)
{
    int elevation;

    elevation = worldgen_elevation_field(globe->seed, x, y,
                         (unsigned int)WORLDGEN_RIVER_STEP_HALF_METERS) -
                globe->sea_level;
    if (elevation < 0) {
        *surface = WORLDGEN_SURFACE_OCEAN;
        *height = 0;
        return 1;
    }
    if (elevation >= 3000) *surface = WORLDGEN_SURFACE_MOUNTAIN;
    else if (elevation >= 1200) *surface = WORLDGEN_SURFACE_HIGHLAND;
    else *surface = WORLDGEN_SURFACE_LAND;
    *height = worldgen_clamp(elevation / 40, 1, 255);
    return 1;
}

static int worldgen_river_near_existing(const WorldGenHydrology *hydrology,
                                        unsigned int first_point,
                                        long x, long y)
{
    unsigned int point;
    long dx;
    long dy;

    for (point = 0U; point < first_point; ++point) {
        dx = worldgen_longitude_distance(
            hydrology->points[point].x_half_meters, x);
        dy = worldgen_abs_long(hydrology->points[point].y_half_meters - y);
        /* A river advances 60 km per point. Keep enough clearance to detect
         * a segment crossing between stored points as well as a near miss. */
        if (dx + dy <= WORLDGEN_RIVER_STEP_HALF_METERS)
            return 1;
    }
    return 0;
}

static int worldgen_trace_river(WorldGenHydrology *hydrology,
                                const WorldGenGlobe *globe,
                                unsigned int source_row,
                                unsigned int source_column)
{
    static const int direction_x[8] = { 0, 1, 1, 1, 0, -1, -1, -1 };
    static const int direction_y[8] = { -1, -1, 0, 1, 1, 1, 0, -1 };
    long x, y, next_x, next_y, step_x, step_y, cell_width;
    long dx, dy, latitude_row;
    unsigned long key;
    unsigned int first_point, step, direction, preferred, candidate;
    unsigned int selected, surface, next_surface;
    unsigned int row_angle, cosine, point_index;
    int height, next_height, previous_height, drop, best_score, score;
    int maximum_drop, minimum_height, found, repeated;
    unsigned int terminal;
    WorldGenRiver *river;

    if (hydrology->river_count >= hydrology->river_capacity ||
        hydrology->point_count >= hydrology->point_capacity)
        return 0;
    first_point = hydrology->point_count;
    key = worldgen_hash(globe->seed, WORLDGEN_RIVER_SOURCE_DOMAIN,
                        (long)source_row, (long)source_column);
    cell_width = WORLDGEN_WORLD_WIDTH_HALF_METERS /
                 WorldGenGlobeRowWidth(globe, source_row);
    x = (long)source_column * cell_width + cell_width / 2L;
    y = worldgen_globe_y(source_row);
    direction = (unsigned int)(key & 7UL);
    previous_height = -1;
    selected = 0U;
    terminal = WORLDGEN_RIVER_END_LIMIT;
    step_y = WORLDGEN_RIVER_STEP_HALF_METERS;

    for (step = 0U; step < WORLDGEN_RIVER_MAX_STEPS; ++step) {
        if (!worldgen_sample_terrain(globe, x, y, &height, &surface))
            return 0;
        if (hydrology->point_count >= hydrology->point_capacity) break;
        point_index = hydrology->point_count++;
        hydrology->points[point_index].x_half_meters = x;
        hydrology->points[point_index].y_half_meters = y;
        hydrology->points[point_index].flags = WORLDGEN_FEATURE_RIVER;
        if (height <= 55 && previous_height >= 0 &&
            worldgen_abs(height - previous_height) <= 2)
            hydrology->points[point_index].flags |= WORLDGEN_FEATURE_SWAMP;
        if (surface == WORLDGEN_SURFACE_OCEAN) {
            terminal = WORLDGEN_RIVER_END_SEA;
            break;
        }
        if (step != 0U && worldgen_river_near_existing(hydrology,
                                                       first_point, x, y)) {
            terminal = WORLDGEN_RIVER_END_TRIBUTARY;
            break;
        }

        latitude_row = worldgen_floor_divide(y, 300000L) + 64L;
        row_angle = (unsigned int)(worldgen_abs((int)latitude_row - 64) *
                                   64 / 64);
        if (row_angle > 64U) row_angle = 64U;
        cosine = (unsigned int)MapMathCos(row_angle);
        if (cosine < (MAPMATH_TRIG_SCALE / 3U))
            step_x = step_y * 3L;
        else
            step_x = step_y * MAPMATH_TRIG_SCALE / (long)cosine;

        maximum_drop = -32768;
        minimum_height = 32767;
        selected = 0U;
        best_score = -32768;
        found = 0;
        for (candidate = 0U; candidate < 8U; ++candidate) {
            next_x = x + (long)direction_x[candidate] * step_x;
            next_y = y + (long)direction_y[candidate] * step_y;
            if (next_y < -WORLDGEN_WORLD_HEIGHT_HALF_METERS ||
                next_y > WORLDGEN_WORLD_HEIGHT_HALF_METERS)
                continue;
            if (!worldgen_sample_terrain(globe, next_x, next_y,
                                         &next_height, &next_surface))
                continue;
            if (next_height < minimum_height) minimum_height = next_height;
            drop = height - next_height;
            if (drop > maximum_drop) maximum_drop = drop;
            if (drop > 1 || next_surface == WORLDGEN_SURFACE_OCEAN) {
                score = drop * 8 + (candidate == direction ? 20 :
                        (candidate + 1U) % 8U == direction ||
                        (direction + 1U) % 8U == candidate ? 8 : 0) +
                        (int)(worldgen_hash(globe->seed, key,
                                            (long)step, (long)candidate) & 7UL);
                repeated = 0;
                for (point_index = first_point;
                     point_index < hydrology->point_count; ++point_index) {
                    dx = worldgen_longitude_distance(
                        hydrology->points[point_index].x_half_meters, next_x);
                    dy = worldgen_abs_long(hydrology->points[point_index].y_half_meters -
                                           next_y);
                    /* Reject turns that approach an older segment closely
                     * enough to cross it between the sampled river points. */
                    if (dx + dy < WORLDGEN_RIVER_STEP_HALF_METERS) {
                        repeated = 1;
                        break;
                    }
                }
                if (!repeated && score > best_score) {
                    best_score = score;
                    selected = candidate;
                    found = 1;
                }
            }
        }
        if (!found) {
            if (minimum_height > height + 2 || maximum_drop < 0) {
                terminal = WORLDGEN_RIVER_END_POND;
                break;
            }
            preferred = direction;
            key = worldgen_hash(globe->seed, key, (long)step, 0x464c4154L);
            if (key % 100UL < 15UL)
                preferred = (direction + ((key & 0x100UL) ? 1U : 7U)) & 7U;
            best_score = -32768;
            found = 0;
            for (candidate = 0U; candidate < 8U; ++candidate) {
                next_x = x + (long)direction_x[candidate] * step_x;
                next_y = y + (long)direction_y[candidate] * step_y;
                if (next_y < -WORLDGEN_WORLD_HEIGHT_HALF_METERS ||
                    next_y > WORLDGEN_WORLD_HEIGHT_HALF_METERS ||
                    !worldgen_sample_terrain(globe, next_x, next_y,
                                             &next_height, &next_surface) ||
                    next_height > height + 1)
                    continue;
                score = (candidate == preferred ? 100 : 0) -
                        (int)worldgen_abs_long((long)height - next_height) * 4 +
                        (int)(worldgen_hash(globe->seed, key,
                                            (long)step, (long)candidate) & 3UL);
                repeated = 0;
                for (point_index = first_point;
                     point_index < hydrology->point_count; ++point_index) {
                    dx = worldgen_longitude_distance(
                        hydrology->points[point_index].x_half_meters, next_x);
                    dy = worldgen_abs_long(hydrology->points[point_index].y_half_meters -
                                           next_y);
                    if (dx + dy < WORLDGEN_RIVER_STEP_HALF_METERS / 3L) {
                        repeated = 1;
                        break;
                    }
                }
                if (!repeated && score > best_score) {
                    best_score = score;
                    selected = candidate;
                    found = 1;
                }
            }
            if (!found) {
                terminal = WORLDGEN_RIVER_END_POND;
                break;
            }
        }
        previous_height = height;
        direction = selected;
        x += (long)direction_x[direction] * step_x;
        y += (long)direction_y[direction] * step_y;
    }

    if (hydrology->point_count == first_point) return 0;
    river = &hydrology->rivers[hydrology->river_count++];
    river->id = worldgen_hash(globe->seed, WORLDGEN_RIVER_SOURCE_DOMAIN,
                              (long)source_row, (long)source_column);
    river->first_point = first_point;
    river->point_count = hydrology->point_count - first_point;
    river->terminal = terminal;
    river->mouth_x_half_meters = hydrology->points[hydrology->point_count - 1U].x_half_meters;
    river->mouth_y_half_meters = hydrology->points[hydrology->point_count - 1U].y_half_meters;
    river->width_half_meters = 2U + river->point_count / 32U;
    if (river->width_half_meters > 12U) river->width_half_meters = 12U;
    river->pond_radius_half_meters = terminal == WORLDGEN_RIVER_END_POND ?
        100U + (unsigned int)(key % 900UL) : 0U;
    return 1;
}

int WorldGenHydrologyInitialize(WorldGenHydrology *hydrology,
                                WorldGenRiver *rivers,
                                unsigned int river_capacity,
                                WorldGenRiverPoint *points,
                                unsigned int point_capacity)
{
    if (hydrology == 0 || rivers == 0 || points == 0 ||
        river_capacity == 0U || point_capacity == 0U)
        return 0;
    hydrology->rivers = rivers;
    hydrology->river_capacity = river_capacity;
    hydrology->river_count = 0U;
    hydrology->points = points;
    hydrology->point_capacity = point_capacity;
    hydrology->point_count = 0U;
    return 1;
}

int WorldGenGenerateHydrology(WorldGenHydrology *hydrology,
                              const WorldGenGlobe *globe)
{
    unsigned int row, column;
    unsigned long key;
    WorldGenCell cell;

    if (hydrology == 0 || globe == 0 || globe->cells == 0 ||
        hydrology->rivers == 0 || hydrology->points == 0)
        return 0;
    hydrology->river_count = 0U;
    hydrology->point_count = 0U;
    for (row = 8U; row + 8U < WORLDGEN_GLOBE_ROWS; ++row) {
        for (column = 0U; column < WorldGenGlobeRowWidth(globe, row);
             ++column) {
            if (!WorldGenGlobeGetCell(globe, row, column, &cell)) return 0;
            key = worldgen_hash(globe->seed, WORLDGEN_RIVER_SOURCE_DOMAIN,
                                (long)row, (long)column);
            if ((cell & WORLDGEN_CELL_SURFACE_MASK) == WORLDGEN_SURFACE_MOUNTAIN) {
                if (key % 5UL != 0UL) continue;
            } else if ((cell & WORLDGEN_CELL_SURFACE_MASK) ==
                       WORLDGEN_SURFACE_HIGHLAND) {
                if (key % 47UL != 0UL) continue;
            } else continue;
            if (!worldgen_trace_river(hydrology, globe, row, column) &&
                (hydrology->river_count >= hydrology->river_capacity ||
                 hydrology->point_count >= hydrology->point_capacity))
                return 1;
        }
    }
    return 1;
}

int WorldGenGenerateTile(WorldGenMap *map, const WorldGenGlobe *globe)
{
    unsigned int x;
    unsigned int y;
    unsigned int index;
    long world_x_half;
    long world_y_half;
    int elevation;

    if (map == 0 || globe == 0 || globe->cells == 0 ||
        map->seed != globe->seed || map->profile != globe->profile ||
        map->cell_size_half_meters == 0U)
        return 0;
    for (y = 0U; y < WORLDGEN_MAP_HEIGHT; ++y) {
        world_y_half = map->origin_y_half_meters +
                  (long)y * (long)map->cell_size_half_meters;
        for (x = 0U; x < WORLDGEN_MAP_WIDTH; ++x) {
            world_x_half = map->origin_x_half_meters +
                      (long)x * (long)map->cell_size_half_meters;
            index = y * WORLDGEN_MAP_WIDTH + x;
            elevation = worldgen_elevation_field(map->seed, world_x_half,
                               world_y_half, map->cell_size_half_meters) -
                        globe->sea_level;
            elevation = worldgen_clamp(elevation, -32767, 32767);
            map->cells[index] = (WorldGenElevation)elevation;
        }
    }
    return 1;
}

int WorldGenGlobeInitialize(WorldGenGlobe *globe, WorldGenCell *storage,
                            unsigned short capacity, unsigned long seed,
                            unsigned short profile)
{
    unsigned int row;

    if (globe == 0 || storage == 0 ||
        (profile != WORLDGEN_PROFILE_EARTHLIKE &&
         profile != WORLDGEN_PROFILE_DEAD))
        return 0;
    globe->row_start[0] = 0U;
    for (row = 0U; row < WORLDGEN_GLOBE_ROWS; ++row) {
        globe->row_width[row] = WORLDGEN_GLOBE_EQUATOR_WIDTH;
        globe->row_start[row + 1U] =
            (unsigned short)(globe->row_start[row] +
                             WORLDGEN_GLOBE_EQUATOR_WIDTH);
    }
    globe->cell_count = globe->row_start[WORLDGEN_GLOBE_ROWS];
    if (capacity < globe->cell_count)
        return 0;
    globe->seed = seed;
    globe->profile = profile;
    globe->sea_level = 0;
    globe->continent_count = 0U;
    globe->cell_capacity = capacity;
    globe->cells = storage;
    return WorldGenGlobeEstablishSeaLevel(globe, 0);
}

int WorldGenGlobeEstablishSeaLevel(WorldGenGlobe *globe, int sea_level)
{
    unsigned int index;

    if (globe == 0 || globe->cells == 0 || globe->cell_count == 0U ||
        globe->cell_count > globe->cell_capacity || sea_level < -12000 ||
        sea_level > 12000)
        return 0;
    globe->sea_level = sea_level;
    for (index = 0U; index < globe->cell_count; ++index)
        globe->cells[index] = (WorldGenCell)(WORLDGEN_SURFACE_OCEAN | 128U);
    return 1;
}

int WorldGenGlobeGenerateContinents(WorldGenGlobe *globe,
                                    unsigned char continent_count)
{
    unsigned int row;
    unsigned int column;
    long x;
    long y;
    int elevation;
    int value;
    WorldGenCell surface;

    if (globe == 0 || globe->cells == 0 || continent_count == 0U ||
        continent_count > 8U)
        return 0;
    globe->continent_count = continent_count;
    for (row = 0U; row < WORLDGEN_GLOBE_ROWS; ++row) {
        for (column = 0U; column < globe->row_width[row]; ++column) {
            x = worldgen_globe_x(column);
            y = worldgen_globe_y(row);
            elevation = worldgen_elevation_field(globe->seed, x, y, 4800000U) -
                        globe->sea_level;
            value = worldgen_clamp(elevation / 30, 0, 255);
            surface = elevation >= 0 ? WORLDGEN_SURFACE_LAND :
                                       WORLDGEN_SURFACE_OCEAN;
            globe->cells[worldgen_index(globe, row, column)] =
                (WorldGenCell)(surface | (unsigned int)value);
        }
    }
    return 1;
}

int WorldGenGlobeGenerateRelief(WorldGenGlobe *globe)
{
    unsigned int row;
    unsigned int column;
    unsigned int cell_size;
    long x;
    long y;
    int elevation;
    int height;
    WorldGenCell surface;

    if (globe == 0 || globe->cells == 0 || globe->continent_count == 0U)
        return 0;
    for (row = 0U; row < WORLDGEN_GLOBE_ROWS; ++row) {
        cell_size = (unsigned int)(WORLDGEN_WORLD_WIDTH_HALF_METERS /
                                   WORLDGEN_GLOBE_EQUATOR_WIDTH);
        for (column = 0U; column < globe->row_width[row]; ++column) {
            x = worldgen_globe_x(column);
            y = worldgen_globe_y(row);
            elevation = worldgen_elevation_field(globe->seed, x, y, cell_size) -
                        globe->sea_level;
            height = worldgen_clamp(elevation / 30, 0, 255);
            if (elevation < 0)
                surface = WORLDGEN_SURFACE_OCEAN;
            else if (elevation >= 3000)
                surface = WORLDGEN_SURFACE_MOUNTAIN;
            else if (elevation >= 1200)
                surface = WORLDGEN_SURFACE_HIGHLAND;
            else
                surface = WORLDGEN_SURFACE_LAND;
            globe->cells[worldgen_index(globe, row, column)] =
                (WorldGenCell)(surface | (unsigned int)height);
        }
    }
    return 1;
}

unsigned int WorldGenGlobeRowWidth(const WorldGenGlobe *globe,
                                   unsigned int row)
{
    if (globe == 0 || row >= WORLDGEN_GLOBE_ROWS) return 0U;
    return globe->row_width[row];
}

int WorldGenGlobeGetCell(const WorldGenGlobe *globe, unsigned int row,
                         unsigned int column, WorldGenCell *cell)
{
    if (globe == 0 || cell == 0 || globe->cells == 0 ||
        row >= WORLDGEN_GLOBE_ROWS || globe->row_width[row] == 0U)
        return 0;
    *cell = globe->cells[worldgen_index(globe, row, column)];
    return 1;
}

int WorldGenMapGetCell(const WorldGenMap *map, unsigned int x,
                       unsigned int y, WorldGenElevation *elevation)
{
    if (map == 0 || elevation == 0 || x >= WORLDGEN_MAP_WIDTH ||
        y >= WORLDGEN_MAP_HEIGHT)
        return 0;
    *elevation = map->cells[y * WORLDGEN_MAP_WIDTH + x];
    return 1;
}
