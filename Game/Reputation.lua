-- Reputations: each character reads its own standings; the tab UI/TabReputation.lua shows them.
--   UnbrokenGMDB.repBook = { names = { [factionID] = name }, chars = { [charKey] = { name, class, ts, since,
--     f = { [factionID] = standing }, days = { ["2026-12-12"] = { [factionID] = gained } },
--     goal = { [factionID] = level 5-8 } } } }   every faction, on this computer only
--   guild.dkp.reps = { [charKey] = { v = "529:21400,749:300", ts, by } }   the guild's columns only, shared
--     (not with settings.share off), kept on a DKP wipe
--   guild.dkp.repcols = { c = { factionIDs }, ts, by }   the columns, chosen by the officers
--   DSUM carries rp = { t, n, c = ts of the columns }; DREP { l = { {k, v, ts, by}, ... } }, DRPC { c, ts, by }
-- A standing is the game's absolute number: 0 is the start of Neutral, 42000 the start of Exalted.
-- Standings are taken from the character itself only (by = that character), columns from officers.
local _, ns = ...

local R = {}
ns.GameRep = R

-- Argent Dawn, Hydraxian Waterlords, Thorium Brotherhood, Timbermaw Hold, Cenarion Circle, Zandalar Tribe,
-- Brood of Nozdormu
R.DEFAULT = { 529, 749, 59, 576, 609, 270, 910 }
R.MAX_COLS = 12
R.EXALTED = 8
local LOWEST = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }
local CAP = 43000
local SHARE_EVERY = 900 -- seconds between two messages when no new level was reached
local KEEP_DAYS = 8
local BATCH = 15

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function ValidId(id) return IsInt(id) and id > 0 and id < 1000000 end
local function ValidValue(v) return IsInt(v) and v >= LOWEST[1] and v <= 100000 end

-- The level (1 Hated .. 8 Exalted) of a standing, how far into it, how long it is
function R.Level(value)
  for level = 8, 2, -1 do
    if value >= LOWEST[level] then return level, value - LOWEST[level], (LOWEST[level + 1] or CAP) - LOWEST[level] end
  end
  return 1, value - LOWEST[1], LOWEST[2] - LOWEST[1]
end
function R.Start(level) return LOWEST[level] end

-- the client's own storage ------------------------------------------------------------------------------

local function Book()
  local db = ns.DB()
  if not db then return nil end
  if type(db.repBook) ~= "table" then db.repBook = {} end
  local book = db.repBook
  if type(book.names) ~= "table" then book.names = {} end
  if type(book.chars) ~= "table" then book.chars = {} end
  return book
end

function R.Char(key)
  local book = Book()
  return book and key and book.chars[key] or nil
end
function R.MyKey() return ns.Names.Key(ns.PlayerName()) end

