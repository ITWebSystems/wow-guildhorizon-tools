# GuildHorizon – Werkzeuge

Entwicklungswerkzeuge für die GuildHorizon-Addons: **Mock-Tests, Hilfsskripte (Grafiken, Daten) und Entwickler-Doku**.
Die Addon-Repos selbst enthalten bewusst nur das Addon, damit der automatische Packer (Release-ZIP) nichts davon mitnimmt.

| Ordner hier | gehört zu | Inhalt |
| --- | --- | --- |
| `addon/` | [wow-guildhorizon-addon](https://github.com/ITWebSystems/wow-guildhorizon-addon) | `tests/` (Harness, Mock-Tests, UI-Vorschau), `tools/` (Medien-Generatoren), `docs/` (API-Kompatibilität, manuelle Testliste, UI-Design), `.luacheckrc` |
| `raidcoverage/` | [wow-guildhorizon-raidcoverage](https://github.com/ITWebSystems/wow-guildhorizon-raidcoverage) | `tests/`, `tools/` |
| `raidguide/` | [wow-guildhorizon-raidguide](https://github.com/ITWebSystems/wow-guildhorizon-raidguide) | `tests/`, `tools/` (u. a. Dungeon-Datenimport) |

## Einrichtung

Alle Repos liegen nebeneinander in einem Ordner. In den Addon-Repos liegt die `.toc` **direkt an der Wurzel** (Repo = Addon, kein Unterordner), die Tests und Skripte erwarten aber Ordner mit dem Addon-Namen. `stage.sh` legt deshalb neben den Repos den Ordner `_stage/` mit Symlinks an (`GuildHorizon` → `wow-guildhorizon-addon` usw.); alles wird dort gestartet.

```
WoW-Guild-Addon/
├── wow-guildhorizon-addon/        (GuildHorizon.toc im Wurzelverzeichnis)
├── wow-guildhorizon-raidcoverage/
├── wow-guildhorizon-raidguide/
├── wow-guildhorizon-tools/        ← dieses Repo
├── _stage/                        ← von stage.sh erzeugt (Symlinks, nicht in Git)
└── assets/                        ← Bildquellen (nicht in Git)
```

## Tests

```bash
./run-tests.sh                 # alle drei (Lua 5.1 nötig: lua5.1)
./run-tests.sh raidguide       # nur eins
```

`GH_MAIN=<Ordner mit GuildHorizon/>` überschreibt den Pfad zum Hauptaddon für die Zusatz-Addons. Von Hand (Vorschau, Pillow nötig):

```bash
cd "$(./stage.sh)"
lua5.1 ../wow-guildhorizon-tools/addon/tests/test_addon.lua
TAB=2 lua5.1 ../wow-guildhorizon-tools/addon/tests/dump_ui.lua > ui.json \
  && python3 ../wow-guildhorizon-tools/addon/tests/render_ui.py ui.json out.png
```

Die Mock-Tests ersetzen **keinen** Test im Spiel. luacheck (`addon/.luacheckrc`) ist nicht installiert und wurde nicht ausgeführt.

## Hilfsskripte

Ebenfalls aus `_stage/` starten (sie schreiben nach `GuildHorizon*/Media/` bzw. `…/Dungeons/`), z. B. `python3 ../wow-guildhorizon-tools/addon/tools/make_bg.py`. Bildquellen werden standardmäßig in `../assets/img/` gesucht.

## Versionierung

Eigene SemVer-Version in `VERSION`, Änderungen in [CHANGELOG.md](CHANGELOG.md). Das Repo wird nicht ausgeliefert und nicht als Addon verpackt.
