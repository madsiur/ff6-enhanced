#!/usr/bin/env python3
"""Pre-render a list of names with the variable-width menu font.

Python version of the C# prettifier. Always writes <output>.png, and optionally
a 2bpp/4bpp SNES tileset (<output>.bin) and a ca65 tilemap (<output>_map.asm).

    python3 tools/prettify.py text/main_menu_2bpp.txt -s 2bpp -m
"""

import argparse
import os
import struct
import sys
import zlib

TERMINATOR = 0xFE

# glyph order in text/menu-font.png (128x48, starts with a space)
FONT_LAYOUT = (" ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
               "-!?%/\"'().,:&#+~=ÀÈÉÌÒÙàèéìòùōū")

# glyph order in the C# program's 128x128 menu_font.png, where the first
# glyph is tile $80 ('\0' = no matching character, use $XX instead)
OLD_LAYOUT = ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
              "!?/:\"'-.,\0;#+()%~\0\0\0=").ljust(127, '\0') + ' '


def build_table(*groups):
    """Build a {character: width} table. 1 pixel is added between letters."""
    return {char: width for width, chars in groups for char in chars}


# spacing from fontData ('&' and accented letters weren't in the C# tables)
TABLE_A = build_table(
    (2, " il!:'."),
    (3, "j(),;ì"),
    (4, "It1/\"Ì"),
    (5, "ABCDEFGHJKLNOPQRSUVXZabcdefghknopqrsuvxyz023456789?-%~=&"
        "ÀÈÉÒÙàèéòùōū"),
    (6, "MTWYmw#+"))

# spacing from fontDatab. Symbols that were set to 2 there (and got cut off)
# use the table A spacing.
TABLE_B = {**TABLE_A, 'T': 5, '1': 5}

TABLES = {'a': TABLE_A, 'b': TABLE_B}


# ------------------------------------------------------------------------------
# PNG files
# ------------------------------------------------------------------------------

