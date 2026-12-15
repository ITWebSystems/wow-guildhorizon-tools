# API-Kompatibilität (Gate vor Phase 4)

Stand: 2026-11-15, Client 1.60.1 (Build 70938). **Im echten Client geprüft sind bisher nur `GetBuildInfo()` und `GetGuildRosterInfo(4)` per `/dump`; alles andere ist ungeprüft.** Alle Signaturen unten sind Hypothesen aus Spezifikation/Mainline-Wissen und gelten als `unverified`, bis die Spalte „geprüft“ mit `ja` + Datum + Client-Build belegt ist. Das Probe-Addon (`GuildHorizon/`) speichert pro Funktion nur Existenz (`api_present`) – daraus entstehen die verifizierten Werte.

Gate-Status: **BLOCKED** – kein Zugriff auf den Forever-Client in dieser Umgebung. Bestanden erst, wenn SavedVariables-Export und ein Testdatensatz des eigenen Charakters im Client geprüft sind (Roster separat).

| Zweck | Kandidat-API | geprüft | Signatur (Hypothese) | Fehlerfall / Fallback |
| --- | --- | --- | --- | --- |
| Interface-Version | `.toc` `## Interface: 16001` | **ja (2026-11-15)** | `GetBuildInfo()` meldet tocversion 16001 für 1.60.1 | `GetBuildInfo()` im Spiel vergleichen; bei Abweichung „Veraltete Addons laden“ bzw. `.toc` anpassen |
| SavedVariables | `## SavedVariables: GuildHorizonDB` | nein | Tabelle wird bei `/reload`/Logout geschrieben | Datei fehlt → Companion meldet „keine Daten“ |
| Client-Build | `GetBuildInfo()` | **ja (2026-11-15)** | `"1.60.1", "70938", "Nov 12 2026", 16001, "", ""` (Build als String, 5./6. leer) | nil → `client_build=null` |
| Zeit | `GetServerTime()` / `time()` | nein | Unix-Epoch (UTC) | Fallback `time()` (lokal-Epoch, dokumentieren) |
| Name/Realm | `UnitName("player")`, `GetRealmName()`, `GetNormalizedRealmName()` | nein | String | nil tolerieren |
| Klasse | `UnitClass("player")` | nein | `localized, TOKEN, id` | nil → Feld weglassen |
| Level / Fraktion | `UnitLevel`, `UnitFactionGroup` | nein | Zahl / `"Alliance"`/`"Horde"` | nil |
| GUID | `UnitGUID("player")` | nein | String | optional, nie erfunden |
| Gildenmitgliedschaft | `IsInGuild()`, `GetGuildInfo("player")` | nein | bool / `name, rank, rankIndex` | nil |
| Roster-Event | `GUILD_ROSTER_UPDATE` | nein | Event | prüfen, ob/wann gefeuert |
| Roster anfordern | `C_GuildInfo.GuildRoster()` oder `GuildRoster()` | nein | unbekannt, welche existiert | beide per Existenzprüfung, gedrosselt |
| Roster lesen | `GetGuildRosterInfo(i)` | **teilweise (1 Eintrag, 2026-11-15, Build 70938)** | siehe Tabelle „Verifiziert“ | `GetNumGuildMembers()` und Mehrfacheinträge noch ungeprüft |
| Öffentliche Notiz | Rückgabewert `[7]` von `GetGuildRosterInfo` | **teilweise** | String, Index 7 (Offiziersnotiz ist Index 8) | Offiziersnotiz **nie** auslesen/speichern |
| Rosterrechte | Gildenrang-Berechtigungen | nein | unbekannt | Fehler → leeres Roster, kein Absturz |
| Karte | `C_Map.GetBestMapForUnit("player")` | **ja (2026-11-15, Desolace 1443, Thunder Bluff 1456)** | Zahl (mapID) | nil → `position=null` |
| Koordinaten | `C_Map.GetPlayerMapPosition(mapID,"player")` | **ja (offene Welt + Stadt; Instanz offen)** | Objekt mit `:GetXY()` sowie Feldern `x`,`y` (0..1, Gleitkomma) | nil/Fehler/„secret values“ → `null`, nie erfinden |
| Berufe (selbst) | `GetProfessions()`, `GetProfessionInfo()` | nein | unbekannt, ob in Forever vorhanden | sonst `unknown`; Notiz-Inferenz separate Quelle |
| Addon-Metadaten | `C_AddOns.GetAddOnMetadata` / `GetAddOnMetadata` | nein | beide Varianten möglich | Version hartcodieren |
| API-Limits / Eventrate | – | nein | unbekannt | Drosselung ≥ 10 s, Event-Sturm-Schutz |
| „Secret values“ | – | nein | Mainline-Konzept, Geltung in Forever unklar | `pcall` + Typprüfung (`type(x)=="number"`) |

## Verifiziert: `GetGuildRosterInfo(4)` (Dump 2026-11-15)

Ein Eintrag, Client 1.60.1 (Build 70938, Interface 16001). Offiziersnotiz geschwärzt.