-- The characters of this computer: { key, ... } by name, the one logged in first
function R.Chars()
  local book, me, list = Book(), R.MyKey(), {}
  for key in pairs(book and book.chars or {}) do list[#list + 1] = key end
  table.sort(list, function(a, b)
    if (a == me) ~= (b == me) then return a == me end
    return a < b
  end)
  return list
end

local function DataById(id)
  local api = rawget(_G, "C_Reputation")
  local data = type(api) == "table" and ns.Try(api.GetFactionDataByID, id)
  return type(data) == "table" and data or nil
end

-- A faction's name as the game gives it, else the last one seen, else UnbrokenGM's own for the usual ones
function R.Name(id)
  local data = DataById(id)
  local name = data and data.name
  if not ns.IsSecret(name) and type(name) == "string" and name ~= "" then return name end
  local book = Book()
  if book and book.names[id] then return book.names[id] end
  local key = "REP_F_" .. id
  local own = ns.L[key]
  return own ~= key and own or ns.L.REP_FACTION_N:format(id)
end

-- Every faction an officer can make a column: the usual ones, the columns now, all seen on this computer
function R.Choices()
  local book, seen, list = Book(), {}, {}
  local function Add(id)
    if not seen[id] then
      seen[id] = true
      list[#list + 1] = { id = id, name = R.Name(id) }
    end
  end
  for _, id in ipairs(R.DEFAULT) do Add(id) end
  for _, id in ipairs(R.Columns()) do Add(id) end
  for _, char in pairs(book and book.chars or {}) do
    for id in pairs(char.f or {}) do Add(id) end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  return list
end

-- the guild's storage -------------------------------------------------------------------------------------

local function Store(data)
  if not data then return nil end
  if type(data.reps) ~= "table" then data.reps = {} end
  return data.reps
end

local function CleanColumns(raw)
  if type(raw) ~= "table" then return nil end
  local list, seen = {}, {}
  for _, id in ipairs(raw) do
    if ValidId(id) and not seen[id] and #list < R.MAX_COLS then
      seen[id] = true
      list[#list + 1] = id
    end
  end
  return list
end

local function ColumnsOf(data)
  local cols = data and data.repcols
  return type(cols) == "table" and type(cols.c) == "table" and cols.c or R.DEFAULT
end
function R.Columns() return ColumnsOf(ns.GameDKP.Data()) end
local function ColumnsTs(data)
  local cols = data and data.repcols
  return type(cols) == "table" and tonumber(cols.ts) or 0
end

-- "529:21400,749:300" <-> { [529] = 21400, [749] = 300 }
local function Parse(text)
  local set, count = {}, 0
  for id, value in tostring(text or ""):gmatch("(%d+):(%-?%d+)") do
    id, value = tonumber(id), tonumber(value)
    if ValidId(id) and ValidValue(value) and count < R.MAX_COLS then
      if set[id] == nil then count = count + 1 end
      set[id] = value
    end
  end
  return set
end
local function Join(set)
  local ids, parts = {}, {}
  for id in pairs(set) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do parts[#parts + 1] = ("%d:%d"):format(id, set[id]) end
  return table.concat(parts, ",")
end

-- What is known of a member: { [factionID] = standing }, when it was read; nil when nothing is. The
-- characters of this computer from the own book (it is never older than what was shared).
function R.Of(name)
  local key = name and ns.Names.Key(name)
  if not key then return nil end
  local own = R.Char(key)
  if own and type(own.f) == "table" then return own.f, own.ts end
  local all = Store(ns.GameDKP.Data())
  local rec = all and all[key]
  if type(rec) ~= "table" then return nil end
  return Parse(rec.v), rec.ts
end

-- sharing the own character -------------------------------------------------------------------------------

local heard = {}         -- charKey -> { ts, at }: went over the channel lately (one client answers, not all)
local shareTimer
local lastShare = -math.huge

local function Send(list)
  for _, rec in ipairs(list) do heard[rec.k] = { ts = rec.ts, at = GetTime() } end
  ns.GameDKP.Send("DREP", { l = list }, "GUILD")
end

-- Whether a and b differ in what others should see at once: a faction more or less, another level
local function NewLevel(a, b)
  for id, value in pairs(a) do
    if b[id] == nil or R.Level(value) ~= R.Level(b[id]) then return true end
  end
  for id in pairs(b) do if a[id] == nil then return true end end
  return false
end

function R.Share()
  if not IsInGuild() or not ns.Settings().share or ns.GameDKP.demo or (ns.Anon and ns.Anon.on) then return end
  local data = ns.GameDKP.RealData()
  local all, key = Store(data), R.MyKey()
  local char = R.Char(key)
  if not all or not char then return end
  local set = {}
  for _, id in ipairs(ColumnsOf(data)) do set[id] = char.f[id] end
  local text, old = Join(set), all[key]
  if old and old.v == text then return end
  local wait = SHARE_EVERY - (GetTime() - lastShare)
  if old and wait > 0 and not NewLevel(set, Parse(old.v)) then
    if not shareTimer then
      shareTimer = true
      C_Timer.After(wait + 1, function()
        shareTimer = nil
        ns.SafeCall(R.Share)
      end)
    end
    return
  end
  lastShare = GetTime()
  local rec = { v = text, by = ns.PlayerName(), ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[key] = rec
  Send({ { k = key, v = rec.v, ts = rec.ts, by = rec.by } })
end

-- reading the own character -------------------------------------------------------------------------------

local function Day(ago) return date("%Y-%m-%d", time() - (ago or 0) * 86400) end

local function Read(names, known, columns)
  local api = rawget(_G, "C_Reputation")
  local count = type(api) == "table" and ns.Try(api.GetNumFactions)
  if ns.IsSecret(count) or not IsInt(count) then return nil end
  local found = {}
  local function Take(d)
    if type(d) ~= "table" or ns.AnySecret(d.factionID, d.currentStanding, d.name, d.isHeader, d.isHeaderWithRep) then return end
    if d.isHeader and not d.isHeaderWithRep then return end
    if not ValidId(d.factionID) or not ValidValue(d.currentStanding) then return end
    found[d.factionID] = d.currentStanding
    if type(d.name) == "string" and d.name ~= "" then names[d.factionID] = d.name end
  end
  for i = 1, math.min(count, 500) do Take(ns.Try(api.GetFactionDataByIndex, i)) end
  -- under a collapsed heading the list leaves them out: those known before and the guild's columns by ID
  for id in pairs(known or {}) do if found[id] == nil then Take(DataById(id)) end end
  for _, id in ipairs(columns) do if found[id] == nil then Take(DataById(id)) end end
  return next(found) and found or nil
end

function R.ReadOwn()
  if ns.Anon and ns.Anon.on then return end
  local book, me = Book(), ns.PlayerName()
  if not book or not me or me == "" then return end
  local key = ns.Names.Key(me)
  local char = book.chars[key]
  local found = Read(book.names, char and char.f, R.Columns())
  if not found then return end
  local first = not char
  if first then
    char = { f = {}, days = {}, goal = {}, since = ns.Now() }
    book.chars[key] = char
  end
  char.name = me
  local _, class = UnitClass("player")
  if type(class) == "string" and not ns.IsSecret(class) then char.class = class end
  local changed = first
  local today = Day()
  for id, value in pairs(found) do
    local old = char.f[id]
    if old ~= value then
      changed = true
      if old then
        char.days[today] = char.days[today] or {}
        char.days[today][id] = (char.days[today][id] or 0) + value - old
      end
      char.f[id] = value
    end
  end
  char.ts = ns.Now()
  local oldest = Day(KEEP_DAYS - 1)
  for day in pairs(char.days) do if day < oldest then char.days[day] = nil end end
  R.Share()
  if changed then ns.Fire("REPUTATION") end
end

-- Gained with a faction: today, in the last 7 days (today included)
function R.Gain(char, id)
  local today, week = 0, 0
  for ago = 0, 6 do
    local day = char.days and char.days[Day(ago)]
    local n = day and day[id] or 0
    week = week + n
    if ago == 0 then today = n end
  end
  return today, week
end

function R.SetGoal(key, id, level)
  local char = R.Char(key)
  if not char then return end
  if type(char.goal) ~= "table" then char.goal = {} end
  char.goal[id] = level
  ns.Fire("REPUTATION")
end

-- The goal set for a faction: level, what is missing (0: reached), days left at the pace of the last 7
-- days (nil: nothing gained in them); nil without a goal
function R.Goal(char, id)
  local level = type(char.goal) == "table" and char.goal[id]
  if not level or not LOWEST[level] then return nil end
  local missing = math.max(0, LOWEST[level] - (char.f[id] or 0))
  local _, week = R.Gain(char, id)
  if missing == 0 or week <= 0 then return level, missing, nil end
  local span = math.min(7, math.max(1, math.ceil((ns.Now() - (char.since or 0)) / 86400)))
  return level, missing, math.ceil(missing / (week / span))
end

local pending
local function Later(delay)
  if pending then return end
  pending = true
  C_Timer.After(delay, function()
    pending = nil
    if InCombatLockdown() then Later(10) return end
    ns.SafeCall(R.ReadOwn)
  end)
end

local frame = ns.CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UPDATE_FACTION")
frame:SetScript("OnEvent", function(_, event) Later(event == "PLAYER_ENTERING_WORLD" and 18 or 4) end)

-- the columns ------------------------------------------------------------------------------------------------

-- Sets the guild's columns (officers). Returns false and why.
function R.SetColumns(list)
  if not ns.GameDKP.CanEdit() then return false, "rights" end
  local data = ns.GameDKP.Data()
  local clean = CleanColumns(list)
  if not data or not clean then return false, "rights" end
  data.repcols = { c = clean, ts = math.max(ns.Now(), ColumnsTs(data) + 1), by = ns.PlayerName() }
  ns.GameDKP.Send("DRPC", data.repcols, "GUILD")
  ns.Fire("REPUTATION")
  Later(2)
  return true
end

-- sync --------------------------------------------------------------------------------------------------------

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or raw.k == "" or #raw.k > 60 then return nil end
  if not IsInt(raw.ts) or raw.ts <= 0 or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or #raw.by > 60 or ns.Names.Key(raw.by) ~= raw.k then return nil end
  if type(raw.v) ~= "string" or #raw.v > 300 then return nil end
  return raw.k, { v = Join(Parse(raw.v)), ts = raw.ts, by = raw.by }
end

local function Digest(all)
  local t, n = 0, 0
  for _, rec in pairs(all or {}) do
    if type(rec) == "table" and IsInt(rec.ts) then
      n = n + 1
      if rec.ts > t then t = rec.ts end
    end
  end
  return t, n
end

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(Store(data))
  summary.rp = { t = t, n = n, c = ColumnsTs(data) }
end)

local lastOffer, lastColumns = -math.huge, -math.huge

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local theirs = type(d.rp) == "table" and d.rp or nil
  if not theirs then return end -- (an older version has no use for them)
  local mt, mn = Digest(Store(data))
  local tt, tn, tc = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0, tonumber(theirs.c) or 0
  local mc = ColumnsTs(data)
  if tc > mc or tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
  end
  if mc > tc and ns.GameDKP.CanEdit() and GetTime() - lastColumns > 20 then
    lastColumns = GetTime()
    C_Timer.After(1 + math.random() * 3, function()
      local real = ns.GameDKP.RealData()
      if real and real.repcols then ns.GameDKP.Send("DRPC", real.repcols, "GUILD") end
    end)
  end
  if not (mt > tt or mn > tn) or GetTime() - lastOffer < 20 then return end
  lastOffer = GetTime()
  C_Timer.After(1 + math.random() * 5, function()
    local batch = {}
    for key, rec in pairs(Store(ns.GameDKP.RealData()) or {}) do
      local h = heard[key]
      local told = h and h.ts >= rec.ts and GetTime() - h.at < 60
      -- fewer records there: which ones are missing is not known, so all of them
      if (rec.ts > tt or mn > tn) and not told then
        batch[#batch + 1] = { k = key, v = rec.v, ts = rec.ts, by = rec.by }
        if #batch == BATCH then
          Send(batch)
          batch = {}
        end
      end
    end
    if #batch > 0 then Send(batch) end
  end)
end)

ns.GameDKP.SYNC.DREP = function(d)
  local all = Store(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 50 then break end
    local key, rec = Validate(raw, ns.Now())
    if key then
      heard[key] = { ts = rec.ts, at = GetTime() }
      local have = all[key]
      if type(have) ~= "table" or rec.ts > (tonumber(have.ts) or 0) then
        all[key] = rec
        taken = true
      end
    end
  end
  if taken then ns.Fire("REPUTATION") end
end

ns.GameDKP.SYNC.DRPC = function(d, sender)
  local data = ns.GameDKP.RealData()
  if not data or not IsInt(d.ts) or d.ts <= ColumnsTs(data) or d.ts > ns.Now() + 86400 then return end
  if type(d.by) ~= "string" or #d.by > 60 or not ns.Roster.IsOfficer(sender) then return end
  local clean = CleanColumns(d.c)
  if not clean then return end
  data.repcols = { c = clean, ts = d.ts, by = d.by }
  ns.Fire("REPUTATION")
  Later(3) -- the new columns of the own character
end
