#!/usr/bin/env python3
"""Build the Chobits GBA port icon from the game's own Chii bust.

The port ships a Godot touch shell (``port/``) whose placeholder icon was a blue
ring. This script renders the launcher mark from the real bust art
(``icons/source/chii_bust.png``), falling back to the drawn placeholder bust if
the source is missing. Outputs:

  port/touch_shell_icon.png                      Godot project / window icon (256)
  port/icons/chobits_port_icon.png               master tile for docs and stores (1024, rounded)
  port/icons/android/icon_192.png                legacy launcher icon (192)
  port/icons/android/adaptive_foreground_432.png adaptive foreground, transparent (432)
  port/icons/android/adaptive_background_432.png adaptive background, full bleed (432)

Palette follows ``port/ui_style.gd``: deep plum glass, cream/gold trim, Chi pink.
The tile is drawn at 3x and downsampled, so the PNGs stay crisp at every size;
running the script twice is byte-stable.
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REPO = Path(__file__).resolve().parents[2]
PORT = REPO / "port"
OUT = PORT / "icons"
# 原版 GBA 的 Chii 立绘（04_chii_bust_rgba 的粉色连衣裙半身像）。
# 从自有 ROM 重建 assets/base 后复制到 local/icon_source/，避免版权素材入库；
# 找不到时回退到下面手绘的占位半身像。
SOURCE_ART = REPO / "local" / "icon_source" / "chii_bust.png"

DESIGN = 1024
SS = 3
W = DESIGN * SS

# ui_style.gd palette, with hair/skin tones picked from the GBA sprite.
PLUM = (36, 26, 42)
PLUM_DEEP = (15, 9, 20)
PLUM_GLOW = (92, 55, 82)
GOLD = (217, 179, 108)
GOLD_LIGHT = (240, 207, 146)
CREAM = (249, 242, 231)
HAIR = (236, 205, 156)
HAIR_LIGHT = (249, 234, 200)
HAIR_SHADOW = (203, 164, 106)
HAIR_DEEP = (166, 124, 76)
SKIN = (248, 226, 208)
SKIN_SHADOW = (231, 197, 178)
SKIN_DEEP = (211, 163, 146)
EYE_DARK = (45, 27, 41)
EYE_AMBER = (190, 112, 70)
ROSE = (233, 167, 180)
ROSE_DEEP = (208, 130, 150)
PINK = (242, 124, 154)
PINK_DEEP = (204, 88, 122)
WHITE = (252, 248, 242)


def spline(points, closed=True, samples=24):
    """Catmull-Rom through ``points``; enough samples that polygons look curved."""
    pts = [(float(x), float(y)) for x, y in points]
    n = len(pts)
    out = []
    span = range(n) if closed else range(n - 1)
    for i in span:
        p0 = pts[(i - 1) % n] if closed else pts[max(i - 1, 0)]
        p1 = pts[i % n]
        p2 = pts[(i + 1) % n] if closed else pts[min(i + 1, n - 1)]
        p3 = pts[(i + 2) % n] if closed else pts[min(i + 2, n - 1)]
        for t in np.linspace(0.0, 1.0, samples, endpoint=False):
            t2 = t * t
            t3 = t2 * t
            out.append((
                0.5 * (2 * p1[0] + (-p0[0] + p2[0]) * t
                       + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                       + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3),
                0.5 * (2 * p1[1] + (-p0[1] + p2[1]) * t
                       + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                       + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3),
            ))
    return out


def scaled(points):
    return [(x * SS, y * SS) for x, y in points]


def mask_of(points, blur=0.0, samples=24):
    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).polygon(scaled(spline(points, True, samples)), fill=255)
    if blur:
        mask = mask.filter(ImageFilter.GaussianBlur(blur * SS))
    return mask


def fill(art, points, color, alpha=255, blur=0.0):
    mask = mask_of(points, blur)
    layer = Image.new("RGBA", art.size, color + (0,))
    layer.putalpha(mask.point(lambda v: v * alpha // 255))
    art.alpha_composite(layer)


def ellipse(art, center, size, color, alpha=255, blur=0.0):
    mask = Image.new("L", (W, W), 0)
    cx, cy = center
    rx, ry = size[0] / 2, size[1] / 2
    ImageDraw.Draw(mask).ellipse(
        ((cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS), fill=255
    )
    if blur:
        mask = mask.filter(ImageFilter.GaussianBlur(blur * SS))
    layer = Image.new("RGBA", art.size, color + (0,))
    layer.putalpha(mask.point(lambda v: v * alpha // 255))
    art.alpha_composite(layer)


def stroke(art, points, color, width, alpha=255, closed=False, blur=0.0):
    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).line(
        scaled(spline(points, closed, 24)), fill=255,
        width=max(1, int(width * SS)), joint="curve",
    )
    if blur:
        mask = mask.filter(ImageFilter.GaussianBlur(blur * SS))
    layer = Image.new("RGBA", art.size, color + (0,))
    layer.putalpha(mask.point(lambda v: v * alpha // 255))
    art.alpha_composite(layer)


def mirror_x(points):
    return [(DESIGN - x, y) for x, y in points]


# --- shapes -----------------------------------------------------------------

HAIR_BACK = [
    (512, 196), (628, 210), (706, 268), (736, 366),
    (736, 486), (716, 604), (690, 690),
    (646, 738), (600, 762), (512, 772),
    (424, 762), (378, 738), (334, 690),
    (308, 604), (288, 486), (288, 366),
    (318, 268), (396, 210),
]

TAIL_LEFT = [
    (336, 470), (282, 566), (238, 700), (214, 822),
    (220, 926), (262, 978), (316, 962), (330, 884),
    (316, 792), (324, 690), (348, 580), (362, 500),
]
TAIL_RIGHT = mirror_x(TAIL_LEFT)

EAR_RIGHT = [
    (604, 306), (664, 258), (734, 206), (802, 140),
    (780, 226), (740, 318), (690, 372), (640, 356),
]
EAR_RIGHT_INNER = [
    (650, 300), (704, 250), (762, 192),
    (744, 262), (712, 328), (676, 344), (652, 330),
]
EAR_LEFT = mirror_x(EAR_RIGHT)
EAR_LEFT_INNER = mirror_x(EAR_RIGHT_INNER)

FACE = [
    (512, 330), (598, 350), (650, 414), (664, 506),
    (658, 596), (628, 690), (576, 752),
    (542, 780), (482, 780), (448, 752),
    (396, 690), (366, 596), (360, 506),
    (374, 414), (426, 350),
]

BANGS = [
    (346, 500), (342, 402), (374, 312), (440, 270),
    (512, 258), (584, 270), (650, 312), (682, 402),
    (678, 500),
    (650, 508), (612, 462), (575, 510), (512, 464),
    (449, 510), (412, 462), (374, 508),
]

LOCK_LEFT = [
    (356, 440), (332, 520), (326, 614), (344, 700),
    (374, 744), (402, 710), (396, 620), (402, 522),
    (392, 452),
]
LOCK_RIGHT = mirror_x(LOCK_LEFT)

NECK = [
    (470, 730), (466, 806), (452, 846),
    (512, 866), (572, 846), (558, 806), (554, 730),
]

BUST = [
    (392, 832), (330, 866), (292, 916), (278, 982),
    (270, 1024), (754, 1024), (746, 982),
    (732, 916), (694, 866), (632, 832),
    (588, 862), (512, 838), (436, 862),
]

EYE_RIGHT = [
    (552, 562), (568, 534), (600, 526), (620, 542),
    (628, 572), (614, 606), (586, 620), (560, 606),
    (548, 584),
]
EYE_LEFT = mirror_x(EYE_RIGHT)


def draw_art():
    art = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    # soft cast shadow so the head lifts off the plum glass
    shadow = mask_of(HAIR_BACK, blur=26)
    shadow = ImageChops_offset(shadow, 0, 16 * SS)
    layer = Image.new("RGBA", art.size, (8, 4, 10, 0))
    layer.putalpha(shadow.point(lambda v: v * 120 // 255))
    art.alpha_composite(layer)

    # hair mass and twin tails
    fill(art, TAIL_LEFT, HAIR_SHADOW)
    fill(art, TAIL_RIGHT, HAIR_SHADOW)
    fill(art, HAIR_BACK, HAIR)

    # tails: inner shade + light edge, drawn inside their own silhouette
    tail_mask_l = mask_of(TAIL_LEFT)
    tail_mask_r = mask_of(TAIL_RIGHT)

    def tint(mask, points, color, alpha, blur=0.0):
        inner = mask_of(points, blur)
        inner = Image.composite(inner, Image.new("L", inner.size, 0), mask)
        layer = Image.new("RGBA", art.size, color + (0,))
        layer.putalpha(inner.point(lambda v: v * alpha // 255))
        art.alpha_composite(layer)

    tint(tail_mask_l, [(300, 520), (262, 700), (246, 860), (258, 952),
                       (310, 900), (322, 760), (340, 620)], HAIR_SHADOW, 190, blur=16)
    tint(tail_mask_r, mirror_x([(300, 520), (262, 700), (246, 860), (258, 952),
                                (310, 900), (322, 760), (340, 620)]), HAIR_SHADOW, 190, blur=16)
    tint(tail_mask_l, [(346, 560), (310, 720), (296, 850), (306, 930),
                       (330, 900), (336, 780), (352, 650)], HAIR_LIGHT, 120, blur=14)
    tint(tail_mask_r, mirror_x([(346, 560), (310, 720), (296, 850), (306, 930),
                                (330, 900), (336, 780), (352, 650)]), HAIR_LIGHT, 120, blur=14)

    # ears behind the fringe
    fill(art, EAR_LEFT, ROSE)
    fill(art, EAR_RIGHT, ROSE)
    fill(art, EAR_LEFT_INNER, PINK, alpha=200)
    fill(art, EAR_RIGHT_INNER, PINK, alpha=200)
    ellipse(art, (700, 292), (26, 18), ROSE_DEEP, alpha=160, blur=6)
    ellipse(art, (324, 292), (26, 18), ROSE_DEEP, alpha=160, blur=6)

    # neck and dress
    fill(art, NECK, SKIN_SHADOW)
    fill(art, BUST, WHITE)
    ellipse(art, (512, 862), (210, 120), (226, 214, 200), alpha=90, blur=18)

    # face
    fill(art, FACE, SKIN)
    ellipse(art, (512, 748), (170, 76), SKIN_SHADOW, alpha=120, blur=18)
    ellipse(art, (512, 500), (250, 230), (255, 244, 230), alpha=70, blur=30)

    # blush
    ellipse(art, (412, 654), (58, 26), PINK, alpha=95, blur=12)
    ellipse(art, (612, 654), (58, 26), PINK, alpha=95, blur=12)

    # eyes
    for eye in (EYE_LEFT, EYE_RIGHT):
        fill(art, eye, EYE_DARK)
    eye_mask_l = mask_of(EYE_LEFT)
    eye_mask_r = mask_of(EYE_RIGHT)

    def iris(mask, cx, cy):
        amber = Image.new("L", (W, W), 0)
        ImageDraw.Draw(amber).ellipse(
            ((cx - 22) * SS, (cy - 8) * SS, (cx + 22) * SS, (cy + 32) * SS), fill=255
        )
        amber = amber.filter(ImageFilter.GaussianBlur(2 * SS))
        amber = Image.composite(amber, Image.new("L", amber.size, 0), mask)
        layer = Image.new("RGBA", art.size, EYE_AMBER + (0,))
        layer.putalpha(amber)
        art.alpha_composite(layer)
        ellipse(art, (cx, cy + 10), (24, 30), EYE_DARK)
        ellipse(art, (cx - 10, cy + 2), (20, 20), (255, 252, 248), alpha=235, blur=1)
        ellipse(art, (cx + 9, cy + 20), (9, 9), (255, 252, 248), alpha=170, blur=1)

    iris(eye_mask_l, 455, 570)
    iris(eye_mask_r, 585, 570)
    stroke(art, [(550, 566), (566, 538), (598, 530), (620, 544)], EYE_DARK, 9, alpha=255)
    stroke(art, mirror_x([(550, 566), (566, 538), (598, 530), (620, 544)]), EYE_DARK, 9, alpha=255)

    # brows, nose, mouth
    stroke(art, [(420, 522), (448, 514), (478, 518)], HAIR_DEEP, 7, alpha=190)
    stroke(art, mirror_x([(420, 522), (448, 514), (478, 518)]), HAIR_DEEP, 7, alpha=190)
    stroke(art, [(512, 616), (508, 626)], SKIN_DEEP, 6, alpha=170)
    stroke(art, [(484, 678), (512, 692), (540, 678)], (150, 78, 88), 7, alpha=235)

    # fringe, then face shadows under it
    fill(art, BANGS, HAIR)
    shade = mask_of([(350, 496), (676, 496), (676, 540), (350, 540)], blur=10)
    shade = Image.composite(shade, Image.new("L", shade.size, 0), mask_of(FACE))
    layer = Image.new("RGBA", art.size, HAIR_SHADOW + (0,))
    layer.putalpha(shade.point(lambda v: v * 70 // 255))
    art.alpha_composite(layer)
    stroke(art, [(380, 330), (440, 300), (512, 292), (584, 300), (644, 330)],
           HAIR_LIGHT, 18, alpha=120, blur=8)
    stroke(art, [(430, 300), (420, 360), (424, 420)], HAIR_LIGHT, 8, alpha=90)
    stroke(art, [(596, 296), (606, 356), (600, 412)], HAIR_LIGHT, 8, alpha=80)

    # side locks in front
    fill(art, LOCK_LEFT, HAIR)
    fill(art, LOCK_RIGHT, HAIR)
    tint(mask_of(LOCK_LEFT), [(392, 470), (378, 580), (372, 690), (394, 736),
                              (404, 700), (398, 580), (404, 480)], HAIR_LIGHT, 90, blur=8)
    tint(mask_of(LOCK_RIGHT), mirror_x([(392, 470), (378, 580), (372, 690), (394, 736),
                                        (404, 700), (398, 580), (404, 480)]), HAIR_LIGHT, 90, blur=8)

    # collar trim and ribbon
    stroke(art, [(392, 832), (330, 866), (292, 916), (278, 982), (270, 1024)],
           GOLD, 5, alpha=140)
    stroke(art, [(632, 832), (694, 866), (732, 916), (746, 982), (754, 1024)],
           GOLD, 5, alpha=140)
    stroke(art, [(436, 862), (512, 838), (588, 862)], GOLD, 5, alpha=150)

    # pink ribbon at the neckline
    fill(art, [(486, 852), (452, 834), (434, 852), (452, 872)], PINK)
    fill(art, [(538, 852), (572, 834), (590, 852), (572, 872)], PINK)
    fill(art, [(500, 844), (524, 844), (528, 868), (512, 878), (496, 868)], PINK_DEEP)
    fill(art, [(504, 872), (486, 918), (500, 926), (512, 884)], PINK_DEEP, alpha=235)
    fill(art, [(520, 872), (538, 918), (524, 926), (512, 884)], PINK_DEEP, alpha=235)
    ellipse(art, (470, 846), (22, 12), (255, 226, 232), alpha=150, blur=4)

    return art


def ImageChops_offset(mask, dx, dy):
    out = Image.new("L", mask.size, 0)
    out.paste(mask, (int(dx), int(dy)))
    return out


def background(size):
    y = np.linspace(0.0, 1.0, size)[:, None, None]
    top = np.array(PLUM, dtype=np.float64)[None, None, :]
    bot = np.array(PLUM_DEEP, dtype=np.float64)[None, None, :]
    grad = top * (1.0 - y) + bot * y
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float64)
    r = np.sqrt(((xx - size * 0.5) / (size * 0.60)) ** 2
                + ((yy - size * 0.40) / (size * 0.52)) ** 2)
    glow = np.clip(1.0 - r, 0.0, 1.0) ** 2 * 0.9
    glow = glow[..., None]
    img = grad * (1.0 - glow) + np.array(PLUM_GLOW, dtype=np.float64)[None, None, :] * glow
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def rounded_mask(size, radius_ratio=0.226):
    mask = Image.new("L", (size * SS, size * SS), 0)
    r = int(size * SS * radius_ratio)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size * SS - 1, size * SS - 1), r, fill=255)
    return mask.resize((size, size), Image.LANCZOS)


def source_art():
    """真实 Chii 立绘：缩放到 92% 画布高、底部对齐，头部落在上半区。"""
    if not SOURCE_ART.is_file():
        return None
    bust = Image.open(SOURCE_ART).convert("RGBA")
    target_h = round(DESIGN * 0.92)
    target_w = max(1, round(bust.width * target_h / bust.height))
    bust = bust.resize((target_w, target_h), Image.LANCZOS)
    canvas = Image.new("RGBA", (DESIGN, DESIGN), (0, 0, 0, 0))
    canvas.alpha_composite(
        bust, ((DESIGN - target_w) // 2, DESIGN - target_h + round(DESIGN * 0.015))
    )
    return canvas


def build():
    art_1024 = source_art()
    if art_1024 is None:
        art_1024 = draw_art().resize((DESIGN, DESIGN), Image.LANCZOS)
    ring = Image.new("RGBA", (DESIGN, DESIGN), (0, 0, 0, 0))
    d = ImageDraw.Draw(ring)
    c, r, w = DESIGN / 2, 356, 4
    d.ellipse((c - r, c - r, c + r, c + r), outline=GOLD + (120,), width=w)
    ring = ring.filter(ImageFilter.GaussianBlur(0.6))

    # full tile: background + ring + art, rounded square
    tile = background(DESIGN)
    tile.alpha_composite(ring)
    tile.alpha_composite(art_1024)
    tile.putalpha(rounded_mask(DESIGN))

    # adaptive background: full-bleed gradient, no mask
    bg_432 = background(DESIGN).resize((432, 432), Image.LANCZOS)

    # adaptive foreground: 只放人物透明立绘，交给系统按圆/方遮罩裁切
    fg_432 = art_1024.resize((432, 432), Image.LANCZOS)

    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "android").mkdir(parents=True, exist_ok=True)
    tile.save(OUT / "chobits_port_icon.png")
    tile.resize((512, 512), Image.LANCZOS).save(OUT / "chobits_port_icon_512.png")
    tile.resize((192, 192), Image.LANCZOS).save(OUT / "android" / "icon_192.png")
    fg_432.save(OUT / "android" / "adaptive_foreground_432.png")
    bg_432.save(OUT / "android" / "adaptive_background_432.png")
    tile.resize((256, 256), Image.LANCZOS).save(PORT / "touch_shell_icon.png")
    print("wrote", OUT, "and", PORT / "touch_shell_icon.png")


if __name__ == "__main__":
    build()