| Idx | Beispielwert | Deutung | Verwendung |
| --- | --- | --- | --- |
| 1 | `"Glorius Gotteskeule"` | Vorname + Nachname, **ohne Realm** | `name` (Vollstring) |
| 2 | `"Kriegsfürst"` | Rangname | `rank_name` |
| 3 | `1` | Rang-Index | – |
| 4 | `37` | Level | `level` |
| 5 | `"Paladin"` | Klasse lokalisiert | nicht verwenden |
| 6 | `"Desolace"` | Zone (Text) | `zone` (Vertrag-Erweiterung offen) |
| 7 | `"Ingi/BB"` | **öffentliche Notiz** | `public_note` |
| 8 | *(Offiziersnotiz, geschwärzt)* | **NIE lesen/speichern/exportieren** | – |
| 9 | `true` | online | `observed_online` |
| 10 | `0` | Status (vermutlich Abwesend/Busy) | ungeprüft |
| 11 | `"PALADIN"` | Klassen-Token | `class_token` |
| 12–16 | `""`, `21`, `false`, `false`, `3` | **unklar** (weicht von Mainline-Erwartung ab) | nicht verwenden |
| 17 | `"Player-6949-004ED940"` | GUID (`6949` vermutlich Realm-ID) | `guid` (Vertrag-Erweiterung offen) |

Konsequenzen: Roster-Felder immer per fester Position lesen, Index 8 nie anfassen; Namen nicht zerlegen; ein Realm.

## Verifiziert: Position (Dump 2026-11-15, Client 1.60.1)

| Ort | `GetBestMapForUnit` | `GetPlayerMapPosition` (x, y) | `GetMapInfo` | `GetZoneText / RealZone / SubZone` |
| --- | --- | --- | --- | --- |
| Desolace (offene Welt) | 1443 | 0.2515…, 0.6926… | mapType 3, parentMapID 1414, flags 2 | `Desolace`, `Desolace`, `Shadowprey` |
| Thunder Bluff (Stadt) | 1456 | 0.3744…, 0.6733… | mapType 3, parentMapID 1414, flags 0 | `Thunder Bluff`, `Thunder Bluff`, `""` |

- Koordinaten sind auch in der Hauptstadt verfügbar. **Instanz/Dungeon/Schlachtfeld: noch nicht getestet** (dort weiter `nil` erlauben).
- Zonentexte kommen hier englisch (`Thunder Bluff`), nur zur Anzeige verwenden; Schlüssel ist `map_id`.
- Positionsobjekt per `pcall(p.GetXY, p)` lesen und Typen prüfen; bei `nil` → `position=null`.

## Addon 0.1.0: was implementiert ist und woher es stammt

Alles unten ist im Addon **implementiert und mit Mock-Tests (Lua 5.1/LuaJIT/5.5) geprüft**, im echten Client aber nur dort „verifiziert“, wo oben `ja` steht. Jeder Aufruf läuft über `pcall` + Existenzprüfung; fehlt etwas, entsteht `nil` statt eines Fehlers.

| Verwendet | Status im Client 1.60.1 | Wirkung bei Fehlen |
| --- | --- | --- |
| `GetGuildRosterInfo(i)` Indizes 1, 2, 4, 6, 7, 9, 11, 17 | **ja** (1 Eintrag, Dump) | kein Roster |
| `GetBuildInfo()` | **ja** | `client_build` fehlt |
| `C_Map.GetBestMapForUnit` / `GetPlayerMapPosition` / Zonentexte | **ja** (Desolace, Thunder Bluff) | keine Position |
| `GetNumGuildMembers()` | **nein** (Rückgabe erwartet: Gesamtzahl zuerst) | Schleife bis zum ersten leeren Eintrag |
| `C_GuildInfo.GuildRoster()` oder `GuildRoster()` | **nein** (welche existiert, ist offen) | nur Event/Fallback-Auslesen |
| Event `GUILD_ROSTER_UPDATE` | **nein** | Fallback: Auslesen 8 s nach Anfrage |
| `UnitName`, `UnitClass`, `UnitLevel`, `UnitFactionGroup`, `UnitGUID`, `GetRealmName`, `IsInGuild`, `GetGuildInfo`, `GetServerTime` | **nein** (Standard-APIs, aber nicht gedumpt) | Feld fehlt; ohne Charaktername kein Snapshot |
| `OnUpdate`-Ticker (1 s), `CreateFrame`, `RegisterEvent` | **nein** | – |

Offene Fragen, die der Praxistest klärt: Liefert `UnitName("player")` den vollen Namen „Vorname Nachname“ (sonst nimmt das Addon den Namen aus dem Roster per GUID)? Was liefert `GetRealmName()` bei nur einem Realm? Wird `GUILD_ROSTER_UPDATE` nach der Anfrage gefeuert? Mit `/gh probe` zeigt das Addon Existenz der APIs und die akzeptierten Events direkt im Chat.

## Addon 0.4.0/0.4.1: Gildenruhm (Stand Nutzertest 2026-11-17)

Jeder Punkt ist per `pcall`/Existenzprüfung abgesichert; fehlt eine API, zählt nur die betroffene Metrik nicht. Im Fenster (Reiter „Info“) und mit `/gh probe` zeigt das Addon, was im Client vorhanden ist.

