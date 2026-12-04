-- Officers' own fields: four columns of the member list that the officers name and fill themselves
-- (Plugins/CustomColumns.lua shows them, UI/TabManage.lua names them). Everyone reads them, officers write.
--   guild.dkp.fields = { [id] = { v = text ("" cleared), ts, by } }, kept on a DKP wipe
--     id "t1".."t4": the title of column 1..4 (at most TITLE_MAX characters)
--     id "s1".."s4": "1" when column 1..4 shows to every player, "" (default) for the officers only
--     id "<charKey>#1".."#4": a member's value in column 1..4 (at most VALUE_MAX characters)
--     id "x<dungeon key>": "1" when that raid is left out of the event planner's raid list, "" shown
--   Shared on the DKP channel (Game/DKP.lua): DSUM carries cf = { t, n }; DFLD { l = { {k, v, ts, by}, ... } }
--   Taken from officers only (by the author's rank); the newest wins.
local _, ns = ...

local Fields = {}
ns.GameFields = Fields

Fields.COUNT = 4
Fields.TITLE_MAX = 30
Fields.VALUE_MAX = 256
local BATCH = 8 -- values of up to 256 characters: fewer per message

local function Store(data)
  if not data then return nil end
  if type(data.fields) ~= "table" then data.fields = {} end
  return data.fields
end

local function All() return Store(ns.GameDKP.Data()) or {} end

-- Text as it may be stored: no escape codes ("|"), no line breaks, trimmed, at most max characters
-- (UTF-8 safe: a cut never splits a character)
function Fields.Clean(text, max)
  if type(text) ~= "string" then return nil end
  text = text:gsub("[|%c]", " "):match("^%s*(.-)%s*$")
  if #text > max then
    text = text:sub(1, max)
    -- drop a broken last character
    text = text:gsub("[\192-\255][\128-\191]*$", function(tail)
      local need = (tail:byte(1) >= 240 and 4) or (tail:byte(1) >= 224 and 3) or 2
      return #tail == need and tail or ""
    end)
  end
  return text
end

local function ValidId(id)
  if type(id) ~= "string" or #id > 70 then return nil end
  local n = tonumber(id:match("^t([1-9])$"))
  if n and n <= Fields.COUNT then return "title", n end
  n = tonumber(id:match("^s([1-9])$"))
  if n and n <= Fields.COUNT then return "show", n end
  if id:match("^x[%w_]+$") and #id <= 30 then return "show", 0 end
  local key, i = id:match("^(.+)#([1-9])$")
  i = tonumber(i)
  if key and i and i <= Fields.COUNT then return "value", i end
  return nil
end

function Fields.MayEdit()
  if ns.GameDKP.demo then return true end
  return ns.Roster.IsOfficer(ns.PlayerName()) == true
end

-- The title of column i: the officers' name for it, else nil
function Fields.Title(i)
  local rec = All()["t" .. i]
  return rec and rec.v ~= "" and rec.v or nil
end

-- Whether column i shows to every player ("1"), else to the officers only (the default)
function Fields.Public(i)
  local rec = All()["s" .. i]
  return rec ~= nil and rec.v == "1"
end

-- Whether the player sees column i: officers always, the others when the officers made it public
function Fields.Visible(i)
  return Fields.MayEdit() or Fields.Public(i)
end

-- A member's value in column i, nil when empty; second the record ({ v, ts, by })
function Fields.Value(name, i)
  if not name then return nil end
  local rec = All()[ns.Names.Key(name) .. "#" .. i]
  if not rec or rec.v == "" then return nil end
  return rec.v, rec
end

local function Set(id, text, max)
  local all = Store(ns.GameDKP.Data())
  if not all then return false, "member" end
  if not Fields.MayEdit() then return false, "rights" end
  local v = Fields.Clean(text or "", max) or ""
  local old = all[id]
  if old and old.v == v then return true end
  local rec = { v = v, by = ns.PlayerName(), ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[id] = rec
  ns.Fire("PROFILE")
  ns.GameDKP.Send("DFLD", { l = { { k = id, v = rec.v, ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

-- Whether the officers left a raid (its dungeon key, Core/Stats.lua) out of the event planner
function Fields.RaidHidden(key)
  local rec = All()["x" .. tostring(key)]
  return rec ~= nil and rec.v == "1"
end

function Fields.SetRaidHidden(key, hidden) return Set("x" .. tostring(key), hidden and "1" or "", 1) end

function Fields.SetTitle(i, text) return Set("t" .. i, text, Fields.TITLE_MAX) end
function Fields.SetValue(name, i, text) return Set(ns.Names.Key(name) .. "#" .. i, text, Fields.VALUE_MAX) end
function Fields.SetPublic(i, on) return Set("s" .. i, on and "1" or "", 1) end

-- sync ------------------------------------------------------------------------------------------------

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.v) ~= "string" then return nil end
  local kind = ValidId(raw.k)
  if not kind then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  local v = Fields.Clean(raw.v, (kind == "title" and Fields.TITLE_MAX) or (kind == "show" and 1) or Fields.VALUE_MAX)
  if not v then return nil end
  return raw.k, { v = v, ts = raw.ts, by = raw.by }
end

local function Newer(a, b)
  if not b then return true end
  if a.ts ~= b.ts then return a.ts > b.ts end
  return a.by > b.by
end

local function Digest(all)
  local t, n = 0, 0
  for _, rec in pairs(all or {}) do
    if type(rec) == "table" and type(rec.ts) == "number" then
      n = n + 1
      if rec.ts > t then t = rec.ts end
    end
  end
  return t, n
end

local lastOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(Store(data))
  summary.cf = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(Store(data))
  local theirs = type(d.cf) == "table" and d.cf or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastOffer < 20 then return end
  lastOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = Store(ns.GameDKP.RealData())
    if not now then return end
    local batch = {}
    for key, rec in pairs(now) do
      if type(rec) == "table" and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = { k = key, v = rec.v, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          ns.GameDKP.Send("DFLD", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DFLD", { l = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DFLD = function(d)
  local all = Store(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 50 then break end
    local key, rec = Validate(raw, ns.Now())
    if key and Newer(rec, all[key]) and ns.Roster.IsOfficer(rec.by) == true then
      all[key] = rec
      taken = true
    end
  end
  if taken and not ns.GameDKP.demo then ns.Fire("PROFILE") end
end
