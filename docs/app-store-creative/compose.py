"""Builds the App Store creative assets: product page header (21:9) and search results (3:2).

Background: an AI-generated before/after room, upscaled. Foreground, inside Apple's art safe area:
a short headline and two glass cards: renovation cost calculator (left, over the raw room) and
AI design (right, over the finished room).
"""
import math
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance

SRC = sys.argv[1]
OUT = sys.argv[2]
FONT = "/System/Library/Fonts/SFNS.ttf"


def font(size, weight):
    f = ImageFont.truetype(FONT, size)
    f.set_variation_by_name(weight)
    return f


def cover(img, w, h, focus_x=0.5):
    scale = max(w / img.width, h / img.height)
    img = img.resize((round(img.width * scale), round(img.height * scale)), Image.LANCZOS)
    left = min(max(round(img.width * focus_x - w / 2), 0), img.width - w)
    top = (img.height - h) // 2
    img = img.crop((left, top, left + w, top + h))
    # Sharpen a little after the upscale.
    return img.filter(ImageFilter.UnsharpMask(radius=3, percent=60, threshold=2))


def vignette(img, strength):
    w, h = img.size
    mask = Image.new("L", (w // 8, h // 8))
    px = mask.load()
    for y in range(mask.height):
        for x in range(mask.width):
            dx = (x / mask.width - 0.5) * 2
            dy = (y / mask.height - 0.5) * 2
            d = min(1, math.sqrt(dx * dx * 0.7 + dy * dy))
            px[x, y] = int(255 * strength * d ** 1.6)
    mask = mask.resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(40))
    return Image.composite(Image.new("RGB", (w, h), (8, 8, 12)), img, mask)


def rounded_mask(size, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius, fill=255)
    return m


def gradient_square(size, c1, c2, radius):
    g = Image.new("RGB", (size, size))
    d = ImageDraw.Draw(g)
    for i in range(size):
        t = i / (size - 1)
        d.line([(0, i), (size, i)], fill=tuple(round(a + (b - a) * t) for a, b in zip(c1, c2)))
    tile = Image.new("RGBA", (size, size))
    tile.paste(g, (0, 0), rounded_mask((size, size), radius))
    return tile


def calculator_icon(size):
    tile = gradient_square(size, (56, 160, 255), (10, 110, 240), int(size * 0.28))
    d = ImageDraw.Draw(tile)
    s = size
    lw = max(4, int(s * 0.07))
    c = (255, 255, 255)
    q = [(0.33, 0.33), (0.67, 0.33), (0.33, 0.67), (0.67, 0.67)]
    a = s * 0.11
    # plus
    x, y = q[0][0] * s, q[0][1] * s
    d.line([(x - a, y), (x + a, y)], fill=c, width=lw)
    d.line([(x, y - a), (x, y + a)], fill=c, width=lw)
    # minus
    x, y = q[1][0] * s, q[1][1] * s
    d.line([(x - a, y), (x + a, y)], fill=c, width=lw)
    # times
    x, y = q[2][0] * s, q[2][1] * s
    b = a * 0.78
    d.line([(x - b, y - b), (x + b, y + b)], fill=c, width=lw)
    d.line([(x - b, y + b), (x + b, y - b)], fill=c, width=lw)
    # equals
    x, y = q[3][0] * s, q[3][1] * s
    d.line([(x - a, y - a * 0.42), (x + a, y - a * 0.42)], fill=c, width=lw)
    d.line([(x - a, y + a * 0.42), (x + a, y + a * 0.42)], fill=c, width=lw)
    return tile


def star(d, cx, cy, r, fill):
    pts = []
    for i in range(64):
        t = i / 64 * 2 * math.pi
        # Astroid-like four-point sparkle.
        x = math.cos(t) ** 3
        y = math.sin(t) ** 3
        pts.append((cx + x * r, cy + y * r))
    d.polygon(pts, fill=fill)


def sparkles_icon(size):
    tile = gradient_square(size, (176, 108, 255), (112, 60, 230), int(size * 0.28))
    d = ImageDraw.Draw(tile)
    s = size
    star(d, s * 0.44, s * 0.56, s * 0.30, (255, 255, 255))
    star(d, s * 0.72, s * 0.28, s * 0.15, (255, 255, 255))
    star(d, s * 0.74, s * 0.74, s * 0.09, (255, 255, 255, 230))
    return tile


def glass_card(canvas, box, radius):
    x0, y0, x1, y1 = box
    w, h = x1 - x0, y1 - y0
    # Shadow.
    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((x0, y0 + h * 0.06, x1, y1 + h * 0.06), radius, fill=(0, 0, 0, 150))
    shadow = shadow.filter(ImageFilter.GaussianBlur(h * 0.12))
    canvas.alpha_composite(shadow)
    # Frosted background.
    region = canvas.crop(box).convert("RGB").filter(ImageFilter.GaussianBlur(h * 0.12))
    region = ImageEnhance.Brightness(region).enhance(0.55)
    region = ImageEnhance.Color(region).enhance(1.2)
    tint = Image.new("RGB", (w, h), (24, 24, 30))
    region = Image.blend(region, tint, 0.35).convert("RGBA")
    canvas.paste(region, (x0, y0), rounded_mask((w, h), radius))
    border = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(border).rounded_rectangle(box, radius, outline=(255, 255, 255, 60), width=max(2, int(h * 0.007)))
    canvas.alpha_composite(border)


def card(canvas, box, icon, title, subtitle, scale):
    x0, y0, x1, y1 = box
    h = y1 - y0
    radius = int(h * 0.2)
    glass_card(canvas, box, radius)
    pad = int(h * 0.17)
    icon_size = h - 2 * pad
    canvas.alpha_composite(icon(icon_size), (x0 + pad, y0 + pad))
    d = ImageDraw.Draw(canvas)
    tx = x0 + pad * 2 + icon_size - int(pad * 0.3)
    avail = x1 - tx - int(pad * 0.7)
    k = 1.0
    while True:
        tf = font(int(68 * scale * k), "Bold")
        sf = font(int(46 * scale * k), "Medium")
        if max(tf.getlength(title), sf.getlength(subtitle)) <= avail or k < 0.5:
            break
        k -= 0.02
    th = tf.getbbox(title)[3]
    sh = sf.getbbox(subtitle)[3]
    gap = int(16 * scale)
    ty = y0 + (h - (th + gap + sh)) // 2 - int(4 * scale)
    d.text((tx, ty), title, font=tf, fill=(255, 255, 255))
    d.text((tx, ty + th + gap), subtitle, font=sf, fill=(255, 255, 255, 185))


def headline(canvas, text, cx, y, size, max_w):
    f = font(size, "Heavy")
    while f.getlength(text) > max_w:
        size -= 2
        f = font(size, "Heavy")
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    w = d.textlength(text, font=f)
    d.text((cx - w / 2, y), text, font=f, fill=(0, 0, 0, 190))
    layer = layer.filter(ImageFilter.GaussianBlur(size * 0.25))
    canvas.alpha_composite(layer)
    ImageDraw.Draw(canvas).text((cx - w / 2, y), text, font=f, fill=(255, 255, 255))


def build(kind):
    src = Image.open(SRC).convert("RGB")
    if kind == "header":
        W, H = 3840, 1646
        safe = (1097, 493, 1097 + 1646, 493 + 661)
        scale = 1.0
        head_size = 112
    else:
        W, H = 3840, 2560
        safe = (836, 765, 836 + 2168, 765 + 1030)
        scale = 1.45
        head_size = 172
    bg = cover(src, W, H)
    bg = ImageEnhance.Brightness(bg).enhance(0.9)
    bg = vignette(bg, 0.75).convert("RGBA")

    sx0, sy0, sx1, sy1 = safe
    cx = (sx0 + sx1) // 2
    # Headline at the top of the safe area, two cards along its bottom.
    gap = int(70 * scale)
    card_h = int(290 * scale)
    card_w = (sx1 - sx0 - gap) // 2
    space = int(70 * scale)
    block = head_size + space + card_h
    top = sy0 + (sy1 - sy0 - block) // 2
    headline(bg, "Calculate. Design. Renovate.", cx, top - int(head_size * 0.12), head_size, (sx1 - sx0) * 0.94)
    cy0 = top + head_size + space
    cy1 = cy0 + card_h
    card(bg, (sx0, cy0, sx0 + card_w, cy1), calculator_icon, "Renovation cost", "Estimate in minutes", scale)
    card(bg, (sx1 - card_w, cy0, sx1, cy1), sparkles_icon, "AI design", "From your room photo", scale)

    bg.convert("RGB").save(OUT, "PNG", optimize=True)

    # Preview with the safe area outlined, for checking.
    prev = bg.convert("RGB")
    ImageDraw.Draw(prev).rectangle(safe, outline=(255, 0, 80), width=6)
    prev.thumbnail((1600, 1600))
    prev.save(OUT.replace(".png", "-safearea-preview.jpg"), quality=85)


build(sys.argv[3])