| Metrik / Funktion | Verwendet | Status | Wirkung bei Fehlen |
| --- | --- | --- | --- |
| Gold besitzen / sammeln | `GetMoney()`, Event `PLAYER_MONEY` (nur Zunahmen werden addiert) | **ja** (Kleingeld-Erfolg im Spiel erreicht) | Gold-Zähler bleiben 0 |
| Gildenbank-Einzahlung | `hooksecurefunc("DepositGuildBankMoney", …)`; gezählt erst, wenn `PLAYER_MONEY` die Abnahme bestätigt | **ja** (Einzahlung wurde gezählt) | Einzahlungs-Zähler bleibt 0 |
| Gegner zählen: Kampflog | Event `COMBAT_LOG_EVENT_UNFILTERED`: Registrierung akzeptiert, aber **im Forever-Client kommen 0 Ereignisse an** (Praxistest 2026-11-17); `CombatLogGetCurrentEventInfo` fehlt | **nein** (liefert nichts) | Weg bleibt für andere Clients, zählt hier nicht |
| Gegner zählen: Chat-Zeile | Chat-Zeile „Euer Charakter besiegt X.“ im Chat sichtbar; geprüft werden ca. 24 Kandidaten-Ereignisse (`CHAT_MSG_COMBAT_*`, `CHAT_MSG_SPELL_*`, `CHAT_MSG_SYSTEM`, …) per Textmuster | **offen**: welches Ereignis die Zeile liefert (Info-Reiter und `/gh log` zeigen es) | „Gegner“-Zähler bleibt 0 |
| Gegner zählen: Ruf/Ehre | Events `CHAT_MSG_COMBAT_FACTION_CHANGE`, `CHAT_MSG_COMBAT_HONOR_GAIN`; ein Kill zählt nur, wenn innerhalb 3 s (vor oder nach dem Kill) eine solche Meldung kommt | **nein** | werden beide Events abgelehnt, zählen alle Kills („Info“-Reiter zeigt das) |
| Levelaufstieg, Klasse | Event `PLAYER_LEVEL_UP`, `UnitLevel`, `UnitClass` | **nein** | Klassenerfolg zählt nur über Stufe beim Snapshot |
| Mitglieder aufnehmen (persönlich) | `hooksecurefunc("GuildInvite"` bzw. `C_GuildInfo.Invite`, …); gezählt, sobald der Name im Roster auftaucht (einmal je Name) | **nein** | Anwerber-Zähler bleibt 0 |
| Gildengröße (gemeinsam) | Anzahl der Roster-Einträge | **ja** (Roster funktioniert) | Gemeinschafts-Erfolge bleiben offen |
| Gilde erkennen | `IsInGuild()`, Event `PLAYER_GUILD_UPDATE`, Prüfung alle 5 s | **ja** (`IsInGuild`) / Event **nein** | Addon ruht |
| Schrift | `Media\font.ttf`, `font_medium.ttf` (Noto Sans, OFL); `SetFont` muss Erfolg melden, sonst `Fonts\ARIALN.TTF`, sonst Vorlage | **nein** | Rückfallkette; Info-Reiter nennt die genutzte Schrift |
| Glow-Kante | `Media\\glow.tga` (128×8, 32 Bit) mit `SetVertexColor` | **nein** | keine Leuchtlinie |
| Abgerundete Flächen | `Media\r2–r15.tga` (64×64, 32 Bit, je Radius) als 9-Teile-Textur mit `SetTexCoord`/`SetVertexColor` | **nein** | eckige/fehlende Flächen |
| Klassen-Symbole | Textur `Interface\WorldStateFrame\ICONS-CLASSES` (4×4-Raster) | **nein** | falsche/fehlende Symbole |
| Erfolgs-Symbole | `Interface\Icons\<Name>` (Namen aus thewowdb.com/icons) | **ja** (im Screenshot sichtbar) | Ersatz `INV_Misc_QuestionMark` |
| Addon-Nachrichten (für Etappe 2) | `C_ChatInfo.SendAddonMessage`, `RegisterAddonMessagePrefix`, … | **teilweise**: `SendAddonMessage` und `RegisterAddonMessagePrefix` (global) fehlen laut Probe; `C_ChatInfo.*` ungeprüft (nur Existenzprüfung, wird noch nicht benutzt) | Sync nicht möglich |

Bekannte Ungenauigkeiten (provisorisch): Jede Goldzunahme zählt, auch Entnahmen aus der Gildenbank oder Post; Kills ohne Todesstoß des Spielers zählen nicht.

## Linux (Wine/Proton)

Pfade variieren je Setup (Wine-Prefix, Proton `compatdata/<appid>/pfx`, Lutris, nativ). Nicht annehmen; Companion nutzt `--wow-path`/Config + begrenzte Kandidatenliste (Phase 3). Konkrete Pfade des Nutzers: **offen** (Spec §17.5).

## Referenzen (nicht verifiziert, nur Recherchestart)

- https://warcraft.wiki.gg/wiki/Saved_Variables
- https://foreverbase.org/en/addons/install/
- https://github.com/Gethe/wow-ui-source
- https://github.com/Atraeau/WoW-Addons

In Phase 0 wurden diese Quellen **nicht** online abgerufen; Inhalte sind nicht Grundlage der Tabelle.

## 0.4.4 – Würfel-Übersicht (alles unverified)
| API / Ereignis | Zweck | Status |
| --- | --- | --- |
| `CHAT_MSG_LOOT`, `CHAT_MSG_SYSTEM` | Roll-Zeilen (Kandidaten, bereits registriert) | unverified |
| Global-Strings `LOOT_ROLL_NEED/GREED/PASSED/ROLLED_*/WON/…` | Muster der Zeilen; Fallback deutsch/englisch | unverified |
| `PlaySound(888 / "LEVELUPSOUND" / "UI_Alert_AchievementGained")` | Ton beim Erfolgs-Banner (erste Kennung ohne Fehler) | unverified |
| `START_LOOT_ROLL`, `GetLootRollItemLink(rollID)` | rollID → Gegenstand | unverified |
| `GroupLootFrame1–4` (`NeedButton`, `GreedButton`, `PassButton`, `IconFrame`, `.rollID`), `HookScript("OnEnter")`, `GameTooltip:AddLine` | Tooltip-Haken | unverified |

