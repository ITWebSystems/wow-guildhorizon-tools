"""Zeichnet das Logo von GuildHorizon_RaidGuide: Kartenraum mit Boss, Laufweg und Rollenpunkten.
Schreibt assets/img/raidguide/logo_raidguide.png (Workspace-Ordner, nicht im Repo; 1024x1024) und
GuildHorizon_RaidGuide/Media/logo.tga (256x256, 32 Bit, Alpha). Aufruf aus dem Repo-Root: python3 tools/make_raidguide_logo.py (braucht Pillow).
Platzhalter-Logo: ein eigenes Bild kann als assets/img/raidguide/logo_raidguide.png abgelegt und mit --from-png in die TGA umgewandelt werden."""
import sys, math
from PIL import Image, ImageDraw, ImageFilter

PNG = "../assets/img/raidguide/logo_raidguide.png"
TGA = "GuildHorizon_RaidGuide/Media/logo.tga"
S = 1024

def draw():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((40, 40, S - 40, S - 40), 150, fill=(20, 17, 22, 255), outline=(150, 40, 36, 255), width=14)
    d.rounded_rectangle((110, 110, S - 110, S - 110), 90, fill=(34, 28, 36, 255))
    # Hoehlen
    d.rectangle((110, 360, 150, 560), fill=(10, 8, 11, 255)); d.rectangle((S - 150, 360, S - 110, 560), fill=(10, 8, 11, 255))
    # Gefahrenstreifen vor dem Boss
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0)); g = ImageDraw.Draw(glow)
    g.rectangle((440, 200, 584, 360), fill=(235, 66, 52, 120)); glow = glow.filter(ImageFilter.GaussianBlur(14)); im.alpha_composite(glow)
    d = ImageDraw.Draw(im)
    # Laufweg des Tanks (gestrichelt)
    pts = [(512, 880), (330, 620), (330, 330), (512, 250)]
    for a, b in zip(pts, pts[1:]):
        n = 14
        for i in range(n):
            if i % 2 == 0:
                x0 = a[0] + (b[0] - a[0]) * i / n; y0 = a[1] + (b[1] - a[1]) * i / n
                x1 = a[0] + (b[0] - a[0]) * (i + 1) / n; y1 = a[1] + (b[1] - a[1]) * (i + 1) / n
                d.line((x0, y0, x1, y1), fill=(120, 170, 235, 255), width=10)
    def dot(x, y, r, col): d.ellipse((x - r, y - r, x + r, y + r), fill=col)
    dot(512, 420, 74, (214, 56, 46, 255)); dot(512, 420, 40, (255, 140, 110, 255))      # Boss
    dot(512, 250, 30, (77, 158, 242, 255))                                              # Main-Tank
    for x, y in [(250, 440), (774, 440)]: dot(x, y, 28, (89, 204, 224, 255))            # Whelp-Tanks
    for x, y in [(300, 700), (350, 760), (674, 700), (724, 760), (260, 600), (764, 600)]: dot(x, y, 26, (245, 184, 71, 255))   # Fernkampf
    for x, y in [(430, 760), (594, 760), (512, 800)]: dot(x, y, 26, (94, 209, 105, 255))   # Heiler
    return im

def to_tga(im):
    out = im.resize((256, 256), Image.LANCZOS)
    try: out.save(TGA, compression=None)
    except TypeError: out.save(TGA, rle=False)

if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--from-png":
        im = Image.open(sys.argv[2]).convert("RGBA")
        side = max(im.size); c = Image.new("RGBA", (side, side), (0, 0, 0, 0)); c.paste(im, ((side - im.width) // 2, (side - im.height) // 2)); im = c
    else:
        im = draw(); im.save(PNG)
    to_tga(im)
    print("ok", PNG, TGA)
