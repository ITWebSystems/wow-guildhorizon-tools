"""Erzeugt GuildHorizon_RaidCoverage/Media/logo.tga (256x256, 32 Bit, mit Alpha) aus
assets/img/raidcoverage/logo_raidcoverage.png (Workspace-Ordner, nicht im Repo; Quelle 1254x1254 PNG).
WoW laedt kein PNG; TGA mit Zweierpotenz-Kante ist sicher. Aufruf (aus dem Repo-Root): python3 tools/make_raidcoverage_logo.py [quelle.png]  (braucht Pillow)"""
import sys
from PIL import Image

src = sys.argv[1] if len(sys.argv) > 1 else "../assets/img/raidcoverage/logo_raidcoverage.png"
im = Image.open(src).convert("RGBA")
side = max(im.size)
canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
canvas.paste(im, ((side - im.width) // 2, (side - im.height) // 2))
out = canvas.resize((256, 256), Image.LANCZOS)
path = "GuildHorizon_RaidCoverage/Media/logo.tga"
try:
    out.save(path, compression=None)
except TypeError:
    out.save(path, rle=False)
print("ok", path)
