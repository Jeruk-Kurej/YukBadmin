"""Memotong lembar 12 bingkai gerakan smash menjadi PNG transparan.

Dev-only (butuh pillow dan numpy). Pemakaian:
  python tool/split_frames.py docs/superpowers/specs/assets/pemain-gerakan-smash.webp assets/splash/smash
"""
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

XS = [(14, 313), (323, 622), (632, 929), (938, 1240)]
YS = [22, 430, 845]
W, H = 288, 336  # ukuran tiap bingkai hasil potong
PAD_X, PAD_Y = 7, 6


def cut(a, col, row):
    x0 = XS[col][0] + PAD_X
    y0 = YS[row] + PAD_Y
    return a[y0:y0 + H, x0:x0 + W].copy()


def background(rgb):
    """Putih, abu terang, dan bayangan lavender yang tersambung ke tepi."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    cand = (np.minimum(r, g) >= 180) & (b >= 222)
    h, w = cand.shape
    seen = np.zeros_like(cand)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if cand[y, x]:
                seen[y, x] = True; q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if cand[y, x] and not seen[y, x]:
                seen[y, x] = True; q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and cand[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True; q.append((ny, nx))
    return seen


def drop_specks(alpha, min_area=1500):
    """Buang gumpalan kecil sisa bayangan yang terpisah dari karakter."""
    h, w = alpha.shape
    seen = np.zeros_like(alpha, dtype=bool)
    out = alpha.copy()
    for sy in range(h):
        for sx in range(w):
            if alpha[sy, sx] == 0 or seen[sy, sx]:
                continue
            comp = [(sy, sx)]
            seen[sy, sx] = True
            k = 0
            while k < len(comp):
                y, x = comp[k]; k += 1
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and alpha[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        comp.append((ny, nx))
            if len(comp) < min_area:
                for y, x in comp:
                    out[y, x] = 0
    return out


def main(src, out):
    out = Path(out); out.mkdir(parents=True, exist_ok=True)
    a = np.array(Image.open(src).convert('RGB'))
    for i in range(12):
        f = cut(a, i % 4, i // 4)
        if i == 6:  # bingkai 7: hapus kok di kanan atas
            f[:36, 212:] = 255
        r, g, b = (f[..., k].astype(int) for k in range(3))
        yellow = (r > 200) & (g > 140) & (b < 130)  # kilatan kuning
        f[yellow] = 255
        bg = background(f)
        alpha = np.where(bg, 0, 255).astype(np.uint8)
        alpha = drop_specks(alpha)
        img = np.dstack([f.astype(np.uint8), alpha])
        Image.fromarray(img, 'RGBA').save(out / f'f{i + 1:02d}.png', optimize=True)
    print('selesai', W, H)


if __name__ == '__main__':
    main(*sys.argv[1:3])
