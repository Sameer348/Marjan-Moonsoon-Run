"""Draws the app icon (an original rickshaw under a monsoon sun) at every size."""
import json, math, os
from PIL import Image, ImageDraw
ROOT = os.path.join(os.path.dirname(__file__), '..')
TEAL, GOLD, RED, CREAM, INK = '#0E8C86', '#F2A71B', '#D9412B', '#F6EBD3', '#10201F'
N = 2048

def background():
    im = Image.new('RGB', (N, N), TEAL); d = ImageDraw.Draw(im); c = (N / 2, N * .5)
    for i in range(24):  # sun rays, like a painted tailboard
        a, b = i * math.pi / 12, (i + .5) * math.pi / 12
        d.polygon([c, (c[0] + 2000 * math.sin(a), c[1] - 2000 * math.cos(a)), (c[0] + 2000 * math.sin(b), c[1] - 2000 * math.cos(b))], fill='#0B7A75')
    d.ellipse([N * .19, N * .19, N * .81, N * .81], fill=GOLD)
    d.ellipse([N * .225, N * .225, N * .775, N * .775], outline=RED, width=22)
    return im

def rickshaw(im):
    d = ImageDraw.Draw(im); S = N / 2048
    def P(*q): return [(x * S, y * S) for x, y in q]
    d.ellipse([460 * S, 1450 * S, 1590 * S, 1530 * S], fill=(16, 32, 31))
    d.polygon(P((560, 760), (1230, 700), (1420, 1010), (1500, 1060), (1530, 1390), (520, 1390)), fill=RED)       # body
    d.polygon(P((520, 760), (600, 610), (1200, 570), (1290, 720), (1290, 770), (520, 810)), fill=CREAM)          # canopy
    d.polygon(P((520, 768), (1290, 726), (1290, 776), (520, 818)), fill=INK)
    d.polygon(P((620, 850), (900, 836), (900, 1060), (620, 1060)), fill=INK)                                     # passenger opening
    d.polygon(P((960, 832), (1210, 818), (1350, 1040), (960, 1060)), fill='#BFE6E0')                             # windscreen
    d.rectangle([v * S for v in (520, 1130, 1512, 1190)], fill=GOLD)
    for i in range(9):
        x = 600 + i * 104
        d.polygon(P((x, 1212), (x + 40, 1262), (x, 1312), (x - 40, 1262)), fill=(CREAM, TEAL, GOLD)[i % 3])
    d.ellipse([v * S for v in (1420, 1070, 1530, 1180)], fill=CREAM)
    for x in (760, 1330):
        for r, c in ((165, INK), (92, CREAM), (40, RED)):
            d.ellipse([(x - r) * S, (1400 - r) * S, (x + r) * S, (1400 + r) * S], fill=c)
    return im

full = rickshaw(background())
def save(im, size, *path):
    p = os.path.join(ROOT, *path); os.makedirs(os.path.dirname(p), exist_ok=True)
    im.resize((size, size), Image.LANCZOS).save(p)

ios = os.path.join('ios', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
for e in json.load(open(os.path.join(ROOT, ios, 'Contents.json')))['images']:
    if 'filename' in e: save(full, round(float(e['size'].split('x')[0]) * int(e['scale'][0])), ios, e['filename'])
front = Image.new('RGBA', (N, N)); art = rickshaw(Image.new('RGBA', (N, N))).resize((1500, 1500), Image.LANCZOS)
front.paste(art, (270, 250), art)
res = os.path.join('android', 'app', 'src', 'main', 'res')
for name, k in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
    save(full, round(48 * k), res, 'mipmap-' + name, 'ic_launcher.png')
    save(front, round(108 * k), res, 'mipmap-' + name, 'ic_launcher_foreground.png')
    save(background(), round(108 * k), res, 'mipmap-' + name, 'ic_launcher_background.png')
x = os.path.join(ROOT, res, 'mipmap-anydpi-v26'); os.makedirs(x, exist_ok=True)
open(os.path.join(x, 'ic_launcher.xml'), 'w').write('<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n    <background android:drawable="@mipmap/ic_launcher_background" />\n    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n</adaptive-icon>\n')
save(full, 512, 'store', 'play_icon_512.png')
for f, s in (('LaunchImage.png', 160), ('LaunchImage@2x.png', 320), ('LaunchImage@3x.png', 480)):
    im = full.resize((s, s), Image.LANCZOS).convert('RGBA'); m = Image.new('L', (s, s)); ImageDraw.Draw(m).rounded_rectangle([0, 0, s, s], s // 5, fill=255); im.putalpha(m)
    im.save(os.path.join(ROOT, 'ios', 'Runner', 'Assets.xcassets', 'LaunchImage.imageset', f))
