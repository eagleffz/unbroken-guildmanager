-- Public API for other addons: the global table UnbrokenGMAPI.
--
-- Name formatters let another addon change how character names are shown in UnbrokenGM, for example
-- nicknames the player gave to guild members. Only the shown text changes: keys, links, whispers,
-- invites and the saved data keep the real name. UnbrokenGM calls the formatters in W.ClassName, the one
-- place every tab draws a member's name.
--
--   UnbrokenGMAPI.RegisterNameFormatter("MyAddon", function(name)
--     return nicknames[name] -- the text to show, or nil to keep the name
--   end)
--   UnbrokenGMAPI.Refresh()                         -- the formatter's names changed: draw them anew
--   UnbrokenGMAPI.UnregisterNameFormatter("MyAddon")
--
-- A formatter gets the name as UnbrokenGM shows it ("First Last"), never a secret value, and returns plain
-- text: "|" is removed, so it cannot add colors, textures or links. It runs for every name drawn and
-- should be cheap. A formatter that raises an error is reported once and removed.
local _, ns = ...

local formatters = {} -- { owner = string, fn = function }, in the order they were registered

local function Report(owner, err)
  local message = "UnbrokenGM: the name formatter of " .. owner .. " failed and was removed: " .. tostring(err)
  local handler = rawget(_G, "geterrorhandler")
  if handler then handler()(message) else print(message) end
end

-- The text to show for a character name: what the first formatter returns that gives a non-empty
-- string, else the name. Secret values and made-up names for pictures (Core/Anon.lua) pass untouched.
function ns.DisplayName(name)
  if formatters[1] == nil or ns.IsSecret(name) or type(name) ~= "string" or name == "" or ns.Anon.on then
    return name
  end
  for i = 1, #formatters do
    local entry = formatters[i]
    local ok, shown = pcall(entry.fn, name)
    if not ok then
      -- a broken formatter would fail for every name in a list: reported once, then dropped
      table.remove(formatters, i)
      Report(entry.owner, shown)
      return ns.DisplayName(name)
    end
    if type(shown) == "string" and not ns.IsSecret(shown) then
      shown = shown:gsub("|", "")
      if shown ~= "" then return shown end
    end
  end
  return name
end

-- The open tab draws its names anew (UI/Main.lua listens to "NAMES")
function ns.RedrawNames()
  ns.Fire("NAMES")
end

local API = { version = 1 }

-- Adds a formatter, or replaces the one the same owner registered before
function API.RegisterNameFormatter(owner, fn)
  assert(type(owner) == "string" and owner ~= "", "UnbrokenGMAPI.RegisterNameFormatter: owner must be a non-empty string")
  assert(type(fn) == "function", "UnbrokenGMAPI.RegisterNameFormatter: fn must be a function")
  for _, entry in ipairs(formatters) do
    if entry.owner == owner then
      entry.fn = fn
      ns.RedrawNames()
      return
    end
  end
  formatters[#formatters + 1] = { owner = owner, fn = fn }
  ns.RedrawNames()
end

function API.UnregisterNameFormatter(owner)
  for i, entry in ipairs(formatters) do
    if entry.owner == owner then
      table.remove(formatters, i)
      ns.RedrawNames()
      return
    end
  end
end

-- For a registered formatter whose names changed
function API.Refresh()
  ns.RedrawNames()
end

-- [plugin columns] Member list columns of other addons (UI/TabMembers.lua) -----------------
-- Register at load time: the member list takes the columns when UnbrokenGM's window is first built.
--   UnbrokenGMAPI.RegisterMemberColumn("MyAddon", {
--     key = "spec", title = "Spec", width = 110,
--     text = function(member) return "..." end, -- the cell's text (may hold |T textures), "" for none
--     sort = function(member) return value end, -- optional: always a number, or always a string
--     desc = false,     -- optional: the first click sorts high first
--     optional = true,  -- optional: hidden until the player adds it (Customize, +)
--     tip = "...",      -- optional: the heading's tooltip
--   })
-- member is UnbrokenGM's own record (key, name, classFile, level, online, ...): read it, don't change it.
ns.memberColumns = ns.memberColumns or {}

function API.RegisterMemberColumn(owner, def)
  assert(type(owner) == "string" and owner ~= "", "UnbrokenGMAPI.RegisterMemberColumn: owner must be a non-empty string")
  assert(type(def) == "table" and type(def.key) == "string" and def.key ~= "", "UnbrokenGMAPI.RegisterMemberColumn: def.key must be a non-empty string")
  assert(type(def.text) == "function", "UnbrokenGMAPI.RegisterMemberColumn: def.text must be a function")
  local key = "ext_" .. def.key
  local entry = { key = key, owner = owner, title = tostring(def.title or def.key), width = tonumber(def.width) or 100,
    text = def.text, sort = type(def.sort) == "function" and def.sort or nil, desc = def.desc and true or false,
    optional = def.optional ~= false, tip = type(def.tip) == "string" and def.tip or nil }
  for i, other in ipairs(ns.memberColumns) do
    if other.key == key then
      ns.memberColumns[i] = entry
      return key
    end
  end
  ns.memberColumns[#ns.memberColumns + 1] = entry
  return key
end

-- The talent spec of a guild member (a name, or the member record a column gets): { name, icon }, nil
-- while UnbrokenGM does not know it
function API.TalentSpec(member)
  local m = type(member) == "table" and member or (ns.Roster and ns.Roster.Find(member))
  if type(m) ~= "table" or not ns.UI or not ns.UI.TalentSpec then return nil end
  local ok, spec = pcall(ns.UI.TalentSpec, m)
  if not ok or type(spec) ~= "table" then return nil end
  return { name = spec.name, icon = spec.icon }
end
-- [/plugin columns] -------------------------------------------------------------------------

UnbrokenGMAPI = API