def read_png(path):
    """Return a PNG image as rows of (r, g, b) tuples."""
    with open(path, 'rb') as f:
        data = f.read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError(f'{path} is not a PNG file')
    pos, idat, plte = 8, b'', b''
    while pos < len(data):
        size, kind = struct.unpack_from('>I4s', data, pos)
        chunk = data[pos + 8:pos + 8 + size]
        pos += size + 12
        if kind == b'IHDR':
            width, height, depth, color, _, _, interlace = struct.unpack(
                '>IIBBBBB', chunk)
        elif kind == b'PLTE':
            plte = chunk
        elif kind == b'IDAT':
            idat += chunk
    if depth > 8 or interlace:
        raise ValueError(f'{path}: 16-bit and interlaced PNGs not supported')

    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[color]
    stride = (width * channels * depth + 7) // 8
    bpp = max(1, channels * depth // 8)
    raw = zlib.decompress(idat)
    prev, rows = bytearray(stride), []
    for y in range(height):
        start = y * (stride + 1)
        filt = raw[start]
        line = bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if filt == 1:
                line[i] = (line[i] + a) & 0xFF
            elif filt == 2:
                line[i] = (line[i] + b) & 0xFF
            elif filt == 3:
                line[i] = (line[i] + (a + b) // 2) & 0xFF
            elif filt == 4:
                p = a + b - c
                line[i] = (line[i] + min((a, b, c),
                                         key=lambda v: abs(p - v))) & 0xFF
        prev = line

        mask = (1 << depth) - 1
        values = [(line[i * depth // 8] >> (8 - depth - i * depth % 8)) & mask
                  for i in range(width * channels)]
        if color == 3:
            rows.append([tuple(plte[v * 3:v * 3 + 3]) for v in values])
        elif color in (2, 6):
            rows.append([tuple(values[x * channels:x * channels + 3])
                         for x in range(width)])
        else:
            rows.append([(values[x * channels] * 255 // mask,) * 3
                         for x in range(width)])
    return rows


def write_png(path, rows, palette):
    """Write rows of color indexes (0-3) as a 4-color PNG."""
    def chunk(kind, data):
        return (struct.pack('>I', len(data)) + kind + data
                + struct.pack('>I', zlib.crc32(kind + data)))

    raw = bytearray()
    for row in rows:
        raw.append(0)
        for x in range(0, len(row), 4):
            p0, p1, p2, p3 = row[x:x + 4]
            raw.append(p0 << 6 | p1 << 4 | p2 << 2 | p3)
    header = struct.pack('>IIBBBBB', len(rows[0]), len(rows), 2, 3, 0, 0, 0)
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', header)
                + chunk(b'PLTE', bytes(v for color in palette for v in color))
                + chunk(b'IDAT', zlib.compress(bytes(raw), 9))
                + chunk(b'IEND', b''))


# ------------------------------------------------------------------------------
# font
# ------------------------------------------------------------------------------

def build_palette(rows, light_first=False):
    """Color 0 is the background (most used), then darkest to lightest.

    This is the color order of the game's own menu font.
    """
    pixels = [color for row in rows for color in row]
    colors = set(pixels)
    if len(colors) > 4:
        raise ValueError(f'the font has {len(colors)} colors, the limit is 4')
    background = max(colors, key=pixels.count)
    return [background] + sorted(colors - {background}, key=sum,
                                 reverse=light_first)


class Font:
    def __init__(self, path, table, light_first=False):
        rows = read_png(path)
        if len(rows[0]) != 128 or len(rows) % 8:
            raise ValueError(f'{path} must be 128 pixels wide, and a multiple '
                             'of 8 pixels high')
        self.palette = build_palette(rows, light_first)
        self.pixels = [[self.palette.index(c) for c in row] for row in rows]
        self.table = table
        old = len(rows) == 128
        self.layout = OLD_LAYOUT if old else FONT_LAYOUT
        self.first = 128 if old else 0

    def tile(self, index):
        """Return the 8x8 pixels of a glyph (0 = first glyph)."""
        index += self.first
        x, y = index % 16 * 8, index // 16 * 8
        if y >= len(self.pixels):
            return None
        return [row[x:x + 8] for row in self.pixels[y:y + 8]]

    def glyphs(self, word):
        """Return a list of (pixels, width) for each character in a word."""
        result = []
        # a word can start with $XX to use a glyph by its tile id ($80-$FF)
        if word.startswith('$'):
            try:
                index = int(word[1:3], 16) - 0x80
            except ValueError:
                index = -1
            tile = self.tile(index) if index >= 0 else None
            if tile is None:
                raise ValueError(f'"{word}": glyph {word[:3]} is not in the '
                                 'font')
            result.append((tile, ink_width(tile)))
            word = word[3:]
        for char in word:
            index = self.layout.find(char)
            if index < 0 or char not in self.table:
                raise ValueError(f'"{word}": "{char}" is not in the font')
            result.append((self.tile(index), self.table[char]))
        return result


def ink_width(rows):
    """Return the width of an image without the empty columns at its right."""
    return max((x + 1 for row in rows for x, c in enumerate(row) if c),
               default=0)


# ------------------------------------------------------------------------------
# text
# ------------------------------------------------------------------------------

def read_words(path):
    with open(path, encoding='utf-8-sig') as f:
        return [line.strip() for line in f.read().splitlines()]


def render_word(font, word):
    """Draw a word, padded to a whole number of tiles."""
    glyphs = font.glyphs(word)
    size = sum(width + 1 for _, width in glyphs)
    rows = [[0] * ((size + 7) // 8 * 8) for _ in range(8)]
    x = 0
    for tile, width in glyphs:
        for row, tile_row in zip(rows, tile):
            row[x:x + width + 1] = tile_row[:width + 1]
        x += width + 1
    return rows


def pad_words(words, images, width):
    """Make all images the same width (in tiles)."""
    needed = [(ink_width(image) + 7) // 8 for image in images]
    if width is None:
        width = max([1] + [len(image[0]) // 8 for image in images])
    too_long = [f'"{word}" ({n})' for word, n in zip(words, needed)
                if n > width]
    if too_long:
        raise ValueError(f'wider than {width} tiles: ' + ', '.join(too_long))
    return [[(row + [0] * width * 8)[:width * 8] for row in image]
            for image in images]


def split_tiles(image):
    return [tuple(tuple(row[x:x + 8]) for row in image)
            for x in range(0, len(image[0]), 8)]


def encode_tile(tile, bpp):
    """Convert 8x8 color indexes to SNES format."""
    data = bytearray()
    for plane in range(0, bpp, 2):
        for row in tile:
            for bit in (plane, plane + 1):
                data.append(sum((c >> bit & 1) << (7 - x)
                                for x, c in enumerate(row)))
    return data


def export_font(path, font):
    """Write glyphs $80-$FF as 2bpp tiles, and the advance of each glyph."""
    gfx, widths = bytearray(), bytearray()
    for index, char in enumerate(OLD_LAYOUT):
        if not font.first:              # 128x48 font: other glyph order
            index = font.layout.find(char)
        tile = font.tile(index) if index >= 0 else None
        tile = tile or [[0] * 8] * 8
        width = font.table.get(char, ink_width(tile))
        gfx += encode_tile(tile, 2)
        widths.append(min(width + 1, 8) if width else 0)
    with open(path + '.bin', 'wb') as f:
        f.write(gfx)
    with open(path + '_width.bin', 'wb') as f:
        f.write(widths)
    print(f'{path}.bin, {path}_width.bin: {len(widths)} glyphs')

def write_tilemap(path, words, maps):
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        for word, tile_ids in zip(words, maps):
            values = ', '.join(f'${i:02X}' for i in tile_ids + [TERMINATOR])
            f.write(f'; {word}\n        .byte   {values}\n\n')


# ------------------------------------------------------------------------------

def parse_args():
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
    parser = argparse.ArgumentParser(
        description='Pre-render a list of names with the variable-width font.')
    parser.add_argument('names', nargs='?',
                        help='text file with one name per line')
    parser.add_argument('-x', '--export-font', metavar='PATH',
                        help='write the font as PATH.bin (2bpp, glyphs '
                             '$80-$FF) and PATH_width.bin')
    parser.add_argument('-o', '--output',
                        help='output path without extension '
                             '(default: same as the text file)')
    parser.add_argument('-f', '--font',
                        default=os.path.join(root, 'text', 'menu-font.png'),
                        help='font image (default: text/menu-font.png)')
    parser.add_argument('-t', '--table', choices=TABLES, default='b',
                        help='character spacing table (default: b)')
    parser.add_argument('-l', '--light-first', action='store_true',
                        help='swap colors 1 and 3 (color 1 = white)')
    parser.add_argument('-w', '--width', type=int, metavar='TILES',
                        help='tiles per name (default: fit the longest name)')
    parser.add_argument('-s', '--tileset', choices=('2bpp', '4bpp'),
                        help='write a .bin tileset without repeated tiles')
    parser.add_argument('-k', '--keep-duplicates', action='store_true',
                        help='keep every tile in the tileset, with the same '
                             'number of tiles for each name')
    parser.add_argument('-m', '--tilemap', action='store_true',
                        help='write a ca65 tilemap (needs --tileset)')
    parser.add_argument('-b', '--base-tile', type=lambda s: int(s, 0),
                        default=0, metavar='ID',
                        help='first tile id in the tilemap, e.g. 0x40')
    args = parser.parse_args()
    if not args.names and not args.export_font:
        parser.error('a names file or --export-font is required')
    if args.tilemap and (not args.tileset or args.keep_duplicates):
        parser.error('--tilemap needs --tileset, without --keep-duplicates')
    if args.width is not None and args.width < 1:
        parser.error('--width must be at least 1')
    if args.base_tile < 0:
        parser.error("--base-tile can't be negative")
    return args


def main():
    args = parse_args()

    font = Font(args.font, TABLES[args.table], args.light_first)
    if args.export_font:
        export_font(args.export_font, font)
    if not args.names:
        return

    output = args.output or os.path.splitext(args.names)[0]
    words = read_words(args.names)
    if not words:
        raise ValueError(f'{args.names} is empty')
    images = [render_word(font, word) for word in words]
    padded = pad_words(words, images, args.width)

    # build everything before writing, so that errors don't leave partial output
    tileset, maps = {}, []
    if args.tileset and not args.keep_duplicates:
        for image in images:
            maps.append([args.base_tile + tileset.setdefault(t, len(tileset))
                         for t in split_tiles(image)])
        if args.tilemap and args.base_tile + len(tileset) > TERMINATOR:
            raise ValueError(
                f'{len(tileset)} tiles from ${args.base_tile:02X} is too many '
                f'for a tilemap, ids must stay below ${TERMINATOR:02X}')

    write_png(output + '.png', [row for image in padded for row in image],
              font.palette)
    print(f'{output}.png: {len(words)} names, {len(padded[0][0]) // 8} tiles '
          'wide')
    if args.tileset:
        tiles = ([t for image in padded for t in split_tiles(image)]
                 if args.keep_duplicates else list(tileset))
        with open(output + '.bin', 'wb') as f:
            for tile in tiles:
                f.write(encode_tile(tile, int(args.tileset[0])))
        print(f'{output}.bin: {len(tiles)} tiles, {args.tileset}')
    if args.tilemap:
        write_tilemap(output + '_map.asm', words, maps)
        print(f'{output}_map.asm')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(f'error: {error}')
