"""Rendert den Layout-Dump (tests/dump_ui.lua) zu einem PNG: grobe Vorschau der Ingame-GUI ohne WoW (Anker-Aufloesung wie WoW).
Aufruf:  lua5.1 tests/dump_ui.lua > ui.json && python3 tests/render_ui.py ui.json out.png   (braucht Pillow)
Kein Ersatz fuer die echte Darstellung im Spiel (Schriftart/Skalierung weichen ab)."""
import json
import sys

from PIL import Image, ImageDraw, ImageFont

data = json.load(open(sys.argv[1]))
byid = {w["id"]: w for w in data}
FONT = "/usr/share/fonts/noto/NotoSans-Regular.ttf"
SCALE = 1.5
ANCH = {"TOPLEFT": (0, 0), "TOP": (.5, 0), "TOPRIGHT": (1, 0), "LEFT": (0, .5), "CENTER": (.5, .5), "RIGHT": (1, .5),
        "BOTTOMLEFT": (0, 1), "BOTTOM": (.5, 1), "BOTTOMRIGHT": (1, 1)}
cache = {}


def solve(w):
    """Liefert (links, oben, breite, hoehe) in WoW-Einheiten (y nach unten)."""
    if w["id"] in cache:
        return cache[w["id"]]
    par = byid.get(w["parent"])
    px, py, pw_, ph_ = solve(par) if par else (0, 0, 1280, 800)
    pts, W, Hh = w["points"], w["w"], w["h"]
    if not pts:
        r = (px, py, W if W is not None else pw_, Hh if Hh is not None else ph_)
    else:
        left = right = top = bottom = None
        for pt, rel, relpt, ox, oy in pts:
            rx, ry, rw, rh = solve(byid[rel]) if rel else (px, py, pw_, ph_)
            ax, ay = ANCH[relpt if rel and relpt in ANCH else pt]
            X, Y = rx + ax * rw + ox, ry + ay * rh - oy
            mx, my = ANCH[pt]
            if W is not None and left is None:
                left = X - mx * W
            elif W is None:
                if mx == 0:
                    left = X
                elif mx == 1:
                    right = X
            if Hh is not None and top is None:
                top = Y - my * Hh
            elif Hh is None:
                if my == 0:
                    top = Y
                elif my == 1:
                    bottom = Y
        left = left if left is not None else px
        top = top if top is not None else py
        width = W if W is not None else ((right - left) if right is not None else pw_)
        height = Hh if Hh is not None else ((bottom - top) if bottom is not None else ph_)
        r = (left, top, width, height)
    cache[w["id"]] = r
    return r


frame = next(w for w in data if w["kind"] == "Frame" and w["w"] == 1020)
fx, fy, fw, fh = solve(frame)
img = Image.new("RGB", (int(fw * SCALE) + 40, int(fh * SCALE) + 40), (30, 32, 38))
d = ImageDraw.Draw(img)


def inside(w):
    cur = w
    while cur is not None:
        if not cur["shown"]:
            return False
        cur = byid.get(cur["parent"])
    while w is not None:
        if w["id"] == frame["id"]:
            return True
        w = byid.get(w["parent"])
    return False


def box(w):
    x, y, ww, hh = solve(w)
    return (x - fx) * SCALE + 20, (y - fy) * SCALE + 20, ww * SCALE, hh * SCALE


for layer in ("BACKGROUND", "BORDER", "ARTWORK", "OVERLAY"):
    for w in data:
        if w["kind"] != "Texture" or not inside(w) or (w["layer"] or "ARTWORK") != layer:
            continue
        x, y, ww, hh = box(w)
        if w["color"]:
            c = w["color"]
            if layer == "HIGHLIGHT" or (c[3] < 0.2 and c[0] > 0.9):
                continue
            d.rectangle([x, y, x + ww, y + hh], fill=tuple(int(v * 255) for v in c[:3]))
        elif w["tex"] and ("round" in w["tex"] or "\\r" in w["tex"]) and w["vtx"]:
            c = w["vtx"]
            d.rectangle([x, y, x + ww, y + hh], fill=tuple(int(v * 255) for v in c[:3]))
        elif w["tex"] and "Icons" in w["tex"]:
            v = w["vtx"] or [1, 1, 1]
            g = int(110 * v[0])
            d.rectangle([x, y, x + ww, y + hh], fill=(g + 40, g + 20, g), outline=(20, 20, 20))
        elif w["tex"] and "ICONS-CLASSES" in w["tex"]:
            v = w["vtx"] or [1, 1, 1]
            d.rectangle([x, y, x + ww, y + hh], fill=(int(160 * v[0]), int(120 * v[0]), int(60 * v[0])))
        elif w["tex"]:
            d.rectangle([x, y, x + ww, y + hh], outline=(255, 200, 80), width=2)
            d.text((x + ww / 2 - 18, y + hh / 2 - 8), "LOGO", fill=(255, 200, 80), font=ImageFont.truetype(FONT, 14))
for w in data:
    if w["kind"] != "FontString" or not w["text"] or not inside(w):
        continue
    x, y, ww, hh = box(w)
    col = tuple(int(v * 255) for v in (w["tcolor"] or [1, 1, 1]))
    size = max(8, int((w["fs"] or 12) * SCALE * 0.9))
    font = ImageFont.truetype(FONT, size)
    maxw = ww if w["w"] else 10_000
    lines = []
    for para in w["text"].split("\n"):
        cur = ""
        for word in para.split(" "):
            t = (cur + " " + word).strip()
            if d.textlength(t, font=font) <= maxw:
                cur = t
            else:
                lines.append(cur)
                cur = word
        lines.append(cur)
    # horizontale Ausrichtung RIGHT/CENTER: Anker bestimmt den Textrand; hier vereinfacht links
    yy = y
    for ln in lines:
        tx = x
        pt0 = w["points"][0][0] if w["points"] else "TOPLEFT"
        if pt0 in ("TOPRIGHT", "RIGHT", "BOTTOMRIGHT"):
            tx = x + ww - d.textlength(ln, font=font) if w["w"] else x - d.textlength(ln, font=font)
        elif pt0 in ("CENTER", "TOP"):
            tx = x + ww / 2 - d.textlength(ln, font=font) / 2 if w["w"] else x - d.textlength(ln, font=font) / 2
        d.text((tx, yy), ln, fill=col, font=font)
        yy += size * 1.25
img.save(sys.argv[2])
print("OK", sys.argv[2], (int(fw), int(fh)))
