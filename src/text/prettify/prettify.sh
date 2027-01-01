#!/usr/bin/env bash
set -euo pipefail

# run from the project root, wherever the script is called from
cd "$(dirname "$0")/../../.."

pretty=src/text/prettify
in="$pretty/in"
out="$pretty/out"
mkdir -p "$out"

# font for text in ram: 2bpp glyphs $80-$FF + width table
python3 tools/prettify.py -x "$out/menu_font_2bpp" -f "$pretty/menu-font.png"

# main menu: tileset without repeated tiles + ca65 tilemap
python3 tools/prettify.py "$in/menu_main_2bpp.txt" -s 2bpp -m -f "$pretty/menu-font.png" -o "$out/menu_main_2bpp"

# LV/HP/MP: 4bpp, 2 tiles per name
python3 tools/prettify.py "$in/menu_main_4bpp.txt" -s 4bpp -k -w 2 -f "$pretty/menu-font.png" -o "$out/menu_main_4bpp"

# Wounded: 4bpp, 6 tiles per name
python3 tools/prettify.py "$in/menu_main_wounded_4bpp.txt" -s 4bpp -k -w 6 -f "$pretty/menu-font.png" -o "$out/menu_main_wounded_4bpp"

# long lists: fixed number of tiles per name, no tilemap
#python3 tools/prettify.py "$in/monsters.txt" -s 2bpp -k -w 10 -o "$out/monsters"
#python3 tools/prettify.py "$in/items.txt"    -s 2bpp -k -w 12 -t a -o "$out/items"