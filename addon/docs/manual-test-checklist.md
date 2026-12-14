# Manuelle Testcheckliste – Forever-Client (Addon 0.1.0)

Status: **offen** – das Addon ist nur mit Mocks getestet. Ergebnisse mit Datum, Build, OS eintragen. Bereits per Dump geprüft: `GetBuildInfo`, `GetGuildRosterInfo(4)`, `C_Map`-Position (siehe `api-compatibility.md`).

## Installation
**Nach dem Kopieren WoW komplett beenden und neu starten** (bei Wine/Proton auch den Wine-Prozess; ein `/reload` scannt den Ordner `AddOns` nicht neu). Erst dann erscheint das Addon in der Liste.

1. Ordner `GuildHorizon/` nach `<WoW>/_forever_/Interface/AddOns/GuildHorizon/` kopieren (Linux: im Wine-/Proton-Prefix; Pfad notieren).
2. Im Charaktermenü „AddOns“: **GuildHorizon** aktivieren (Interface 16001 = Client-Version, sollte nicht „veraltet“ sein).
3. Alte Probe-Datei (`GuildHorizon.lua` vom Probe-Addon) kann bleiben, wird automatisch migriert.

## Tests im Spiel
**Punkt 0 – Lebenszeichen:** Beim Einloggen muss im Chat stehen: `GuildHorizon: v0.2.1 geladen - /gh help …`. Fehlt das, ist das Addon nicht aktiv (AddOns-Menü prüfen) oder bricht beim Laden ab: dann `/console scriptErrors 1`, `/reload` und die rote Fehlermeldung notieren. Steht in der Datei nur `GuildHorizonDB = nil`, wurde das Addon in dieser Sitzung nicht geladen – häufigste Ursache: WoW nach dem Kopieren nicht neu gestartet (Praxistest 2026-11-15: `AddOns.txt` enthielt `GuildHorizon` nicht).

| # | Schritt | Erwartung | Ergebnis |
| --- | --- | --- | --- |
| 1 | `/console scriptErrors 1`, einloggen | keine Lua-Fehler | |
| 2 | `/gh help` | Befehlsliste | |
| 2a | `/gh` | Fenster mit **Logo**, Status, Schaltern öffnet sich; Fenster ziehen, `ESC` schließt | |
| 2b | Minimap: Symbol mit Logo sichtbar? Linksklick = Fenster, Rechtsklick = Scan, ziehen verschiebt es | | 
| 2c | Im Fenster: „Jetzt scannen“, Schalter Position/Notizen/Minimap umlegen, „Status im Chat“, „Hilfe“ | | 
| 2d | Addon-Liste (Charakterauswahl → AddOns): GuildHorizon-Logo als Symbol? | |
| 3 | `/gh probe` | „API-Prüfung: n von 22 vorhanden“, Events registriert – **Ausgabe notieren** | |
| 4 | `/dump UnitName("player")` und `/dump UnitFullName("player")` | voller Name oder nur Vorname? | |
| 5 | `/dump GetRealmName()` und `/dump GetNumGuildMembers()` | Wert notieren | |
| 6 | ~10 s nach Login: `/gh status` | Snapshot #n, Roster: Anzahl > 0 | |
| 7 | `/gh scan` | „Scan fertig: N Roster-Einträge“ | |
| 8 | `/gh privacy`, `/gh privacy position off`, danach `/gh status` | Position „keine“ | |
| 9 | `/gh privacy position on` | wieder aktiv | |
| 10 | Zone wechseln (offene Welt, Stadt, **Instanz/Dungeon**), `/gh scan`, `/gh status` | Position Karte/„keine“ ohne Fehler | |
| 11 | `/reload` | Datei `…/WTF/Account/<ACCOUNT>/SavedVariables/GuildHorizon.lua` aktualisiert | |
| 12 | Datei öffnen und prüfen | enthält `snapshot` mit `guild_roster`, **keine** Offiziersnotiz (suche nach deinem Offiziersnotiz-Text!) | |
| 13 | Companion: `guildhorizon-sync scan` bzw. GUI „Jetzt synchronisieren“ | Datei gültig, Upload ok | |
| 14 | Web/Datenbank prüfen | Mitglieder, Notizen, Berufe sichtbar | |
| 15 | Gilde verlassen/ohne Gilde testen (falls möglich) | kein Fehler, kein Roster | |
| 16 | Abmelden, erneut einloggen | neue Revision, kein altes Roster | |

