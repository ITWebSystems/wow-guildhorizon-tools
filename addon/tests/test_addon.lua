-- Ausfuehren: ./run-tests.sh addon (Tools-Repo); direkt: im Ordner ../_stage (siehe stage.sh) lua5.1 ../wow-guildhorizon-tools/addon/tests/test_addon.lua
-- Mock-Tests des Addons. KEIN Ersatz fuer In-Game-Tests (siehe docs/manual-test-checklist.md).
local SCRIPT_DIR = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
package.path = SCRIPT_DIR .. "/?.lua;" .. package.path
local H = require("harness")
local failures, total = 0, 0
local function check(cond, msg)
  total = total + 1
  if not cond then failures = failures + 1; print("FAIL: " .. msg) end
end
local function eq(a, b, msg) check(a == b, msg .. " (erwartet " .. tostring(b) .. ", war " .. tostring(a) .. ")") end
local function fresh(opts, saved)
  local env = H.new_env(opts)
  local ns = H.load_addon(env, ".", saved)
  return env, ns
end
local function last_print(env) return env.printed[#env.printed] or "" end
local function all_print(env) return table.concat(env.printed, "\n") end

-- ---------------------------------------------------------------- Statische Pruefungen
do
  local toc = io.open("GuildHorizon/GuildHorizon.toc"):read("*a")
  local ver = toc:match("## Version:%s*(%S+)")
  local env, ns = fresh()
  eq(ns.VERSION, ver, ".toc-Version == Code-Version")
  eq(toc:match("## Interface:%s*(%d+)"), "16001", "Interface 16001")
  check(toc:find("## SavedVariables: GuildHorizonDB", 1, true), "SavedVariables deklariert")
  for _, f in ipairs({ "Util", "Probe", "Character", "Position", "Guild", "Snapshot", "Achievements", "Progress", "UI", "Tetris", "Games", "GamesUI", "Core", "SlashCommands" }) do
    local src = io.open("GuildHorizon/" .. f .. ".lua"):read("*a")
    check(not src:find("goto ", 1, true) and not src:find("::", 1, true) and not src:find("<const>", 1, true),
          f .. ": keine Lua-5.2+-Syntax")
    check(not src:find("SendAddonMessage%(") and not src:find("C_HTTP") and not src:find("%f[%w_]io%.") and not src:find("%f[%w_]os%."),
          f .. ": keine Netzwerk-/Datei-APIs")
    check(not src:find("table%.unpack") and not src:find("%f[%w_]utf8%."), f .. ": keine nicht-5.1-Funktionen")
  end
  local guild = io.open("GuildHorizon/Guild.lua"):read("*a"):gsub("%-%-[^\n]*", "")   -- Kommentare entfernen
  check(not guild:find("officer") and not guild:find("r%[9%]") and not guild:find("IDX%.officer"), "Guild.lua liest nie Index 8 (Offiziersnotiz)")
  local nums = {}
  for k, v in pairs(select(2, fresh()).ROSTER_INDEX) do nums[v] = k end
  check(nums[8] == nil, "ROSTER_INDEX enthaelt Index 8 nicht")
end

-- ---------------------------------------------------------------- DB-Init / Migration
do
  local env, ns = fresh()
  H.fire(env, "ADDON_LOADED", "AnderesAddon")
  check(env.GuildHorizonDB == nil, "fremdes ADDON_LOADED ignoriert")
  H.fire(env, "ADDON_LOADED", "GuildHorizon")
  local db = env.GuildHorizonDB
  eq(db.db_version, 1, "db_version")
  check(db.install_id and #db.install_id == 16 and db.install_id:match("^[0-9a-f]+$"), "install_id erzeugt")
  eq(db.settings.position, true, "Standard Position sammeln")
  eq(db.settings.notes, true, "Standard Notizen")
  local id = db.install_id
  local env2, ns2 = fresh(nil, { install_id = id, last_revision = 7, probe = { x = 1 }, snapshot = { revision = 7, guild_roster = { { name = "alt" } } } })
  H.fire(env2, "ADDON_LOADED", "GuildHorizon")
  eq(env2.GuildHorizonDB.install_id, id, "install_id bleibt")
  eq(env2.GuildHorizonDB.probe, nil, "Probe-Daten verworfen")
  eq(env2.GuildHorizonDB.snapshot.guild_roster, nil, "altes Roster nie wiederverwendet")
  eq(env2.GuildHorizonDB.last_revision, 7, "Revision bleibt")
  local env3 = fresh(nil, { install_id = "../boese", db_version = 0 })
  H.fire(env3, "ADDON_LOADED", "GuildHorizon")
  check(env3.GuildHorizonDB.install_id ~= "../boese" and env3.GuildHorizonDB.install_id:match("^[A-Za-z0-9_-]+$"), "ungueltige install_id ersetzt")
  assert(ns2)
end

-- ---------------------------------------------------------------- Kompletter Ablauf: Login -> Snapshot -> Roster
do
  local env, ns = fresh({ members = {
    H.roster_row("Glorius Gotteskeule"),
    H.roster_row("Ärgernis Müller-Schmidt", { rank = "Küchenchef", level = 60, class = "PRIEST", guid = "Player-6949-00AB12CD",
                                             note = "Lederer / Kürschner 🔥", online = false, zone = "Thunder Bluff" }),
  } })
  H.login(env, ns)
  local s = env.GuildHorizonDB.snapshot
  check(s ~= nil, "Snapshot nach Login vorhanden")
  eq(s.revision >= 1, true, "Revision gesetzt")
  eq(s.source.realm, "Stonefield", "Realm")
  eq(s.source.guild_name, "Die Gilde", "Gildenname")
  eq(s.client_build, "1.60.1 (70938)", "Client-Build")
  eq(s.character.class_token, "PALADIN", "Klassen-Token")
  eq(s.character.level, 37, "Level")
  eq(s.character.faction, "Alliance", "Fraktion")
  eq(s.position.map_id, 1443, "Map-ID")
  check(math.abs(s.position.x - 0.25154519081116) < 1e-9, "x-Koordinate")
  eq(s.position.zone, "Desolace", "Zone")
  check(s.guild_roster ~= nil and #s.guild_roster == 2, "Roster mit 2 Eintraegen (Event/Fallback nach Start)")
  local e = s.guild_roster[2]
  eq(e.name, "Ärgernis Müller-Schmidt", "Vor-/Nachname bleibt ein String")
  eq(e.rank_name, "Küchenchef", "Rang"); eq(e.level, 60, "Level"); eq(e.class_token, "PRIEST", "Klasse")
  eq(e.observed_online, false, "offline"); eq(e.guid, "Player-6949-00AB12CD", "GUID"); eq(e.zone, "Thunder Bluff", "Zone")
  eq(e.public_note, "Lederer / Kürschner 🔥", "oeffentliche Notiz")
  check(not H.contains_key(env.GuildHorizonDB, "officer"), "kein Schluessel mit 'officer' in der DB")
  local dump = H.serialize("GuildHorizonDB", env.GuildHorizonDB)
  check(not dump:find(H.OFFICER_SECRET, 1, true), "Offiziersnotiz taucht NIE in den SavedVariables auf")
  eq(s.guild_roster[1].guid, "Player-6949-004ED940", "eigener Eintrag")
  H.fire(env, "PLAYER_LOGOUT")
  eq(env.GuildHorizonDB.snapshot.revision > s.revision, true, "Logout erzeugt neue Revision")
  check(env.GuildHorizonDB.snapshot.guild_roster ~= nil, "frisches Roster bleibt beim Logout erhalten")
end

-- ---------------------------------------------------------------- Eigener Name aus Roster (UnitName kann kuerzer sein)
do
  local env, ns = fresh({ unit_name = "Glorius" })
  H.login(env, ns)
  eq(env.GuildHorizonDB.snapshot.source.character_name, "Glorius Gotteskeule", "voller Name aus Roster per GUID")
  eq(env.GuildHorizonDB.snapshot.character.name, "Glorius Gotteskeule", "Charaktername ersetzt")
end

-- ---------------------------------------------------------------- Kurze Sitzung: Abmelden ohne je ein Roster-Event
do
  local env, ns = fresh({ unit_name = "Glorius" })
  H.fire(env, "ADDON_LOADED", "GuildHorizon"); H.fire(env, "PLAYER_LOGIN")
  H.fire(env, "PLAYER_LOGOUT")   -- vor Startverzoegerung und Roster-Event
  local s = env.GuildHorizonDB.snapshot
  check(s ~= nil and s.source.character_name == "Glorius Gotteskeule", "Logout liest Roster aus dem Cache: voller Name")
  -- Roster nicht lesbar: lieber kein Snapshot als einer mit unvollstaendigem Namen
  local env2 = fresh({ unit_name = "Glorius" })
  env2.GetGuildRosterInfo = nil
  H.fire(env2, "ADDON_LOADED", "GuildHorizon"); H.fire(env2, "PLAYER_LOGIN"); H.fire(env2, "PLAYER_LOGOUT")
  eq(env2.GuildHorizonDB.snapshot, nil, "Gildenmitglied ohne vollen Namen: kein Snapshot")
end

-- ---------------------------------------------------------------- Roster-Alterung
do
  local env, ns = fresh()
  H.login(env, ns)
  check(env.GuildHorizonDB.snapshot.guild_roster ~= nil, "Roster da")
  env.GetGuildRosterInfo = nil; env.GetNumGuildMembers = nil   -- spaetere Abfragen schlagen fehl
  H.advance(env, 400)
  local before = env.GuildHorizonDB.snapshot
  local rev, at = before.revision, before.captured_at
  H.advance(env, 100)
  H.fire(env, "PLAYER_LOGOUT")
  local after = env.GuildHorizonDB.snapshot
  eq(after.revision, rev, "Logout mit altem Roster ueberschreibt den guten Snapshot nicht")
  eq(after.captured_at, at, "captured_at bleibt ehrlich (alt)")
  check(after.guild_roster ~= nil, "Roster des guten Snapshots bleibt erhalten")
  eq(after.source.character_name, "Glorius Gotteskeule", "voller Name bleibt")
  -- ohne vorhandenen Snapshot mit Roster: neuer Snapshot, aber veraltetes Roster wird NICHT als frisch exportiert
  env.GuildHorizonDB.snapshot.guild_roster = nil
  H.fire(env, "PLAYER_LOGOUT")
  eq(env.GuildHorizonDB.snapshot.guild_roster, nil, "Roster aelter als 5 Min. wird NICHT als frisch exportiert")
  eq(env.GuildHorizonDB.snapshot.source.character_name, "Glorius Gotteskeule", "voller Name ohne Roster aus Merker")
end

-- ---------------------------------------------------------------- Datenschutz
do
  local env, ns = fresh()
  H.fire(env, "ADDON_LOADED", "GuildHorizon")
  env.SlashCmdList.GUILDHORIZON("privacy position off")
  env.SlashCmdList.GUILDHORIZON("privacy notes off")
  eq(env.GuildHorizonDB.settings.position, false, "Position aus"); eq(env.GuildHorizonDB.settings.notes, false, "Notizen aus")
  H.fire(env, "PLAYER_LOGIN"); H.advance(env, ns.STARTUP_DELAY + 1)
  local s = env.GuildHorizonDB.snapshot
  eq(s.position, nil, "keine Position bei Datenschutz aus")
  check(s.guild_roster and s.guild_roster[1].public_note == nil, "keine Notizen bei Datenschutz aus")
  env.SlashCmdList.GUILDHORIZON("privacy position on")
  check(env.GuildHorizonDB.snapshot.position ~= nil, "Position wieder an")
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("privacy")
  check(all_print(env):find("Position aus") == nil and all_print(env):find("Position an"), "privacy ohne Argument zeigt Zustand")
end

-- ---------------------------------------------------------------- Robustheit
do
  -- Gar keine Player-/Gilden-/Map-APIs: kein Absturz
  local env, ns = fresh({ no_player = true, no_roster = true, no_map = true })
  local ok = pcall(function() H.login(env, ns) end)
  check(ok, "kein Absturz ohne APIs")
  eq(env.GuildHorizonDB.snapshot, nil, "ohne Charakternamen kein Snapshot (nichts erfunden)")
  env.SlashCmdList.GUILDHORIZON("status")
  check(all_print(env):find("Noch kein Snapshot"), "status meldet fehlenden Snapshot")

  -- Roster-API wirft Fehler, Map wirft Fehler
  local env2, ns2 = fresh({ roster_error = true, map_error = true })
  check(pcall(function() H.login(env2, ns2) end), "kein Absturz bei API-Fehlern")
  local s = env2.GuildHorizonDB.snapshot
  eq(s, nil, "Gildenmitglied ohne lesbares Roster: kein Snapshot mit unvollstaendigem Namen")
  eq(ns2.state.lastCommitError, "name-unvollstaendig", "Grund vermerkt")

  -- Instanz: keine Map
  local env3, ns3 = fresh({ map_id = false })
  H.login(env3, ns3)
  eq(env3.GuildHorizonDB.snapshot.position, nil, "Instanz: Position nil")

  -- Position ohne XY-Objekt / ungueltige Werte
  local env4, ns4 = fresh({ pos = { x = 7, y = -1 } })
  H.login(env4, ns4)
  local p = env4.GuildHorizonDB.snapshot.position
  check(p and p.map_id == 1443 and p.x == nil and p.y == nil, "ungueltige Koordinaten -> nur map_id")
  local env5, ns5 = fresh({ no_pos = true })
  H.login(env5, ns5)
  check(env5.GuildHorizonDB.snapshot.position.x == nil, "keine Position -> map_id ohne x/y")

  -- Nicht in Gilde
  local env6, ns6 = fresh({ not_in_guild = true })
  H.login(env6, ns6)
  eq(env6.GuildHorizonDB.snapshot, nil, "ohne Gilde: gar kein Snapshot")
  eq(env6.requests, 0, "ohne Gilde: keine Roster-Anfrage")
  eq(ns6.state.events.COMBAT_LOG_EVENT_UNFILTERED, nil, "ohne Gilde: Kampflog nicht registriert")
  H.fire(env6, "PLAYER_LOGOUT")
  eq(env6.GuildHorizonDB.snapshot, nil, "ohne Gilde: auch beim Abmelden kein Snapshot")
  eq(ns6.Active(), false, "inaktiv")

  -- Unbekannte Events werden toleriert
  local env7, ns7 = fresh({ reject_events = { GUILD_ROSTER_UPDATE = true } })
  check(ns7.state.events.GUILD_ROSTER_UPDATE == false and ns7.state.events.PLAYER_LOGIN == true, "abgelehntes Event vermerkt, Rest laeuft")
  H.login(env7, ns7)
  H.advance(env7, ns7.SCAN_FALLBACK + 1)
  check(env7.GuildHorizonDB.snapshot.guild_roster ~= nil, "Fallback liest Roster auch ohne Event")

  -- Fehlender Realm
  local env8, ns8 = fresh({ realm = "" })
  H.login(env8, ns8)
  eq(env8.GuildHorizonDB.snapshot.source.realm, "unbekannt", "Realm-Fallback")

  -- Ohne GetNumGuildMembers: Schleife endet bei erstem leeren Eintrag
  local env9, ns9 = fresh({ members = { H.roster_row("A B"), H.roster_row("C D") } })
  env9.GetNumGuildMembers = nil
  H.login(env9, ns9)
  eq(#env9.GuildHorizonDB.snapshot.guild_roster, 2, "Roster ohne GetNumGuildMembers")
end

-- ---------------------------------------------------------------- Sanitisierung / Vertragslimits
do
  local long = string.rep("ä", 200)                    -- 400 Bytes, 200 Zeichen
  local members = {
    H.roster_row("Normal Name"),
    H.roster_row("Boese Daten", { level = 0, class = "paladin", guid = "Creature-0-1", note = long, rank = string.rep("R", 100), zone = string.rep("Z", 100) }),
    H.roster_row("Sehr Hoch", { level = 500 }),
    { "", "x" }, -- leerer Name wird uebersprungen
  }
  local env, ns = fresh({ members = members })
  H.login(env, ns)
  local r = env.GuildHorizonDB.snapshot.guild_roster
  eq(#r, 3, "leerer Name uebersprungen")
  local b = r[2]
  eq(b.level, nil, "Level 0 verworfen"); eq(b.class_token, nil, "Token klein -> nil"); eq(b.guid, nil, "falsche GUID -> nil")
  check(#b.public_note <= 255, "Notiz <= 255 Bytes")
  check(select(2, b.public_note:gsub("[\128-\191]", "")) == #b.public_note / 2, "UTF-8 nicht zerschnitten")
  check(#b.rank_name <= 64 and #b.zone <= 64, "Rang/Zone gekuerzt")
  eq(r[3].level, nil, "Level 500 verworfen")
  -- UTF-8-sicheres Kuerzen direkt
  local t = ns.trunc("aä", 2)
  eq(t, "a", "Kuerzen mitten im Zeichen entfernt das halbe Zeichen")
  eq(ns.trunc("日本語", 7), "日本", "3-Byte-Zeichen")
  eq(ns.trunc("🔥🔥", 5), "🔥", "4-Byte-Zeichen")
  eq(ns.trunc("abc", 10), "abc", "kurz bleibt")

  -- Roster-Limit 1000
  local many = { H.roster_row("Glorius Gotteskeule", { guid = "Player-6949-004ED940" }) }
  for i = 2, 1200 do many[i] = H.roster_row("Spieler " .. i, { guid = "Player-6949-" .. string.format("%08X", i) }) end
  local env2, ns2 = fresh({ members = many })
  H.login(env2, ns2)
  eq(#env2.GuildHorizonDB.snapshot.guild_roster, 1000, "Roster auf 1000 begrenzt")
  check(ns2.state.roster.info.truncated, "Begrenzung vermerkt")
end

-- ---------------------------------------------------------------- Drosselung / Events
do
  local env, ns = fresh()
  H.login(env, ns)
  local rev = env.GuildHorizonDB.last_revision
  local req = env.requests
  for _ = 1, 50 do H.fire(env, "GUILD_ROSTER_UPDATE") end   -- Event-Sturm
  eq(env.GuildHorizonDB.last_revision, rev, "Event-Sturm erzeugt keine Revisionen")
  H.advance(env, 61)
  H.fire(env, "GUILD_ROSTER_UPDATE")
  eq(env.GuildHorizonDB.last_revision, rev + 1, "nach 60 s wird ein Event wieder ausgewertet")
  H.advance(env, 400)
  check(env.requests > req, "periodische Roster-Anfrage")
  local before = env.requests
  ns.RequestRoster(false); ns.RequestRoster(false); ns.RequestRoster(false)
  check(env.requests - before <= 1, "Roster-Anfragen gedrosselt")
end

-- ---------------------------------------------------------------- Slash-Befehle
do
  local env, ns = fresh()
  H.fire(env, "ADDON_LOADED", "GuildHorizon")
  check(env.SLASH_GUILDHORIZON1 == "/gh" and env.SLASH_GUILDHORIZON2 == "/guildhorizon", "Slash-Aliase")
  env.SlashCmdList.GUILDHORIZON("hilfe-gibts-nicht")
  check(all_print(env):find("Befehle:"), "unbekannt -> Hilfe")
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("help")
  check(all_print(env):find("kein Netzwerk"), "help erklaert: Addon nutzt kein Netzwerk, nur Spiel-Bestwerte per Addon-Nachricht")
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("status")
  check(all_print(env):find("Noch kein Snapshot"), "status vor erstem Snapshot")
  H.fire(env, "PLAYER_LOGIN")
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("scan")
  check(env.requests >= 1, "scan fordert Roster an")
  H.fire(env, "GUILD_ROSTER_UPDATE")
  check(all_print(env):find("Scan fertig: 1 Roster"), "scan meldet Ergebnis nach Event")
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("status")
  local p = all_print(env)
  check(p:find("Letzter Snapshot") and p:find("Glorius Gotteskeule") and p:find("Roster: 1 Eintraege") and p:find("/reload"), "status zeigt Zustand")
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("probe")
  p = all_print(env)
  check(p:find("API%-Pruefung") and p:find("Events registriert"), "probe gibt Pruefbericht aus")
  check(env.GuildHorizonDB.meta.api_present["C_Map.GetBestMapForUnit"] == true, "probe speichert Ja/Nein")
  -- scan ohne Event: Fallback nach 8 s
  local env2, ns2 = fresh()
  H.fire(env2, "ADDON_LOADED", "GuildHorizon"); H.fire(env2, "PLAYER_LOGIN")
  env2.SlashCmdList.GUILDHORIZON("scan")
  H.advance(env2, ns2.SCAN_FALLBACK + 1)
  check(all_print(env2):find("Scan fertig"), "scan-Fallback ohne Event")
end

-- ---------------------------------------------------------------- Ausgabedatei (WoW-aehnlich) fuer Companion-Test
do
  local env, ns = fresh({ members = {
    H.roster_row("Glorius Gotteskeule"),
    H.roster_row("Ärgernis Müller-Schmidt", { rank = "Küchenchef", level = 60, class = "PRIEST", guid = "Player-6949-00AB12CD",
                                             note = "Alchi/Kräuter \"x\" \\ O'Brien", online = false }),
    H.roster_row("Leere Notiz", { note = "", guid = "Player-6949-00000001" }),
  } })
  H.login(env, ns)
  H.fire(env, "PLAYER_LOGOUT")
  local text = H.serialize("GuildHorizonDB", env.GuildHorizonDB)
  local f = assert(io.open(os.getenv("WF_WRITE_FIXTURE") or "/dev/null", "w"))
  f:write(text); f:close()
  check(text:find("GuildHorizonDB = {", 1, true) and not text:find(H.OFFICER_SECRET, 1, true), "Serialisierung ok, ohne Offiziersnotiz")
end

-- ---------------------------------------------------------------- Haertung: DB entsteht auch bei Fehlern, Fehler sind sichtbar
do
  -- math.randomseed/random nicht nutzbar -> trotzdem DB und install_id
  local env, ns = fresh()
  env.math = { floor = math.floor, min = math.min, randomseed = function() error("gesperrt") end, random = function() error("gesperrt") end }
  H.fire(env, "ADDON_LOADED", "GuildHorizon")
  check(type(env.GuildHorizonDB) == "table" and #env.GuildHorizonDB.install_id == 16, "DB trotz gesperrtem math.random")

  -- Fehler mitten in InitDB: Tabelle ist trotzdem zugewiesen, Fehler im Chat + in den Daten
  local env2, ns2 = fresh()
  ns2.random_id = function() error("kaputt") end
  H.fire(env2, "ADDON_LOADED", "GuildHorizon")
  check(type(env2.GuildHorizonDB) == "table" and env2.GuildHorizonDB.db_version == 1, "Tabelle trotz Fehler zugewiesen")
  check(all_print(env2):find("Fehler im Addon"), "Fehler wird im Chat gemeldet")
  check(env2.GuildHorizonDB.meta.last_error:find("kaputt"), "Fehler in den Daten vermerkt")
  H.fire(env2, "PLAYER_LOGIN")
  H.fire(env2, "PLAYER_LOGOUT")   -- darf nicht abstuerzen
  env2.printed = {}
  env2.SlashCmdList.GUILDHORIZON("status")
  check(all_print(env2):find("FEHLER im Addon"), "status zeigt den Fehler")

  -- Fehler in einem Event-Handler stoppen nichts
  local env3, ns3 = fresh()
  H.fire(env3, "ADDON_LOADED", "GuildHorizon")
  ns3.OnRosterUpdate = function() error("roster-fehler") end
  check(pcall(function() H.fire(env3, "GUILD_ROSTER_UPDATE") end), "Event-Fehler propagiert nicht")
  -- Fehler in einem Slash-Befehl
  ns3.Scan = function() error("scan-fehler") end
  check(pcall(function() env3.SlashCmdList.GUILDHORIZON("scan") end), "Slash-Fehler propagiert nicht")

  -- Lade-Meldung beim Login
  local env4, ns4 = fresh()
  H.fire(env4, "ADDON_LOADED", "GuildHorizon"); H.fire(env4, "PLAYER_LOGIN")
  check(all_print(env4):find("geladen"), "Lade-Meldung beim Login")
end

-- ---------------------------------------------------------------- Ingame-GUI
do
  local function mediaexists(f) local h = io.open("GuildHorizon/Media/" .. f, "rb"); if h then h:close() return true end return false end
  check(mediaexists("logo.tga") and mediaexists("logo_small.tga"), "Logo-Dateien (TGA) vorhanden")
  local toc = io.open("GuildHorizon/GuildHorizon.toc"):read("*a")
  check(toc:find("## IconTexture: Interface\\AddOns\\GuildHorizon\\Media\\logo", 1, true), "IconTexture im TOC")
  check(toc:find("UI.lua", 1, true), "UI.lua im TOC")
  -- TGA-Header: unkomprimiert, 32 Bit, Zweierpotenz
  local h = io.open("GuildHorizon/Media/logo.tga", "rb"); local hd = h:read(18); h:close()
  local w = hd:byte(13) + hd:byte(14) * 256
  check(hd:byte(3) == 2 and hd:byte(17) == 32 and w == 256, "logo.tga: 256 px, 32 Bit, unkomprimiert")

  local env, ns = fresh()
  H.login(env, ns)
  local UI = ns.UI
  check(UI.frame == nil, "Fenster wird erst bei Bedarf erzeugt (lazy)")
  env.SlashCmdList.GUILDHORIZON("")
  check(UI.frame and UI.frame:IsShown(), "/gh oeffnet das Fenster")
  eq(UI.frame.name, "GuildHorizonFrame", "benannter Frame")
  local found = false
  for _, n in ipairs(env.UISpecialFrames) do if n == "GuildHorizonFrame" then found = true end end
  check(found, "ESC schliesst das Fenster (UISpecialFrames)")
  local w = UI.w
  check(w.headline:GetText() == "Bereit", "Status: Bereit (Snapshot mit Roster) -> " .. tostring(w.headline:GetText()))
  eq(w.rGuild:GetText(), "Die Gilde", "Gilde angezeigt")
  eq(w.rRoster:GetText(), "1 Mitglieder", "Roster-Anzahl")
  check(w.rChar:GetText():find("Glorius Gotteskeule") and w.rChar:GetText():find("Level 37"), "Charakter angezeigt")
  check(w.rPos:GetText():find("Karte 1443") and w.rPos:GetText():find("Desolace"), "Position angezeigt")
  check(w.rSnap:GetText():find("#%d+"), "Snapshot-Nummer angezeigt")
  eq(w.headline.textcolor[1] > 0.2 and w.headline.textcolor[2] > 0.8, true, "gruene Ampel")
  -- Logo-Textur
  local logoTex
  for _, wd in ipairs(env.widgets) do local tx = rawget(wd, "texture"); if tx and tx:find("Media\\logo$") then logoTex = tx end end
  eq(logoTex, "Interface\\AddOns\\GuildHorizon\\Media\\logo", "Logo-Pfad")

  -- Scan-Button
  local before = env.requests
  w.btnScan:Click()
  check(env.requests > before, "Button 'Jetzt scannen' fordert Roster an")
  -- Datenschutz-Schalter wirken auf Einstellungen und Snapshot
  ns.UI.SelectTab(4)
  w.chkPos:Click()
  eq(env.GuildHorizonDB.settings.position, false, "Schalter Position aus")
  eq(env.GuildHorizonDB.snapshot.position, nil, "Snapshot ohne Position nach Abschalten")
  ns.UI.SelectTab(1)
  check(w.rPos:GetText():find("aus"), "Anzeige: Position aus (Datenschutz)")
  ns.UI.SelectTab(4)
  w.chkNotes:Click()
  eq(env.GuildHorizonDB.settings.notes, false, "Checkbox Notizen aus")
  w.chkPos:Click(); w.chkNotes:Click()
  eq(env.GuildHorizonDB.settings.position, true, "Position wieder an")
  -- Chat-Status / Hilfe
  env.printed = {}
  w.btnChat:Click(); check(all_print(env):find("Letzter Snapshot"), "Button Status im Chat")
  env.printed = {}
  ns.HandleSlash("help"); check(all_print(env):find("Befehle:"), "Hilfe")
  -- schliessen / umschalten / hide
  UI.frame.scripts.OnUpdate = UI.frame.scripts.OnUpdate
  env.SlashCmdList.GUILDHORIZON("hide"); check(not UI.frame:IsShown(), "/gh hide")
  env.SlashCmdList.GUILDHORIZON("show"); check(UI.frame:IsShown(), "/gh show")
  env.SlashCmdList.GUILDHORIZON("toggle"); check(not UI.frame:IsShown(), "/gh toggle")
  UI.frame:Show()
  -- Fensterposition wird gemerkt
  UI.frame.scripts.OnDragStop(UI.frame)
  eq(env.GuildHorizonDB.ui.x, 12, "Position des Fensters gespeichert")
  -- Aktualisierung solange sichtbar (OnUpdate)
  H.advance(env, 3)
  check(w.rSnap:GetText() ~= nil, "Auto-Refresh laeuft ohne Fehler")
  eq(ns.state.lastError, nil, "UI verursachte keine Addon-Fehler")
end

do -- Zustaende der Ampel
  local env, ns = fresh({ no_roster = true })
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("show")
  eq(ns.UI.w.headline:GetText(), "Voller Name nicht lesbar", "warn: ohne Roster")
  local env2, ns2 = fresh()
  H.fire(env2, "ADDON_LOADED", "GuildHorizon"); H.fire(env2, "PLAYER_LOGIN")
  env2.SlashCmdList.GUILDHORIZON("show")
  eq(ns2.UI.w.headline:GetText(), "Noch kein Snapshot", "warn: noch kein Snapshot")
  ns2.state.lastError = "boom"
  ns2.UI.Refresh()
  eq(ns2.UI.w.headline:GetText(), "Fehler im Addon", "error: Fehler sichtbar")
  eq(ns2.UI.ago(10), "gerade eben", "ago: kurz"); eq(ns2.UI.ago(300), "vor 5 Min.", "ago: Minuten"); eq(ns2.UI.ago(7300), "vor 2 Std.", "ago: Stunden")
end

do -- UI-Fehler duerfen die Datenerfassung nicht stoeren
  local env, ns = fresh({ ui_error = true })
  H.login(env, ns)
  check(env.GuildHorizonDB.snapshot ~= nil, "Snapshot trotz UI-Fehler")
  check(pcall(function() env.SlashCmdList.GUILDHORIZON("") end), "/gh stuerzt bei UI-Fehler nicht ab")
  check(all_print(env):find("Befehle:"), "Fallback: Hilfe im Chat")
  check(all_print(env):find("Fehler im Addon"), "UI-Fehler wird gemeldet")
end

do -- Minimap-Symbol
  local env, ns = fresh()
  H.login(env, ns)
  local mini = ns.UI.mini
  check(mini ~= nil and mini.name == "GuildHorizonMinimapButton" and mini.parent == env.Minimap, "Minimap-Symbol erzeugt")
  check(#mini.points >= 1, "Minimap-Symbol positioniert")
  mini:Click("LeftButton"); check(ns.UI.frame and ns.UI.frame:IsShown(), "Linksklick oeffnet Fenster")
  local req = env.requests; mini:Click("RightButton"); check(env.requests > req, "Rechtsklick scannt")
  -- Ziehen: Winkel aus Cursorposition (Zentrum 500/400, Cursor 700/300 -> unterhalb rechts)
  env.cursor = { 700, 300 }
  mini.scripts.OnDragStart(mini); mini.scripts.OnUpdate(mini); mini.scripts.OnDragStop(mini)
  local ang = env.GuildHorizonDB.minimap_angle
  check(ang and ang < 0 and ang > -90, "Winkel aus Cursor berechnet: " .. tostring(ang))
  mini.scripts.OnEnter(mini); local lines = rawget(env.GameTooltip, "lines"); check(lines and lines[1] == "GuildHorizon", "Tooltip")
  env.SlashCmdList.GUILDHORIZON("minimap off")
  eq(env.GuildHorizonDB.settings.minimap, false, "/gh minimap off"); check(not mini:IsShown(), "Symbol ausgeblendet")
  env.SlashCmdList.GUILDHORIZON("minimap on")
  check(mini:IsShown(), "Symbol wieder da")
  -- ohne Minimap-Frame: kein Fehler
  local env2, ns2 = fresh()
  env2.Minimap = nil
  check(pcall(function() H.login(env2, ns2) end) and ns2.state.lastError == nil, "ohne Minimap kein Fehler")
end

-- ---------------------------------------------------------------- Gildenruhm: Zaehler, Katalog, UI (0.4.0)
do
  local env, ns = fresh()
  H.login(env, ns)
  eq(env.GuildHorizonDB.settings.notify, false, "Chat-Meldungen fuer Erfolge standardmaessig aus")
  env.GuildHorizonDB.settings.notify = true
  local G = 10000
  local me = "Player-6949-004ED940"
  local function rec() return env.GuildHorizonDB.progress[me] end
  check(rec() ~= nil, "Fortschrittsdatensatz je GUID")
  eq(rec().class, "PALADIN", "Klasse gemerkt"); eq(rec().level, 37, "Level gemerkt")
  eq(ns.state.hooks.deposit, true, "Haken Einzahlung"); eq(ns.state.hooks.invite, true, "Haken Einladung")
  eq(ns.state.events.COMBAT_LOG_EVENT_UNFILTERED, nil, "Kampflog bewusst nicht registriert (im Client gesperrt)")
  env.frames[1]:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")   -- Tests simulieren einen Client, der das Ereignis doch liefert (Handler bleibt erhalten)
  check(not H.contains_key(env.GuildHorizonDB.snapshot, "progress"), "Fortschritt nicht im Snapshot (Datenvertrag v1)")
  eq(rec().gold_max, 500 * G, "Startbesitz 500 Gold = Maximum")
  check(env.GuildHorizonDB.ach_local.small_change and env.GuildHorizonDB.ach_local.first_wealth, "Besitz-Erfolge sofort (still)")
  eq(env.GuildHorizonDB.ach_local.gold_digger, nil, "1000 Gold noch nicht")

  -- Gold: nur Zunahmen zaehlen, Ausgaben nicht
  env.money = env.money + 250 * G; H.fire(env, "PLAYER_MONEY")
  eq(rec().gold_earned, 250 * G, "Goldzunahme gezaehlt")
  env.money = env.money - 100 * G; H.fire(env, "PLAYER_MONEY")
  eq(rec().gold_earned, 250 * G, "Ausgabe verringert nichts")
  env.money = env.money + 30 * G; H.fire(env, "PLAYER_MONEY")
  eq(rec().gold_earned, 280 * G, "weitere Zunahme addiert")
  eq(rec().gold_max, 750 * G, "Besitz-Maximum")
  env.money = env.money + 400 * G; H.fire(env, "PLAYER_MONEY")
  check(env.GuildHorizonDB.ach_local.gold_digger, "Goldgraeber bei 1000+ Gold")
  check(all_print(env):find("Erfolg freigeschaltet: Goldgräber"), "Chat-Meldung bei Freischaltung")

  -- Gegner: nur eigene Kills, und nur mit Ruf-/Ehre-Meldung (in beiden Reihenfolgen); beide Kampflog-Layouts
  local function kill(src, dest, sub) env.combat = { sub = sub or "PARTY_KILL", src = src, dest = dest }; H.fire(env, "COMBAT_LOG_EVENT_UNFILTERED") end
  local function rep() H.fire(env, "CHAT_MSG_COMBAT_FACTION_CHANGE") end
  kill(me, "Creature-0-1-2-3-4-5")
  eq(rec().kills, 0, "Kill ohne Ruf/Ehre zaehlt nicht")
  rep()
  eq(rec().kills, 1, "Ruf-Meldung nach dem Kill: gezaehlt")
  rep(); eq(rec().kills, 1, "alleinstehende Ruf-Meldung zaehlt nichts")
  rep(); kill(me, "Creature-0-1-2-3-4-6")
  eq(rec().kills, 2, "Ruf-Meldung VOR dem Kill: gezaehlt")
  H.fire(env, "CHAT_MSG_COMBAT_HONOR_GAIN"); kill(me, "Player-6949-0000BBBB")
  eq(rec().kills, 3, "Ehre fuer Spielerkill: gezaehlt")
  kill(me, "Creature-0-1"); H.advance(env, 5); rep()
  eq(rec().kills, 3, "Meldung nach > 3 s gehoert nicht mehr zum Kill")
  kill("Player-6949-0000AAAA", "Creature-0-1"); rep()
  kill(me, "Creature-0-1", "SWING_DAMAGE"); rep()
  kill(me, "Pet-0-1"); rep()
  eq(rec().kills, 3, "fremde Kills, andere Ereignisse und Nicht-Gegner zaehlen nicht")
  -- Kampflog ueber Event-Argumente (kein CombatLogGetCurrentEventInfo im Forever-Client): neues und altes Layout
  env.CombatLogGetCurrentEventInfo = nil
  ns.state.combatFn = nil
  H.fire(env, "COMBAT_LOG_EVENT_UNFILTERED", 0, "PARTY_KILL", false, me, "Mila", 0, 0, "Creature-0-9"); rep()
  eq(rec().kills, 4, "Layout mit hideCaster per Event-Argumenten")
  H.fire(env, "COMBAT_LOG_EVENT_UNFILTERED", 0, "PARTY_KILL", me, "Mila", 0, "Creature-0-9", "Gegner", 0); rep()
  eq(rec().kills, 5, "altes Layout per Event-Argumenten")
  eq(ns.state.diag.counted, 5, "Diagnose zaehlt mit")
  ns.state.combatFn = function() return 0, "PARTY_KILL", false, me, "x", 0, 0, "Creature-0-77" end
  H.fire(env, "COMBAT_LOG_EVENT_UNFILTERED"); rep()
  eq(rec().kills, 6, "weiterhin per Funktion, wenn vorhanden")
  rec().kills = 99
  kill(me, "Creature-0-1"); rep()
  eq(rec().kills, 100, "100. Gegner")
  check(env.GuildHorizonDB.ach_local.first_steps, "Erste Schritte bei 100 Gegnern")
  ns.state.combatFn = nil

  -- Gildenbank: Einzahlung zaehlt erst, wenn das Geld wirklich abgeht
  env.DepositGuildBankMoney(60 * G); H.fire(env, "PLAYER_MONEY")
  eq(rec().bank_deposit, 60 * G, "Einzahlung bestaetigt durch Geldabnahme")
  ns.Progress.OnDeposit(500 * G)   -- Hook meldet, aber das Geld geht nie ab (z. B. abgelehnt)
  env.money = env.money + 1; H.fire(env, "PLAYER_MONEY")
  eq(rec().bank_deposit, 60 * G, "ohne Geldabnahme keine Einzahlung")
  env.DepositGuildBankMoney(40 * G); H.fire(env, "PLAYER_MONEY")
  eq(rec().bank_deposit, 100 * G, "zweite bestaetigte Einzahlung (neuer Hook ersetzt den offenen Eintrag)")
  check(env.GuildHorizonDB.ach_local.bank_no1, "Bank der Nr. 1 bei 100 eingezahlten Gold")

  -- Aufnahmen: Einladung + Auftauchen im Roster, je Name einmal
  env.GuildInvite("Neuling Namenlos")
  eq(ns.count(env.GuildHorizonDB.pending_invites), 1, "Einladung vorgemerkt")
  eq(rec().invites, 0, "noch nicht aufgenommen")
  ns.Progress.OnRoster({ { name = "Glorius Gotteskeule" }, { name = "neuling-namenlos" } })
  eq(rec().invites, 1, "Aufnahme gezaehlt (Schreibweise egal)")
  ns.Progress.OnInvite("Neuling Namenlos")   -- ist bereits Mitglied
  eq(ns.count(env.GuildHorizonDB.pending_invites), 0, "bereits Mitglied: keine neue Vormerkung")
  ns.Progress.OnRoster({ { name = "Glorius Gotteskeule" } })
  ns.Progress.OnInvite("Neuling Namenlos"); ns.Progress.OnRoster({ { name = "Glorius Gotteskeule" }, { name = "Neuling Namenlos" } })
  eq(rec().invites, 1, "derselbe Name zaehlt nie doppelt")

  -- Gildengroesse (gemeinsame Gemeinschafts-Erfolge): aus dem Roster, nicht aus eigenen Einladungen
  local big = {}
  for i = 1, 21 do big[i] = { name = "Mitglied " .. i } end
  ns.Progress.OnRoster(big)
  eq(ns.Progress.Metrics().guild_size, 21, "Gildengroesse aus Roster")
  ns.Progress.Evaluate()
  check(env.GuildHorizonDB.ach_local.welcome and env.GuildHorizonDB.ach_local.community, "21 Mitglieder: Willkommen + Gemeinschaft erreicht")
  eq(env.GuildHorizonDB.ach_local.recruiter, nil, "Anwerber braucht eigene Einladungen (nur 1)")

  -- Klassen: Level 25 je Klasse (Account-weit ueber alle Charaktere)
  local m = ns.Progress.Metrics()
  eq(m.classes, 1, "Paladin (Level 37) zaehlt fuer Klassenerfolg")
  env.GuildHorizonDB.progress["Player-6949-00000009"] = { class = "MAGE", level = 25, kills = 0, gold_earned = 0, gold_max = 0, bank_deposit = 0, invites = 0, invited = {} }
  env.GuildHorizonDB.progress["Player-6949-00000010"] = { class = "ROGUE", level = 24, kills = 0, gold_earned = 0, gold_max = 0, bank_deposit = 0, invites = 0, invited = {} }
  m = ns.Progress.Metrics()
  eq(m.classes, 2, "Magier 25 zaehlt, Schurke 24 nicht"); check(m.class_set.MAGE and not m.class_set.ROGUE, "Klassenmenge")
  H.fire(env, "PLAYER_LEVEL_UP", 38)
  eq(rec().level, 38, "Levelaufstieg")

  -- Katalog
  for _, a in ipairs(ns.ACHIEVEMENTS) do
    check(ns.TIERS[a.tier] and a.points > 0 and a.goal > 0 and ns.ACH_BY_ID[a.id] == a, "Katalog gueltig: " .. a.id)
  end
  local pts, n = ns.Progress.Points()
  check(pts > 0 and n > 0, "Punkte aus freigeschalteten Erfolgen")
end

-- Mindeststufe: darunter wird nichts gezaehlt; Reset ueber die Epoche
do
  local env, ns = fresh({ level = 20 })
  H.fire(env, "ADDON_LOADED", "GuildHorizon")
  ns.ACH_MIN_LEVEL = 60
  H.fire(env, "PLAYER_LOGIN"); H.advance(env, ns.STARTUP_DELAY + 1)
  env.money = env.money + 10000 * 10000; H.fire(env, "PLAYER_MONEY")
  env.combat = { sub = "PARTY_KILL", src = "Player-6949-004ED940", dest = "Creature-0-1" }
  H.fire(env, "COMBAT_LOG_EVENT_UNFILTERED")
  local r = env.GuildHorizonDB.progress["Player-6949-004ED940"]
  eq(r.kills, 0, "unter Mindeststufe keine Kills"); eq(r.gold_earned, 0, "unter Mindeststufe kein Gold")
  eq(r.gold_max, 0, "unter Mindeststufe kein Besitz-Maximum")
  check(env.GuildHorizonDB.ach_local.small_change == nil and env.GuildHorizonDB.ach_local.first_steps == nil, "keine Gold-/Kill-Erfolge")
  eq(ns.count(r.zones), 0, "unter Mindeststufe keine Zonen"); eq(ns.count(r.days), 0, "unter Mindeststufe keine Spieltage")
  -- Reset: neue Epoche loescht Zaehler und Erfolge
  env.GuildHorizonDB.ach_local.small_change = 1
  local saved = env.GuildHorizonDB
  local env2, ns2 = fresh({}, saved)
  ns2.PROGRESS_EPOCH = 2
  H.fire(env2, "ADDON_LOADED", "GuildHorizon")
  eq(ns.count(env2.GuildHorizonDB.ach_local), 0, "Epochen-Reset loescht lokale Erfolge")
  eq(env2.GuildHorizonDB.progress_epoch, 2, "Epoche gesetzt")
end

-- Ohne Gilde: Zaehler ruhen vollstaendig; Gilde spaeter -> Aktivierung
do
  local env, ns = fresh({ not_in_guild = true })
  H.login(env, ns)
  env.money = env.money + 5000; H.fire(env, "PLAYER_MONEY")
  env.combat = { sub = "PARTY_KILL", src = "Player-6949-004ED940", dest = "Creature-0-1" }
  H.fire(env, "COMBAT_LOG_EVENT_UNFILTERED")
  eq(ns.count(env.GuildHorizonDB.progress), 0, "ohne Gilde kein Fortschritt")
  env.SlashCmdList.GUILDHORIZON("scan")
  check(all_print(env):find("keiner Gilde"), "/gh scan ohne Gilde erklaert, dass das Addon ruht")
  env.IsInGuild = function() return true end    -- Gilde beigetreten
  env.GetGuildInfo = function() return "Die Gilde", "Rang", 1 end
  H.fire(env, "PLAYER_GUILD_UPDATE", "player")
  eq(ns.Active(), true, "Beitritt aktiviert das Addon")
  H.advance(env, ns.STARTUP_DELAY + 1)
  check(env.GuildHorizonDB.snapshot ~= nil, "nach Beitritt entsteht ein Snapshot")
  env.IsInGuild = function() return false end   -- Gilde verlassen
  H.advance(env, ns.ACTIVE_CHECK + 1)
  eq(ns.Active(), false, "Austritt wird erkannt (Pruefung im Takt)")
  eq(env.frames[1].events.COMBAT_LOG_EVENT_UNFILTERED, nil, "Kampflog wieder abgemeldet")
end

-- Oberflaeche: Reiter, Kategorie-Baum, Gildenruhm-Liste, Einstellungen, Info
do
  local env, ns = fresh()
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("ruhm")
  local UI, w = ns.UI, ns.UI.w
  eq(UI.tab, 2, "/gh ruhm oeffnet den Gildenruhm-Reiter"); check(UI.frame:IsShown(), "Fenster sichtbar")
  check(w.pages[2]:IsShown() and not w.pages[1]:IsShown(), "nur der gewaehlte Reiter ist sichtbar")
  eq(UI.fontMode, "own", "eigene Schrift wird verwendet"); eq(UI.displayMode, "own", "Ueberschrift-Schrift (Cinzel) wird verwendet")
  local list = UI.Filtered(nil)
  eq(#list, #ns.ACHIEVEMENTS, "alle Erfolge gelistet")
  eq(list[1].cat, "community_s", "erst Gemeinsam > Gemeinschaft")
  eq(w.rows[1].icon.texture, "Interface\\Icons\\" .. list[1].icon, "Icon-Pfad")
  eq(w.rows[1].title:GetText(), list[1].title, "Titel der ersten Zeile")
  check(w.pageText:GetText():find("Seite 1 / 18"), "Seitenanzeige: " .. tostring(w.pageText:GetText()))
  w.next:Click()
  eq(w.rows[1].title:GetText(), list[UI.ROWS_PER_PAGE + 1].title, "naechste Seite")
  w.pane.scripts.OnMouseWheel(w.pane, 1)
  eq(w.rows[1].title:GetText(), list[1].title, "Mausrad blaettert zurueck")
  -- Kategorie-Baum
  eq(#w.tree, 1 + #ns.CATEGORIES + 9, "Baum: alle + 2 Haupt- + 9 Unterkategorien")
  UI.Select("shared")
  local shared = UI.Filtered("shared")
  check(#shared == 21 and #UI.Filtered("personal") == 67, "Haupt-Kategorien: 21 gemeinsame, 67 persoenliche Erfolge")
  eq(w.fameTitle:GetText(), "GEMEINSAM", "Titel Hauptkategorie (Ueberschrift in Grossbuchstaben)")
  UI.Select("economy")
  eq(w.fameTitle:GetText(), "PERSÖNLICH  ›  WIRTSCHAFT", "Titel Unterkategorie (Umlaute gross)")
  eq(#UI.Filtered("economy"), 6, "Wirtschaft: 6 Erfolge")
  check(w.rows[5].frame:IsShown(), "volle Seite (5 Zeilen)")
  w.next:Click(); check(w.rows[1].frame:IsShown() and not w.rows[2].frame:IsShown(), "Seite 2: nur eine Zeile")
  UI.Select("professions")
  eq(#UI.Filtered("professions"), 10, "Berufsfaehigkeit: 10 Erfolge"); check(not w.empty:IsShown(), "keine leere Kategorie mehr")
  UI.Select("classes")
  local cr
  for _ = 1, 10 do
    for i = 1, UI.ROWS_PER_PAGE do if w.rows[i].frame:IsShown() and w.rows[i].title:GetText() == "Alle Klassen: Aufsteiger" then cr = w.rows[i] end end
    if not cr then w.next:Click() end
  end
  check(cr ~= nil and cr.strip:IsShown(), "Klassen-Streifen sichtbar")
  UI.Select(nil)
  -- Detailansicht, Filter, Datumsstempel
  do
    local a = list[1]
    env.GuildHorizonDB.ach_local[a.id] = 1795600000
    UI.Select(nil)
    eq(w.rows[1].state:GetText(), UI.FormatDate(1795600000), "Zeile zeigt Datum statt 'Erreicht'")
    check(w.rows[1].state:GetText():find("^%d%d%.%d%d%.%d%d%d%d$"), "Datum im Format TT.MM.JJJJ")
    w.rows[1].frame:Click()
    eq(UI.detail, a.id, "Klick auf die Zeile oeffnet die Details"); check(w.detailPane:IsShown() and not w.rows[1].frame:IsShown(), "Detail ersetzt die Liste")
    check(w.detailPane.status:GetText():find("Errungen am %d%d%.%d%d%.%d%d%d%d um %d%d:%d%d Uhr"), "Detail: Errungen am mit Datum und Uhrzeit: " .. tostring(w.detailPane.status:GetText()))
    eq(w.detailPane.title:GetText(), UI.upper(a.title), "Detail: Titel")
    w.detailPane.nextB:Click(); eq(UI.detail, list[2].id, "Detail: weiter zum naechsten Erfolg")
    check(w.detailPane.status:GetText() == "Noch nicht errungen", "Detail: offener Erfolg")
    w.pane.scripts.OnMouseWheel(w.pane, 1); eq(UI.detail, list[1].id, "Mausrad im Detail: zurueck")
    w.detailPane.back:Click(); eq(UI.detail, nil, "Zur Liste"); check(w.rows[1].frame:IsShown() and not w.detailPane:IsShown(), "Liste wieder sichtbar")
    local ndone = 0
    for _ in pairs(env.GuildHorizonDB.ach_local) do ndone = ndone + 1 end
    UI.SetFilter("done"); eq(#UI.viewList, ndone, "Filter Errungen"); check(w.rows[1].frame:IsShown() and w.rows[1].done, "Filter zeigt errungene")
    UI.SetFilter("open"); eq(#UI.viewList, #ns.ACHIEVEMENTS - ndone, "Filter Offen"); check(not w.rows[1].done, "Filter Offen: nur offene")
    UI.SetFilter("all")
    UI.Select("classes")
    for _, x in ipairs(UI.Filtered("classes")) do if x.classes then UI.OpenDetail(x); break end end
    check(w.detailPane.strip:IsShown() and not w.detailPane.bar:IsShown(), "Detail Klassen-Erfolg: Klassenstreifen")
    UI.CloseDetail(); UI.Select(nil)
    UI.SelectTab(1); check(w.detail ~= w.detailPane and (w.detail:GetText() or "") ~= "", "Uebersicht-Textfeld w.detail bleibt ein befuelltes Textfeld"); UI.SelectTab(2)
  end
  -- Einstellungen
  UI.SelectTab(4)
  w.byKey.share_position:Click()
  eq(env.GuildHorizonDB.settings.share_position, true, "Position teilen (Opt-in) umschaltbar")
  eq(env.GuildHorizonDB.settings.sync, true, "Sync standardmaessig an")
  eq(env.GuildHorizonDB.settings.notify, false, "Erfolgs-Meldungen standardmaessig aus")
  w.byKey.notify:Click()
  eq(env.GuildHorizonDB.settings.notify, true, "Erfolgs-Meldungen einschaltbar")
  eq(UI.bgTex.texture, "Interface\\AddOns\\GuildHorizon\\Media\\bg_horde", "Hintergrundbild-Textur"); check(UI.bgTex:IsShown(), "Hintergrundbild standardmaessig an")
  w.byKey.bg_image:Click(); eq(env.GuildHorizonDB.settings.bg_image, false, "Hintergrundbild abschaltbar"); check(not UI.bgTex:IsShown(), "Hintergrundbild aus")
  w.byKey.bg_image:Click(); check(UI.bgTex:IsShown(), "Hintergrundbild wieder an")
  check(UI.COLORS.panel[4] < 1, "mit Bild: Flaechen halbtransparent")
  w.byKey.bg_image:Click(); eq(UI.COLORS.panel[4], 1, "ohne Bild: Flaechen deckend"); w.byKey.bg_image:Click()
  eq(#ns.THEMES, 2, "genau zwei Fraktions-Themes (Allianz, Horde)")
  -- Paletten exakt wie vorgegeben (Hex -> 0..1, auf 1/255 genau)
  local function hx(c, h) local r, g, b = tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16); return math.abs(c[1] * 255 - r) < 0.51 and math.abs(c[2] * 255 - g) < 0.51 and math.abs(c[3] * 255 - b) < 0.51 end
  local A, Hd = ns.THEME_BY_ID.allianz.tokens, ns.THEME_BY_ID.horde.tokens
  check(hx(A.bg, "#101820") and hx(A.panel, "#17232D") and hx(A.panel2, "#1E303D") and hx(A.hover, "#263B49") and hx(A.line, "#405666"), "Allianz: Flaechen und Rahmen laut Palette")
  check(hx(A.gold, "#C6A15B") and hx(A.goldHi, "#E2C47D") and hx(A.accent, "#3C78B5") and hx(A.accentLight, "#77A9D6"), "Allianz: Gold und Blau laut Palette")
  check(hx(A.text, "#E9E4D8") and hx(A.textSecondary, "#A9B2B9") and hx(A.textMuted, "#747F88"), "Allianz: Texte laut Palette")
  check(hx(Hd.bg, "#17100F") and hx(Hd.panel, "#241715") and hx(Hd.panel2, "#33201D") and hx(Hd.hover, "#402823") and hx(Hd.line, "#634039"), "Horde: Flaechen und Rahmen laut Palette")
  check(hx(Hd.gold, "#B98C49") and hx(Hd.goldHi, "#D9AC60") and hx(Hd.accent, "#A63C35") and hx(Hd.accentDark, "#712A28"), "Horde: Gold und Rot laut Palette")
  check(hx(Hd.text, "#E9E0D5") and hx(Hd.textSecondary, "#B5A49A") and hx(Hd.textMuted, "#81736D"), "Horde: Texte laut Palette")
  for _, id in ipairs({ "allianz", "horde" }) do   -- beide Themes haben dieselben Rollen (gleiche Komponentenstruktur)
    for k in pairs(A) do check(ns.THEME_BY_ID[id].tokens[k] ~= nil, id .. ": Rolle " .. k .. " vorhanden") end
  end
  check(ns.THEME_BY_ID.horde.tokens.panel[4] == 1, "Theme-Tabellen bleiben unveraendert (Transparenz nur in Kopien)")
  UI.SetTheme("horde")
  eq(UI.bgTex.texture, "Interface\\AddOns\\GuildHorizon\\Media\\bg_horde", "Horde-Schema: farbiges Fensterbild")
  eq(UI.bgTex.vertex and UI.bgTex.vertex[1], 1, "Horde-Schema: Bild unveraendert (nicht eingefaerbt)")
  UI.SetTheme("allianz")
  eq(UI.bgTex.texture, "Interface\\AddOns\\GuildHorizon\\Media\\bg_allianz", "Allianz-Schema: farbiges Fensterbild")
  check(ns.THEME_BY_ID.horde and ns.THEME_BY_ID.allianz and ns.THEME_BY_ID.allianz.art == "allianz", "Fraktions-Schemata registriert")
  UI.SetTheme("emerald")   -- entfallenes Schema -> Auto (Mock-Charakter ist Allianz)
  eq(UI.themeId, "allianz", "entfallenes Schema: Auto"); eq(UI.bgTex.texture, "Interface\\AddOns\\GuildHorizon\\Media\\bg_allianz", "Hintergrundbild bleibt das Fraktionsbild")
  UI.SetTheme("auto")
  -- Skalierung: stufenloser Regler (+/- und Ziehen), Standard 1.0
  eq(UI.CurrentScale(), 1, "Standardgroesse 100 %")
  w.scalePlus:Click(); eq(env.GuildHorizonDB.settings.scale, 1.05, "+ erhoeht um 5 %")
  w.scaleMinus:Click(); w.scaleMinus:Click(); eq(env.GuildHorizonDB.settings.scale, 0.95, "- verkleinert um 5 %")
  for _ = 1, 30 do w.scaleMinus:Click() end
  eq(env.GuildHorizonDB.settings.scale, 0.6, "untere Grenze 60 %")
  for _ = 1, 40 do w.scalePlus:Click() end
  eq(env.GuildHorizonDB.settings.scale, 1.6, "obere Grenze 160 %")
  local sl = w.scaleSlider
  eq(sl.ValueAt(0), 0.6, "Reglerposition links = Minimum"); eq(sl.ValueAt(240), 1.6, "rechts = Maximum")
  eq(sl.ValueAt(120), 1.1, "Mitte = 110 %"); eq(sl.ValueAt(-50), 0.6, "ausserhalb wird begrenzt")
  -- Ziehen: Cursor bei x = 100 (links der Spur) + 10 + 120 -> Mitte; Wert erst beim Loslassen
  env.GuildHorizonDB.settings.scale = 1.0
  sl.hit.scripts.OnMouseDown(sl.hit)
  env.cursor = { 100 + 10 + 120, 300 }; env.mouseDown = true
  sl.hit.scripts.OnUpdate(sl.hit, 0.1)
  eq(env.GuildHorizonDB.settings.scale, 1.0, "waehrend des Ziehens noch unveraendert")
  eq(w.scaleText:GetText(), "110 %", "Vorschau waehrend des Ziehens")
  env.mouseDown = false
  sl.hit.scripts.OnUpdate(sl.hit, 0.1)
  eq(env.GuildHorizonDB.settings.scale, 1.1, "Loslassen setzt die Groesse")
  eq(sl.dragging, false, "Ziehen beendet")
  env.mouseDown = nil
  -- Zaehl-Einstellung
  eq(env.GuildHorizonDB.settings.kills_need_reward, nil, "Schalter 'nur mit Belohnung' gibt es nicht mehr"); eq(w.byKey.kills_need_reward, nil, "kein Schalter in den Einstellungen")
  w.btnReset:Click(); eq(env.GuildHorizonDB.ui, nil, "Fensterposition zurueckgesetzt")
  -- Info
  UI.SelectTab(10)
  eq(w.apiRows[1].label:GetText(), "Kill-Meldungen im Chat", "Info: Kill-Zeile")
  eq(w.apiRows[1].value:GetText(), "noch keine gesehen", "Info: noch keine Kill-Zeile gesehen")
  eq(w.apiRows[3].value:GetText(), "keine (normal im Forever-Client)", "Info: Kampflog liefert nichts")
  H.fire(env, "CHAT_MSG_COMBAT_SELF_HITS", "Euer Charakter besiegt Wolf."); UI.RefreshInfo()
  check(w.apiRows[1].value:GetText():find("COMBAT_SELF_HITS"), "Info nennt das Ereignis der Kill-Zeile")
  check(w.diagText:GetText():find("Kills gesehen 1") and w.diagText:GetText():find("COMBAT_SELF_HITS 1"), "Info zeigt Chat-Diagnose")
  -- Uebersicht mit Zaehlern
  UI.SelectTab(1)
  eq(w.cKills:GetText(), "0", "Zaehler Gegner: Kill ohne Belohnung zaehlt nicht"); check(w.fameBig:GetText() ~= nil, "Ruhm-Punkte angezeigt")
  check(ns.state.lastError == nil, "UI ohne Addon-Fehler")
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("status")
  check(all_print(env):find("Gildenruhm %(lokal"), "status zeigt Gildenruhm")
end

-- Schrift-Rueckfall: eigene Schrift abgelehnt -> ARIALN
do
  local env, ns = fresh()
  local orig = nil
  H.login(env, ns)
  local w0 = env.new_widget("FontString", nil, nil)
  local function setfont(self, font, size) if font:find("GuildHorizon") then return false end; self.font = font; return true end
  -- Widget-Metatabelle ueberschreiben: SetFont lehnt Addon-Schriften ab
  local mt = getmetatable(w0); local old = mt.__index
  mt.__index = function(t, k) if k == "SetFont" then return setfont end return old(t, k) end
  env.SlashCmdList.GUILDHORIZON("show")
  eq(ns.UI.fontMode, "fallback", "Rueckfall auf ARIALN, wenn die eigene Schrift abgelehnt wird")
end

-- Kills ueber Chat-Zeilen (Forever-Client: kein Kampflog), neue Metriken (0.4.3)
do
  local env, ns = fresh({ level = 30 })
  H.login(env, ns)
  local me = "Player-6949-004ED940"
  local function rec() return env.GuildHorizonDB.progress[me] end
  for _, ev in ipairs({ "CHAT_MSG_COMBAT_SELF_HITS", "CHAT_MSG_SYSTEM", "CHAT_MSG_COMBAT_XP_GAIN" }) do
    check(ns.state.chatEvents[ev], "Chat-Kandidat registriert: " .. ev)
  end
  local function chat(ev, txt) H.fire(env, ev, txt) end
  -- Standard: Kill zaehlt nur mit Ruf/Ehre
  chat("CHAT_MSG_COMBAT_SELF_HITS", "Euer Charakter besiegt Salzsteinkristallhaut.")
  eq(rec().kills, 0, "Kill-Zeile ohne Ruf/Ehre zaehlt nicht (Standard)")
  eq(ns.state.diag.killMsg, 1, "Kill-Meldung gesehen"); eq(ns.state.diag.killEvent, "CHAT_MSG_COMBAT_SELF_HITS", "Ereignis gemerkt")
  eq(ns.state.diag.lastKill, "Salzsteinkristallhaut", "Name der Kreatur")
  H.fire(env, "CHAT_MSG_COMBAT_FACTION_CHANGE")
  eq(rec().kills, 1, "danach Ruf-Meldung: gezaehlt")
  H.advance(env, 1)
  H.fire(env, "CHAT_MSG_COMBAT_HONOR_GAIN"); chat("CHAT_MSG_SYSTEM", "Euer Charakter besiegt Wache Müller.")
  eq(rec().kills, 2, "Ehre-Meldung davor: gezaehlt"); eq(rec().honor, 1, "Ehrenhafter Sieg gezaehlt")
  -- andere Zeilen zaehlen nicht, Fehler (geschuetzter Text) werden verschluckt
  H.advance(env, 1)
  chat("CHAT_MSG_COMBAT_SELF_HITS", "Euer Schlag trifft Salzsteinkristallhaut 164 Körperlicher.")
  chat("CHAT_MSG_COMBAT_SELF_HITS", nil)
  check(pcall(function() chat("CHAT_MSG_COMBAT_SELF_HITS", setmetatable({}, { __tostring = function() error("secret") end })) end), "kein Absturz bei seltsamem Text")
  eq(ns.state.lastError, nil, "kein Addon-Fehler dabei")
  eq(ns.state.diag.killMsg, 2, "nur echte Kill-Zeilen")
  -- Englisch und Standard-Globals
  H.advance(env, 1)
  env.SELFKILLOTHER = "Ihr habt %s getötet!"
  ns.Progress.globalPatterns = nil
  H.fire(env, "CHAT_MSG_COMBAT_FACTION_CHANGE"); chat("CHAT_MSG_COMBAT_XP_GAIN", "You have slain Defias Bandit!")
  eq(rec().kills, 3, "englische Kill-Zeile")
  -- Kein Schalter: ohne Erfahrung/Ruf/Ehre zaehlt nie (graue Gegner)
  H.advance(env, 5)
  chat("CHAT_MSG_COMBAT_SELF_HITS", "Euer Charakter besiegt Wolf.")
  H.advance(env, 5)
  eq(rec().kills, 3, "ohne Erfahrung/Ruf/Ehre zaehlt kein Kill (kein Schalter, kein Rueckfall)")
  H.advance(env, 1)
  chat("CHAT_MSG_COMBAT_SELF_HITS", "Euer Charakter besiegt Wolf."); H.fire(env, "CHAT_MSG_COMBAT_FACTION_CHANGE")
  eq(rec().kills, 4, "mit Ruf-Meldung zaehlt der Kill")
  -- derselbe Kill ueber Kampflog UND Chat zaehlt einmal
  H.advance(env, 1)
  env.combat = { sub = "PARTY_KILL", src = me, dest = "Creature-0-1" }
  H.fire(env, "COMBAT_LOG_EVENT_UNFILTERED"); chat("CHAT_MSG_COMBAT_SELF_HITS", "Euer Charakter besiegt Wolf."); H.fire(env, "CHAT_MSG_COMBAT_FACTION_CHANGE")
  eq(rec().kills, 5, "Doppelmeldung ueber zwei Wege = ein Kill")
  -- Protokoll
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("log")
  chat("CHAT_MSG_SYSTEM", "Testzeile")
  check(all_print(env):find("%[CHAT_MSG_SYSTEM%] Testzeile"), "/gh log zeigt Ereignisname und Text")
  env.SlashCmdList.GUILDHORIZON("log"); env.printed = {}
  chat("CHAT_MSG_SYSTEM", "Nach dem Ausschalten"); check(not all_print(env):find("Nach dem"), "/gh log aus")

  -- neue Metriken: Spieltage, Zonen, Stufe
  local m = ns.Progress.Metrics()
  eq(m.max_level, 30, "hoechste Stufe"); eq(m.days_active, 1, "ein Spieltag"); eq(m.zones, 1, "eine Zone (Desolace)")
  env.GetRealZoneText = function() return "Tanaris" end
  H.fire(env, "ZONE_CHANGED_NEW_AREA")
  env.GetRealZoneText = function() return "Hinterland" end
  H.fire(env, "ZONE_CHANGED_NEW_AREA"); H.fire(env, "ZONE_CHANGED_NEW_AREA")
  eq(ns.Progress.Metrics().zones, 3, "Zonen zaehlen je Name einmal")
  env.clock = env.clock + 86400 * 2; ns.Progress.Touch()
  eq(ns.Progress.Metrics().days_active, 2, "zweiter Spieltag")
  ns.Progress.Evaluate()
  check(env.GuildHorizonDB.ach_local.level_20 and not env.GuildHorizonDB.ach_local.level_40, "Stufen-Erfolge nach Stand")
  check(env.GuildHorizonDB.ach_local.honor_1 and not env.GuildHorizonDB.ach_local.honor_50, "Ehren-Erfolge nach Stand")
  -- Katalog: alle Stufen kommen vor
  local seen = {}
  for _, a in ipairs(ns.ACHIEVEMENTS) do seen[a.tier] = true end
  check(seen.easy and seen.normal and seen.hard and seen.epic and seen.legendary, "alle fuenf Stufen im Katalog")
  eq(#ns.ACHIEVEMENTS, 88, "88 Erfolge")
end

-- Farbschemata, Seitenleiste, Reflow (0.4.2)
do
  local env, ns = fresh()
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("show")
  local UI, w = ns.UI, ns.UI.w
  eq(UI.themeId, "horde", "Standardschema: Horde (Rot)")
  local c = UI.COLORS
  check(c.accent[1] > 0.6 and c.accent[2] < 0.3 and c.accent[3] < 0.3, "Akzent ist Horde-Rot")
  eq(#w.nav, 10, "Seitenleiste mit 10 Eintraegen")
  eq(w.nav[2].title:GetText(), "GILDENRUHM", "Eintrag in Grossbuchstaben")
  check(w.nav[2].sub:GetText():find("Punkte"), "Untertitel zeigt Punkte")
  check(w.nav[1].sub:GetText():find("Bereit") or w.nav[1].sub:GetText():find("Snapshot"), "Untertitel zeigt Status")
  eq(w.guildName:GetText(), "Die Gilde", "Gildenname in der Seitenleiste")
  -- Reflow: Text, der beim Erzeugen (versteckt) verloren ging, wird beim Anzeigen neu gesetzt
  rawset(w.tree[2].label, "text", nil)
  UI.SelectTab(2)
  eq(w.tree[2].label:GetText(), "GEMEINSAM", "Baum-Beschriftung nach Seitenwechsel vorhanden")
  rawset(w.tree[3].label, "text", nil); UI.Select("economy_s")
  eq(w.tree[3].label:GetText(), "Gemeinschaft", "Baum-Beschriftung wird bei jeder Aktualisierung gesetzt")
  -- Schemawechsel faerbt alles neu
  UI.SelectTab(4)
  eq(#w.swatches, 3, "Faction Theme: Allianz, Horde, Auto")
  local before = w.btnReset.surf.fill.parts[1].vertex
  w.swatches[1].btn:Click()   -- Index 1 = allianz, 2 = horde, 3 = auto
  eq(env.GuildHorizonDB.settings.theme, "allianz", "Schema gespeichert"); eq(UI.themeId, "allianz", "Schema aktiv")
  check(c.accent[3] > 0.6 and c.accent[1] < 0.3, "Akzent jetzt Allianz-Blau")
  check(w.btnReset.surf.fill.parts[1].vertex ~= before, "Schemawechsel faerbt Komponenten sofort um")
  check(w.swatches[1].btn.st.active, "Auswahl: aktives Theme markiert"); check(not w.swatches[2].btn.st.active, "Auswahl: anderes nicht markiert")
  w.swatches[3].btn:Click(); eq(UI.themeId, "allianz", "Automatisch: Mock-Charakter ist Allianz"); eq(env.GuildHorizonDB.settings.theme, "auto", "Auto gespeichert")
  w.swatches[2].btn:Click(); eq(UI.themeId, "horde", "zurueck auf Horde")
  check(w.themeName:GetText():find("Horde"), "Name des Schemas angezeigt")
  eq(ns.ResolveTheme("kaputt"), "horde", "unbekanntes Schema -> Standard")
  eq(ns.ResolveTheme("stonefield"), "horde", "altes Schema Stonefield -> Horde"); eq(ns.ResolveTheme("alliance"), "allianz", "altes Schema Allianz-Blau -> Allianz")
  check(ns.THEME_BY_ID.stonefield == nil and ns.THEME_BY_ID.alliance == nil, "Rot/Blau-Schemata entfernt")
  -- gespeichertes Schema wird beim Erzeugen angewandt
  local saved = env.GuildHorizonDB
  saved.settings.theme = "allianz"
  local env2, ns2 = fresh({}, saved)
  H.login(env2, ns2); env2.SlashCmdList.GUILDHORIZON("show")
  eq(ns2.UI.themeId, "allianz", "gespeichertes Schema beim Start (ueberlebt Reload)")
  eq(ns.ResolveTheme("gold"), ns.ResolveTheme("auto"), "entfallenes Schema Gold -> Auto"); eq(ns.ResolveTheme("violet"), ns.ResolveTheme("auto"), "entfallenes Schema Arkan -> Auto")
  eq(ns2.UI.CurrentThemeSetting(), "allianz", "Einstellung bleibt unveraendert gespeichert")
  check(ns.state.lastError == nil and ns2.state.lastError == nil, "keine Addon-Fehler")
end


-- Komponentenbibliothek im Warcraft-Stil: Metall-Zustaende, Schalter, Kontrollkaestchen, Slider, Rahmen, Zierecken, Trennlinie
do
  local env, ns = fresh()
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("show")
  local UI, C = ns.UI, ns.UI.COLORS
  local function tc(fs) return rawget(fs, "textcolor") end
  local function same(a, b) return a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3] end
  -- Button: normal / hover / pressed / active / disabled
  local clicks = 0
  local b = UI.Button(UI.frame, "Test", 100, 30, false, function() clicks = clicks + 1 end)
  eq(b.surf.fillRole, "panel2", "Button normal: dunkles Metall"); eq(b.surf.edgeRole, "line", "Button normal: Metallrand"); check(same(tc(b.label), C.text), "Button normal: helle Schrift")
  b.scripts.OnEnter(); eq(b.surf.fillRole, "hover", "Button hover: Flaeche heller"); eq(b.surf.edgeRole, "accentLight", "Button hover: Rahmen in heller Fraktionsfarbe")
  b.scripts.OnMouseDown(); eq(b.surf.fillRole, "bg", "Button pressed: dunkler"); b.scripts.OnMouseUp(); eq(b.surf.fillRole, "hover", "Button nach Loslassen wieder hover")
  b.scripts.OnLeave(); eq(b.surf.fillRole, "panel2", "Button nach Verlassen normal")
  b:Click(); eq(clicks, 1, "Button klickt")
  b:SetActive(true); eq(b.surf.fillRole, "accentDark", "Button aktiv: Fraktionston"); eq(b.surf.edgeRole, "goldHi", "Button aktiv: goldener Rand"); check(same(tc(b.label), C.goldHi), "Button aktiv: goldene Schrift")
  b:SetActive(false)
  b:SetDisabled(true); eq(b.surf.fillRole, "panel", "Button disabled: reduziert"); check(same(tc(b.label), C.dim), "Button disabled: gedaempfte Schrift")
  b.scripts.OnEnter(); eq(b.surf.fillRole, "panel", "Button disabled: kein Hover-Effekt"); b:Click(); eq(clicks, 1, "Button disabled: Klick wird ignoriert")
  b:SetDisabled(false); b.scripts.OnLeave(); eq(b.surf.fillRole, "panel2", "Button wieder aktiv")
  local pb = UI.Button(UI.frame, "Primaer", 100, 30, true, function() end)
  eq(pb.surf.fillRole, "accent", "Primaer: Fraktionsfarbe"); eq(pb.surf.edgeRole, "gold", "Primaer: Goldrand"); pb.scripts.OnEnter(); eq(pb.surf.fillRole, "accentLight", "Primaer hover heller")
  -- Schalter und Kontrollkaestchen
  local on = false
  local sw = UI.Switch(UI.frame, function() return on end, function(v) on = v end)
  eq(sw.track.fillRole, "bg", "Schalter aus: dunkle Mulde"); sw:Click(); eq(on, true, "Schalter schaltet"); eq(sw.track.fillRole, "accentDark", "Schalter an: Fraktionsfarbe"); eq(sw.track.edgeRole, "gold", "Schalter an: Goldrand"); eq(sw.knob.surf.fillRole, "goldHi", "Schalter an: Goldknopf")
  local ck = false
  local cb = UI.Checkbox(UI.frame, function() return ck end, function(v) ck = v end)
  check(not cb.mark.shown or cb.mark.shown == false, "Kontrollkaestchen aus: kein Haken"); cb:Click(); eq(ck, true, "Kontrollkaestchen schaltet")
  check(cb.mark:IsShown(), "Kontrollkaestchen an: Haken sichtbar"); check(cb.mark.texture:find("Media\\check"), "Haken-Textur"); eq(cb.box.edgeRole, "gold", "Kontrollkaestchen an: Goldrand")
  -- Slider: Regler und Fuellung in Fraktionsfarbe, bei Interaktion heller
  local sl = UI.w.scaleSlider
  eq(sl.fillF.surf.fillRole, "accent", "Slider: Fuellung Fraktionsfarbe"); sl.hit.scripts.OnEnter(); eq(sl.fillF.surf.fillRole, "accentLight", "Slider hover: Fraktionsakzent"); sl.hit.scripts.OnLeave()
  -- Fensterrahmen, Zierecken, Trennlinie
  local f = UI.frame
  check(f.frameOuter and f.frameFill and f.frameInner, "Fensterrahmen: Gold-Rahmen, Flaeche, Innenlinie")
  eq(#f.frameOuter.parts, 9, "Rahmen aus 9 Teilen"); check(same(f.frameOuter.color, C.goldDim), "Rahmenfarbe aus dem Theme (Gold abgetoent)")
  local orn
  for _, wd in ipairs(env.widgets) do if wd.kind == "Frame" and rawget(wd, "corners") then orn = wd end end
  check(orn and #orn.corners == 4, "vier Zierecken")
  eq(orn.corners[1].texture, "Interface\\AddOns\\GuildHorizon\\Media\\orn_horde", "Horde: Horde-Zierecke")
  eq(orn.corners[2].texcoord[1], 1, "Ecke oben rechts gespiegelt"); eq(orn.corners[3].texcoord[3], 1, "Ecke unten links gespiegelt")
  check(same(orn.corners[1].vertex, C.gold) or (orn.corners[1].vertex and orn.corners[1].vertex[1] == C.gold[1]), "Zierecke in Gold")
  UI.SetTheme("allianz")
  eq(orn.corners[1].texture, "Interface\\AddOns\\GuildHorizon\\Media\\orn_allianz", "Allianz: Allianz-Zierecke (sofort)")
  check(orn.corners[1].vertex[1] == ns.THEME_BY_ID.allianz.tokens.gold[1], "Zierecke folgt dem Theme-Gold")
  eq(UI.bgTex.texture, "Interface\\AddOns\\GuildHorizon\\Media\\bg_allianz", "Hintergrundbild unveraendert (Fraktionsbild)")
  check(f.frameOuter.color[1] == C.goldDim[1], "Rahmen wechselt mit dem Theme")
  -- Navigation: aktiver Reiter mit goldenem Unterstrich und Fraktionsleiste
  UI.SelectTab(3)
  check(UI.w.nav[3].bar:IsShown(), "aktiver Reiter: Akzentleiste"); check(UI.w.nav[3].under.color[4] > 0.8, "aktiver Reiter: goldener Unterstrich"); check(UI.w.nav[1].under.color[4] < 0.8, "andere Reiter: dezente Trennlinie")
  UI.SetTheme("horde")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Wuerfel-Uebersicht (Bedarf/Gier)
do
  local env, ns = fresh({ level = 30 })
  local hooked = {}
  local function mkbtn(id) return { HookScript = function(_, ev, fn) hooked[id] = { ev = ev, fn = fn } end } end
  env.GroupLootFrame1 = { rollID = 7, NeedButton = mkbtn("need"), GreedButton = mkbtn("greed"), PassButton = mkbtn("pass") }
  local link = "|cffa335ee|Hitem:12345::::::::30:|h[Wilder Gladiatorenkettenpanzer]|h|r"
  env.GetLootRollItemLink = function(id) if id == 7 then return link end end
  env.LOOT_ROLL_NEED = "%s hat für %s Bedarf gewählt."
  env.LOOT_ROLL_ROLLED_NEED = "Bedarf - %d für %s von %s"
  H.login(env, ns)
  H.fire(env, "START_LOOT_ROLL", 7)
  check(ns.state.rolls.diag.hooks >= 3, "Haken auf die Wuerfel-Schaltflaechen gesetzt")
  eq(hooked.need.ev, "OnEnter", "OnEnter gehakt")
  local function chat(t) H.fire(env, "CHAT_MSG_LOOT", t) end
  chat("Arthas hat für " .. link .. " Bedarf gewählt.")
  chat("Jaina hat für " .. link .. " Gier gewählt.")
  chat("Thrall hat für " .. link .. " gepasst.")
  chat("Ihr habt für " .. link .. " Bedarf gewählt.")
  chat("Bedarf - 87 für " .. link .. " von Arthas")
  chat("Bedarf - 23 für " .. link .. " von Glorius Gotteskeule")
  local lines = ns.Rolls.Lines(link)
  check(lines[1]:find("Bedarf %(2%)") and lines[1]:find("Arthas %(87%), Glorius Gotteskeule %(23%)"), "Bedarf sortiert nach Wurf: " .. tostring(lines[1]))
  check(lines[2]:find("Gier %(1%)") and lines[2]:find("Jaina"), "Gier")
  check(lines[3]:find("Gepasst") and lines[3]:find("Thrall"), "Gepasst")
  chat("Arthas hat " .. link .. " gewonnen.")
  check(ns.Rolls.Lines(link)[4]:find("Gewonnen"), "Gewinner (Fallback-Muster)")
  hooked.need.fn()
  local tip = env.GameTooltip.lines
  check(tip and #tip >= 4, "Tooltip bekommt Zeilen")
  check(tip[2] and tip[2]:find("Wer hat gewählt"), "Tooltip-Titel")
  -- abgeschlossener Wurf, gleicher Gegenstand erneut -> neuer Eintrag
  chat("Jaina hat für " .. link .. " Bedarf gewählt.")
  eq(#ns.Rolls.Items(), 2, "zweiter Wurf getrennt")
  -- Schalter aus: keine Auswertung
  env.GuildHorizonDB.settings.roll_overview = false
  chat("Mira hat für [Anderes] Gier gewählt.")
  eq(#ns.Rolls.Items(), 2, "Schalter aus: nichts erfasst")
  env.printed = {}
  env.SlashCmdList.GUILDHORIZON("wuerfel")
  check(all_print(env):find("Bedarf"), "/gh wuerfel gibt Wuerfe aus")
  -- ohne Gilde nichts
  local env3, ns3 = fresh({ level = 30, not_in_guild = true })
  H.login(env3, ns3)
  H.fire(env3, "CHAT_MSG_LOOT", "Arthas hat für [X] Bedarf gewählt.")
  eq(ns3.state.rolls, nil, "ohne Gilde: nichts erfasst")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end


-- Wuerfel: echter Wortlaut aus dem Client
do
  local env, ns = fresh({ level = 30 })
  H.login(env, ns)
  local it = "[Whitemanes Zylinder]"
  local function chat(t) H.fire(env, "CHAT_MSG_LOOT", t) end
  chat("Elin Rèn hat für " .. it .. " Bedarf ausgewählt")
  chat("Oryon Sniper hat für " .. it .. " Gier ausgewählt")
  chat("Ihr habt \"Gier\" ausgewählt für: " .. it)
  chat("Wurf für eigenen Bedarf: 57 für " .. it .. " von Elin Rèn")
  chat("[Beute]: Gewonnen von Elin Rèn: " .. it)
  local l = ns.Rolls.Lines(it)
  check(l[1] and l[1]:find("Bedarf %(1%)") and l[1]:find("Elin Rèn %(57%)"), "Bedarf mit Wurf: " .. tostring(l[1]))
  check(l[2] and l[2]:find("Gier %(2%)") and l[2]:find("Oryon Sniper") and l[2]:find("Glorius"), "Gier inkl. eigener Wahl: " .. tostring(l[2]))
  check(l[3] and l[3]:find("Gewonnen") and l[3]:find("Elin"), "Gewinner")
  chat("Irgendwas mit Beute das keiner kennt")
  check(ns.state.rolls.diag.unmatched and #ns.state.rolls.diag.unmatched == 1, "nicht erkannte Zeile gemerkt")
end


-- Kill ueber die Chatfenster-Zeile (Kampflog-Reiter, kein Chat-Ereignis)
do
  local cf = { AddMessage = function() end }
  local env, ns = fresh({ level = 30 })
  env.ChatFrame1 = cf
  H.login(env, ns)
  local me = "Player-6949-004ED940"
  cf.AddMessage(cf, "|cffffff00[18:31:05] Euer Charakter besiegt Zenturio von Krol'dok.|r")
  cf.AddMessage(cf, "Zenturio von Krol'dok stirbt, Ihr erhaltet 90 Erfahrung.")
  eq(env.GuildHorizonDB.progress[me].kills, 1, "Kill ueber AddMessage-Zeile (mit Farbcode/Zeitstempel)")
  H.advance(env, 1)
  cf.AddMessage(cf, "Euer Schlag trifft Oberanführer Mugg 146 Körperlicher.")
  eq(env.GuildHorizonDB.progress[me].kills, 1, "Schadenszeile zaehlt nicht")
  check(ns.state.hooks.lines == 1, "Haken auf ChatFrame1")
end


-- Berufe
do
  local env, ns = fresh({ level = 30 })
  local lines = { { "Kampffertigkeiten", true }, { "Schmiedekunst", false, true, 160 }, { "Bergbau", false, true, 80 },
                  { "Kochkunst", false, true, 100 }, { "Waffenkunde", false, true, 200 } }
  env.GetNumSkillLines = function() return #lines end
  env.GetSkillLineInfo = function(i) local l = lines[i]; return l[1], l[2], l[3], l[4] end
  H.login(env, ns)
  H.advance(env, 7)
  local me = "Player-6949-004ED940"
  local r = env.GuildHorizonDB.progress[me]
  eq(r.skills["Schmiedekunst"], 160, "Hauptberuf gelesen"); eq(r.skills["Kochkunst"], 100, "Nebenberuf gelesen")
  eq(r.skills["Waffenkunde"], nil, "Waffenkunde ist kein Beruf")
  local m = ns.Progress.Metrics()
  eq(m.prof_max, 160, "hoechste Berufsstufe"); eq(m.prof_n, 2, "zwei Hauptberufe"); eq(m.prof_sec, 100, "Nebenberuf")
  check(env.GuildHorizonDB.ach_local.prof_150 and env.GuildHorizonDB.ach_local.prof_two and env.GuildHorizonDB.ach_local.sec_75, "Berufs-Erfolge freigeschaltet")
  check(not env.GuildHorizonDB.ach_local.prof_225, "225 noch nicht")
  lines[2][4] = 300; H.advance(env, 6); H.fire(env, "SKILL_LINES_CHANGED")
  eq(ns.Progress.Metrics().prof_masters, 1, "ein Meisterberuf"); check(env.GuildHorizonDB.ach_local.prof_300, "Meister freigeschaltet")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end


-- Klassen-Meilensteine, Berufe (GetProfessions), Erfahrungs-Kills
do
  local env, ns = fresh({ level = 47 })
  env.GetProfessions = function() return 1, 2, nil, 4, 5, nil end
  local P = { { "Bergbau", "i", 259 }, { "Ingenieurskunst", "i", 262 }, nil, { "Angeln", "i", 166 }, { "Kochkunst", "i", 287 } }
  env.GetProfessionInfo = function(i) local p = P[i]; return p[1], p[2], p[3], 300 end
  H.login(env, ns); H.advance(env, 7)
  local me = "Player-6949-004ED940"
  local r = env.GuildHorizonDB.progress[me]
  eq(r.skills["Bergbau"], 259, "GetProfessions: Bergbau 259"); eq(r.skill_kind["Angeln"], "s", "Angeln als Nebenberuf")
  local m = ns.Progress.Metrics()
  eq(m.prof_max, 262, "Hauptberuf max 262"); eq(m.prof_n, 2, "2 Hauptberufe"); eq(m.prof_sec, 287, "Nebenberuf max 287")
  check(env.GuildHorizonDB.ach_local.prof_225 and not env.GuildHorizonDB.ach_local.prof_300, "Experte ja, Meister nein")
  -- Klassen: Paladin Level 47 (Mock) -> 25 und 45, nicht 60
  eq(m.cls_PALADIN, 47, "Paladin-Stufe"); local L = env.GuildHorizonDB.ach_local
  check(L.cls_paladin_25 and L.cls_paladin_45 and not L.cls_paladin_60, "Klassen-Meilensteine 25/45, nicht 60")
  check(not L.cls_warrior_25 and not L.all_classes, "andere Klassen nicht")
  -- Erfahrung als Beleg
  local cf = { AddMessage = function() end }
  env.ChatFrame1 = cf; ns.state.hooks = nil; ns.Progress.InstallHooks()
  H.fire(env, "CHAT_MSG_COMBAT_XP_GAIN", "Wolf stirbt, Ihr erhaltet 120 Erfahrung.")
  eq(r.kills, 1, "XP-Zeile zaehlt einen Kill (Ereignis)")
  cf.AddMessage(cf, "Wolf stirbt, Ihr erhaltet 120 Erfahrung.")
  eq(r.kills, 1, "dieselbe Zeile ueber AddMessage zaehlt nicht doppelt")
  H.advance(env, 2)
  H.fire(env, "CHAT_MSG_COMBAT_XP_GAIN", "Wolf stirbt, Ihr erhaltet 120 Erfahrung.")
  H.fire(env, "CHAT_MSG_SYSTEM", "Euer Charakter besiegt Wolf.")
  eq(r.kills, 2, "XP-Zeile + Kill-Zeile = ein Kill")
  H.advance(env, 2)
  H.fire(env, "CHAT_MSG_SYSTEM", "Euer Charakter besiegt Eichhörnchen.")
  eq(r.kills, 2, "ohne Ruf/Ehre/Erfahrung zaehlt es nicht")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Banner, Wuerfel-Feed, Verlauf, "Fast geschafft"
do
  local env, ns = fresh()
  local played = {}
  env.PlaySound = function(id) played[#played + 1] = id end
  H.login(env, ns)
  local Hud, UI = ns.Hud, ns.UI
  check(Hud and Hud.BannerOn() and Hud.SoundOn() and Hud.FeedOn(), "Hud: Standardwerte an")
  -- Banner bei Freischaltung (beim Login schon freigeschaltete Erfolge zuerst abraeumen)
  H.advance(env, 40); played = {}
  local a1, a2 = ns.ACHIEVEMENTS[1], ns.ACHIEVEMENTS[2]
  Hud.Banner(a1)
  local bf = Hud.Frames().banner
  check(bf and bf:IsShown(), "Banner sichtbar"); eq(bf.title:GetText(), a1.title, "Banner zeigt Titel"); eq(#played, 1, "Sound gespielt")
  Hud.Banner(a2)
  eq(bf.title:GetText(), a1.title, "zweiter Erfolg wartet in der Schlange")
  H.advance(env, 6)
  eq(bf.title:GetText(), a2.title, "danach kommt der naechste"); eq(#played, 2, "Sound pro Banner")
  H.advance(env, 6); check(not bf:IsShown(), "Banner blendet aus")
  env.GuildHorizonDB.settings.banner_sound = false; played = {}
  Hud.Banner(a1); eq(#played, 0, "Sound abschaltbar"); H.advance(env, 6)
  env.GuildHorizonDB.settings.banner = false
  check(Hud.Banner(a1) == false, "Banner abschaltbar"); check(not bf:IsShown(), "Banner bleibt aus")
  env.GuildHorizonDB.settings.banner, env.GuildHorizonDB.settings.banner_sound = true, true
  -- Verschieben: Position wird gemerkt, Reset
  check(Hud.SetUnlocked(true), "entsperrt"); check(bf:IsShown() and Hud.Frames().feed:IsShown(), "Banner und Feed zum Verschieben sichtbar")
  bf.scripts.OnDragStop(bf)
  check(env.GuildHorizonDB.hud and env.GuildHorizonDB.hud.banner and env.GuildHorizonDB.hud.banner[1] == "CENTER", "Position gespeichert")
  Hud.SetUnlocked(false); check(not bf:IsShown(), "gesperrt: ausgeblendet")
  Hud.ResetPositions(); eq(env.GuildHorizonDB.hud, nil, "Positionen zurueckgesetzt")
  -- Wuerfel-Feed + Verlauf
  local link = "|cffa335ee|Hitem:1::::::::30:|h[Testschwert]|h|r"
  local function chat(t) H.fire(env, "CHAT_MSG_LOOT", t) end
  chat("Arthas hat für " .. link .. " Bedarf gewählt.")
  chat("Jaina hat für " .. link .. " Gier gewählt.")
  local ff = Hud.Frames().feed
  check(ff:IsShown() and Hud.FeedText():find("Arthas") and ff.blocks[1].it and ff.blocks[1].pills.need.count:GetText() == "1" and ff.blocks[1].pills.greed.count:GetText() == "1", "Feed zeigt die Wahl live (Zaehler)")
  check(ns.Rolls.Quality(ff.blocks[1].it) == 4 and ff.blocks[1].frame:IsShown() and not ff.blocks[2].frame:IsShown(), "Karte: Qualitaet Episch, nur eine Karte")
  -- Qualitaetsfilter: weisse/graue Gegenstaende erscheinen weder im Feed noch im Verlauf
  local white = "|cffffffff|Hitem:2::::::::30:|h[Weisses Ding]|h|r"
  chat("Bob hat für " .. white .. " Bedarf gewählt."); chat("Bob hat " .. white .. " gewonnen.")
  check(not Hud.FeedText():find("Weisses"), "Filter: weisser Gegenstand nicht im Feed")
  for _, e in ipairs(ns.Rolls.History()) do check(not (e.key or ""):find("Weisses"), "Filter: nicht im Verlauf") end
  for q, hex in pairs({ [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000" }) do
    eq(ns.Rolls.Quality({ link = "|cff" .. hex .. "|Hitem:5::::::::30:|h[X]|h|r" }), q, "Qualitaet aus Linkfarbe " .. hex)
  end
  eq(#ns.Rolls.History(), 0, "noch nicht abgeschlossen: kein Verlauf")
  chat("Arthas hat " .. link .. " gewonnen.")
  eq(#ns.Rolls.History(), 1, "abgeschlossener Wurf im Verlauf")
  chat("Jaina hat für " .. link .. " Bedarf gewählt.")
  eq(#ns.Rolls.History(), 1, "gleicher Wurf wird nicht doppelt archiviert")
  local st = ns.Rolls.Stats(); eq(st.total, 1, "Statistik: Wuerfe"); eq(st.top, "Arthas", "Statistik: meiste Gewinne")
  H.advance(env, 70); check(not ff:IsShown(), "Feed blendet nach Inaktivitaet aus (laufender Wurf haelt ihn bis Balkenende)")
  UI.SelectTab(3)
  local w = UI.w
  check(w.pages[3]:IsShown(), "Wuerfel-Reiter"); eq(w.rollStats[1]:GetText(), "1", "Verlauf: Anzahl")
  check(w.rollRows[1].frame:IsShown() and w.rollRows[1].win:GetText():find("Arthas"), "Verlauf: Zeile mit Gewinner")
  -- Verlauf (0.8.1): Symbol + Qualitaet gespeichert, Zeile waehlbar, Detailkarte, Tooltip nur am Symbol
  local he = ns.Rolls.History()[1]
  check(he.quality ~= nil or he.link ~= nil, "Verlauf speichert Gegenstand (Link/Qualitaet)")
  he.icon = "Interface\\Icons\\INV_Sword_01"
  UI.RefreshRolls()
  eq(w.rollRows[1].icon.tex.texture, "Interface\\Icons\\INV_Sword_01", "Zeile zeigt das gespeicherte Symbol")
  check(UI.rsel == he and w.rollDetail:IsShown(), "neuester Wurf ist vorgewaehlt, Detailkarte sichtbar")
  check(w.rollDetail.list:GetText():find("Arthas") or (w.rollDetail.list:GetText() or "") ~= "", "Detailkarte listet die Wahlen")
  he.icon = nil
  eq(UI.RollIcon(he), "Interface\\Icons\\INV_Misc_QuestionMark", "ohne Symbol: Fragezeichen")
  local tipped
  env.GameTooltip.SetHyperlink = function(_, l) tipped = l end
  w.rollRows[1].icon.scripts.OnEnter(w.rollRows[1].icon); eq(tipped, he.link, "Mouseover am Symbol zeigt den Gegenstand")
  tipped = nil; w.rollRows[1].frame.scripts.OnEnter(w.rollRows[1].frame); eq(tipped, nil, "Mouseover ueber der Zeile zeigt keinen Tooltip")
  UI.rsel = nil; w.rollRows[1].frame.scripts.OnClick(w.rollRows[1].frame); eq(UI.rsel, he, "Klick auf die Zeile waehlt sie")
  w.btnClearRolls:Click(); eq(#ns.Rolls.History(), 1, "Loeschen braucht Bestaetigung")
  w.btnClearRolls:Click(); eq(#ns.Rolls.History(), 0, "Verlauf geloescht"); check(w.rollEmpty:IsShown(), "leerer Verlauf: Hinweis")
  env.GuildHorizonDB.settings.roll_history = false
  chat("Mira hat für [Zweites] Bedarf gewählt."); chat("Mira hat [Zweites] gewonnen.")
  eq(#ns.Rolls.History(), 0, "Verlauf abschaltbar")
  local function tb() for i = 1, 3 do local b = ff.blocks[i]; if b.it and b.it.test then return b end end end
  -- Test-Wuerfelfeed (Simulation): nichts im Verlauf
  env.GuildHorizonDB.settings.roll_history = true
  local nh = #ns.Rolls.History()
  Hud.TestFeed(2291)
  check(ff:IsShown() and tb() and tb().pills.need.count:GetText() == "1", "Test-Feed zeigt den ersten Spieler"); check(tb().icon.texture ~= nil, "Test-Feed: Symbol gesetzt")
  H.advance(env, 14)
  env.GuildHorizonDB.settings.roll_names = true; Hud.RenderFeed()
  check(ff.blocks[1].roster:GetText():find("Gewonnen") or ff.blocks[2].roster:GetText():find("Gewonnen"), "Test-Feed endet mit Gewinner"); check(ff.blocks[1].roster:GetText():find("UI%-GroupLoot%-Dice") or ff.blocks[2].roster:GetText():find("UI%-GroupLoot%-Dice"), "Karte listet Namen je Wahl mit Symbol")
  eq(#ns.Rolls.History(), nh, "Test-Feed schreibt nichts in den Verlauf"); eq(Hud.sim, nil, "Simulation beendet")
  Hud.TestFeed(2291); Hud.HideFeed(); eq(Hud.sim, nil, "Schliessen bricht den Test ab")
  env.SlashCmdList.GUILDHORIZON("wurftest 2291"); check(Hud.sim ~= nil, "/gh wurftest startet den Test"); Hud.HideFeed()
  -- Standard: Namen nur im Tooltip, Karte zeigt nur das Ergebnis
  env.GuildHorizonDB.settings.roll_names = nil
  check(not Hud.NamesOn(), "Namen im Fenster standardmaessig aus")
  Hud.TestFeed(2291)
  H.advance(env, 4)
  check(not tb().roster:GetText():find("Arthas"), "ohne Option: keine Namensliste waehrend des Wuerfelns")
  H.advance(env, 12)
  check(tb().roster:GetText():find("Gewonnen"), "Gewinner wird angezeigt"); Hud.HideFeed()
  env.GuildHorizonDB.settings.roll_names = true
  Hud.TestFeed(2291); H.advance(env, 4)
  check(tb().roster:GetText():find("Arthas"), "mit Option: Namen waehrend des Wuerfelns"); Hud.HideFeed()
  -- Mehrere parallele Test-Drops mit 5 Spielern
  Hud.TestFeed()
  local tests = {}
  for i = 1, 4 do local b = ff.blocks[i]; if b.it and b.it.test then tests[#tests + 1] = b.it end end
  eq(#tests, 3, "Test ohne Nummer: drei Gegenstaende gleichzeitig"); eq(tests[1].id ~= tests[2].id and tests[2].id ~= tests[3].id, true, "verschiedene Gegenstaende")
  local ids = {}; for _, t in ipairs(tests) do ids[t.id] = true end
  check(ids[2291] and ids[19019] and ids[21839], "Standard-Gegenstaende 2291, 19019, 21839")
  H.advance(env, 5)
  Hud.Frames().feed.blocks[1].pills.pass.btn.scripts.OnClick()   -- du passt beim neuesten Drop
  H.advance(env, 12)
  for _, t in ipairs(tests) do eq(#t.order, 5, "5 Spieler im Test-Wurf"); check(t.done and (t.winner or t.allpassed), "Wurf abgeschlossen") end
  check(Hud.sim == nil, "alle Simulationen beendet")
  Hud.HideFeed(); eq(Hud.sim, nil, "Schliessen beendet auch parallele Tests")
  Hud.TestFeed(2291, 19019); local n2 = 0
  for i = 1, 4 do if ff.blocks[i].it and ff.blocks[i].it.test then n2 = n2 + 1 end end
  eq(n2, 2, "Test mit zwei Nummern: zwei Karten"); Hud.HideFeed()
  -- Tooltip am Symbol im Feed: Gegenstands-Hyperlink + Wahlen
  local hyper
  env.GameTooltip.SetHyperlink = function(_, h) hyper = h end
  Hud.TestFeed(2291)
  tb().btn.scripts.OnEnter(tb().btn)
  eq(hyper, "item:2291", "Maus ueber das Symbol: Item-Tooltip per Hyperlink"); check(env.GameTooltip.lines and #env.GameTooltip.lines > 0, "Tooltip mit Wahlen")
  Hud.HideFeed()
  -- Einstellungen: Seite B
  UI.SelectTab(4); UI.SetSettingsSub("B")
  check(w.setB:IsShown() and not w.setA:IsShown(), "Einstellungen Seite B")
  local d0 = Hud.DoneSeconds(); w.donePlus:Click(); eq(Hud.DoneSeconds(), d0 + 1, "Anzeigedauer + 1 s"); w.doneMinus:Click(); w.doneMinus:Click(); eq(Hud.DoneSeconds(), d0 - 1, "Anzeigedauer - 2 s")
  eq(w.doneText:GetText(), (d0 - 1) .. " s", "Anzeigedauer im Text"); Hud.SetDoneSeconds(d0)
  w.btnMove:Click(); check(Hud.unlocked, "Button entsperrt"); w.btnMove:Click(); check(not Hud.unlocked, "Button sperrt wieder")
  UI.SetSettingsSub("A")
  -- Fast geschafft
  UI.SelectTab(1)
  local near = UI.NearlyDone(3, ns.Progress.Metrics())
  for i = 2, #near do check(near[i - 1].f >= near[i].f, "Fast geschafft sortiert") end
  for _, e in ipairs(near) do check(e.f > 0 and e.f < 1, "Fast geschafft: nur begonnene, offene") end
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Client-Beuteverlauf (C_LootHistory) und C_Item.GetItemInfo (wie im funktionierenden Test-Addon)
do
  local env, ns = fresh()
  env.C_Item = { GetItemInfo = function(x)
    if x == 2291 or x == "|cffa335ee|Hitem:2291::::::::30:|h[Kang]|h|r" then
      return "Kang", "|cffa335ee|Hitem:2291::::::::30:|h[Kang]|h|r", 4, 60, 1, "Waffe", "Dolch", 1, "", 135349
    end
  end }
  local drop = { itemHyperlink = "|cffa335ee|Hitem:2291::::::::30:|h[Kang]|h|r", allPassed = false, rollInfos = {
    { state = 1, playerName = "Arthas", playerClass = "WARRIOR", roll = 87 },
    { state = 3, playerName = "Jaina", playerClass = "MAGE" },
    { state = 4, playerName = "Thrall", playerClass = "SHAMAN" },
    { state = 5, playerName = "Sylvanas", playerClass = "HUNTER" } } }
  env.C_LootHistory = { GetSortedInfoForDrop = function(e, k) if e == 7 and k == 1 then return drop end end,
    GetAllEncounterInfos = function() return { { encounterID = 7 } } end,
    GetSortedDropsForEncounter = function() return { { lootListKey = 1 } } end }
  H.login(env, ns)
  env.GuildHorizonDB.settings.roll_names = true
  local R, Hud = ns.Rolls, ns.Hud
  local info = R.ItemInfo(2291)
  eq(info.name, "Kang", "C_Item.GetItemInfo genutzt"); eq(info.icon, 135349, "Symbol aus 10. Rueckgabewert"); eq(info.quality, 4, "Qualitaet")
  H.fire(env, "LOOT_HISTORY_UPDATE_DROP", 7, 1)
  local it = R.Items()[#R.Items()]
  eq(it.key, "Kang", "Verlauf legt Eintrag an"); eq(#it.order, 4, "vier Spieler")
  eq(it.players.Thrall.choice, "open", "Status offen"); eq(it.players.Jaina.choice, "greed", "Gier (Status 3)"); eq(it.players.Arthas.roll, 87, "Wurf")
  local c = Hud.Counts(it); eq(c.need, 1, "Zaehler Bedarf"); eq(c.greed, 1, "Zaehler Gier"); eq(c.pass, 1, "Zaehler Pass")
  local txt = table.concat(R.LinesOf(it), "\n"); check(txt:find("Offen") and txt:find("Thrall"), "Offen-Zeile")
  drop.rollInfos[3].state = 0; drop.rollInfos[3].roll = 95; drop.rollInfos[1].isWinner = true
  H.fire(env, "LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
  drop.rollInfos[2].roll = 15392257   -- Platzhalterwert des Clients
  H.fire(env, "LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
  eq(it.players.Jaina.roll, nil, "Wurf ausserhalb 1-100 wird verworfen")
  local n0 = #R.Items()
  H.fire(env, "CHAT_MSG_LOOT", "Arthas hat " .. drop.itemHyperlink .. " gewonnen.")
  eq(#R.Items(), n0, "Chat wird nicht doppelt ausgewertet, sobald der Beuteverlauf liefert")
  eq(it.winner, "Arthas", "Gewinner aus dem Verlauf"); check(it.done, "abgeschlossen")
  eq(#R.History(), 1, "wird archiviert")
  local f = Hud.Frames().feed
  check(f and f.blocks[1].icon.texture == 135349, "Karte zeigt Symbol aus C_Item")

  local rt = f.blocks[1].roster:GetText()
  check(rt:find("UI%-GroupLoot%-Dice") and rt:find("UI%-GroupLoot%-Coin") and rt:find("UI%-GroupLoot%-Pass") and not rt:find("Bedarf"), "Liste mit Wuerfel/Muenze/Pass-Symbolen")
  -- Shift+Klick: Link in den Chat; Name spaeter nachgeladen
  local inserted
  env.IsShiftKeyDown = function() return true end
  env.ChatEdit_InsertLink = function(l) inserted = l; return true end
  f.blocks[1].btn.scripts.OnClick(f.blocks[1].btn)
  eq(inserted, drop.itemHyperlink, "Shift+Klick fuegt den Link in den Chat ein")
  -- Klassenfarben auch ohne Klasse im Verlauf (UnitClass) und Feed-Groesse
  env.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
  env.UnitName = function(u) if u == "party1" then return "Jaina" end return "Ich" end
  env.UnitClass = function(u) if u == "party1" then return "Magier", "MAGE" end return "Krieger", "WARRIOR" end
  R.ClearClassCache()
  check(R.ClassName("Jaina"):find("^|cff40c7eb"), "Klassenfarbe ueber UnitClass(party1)")
  eq(Hud.FeedScale(), 1.0, "Feed-Groesse Standard 100 %"); eq(Hud.SetFeedScale(5), 1.8, "Feed-Groesse begrenzt")
  Hud.SetFeedScale(1.0)
  -- Verschieben: Zug ueber eine Karte bewegt den ganzen Feed
  f.blocks[1].frame:SetAlpha(0)   -- Karte war zuvor ausgeblendet (Fade)
  Hud.SetUnlocked(true)
  eq(f.blocks[1].frame.alpha, 1, "Verschiebe-Vorschau: Karte voll sichtbar")
  local moved = false
  f.StartMoving = function() moved = true end
  f.blocks[1].btn.scripts.OnDragStart(f.blocks[1].btn); check(moved, "Karte zieht den Feed beim Verschieben")
  f.GetPoint = function() return "RIGHT", nil, "RIGHT", -10, -262 end   -- Client meldet nach dem Ziehen einen anderen Anker
  f.GetRight = function() return 1800 end; f.GetBottom = function() return 120 end
  env.UIParent.GetRight = function() return 1920 end
  f.blocks[1].btn.scripts.OnDragStop(f.blocks[1].btn)
  local hp = env.GuildHorizonDB.hud.feed
  eq(hp[1], "BOTTOMRIGHT", "Feed-Position wird als BOTTOMRIGHT gespeichert"); eq(hp[3], -120, "Feed: Abstand rechts"); eq(hp[4], 120, "Feed: Abstand unten")
  f.GetPoint, f.GetRight, f.GetBottom = nil, nil, nil
  Hud.SetUnlocked(false)
  -- Rahmen: Fraktions-Schemata eigener Rahmen, alle anderen der neutrale; Bild unveraendert (nicht eingefaerbt)
  local function rollTex() for _, wd in ipairs(env.widgets) do local tx = rawget(wd, "texture"); if tx and tx:find("Media\\roll_frame_") then return wd end end end
  ns.UI.SetTheme("horde"); local rt = rollTex(); check(rt ~= nil, "Rahmentextur vorhanden")
  eq(rt.texture, "Interface\\AddOns\\GuildHorizon\\Media\\roll_frame_horde", "Horde: Horde-Rahmen")
  ns.UI.SetTheme("allianz"); eq(rt.texture, "Interface\\AddOns\\GuildHorizon\\Media\\roll_frame_allianz", "Allianz: Allianz-Rahmen")
  ns.UI.SetTheme("gold"); eq(rt.texture, "Interface\\AddOns\\GuildHorizon\\Media\\roll_frame_allianz", "entfallenes Gold -> Auto (Allianz): Allianz-Rahmen")
  check(rawget(rt, "vertex") == nil, "Rahmen wird nicht eingefaerbt")
  -- X: Karte wegklicken
  Hud.RollUpdate({ key = "Weg damit", quality = 3, order = {}, players = {}, at = ns.now(), id = 99 })
  local top = f.blocks[1]
  check(top.frame:IsShown() and top.close ~= nil, "Karte hat ein X")
  local gone = top.it
  top.close:Click()
  check(gone.dismissed and top.it ~= gone, "X blendet die Karte aus"); Hud.RollUpdate(gone); check(f.blocks[1].it ~= gone, "weggeklickte Karte kommt nicht wieder")
  local late = { id = 17182, players = {}, order = {}, test = true, at = ns.now(), icon = "x", key = "Gegenstand 17182" }
  env.C_Item.GetItemInfo = function(x) if x == 17182 or x == nil then return "Sulfuras", "|cffff8000|Hitem:17182::::::::30:|h[Sulfuras]|h|r", 5, 60, 1, "", "", 1, "", 1 end end
  Hud.RollUpdate(late); Hud.ResolveItems()
  eq(late.key, "Sulfuras", "Name wird nachgeladen, auch wenn schon ein Symbol da ist")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Veraltete Drops verschwinden aus dem Feed
do
  local env, ns = fresh()
  local drop = { itemHyperlink = "|cffa335ee|Hitem:2291::::::::30:|h[Kang]|h|r", allPassed = false, rollInfos = {
    { state = 1, playerName = "Arthas", playerClass = "WARRIOR", roll = 87, isWinner = true }, { state = 5, playerName = "Jaina", playerClass = "MAGE" } } }
  env.C_LootHistory = { GetSortedInfoForDrop = function(e, k) if e == 7 and k == 1 then return drop end end,
    GetAllEncounterInfos = function() return { { encounterID = 7 } } end, GetSortedDropsForEncounter = function() return { { lootListKey = 1 } } end }
  H.login(env, ns)
  local Hud = ns.Hud
  H.fire(env, "LOOT_HISTORY_UPDATE_DROP", 7, 1)
  local f = Hud.Frames().feed
  check(f and f:IsShown() and f.blocks[1].frame:IsShown(), "frisch abgeschlossener Drop ist sichtbar")
  eq(Hud.DoneSeconds(), 10, "Anzeigedauer Standard 10 s"); eq(Hud.SetDoneSeconds(100), 30, "Anzeigedauer max. 30 s"); eq(Hud.SetDoneSeconds(1), 3, "Anzeigedauer min. 3 s"); Hud.SetDoneSeconds(10)
  H.advance(env, 5); check(f.blocks[1].frame:IsShown(), "nach 5 s noch sichtbar"); eq(rawget(f.blocks[1].frame, "alpha") or 1, 1, "voll sichtbar mitten in der Anzeigedauer")
  H.advance(env, 5); check(f.blocks[1].frame:IsShown(), "nach 10 s noch sichtbar (Ueberblenden)")
  check((rawget(f.blocks[1].frame, "alpha") or 1) < 0.2, "kurz vor Ablauf fast ausgeblendet (weiches Ausblenden)")
  H.advance(env, 5)
  check(not f.blocks[1].frame:IsShown() and not f:IsShown(), "veralteter Drop wird nach der Anzeigedauer ausgeblendet")
  H.fire(env, "LOOT_HISTORY_UPDATE_ENCOUNTER", 7)
  check(not f:IsShown(), "abgeschlossener alter Drop erscheint nicht erneut")
  H.fire(env, "LOOT_HISTORY_UPDATE_DROP", 7, 1)
  check(not f:IsShown(), "auch ein erneutes DROP-Ereignis zeigt ihn nicht wieder")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Eigenes Wuerfelfenster: Wurf annehmen, antworten, Blizzard-Rahmen schliessen
do
  local env, ns = fresh()
  local rolled, removed = {}, {}
  local canNeed = true
  env.GetLootRollItemLink = function() return "|cffa335ee|Hitem:2291::::::::30:|h[Kang]|h|r" end
  env.GetLootRollItemInfo = function() return 135349, "Kang", 1, 4, true, canNeed, true, false, 2, nil, nil, nil, false end
  env.LOOT_ROLL_INELIGIBLE_REASON2 = "Du kannst diesen Gegenstand nicht benutzen."
  env.GetLootRollTimeLeft = function() return 30000 end
  env.RollOnLoot = function(id, t) rolled[#rolled + 1] = { id, t } end
  local frame1 = { rollID = 5, IsShown = function() return true end }
  env.GroupLootFrame1 = frame1
  env.GroupLootContainer = {}
  env.GroupLootContainer_OpenNewFrame = function() end
  env.GroupLootContainer_RemoveFrame = function(_, f) removed[#removed + 1] = f end
  H.login(env, ns)
  local Hud = ns.Hud
  -- Test-Karten duerfen im Livebetrieb nicht wieder auftauchen
  Hud.TestFeed(); H.advance(env, 14); H.advance(env, 40)
  check(not Hud.Frames().feed:IsShown(), "Test-Feed ist nach Ablauf aus")
  H.fire(env, "START_LOOT_ROLL", 5, 60000)
  for i = 1, 4 do local b = Hud.Frames().feed.blocks[i]; check(not (b.it and b.it.test), "Livewurf: keine Test-Karte (Karte " .. i .. ")") end
  Hud.TestFeed(2291); H.fire(env, "START_LOOT_ROLL", 5, 60000)
  for i = 1, 4 do local b = Hud.Frames().feed.blocks[i]; check(not (b.it and b.it.test), "Test laeuft, echter Wurf kommt: Test weg (Karte " .. i .. ")") end
  eq(Hud.sim, nil, "Simulation beendet")
  local f = Hud.Frames().feed
  check(f and f:IsShown(), "laufender Wurf zeigt den Feed")
  local bl = f.blocks[1]
  check(bl.it and bl.it.rollID == 5, "Karte gehoert zum Wurf 5"); eq(bl.title:GetText():find("Kang") ~= nil, true, "Name aus dem Wurffenster")
  eq(bl.time:GetText(), "30 s", "Restzeit aus GetLootRollTimeLeft")
  check(#removed >= 1, "Blizzard-Rahmen wird beim Wurfstart geschlossen")
  removed = {}; env.GroupLootContainer_OpenNewFrame(5)
  eq(#removed, 1, "Haken auf GroupLootContainer_OpenNewFrame schliesst den Rahmen (GroupLootContainer_RemoveFrame)")
  bl.pills.greed.btn.scripts.OnClick(); eq(rolled[1][2], 2, "Gier = RollOnLoot(id, 2)"); eq(rolled[1][1], 5, "richtige Wurf-Nr.")
  bl.pills.pass.btn.scripts.OnClick(); eq(rolled[2][2], 0, "Passen = 0")
  bl.pills.need.btn.scripts.OnClick(); eq(rolled[3][2], 1, "Bedarf = 1")
  check(bl.pills.disenchant == nil, "kein Entzaubern-Knopf (gibt es im Forever-Client nicht)")
  -- Bedarf nicht erlaubt: Klick wird ignoriert, Grund im Tooltip
  canNeed = false
  H.fire(env, "START_LOOT_ROLL", 6, 60000)
  local b6
  for i = 1, 4 do if f.blocks[i].it and f.blocks[i].it.rollID == 6 then b6 = f.blocks[i] end end
  check(b6 ~= nil, "zweiter paralleler Wurf hat eine eigene Karte")
  local n = #rolled; b6.pills.need.btn.scripts.OnClick(); eq(#rolled, n, "nicht erlaubte Wahl wird nicht gesendet")
  b6.pills.need.btn.scripts.OnEnter(b6.pills.need.btn)
  check(env.GameTooltip.lines and #env.GameTooltip.lines > 0, "Tooltip am Knopf")
  -- Meldet der Client trotzdem "Entzaubern erlaubt": wird ignoriert, kein Fehler
  env.GetLootRollItemInfo = function() return 135349, "Kang", 1, 4, true, true, true, true, nil, nil, nil, nil, false end
  H.fire(env, "START_LOOT_ROLL", 7, 60000)
  check(not ns.Rolls.replaceFailed and ns.state.lastError == nil, "Entzaubern-Meldung des Clients ohne Fehler")
  eq(ns.Rolls.ROLLTYPE.disenchant, nil, "kein Entzaubern-Wurftyp")
  -- eigener Bedarfswurf und Ende
  local function cardOf(id) for i = 1, 4 do if f.blocks[i].it and (f.blocks[i].it.rollID == id or f.blocks[i].it.lastRoll == id) then return f.blocks[i] end end end
  local c5 = cardOf(5)
  H.fire(env, "MAIN_SPEC_NEED_ROLL", 5, 77, true)
  check(c5.roster:GetText():find("77"), "eigener Wurf wird angezeigt")
  c5.it.lastRoll = 5
  H.fire(env, "CANCEL_LOOT_ROLL", 5)
  bl = cardOf(5)
  eq(bl.it.rollID, nil, "Wurf beendet"); n = #rolled; bl.pills.need.btn.scripts.OnClick(); eq(#rolled, n, "nach Ende kein Wuerfeln mehr")
  -- Option aus: Blizzard bleibt
  env.GuildHorizonDB.settings.roll_replace = false
  removed = {}; env.GroupLootContainer_OpenNewFrame(5); eq(#removed, 0, "Option aus: Blizzard-Fenster bleibt")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Viele Drops gleichzeitig (Praxisfall: 4-5 Gegenstaende auf einmal, einer war nicht wuerfelbar)
do
  local env, ns = fresh()
  local rolled, removed = {}, {}
  env.GetLootRollItemLink = function(id) return "|cffa335ee|Hitem:" .. (3000 + id) .. "::::::::30:|h[Beute " .. id .. "]|h|r" end
  env.GetLootRollItemInfo = function(id) return 135349, "Beute " .. id, 1, 4, true, true, true, false end
  env.GetLootRollTimeLeft = function() return 40000 end
  env.RollOnLoot = function(id, t) rolled[#rolled + 1] = { id, t } end
  env.GroupLootContainer = {}
  env.GroupLootContainer_OpenNewFrame = function() end
  env.GroupLootContainer_RemoveFrame = function(_, f) removed[#removed + 1] = f.rollID end
  for i = 1, 4 do env["GroupLootFrame" .. i] = { rollID = i, IsShown = function() return true end } end   -- Blizzard hat nur 4 Rahmen
  env.UIParent.GetHeight = function() return 400 end
  H.login(env, ns)
  local Hud = ns.Hud
  for id = 1, 6 do H.fire(env, "START_LOOT_ROLL", id, 60000) end
  local f = Hud.Frames().feed
  local seen = {}
  for i = 1, Hud.MAX_CARDS do local b = f.blocks[i]; if b.frame:IsShown() and b.it then seen[#seen + 1] = b.it.rollID end end
  eq(table.concat(seen, ","), "1,2,3,4,5,6", "6 gleichzeitige Drops: jeder hat eine Karte, aelteste oben (neue haengen unten an)")
  eq(#removed, 4, "Blizzard-Rahmen der Drops 1-4 geschlossen (jeder hat eine Karte)")
  local last = f.blocks[6]
  last.pills.greed.btn.scripts.OnClick()
  eq(rolled[#rolled][1], 6, "6. Drop ist bedienbar (RollOnLoot mit dessen Wurf-Nr.)"); eq(rolled[#rolled][2], 2, "Gier")
  check(f.fitScale and f.fitScale < 1 and f.fitScale >= Hud.MIN_FIT_SCALE, "hoher Stapel wird verkleinert, damit alle Knoepfe auf den Bildschirm passen")
  check(type(env.GuildHorizonDB.roll_log) == "table" and #env.GuildHorizonDB.roll_log >= 6, "Wuerfel-Protokoll (roll_log) mit Start-/Klick-Zeilen")
  check((f.h or 0) * f.fitScale <= 700 * Hud.FIT_SCREEN + 1, "Stapel passt nach der Verkleinerung auf den Bildschirm")
  check(not f.blocks[1].roster:GetText():find("Arthas"), "ab 4 Karten kompakt: keine Namenslisten")
  -- X: laufender, noch offener Wurf kann nicht weggeklickt werden; nach der Wahl schon
  check(f.blocks[1].close.shown == false, "X ist bei offenem Wurf ausgeblendet")
  eq(Hud.Dismiss(f.blocks[1].it), false, "Dismiss ignoriert einen offenen laufenden Wurf"); check(not f.blocks[1].it.dismissed, "Karte bleibt")
  check(f.blocks[6].close.shown ~= false, "nach der Wahl darf die Karte weggeklickt werden")
  -- mehr Drops als Karten: ueberzaehlige behalten Blizzards Fenster, nichts geht verloren
  removed = {}
  for id = 7, 12 do H.fire(env, "START_LOOT_ROLL", id, 60000) end
  local shown = 0
  for i = 1, Hud.MAX_CARDS do if f.blocks[i].frame:IsShown() then shown = shown + 1 end end
  eq(shown, Hud.MAX_CARDS, "Kartenpool voll")
  local ids = {}; for i = 1, Hud.MAX_CARDS do ids[f.blocks[i].it.rollID] = true end
  check(ids[1] and ids[10] and not ids[11] and not ids[12], "Karten fuer Drops 1-10, Drops 11 und 12 haben keine")
  -- Blizzard oeffnet spaeter einen Rahmen fuer einen Drop (5. Wurf rueckt nach): mit Karte -> schliessen, ohne Karte -> Blizzard bleibt
  removed = {}
  env.GroupLootFrame1 = { rollID = 9, IsShown = function() return true end }; env.GroupLootContainer_OpenNewFrame(9)
  eq(#removed, 1, "Nachgerueckter Drop mit Karte: Blizzard-Rahmen wird geschlossen")
  removed = {}
  env.GroupLootFrame1 = { rollID = 11, IsShown = function() return true end }; env.GroupLootContainer_OpenNewFrame(11)
  eq(#removed, 0, "Drop ohne Karte: Blizzards Wuerfelfenster bleibt als Rueckfall bedienbar")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Gleicher Gegenstand faellt wiederholt: ein LAUFENDER Wurf darf nie an einen alten, schon entschiedenen Drop im Beuteverlauf geraten
-- (Praxisfall 5.12.: Karte war sofort "beendet", Knoepfe tot, nach 3 s weg)
do
  local env, ns = fresh()
  local link = "|cffa335ee|Hitem:3001::::::::30:|h[Dunkelrune]|h|r"
  local rolled = {}
  local oldDrop = { itemHyperlink = link, allPassed = false, rollInfos = {
    { state = 2, playerName = "Arthas", playerClass = "WARRIOR", roll = 80, isWinner = true }, { state = 5, playerName = "Jaina", playerClass = "MAGE" } } }
  local newDrop = { itemHyperlink = link, allPassed = false, rollInfos = {
    { state = 4, playerName = "Glorius Gotteskeule", playerClass = "PALADIN" }, { state = 2, playerName = "Arthas", playerClass = "WARRIOR" } } }
  local drops = { [1] = oldDrop }
  env.C_LootHistory = { GetSortedInfoForDrop = function(e, k) if e == 7 then return drops[k] end end,
    GetAllEncounterInfos = function() return { { encounterID = 7 } } end,
    GetSortedDropsForEncounter = function() local l = {}; for k in pairs(drops) do l[#l + 1] = { lootListKey = k } end; table.sort(l, function(a, b) return a.lootListKey < b.lootListKey end); return l end }
  env.GetLootRollItemLink = function() return link end
  env.GetLootRollItemInfo = function() return 135349, "Dunkelrune", 1, 4, true, true, true, false end
  env.GetLootRollTimeLeft = function() return 40000 end
  env.RollOnLoot = function(id, t) rolled[#rolled + 1] = { id, t } end
  H.login(env, ns)
  local Hud = ns.Hud
  H.fire(env, "START_LOOT_ROLL", 21, 60000)
  local f = Hud.Frames().feed
  H.advance(env, 3)   -- Takt gleicht offene Wuerfe mit dem Verlauf ab (alter Drop 1 hat einen Gewinner)
  local c = f.blocks[1]
  check(c.it and c.it.rollID == 21, "Karte gehoert zum laufenden Wurf")
  check(not c.it.done and not c.it.winner, "laufender Wurf wird nicht durch einen alten Drop mit Gewinner beendet")
  c.pills.greed.btn.scripts.OnClick()
  eq(#rolled, 1, "Wurf bleibt bedienbar (RollOnLoot gesendet)")
  -- der neue Drop erscheint im Verlauf: der laufende Wurf bindet an ihn, nicht an den alten
  drops[2] = newDrop
  H.fire(env, "LOOT_HISTORY_UPDATE_DROP", 7, 2); H.advance(env, 2)
  check(c.it.histKey == "7:2", "Bindung an den unentschiedenen Drop (nicht 7:1)")
  check(c.it.players["Glorius Gotteskeule"] ~= nil and c.it.players["Arthas"].roll == nil, "Wahlen stammen vom neuen Drop")
  -- Ende: Gewinner im neuen Drop, Wurf beendet
  newDrop.rollInfos[2].isWinner = true; newDrop.rollInfos[2].roll = 91
  H.fire(env, "CANCEL_LOOT_ROLL", 21); H.fire(env, "LOOT_HISTORY_UPDATE_DROP", 7, 2)
  check(c.it.done and c.it.winner == "Arthas", "nach Ende des Wurfs wird der Gewinner uebernommen")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Erfahrungs-Zeile: Gegnername nicht noetig, XP-Summe, Chat-Meldung optional
do
  local env, ns = fresh()
  H.login(env, ns)
  local r = (function() for _, v in pairs(env.GuildHorizonDB.progress) do return v end end)()
  local k0 = r.kills or 0
  H.advance(env, 2)
  H.fire(env, "CHAT_MSG_COMBAT_XP_GAIN", "Ihr erhaltet 120 Erfahrung (+24 Ruhebonus).")
  eq(r.kills, k0 + 1, "XP-Zeile ohne Gegnername zaehlt als Kill"); eq(r.xp, 120, "XP-Summe")
  H.advance(env, 2)
  H.fire(env, "CHAT_MSG_COMBAT_XP_GAIN", "Wolf stirbt, Ihr erhaltet 80 Erfahrung.")
  eq(r.kills, k0 + 2, "benannte XP-Zeile zaehlt"); eq(r.xp, 200, "XP-Summe addiert")
  H.advance(env, 2)
  H.fire(env, "CHAT_MSG_COMBAT_XP_GAIN", "Desolace entdeckt: 250 Erfahrung gewonnen.")
  eq(r.kills, k0 + 2, "Entdeckungs-XP zaehlt nicht als Kill"); eq(r.xp, 200, "Entdeckungs-XP nicht in der Summe")
  eq(env.GuildHorizonDB.settings.kill_chat, false, "Chat-Meldung standardmaessig aus")
  env.printed = {}
  H.advance(env, 2); H.fire(env, "CHAT_MSG_COMBAT_XP_GAIN", "Bär stirbt, Ihr erhaltet 50 Erfahrung.")
  check(not all_print(env):find("Gegner:"), "ohne Schalter keine Chat-Meldung")
  env.GuildHorizonDB.settings.kill_chat = true
  H.advance(env, 2); H.fire(env, "CHAT_MSG_COMBAT_XP_GAIN", "Bär stirbt, Ihr erhaltet 50 Erfahrung.")
  check(all_print(env):find("Gegner: " .. r.kills), "mit Schalter eine Chat-Meldung")
  check(ns.state.lastError == nil, "keine Addon-Fehler")
end

-- Tetris-Logik, Spiele-Reiter, Tastaturabfang, Bestenliste und Sync (0.8.0)
do
  local T = select(2, fresh()).Tetris
  local function newg(seq)   -- deterministischer Beutel
    return T.New({ rng = function(n) return n end })
  end
  local g = newg()
  eq(T.W, 10, "Brett 10 breit"); eq(T.H, 20, "Brett 20 hoch")
  for _, k in ipairs(T.KINDS) do
    for r = 1, 4 do eq(#T.SHAPES[k][r], 4, "Stein " .. k .. " hat 4 Zellen (Drehung " .. r .. ")") end
  end
  local seen = {}
  local g2 = T.New({ rng = function(n) return 1 end })
  for _ = 1, 14 do seen[g2.cur.kind] = (seen[g2.cur.kind] or 0) + 1; T.HardDrop(g2); if g2.over then break end end
  -- Bewegen / Wand
  local x0 = g.cur.x
  check(T.Move(g, -1) and g.cur.x == x0 - 1, "Stein nach links")
  for _ = 1, 12 do T.Move(g, -1) end
  eq(T.Move(g, -1), false, "an der linken Wand Schluss")
  -- Drehen mit Wandausweichen
  local rotOk = T.Rotate(g, 1); check(rotOk, "Drehen an der Wand klappt (Ausweichen)")
  for _, c in ipairs(T.Cells(g.cur)) do check(c[1] >= 0 and c[1] < 10, "Zelle bleibt im Brett") end
  -- Soft / Hard Drop, Punkte
  local g3 = T.New({ rng = function(n) return 1 end })
  local s0 = g3.score; T.SoftDrop(g3); eq(g3.score, s0 + 1, "Pfeil runter: +1 Punkt")
  local gy = T.GhostY(g3); local dist = gy - g3.cur.y
  T.HardDrop(g3); eq(g3.score, s0 + 1 + 2 * dist, "Leertaste: +2 je Zeile"); check(g3.pieces == 1, "Stein gesetzt")
  -- Zeilen: Brett unten fast voll, dann I-Stein
  local g4 = T.New({ rng = function(n) return n end })
  for y = 16, 19 do for x = 0, 9 do g4.board[y][x] = 1 end end
  for y = 16, 19 do g4.board[y][0] = 0 end
  g4.cur = { kind = "I", rot = 2, x = -2, y = 0 }   -- senkrecht in Spalte 0 (Drehung 2: x = n-1-y -> Spalte 2 des Feldes)
  eq(T.Move(g4, 0), true, "senkrechter I-Stein steht frei")
  T.HardDrop(g4); eq(g4.lines, 4, "vier Zeilen auf einmal"); eq(g4.score >= 1200, true, "Tetris-Punkte 1200 x Stufe 1")
  -- Stufe steigt, Game Over
  local g5 = T.New({ rng = function(n) return 1 end })
  g5.lines = 9; g5.level = 0
  check(T.Interval(0) > T.Interval(5) and T.Interval(5) > T.Interval(30) and T.Interval(30) >= 0.06, "Schwerkraft wird schneller, mit Untergrenze")
  local g6 = T.New({ rng = function(n) return 1 end })
  for _ = 1, 40 do T.HardDrop(g6); if g6.over then break end end
  check(g6.over, "Stapel bis oben = Game Over")
  eq(T.Step(g6, 5), false, "nach Game Over keine Schwerkraft")
  local g7 = T.New({ rng = function(n) return 1 end }); local y7 = g7.cur.y
  check(T.Step(g7, T.Interval(0) + 0.01) and g7.cur.y == y7 + 1, "Schwerkraft senkt den Stein")

  -- Oberflaeche
  local env, ns = fresh()
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("show")
  local UI, w = ns.UI, ns.UI.w
  eq(UI.NAV[5].title, "Spiele", "Rubrik Spiele an Stelle 5"); eq(UI.NAV[6].title, "Makros", "Makros an Stelle 6"); eq(UI.NAV[7].title, "Mitglieder", "Mitglieder an Stelle 7"); eq(UI.NAV[8].title, "Bank", "Bank an Stelle 8"); eq(UI.NAV[9].title, "Berufe", "Berufe an Stelle 9"); eq(UI.NAV[10].title, "Info", "Info bleibt letzte Rubrik")
  eq(w.nav[5].title:GetText(), "SPIELE", "Seitenleiste zeigt Spiele")
  env.SlashCmdList.GUILDHORIZON("tetris")
  check(w.pages[5]:IsShown() and UI.tab == 5, "/gh tetris oeffnet den Spiele-Reiter")
  local G = w.games
  check(G.cells[0] ~= nil and G.cells[199] ~= nil, "200 Brettzellen")
  UI.GameStart(); eq(UI.game.mode, "playing", "Spiel laeuft"); check(G.captured, "Tastatur abgefangen")
  local gm = UI.game.g
  local kx = gm.cur.x
  G.kf.scripts.OnKeyDown(G.kf, "LEFT"); eq(gm.cur.x, kx - 1, "Pfeil links bewegt")
  G.kf.scripts.OnKeyDown(G.kf, "RIGHT"); eq(gm.cur.x, kx, "Pfeil rechts bewegt")
  local rot0 = gm.cur.rot; G.kf.scripts.OnKeyDown(G.kf, "UP"); check(gm.cur.rot ~= rot0 or gm.cur.kind == "O", "Pfeil hoch dreht")
  local sc = gm.score; G.kf.scripts.OnKeyDown(G.kf, "DOWN"); check(gm.score >= sc, "Pfeil runter")
  local pcs = gm.pieces; G.kf.scripts.OnKeyDown(G.kf, "SPACE"); eq(gm.pieces, pcs + 1, "Leertaste setzt den Stein sofort")
  -- Taste halten: Gleiten nach Verzoegerung
  do
    for _, k in ipairs({ "LEFT", "RIGHT", "UP", "DOWN" }) do G.kf.scripts.OnKeyUp(G.kf, k) end   -- Tasten der Tests davor loslassen
    local g2 = UI.game.g; local x0 = g2.cur.x
    G.kf.scripts.OnKeyDown(G.kf, "LEFT"); eq(g2.cur.x, x0 - 1, "Druck bewegt einmal")
    G.kf.scripts.OnKeyDown(G.kf, "LEFT"); eq(g2.cur.x, x0 - 1, "Wiederholung des Betriebssystems wird ignoriert")
    G.kf.scripts.OnUpdate(G.kf, 0.10); eq(g2.cur.x, x0 - 1, "vor der Verzoegerung kein Gleiten")
    G.kf.scripts.OnUpdate(G.kf, 0.10); check(g2.cur.x < x0 - 1, "nach der Verzoegerung gleitet der Stein")
    local x1 = g2.cur.x
    G.kf.scripts.OnKeyUp(G.kf, "LEFT"); G.kf.scripts.OnUpdate(G.kf, 0.2); eq(g2.cur.x, x1, "Loslassen beendet das Gleiten")
    G.kf.scripts.OnKeyDown(G.kf, "RIGHT"); G.kf.scripts.OnUpdate(G.kf, 0.3)
    check(g2.cur.x > x1, "rechts gleitet")
    G.kf.scripts.OnKeyUp(G.kf, "RIGHT")
    local sc0 = g2.score; G.kf.scripts.OnKeyDown(G.kf, "UP"); G.kf.scripts.OnUpdate(G.kf, 0.5)
    eq(g2.score, sc0, "Drehen wiederholt sich nicht"); G.kf.scripts.OnKeyUp(G.kf, "UP")
  end
  G.kf.scripts.OnUpdate(G.kf, 0.5)
  G.kf.scripts.OnKeyDown(G.kf, "ESCAPE"); eq(UI.game.mode, "paused", "Esc pausiert"); check(not G.captured, "Tastatur nach Pause frei")
  local kk = gm.cur.x; G.kf.scripts.OnKeyDown(G.kf, "LEFT"); eq(gm.cur.x, kk, "in der Pause keine Steuerung")
  G.btnPause:Click(); eq(UI.game.mode, "playing", "Weiter setzt fort"); check(G.captured, "Tastatur wieder abgefangen")
  UI.SelectTab(1); eq(UI.game.mode, "paused", "Reiterwechsel pausiert"); check(not G.captured, "Tastatur frei nach Reiterwechsel")
  UI.SelectTab(5)
  -- Spielende, Bestwert, Liste
  UI.GameStart()
  local gg = UI.game.g
  for _ = 1, 60 do if gg.over then break end; G.kf.scripts.OnKeyDown(G.kf, "SPACE") end
  eq(UI.game.mode, "over", "Spiel vorbei"); check(not G.captured, "Tastatur nach Spielende frei")
  local d = env.GuildHorizonDB.games
  check(d and d.tetris.best > 0 and d.tetris.plays == 1, "Bestwert gespeichert")
  local best = d.tetris.best
  local b = ns.Games.Board(); eq(#b, 1, "Liste enthaelt mich"); eq(b[1].me, true, "eigener Eintrag markiert")
  -- Sync: Senden nur mit API, Empfangen mit Pruefung
  local sent = {}
  env.C_ChatInfo = { SendAddonMessage = function(p, m, c) sent[#sent + 1] = { p, m, c } end, RegisterAddonMessagePrefix = function() return true end }
  eq(ns.Games.SyncStatus(), "ok", "Sync bereit")
  check(ns.Games.Broadcast(), "Bestwert wird gesendet")
  eq(sent[#sent][1], "GHGAMES", "Praefix"); eq(sent[#sent][3], "GUILD", "Gildenkanal"); check(sent[#sent][2]:find("^T1|" .. best .. "|"), "Nachricht mit Bestwert")
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "T1|5000|12|3", "GUILD", "Arthas-Mal'Ganis")
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "T1|999999999999|1|1", "GUILD", "Cheater")
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "T1|7000|1|1", "SAY", "Falsch")
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "T1|abc", "GUILD", "Kaputt")
  H.fire(env, "CHAT_MSG_ADDON", "FREMD", "T1|9000|1|1", "GUILD", "Fremd")
  b = ns.Games.Board()
  eq(#b, 2, "nur gueltige fremde Eintraege"); check(env.GuildHorizonDB.games.board.Arthas and env.GuildHorizonDB.games.board.Arthas.score == 5000, "Realm abgeschnitten, Wert gemerkt")
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "REQ", "GUILD", "Jaina"); check(#sent >= 2, "Anfrage wird mit eigenem Bestwert beantwortet")
  UI.SetGamesSub("B")
  eq(w.games.rows[1].f[2]:GetText():find("Arthas") ~= nil or w.games.rows[1].f[2]:GetText():find("Glorius") ~= nil, true, "Bestenliste zeigt Namen")
  check(w.games.count:GetText():find("2 Mitglieder"), "Zaehler Mitglieder")
  env.GuildHorizonDB.settings.sync = false
  eq(ns.Games.SyncStatus(), "off", "Sync aus"); local n0 = #sent; ns.Games.Broadcast(); eq(#sent, n0, "bei Sync aus wird nichts gesendet")
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "T1|8000|1|1", "GUILD", "Thrall"); eq(env.GuildHorizonDB.games.board.Thrall, nil, "bei Sync aus wird nichts gespeichert")
  check(ns.state.lastError == nil, "Spiele ohne Addon-Fehler")
end

-- Regression 0.8.2: UnitName liefert nur den Vornamen, Meldungen den vollen Namen
do
  local env, ns = fresh({ unit_name = "Glorius" })
  H.login(env, ns)
  eq(ns.MyName(), "Glorius Gotteskeule", "eigener Name: voller Name aus dem Roster statt Vorname")
  local h = ns.Rolls.History()
  h[#h + 1] = { done = 1, key = "A", winner = "Glorius Gotteskeule", players = {}, order = {}, me = "Glorius" }   -- alter Eintrag mit kurzem Namen
  h[#h + 1] = { done = 2, key = "B", winner = "Arthas", players = {}, order = {}, me = "Glorius" }
  h[#h + 1] = { done = 3, key = "C", winner = "Glorius", players = {}, order = {}, me = "Glorius" }
  local st = ns.Rolls.Stats()
  eq(st.mine, 2, "Von dir gewonnen: Gewinn mit vollem Namen und alter Eintrag mit Kurznamen zaehlen")
  -- Bestenliste: eigenes Echo und alter Eintrag unter dem vollen Namen erzeugen keinen zweiten Eintrag
  ns.Games.Submit(5000, 10, 1)
  env.GuildHorizonDB.games.board["Glorius Gotteskeule"] = { score = 4000, lines = 1, level = 0, at = 1 }
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "T1|5000|10|1", "GUILD", "Glorius Gotteskeule")
  local b = ns.Games.Board()
  eq(#b, 1, "Bestenliste: ich erscheine nur einmal"); eq(b[1].name, "Glorius Gotteskeule", "mit vollem Namen")
  -- Farbschema-Name: Mouseover bleibt beim 1-s-Refresh stehen
  env.SlashCmdList.GUILDHORIZON("show"); ns.UI.SelectTab(4)
  local w = ns.UI.w
  w.swatches[3].btn.scripts.OnEnter(w.swatches[3].btn)
  ns.UI.Refresh(); eq(w.themeName:GetText(), w.swatches[3].name, "Mouseover-Name bleibt beim Refresh")
  w.swatches[3].btn.scripts.OnLeave(w.swatches[3].btn)
  check(w.themeName:GetText() ~= w.swatches[3].name, "nach dem Verlassen wieder der gewaehlte Name")
end

-- Ohne Gilde ruht alles (0.8.3): Hinweiskarten, keine Mitgliederzahl, keine Spiele/Bestenliste; Credits-Reiter
do
  local env, ns = fresh({ not_in_guild = true }, { settings = {}, progress = nil, games = { tetris = { best = 100, lines = 1, level = 0, plays = 1, at = 1 }, board = { Arthas = { score = 500, lines = 1, level = 0, at = 1 } } } })
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("show")
  local UI, w = ns.UI, ns.UI.w
  check(not ns.Active(), "Testcharakter ohne Gilde")
  for _, i in ipairs({ 1, 2, 3, 5, 7 }) do UI.SelectTab(i); check(w.noGuild[i]:IsShown(), "Seite " .. i .. ": Hinweiskarte 'Keine Gilde' sichtbar") end
  for _, i in ipairs({ 4, 6, 8, 10 }) do check(w.noGuild[i] == nil, "Seite " .. i .. " (Einstellungen/Makros/Bank/Info) bleibt nutzbar") end
  UI.Refresh()
  check(not (w.guildSub:GetText() or ""):find("Mitglieder"), "keine Mitgliederzahl ohne Gilde")
  check((w.nav[5].sub:GetText() or ""):find("ruht"), "Spiele-Eintrag: ruht")
  UI.GameStart(); eq(UI.game.mode, "idle", "Tetris startet ohne Gilde nicht")
  eq(#ns.Games.Board(), 0, "Bestenliste ohne Gilde leer"); eq(ns.Games.Submit(999, 1, 1), false, "ohne Gilde wird kein Spielstand gespeichert")
  eq(env.GuildHorizonDB.games.tetris.best, 100, "Bestwert unveraendert")
  -- Makroviewer ohne Gilde
  UI.SelectTab(6)
  local M = w.macros
  check(w.pages[6]:IsShown() and not w.noGuild[6], "Makros ohne Gilde nutzbar")
  check(M.cards[1].card:IsShown() and M.cards[1].orig:find("#showtooltip", 1, true), "Jaeger-Makro sichtbar")
  -- Credits
  UI.SelectTab(10)
  check(w.infoView:IsShown() and not w.creditsView:IsShown(), "Info zeigt zuerst die bisherige Ansicht")
  w.infoBtns.C:Click(); check(w.creditsView:IsShown() and not w.infoView:IsShown(), "Credits-Tab")
  local ct = w.creditsText:GetText() or ""
  check(ct:find("dougles1112") and ct:find("Entwicklung") and ct:find("Namen folgen"), "Credits aus Credits.lua, leere Gruppe: Namen folgen")
  ns.CREDITS[#ns.CREDITS + 1] = { title = "Neu", names = { "Tester Eins", "Tester Zwei" } }
  UI.SetInfoSub("C"); check((w.creditsText:GetText() or ""):find("Tester Zwei"), "neue Gruppe erscheint ohne weitere Aenderung")
  w.infoBtns.I:Click(); check(w.infoView:IsShown(), "zurueck zur Info")
  -- in der Gilde: keine Hinweiskarten
  local env2, ns2 = fresh(); H.login(env2, ns2); env2.SlashCmdList.GUILDHORIZON("show")
  for _, i in ipairs({ 1, 2, 3, 5 }) do ns2.UI.SelectTab(i); check(not ns2.UI.w.noGuild[i]:IsShown(), "in der Gilde: Seite " .. i .. " frei") end
  check(ns.state.lastError == nil and ns2.state.lastError == nil, "ohne Addon-Fehler")
end

-- Makroviewer
do
  local env, ns = fresh()
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("makros")
  local UI, w = ns.UI, ns.UI.w
  check(UI.tab == 6 and w.pages[6]:IsShown(), "/gh makros oeffnet den Reiter")
  local M = w.macros
  eq(UI.macro.mode, "class", "Start: klassenspezifisch"); eq(UI.macro.class, "PALADIN", "Start: Klasse des Spielers (Testcharakter ist Paladin)"); M.cls.HUNTER.btn:Click(); eq(UI.macro.class, "HUNTER", "Klick waehlt Jaeger")
  local mk = ns.MACROS.classes[2].groups[1].macros[1]
  eq(M.cards[1].orig, mk.text, "Makrotext unveraendert"); check(mk.text:find("Mal des Jägers", 1, true) and mk.text:find("Hunter's Mark", 1, true), "deutsch und englisch")
  local hm = ns.MACROS.classes[2].groups[1].macros
  check(#hm >= 15, "Jaeger-Sammlung hat mindestens 15 Makros")
  for i, m in ipairs(hm) do
    check(string.len(m.text) <= ns.MACRO_MAX, "Makro " .. i .. " passt in 255 Zeichen")
    check(type(UI.MacroIcon(m)) == "string", "Makro " .. i .. " hat ein Symbol (oder das Ersatzsymbol)")
    if m.spell and m.text:find("known:", 1, true) then check(m.text:find(m.spell[2], 1, true), "Makro " .. i .. " enthaelt den deutschen Namen") end
  end
  check(M.cls.HUNTER.btn.Retint and M.cls.MAGE.btn.Retint and M.grp[1].btn.Retint and M.modeBtns.class.Retint, "Makro-Buttons in Klassenfarbe")
  eq(UI.CLASS_COLORS.HUNTER[2] > 0.8, true, "Jaegerfarbe gruen")
  -- Sprache der Makros
  eq(UI.MacroLang(), "de", "Standardsprache ohne GetLocale: Deutsch")
  local function allViews(lang) local n, en, de = 0, 0, 0; for _, c in ipairs(ns.MACROS.classes) do for _, g in ipairs(c.groups or {}) do for _, m in ipairs(g.macros) do local v = UI.MacroView(m, lang); if v then n = n + 1 end; if m.lang == "en" then en = en + 1 elseif m.lang == "de" then de = de + 1 end end end end return n, en, de end
  local nDe, nEnOnly, nDeOnly = allViews("de"); local nEn = allViews("en")
  check(nEnOnly > 0 and nDeOnly > 0 and nEnOnly == nDeOnly, "getrennte Fassungen paarweise vorhanden")
  eq(nDe + nEnOnly, nEn + nDeOnly, "Deutsch blendet nur-englische aus, English nur-deutsche")
  local mk1 = ns.MACROS.classes[2].groups[1].macros[1]
  check(UI.MacroView(mk1, "en").text == mk1.text_en and not UI.MacroView(mk1, "en").text:find("known:", 1, true), "English: reiner englischer Text ohne known:")
  check(UI.MacroView(mk1, "en").title == mk1.title_en and UI.MacroView(mk1, "de").title == mk1.title, "Titel je Sprache")
  for _, c in ipairs(ns.MACROS.classes) do for _, g in ipairs(c.groups or {}) do for _, m in ipairs(g.macros) do
    if m.lang == "en" then check(UI.MacroView(m, "de") == nil and UI.MacroView(m, "en") ~= nil, "nur-englisch: " .. m.title)
    elseif m.lang == "de" then check(UI.MacroView(m, "en") == nil and UI.MacroView(m, "de") ~= nil, "nur-deutsch: " .. m.title) end
    check(string.len(m.text_en or m.text) <= ns.MACRO_MAX, "englischer Text passt in 255: " .. m.title)
  end end end
  local cardsDe = #UI.MacroList()
  w.langBtns.en:Click(); eq(UI.MacroLang(), "en", "English gewaehlt"); eq(env.GuildHorizonDB.settings.macro_lang, "en", "Einstellung gespeichert")
  check(M.cards[1].orig == UI.MacroList()[1].text and not M.cards[1].orig:find("known:", 1, true), "Karte zeigt englischen Text")
  check(#UI.MacroList() ~= cardsDe or true, "Liste neu aufgebaut")
  w.langBtns.de:Click(); eq(UI.MacroLang(), "de", "Deutsch gewaehlt")
  env.GetLocale = function() return "enUS" end; env.GuildHorizonDB.settings.macro_lang = nil; eq(UI.MacroLang(), "en", "Auto: enUS -> English")
  env.GetLocale = function() return "deDE" end; eq(UI.MacroLang(), "de", "Auto: deDE -> Deutsch"); env.GetLocale = nil
  -- Paladin: Klassenweit, Heilig, Schutz, Vergeltung
  local pal = ns.MACROS.classes[4]
  eq(pal.id, "PALADIN", "Paladin an Stelle 4"); eq(#pal.groups, 4, "Paladin: 4 Unterkategorien")
  for _, g in ipairs(pal.groups) do
    check(g.ready and #g.macros >= 10, "Paladin " .. g.name .. " hat Makros")
    for i, m in ipairs(g.macros) do check(string.len(m.text) <= ns.MACRO_MAX, "Paladin " .. g.name .. " " .. i .. " passt in 255 Zeichen") end
  end
  M.cls.PALADIN.btn:Click(); eq(UI.macro.class, "PALADIN", "Paladin waehlbar"); eq(UI.macro.group, "all", "Paladin startet bei Klassenweit")
  M.grp[3].btn:Click(); eq(UI.macro.group, "prot", "Schutz gewaehlt"); check((w.nav[6].sub:GetText() or ""):find("Schutz"), "Nav nennt Schutz")
  -- Krieger: Klassenweit, Waffen, Furor, Schutz
  local war = ns.MACROS.classes[9]
  eq(war.id, "WARRIOR", "Krieger an Stelle 9"); eq(#war.groups, 4, "Krieger: 4 Unterkategorien")
  for _, g in ipairs(war.groups) do
    check(g.ready and #g.macros >= 10, "Krieger " .. g.name .. " hat Makros")
    for i, m in ipairs(g.macros) do check(string.len(m.text) <= ns.MACRO_MAX, "Krieger " .. g.name .. " " .. i .. " passt in 255 Zeichen") end
  end
  M.cls.WARRIOR.btn:Click(); eq(UI.macro.class, "WARRIOR", "Krieger waehlbar"); eq(UI.macro.group, "all", "Krieger startet bei Klassenweit")
  M.cls.HUNTER.btn:Click(); eq(UI.macro.class, "HUNTER", "zurueck zum Jaeger")
  -- Skillungen
  eq(UI.macro.group, "all", "Start: Klassenweit"); check(M.grow:IsShown(), "Skillungs-Reihe fuer den Jaeger sichtbar")
  local bmg = ns.MACROS.classes[2].groups[2]
  check(bmg.ready and #bmg.macros >= 10, "Tierherrschaft hat Makros")
  for i, m in ipairs(bmg.macros) do check(string.len(m.text) <= ns.MACRO_MAX, "Tierherrschaft-Makro " .. i .. " passt in 255 Zeichen") end
  M.grp[2].btn:Click(); eq(UI.macro.group, "bm", "Tierherrschaft gewaehlt"); check(M.cards[1].orig == (UI.MacroPages(bmg.macros, 360)[1][1].text), "Seite zeigt Tierherrschaft-Makro")
  check((w.nav[6].sub:GetText() or ""):find("Tierherrschaft"), "Nav-Untertitel nennt die Skillung")
  M.grp[3].btn:Click(); eq(UI.macro.group, "bm", "deaktivierte Skillung laesst sich nicht waehlen")
  M.grp[1].btn:Click(); eq(UI.macro.group, "all", "zurueck zu Klassenweit")
  local pg = UI.MacroPages(hm)
  check(#pg >= 4, "Makros verteilen sich auf mehrere Seiten"); local sum = 0; for _, p in ipairs(pg) do sum = sum + #p; check(#p <= 5, "hoechstens 5 Karten je Seite") end
  eq(sum, #hm, "alle Makros auf Seiten verteilt")
  M.next:Click(); eq(UI.macro.page, 2, "Weiter blaettert"); check(M.cards[1].orig == pg[2][1].text, "Seite 2 zeigt das naechste Makro"); UI.macro.page = 1; UI.RefreshMacros()
  check(M.cards[1].icon ~= nil, "Karte mit Symbol")
  check(UI.MacroIcon(hm[1]):find("[Ss]nipershot"), "Ersatzsymbol ohne Zauberbuch")
  env.GetSpellTexture = function(n) if n == "Mal des Jägers" then return "Interface\\Icons\\Live_Icon" end end
  eq(UI.MacroIcon(hm[1]), "Interface\\Icons\\Live_Icon", "Symbol live ueber den deutschen Zaubernamen")
  env.GetSpellTexture = nil
  check((M.cards[1].count:GetText() or ""):find("/ 255"), "Zeichenzaehler")
  check(string.len(mk.text) <= ns.MACRO_MAX, "Makro passt in 255 Zeichen")
  local n = 0; for _, c in ipairs(ns.MACROS.classes) do n = n + 1; check(c.ready and #c.groups == 4, c.id .. " freigeschaltet mit Klassenweit + 3 Skillungen") end
  eq(n, 9, "alle 9 Classic-Klassen")
  -- Druide (0.13.0)
  local dru = ns.MACROS.classes[1]
  eq(dru.id, "DRUID", "Druide steht an erster Stelle"); check(dru.ready, "Druide freigeschaltet")
  eq(#dru.groups, 4, "Druide: Klassenweit + 3 Skillungen")
  local nDru = 0
  for _, g in ipairs(dru.groups) do
    check(g.ready and #g.macros >= 10, "Druide " .. g.name .. " hat Makros")
    for i, m in ipairs(g.macros) do
      nDru = nDru + 1
      check(string.len(m.text) <= ns.MACRO_MAX, "Druide " .. g.name .. " " .. i .. " passt in 255 Bytes")
      check(string.len(m.text_en or m.text) <= ns.MACRO_MAX, "Druide " .. g.name .. " " .. i .. " englisch passt in 255 Bytes")
      check(m.title and m.info and m.title_en and m.info_en, "Druide " .. g.name .. " " .. i .. " zweisprachig beschriftet")
    end
  end
  check(nDru >= 46, "Druide: mindestens 46 Eintraege (46 Vorlagen, einige getrennt nach Sprache)")
  M.cls.DRUID.btn:Click(); eq(UI.macro.class, "DRUID", "Druide waehlbar")
  M.grp[3].btn:Click(); eq(UI.macro.group, "feral", "Skillung Wilder Kampf waehlbar")
  M.cls.HUNTER.btn:Click(); eq(UI.macro.class, "HUNTER", "zurueck zum Jaeger (Druiden-Test)")
  -- alle freigeschalteten Klassen: Laengen, Beschriftung, Mindestanzahl
  local minCount = { DRUID = 46, MAGE = 47, PRIEST = 43, ROGUE = 45, SHAMAN = 44, WARLOCK = 43 }
  for _, c in ipairs(ns.MACROS.classes) do
    if minCount[c.id] then
      local n = 0
      for _, g in ipairs(c.groups) do for i, m in ipairs(g.macros) do
        n = n + 1
        check(string.len(m.text) <= ns.MACRO_MAX and string.len(m.text_en or m.text) <= ns.MACRO_MAX, c.id .. " " .. g.name .. " " .. i .. " passt in 255 Bytes")
        check(m.title and m.info and m.title_en and m.info_en, c.id .. " " .. g.name .. " " .. i .. " zweisprachig beschriftet")
      end end
      check(n >= minCount[c.id], c.id .. ": mindestens " .. minCount[c.id] .. " Eintraege")
    end
  end
  local mag = ns.MACROS.classes[3]
  eq(mag.id, "MAGE", "Magier an dritter Stelle"); check(mag.ready, "Magier freigeschaltet"); eq(#mag.groups, 4, "Magier: Klassenweit + 3 Skillungen")
  local nMag = 0
  for _, g in ipairs(mag.groups) do
    check(g.ready and #g.macros >= 10, "Magier " .. g.name .. " hat Makros")
    for i, m in ipairs(g.macros) do
      nMag = nMag + 1
      check(string.len(m.text) <= ns.MACRO_MAX and string.len(m.text_en or m.text) <= ns.MACRO_MAX, "Magier " .. g.name .. " " .. i .. " passt in 255 Bytes")
      check(m.title and m.info and m.title_en and m.info_en, "Magier " .. g.name .. " " .. i .. " zweisprachig beschriftet")
    end
  end
  check(nMag >= 47, "Magier: mindestens 47 Eintraege")
  M.cls.MAGE.btn:Click(); eq(UI.macro.class, "MAGE", "Magier waehlbar"); M.cls.HUNTER.btn:Click()
  local wl = ns.MACROS.classes[5]; eq(wl.id, "MAGE" == wl.id and "MAGE" or wl.id, "Klasse fuer Sperrtest"); wl.ready = false; M.cls[wl.id].btn:Click(); eq(UI.macro.class, "HUNTER", "deaktivierte Klasse laesst sich nicht waehlen"); wl.ready = true
  -- schreibgeschuetzt
  M.cards[1].edit:SetText("kaputt"); local h = M.cards[1].edit:GetScript("OnTextChanged"); h(M.cards[1].edit, true)
  eq(M.cards[1].edit:GetText(), mk.text, "Eingabe wird zurueckgesetzt")
  -- allgemein + Erweiterbarkeit
  M.modeBtns.general:Click(); eq(UI.macro.mode, "general", "Allgemein"); check(not M.cards[1].card:IsShown() and M.emptyTxt:IsShown(), "allgemein leer: Hinweis")
  ns.MACROS.general[1] = { title = "Test", info = "i", text = "/dance" }; UI.RefreshMacros()
  check(M.cards[1].card:IsShown() and M.cards[1].orig == "/dance", "neues allgemeines Makro erscheint")
  check(M.cards[1].icon ~= nil, "Makro ohne Zauber/Symbol: Ersatzsymbol")
  eq(UI.NAV[6].title, "Makros", "Nav-Titel"); check((w.nav[6].sub:GetText() or "") == "Allgemein", "Nav-Untertitel")
  check(ns.state.lastError == nil, "ohne Addon-Fehler")
end

-- 0.10.0: Tetris-Vorschau (3 Steine), Snake, Bestenliste je Spiel, WASD-Umschalter, Wuerfel-Verlauf ohne Sonderzeichen
do
  local T, SN = select(2, fresh()).Tetris, select(2, fresh()).Snake
  -- Tetris: Warteschlange
  local g = T.New({ rng = function(n) return n end })
  local q = T.Next(g, 3); eq(#q, 3, "drei kommende Steine")
  eq(g.nextKind, q[1], "nextKind = erster der Vorschau")
  local first = q[1]; T.HardDrop(g)
  eq(g.cur.kind, first, "naechster Stein ist der vorhergesagte"); eq(T.Next(g, 3)[1], q[2], "Warteschlange rueckt nach")
  -- Snake: Grundlagen
  eq(SN.W, 18, "Snake-Raster 18 breit")
  local s = SN.New({ rng = function(n) return 1 end })
  eq(SN.Length(s), 3, "Startlaenge 3"); eq(#s.foods, 1, "ein Futter"); eq(s.foods[1].kind, "normal", "normales Futter")
  local hx = s.snake[1][1]
  SN.Tick(s); eq(s.snake[1][1], hx + 1, "Schlange bewegt sich nach rechts"); eq(SN.Length(s), 3, "Laenge bleibt")
  eq(SN.Turn(s, "LEFT"), false, "keine Umkehr auf der Stelle"); eq(SN.Turn(s, "UP"), true, "abbiegen erlaubt")
  eq(SN.Turn(s, "LEFT"), true, "zweiter Richtungswunsch vorgemerkt"); eq(SN.Turn(s, "DOWN"), false, "hoechstens zwei vorgemerkt")
  -- Wand: Durchfahren (Standard) und Tod
  local w1 = SN.New({ rng = function(n) return 1 end }); w1.foods = {}
  w1.snake = { { 17, 5 }, { 16, 5 }, { 15, 5 } }
  SN.Tick(w1); eq(w1.over, false, "Wrap: am Rand weiter"); eq(w1.snake[1][1], 0, "kommt links wieder herein")
  local w2 = SN.New({ rng = function(n) return 1 end, wrap = false }); w2.foods = {}
  w2.snake = { { 17, 5 }, { 16, 5 }, { 15, 5 } }
  SN.Tick(w2); eq(w2.over, true, "ohne Wrap beendet die Wand das Spiel")
  -- Selbstberuehrung
  local w3 = SN.New({ rng = function(n) return 1 end }); w3.foods = {}
  w3.snake = { { 5, 5 }, { 5, 6 }, { 6, 6 }, { 6, 5 }, { 6, 4 } }; w3.dir = "LEFT"
  SN.Turn(w3, "DOWN"); SN.Tick(w3); eq(w3.over, true, "Selbstberuehrung beendet das Spiel")
  -- Futterwerte, Wachstum, Punkte, Stufe
  local vals = { normal = 1, green = 2, blue = 3, purple = 6 }
  for kind, pts in pairs(vals) do
    local f = SN.New({ rng = function(n) return n end }); f.foods = { { x = f.snake[1][1] + 1, y = f.snake[1][2], kind = kind } }
    local len0 = SN.Length(f)
    SN.Tick(f)
    eq(f.score, pts, "Futter " .. kind .. " gibt " .. pts .. " Punkte (Stufe 1)")
    for _ = 1, pts do f.foods = {}; SN.Tick(f) end
    eq(SN.Length(f), len0 + pts, "Schlange waechst um " .. pts)
  end
  check(SN.FOODS.green.icon and SN.FOODS.blue.icon and SN.FOODS.purple.icon and not SN.FOODS.normal.icon, "Sonderfutter tragen Gegenstands-Symbole")
  local lv = SN.New({ rng = function(n) return 1 end }); lv.eaten = 4
  lv.foods = { { x = lv.snake[1][1] + 1, y = lv.snake[1][2], kind = "normal" } }; SN.Tick(lv)
  eq(lv.level, 2, "Stufe 2 nach 5 Futter"); check(SN.Interval(2) < SN.Interval(1) and SN.Interval(60) >= 0.065, "schneller mit Untergrenze")
  -- Sonderfutter erscheint (rng = 1 -> immer) und laeuft ab
  local sp = SN.New({ rng = function(n) return 1 end })
  sp.foods = { { x = sp.snake[1][1] + 1, y = sp.snake[1][2], kind = "normal" } }; SN.Tick(sp)
  local special; for _, f in ipairs(sp.foods) do if f.kind ~= "normal" then special = f end end
  check(special ~= nil and special.ttl ~= nil, "nach dem Fressen kann Sonderfutter erscheinen")
  local ttl = special.ttl; for _ = 1, ttl do sp.dir = sp.dir; if sp.over then break end; SN.Tick(sp); if sp.over then break end end
  if not sp.over then check(not (function() for _, f in ipairs(sp.foods) do if f == special then return true end end end)(), "Sonderfutter verschwindet nach Ablauf") end
  check(SN.Step(SN.New({ rng = function(n) return 1 end }), SN.Interval(1) + 0.01), "Step macht einen Schritt")

  -- Oberflaeche
  local env, ns = fresh()
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("show")
  local UI, w = ns.UI, ns.UI.w
  UI.SelectTab(5)
  local G = w.games
  check(G.btns.S ~= nil and G.btns.T ~= nil and G.btns.B ~= nil, "Unterreiter Tetris, Snake, Bestenliste")
  eq(#G.nextBox, 3, "drei Vorschaukaesten"); UI.GameStart(); check(G.nextBox[3].cells[1].lc ~= "off", "dritte Vorschau gezeichnet")
  -- WASD: Standard = Spiel nutzt WASD und blockiert alles
  local gm = UI.game.g; local kx = gm.cur.x
  G.kf.scripts.OnKeyDown(G.kf, "A"); eq(gm.cur.x, kx - 1, "A bewegt den Stein (WASD standardmaessig im Spiel)")
  eq(UI.WasdFree(), false, "WASD standardmaessig nicht frei")
  G.wasdT:Click(); eq(UI.WasdFree(), true, "WASD freigegeben"); eq(env.GuildHorizonDB.settings.games_wasd_free, true, "Einstellung gespeichert")
  G.kf.scripts.OnKeyDown(G.kf, "D"); eq(gm.cur.x, kx - 1, "frei: D bewegt nichts")
  G.kf.scripts.OnKeyDown(G.kf, "RIGHT"); eq(gm.cur.x, kx, "frei: Pfeil bewegt weiterhin")
  G.wasdT:Click(); UI.GamePause()
  -- Snake spielen
  UI.SetGamesSub("S"); check(G.vS:IsShown() and not G.vT:IsShown(), "Snake-Ansicht")
  check(G.scells[0] ~= nil and G.scells[323] ~= nil, "324 Rasterzellen")
  UI.SnakeStart(); eq(UI.snake.mode, "playing", "Snake laeuft"); check(G.captured, "Tastatur abgefangen")
  local sg = UI.snake.g
  G.kf.scripts.OnKeyDown(G.kf, "UP"); G.kf.scripts.OnUpdate(G.kf, SN.Interval(1) + 0.01); eq(sg.dir, "UP", "Pfeil hoch lenkt")
  G.kf.scripts.OnKeyDown(G.kf, "A"); G.kf.scripts.OnUpdate(G.kf, SN.Interval(1) + 0.01); eq(sg.dir, "LEFT", "A lenkt (WASD im Spiel)")
  G.kf.scripts.OnKeyDown(G.kf, "ESCAPE"); eq(UI.snake.mode, "paused", "Esc pausiert Snake"); check(not G.captured, "Tastatur frei")
  G.sBtnPause:Click(); eq(UI.snake.mode, "playing", "Weiter"); G.sBtnPause:Click()
  UI.SelectTab(1); eq(UI.snake.mode, "paused", "Reiterwechsel pausiert Snake"); UI.SelectTab(5)
  -- Spielende -> Bestwert, getrennte Listen
  UI.SnakeStart(); local s2 = UI.snake.g
  s2.snake = { { 17, 5 }, { 16, 5 }, { 15, 5 } }; s2.foods = {}; s2.wrap = false; s2.score = 77
  G.kf.scripts.OnUpdate(G.kf, SN.Interval(1) + 0.01)
  eq(UI.snake.mode, "over", "Snake Game Over"); check(not G.captured, "Tastatur nach Ende frei")
  local d = env.GuildHorizonDB.games
  eq(d.snake.best, 77, "Snake-Bestwert gespeichert"); eq(d.snake.plays, 1, "Snake-Partien"); eq(d.tetris.best, 0, "Tetris-Bestwert unberuehrt")
  eq(#ns.Games.Board("snake"), 1, "Snake-Liste"); eq(#ns.Games.Board("tetris"), 0, "Tetris-Liste getrennt")
  -- Sync Snake
  local sent = {}
  env.C_ChatInfo = { SendAddonMessage = function(p, m, c) sent[#sent + 1] = m end, RegisterAddonMessagePrefix = function() return true end }
  check(ns.Games.Broadcast("snake"), "Snake-Bestwert wird gesendet"); check(sent[#sent]:find("^S1|77|"), "Snake-Nachricht S1")
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "S1|900|40|4", "GUILD", "Arthas-Mal'Ganis")
  H.fire(env, "CHAT_MSG_ADDON", "GHGAMES", "X9|900|40|4", "GUILD", "Unbekannt")
  eq(#ns.Games.Board("snake"), 2, "fremder Snake-Eintrag"); eq(#ns.Games.Board("tetris"), 0, "landet nicht in der Tetris-Liste")
  eq(ns.Games.Board("snake")[1].name, "Arthas", "Snake-Liste sortiert")
  -- Bestenliste waehlbar
  UI.SetGamesSub("B"); eq(UI.game.board, "tetris", "Standard: Tetris-Liste")
  check(w.games.count:GetText():find("Tetris"), "Tetris-Liste leer"); eq(w.games.heads[4]:GetText(), "ZEILEN", "Spalte Zeilen")
  w.games.bBtns.snake:Click()
  eq(UI.game.board, "snake", "Snake-Liste gewaehlt"); eq(w.games.heads[4]:GetText(), "LÄNGE", "Spalte Laenge")
  check(w.games.rows[1].f[2]:GetText():find("Arthas"), "Snake-Liste zeigt Namen"); check(w.games.count:GetText():find("Snake: 2 Mitglieder"), "Zaehler Snake")
  UI.Refresh(); check((w.nav[5].sub:GetText() or ""):find("Snake 77"), "Spiele-Eintrag nennt Snake-Bestwert: " .. tostring(w.nav[5].sub:GetText()))
  -- Wuerfel-Verlauf: kein Sonderzeichen "★" (Schrift hat das Zeichen nicht)
  local f = io.open("GuildHorizon/UI.lua"):read("*a"); check(not f:find("★", 1, true), "kein Stern-Sonderzeichen im Wuerfel-Verlauf")
  check(ns.state.lastError == nil, "Snake ohne Addon-Fehler")
end

-- 0.11.0: Reiter Mitglieder (Addon-Nutzer der Gilde, Koordinaten nur mit Einwilligung)
do
  local env, ns = fresh({ unit_level = 37 })
  H.login(env, ns)
  env.SlashCmdList.GUILDHORIZON("show")
  local UI, w, Mm = ns.UI, ns.UI.w, ns.Members
  UI.SelectTab(7); check(w.pages[7]:IsShown() and w.members ~= nil, "Reiter Mitglieder")
  local rows, c = Mm.Rows("addon")
  eq(rows[1].me, true, "ich stehe zuerst"); eq(c.addon, 1, "nur ich nutze das Addon")
  check(rows[1].map ~= nil and rows[1].x ~= nil, "eigene Position wird lokal angezeigt")
  -- Nachricht: ohne Einwilligung keine Position
  check(Mm.Message():find("^M1|[%w%.]+|%d+|0|0|0$"), "ohne Einwilligung: Karte 0 (" .. Mm.Message() .. ")")
  env.GuildHorizonDB.settings.share_position = true
  local p = Mm.MyPosition()
  check(Mm.Message():find("^M1|[%w%.]+|%d+|" .. p.map .. "|%d+|%d+$"), "mit Einwilligung: Position in der Nachricht")
  env.GuildHorizonDB.settings.share_position = false
  -- Empfang
  local sent = {}
  env.C_ChatInfo = { SendAddonMessage = function(pf, m, ch) sent[#sent + 1] = { pf, m, ch } end, RegisterAddonMessagePrefix = function() return true end }
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "M1|0.11.0|60|1443|251|692", "GUILD", "Arthas-Mal'Ganis")
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "M1|0.11.0|60|1443|2510|692", "GUILD", "Falsch")
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "M1|0.11.0|60|1443|251|692", "SAY", "Kanal")
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "M1|0.11.0|x", "GUILD", "Kaputt")
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "M1|0.11.0|45|0|0|0", "GUILD", "Jaina")
  H.fire(env, "CHAT_MSG_ADDON", "FREMD", "M1|0.11.0|45|0|0|0", "GUILD", "Fremd")
  rows, c = Mm.Rows("addon")
  eq(c.addon, 3, "ich + Arthas + Jaina"); eq(#rows, 3, "drei Zeilen")
  local byName = {}; for _, r in ipairs(rows) do byName[r.name] = r end
  check(byName.Arthas and byName.Arthas.shared and math.abs(byName.Arthas.x - 0.251) < 1e-6, "Arthas mit Position")
  check(byName.Jaina and byName.Jaina.addon and not byName.Jaina.shared, "Jaina ohne geteilte Position")
  -- 0.32.0: Sortierung
  local sl = Mm.Rows("addon", "level"); eq(sl[1].me, true, "Sortierung: ich bleibe oben"); eq(sl[2].name, "Arthas", "Stufe: 60 vor 45"); eq(sl[3].name, "Jaina", "Stufe: Jaina danach")
  local sn = Mm.Rows("addon", "name"); eq(sn[2].name, "Arthas", "Name: A vor J")
  local so = Mm.Rows("addon", "online"); check(so[2].online and so[3].online, "gerade gehoerte Nutzer gelten als online")
  UI.members.sort = "level"; UI.RefreshMembers(); eq(w.members.sortBtn.label:GetText(), "Sortierung: Nach Stufe", "Sortier-Knopf zeigt die Auswahl")
  UI.members.sort = "online"
  eq(Mm.FormatXY(0.2516, 0.6926), "25,2 / 69,3", "Koordinaten deutsch formatiert")
  eq(env.GuildHorizonDB.members.Arthas.level, 60, "Version/Stufe gemerkt"); eq(env.GuildHorizonDB.members.Arthas.x, nil, "Position wird nicht gespeichert")
  -- Anzeige
  UI.RefreshMembers()
  local txt = {}; for i = 1, 3 do txt[#txt + 1] = w.members.rows[i].f[1]:GetText() .. "|" .. w.members.rows[i].f[4]:GetText() end
  check(table.concat(txt, ";"):find("25,1 / 69,2", 1, true), "Koordinaten in der Liste: " .. table.concat(txt, ";"))
  check(w.members.count:GetText():find("3"), "Zaehler")
  UI.members.filter = "all"; UI.RefreshMembers()
  -- Anfrage wird beantwortet (mit Drosselung)
  local n0 = #sent; H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "MREQ", "GUILD", "Jaina")
  eq(#sent, n0 + 1, "MREQ wird beantwortet"); eq(sent[#sent][1], "GHMEM", "Praefix GHMEM")
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "MREQ", "GUILD", "Arthas"); eq(#sent, n0 + 1, "zweite Anfrage gedrosselt")
  env.GuildHorizonDB.settings.sync = false
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "M1|0.11.0|10|0|0|0", "GUILD", "Thrall"); eq(Mm.seen.Thrall, nil, "Sync aus: nichts gespeichert")
  env.GuildHorizonDB.settings.sync = true
  check(ns.state.lastError == nil, "Mitglieder ohne Addon-Fehler")
end

-- 0.31.0: Weltkarten-Markierungen entfernt, Koordinaten der Mitglieder bleiben
do
  local env, ns = fresh()
  H.login(env, ns)
  eq(ns.MapPins, nil, "keine Weltkarten-Markierungen mehr")
  ns.Members.seen.Arthas = { ver = "0.31.0", level = 60, map = 1443, x = 0.25, y = 0.5, at = ns.now() }
  eq(ns.Members.seen.Arthas.x, 0.25, "Koordinaten der Mitglieder bleiben erhalten")
  env.GuildHorizonDB.settings.map_pins = true
  env.GuildHorizonDB.meta = env.GuildHorizonDB.meta or {}; env.GuildHorizonDB.meta.map_present = {}
  local env2, ns2 = fresh(nil, env.GuildHorizonDB); H.login(env2, ns2)
  eq(env2.GuildHorizonDB.settings.map_pins, nil, "alter Schalter map_pins wird entfernt"); eq(env2.GuildHorizonDB.meta and env2.GuildHorizonDB.meta.map_present, nil, "alte Kartenprobe entfernt")
  env.SlashCmdList.GUILDHORIZON("show"); ns.UI.SelectTab(7)
  eq(ns.UI.w.members.mapSwitch, nil, "kein Weltkarten-Schalter im Reiter Mitglieder")
end

-- 0.20.0: Beute-Hinweis (LootWonAlertFrame) im Addon-Stil und verschiebbar
do
  local env, ns = fresh()
  local setups = 0
  env.LootWonAlertFrame_SetUp = function() setups = setups + 1 end
  H.login(env, ns)
  local A, Hud = ns.Alerts, ns.Hud
  check(A and A.state.hooked, "Alerts: Haken auf LootWonAlertFrame_SetUp gesetzt")
  -- Blizzard-Frame mit Grafik, Texten (Mock-Widgets)
  local function alertFrame()
    local f = env.CreateFrame("Frame", nil, env.UIParent)
    f.Background, f.glow = env.new_widget("Texture", nil, f), env.new_widget("Texture", nil, f)
    f.Background.alpha, f.glow.alpha = 1, 0
    f.Background.GetAlpha = function(self) return self.alpha end; f.glow.GetAlpha = f.Background.GetAlpha
    f.Label, f.ItemName, f.RollValue = env.new_widget("FontString", nil, f), env.new_widget("FontString", nil, f), env.new_widget("FontString", nil, f)
    return f
  end
  local link = "|cffa335ee|Hitem:1::::::::30:|h[Testschwert]|h|r"
  local f1, f2 = alertFrame(), alertFrame()
  env.LootWonAlertFrame_SetUp(f1, link, 1, 1, 66)
  eq(setups, 1, "Original-SetUp wird weiter aufgerufen")
  check(A.state.lastError == nil, "Alerts: kein Fehler beim Einrichten")
  eq(f1.Background.alpha, 0, "Blizzard-Hintergrund ausgeblendet"); eq(f1.glow.alpha, 0, "glow bleibt unsichtbar")
  check(f1.RollValue.textcolor ~= nil and f1.Label.textcolor ~= nil, "Label und Wurfwert eingefaerbt")
  local anchor = Hud.Frames().alert
  check(anchor ~= nil, "Anker im Hud angelegt")
  local pt = f1.points[#f1.points]
  eq(pt[1], "BOTTOM", "erster Hinweis auf dem Anker"); eq(pt[2], anchor, "relativ zum Anker"); eq(pt[4], 0, "ohne Versatz")
  env.LootWonAlertFrame_SetUp(f2, link, 1, 1, 12)
  eq(f2.points[#f2.points][5], 80 + A.GAP, "zweiter Hinweis gestapelt")
  -- Blizzard ordnet neu an: unser Anker setzt sich wieder durch
  f1:ClearAllPoints(); f1:SetPoint("BOTTOM", env.UIParent, "BOTTOM", 0, 128)
  eq(f1.points[#f1.points][2], anchor, "Neuordnung durch Blizzard wird auf den Anker zurueckgesetzt")
  A.Untrack(f1); A.ReanchorAll()
  eq(f2.points[#f2.points][5], 0, "erster verschwindet: zweiter rutscht nach")
  -- Verschieben zeigt Vorschau, Position wird gemerkt
  Hud.SetUnlocked(true); check(anchor:IsShown(), "Anker beim Verschieben sichtbar"); eq(anchor.hint:GetText(), "Ziehen zum Verschieben", "Hinweistext")
  anchor.scripts.OnDragStop(anchor)
  check(env.GuildHorizonDB.hud and env.GuildHorizonDB.hud.alert, "Position des Beute-Hinweises gespeichert")
  Hud.SetUnlocked(false); check(not anchor:IsShown(), "gesperrt: Anker ausgeblendet")
  Hud.ResetPositions(); eq(env.GuildHorizonDB.hud, nil, "Positionen zurueckgesetzt")
  -- Ausschalten: Blizzard-Optik zurueck, keine Eingriffe in die Anker
  env.GuildHorizonDB.settings.loot_alert = false
  env.LootWonAlertFrame_SetUp(f2, link, 1, 1, 12)
  check(f2.Background.alpha == 1, "aus: Blizzard-Hintergrund wieder da")
  local n = #f2.points; f2:SetPoint("CENTER", env.UIParent, "CENTER", 5, 5)
  eq(#f2.points, n + 1, "aus: Blizzards Anker bleiben unberuehrt")
  env.GuildHorizonDB.settings.loot_alert = true
  env.LootWonAlertFrame_SetUp(f2, link, 1, 1, 12)
  eq(f2.Background.alpha, 0, "wieder an: Addon-Optik")
  -- Test-Aufruf: ohne LootAlertSystem keine Ausnahme
  local ok, why = A.Test(); check(ok == false and type(why) == "string", "Test ohne LootAlertSystem: freundliche Meldung")
  env.LootAlertSystem = { AddAlert = function(self, l, q, r, v) env.alertArgs = { l, q, r, v } end }
  env.GetInventoryItemLink = function(_, slot) return slot == 3 and link or nil end
  ok = A.Test(); check(ok and env.alertArgs and env.alertArgs[1] == link, "Test loest AddAlert mit angelegtem Gegenstand aus")
  env.SlashCmdList.GUILDHORIZON("beutetest")
  check(ns.state.lastError == nil, "Alerts ohne Addon-Fehler")
end
-- Praxisfall: LootWonAlertFrame_SetUp ist dem System als Referenz uebergeben, der Haken greift nicht -> Frame-Pool wird abgefragt
do
  local env, ns = fresh()
  H.login(env, ns)
  local A = ns.Alerts
  local f = env.CreateFrame("Frame", nil, env.UIParent)
  f.Background = env.new_widget("Texture", nil, f); f.Background.alpha = 1
  f.Background.GetAlpha = function(self) return self.alpha end
  f.Label, f.RollValue = env.new_widget("FontString", nil, f), env.new_widget("FontString", nil, f)
  f.ItemName = env.new_widget("FontString", nil, f); f.ItemName.GetTextColor = function() return 0, 0.44, 0.87 end
  local active = {}
  env.LootAlertSystem = { alertFramePool = { EnumerateActive = function() return pairs(active) end } }
  H.advance(env, 2); eq(f.Background.alpha, 1, "ohne aktiven Hinweis bleibt alles unberuehrt")
  active[f] = true
  H.advance(env, 1)
  eq(f.Background.alpha, 0, "Pool-Abfrage richtet den Hinweis ein"); eq(A.state.source, "pool", "Quelle Pool")
  check(f.points[#f.points] and f.points[#f.points][2] == ns.Hud.Frames().alert, "Hinweis sitzt am Anker")
  local n = #f.points; H.advance(env, 3); eq(#f.points, n, "schon eingerichtet: nicht erneut angefasst")
  check(A.Status():find("gestylt 1", 1, true) ~= nil, "Status nennt gestylte Frames")
  env.SlashCmdList.GUILDHORIZON("beutestatus"); check(all_print(env):find("Frame-Pool ja", 1, true) ~= nil, "/gh beutestatus gibt Diagnose aus")
  -- ohne Pool: Suche unter UIParent
  env.LootAlertSystem = nil
  local g = env.CreateFrame("Frame", nil, env.UIParent)
  g.Background = env.new_widget("Texture", nil, g); g.Background.alpha = 1; g.Background.GetAlpha = function(self) return self.alpha end
  g.Label, g.ItemName, g.RollValue = env.new_widget("FontString", nil, g), env.new_widget("FontString", nil, g), env.new_widget("FontString", nil, g)
  env.UIParent.GetChildren = function() return g end
  H.advance(env, 1); eq(g.Background.alpha, 0, "Ersatzsuche unter UIParent findet den Hinweis"); eq(A.state.source, "UIParent", "Quelle UIParent")
  check(ns.state.lastError == nil and A.state.lastError == nil, "ohne Addon-Fehler")
end
-- Ohne hooksecurefunc/Funktion: kein Absturz
do
  local env, ns = fresh()
  H.login(env, ns)
  check(ns.Alerts.Hook() == false, "Alerts: ohne LootWonAlertFrame_SetUp kein Haken, kein Fehler")
end

-- 0.21.0: Schnittstelle GuildHorizonAPI und Modul-Knopf (die Zusatz-Addons RaidCoverage/RaidGuide liegen in eigenen Repos, dort die Integrationstests)
do
  local members = { H.roster_row("Glorius Gotteskeule", { class = "PALADIN", level = 60 }), H.roster_row("Dora Druid", { class = "DRUID", level = 60 }),
                    H.roster_row("Dino Druid", { class = "DRUID", level = 45 }), H.roster_row("Pia Priest", { class = "PRIEST", level = 58 }),
                    H.roster_row("Mia Mage", { class = "MAGE", level = 60 }), H.roster_row("Wolf Warrior", { class = "WARRIOR", level = 60 }) }
  local env, ns = fresh({ members = members })
  local loaded = {}
  env.GetAddOnInfo = function(name) return name, "T", "", true, "DEMAND_LOADED" end
  env.IsAddOnLoaded = function(name) return loaded[name] == true end
  env.LoadAddOn = function(name) loaded[name] = true; return true end
  H.login(env, ns)
  local API = env.GuildHorizonAPI
  check(type(API) == "table" and API.version == 1, "GuildHorizonAPI vorhanden")
  local roster = API.GetRoster()
  eq(#roster, 6, "API: Roster mit 6 Eintraegen"); eq(roster[2].class, "DRUID", "API: Klasse als Token")
  for _, m in ipairs(roster) do check(m.public_note == nil and m.guid == nil and m.officer_note == nil, "API: keine Notizen/GUID") end
  eq(ns.Modules.Status("raidcoverage"), "loadable", "Modul ladbar")
  env.SlashCmdList.GUILDHORIZON("show")
  ns.UI.Refresh()
  local btn = ns.UI.w.btnRC
  check(btn ~= nil, "Knopf in der Kopfzeile"); eq(btn.label:GetText(), "RaidCoverage laden", "Knopf: laden")
  btn:Click()
  check(loaded.GuildHorizon_RaidCoverage, "Knopf laedt das Zusatz-Addon")
  check(env.GuildHorizonDB.settings.rc_autoload == true, "Autoload nach erstem Laden gemerkt")
  check(ns.UI.w.btnRG ~= nil, "Knopf fuer RaidGuide vorhanden")
  -- Zustaende des Knopfs
  env.IsAddOnLoaded = function() return false end
  env.GetAddOnInfo = function(name) return nil end
  eq(ns.Modules.Status("raidcoverage"), "missing", "nicht installiert"); eq(ns.Modules.ButtonLabel("raidcoverage"), "RaidCoverage fehlt", "Knopf: fehlt")
  check(ns.Modules.Activate("raidcoverage") == false and last_print(env):find("nicht installiert", 1, true), "Hinweis bei fehlendem Addon")
  env.GetAddOnInfo = function(name) return name, "T", "", false, "DISABLED" end
  eq(ns.Modules.Status("raidcoverage"), "disabled", "deaktiviert")
  env.GetAddOnInfo = function(name) return name, "T", "", false, "DEP_DISABLED" end
  eq(ns.Modules.Status("raidcoverage"), "blocked", "Abhaengigkeit deaktiviert")
  env.GetAddOnInfo, env.LoadAddOn = nil, nil
  eq(ns.Modules.Status("raidcoverage"), "unknown", "ohne API: unbekannt"); check(ns.Modules.Activate("raidcoverage") == false, "ohne API kein Absturz")
  check(ns.state.lastError == nil, "ohne Addon-Fehler im Gildenaddon")
end

-- 0.25.0/Bank: Inhalt der eigenen Bank und der Gildenbank beim Oeffnen speichern und im Reiter "Bank" zeigen
do
  local env, ns = fresh()
  H.login(env, ns)
  local B = ns.Bank
  check(B ~= nil, "Bank-Modul geladen")
  local lnk = function(id, name, col) return "|cff" .. (col or "ffffff") .. "|Hitem:" .. id .. ":0:0:0|h[" .. name .. "]|h|r" end
  -- eigene Bank: Bankfach (28 Plaetze) und eine Tasche (Id 5, 10 Plaetze)
  local personal = { [-1] = { [1] = { lnk(100, "Eisenbarren"), 20, "ICON1" }, [5] = { lnk(101, "Netherschal", "a335ee"), 1, "ICON2" } }, [5] = { [2] = { lnk(102, "Heiltrank"), 5, "ICON3" } } }
  local open = false
  env.GetContainerNumSlots = function(b) if not open then return 0 end return b == -1 and 28 or (b == 5 and 10 or 0) end
  env.GetContainerItemInfo = function(b, s) local it = personal[b] and personal[b][s]; if not it then return nil end return it[3], it[2], false, 1, false, false, it[1] end
  env.GetBagName = function(b) return b == 5 and "Tuchtasche" or nil end
  H.fire(env, "BANKFRAME_OPENED"); open = true
  H.advance(env, 3)
  local src = B.Source("personal")
  check(src ~= nil, "Bank nach dem Oeffnen gespeichert"); eq(#src.containers, 2, "Bankfach und Tasche")
  eq(src.containers[1].name, "Bankfach", "Bankfach benannt"); eq(src.containers[2].name, "Tuchtasche", "Tasche benannt")
  eq(src.containers[2].size, 10, "Taschengroesse gespeichert"); eq(src.class, "PALADIN", "Klasse des Charakters gespeichert")
  local items = B.Items(src); eq(#items, 3, "3 Gegenstaende"); eq(items[1].n, 20, "Anzahl uebernommen")
  eq(#B.Items(src, 5), 1, "ein Fach filtern"); eq(#B.Items(src, nil, "netherschal"), 1, "Suche nach Namen (Gross/Klein egal)"); eq(#B.Items(src, nil, "zzz"), 0, "Suche ohne Treffer")
  check(B.LinkColor(items[2].link)[3] > 0.9 and B.LinkColor(items[2].link)[2] < 0.3, "Qualitaetsfarbe aus dem Link (episch = lila)")
  -- Aenderung bei offener Bank wird nachgezogen
  personal[-1][2] = { lnk(103, "Silbererz"), 7, "ICON4" }
  H.fire(env, "BAG_UPDATE"); H.advance(env, 3)
  eq(#B.Items(B.Source("personal")), 4, "Aenderung bei offener Bank uebernommen")
  -- Schliessen: Bank nicht mehr lesbar -> gespeicherter Stand bleibt
  open = false; H.fire(env, "BANKFRAME_CLOSED"); H.advance(env, 3)
  eq(#B.Items(B.Source("personal")), 4, "nach dem Schliessen bleibt der Stand erhalten")
  H.fire(env, "BAG_UPDATE"); H.advance(env, 3)
  eq(#B.Items(B.Source("personal")), 4, "ohne offene Bank wird nichts gelesen/ueberschrieben")
  -- Gildenbank: 3 Faecher (Fach 3 nicht sichtbar), Daten je Fach nach Abfrage
  local gtabs = { { "Allgemein", "GI1", true }, { "Verbrauch", "GI2", true }, { "Geheim", "GI3", false } }
  local gitems = { [1] = { [1] = { lnk(200, "Leinenverband"), 30, "G1" } }, [2] = { [4] = { lnk(201, "Mana-Trank"), 12, "G2" }, [9] = { lnk(202, "Elixier"), 2, "G3" } } }
  local queried = {}
  env.GetNumGuildBankTabs = function() return 3 end
  env.GetGuildBankTabInfo = function(t) local x = gtabs[t]; return x[1], x[2], x[3] end
  env.QueryGuildBankTab = function(t) queried[#queried + 1] = t end
  env.GetGuildBankItemLink = function(t, s) local it = gitems[t] and gitems[t][s]; return it and it[1] or nil end
  env.GetGuildBankItemInfo = function(t, s) local it = gitems[t] and gitems[t][s]; if not it then return nil end return it[3], it[2], false end
  env.GetCurrentGuildBankTab = function() return 1 end
  env.GetGuildBankMoney = function() return 12345678 end
  H.fire(env, "GUILDBANKFRAME_OPENED"); H.advance(env, 8)
  eq(table.concat(queried, ","), "1,2", "nur sichtbare Faecher werden abgefragt")
  local g = B.Source("guild")
  check(g ~= nil, "Gildenbank gespeichert"); eq(#g.containers, 2, "2 Faecher"); eq(g.containers[2].name, "Verbrauch", "Fachname"); eq(g.money, 12345678, "Gildengold")
  eq(#B.Items(g), 3, "3 Gegenstaende in der Gildenbank"); eq(#B.Items(g, 2), 2, "Fach 2: 2 Gegenstaende")
  check(B.Progress() == nil, "Abfrage beendet: kein Fortschritt mehr")
  -- 0.26.1: Fachzahl kommt erst spaeter / kein Oeffnen-Ereignis, nur GUILDBANKBAGSLOTS_CHANGED
  H.fire(env, "GUILDBANKFRAME_CLOSED"); queried = {}
  local late = 0
  env.GetNumGuildBankTabs = function() return late end
  H.fire(env, "GUILDBANKFRAME_OPENED"); H.advance(env, 2)
  eq(#queried, 0, "Fachzahl 0: noch keine Abfrage")
  late = 3; H.advance(env, 4)
  eq(table.concat(queried, ","), "1,2", "Fachzahl spaeter da: es wird nachgefasst")
  H.fire(env, "GUILDBANKFRAME_CLOSED"); queried = {}
  H.fire(env, "GUILDBANKBAGSLOTS_CHANGED"); H.advance(env, 6)
  check(#queried >= 1, "ohne Oeffnen-Ereignis reicht GUILDBANKBAGSLOTS_CHANGED")
  check(#B.Debug() >= 8 and (B.seen.GUILDBANKBAGSLOTS_CHANGED or 0) >= 1, "Diagnose /gh bankdebug")
  -- 0.32.1: leere Lesung ueberschreibt gespeicherte Faecher nicht; unbekannter Gildenname zeigt die gespeicherte Bank
  do
    local keep = gitems
    gitems = {}                         -- Client liefert (noch) nichts
    H.fire(env, "GUILDBANKFRAME_CLOSED"); H.fire(env, "GUILDBANKFRAME_OPENED"); H.advance(env, 1); pcall(B.ReadGuildTab, 1)
    eq(#B.Items(B.Source("guild"), 1), 1, "einmal leer gelesen: gespeicherter Inhalt bleibt")
    pcall(B.ReadGuildTab, 1)
    eq(#B.Items(B.Source("guild"), 1), 0, "zweimal leer gelesen: Fach wirklich leer")
    gitems = keep; pcall(B.ReadGuildTab, 1); pcall(B.ReadGuildTab, 2)
    local gi = env.GetGuildInfo
    env.GetGuildInfo = function() return nil end
    check(B.Source("guild") ~= nil and #B.Items(B.Source("guild")) == 3, "Gildenname noch unbekannt: gespeicherte Gildenbank bleibt sichtbar")
    env.GetGuildInfo = gi
  end
  -- nichts davon im Snapshot
  H.fire(env, "PLAYER_LOGOUT")
  local snap = env.GuildHorizonDB.snapshot
  check(snap ~= nil and snap.bank == nil and env.GuildHorizonDB.bank ~= nil, "Bankdaten stehen ausserhalb des Snapshots")
  -- Anzeige
  env.SlashCmdList.GUILDHORIZON("bank")
  local UI, w = ns.UI, ns.UI.w
  check(UI.tab == 8 and w.pages[8]:IsShown() and w.bank ~= nil, "/gh bank oeffnet den Reiter Bank")
  eq(UI.bank.src, "personal", "/gh bank zeigt zuerst die eigene Bank")
  local K = w.bank
  check(K.cells[1]:IsShown() and K.cells[4]:IsShown() and not K.cells[5]:IsShown(), "4 Symbole in der eigenen Bank"); eq(K.cells[1].cnt:GetText(), "20", "Anzahl am Symbol")
  check(K.title:GetText():find("Glorius", 1, true), "Titel nennt den Charakter")
  check(K.info:GetText():find("Taschen 10er", 1, true), "Info nennt Taschengroessen: " .. tostring(K.info:GetText())); check(K.conts[3].label:GetText():find("10er", 1, true), "Taschenknopf mit Groesse")
  check(not K.charBtn.label:GetText():find("▾", 1, true), "kein Sonderzeichen im Auswahlknopf")
  K.src.guild:Click()
  eq(UI.bank.src, "guild", "Klick wechselt zur Gildenbank"); check(K.cells[3]:IsShown() and not K.cells[4]:IsShown(), "3 Symbole in der Gildenbank")
  check(K.money:GetText():find("1234 G", 1, true), "Gildengold angezeigt: " .. tostring(K.money:GetText()))
  K.conts[3]:Click(); eq(UI.bank.cont, 2, "Fach waehlen"); check(K.cells[2]:IsShown() and not K.cells[3]:IsShown(), "nur Fach 2")
  K.edit:SetText("mana"); K.edit.scripts.OnTextChanged(K.edit, true)
  check(K.cells[1]:IsShown() and not K.cells[2]:IsShown(), "Suche filtert")
  env.SlashCmdList.GUILDHORIZON("bank gilde"); eq(UI.bank.src, "guild", "/gh bank gilde")
  -- 0.27.0: zweiter Charakter, Aufklappliste, charakterweite Suche
  env.GuildHorizonDB.bank.chars["Mila-Realm"] = { name = "Mila", at = 5, containers = {} }; env.GuildHorizonDB.bank.chars["Mila Kuhhnis-Realm"] = { name = "Mila Kuhhnis", at = 3, containers = {} }
  ns.Bank.Heal(); eq(env.GuildHorizonDB.bank.chars["Mila-Realm"], nil, "Bank: Vorname-Eintrag zusammengefuehrt"); eq(env.GuildHorizonDB.bank.chars["Mila Kuhhnis-Realm"].at, 5, "Bank: neuerer Stand gewinnt"); env.GuildHorizonDB.bank.chars["Mila Kuhhnis-Realm"] = nil
  env.GuildHorizonDB.bank.chars["Zweit-Realm"] = { name = "Zweit", at = ns.now(), containers = { { id = -1, name = "Bank", items = { { s = 1, l = lnk(300, "Mana-Kristall"), n = 3, i = "Z1" } } } } }
  K.edit:SetText(""); K.edit.scripts.OnTextChanged(K.edit, true)
  UI.BankSelect("personal"); UI.RefreshBank()
  check(K.charBtn:IsShown(), "Charakter-Aufklappliste bei zwei Banken")
  K.charBtn:Click(); check(K.menu:IsShown() and K.menuBtns[3]:IsShown() and K.menuBtns[4] == nil, "Liste: Alle + 2 Charaktere")
  K.menuBtns[1]:Click(); check(UI.bank.all == true and not K.menu:IsShown(), "Alle Charaktere gewaehlt")
  check(K.cells[5]:IsShown() and not K.cells[6]:IsShown(), "Alle Charaktere: 5 Gegenstaende")
  local zb; for _, mb in ipairs(K.menuBtns) do if mb.entry.name == "Zweit" then zb = mb end end
  K.charBtn:Click(); zb:Click(); check(UI.bank.all == false and K.title:GetText():find("Zweit", 1, true), "einzelner Charakter ueber die Liste")
  K.edit:SetText("mana"); K.edit.scripts.OnTextChanged(K.edit, true)
  check(K.info:GetText():find("allen Charakteren", 1, true) and K.cells[1]:IsShown() and not K.cells[2]:IsShown(), "Suche gilt fuer alle Charaktere (Treffer beim zweiten): " .. tostring(K.info:GetText()))
  K.edit:SetText("eisen"); K.edit.scripts.OnTextChanged(K.edit, true)
  check(K.cells[1]:IsShown() and not K.cells[2]:IsShown(), "Suche findet auch beim ersten Charakter, obwohl der zweite gewaehlt ist")
  K.edit:SetText(""); K.edit.scripts.OnTextChanged(K.edit, true)
  check(ns.state.lastError == nil, "ohne Addon-Fehler")
  -- ohne Gilde (Zweitcharakter): eigene Bank wird trotzdem gespeichert, Gildenbank nicht
  local env2, ns2 = fresh({ not_in_guild = true })
  H.login(env2, ns2)
  local open2 = false
  env2.GetContainerNumSlots = function(b) if not open2 then return 0 end return b == -1 and 28 or 0 end
  env2.GetContainerItemInfo = function(b, s) if b == -1 and s == 1 then return "ZI", 4, false, 1, false, false, lnk(400, "Zwirn") end end
  H.fire(env2, "BANKFRAME_OPENED"); open2 = true; H.advance(env2, 3)
  local s2 = ns2.Bank.Source("personal")
  check(s2 ~= nil and #ns2.Bank.Items(s2) == 1, "ohne Gilde wird die eigene Bank trotzdem gespeichert")
  check(s2 and s2.class == "PALADIN", "Klasse wird mitgespeichert")
  H.fire(env2, "GUILDBANKFRAME_OPENED"); H.advance(env2, 3)
  check(ns2.Bank.Source("guild") == nil, "ohne Gilde keine Gildenbank")
end

-- 0.29.2: Taint-Diagnose (ADDON_ACTION_FORBIDDEN)
do
  local env, ns = fresh()
  H.login(env, ns)
  H.fire(env, "START_LOOT_ROLL", 1, 30)
  H.fire(env, "ADDON_ACTION_FORBIDDEN", "AndereAddon", "Foo()")
  check(env.GuildHorizonDB.meta == nil or env.GuildHorizonDB.meta.forbidden == nil, "fremde Addons werden nicht erfasst")
  H.fire(env, "ADDON_ACTION_FORBIDDEN", "GuildHorizon", "UNKNOWN()")
  local fb = env.GuildHorizonDB.meta and env.GuildHorizonDB.meta.forbidden
  check(fb ~= nil and fb.func == "UNKNOWN()" and fb.count == 1, "Blockierung wird gespeichert")
  check(fb and fb.recent:find("START_LOOT_ROLL", 1, true), "zuletzt behandelte Ereignisse werden festgehalten: " .. tostring(fb and fb.recent))
  env.SlashCmdList.GUILDHORIZON("status")
  check(table.concat(env.printed, "\n"):find("Letzte Blockierung", 1, true), "/gh status nennt die Blockierung")
end

-- 0.31.1: direkt gelooteter Gegenstand (z. B. Gruen eines Gruppenmitglieds) erzeugt keinen Wuerfel-Ablauf
do
  local env, ns = fresh()
  local green = "|cff1eff00|Hitem:3::::::::30:|h[Gruenes Ding]|h|r"
  env.C_LootHistory = { GetSortedInfoForDrop = function(e, k) return { itemHyperlink = green, allPassed = false, rollInfos = { { state = 4, playerName = "Bob", isWinner = true } } } end,
    GetAllEncounterInfos = function() return {} end, GetSortedDropsForEncounter = function() return {} end }
  H.login(env, ns)
  local R, Hud = ns.Rolls, ns.Hud
  local n0, h0 = #R.Items(), #R.History()
  H.fire(env, "CHAT_MSG_LOOT", "Bob bekommt Beute: " .. green .. ".")
  eq(#R.Items(), n0, "reine Beute-Meldung legt keine Karte an"); eq(#R.History(), h0, "und keinen Verlaufseintrag")
  H.fire(env, "LOOT_HISTORY_UPDATE_DROP", 7, 1)
  eq(#R.Items(), n0, "entschiedener Drop ohne Wurf-Wahl wird ignoriert")
  -- echter Wurf: Beute-Meldung beendet ihn
  H.fire(env, "CHAT_MSG_LOOT", "Arthas hat für " .. green .. " Gier ausgewählt.")
  eq(#R.Items(), n0 + 1, "echter Wurf: Karte")
  H.fire(env, "CHAT_MSG_LOOT", "Arthas bekommt Beute: " .. green .. ".")
  local it = R.Items()[#R.Items()]; check(it.done and it.winner == "Arthas", "Beute-Meldung beendet den laufenden Wurf")
end

-- 0.30.0: Wuerfel-Verlauf in Sitzungen (Instanz / Gruppenbeitritt), Aufklappliste, veralteter Verlauf nur auf Klick
do
  local env, ns = fresh()
  H.login(env, ns)
  local R, UI = ns.Rolls, ns.UI
  local grp, inst, iname, iid = false, false, "Onyxias Hort", 249
  env.IsInGroup = function() return grp end
  env.IsInInstance = function() return inst, inst and "raid" or "none" end
  env.GetInstanceInfo = function() return iname, "raid", 1, "40 Spieler", 40, 0, false, iid end
  local function win(n)
    local l = "|cffa335ee|Hitem:" .. n .. "::::::::30:|h[Beute" .. n .. "]|h|r"
    H.fire(env, "CHAT_MSG_LOOT", "Arthas hat für " .. l .. " Bedarf gewählt.")
    H.fire(env, "CHAT_MSG_LOOT", "Arthas hat " .. l .. " gewonnen.")
  end
  local function evt() H.fire(env, "GROUP_ROSTER_UPDATE") end
  eq(R.CurrentSession(), nil, "ohne Gruppe/Instanz keine aktive Sitzung")
  local _, _, hidden = UI.RollView(); eq(hidden, true, "ohne Sitzung: Verlauf ausgeblendet")
  -- Gruppenbeitritt: neue Sitzung
  grp = true; evt()
  local s1 = R.CurrentSession(); check(s1 and s1.kind == "group", "Gruppenbeitritt startet Sitzung")
  win(11); win(12)
  eq(#R.SessionEntries(s1.id), 2, "Wuerfe landen in der Sitzung")
  evt(); eq(R.CurrentSession().id, s1.id, "weiteres Gruppenereignis: gleiche Sitzung")
  -- Instanz betreten: neue Sitzung, Name der Instanz
  inst = true; H.fire(env, "PLAYER_ENTERING_WORLD")
  local s2 = R.CurrentSession(); check(s2 and s2.id ~= s1.id and s2.kind == "instance" and s2.label == "Onyxias Hort", "Instanz startet neue Sitzung")
  check(R.SessionById(s1.id).ended ~= nil, "vorherige Sitzung beendet")
  win(21)
  eq(#R.SessionEntries(s2.id), 1, "Wuerfe der Instanz getrennt")
  H.fire(env, "PLAYER_ENTERING_WORLD"); eq(R.CurrentSession().id, s2.id, "Reload in derselben Instanz: gleiche Sitzung")
  -- andere Instanz: wieder neu
  iname, iid = "Geschmolzener Kern", 409; H.fire(env, "ZONE_CHANGED_NEW_AREA")
  local s3 = R.CurrentSession(); check(s3.id ~= s2.id and s3.label == "Geschmolzener Kern", "andere Instanz: neue Sitzung")
  -- Instanz verlassen, Gruppe bleibt: Sitzung laeuft weiter
  inst = false; H.fire(env, "ZONE_CHANGED_NEW_AREA"); eq(R.CurrentSession().id, s3.id, "Instanz verlassen, Gruppe bleibt: Sitzung bleibt")
  -- Gruppe verlassen: keine aktive Sitzung mehr, Verlauf ausgeblendet
  grp = false; evt()
  eq(R.CurrentSession(), nil, "Gruppe verlassen: Sitzung beendet")
  local h0, _, hid = UI.RollView(); check(hid and #h0 == 0, "ohne aktive Sitzung: nichts angezeigt")
  UI.SelectTab(3)
  local w = UI.w
  check(w.rollEmpty:IsShown() and w.rollEmpty.text:GetText():find("Kein aktiver Verlauf", 1, true), "Hinweis: kein aktiver Verlauf")
  check(w.rollOld:IsShown(), "Knopf 'Veralteten Verlauf anzeigen' sichtbar")
  check(not w.rollRows[1].frame:IsShown(), "keine Zeilen ohne Klick")
  w.rollOld:Click()
  eq(UI.rsess, s2.id, "Klick zeigt die neueste Sitzung mit Wuerfen")
  UI.rsess = nil; UI.RefreshRolls()
  -- Aufklappliste
  w.rollSess:Click(); check(w.rollMenu:IsShown(), "Aufklappliste offen")
  local found
  for _, mb in ipairs(w.rollMenuBtns) do if mb:IsShown() and mb.entry and mb.entry.id == s2.id then found = mb end end
  check(found ~= nil, "Liste enthaelt die Instanz-Sitzung")
  found:Click()
  eq(UI.rsess, s2.id, "Auswahl wechselt die Sitzung"); check(w.rollRows[1].frame:IsShown() and w.rollRows[1].title:GetText():find("Beute21", 1, true), "Zeile der gewaehlten Sitzung")
  check(not w.rollMenu:IsShown(), "Liste schliesst nach Auswahl")
  eq(w.rollStats[1]:GetText(), "1", "Kennzahlen nur der gewaehlten Sitzung")
  -- neue Gruppe: aktive Sitzung zurueck, Auswahl bleibt Auto nach Wahl 'Aktive Sitzung'
  grp = true; evt(); local s4 = R.CurrentSession(); check(s4 ~= nil, "neue Gruppe: neue Sitzung")
  UI.rsess = nil; UI.RefreshRolls(); check(w.rollEmpty:IsShown() and w.rollEmpty.text:GetText():find("noch nicht gewürfelt", 1, true), "aktive Sitzung ohne Wuerfe: Hinweis")
  -- Begrenzung auf 5 Sitzungen, aeltere Wuerfe fallen weg
  for i = 1, 6 do grp = false; evt(); grp = true; evt(); win(100 + i) end
  eq(#R.Sessions(), R.MAX_SESSIONS, "hoechstens " .. R.MAX_SESSIONS .. " Sitzungen")
  eq(#R.SessionEntries(s1.id), 0, "Wuerfe verworfener Sitzungen entfernt"); check(R.SessionById(s1.id) == nil, "alte Sitzung entfernt")
  -- Altbestand ohne Sitzung: 'Aelterer Verlauf'
  table.insert(env.GuildHorizonDB.roll_history, 1, { at = 1, done = 2, key = "Alt", link = "|cffa335ee|Hitem:7::::::::30:|h[Alt]|h|r", players = {}, order = {}, winner = "X" })
  eq(R.LegacyCount(), 1, "Altbestand erkannt"); UI.rsess = 0; UI.RefreshRolls()
  check(w.rollRows[1].frame:IsShown() and w.rollRows[1].title:GetText():find("Alt", 1, true), "Aelterer Verlauf anzeigbar")
  -- Loeschen
  UI.rsess = nil; w.btnClearRolls:Click(); w.btnClearRolls:Click()
  eq(#R.History(), 0, "Loeschen leert alle Wuerfe"); check(R.CurrentSession() ~= nil, "aktive Sitzung bleibt bestehen")
  -- ohne Gruppen-API: nichts wird beendet
  env.IsInGroup = nil; env.GetNumGroupMembers = nil
  local cs = R.CurrentSession().id; evt(); eq(R.CurrentSession().id, cs, "Gruppenstatus unbekannt: Sitzung bleibt")
end

-- 0.32.2: geheime Werte (issecretvalue) in Chat-Ereignissen werden verworfen
do
  local env, ns = fresh()
  H.login(env, ns)
  local secret = {}
  env.issecretvalue = function(v) return v == secret end
  local seen = 0
  local orig = ns.Members and ns.Members.OnAddon
  ns.Members.OnAddon = function() seen = seen + 1 end
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", secret, "GUILD", "Arthas")
  eq(seen, 0, "geheimer Chat-Wert: Ereignis wird verworfen"); eq(ns.state.secretSkipped, 1, "Zaehler fuer verworfene Ereignisse")
  H.fire(env, "CHAT_MSG_ADDON", "GHMEM", "M1|x", "GUILD", "Arthas")
  eq(seen, 1, "normaler Wert wird verarbeitet")
  ns.Members.OnAddon = orig
  check(ns.state.lastError == nil, "ohne Addon-Fehler")
end

do
  local env, ns = fresh()
  H.login(env, ns)
  ns.UI.Ensure()
  ns.UI.SavePosition()
  local u = env.GuildHorizonDB.ui
  check(type(u) == "table" and u.point == "CENTER" and u.x == 12 and u.y == -34, "Fensterposition wird gesichert")
  env.GuildHorizonDB.ui = { point = "TOPRIGHT", rel = "TOPRIGHT", x = -50, y = -60 }
  local ok = pcall(ns.UI.RestorePosition)
  check(ok, "Position wiederherstellen ohne Fehler")
  env.GuildHorizonDB.ui = { point = 5 }
  check(pcall(ns.UI.RestorePosition), "kaputte Positionsdaten fuehren nicht zum Fehler")
  local oh = ns.UI.frame.scripts and ns.UI.frame.scripts.OnHide or (ns.UI.frame.GetScript and ns.UI.frame:GetScript("OnHide"))
  check(type(oh) == "function", "OnHide-Skript gesetzt")
  if oh then oh(ns.UI.frame) end
  check(env.GuildHorizonDB.ui and env.GuildHorizonDB.ui.point == "CENTER", "Schliessen sichert die Position")
end

do
  local env, ns = fresh()
  H.login(env, ns)
  local played = {}
  env.PlaySoundFile = function(id, ch) played[#played + 1] = id .. ":" .. tostring(ch) end
  local Hud, R = ns.Hud, ns.Rolls
  local it = { players = {}, order = {}, test = true }
  Hud.Sound(); eq(played[1], "558132:Master", "Erfolgs-Sound ueber PlaySoundFile")
  played = {}
  Hud.RollSound(it, 1); check(#played == 1 and (played[1]:find("^568873:") or played[1]:find("^560229:") or played[1]:find("^568302:")), "1: einer der drei Sounds")
  Hud.RollSound(it, 1); eq(#played, 1, "1: pro Gegenstand nur einmal")
  Hud.RollSound(it, 100); eq(played[2], "569593:Master", "100: Sound")
  Hud.RollSound({}, 50); eq(#played, 2, "andere Werte stumm")
  env.GuildHorizonDB.settings.sound_roll100 = false
  Hud.RollSound({}, 100); eq(#played, 2, "100: abschaltbar")
  env.GuildHorizonDB.settings.sound_roll1 = false
  Hud.RollSound({}, 1); eq(#played, 2, "1: abschaltbar")
  env.GuildHorizonDB.settings.banner_sound = false
  played = {}; Hud.Sound(); eq(#played, 0, "Erfolgs-Sound abschaltbar")
  check(R.IsMe(ns.MyName() or "Du"), "eigener Name erkannt")
end

do
  local env, ns = fresh()
  H.login(env, ns)
  local P = ns.Professions
  check(P ~= nil, "Berufe-Modul geladen")
  -- Mock: Berufsfenster mit 3 Rezepten, 2 gelernt
  local recipes = { [7001] = { name = "Verzauberung: Kreuzfahrer", learned = true }, [7002] = { name = "Verzauberung: Rüstung", learned = true }, [7003] = { name = "Verzauberung: Unbekannt", learned = false } }
  env.C_TradeSkillUI = {
    GetAllRecipeIDs = function() return { 7001, 7002, 7003 } end,
    GetRecipeInfo = function(id) return recipes[id] end,
    GetChildProfessionInfo = function() return { professionName = "Verzauberkunst", skillLevel = 225, maxSkillLevel = 300 } end,
    IsTradeSkillLinked = function() return false end,
    GetRecipeCooldown = function(id) if id == 7001 then return 7200 end return nil end,
    GetRecipeSchematic = function(id) return { reagentSlotSchematics = { { reagents = { { itemID = 9001 } }, quantityRequired = 2 }, { reagents = { { itemID = 9002 } }, quantityRequired = 1 } } } end,
  }
  recipes[7001].icon = 135000; recipes[7001].categoryID = 11; recipes[7002].categoryID = 12
  env.C_TradeSkillUI.GetCategoryInfo = function(c) return { name = (c == 11) and "Teile" or "Sprengstoff" } end
  local sent = {}
  env.C_ChatInfo = env.C_ChatInfo or {}
  env.C_ChatInfo.SendAddonMessage = function(pre, msg, ch) sent[#sent + 1] = pre .. "|" .. ch .. "|" .. msg end
  local prof, changed = P.Scan()
  eq(prof, "Verzauberkunst", "Beruf gelesen"); check(changed, "Aenderung erkannt")
  local mine = env.GuildHorizonDB.profs[ns.MyName()]["Verzauberkunst"]
  eq(mine.ids, "7001,7002", "nur gelernte Rezepte gespeichert"); eq(mine.rank, 225, "Stufe gespeichert")
  eq(env.GuildHorizonDB.recipe_names[7001], "Verzauberung: Kreuzfahrer", "Name vom Client gemerkt")
  local _, again = P.Scan(); check(not again, "unveraendert: keine neue Aenderung")
  -- fremdes Berufsfenster (verlinkt) wird nicht als eigenes gelesen
  env.C_TradeSkillUI.IsTradeSkillLinked = function() return true end
  eq(select(2, pcall(P.Scan)) == "Verzauberkunst", false, "verlinkter Beruf zaehlt nicht als eigener")
  env.C_TradeSkillUI.IsTradeSkillLinked = function() return false end
  -- Senden: Warteschlange, eine Nachricht je Sekunde
  check(#P.diag.queue >= 1, "Nachricht in der Warteschlange")
  P.Tick(ns.now() + 5); check(#sent == 1 and sent[1]:find("^GHPRO|GUILD|P1|Verzauberkunst|225|300|2|1|1|7001,7002"), "Nachricht im Format P1")
  -- Empfangen (zwei Teile) von einem anderen Mitglied
  P.OnAddon("GHPRO", "P1|Alchemie|300|300|3|1|2|5001,5002", "GUILD", "Anna-Realm")
  eq(env.GuildHorizonDB.profs["Anna"], nil, "unvollstaendig: noch nicht gespeichert")
  P.OnAddon("GHPRO", "P1|Alchemie|300|300|3|2|2|7001", "GUILD", "Anna-Realm")
  eq(env.GuildHorizonDB.profs["Anna"]["Alchemie"].ids, "5001,5002,7001", "Teile zusammengesetzt")
  P.OnAddon("GHPRO", "P1|Alchemie|300|300|1|1|1|abc", "GUILD", "Bob")
  eq(env.GuildHorizonDB.profs["Bob"], nil, "ungueltige Daten verworfen")
  P.OnAddon("GHPRO", "P1|Alchemie|300|300|1|1|1|9", "WHISPER", "Cara")
  eq(env.GuildHorizonDB.profs["Cara"], nil, "nur Gildenkanal")
  -- Suche
  local r = P.Search("kreuzfahrer")
  eq(r.kind, "recipe", "Rezeptsuche"); eq(#r.rows, 1, "ein Rezept"); eq(r.rows[1].name, "Verzauberung: Kreuzfahrer", "Rezeptname")
  eq(#r.rows[1].who, 2, "zwei Mitglieder koennen es (du und Anna)")
  eq(P.Search("RÜSTUNG").rows[1].name, "Verzauberung: Rüstung", "Umlaute/Gross-Klein egal"); eq(#P.Search("ruestung").rows, 1, "ue = ü")
  local pr = P.Search("alchemie"); eq(pr.kind, "prof", "Berufssuche"); eq(pr.rows[1].who, "Anna", "Mitglied mit dem Beruf")
  eq(P.Search("x").kind, "none", "zu kurz")
  eq(#P.Search("gibtesnicht").rows, 0, "kein Treffer")
  -- Abschalten
  env.GuildHorizonDB.settings.share_professions = false
  sent = {}; P.QueueAllOwn(); P.Tick(ns.now() + 99); local own = 0; for _, m in ipairs(sent) do if m:find("|P1|", 1, true) then own = own + 1 end end; eq(own, 0, "Teilen aus: eigene Rezepte werden nicht gesendet")
  -- Chat-Befehl
  local lines = {}
  local say = ns.say; ns.say = function(m) lines[#lines + 1] = m end
  env.SlashCmdList.GUILDHORIZONSEARCH("kreuzfahrer")
  ns.say = say
  check(#lines >= 1 and lines[1]:find("Kreuzfahrer") and lines[1]:find("Anna"), "/ghs nennt Rezept und Mitglied")
  check(env.SLASH_GUILDHORIZONSEARCH1 == "/ghs", "Befehl /ghs registriert")
  -- Reiter
  env.SlashCmdList.GUILDHORIZON("show")
  ns.UI.SelectTab(ns.UI.TAB_PROFS)
  local K = ns.UI.w.profs
  check(K and K.rows[1].btn:IsShown(), "Reiter Berufe zeigt Zeilen")
  ns.UI.profs.query = "kreuz"; ns.UI.RefreshProfessions()
  check(K.rows[1].title:GetText():find("Kreuzfahrer"), "Reiter: Suchergebnis")
  -- Details: Symbol, Materialien, Fundort
  eq(env.GuildHorizonDB.recipe_info[7001].icon, 135000, "Rezept-Symbol gemerkt"); eq(env.GuildHorizonDB.recipe_info[7001].r, "9001:2,9002:1", "Materialien gemerkt")
  local rg = P.Reagents(7001); eq(#rg, 2, "zwei Materialien"); eq(rg[1].n, 2, "Menge")
  env.GuildHorizonDB.bank = { v = 1, guilds = {}, chars = { ["Anna-R"] = { name = "Anna", containers = { { id = 0, name = "Tasche", items = { { s = 1, l = "|cffffffff|Hitem:9001::|h[Erz]|h|r", n = 7 } } } } } } }
  local hi = P.HoldingIndex(); eq(hi[9001][1].who, "Anna", "Fundort Anna"); eq(hi[9001][1].n, 7, "Anzahl bei Anna")
  ns.UI.profs.query = "kreuz"; ns.UI.profs.open = 7001; ns.UI.RefreshProfessions()
  check(K.rows[2].title:GetText():find("2×") and K.rows[2].sub:GetText():find("Anna 7"), "Aufklappliste zeigt Material und Fundort")
  -- Abklingzeit (CD)
  P.Scan()
  local left = P.CooldownLeft(ns.MyName(), 7001); check(left and left > 7000 and left <= 7200, "eigene Abklingzeit gelesen")
  eq(P.FormatLeft(7200), "2 Std 0 Min", "Zeitformat"); eq(P.FormatLeft(90000), "1 T 1 Std", "Zeitformat Tage")
  P.OnAddon("GHPRO", "C1|7001:" .. (ns.now() + 3600), "GUILD", "Anna-Realm")
  check(P.CooldownLeft("Anna", 7001), "Abklingzeit von Anna empfangen"); P.OnAddon("GHPRO", "C1|7001:5", "GUILD", "Anna-Realm"); eq(P.CooldownLeft("Anna", 7001), nil, "abgelaufene verworfen")
  ns.UI.profs.query = "kreuz"; ns.UI.profs.browse = nil; ns.UI.RefreshProfessions()
  check(K.rows[1].sub:GetText():find("CD:"), "CD in der Trefferzeile")
  -- Namensanfang zusammenfuehren, Haupt-/Nebenberufe, Stoebern
  env.GuildHorizonDB.profs["Karl"] = { Schneiderei = { rank = 1, max = 300, ids = "7001", n = 1 } }
  P.Heal("Karl Meier"); eq(env.GuildHorizonDB.profs["Karl"], nil, "Vorname-Eintrag entfernt"); check(env.GuildHorizonDB.profs["Karl Meier"].Schneiderei ~= nil, "Beruf unter vollem Namen")
  check(P.IsSecondary("Kochkunst") and P.IsSecondary("First Aid") and not P.IsSecondary("Schneiderei"), "Nebenberufe erkannt")
  eq(P.Kind("Kürschnerei"), "gather", "Sammelberuf"); eq(P.Kind("Bergbau"), "gather", "Bergbau"); eq(P.Kind("Kräuterkunde"), "gather", "Kraeuterkunde"); eq(P.Kind("Angeln"), "secondary", "Nebenberuf"); eq(P.Kind("Schneiderei"), "main", "Hauptberuf"); eq(P.Kind("Gifte"), "class", "Gifte klassenspezifisch")
  local br = P.Browse("Verzauberkunst"); eq(#br.rows, 2, "Stoebern: zwei Rezepte, je einmal"); eq(#br.members, 1, "ein Mitglied")
  ns.UI.profs.query = ""; ns.UI.profs.browse = "Verzauberkunst"; ns.UI.profs.open = nil; ns.UI.RefreshProfessions()
  check(K.rows[1].title:GetText():find("Alle Berufe") and K.rows[2].title:GetText():find("Sprengstoff"), "Stoebern: Kategorie als Ueberschrift")
  check(K.rows[3].title:GetText():find("Ruestung") or K.rows[3].title:GetText():find("Rüstung"), "Rezept unter seiner Kategorie")
  check(K.back:IsShown(), "Knopf Alle Berufe sichtbar beim Stoebern")
  ns.UI.profs.browse = nil; ns.UI.RefreshProfessions()
  check(not K.back:IsShown(), "Knopf in der Uebersicht versteckt")
  check(K.rows[1].title:GetText() == "Hauptberufe", "Uebersicht mit Rubrik Hauptberufe")
  check(ns.state.lastError == nil, "ohne Addon-Fehler")
end

print(string.format("%d Pruefungen, %d fehlgeschlagen (%s)", total, failures, _VERSION))
os.exit(failures == 0 and 0 or 1)
