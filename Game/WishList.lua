-- The general wish list: every character keeps the items it is after, any item, in its order, with a short
-- note, for as long as it likes (no roster, no raid, nothing cleaned up while it is in the guild). What it
-- got is marked (from the DKP ledger, or by hand) and stays until taken off. The whole guild sees every list
-- (UI/WishList.lua: the tab "wishlist"; the officers' dashboard; the loot council's windows).
--   guild.dkp.gwish = { [name key] = { k = name key, ts, by = the character, i = { Entry, ... } } }
--     Entry = { itemID, added ts, got ts (0: not yet), note or nil, level or nil }
--       level: how much the character wants it, its own say: 1 BiS, 2 upgrade, 3 nice to have
--   Kept on the DKP's and the loot council's wipes. A list of a character no longer in the guild goes after
--   GONE days without a change.
-- Shared on the DKP channel (Game/DKP.lua): DSUM carries gwl = { t, n }; DGWL { w = { List, ... } }.
-- A list is taken as its character's (the name in its key); the newer ts wins.
local _, ns = ...

local GW = {}
ns.GameWishList = GW

GW.MAX = 50
GW.NOTE = 40
GW.GONE = 180
local BATCH = 3

local function G() return ns.GameDKP end
local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end

local function Store(data)
  if not data then return nil end
  if type(data.gwish) ~= "table" then data.gwish = {} end
  return data.gwish
end
local function Real() return Store(G().RealData()) end
-- (in the demo, Game/DKPDemo.lua: its own lists, in memory)
local function All() return Store(G().Data()) or {} end

