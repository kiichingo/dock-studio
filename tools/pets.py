#!/usr/bin/env python3
"""Tách hình thú Fluent Emoji (Microsoft, MIT) thành từng phần để cử động: đầu, thân, đuôi, chân.
Chạy lại khi muốn đổi màu hay hình: python3 tools/pets.py"""
import colorsys, os, re
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Assets'); OUT = os.path.join(ROOT, 'pets')

class Src:
    def __init__(s, n):
        t = open(f'{ROOT}/fluent/{n}.svg').read(); body, defs = t.split('<defs>'); s.defs = defs.split('</defs>')[0]
        s.el = [m.group(0) for m in re.finditer(r'<(path|g|rect|circle|ellipse)\b[^>]*>|</g>', body)]
    def get(s, *ix):
        o = []
        for i in ix: o += [s.el[j] for j in (range(i[0], i[1] + 1) if isinstance(i, tuple) else [i]) if 'filter' not in s.el[j] and s.el[j] != '</g>' and 'stroke=' not in s.el[j]]
        return ''.join(o)
    def d(s, i): return re.search(r'\bd="([^"]*)"', s.el[i]).group(1)

def ramp(stops):
    """Đổi mọi màu theo độ sáng của nó, giữ khối sáng tối của hình gốc."""
    def h(m):
        x = m.group(1); r, g, b = [int(x[i:i + 2], 16) for i in (0, 2, 4)]; v = (0.3 * r + 0.59 * g + 0.11 * b) / 255
        for (a, ca), (b2, cb) in zip(stops, stops[1:]):
            if v <= b2 or b2 == stops[-1][0]:
                f = min(1, max(0, (v - a) / (b2 - a))); p = [int(ca[i:i + 2], 16) for i in (0, 2, 4)]; q = [int(cb[i:i + 2], 16) for i in (0, 2, 4)]
                return '#%02X%02X%02X' % tuple(round(u + (w - u) * f) for u, w in zip(p, q))
    return lambda s: re.sub(r'#([0-9A-Fa-f]{6})\b', h, s)
same = lambda s: s

def save(kind, part, body, src=None, tint=same, clip=None, over='', sil=None, extra=''):
    """over: lớp vẽ thêm, chỉ hiện trong đường bao sil."""
    defs = ''
    def used(x):
        ids = set(re.findall(r'url\(#([^)]+)\)', x)); return ''.join(m.group(0) for m in re.finditer(r'<(linearGradient|radialGradient) id="([^"]+)".*?</\1>', src.defs, re.S) if m.group(2) in ids)
    if src: defs = used(extra) + tint(used(body))
    defs = defs; body = tint(body)
    if sil: defs += f'<clipPath id="sil"><path d="{sil}"/></clipPath>'; body += f'<g clip-path="url(#sil)">{over}</g>'
    if clip: defs += f'<clipPath id="cut"><path d="{clip}"/></clipPath>'; body = f'<g clip-path="url(#cut)">{body}</g>'
    open(f'{OUT}/{kind}-{part}.svg', 'w').write(f'<svg width="32" height="32" viewBox="0 0 32 32" fill="none" xmlns="http://www.w3.org/2000/svg">{body}{extra}<defs>{defs}</defs></svg>')

def lin(i, a, b, y0, y1, m=None): 
    mid = f'<stop offset="0.55" stop-color="#{m}"/>' if m else ''
    return f'<linearGradient id="{i}" x1="0" y1="{y0}" x2="0" y2="{y1}" gradientUnits="userSpaceOnUse"><stop stop-color="#{a}"/>{mid}<stop offset="1" stop-color="#{b}"/></linearGradient>'
def rad(i, x, y, r, a, b): return f'<radialGradient id="{i}" cx="{x}" cy="{y}" r="{r}" gradientUnits="userSpaceOnUse"><stop stop-color="#{a}"/><stop offset="1" stop-color="#{b}"/></radialGradient>'
def raw(kind, part, body, defs): open(f'{OUT}/{kind}-{part}.svg', 'w').write(f'<svg width="32" height="32" viewBox="0 0 32 32" fill="none" xmlns="http://www.w3.org/2000/svg">{body}<defs>{defs}</defs></svg>')

