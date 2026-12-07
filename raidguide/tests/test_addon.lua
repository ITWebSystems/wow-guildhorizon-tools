-- Ausfuehren: ./run-tests.sh (Tools-Repo), das aus dem Staging-Ordner ../_stage startet (siehe stage.sh)
-- Mock-Tests dieses Zusatz-Addons. Sie laden zusaetzlich das Hauptaddon GuildHorizon (Pflicht-Abhaengigkeit) aus einem Checkout von
-- ITWebSystems/wow-guildhorizon-addon: Pfad per Umgebungsvariable GH_MAIN, sonst . (Staging-Ordner, siehe stage.sh).
-- KEIN Ersatz fuer In-Game-Tests (siehe docs/manual-test-checklist.md).
local SCRIPT_DIR = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
package.path = SCRIPT_DIR .. "/?.lua;" .. package.path
local H = require("harness")
local MAIN
for _, c in ipairs({ os.getenv("GH_MAIN") or "", ".", "../_stage" }) do
  if c and c ~= "" then local f = io.open(c .. "/GuildHorizon/GuildHorizon.toc"); if f then f:close(); MAIN = c; break end end
end
assert(MAIN, "Hauptaddon nicht gefunden: GH_MAIN=<Pfad zum Checkout von wow-guildhorizon-addon> setzen")
H.MAIN = MAIN
local failures, total = 0, 0
local function check(cond, msg)
  total = total + 1
  if not cond then failures = failures + 1; print("FAIL: " .. msg) end
end
local function eq(a, b, msg) check(a == b, msg .. " (erwartet " .. tostring(b) .. ", war " .. tostring(a) .. ")") end
local function fresh(opts, saved)
  local env = H.new_env(opts)
  local ns = H.load_addon(env, MAIN, saved)
  return env, ns
