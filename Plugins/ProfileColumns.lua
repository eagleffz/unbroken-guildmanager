-- Two member list columns, shown from the start (hide them with Customize, x):
--   Discord: the player's Discord name (Game/Profile.lua, one for all their characters)
--   Main:    for an alt the main it belongs to (Game/Twinks.lua: set by hand, else found in notes and
--            character lists), for a main with alts "Main" and how many
-- Built on the member column API of Core/API.lua like Plugins/SpecColumn.lua.
local _, ns = ...

local API = UnbrokenGMAPI
if type(API) ~= "table" or type(API.RegisterMemberColumn) ~= "function" then return end

local L = ns.L

API.RegisterMemberColumn("ProfileColumns", {
  key = "discord",
  title = L.COL_DISCORD,
  width = 130,
  optional = false,
  tip = L.COL_DISCORD_TIP,
  text = function(m)
    local name = ns.GameProfile and ns.GameProfile.Discord(m.name)
    return name and ("|cff7289da" .. name .. "|r") or ""
  end,
  -- by the name, members without one at the end
  sort = function(m)
    local name = ns.GameProfile and ns.GameProfile.Discord(m.name)
    return name and name:lower() or "\255"
  end,
})

-- Real name: what the player entered on the "My profile" tab (one for all their characters)
API.RegisterMemberColumn("ProfileColumns", {
  key = "realname",
  title = L.COL_REALNAME,
  width = 100,
  optional = false,
  tip = L.COL_REALNAME_TIP,
  text = function(m)
    return ns.GameProfile and ns.GameProfile.RealName(m.name) or ""
  end,
  sort = function(m)
    local name = ns.GameProfile and ns.GameProfile.RealName(m.name)
    return name and name:lower() or "\255"
  end,
})

-- The alts of every main: { [mainKey] = count }, worked out with the mains
local counted, counts
local function AltCount(mains, key)
  if counted ~= mains then
    counts = {}
    for alt, main in pairs(mains) do
      if alt ~= main then counts[main] = (counts[main] or 0) + 1 end
    end
    counted = mains
  end
  return counts[key] or 0
end

API.RegisterMemberColumn("ProfileColumns", {
  key = "main",
  title = L.COL_MAIN,
  width = 130,
  optional = false,
  tip = L.COL_MAIN_TIP,
  text = function(m)
    if not ns.GameTwinks then return "" end
    local mains = ns.GameTwinks.Mains()
    local mainKey = mains[m.key]
    if mainKey and mainKey ~= m.key then
      local main = ns.Roster.Find(mainKey)
      return main and ns.Widgets.ClassName(main.name, main.classFile) or ""
    end
    local alts = AltCount(mains, m.key)
    return alts > 0 and ("|cffffd100" .. L.COL_MAIN_SELF:format(alts) .. "|r") or ""
  end,
  -- by the family (its main's name), the main first; members without family at the end
  sort = function(m)
    if not ns.GameTwinks then return "\255" end
    local mains = ns.GameTwinks.Mains()
    local mainKey = mains[m.key]
    if not mainKey then return "\255" end
    return mainKey .. (mainKey == m.key and " 0" or " 1" .. m.key)
  end,
})

-- Raid ready: set by officers (Game/Profile.lua), a green check or a red cross, empty when not set
API.RegisterMemberColumn("ProfileColumns", {
  key = "raidready",
  title = L.COL_READY,
  width = 70,
  optional = false,
  tip = L.COL_READY_TIP,
  text = function(m)
    local r = ns.GameProfile and ns.GameProfile.Ready(m.name)
    if r == "y" then return L.READY_ICON_YES .. " |cff4ce64c" .. L.READY_YES .. "|r" end
    if r == "n" then return L.READY_ICON_NO .. " |cffff5a4a" .. L.READY_NO .. "|r" end
    return ""
  end,
  sort = function(m)
    local r = ns.GameProfile and ns.GameProfile.Ready(m.name)
    return (r == "y" and 2) or (r == "n" and 1) or 0
  end,
})