def legs(kind, L, near, far, sock=None, W=3.1, thigh=None):
    """Chân vẽ với khớp trên ở (16, 4); bàn chân hơi nhô về trước (bên trái)."""
    for n, (a, b) in (('leg', near), ('legfar', far)):
        y = 4 + L; w = W / 2; d = f'M{16-w} 4C{16-w} 1.6 {16+w} 1.6 {16+w} 4V{y-0.9}C{16+w} {y-0.3} {16+w-0.4} {y} {16+w-0.9} {y}H{16-w-0.1}C{16-w-1.1} {y} {16-w-1.1} {y-1.7} {16-w} {y-1.9}Z'
        s = f'<path d="{d}" fill="url(#a)"/>'; q = lin('a', a, b, 3, y)
        if sock: c = sock if n == 'leg' else mix(sock, '5A4A50', 0.22); q += f'<clipPath id="c"><path d="{d}"/></clipPath>'; s += f'<g clip-path="url(#c)"><rect x="10" y="{y-L*0.42}" width="12" height="9" fill="#{c}"/></g>'
        raw(kind, n, s, q)
    a, b = thigh or near; f = sock or b   # đùi gập khi ngồi, nằm: chạm đất ở y = 29.8
    raw(kind, 'haunch', f'<path d="M13.2 27.2H20V29.8H12.2C10.6 29.8 10.8 27.2 13.2 27.2Z" fill="#{f}"/><path d="M14.4 25.2C14.4 21.4 17 19 20.4 19C23.8 19 26.2 21.6 26.2 25C26.2 28 24 29.8 21 29.8H16.6C15 28.6 14.4 27 14.4 25.2Z" fill="url(#a)"/>', rad('a', 21.5, 21.5, 9, a, b))
    raw(kind, 'paw', f'<path d="M12.4 27H18V29.8H11.6C10 29.8 10.2 27 12.4 27Z" fill="url(#a)"/>', lin('a', sock or a, sock or b, 27, 30))
def mix(a, b, f): return '%02X%02X%02X' % tuple(round(int(a[i:i+2], 16) * (1 - f) + int(b[i:i+2], 16) * f) for i in (0, 2, 4))
def p(d, c, o=1): return f'<path d="{d}" fill="#{c}" fill-opacity="{o}"/>'

os.makedirs(OUT, exist_ok=True)
C, D, R, K = Src('cat'), Src('dog'), Src('rabbit'), Src('duck')
CB = 'M6 23.6V17L10 14.8L13.1 13.2V9H31V24.8H19L13.2 23.2Z'; CH = 'M0 0H13.05V12.8C12.8 15.4 10.8 17 8 17H0Z'
DB = 'M6 20.9V13.4L11 12L14.4 11.2V8.6H31V20H26.9V22.6C26.4 23.6 25 23.8 23 23.7H20L12 20.9Z'; DH = 'M0 0H13.7V10.6C13.4 13 11 14.3 8.4 14.3H0Z'
silC, silD = C.d(14), D.d(17)

# Mèo mướp: giữ màu cam và vằn của hình gốc, thêm ức và mõm trắng
save('tabby', 'tail', C.get((10, 13)), C); save('tabby', 'body', C.get((14, 21), (24, 26)), C, clip=CB)
save('tabby', 'head', C.get((14, 18), (22, 23), 27, 28), C, clip=CH, sil=silC, over=p('M0 13.2C3.4 12.6 6.4 13.2 8.6 14.8C10 16 9.6 18 8 19H0Z', 'FFF1DF', 0.95), extra=C.get(29, 30) + p('M8.1 8.2V6C9.6 7.4 10.7 8.8 11.2 10.4Z', 'F6B7A4', 0.75))
legs('tabby', 8.2, ('F3A35C', 'E08F58'), ('C9764A', 'C2704E'), 'FFF1DF')