end
local function last_print(env) return env.printed[#env.printed] or "" end
local function all_print(env) return table.concat(env.printed, "\n") end

-- 0.22.0: Zusatz-Addon GuildHorizon_RaidGuide (Onyxia-Animation, Job je Klasse)
do
  local toc = io.open("GuildHorizon_RaidGuide/GuildHorizon_RaidGuide.toc"):read("*a")
  check(toc:find("## Dependencies: GuildHorizon\n", 1, true), "RaidGuide: Pflicht-Abhaengigkeit GuildHorizon in der .toc")
  check(toc:find("## LoadOnDemand: 1", 1, true), "RaidGuide: LoadOnDemand")
  check(toc:find("Media\\logo", 1, true) and io.open("GuildHorizon_RaidGuide/Media/logo.tga") ~= nil, "RaidGuide: Logo vorhanden")
  local rgver = toc:match("## Version:%s*(%S+)")
  check(io.open("GuildHorizon_RaidGuide/Media/lair.tga") ~= nil, "RaidGuide: Karte von Onyxias Hort vorhanden")
  local members = { H.roster_row("Glorius Gotteskeule", { class = "PALADIN", level = 60 }), H.roster_row("Dora Druid", { class = "DRUID", level = 60 }),
                    H.roster_row("Pia Priest", { class = "PRIEST", level = 58 }), H.roster_row("Mia Mage", { class = "MAGE", level = 60 }),
                    H.roster_row("Wolf Warrior", { class = "WARRIOR", level = 60 }) }
  local env, ns = fresh({ members = members })
  local loaded, rg = {}, nil
  env.GetAddOnInfo = function(name) return name, "T", "", true, "DEMAND_LOADED" end
  env.IsAddOnLoaded = function(name) return loaded[name] == true end
  env.LoadAddOn = function(name)
    loaded[name] = true
    if name == "GuildHorizon_RaidGuide" then rg = H.load_module(env, ".", name, "GuildHorizonRaidGuideDB", nil) end
    return true
  end
  H.login(env, ns)
  ns.UI.Refresh()
  env.SlashCmdList.GUILDHORIZON("show")
  ns.UI.Refresh()
  local btn = ns.UI.w.btnRG
  check(btn ~= nil, "RaidGuide: Knopf in der Kopfzeile"); eq(btn.label:GetText(), "RaidGuide laden", "RaidGuide-Knopf: laden")
  eq(ns.UI.w.btnRC.label:GetText(), "RaidCoverage laden", "RaidCoverage-Knopf unveraendert")
  btn:Click()
  check(loaded.GuildHorizon_RaidGuide and rg, "Knopf laedt RaidGuide")
  eq(btn.label:GetText(), "RaidGuide öffnen", "RaidGuide-Knopf: oeffnen")
  check(env.GuildHorizonDB.settings.rg_autoload == true, "RaidGuide: Autoload gemerkt")
  check(not rg.blocked and rg.UI.frame and rg.UI.frame:IsShown(), "RaidGuide-Fenster ist offen")
  eq(rg.VERSION, rgver, "RaidGuide: .toc-Version == Code-Version")
  eq(env.GuildHorizonAPI.GetModule("raidguide").name, "RaidGuide", "Modul angemeldet")
  eq(ns.Modules.ButtonLabel("raidguide"), "RaidGuide öffnen", "ButtonLabel je Modul")

  -- Klassen -> Jobs (Zuordnung der Quellseite: tank/healer/melee/ranged, Tank zaehlt als Main- und Whelp-Tank)
  local function jobs(c) return table.concat(rg.CLASS_JOBS[c], ",") end
  eq(jobs("MAGE"), "ranged", "Magier: Fernkampf"); eq(jobs("WARLOCK"), "ranged", "Hexer: Fernkampf"); eq(jobs("ROGUE"), "melee", "Schurke: Nahkampf")
  eq(jobs("HUNTER"), "melee,ranged", "Jaeger"); eq(jobs("PRIEST"), "ranged,healer", "Priester")
  eq(jobs("SHAMAN"), "melee,ranged,healer", "Schamane"); eq(jobs("WARRIOR"), "maintank,whelptank,melee", "Krieger")
  eq(jobs("PALADIN"), "maintank,whelptank,melee,healer", "Paladin"); eq(jobs("DRUID"), "maintank,whelptank,melee,ranged,healer", "Druide: alle fuenf")
  eq(#rg.JOB_CLASSES.healer, 4, "Heiler: Paladin, Priester, Schamane, Druide"); eq(rg.DefaultJob("MAGE"), "ranged", "Standardjob Magier")
  eq(rg.DefaultJob("WARRIOR"), "melee", "Standardjob Krieger (Nahkampf vor Tank)")
  -- Bossdaten vollstaendig
  local b = rg.BOSSES.onyxia
  eq(#b.phases, 4, "4 Phasen"); eq(b.phases[1].t0, 0, "Phasen beginnen bei 0"); eq(b.phases[4].t1, b.duration, "Phasen enden bei der Dauer")
  for i = 2, 4 do eq(b.phases[i].t0, b.phases[i - 1].t1, "Phasen lueckenlos " .. i) end
  for _, j in ipairs(rg.JOBS) do
    local d = b.jobs[j.id]
    check(d ~= nil, "Aufgaben fuer " .. j.id)
    for _, p in ipairs(b.phases) do check(type(d[p.id]) == "string" and #d[p.id] > 5, j.id .. ": Aufgabe in " .. p.id) end
    check(#d.killers == 3, j.id .. ": drei Todesursachen")
    for _, k in ipairs(d.killers) do check(rg.AbilityInfo(b, k.name) ~= nil, j.id .. ": Faehigkeit " .. k.name .. " beschrieben") end
  end
  eq(b.players, 40, "40 Spieler")

  -- Szene: Schluesselpunkte sortiert, Positionen gueltig, Gefahrenflaechen sinnvoll
  local Sc = rg.Scene
  for _, e in ipairs(Sc.ENTITIES) do
    for i = 2, #e.key do check(e.key[i][1] >= e.key[i - 1][1], e.id .. ": Zeiten sortiert " .. i) end
  end
  local okpos = true
  for t = 0, 30, 0.25 do
    for _, e in ipairs(Sc.ENTITIES) do
      local x, y, a = Sc.State(e, t)
      if not (x == x and y == y and x >= 0 and x <= 1 and y >= 0 and y <= 1 and a >= 0 and a <= 1) then okpos = false end
    end
  end
  check(okpos, "alle Positionen und Deckkraefte in 0..1, kein NaN")
  local function raidx(t) local m = 1; for _, e in ipairs(Sc.ENTITIES) do if e.kind == "raid" then local x = Sc.State(e, t); m = math.min(m, math.abs(x - 0.5)) end end; return m end
  check(raidx(18) > 0.07, "Deep Breath (17-19 s): niemand steht in der Linie")
  local x1, y1 = Sc.State(Sc.BY_ID.maintank1, 0); check(y1 > 0.9, "Main-Tank startet an der Tuer")
  local x2, y2 = Sc.State(Sc.BY_ID.maintank1, 6); check(y2 < 0.15 and math.abs(x2 - 0.5) < 0.05, "Main-Tank steht in Phase 1 vor dem Boss an der Rueckwand")
  local bx, by = Sc.State(Sc.BY_ID.boss, 5); check(by > y2 and by < 0.4, "Boss steht hinter dem Main-Tank")
  check(Sc.BossAir(15) and not Sc.BossAir(5) and not Sc.BossAir(25), "Boss in der Luft nur in Phase 2")
  local function ov(t) local ids = {}; for _, o in ipairs(Sc.Overlays(t)) do ids[o.id] = true end; return ids end
  check(ov(6).front and ov(6).tail and not ov(6).breath, "Phase 1: Front und Schwanz")
  check(ov(18).breath and not ov(18).front, "Deep Breath: Linie, keine Bodenzonen")
  check(ov(26).crack1 and ov(26).front, "Eruption: Risse (Boss wieder am Boden)"); check(next(ov(1)) == nil, "Pull: keine Flaechen")
  eq(Sc.Banner(17), "Deep Breath", "Ereignisname bei 17 s"); eq(Sc.Banner(5), nil, "kein Ereignisname bei 5 s")
  check(Sc.Ring(15.5) ~= nil and Sc.Ring(10) == nil, "Feuerball-Ring nur um 15 s")
  eq(Sc.PhaseAt(b, 0), 1, "Phase bei 0 s"); eq(Sc.PhaseAt(b, 12), 3, "Phase bei 12 s"); eq(Sc.PhaseAt(b, 30), 4, "Phase bei 30 s")
  eq(Sc.Clock(17.4), "0:17", "Uhr"); eq(Sc.YouId("ranged"), "ranged1", "Du = erste Figur des Jobs"); eq(Sc.YouId("nix"), nil, "kein Job, keine Figur")

  -- Oberflaeche
  local S = rg.UI
  local db = rg.DB()
  eq(db.class, "PALADIN", "Standard: Klasse des eigenen Charakters"); eq(db.job, "melee", "Standard: Standardjob der Klasse")
  eq(S.mapTex.texture, "Interface\\AddOns\\GuildHorizon_RaidGuide\\Media\\lair", "Karte als Hintergrund der Buehne")
  S.Seek(17); check(S.abil:GetText():find("Fireball", 1, true) ~= nil and S.abil:GetText():find("Deep Breath", 1, true) ~= nil, "linke Spalte nennt die Faehigkeiten der Phase")
  S.Select("WARRIOR"); eq(db.job, "melee", "Klassenwahl setzt Standardjob"); S.Select("WARRIOR", "maintank"); eq(db.job, "maintank", "Job waehlen")
  S.Select("MAGE", "healer"); eq(db.job, "ranged", "unpassender Job -> Standardjob")
  check(rg.Select("NOPE") == nil, "unbekannte Klasse ignoriert")
  S.Select("DRUID", "healer")
  local n = 0; for _, jb in ipairs(S.jobBtns) do if jb:IsShown() then n = n + 1 end end
  eq(n, 5, "Druide: fuenf Jobknoepfe"); S.Select("MAGE"); n = 0; for _, jb in ipairs(S.jobBtns) do if jb:IsShown() then n = n + 1 end end; eq(n, 1, "Magier: ein Jobknopf")
  check(S.blocks[1].body:GetText():find("Wait", 1, true) == nil and #S.blocks[1].body:GetText() > 5, "Aufgabentext vorhanden (deutsch)")
  -- Abspielen: Zeit laeuft, Phase wechselt, am Ende Stopp
  S.Restart(); eq(S.playing, true, "Abspielen laeuft"); eq(S.phase, 1, "Phase 1 am Anfang")
  S.frame.scripts.OnUpdate(S.frame, 5); check(S.t > 4.9 and S.t < 5.1, "Zeit laeuft (5 s)"); eq(S.phase, 2, "Phase 2 bei 5 s")
  S.frame.scripts.OnUpdate(S.frame, 0.5); check(S.hl[2] and S.hl[2] > 0, "Hervorhebung der Phasenkarte blendet ein")
  S.Seek(15.5); eq(S.phase, 3, "Springen: Phase 3"); check(S.fire:IsShown(), "Feuerball-Ring sichtbar bei 15,5 s"); eq(S.banner:GetText():lower(), "fireball", "Ereignisname sichtbar")
  S.SetSpeed(2); S.Seek(10); S.frame.scripts.OnUpdate(S.frame, 1); check(S.t > 11.9 and S.t < 12.1, "Tempo 2x")
  S.frame.scripts.OnUpdate(S.frame, 100); eq(S.t, 30, "Ende der Zeitleiste"); eq(S.playing, false, "am Ende Pause"); eq(S.playBtn.label:GetText(), "Nochmal", "Knopf: Nochmal")
  S.Play(); eq(S.t < 1 and S.playing, true, "Nochmal startet von vorn")
  S.Pause(); eq(S.playBtn.label:GetText(), "Abspielen", "Knopf: Abspielen")
  -- Du-Markierung folgt dem eigenen Job
  S.Select("MAGE"); S.Seek(7)
  check(S.ring:IsShown() and S.you:IsShown(), "Du-Ring sichtbar")
  -- Reiter Klassen und Gilde
  S.SetTab("classes")
  check(S.pageClasses:IsShown() and not S.pageJob:IsShown(), "Reiter Klassen")
  eq(S.matrix[4].count:GetText(), "1", "Gilde: 1 Paladin (Zeile Paladin)")
  check(S.jobCount[5]:GetText():find("Heiler: 3 Mitglieder", 1, true) ~= nil, "Gilde: 3 Heiler moeglich (Paladin, Druide, Priester)")
  check(S.utilLines[1]:GetText():find("Fear Ward (Priester): 1", 1, true) ~= nil, "Fear Ward: 1 Priester")
  check(S.utilLines[2]:GetText():find("Tremor Totem (Schamane): 0", 1, true) ~= nil, "Tremor Totem: 0 Schamanen")
  S.matrix[5].scripts.OnClick(S.matrix[5]); eq(db.class, "PRIEST", "Klick auf Klassenzeile waehlt die Klasse"); eq(db.tab, "job", "und wechselt zu Mein Job")
  S.SetTab("guild")
  local list = S.Members(); eq(#list, 5, "Gilde: 5 Mitglieder"); check(S.rows[1]:IsShown() and S.rows[5]:IsShown() and not S.rows[6]:IsShown(), "Gildenzeilen")
  S.rows[1].scripts.OnClick(S.rows[1]); eq(db.class, list[1].class, "Klick auf Mitglied waehlt dessen Klasse"); eq(S.forName, list[1].name, "Name gemerkt")
  check(S.jobSub:GetText():find(list[1].name, 1, true) ~= nil, "Untertitel nennt das Mitglied")
  -- Bereiche: Raids und Dungeons
  check(S.raidPane:IsShown() and not S.dunPane:IsShown(), "Standard: Bereich Raids"); eq(#S.raidBtns, 3, "Raid-Liste: Onyxia, Barrow Deeps, Hyjal Summit")
  S.SetMode("dungeons")
  check(S.dunPane:IsShown() and not S.raidPane:IsShown() and db.mode == "dungeons", "Bereich Dungeons sichtbar")
  local Du = rg.DUI
  eq(#Du.rows, 7, "Dungeon-Liste: 7 Eintraege"); check(Du.rows[5].sub:GetText():find("58–60", 1, true) ~= nil, "Scholomance: Stufe 58-60")
  check(Du.rows[1].sub:GetText():find("Keine Daten", 1, true) ~= nil, "Maraudon: Keine Daten")
  local d = rg.DungeonData("scholomance")
  check(d ~= nil and rg.DungeonData("maraudon") == nil and rg.DungeonData(nil) == nil, "Dungeon-Daten nur fuer Scholomance"); eq(d.updatedText, "8. November 2026", "Datum auf Deutsch")
  eq(#d.bosses, 14, "14 Bosse"); eq(#d.quests, 8, "8 Quests"); eq(d.min, 58, "Stufe 58"); eq(d.max, 60, "bis 60")
  local byId = {}; for _, it in ipairs(d.items) do byId[it.id] = it end
  local total = 0
  for _, g in ipairs(d.lootGroups) do for _, id in ipairs(g.items) do total = total + 1; check(byId[id] ~= nil, "Loot-Gegenstand bekannt " .. id) end end
  eq(total, 72, "72 Drops in der Loot-Tabelle"); eq(Du.total(d), 72, "Summe wie auf der Seite")
  for _, b in ipairs(d.bosses) do for _, id in ipairs(b.drops) do check(byId[id] ~= nil, "Boss-Drop bekannt " .. id) end; check(#b.tactic > 20, "Taktik " .. b.name) end
  -- Klassenzahlen der Quelle stimmen mit den Nutzbarkeitslisten ueberein
  for _, c in ipairs(rg.CLASSES) do
    local n = 0
    for _, g in ipairs(d.lootGroups) do for _, id in ipairs(g.items) do if rg.CanUse(byId[id], c.id) then n = n + 1 end end end
    eq(n, d.classCounts[string.lower(c.id)], "Loot nutzbar fuer " .. c.name)
  end
  check(rg.CanUse({}, "MAGE") and rg.CanUse({ usable = { "mage" } }, "MAGE") and not rg.CanUse({ usable = { "mage" } }, "DRUID"), "CanUse")
  for _, q in ipairs(d.quests) do
    check(#q.steps > 0 and #q.note > 10, "Quest hat Schritte: " .. q.name)
    for _, id in ipairs(q.rewards) do check(byId[id] ~= nil, "Quest-Belohnung bekannt " .. id) end
  end
  eq(#d.entrance.routes, 2, "Eingang: 2 Routen"); eq(#d.entrance.prep, 4, "4 Hinweise vor dem Losziehen"); eq(#d.unconfirmed, 3, "3 Hinweise 'Was sich aendern kann'")
  -- Kapitel Eingang
  eq(db.chapter, "entrance", "Standard-Kapitel Eingang"); Du.Refresh()
  check(Du.E.routes[1].body:GetText():find("Chillwind", 1, true) ~= nil and Du.E.routes[2].body:GetText():find("Undercity", 1, true) ~= nil, "Routen Allianz/Horde")
  check(Du.E.summary:GetText():find("69.1", 1, true) ~= nil, "Eingangskoordinaten")
  Du.esub = "prep"; Du.Refresh(); check(Du.E.prepPage:IsShown() and not Du.E.route:IsShown() and Du.E.prep[1].head:GetText():find("Skelettschl", 1, true) ~= nil, "Unterreiter Vorbereitung"); Du.esub = "route"; Du.Refresh()
  -- Bosse
  Du.SetChapter("bosses"); check(Du.pages.bosses:IsShown() and not Du.pages.entrance:IsShown(), "Kapitel Bosse")
  eq(Du.B.title:GetText():lower(), "blood steward of kirtonos", "Boss 1 gewaehlt"); eq(#Du.B.tactic:GetText() > 20, true, "Taktik angezeigt")
  Du.SelectBoss(14); eq(Du.B.title:GetText():lower(), "darkmaster gandling", "Gandling")
  check(Du.dropRows[6]:IsShown() and Du.B.pager.label:GetText() == "Seite 1/3", "17 Drops: 3 Seiten zu je 6"); Du.dropPage = 3; Du.Refresh(); check(Du.dropRows[5]:IsShown() and not Du.dropRows[6]:IsShown(), "Seite 3: 5 Drops")
  local lines = Du.ItemLines(Du.dropRows[1].it); check(#lines >= 5 and lines[#lines]:find("Gilde:", 1, true) ~= nil, "Gegenstands-Tooltip mit Gildenzahl")
  db.dclass = "MAGE"; Du.Refresh(); check(Du.B.total:GetText():find("für Magier", 1, true) ~= nil, "Boss-Seite: Zaehler fuer die gewaehlte Klasse"); db.dclass = nil
  Du.dropRows[1].scripts.OnEnter(Du.dropRows[1]); Du.dropRows[1].scripts.OnLeave(Du.dropRows[1])
  Du.bossRows[3].scripts.OnClick(Du.bossRows[3]); eq(Du.B.title:GetText():lower(), "jandice barov", "Klick auf Boss in der Liste"); check(Du.B.roles:GetText():find("Heiler", 1, true) ~= nil, "Rollenhinweis Heiler")
  -- Quests
  Du.SetChapter("quests"); eq(#(function() local n = {}; for _, r in ipairs(Du.questRows) do if r:IsShown() then n[#n + 1] = r end end; return n end)(), 8, "alle 8 Quests")
  Du.Q.fbtn[3].scripts.OnClick(Du.Q.fbtn[3]); eq(db.faction, "Horde", "Filter Horde"); local nq = 0; for _, r in ipairs(Du.questRows) do if r:IsShown() then nq = nq + 1 end end; eq(nq, 6, "Horde: 6 Quests (4 beide + 2 Horde)")
  Du.Q.fbtn[1].scripts.OnClick(Du.Q.fbtn[1]); eq(db.faction, nil, "Filter Alle")
  Du.questRows[6].scripts.OnClick(Du.questRows[6]); eq(Du.Q.title:GetText():lower(), "the key to scholomance", "Quest gewaehlt")
  check(Du.stepRows[1]:IsShown() and Du.Q.pager.label:GetText() == "Seite 1/3", "Schluessel-Quest: 9 Schritte, 3 Seiten zu je 3"); Du.stepPage = 3; Du.Refresh(); check(Du.stepRows[3]:IsShown(), "Seite 3: Schritte 7-9")
  check(Du.Q.giver:GetText():find("Annehmen bei", 1, true) ~= nil and Du.Q.reward:GetText():find("Belohnung", 1, true) ~= nil, "Geber und Belohnung")
  -- Loot
  Du.SetChapter("loot"); check(Du.pages.loot:IsShown(), "Kapitel Loot"); eq(Du.L.btn[1].count:GetText(), "72", "Alle: 72")
  Du.L.btn[2].scripts.OnClick(Du.L.btn[2]); eq(db.dclass, "DRUID", "Klassenfilter Druide"); eq(Du.L.btn[2].count:GetText(), "43", "Druide: 43 Drops")
  local shown = 0; for _, r in ipairs(Du.lootRows) do if r:IsShown() then shown = shown + 1 end end; eq(shown, 11, "volle Seite (11 Zeilen)")
  Du.L.btn[1].scripts.OnClick(Du.L.btn[1]); eq(db.dclass, nil, "Filter Alle")
  Du.lootPage = 2; Du.Refresh(); check(Du.lootRows[1]:IsShown(), "Loot Seite 2")
  -- Hinweise
  Du.SetChapter("notes"); check(Du.N.src:GetText():find("CC BY 4.0", 1, true) ~= nil and Du.N.src:GetText():find("Wowhead", 1, true) ~= nil, "Quellen und Lizenz")
  Du.nsub = "sources"; Du.Refresh(); check(Du.N.b:IsShown() and not Du.N.a:IsShown(), "Unterreiter Quellen"); Du.nsub = "notes"; Du.Refresh()
  check(Du.N.change:GetText():find("Classic", 1, true) ~= nil, "Hinweise zu Classic-Kaempfen"); check(Du.N.givers:GetText():find("Tirisfal", 1, true) ~= nil, "Questgeber nach Gebiet")
  -- Gegenstaende: echter Blizzard-Tooltip (SetHyperlink), Symbol, Shift-Klick
  Du.SetChapter("loot"); local row = Du.lootRows[2]; check(row.it and row.it.id, "Loot-Zeile hat Gegenstand")
  check(row.icon.texture ~= nil and tostring(row.icon.texture):find("Interface\\Icons\\", 1, true) ~= nil, "Gegenstandssymbol gesetzt")
  local cal = { lines = {} }
  env.GameTooltip = { SetOwner = function() cal.owner = true end, SetHyperlink = function(_, l) cal.link = l end, NumLines = function() return 4 end,
                      AddLine = function(_, t) cal.lines[#cal.lines + 1] = t end, Show = function() cal.shown = true end, Hide = function() cal.shown = false end, ClearLines = function() end }
  row.scripts.OnEnter(row)
  eq(cal.link, "item:" .. row.it.id, "Tooltip: SetHyperlink mit Gegenstands-ID"); check(cal.shown and Du.realTip == true, "echter Blizzard-Tooltip gezeigt")
  check(cal.lines[1] and cal.lines[1]:find("Gilde:", 1, true) ~= nil, "Gildenzeile unter dem Tooltip")
  row.scripts.OnLeave(row); check(cal.shown == false, "Tooltip wird ausgeblendet")
  env.GameTooltip = { SetOwner = function() end, SetHyperlink = function() error("unbekannter Gegenstand") end, AddLine = function() end, Show = function() end, Hide = function() end, ClearLines = function() end }
  row.scripts.OnEnter(row); check(Du.realTip == false, "Ersatz-Tooltip, wenn SetHyperlink scheitert")
  env.GameTooltip = { SetOwner = function() end, SetHyperlink = function() end, NumLines = function() return 0 end, AddLine = function() end, Show = function() end, Hide = function() end, ClearLines = function() end }
  row.scripts.OnEnter(row); check(Du.realTip == false, "Ersatz-Tooltip bei leerem Tooltip")
  local sent
  env.IsShiftKeyDown = function() return true end
  env.ChatEdit_InsertLink = function(l) sent = l; return true end
  Du.ClickItem(row.it); check(sent and sent:find("Hitem:" .. row.it.id, 1, true) ~= nil, "Shift-Klick fuegt den Link in den Chat ein")
  env.IsShiftKeyDown = function() return false end; sent = nil; Du.ClickItem(row.it); eq(sent, nil, "ohne Shift kein Link")
  check(env.GuildHorizonAPI.GetItemInfo(12345) == nil or type(env.GuildHorizonAPI.GetItemInfo(12345)) == "table", "API.GetItemInfo ohne Absturz")
  -- Dungeon ohne Daten
  Du.rows[1].scripts.OnClick(Du.rows[1]); eq(db.dungeon, "maraudon", "Maraudon gewaehlt"); check(Du.empty:IsShown() and not Du.pages.loot:IsShown(), "Hinweis: noch keine Daten")
  Du.rows[5].scripts.OnClick(Du.rows[5]); check(not Du.empty:IsShown() and Du.pages.loot:IsShown(), "Scholomance wieder da")
  S.frame.scripts.OnUpdate(S.frame, 1)
  S.SetMode("raids"); check(S.raidPane:IsShown() and not S.dunPane:IsShown(), "zurueck zu Raids")
  -- Befehl
  env.SlashCmdList.GUILDHORIZONRG("paladin"); eq(db.class, "PALADIN", "/ghrg paladin waehlt Klasse")
  env.SlashCmdList.GUILDHORIZONRG("dungeons"); check(db.mode == "dungeons" and S.frame:IsShown() and S.dunPane:IsShown(), "/ghrg dungeons oeffnet den Bereich")
  env.SlashCmdList.GUILDHORIZONRG("raids"); check(db.mode == "raids" and S.raidPane:IsShown(), "/ghrg raids")
  env.SlashCmdList.GUILDHORIZONRG(""); check(not S.frame:IsShown(), "/ghrg blendet aus")
  env.SlashCmdList.GUILDHORIZON("guide autoload off"); eq(env.GuildHorizonDB.settings.rg_autoload, false, "/gh guide autoload off")
  check(ns.state.lastError == nil, "RaidGuide: ohne Addon-Fehler im Gildenaddon")
  -- ohne Gildenaddon: kein Start
  local env2 = H.new_env({ members = members })
  local rg2 = H.load_module(env2, ".", "GuildHorizon_RaidGuide", "GuildHorizonRaidGuideDB", nil)
  check(rg2.blocked == true, "RaidGuide ohne GuildHorizon: inaktiv")
  check(env2.printed[1] and env2.printed[1]:find("GuildHorizon fehlt", 1, true), "RaidGuide ohne GuildHorizon: Hinweis")
end

print(string.format("%d Pruefungen, %d fehlgeschlagen (%s)", total, failures, _VERSION))
os.exit(failures == 0 and 0 or 1)
