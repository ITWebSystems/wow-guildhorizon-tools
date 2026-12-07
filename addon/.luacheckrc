std = "lua51"
max_line_length = 140
exclude_files = { "tests/fixtures/*" }
globals = { "GuildHorizonDB", "SlashCmdList", "SLASH_GUILDHORIZON1", "SLASH_GUILDHORIZON2" }
read_globals = {
  "CreateFrame", "print", "time", "GetTime", "GetServerTime", "UnitName", "UnitClass", "UnitLevel", "UnitFactionGroup",
  "UnitGUID", "GetRealmName", "GetBuildInfo", "IsInGuild", "GetGuildInfo", "GetNumGuildMembers", "GetGuildRosterInfo",
  "GuildRoster", "GetRealZoneText", "GetZoneText", "C_Map", "C_GuildInfo", "UIParent", "Minimap", "GameTooltip",
  "UISpecialFrames", "GetCursorPosition",
}
files["tests/"] = { std = "+busted", globals = { "unpack" }, ignore = { "211", "212", "213" } }
