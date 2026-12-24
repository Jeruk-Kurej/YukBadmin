"""Menggambar ikon app Android dan gambar notifikasi menurut lama iuran belum dibayar.

Logo YukBadmin selalu ada, ditemani nota "Rp" yang makin lama makin gawat:
kuning (mohon), tersulut (curiga), terbakar (marah), hampir habis (retak), lalu
membeku di balok es (beku). Nama tahapnya sama dengan Mood.kt.

Kanvas 432x432 (108 dp x 4). Peluncur memotong tepinya, jadi yang penting ada
di lingkaran berjari-jari 144 di tengah. Jalankan saat gambarnya berubah:

    python3 tool/mood_icons.py /folder/tujuan

Keluaran per tahap: ikon_*.svg (gambar depan ikon adaptif), lama_*.svg (ikon
Android 7 ke bawah), dan notif_*.svg (gambar kanan notifikasi). SVG-nya diubah
ke PNG lewat peramban, lalu ditaruh di android/app/src/main/res.
"""
import sys

NIGHT, WHITE, INK_RED = '#13283F', '#FFFFFF', '#C9201F'
YELLOW, ORANGE, BLACK = '#FFC928', '#F57C1F', '#1A0E12'
# Tiga lapis api dari luar ke inti.
HOT = ('#FF7A1A', '#FFB62E', '#FFE98F')
DEEP = ('#E3321C', '#FF7A1A', '#FFB62E')
SPARK = ('#C9261C', '#FFC93A', '#FFF0AE')
# Bulu kok: sudut, panjang, warna. Sama dengan ic_launcher_foreground.xml.
FEATHERS = ((-62, 132, WHITE), (-47, 136, '#7FA6DD'), (-32, 134, '#A9C8EF'),
            (-17, 130, '#C6DC6E'), (-3, 124, '#D5E88A'))
# Tulisan "Rp" dari Plus Jakarta Sans ExtraBold, sudah jadi bentuk supaya
# hasilnya tidak bergantung pada huruf yang terpasang.
RP = ('M-36.9 0L-36.9 -49.2L-18.1 -49.2Q-13 -49.2 -9 -47.4Q-5.1 -45.6 -2.9 -42.1Q-0.6 -38.6 -0.6 -33.5'
      'Q-0.6 -28.4 -2.9 -24.9Q-5.2 -21.4 -9.1 -19.6L2.1 0L-9.4 0L-21.6 -21.7L-15 -17.8L-26.6 -17.8'
      'L-26.6 0ZM-26.6 -26.7L-18 -26.7Q-15.8 -26.7 -14.2 -27.6Q-12.6 -28.4 -11.8 -30'
      'Q-10.9 -31.5 -10.9 -33.5Q-10.9 -35.5 -11.8 -37Q-12.6 -38.5 -14.2 -39.4Q-15.8 -40.3 -18 -40.3'
      'L-26.6 -40.3ZM3.4 13.2L3.4 -36L12.7 -36L12.7 -29.2L11.8 -31.2Q13.6 -33.9 16.7 -35.3'
      'Q19.7 -36.8 23.7 -36.8Q28.8 -36.8 33 -34.3Q37.2 -31.8 39.6 -27.6Q42 -23.3 42 -18'
      'Q42 -12.8 39.6 -8.5Q37.2 -4.2 33.1 -1.7Q28.9 0.8 23.6 0.8Q19.9 0.8 16.8 -0.6Q13.7 -1.9 11.7 -4.6'
      'L13.3 -6.6L13.3 13.2ZM22.4 -8.1Q25.2 -8.1 27.3 -9.4Q29.4 -10.6 30.6 -12.9Q31.8 -15.1 31.8 -18'
      'Q31.8 -20.9 30.6 -23.1Q29.4 -25.3 27.3 -26.6Q25.2 -27.9 22.4 -27.9Q19.8 -27.9 17.7 -26.7'
      'Q15.6 -25.4 14.5 -23.2Q13.3 -20.9 13.3 -18Q13.3 -15.1 14.5 -12.9Q15.6 -10.6 17.7 -9.4'
      'Q19.8 -8.1 22.4 -8.1Z')


def fill(color):
    return f'<rect width="432" height="432" fill="{color}"/>'


def feathers():
    return ''.join(
        f'<g transform="rotate({deg})"><path d="M26 -6 L{n} -12 Q{n + 11} 0 {n} 12 L26 6Z" '
        f'fill="{color}" stroke="{NIGHT}" stroke-width="3"/></g>' for deg, n, color in FEATHERS)


