"""Builds store images and website art from the captures of tool/shots.dart.
python3 tool/make_store.py <hud captures> <bare captures>"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
HUD, BARE = sys.argv[1:3]
TEAL, DEEP, GOLD, RED, CREAM, INK = '#0E8C86', '#0B7A75', '#F2A71B', '#D9412B', '#F6EBD3', '#10201F'
SHOTS = [('chase0', 'Outrun the wardens'), ('sunset2', 'Drive the whole island'), ('bazaar1', 'Take any ride you like'),
         ('stunt0', 'Hit every ramp'), ('brawl0', 'Stand up to the Ledger'), ('monsoon2', 'Race the monsoon'),
         ('harbour2', 'Take jobs at the harbour'), ('hills1', 'Offline. No ads.')]

def font(size):
    return ImageFont.truetype('/System/Library/Fonts/Avenir Next Condensed.ttc', size, index=8)  # Heavy

def save(im, *path, **kw):
    p = os.path.join(ROOT, *path); os.makedirs(os.path.dirname(p), exist_ok=True); im.save(p, **kw)

def trim(d, y, w, h):
    """The petals-and-diamonds strip of a painted truck."""
    d.rectangle([0, y, w, y + h], fill=RED); s = h * 1.15
    for i in range(int(w / s) + 1):
        x, m = i * s + s / 2, y + h / 2
        d.polygon([(x, y + h * .12), (x + h * .4, m), (x, y + h * .88), (x - h * .4, m)], fill=(GOLD, CREAM, TEAL)[i % 3])

def framed(name, text, w, h):
    k = 2; im = Image.new('RGB', (w * k, h * k), TEAL); d = ImageDraw.Draw(im); c = (w * k / 2, h * k * .55)
    for i in range(28):
        a, b = i * math.pi / 14, (i + .5) * math.pi / 14
        d.polygon([c] + [(c[0] + 6000 * math.sin(t), c[1] - 6000 * math.cos(t)) for t in (a, b)], fill=DEEP)
    im = im.resize((w, h), Image.LANCZOS); d = ImageDraw.Draw(im)
    trim(d, 0, w, int(h * .035))
    src = Image.open(os.path.join(HUD, name + '.png')).convert('RGB')
    sh = int(h * .755); sw = int(sh * src.width / src.height)
    if sw > w * .93: sw = int(w * .93); sh = int(sw * src.height / src.width)
    src = src.resize((sw, sh), Image.LANCZOS)
    top = int(h * .195) + (int(h * .77) - sh) // 2; x = (w - sw) // 2; r = int(h * .03); b = int(h * .008)
    mask = Image.new('L', (sw, sh), 0); ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw, sh], r, fill=255)
    d.rounded_rectangle([x - b, top - b, x + sw + b, top + sh + b], r + b, fill=CREAM)
    im.paste(src, (x, top), mask)
    d.text((w / 2, h * .118), text, font=font(int(h * .105)), fill=CREAM, anchor='mm')
    return im

def wordmark(im, x, y, size):
    d = ImageDraw.Draw(im); f = font(size); g = font(int(size * .46)); o = max(2, size // 24)
    d.text((x + o, y + o), 'MARJAN', font=f, fill=RED); d.text((x, y), 'MARJAN', font=f, fill=GOLD)
    d.text((x + size * .03, y + size * 1.08), 'MONSOON RUN', font=g, fill=CREAM)

for i, (name, text) in enumerate(SHOTS, 1):
    slug = f'{i}-{name[:-1]}'
    save(framed(name, text, 1920, 1080), 'store', 'screenshots', 'play', slug + '.png')
    save(framed(name, text, 2868, 1320), 'store', 'screenshots', 'iphone', slug + '.png')
    raw = Image.open(os.path.join(HUD, name + '.png')).convert('RGB')
    save(raw.resize((1434, 660), Image.LANCZOS), 'docs', 'img', slug + '.jpg', quality=82, optimize=True)

hero = Image.open(os.path.join(BARE, 'chase0.png')).convert('RGB')
save(hero.resize((2000, 920), Image.LANCZOS), 'docs', 'img', 'hero.jpg', quality=80, optimize=True)
w = int(hero.width * .76); h = int(w * 500 / 1024); y = 120
fg = hero.crop((0, y, w, y + h)).resize((1024, 500), Image.LANCZOS)
veil = Image.new('L', (1024, 1)); veil.putdata([int(225 * max(0, 1 - i / 620) ** .8) for i in range(1024)])
fg.paste(Image.new('RGB', fg.size, INK), (0, 0), veil.resize(fg.size))
wordmark(fg, 56, 130, 150); trim(ImageDraw.Draw(fg), 476, 1024, 24)
save(fg, 'store', 'feature_graphic_1024x500.png'); save(fg, 'docs', 'img', 'social.jpg', quality=88)
icon = Image.open(os.path.join(ROOT, 'store', 'play_icon_512.png')).convert('RGB')
save(icon.resize((256, 256), Image.LANCZOS), 'docs', 'img', 'icon.png')
