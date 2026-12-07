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

-- 0.21.0: Schnittstelle GuildHorizonAPI, Modul-Knopf und Zusatz-Addon GuildHorizon_RaidCoverage
do
  local toc = io.open("GuildHorizon_RaidCoverage/GuildHorizon_RaidCoverage.toc"):read("*a")
  check(toc:find("## Dependencies: GuildHorizon\n", 1, true), "RaidCoverage: Pflicht-Abhaengigkeit GuildHorizon in der .toc")
  check(toc:find("## LoadOnDemand: 1", 1, true), "RaidCoverage: LoadOnDemand")
  check(toc:find("Media\\logo", 1, true) and io.open("GuildHorizon_RaidCoverage/Media/logo.tga") ~= nil, "RaidCoverage: Logo vorhanden")
  local rcver = toc:match("## Version:%s*(%S+)")
  local members = { H.roster_row("Glorius Gotteskeule", { class = "PALADIN", level = 60 }), H.roster_row("Dora Druid", { class = "DRUID", level = 60 }),
                    H.roster_row("Dino Druid", { class = "DRUID", level = 45 }), H.roster_row("Pia Priest", { class = "PRIEST", level = 58 }),
                    H.roster_row("Mia Mage", { class = "MAGE", level = 60 }), H.roster_row("Wolf Warrior", { class = "WARRIOR", level = 60 }) }
  local env, ns = fresh({ members = members })
  local loaded, rcns = {}, nil
  env.GetAddOnInfo = function(name) return name, "T", "", true, "DEMAND_LOADED" end
  env.IsAddOnLoaded = function(name) return loaded[name] == true end
  env.LoadAddOn = function(name)
    loaded[name] = true
    rcns = H.load_module(env, ".", name, "GuildHorizonRaidCoverageDB", nil)
    return true
  end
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
  check(loaded.GuildHorizon_RaidCoverage and rcns, "Knopf laedt das Zusatz-Addon")
  eq(btn.label:GetText(), "RaidCoverage öffnen", "Knopf: oeffnen")
  check(env.GuildHorizonDB.settings.rc_autoload == true, "Autoload nach erstem Laden gemerkt")
  local RC = rcns
  check(not RC.blocked and RC.UI.frame and RC.UI.frame:IsShown(), "RaidCoverage-Fenster ist offen")
  eq(RC.VERSION, rcver, "RaidCoverage: .toc-Version == Code-Version")
  -- Planer: Auswahl ueber die Oberflaeche
  local plan = RC.Plan(); eq(plan.size, 40, "Standard: 40 Spieler")
  RC.UI.slots[1]:Click("LeftButton")
  local pop = RC.UI.frame and true
  RC.UI.slots[1].scripts.OnClick(RC.UI.slots[1], "LeftButton")
  RC.UI.slots[3].scripts.OnClick(RC.UI.slots[3], "RightButton"); check(plan.slots[3] == nil, "Rechtsklick auf leeren Platz ohne Fehler")
  RC.Planner.Set(plan, 1, "DRUID", "Dora Druid", "resto")
  RC.Planner.Set(plan, 2, "PALADIN", "Glorius Gotteskeule", "prot")
  RC.Planner.Set(plan, 6, "WARRIOR", nil, "prot")
  RC.UI.Refresh()
  check(RC.UI.slots[1].label:GetText() == "Dora Druid", "Platz 1 zeigt den Namen"); eq(RC.UI.slots[6].label:GetText(), "Krieger", "Platzhalter zeigt die Klasse")
  eq(RC.UI.result.roles.heal, 1, "Rollen: 1 Heiler"); eq(RC.UI.result.roles.tank, 2, "Rollen: 2 Tanks")
  -- Mitglied per Auswahl einsetzen
  RC.UI.OpenPicker(8)
  check(RC.UI.scanBtn ~= nil and RC.UI.scanBtn.label:GetText() == "Gruppe einlesen", "Knopf „Gruppe einlesen“ vorhanden")
  env.UnitName = function(u) if u == "player" then return "Ich" end end
  check(RC.UI.ScanGroup() == false and plan.slots[1] ~= nil, "ohne Gruppe: Plan bleibt (erst Bestaetigung, dann Hinweis)")
  check(RC.UI.ScanGroup() == false and plan.slots[1] ~= nil, "Bestaetigt, aber keine Gruppe: Plan bleibt erhalten")
  local pty = { player = { "Ich", "MAGE" }, party1 = { "Pit", "PRIEST" } }
  env.UnitName = function(u) return pty[u] and pty[u][1] end
  env.UnitClass = function(u) local q = pty[u]; if not q then return nil end return q[2], q[2] end
  RC.UI.ScanGroup(); check(RC.UI.ScanGroup() == true, "Gruppe eingelesen nach Bestaetigung")
  eq(plan.slots[1].name, "Ich", "Plan ersetzt: Platz 1"); check(plan.slots[3] == nil, "alter Plan entfernt"); eq(plan.size, 5, "5er-Plan")
  local list = RC.UI.RosterFor("DRUID"); eq(#list, 2, "Auswahl: 2 Druiden"); eq(list[1].name, "Dora Druid", "nach Stufe sortiert")
  RC.UI.frame.scripts.OnUpdate(RC.UI.frame, 3)
  check(ns.state.lastError == nil, "ohne Addon-Fehler im Gildenaddon")
  -- ohne Gildenaddon: kein Start
  local env2 = H.new_env({ members = members })
  local rcns2 = H.load_module(env2, ".", "GuildHorizon_RaidCoverage", "GuildHorizonRaidCoverageDB", nil)
  check(rcns2.blocked == true, "RaidCoverage ohne GuildHorizon: inaktiv")
  check(env2.printed[1] and env2.printed[1]:find("GuildHorizon fehlt", 1, true), "RaidCoverage ohne GuildHorizon: Hinweis")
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
end

-- RaidCoverage 0.2.0: aktuelle Gruppe/Raid einlesen
do
  local env, ns = fresh()
  local RC = H.load_module(env, ".", "GuildHorizon_RaidCoverage", "GuildHorizonRaidCoverageDB", nil)
  local S = RC.Scan
  check(S ~= nil, "Scan geladen")
  env.UnitName = function(u) if u == "player" then return "Ich" end end   -- allein; der Standard-Mock liefert sonst fuer jede Einheit einen Namen
  local m0, mode0 = S.Read(); eq(#m0, 0, "ohne Gruppe: nichts gelesen"); eq(mode0, nil, "ohne Gruppe: kein Modus")
  local raid = { { "Anna-Realm", 1, 60, "DRUID" }, { "Bob", 1, 60, "PRIEST" }, { "Cid", 3, 59, "WARRIOR" }, { "Dan", 7, 60, "MAGE" }, { "Eva", 3, 60, "UNBEKANNT" } }
  env.GetRaidRosterInfo = function(i) local r = raid[i]; if not r then return nil end return r[1], 0, r[2], r[3], r[4], r[4] end
  local m, mode, skipped = S.Read()
  eq(mode, "raid", "Raid erkannt"); eq(#m, 4, "4 Spieler mit bekannter Klasse"); eq(skipped, 1, "1 Spieler ohne bekannte Klasse"); eq(m[1].name, "Anna", "Realm-Zusatz entfernt")
  eq(S.SizeFor(m), 40, "Gruppe 7 -> 40er-Plan")
  local plan = RC.Planner.New(10)
  RC.Planner.Set(plan, 2, "ROGUE", "Alt")
  local n = S.Apply(plan, m, { Bob = "disc" })
  eq(n, 4, "4 eingesetzt"); eq(plan.size, 40, "Plangroesse angepasst"); check(plan.slots[2] and plan.slots[2].name == "Bob", "Bob an Platz 2 (Gruppe 1)")
  eq(plan.slots[2].spec, "disc", "bekannte Skillung uebernommen"); eq(plan.slots[11].name, "Cid", "Gruppe 3 beginnt bei Platz 11"); eq(plan.slots[31].name, "Dan", "Gruppe 7 beginnt bei Platz 31")
  check(plan.slots[1].name == "Anna" and plan.slots[1].spec == nil, "Skillung sonst offen")
  -- 5er-Gruppe ueber Einheiten
  env.GetRaidRosterInfo = nil
  local party = { player = { "Ich", "PALADIN" }, party1 = { "Pit", "PRIEST" }, party2 = { "Pam", "ROGUE" } }
  env.UnitName = function(u) return party[u] and party[u][1] end
  env.UnitClass = function(u) local p = party[u]; if not p then return nil end return p[2], p[2] end
  local pm, pmode = S.Read(); eq(pmode, "party", "5er-Gruppe erkannt"); eq(#pm, 3, "3 Spieler"); eq(S.SizeFor(pm), 5, "5er-Plan")
  party.party1, party.party2 = nil, nil
  eq(#S.Read(), 0, "allein = keine Gruppe")
end

-- RaidCoverage: Planer-Logik
do
  local env, ns = fresh()
  local RC = H.load_module(env, ".", "GuildHorizon_RaidCoverage", "GuildHorizonRaidCoverageDB", nil)
  local env0 = nil
  -- Ohne API wuerde RC blocken; die Logik-Dateien (Data/Planner) laufen trotzdem
  check(RC.Planner ~= nil and #RC.EFFECTS > 40, "Planer und Daten geladen")
  local P = RC.Planner
  -- jede Skillung/Spec-Referenz in den Daten ist gueltig, Pools existieren
  for _, e in ipairs(RC.EFFECTS) do
    for _, f in ipairs(e.from) do
      check(RC.CLASS_BY_ID[f.class] ~= nil, e.id .. ": Klasse gueltig")
      for _, sp in ipairs(f.specs or {}) do check(RC.SPEC_BY_ID[f.class][sp] ~= nil, e.id .. ": Skillung " .. sp .. " gueltig") end
    end
    if e.pool then check(RC.POOLS[e.pool] and RC.POOLS[e.pool].class == e.from[1].class, e.id .. ": Pool passt zur Klasse") end
  end
  local plan = P.New(40)
  local R = P.Evaluate(plan)
  eq(R.total, 0, "leerer Plan"); eq(R.score, 0, "Wertung 0 ohne Spieler"); eq(R.effects.motw.status, "missing", "ohne Druide fehlt Mal der Wildnis")
  P.Set(plan, 1, "DRUID", "A", "feral_dps"); P.Set(plan, 2, "PRIEST", "B", "disc"); P.Set(plan, 3, "MAGE", "C")
  P.Set(plan, 6, "PALADIN", "D", "prot"); P.Set(plan, 7, "PALADIN", "E", "holy"); P.Set(plan, 11, "SHAMAN", "F"); P.Set(plan, 12, "WARRIOR", "G", "arms")
  R = P.Evaluate(plan)
  eq(R.effects.motw.status, "ok", "Druide: Mal der Wildnis"); eq(R.effects.fort.status, "ok", "Priester: Seelenstaerke"); eq(R.effects.spirit.status, "ok", "Disziplin: Goettlicher Wille")
  eq(R.effects.b_wisdom.status, "ok", "2 Paladine: erster Segen"); eq(R.effects.b_might.status, "ok", "2 Paladine: zweiter Segen")
  eq(R.effects.b_kings.status, "full", "Koenige: alle Segen-Plaetze belegt"); eq(R.effects.b_salv.status, "full", "Rettung: kein Platz mehr")
  eq(R.effects.a_devo.status, "partial", "Aura nur in Gruppe 2 (Paladine in Gruppe 2), Gruppe 1 ohne"); check(R.effects.a_devo.groups[2] == "ok" and R.effects.a_devo.groups[1] == "missing", "Aura je Gruppe")
  eq(R.effects.t_str.status, "partial", "Totem nur in der Gruppe mit Schamane"); eq(R.effects.t_mana.groups[3], "ok", "Gruppe 3: Manaquelle")
  eq(R.effects.t_heal.groups[3], "full", "ein Schamane = ein Totem je Element"); eq(R.effects.t_tide.groups[3], "full", "Manaflut: Wassertotem schon belegt")
  eq(R.effects.d_sunder.status, "ok", "Krieger: Ruestung zerreissen"); eq(R.effects.d_scorch.status, "maybe", "Magier ohne Skillung: Versengen unsicher")
  eq(R.effects.c_elem.status, "missing", "kein Hexer: Fluch fehlt")
  eq(R.roles.unknown, 2, "ohne Skillung gezaehlt (Magier, Schamane)"); eq(R.roles.tank, 1, "ein Tank (Paladin Schutz)")
  check(R.score > 0 and R.score < 100, "Wertung zwischen 0 und 100")
  -- Skillung offen -> maybe
  P.Set(plan, 13, "PALADIN", "H2"); P.Set(plan, 14, "PALADIN", "H3")
  R = P.Evaluate(plan); eq(R.effects.b_kings.status, "ok", "mit 4 Paladinen: Koenige (Schutz vorhanden)")
  local p2 = P.New(10); P.Set(p2, 1, "PRIEST", "X"); R = P.Evaluate(p2); eq(R.effects.spirit.status, "maybe", "Priester ohne Skillung: Goettlicher Wille unsicher")
  -- Groesse und Mitglied nur einmal
  P.Set(plan, 20, "DRUID", "A", "balance"); check(plan.slots[1] == nil and plan.slots[20].name == "A", "Mitglied wechselt den Platz")
  plan.size = 5; R = P.Evaluate(plan); eq(R.ngroups, 1, "5 Spieler: 1 Gruppe"); eq(R.total, 2, "nur Plaetze 1-5 zaehlen (Priester, Magier; Druide wanderte auf Platz 20)")
  local bad = P.Sanitize({ size = 7, slots = { [1] = { class = "NOPE" }, [2] = { class = "DRUID", spec = "xx", name = "Z" }, [3] = "x" } })
  eq(bad.size, 40, "ungueltige Groesse -> 40"); check(bad.slots[1] == nil and bad.slots[2].spec == nil and bad.slots[3] == nil, "Sanitize verwirft Unsinn")
  check(P.ProviderText(RC.EFFECT_BY_ID.lotp):find("Druide", 1, true) ~= nil, "Anbietertext")
end

print(string.format("%d Pruefungen, %d fehlgeschlagen (%s)", total, failures, _VERSION))
os.exit(failures == 0 and 0 or 1)
