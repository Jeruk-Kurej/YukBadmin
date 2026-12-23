"""Menggambar wajah maskot untuk ikon app Android yang berubah ekspresi.

Kanvas 432x432 (108 dp x 4). Peluncur memotong tepinya, jadi yang penting ada
di lingkaran berjari-jari 132 di tengah. Jalankan saat wajahnya berubah:

    python3 tool/mood_icons.py /folder/tujuan

Keluaran per ekspresi: ikon_*.svg (gambar depan ikon adaptif), lama_*.svg
(ikon Android 7 ke bawah), dan notif_*.svg (gambar kanan notifikasi). SVG-nya
diubah ke PNG lewat peramban, lalu ditaruh di android/app/src/main/res.
"""
import sys

NAVY, BLUE, BLUE_DARK = '#06184A', '#0A84FF', '#0567D6'
SKIN, SHADE, PINK, WHITE = '#FFF8F3', '#F3DDD6', '#FF9C97', '#FFFFFF'
LINE = f'stroke="{NAVY}" stroke-linecap="round" stroke-linejoin="round"'


def base(cheek=PINK, cheek_op=0.55, flush=''):
    return f'''
  <rect width="432" height="432" fill="{SKIN}"/>
  {flush}
  <!-- rambut samping -->
  <path d="M0 120 L92 120 C86 170 84 196 92 226 L74 214 L76 250 L54 232 L50 268 L0 250 Z" fill="{NAVY}"/>
  <path d="M432 120 L340 120 C346 170 348 196 340 226 L358 214 L356 250 L378 232 L382 268 L432 250 Z" fill="{NAVY}"/>
  <!-- ikat kepala -->
  <path d="M0 0 H432 V168 C330 126 102 126 0 168 Z" fill="{NAVY}"/>
  <path d="M0 116 C102 74 330 74 432 116 V180 C330 138 102 138 0 180 Z" fill="{BLUE}" {LINE} stroke-width="9"/>
  <path d="M0 158 C102 116 330 116 432 158" fill="none" stroke="{WHITE}" stroke-width="11"/>
  <!-- helai rambut di atas ikat kepala -->
  <path d="M0 0 H432 V150 L404 112 L392 134 L350 86 L338 116 L292 76 L276 112 L230 72 L206 114 L164 74 L148 114 L102 84 L88 120 L44 104 L32 136 L0 146 Z" fill="{NAVY}"/>
  <!-- pipi -->
  <ellipse cx="118" cy="292" rx="27" ry="16" fill="{cheek}" opacity="{cheek_op}"/>
  <ellipse cx="314" cy="292" rx="27" ry="16" fill="{cheek}" opacity="{cheek_op}"/>
  <path d="M211 272 q6 6 11 0" fill="none" {LINE} stroke-width="6"/>'''


def brow(d):
    return f'<path d="{d}" fill="none" {LINE} stroke-width="13"/>'


def white(cx, cy, rx, ry, extra=''):
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{WHITE}" {LINE} stroke-width="8" {extra}/>'


def mohon():
    def eye(cx):
        return f'''{white(cx, 230, 42, 46)}
  <ellipse cx="{cx}" cy="233" rx="33" ry="38" fill="{NAVY}"/>
  <path d="M{cx-29} 250 A33 38 0 0 0 {cx+29} 250 Q{cx} 236 {cx-29} 250Z" fill="{BLUE}"/>
  <circle cx="{cx-10}" cy="215" r="14" fill="{WHITE}"/><circle cx="{cx+14}" cy="236" r="7" fill="{WHITE}"/>
  <circle cx="{cx-12}" cy="248" r="5" fill="{WHITE}"/>'''
    tear = lambda x: f'<path d="M{x} 262 C{x+20} 288 {x+17} 308 {x} 308 C{x-17} 308 {x-20} 288 {x} 262Z" fill="#7CCBFF" {LINE} stroke-width="6"/><circle cx="{x-5}" cy="292" r="4" fill="{WHITE}"/>'
    return base() + eye(152) + eye(280) + \
        brow('M108 178 Q134 172 166 156') + brow('M324 178 Q298 172 266 156') + \
        tear(106) + tear(326) + \
        f'<path d="M190 322 Q203 304 216 314 Q229 304 242 322" fill="none" {LINE} stroke-width="10"/>'


def curiga():
    def eye(cx):
        l, r = cx - 44, cx + 44
        return f'''<path d="M{l} 226 H{r} C{r} 262 {cx+22} 270 {cx} 270 C{cx-22} 270 {l} 262 {l} 226Z" fill="{WHITE}"/>
  <path d="M{cx+2} 226 H{cx+38} C{cx+38} 252 {cx+32} 258 {cx+20} 258 C{cx+8} 258 {cx+2} 250 {cx+2} 226Z" fill="{NAVY}"/>
  <circle cx="{cx+14}" cy="236" r="5" fill="{WHITE}"/>
  <path d="M{l} 226 C{l} 262 {cx-22} 270 {cx} 270 C{cx+22} 270 {r} 262 {r} 226" fill="none" {LINE} stroke-width="8"/>
  <path d="M{l-6} 225 H{r+6}" {LINE} stroke-width="14"/>'''
    return base(cheek_op=0.35) + eye(150) + eye(282) + \
        brow('M104 196 L190 200') + brow('M328 178 Q286 166 246 188') + \
        f'<path d="M184 324 Q214 316 250 326" fill="none" {LINE} stroke-width="11"/>'


