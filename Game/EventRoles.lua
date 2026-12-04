-- The role a player signs up with for a guild event: tank, healer or damage. The calendar itself only
-- knows "signed up"; the role comes from UnbrokenGM and goes before what the talents say in the role
-- columns of the Events tab (UI/TabEvents.lua).
--   guild.dkp.evroles = { ["<event key>#<char key>"] = { v = "tank" | "heal" | "dps" | "" (none), ts, by } }
--     event key: Core/Events.lua Events.Key (title@stamp, stamp in calendar minutes); gone 3 days after it
--   Shared on the DKP channel (Game/DKP.lua): DSUM carries er = { t, n }; DROL { l = { {k, v, ts, by}, ... } }
--   Who may set it: the character's player (its family or account), officers.
local _, ns = ...

local Roles = {}
ns.GameEventRoles = Roles

Roles.KEEP = 3 * 1440 -- calendar minutes an event's roles stay after its start
local OK = { tank = true, heal = true, dps = true, [""] = true }
local BATCH = 20

local function Store(data)
  if not data then return nil end
  if type(data.evroles) ~= "table" then data.evroles = {} end
  return data.evroles
end

local function All() return Store(ns.GameDKP.Data()) or {} end

local function Id(eventKey, name) return tostring(eventKey) .. "#" .. ns.Names.Key(name) end

-- the start of the event an id belongs to (calendar minutes), nil when not readable
local function StampOf(id)
  return tonumber(id:match("@(%d+)#[^#]+$"))
end

local function MaySet(author, name)
  if ns.GameDKP.demo then return true end
  if ns.Roster.IsOfficer(author) == true then return true end
  if ns.Names.Same(author, name) then return true end
  local P = ns.GameProfile
  if P and P.MainKey and P.MainKey(author) == P.MainKey(name) then return true end
  return ns.GameTwinks and ns.GameTwinks.SameAccount and ns.GameTwinks.SameAccount(author, ns.Names.Key(name)) or false
end

-- The role name signed up with for the event, nil when none was chosen
function Roles.Get(eventKey, name)
  if not eventKey or not name then return nil end
  local rec = All()[Id(eventKey, name)]
  return rec and rec.v ~= "" and rec.v or nil
end

local function Prune(all)
  local now = ns.GameEvents and ns.GameEvents.Now and ns.GameEvents.Now()
  if not now then return end
  for id in pairs(all) do
    local stamp = StampOf(id)
    if not stamp or stamp + Roles.KEEP < now then all[id] = nil end
  end
end

-- Sets the player's role for an event ("" clears it). Returns true, or false and why.
function Roles.Set(eventKey, role, forName)
  local all = Store(ns.GameDKP.Data())
  if not all then return false, "member" end
  if not OK[role or ""] then return false, "role" end
  local name = forName or ns.PlayerName()
  local author = ns.PlayerName()
  if not MaySet(author, name) then return false, "rights" end
  local id = Id(eventKey, name)
  if #id > 160 then return false, "long" end
  local old = all[id]
  if old and old.v == (role or "") then return true end
  local rec = { v = role or "", by = author, ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[id] = rec
  Prune(all)
  ns.Fire("EVENTS", "role", eventKey)
  ns.GameDKP.Send("DROL", { l = { { k = id, v = rec.v, ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

-- sync ------------------------------------------------------------------------------------------------

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or #raw.k > 160 or not StampOf(raw.k) then return nil end
  if type(raw.v) ~= "string" or not OK[raw.v] then return nil end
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
  summary.er = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(Store(data))
  local theirs = type(d.er) == "table" and d.er or {}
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
          ns.GameDKP.Send("DROL", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DROL", { l = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DROL = function(d)
  local all = Store(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 60 then break end
    local key, rec = Validate(raw, ns.Now())
    local name = key and key:match("#([^#]+)$")
    if key and name and Newer(rec, all[key]) and MaySet(rec.by, name) then
      all[key] = rec
      taken = true
    end
  end
  if taken and not ns.GameDKP.demo then ns.Fire("EVENTS", "role") end
end
