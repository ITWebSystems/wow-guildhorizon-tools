"""Erzeugt die Zierelemente der Oberflaeche (Media/orn_allianz.tga, orn_horde.tga, divider.tga, check.tga).
Alle Bilder sind weiss/grau mit Alpha und werden im Addon per Vertexfarbe (Gold aus dem Farbschema) eingefaerbt: so folgen sie
dem Theme, ohne dass es je Farbe eine Datei gibt. Formen sind fraktionsspezifisch:
  orn_allianz  elegante, schlanke Doppelschiene mit Bogen und Raute (Stormwind-Anmutung)
  orn_horde    kraeftige, kantige Schiene mit Zacken und Nietenbuckel (Orgrimmar-Anmutung)
Ecke oben links, 128x128 Texel (2 Texel je Einheit, Anzeige 64x64); die anderen Ecken entstehen per TexCoord-Spiegelung.
Aufruf (aus dem Repo-Root):  python3 tools/make_ornament.py   (braucht Pillow)"""
import math

from PIL import Image, ImageChops, ImageDraw

SS = 4          # Supersampling
N = 128
OUT = "GuildHorizon/Media/"


def save(im, name):
    try:
        im.save(OUT + name, compression=None)
    except TypeError:
        im.save(OUT + name, rle=False)


def canvas(w=N, h=N):
    return Image.new("L", (w * SS, h * SS), 0), Image.new("L", (w * SS, h * SS), 255)


def s(v):
    return [x * SS for x in v] if isinstance(v, (list, tuple)) else v * SS


def fade_x(mask, x0, x1):
    """Alpha linear von 1 (bei x0) auf 0 (bei x1) ausblenden (in Texeln)."""
    w, h = mask.size
    g = Image.new("L", (w, h), 255)
    px = g.load()
    for x in range(w):
        t = (x / SS - x0) / max(1e-6, (x1 - x0))
        v = 255 if t <= 0 else max(0, int(255 * (1 - t)))
        for y in range(h):
            px[x, y] = v
    return ImageChops.multiply(mask, g)


def transpose_union(mask):
    """Schiene oben + gespiegelt links (Spiegelung an der Diagonalen)."""
    return ImageChops.lighter(mask, mask.transpose(Image.TRANSPOSE))


def finish(mask, lum, name):
    a = mask.resize((N, N), Image.LANCZOS)
    l = lum.resize((N, N), Image.LANCZOS)
    im = Image.merge("RGBA", (l, l, l, a))
    save(im, name)
    return im


def allianz():
    mask, lum = canvas()
    d = ImageDraw.Draw(mask)
    # aeussere Schiene (2 Einheiten) und innere Haarlinie (1 Einheit), laufen nach aussen aus
    rail = Image.new("L", mask.size, 0)
    ImageDraw.Draw(rail).rectangle(s([0, 0, 124, 3.99]), fill=255)
    inner = Image.new("L", mask.size, 0)
    ImageDraw.Draw(inner).rectangle(s([16, 9, 100, 10.99]), fill=255)
    rail = fade_x(rail, 56, 124)
    inner = fade_x(inner, 40, 100)
    mask = ImageChops.lighter(mask, transpose_union(rail))
    mask = ImageChops.lighter(mask, transpose_union(inner))
    d = ImageDraw.Draw(mask)
    # Bogen um die Ecke (zwei Viertelkreise, aussen kraeftig, innen fein) mit Endpunkten
    cx = cy = 34
    for r, wd in ((24, 3), (31, 1.5)):
        d.arc(s([cx - r, cy - r, cx + r, cy + r]), 180, 270, fill=255, width=int(wd * SS))
    for ang in (180, 270):
        for r in (24, 31):
            x = cx + r * math.cos(math.radians(ang)); y = cy + r * math.sin(math.radians(ang))
            d.ellipse(s([x - 2.2, y - 2.2, x + 2.2, y + 2.2]), fill=255)
    # Raute (Juwel) mit heller Facette
    c = 34
    d.polygon(s([c, c - 11, c + 11, c, c, c + 11, c - 11, c]), fill=255)
    ld = ImageDraw.Draw(lum)
    ld.polygon(s([c, c - 6, c + 6, c, c, c + 6, c - 6, c]), fill=150)
    ld.polygon(s([c, c - 6, c + 6, c, c, c]), fill=255)
    # kleine Spitzen an den Schienen
    for x in (56, 74):
        d.polygon(s([x, 4, x + 5, 4, x + 2.5, 11]), fill=255)
        d.polygon(s([4, x, 4, x + 5, 11, x + 2.5]), fill=255)
    return finish(mask, lum, "orn_allianz.tga")


