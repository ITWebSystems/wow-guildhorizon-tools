-- Test-Harness: gemockte WoW-Umgebung (KEIN Ersatz fuer In-Game-Tests) + SavedVariables-Serializer.
-- Laeuft unter Lua 5.1 (WoW-Version), LuaJIT und neueren Lua-Versionen.
local H = {}

local function setenv_compat(fn, env)
  if setfenv then setfenv(fn, env) return fn end
  return nil
end

-- Offizielle Beispielwerte aus dem echten Dump (GetGuildRosterInfo(4), Client 1.60.1); Offiziersnotiz hier erfunden.
H.OFFICER_SECRET = "GEHEIM-OFFIZIERSNOTIZ-42"

function H.roster_row(name, o)
  o = o or {}
  -- 17 Rueckgabewerte in der verifizierten Reihenfolge
  return { name, o.rank or "Kriegsfürst", 1, o.level or 37, "Paladin", o.zone or "Desolace", o.note or "Ingi/Bergbau",
           H.OFFICER_SECRET, o.online == nil and true or o.online, 0, o.class or "PALADIN", "", 21, false, false, 3,
           o.guid or "Player-6949-004ED940" }
end

function H.new_env(opts)
  opts = opts or {}
  local env = { clock = opts.time or 1763197200, gt = 100 }
  env._G = env
  env.pcall, env.type, env.pairs, env.ipairs, env.tostring = pcall, type, pairs, ipairs, tostring
  env.string, env.table, env.math, env.select = string, table, math, select
  env.frames, env.printed, env.requests, env.pending = {}, {}, 0, {}
  env.SlashCmdList = {}
  env.print = function(msg) env.printed[#env.printed + 1] = msg end
  env.time = function() return env.clock end
  env.date = os.date             -- WoW-Global date()
  env.GetServerTime = function() return env.clock end
  env.GetTime = function() return env.gt end
  -- Generische Fake-Widgets: bekannte Methoden werden aufgezeichnet, unbekannte sind harmlose No-Ops.
  local Methods = {}
  function Methods.RegisterEvent(self, ev)
    if opts.reject_events and opts.reject_events[ev] then error("unknown event " .. ev) end
    self.events[ev] = true
  end
  function Methods.SetScript(self, kind, fn) self.scripts[kind] = fn end
  function Methods.GetScript(self, kind) return self.scripts[kind] end
  function Methods.Show(self) self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
  function Methods.UnregisterEvent(self, ev) self.events[ev] = nil end
  function Methods.Hide(self) self.shown = false end
  function Methods.IsShown(self) return self.shown end
  function Methods.SetText(self, t) self.text = t end
  function Methods.GetText(self) return rawget(self, "text") end
  function Methods.SetPoint(self, ...) self.points[#self.points + 1] = { ... } end
  function Methods.ClearAllPoints(self) self.points = {} end
  function Methods.GetPoint() return "CENTER", nil, "CENTER", 12, -34 end
  function Methods.GetWidth() return 140 end
  function Methods.GetCenter() return 500, 400 end
  function Methods.GetLeft() return 100 end
  function Methods.GetEffectiveScale() return 1 end
  function Methods.GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
  function Methods.SetTexture(self, path) self.texture = path end
  function Methods.SetColorTexture(self, r, g, b, a) self.color = { r, g, b, a } end
  function Methods.SetTexCoord(self, l, r, t, b) self.texcoord = { l, r, t, b } end
  function Methods.SetFont(self, font, size) self.fontsize = size; self.font = font; return true end
  function Methods.SetVertexColor(self, r, g, b, a) self.vertex = { r, g, b, a } end
  function Methods.SetAlpha(self, a) self.alpha = a end
  function Methods.SetTextColor(self, r, g, b) self.textcolor = { r, g, b } end
  function Methods.SetSize(self, w, h) self.w, self.h = w, h end
  function Methods.SetWidth(self, w) self.w = w end
  function Methods.SetHeight(self, h) self.h = h end
  function Methods.CreateTexture(self, _, layer) local t = env.new_widget("Texture", nil, self); t.layer = layer; return t end
  function Methods.CreateFontString(self) return env.new_widget("FontString", nil, self) end
  function Methods.AddLine(self, t)
    local l = rawget(self, "lines") or {}
    self.lines = l
    l[#l + 1] = t
  end
  function Methods.Click(self, button) if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end end
  local mt = { __index = function(t, k) return Methods[k] or function() end end }
  env.new_widget = function(kind, name, parent)
    local w = { kind = kind, name = name, parent = parent, events = {}, scripts = {}, points = {}, shown = true }
    env.widgets[#env.widgets + 1] = w
    return setmetatable(w, mt)
  end
  env.widgets = {}
  env.CreateFrame = function(kind, name, parent)
    if opts.ui_error and name == "GuildHorizonFrame" then error("UI kaputt") end
    local f = env.new_widget(kind or "Frame", name, parent)
    if name then env[name] = f end
    env.frames[#env.frames + 1] = f
    return f
  end
  env.UIParent = env.new_widget("Frame", "UIParent")
  env.Minimap = env.new_widget("Frame", "Minimap")
  env.GameTooltip = env.new_widget("Frame", "GameTooltip")
  env.UISpecialFrames = {}
  env.IsMouseButtonDown = function() return env.mouseDown ~= false end
  env.GetCursorPosition = function() return env.cursor and env.cursor[1] or 700, env.cursor and env.cursor[2] or 300 end
  if not opts.no_player then
    env.UnitName = function() return opts.unit_name or "Glorius" end
    env.UnitClass = function() return "Paladin", "PALADIN", 2 end
    env.UnitLevel = function() return opts.level or 37 end
    env.UnitFactionGroup = function() return "Alliance", "Allianz" end
    env.UnitGUID = function() return opts.guid or "Player-6949-004ED940" end
    env.GetRealmName = function() return opts.realm or "Stonefield" end
    env.GetBuildInfo = function() return "1.60.1", "70938", "Nov 12 2026", 16001, "", "" end
  end
  -- Gildenruhm-Mocks
  env.money = opts.money or 5000000
  env.GetMoney = function() return env.money end
  env.hooks = {}
  env.hooksecurefunc = function(a, b, c)
    local tbl, name, fn = _G, a, b
    if type(a) == "table" then tbl, name, fn = a, b, c else tbl = env end
    local orig = tbl[name]
    if type(orig) ~= "function" then error("hook auf fehlende Funktion " .. tostring(name)) end
    tbl[name] = function(...) local r = { orig(...) }; fn(...); return (unpack or table.unpack)(r) end
    env.hooks[name] = true
  end
  env.DepositGuildBankMoney = function(amount) env.money = env.money - amount end
  env.GuildInvite = function() end
  env.combat = nil
  env.CombatLogGetCurrentEventInfo = function()
    local c = env.combat or {}
    return 0, c.sub, false, c.src, "x", 0, 0, c.dest
  end
  if not opts.not_in_guild then
    env.IsInGuild = function() return true end
    env.GetGuildInfo = function() return "Die Gilde", "Rang", 1 end
  else
    env.IsInGuild = function() return false end
  end
  if not opts.no_roster then
    local members = opts.members or { H.roster_row("Glorius Gotteskeule") }
    env.GetNumGuildMembers = function() return #members, 0, 0 end
    env.GetGuildRosterInfo = function(i)
      if opts.roster_error then error("secret value") end
      local r = members[i]
      if not r then return nil end
      return (unpack or table.unpack)(r, 1, 17)
    end
    env.C_GuildInfo = { GuildRoster = function()
      env.requests = env.requests + 1
      if not opts.no_roster_event then env.pending[#env.pending + 1] = "GUILD_ROSTER_UPDATE" end  -- Server antwortet asynchron
    end }
  end
  if not opts.no_map then
    env.C_Map = {
      GetBestMapForUnit = function()
        if opts.map_error then error("secret") end
        if opts.map_id == false then return nil end
        return opts.map_id or 1443
      end,
      GetPlayerMapPosition = function()
        if opts.no_pos then return nil end
        return opts.pos or { x = 0.25154519081116, y = 0.69258886575699, GetXY = function(self) return self.x, self.y end }
      end,
    }
    env.GetRealZoneText = function() return opts.zone or "Desolace" end
  end
  setmetatable(env, { __index = _G })
  return env
end

local function read_toc_files(root, folder, toc)
  local files = {}
  for line in io.lines(root .. "/" .. (folder or "GuildHorizon") .. "/" .. (toc or "GuildHorizon.toc")) do
    if not line:match("^%s*##") and line:match("%S") then files[#files + 1] = (line:match("^%s*(.-)%s*$"):gsub("\\", "/")) end
  end
  return files
end

-- Laedt alle Dateien in .toc-Reihenfolge in die Mock-Umgebung (wie WoW: gleiche ns-Tabelle als 2. Vararg).
function H.load_addon(env, root, saved)
  root = root or "."
  env.GuildHorizonDB = saved
  local ns = {}
  ns.env = env
  for _, name in ipairs(read_toc_files(root)) do
    local path = root .. "/GuildHorizon/" .. name
    local chunk, err
    if setfenv then
      chunk, err = loadfile(path)
      if chunk then setenv_compat(chunk, env) end
    else
      chunk, err = loadfile(path, "t", env)
    end
    assert(chunk, err)
    chunk("GuildHorizon", ns)
  end
  return ns
end

-- Zusatz-Addon (z. B. GuildHorizon_RaidCoverage) in dieselbe Mock-Umgebung laden; eigene ns-Tabelle, eigener Name als 1. Vararg
function H.load_module(env, root, folder, saved_name, saved)
  root = root or "."
  if saved_name then env[saved_name] = saved end
  local ns = {}
  for _, name in ipairs(read_toc_files(root, folder, folder .. ".toc")) do
    local path = root .. "/" .. folder .. "/" .. name
    local chunk, err
    if setfenv then
      chunk, err = loadfile(path)
      if chunk then setenv_compat(chunk, env) end
    else
      chunk, err = loadfile(path, "t", env)
    end
    assert(chunk, err)
    chunk(folder, ns)
  end
  return ns
end

function H.fire(env, event, ...)
  for _, f in ipairs(env.frames) do
    if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end

-- Zeit vorspulen: ruft OnUpdate im Sekundentakt auf
function H.advance(env, seconds)
  for _ = 1, seconds do
    env.clock = env.clock + 1
    env.gt = env.gt + 1
    for _, f in ipairs(env.frames) do
      if f.shown ~= false and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 1) end
    end
    local pend = env.pending
    env.pending = {}
    for _, ev in ipairs(pend) do H.fire(env, ev) end
  end
end

function H.login(env, ns, saved_db_loaded)
  H.fire(env, "ADDON_LOADED", "GuildHorizon")
  H.fire(env, "PLAYER_LOGIN")
  H.advance(env, ns.STARTUP_DELAY + 1)
end

-- Serializer im Stil der WoW-SavedVariables-Datei
local function ser(v, indent, out)
  local t = type(v)
  if t == "table" then
    out[#out + 1] = "{\n"
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    local allnum = #keys == #v
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    if allnum then
      for i = 1, #v do
        out[#out + 1] = indent .. "\t"
        ser(v[i], indent .. "\t", out)
        out[#out + 1] = ", -- [" .. i .. "]\n"
      end
    else
      for _, k in ipairs(keys) do
        out[#out + 1] = indent .. "\t[" .. (type(k) == "string" and string.format("%q", k) or tostring(k)) .. "] = "
        ser(v[k], indent .. "\t", out)
        out[#out + 1] = ",\n"
      end
    end
    out[#out + 1] = indent .. "}"
  elseif t == "string" then
    out[#out + 1] = (string.format("%q", v):gsub("\\\n", "\\n"))
  elseif t == "number" then
    out[#out + 1] = (v == math.floor(v)) and string.format("%d", v) or string.format("%.14g", v)
  else
    out[#out + 1] = tostring(v)
  end
end

function H.serialize(name, value)
  local out = { name, " = " }
  ser(value, "", out)
  out[#out + 1] = "\n"
  return table.concat(out)
end

function H.contains_key(tbl, pattern, seen)
  seen = seen or {}
  if type(tbl) ~= "table" or seen[tbl] then return false end
  seen[tbl] = true
  for k, v in pairs(tbl) do
    if type(k) == "string" and k:lower():find(pattern) then return true end
    if H.contains_key(v, pattern, seen) then return true end
  end
  return false
end

return H
