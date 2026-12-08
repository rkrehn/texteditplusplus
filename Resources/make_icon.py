import os
from PIL import Image, ImageDraw, ImageFilter, ImageChops
HERE = os.path.dirname(os.path.abspath(__file__))
S = 2048  # supersampled, downscaled to 1024 at the end

def vgrad(w, h, top, bottom):
    g = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(g)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (w, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    return g

def dgrad(w, h, a, b):
    """diagonal gradient, top-left a -> bottom-right b"""
    g = Image.new("RGBA", (w, h))
    px = g.load()
    for y in range(h):
        for x in range(w):
            t = (x + y) / (w + h - 2)
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)
    return g

def mask_rr(box, r):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle(box, r, fill=255)
    return m

icon = Image.new("RGBA", (S, S), (0, 0, 0, 0))

# --- background squircle -------------------------------------------------
inset = 200
sq = (inset, inset, S - inset, S - inset)
# soft drop shadow behind the tile
sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(sh).rounded_rectangle((sq[0], sq[1] + 30, sq[2], sq[3] + 30), 370, fill=(0, 0, 0, 110))
icon.alpha_composite(sh.filter(ImageFilter.GaussianBlur(40)))
bg = vgrad(S, S, (64, 70, 178), (20, 21, 58))
icon.paste(bg, (0, 0), mask_rr(sq, 370))
# subtle top sheen that fades out smoothly
fade = Image.new("L", (1, S), 0)
for y in range(S):
    t = (y - inset) / (S * 0.55)
    fade.putpixel((0, y), int(max(0.0, 1.0 - t) ** 1.6 * 46) if y >= inset else 0)
fade = fade.resize((S, S))
icon.paste(Image.new("RGBA", (S, S), (255, 255, 255, 255)), (0, 0), ImageChops.multiply(fade, mask_rr(sq, 370)))

# --- paper sheet with folded corner --------------------------------------
L, T, R, B = 520, 400, 1400, 1660
fold = 230
sheet_poly = [(L, T), (R - fold, T), (R, T + fold), (R, B), (L, B)]
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(shadow).polygon([(x, y + 34) for x, y in sheet_poly], fill=(0, 0, 0, 120))
icon.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(34)))
sheet = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(sheet)
sd.polygon(sheet_poly, fill=(250, 250, 246, 255))
# round the three plain corners a little by masking with a rounded rect
round_mask = Image.new("L", (S, S), 0)
rmd = ImageDraw.Draw(round_mask)
rmd.rounded_rectangle((L, T, R, B), 56, fill=255)
rmd.rectangle((R - fold - 60, T, R, T + fold + 60), fill=255)
sheet.putalpha(ImageChops.multiply(sheet.getchannel("A"), round_mask))
icon.alpha_composite(sheet)
# the fold itself
fd = ImageDraw.Draw(icon)
fd.polygon([(R - fold, T), (R - fold, T + fold), (R, T + fold)], fill=(214, 218, 230, 255))
fd.line([(R - fold, T), (R, T + fold)], fill=(190, 195, 210, 255), width=6)

# --- syntax-highlighted "code" lines --------------------------------------
P, B_, O, G, Rd, Tl, Gy = (198,120,221), (97,175,239), (229,160,75), (124,184,98), (224,108,117), (86,182,194), (200,203,212)
rows = [  # (indent, [(length, color), ...])
    (0, [(150, P), (230, B_), (60, Gy)]),
    (1, [(120, P), (170, Rd), (210, O)]),
    (1, [(260, Tl), (150, G)]),
    (2, [(110, P), (300, O)]),
    (2, [(190, B_), (90, Gy), (150, G)]),
    (1, [(70, Gy)]),
    (0, [(140, P), (220, B_)]),
    (1, [(250, G), (130, Rd)]),
]
y = 560
h = 50
for indent, parts in rows:
    x = L + 110 + indent * 90
    for length, color in parts:
        end = x + length
        limit = (R - fold - 40) if y < T + fold + 30 else (R - 110)
        end = min(end, limit)
        if end - x > h:
            fd.rounded_rectangle((x, y, end, y + h), h // 2, fill=color + (255,))
        x = end + 34
    y += 122

# --- "++" badge -----------------------------------------------------------
cx, cy, r = 1440, 1440, 300
bs = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(bs).ellipse((cx - r, cy - r + 30, cx + r, cy + r + 30), fill=(0, 0, 0, 140))
icon.alpha_composite(bs.filter(ImageFilter.GaussianBlur(32)))
ring = 26
ImageDraw.Draw(icon).ellipse((cx - r - ring, cy - r - ring, cx + r + ring, cy + r + ring), fill=(255, 255, 255, 255))
badge = Image.new("RGBA", (2 * r, 2 * r))
grad = dgrad(2 * r // 4, 2 * r // 4, (255, 166, 64), (255, 54, 120)).resize((2 * r, 2 * r), Image.BICUBIC)
bm = Image.new("L", (2 * r, 2 * r), 0)
ImageDraw.Draw(bm).ellipse((0, 0, 2 * r - 1, 2 * r - 1), fill=255)
icon.paste(grad, (cx - r, cy - r), bm)
# two plus signs
bd = ImageDraw.Draw(icon)
arm, th = 178, 60
for px in (cx - 118, cx + 118):
    bd.rounded_rectangle((px - arm // 2, cy - th // 2, px + arm // 2, cy + th // 2), th // 2, fill=(255, 255, 255, 255))
    bd.rounded_rectangle((px - th // 2, cy - arm // 2, px + th // 2, cy + arm // 2), th // 2, fill=(255, 255, 255, 255))

out = icon.resize((1024, 1024), Image.LANCZOS)
out.save(os.path.join(HERE, "AppIcon.png"))
print("Wrote", os.path.join(HERE, "AppIcon.png"))
