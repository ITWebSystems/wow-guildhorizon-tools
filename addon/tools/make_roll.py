"""Erzeugt die Kartenrahmen der Wuerfel-Karten: Media/roll_frame_horde.tga, roll_frame_allianz.tga, roll_frame_neutral.tga
(512x512, 32 Bit, farbig, unveraendert verwendet) aus assets/img/<horde|allianz|neutral>/guild_bg_addon_*_frame.png
(Workspace-Ordner, nicht im Repo; Rahmen mit transparenter Mitte, 1774x887).
Je Rahmen: auf den sichtbaren Bereich zugeschnitten und in drei Streifen geschnitten - linkes Ende (320 px Zierde) bei x 0-192,
rechtes Ende bei x 256-448, Mittelstreifen (nur Linie, wird gedehnt, aus einem ornamentfreien Stueck) bei x 496-512.
Aufruf: python3 tools/make_roll.py [assets-ordner]   (braucht Pillow)"""
import sys

from PIL import Image

base = sys.argv[1] if len(sys.argv) > 1 else "../assets/img"
FILES = {n: f"{base}/{n}/guild_bg_addon_{n}_frame.png" for n in ("horde", "allianz", "neutral")}
TH, S = 512, 320


def scaled(im, box, size):
    return im.crop(box).convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


for name, path in FILES.items():
    im = Image.open(path).convert("RGBA")
    im = im.crop(im.getchannel("A").getbbox())
    W, H = im.size
    k = TH / H
    lw = round(S * k)                                   # 192 bei Standardhoehe
    atlas = Image.new("RGBA", (512, TH), (0, 0, 0, 0))
    atlas.paste(scaled(im, (0, 0, S, H), (lw, TH)), (0, 0))
    atlas.paste(scaled(im, (W - S, 0, W, H), (lw, TH)), (256, 0))
    atlas.paste(scaled(im, (480, 0, 520, H), (16, TH)), (496, 0))
    atlas.save(f"GuildHorizon/Media/roll_frame_{name}.tga")
    print("OK", name, (W, H), "Ende", lw)