# Vằn dọc mình kiểu mèo mướp ta
VAN = '<g stroke="#3F3D3A" stroke-opacity="0.75" stroke-width="0.95" stroke-linecap="round" fill="none"><path d="M14.2 16.4C14.6 18.2 14.3 20 13.6 21.4"/><path d="M16.9 17.6C17.2 19.2 16.9 20.6 16.3 21.8"/><path d="M19.6 17.8C20 19.2 19.8 20.6 19.2 21.8"/><path d="M22.4 17.2C22.9 18.8 22.8 20.4 22.2 21.6"/><path d="M25 16.6C25.6 18 25.6 19.6 25.1 20.8"/></g>'
# Mèo mướp xám (mèo ta) và mèo đen: cùng hình mèo mướp, đổi màu theo độ sáng nên vằn vẫn rõ
for k, tone, chin, near, far, sock in (
    ('gray', [(0, '2A2927'), (0.45, '3F3D3A'), (0.62, '85817A'), (0.8, 'B0ABA1'), (1, 'D6D1C6')], 'EFEAE0', ('A09B91', '87827A'), ('6E6A63', '625E58'), None),
    ('black', [(0, '0E0E12'), (0.45, '1D1D23'), (0.62, '2B2B33'), (0.8, '3C3C46'), (1, '565663')], '3A3A44', ('30303A', '24242C'), ('1E1E25', '18181E'), None)):
    tint = ramp(tone); stripes = k == 'gray'
    save(k, 'tail', C.get((10, 13)), C, tint); save(k, 'body', C.get((14, 21), (24, 26)) if stripes else C.get((14, 21)), C, tint, clip=CB, sil=silC if stripes else None, over=VAN if stripes else '')
    save(k, 'head', C.get((14, 18), (22, 23), 27, 28) if stripes else C.get((14, 18)), C, tint, clip=CH, sil=silC, over=p('M0 13.2C3.4 12.6 6.4 13.2 8.6 14.8C10 16 9.6 18 8 19H0Z', chin, 0.95 if stripes else 0.5), extra=re.sub(r'url\([^)]*\)', '#E08C94' if stripes else '#7A6470', C.get(29)) + p('M8.1 8.2V6C9.6 7.4 10.7 8.8 11.2 10.4Z', 'F0AFAA' if stripes else '7E5A66', 0.8))
    legs(k, 8.2, near, far, sock)

# Mèo Anh lông ngắn: vẽ mới, mình tròn, má phính, tai nhỏ, đuôi mập
def van(ds, w, c, o=1): return f'<g stroke="#{c}" stroke-opacity="{o}" stroke-width="{w}" stroke-linecap="round" fill="none">' + ''.join(f'<path d="{d}"/>' for d in ds) + '</g>'
V = '5C6672'
raw('british', 'tail', '<path d="M25.6 17.6C28.6 17 29.6 14.4 29 11.8C28.6 9.8 29.4 8.6 30.4 8.4" stroke="url(#a)" stroke-width="3.6" stroke-linecap="round" fill="none"/>' + van(['M27.4 14.6L30.8 15.2', 'M27.3 11.6L30.8 11.4'], 1, V, 0.8) + '<circle cx="30.4" cy="8.5" r="1.75" fill="#5C6672"/>', lin('a', '8A95A2', 'A3ADB8', 8, 18))
raw('british', 'body', '<path id="b" d="M6.8 19C6.8 14.6 9.6 12.4 13.6 12C17 11.6 21 11.6 24 12.8C27.8 14.2 29.6 17.2 29.4 20.4C29.2 24.4 26.6 26.8 22.6 26.8H13C9 26.8 6.8 23.6 6.8 19Z" fill="url(#a)"/><path d="M7.4 21.6C10 24.2 15 25 19.6 24.8C23.6 24.6 27 23.8 29 22.2C28 25.2 25.8 26.8 22.6 26.8H13C10 26.8 8 24.8 7.4 21.6Z" fill="#76818E" fill-opacity="0.55"/><path d="M7 17.4C8.6 19 9.4 21.6 8.8 24.2C7.4 22.8 6.6 20.4 7 17.4Z" fill="#D5DBE1" fill-opacity="0.7"/>' + van(['M15.4 12.3C15.9 14.2 15.7 16.2 14.9 18', 'M18.7 12.1C19.4 14.4 19.3 16.8 18.4 18.9', 'M22 12.5C22.9 14.6 22.9 17 22 19', 'M25.1 13.6C26.1 15.2 26.4 17 25.9 18.6'], 1.15, V, 0.8), lin('a', 'AAB4BF', '8E99A6', 12, 27))
raw('british', 'head', '<path d="M7.6 6.4C7.4 4.2 8 2.9 9 2.9C10.6 3 12.2 4.8 12.8 7.4Z" fill="#8E99A6"/><path d="M8.8 6.2C8.7 4.9 9 4.2 9.4 4.2C10.2 4.3 11.1 5.4 11.4 6.8Z" fill="#E8B4B0"/><path d="M1.9 12.6C1.7 8.4 4.6 5.3 8.8 5.3C13 5.3 15.6 8.4 15.6 12.2C15.6 16.4 12.8 18.7 8.6 18.7C4.8 18.7 2.2 16.6 1.9 12.6Z" fill="url(#a)"/><path d="M2 13.4C3 12.5 4.8 12.5 6.2 13.5C7.8 14.7 7.9 16.8 6.5 18.3C4 17.6 2.3 15.9 2 13.4Z" fill="#E6EAEE" fill-opacity="0.95"/>' + van(['M6 5.9L6.2 7.6', 'M8.1 5.5L8.2 7.5', 'M10.3 5.8L10.1 7.6'], 0.75, V, 0.85) + van(['M14.9 10.6L12.6 11.2', 'M15.2 13L12.7 13.1', 'M14.4 15.4L12.4 14.9'], 0.8, V, 0.75) + '<path d="M2.1 12.3C1.7 12.4 1.7 13 2 13.5C2.3 14 2.8 14 3.1 13.6C3.5 13 3.1 12.2 2.1 12.3Z" fill="#C97F86"/>', lin('a', 'AEB8C2', '95A0AC', 5, 19))
raw('british', 'earfar', '<path d="M3.6 8C3.3 5.4 3.8 4 4.6 3.9C6 4 7.4 5.6 7.8 7.4Z" fill="#76818E"/>', '')
legs('british', 6.2, ('9BA6B2', '8792A0'), ('6E7986', '626D7A'), None, 4.1, ('A3ADB8', '8792A0'))

