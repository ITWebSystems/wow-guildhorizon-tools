"""Erzeugt die Fenster-Hintergruende der Fraktions-Schemata Horde und Allianz (Workspace-Ordner assets/img/, nicht im Repo):
  Media/bg_horde.tga, Media/bg_allianz.tga      1024x1024, Fensterhintergrund (wie bg.tga gestaucht, Ecken ausmaskiert)
Anders als bg.tga ist dieses Bild farbig; das Addon faerbt es nicht ein. (Kartenrahmen: tools/make_roll.py)
Aufruf: python3 tools/make_faction.py [assets-ordner]   (braucht Pillow)"""
import sys

from PIL import Image, ImageDraw

base = sys.argv[1] if len(sys.argv) > 1 else "../assets/img"
SRC = {
    "horde": f"{base}/horde/guild_bg_addon_horde.png",
    "allianz": f"{base}/allianz/guild_bg_addon_allianz.png",
}


def rounded(im, radius_x, radius_y):
    w, h, ss = im.width, im.height, 4
    mask = Image.new("L", (w * ss, h * ss), 0)
    d = ImageDraw.Draw(mask)
    rx, ry = radius_x * ss, radius_y * ss
    d.rectangle([rx, 0, w * ss - rx, h * ss], fill=255)
    d.rectangle([0, ry, w * ss, h * ss - ry], fill=255)
    for x0 in (0, w * ss - 2 * rx):
        for y0 in (0, h * ss - 2 * ry):
            d.ellipse([x0, y0, x0 + 2 * rx, y0 + 2 * ry], fill=255)
    im = im.convert("RGBA")
    im.putalpha(mask.resize((w, h), Image.LANCZOS))
    return im


for name, bg_src in SRC.items():
    # Fenster: 17:11, rechtsbuendig zugeschnitten (Wappen/Burg bleiben), auf 1024x1024 gestaucht
    im = Image.open(bg_src).convert("RGB")
    cw = round(im.height * 1018 / 658)
    im = im.crop((im.width - cw, 0, im.width, im.height)).resize((1024, 1024), Image.LANCZOS)
    rounded(im, 12 * 1024 / 1018, 12 * 1024 / 658).save(f"GuildHorizon/Media/bg_{name}.tga")
    print("OK", name)
