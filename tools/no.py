#!/usr/bin/env python3
"""Tách Nô (Chow Chow đen) từ bảng minh hoạ thành các mảnh PNG nền trong suốt.
Dùng: python tools/no.py <bảng minh hoạ> Assets/pets    (cần pillow, numpy, scipy)
Mỗi mảnh nằm trong khung 48x48 đơn vị, góc trên trái ở (-8, -12), 12 điểm ảnh một đơn vị; mặt hướng trái, đất ở y = 29.6."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

K, SIDE, OX, OY, GROUND = 12, 48, -8, -12, 29.6
src = np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(float)
out = sys.argv[2]


def cut(x0, y0, x1, y1):
    """Cắt một ô, bỏ nền trắng. Viền lông lấy màu của lông bên trong để không còn quầng sáng."""
    a = src[y0:y1, x0:x1]; low = a.min(axis=2)
    lab, _ = nd.label(low > 226); edge = set(np.r_[lab[0], lab[-1], lab[:, 0], lab[:, -1]]) - {0}
    solid = ~np.isin(lab, list(edge)); lab, n = nd.label(solid)
    size = nd.sum(solid, lab, range(1, n + 1)); solid = np.isin(lab, [i + 1 for i in range(n) if size[i] > 900])
    inner = nd.binary_erosion(solid, iterations=4)
    _, (iy, ix) = nd.distance_transform_edt(~inner, return_indices=True)
    near = nd.gaussian_filter(a, (1, 1, 0))[iy, ix]; ref = near.mean(axis=2)
    al = np.where(inner, 1, np.clip((248 - a.mean(axis=2)) / (248 - ref), 0, 1)) * nd.binary_dilation(solid, iterations=1)
    rgb = np.where(inner[..., None], a, near)
    return np.dstack([rgb, al * 255])


def img(a): return Image.fromarray(np.clip(a, 0, 255).astype('uint8'), 'RGBA')


def mask(shape, pts, blur=0.0):
    m = Image.new('L', (shape[1] * 4, shape[0] * 4)); ImageDraw.Draw(m).polygon([(x * 4, y * 4) for x, y in pts], fill=255)
    m = m.resize((shape[1], shape[0]), Image.LANCZOS)
    return np.asarray(m.filter(ImageFilter.GaussianBlur(blur)) if blur else m) / 255


def shut(a, eyes):
    """Vẽ nhắm mắt: lấp mắt bằng màu lông quanh đó rồi kẻ một nét cong. eyes: (x, y, bán kính, độ nghiêng)."""
    a = a.copy(); h, w = a.shape[:2]; yy, xx = np.mgrid[0:h, 0:w]
    for x, y, r, _ in eyes:
        d = np.hypot(xx - x, yy - y); ring = (d > r * 1.15) & (d < r * 1.7); hole = np.clip((r * 1.3 - d) / (r * 0.25), 0, 1)[..., None]
        rough = np.random.default_rng(1).normal(0, 3, (h, w, 1))
        wgt = nd.gaussian_filter(ring.astype(float), r * 0.7) + 1e-6
        fill = np.dstack([nd.gaussian_filter(a[..., c] * ring, r * 0.7) / wgt for c in range(3)]) + rough
        a[..., :3] = a[..., :3] * (1 - hole) + fill * hole
    im = img(a).resize((w * 4, h * 4), Image.LANCZOS); dr = ImageDraw.Draw(im)
    for x, y, r, tilt in eyes:
        t = np.linspace(-1, 1, 24); c, s = np.cos(tilt), np.sin(tilt); px, py = t * r * 1.05, r * 0.45 * (1 - t * t)
        dr.line([((x + u * c - v * s) * 4, (y + u * s + v * c) * 4) for u, v in zip(px, py)], fill=(12, 12, 15, 255), width=9, joint='curve')
    return np.asarray(im.resize((w, h), Image.LANCZOS)).astype(float)


def save(name, a, unit, ox, oy, flip=False):
    """unit: số điểm ảnh gốc một đơn vị; (ox, oy): toạ độ đơn vị của góc trên trái ô (sau khi lật)."""
    im = img(a); im = im.transpose(Image.FLIP_LEFT_RIGHT) if flip else im
    z = K / unit; pre = np.asarray(im).astype(float); pre[..., :3] *= pre[..., 3:] / 255
    chans = [Image.fromarray(pre[..., c].astype('float32')).resize((round(im.width * z), round(im.height * z)), Image.LANCZOS) for c in range(4)]
    p = np.dstack([np.asarray(c) for c in chans]); al = np.clip(p[..., 3:], 0, 255); p[..., :3] = np.where(al > 1, p[..., :3] * 255 / np.maximum(al, 1), 0); p[..., 3:] = al
    c = Image.new('RGBA', (SIDE * K, SIDE * K)); c.paste(img(p), (round((ox - OX) * K), round((oy - OY) * K)))
    c.save(f'{out}/chow-{name}.png', optimize=True)


def whole(name, a, unit, flip=False, eyes=None, cx=16.4):
    ys, xs = np.where(a[..., 3] > 128); w = a.shape[1]; mid = (xs.min() + xs.max()) / 2; mid = w - mid if flip else mid
    at = (cx - mid / unit, GROUND - (ys.max() + 1) / unit)
    save(name, a, unit, *at, flip)
    if eyes: save(name + '-shut', shut(a, eyes), unit, *at, flip)


# Dáng nguyên con
whole('sleep', cut(12, 100, 296, 345), 9)
whole('belly', cut(612, 130, 896, 320), 9)
whole('belly2', cut(902, 130, 1186, 320), 9)
whole('beg', cut(1212, 32, 1496, 432), 11.6)
whole('beg2', cut(1500, 32, 1786, 432), 11.6)
whole('sulk', cut(12, 585, 297, 935), 10.4)
whole('tilt', cut(612, 575, 896, 935), 11.6, eyes=[(107, 119, 8.6, -0.35), (172, 92.5, 8.6, -0.35)])
whole('sit', cut(902, 575, 1186, 935), 11.6, eyes=[(104, 103, 8.6, 0), (172, 99, 8.6, 0)])

# Con rối để đứng, đi, chạy: đầu, thân, chân. Toạ độ dưới đây tính trong ô 07, đo trên ảnh phóng ba lần.
a = cut(1210, 570, 1496, 935); sh = a.shape; T = lambda q: [(x / 3, y / 3) for x, y in q]
headp = T([(250, 215), (420, 180), (600, 140), (720, 150), (840, 440), (775, 600), (715, 660), (640, 685), (560, 685), (470, 660), (395, 615), (335, 545), (300, 470), (283, 400), (290, 320), (250, 270)])
m = mask(sh, headp, 1.2); head = a.copy(); head[..., 3] *= m
at = (2.5 - (sh[1] - 800 / 3) / 9, 0.6 - 165 / 27)
save('head', head, 9, *at, True); save('head-shut', shut(head, [(171, 126.5, 8.6, 0.1), (225, 122.5, 6.4, 0.1)]), 9, *at, True)
keep = mask(sh, T([(60, 380), (300, 380), (780, 380), (770, 600), (735, 700), (690, 760), (600, 812), (500, 838), (400, 846), (300, 836), (240, 822), (170, 836), (110, 800), (80, 740)]), 1.0)
body = a.copy(); m = m * a[..., 3] / 255; core = nd.binary_opening(nd.binary_erosion(m > 0.5, iterations=16), iterations=22); soft = nd.gaussian_filter(core.astype(float), 2)[..., None]
fur = np.array([40, 40, 43.0]); body[..., :3] = body[..., :3] * (1 - soft) + fur * soft
body[..., 3] *= keep * np.where((m > 0.5) & ~core, 0, 1)
body[..., 3] = np.where((m > 0.5), 255 * core, body[..., 3])
# khe giữa lõi và cổ lấp bằng màu lông để đầu xoay không lộ nền
gap = nd.binary_closing((body[..., 3] > 128), iterations=14) & (a[..., 3] > 200) & (keep > 0.5) & (body[..., 3] < 200); body[gap, :3] = fur; body[gap, 3] = 255
# bỏ các sợi mảnh còn sót ở gáy
body[..., 3] *= nd.gaussian_filter(nd.binary_dilation(nd.binary_opening(body[..., 3] > 128, iterations=5), iterations=1).astype(float), 0.6)
save('body', body, 9, *at, True)
b = cut(612, 575, 896, 935); ox = 610 - 612; oy = 570 - 575
legp = [((x - 870) / 3 + ox, y / 3 + oy) for x, y in [(1085, 800), (1275, 800), (1290, 950), (1288, 1085), (1105, 1085), (1108, 980)]]
leg = b.copy(); fade = np.clip((np.arange(b.shape[0]) - (820 / 3 + oy)) / 22, 0, 1)[:, None]; leg[..., 3] *= mask(b.shape, legp, 0.8) * fade
cx, bot = (1197 - 870) / 3 + ox, 1076 / 3 + oy; u = 10.4
save('leg', leg, u, 16 - cx / u, 12.4 - bot / u)      # tâm chân ở x = 16, khớp ở y = 4, bàn chân chạm y = 12.4
far = b.copy(); far[..., 3] *= mask(b.shape, [(cx + dx, bot - dy) for dx, dy in [(-29, -4), (-30, 40), (-24, 62), (-12, 78), (4, 82), (18, 74), (26, 58), (29, 40), (31, -4)]], 1.5); far[..., :3] *= 0.62; save('legfar', far, u, 16 - cx / u, 12.4 - bot / u)
