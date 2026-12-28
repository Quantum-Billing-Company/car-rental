# Run from the repository root: python3 tool/make_icon.py
"""Draws the Quantum Car Rental icon: a white car front on a teal gradient
with a gold rental key tag, plus the adaptive layers, web icons and the
Play feature graphics."""
import math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 4  # supersampling
N = 1024 * S
TOP, MID, BOT = (0x26, 0xA6, 0x9A), (0x00, 0x69, 0x5C), (0x0B, 0x2A, 0x3A)
GOLD, GOLD_D = (0xFF, 0xB3, 0x00), (0xE0, 0x8E, 0x00)
INK = (0x1F, 0x2A, 0x33)

def lerp(a, b, t): return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))

def gradient(w, h):
    g = Image.new('RGB', (1, h))
    for y in range(h):
        t = y / (h - 1)
        c = lerp(TOP, MID, t / 0.5) if t < 0.5 else lerp(MID, BOT, (t - 0.5) / 0.5)
        g.putpixel((0, y), c)
    return g.resize((w, h))

def background():
    im = gradient(N, N).convert('RGBA')
    over = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    for (x, y, r, a) in [(165, 185, 72, 60), (880, 120, 46, 55), (920, 820, 92, 45), (100, 880, 52, 45)]:
        d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=(255, 255, 255, a))
    return Image.alpha_composite(im, over)

def rr(d, box, r, fill):
    d.rounded_rectangle([v * S for v in box], radius=r * S, fill=fill)

def foreground(scale=1.0, dy=0):
    """The car and key on transparent, centred, scaled about the middle."""
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    def B(x0, y0, x1, y1):
        c = 512
        return [c + (x0 - c) * scale, c + (y0 - c) * scale + dy, c + (x1 - c) * scale, c + (y1 - c) * scale + dy]
    def R(box, r, fill): rr(d, B(*box), r * scale, fill)
    # Key tag behind the car: a ring, the tag and the key blade.
    cx, cy = 742, 250
    ring = B(cx - 82, cy - 82, cx + 82, cy + 82)
    d.ellipse([v * S for v in ring], fill=GOLD)
    hole = B(cx - 30, cy - 30, cx + 30, cy + 30)
    d.ellipse([v * S for v in hole], fill=(0, 0, 0, 0))
    # blade going down-left from the ring
    ang = math.radians(200)
    def P(x, y):
        c = 512
        return ((c + (x - c) * scale) * S, (c + (y - c) * scale + dy) * S)
    bx0, by0 = cx + 60 * math.cos(ang), cy - 60 * math.sin(ang)
    L, W = 250, 46
    ux, uy = math.cos(ang), -math.sin(ang)
    px, py = -uy, ux
    pts = [(bx0 + px * W / 2, by0 + py * W / 2), (bx0 + ux * L + px * W / 2, by0 + uy * L + py * W / 2),
           (bx0 + ux * L - px * W / 2, by0 + uy * L - py * W / 2), (bx0 - px * W / 2, by0 - py * W / 2)]
    d.polygon([P(*p) for p in pts], fill=GOLD)
    # teeth
    for k, ln in [(0.62, 34), (0.85, 48)]:
        tx, ty = bx0 + ux * L * k, by0 + uy * L * k
        tp = [(tx - px * W / 2, ty - py * W / 2), (tx + ux * 32 - px * W / 2, ty + uy * 32 - py * W / 2),
              (tx + ux * 32 - px * (W / 2 + ln), ty + uy * 32 - py * (W / 2 + ln)), (tx - px * (W / 2 + ln), ty - py * (W / 2 + ln))]
        d.polygon([P(*p) for p in tp], fill=GOLD)
    # Car body
    R((320, 418, 706, 480), 40, (255, 255, 255))
    d.polygon([P(*p) for p in [(330, 450), (694, 450), (760, 590), (264, 590)]], fill=(255, 255, 255))
    d.polygon([P(*p) for p in [(362, 470), (662, 470), (708, 567), (316, 567)]], fill=(0xCF, 0xE8, 0xE4))
    R((178, 532, 266, 576), 16, (255, 255, 255))
    R((758, 532, 846, 576), 16, (255, 255, 255))
    R((195, 566, 829, 760), 70, (255, 255, 255))
    R((240, 610, 362, 672), 31, GOLD)
    R((662, 610, 784, 672), 31, GOLD)
    R((406, 620, 618, 708), 22, INK)
    for y in (636, 660, 684):
        R((428, y - 5, 596, y + 5), 4, (0x80, 0xCB, 0xC4))
    R((248, 725, 354, 838), 26, INK)
    R((670, 725, 776, 838), 26, INK)
    return im