# Mèo tam thể: nền trắng, mảng cam và đen
white = ramp([(0, '8F7F86'), (0.45, 'CFC0C2'), (0.62, 'F1E8E4'), (0.8, 'FFFDFA'), (1, 'FFFFFF')])
OR, BK = 'F0984A', '3D3438'
save('calico', 'tail', C.get((10, 13)), C, white, sil=C.d(10), over=p('M18 0H27L24 9H18Z', BK) + p('M27 0H32V8H25Z', OR))
save('calico', 'body', C.get((14, 21)), C, white, clip=CB, sil=silC, over=p('M13 8H20C21 12 19.6 16.6 16.4 16.8C13.8 17 12.6 14 13 8Z', BK) + p('M20.6 8H32V17C28 19.4 25 17.6 23.4 14.8C22.4 13 20.4 12 20.6 8Z', OR))
save('calico', 'head', C.get((14, 18)), C, white, clip=CH, sil=silC, over=p('M6.6 0H14V10.6C12 12.4 9.6 12 8.4 10C7.6 8.6 7.2 7.6 6.6 7.2Z', BK) + p('M2 5H7.4C8 8 6.8 10.4 4.6 10.6L1 11Z', OR), extra=re.sub(r'url\([^)]*\)', '#F08A94', C.get(29)) + p('M8.1 8.2V6C9.6 7.4 10.7 8.8 11.2 10.4Z', 'F2A5A0', 0.8))
legs('calico', 8.2, ('FFFDFA', 'EADFDC'), ('D6C8C8', 'C6B6B8'))

# Cáo: dáng mèo, mõm dài hơn, đuôi xù, tất đen
red = ramp([(0, '8A2E12'), (0.45, 'CF4F1C'), (0.62, 'EE6E28'), (0.8, 'FF9A4A'), (1, 'FFC68A')])
save('fox', 'body', C.get((14, 19)), C, red, clip=CB, sil=silC, over=p('M5 15L10 17.4C10.4 20 10 22 9.6 25H4Z', 'FFF3E4') + p('M12 25C14 21.8 18 21.4 21 24.8Z', 'FFF3E4', 0.9))
save('fox', 'head', C.get((14, 18)), C, red, clip=CH, sil=silC, over=p('M0 12.6C4 12.6 7 12.4 9.6 13.6C11 14.4 12 15.4 12 18H0Z', 'FFF3E4') + p('M6.6 2H10L9.4 7.2L7 6.6Z', '3A2430'), extra=C.get(29, 30) + p('M8.4 9V7.2C9.6 8 10.7 9.2 11.2 10.8Z', 'FFDCC0', 0.8))
raw('fox', 'tail', '<path d="M25.4 19.6C24 16.4 26.2 14 28.6 11.4C30 9.8 28.6 7.4 27.2 5.4C26.6 4.4 27.4 3.4 28.6 3.8C34.4 5.8 37 12.4 34 17.4C32 20.6 27 22 25.4 19.6Z" transform="translate(-3.4 -1)" fill="url(#a)"/><path d="M27.2 5.4C26.6 4.4 27.4 3.4 28.6 3.8C31.4 4.8 33.4 6.8 34.4 9.2C33 8.6 32.4 10 31.2 9.2C30.4 10.2 29.6 9.4 29 9C28.6 7.6 27.9 6.4 27.2 5.4Z" transform="translate(-3.4 -1)" fill="#FFF3E4"/>', lin('a', 'FF9A4A', 'D9541E', 4, 20))
legs('fox', 8.2, ('F07A30', 'D9541E'), ('B8461A', '9A3714'), '3A2430', 2.7)

