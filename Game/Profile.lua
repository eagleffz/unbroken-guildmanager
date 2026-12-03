-- The player profile: what each player tells the guild about themselves. For now the Discord name.
--   Stored with the DKP data (guild.dkp.profiles = { [mainKey] = Profile }), kept on a full wipe; one per
--   player, under the main of their family (Game/Twinks.lua). Profile = { d = Discord name ("" cleared),
--   ts, by }. Shared on the DKP channel (Game/DKP.lua):
--     DSUM carries pf = { t = newest ts, n = count }
--     DPRF {l = { {k = mainKey, d, ts, by}, ... }}
-- Who may set it: the player (any character of their family, by what the guild knows of it), officers
-- (to take a name out).
local _, ns = ...

local Profile = {}
ns.GameProfile = Profile

Profile.MAX_DISCORD = 40
local BATCH = 15

local function Store(data)
  if not data then return nil end
  if type(data.profiles) ~= "table" then data.profiles = {} end
  return data.profiles
end

local function All() return Store(ns.GameDKP.Data()) or {} end

-- A Discord name as it may be stored: trimmed, no escape codes ("|"), no line breaks, at most MAX_DISCORD
function Profile.CleanDiscord(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
  if #text > Profile.MAX_DISCORD then text = text:sub(1, Profile.MAX_DISCORD) end
  return text
end

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or raw.k == "" or #raw.k > 60 then return nil end
  if type(raw.ts) ~= "number" or raw.ts <= 0 or raw.ts ~= math.floor(raw.ts) or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  local d = Profile.CleanDiscord(raw.d)
  if not d then return nil end
  return raw.k, { d = d, ts = raw.ts, by = raw.by }
end

local function Newer(a, b)
  if not b then return true end
  if a.ts ~= b.ts then return a.ts > b.ts end
  return a.by > b.by
end

-- The key a character's profile is kept under: its family's main
local function MainKey(name)
  local key = ns.Names.Key(name)
  local mains = ns.GameTwinks.Mains()
  return mains[key] or key
end
Profile.MainKey = MainKey

-- Whether author may set the profile kept under mainKey
local function MaySet(author, mainKey)
  if ns.GameDKP.demo then return true end
  if ns.Roster.IsOfficer(author) == true then return true end
  if MainKey(author) == mainKey or ns.Names.Key(author) == mainKey then return true end
  return ns.GameTwinks.SameAccount(author, mainKey)
end

-- The Discord name of a character's player, nil when none is known
function Profile.Discord(name)
  if not name then return nil end
  local all = All()
  local rec = all[MainKey(name)] or all[ns.Names.Key(name)]
  return rec and rec.d ~= "" and rec.d or nil
end

-- The profile record of the player (for "set by")
function Profile.Mine()
  return All()[MainKey(ns.PlayerName())]
end

-- Sets the player's Discord name ("" or nil clears it). Returns true, or false and why.
function Profile.SetDiscord(text, forName)
  local data = ns.GameDKP.Data()
  local all = Store(data)
  if not all then return false, "member" end
  local name = forName or ns.PlayerName()
  local key = MainKey(name)
  local author = ns.PlayerName()
  if not MaySet(author, key) then return false, "rights" end
  local old = all[key]
  local rec = { d = Profile.CleanDiscord(text or "") or "", by = author,
    ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[key] = rec
  ns.Fire("PROFILE")
  ns.GameDKP.Send("DPRF", { l = { { k = key, d = rec.d, ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

-- sync ------------------------------------------------------------------------------------------------

local function Digest(all)
  local t, n = 0, 0
  for _, rec in pairs(all) do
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
  summary.pf = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(Store(data))
  local theirs = type(d.pf) == "table" and d.pf or {}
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
        batch[#batch + 1] = { k = key, d = rec.d, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          ns.GameDKP.Send("DPRF", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then ns.GameDKP.Send("DPRF", { l = batch }, "GUILD") end
  end)
end)

ns.GameDKP.SYNC.DPRF = function(d)
  local all = Store(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 50 then break end
    local key, rec = Validate(raw, ns.Now())
    if key and Newer(rec, all[key]) and MaySet(rec.by, key) then
      all[key] = rec
      taken = true
    end
  end
  if taken and not ns.GameDKP.demo then ns.Fire("PROFILE") end
end