## 0.4.9 – Berufe (unverified)
| API / Ereignis | Zweck | Status |
| --- | --- | --- |
| `GetNumSkillLines()`, `GetSkillLineInfo(i)` (Name, Überschrift?, aufgeklappt?, Stufe) | Berufsstufen für die Berufs-Erfolge | unverified |
| `SKILL_LINES_CHANGED` | Neu lesen bei Berufsfortschritt | unverified |

## 0.4.10 (unverified)
| API / Ereignis | Zweck | Status |
| --- | --- | --- |
| `GetProfessions()`, `GetProfessionInfo(index)` | Berufsstufen (Berufe-Fenster ist im Client sichtbar, Funktionen ungeprüft) | unverified |
| `CHAT_MSG_SKILL` | Neu lesen nach Fertigkeitsanstieg | unverified |
| Zeile „X stirbt, Ihr erhaltet N Erfahrung.“ / `COMBATLOG_XPGAIN_FIRSTPERSON` | Kill-Beleg für Gegner mit Erfahrung | unverified |

## 0.8.0 – Spiele (Tetris, Gilden-Bestenliste; im GuildHorizon-Addon unverified)

| API | Verwendung | Stand |
| --- | --- | --- |
| `Frame:EnableKeyboard(true)`, `Frame:SetPropagateKeyboardInput(false)`, Skript `OnKeyDown(self, key)` mit Tasten `LEFT RIGHT UP DOWN SPACE ESCAPE P` | Tastatur während des Spiels abfangen | unverified (Aufrufe per `pcall`; fehlt `SetPropagateKeyboardInput`, blockiert `EnableKeyboard` allein) |
| `C_ChatInfo.SendAddonMessage(prefix, text, "GUILD")`, ersatzweise globales `SendAddonMessage` (laut Probe 0.0.x fehlt es) | Bestleistung senden | unverified |
| `C_ChatInfo.RegisterAddonMessagePrefix("GHGAMES")` bzw. global | Empfang freischalten | unverified |
| Ereignis `CHAT_MSG_ADDON(prefix, text, channel, sender)` | Bestleistungen anderer empfangen | unverified |

## Probe-Ergebnis 2026-11-29 (`/gh probe`, Version 0.11.0, 35 von 39 vorhanden)

Fehlend: `GuildRoster` (global; `C_GuildInfo.GuildRoster` ist vorhanden), `CombatLogGetCurrentEventInfo`, `SendAddonMessage` und `RegisterAddonMessagePrefix` (global). **Vorhanden** (nur Existenz, Verhalten noch ungeprüft): `C_ChatInfo.SendAddonMessage`, `C_ChatInfo.RegisterAddonMessagePrefix` (der Sync der Bestenliste funktioniert damit laut Rückmeldung), `C_Map.GetWorldPosFromMapPos`, `C_Map.GetMapPosFromWorldPos`. Nicht von der Probe erfasst (Tabellen statt Funktionen): `WorldMapFrame` und seine Methoden.

Seit 0.11.1 prüft `/gh probe` zusätzlich die Weltkarte (Zeilen „Weltkarte: X von 11 …“): `WorldMapFrame`, `.GetMapID`, `.GetCanvas`, `.ScrollContainer`, `.ScrollContainer.GetCanvasScale`, `.ScrollContainer.GetNormalizedCursorPosition`, `.IsShown`, `.OnMapChanged`, `.SetMapID`, `EventRegistry`, `EventRegistry.RegisterCallback`. Ergebnis: **ausstehend** (Praxistest).

## 0.12.0 – Weltkarte (im GuildHorizon-Addon unverified)

Probe 2026-11-29: alle 11 Weltkarten-Einträge vorhanden (`WorldMapFrame`=table, `.GetMapID`, `.GetCanvas`, `.IsShown`, `.OnMapChanged`, `.SetMapID`=function, `.ScrollContainer`=table mit `.GetCanvasScale`, `.GetNormalizedCursorPosition`, `EventRegistry`=table mit `.RegisterCallback`). Benutzt werden `GetCanvas`, `GetMapID`, `ScrollContainer.GetCanvasScale`; Verhalten, Größe der Kartenfläche und Rahmenebene sind ungeprüft. Umrechnung zwischen Karten über `C_Map.GetWorldPosFromMapPos(mapID, Vector2D)` und `C_Map.GetMapPosFromWorldPos(continentID, worldPos, mapID)` (Rückgabeform im Forever-Client ungeprüft).

## 0.11.0 – Mitglieder (im GuildHorizon-Addon unverified)