## Zusatz 0.4.0: Gildenruhm und neue Oberfläche
| # | Schritt | Erwartung | Ergebnis |
| --- | --- | --- | --- |
| 20 | Charakter **ohne Gilde** einloggen, `/gh status`, `/gh scan` | „Keine Gilde – Addon ruht“; Datei bekommt **keinen** neuen Snapshot | |
| 21 | Mit Gildencharakter: `/gh` → Reiter Übersicht, Gildenruhm, Einstellungen, Info | alle vier Reiter, Symbole sichtbar (kein grünes Quadrat) | |
| 22 | Reiter „Info“ | Verfügbarkeit Kampflog / Einzahlung / Einladung / Addon-Nachrichten; **Foto/Text notieren** | |
| 23 | 10 Monster erlegen, `/gh status` | „Monster“ steigt um 10 | |
| 24 | Gold erhalten (z. B. Quest), Gold ausgeben | „Gold gesammelt“ steigt nur bei Zunahme; Besitz-Erfolge nach Stand | |
| 25 | Gildenbank: Gold einzahlen | „Einzahlungen“ steigt um den Betrag | |
| 26 | Jemanden einladen, der annimmt (nach Roster-Update, ggf. `/gh scan`) | „Aufnahmen“ +1 | |
| 27 | Levelaufstieg | Level wird übernommen; Klassenübersicht | |
| 28 | Einstellungen: Schalter umlegen, `/reload`, wieder öffnen | Zustand bleibt | |
| 29 | Chat-Meldung bei neu freigeschaltetem Erfolg | Zeile „Erfolg freigeschaltet: …“ | |
| 30 | 0.4.1: Fenster öffnen – modern, Schrift sauber (Info-Reiter nennt die Schrift), keine Überlappungen; Fenstergröße Klein/Groß | | |
| 31 | Gildenruhm: Kategorien links anklicken, Mausrad, leere Kategorien (PvP) | Hinweistext | |
| 32 | Einen Gegner töten, der **Ruf oder Ehre** gibt; `/gh probe` oder Info-Reiter: Kampf-Diagnose | „eigene Kills“ und „gezählt“ steigen; bei Gegnern ohne Ruf/Ehre nur „eigene Kills“ | |
| 34 | 0.4.2: Gildenruhm öffnen – Kategorie-Baum links **sofort** mit Beschriftung (vorher erst nach Größenwechsel) | | |
| 35 | Einstellungen → Farbschema: alle Farben probieren, „Automatisch“ | Fenster, Schalter, Balken, Minimap-Symbol wechseln sofort die Farbe | |
| 36 | Seitenleiste: Symbole sichtbar, Untertitel (Status, Punkte, Schema, Version) | | |
| 37 | 0.4.3: Gegner mit **Ruf oder Ehre** töten; Info-Reiter prüfen | „Kill-Zeilen“ und „Kills gesehen“ steigen, bei Ruf/Ehre auch „gezählt“; unten steht das liefernde Chat-Ereignis | |
| 38 | Gegner ohne Ruf töten, Einstellung „Nur Gegner mit Ruf oder Ehre zählen“ aus | jeder Kill zählt | |
| 39 | `/gh log`, einen Gegner töten, Ausgabe notieren (Ereignisname + Text) | zeigt, über welches Ereignis die Kill-Zeile kommt | |
| 40 | Fenstergröße-Regler ziehen, loslassen; `-`/`+` | Größe ändert sich beim Loslassen stufenlos (60–160 %) | |
| 33 | Gemeinschafts-Erfolge bei 21 Mitgliedern | „Willkommen“ und „Gemeinschaft“ erreicht (nach Roster-Scan) | |
| 41 | In einer Gruppe mit Bedarf/Gier-Beute: Maus über Bedarf/Gier/Symbol im Würfelfenster, nachdem andere gewählt haben | Tooltip zeigt zusätzlich „GuildHorizon · Wer hat gewählt?“ mit Namen je Wahl | |
| 42 | Danach `/gh wuerfel`; bei Fehlschlag `/gh log` während eines Wurfs (Ereignisname + Text der Roll-Zeilen notieren) | Würfe gelistet; sonst liefert das Protokoll den Wortlaut | |
| 43 | Einstellungen › Banner & Würfel › „Test-Banner“ | Banner mit Symbol, Titel, Punkten erscheint ca. 5 s, Ton (falls an) | |
| 44 | „Anzeigen verschieben“: Banner und Würfel-Feed ziehen, erneut klicken, `/reload` | Positionen bleiben; „Positionen zurücksetzen“ stellt die Standardorte her | |
| 45 | Würfeln in einer Gruppe (Würfel-Feed an) | Feed-Fenster zeigt live die Wahlen, blendet nach ca. 25 s aus; Reiter „Würfel“ zeigt den Wurf nach Abschluss mit Gewinner und Datum | |
| 46 | Reiter „Übersicht“ › „Fast geschafft“ | drei begonnene Erfolge mit Prozent; Klick öffnet die Detailansicht | |
| 47 | `/gh wurftest` und echter Gruppenwurf (grün/blau/lila/orange) | Karten mit Symbol, Qualitätsfarbe, Balken, Zählern Würfel/X/Münze; Maus über Symbol = Tooltip; weiße/graue Gegenstände erscheinen nicht; Würfel-/X-/Münz-Symbole sichtbar (sonst Pfad ungültig) | |
| 48 | Gruppenwurf mit eigenem Fenster („Blizzard-Würfelfenster ersetzen“ an) | Blizzard-Fenster erscheint nicht; Karte mit Rahmen, Knöpfen Würfel/Münze/X; Klick würfelt wirklich; nicht erlaubte Wahl abgedunkelt mit Grund im Tooltip; BoP-Bestätigung erscheint; Karte verschiebbar | |
| 49 | dieselbe Prüfung mit Option aus | Blizzard-Fenster erscheint normal | |
| 50 | Farbschema Horde, Allianz, Gold, Smaragd, Arkan (Spiel vorher komplett neu starten), jeweils `/gh wurftest` | Horde/Allianz: farbiges Fensterbild und Fraktionsrahmen an den Karten; übrige Schemata: neutraler Rahmen; Karten überall dunkel-rauchig, Namen lesbar; Rahmen-Enden ohne sichtbare Naht | |
| 51 | Reiter „Spiele“ › Tetris: Spiel starten, Pfeiltasten und Leertaste benutzen | Stein bewegt/dreht sich, Leertaste lässt ihn sofort fallen; Charakter läuft/springt nicht; Chat-Eingabe reagiert nicht; Esc pausiert und gibt die Tasten frei | |
| 52 | Während Tetris: anderen Reiter wählen / Fenster schließen | Spiel pausiert, Charakter lässt sich wieder steuern | |
| 53 | Bestenliste mit zwei Accounts/Gildenmitgliedern mit dem Addon (je eine Runde spielen, „Liste aktualisieren“) | Beide Namen mit Punkten erscheinen; ohne Addon-Nachrichten-API Hinweis „keine Addon-Nachrichten“ (dann `/gh probe` senden) | |
| 54 | Reiter „Würfel“: Zeile anklicken, Mouseover am Symbol, Shift+Klick | Zeile wird markiert, rechts Detailkarte mit Wahlen; Mouseover am Symbol zeigt den Gegenstand; Shift+Klick fügt den Link in den Chat ein; Symbole auch bei alten Einträgen sichtbar | |
| 55 | Charakter ohne Gilde: Fenster öffnen, alle Reiter durchklicken | Übersicht, Gildenruhm, Würfel, Spiele verdeckt mit „Keine Gilde“; keine Mitgliederzahl; Einstellungen/Info nutzbar; Blizzard-Würfelfenster bleibt aktiv | |
| 56 | Info › Credits | Gruppen aus `Credits.lua`; neuer Name in der Datei erscheint nach /reload | |
| 84 | RaidCoverage: Ordner `GuildHorizon_RaidCoverage` neben `GuildHorizon` kopieren, Client neu starten; AddOn-Liste prüfen (RaidCoverage erscheint, GuildHorizon als Pflicht); im GuildHorizon-Fenster Knopf „RaidCoverage laden“ klicken; Plätze belegen (Mitglied, Platzhalter, Skillung, Rechtsklick), Raidgröße 5/10/20/40, alle vier Reiter und Tooltips; `/reload`: Plan bleibt, Fenster lädt automatisch nach; GuildHorizon in der AddOn-Liste deaktivieren | Logo/Fenster erscheinen im GuildHorizon-Stil, Knopf wechselt auf „öffnen“, Wertung und Fehlt-Liste ändern sich passend, Plan wird gemerkt; ohne GuildHorizon lässt sich RaidCoverage nicht laden; Abweichungen (Namen, Buffs, Layout, Knopf-Text) notieren | |
| 85 | RaidGuide: Ordner `GuildHorizon_RaidGuide` neben `GuildHorizon` kopieren, Client neu starten; im GuildHorizon-Fenster Knopf „RaidGuide laden“; „Abspielen“, Pause, „Von vorn“, Tempo, Zeitleiste ziehen, Phasenknöpfe, „Das tötet dich“-Knöpfe; Klasse/Job wechseln, Reiter „Klassen“ und „Gilde“, „Mein Charakter“; `/ghrg magier`; `/reload` | Fenster im GuildHorizon-Stil, Figuren bewegen sich weich (ohne Ruckeln), „Du“-Ring folgt dem gewählten Job, Gefahrenflächen/Feuerball/Furcht erscheinen zu den Zeiten (Fireball 0:15, Deep Breath 0:17, Eruption 0:25), Zeitleiste lässt sich ziehen, Auswahl bleibt nach `/reload`; Abweichungen (Darstellung, Performance, Texte, Raumform) notieren | |
| 86 | RaidGuide Dungeons: Knopf „Dungeons“ in der Kopfzeile, Liste links, Scholomance: Kapitel Eingang/Bosse/Quests/Loot/Hinweise; Boss wählen, Drops blättern; Quests filtern (Allianz/Horde), Schritte blättern; Loot nach Klasse filtern, Tooltip über einen Gegenstand; `/ghrg dungeons`, `/reload` | Gegenstandssymbole sichtbar, Maus auf einen Gegenstand zeigt den echten Blizzard-Tooltip plus grüne Gildenzeile (sonst Ersatz-Tooltip), Shift-Klick fügt den Link in den Chat ein, Schrift gut lesbar; Klassenkürzel erscheinen farbig (keine rohen `\|cff…`-Codes), Texte passen in die Felder (nichts abgeschnitten/überlagert), Tooltips lesbar, Zahlen je Klasse (Druide 43 … Krieger 40), Auswahl bleibt nach `/reload`; Abweichungen notieren | |
| 83 | Beute-Hinweis (bei Fehlschlag `/gh beutestatus` ausführen und Ausgabe notieren): Einstellungen › Banner & Würfel › „Test-Beute“ (oder `/gh beutetest`), dann „Anzeigen verschieben“, Vorschau ziehen, fertig; echten Gegenstand per Würfel/Drop erhalten; mehrere Hinweise kurz hintereinander; Schalter „Beute-Hinweis im Addon-Stil“ aus und an | Hinweis erscheint am gemerkten Ort in Addon-Optik (Qualitätsfarbe), stapelt sich ohne Überlappung, bleibt nach `/reload`; aus = Blizzard-Optik am Standardort; wenn Blizzard-Grafik/Glanz noch durchscheint oder der Hinweis nicht folgt: Feldnamen in `Alerts.lua` (`A.ART`) anpassen | |
| 82 | Tetris: Pfeil links/rechts bzw. runter gedrückt halten, loslassen, beide Richtungen wechseln; Alt-Tab/Pause währenddessen | Stein gleitet nach kurzer Verzögerung gleichmäßig und stoppt sofort beim Loslassen, kein Doppelschritt beim ersten Druck, Gleiten hört bei Pause/Fokusverlust auf; Verzögerung ggf. in `GamesUI.lua` (`REPEAT`) anpassen | |
| 81 | Makros › Hexer: alle vier Reiter durchblättern, je 2–3 Makros benutzen (deutscher und englischer Client), z. B. Furcht aufs Mouseover, Dämon beschwören, Fluch-Auswahl, Gesundheitsstein | Zauber/Gegenstände werden gefunden, deutsche Namen stimmen (Abweichungen in `Macros.lua` korrigieren) | | |
| 80 | Makros › Schamane: alle vier Reiter durchblättern, je 2–3 Makros benutzen (deutscher und englischer Client), z. B. Erdschock aufs Mouseover, Totem-Taste, Waffenverzauberung, Welle der Heilung | Zauber/Totems werden gefunden, deutsche Namen stimmen (Abweichungen in `Macros.lua` korrigieren) | | |
| 79 | Makros › Schurke: alle vier Reiter durchblättern, je 2–3 Makros benutzen (deutscher und englischer Client), z. B. Kopfnuss aufs Mouseover, Verstohlenheit, Finisher-Taste, Gift auftragen | Zauber und Gegenstände werden gefunden, deutsche Namen stimmen (Abweichungen in `Macros.lua` korrigieren) | | |
| 78 | Makros › Priester: alle vier Reiter durchblättern, je 2–3 Makros benutzen (deutscher und englischer Client), z. B. Machtwort: Schild aufs Mouseover, Blitzheilung, Gedankenschinden ohne Neustart, Schattengestalt | Zauber werden gewirkt, deutsche Namen stimmen (Abweichungen in `Macros.lua` korrigieren) | | |
| 77 | Makros › Magier: Klassenweit, Arkan, Feuer, Frost durchblättern; je 2–3 Makros benutzen (deutscher und englischer Client), z. B. Verwandlung aufs Mouseover, Arkanschlag/Geschosse, Blizzard am Cursor, Teleports, Manaedelstein | Zauber werden gewirkt, deutsche Namen stimmen (Abweichungen in `Macros.lua` korrigieren), `@cursor` und Kanal-Bedingungen funktionieren | |
| 76 | Makros › Druide: Klassenweit, Gleichgewicht, Wilder Kampf, Wiederherstellung durchblättern; je 2–3 Makros auf die Leiste ziehen und benutzen (deutscher und englischer Client), z. B. Wiedergeburt-Mouseover, Katzen-/Bärengestalt, Verheeren/Zerfetzen, Verjüngung aufs Mouseover | Symbol und Zauber passen, Gestaltwechsel stimmt; falsche deutsche Zaubernamen in `Macros.lua` notieren, „Wiederherstellung“ passt auf den Skillungs-Button | |
| 75 | Weltkarte (M) öffnen, während ein zweites Gildenmitglied (Version 0.12.0, „Position teilen“ an) in derselben Zone ist; dann zoomen/verschieben, dann Kontinentkarte | Punkt in Klassenfarbe an der richtigen Stelle (mit dem Spiel vergleichen), bleibt beim Zoomen gleich groß und am Ort, Tooltip zeigt Name/Stufe/Koordinaten; Kontinentkarte: Punkt an passender Stelle oder gar keiner (Umrechnung UNVERIFIED) | |
| 74 | Reiter Mitglieder › „Auf der Weltkarte zeigen“ aus | Punkte verschwinden sofort | |
| 73 | `/gh probe` erneut ausführen, Weltkarte-Zeilen abschreiben | „Weltkarte: X von 11 vorhanden“, dazu „fehlt“/„da“ mit Typ – Grundlage für die Markierungen auf der Weltkarte | |
| 72 | Reiter Mitglieder mit zwei Gildenmitgliedern, die GuildHorizon haben (einer mit „Position teilen“ an, einer aus) | beide erscheinen mit Version/Stufe; nur der eine zeigt Ort und Koordinaten (mit Kartenvergleich); „Liste aktualisieren“ fragt an; „Alle Mitglieder“ zeigt auch Mitglieder ohne Addon (Sync UNVERIFIED) | |
| 71 | Eigene Zeile in Mitglieder bei „Position teilen“ aus | Position erscheint mit „(nur für dich)“, an andere wird Karte 0 gesendet | |
| 70 | `/gh probe` | Zeilen für `C_Map.GetWorldPosFromMapPos`/`GetMapPosFromWorldPos` melden ja/nein (für Weltkarten-Markierungen) | |
| 69 | Würfel-Verlauf: eigenen Gewinn ansehen | „Von dir gewonnen“ in Gold ohne Viereck-Zeichen davor | |
| 68 | Einstellungen › Anzeige: „Erfolge im Chat melden“ | standardmäßig aus; nach Einschalten erscheint beim nächsten Erfolg eine Chat-Zeile | |
| 67 | Spiele › Bestenliste: Tetris/Snake umschalten | Liste, Spalte „Zeilen“/„Länge“ und Zähler wechseln; Snake-Werte anderer Spieler kommen per Sync (UNVERIFIED) | |
| 66 | Snake: Sonderfutter beobachten | grün/blau/lila mit Edelstein-Symbol (Symbol fehlt? Dateiname in `Snake.lua` korrigieren), blinkt vor dem Verschwinden, +2/+3/+6 Punkte × Stufe | |
| 65 | Snake: über den Rand fahren, dann „Durch Wände fahren“ aus | an: erscheint auf der Gegenseite; aus: Game Over; Umschalter gilt ab dem nächsten Spiel | |
| 64 | Tetris/Snake: „WASD frei lassen“ ein/aus, dazu Maus über „?“ | aus: W A S D steuern das Spiel, Charakter und Chat stumm; an: W A S D bewegen den Charakter, Pfeile/Leertaste/P/Esc gehören dem Spiel; Info-Box erscheint (`SetPropagateKeyboardInput` UNVERIFIED) | |
| 63b | Tetris: Aussehen und Vorschau | Steine mit Rand und Glanzkante, drei Vorschau-Steine mittig in den Kästen, Seite ohne Überlappungen | |
| 63 | Einstellungen › Sprache der Makros: English, dann Deutsch; Reiter Makros ansehen | English: nur englische Titel/Texte, keine „– Deutsch“-Fassungen, kein `known:`; Deutsch: keine „– Englisch“-Fassungen; Layout in den Einstellungen ohne Überlappung | |
| 62 | Makros › Krieger: Haltungs-Makros (Berserkerwut, Sturmangriff/Abfangen), Schildwechsel mit `equipped:Schilde` im deutschen Client | Haltungswechsel und Zauber funktionieren; Gegenstandsnamen ersetzt; falsche Namen in `Macros.lua` korrigieren | |
| 61 | Makros › Paladin: Segen/Auren/Siegel-Makros im deutschen und englischen Client benutzen, Ränge „(Rang 7)“ | Zauber wird gewirkt, Symbol/Tooltip stimmen; falsche deutsche Namen in `Macros.lua` korrigieren | |
| 60 | Reiter Makros: Buttons in Klassenfarbe (gewählt, Mouseover, deaktiviert) bei verschiedenen Farbschemata | Schrift immer gut lesbar, keine dunkle Schrift auf hellem Grund | |
| 59 | Makros › Jäger › Tierherrschaft: Makros ziehen und benutzen (Einschüchterung, Zorn des Wildtiers, Wildtier zähmen EN/DE, Knurren-Automatik) | Funktion in deutschem und englischem Client; deutsche Namen („Augen des Wildtiers“ u. a.) prüfen; Abweichungen in `Macros.lua` korrigieren | |
| 58 | Makros: Symbole und deutsche Namen – Jäger-Makros auf die Leiste ziehen (deutscher und englischer Client) | Symbol passt zum Zauber, Tooltip/Wirkung funktioniert in beiden Sprachen; Abweichungen in `Macros.lua` korrigieren | |
| 57 | Reiter „Makros“ (auch ohne Gilde): Jäger-Makro anklicken, Strg+A, Strg+C, unter /macro einfügen und auf die Leiste ziehen | Text komplett kopierbar, Eingabe im Feld ändert nichts; Makro zeigt/wirkt Mal des Jägers im deutschen und englischen Client (`known:` UNVERIFIED); andere Klassen „bald“ | |
| 87 | Gruppe/Raid mit 5 oder mehr gleichzeitigen Drops (Bedarf/Gier, „Blizzard-Würfelfenster ersetzen“ an); zusätzlich `/gh wurftest 2291 19019 21839 2291 19019` | Jeder Drop hat eine Karte (älteste oben), alle Knöpfe sind sichtbar und klickbar, der letzte Drop lässt sich würfeln; neue Drops verschieben bestehende Knöpfe nicht; × fehlt bei offenen Würfen, erscheint nach der Wahl; ab 4 Karten ohne Namenslisten, Stapel passt auf den Bildschirm (ggf. verkleinert); bei Problemen `/gh status` und Anzahl der Drops notieren | |
| 88 | Fenster öffnen (`/gh`), Einstellungen › „Faction Theme“: Allianz, Horde, Auto nacheinander, danach `/reload` | Rahmen (2 px Gold), Zierecken und Farben wechseln sofort; Hintergrundbild bleibt dasselbe Bild; Auswahl bleibt nach `/reload`; Auto folgt der Fraktion; Zierecken verdecken weder Logo, Schließen-Knopf noch Gildenkarte | |
| 89 | Schaltflächen (z. B. Einstellungen › „Allgemein“/„Banner & Würfel“, „Fensterposition zurücksetzen“): Maus darüber, Klick halten, loslassen | Hover: Rand in heller Fraktionsfarbe und leichter Schimmer; gedrückt: dunkler, Schrift 1 px tiefer; aktiver Reiter: Gold mit Unterstrich | |
| 90 | Schalter, Slider (Fenstergröße) und Reiter der Seitenleiste bedienen, Fenstergröße auf 60 % und 160 % | Schalter an = Fraktionsfarbe, Goldrand, Goldknopf; Slider-Regler gold, bei Ziehen heller; aktiver Reiter mit Leiste und goldenem Unterstrich; Texte lesbar, Texturkanten sauber | |
| 91 | Makro-Seite: in ein Textfeld klicken; Spiele-, Mitglieder- und Würfel-Seite sowie ein Würfel-Wurf ansehen; Zusatz-Addons RaidCoverage/RaidGuide öffnen | Textfeld eingelassen mit Fokusrand; alle Seiten im gleichen Stil, nichts abgeschnitten; Zusatz-Addons mit goldener Trennlinie, Karten und Knöpfen im neuen Stil | |
| 92 | RaidCoverage öffnen, in Gruppe/Raid: „Gruppe einlesen“ (bei gefülltem Plan zweimal klicken), auch `/ghrc scan`; allein ausprobieren | Spieler landen in ihrer Raid-Gruppe (Gruppe g = Plan-Gruppe g), Klassen stimmen, Plangröße passt; allein: Hinweis „Keine Gruppe gefunden“. **NOT VERIFIED** (`GetRaidRosterInfo`, `UnitClass("raidN")`) |
| 93 | Beim Bankier die eigene Bank öffnen, Gegenstand ein-/auslagern, schließen; danach `/gh bank` (auch fern von der Bank) | Reiter „Bank“ zeigt Bankfach und Taschen mit Anzahl, Tooltip, Suche und Fachwahl; Stand „vor …“ stimmt; nach dem Schließen bleibt alles erhalten. **NOT VERIFIED** (Ereignisse `BANKFRAME_OPENED`, `GetContainerItemInfo`) |
| 94 | Gildenbank öffnen und ein paar Sekunden warten (Titel zeigt „liest Fach x von y“), schließen; `/gh bank gilde` fern vom Tresor | Alle für dich sichtbaren Fächer sind da, Gildengold stimmt; unsichtbare Fächer fehlen. **NOT VERIFIED** (`QueryGuildBankTab`, `GetGuildBankItemLink`, `GUILDBANKBAGSLOTS_CHANGED`) |
| 95 | Allein: Reiter „Würfel“ öffnen; dann einer Gruppe beitreten; dann Instanz betreten, verlassen, Gruppe verlassen | Ohne Gruppe „Kein aktiver Verlauf“ + Knopf „Veralteten Verlauf anzeigen“; Gruppenbeitritt und Instanzeintritt starten je eine neue Sitzung (Aufklappliste, Name der Instanz); Würfe landen in der aktiven Sitzung; nach Gruppe verlassen wieder ausgeblendet. **NOT VERIFIED** (`IsInGroup`, `IsInInstance`, `GROUP_*`) |
| 96 | Ein Berufsfenster öffnen (z. B. Verzauberkunst), kurz warten; danach `/ghs <Rezeptteil>` | Chat nennt das Rezept mit deinem Namen und der Berufsstufe; Reiter „Berufe“ zeigt den Beruf. **NOT VERIFIED** (`C_TradeSkillUI.GetAllRecipeIDs/GetRecipeInfo`, Ereignis `TRADE_SKILL_SHOW`) |
| 97 | Zweiter Spieler mit GuildHorizon in der Gilde öffnet seine Berufsfenster; nach etwa einer Minute `/ghs alchemie` bzw. ein Rezept | Der andere erscheint mit Berufsstufe; Rezeptnamen stimmen mit seinem Berufsfenster überein, keine fremden Rezepte. **NOT VERIFIED** (Addon-Nachrichten `GHPRO`) |

> Seit Addon 0.31.0 entfallen alle Tests zur Weltkarte (Probe „Weltkarte“, Punkte auf der Karte).

## Rückmeldung
Bitte die Ausgabe von `/gh probe`, die Ergebnisse von 4/5 und die Datei (Namen/Notizen gerne anonymisiert) als `tests/fixtures/real-*.lua` (wird nicht committet, `.gitignore`) bereitstellen – damit werden Parser, Vertrag und die Tabelle „geprüft“ abgeglichen.
| Berufe: Treffer anklicken | Aufklappliste mit Materialien (Symbol, Menge) und „Liegt bei: …“ aus den gespeicherten Banken; Rezept-Symbole in der Trefferliste | NOT VERIFIED |