def horde():
    mask, lum = canvas()
    d = ImageDraw.Draw(mask)
    # kantige Schiene (3 Einheiten), Ende schraeg abgeschnitten; darunter eine duenne zweite Schiene mit Absatz
    d.polygon(s([0, 0, 96, 0, 84, 6, 0, 6]), fill=255)
    d.polygon(s([0, 0, 0, 96, 6, 84, 6, 0]), fill=255)
    d.polygon(s([0, 10, 58, 10, 52, 13, 0, 13]), fill=255)
    d.polygon(s([10, 0, 10, 58, 13, 52, 13, 0]), fill=255)
    # drei Zacken nach innen (Hauer), nach aussen kleiner
    for x, h in ((40, 24), (60, 17), (78, 11)):
        d.polygon(s([x, 6, x + 9, 6, x + 3, 6 + h]), fill=255)
        d.polygon(s([6, x, 6, x + 9, 6 + h, x + 3]), fill=255)
    # Nietenbuckel in der Ecke: Ring, dunkle Mulde, heller Kern
    cx = cy = 21
    d.ellipse(s([cx - 14, cy - 14, cx + 14, cy + 14]), fill=255)
    ld = ImageDraw.Draw(lum)
    ld.ellipse(s([cx - 9, cy - 9, cx + 9, cy + 9]), fill=100)
    ld.ellipse(s([cx - 3.5, cy - 3.5, cx + 3.5, cy + 3.5]), fill=255)
    return finish(mask, lum, "orn_horde.tga")


def divider():
    """Waagerechte Trennlinie 512x16: Haarlinie, zur Mitte hin Raute, an den Enden ausblendend."""
    w, h = 512, 16
    mask = Image.new("L", (w * SS, h * SS), 0)
    d = ImageDraw.Draw(mask)
    d.rectangle(s([0, 7, w, 8.99]), fill=255)
    px = mask.load()
    for x in range(w * SS):
        t = abs(x / SS - w / 2) / (w / 2)
        v = int(255 * max(0.0, 1 - max(0.0, t - 0.35) / 0.65))
        for y in range(h * SS):
            px[x, y] = px[x, y] * v // 255
    d = ImageDraw.Draw(mask)
    c = w / 2
    d.polygon(s([c, 0, c + 9, 8, c, 16, c - 9, 8]), fill=255)
    for off in (-24, 24):
        d.polygon(s([c + off, 4, c + off + 4, 8, c + off, 12, c + off - 4, 8]), fill=255)
    a = mask.resize((w, h), Image.LANCZOS)
    im = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    im.putalpha(a)
    save(im, "divider.tga")


def check():
    """Haken 32x32 (Anzeige 16x16)."""
    n = 32
    big = Image.new("L", (n * SS, n * SS), 0)
    d = ImageDraw.Draw(big)
    d.line(s([6, 17, 13, 24, 26, 7]), fill=255, width=int(4.2 * SS), joint="curve")
    a = big.resize((n, n), Image.LANCZOS)
    im = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    im.putalpha(a)
    save(im, "check.tga")


if __name__ == "__main__":
    allianz()
    horde()
    divider()
    check()
    print("ok")
