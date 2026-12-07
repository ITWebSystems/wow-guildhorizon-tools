-- Layout-Dump des Raid-Guides (Mock) als JSON fuer tests/render_ui.py:  T=17 TAB=job|classes|guild [MODE=dungeons CH=...] lua5.1 tests/dump_rg.lua > rg.json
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
local rc = H.load_module(env, ".", "GuildHorizon_RaidGuide", "GuildHorizonRaidGuideDB", nil)
rc.UI.Show()
rc.UI.Seek(tonumber(os.getenv("T") or 6)); rc.UI.SetTab(os.getenv("TAB") or "job")
if os.getenv("ROLE") then rc.UI.Select(os.getenv("CLS"), os.getenv("ROLE")) end
rc.UI.frame.scripts.OnUpdate(rc.UI.frame, 1); rc.UI.frame.scripts.OnUpdate(rc.UI.frame, 1)
-- MODE=dungeons CH=entrance|bosses|quests|loot|notes [BOSS=n QN=n CLS=KLASSE]: Bereich Dungeons
if os.getenv("MODE") == "dungeons" then
  local db = rc.DB(); db.chapter = os.getenv("CH") or "entrance"
  if os.getenv("BOSS") then db.boss_n = tonumber(os.getenv("BOSS")) end
  if os.getenv("QN") then rc.DUI.questN = tonumber(os.getenv("QN")) end
  if os.getenv("DCLS") then db.dclass = os.getenv("DCLS") end
  rc.UI.SetMode("dungeons")
end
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