| API | Verwendung | Stand |
| --- | --- | --- |
| Addon-Nachricht `M1\|Version\|Stufe\|Karte\|x\|y`, `MREQ` (Präfix `GHMEM`) | Nutzerliste, Position (nur mit Opt-in) | unverified; Mechanismus wie `GHGAMES` (Rückmeldung: Sync der Bestenliste funktioniert) |
| `C_Map.GetMapInfo(mapID).name` | Ortsname zur Karten-ID (nur Anzeige) | `GetMapInfo` verifiziert (mapType, parentMapID), Feld `name` unverified |
| `C_Map.GetWorldPosFromMapPos`, `C_Map.GetMapPosFromWorldPos`, `WorldMapFrame` | spätere Markierungen auf der Weltkarte | Funktionen **vorhanden** (Probe 2026-11-29), Verhalten ungeprüft; `WorldMapFrame` offen; nicht benutzt |

## 0.10.0 – Snake, Tastenweitergabe (im GuildHorizon-Addon unverified)

| API | Verwendung | Stand |
| --- | --- | --- |
| `Frame:SetPropagateKeyboardInput(bool)` je Taste innerhalb von `OnKeyDown` | „WASD frei lassen“: Spieltasten sperren, übrige Tasten durchreichen | unverified |
| `GameTooltip:SetOwner/AddLine(text, r, g, b, wrap)/Show` | Info-Box „Tastatur“ an der „?“-Taste | unverified (bereits für Gegenstands-Tooltips genutzt, Wrap-Parameter neu) |
| Symbole `Interface\Icons\INV_Misc_Gem_Emerald_02`, `…Sapphire_02`, `…Amethyst_02` | Sonderfutter in Snake | unverified (Dateinamen aus dem Gedächtnis; fehlt eines, bleibt die Farbfläche sichtbar) |
| Addon-Nachricht `S1\|Punkte\|Länge\|Stufe` (Präfix `GHGAMES`) | Snake-Bestenliste | unverified wie `T1` |

## 0.5.7 – Beuteverlauf und Gegenstandsdaten (aus `test-calls/testfile_works.lua`, im GuildHorizon-Addon unverified)

| API | Verwendung | Stand |
| --- | --- | --- |
| `C_Item.GetItemInfo(idOderLink)` | name, link, quality, …, icon (10. Wert); im Test-Addon funktionsfähig, globales `GetItemInfo` ungeprüft | unverified (Test-Addon: ja) |
| `C_Item.GetItemIconByID`, `GetItemIcon` | Symbol-Rückfall | unverified |
| `GetLootRollItemInfo(rollID)` | icon, name, count, quality | unverified (Test-Addon nutzt es) |
| `C_LootHistory.GetAllEncounterInfos / GetSortedDropsForEncounter / GetSortedInfoForDrop` | Wurfdaten: `itemHyperlink`, `allPassed`, `rollInfos[state, playerName, playerClass, roll, isWinner]`; state 0/1 Bedarf, 2/3 Gier, 4 offen, 5 Pass | unverified (Test-Addon: ja) |
| Ereignisse `LOOT_HISTORY_UPDATE_DROP`, `LOOT_HISTORY_UPDATE_ENCOUNTER` | Wurf-Aktualisierung | unverified (Test-Addon: ja) |
| `RAID_CLASS_COLORS` | Namensfarbe | unverified |

## 0.6.0 – Eigenes Würfelfenster (Vorbild BetterGroupLoot, im GuildHorizon-Addon unverified)

| API | Verwendung | Stand |
| --- | --- | --- |
| `RollOnLoot(rollID, 0 Passen / 1 Bedarf / 2 Gier / 4 Transmog; Entzaubern (3) gibt es im Forever-Client nicht)` | Knopfklick | unverified |
| `GetLootRollItemInfo(rollID)` → Symbol, Name, Anzahl, Qualität, BoP, canNeed, canGreed, (8. = canDisenchant, ungenutzt), reasonNeed/Greed, canTransmog (13.) | Karte, erlaubte Wahlen | unverified |
| `IsInGroup`, `IsInInstance`, `GetInstanceInfo` (8. Rückgabe = instanceID), Fallbacks `GetNumGroupMembers`/`GetNumRaidMembers`/`GetNumPartyMembers`; Ereignisse `GROUP_ROSTER_UPDATE`, `GROUP_JOINED`, `GROUP_LEFT` | Würfel-Sitzungen (neuer Verlauf je Instanz/Gruppe), seit 0.30.0 | unverified |
| `GetLootRollItemLink`, `GetLootRollTimeLeft` (ms), `C_Loot.GetLootRollDuration`, `GetActiveLootRollIDs` | Link, Restzeit, Wiederaufnahme | unverified |
| Ereignisse `START_LOOT_ROLL(rollID, ms)`, `CANCEL_LOOT_ROLL`, `CANCEL_ALL_LOOT_ROLLS`, `MAIN_SPEC_NEED_ROLL(rollID, roll, isWinning)` | Wurfverlauf | unverified |
| `hooksecurefunc("GroupLootContainer_OpenNewFrame")`, `GroupLootContainer_RemoveFrame(GroupLootContainer, frame)`, `GroupLootFrame1-4.rollID` | Blizzard-Rahmen schließen | unverified |
| `GameTooltip:SetLootRollItem(rollID)`, `LOOT_ROLL_INELIGIBLE_REASON<Code>` | Tooltip, Gründe | unverified |
| Texturen `Interface\\Buttons\\UI-GroupLoot-Dice/Coin/Pass-Up` | Knopfsymbole | unverified |