local function Note(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[|%c]", " "):match("^%s*(.-)%s*$")
  if s == "" then return nil end
  return s:sub(1, GW.NOTE)
end

-- a list as it may be stored (nil: not valid)
function GW.Valid(raw)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or type(raw.by) ~= "string" or not IsInt(raw.ts) then return nil end
  if ns.Names.Key(raw.by) ~= raw.k then return nil end
  local out, seen = {}, {}
  for _, e in ipairs(type(raw.i) == "table" and raw.i or {}) do
    if #out >= GW.MAX then break end
    local id = type(e) == "table" and e[1]
    if IsInt(id) and id > 0 and not seen[id] then
      seen[id] = true
      out[#out + 1] = { id, IsInt(e[2]) and e[2] or raw.ts, IsInt(e[3]) and e[3] or 0, Note(e[4]) or "", -- ("" not nil: no hole before the level)
        IsInt(e[5]) and e[5] >= 1 and e[5] <= 3 and e[5] or nil }
    end
  end
  return { k = raw.k, ts = raw.ts, by = raw.by:sub(1, 60), i = out }
end

-- reading -----------------------------------------------------------------------------------------------

-- The places count per raid: an item's rank is its place among the items of its raid on the list (the
-- loot lists' raid, Core/LootTables.lua; items of no raid count together). pos: its place in the whole list
-- (for moving and adding).
local function Places(items)
  local seen, out = {}, {}
  for i, e in ipairs(items) do
    local key = ns.LootTables.Where(e[1]) or "other"
    seen[key] = (seen[key] or 0) + 1
    out[i] = seen[key]
  end
  return out
end
GW.Places = Places
local function ItemsOf(rec) return type(rec) == "table" and type(rec.i) == "table" and rec.i or {} end

-- name's list (a copy): { { id, added, got, note, level, rank (in its raid), pos (in the list) }, ... }
function GW.List(name)
  local items = ItemsOf(name and All()[ns.Names.Key(name)])
  local places = Places(items)
  local out = {}
  for i, e in ipairs(items) do
    out[#out + 1] = { id = e[1], added = e[2], got = (e[3] or 0) > 0 and e[3] or nil, note = (e[4] ~= "" and e[4]) or nil, level = e[5], rank = places[i], pos = i }
  end
  return out
end

-- whether name has the item on the list: its entry (with rank), else nil
function GW.Has(name, id)
  if not name or not id then return nil end
  local items = ItemsOf(All()[ns.Names.Key(name)])
  local places
  for i, e in ipairs(items) do
    if e[1] == id then
      places = Places(items)
      return { id = id, added = e[2], got = (e[3] or 0) > 0 and e[3] or nil, note = (e[4] ~= "" and e[4]) or nil, level = e[5], rank = places[i], pos = i }
    end
  end
  return nil
end

-- who has the item on the list: { { name, rank, got, note, added }, ... }, open ones first, then by rank
function GW.Wishers(id)
  local out = {}
  if not IsInt(id) then return out end
  for _, rec in pairs(All()) do
    if type(rec) == "table" and type(rec.i) == "table" then
      for i, e in ipairs(rec.i) do
        if e[1] == id then
          out[#out + 1] = { name = rec.by, rank = Places(rec.i)[i], got = (e[3] or 0) > 0 and e[3] or nil, note = (e[4] ~= "" and e[4]) or nil, added = e[2], level = e[5] }
          break
        end
      end
    end
  end
  table.sort(out, function(a, b)
    if (a.got ~= nil) ~= (b.got ~= nil) then return a.got == nil end
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.name < b.name
  end)
  return out
end

-- every list: { { name, n = items, open = not got yet, ts }, ... } by name
function GW.Players()
  local out = {}
  for _, rec in pairs(All()) do
    if type(rec) == "table" and type(rec.i) == "table" and #rec.i > 0 then
      local open = 0
      for _, e in ipairs(rec.i) do if (e[3] or 0) == 0 then open = open + 1 end end
      out[#out + 1] = { name = rec.by, n = #rec.i, open = open, ts = rec.ts }
    end
  end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  return out
end

-- every item on a list: { { id, n = lists with it not got yet, got = lists where it was got, best = best rank }, ... }
-- the most wanted first
function GW.Items()
  local byId = {}
  for _, rec in pairs(All()) do
    if type(rec) == "table" and type(rec.i) == "table" then
      local places = Places(rec.i)
      for i, e in ipairs(rec.i) do
        local place = places[i]
        local it = byId[e[1]]
        if not it then
          it = { id = e[1], n = 0, got = 0, best = place, bis = 0 }
          byId[e[1]] = it
        end
        if (e[3] or 0) > 0 then it.got = it.got + 1 else
          it.n = it.n + 1
          if e[5] == 1 then it.bis = it.bis + 1 end
        end
        if place < it.best then it.best = place end
      end
    end
  end
  local out = {}
  for _, it in pairs(byId) do out[#out + 1] = it end
  table.sort(out, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    if a.best ~= b.best then return a.best < b.best end
    return a.id < b.id
  end)
  return out
end

-- writing: the own list -----------------------------------------------------------------------------------

local function Send(list) G().Send("DGWL", { w = list }, "GUILD") end

local function Save(entries)
  local demo = G().demo ~= nil
  local c = demo and Store(G().Data()) or Real()
  if not c then return nil, "noguild" end
  local me = ns.PlayerName()
  local k = ns.Names.Key(me)
  local old = c[k]
  local ts = math.max(ns.Now(), (type(old) == "table" and IsInt(old.ts) and old.ts or 0) + 1)
  local rec = GW.Valid({ k = k, ts = ts, by = me, i = entries })
  if not rec then return nil, "invalid" end
  c[k] = rec
  G().Changed()
  ns.Fire("WISHLIST")
  if not demo then Send({ rec }) end
  return rec
end

-- the own entries as stored (a copy)
local function Mine()
  local rec = All()[ns.Names.Key(ns.PlayerName())]
  local out = {}
  for i, e in ipairs(type(rec) == "table" and type(rec.i) == "table" and rec.i or {}) do
    out[i] = { e[1], e[2], e[3], e[4], e[5] }
  end
  return out
end

-- adds an item (an ID or link) at the end, or at the place at; nil, why when not
function GW.Add(item, note, at, level)
  local id = ns.GameSR.ItemID(item)
  if not id then return nil, "noitem" end
  local list = Mine()
  for _, e in ipairs(list) do if e[1] == id then return nil, "have" end end
  if #list >= GW.MAX then return nil, "full" end
  table.insert(list, math.max(1, math.min(at or (#list + 1), #list + 1)), { id, ns.Now(), 0, Note(note), level })
  return Save(list)
end

-- adds several at the end in one go: { { id, level }, ... }; those on the list already are left out
function GW.AddMany(entries)
  local list = Mine()
  local have = {}
  for _, e in ipairs(list) do have[e[1]] = true end
  local added = 0
  for _, e in ipairs(entries) do
    if #list >= GW.MAX then break end
    if IsInt(e[1]) and not have[e[1]] then
      have[e[1]] = true
      list[#list + 1] = { e[1], ns.Now(), 0, "", e[2] }
      added = added + 1
    end
  end
  if added == 0 then return nil, "none" end
  return Save(list)
end

function GW.Remove(id)
  local list = Mine()
  for i, e in ipairs(list) do
    if e[1] == id then
      table.remove(list, i)
      return Save(list)
    end
  end
  return nil, "none"
end

-- moves the entry at from to the place to
function GW.Move(from, to)
  local list = Mine()
  if not list[from] or to < 1 or to > #list or from == to then return nil end
  local e = table.remove(list, from)
  table.insert(list, to, e)
  return Save(list)
end

function GW.SetNote(id, note)
  local list = Mine()
  for _, e in ipairs(list) do
    if e[1] == id then
      e[4] = Note(note)
      return Save(list)
    end
  end
  return nil, "none"
end

-- sets how much the player wants it: 1 BiS, 2 upgrade, 3 nice to have, nil none
function GW.SetLevel(id, level)
  local list = Mine()
  for _, e in ipairs(list) do
    if e[1] == id then
      e[5] = level
      return Save(list)
    end
  end
  return nil, "none"
end

-- marks the entry as got (on) or not yet
function GW.SetGot(id, on)
  local list = Mine()
  for _, e in ipairs(list) do
    if e[1] == id then
      e[3] = on and ns.Now() or 0
      return Save(list)
    end
  end
  return nil, "none"
end

-- What the player got since adding it is marked (the ledger: GameLW.Got, loot council and DKP awards)
local function MarkGot()
  local list = Mine()
  local changed = false
  local me = ns.PlayerName()
  for _, e in ipairs(list) do
    if (e[3] or 0) == 0 and ns.GameLW and ns.GameLW.Got then
      local got = ns.GameLW.Got(me, e[1])
      if got and got >= (e[2] or 0) then
        e[3] = got
        changed = true
      end
    end
  end
  if changed then Save(list) end
end

-- the lists of characters gone from the guild, unchanged for GONE days (only once the member list is read)
local function Cleanup()
  local c = Real()
  if not c then return end
  local members = ns.Roster.Members and ns.Roster.Members() or {}
  if #members == 0 then return end
  local old = ns.Now() - GW.GONE * 86400
  for k, rec in pairs(c) do
    if type(rec) ~= "table" or not IsInt(rec.ts) or (rec.ts < old and not ns.Roster.Find(rec.by)) then c[k] = nil end
  end
end
GW.Cleanup = Cleanup

local pending = false
ns.On("DKP", function()
  if pending or G().demo then return end
  pending = true
  C_Timer.After(4, function()
    pending = false
    ns.SafeCall(MarkGot)
  end)
end)

local timer = ns.CreateFrame("Frame")
timer:RegisterEvent("PLAYER_LOGIN")
timer:SetScript("OnEvent", function()
  C_Timer.After(40, function()
    ns.SafeCall(Cleanup)
    ns.SafeCall(MarkGot)
  end)
end)

-- sync ------------------------------------------------------------------------------------------------

local function Digest(c)
  local ts, n = 0, 0
  for _, rec in pairs(c or {}) do
    if type(rec) == "table" and IsInt(rec.ts) then
      n = n + 1
      if rec.ts > ts then ts = rec.ts end
    end
  end
  return ts, n
end

table.insert(G().summaryParts, function(summary, data)
  local ts, n = Digest(Store(data))
  summary.gwl = { t = ts, n = n }
end)

local lastOffer = -math.huge
table.insert(G().summaryReaders, function(d)
  local c = Real()
  if not c then return end
  local mt, mn = Digest(c)
  local p = type(d.gwl) == "table" and d.gwl or {}
  local tt, tn = tonumber(p.t) or 0, tonumber(p.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() G().SendSummary() end)
  elseif GetTime() - lastOffer >= 20 then
    lastOffer = GetTime()
    C_Timer.After(1 + math.random() * 4, function()
      local now = Real()
      if not now then return end
      local batch = {}
      for _, rec in pairs(now) do
        if type(rec) == "table" and IsInt(rec.ts) and (rec.ts > tt or mt == tt) then
          batch[#batch + 1] = rec
          if #batch == BATCH then
            Send(batch)
            batch = {}
          end
        end
      end
      if #batch > 0 then Send(batch) end
    end)
  end
end)

G().SYNC.DGWL = function(d)
  local c = Real()
  local list = c and type(d.w) == "table" and d.w
  if not list then return end
  local taken = false
  for i, raw in ipairs(list) do
    if i > 10 then break end
    local rec = GW.Valid(raw)
    local have = rec and c[rec.k]
    if rec and not (type(have) == "table" and IsInt(have.ts) and have.ts >= rec.ts) then
      c[rec.k] = rec
      taken = true
    end
  end
  if taken then
    G().Changed()
    ns.Fire("WISHLIST")
  end
end

-- a level as text (colored): "BiS", "Upgrade", "Nice to have"; "" for none
GW.LEVEL_COLOR = { "ff8000", "4ce64c", "8fb3d9" }
function GW.LevelText(level)
  if not level or not GW.LEVEL_COLOR[level] then return "" end
  return "|cff" .. GW.LEVEL_COLOR[level] .. ns.L["WL_LVL_" .. level] .. "|r"
end
