# Oberfläche: Themes, Rollen, Komponenten

Stand 0.24.0. Gilt für das Hauptfenster, die Würfel-Karten und die Zusatz-Addons (sie nutzen `GuildHorizonAPI.GetUI()`).
Im Forever-Client **nicht verifiziert** (nur Mock-Tests und Bildmontagen, siehe `CHANGELOG.md`).

## Grundsätze
- Warcraft-Fantasy, kein Web-Look: dunkles Metall, Gold, eckige Flächen (Radius 3–6), feine Trennlinien.
- Das vorhandene Hintergrundbild (`Media/bg_horde.tga`, `bg_allianz.tga`) bleibt unverändert; Flächen darüber sind halbtransparent.
- **Farben nur in `Theme.lua`.** Komponenten fragen Rollen ab (`UI.COLORS[rolle]`, `surface(..., "rolle")`) und registrieren Neufärbung über `UI.reg`. Ein Themewechsel färbt alles sofort um.
- Zwei Themes, gleiche Struktur: Allianz und Horde (dazu „Auto“). Es gibt keine doppelten Implementierungen.

## Farbrollen
| Rolle | Bedeutung | Allianz | Horde |
| --- | --- | --- | --- |
| `bg` | Hauptfenster, eingelassene Felder | `#101820` | `#17100F` |
| `panel` / `panel2` | Flächen / sekundäre Flächen | `#17232D` / `#1E303D` | `#241715` / `#33201D` |
| `hover` | erhöhte Fläche | `#263B49` | `#402823` |
| `line` | Hauptrahmen, Trennlinien | `#405666` | `#634039` |
| `gold` / `goldHi` | Primär- / Hellgold (Rahmen, Überschriften, aktiv) | `#C6A15B` / `#E2C47D` | `#B98C49` / `#D9AC60` |
| `accent` / `accentLight` / `accentDark` | Fraktionsfarbe, hell (Hover), dunkel | `#3C78B5` / `#77A9D6` / `#2B5683` (abgeleitet) | `#A63C35` / `#C95B52` (abgeleitet) / `#712A28` |
| `text` / `textSecondary` / `textMuted` | Haupt-, Neben-, gedämpfter Text | `#E9E4D8` / `#A9B2B9` / `#747F88` | `#E9E0D5` / `#B5A49A` / `#81736D` |

Abgeleitete Rollen: `accentHi` = `goldHi`, `muted` = `textSecondary`, `dim` = `textMuted`, `goldDim` (Fensterrahmen), `accentDim`, `onAccent`, `doneBg`, `bone`.
Statusfarben (`ok`, `warn`, `err`, `idle`) sind in beiden Themes gleich. Klassen-, Qualitäts- und Spielfeldfarben bleiben fest.

## Maße
Rahmen Fenster 2 px, Trennlinien 1 px, Radien in `UI.R` (`window` 6, `panel` 5, `tab` 4, `button`/`small` 3), Panel-Innenabstand 12–18, Abstände 6–12.

## Komponenten (`UI.lua`)
| Komponente | Zustände |
| --- | --- |
| `UI.Button(parent, text, w, h, style, onclick)` | normal, hover, pressed, aktiv (`SetActive`), deaktiviert (`SetDisabled`); `style` `true`/`"primary"`/`"danger"` = Fraktionsfarbe mit Goldrand |
| `UI.Switch(parent, get, set)` | aus (dunkle Mulde) / an (Fraktionsfarbe, Goldrand, Goldknopf), hover |
| `UI.Checkbox(parent, get, set)` | aus / an (goldener Haken), hover (bisher auf keiner Seite genutzt) |
| `UI.Slider(...)` | Fraktionsfüllung, goldener Regler, hover/Ziehen heller |
| `UI.card`, `UI.surface`, `UI.nine` | eckige Flächen mit Rand; `card` mit feinem Leuchten unten |
| `UI.divider(parent, x, y)` | goldene Trennlinie (`Media/divider.tga`) |
| `UI.Ornaments(frame)` | vier Zierecken je Fraktion (`Media/orn_<art>.tga`), Maus geht hindurch |
| Reiter (`navItem`) | Fraktionsleiste links, goldener Unterstrich bei aktiv, feine Trennlinie sonst |

Nicht vorhanden: ein Dropdown (wird im Addon nicht gebraucht; Auswahl über Knopfgruppen wie „Faction Theme“).

## Grafiken neu erzeugen
- `python3 tools/make_ornament.py` → `orn_allianz.tga`, `orn_horde.tga`, `divider.tga`, `check.tga` (weiß mit Alpha, werden eingefärbt).
- `python3 tools/make_round.py` → abgerundete Flächen `r2…r15.tga`, Ringe `e2…e15.tga`.
- `python3 tools/make_roll.py` → Kartenrahmen der Würfel-Karten.
- Vorschau ohne Spiel: `lua5.1 tests/dump_ui.lua > ui.json && python3 tests/render_ui.py ui.json out.png` (nur Layout, Texturen als Platzhalter).

## Neues Theme-Farbfeld hinzufügen
Rolle in `Theme.lua` (`build`) ergänzen, in beiden Themes setzen, in der Komponente über `C.<rolle>` verwenden; der Test „gleiche Rollen in beiden Themes“ schlägt sonst fehl.