## 0.13.0 – Makros: Druide (im GuildHorizon-Addon unverified)
- Reine Textvorlagen (Quelle: Classic WoW Forever, CC BY 4.0); es werden keine neuen API-Aufrufe verwendet. Zauber-Symbole kommen wie bei den anderen Klassen live per `GetSpellInfo`, mit Symbolnamen der Quelle als Ersatz.
- UNVERIFIED: alle deutschen Zaubernamen in den Druiden-Makros (Forever-eigene wie „Urtümlicher Biss“, „Wildwuchs“, „Insektenschwarm“; außerdem „Verheeren“, „Zerfetzen“, „Aufschlitzen“, „Zermalmen“, „Wilde Attacke“), Makro-Bedingungen `known:`, `channeling:`, `form:`, `stealth` und `@party1…3` im Forever-Client.

## 0.14.0 – Makros: Magier (im GuildHorizon-Addon unverified)
- Reine Textvorlagen (Quelle: Classic WoW Forever, CC BY 4.0), keine neuen API-Aufrufe.
- UNVERIFIED: deutsche Zauber- und Gegenstandsnamen (Arkanschlag, Teleportieren/Portal: …, Manarubin/-zitrin/-jade/-achat, Geringen Fluch aufheben, Hervorrufung, Frostfeuerblitz), Makro-Befehle `/targetenemy`, `/cleartarget`, `[@cursor]`, `nochanneling:` und `/castsequence` mit Bedingungen im Forever-Client.

## 0.15.0 – Makros: Priester (im GuildHorizon-Addon unverified)
- Reine Textvorlagen (Quelle: Classic WoW Forever, CC BY 4.0), keine neuen API-Aufrufe.
- UNVERIFIED: deutsche Zaubernamen der Priester-Makros, Bedingungen `channeling:`/`nochanneling:`, `@targettarget`, `noform:1` im Forever-Client.

## 0.16.0 – Makros: Schurke (im GuildHorizon-Addon unverified)
- Reine Textvorlagen (Quelle: Classic WoW Forever, CC BY 4.0), keine neuen API-Aufrufe.
- UNVERIFIED: deutsche Zauber- und Gegenstandsnamen der Schurken-Makros, `/equipslot`, `/click StaticPopup1Button1`, `/targetenemy`, Bedingungen `stealth`, `nostealth`, `combat` im Forever-Client.

## 0.17.0 – Makros: Schamane (im GuildHorizon-Addon unverified)
- Reine Textvorlagen (Quelle: Classic WoW Forever, CC BY 4.0), keine neuen API-Aufrufe.
- UNVERIFIED: deutsche Zaubernamen der Schamanen-Makros (v. a. Totems), Forever-eigene Zauber (Blitzbeherrschung, Wut des Weitsehers, Springflut), `/targetenemy`, `@targettarget` im Forever-Client.

## 0.18.0 – Makros: Hexer – alle Klassen freigeschaltet (im GuildHorizon-Addon unverified)
- Reine Textvorlagen (Quelle: Classic WoW Forever, CC BY 4.0), keine neuen API-Aufrufe.
- UNVERIFIED: deutsche Zauber- und Gegenstandsnamen der Hexer-Makros, Forever-eigene Zauber (Plage-Zauber, Zerrüttung, Dämonen unterwerfen), `#showtooltip 18`, `[@none]`, `/party` mit `%t` im Forever-Client.

## 0.21.0 – Zusatz-Addon RaidCoverage (im GuildHorizon-Addon unverified)
| Aufruf | Zweck | Status |
| --- | --- | --- |
| `C_AddOns.GetAddOnInfo(name)` bzw. `GetAddOnInfo(name)` (Rückgabe: name, title, notes, loadable, reason, … oder Tabelle) | Zustand des Zusatz-Addons (fehlt/deaktiviert/ladbar) | unverified |
| `C_AddOns.LoadAddOn(name)` bzw. `LoadAddOn(name)` (liefert loaded, reason) | LoadOnDemand-Addon per Knopf laden | unverified |
| `C_AddOns.IsAddOnLoaded(name)` bzw. `IsAddOnLoaded(name)` | geladen? | unverified |
| `.toc`: `## Dependencies`, `## LoadOnDemand`, `## IconTexture` mit TGA | Pflicht-Abhängigkeit, Nachladen, Symbol | unverified |
- Zusatz-Addon selbst: nur Anzeige, keine neuen Spiel-APIs außer `GameTooltip` (SetOwner/AddLine). Spieldaten (Buffs, Totems, Talente, Namen, Raidgrößen) = Classic-Ausgangsbasis; WoW Forever 1.60.1 weicht von Classic ab, alles unverified.

## 0.24.0 – Warcraft-Oberfläche (im GuildHorizon-Addon unverified)
Keine neuen Spiel-APIs; neu genutzt an vorhandenen Widgets:
| Aufruf | Zweck | Status |
| --- | --- | --- |
| `Texture:SetTexCoord(l, r, t, b)` mit vertauschten Werten | Zierecken spiegeln (oben rechts, unten links/rechts) | unverified (Spiegelung per Koordinaten) |
| `Frame:SetFrameLevel`, `Frame:EnableMouse(false)` | Zierecken-Rahmen über den Karten, Maus geht hindurch | unverified |
| `Button` Skripte `OnMouseDown`/`OnMouseUp` | Gedrückt-Zustand der Metall-Schaltflächen | unverified |
| `Texture:SetColorTexture(r, g, b, a)` | Prägekanten, Schimmer, Unterstriche | unverified (bisher an Karten genutzt) |
| Eigene TGA: `Media/orn_allianz`, `orn_horde`, `divider`, `check` (32 Bit, mit Alpha) | Zierecken, Trennlinie, Haken | unverified (Ladbarkeit, Kanten bei Skalierung) |

