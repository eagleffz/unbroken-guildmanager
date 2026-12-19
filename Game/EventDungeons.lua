-- The dungeon or raid picked for a guild event in the form of the Events tab. WoW Forever's calendar keeps
-- no dungeon (no pictures to pick), and reading it back from the title picked wrong ones (LBRS / UBRS), so
-- UnbrokenGM keeps the pick itself and tells the guild (UI/TabEvents.lua: picture, levels, group size).
--   guild.dkp.evdungeons = { ["<event key>"] = { v = catalog key (Core/Stats.lua) | "" (none), ts, by } }
--     event key: Core/Events.lua Events.Key (title@stamp, stamp in calendar minutes); gone 3 days after it
--   Shared on the DKP channel (Game/DKP.lua): DSUM carries ed = { t, n }; DEVD { l = { {k, v, ts, by}, ... } }
local _, ns = ...

local ED = {}
ns.GameEventDungeons = ED

ED.KEEP = 3 * 1440 -- calendar minutes a pick stays after the event's start
local BATCH = 20

local function Store(data)
  if not data then return nil end
  if type(data.evdungeons) ~= "table" then data.evdungeons = {} end
  return data.evdungeons
end

local function All() return Store(ns.GameDKP.Data()) or {} end

-- the start of the event a key belongs to (calendar minutes), nil when not readable
local function StampOf(key)
  return tonumber(tostring(key):match("@(%d+)$"))
end

local function KeyOk(v) return type(v) == "string" and #v <= 30 and v:match("^[%w_]*$") ~= nil end

-- The catalog key picked for the event, nil when none
function ED.Get(eventKey)
  if ns.GameEvents.IsPrivate(eventKey) then
    local kept = ns.GameEvents.PrivateStore(eventKey)
    return kept and KeyOk(kept.dungeon) and kept.dungeon ~= "" and kept.dungeon or nil
  end
  local rec = eventKey and All()[eventKey]
  return rec and rec.v ~= "" and rec.v or nil
end

local function Prune(all)
  local now = ns.GameEvents and ns.GameEvents.Now and ns.GameEvents.Now()
  if not now then return end
  for key in pairs(all) do
    local stamp = StampOf(key)
    if not stamp or stamp + ED.KEEP < now then all[key] = nil end
  end
end

-- Sets the pick of an event ("" or nil: none). old: the event's key before an edit (its pick goes away).
function ED.Set(eventKey, dungeonKey, old)
  -- a private event: the pick stays in this client (Game/Events.lua PrivateStore), the guild hears nothing
  if ns.GameEvents.IsPrivate(eventKey) then
    local kept = KeyOk(dungeonKey or "") and ns.GameEvents.PrivateStore(eventKey, true)
    if not kept then return false end
    kept.dungeon = dungeonKey or ""
    ns.Fire("EVENTS", "dungeon", eventKey)
    return true
  end
  local all = Store(ns.GameDKP.Data())
  if not all or not StampOf(eventKey) or #eventKey > 160 then return false end
  dungeonKey = dungeonKey or ""
  if not KeyOk(dungeonKey) then return false end
  local now = ns.Now()
  local list = {}
  local function Put(key, v)
    local had = all[key]
    if had and had.v == v then return end
    if not had and v == "" then return end
    local rec = { v = v, by = ns.PlayerName() or "?", ts = math.max(now, (had and had.ts or 0) + 1) }
    all[key] = rec
    list[#list + 1] = { k = key, v = rec.v, ts = rec.ts, by = rec.by }
  end
  if old and old ~= eventKey and StampOf(old) then Put(old, "") end
  Put(eventKey, dungeonKey)
  Prune(all)
  if #list == 0 then return true end
  ns.Fire("EVENTS", "dungeon", eventKey)
  ns.GameDKP.Send("DEVD", { l = list }, "GUILD")
  return true
end

-- sync ------------------------------------------------------------------------------------------------

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or #raw.k > 160 or not StampOf(raw.k) then return nil end
  if not KeyOk(raw.v) then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  return raw.k, { v = raw.v, ts = raw.ts, by = raw.by }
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
  local all = Store(data)
  if all then Prune(all) end
  local t, n = Digest(all)
  summary.ed = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(Store(data))
  local theirs = type(d.ed) == "table" and d.ed or {}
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
      if type(rec) == "table" and type(rec.ts) == "number" and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = { k = key, v = rec.v, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          ns.GameDKP.Send("DEVD", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DEVD", { l = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DEVD = function(d)
  local all = Store(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 60 then break end
    local key, rec = Validate(raw, ns.Now())
    if key and Newer(rec, all[key]) then
      all[key] = rec
      taken = true
    end
  end
  if taken and not ns.GameDKP.demo then ns.Fire("EVENTS", "dungeon") end
end
