"""Membuang latar putih gambar pose maskot dan mengecilkannya untuk app.

Dev-only (butuh pillow dan numpy). Pemakaian:
  python tool/cut_mascot.py assets/mascot sapa=sapa.png tunjuk=tunjuk.png ...

Semua gambar sumber harus seukuran, supaya besar karakternya tetap sama.
"""
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = (528, 660)


def background(rgb):
    """Putih polos yang tersambung ke tepi gambar. Bagian putih di dalam garis
    luar (baju, wajah, senar) tidak ikut."""
    cand = rgb.min(axis=-1) >= 236
    h, w = cand.shape
    seen = np.zeros_like(cand)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if cand[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if cand[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
            if 0 <= ny < h and 0 <= nx < w and cand[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    return seen


def main(out, pairs):
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    for pair in pairs:
        name, src = pair.split('=', 1)
        a = np.array(Image.open(src).convert('RGB'))
        alpha = np.where(background(a), 0, 255).astype(np.uint8)
        img = Image.fromarray(np.dstack([a, alpha]), 'RGBA')
        # Pengecilan memakai alfa pra-kali, supaya tepinya halus tanpa halo.
        img = img.convert('RGBa').resize(SIZE, Image.LANCZOS).convert('RGBA')
        img.save(out / f'{name}.webp', quality=92, method=6)
        print(name, a.shape[1], a.shape[0], '->', SIZE)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2:])
