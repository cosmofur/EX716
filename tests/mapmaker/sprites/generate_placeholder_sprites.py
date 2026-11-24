#!/usr/bin/env python3
"""Convert selected CC0 Tiny Dungeon indexed PNG tiles into C arrays."""
import struct
import sys
import zlib


SPRITES = (
    ("FLOOR", 42),
    ("DOOR", 45),
    ("PERSON_A", 85),
    ("PERSON_B", 86),
)
SPRITE_COLORS = (
    (207, 130, 84), (192, 203, 220), (234, 165, 108),
    (82, 96, 124), (189, 108, 74), (139, 155, 180),
    (118, 59, 54), (63, 38, 49), (38, 43, 68),
    (225, 154, 101), (247, 194, 130),
)


def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else b if pb <= pc else c


def load_indexed_png(path):
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a PNG: " + path)
    offset = 8
    compressed = bytearray()
    palette = []
    alpha = []
    width = height = depth = color_type = interlace = None
    while offset < len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        chunk = data[offset + 8:offset + 8 + length]
        offset += length + 12
        if kind == b"IHDR":
            width, height, depth, color_type, _, _, interlace = struct.unpack(
                ">IIBBBBB", chunk)
        elif kind == b"PLTE":
            palette = [tuple(chunk[i:i + 3]) for i in range(0, len(chunk), 3)]
        elif kind == b"tRNS":
            alpha = list(chunk)
        elif kind == b"IDAT":
            compressed.extend(chunk)
        elif kind == b"IEND":
            break
    if color_type != 3 or depth not in (1, 2, 4, 8) or interlace != 0:
        raise ValueError("expected non-interlaced indexed PNG: " + path)
    row_bytes = (width * depth + 7) // 8
    raw = zlib.decompress(compressed)
    previous = bytearray(row_bytes)
    rows = []
    cursor = 0
    for _ in range(height):
        filter_type = raw[cursor]
        cursor += 1
        encoded = raw[cursor:cursor + row_bytes]
        cursor += row_bytes
        current = bytearray(row_bytes)
        for i, value in enumerate(encoded):
            left = current[i - 1] if i else 0
            up = previous[i]
            upper_left = previous[i - 1] if i else 0
            if filter_type == 1:
                value += left
            elif filter_type == 2:
                value += up
            elif filter_type == 3:
                value += (left + up) // 2
            elif filter_type == 4:
                value += paeth(left, up, upper_left)
            elif filter_type != 0:
                raise ValueError("unsupported PNG filter")
            current[i] = value & 255
        pixels = []
        mask = (1 << depth) - 1
        for x in range(width):
            bit = x * depth
            shift = 8 - depth - bit % 8
            index = (current[bit // 8] >> shift) & mask
            color = palette[index]
            opacity = alpha[index] if index < len(alpha) else 255
            pixels.append((color, opacity))
        rows.append(pixels)
        previous = current
    return width, height, rows


def main(output_path):
    output = ["/* Generated from sprites/Tiles; Tiny Dungeon assets are CC0. */",
              "#ifndef WORLDGEN_SPRITE_DATA_H", "#define WORLDGEN_SPRITE_DATA_H", "",
              "#define WORLDGEN_SPRITE_FLOOR 0U", "#define WORLDGEN_SPRITE_DOOR 1U",
              "#define WORLDGEN_SPRITE_PERSON_A 2U", "#define WORLDGEN_SPRITE_PERSON_B 3U",
              "#define WORLDGEN_SPRITE_COUNT 4U", ""]
    colors = []
    for red, green, blue in SPRITE_COLORS:
        colors.append(((red >> 3) << 10) | ((green >> 3) << 5) | (blue >> 3))
    output.append("static const unsigned short worldgen_sprite_palette[11] = {")
    output.append("    " + ", ".join("0x%04xU" % color for color in colors))
    output.extend(("};", "", "static const unsigned char worldgen_sprite_pixels[4][256] = {"))
    for name, tile_id in SPRITES:
        path = "sprites/Tiles/tile_%04d.png" % tile_id
        width, height, rows = load_indexed_png(path)
        if (width, height) != (16, 16):
            raise ValueError("expected 16x16 sprite: " + path)
        output.append("    { /* %s, source tile %04d */" % (name, tile_id))
        values = []
        for row in rows:
            for color, opacity in row:
                values.append(0 if opacity == 0 else 5 + SPRITE_COLORS.index(color))
        for start in range(0, len(values), 16):
            output.append("        " + ", ".join(str(value) for value in values[start:start + 16]) + ",")
        output.append("    },")
    output.extend(("};", "", "#endif"))
    with open(output_path, "w", encoding="ascii") as handle:
        handle.write("\n".join(output) + "\n")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "worldgen_sprite_data.h")
