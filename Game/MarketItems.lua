-- Item names for the marketplace's suggestion lists (after GuildOS Unbroken's Items.lua and Search.lua):
-- the items the guild can craft first (Game/Orders.lua's index of the guild's recipes), then every other
-- item of the game (Peacebloom, Mithril Ore, drops ...).
-- The game has no search by name, so the client is asked about every item number once and the names are
-- kept (per account, in the client's language: UnbrokenGMDB.itemNames). After the first walk only numbers
-- without a name are looked at again, after a game patch. Kept light on purpose: the walk asks the server
-- slowly (REQ_PER_SEC, never more than OPEN_MAX at once), not in combat or an instance; no grey and no
-- quest items; the search reads the table in place with a case-insensitive pattern.
local _, ns = ...

local MI = {}
ns.MarketItems = MI

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
local Exists = C_Item and C_Item.DoesItemExistByID
local Request = C_Item and C_Item.RequestLoadItemDataByID
local IsCached = C_Item and C_Item.IsItemDataCachedByID

local MAX_ID = Exists and 80000 or 30000 -- Forever adds items above Classic's numbers
local REQ_PER_SEC = 25
local OPEN_MAX = 15
local CHECK_PER_STEP = 400
local STEP = 0.1
local QUEST_CLASS = 12

local db
local open, nOpen = {}, 0
local ticker

local function DB()
  if db then return db end
  local root = ns.DB()
  if not root then return nil end
  if type(root.itemNames) ~= "table" then root.itemNames = {} end
  db = root.itemNames
  local locale, build = GetLocale(), select(2, GetBuildInfo())
  if db.locale ~= locale then db.locale, db.names, db.next, db.build = locale, {}, 1, nil end
  if type(db.names) ~= "table" then db.names = {} end
  db.next = tonumber(db.next) or 1
  if db.build ~= build then db.build, db.next = build, 1 end -- a patch may bring new items
  return db
end

-- keeps the item's name if somebody could want it; true when the client had the item
local function Keep(id)
  local name, _, quality = GetItemInfo(id)
  if type(name) ~= "string" or name == "" then return false end
  if db.names[id] or quality == 0 then return true end
  local classID = GetItemInfoInstant and select(6, GetItemInfoInstant(id))
  if classID == QUEST_CLASS then return true end
  db.names[id] = name
  return true
end

local budget = 0
local function Step()
  if InCombatLockdown() or IsInInstance() then return end
  local now = GetTime()
  for id, at in pairs(open) do
    if now - at > 10 then open[id] = nil; nOpen = nOpen - 1 end
  end
  budget = math.min(REQ_PER_SEC, budget + REQ_PER_SEC * STEP)
  local checked = 0
  while db.next <= MAX_ID and checked < CHECK_PER_STEP and budget >= 1 and nOpen < OPEN_MAX do
    local id = db.next
    db.next = id + 1
    checked = checked + 1
    if not db.names[id] and (not Exists or Exists(id)) and not Keep(id) then
      if Request then Request(id) end
      open[id] = now
      nOpen = nOpen + 1
      budget = budget - 1
    end
  end
  if db.next > MAX_ID and nOpen == 0 then
    ticker:Cancel()
    ticker = nil
  end
end

local function StartWalk()
  if ticker or not DB() then return end
  -- the materials of the skilling groups first: those are asked for most
  for _, g in pairs(ns.GameOrders.GROUPS) do
    for _, id in ipairs(g.ids) do
      if not db.names[id] and not Keep(id) and Request then Request(id) end
    end
  end
  if db.next > MAX_ID then return end
  ticker = C_Timer.NewTicker(STEP, Step)
end

-- "mith" -> "[mM][iI][tT][hH]": matches without lower-casing every name
local function Pattern(text)
  return (text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%a", function(c)
    return "[" .. c:lower() .. c:upper() .. "]"
  end))
end