def down(im, size): return im.resize((size, size), Image.LANCZOS)

bg = background()
full = Image.alpha_composite(bg, foreground())
down(full, 1024).save('assets/icon/icon.png')
down(bg, 1024).save('assets/icon/icon_bg.png')
# Adaptive foreground: keep it inside the 66% safe zone.
down(foreground(scale=0.62, dy=10), 1024).save('assets/icon/icon_fg.png')
down(full, 512).save('store/play/icon-512.png')
down(full, 256).save('docs/icon.png')
down(full, 64).save('docs/favicon.png')

# Feature graphics, 1024 x 500.
for lang, title, sub in [
    ('en', 'Quantum Car Rental', 'Fleet · Contracts · Mileage · Prices · Deposits'),
    ('ar', 'كوانتم لتأجير السيارات', 'الأسطول · العقود · العداد · الأسعار · التأمينات'),
]:
    W, H = 1024, 500
    g = Image.new('RGB', (1, 2))
    g.putpixel((0, 0), BOT); g.putpixel((0, 1), MID)
    fg = Image.new('RGB', (W, H))
    for x in range(W):
        t = x / (W - 1)
        c = lerp(BOT, MID, min(1, t / 0.6)) if t < 0.6 else lerp(MID, TOP, (t - 0.6) / 0.4)
        ImageDraw.Draw(fg).line([(x, 0), (x, H)], fill=c)
    fg = fg.convert('RGBA')
    icon = down(full, 300)
    mask = Image.new('L', (300, 300), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 299, 299], radius=66, fill=255)
    ix = 80 if lang == 'en' else W - 80 - 300
    shadow = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([ix + 6, 112, ix + 306, 412], radius=66, fill=(0, 0, 0, 90))
    fg = Image.alpha_composite(fg, shadow.filter(ImageFilter.GaussianBlur(10)))
    fg.paste(icon, (ix, 100), mask)
    d = ImageDraw.Draw(fg)
    tf = ImageFont.truetype('assets/fonts/Lalezar-Regular.ttf' if lang == 'ar' else 'assets/fonts/Cairo.ttf', 64 if lang == 'ar' else 60)
    try:
        tf.set_variation_by_name('Bold')
    except Exception:
        pass
    sf = ImageFont.truetype('assets/fonts/Cairo.ttf', 28)
    kw = {'direction': 'rtl', 'language': 'ar'} if lang == 'ar' else {}
    if lang == 'en':
        d.text((420, 190), title, font=tf, fill='white', anchor='ls')
        d.text((422, 250), sub, font=sf, fill=(0xE0, 0xF2, 0xF1), anchor='ls')
        d.text((422, 300), 'Free · Offline · Arabic and English', font=sf, fill=GOLD, anchor='ls')
    else:
        d.text((W - 420, 195), title, font=tf, fill='white', anchor='rs', **kw)
        d.text((W - 422, 255), sub, font=sf, fill=(0xE0, 0xF2, 0xF1), anchor='rs', **kw)
        d.text((W - 422, 305), 'مجاني · بدون إنترنت · عربي وإنجليزي', font=sf, fill=GOLD, anchor='rs', **kw)
    fg.convert('RGB').save(f'store/play/feature-graphic-{lang}.png')
print('done')
