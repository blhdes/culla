#!/usr/bin/env python3
"""Gets the photos of the store screenshots ready, on the Mac.

From a folder with the chosen ones (`fotos/`) and the pairs that look alike
(`duplicados/`), makes `iphone/`, which `device-test.sh shots` copies to «Culla pruebas»:

- the photos, a size that fits an iPhone's screen, as `04.jpg`;
- `pareja-1.jpg` and three more of the same place, for the duplicates;
- `mala-01.jpg`…: blurred, dark or crooked versions, for the trash. Nobody
  throws away the good ones.

The photos never go into this repo: it's public.

Usage: photos.py [folder]     (~/Pictures/Culla capturas)
"""

import re
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageEnhance, ImageFilter, ImageOps

LONGEST = 2000

# What the trash shows, the newest first: the photo it comes from, and what went wrong.
BAD = [
    ("29", "moved"), ("23", "dark"), ("16", "crooked"), ("20", "blurred"), ("26", "close"), ("41", "moved"),
    ("18", "blurred"), ("22", "crooked"), ("09", "moved"), ("27", "blurred"), ("08", "dark"), ("32", "crooked"),
    ("24", "moved"), ("11", "blurred"), ("17", "close"), ("03", "moved"), ("40", "crooked"), ("30", "blurred"),
    ("10", "moved"), ("25", "dark"), ("02", "crooked"), ("19", "blurred"), ("42", "moved"), ("15", "close"),
]


def load(file):
    photo = ImageOps.exif_transpose(Image.open(file)).convert("RGB")
    photo.thumbnail((LONGEST, LONGEST), Image.LANCZOS)
    return photo


def save(photo, file):
    # Without the EXIF: where and when they were taken is nobody's business.
    photo.save(file, quality=88)


def moved(photo, steps=26):
    """The hand moved: the same photo over itself, a little further each time."""
    width, height = photo.size
    result = photo.copy()
    for step in range(1, steps):
        shift = Image.new("RGB", photo.size)
        shift.paste(photo, (step * width // 300, step * height // 520))
        result = Image.blend(result, shift, 1 / (step + 1))
    left, top = steps * width // 300, steps * height // 520
    return result.crop((left, top, width, height))


def crooked(photo):
    width, height = photo.size
    turned = photo.rotate(13, Image.BICUBIC)
    return turned.crop((width * 17 // 100, height * 17 // 100, width * 83 // 100, height * 83 // 100))


def close(photo):
    width, height = photo.size
    piece = photo.crop((width * 38 // 100, height * 40 // 100, width * 74 // 100, height * 67 // 100))
    return piece.resize((width, height * 27 * width // (36 * width)), Image.BICUBIC).filter(ImageFilter.GaussianBlur(width / 130))


GONE_WRONG = {
    "moved": moved,
    "crooked": crooked,
    "close": close,
    "blurred": lambda photo: photo.filter(ImageFilter.GaussianBlur(photo.width / 70)),
    "dark": lambda photo: ImageEnhance.Brightness(photo).enhance(0.24),
}


def lying(photo, down, zoom=1.0, turn=0.0):
    """A piece lying on its side, so two of them fill the screen one over the other."""
    if turn:
        photo = photo.rotate(turn, Image.BICUBIC)
    width = int(photo.width / zoom) if zoom > 1 else photo.width
    height = width * 3 // 4
    left, top = (photo.width - width) // 2, int(photo.height * down)
    return photo.crop((left, top, left + width, top + height))


def main(folder):
    source, target = folder / "fotos", folder / "iphone"
    files = {re.match(r"\d+", f.name).group(): f for f in sorted(source.glob("*.jpg"))}
    if not files:
        sys.exit(f"photos.py: there are no photos in {source}")
    missing = sorted({name for name, _ in BAD} - files.keys())
    if missing:
        sys.exit(f"photos.py: the trash needs {', '.join(missing)}, and they aren't in {source}")
    shutil.rmtree(target, ignore_errors=True)
    target.mkdir()

    for name, file in files.items():
        save(load(file), target / f"{name}.jpg")
    for place, (name, trouble) in enumerate(BAD, 1):
        save(GONE_WRONG[trouble](load(files[name])), target / f"mala-{place:02d}.jpg")

    one, other = (load(folder / "duplicados" / f"{name}-color.jpg") for name in ("05", "06"))
    save(lying(one, 0.10), target / "pareja-1.jpg")
    save(lying(other, 0.06), target / "pareja-2.jpg")
    save(lying(one, 0.13, zoom=1.12, turn=1.5), target / "pareja-3.jpg")
    save(lying(other, 0.08, zoom=1.12, turn=-1.5), target / "pareja-4.jpg")

    made = sorted(target.glob("*.jpg"))
    print(f"{len(made)} photos in {target}, {sum(f.stat().st_size for f in made) / 1e6:.0f} MB")


if __name__ == "__main__":
    main(Path(sys.argv[1]).expanduser() if len(sys.argv) > 1 else Path.home() / "Pictures/Culla capturas")