def logo(cx, cy, s):
    """Logo dengan garis tepi, supaya terbaca di latar selain biru malam."""
    return f'''<g transform="translate({cx} {cy}) scale({s}) translate(-50.9 31.8)">{feathers()}
  <g transform="rotate(-32)" stroke="{NIGHT}"><path d="M-4 -24 A24 24 0 0 0 -4 24 L24 20 L24 -20Z" fill="{WHITE}" stroke-width="7" stroke-linejoin="round"/>
  <path d="M6 -23 V23 M16 -21.5 V21.5" stroke-width="4"/></g></g>'''


def receipt(x, y, s, ink, burnt=0):
    """Nota "Rp". [burnt] 1: tepi bawahnya hangus. 2: sudutnya sudah habis."""
    marks = f'<path transform="translate(0 14)" d="{RP}" fill="{ink}"/><path d="M-38 -54 H4" stroke="{ink}" stroke-width="9" stroke-linecap="round" opacity=".35"/>'
    if burnt:
        edge = ('M-62 -84 H62 V34 Q54 58 42 46 Q30 34 20 54 Q8 74 -8 56 Q-20 42 -34 60 Q-48 76 -62 56Z' if burnt == 1 else
                'M-62 -84 H30 Q38 -70 48 -66 Q50 -52 62 -48 V26 Q52 46 40 34 Q28 24 18 42 Q6 58 -8 42 Q-22 30 -36 48 Q-50 60 -62 40Z')
        paper = ''.join(f'<path d="{edge}" fill="{WHITE}" stroke="{c}" stroke-width="{w}" stroke-linejoin="round"/>'
                        for c, w in (('#FF8A1F', 22), ('#3A1712', 13), (WHITE, 1)))
    else:
        edge = 'M-62 -84 H62 V84 L46 70 L31 84 L15.5 70 L0 84 L-15.5 70 L-31 84 L-46 70 L-62 84Z'
        paper = f'<path d="{edge}" fill="{WHITE}" stroke="{NIGHT}" stroke-width="7" stroke-linejoin="round"/>'
        marks += f'<path d="M-38 42 H38" stroke="{ink}" stroke-width="9" stroke-linecap="round"/>'
    return f'<g transform="translate({x} {y}) rotate(8) scale({s})">{paper}{marks}</g>'


def flame(x, base, h, w, lean, small):
    """Satu lidah api: perutnya gemuk, ujungnya meliuk ke satu sisi."""
    p = x + lean
    points = [
        (x - w, base),
        (x - w * 1.5, base - h * .36), (x - w * .55, base - h * .5), (x - w * .35 + lean * .3, base - h * .68),
        (x - w * .2 + lean * .6, base - h * .82), (p - w * .05, base - h * .9), (p, base - h),
        (p + w * .55, base - h * .86), (x + w * .5 + lean, base - h * .66), (x + w * .7, base - h * .52),
        (x + w * 1.15, base - h * .34), (x + w * 1.3, base - h * .2), (x + w, base),
    ]
    t = [f'{a:.0f} {b:.0f}' for a, b in points]
    d = f'M{t[0]} ' + ' '.join(f'C{t[i]} {t[i + 1]} {t[i + 2]}' for i in range(1, 13, 3))
    # Api kecil dasarnya bulat; api besar disambung sampai tepi bawah kanvas.
    if small:
        return d + f' C{x + w * .8:.0f} {base + w * .7:.0f} {x - w * .8:.0f} {base + w * .7:.0f} {t[0]}Z '
    return d + 'Z '


def fire(flames, base, colors, small=False):
    out = ''
    for tall, wide, color in zip((1, .68, .38), (1, .78, .5), colors):
        d = ''.join(flame(x, base, h * tall, w * wide, lean * tall, small) for x, h, w, lean in flames)
        out += f'<path d="{d}" fill="{color}"/>'
    if not small:
        out += f'<rect y="{base - 1}" width="432" height="{433 - base}" fill="{colors[0]}"/>'
    return out


