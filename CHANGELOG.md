# Changelog

Format nach [Keep a Changelog](https://keepachangelog.com/de/), Versionierung nach SemVer.

## [0.1.19] – 2026-12-18
### Hinzugefügt
- Test: Bank-Charaktere unter Vorname/Vollname zusammengeführt (Addon 0.39.3).

## [0.1.18] – 2026-12-15
### Hinzugefügt
- Tests: Abklingzeiten (Addon 0.39.0).

## [0.1.17] – 2026-12-14
### Hinzugefügt
- Tests: Sammelberufe, Knopf „Alle Berufe“ (Addon 0.38.0).

## [0.1.16] – 2026-12-14
### Hinzugefügt
- Test: Kategorien beim Stöbern (Addon 0.37.2).

## [0.1.15] – 2026-12-14
### Hinzugefügt
- Tests: Zusammenführen von Namensanfang/Vollname, Haupt-/Nebenberufe, Stöbern je Beruf (Addon 0.37.0).

## [0.1.14] – 2026-12-14
### Hinzugefügt
- Test für Rezept-Symbole, Materialien und Fundort (Addon 0.36.0); `api-compatibility.md` um die Material-APIs ergänzt (unverified).

## [0.1.13] – 2026-12-14
### Hinzugefügt
- Tests für Berufe (Addon 0.35.0: Lesen, Teilen, Suche, `/ghs`, Reiter), Sounds (0.34.0), Fensterposition und Würfel-Feed-Position; Doku `api-compatibility.md` und Prüfliste um Berufe ergänzt.

## [0.1.12] – 2026-12-11
### Hinzugefügt
- Test: Würfel-Protokoll `roll_log` (Addon 0.33.2).

## [0.1.11] – 2026-12-11
### Geändert
- Keine Teständerung; Bestandstests für Addon 0.33.1 grün.

## [0.1.10] – 2026-12-11
### Geändert
- Test „hoher Stapel“ an die kompakten Würfel-Karten (Addon 0.33.0) angepasst (Bildschirmhöhe 400).

## [0.1.9] – 2026-12-08
### Geändert
- Keine neuen Tests; Bestandstests für Addon 0.32.3 laufen grün.

## [0.1.8] – 2026-12-08
### Hinzugefügt
- Addon-Test: geheime Chat-Werte werden verworfen (0.32.2).

## [0.1.7] – 2026-12-08
### Hinzugefügt
- Addon-Tests: Gildenbank bleibt bei leerer Lesung/unbekanntem Gildennamen erhalten (0.32.1).

## [0.1.6] – 2026-12-07
### Hinzugefügt
- Addon-Tests für die Sortierung der Mitglieder-Liste (0.32.0).

## [0.1.5] – 2026-12-07
### Hinzugefügt
- Test: direkt gelooteter Gegenstand erzeugt keinen Würfel-Ablauf (Addon 0.31.1).

## [0.1.4] – 2026-12-07
### Geändert
- Tests für die Weltkarte entfernt, Test für das Verschwinden der Markierungen ergänzt (Addon 0.31.0); Doku-Hinweise.

## [0.1.3] – 2026-12-07
### Hinzugefügt
- Tests für Würfel-Sitzungen (Addon 0.30.0), API-Tabelle und manuelle Testliste (Punkt 95) ergänzt.

## [0.1.2] – 2026-12-07
### Geändert
- Addon-Test an Addon 0.29.5 angepasst: Kampflog-Ereignis wird nicht mehr registriert; der Kill-Test registriert es von Hand.

## [0.1.1] – 2026-12-07
### Geändert
- Die Addon-Repos haben die `.toc` jetzt an der Wurzel (ohne Unterordner). Neu: `stage.sh` erzeugt `../_stage/` mit Symlinks `GuildHorizon*` → Repos; `run-tests.sh` und alle Skripte laufen von dort. Test-Fallback für das Hauptaddon ist der Staging-Ordner.

## [0.1.0] – 2026-12-07
### Hinzugefügt
- Neues Repo: Mock-Tests, Hilfsskripte und Entwickler-Doku aus den Addon-Repos (`wow-guildhorizon-addon` 0.29.2, `…-raidcoverage` 0.2.0, `…-raidguide` 0.2.2) ausgelagert; die Historie bleibt in den jeweiligen Addon-Repos.
- `run-tests.sh` führt die Tests aller drei Addons aus.
### Geändert
- Test- und Vorschau-Skripte (`dump_*.lua`, `test_addon.lua`) finden ihre Module relativ zum Skript, nicht mehr relativ zum Arbeitsverzeichnis; ausgeführt wird weiter im Ordner des Addon-Repos.
