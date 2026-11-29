"""Convert design/generated/*.png into app-sized WebP files.

Usage: python design/convert_assets.py   (from the repo root)
Heroes and empty states -> 640 px, section icons and tiles -> 384 px.
Submission art (devpost_*, video_*) stays out of the app bundle.
"""
import pathlib
from PIL import Image

SRC = pathlib.Path('design/generated')
DST = pathlib.Path('flutter_app/assets/images/3d')
DST.mkdir(parents=True, exist_ok=True)

for png in sorted(SRC.glob('*.png')):
    name = png.stem
    if name.startswith(('devpost_', 'video_')):
        continue
    size = 384 if name.startswith(('sec_', 'tile_')) else 640
    im = Image.open(png).convert('RGBA')
    bbox = im.getbbox()  # trim fully transparent margins
    if bbox:
        im = im.crop(bbox)
    im.thumbnail((size, size), Image.LANCZOS)
    out = DST / f'{name}.webp'
    im.save(out, 'WEBP', quality=84, method=6)
    print(f'{out}  {im.size}  {out.stat().st_size // 1024} KB')
