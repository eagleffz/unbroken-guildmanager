-- The officers' dashboard (UI/OfficerDashboard.lua): who came, who went, and what the officers have to do.
-- Kept per guild, and shared between the officers (the sync at the end of this file):
--   guild.officerFeed = {
--     known   = { [key] = { n = name, c = classFile, l = level, r = rank name, ri = rank index, no = note,
--                 on = officer note, d = days offline, mk = main's key or nil, s = last seen } },
--     missing = { [key] = first scan they were missing from },
--     events  = { { id, k = "join" | "left" | "mainLeft" | "rank" | "note" | "back", key, n, c, l, r, ts,
--                   u = last change (the sync), how = "quit" | "remove", by = who removed / promoted them,
--                   main = main's name (a twink that left), alts = { name, ... } (a main that left: its
--                   twinks still in the guild then), bl = true (joined while on the blacklist),
--                   from, to = old and new rank or note, up = true (promoted), f = "pub" | "off" (which note),
--                   days = how long they were away (back), done = true and db = by whom (closed) }, ... },
--     seen    = when the player last looked at the dashboard }
-- Rank, note and "back" come from comparing the roster with the one before (a rank change names who
-- did it when the event log has it). Many at once (ranks moved in Guild Control, a roster without
-- notes) are taken as they are, without events.
-- A member counts as gone only after a complete roster scan (Roster.lastComplete) misses them, and then
-- only when the guild event log names the leave, or they stay missing for CONFIRM: a roster the game
-- hands out half (seen after logins) would otherwise send half the guild out and back in. When more than
-- a fifth go missing at once, only the event log counts.
-- The first scan in a guild only takes the roster as it is (no flood of "joined").
local _, ns = ...

local Feed = {}
ns.GameOfficerFeed = Feed

Feed.CONFIRM = 30 * 60       -- missing this long without a line in the event log: gone
Feed.KEEP = 300              -- events kept, the newest
Feed.KEEP_DAYS = 60          -- events older than this go (an open "main left" stays)
Feed.WEEK_DAYS = 7           -- the tiles' "this week"
-- the guild's settings (Management tab, Core/DKP.lua ofd...), read anew by Feed.Thresholds()
Feed.NEW_DAYS = 14           -- new members: joined within this many days; also how long a return shows
Feed.PROBATION_DAYS = 14     -- on the probation rank at least this long: promotion to check
Feed.INACTIVE_DAYS = 30      -- every character of a player offline this long: inactive
Feed.PROBATION_RANK = 0      -- 0: the lowest rank, else its place from the top (1 = guild master)
local MASS = 0.2             -- more than this share of the members changed rank or note in one scan: no events

function Feed.Thresholds()
  local config = ns.GameDKP and ns.GameDKP.Config and ns.GameDKP.Config()
  if not config then return end
  Feed.NEW_DAYS = config.ofdNew or Feed.NEW_DAYS
  Feed.PROBATION_DAYS = config.ofdProb or Feed.PROBATION_DAYS
  Feed.INACTIVE_DAYS = config.ofdInactive or Feed.INACTIVE_DAYS
  Feed.PROBATION_RANK = config.ofdProbRank or 0
end

-- the rank index (0 = guild master) of the probation rank, nil when unknown
function Feed.ProbationRankIndex()
  local num = ns.Roster.NumRanks and ns.Roster.NumRanks()
  if not num or num < 2 then return nil end
  if Feed.PROBATION_RANK > 0 then return math.min(Feed.PROBATION_RANK, num) - 1 end
  return num - 1
end

local version = 0
Feed.version = 0

local function Changed()
  version = version + 1
  Feed.version = version
  ns.Fire("OFFICER_FEED")
end

-- the store, nil without guild or with made-up names and members (pictures, stress test)
local function Book()
  if (ns.Anon and ns.Anon.on) or (ns.Stress and ns.Stress.on) then return nil end
  local guild = ns.GuildData and ns.GuildData()
  if not guild then return nil end
  local f = guild.officerFeed
  if type(f) ~= "table" then
    f = {}
    guild.officerFeed = f
  end
  if type(f.known) ~= "table" then f.known = {} end
  if type(f.missing) ~= "table" then f.missing = {} end
  if type(f.events) ~= "table" then f.events = {} end
  f.seen = tonumber(f.seen) or 0
  if f.v ~= 2 then -- (1.52.0 had no change stamp u yet)
    for _, ev in ipairs(f.events) do ev.u = ev.u or ev.ts end
    f.v = 2
  end
  return f
end
Feed.Book = Book

local function L() return ns.L end

local function Notify(text)
  if ns.GameDKP and ns.GameDKP.CanEdit and ns.GameDKP.CanEdit() == true then
    ns.Print(text .. " |cff9a917f" .. L().OFD_CHAT_HINT .. "|r")
  end
end

local function Today() return ns.Tenure.Day(ns.Now()) end

-- the main of every member in a family: { [key] = mainKey } (Game/Twinks.lua)
local function Mains()
  return ns.GameTwinks and ns.GameTwinks.Mains() or {}
end

local function ActiveLinks()
  return ns.Family.ActiveLinks(ns.GameTwinks and ns.GameTwinks.Links() or {})
end

-- events ------------------------------------------------------------------------------------------------

local function Prune(f)
  local events, now = f.events, ns.Now()
  table.sort(events, function(a, b) return (a.ts or 0) > (b.ts or 0) end)
  local kept = {}
  for _, ev in ipairs(events) do
    local open = ev.k == "mainLeft" and not ev.done
    if open or (#kept < Feed.KEEP and now - (ev.ts or 0) < Feed.KEEP_DAYS * 86400) then kept[#kept + 1] = ev end
  end
  f.events = kept
end

-- One join or leave seen by two officers is one event: the same member, the same direction, at most
-- MATCH apart (the times differ: one read the event log, the other waited out CONFIRM)
local SIDE = { join = "in", left = "out", mainLeft = "out" }
local MATCH = 2 * 86400

-- (a rank or note change is the same one with the same new value; a return within MATCH)
local function Same(have, ev)
  if have.key ~= ev.key or math.abs((have.ts or 0) - (ev.ts or 0)) > MATCH then return false end
  if SIDE[ev.k] then return SIDE[have.k] == SIDE[ev.k] end
  return have.k == ev.k and have.to == ev.to and have.f == ev.f
end

local function Find(f, ev)
  for _, have in ipairs(f.events) do
    if Same(have, ev) then return have end
  end
  return nil
end

-- What ev knows and have does not goes into have. True when have changed.
local function Fold(have, ev)
  local changed = false
  for _, field in ipairs({ "how", "by", "main", "c", "l", "r", "from", "days" }) do
    if have[field] == nil and ev[field] ~= nil then
      have[field] = ev[field]
      changed = true
    end
  end
  if ev.k == "mainLeft" and have.k ~= "mainLeft" then
    have.k = "mainLeft"
    changed = true
  end
  if ev.bl and not have.bl then
    have.bl = true
    changed = true
  end
  if ev.alts then
    have.alts = have.alts or {}
    for _, name in ipairs(ev.alts) do
      local listed = false
      for _, mine in ipairs(have.alts) do
        if ns.Names.Same(mine, name) then listed = true break end
      end
      if not listed then
        have.alts[#have.alts + 1] = name
        changed = true
      end
    end
    table.sort(have.alts)
  end
  if ev.done and not have.done then
    have.done, have.db = true, ev.db
    changed = true
  end
  return changed
end

-- Adds ev, or folds it into the event it is: returns the stored event, whether it is new, whether
-- anything changed
local function Add(f, ev)
  local have = Find(f, ev)
  if have then return have, false, Fold(have, ev) end
  ev.id = ev.k .. ":" .. ev.key .. ":" .. tostring(ev.ts)
  ev.u = ev.u or ns.Now()
  table.insert(f.events, ev)
  Prune(f)
  return ev, true, true
end

local Share -- (below: sends events to the other officers)

-- an event this UnbrokenGM saw itself: stored, and to the other officers when it is news to them
local function Record(f, ev)
  local stored, new, changed = Add(f, ev)
  if changed and not new then stored.u = math.max(ns.Now(), (stored.u or 0) + 1) end
  if changed then Share({ stored }) end
  return new
end

-- the twinks of mainKey still in the guild, by the roster as it was (known) and the links set by hand
local function AltsOf(f, mainKey)
  local alts, listed = {}, {}
  local function Take(key)
    local m = ns.Roster.Find(key)
    if m and key ~= mainKey and not listed[m.key] then
      listed[m.key] = true
      alts[#alts + 1] = m.name
    end
  end
  for key, rec in pairs(f.known) do
    if rec.mk == mainKey then Take(key) end
  end
  for key, link in pairs(ActiveLinks()) do
    if link.s == "alt" and link.m and ns.Names.Key(link.m) == mainKey then Take(key) end
  end
  table.sort(alts)
  return alts
end

local function Left(f, key, rec, log, now)
  local ts = log and math.min(now, now - math.floor((log.ago or 0) * 86400)) or (f.missing[key] or now)
  local alts = AltsOf(f, key)
  local ev = { k = #alts > 0 and "mainLeft" or "left", key = key, n = rec.n or key, c = rec.c, l = rec.l, r = rec.r,
    ts = ts, how = log and log.kind or nil, by = log and log.by or nil, alts = #alts > 0 and alts or nil }
  if rec.mk then
    local main = f.known[rec.mk]
    ev.main = main and main.n or rec.mk
  end
  local new = Record(f, ev)
  f.known[key], f.missing[key] = nil, nil
  if new and ev.k == "mainLeft" then Notify(L().OFD_CHAT_MAIN_LEFT:format(ev.n, #alts, table.concat(alts, ", "))) end
end

local function Joined(f, m, now)
  local ago = tonumber(m.joinedDaysAgo)
  local ts = ago and ago < 2 and math.min(now, now - math.floor(ago * 86400)) or now
  local ev = { k = "join", key = m.key, n = m.name, c = m.classFile, l = m.level, r = m.rank, ts = ts }
  if ns.GameBlacklist and ns.GameBlacklist.Find(m.name) then ev.bl = true end
  if Record(f, ev) and ev.bl then Notify(L().OFD_CHAT_BLACKLIST:format(m.name)) end
end

local function DaysOff(m) return m.online and 0 or (tonumber(m.daysOffline) or 0) end

-- What changed for member m since the roster before (rec): { ev, ... } of kinds rank, note, back.
-- Values never seen before (a snapshot of an older version) give nothing.
local function Changes(rec, m, now)
  local list = {}
  local base = { key = m.key, n = m.name, c = m.classFile, l = m.level, r = m.rank, ts = now }
  local function Ev(fields)
    local ev = {}
    for k, v in pairs(base) do ev[k] = v end
    for k, v in pairs(fields) do ev[k] = v end
    list[#list + 1] = ev
  end
  if rec.ri ~= nil and type(m.rankIndex) == "number" and m.rankIndex ~= rec.ri then
    local ev = { k = "rank", from = rec.r, to = m.rank, up = m.rankIndex < rec.ri or nil }
    local log = ns.Roster.RankInLog(m.name)
    if log and now - (log.ago or 0) * 86400 >= (rec.s or 0) - 3 * 3600 then
      ev.by = log.by
      ev.ts = math.min(now, now - math.floor((log.ago or 0) * 86400))
    end
    Ev(ev)
  end
  if rec.no ~= nil and (m.note or "") ~= rec.no then Ev({ k = "note", f = "pub", from = rec.no, to = m.note or "" }) end
  if rec.on ~= nil and (m.officerNote or "") ~= rec.on then Ev({ k = "note", f = "off", from = rec.on, to = m.officerNote or "" }) end
  -- back: offline INACTIVE_DAYS and more at the last scan, online since (the days offline started anew)
  local days = DaysOff(m)
  if rec.d ~= nil and rec.d >= Feed.INACTIVE_DAYS and days < rec.d then
    Ev({ k = "back", days = math.floor(rec.d + math.max(0, now - (rec.s or now)) / 86400 - days) })
  end
  return list
end

-- updates the snapshot of member m in place (no new table per member and scan)
local function Note(f, m, mains, now)
  local rec = f.known[m.key]
  if not rec then
    rec = {}
    f.known[m.key] = rec
  end
  rec.n, rec.c, rec.l, rec.r, rec.s = m.name, m.classFile, m.level, m.rank, now
  rec.ri, rec.no, rec.on, rec.d = m.rankIndex, m.note or "", m.officerNote or "", DaysOff(m)
  local mk = mains[m.key]
  if mk == m.key then mk = nil end
  -- the main of a twink went missing and is not yet counted as gone: keep it, the twink is theirs
  if not mk and rec.mk and not ns.Roster.Find(rec.mk) and f.known[rec.mk] then mk = rec.mk end
  rec.mk = mk
end

-- after every complete roster scan
local function Process()
  if not ns.Roster.lastComplete then return end
  Feed.Thresholds()
  local f = Book()
  local members = ns.Roster.Members()
  if not f or #members == 0 then return end
  local now, mains = ns.Now(), Mains()
  local known, missing = f.known, f.missing
  if not next(known) then
    for _, m in ipairs(members) do Note(f, m, mains, now) end
    f.seen = now
    return
  end
  local count, gone = 0, {}
  for key in pairs(known) do
    count = count + 1
    if not ns.Roster.Find(key) then gone[#gone + 1] = key end
  end
  local glitch = #gone > math.max(5, count * 0.2)
  local changed = false
  for _, key in ipairs(gone) do
    local rec = known[key]
    missing[key] = missing[key] or now
    local log = ns.Roster.LeftInLog(rec.n or key)
    -- a leave in the log from before they were last seen is an older one (they came back since)
    if log and now - (log.ago or 0) * 86400 < (rec.s or 0) - 3 * 3600 then log = nil end
    if log or (not glitch and now - missing[key] >= Feed.CONFIRM) then
      Left(f, key, rec, log, now)
      changed = true
    end
  end
  -- rank, note and return: worked out for everyone first, taken only when not too many at once
  local found, ranks, notes = {}, 0, 0
  for _, m in ipairs(members) do
    local rec = known[m.key]
    if rec then
      for _, ev in ipairs(Changes(rec, m, now)) do
        found[#found + 1] = ev
        if ev.k == "rank" then ranks = ranks + 1 elseif ev.k == "note" then notes = notes + 1 end
      end
    end
  end
  local limit = math.max(5, #members * MASS)
  for _, ev in ipairs(found) do
    if not ((ev.k == "rank" and ranks > limit) or (ev.k == "note" and notes > limit)) then
      Record(f, ev)
      changed = true
    end
  end
  for _, m in ipairs(members) do
    missing[m.key] = nil
    if not known[m.key] then
      Joined(f, m, now)
      changed = true
    end
    Note(f, m, mains, now)
  end
  if changed then Changed() end
end

local queued = false
ns.On("ROSTER_SCAN", function()
  if queued then return end
  queued = true
  -- next frame: the "ROSTER" listeners of this scan (the mains of Game/Twinks.lua) are through then
  C_Timer.After(0, function()
    queued = false
    ns.SafeCall(Process)
  end)
end)

-- reading -----------------------------------------------------------------------------------------------

-- every event, newest first
function Feed.Events()
  local f = Book()
  return f and f.events or {}
end

function Feed.Seen()
  local f = Book()
  return f and f.seen or 0
end

function Feed.IsNew(ev)
  return (ev.ts or 0) > Feed.Seen()
end

function Feed.MarkSeen()
  local f = Book()
  if not f then return end
  local newest = 0
  for _, ev in ipairs(f.events) do newest = math.max(newest, ev.ts or 0) end
  if newest > f.seen then
    f.seen = math.max(ns.Now(), newest)
    Changed()
  end
end

function Feed.Unseen()
  local n, seen = 0, Feed.Seen()
  for _, ev in ipairs(Feed.Events()) do
    if (ev.ts or 0) > seen then n = n + 1 end
  end
  return n
end

-- joins and leaves within days
function Feed.Counts(days)
  local since = ns.Now() - days * 86400
  local joins, leaves = 0, 0
  for _, ev in ipairs(Feed.Events()) do
    if (ev.ts or 0) >= since then
      if ev.k == "join" then joins = joins + 1 elseif SIDE[ev.k] then leaves = leaves + 1 end
    end
  end
  return joins, leaves
end

-- whether ev is a join or a leave (not a rank, note or return)
function Feed.IsComing(ev) return SIDE[ev.k] ~= nil end

-- rank and note changes, newest first
function Feed.Changes()
  local list = {}
  for _, ev in ipairs(Feed.Events()) do
    if ev.k == "rank" or ev.k == "note" then list[#list + 1] = ev end
  end
  return list
end

-- who came back after INACTIVE_DAYS and more within NEW_DAYS, not yet greeted (done), newest first
function Feed.Returners()
  local list, since = {}, ns.Now() - Feed.NEW_DAYS * 86400
  for _, ev in ipairs(Feed.Events()) do
    if ev.k == "back" and not ev.done and (ev.ts or 0) >= since and ns.Roster.Find(ev.key) then list[#list + 1] = ev end
  end
  return list
end

-- What became of twink name of the main (mainKey) that left: "gone" (no longer in the guild), "main"
-- (made a main), "solo" (a player of its own), "linked" (twink of another main in the guild; the main's
-- name second), or "open"
function Feed.AltState(name, mainKey)
  local m = ns.Roster.Find(name)
  if not m then return "gone" end
  local link = ActiveLinks()[m.key]
  if type(link) == "table" then
    if link.s == "main" then return "main" end
    if link.s == "solo" then return "solo" end
    if link.s == "alt" and link.m and ns.Names.Key(link.m) ~= mainKey and ns.Roster.Find(link.m) then
      return "linked", link.m
    end
  end
  return "open"
end

-- The twinks of ev still to see to: { name, ... }
function Feed.OpenAlts(ev)
  local list = {}
  if ev.k ~= "mainLeft" or ev.done then return list end
  for _, name in ipairs(ev.alts or {}) do
    if Feed.AltState(name, ev.key) == "open" then list[#list + 1] = name end
  end
  return list
end

-- the mains that left and still have twinks to see to, newest first
function Feed.OpenMainLeft()
  local list = {}
  for _, ev in ipairs(Feed.Events()) do
    if ev.k == "mainLeft" and not ev.done and #Feed.OpenAlts(ev) > 0 then list[#list + 1] = ev end
  end
  return list
end

-- members on the probation rank (the lowest unless set) for PROBATION_DAYS and more (twinks left out),
-- longest first: { { m, days }, ... }
function Feed.Probation()
  local list = {}
  local rank = Feed.ProbationRankIndex()
  if not rank then return list end
  local mains, today = Mains(), Today()
  for _, m in ipairs(ns.Roster.Members()) do
    local isTwink = mains[m.key] and mains[m.key] ~= m.key
    if m.rankIndex == rank and not isTwink and type(m.joinedDay) == "number" then
      local days = today - m.joinedDay
      if days >= Feed.PROBATION_DAYS then list[#list + 1] = { m = m, days = days } end
    end
  end
  table.sort(list, function(a, b) return a.days > b.days end)
  return list
end

-- Players (a family counts once, by its main) whose every character is offline INACTIVE_DAYS and more,
-- longest first: { { m = main or the member, days, chars = { member, ... } }, ... }
function Feed.Inactive()
  local mains = Mains()
  local families = {}
  for _, m in ipairs(ns.Roster.Members()) do
    local head = mains[m.key] or m.key
    local fam = families[head]
    if not fam then
      fam = { chars = {}, days = math.huge }
      families[head] = fam
    end
    fam.chars[#fam.chars + 1] = m
    local days = m.online and 0 or (tonumber(m.daysOffline) or 0)
    if days < fam.days then fam.days = days end
    if m.key == head then fam.m = m end
  end
  local list = {}
  for _, fam in pairs(families) do
    if fam.days >= Feed.INACTIVE_DAYS and fam.days ~= math.huge then
      fam.m = fam.m or fam.chars[1]
      fam.days = math.floor(fam.days)
      list[#list + 1] = fam
    end
  end
  table.sort(list, function(a, b)
    if a.days ~= b.days then return a.days > b.days end
    return (a.m.name or "") < (b.m.name or "")
  end)
  return list
end

-- Members who joined within NEW_DAYS, newest first: { { m, days, state = "main" | "alt" | "none", main }, ... }
function Feed.Newcomers()
  local list = {}
  local mains, today = Mains(), Today()
  for _, m in ipairs(ns.Roster.Members()) do
    -- only a join the event log named: a date of "first seen" would make a fresh install's whole guild new
    if type(m.joinedDay) == "number" and m.joinedExact then
      local days = today - m.joinedDay
      if days >= 0 and days < Feed.NEW_DAYS then
        local mk = mains[m.key]
        local item = { m = m, days = days, state = "none" }
        if mk == m.key then
          item.state = "main"
        elseif mk then
          local main = ns.Roster.Find(mk)
          item.state, item.main = "alt", main and main.name or mk
        end
        list[#list + 1] = item
      end
    end
  end
  table.sort(list, function(a, b)
    if a.days ~= b.days then return a.days < b.days end
    return (a.m.name or "") < (b.m.name or "")
  end)
  return list
end

-- members of the guild on the blacklist
function Feed.Blacklisted()
  local list = {}
  if not (ns.GameBlacklist and ns.GameBlacklist.Enabled()) then return list end
  for _, m in ipairs(ns.Roster.Members()) do
    local entry = ns.GameBlacklist.Find(m.name)
    if entry then list[#list + 1] = { m = m, entry = entry } end
  end
  table.sort(list, function(a, b) return (a.m.name or "") < (b.m.name or "") end)
  return list
end

-- Members of the guild with negative DKP in any pool: { { m, dkp, pool }, ... }, lowest first
function Feed.NegativeDKP()
  local list = {}
  local G = ns.GameDKP
  if not (G and G.AllPools) then return list end
  for pool, book in pairs(G.AllPools()) do
    for key, rec in pairs(book) do
      local m = ns.Roster.Find(key)
      if m and type(rec) == "table" and (rec.dkp or 0) < 0 then list[#list + 1] = { m = m, dkp = rec.dkp, pool = pool } end
    end
  end
  table.sort(list, function(a, b) return a.dkp < b.dkp end)
  return list
end

-- Officers whose Guildmanager is older than the newest one seen: { { m, v }, ... }
function Feed.OutdatedOfficers()
  local list = {}
  local Sync, P = ns.Sync, ns.Protocol
  if not (Sync and Sync.UserVersion and P and P.CompareVersions) then return list end
  local newest = ns.Version()
  local seen = ns.Settings().newestVersion
  if type(seen) == "string" and (P.CompareVersions(newest, seen) or 0) < 0 then newest = seen end
  for _, m in ipairs(ns.Roster.Members()) do
    if ns.Roster.IsOfficer(m.name) then
      local v = Sync.UserVersion(m.name)
      if v and v ~= "" and (P.CompareVersions(v, newest) or 0) < 0 then list[#list + 1] = { m = m, v = v } end
    end
  end
  table.sort(list, function(a, b) return (a.m.name or "") < (b.m.name or "") end)
  return list
end

-- What a raid of a size needs: tanks, healers, damage (a guess of what most raids take; Core/RaidGroups.lua
-- has no wish list per group)
local NEEDS = { [10] = { tank = 2, heal = 3, dps = 5 }, [20] = { tank = 3, heal = 5, dps = 12 },
  [40] = { tank = 4, heal = 10, dps = 26 } }

-- The raid groups (without the archived ones) with what they lack:
-- { { group, size, have = { tank, heal, dps, classes }, missing = { tank, heal, dps }, free = places not filled }, ... }, the ones lacking most first
function Feed.Recruiting()
  local list = {}
  local GRG, RG = ns.GameRaidGroups, ns.RaidGroups
  if not (GRG and RG) then return list end
  local function ClassOf(name)
    local m = ns.Roster.Find(name)
    return m and m.classFile
  end
  for _, group in ipairs(GRG.Active()) do
    local size = group.size or 40
    local need = NEEDS[size] or NEEDS[40]
    local have = RG.Composition(group, ClassOf)
    local missing, total = {}, 0
    for _, role in ipairs(RG.ROLES) do
      missing[role] = math.max(0, need[role] - (have[role] or 0))
      total = total + missing[role]
    end
    local free = math.max(0, size - #(group.members or {}))
    list[#list + 1] = { group = group, size = size, have = have, missing = missing, free = free, total = total }
  end
  table.sort(list, function(a, b)
    if a.total ~= b.total then return a.total > b.total end
    return (a.group.name or "") < (b.group.name or "")
  end)
  return list
end

-- writing -----------------------------------------------------------------------------------------------

-- Twink name of the main that left becomes the main; the other twinks still to see to become its twinks.
-- Returns true, or false and why (Game/Twinks.lua's reasons)
function Feed.MakeMain(ev, name)
  local ok, why = ns.GameTwinks.Set(name, "main")
  if not ok then return false, why end
  for _, other in ipairs(Feed.OpenAlts(ev)) do
    if not ns.Names.Same(other, name) then ns.GameTwinks.Set(other, "alt", name) end
  end
  Changed()
  return true
end

-- Twink name becomes a player of its own
function Feed.MakeSolo(name)
  local ok, why = ns.GameTwinks.Set(name, "solo")
  if ok then Changed() end
  return ok, why
end

-- The officer closed the item (whatever is left of it stays as it is)
function Feed.Done(ev)
  ev.done, ev.db = true, ns.PlayerName()
  ev.u = math.max(ns.Now(), (ev.u or 0) + 1)
  Changed()
  Share({ ev })
end

-- sync between the officers -----------------------------------------------------------------------------
-- On the DKP channel (Game/DKP.lua), like the officers' message board (Game/OfficerBoard.lua), and only
-- between officers (who may edit DKP): an UnbrokenGM takes events from officers only and keeps them only
-- when its player is one.
--   DSUM carries of = the newest change (u) of the sender's events
--   DOFD { l = { event, ... } }   new events and changes (done), in batches
-- Events are merged (Find/Fold): two officers who saw the same leave keep one event; "done" set by any
-- officer closes it for all. Whether it was read stays each officer's own (seen).

local BATCH = 6
local KINDS = { join = true, left = true, mainLeft = true, rank = true, note = true, back = true }

local function Allowed() return ns.GameDKP and ns.GameDKP.CanEdit and ns.GameDKP.CanEdit() == true end

local function Wire(ev)
  return { k = ev.k, key = ev.key, n = ev.n, c = ev.c, l = ev.l, r = ev.r, ts = ev.ts, how = ev.how, by = ev.by,
    main = ev.main, alts = ev.alts, bl = ev.bl and 1 or nil, done = ev.done and 1 or nil, db = ev.db, u = ev.u,
    from = ev.from, to = ev.to, f = ev.f, up = ev.up and 1 or nil, days = ev.days }
end

function Share(list)
  if not Allowed() or #list == 0 then return end
  local batch = {}
  for _, ev in ipairs(list) do
    -- officer notes stay on this computer: the guild channel reaches every member's addon
    if not (ev.k == "note" and ev.f == "off") then batch[#batch + 1] = Wire(ev) end
    if #batch == BATCH then
      ns.GameDKP.Send("DOFD", { l = batch }, "GUILD")
      batch = {}
    end
  end
  if #batch > 0 then ns.GameDKP.Send("DOFD", { l = batch }, "GUILD") end
end

local function Str(value)
  if type(value) ~= "string" or value == "" or #value > 60 or value:find("|", 1, true) then return nil end
  return value
end

local function Validate(raw, now)
  if type(raw) ~= "table" or not KINDS[raw.k] then return nil end
  local key, n, ts, u = Str(raw.key), Str(raw.n), tonumber(raw.ts), tonumber(raw.u)
  if not (key and n and ts and u) then return nil end
  if ts > now + 86400 or ts < now - Feed.KEEP_DAYS * 86400 or u > now + 86400 then return nil end
  local ev = { k = raw.k, key = ns.Names.Key(key), n = n, c = Str(raw.c), l = tonumber(raw.l), r = Str(raw.r),
    ts = math.floor(ts), u = math.floor(u), by = Str(raw.by), main = Str(raw.main), db = Str(raw.db),
    how = (raw.how == "quit" or raw.how == "remove") and raw.how or nil,
    bl = raw.bl and true or nil, done = raw.done and true or nil }
  if type(raw.alts) == "table" then
    local alts = {}
    for i, name in ipairs(raw.alts) do
      if i > 20 then break end
      alts[#alts + 1] = Str(name)
    end
    if #alts > 0 then ev.alts = alts end
  end
  if ev.k == "mainLeft" and not ev.alts then ev.k = "left" end
  -- (a note may be empty: written or wiped)
  local function Text(value)
    if type(value) ~= "string" then return nil end
    return (value:gsub("|", ""):sub(1, 60))
  end
  if ev.k == "rank" then
    ev.from, ev.to, ev.up = Str(raw.from), Str(raw.to), raw.up and true or nil
    if not ev.to then return nil end
  elseif ev.k == "note" then
    ev.from, ev.to = Text(raw.from), Text(raw.to)
    ev.f = (raw.f == "pub" or raw.f == "off") and raw.f or nil
    if not (ev.from and ev.to and ev.f) then return nil end
  elseif ev.k == "back" then
    ev.days = tonumber(raw.days) and math.floor(tonumber(raw.days)) or nil
  end
  return ev
end

local function Digest(f)
  local t = 0
  for _, ev in ipairs(f.events) do
    -- (officer notes are never sent: counting them would ask the others for ever)
    if (ev.u or 0) > t and not (ev.k == "note" and ev.f == "off") then t = ev.u end
  end
  return t
end

ns.GameDKP.SYNC.DOFD = function(d, sender)
  if not Allowed() or ns.Roster.IsOfficer(sender) ~= true or type(d.l) ~= "table" then return end
  local f = Book()
  if not f then return end
  local now, any = ns.Now(), false
  for i, raw in ipairs(d.l) do
    if i > 30 then break end
    local ev = Validate(raw, now)
    if ev then
      local stored, new, changed = Add(f, ev)
      if changed then
        any = true
        stored.u = math.max(stored.u or 0, ev.u)
      end
      -- news an officer's UnbrokenGM saw first: the line in the chat, not for old ones caught up on later
      if new and not ev.done and now - ev.ts < 3600 then
        if ev.k == "mainLeft" then
          Notify(L().OFD_CHAT_MAIN_LEFT:format(ev.n, #ev.alts, table.concat(ev.alts, ", ")))
        elseif ev.bl then
          Notify(L().OFD_CHAT_BLACKLIST:format(ev.n))
        end
      end
    end
  end
  if any then Changed() end
end

table.insert(ns.GameDKP.summaryParts, function(summary)
  if not Allowed() then return end
  local f = Book()
  if f then summary.of = Digest(f) end
end)

local lastOffer = -math.huge
table.insert(ns.GameDKP.summaryReaders, function(d, sender)
  local theirs = tonumber(d.of)
  if not theirs or not Allowed() or ns.Roster.IsOfficer(sender) ~= true then return end
  local f = Book()
  if not f then return end
  local mine = Digest(f)
  if mine == theirs then return end
  if theirs > mine then
    -- they know more: my summary makes them send it
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastOffer < 20 then return end
  lastOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local list = {}
    for _, ev in ipairs(Feed.Events()) do
      if (ev.u or 0) > theirs then list[#list + 1] = ev end
    end
    Share(list)
  end)
end)

for _, event in ipairs({ "TWINKS", "FAMILY" }) do
  ns.On(event, function() Changed() end)
end
