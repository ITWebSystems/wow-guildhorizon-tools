"""Erzeugt GuildHorizon_RaidGuide/Dungeons/<id>.lua aus einer gespeicherten Dungeon-Seite von classicwowforever.com.

Quelle: https://classicwowforever.com/de/dungeons/<id>/  (Guides, Daten und Bilder unter CC BY 4.0, Namensnennung mit Link).
Die Seite enthaelt ein Datenmodell (Bosse, Drops mit nutzbaren Klassen, Item-Details, Quests mit Schritten/Koordinaten) und die
deutschen Texte im gerenderten HTML. Dieses Skript liest beides und schreibt eine Lua-Tabelle (RG.DUNGEONS[id]).

Aufruf (aus dem Repo-Root):
  curl -sL https://classicwowforever.com/de/dungeons/scholomance/ -o /tmp/scholomance.html
  python3 -I tools/make_dungeon_data.py /tmp/scholomance.html scholomance
Nur Standardbibliothek. Item-Eigenschaften (Werte, Voraussetzungen) liegen im Modell nur englisch vor; Bezeichnungen werden mit
den Tabellen unten uebersetzt, freie Effekttexte ("Equip: ...") bleiben englisch.
"""
import html
import json
import re
import sys

STAT_DE = {
    "Stamina": "Ausdauer", "Intellect": "Intelligenz", "Spirit": "Willenskraft", "Strength": "Stärke", "Agility": "Beweglichkeit",
    "Fire Resistance": "Feuerwiderstand", "Nature Resistance": "Naturwiderstand", "Frost Resistance": "Frostwiderstand",
    "Shadow Resistance": "Schattenwiderstand", "Arcane Resistance": "Arkanwiderstand", "Spell Damage": "Zauberschaden", "Spell Crit": "Kritische Zaubertreffer",
}
BIND_DE = {"pickup": "Beim Aufheben gebunden", "equip": "Beim Anlegen gebunden", "quest": "Questgegenstand"}
QUALITY = {1: "common", 2: "uncommon", 3: "rare", 4: "epic"}


def unesc(t):
    return html.unescape(re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "", t))).strip()


def load_model(page):
    pushes = re.findall(r'\.rsc\.push\((".*?")\)</script>', page, flags=re.S)
    rows = [json.loads(p) for p in pushes]
    row = next(r for r in rows if r.startswith("3c:") and '"model"' in r)
    prefix = row[:row.index(":")]
    arr = json.loads(row[row.index(":") + 1:])

    def nav(node, key):
        if isinstance(node, list):
            return node[3] if key == "props" else node[int(key)]
        return node[key]

    def res(o, depth=0):
        if isinstance(o, str) and o.startswith("$" + prefix + ":"):
            n = arr
            for k in o[len(prefix) + 2:].split(":"):
                n = nav(n, k)
            return res(n, depth + 1) if depth < 8 else n
        if isinstance(o, list):
            return [res(x, depth) for x in o]
        if isinstance(o, dict):
            return {k: res(v, depth) for k, v in o.items()}
        return o

    # das Modell haengt unter props.children[3].model
    return res(arr[3]["children"][3]["model"])