def marah():
    flush = '''<defs><linearGradient id="m" x1="0" y1="0" x2="0" y2="1"><stop offset="0.3" stop-color="#FF6B5E"/><stop offset="0.85" stop-color="#FFC3B8"/></linearGradient></defs>
  <rect width="432" height="432" fill="url(#m)"/>'''
    def eye(cx, s):
        # s = 1 mata kiri: kelopaknya turun ke arah hidung.
        o, i = cx - 44 * s, cx + 44 * s
        return f'''<path d="M{o} 204 L{i} 236 C{i} 266 {cx+20*s} 274 {cx} 274 C{cx-26*s} 274 {o} 252 {o} 204Z" fill="{WHITE}" {LINE} stroke-width="8"/>
  <circle cx="{cx+12*s}" cy="246" r="16" fill="{NAVY}"/><circle cx="{cx+7*s}" cy="241" r="5" fill="{WHITE}"/>'''
    return base('#E8402F', 0.45, flush) + eye(152, 1) + eye(280, -1) + \
        f'<path d="M98 182 L200 222" {LINE} stroke-width="20"/><path d="M334 182 L232 222" {LINE} stroke-width="20"/>' + \
        f'''<path d="M172 334 C172 300 196 298 216 298 C236 298 260 300 260 334 C260 342 172 342 172 334Z" fill="{WHITE}" {LINE} stroke-width="9"/>
  <path d="M176 319 H256 M196 301 V338 M216 299 V339 M236 301 V338" {LINE} stroke-width="6" fill="none"/>'''


def retak():
    crack = f'<path d="M226 150 L206 184 L232 206 L210 240 L226 262" fill="none" {LINE} stroke-width="7"/>'
    left = f'{white(146, 232, 42, 44)}<circle cx="150" cy="236" r="13" fill="{NAVY}"/><circle cx="145" cy="231" r="4" fill="{WHITE}"/>'
    right = f'''<path d="M242 232 H326 C326 262 306 270 284 270 C262 270 242 262 242 232Z" fill="{WHITE}" {LINE} stroke-width="8"/>
  <path d="M270 232 h28 c0 18 -6 22 -14 22 s-14 -4 -14 -22Z" fill="{NAVY}"/><path d="M236 231 H332" {LINE} stroke-width="14"/>'''
    bags = f'<path d="M112 288 Q146 304 180 288" fill="none" {LINE} stroke-width="5" opacity=".55"/><path d="M252 284 Q284 298 316 284" fill="none" {LINE} stroke-width="5" opacity=".55"/>'
    plaster = f'''<g transform="rotate(24 300 176)"><rect x="236" y="156" width="128" height="42" rx="21" fill="#FFC79E" {LINE} stroke-width="8"/>
  <rect x="280" y="156" width="40" height="42" fill="#FFAE7A"/><path d="M280 157 V197 M320 157 V197" {LINE} stroke-width="5"/>
  <circle cx="292" cy="169" r="3" fill="{NAVY}"/><circle cx="308" cy="169" r="3" fill="{NAVY}"/><circle cx="292" cy="185" r="3" fill="{NAVY}"/><circle cx="308" cy="185" r="3" fill="{NAVY}"/></g>'''
    mouth = f'<path d="M172 326 L190 314 L208 328 L226 314 L244 328 L262 316" fill="none" {LINE} stroke-width="10"/>'
    return base(cheek_op=0) + crack + left + right + bags + brow('M104 180 Q132 162 170 176') + plaster + mouth


def normal():
    eye = lambda cx: f'''{white(cx, 232, 38, 44)}<ellipse cx="{cx+(4 if cx < 216 else -4)}" cy="235" rx="24" ry="32" fill="{NAVY}"/>
  <circle cx="{cx-5}" cy="219" r="10" fill="{WHITE}"/><circle cx="{cx+9}" cy="246" r="5" fill="{WHITE}"/>'''
    return base() + eye(152) + eye(280) + brow('M112 176 Q146 156 182 172') + brow('M320 176 Q286 156 250 172') + \
        f'<path d="M172 298 H260 C258 338 238 348 216 348 C194 348 174 338 172 298Z" fill="{NAVY}" {LINE} stroke-width="8"/><path d="M190 334 Q216 312 242 334 Q230 344 216 344 Q202 344 190 334Z" fill="{PINK}"/>'


ALL = dict(normal=normal, mohon=mohon, curiga=curiga, marah=marah, retak=retak)

if __name__ == '__main__':
    out = sys.argv[1]
    for name, draw in ALL.items():
        art = draw()
        svg = lambda vb, body: f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}">{body}</svg>'
        open(f'{out}/ikon_{name}.svg', 'w').write(svg('0 0 432 432', art))
        lama = f'<defs><clipPath id="k"><rect x="78" y="78" width="276" height="276" rx="58"/></clipPath></defs><g clip-path="url(#k)">{art}</g>'
        open(f'{out}/lama_{name}.svg', 'w').write(svg('72 72 288 288', lama))
        # Notifikasi: hanya bagian tengahnya, dalam lingkaran bertepi.
        clip = f'<defs><clipPath id="c"><circle cx="216" cy="216" r="156"/></clipPath></defs><g clip-path="url(#c)">{art}</g><circle cx="216" cy="216" r="156" fill="none" stroke="{NAVY}" stroke-width="10"/>'
        open(f'{out}/notif_{name}.svg', 'w').write(svg('52 52 328 328', clip))
