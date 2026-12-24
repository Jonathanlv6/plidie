"""Lay sprites out on the board colour to check them. Usage: contact_sheet.py out.png scale file..."""
import sys
from PIL import Image
out, scale, files = sys.argv[1], float(sys.argv[2]), sys.argv[3:]
ims = [Image.open(f).convert('RGBA') for f in files]
ims = [i.resize((max(1, int(i.width * scale)), max(1, int(i.height * scale))), Image.LANCZOS) for i in ims]
W = 1600; x = y = row = 0; pos = []
for i in ims:
    if x + i.width > W: x, y, row = 0, y + row, 0
    pos.append((x, y)); x += i.width; row = max(row, i.height)
s = Image.new('RGBA', (W, y + row), (20, 24, 29, 255))
for i, p in zip(ims, pos): s.alpha_composite(i, p)
s.convert('RGB').save(out)