def normal():
    """Logo asli di latar biru malam, sama dengan ikon app biasa."""
    return fill(NIGHT) + f'''<g transform="translate(144.7 284.6) scale(1.32)">{feathers()}
  <path transform="rotate(-32)" fill="{WHITE}" d="M-4 -24 A24 24 0 0 0 -4 24 L4 23.3 L4 -23.3Z M8 -22.7 L14 -21.7 L14 21.7 L8 22.7Z M18 -21 L24 -20 L24 20 L18 21Z"/></g>'''


def mohon():
    return fill(YELLOW) + logo(190, 194, 1.06) + receipt(274, 260, .76, NIGHT)


def curiga():
    return (fill(ORANGE) + logo(184, 192, 1.06) + receipt(268, 246, .88, NIGHT)
            + fire([(308, 74, 19, -7), (278, 50, 16, 5)], 338, SPARK, small=True))


def marah():
    return (fill(INK_RED) + fire([(96, 170, 44, 14), (176, 120, 40, -10), (252, 190, 50, 10), (338, 214, 46, -14)], 392, HOT)
            + logo(180, 182, 1.06) + receipt(266, 242, .94, INK_RED, burnt=1)
            + fire([(140, 78, 34, 10), (212, 100, 36, -10), (284, 86, 34, 10), (346, 112, 32, -8)], 392, HOT))


def retak():
    embers = ''.join(f'<path d="M{x} {y - r * 1.5} L{x + r} {y} L{x} {y + r * 1.5} L{x - r} {y}Z" fill="{HOT[1]}"/>'
                     for x, y, r in ((110, 122, 6), (330, 112, 7)))
    return (fill(BLACK) + fire([(84, 236, 46, 14), (164, 300, 52, -12), (256, 322, 56, 14), (346, 290, 50, -14)], 396, DEEP)
            + logo(174, 186, 1.06) + receipt(268, 238, .94, INK_RED, burnt=2)
            + fire([(108, 100, 36, 10), (184, 128, 38, -10), (266, 108, 38, 12), (342, 140, 34, -10)], 396, HOT) + embers)


def beku():
    front = 'M104 150 H282 V326 H104Z'
    top = 'M104 150 L140 112 H318 L282 150Z'
    side = 'M282 150 L318 112 V288 L282 326Z'
    return fill('#0F3F66') + f'''
  <path d="M0 330 H72 Q120 306 216 316 Q318 304 360 330 H432 V432 H0Z" fill="#E9F8FF"/>
  <g transform="translate(5 2)"><path d="{front}" fill="#DDF4FF"/>
  {logo(170, 232, .74)}{receipt(228, 262, .66, INK_RED)}
  <path d="{front}" fill="#7CC8EE" opacity=".42"/><path d="{top}" fill="#F4FCFF"/><path d="{side}" fill="#5FB3DD"/>
  <path d="M296 296 L304 286 V200 L296 210Z" fill="{WHITE}" opacity=".45"/>
  <path d="M118 206 L160 164 H186 L118 232Z M118 252 L206 164 H216 L118 262Z" fill="{WHITE}" opacity=".6"/>
  <path d="M282 176 L262 184 L256 198 M104 300 L122 292 L130 306" fill="none" stroke="{WHITE}" stroke-width="5" stroke-linejoin="round" stroke-linecap="round"/>
  <path d="{front} {top} {side}" fill="none" stroke="{WHITE}" stroke-width="7" stroke-linejoin="round"/></g>
  <path d="M0 340 H72 Q96 320 130 332 Q160 322 196 336 Q240 324 280 336 Q320 322 360 342 H432 V432 H0Z" fill="{WHITE}"/>'''


ALL = dict(normal=normal, mohon=mohon, curiga=curiga, marah=marah, retak=retak, beku=beku)


def rounded(art, inset, radius):
    """Bagian tengah [art] dalam kotak bersudut bulat."""
    size = 288 - inset * 2
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="72 72 288 288"><defs><clipPath id="k">'
            f'<rect x="{72 + inset}" y="{72 + inset}" width="{size}" height="{size}" rx="{radius}"/></clipPath></defs>'
            f'<g clip-path="url(#k)">{art}</g></svg>')


if __name__ == '__main__':
    out = sys.argv[1]
    for name, draw in ALL.items():
        art = draw()
        with open(f'{out}/ikon_{name}.svg', 'w') as f:
            f.write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 432 432">{art}</svg>')
        with open(f'{out}/lama_{name}.svg', 'w') as f:
            f.write(rounded(art, 6, 58))
        with open(f'{out}/notif_{name}.svg', 'w') as f:
            f.write(rounded(art, 0, 66))