-- up to max of the kept items whose name holds text (starting with it first), not those in skip
local function FindItems(text, max, skip)
  local out = {}
  if not db then return out end
  local pat = Pattern(text)
  local starts, contains = {}, {}
  local limit = max * 4
  for id, name in pairs(db.names) do
    if not skip[id] then
      local at = name:find(pat)
      if at == 1 then
        if #starts < limit then starts[#starts + 1] = id end
      elseif at and #contains < limit then
        contains[#contains + 1] = id
      end
    end
  end
  local names = db.names
  local function byName(a, b) return names[a] < names[b] end
  table.sort(starts, byName)
  table.sort(contains, byName)
  for _, list in ipairs({ starts, contains }) do
    for _, id in ipairs(list) do
      if #out >= max then return out end
      local lower = names[id]:lower()
      if not skip[lower] then
        skip[lower] = true
        out[#out + 1] = { id = id, name = names[id], crafters = 0 }
      end
    end
  end
  return out
end

-- the guild's craftable items: { {id, name, lower, crafters}, ... }, built anew at most once a minute
local crafted, craftedAt
local function Crafted()
  if crafted and GetTime() - craftedAt < 60 then return crafted end
  local list = {}
  for id, x in pairs(ns.GameOrders.CraftIndex()) do
    local name = (not IsCached or IsCached(id)) and GetItemInfo(id) or x.name
    if type(name) == "string" and name ~= "" and not name:find("^#") then
      list[#list + 1] = { id = id, name = name, lower = name:lower(), crafters = #x.crafters }
    end
  end
  crafted, craftedAt = list, GetTime()
  return list
end

-- Up to max items for the typed text: craftable ones first (those a member can craft before those
-- nobody can), names starting with the text before names containing it; up to three other items always
-- get a place, or "mithril" would list only the many mithril crafts and never the ore.
function MI.Suggest(text, max)
  text = (text or ""):match("^%s*(.-)%s*$"):lower()
  max = max or 8
  if #text < 2 or max <= 0 then return {} end
  local starts, contains = {}, {}
  for _, e in ipairs(Crafted()) do
    local at = e.lower:find(text, 1, true)
    if at == 1 then starts[#starts + 1] = e elseif at then contains[#contains + 1] = e end
  end
  local function order(a, b)
    if (a.crafters > 0) ~= (b.crafters > 0) then return a.crafters > 0 end
    return a.lower < b.lower
  end
  table.sort(starts, order)
  table.sort(contains, order)
  local list, skip = {}, {}
  for _, l in ipairs({ starts, contains }) do
    for _, e in ipairs(l) do
      skip[e.id], skip[e.lower] = true, true
      list[#list + 1] = e
    end
  end
  local others = FindItems(text, max, skip)
  local out = {}
  local first = max - math.min(3, #others)
  for i = 1, math.min(first, #list) do out[#out + 1] = list[i] end
  local ci = #out + 1
  for _, e in ipairs(others) do
    if #out >= max then break end
    out[#out + 1] = e
  end
  while #out < max and list[ci] do out[#out + 1] = list[ci]; ci = ci + 1 end
  return out
end

-- Up to max items for a reserve (UI/SoftResWindow.lua): from the quality the officers set on (config.srQuality,
-- epic by default: gear, recipes, tokens ...), never consumables or trade goods; the best quality first,
-- names starting with the text before names containing it. { {id, name, color}, ... }
function MI.SuggestLoot(text, max)
  text = (text or ""):match("^%s*(.-)%s*$")
  max = max or 8
  if #text < 2 or max <= 0 or not DB() then return {} end
  local pat = Pattern(text)
  local minQ = ns.GameDKP.LootOpt("srQuality") or 4
  local found = {}
  for id, name in pairs(db.names) do
    local at = name:find(pat)
    if at then
      local _, _, quality = GetItemInfo(id)
      local class = GetItemInfoInstant and select(6, GetItemInfoInstant(id))
      if (quality or 0) >= minQ and class ~= 0 and class ~= 7 then found[#found + 1] = { id = id, name = name, q = quality, start = at == 1 } end
    end
  end
  table.sort(found, function(a, b)
    if a.q ~= b.q then return a.q > b.q end
    if a.start ~= b.start then return a.start end
    return a.name < b.name
  end)
  local out, colors = {}, rawget(_G, "ITEM_QUALITY_COLORS")
  for i = 1, math.min(max, #found) do
    local e = found[i]
    local c = colors and colors[e.q]
    out[i] = { id = e.id, name = e.name, color = c and c.hex, crafters = 0 }
  end
  return out
end

-- the item of an exactly typed name (any case), or nil
function MI.Exact(text)
  text = (text or ""):match("^%s*(.-)%s*$")
  if text == "" then return nil end
  local lower = text:lower()
  for _, e in ipairs(Crafted()) do
    if e.lower == lower then return e.id end
  end
  if db then
    local pat = "^" .. Pattern(text) .. "$"
    for id, name in pairs(db.names) do
      if name:find(pat) then return id end
    end
  end
  local _, link = GetItemInfo(text)
  return link and tonumber(link:match("item:(%d+)")) or nil
end

-- the item a typed text means (a link, an id, a known name), or nil
function MI.Resolve(text)
  text = (text or ""):match("^%s*(.-)%s*$")
  local it = tonumber(text:match("item:(%d+)")) or tonumber(text:match("^%d+$"))
  if it or text == "" then return it end
  return MI.Exact(text)
end

local ev = ns.CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:SetScript("OnEvent", function(_, event, id, ok)
  if event == "PLAYER_LOGIN" then
    C_Timer.After(20, StartWalk) -- after the login rush
  elseif db and type(id) == "number" then
    if open[id] then open[id] = nil; nOpen = nOpen - 1 end
    if ok ~= false and not db.names[id] then Keep(id) end
  end
end)
