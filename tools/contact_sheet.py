#!/usr/bin/env python3
"""Junta capturas numa folha para comparar telas lado a lado.

Uso: tools/contact_sheet.py <saida.jpg> <colunas> <largura> <png> [<png>...]
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw


def main() -> int:
    if len(sys.argv) < 5:
        print(__doc__, file=sys.stderr)
        return 2
    out, cols, width = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    cells = []
    for path in map(Path, sys.argv[4:]):
        image = Image.open(path).convert("RGB")
        image = image.resize((width, round(image.height * width / image.width)), Image.LANCZOS)
        cell = Image.new("RGB", (width, image.height + 18), "white")
        cell.paste(image, (0, 18))
        ImageDraw.Draw(cell).text((4, 3), path.stem, fill="black")
        cells.append(cell)
    height = max(c.height for c in cells)
    rows = -(-len(cells) // cols)
    sheet = Image.new("RGB", (cols * (width + 6), rows * (height + 6)), "gray")
    for i, cell in enumerate(cells):
        sheet.paste(cell, (i % cols * (width + 6), i // cols * (height + 6)))
    sheet.save(out, quality=88)
    return 0


if __name__ == "__main__":
    sys.exit(main())