# Corgi: thân chó, chân ngắn, tai dựng to, ức và mặt trắng
WH = 'FFF8EE'
corgi = ramp([(0, '9A4E1C'), (0.45, 'D07A34'), (0.62, 'EE9C50'), (0.8, 'FFBE78'), (1, 'FFE0B4')])
earD = 'M8.7 7.4C8.3 4.2 9 1.4 10.2 0.6C10.9 0.2 11.6 0.6 12.2 1.3C13.8 3.2 14.2 6 13.8 8.6Z'
save('corgi', 'body', D.get((17, 25), 27), D, corgi, clip=DB, sil=silD, over=p('M5 11H10.6C13 13.6 12.8 17.4 11.4 22H5Z', WH) + p('M10 22C12 18.8 20 18.6 23 21.4V25H10Z', WH) + p('M24.4 25C24 21.8 26 19.6 29 19.8V26Z', WH, 0.9))
save('corgi', 'head', D.get((17, 26)), D, corgi, clip=DH, sil=silD, over=p('M0 9.2C3 9.8 4.4 9 5 7.2C5.5 6 6.2 6 6.4 7.4C6.6 9.6 8.4 11 10.4 12.2L10 16H0Z', WH), extra=D.get(37, 38))
raw('corgi', 'ear', f'<path d="{earD}" fill="url(#a)"/><path d="M9.9 7C9.7 4.8 10 3 10.7 2.2C12 3.6 12.6 5.4 12.6 7.6Z" fill="#F7B9A6"/>', lin('a', 'F5A85C', 'DE8A42', 0, 9))
raw('corgi', 'tail', '<path d="M25 14.6C25.6 11.6 28.4 10.8 29.4 12.4C30.2 13.8 28.6 16.4 26 17Z" fill="#F0A256"/>', '')
legs('corgi', 5.4, ('F2A45A', 'EA9A52'), ('C47A3E', 'B96E36'), WH, 3.5)

# Chó Phú Quốc: nâu vàng, mõm sẫm, tai dựng, xoáy lưng
pq = ramp([(0, '6A3516'), (0.45, 'A9622C'), (0.62, 'CB8443'), (0.8, 'E2A262'), (1, 'F5CF9C')])
save('phuquoc', 'tail', D.get((1, 3)), D, pq)
save('phuquoc', 'body', D.get((17, 25), 27), D, pq, clip=DB, sil=silD, over=p('M13.4 10.6C17 11.6 21 11 24.6 10.2C24 12.4 20 13.6 16.4 13C14.6 12.8 13.6 12 13.4 10.6Z', '7A4119', 0.75))
save('phuquoc', 'head', D.get((17, 26)), D, pq, clip=DH, sil=silD, over=p('M0 8.8H4C5.4 9 5.8 10.4 5.8 12V15H0Z', '5B3424', 0.92), extra=D.get(37, 38))
raw('phuquoc', 'ear', f'<path d="{earD}" fill="url(#a)"/><path d="M9.9 7C9.7 4.8 10 3 10.7 2.2C12 3.6 12.6 5.4 12.6 7.6Z" fill="#B87462"/>', lin('a', 'B26A30', 'C98142', 0, 9))
legs('phuquoc', 8.6, ('D08A48', 'C27A3C'), ('99592A', '8A4E24'), None, 2.7)

# Thỏ: hình gốc, đổi sang nâu sữa
rb = ramp([(0, '7A5238'), (0.45, 'B08A6A'), (0.68, 'CFAE8C'), (0.82, 'E6CDB0'), (1, 'FFF6EA')])
pink = lambda s: s
RH = 'M0 0H24V10.8H15.2V13.4C15.2 16.6 13 18.75 10 18.75H0Z'; RB = 'M4 31V22L9.3 18.2L12 12H31V31Z'
save('rabbit', 'tail', R.get((14, 17)), R, ramp([(0, 'C9B49C'), (0.7, 'F1E4D2'), (1, 'FFFFFF')]))
save('rabbit', 'body', R.get(9, 10, (1, 7), (26, 32)), R, rb, clip=RB)
save('rabbit', 'earfar', R.get((18, 24)), R, rb)
save('rabbit', 'head', R.get((34, 38), (41, 43)), R, rb, clip=RH, extra='<path d="M12.4 9.7C12.2 8.2 13.4 7.3 14.5 7.25L19.7 6.9C21.6 6.9 21.6 9.7 19.7 9.7Z" fill="#F2A6A0"/><path d="M2.47 14.65C1.9 14.7 1.95 15.4 2.2 16C2.5 16.8 2.9 16.8 3.2 16.4C3.7 15.6 3.4 14.6 2.47 14.65Z" fill="#E8848A"/>')