def lua(v, ind=0):
    pad = "  " * ind
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v) if isinstance(v, float) else str(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'
    if isinstance(v, list):
        if not v:
            return "{}"
        if all(isinstance(x, (str, int, float, bool)) for x in v) and len(json.dumps(v, ensure_ascii=False)) < 110:
            return "{ " + ", ".join(lua(x) for x in v) + " }"
        return "{\n" + "".join(pad + "  " + lua(x, ind + 1) + ",\n" for x in v) + pad + "}"
    if isinstance(v, dict):
        items = [(k, x) for k, x in v.items() if x is not None]
        if not items:
            return "{}"
        key = lambda k: k if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", k) else "[" + lua(k) + "]"
        if len(json.dumps(dict(items), ensure_ascii=False)) < 110:
            return "{ " + ", ".join(key(k) + " = " + lua(x) for k, x in items) + " }"
        return "{\n" + "".join(pad + "  " + key(k) + " = " + lua(x, ind + 1) + ",\n" for k, x in items) + pad + "}"
    raise TypeError(type(v))


def parse_items(frag):
    """[{id, name, small}] aus einem HTML-Stueck mit dg-item-Eintraegen."""
    out = []
    for m in re.finditer(r'<span class="dg-item">(.*?)</span></span>', frag, flags=re.S):
        part = m.group(1)
        mid = re.search(r'data-game-item="(\d+)"', part)
        nm = re.search(r'class="dg-item-name"[^>]*>([^<]*)</a>', part)
        sm = re.search(r"<small>(.*?)</small>", part, flags=re.S)
        if mid and nm:
            out.append({"id": int(mid.group(1)), "name": unesc(nm.group(1)), "small": unesc(sm.group(1)) if sm else ""})
    return out


def main(path, did):
    page = open(path, encoding="utf8").read()
    model = load_model(page)
    assert model["id"] == did, model["id"]

    cards = {c["id"]: c for c in model["cards"]}
    items = {}     # id -> Item (de Name, Slot/Typ de, Qualitaet, nutzbare Klassen, Karte)
    en_names = {}
    for it in model["loot"] + model["extras"]:
        en_names[it["id"]] = it
    for b in model["bosses"]:
        for it in b.get("drops", []):
            en_names[it["id"]] = it
    for q in model["quests"]:
        for it in q.get("rewards", []):
            en_names[it["id"]] = it

    def add_item(d, de_name=None, small=None):
        iid = d["id"]
        if iid in items:
            if de_name and not items[iid].get("name"):
                items[iid]["name"] = de_name
            return
        icon = re.search(r"/([A-Za-z0-9_]+)\.(?:jpg|png)$", d.get("icon") or "")
        item = {"id": iid, "name": de_name or d["name"], "en": d["name"], "icon": icon.group(1) if icon else None, "q": d.get("quality") or QUALITY.get(cards.get(iid, {}).get("q"), "common"),
                "slot": small if small is not None else "", "level": d.get("level"), "usable": d.get("usable") or None}
        c = cards.get(iid)
        if c:
            card = {}
            if c.get("bind"):
                card["bind"] = BIND_DE.get(c["bind"], c["bind"])
            if c.get("unique"):
                card["unique"] = "Einzigartig"
            if c.get("armor") is not None:
                card["armor"] = c["armor"]
            if c.get("bonusArmor"):
                card["bonusArmor"] = c["bonusArmor"]
            if c.get("dmg"):
                card["dmg"] = c["dmg"]
                card["speed"] = c.get("speed")
                card["dps"] = c.get("dps")
            if c.get("stats"):
                card["stats"] = [[STAT_DE.get(a, a), b] for a, b in c["stats"]]
            if c.get("shares"):
                card["names"] = [STAT_DE.get(a, a) for a, _ in c["shares"]]
            reqs = []
            for r in c.get("req", []):
                r = re.sub(r"^Requires Level (\d+)$", r"Benötigt Stufe \1", r)
                r = re.sub(r"^Requires ([A-Za-z ]+) \((\d+)\)$", r"Benötigt \1 (\2)", r)
                r = re.sub(r"^Classes: ", "Klassen: ", r)
                reqs.append(r)
            if reqs:
                card["req"] = reqs
            if c.get("effects"):
                card["effects"] = c["effects"]
            if card:
                item["card"] = card
        items[iid] = item

    # ---- Bosse (HTML)
    bsec = page[page.index('<ol class="dg-bosses">'):]
    bsec = bsec[:bsec.index("</ol>", bsec.index('id="darkmaster-gandling"')) + 5]
    blocks = re.split(r'(?=<li id="[a-z-]+" class="dg-boss")', bsec)[1:]
    mb = {b["id"]: b for b in model["bosses"]}
    bosses = []
    for blk in blocks:
        bid = re.search(r'<li id="([a-z-]+)"', blk).group(1)
        m = mb[bid]
        roles = [{"role": unesc(r.group(1)), "text": unesc(r.group(2))} for r in re.finditer(r"<li>(?:<img[^>]*>)?<span><strong>(.*?)</strong>(.*?)</span></li>", blk, flags=re.S)]
        drops = parse_items(blk[blk.index('class="dg-drops"'):]) if 'class="dg-drops"' in blk else []
        by_id = {d["id"]: d for d in m.get("drops", [])}
        for d in drops:
            add_item(by_id[d["id"]], d["name"], d["small"])
        bosses.append({
            "n": m["index"], "id": bid, "name": m["name"], "kind": m["kind"], "kindLabel": unesc(re.search(r'class="dg-kind"[^>]*>(.*?)</span>', blk).group(1)),
            "tactic": unesc(re.search(r'class="dg-tactic">(.*?)</p>', blk, flags=re.S).group(1)),
            "roles": roles, "drops": [d["id"] for d in drops],
        })

    # ---- Loot-Tabelle (HTML): Gruppen je Boss und "Ueberall im Dungeon"
    lsec = page[page.index('<div class="dg-loot"'):]
    lsec = lsec[:lsec.index("</div>", lsec.rindex("dg-loot-group")) + 6]
    groups = []
    for g in re.finditer(r'<section class="dg-loot-group"[^>]*><h3[^>]*>(.*?)</h3>(.*?)</section>', lsec, flags=re.S):
        its = parse_items(g.group(2))
        for d in its:
            add_item(en_names[d["id"]], d["name"], d["small"])
        groups.append({"title": unesc(g.group(1)), "items": [d["id"] for d in its]})
    class_counts = {k: v for k, v in model["classCounts"].items()}

    # ---- Quests (HTML)
    qsec = page[page.index('<div class="dg-qs-group">'):]
    arts = re.split(r'(?=<article id="quest-\d+" class="dg-qs")', qsec)[1:]
    quests = []
    for art, mq in zip(arts, model["quests"]):
        art = art[:art.index("</article>")]
        meta = [unesc(x) for x in re.findall(r"<span>(.*?)</span>", re.search(r'class="meta-line dg-quest-meta">(.*?)</p>', art, flags=re.S).group(1))]
        steps = []
        for li in re.finditer(r'<li data-kind="(\w+)"><span class="dg-qs-mark"[^>]*>(.*?)</span><div class="dg-qs-step">(.*?)</div></li>(?=<li data-kind=|</ol>)', art[art.index('class="dg-qs-steps"'):], flags=re.S):
            body = li.group(3)
            st = {"kind": li.group(1), "mark": unesc(li.group(2)), "title": unesc(re.search(r"<strong>(.*?)</strong>", body, flags=re.S).group(1))}
            p = re.search(r"</strong><p>(.*?)</p>", body, flags=re.S)
            if p:
                st["text"] = unesc(p.group(1))
            w = re.search(r'class="dg-qs-where">(.*?)<b>(.*?)</b>', body, flags=re.S)
            if w:
                st["where"] = unesc(w.group(1)); st["coords"] = unesc(w.group(2))
            bo = re.search(r'<a[^>]*class="dg-qs-boss"[^>]*><span class="dg-num-sm">(\d+)</span>(.*?)</a>', body, flags=re.S)
            if bo:
                st["boss"] = int(bo.group(1))
            qi_ = re.search(r'class="dg-qs-item">.*?data-game-item="(\d+)"[^>]*></a>(.*?)</span>', body, flags=re.S)
            if qi_:
                st["item"] = {"id": int(qi_.group(1)), "name": unesc(qi_.group(2))}
            steps.append(st)
        foot = re.search(r'<footer class="dg-qs-rewards">(.*?)</footer>', art, flags=re.S)
        rewards, label, rep = [], None, []
        if foot:
            f = foot.group(1)
            lb = re.search(r'class="dg-qs-label">(.*?)</span>', f)
            label = unesc(lb.group(1)) if lb else None
            for d in parse_items(f):
                add_item(en_names[d["id"]], d["name"], d["small"])
                rewards.append(d["id"])
            rep = [unesc(x) for x in re.findall(r'class="dg-qs-rep">(.*?)</p>', f, flags=re.S)]
        start = mq["start"]
        quests.append({
            "id": mq["id"], "name": mq["name"], "faction": mq["faction"], "factionLabel": meta[0], "level": mq["level"], "minLevel": mq["minLevel"],
            "meta": meta[1:], "note": unesc(re.search(r'class="dg-qs-note">(.*?)</p>', art, flags=re.S).group(1)),
            "giver": start["name"], "giverZone": start["zone"], "giverX": start["x"], "giverY": start["y"],
            "steps": steps, "rewardLabel": label, "rewards": rewards, "rep": rep,
        })
    # Quest-Geber je Zone (aus dem HTML-Block "Nimm diese an")
    pick = []
    psec = page[page.index('<div class="dg-pickups">'):page.index('<div class="dg-qs-group">')]
    for li in re.finditer(r'<li class="dg-pickup">(.*?)</ol></li>', psec, flags=re.S):
        zone = unesc(re.search(r"<figcaption><a[^>]*>(.*?)</a>", li.group(1)).group(1))
        for g in re.finditer(r'<li><span class="dg-qs-mark"[^>]*>\d+</span><span><a[^>]*>(.*?)</a><small>(.*?)</small>', li.group(1), flags=re.S):
            pick.append({"zone": zone, "quest": unesc(g.group(1)), "giver": unesc(g.group(2))})

    # ---- Eingang / Vorbereitung / Hinweise (deutscher Text aus dem HTML)
    lines = [l.strip() for l in html.unescape(re.sub(r"<[^>]+>", "\n", re.sub(r"<script.*?</script>|<style.*?</style>", "", page, flags=re.S))).split("\n") if l.strip()]

    def after(marker, n=1, start=0):
        i = lines.index(marker, start)
        return lines[i + 1:i + 1 + n]

    i0 = lines.index(f"So kommst du zum Eingang der {model['name']}")
    summary = lines[i0 + 1]
    routes = []
    j = i0 + 2
    for faction in ("Allianz", "Horde"):
        k = lines.index(faction, j)
        title = lines[k + 1]
        steps = [lines[k + 3], lines[k + 5], lines[k + 7]]
        routes.append({"faction": faction, "title": title, "steps": steps})
        j = k + 8
    ip = lines.index("Bevor du losziehst")
    prep = []
    k = ip + 1
    while not lines[k].endswith("Bosse") or lines[k][:1].isalpha():
        if lines[k] in ("14 Bosse",) or re.match(r"^\d+ Bosse$", lines[k]):
            break
        prep.append({"title": lines[k], "text": lines[k + 1]})
        k += 2
    lead = lines[lines.index(f"WoW Forever {model['name']} Guide: Quests, Loot und Eingang", 5) + 1]
    note_i = lines.index("Was sich ändern kann")
    loot_note = lines[note_i - 1]
    unconfirmed = lines[note_i + 1:note_i + 4]
    qi = lines.index("Quellen & Hinweise")
    sources_text = lines[qi + 1]
    credit = next(l for l in lines if l.startswith("Ladebildschirm ©"))
    srcs = []
    wl = [i for i in range(qi, len(lines)) if lines[i].startswith("Wowhead Forever:")]
    for s, i in zip(model["sources"], wl):
        srcs.append({"title": lines[i], "url": s["url"], "coverage": lines[i + 1]})

    siblings = []
    base = lines.index("Maraudon")   # Liste der Dungeons: Name, Min, "–", Max (vier Zeilen je Eintrag), gleiche Reihenfolge wie im Modell
    for k, sb in enumerate(model["siblings"]):
        siblings.append({"id": sb["id"], "name": lines[base + 4 * k], "min": sb["min"], "max": sb["max"], "current": sb["current"]})

    data = {
        "id": did, "name": model["name"], "lead": lead, "min": model["min"], "max": model["max"], "zone": lines[lines.index("Westliche Pestländer")],
        "updated": model["updated"], "questsChecked": model["questsChecked"], "url": f"https://classicwowforever.com/de/dungeons/{did}/",
        "entrance": {"summary": summary, "routes": routes, "prep": prep, "zoneX": round(model["zoneMap"]["x"], 1), "zoneY": round(model["zoneMap"]["y"], 1),
                     "zoneName": lines[lines.index("Westliche Pestländer")]},
        "bosses": bosses, "lootGroups": groups, "classCounts": class_counts, "lootNote": loot_note, "unconfirmed": unconfirmed,
        "quests": quests, "pickups": pick, "sourcesText": sources_text, "sources": srcs, "credit": credit,
        "items": [items[k] for k in sorted(items)], "siblings": siblings,
    }
    out = ("-- Daten des Dungeon-Guides " + model["name"] + " (erzeugt mit tools/make_dungeon_data.py, nicht von Hand aendern).\n"
           "-- Quelle: " + data["url"] + " (Classic WoW Forever, CC BY 4.0; Stand der Seite " + model["updated"] + ").\n"
           "-- Bosse, Beute und Karte stammen aus Classic und wurden von der Quelle mit Wowhead Forever abgeglichen; NOT VERIFIED im Spiel.\n"
           "local _, RG = ...\n\nRG.DUNGEONS = RG.DUNGEONS or {}\nRG.DUNGEONS." + did.replace("-", "_") + " = " + lua(data) + "\n")
    target = f"GuildHorizon_RaidGuide/Dungeons/{did}.lua"
    open(target, "w", encoding="utf8").write(out)
    print("ok", target, len(bosses), "Bosse", len(quests), "Quests", len(items), "Items", len(groups), "Lootgruppen", len(out), "Bytes")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