## 0.23.2 – Würfelfenster bei vielen Drops (im GuildHorizon-Addon unverified)
| Aufruf | Zweck | Status |
| --- | --- | --- |
| `UIParent:GetHeight()` | Bildschirmhöhe für die automatische Verkleinerung des Feed-Stapels (fehlt sie, bleibt es bei der eingestellten Größe) | unverified |
| `GroupLootContainer_OpenNewFrame(rollID, …)` per `hooksecurefunc` | Nachrücken eines 5. Blizzard-Rahmens: nur mit Addon-Karte wird er geschlossen | unverified |

## 0.23.1 – RaidGuide: echte Gegenstands-Tooltips (im GuildHorizon-Addon unverified)
| Aufruf | Zweck | Status |
| --- | --- | --- |
| `GameTooltip:SetHyperlink("item:<id>")` (Ersatz bei Fehler oder `NumLines() == 0`) | echter Blizzard-Tooltip der Beute | unverified (im Test-Addon für Würfel-Karten bereits genutzt) |
| `C_Item.GetItemInfo(id)` / `GetItemInfo(id)` (über `GuildHorizonAPI.GetItemInfo`), Symbol `Interface\Icons\<Name>` | Name/Link/Symbol aus dem Client, sonst aus den Daten der Quelle | unverified |
| `ChatEdit_InsertLink(link)` u. a. (über `GuildHorizonAPI.InsertChatLink`), `IsShiftKeyDown()` | Shift-Klick: Link in den Chat | unverified |

## 0.23.0 – RaidGuide: Dungeons (im GuildHorizon-Addon unverified)
| Aufruf | Zweck | Status |
| --- | --- | --- |
| `GameTooltip:SetOwner/ClearLines/AddLine/Show/Hide` | Gegenstands-, Phasen- und Fähigkeits-Tooltips aus eigenen Daten (kein `SetHyperlink`, keine Item-API) | unverified |
| Farbcodes `\|cffRRGGBB…\|r` in `FontString:SetText` | farbige Klassenkürzel in den Beutezeilen | unverified |
- Daten: `Dungeons/scholomance.lua` aus classicwowforever.com (CC BY 4.0); Gegenstandsdaten (Werte, Voraussetzungen) englisch aus der Quelle, nicht im Client geprüft. Keine neuen Spiel-APIs.

## 0.22.0 – Zusatz-Addon RaidGuide (im GuildHorizon-Addon unverified)
| Aufruf | Zweck | Status |
| --- | --- | --- |
| `frame:SetScript("OnUpdate", function(self, elapsed) …)` | Animation (Zeit läuft mit `elapsed`), Hervorhebungen blenden weich über | unverified (Fenster-OnUpdate im Forever-Client) |
| `GetCursorPosition()`, `IsMouseButtonDown("LeftButton")`, `frame:GetEffectiveScale()/GetLeft()` | Zeitleiste ziehen | unverified |
| `frame:SetAlpha(a)` | Fenster blendet beim Öffnen ein | unverified |
| `frame:SetPoint("CENTER", stage, "TOPLEFT", x, -y)` in jedem Bild (Figuren) | Figuren bewegen | unverified (Kosten: ca. 25 Anker je Bild) |
| `.toc`: `## Dependencies`, `## LoadOnDemand`, `## IconTexture` | wie RaidCoverage | unverified |
- Quelle der Inhalte: classicwowforever.com (CC BY 4.0); Spieldaten (Phasen, Rollen) nicht im Client geprüft. Keine neuen Spiel-APIs außer den obigen.

## 0.20.0 – Beute-Hinweis (im GuildHorizon-Addon unverified)
| Aufruf | Zweck | Status |
| --- | --- | --- |
| `LootAlertSystem.alertFramePool:EnumerateActive()` (Abfrage alle 0,2 s), ersatzweise `UIParent:GetChildren()` mit `Label`/`ItemName`/`RollValue` | aktive Beute-Hinweise finden (der Haken unten greift im Client nicht, 0.20.0 Praxistest) | unverified |
| `hooksecurefunc("LootWonAlertFrame_SetUp")`, Argumente `(frame, itemLink, …)` | Hinweis erkennen, Link lesen | unverified |
| `hooksecurefunc(frame, "SetPoint", …)`, `frame:HookScript("OnHide", …)` | Anker auf den eigenen Anker umleiten, Stapel pflegen | unverified |
| Felder `Background`, `BGAtlas`, `glow`, `shine`, `PvPBackground`, `RatedBackground` (Alpha), `Label`, `ItemName`, `RollValue` (Schrift/Farbe) | Blizzard-Optik ersetzen | unverified (Frame-Stack zeigt nur `UIParent.<id>` und `.Background`) |
| `LootAlertSystem:AddAlert(link, 1, 1, 66)` | Test-Hinweis | unverified |

## 0.19.0 – Tetris: Taste halten (im GuildHorizon-Addon unverified)
- Neu: Skript `OnKeyUp` am Tastaturrahmen und optional die globale Funktion `IsKeyDown(key)` (nur mit Existenzprüfung/`pcall`). UNVERIFIED: ob `OnKeyUp` im Forever-Client für den Rahmen ankommt, ob `IsKeyDown` existiert und ob `OnKeyDown` bei gehaltener Taste wiederholt feuert.

