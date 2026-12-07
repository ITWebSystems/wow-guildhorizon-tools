"""Erzeugt GuildHorizon_RaidGuide/Media/lair.tga (512x512, 32 Bit) aus der Karte von Onyxias Hort
(Workspace-Ordner assets/img/raidguide/onyxias-lair-248.webp, 1002x668; nicht im Repo).
Ausschnitt: die Kammer mit den beiden Seitengaengen und dem Eingangsgang (Quellpixel x 538-828, y 95-425), abgedunkelt,
damit Figuren und Gefahrenflaechen sichtbar bleiben. Das Bild wird auf 512x512 gestreckt (WoW braucht Zweierpotenzen);
das Fenster zeigt es wieder im Seitenverhaeltnis 290:330. Aufruf aus dem Repo-Root: python3 tools/make_raidguide_map.py [quelle]  (braucht Pillow)
Kartenmotiv: Blizzard Entertainment (Quelle der Karte: classicwowforever.com, siehe README)."""
import sys
from PIL import Image, ImageEnhance

src = sys.argv[1] if len(sys.argv) > 1 else "../assets/img/raidguide/onyxias-lair-248.webp"
im = Image.open(src).convert("RGB").crop((538, 95, 828, 425))
im = ImageEnhance.Brightness(im).enhance(0.6)
im = ImageEnhance.Contrast(im).enhance(1.1)
out = im.resize((512, 512), Image.LANCZOS).convert("RGBA")
path = "GuildHorizon_RaidGuide/Media/lair.tga"
try:
    out.save(path, compression=None)
except TypeError:
    out.save(path, rle=False)
print("ok", path, im.size)
