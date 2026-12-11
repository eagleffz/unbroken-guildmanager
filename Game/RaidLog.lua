-- The raid archive (1.57.0): what happened in a raid, recorded on the client that started it (the loot
-- master, Game/DKP.lua StartRaid) and kept by the whole guild. The view is UI/RaidArchive.lua (raid planner).
--   guild.dkp.raidlogs = { [id] = Log }     id = "<author key>#<start>"
--   Log = { id, ts (last change), by (author), name, p (line-up id or nil), g (DKP pool or nil), st, en (nil
--           while it runs), n = { names that were there }, e = { Event, ... }, del = true (deleted) }
--   Event = { t (seconds after st), k, a, b }:
--     "kill" / "wipe"  a = boss, b = seconds the fight took
--     "drop"           a = item id, b = boss (or "" for trash)    items from RL.QUALITY on, from corpses
--     "get"            a = item id, b = name                      "X receives loot" lines (also loot the
--                                                                  addon did not hand out)
--     "join" / "leave" a = name (guild members of the group)
--   The DKP entries of the raid (loot with DKP, SR, LC, disenchanted; boss DKP, bonuses) are not copied: the
--   view reads them from the DKP ledger (author = the log's author, time within the raid).
--   guild.dkp.raidarch = { [line-up id] = { a = true|false, ts, by } }   line-ups put into the archive by hand
-- Shared on the DKP channel (Game/DKP.lua): DSUM carries rl = {t, n} and ra = {t, n};
--   DRLG { r = Log }   one log (after a boss, at the end, on an edit, offered after a summary)
--   DRLA { l = { {k, a, ts, by}, ... } }
-- Taken when the author (or the sender) is an officer; the newer ts wins.
local _, ns = ...

local RL = {}
ns.GameRaidLog = RL

RL.KEEP = 100          -- logs kept (the newest by start); deleted ones stay 60 days as such
RL.QUALITY = 3         -- drops from rare on
RL.MAX_EVENTS = 400
RL.MAX_NAMES = 60
local TOMB = 60 * 86400
local BOSS_LOOT = 300  -- a corpse opened this long after a kill is the boss's

local function G() return ns.GameDKP end

local function Store(data, field)
  if not data then return nil end
  if type(data[field]) ~= "table" then data[field] = {} end
  return data[field]
end

local function Logs() return Store(G().Data(), "raidlogs") or {} end
local function Arch() return Store(G().Data(), "raidarch") or {} end

local function Changed() ns.Fire("RAIDLOG") end

-- reading -----------------------------------------------------------------------------------------------

-- The logs not deleted, newest first
function RL.List()
  local list = {}
  for _, rec in pairs(Logs()) do
    if type(rec) == "table" and not rec.del then list[#list + 1] = rec end
  end
  table.sort(list, function(a, b) return (a.st or 0) > (b.st or 0) end)
  return list
end

function RL.Get(id)
  local rec = id and Logs()[id]
  return type(rec) == "table" and not rec.del and rec or nil
end

-- Whether a line-up is in the archive
function RL.Archived(planId)
  local rec = planId and Arch()[planId]
  return type(rec) == "table" and rec.a == true
end

-- The DKP entries of a log: the author's entries from its start to its end (the end: now while it runs),
-- oldest first, undone ones left out
-- (the ledger's loot and DKP entries by author, oldest first, worked out once per ledger change)
local byAuthor = {}
local function Authors(data)
  if byAuthor.version == G().version and byAuthor.data == data then return byAuthor.map end
  local _, undone = G().Standings()
  local map = {}
  for id, e in pairs(data.entries or {}) do
    if type(e) == "table" and type(e.by) == "string" and (e.k == "loot" or e.k == "award" or e.k == "adjust")
      and not (undone and undone[id]) then
      local key = ns.Names.Key(e.by)
      map[key] = map[key] or {}
      table.insert(map[key], e)
    end
  end
  for _, list in pairs(map) do table.sort(list, function(a, b) return (a.ts or 0) < (b.ts or 0) end) end
  byAuthor = { version = G().version, data = data, map = map }
  return map
end

function RL.Entries(rec)
  local data = G().Data()
  local list = {}
  if not data or type(rec) ~= "table" or type(rec.by) ~= "string" then return list end
  local from, to = rec.st or 0, (rec.en or ns.Now()) + 60
  for _, e in ipairs(Authors(data)[ns.Names.Key(rec.by)] or {}) do
    if (e.ts or 0) > to then break end
    if (e.ts or 0) >= from then list[#list + 1] = e end
  end
  return list
end

-- recording ---------------------------------------------------------------------------------------------

local cur            -- the log being written (also in the store)
local pulled = {}    -- encounter -> GetTime() of its start
local lastKill       -- { name, at = ns.Now() }
local seenLoot = {}  -- corpse loot keys already written
local inGroup = {}   -- name key -> name of the guild members in the group last read
local seenNames = {} -- name keys already in cur.n

local function Add(k, a, b)
  if not cur or #cur.e >= RL.MAX_EVENTS then return end
  cur.e[#cur.e + 1] = { math.max(0, ns.Now() - cur.st), k, a, b }
  cur.ts = math.max(ns.Now(), (cur.ts or 0) + 1)
  Changed()
end

local lastShare = -math.huge
local function Share(force)
  if not cur then return end
  if not force and GetTime() - lastShare < 30 then return end
  lastShare = GetTime()
  G().Send("DRLG", { r = cur }, "GUILD")
end

local function Seen(name)
  local key = ns.Names.Key(name)
  if seenNames[key] then return end
  seenNames[key] = true
  if #cur.n < RL.MAX_NAMES then cur.n[#cur.n + 1] = name end
end

local function ReadGroup(quiet)
  if not cur then return end
  local now = {}
  for _, name in ipairs(G().GroupMembers()) do now[ns.Names.Key(name)] = name end
  for key, name in pairs(now) do
    if not inGroup[key] then
      Seen(name)
      if not quiet then Add("join", name) end
    end
  end
  for key, name in pairs(inGroup) do
    if not now[key] and not quiet then Add("leave", name) end
  end
  inGroup = now
end

local function Begin(raid)
  local all = Store(G().Data(), "raidlogs")
  if not all then return end
  local me = ns.PlayerName()
  local id = ns.Names.Key(me) .. "#" .. (raid.start or ns.Now())
  -- (after a /reload while the raid runs: the same log goes on)
  cur = type(all[id]) == "table" and not all[id].del and all[id] or nil
  if not cur then
    cur = { id = id, ts = ns.Now(), by = me, name = raid.label or ns.L.HUD_RAID, g = raid.group, st = raid.start or ns.Now(),
      n = {}, e = {} }
    all[id] = cur
  end
  cur.en = nil
  cur.p = cur.p or raid.plan
  inGroup, seenLoot, pulled, lastKill, seenNames = {}, {}, {}, nil, {}
  for _, name in ipairs(cur.n) do seenNames[ns.Names.Key(name)] = true end
  ReadGroup(true)
  Changed()
  Share(true)
end

local function Finish()
  if not cur then return end
  ReadGroup(true)
  cur.en = ns.Now()
  cur.ts = math.max(ns.Now(), (cur.ts or 0) + 1)
  local done = cur
  cur = nil
  Changed()
  G().Send("DRLG", { r = done }, "GUILD")
  RL.Prune()
end

-- the raid started or ended (Game/DKP.lua fires DKP_RAID on both, and on other changes)
local function OnRaid()
  local raid = G().Raid()
  if raid and (not cur or cur.st ~= raid.start) then
    if cur then Finish() end
    Begin(raid)
  elseif raid and cur then
    if not cur.p and raid.plan then cur.p = raid.plan end
  elseif not raid and cur then
    Finish()
  end
end
ns.On("DKP_RAID", OnRaid)

local function Text(v, n)
  if type(v) ~= "string" or ns.IsSecret(v) or v == "" then return nil end
  return v:sub(1, n)
end

local function OnEncounterStart(id)
  if not cur or ns.IsSecret(id) then return end
  pulled[id] = GetTime()
end

local function OnEncounterEnd(id, name, _, _, success)
  if not cur or ns.AnySecret(id, success) then return end
  local boss = Text(name, 60) or ns.L.DKP_BOSS
  local took = pulled[id] and math.floor(GetTime() - pulled[id] + 0.5) or 0
  pulled[id] = nil
  if success == 1 then
    lastKill = { name = boss, at = ns.Now() }
    Add("kill", boss, took)
  else
    Add("wipe", boss, took)
  end
  Share(true)
end

local function ItemOf(link)
  local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
  if not id then return nil end
  local quality = select(3, ns.Try(rawget(_G, "GetItemInfo"), link))
  if ns.IsSecret(quality) or type(quality) ~= "number" then
    local item = rawget(_G, "C_Item")
    quality = item and item.GetItemQualityByID and ns.Try(item.GetItemQualityByID, id)
  end
  if ns.IsSecret(quality) or type(quality) ~= "number" then
    quality = select(2, ns.News.LinkInfo(link))
  end
  return id, quality
end

local function OnLootOpened()
  if not cur then return end
  local source = (lastKill and ns.Now() - lastKill.at <= BOSS_LOOT) and lastKill.name or ""
  for slot = 1, ns.Try(rawget(_G, "GetNumLootItems")) or 0 do
    local link = ns.Try(rawget(_G, "GetLootSlotLink"), slot)
    if type(link) == "string" and not ns.IsSecret(link) then
      local id, quality = ItemOf(link)
      if id and quality and quality >= RL.QUALITY then
        local guid = ns.Try(rawget(_G, "GetLootSourceInfo"), slot)
        local key = ((type(guid) == "string" and not ns.IsSecret(guid)) and guid or "?") .. ":" .. slot .. ":" .. id
        if not seenLoot[key] then
          seenLoot[key] = true
          Add("drop", id, source)
        end
      end
    end
  end
end

local function LootFormats()
  return { item = rawget(_G, "LOOT_ITEM"), multiple = rawget(_G, "LOOT_ITEM_MULTIPLE"),
    self = rawget(_G, "LOOT_ITEM_SELF"), selfMultiple = rawget(_G, "LOOT_ITEM_SELF_MULTIPLE") }
end

local function OnLootLine(text)
  if not cur or ns.AnySecret(text) or type(text) ~= "string" then return end
  local loot = ns.News.ParseLoot(text, LootFormats())
  if not loot then return end
  local id, quality = ItemOf(loot.link)
  if not id or not quality or quality < RL.QUALITY then return end
  local name = loot.self and ns.PlayerName() or Text(loot.name, 60)
  if name then Add("get", id, name) end
end

local groupPending = false
local frame = ns.CreateFrame("Frame")
for _, event in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "LOOT_OPENED", "CHAT_MSG_LOOT", "GROUP_ROSTER_UPDATE",
  "PLAYER_ENTERING_WORLD" }) do
  pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "ENCOUNTER_START" then ns.SafeCall(OnEncounterStart, ...)
  elseif event == "ENCOUNTER_END" then ns.SafeCall(OnEncounterEnd, ...)
  elseif event == "LOOT_OPENED" then ns.SafeCall(OnLootOpened)
  elseif event == "CHAT_MSG_LOOT" then ns.SafeCall(OnLootLine, ...)
  elseif event == "PLAYER_ENTERING_WORLD" then
    C_Timer.After(5, function() ns.SafeCall(OnRaid) end)
  elseif cur and not groupPending then
    groupPending = true
    C_Timer.After(3, function()
      groupPending = false
      ns.SafeCall(ReadGroup)
    end)
  end
end)

-- The log being written on this client (nil: none)
function RL.Current() return cur end

-- changing (officers) -----------------------------------------------------------------------------------

local function Touch(rec)
  rec.ts = math.max(ns.Now(), (rec.ts or 0) + 1)
  Changed()
  G().Send("DRLG", { r = rec }, "GUILD")
end

function RL.Rename(id, name)
  local rec = RL.Get(id)
  name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
  if not rec or not G().CanEdit() or name == "" then return false end
  rec.name = name:sub(1, 40)
  Touch(rec)
  return true
end

function RL.Delete(id)
  local rec = RL.Get(id)
  if not rec or not G().CanEdit() or rec == cur then return false end
  local tomb = { id = rec.id, by = rec.by, st = rec.st, del = true, ts = rec.ts }
  Logs()[id] = tomb
  Touch(tomb)
  return true
end

-- Puts a line-up into the archive (on = true) or back
function RL.SetArchived(planId, on)
  local all = Store(G().Data(), "raidarch")
  if not all or type(planId) ~= "string" or #planId > 60 or not G().CanEdit() then return false end
  local had = all[planId]
  local rec = { a = on and true or false, by = ns.PlayerName() or "?", ts = math.max(ns.Now(), (had and had.ts or 0) + 1) }
  all[planId] = rec
  Changed()
  G().Send("DRLA", { l = { { k = planId, a = rec.a, ts = rec.ts, by = rec.by } } }, "GUILD")
  return true
end

-- The newest RL.KEEP logs stay; tombstones go after 60 days
function RL.Prune()
  local all = Store(G().RealData(), "raidlogs")
  if not all then return end
  local alive = {}
  for id, rec in pairs(all) do
    if type(rec) ~= "table" then
      all[id] = nil
    elseif rec.del then
      if (rec.ts or 0) + TOMB < ns.Now() then all[id] = nil end
    else
      alive[#alive + 1] = rec
    end
  end
  table.sort(alive, function(a, b) return (a.st or 0) > (b.st or 0) end)
  for i = RL.KEEP + 1, #alive do
    if alive[i] ~= cur then all[alive[i].id] = nil end
  end
end

-- sync ------------------------------------------------------------------------------------------------

local function IsInt(n) return type(n) == "number" and n == math.floor(n) end

local function Trusted(by, sender)
  return ns.Roster.IsOfficer(by) == true or (sender and ns.Roster.IsOfficer(sender) == true)
end

-- A clean copy of a log from the channel, nil when it can't be used
local function ValidLog(raw, now)
  if type(raw) ~= "table" or type(raw.id) ~= "string" or #raw.id > 80 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  if not IsInt(raw.ts) or raw.ts <= 0 or raw.ts > now + 86400 then return nil end
  if not IsInt(raw.st) or raw.st <= 0 or raw.st > now + 86400 then return nil end
  if raw.del then return { id = raw.id, by = raw.by, st = raw.st, ts = raw.ts, del = true } end
  local rec = { id = raw.id, by = raw.by, st = raw.st, ts = raw.ts, n = {}, e = {} }
  rec.name = type(raw.name) == "string" and raw.name:sub(1, 40) or "?"
  rec.p = type(raw.p) == "string" and #raw.p <= 60 and raw.p or nil
  rec.g = type(raw.g) == "string" and #raw.g <= 60 and raw.g or nil
  rec.en = IsInt(raw.en) and raw.en >= raw.st and raw.en or nil
  for i, name in ipairs(type(raw.n) == "table" and raw.n or {}) do
    if i > RL.MAX_NAMES then break end
    if type(name) == "string" and name ~= "" and #name <= 60 then rec.n[#rec.n + 1] = name end
  end
  for i, e in ipairs(type(raw.e) == "table" and raw.e or {}) do
    if i > RL.MAX_EVENTS then break end
    if type(e) == "table" and IsInt(e[1]) and e[1] >= 0 and type(e[2]) == "string" and #e[2] <= 6 then
      local a, b = e[3], e[4]
      if (type(a) == "string" and #a <= 60 or IsInt(a)) and (b == nil or type(b) == "string" and #b <= 60 or IsInt(b)) then
        rec.e[#rec.e + 1] = { e[1], e[2], a, b }
      end
    end
  end
  return rec
end

local function Newer(a, b)
  if not b then return true end
  if a.ts ~= b.ts then return a.ts > b.ts end
  return (a.by or "") > (b.by or "")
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

table.insert(G().summaryParts, function(summary, data)
  local t, n = Digest(Store(data, "raidlogs"))
  summary.rl = { t = t, n = n }
  t, n = Digest(Store(data, "raidarch"))
  summary.ra = { t = t, n = n }
end)

local lastOffer = { rl = -math.huge, ra = -math.huge }

-- another client's summary: ask back when it has more, offer what it lacks
local function Compare(key, field, d, data, offer)
  local mt, mn = Digest(Store(data, field))
  local theirs = type(d[key]) == "table" and d[key] or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() G().SendSummary() end)
    return
  end
  if GetTime() - lastOffer[key] < 30 then return end
  lastOffer[key] = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local all = Store(G().RealData(), field)
    if all then offer(all, tt, mt) end
  end)
end

table.insert(G().summaryReaders, function(d, _, data)
  Compare("rl", "raidlogs", d, data, function(all, tt, mt)
    -- one log per message, at most ten per offer (the next summary brings the rest)
    local list = {}
    for _, rec in pairs(all) do
      if type(rec) == "table" and type(rec.ts) == "number" and (rec.ts > tt or mt == tt) and rec ~= cur then
        list[#list + 1] = rec
      end
    end
    table.sort(list, function(a, b) return a.ts > b.ts end)
    for i = 1, math.min(10, #list) do G().Send("DRLG", { r = list[i] }, "GUILD") end
  end)
  Compare("ra", "raidarch", d, data, function(all, tt, mt)
    local batch = {}
    for key, rec in pairs(all) do
      if type(rec) == "table" and type(rec.ts) == "number" and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = { k = key, a = rec.a, ts = rec.ts, by = rec.by }
        if #batch == 30 then
          G().Send("DRLA", { l = batch }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then G().Send("DRLA", { l = batch }, "GUILD") end
  end)
end)

G().SYNC.DRLG = function(d, sender)
  local all = Store(G().RealData(), "raidlogs")
  local rec = all and ValidLog(d.r, ns.Now())
  if not rec or not Trusted(rec.by, sender) then return end
  -- the own running log is written here, not taken back from others
  if cur and rec.id == cur.id then return end
  if not Newer(rec, all[rec.id]) then return end
  all[rec.id] = rec
  RL.Prune()
  if not G().demo then Changed() end
end

G().SYNC.DRLA = function(d, sender)
  local all = Store(G().RealData(), "raidarch")
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 60 then break end
    if type(raw) == "table" and type(raw.k) == "string" and #raw.k <= 60 and IsInt(raw.ts) and raw.ts <= ns.Now() + 86400
      and type(raw.by) == "string" and #raw.by <= 60 and Trusted(raw.by, sender) then
      local rec = { a = raw.a == true, ts = raw.ts, by = raw.by }
      if Newer(rec, all[raw.k]) then
        all[raw.k] = rec
        taken = true
      end
    end
  end
  if taken and not G().demo then Changed() end
end