## 0.25.0 – RaidCoverage: Gruppe einlesen (unverified)
| API | Verwendung | Status |
| --- | --- | --- |
| `GetRaidRosterInfo(i)` | Name, Untergruppe, Stufe, Klassen-Token je Raid-Mitglied (i = 1..40) | unverified, Classic-Signatur angenommen |
| `UnitName/UnitClass/UnitLevel("raidN"/"partyN"/"player")` | Fallback ohne `GetRaidRosterInfo` und für 5er-Gruppen | unverified für Forever; `UnitClass` auf `raidN` wird schon im Würfel-Feed genutzt |
Fehlende Funktionen → „Keine Gruppe gefunden“, kein Fehler. Skillungen sind nicht auslesbar (kein Inspect).

## 0.26.0 – Bank-Reiter (alles unverified)
| API | Verwendung |
| --- | --- |
| Ereignisse `BANKFRAME_OPENED`, `BANKFRAME_CLOSED`, `BAG_UPDATE`, `PLAYERBANKSLOTS_CHANGED`, `PLAYERBANKBAGSLOTS_CHANGED` | eigene Bank lesen (BAG_UPDATE nur registriert, solange die Bank offen ist) |
| `GetContainerNumSlots`, `GetContainerItemInfo`, `GetContainerItemLink` (alternativ `C_Container.*`), `GetBagName`, `NUM_BAG_SLOTS`, `NUM_BANKBAGSLOTS` | Behälter -1 (Bankfach) und 5..11 (Banktaschen) |
| Ereignisse `GUILDBANKFRAME_OPENED`, `GUILDBANKFRAME_CLOSED`, `GUILDBANKBAGSLOTS_CHANGED` | Gildenbank lesen |
| `GetNumGuildBankTabs`, `GetGuildBankTabInfo`, `QueryGuildBankTab`, `GetGuildBankItemInfo`, `GetGuildBankItemLink`, `GetCurrentGuildBankTab`, `GetGuildBankMoney` | Fächer abfragen/lesen (98 Plätze je Fach) |
Alle Aufrufe über `ns.call` (pcall); fehlende Funktionen → leerer Reiter, kein Fehler.

## 0.35.0 – Berufe (alles unverified)
| API | Zweck |
| --- | --- |
| `C_TradeSkillUI.GetAllRecipeIDs`, `GetFilteredRecipeIDs`, `GetRecipeInfo(id)` (`learned`, `name`), `GetChildProfessionInfo`/`GetBaseProfessionInfo` (`professionName`, `skillLevel`, `maxSkillLevel`), `IsTradeSkillLinked`/`IsTradeSkillGuild`/`IsNPCCrafting`/`IsTradeSkillGuildMember` | eigene gelernte Rezepte lesen (Rezept-ID = Zauber-ID); verlinkte/fremde Berufsfenster werden übersprungen |
| Rückfall alte API: `GetTradeSkillLine`, `GetNumTradeSkills`, `GetTradeSkillInfo`, `GetTradeSkillRecipeLink`, `GetCraftDisplaySkillLine`, `GetNumCrafts`, `GetCraftInfo`, `GetCraftItemLink` | falls vorhanden |
| Ereignisse `TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_UPDATE`, `TRADE_SKILL_CLOSE`, `CRAFT_SHOW`, `CRAFT_UPDATE` | Berufsfenster gelesen werden |
| `C_Spell.GetSpellName(id)`, ersatzweise `GetSpellInfo(id)` | Rezeptname fremder Rezepte, falls nicht lokal gemerkt |
| Addon-Nachrichten Präfix `GHPRO` (GUILD): `P1|Beruf|Stufe|Max|Anzahl|Teil|Teile|ids`, `PREQ` | Rezept-IDs teilen (Einstellung „Berufe mit der Gilde teilen“) |
Alle Aufrufe über `ns.call` (pcall); es zählen nur IDs, die der Client selbst als „gelernt“ meldet, keine mitgelieferten Rezepttabellen.

> Seit Addon 0.31.0 gibt es keine Weltkarten-Markierungen und keine Weltkarten-Prüfung in `/gh probe` mehr; die Abschnitte zu `WorldMapFrame` oben sind historisch.

## 0.36.0 – Rezept-Details (alles unverified)
| API | Zweck |
| --- | --- |
| `C_TradeSkillUI.GetRecipeSchematic(id, false)` (`reagentSlotSchematics[].reagents[1].itemID`, `.quantityRequired`) | Materialien eines Rezepts |
| Rückfall `C_TradeSkillUI.GetRecipeNumReagents`, `GetRecipeReagentItemLink`, `GetRecipeReagentInfo` | Materialien, alte Form |
| `C_Item.GetItemNameByID`/`GetItemInfo`, `C_Item.GetItemIconByID`/`GetItemIcon`, `C_Spell.GetSpellTexture` | Namen und Symbole |
| `C_TradeSkillUI.GetCategoryInfo(categoryID)` (`name`), `GetRecipeInfo(id).categoryID` | Kategorien der Rezepte (0.37.2, unverified) |
| `C_TradeSkillUI.GetRecipeCooldown(id)` (Sekunden Rest) | Abklingzeiten (CD) eigener Rezepte, 0.39.0, unverified; Austausch per Addon-Nachricht `C1` |
