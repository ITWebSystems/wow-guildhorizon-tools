-- Layout-Dump der Ingame-GUI (Mock) als JSON fuer tests/render_ui.py:  TAB=1..4 lua5.1 tests/dump_ui.lua > ui.json
local SCRIPT_DIR = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
package.path = SCRIPT_DIR .. "/?.lua;" .. package.path
local H = require("harness")
local members = {}
for i, c in ipairs({ "PALADIN", "DRUID", "DRUID", "PRIEST", "MAGE", "WARRIOR", "SHAMAN", "WARLOCK", "HUNTER", "ROGUE" }) do
  members[#members + 1] = H.roster_row("Spieler" .. i .. " Name", { class = c, level = 60 - i })
end
local env = H.new_env({ members = members })
local ns = H.load_addon(env, os.getenv("GH_MAIN") or "../wow-guildhorizon-addon")
H.login(env, ns)
-- Raid-Planer (Zusatz-Addon): Fenster mit Beispielplan; PICKER=1 zeigt zusaetzlich die Auswahl
local rc = H.load_module(env, ".", "GuildHorizon_RaidCoverage", "GuildHorizonRaidCoverageDB", nil)
local P = rc.Planner
local plan = rc.Plan()
P.Set(plan, 1, "WARRIOR", "Spieler6 Name", "prot"); P.Set(plan, 2, "PRIEST", "Spieler4 Name", "disc"); P.Set(plan, 3, "MAGE", "Spieler5 Name", "fire")
P.Set(plan, 4, "ROGUE", "Spieler10 Name", "combat"); P.Set(plan, 5, "DRUID", "Spieler2 Name", "resto")
P.Set(plan, 6, "SHAMAN", nil, "enh"); P.Set(plan, 7, "WARLOCK", "Spieler8 Name", "destro"); P.Set(plan, 8, "HUNTER", nil)
P.Set(plan, 11, "PALADIN", "Spieler1 Name", "prot"); P.Set(plan, 12, "DRUID", "Spieler3 Name", "feral_dps")
rc.UI.cat = os.getenv("CAT") or "raid"
rc.UI.Show()
if os.getenv("PICKER") then rc.UI.OpenPicker(9); local pop = rc.UI.Picker(); pop.class = "DRUID"; pop.spec = "resto"; rc.UI.Refresh() end
local ids, list = {}, {}
for i, w in ipairs(env.widgets) do ids[w] = i end
local function q(s) return '"' .. tostring(s):gsub('\\', '\\\\'):gsub('"', '\\"'):gsub("\n", "\\n") .. '"' end
for i, w in ipairs(env.widgets) do
  local pts = {}
  for _, p in ipairs(rawget(w, "points") or {}) do
    local rel = type(p[2]) == "table" and ids[p[2]] or "null"
    pts[#pts + 1] = string.format('["%s",%s,"%s",%s,%s]', p[1], rel, type(p[2]) == "table" and tostring(p[3]) or tostring(p[2]), tonumber(p[4]) or 0, tonumber(p[5]) or 0)
  end
  local c = rawget(w, "color"); local tc = rawget(w, "textcolor"); local vx = rawget(w, "vertex")
  list[#list + 1] = string.format('{"id":%d,"kind":"%s","parent":%s,"w":%s,"h":%s,"shown":%s,"text":%s,"fs":%s,"color":%s,"tcolor":%s,"layer":%s,"tex":%s,"vtx":%s,"points":[%s]}',
    i, w.kind, ids[w.parent] or "null", tostring(rawget(w, "w") or "null"), tostring(rawget(w, "h") or "null"), tostring(w.shown ~= false),
    rawget(w, "text") and q(w.text) or "null", tostring(rawget(w, "fontsize") or "null"),
    c and string.format("[%s,%s,%s,%s]", c[1], c[2], c[3], c[4] or 1) or "null",
    tc and string.format("[%s,%s,%s]", tc[1], tc[2], tc[3]) or "null", rawget(w, "layer") and q(w.layer) or "null",
    rawget(w, "texture") and q(w.texture) or "null",
    vx and string.format("[%s,%s,%s,%s]", vx[1], vx[2], vx[3], vx[4] or 1) or "null", table.concat(pts, ","))
end
io.write("[" .. table.concat(list, ",\n") .. "]")