# Tai bên xa của mèo và cáo
for k, a, b in (('tabby', 'DE8C4C', 'F3B9A6'), ('calico', 'E08A40', 'F3B9A6'), ('fox', '3A2430', '7A4A4A'), ('gray', '77736C', 'DDAFA6'), ('black', '1A1A20', '5A4450')):
    raw(k, 'earfar', f'<path d="M3.7 9.8L4 5.2C4 4.4 4.9 4.2 5.4 4.8L9 8.8Z" fill="#{a}"/><path d="M4.8 8.4L4.9 6.4L6.8 8.4Z" fill="#{b}"/>', '')

# Vịt: giữ nguyên hình gốc
save('duck', 'head', K.get((0, 6), (8, 11)), K, clip='M0 0H20V15.9H0Z'); save('duck', 'body', K.get((16, 34)), K)

# Capybara: vẽ mới theo cùng nét, thêm quả quýt trên đầu
raw('capy', 'body', '<path d="M9.4 17.2C9.4 13.4 12.4 11.4 16 11.2C19 11 21.4 10.8 24 11.6C27.8 12.8 29.8 16 29.8 19.6C29.8 23.6 27 26.2 23 26.2H14.2C11 26.2 9.4 23.6 9.4 20.6Z" fill="url(#a)"/><path d="M10 22C12 23.8 16 24.4 20 24.2C24 24 27.4 22.8 29.4 21.2C28.6 24.2 26.2 26.2 23 26.2H14.2C12 26.2 10.5 24.4 10 22Z" fill="#A9693F" fill-opacity="0.55"/><path d="M17 12.6C20 12 23.6 12.2 25.8 14" stroke="#F0C091" stroke-opacity="0.55" stroke-width="1" stroke-linecap="round"/>', rad('a', 21, 13, 15, 'DBA06C', 'B9794A'))
raw('capy', 'head', '<path d="M1.8 13.6C1.8 10.6 3.6 9.4 5.6 9C7.6 8.6 8.4 7.4 10.8 7.2C14.6 7 16.8 9.8 16.8 13.4C16.8 17.6 14 20.2 10.4 20.2H6C3 20.2 1.8 18 1.8 15.6Z" fill="url(#a)"/><path d="M1.8 13.6C1.8 11 3.2 9.7 5 9.2C6.6 10.6 7 13 6.8 15.4C6.7 17.6 6 19.4 4.6 20C2.6 19.4 1.8 17.6 1.8 15.6Z" fill="url(#b)"/><path d="M2.5 11.9C3 11.3 4.2 11.4 4.4 12C4.5 12.6 3.8 13 3.2 13C2.5 13 2.1 12.4 2.5 11.9Z" fill="#4A2A24"/><path d="M8.6 8.4C10 7.8 12.6 7.8 14.2 9.4" stroke="#F0C091" stroke-opacity="0.6" stroke-width="0.8" stroke-linecap="round"/>', rad('a', 11.5, 9.5, 11, 'E0A673', 'BE7E4E') + lin('b', 'A8683F', '8A5134', 9, 20))
raw('capy', 'ear', '<path d="M11.6 8.8C10.8 6.6 12 5.2 13.4 5.2C15 5.2 15.8 6.8 15 9.2Z" fill="#A8683F"/><path d="M12.6 8.4C12.2 7 12.7 6.3 13.4 6.3C14.2 6.3 14.5 7.2 14.1 8.6Z" fill="#7A4530"/>', '')
raw('capy', 'orange', '<circle cx="9.6" cy="5" r="2.7" fill="url(#a)"/><path d="M9.5 2.6C10.2 1.2 11.8 1 12.6 1.4C12.2 2.6 10.8 3.2 9.5 2.6Z" fill="#5BA646"/><path d="M9.4 2.7L9.1 1.8" stroke="#5B4A2A" stroke-width="0.5" stroke-linecap="round"/>', rad('a', 8.7, 4, 4, 'FFC24A', 'F28A1E'))
legs('capy', 4.6, ('B9794A', '8A5134'), ('8F5A3A', '6E4030'), None, 3.6)
print(len(os.listdir(OUT)), 'tệp')
