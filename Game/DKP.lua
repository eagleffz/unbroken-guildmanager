-- DKP in the game: the ledger in UnbrokenGMDB and its sync between UnbrokenGM users, the raid a loot master
-- leads, boss kills, the loot of corpses, auctions and rolls. Pure rules in Core/DKP.lua.
--
-- Own addon prefix UNBRKGMDKP, the envelope and parts of Core/Protocol.lua.
--   GUILD channel (sync):
--     DSUM {g = digest, c = config ts}   "this is what I have" (after login, every 15 min)
--     DENT {e = {Entry, ...}}             entries (new ones right away, missing ones on a summary)
--     DCFG {c = config}                   the guild's DKP settings, the newest wins
--     WREQ/WOK/WNO/WCAN {id}, WIPE {w}   a full wipe: asked for, agreed, refused, asked back, done
--   RAID / PARTY channel (a loot session, led by one loot master):
--     AUC  {s, m = "bid"|"roll", i = item link, e = seconds left, mb = least bid, st = step}
--     AUX  {s, e}                         the time left changed (a late bid, "longer")
--     BID  {s, a}                         a bid (to the loot master)
--     HIGH {s, n, a}                      the highest bid now
--     ROLL {s, k = "ms"|"os"}             "I roll", the game's /roll follows
--     RL   {s, n, k, v, b}                a roll counted (b = "lm": the loot master rolled for them)
--     PASS {s}                            not interested
--     END  {s, w, a}                      won by w for a DKP (w nil: nobody)
--     CAN  {s}                            called off
--   WHISPER: REJ {s, r}                   a bid refused (r: "low", "funds", "winning", "closed")
-- Entries are taken from officers only (Roster.IsOfficer of the author); from an author no longer in
-- the guild only when an officer relays them.
local _, ns = ...
local DKP = ns.DKP
local Proto = ns.Protocol

local GameDKP = {}
ns.GameDKP = GameDKP

GameDKP.PREFIX = "UNBRKGMDKP"
local BATCH = 25            -- entries per DENT
local OFFER_MAX = 400       -- entries offered on one summary
local SUMMARY_EVERY = 900   -- seconds between own summaries
local ROLL_WAIT = 4         -- seconds the loot master waits for the game's /roll before rolling for someone

-- storage ---------------------------------------------------------------------------------------------

-- Demo mode (Game/DKPDemo.lua): GameDKP.demo is its own ledger in memory; nothing goes to the guild,
-- the group messages stay on this client, and invented raiders bid and roll.
GameDKP.demo = nil

function GameDKP.Data()
  if GameDKP.demo then return GameDKP.demo end
  return GameDKP.RealData()
end

-- The guild's stored DKP, also in demo mode (the sync goes on into it meanwhile)
function GameDKP.RealData()
  local guild = ns.GuildData()
  if not guild then return nil end
  if type(guild.dkp) ~= "table" then guild.dkp = {} end
  if type(guild.dkp.entries) ~= "table" then guild.dkp.entries = {} end
  return guild.dkp
end

-- The full wipe the guild's DKP starts from (nil: none yet). Sync messages carry its id; messages of
-- another wipe's data are not taken (see "full wipe" below).
local function WipeId()
  local data = GameDKP.RealData()
  local w = data and type(data.wipe) == "table" and data.wipe
  return w and w.id or nil
end
GameDKP.WipeId = WipeId

function GameDKP.Config()
  local data = GameDKP.Data()
  return DKP.Config(data and data.config)
end

-- Whether DKP points are given at all: not with the loot council set to work without DKP (config.lcPoints)
function GameDKP.Points()
  local config = GameDKP.Config()
  return not (config.system == "lc" and not config.lcPoints)
end

-- How the loot of the raid goes now: "dkp" | "sr" | "lc". The guild's loot system; with "both" (picked per
-- raid) as the loot master started the raid (raid.loot, the raid info of the group's loot master).
function GameDKP.LootMode()
  local system = GameDKP.Config().system
  if system ~= "both" then return system end
  local raid = GameDKP.Raid()
  if raid then return raid.loot or "dkp" end
  local info = GameDKP.raidInfo
  return info and info.loot or "dkp"
end

-- A loot setting (srMax, hrMax, srQuality, lcTime, lcVotes) as it counts now: with the loot system "both"
-- the running raid's own (raid.opts, set in the raid planner; the raid info of the group's loot master),
-- else, or where the raid has none, the guild's (Management tab)
function GameDKP.LootOpt(key)
  local config = GameDKP.Config()
  if config.system == "both" then
    local raid = GameDKP.Raid()
    local opts = raid and raid.opts or (not raid and GameDKP.raidInfo and GameDKP.raidInfo.opts)
    if type(opts) == "table" and opts[key] ~= nil then return opts[key] end
  end
  return config[key]
end

local version = 0
local cache = {}
local function Changed()
  version = version + 1
  GameDKP.version = version
  ns.Fire("DKP")
end
GameDKP.Changed = Changed

-- Pools: every raid group has DKP of its own; "" is the guild's general pool (the DKP from before pools).
-- The pool that counts now (GameDKP.Pool()): the running raid's group, else the item up now's, else the
-- raid the loot master announced, else the one picked on the DKP tab.
function GameDKP.Pool()
  local data = GameDKP.Data()
  local raid = data and type(data.raid) == "table" and ns.Names.Same(data.raid.by, ns.PlayerName()) and data.raid
  if raid then return raid.group or "" end
  local s = GameDKP.session
  if s and not s.done and s.pool then return s.pool end
  local a = GameDKP.active
  if a and not a.result and a.pool then return a.pool end
  local info = GameDKP.raidInfo
  if info then return info.pool or "" end
  local picked = ns.Settings().dkpPool
  return (type(picked) == "string" and picked ~= "*") and picked or ""
end

-- The name of a pool: "General" or the raid group's
function GameDKP.PoolName(pool)
  if not pool or pool == "" then return ns.L.DKP_POOL_GENERAL end
  local group = ns.GameRaidGroups and ns.GameRaidGroups.Get(pool)
  return group and group.name or ns.L.DKP_POOL_GONE
end

-- The standings of a pool (default: GameDKP.Pool()) and the undone ids, worked out once per change
function GameDKP.Standings(pool)
  local data = GameDKP.Data()
  if not data then return {}, {} end
  if cache.version ~= version or cache.data ~= data then
    cache.books, cache.undone = DKP.Pools(data)
    cache.version, cache.data = version, data
  end
  return cache.books[pool or GameDKP.Pool()] or {}, cache.undone
end

-- Every pool's standings: { [pool] = book }
function GameDKP.AllPools()
  GameDKP.Standings("")
  return cache.books or {}
end

function GameDKP.Balance(name, pool)
  local rec = GameDKP.Standings(pool)[ns.Names.Key(name)]
  return rec and rec.dkp or 0
end

-- A member by name: the guild's, or in demo mode one of the invented raiders. { name, classFile, online }
function GameDKP.Member(name)
  local m = ns.Roster.Find(name)
  if m then return m end
  local demo = GameDKP.demo
  return demo and demo.people and demo.people[ns.Names.Key(name)] or nil
end

-- Whether the player may write DKP: officers (the rank may read officer chat)
function GameDKP.CanEdit()
  if GameDKP.demo then return true end
  return ns.Roster.IsOfficer(ns.PlayerName()) == true
end

-- Whether a sender may lead a loot session (in demo mode: the player)
local function MayLead(sender)
  if GameDKP.demo then return ns.Names.Same(sender, ns.PlayerName()) end
  return ns.Roster.IsOfficer(sender) == true
end

-- sending ---------------------------------------------------------------------------------------------
-- Under the game's limit for addon messages like Game/Sync.lua: a burst, then less than one a second.
-- Messages of a loot session go first.

local queue, allowance, lastRefill, ticker = {}, 8, nil, nil
local msgCounter = math.random(0, 4095)

local function RawSend(text, channel, target)
  local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or rawget(_G, "SendAddonMessage")
  if not send then return true end
  local ok, result = pcall(send, GameDKP.PREFIX, text, channel, target)
  if not ok or type(result) ~= "number" or result == 0 then return true end
  local codes = rawget(_G, "Enum") and Enum.SendAddonMessageResult or {}
  -- the game's limit or a lockdown (an encounter): again later; anything else will not get better
  return not (result == (codes.AddonMessageThrottle or 3) or result == (codes.ChannelThrottle or 8)
    or (codes.AddOnMessageLockdown ~= nil and result == codes.AddOnMessageLockdown))
end

local function Pump()
  local now = GetTime()
  allowance = math.min(8, allowance + (now - (lastRefill or now)) * 0.9)
  lastRefill = now
  while queue[1] and allowance >= 1 do
    local item = queue[1]
    if not RawSend(item.parts[item.next], item.channel, item.target) then break end
    allowance = allowance - 1
    item.next = item.next + 1
    if item.next > #item.parts then table.remove(queue, 1) end
  end
  if not queue[1] and ticker then
    ticker:Cancel()
    ticker = nil
  end
end

local Dispatch -- (below)

-- Sends a message. channel "GROUP": the raid or party, and without a group only to oneself (a loot
-- session can be tried alone). target for WHISPER. first: ahead of the sync.
local function Send(kind, data, channel, target, first)
  if GameDKP.demo then
    -- demo: nothing leaves this client; group and whisper messages are handled here
    -- (a whisper to an invented raider goes nowhere: it is not the player's)
    local toOther = channel == "WHISPER" and not ns.Names.Same(target, ns.PlayerName())
    if channel ~= "GUILD" and not toOther then Dispatch(kind, data, ns.PlayerName(), "SELF", true) end
    return
  end
  if channel == "GROUP" then
    channel = (IsInRaid and IsInRaid()) and "RAID" or (IsInGroup and IsInGroup()) and "PARTY" or nil
    if not channel then
      Dispatch(kind, data, ns.PlayerName(), "SELF", true)
      return
    end
  end
  if channel == "WHISPER" and ns.Names.Same(target, ns.PlayerName()) then
    Dispatch(kind, data, ns.PlayerName(), "SELF", true)
    return
  end
  if channel == "WHISPER" then target = ns.Names.ToServer(target) end
  local payload = Proto.Encode(kind, data, ns.Version())
  msgCounter = (msgCounter + 1) % 65536
  local item = { parts = Proto.Chunk(("%x"):format(msgCounter), payload), next = 1, channel = channel, target = target }
  if #item.parts > Proto.MAX_PARTS then return end
  if first then table.insert(queue, 1, item) else queue[#queue + 1] = item end
  Pump()
  if queue[1] and not ticker then ticker = C_Timer.NewTicker(0.25, Pump) end
end

-- the group's members --------------------------------------------------------------------------------
-- In instances the game may hide other players' names (secret values): the names last read in the open
-- stand in for them.

local lastGroup = {}

local function ReadGroup()
  local names, secret = {}, false
  local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
  local raid = IsInRaid and IsInRaid()
  local function Add(unit)
    local name, last = UnitName(unit)
    if ns.AnySecret(name, last) then secret = true return end
    local full = ns.Names.FromUnit(name, last)
    if full ~= "" then names[#names + 1] = full end
  end
  if count == 0 then
    Add("player")
  elseif raid then
    for i = 1, count do Add("raid" .. i) end
  else
    Add("player")
    for i = 1, count - 1 do Add("party" .. i) end
  end
  return names, secret
end

-- The guild members in the group now
function GameDKP.GroupMembers()
  local names, secret = ReadGroup()
  if secret and #lastGroup > 0 then names = lastGroup end
  local demo = GameDKP.demo
  if demo then
    -- demo: the player and the invented raiders
    names = { ns.PlayerName() }
    for _, person in pairs(demo.people or {}) do names[#names + 1] = person.name end
    table.sort(names)
  end
  local members, seen = {}, {}
  for _, name in ipairs(names) do
    local m = GameDKP.Member(name)
    if m and not seen[m.key] then
      seen[m.key] = true
      members[#members + 1] = m.name
    end
  end
  return members
end

-- Who gets the DKP of a boss kill or a bonus: the guild members in the group; with a raid started for a
-- planned raid group (UI/RaidGroups.lua) only the group's members among them, and all of the group's
-- members when the game hides who is in the group
function GameDKP.AwardTargets()
  local members = GameDKP.GroupMembers()
  local raid = GameDKP.Raid()
  -- (a raid started from a line-up of the roster planner: everyone of the guild in the group)
  local group = raid and raid.group and ns.GameRaidGroups and ns.GameRaidGroups.Get(raid.group)
  if not group or raid.plan then return members end
  local inGroup = {}
  for _, name in ipairs(members) do inGroup[ns.Names.Key(name)] = true end
  local list, alone = {}, #members <= 1
  for _, entry in ipairs(group.members) do
    if alone or inGroup[ns.Names.Key(entry.n)] then list[#list + 1] = entry.n end
  end
  return list
end

-- The raid's name for the reasons of its entries ("Boss: Ragnaros (Onyxia)")
local function RaidSuffix()
  local raid = GameDKP.Raid()
  return raid and raid.label and (" (" .. raid.label .. ")") or ""
end

local function RememberGroup()
  local names, secret = ReadGroup()
  if not secret and #names > 0 then lastGroup = names end
end

-- writing entries -------------------------------------------------------------------------------------

-- Writes an entry of kind with fields; shared with the guild right away. Returns the entry or nil, why.
function GameDKP.Write(kind, fields)
  if not GameDKP.CanEdit() then return nil, "rights" end
  local data = GameDKP.Data()
  if not data then return nil, "guild" end
  local me = ns.PlayerName()
  local key = ns.Names.Key(me)
  local raw = { id = key .. "#" .. DKP.NextSeq(data, key), ts = ns.Now(), by = me, k = kind }
  for field, value in pairs(fields) do raw[field] = value end
  -- the pool: as given, else the one that counts now (an undo needs none: it names its entry)
  if kind ~= "undo" then
    local pool = raw.g
    if pool == nil then pool = GameDKP.Pool() end
    raw.g = pool ~= "" and pool or nil
  end
  local entry = DKP.Validate(raw, ns.Now())
  if not entry then return nil, "invalid" end
  DKP.Add(data, entry)
  Changed()
  Send("DENT", { e = { entry }, w = WipeId() }, "GUILD")
  return entry
end

-- pool: the pool to book in ("" the general one); nil: GameDKP.Pool()
function GameDKP.Award(names, amount, reason, pool)
  if #names == 0 or amount == 0 then return nil, "empty" end
  return GameDKP.Write(amount > 0 and "award" or "adjust", { n = names, a = amount, r = reason, g = pool })
end

function GameDKP.Adjust(names, amount, reason, pool)
  if #names == 0 or amount == 0 then return nil, "empty" end
  return GameDKP.Write("adjust", { n = names, a = amount, r = reason, g = pool })
end

-- how: nil (won), "de" (disenchanter) or "self" (the loot master kept it); only won items count for "+1"
function GameDKP.Charge(name, amount, link, reason, pool, how)
  return GameDKP.Write("loot", { n = { name }, a = math.max(0, amount), i = link, r = reason, g = pool, h = how })
end

-- Items won in the raid running now: { [nameKey] = count }, from the ledger (loot since the raid's start,
-- not undone, not disenchanted nor kept by the loot master); every client works it out the same way
local wonCache = {}
function GameDKP.WonThisRaid()
  local raid = GameDKP.Raid()
  local start = (raid and raid.start) or (GameDKP.raidInfo and GameDKP.raidInfo.start)
  local data = GameDKP.Data()
  if not start or not data then return {} end
  if wonCache.version == GameDKP.version and wonCache.start == start and wonCache.data == data then return wonCache.won end
  local _, undone = GameDKP.Standings()
  local won = {}
  for id, e in pairs(data.entries) do
    if e.k == "loot" and not e.h and e.ts >= start and not undone[id] and e.n and e.n[1] then
      local key = ns.Names.Key(e.n[1])
      won[key] = (won[key] or 0) + 1
    end
  end
  wonCache = { version = GameDKP.version, start = start, data = data, won = won }
  return won
end

-- The items won this raid when the "+1" rule is on (DKP settings), else nil: what DKP.RollOrder takes
function GameDKP.PlusOne()
  if not GameDKP.Config().plusOne then return nil end
  return GameDKP.WonThisRaid()
end

function GameDKP.Decay(percent, pool)
  return GameDKP.Write("decay", { p = percent, r = ns.L.DKP_REASON_DECAY:format(percent), g = pool })
end

-- Every balance of a pool back to 0 ("*": of every pool). Officers only (GameDKP.Write); an entry like the
-- others, so the guild's clients all reset, and an undo brings the balances back.
function GameDKP.Reset(pool)
  return GameDKP.Write("reset", { g = pool or "", r = ns.L.DKP_REASON_RESET })
end

-- Sets a player's balance in a pool to a value: an adjustment by the difference
function GameDKP.SetBalance(name, value, reason, pool)
  local diff = math.floor(tonumber(value) or 0) - GameDKP.Balance(name, pool)
  if diff == 0 then return nil, "empty" end
  return GameDKP.Adjust({ name }, diff, reason, pool)
end

function GameDKP.Undo(id)
  return GameDKP.Write("undo", { u = id })
end

function GameDKP.SaveConfig(values)
  if not GameDKP.CanEdit() then return false end
  local data = GameDKP.Data()
  if not data then return false end
  local config = DKP.Config(values)
  config.ts, config.by = math.max(ns.Now(), DKP.Config(data.config).ts + 1), ns.PlayerName()
  data.config = config
  Changed()
  Send("DCFG", { c = config, w = WipeId() }, "GUILD")
  return true
end

-- sync -----------------------------------------------------------------------------------------------

local seenIds = {}       -- entry id -> GetTime() it went over the channel
local pending = {}       -- entries that came before the member list (their author could not be checked)
local lastSummary = -math.huge

local function SendSummary(force)
  local data = GameDKP.RealData()
  if not data then return end
  if not force and GetTime() - lastSummary < 20 then return end
  lastSummary = GetTime()
  local summary = { g = DKP.Digest(data), c = DKP.Config(data.config).ts, w = data.wipe, lw = data.lcwipe }
  -- other parts add their own fields (Game/RaidGroups.lua: p, r)
  for _, add in ipairs(GameDKP.summaryParts) do ns.SafeCall(add, summary, data) end
  Send("DSUM", summary, "GUILD")
end
GameDKP.SendSummary = SendSummary
GameDKP.summaryParts = {}    -- function(summary, data): adds to an own summary
GameDKP.summaryReaders = {}  -- function(summary, sender, data): reads another one's summary
-- (for other parts of the DKP: sending, and their own message types on the GUILD channel)
GameDKP.Send = function(...) return Send(...) end

local function RosterReady()
  return #ns.Roster.Members() > 0
end

-- Takes entries from the channel. Returns how many were new.
local function Take(list, sender)
  local data = GameDKP.RealData()
  if not data or type(list) ~= "table" then return 0 end
  local now, added = ns.Now(), 0
  local senderIsOfficer = ns.Roster.IsOfficer(sender)
  for _, raw in ipairs(list) do
    local entry = DKP.Validate(raw, now)
    if entry then
      seenIds[entry.id] = GetTime()
      local author = ns.Roster.Find(entry.by)
      local trusted = (author and ns.Roster.IsOfficer(entry.by)) or (not author and senderIsOfficer)
      if trusted and DKP.Add(data, entry) then added = added + 1 end
    end
  end
  return added
end

-- full wipe -------------------------------------------------------------------------------------------
-- Two kinds, both by the same three-officer rule:
--   "dkp": every DKP of the guild gone, as on the first day: the ledger, the settings, the running raid.
--     The raid groups and the list of raids stay. The record { id, ts, by, ok } stays in guild.dkp.wipe.
--   "lc": the loot council's data gone: the council, its answers' texts, the priority list; the loot
--     council's loot history (the loot of the ledger the loot council tab shows) starts anew. The DKP
--     stay. The record stays in guild.dkp.lcwipe; council and priorities from before it are not taken any
--     more (Game/LootCouncil.lua).
-- An officer asks for it (REQ), two other officers agree in a popup (OK; NO: no), then the asking client
-- wipes and sends the record (WIPE) to the guild. Summaries carry the records (w, lw), so a client that
-- was offline wipes when it meets a newer one, and entries, summaries and settings of the data from
-- before (another wipe id) are not taken any more - the old data can not come back by the sync.
--   GUILD dkp: WREQ {id}, WOK {id}, WNO {id}, WCAN {id} (asked back), WIPE {w = record}
--   GUILD lc:  LWREQ, LWOK, LWNO, LWCAN, LWIPE (the same; own names, so older versions take no part)
GameDKP.WIPE_NEED = 2        -- officers besides the asking one
local WIPE_TTL = 300         -- seconds a request stays open
local WIPES = {
  dkp = { field = "wipe", REQ = "WREQ", OK = "WOK", NO = "WNO", CAN = "WCAN", WIPE = "WIPE" },
  lc = { field = "lcwipe", REQ = "LWREQ", OK = "LWOK", NO = "LWNO", CAN = "LWCAN", WIPE = "LWIPE" },
}
GameDKP.wipeAsk = nil        -- the player's own request: { id, s (kind), at, ok = { names }, no = { names } }
GameDKP.wipeAsks = {}        -- other officers' open requests for the player to answer: { { id, s, by, at } }

local function IsInt(n) return type(n) == "number" and n == math.floor(n) end

-- A clean copy of a wipe record from the channel, nil when it is none
local function CleanWipe(w)
  if type(w) ~= "table" or type(w.id) ~= "string" or #w.id > 80 or type(w.by) ~= "string" or w.by == ""
    or not IsInt(w.ts) or w.ts <= 0 or w.ts > ns.Now() + 86400 or type(w.ok) ~= "table" then
    return nil
  end
  local clean = { id = w.id, ts = w.ts, by = w.by, ok = {} }
  for _, name in ipairs(w.ok) do
    if type(name) == "string" and name ~= "" and #name <= 60 and #clean.ok < 10 then clean.ok[#clean.ok + 1] = name end
  end
  return clean
end

-- Whether wipe a is newer than b (nil: none)
local function WipeNewer(a, b)
  if not a then return false end
  if not b then return true end
  if a.ts ~= b.ts then return a.ts > b.ts end
  return a.id > b.id
end

-- Whether a wipe record counts: asked for by an officer and agreed to by enough other officers - or
-- passed on by an officer (one of them may have left the guild or lost the rank since)
local function WipeTrusted(w, sender)
  if not w or #ns.Roster.Members() == 0 then return false end
  local seen, count = { [ns.Names.Key(w.by)] = true }, 0
  local all = ns.Roster.IsOfficer(w.by) == true
  for _, name in ipairs(w.ok) do
    local key = ns.Names.Key(name)
    if not seen[key] then
      seen[key] = true
      count = count + 1
      if ns.Roster.IsOfficer(name) ~= true then all = false end
    end
  end
  if count < GameDKP.WIPE_NEED then return false end
  return all or ns.Roster.IsOfficer(sender) == true
end

local function NamesOf(list) return table.concat(list, ", ") end

-- The loot council's wipe the guild's data starts from (nil: none): its time
function GameDKP.LCWipe(data)
  data = data or GameDKP.Data()
  local w = data and type(data.lcwipe) == "table" and data.lcwipe
  return w and IsInt(w.ts) and w.ts or nil
end

-- Wipes (s: "dkp" or "lc"; data: the guild's, or the demo's) and keeps the record
local function ApplyWipe(w, data, s)
  s = s or "dkp"
  data = data or GameDKP.RealData()
  if not data then return end
  if s == "lc" then
    data.lcouncil = nil
    data.lcwipe = w
  else
    data.entries = {}
    data.config = nil
    data.raid = nil
    data.wipe = w
  end
  if data == GameDKP.RealData() then
    if s == "dkp" then seenIds, pending = {}, {} end
    for i = #GameDKP.wipeAsks, 1, -1 do
      if GameDKP.wipeAsks[i].id == w.id then table.remove(GameDKP.wipeAsks, i) end
    end
  end
  if s == "dkp" then GameDKP.missedBosses = {} end
  cache = {}
  Changed()
  ns.Fire("LC")
  ns.Fire("DKP_RAID")
  ns.Fire("DKP_WIPE")
  local done = s == "lc" and ns.L.LC_WIPE_DONE or ns.L.WIPE_DONE
  ns.Print("|cffff5a4a" .. done:format(w.by, NamesOf(w.ok)) .. "|r")
end

-- Another client still has the data from before: the record to the guild (once in a while, and not when
-- someone else just sent it)
local lastWipeOffer = { dkp = -math.huge, lc = -math.huge }
local function OfferWipe(s)
  if GetTime() - lastWipeOffer[s] < 120 then return end
  lastWipeOffer[s] = GetTime()
  C_Timer.After(2 + math.random() * 6, function()
    local data = GameDKP.RealData()
    local w = data and data[WIPES[s].field]
    if w then Send(WIPES[s].WIPE, { w = w }, "GUILD") end
  end)
end

local function WipeChanged() ns.Fire("DKP_WIPE") end

-- Asks for a wipe (s: "dkp", the default, or "lc"). Officers only. In demo mode two invented officers agree.
function GameDKP.RequestWipe(s)
  s = WIPES[s] and s or "dkp"
  if not GameDKP.CanEdit() then return nil, "rights" end
  if not GameDKP.RealData() then return nil, "guild" end
  if GameDKP.wipeAsk then return nil, "pending" end
  local me = ns.PlayerName()
  local id = ns.Names.Key(me) .. "@" .. ns.Now()
  GameDKP.wipeAsk = { id = id, s = s, at = GetTime(), ok = {}, no = {} }
  if GameDKP.demo then
    local count = 0
    for _, person in pairs(GameDKP.demo.people or {}) do
      count = count + 1
      if count > GameDKP.WIPE_NEED then break end
      C_Timer.After(1.5 * count, function() GameDKP.SYNC[WIPES[s].OK]({ id = id }, person.name) end)
    end
  else
    Send(WIPES[s].REQ, { id = id }, "GUILD")
  end
  C_Timer.After(WIPE_TTL, function()
    local ask = GameDKP.wipeAsk
    if ask and ask.id == id then
      GameDKP.wipeAsk = nil
      ns.Print(ns.L.WIPE_EXPIRED)
      WipeChanged()
    end
  end)
  WipeChanged()
  return true
end

function GameDKP.CancelWipe()
  local ask = GameDKP.wipeAsk
  if not ask then return end
  GameDKP.wipeAsk = nil
  if not GameDKP.demo then Send(WIPES[ask.s].CAN, { id = ask.id }, "GUILD") end
  ns.Print(ns.L.WIPE_CANCELLED)
  WipeChanged()
end

-- The answer to another officer's request (yes: agree)
function GameDKP.AnswerWipe(id, yes)
  local ask
  for i, item in ipairs(GameDKP.wipeAsks) do
    if item.id == id then
      ask = table.remove(GameDKP.wipeAsks, i)
      break
    end
  end
  if not ask then return end
  WipeChanged()
  if ask.demo then
    -- demo: with the player's yes a second invented officer agrees, then the demo's DKP is wiped
    if yes and GameDKP.demo then
      C_Timer.After(1.5, function()
        if not GameDKP.demo then return end
        ApplyWipe({ id = id, ts = ns.Now(), by = ask.by, ok = { ns.PlayerName(), ask.other } }, GameDKP.demo, ask.s)
      end)
    end
    return
  end
  if yes and not GameDKP.CanEdit() then return end
  Send(yes and WIPES[ask.s].OK or WIPES[ask.s].NO, { id = id }, "GUILD")
end

-- Demo: an invented officer asks for a wipe of the demo's DKP (/dkp demo wipe)
function GameDKP.DemoWipeAsk()
  local names = {}
  for _, person in pairs(GameDKP.demo and GameDKP.demo.people or {}) do names[#names + 1] = person.name end
  if #names < 2 then return end
  table.sort(names)
  local id = "demo@" .. GetTime()
  table.insert(GameDKP.wipeAsks, { id = id, s = "dkp", by = names[1], other = names[2], at = GetTime(), demo = true })
  ns.Fire("DKP_WIPE_ASK")
end

-- Whether a sender counts as an officer for the requests (demo: the invented ones do)
local function WipeOfficer(sender)
  if GameDKP.demo then return true end
  return ns.Roster.IsOfficer(sender) == true
end

local SYNC = {}

local function Has(list, name)
  for _, other in ipairs(list) do if ns.Names.Same(other, name) then return true end end
  return false
end

for s, kind in pairs(WIPES) do
  SYNC[kind.REQ] = function(d, sender)
    if type(d.id) ~= "string" or #d.id > 80 or not ns.Roster.IsOfficer(sender) or not GameDKP.CanEdit() then return end
    for _, item in ipairs(GameDKP.wipeAsks) do if item.id == d.id then return end end
    table.insert(GameDKP.wipeAsks, { id = d.id, s = s, by = sender, at = GetTime() })
    C_Timer.After(WIPE_TTL, function()
      for i, item in ipairs(GameDKP.wipeAsks) do
        if item.id == d.id then
          table.remove(GameDKP.wipeAsks, i)
          WipeChanged()
          return
        end
      end
    end)
    ns.Fire("DKP_WIPE_ASK")
  end

  SYNC[kind.CAN] = function(d, sender)
    for i, item in ipairs(GameDKP.wipeAsks) do
      if item.id == d.id and ns.Names.Same(item.by, sender) then
        table.remove(GameDKP.wipeAsks, i)
        ns.Print(ns.L.WIPE_THEY_CANCELLED:format(sender))
        WipeChanged()
        return
      end
    end
  end

  SYNC[kind.OK] = function(d, sender)
    local ask = GameDKP.wipeAsk
    if not ask or ask.s ~= s or d.id ~= ask.id or ns.Names.Same(sender, ns.PlayerName()) or not WipeOfficer(sender) then
      return
    end
    if Has(ask.ok, sender) then return end
    ask.ok[#ask.ok + 1] = sender
    ns.Print(ns.L.WIPE_AGREED:format(sender, #ask.ok, GameDKP.WIPE_NEED))
    if #ask.ok >= GameDKP.WIPE_NEED then
      GameDKP.wipeAsk = nil
      local record = { id = ask.id, ts = ns.Now(), by = ns.PlayerName(), ok = ask.ok }
      if GameDKP.demo then
        ApplyWipe(record, GameDKP.demo, s)
      else
        ApplyWipe(record, nil, s)
        lastWipeOffer[s] = GetTime()
        Send(kind.WIPE, { w = record }, "GUILD")
      end
    end
    WipeChanged()
  end

  SYNC[kind.NO] = function(d, sender)
    local ask = GameDKP.wipeAsk
    if not ask or ask.s ~= s or d.id ~= ask.id or Has(ask.no, sender) then return end
    ask.no[#ask.no + 1] = sender
    ns.Print(ns.L.WIPE_REFUSED:format(sender))
    WipeChanged()
  end

  SYNC[kind.WIPE] = function(d, sender)
    local data = GameDKP.RealData()
    local w = CleanWipe(d.w)
    if not data or not w then return end
    local have = data[kind.field]
    if type(have) == "table" and w.id == have.id then
      lastWipeOffer[s] = GetTime() -- someone else told the guild already
      return
    end
    if WipeNewer(w, have) and WipeTrusted(w, sender) then ApplyWipe(w, nil, s) end
  end
end

-- The loot council's wipe in a summary (lw): theirs newer - wipe too (when it counts); mine newer - offered
local function ReadLCWipe(d, sender, data)
  local theirs = CleanWipe(d.lw)
  if WipeNewer(theirs, data.lcwipe) then
    if WipeTrusted(theirs, sender) then ApplyWipe(theirs, nil, "lc") end
  elseif WipeNewer(data.lcwipe, theirs) then
    OfferWipe("lc")
  end
end

function SYNC.DSUM(d, sender)
  local data = GameDKP.RealData()
  if not data then return end
  local theirs = type(d.g) == "table" and d.g or {}
  local arrived = GetTime()
  ReadLCWipe(d, sender, data)
  for _, read in ipairs(GameDKP.summaryReaders) do ns.SafeCall(read, d, sender, data) end
  -- a full wipe: theirs is newer - wipe too (when it counts); mine is newer - they get it, and nothing of
  -- their old data comes here
  local wipe = CleanWipe(d.w)
  if WipeNewer(wipe, data.wipe) then
    if not WipeTrusted(wipe, sender) then return end
    ApplyWipe(wipe)
  elseif WipeNewer(data.wipe, wipe) then
    OfferWipe("dkp")
    return
  end
  -- they know entries I lack: my summary, so they offer them
  if DKP.Behind(data, theirs) then C_Timer.After(math.random(2, 6), function() SendSummary() end) end
  local config = DKP.Config(data.config)
  if config.ts > (tonumber(d.c) or 0) then
    C_Timer.After(math.random(1, 5), function()
      local now = GameDKP.RealData()
      if now then Send("DCFG", { c = DKP.Config(now.config), w = WipeId() }, "GUILD") end
    end)
  end
  if #DKP.Missing(data, theirs, 1) == 0 then return end
  -- after a random wait, unless someone else sent them since the summary came
  C_Timer.After(1 + math.random() * 4, function()
    local list = DKP.Missing(GameDKP.RealData() or {}, theirs, OFFER_MAX)
    local batch = {}
    for _, entry in ipairs(list) do
      if not (seenIds[entry.id] and seenIds[entry.id] >= arrived) then
        seenIds[entry.id] = GetTime()
        batch[#batch + 1] = entry
        if #batch == BATCH then
          Send("DENT", { e = batch, w = WipeId() }, "GUILD")
          batch = {}
        end
      end
    end
    if #batch > 0 then Send("DENT", { e = batch, w = WipeId() }, "GUILD") end
  end)
end

function SYNC.DENT(d, sender)
  -- (entries of the data from before a full wipe, or of a newer one this client has yet to meet: not taken)
  if type(d.e) ~= "table" or d.w ~= WipeId() then return end
  if not RosterReady() then
    pending[#pending + 1] = { list = d.e, sender = sender, w = d.w }
    return
  end
  if Take(d.e, sender) > 0 then Changed() end
end

function SYNC.DCFG(d)
  local data = GameDKP.RealData()
  if not data or type(d.c) ~= "table" or type(d.c.by) ~= "string" or d.w ~= WipeId() then return end
  if not ns.Roster.IsOfficer(d.c.by) then return end
  if DKP.MergeConfig(data, d.c) then Changed() end
end

GameDKP.SYNC = SYNC

ns.On("ROSTER", function()
  if #pending == 0 or not RosterReady() then return end
  local list = pending
  pending = {}
  local added = 0
  for _, item in ipairs(list) do if item.w == WipeId() then added = added + Take(item.list, item.sender) end end
  if added > 0 then Changed() end
end)
ns.On("GUILD", function() cache = {}; Changed() end)

-- the raid --------------------------------------------------------------------------------------------
-- guild.dkp.raid while the player leads a raid with DKP (kept over /reload):
--   { by, start, kills = { [encounterID] = true }, group, label, bosses, bossDkp,
--     bonus = { ontime = true, finish = true },     the bonuses booked in this raid
--     open = { [key] = { key, link, at, done } },   the corpses' items, done = { name, price } once handed out
--     trades = { { link, name, at } },              items to hand over by trade
--     dismissed = { [reminder key] = true }, wasInRaid }
-- Only the one who leads it awards boss kills and sees the loot master window, so nothing counts twice.
-- The group learns of the raid by a RAID message (GameDKP.raidInfo on every client, the raid bar).

local L = setmetatable({}, { __index = function(_, key) return ns.L[key] end })

function GameDKP.Raid()
  local data = GameDKP.Data()
  local raid = data and data.raid
  if type(raid) ~= "table" or not ns.Names.Same(raid.by, ns.PlayerName()) then return nil end
  for _, field in ipairs({ "kills", "bonus", "open", "trades", "dismissed", "pending" }) do
    if type(raid[field]) ~= "table" then raid[field] = {} end
  end
  return raid
end

-- what the group's loot master says about the raid: { label, lm, start (ns.Now), loot ("dkp" | "sr" | "lc"),
-- last = { link, name, amount } }
GameDKP.raidInfo = nil

local function RaidChanged() ns.Fire("DKP_RAID") end

local lastBroadcast = -math.huge
local function BroadcastRaid(force)
  if not force and GetTime() - lastBroadcast < 3 then return end
  lastBroadcast = GetTime()
  local raid = GameDKP.Raid()
  if raid then
    Send("RAID", { on = true, l = raid.label, p = raid.group, st = math.max(0, ns.Now() - (raid.start or ns.Now())),
      lc = raid.loot == "lc" or nil, lt = raid.loot, o = raid.opts }, "GROUP", nil, true)
  else
    Send("RAID", { on = false }, "GROUP", nil, true)
  end
end
GameDKP.BroadcastRaid = BroadcastRaid

local function InRaidInstance()
  local inside, kind = ns.Try(rawget(_G, "IsInInstance"))
  return inside and kind == "raid" or false
end

local function LeadsGroup()
  return (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end

-- groupId: a planned raid group (UI/RaidGroups.lua), or nil for whoever is in the group.
-- label: the raid's name in the entries' reasons and on the raid bar.
-- loot: with the loot system "both" (picked per raid), how this raid's loot goes: "dkp" (default), "sr" or "lc"
-- opts: with "both", the raid's own loot settings (Core/DKP.lua LootOpts; the raid planner)
function GameDKP.StartRaid(groupId, label, loot, opts)
  local data = GameDKP.Data()
  if not data or not GameDKP.CanEdit() then return false end
  data.raid = { by = ns.PlayerName(), start = ns.Now(), kills = {}, group = groupId, label = label, bosses = 0, bossDkp = 0,
    bonus = {}, open = {}, trades = {}, dismissed = {}, wasInRaid = InRaidInstance() }
  if GameDKP.Config().system == "both" and (loot == "lc" or loot == "sr") then data.raid.loot = loot end
  if GameDKP.Config().system == "both" then
    local clean = DKP.LootOpts(opts)
    if next(clean) then data.raid.opts = clean end
  end
  GameDKP.missedBosses = {}
  RememberGroup()
  Changed()
  BroadcastRaid(true)
  RaidChanged()
  ns.Print(ns.L.DKP_RAID_STARTED:format(label or ns.L.HUD_RAID, date("%H:%M")))
  return true
end

function GameDKP.EndRaid()
  local data = GameDKP.Data()
  local was = GameDKP.Raid()
  -- the raid in the ledger: its name, start and end, boss kills and who was in it
  if was and GameDKP.CanEdit() then
    local logged = GameDKP.Write("raid", { st = math.min(was.start or ns.Now(), ns.Now()), a = was.bosses or 0,
      r = was.label or ns.L.HUD_RAID, n = GameDKP.AwardTargets() })
    ns.Print(ns.L.DKP_RAID_LOGGED:format(was.label or ns.L.HUD_RAID, date("%H:%M", was.start or ns.Now()), date("%H:%M", ns.Now())))
    if logged then C_Timer.After(0.5, function() ns.Fire("DKP_RAID_LOGGED", logged) end) end
  end
  if data then data.raid = nil end
  Changed()
  if was then BroadcastRaid(true) end
  RaidChanged()
end

-- A bonus to everyone of the guild in the group: "ontime" or "finish"
function GameDKP.Bonus(kind)
  if not GameDKP.Points() then return nil, "zero" end
  local config = GameDKP.Config()
  local amount = config[kind]
  if not amount or amount <= 0 then return nil, "zero" end
  local entry, why = GameDKP.Award(GameDKP.AwardTargets(), amount, ns.L["DKP_REASON_" .. kind:upper()] .. RaidSuffix())
  local raid = GameDKP.Raid()
  if entry and raid then raid.bonus[kind] = true; RaidChanged() end
  return entry, why
end

-- Ends the raid, with the raid end bonus when it is not booked yet
function GameDKP.FinishRaid()
  local raid = GameDKP.Raid()
  if raid and not raid.bonus.finish and GameDKP.Config().finish > 0 and GameDKP.Points() then GameDKP.Bonus("finish") end
  GameDKP.EndRaid()
end

-- boss kills without a raid started (a reminder offers to book them)
GameDKP.missedBosses = {}

function GameDKP.OnEncounterEnd(encounterID, name, _, _, success)
  if success ~= 1 or not GameDKP.CanEdit() then return end
  -- the loot council without DKP: the kill only counts for the raid log, nothing to book
  if not GameDKP.Points() then
    local raid = GameDKP.Raid()
    if raid and not ns.IsSecret(encounterID) and not raid.kills[encounterID] then
      raid.kills[encounterID] = true
      raid.bosses = (raid.bosses or 0) + 1
      RaidChanged()
    end
    return
  end
  local boss = (type(name) == "string" and not ns.IsSecret(name)) and name or ns.L.DKP_BOSS
  local raid = GameDKP.Raid()
  if not raid then
    -- only for the one who leads the group, so the reminder is not everyone's
    if (IsInGroup and IsInGroup() and LeadsGroup()) or GameDKP.demo then
      table.insert(GameDKP.missedBosses, { name = boss, at = ns.Now() })
      RaidChanged()
    end
    return
  end
  if ns.IsSecret(encounterID) then encounterID = "?" .. ns.Now() end
  if raid.kills[encounterID] then return end
  raid.kills[encounterID] = true
  -- not booked by itself: the boss popup (UI.DKPBossPopup) asks the loot master, with the amount to change
  table.insert(raid.pending, { name = boss, at = ns.Now() })
  RaidChanged()
  ns.Fire("DKP_BOSS")
end

-- The boss kills waiting for their DKP (the popup works through them in order)
function GameDKP.PendingBosses()
  local raid = GameDKP.Raid()
  return raid and raid.pending or {}
end

-- Books the DKP of a boss kill waiting: amount to everyone who gets the raid's DKP (GameDKP.AwardTargets)
function GameDKP.BookBoss(index, amount)
  local raid = GameDKP.Raid()
  local boss = raid and raid.pending[index]
  if not boss then return nil end
  amount = math.floor(tonumber(amount) or 0)
  local entry
  if amount > 0 then
    entry = GameDKP.Award(GameDKP.AwardTargets(), amount, ns.L.DKP_REASON_BOSS:format(boss.name) .. RaidSuffix())
    if not entry then return nil end
    raid.bosses, raid.bossDkp = (raid.bosses or 0) + 1, (raid.bossDkp or 0) + amount
    ns.Print(ns.L.DKP_BOSS_AWARDED:format(amount, #entry.n, boss.name))
  end
  table.remove(raid.pending, index)
  RaidChanged()
  ns.Fire("DKP_BOSS")
  return entry
end

-- A boss kill that gets no DKP
function GameDKP.SkipBoss(index)
  local raid = GameDKP.Raid()
  if not raid or not raid.pending[index] then return end
  table.remove(raid.pending, index)
  RaidChanged()
  ns.Fire("DKP_BOSS")
end

-- Books a boss kill the reminder offered (to whoever is in the group now)
function GameDKP.BookMissedBoss(index)
  local boss = GameDKP.missedBosses[index]
  if not boss then return end
  table.remove(GameDKP.missedBosses, index)
  local config = GameDKP.Config()
  if config.boss > 0 then GameDKP.Award(GameDKP.GroupMembers(), config.boss, ns.L.DKP_REASON_BOSS:format(boss.name)) end
  RaidChanged()
end

-- loot ------------------------------------------------------------------------------------------------
-- The loot of a corpse the raid's leader opens: items from the quality in the settings on. Each one is
-- kept as an open item of the raid until it is handed out (or dropped by hand), so nothing is forgotten
-- when the loot window closes.

GameDKP.loot = {} -- { { key, link, slot, icon } } of the open loot window

local function ItemQuality(link)
  local quality = select(3, ns.Try(rawget(_G, "GetItemInfo"), link))
  return tonumber(quality)
end

-- The same item of the same corpse gets the same key when the corpse is opened again
local function LootKey(slot, link)
  local id = link:match("item:(%d+)") or link
  local guid = ns.Try(rawget(_G, "GetLootSourceInfo"), slot)
  if type(guid) == "string" and not ns.IsSecret(guid) and guid ~= "" then return guid .. ":" .. slot .. ":" .. id end
  return "slot" .. slot .. ":" .. id
end

local function OnLootOpened()
  GameDKP.loot = {}
  local raid = GameDKP.Raid()
  if not raid or not GameDKP.CanEdit() then return end
  local config = GameDKP.Config()
  for slot = 1, ns.Try(rawget(_G, "GetNumLootItems")) or 0 do
    local link = ns.Try(rawget(_G, "GetLootSlotLink"), slot)
    if type(link) == "string" and not ns.IsSecret(link) then
      local quality = ItemQuality(link)
      if quality and quality >= config.quality then
        local key = LootKey(slot, link)
        local icon = ns.Try(rawget(_G, "GetLootSlotInfo"), slot)
        GameDKP.loot[#GameDKP.loot + 1] = { key = key, link = link, slot = slot, icon = icon }
        if not raid.open[key] then raid.open[key] = { key = key, link = link, at = ns.Now() } end
      end
    end
  end
  if #GameDKP.loot > 0 then ns.Fire("DKP_LOOT", true) end
  RaidChanged()
end

local function OnLootClosed()
  GameDKP.loot = {}
  ns.Fire("DKP_LOOT", false)
  RaidChanged()
end

-- The items for the loot master window: the open corpse's first (those handed out with who got them),
-- then the open items of earlier corpses. { key, link, slot (only while its corpse is open), icon, done }
function GameDKP.LootList()
  local raid = GameDKP.Raid()
  local list, seen = {}, {}
  for _, item in ipairs(GameDKP.loot) do
    local open = raid and item.key and raid.open[item.key]
    list[#list + 1] = { key = item.key, link = item.link, slot = item.slot, icon = item.icon, done = open and open.done }
    if item.key then seen[item.key] = true end
  end
  local rest = {}
  for key, open in pairs(raid and raid.open or {}) do
    if not seen[key] and not open.done then rest[#rest + 1] = { key = key, link = open.link, at = open.at } end
  end
  table.sort(rest, function(a, b) return (a.at or 0) < (b.at or 0) end)
  for _, item in ipairs(rest) do list[#list + 1] = item end
  return list
end

-- The open items not handed out yet (without the one up now)
function GameDKP.OpenCount()
  local raid = GameDKP.Raid()
  local s = GameDKP.session
  local count = 0
  for key, open in pairs(raid and raid.open or {}) do
    if not open.done and not (s and not s.done and s.openKey == key) then count = count + 1 end
  end
  return count
end

local function MarkOpen(key, done)
  local raid = GameDKP.Raid()
  local open = raid and key and raid.open[key]
  if open then open.done = done end
end
GameDKP.MarkOpen = MarkOpen -- (Game/LootCouncil.lua)

-- An open item the loot master takes off the list by hand
function GameDKP.DropOpen(key)
  MarkOpen(key, { dropped = true })
  RaidChanged()
  ns.Fire("DKP_SESSION")
end

-- items to hand over by trade (master loot not possible) -----------------------------------------------

function GameDKP.Trades()
  local raid = GameDKP.Raid()
  return raid and raid.trades or {}
end

local function AddTrade(link, name)
  local raid = GameDKP.Raid()
  if not raid then return end
  table.insert(raid.trades, { link = link, name = name, at = ns.Now() })
  RaidChanged()
end
GameDKP.AddTrade = AddTrade -- (Game/LootCouncil.lua)

function GameDKP.RemoveTrade(index)
  local raid = GameDKP.Raid()
  if raid and raid.trades[index] then
    table.remove(raid.trades, index)
    RaidChanged()
  end
end

local function RemoveTradeOf(link, name)
  for i, trade in ipairs(GameDKP.Trades()) do
    if trade.link == link and ns.Names.Same(trade.name, name) then GameDKP.RemoveTrade(i) return end
  end
end

-- reminders -------------------------------------------------------------------------------------------
-- What an officer may have forgotten, for the raid bar: { key, text, action, actionText }. Worked out from
-- the state each time; a reminder taken away by hand (GameDKP.Dismiss) stays away for this raid.

local dismissedNoRaid = {}
local ONTIME_AFTER = 15 * 60  -- the on-time bonus is reminded of after this many seconds of raid
local ASSIGN_AFTER = 15       -- an item whose time is up and not handed out, after this many seconds

function GameDKP.Reminders()
  local list = {}
  if not GameDKP.CanEdit() then return list end
  local raid = GameDKP.Raid()
  local dismissed = raid and raid.dismissed or dismissedNoRaid
  local function Add(key, text, action)
    if not dismissed[key] then list[#list + 1] = { key = key, text = text, action = action } end
  end
  if not raid then
    if (InRaidInstance() and LeadsGroup()) then
      Add("start", L.REM_START, function() ns.UI.DKPStartRaid.Open() end)
    end
    for i, boss in ipairs(GameDKP.missedBosses) do
      Add("boss" .. boss.at .. i, L.REM_BOSS:format(boss.name, GameDKP.Config().boss), function() GameDKP.BookMissedBoss(i) end)
    end
    return list
  end
  for _, boss in ipairs(raid.pending) do
    Add("pending" .. boss.at, L.REM_BOSS_PENDING:format(boss.name), function() ns.UI.DKPBossPopup.Show() end)
  end
  local s = GameDKP.session
  if s and s.closed and not s.done and s.closedAt and GetTime() - s.closedAt > ASSIGN_AFTER then
    Add("assign" .. s.sid, L.REM_ASSIGN:format(s.link), function() ns.UI.DKPLootMaster.Show() end)
  end
  local open = GameDKP.OpenCount()
  if open > 0 and #GameDKP.loot == 0 then
    Add("open", L.REM_OPEN:format(open), function() ns.UI.DKPLootMaster.Show() end)
  end
  for i, trade in ipairs(raid.trades) do
    Add("trade" .. trade.at .. trade.name, L.REM_TRADE:format(trade.name, trade.link), function()
      ns.Print(L.REM_TRADE_HOW:format(trade.name))
    end)
  end
  local config = GameDKP.Config()
  local points = GameDKP.Points()
  if points and not raid.bonus.ontime and config.ontime > 0 and ns.Now() - (raid.start or ns.Now()) > ONTIME_AFTER then
    Add("ontime", L.REM_ONTIME:format(config.ontime), function() GameDKP.Bonus("ontime") end)
  end
  local gone = not GameDKP.demo and not (IsInGroup and IsInGroup())
  local left = raid.wasInRaid and not InRaidInstance()
  if gone or left then
    Add("end", (raid.bonus.finish or not points or config.finish <= 0) and L.REM_END or L.REM_END_BONUS:format(config.finish), function() GameDKP.FinishRaid() end)
  end
  return list
end

function GameDKP.Dismiss(key)
  local raid = GameDKP.Raid()
  local dismissed = raid and raid.dismissed or dismissedNoRaid
  dismissed[key] = true
  -- a boss kill taken away is gone for good
  local at = key:match("^boss(%d+)")
  if at then
    for i, boss in ipairs(GameDKP.missedBosses) do
      if tostring(boss.at) == at:sub(1, #tostring(boss.at)) then table.remove(GameDKP.missedBosses, i) break end
    end
  end
  RaidChanged()
end

-- in the raid's instance once: leaving it later is "the raid is over"
local function NoteInstance()
  local raid = GameDKP.Raid()
  if raid and InRaidInstance() and not raid.wasInRaid then raid.wasInRaid = true end
  RaidChanged()
end

-- master loot (after auxLoot's MasterLoot.lua) --------------------------------------------------------

local function LootMethod()
  local get = rawget(_G, "GetLootMethod") or (C_PartyInfo and C_PartyInfo.GetLootMethod)
  if not get then return nil end
  return ns.Try(get)
end

-- Older clients name the method ("master"), newer ones give Enum.LootMethod
local function IsMasterMethod(method)
  if method == "master" then return true end
  local enum = rawget(_G, "Enum") and Enum.LootMethod
  return type(method) == "number" and method == (enum and enum.Masterlooter or 2)
end

function GameDKP.IsMasterLooter()
  if GameDKP.demo then return true end
  local is = rawget(_G, "IsMasterLooter")
  if is and ns.Try(is) then return true end
  local method, partyMaster = LootMethod()
  return IsMasterMethod(method) and partyMaster == 0
end

-- The loot slot holding link in the open loot window: the same link first, else the same item
local function SlotFor(link)
  local id = type(link) == "string" and link:match("item:(%d+)")
  local count = ns.Try(rawget(_G, "GetNumLootItems")) or 0
  local byId
  for slot = 1, count do
    local other = ns.Try(rawget(_G, "GetLootSlotLink"), slot)
    if type(other) == "string" and not ns.IsSecret(other) then
      if other == link then return slot end
      if not byId and id and other:match("item:(%d+)") == id then byId = slot end
    end
  end
  return byId
end

-- The master loot candidate index of name: the exact name at once, a loose match (first name only) only
-- when it is the only one, since an item handed out does not come back
-- Second result: true when the game hid some candidates' names (secret values in instances), so the
-- winner may be among them and only the game's own loot frame can give it.
local function FindCandidate(slot, name)
  local get = rawget(_G, "GetMasterLootCandidate")
  if not get then return nil end
  local want = ns.Names.Key(name)
  local first = want:match("^(%S+)")
  local loose, matches, hidden = nil, 0, false
  for i = 1, 40 do
    local who = ns.Try(get, slot, i)
    if ns.IsSecret(who) then
      hidden = true
    elseif type(who) == "string" and who ~= "" then
      local key = ns.Names.Key(ns.Names.Normalize(who))
      if key == want then return i end
      if key:match("^(%S+)") == first then loose, matches = i, matches + 1 end
    end
  end
  if matches == 1 then return loose end
  return nil, hidden
end

-- The names master loot offers for slot (the readable ones)
local function Candidates(slot)
  local get = rawget(_G, "GetMasterLootCandidate")
  local list = {}
  if not get or not slot then return list end
  for i = 1, 40 do
    local who = ns.Try(get, slot, i)
    if type(who) == "string" and not ns.IsSecret(who) and who ~= "" then list[#list + 1] = ns.Names.Normalize(who) end
  end
  return list
end

-- How many loot slots hold link now (two of the same item may drop)
local function CountInLoot(link)
  local count = ns.Try(rawget(_G, "GetNumLootItems")) or 0
  local n = 0
  for slot = 1, count do
    local other = ns.Try(rawget(_G, "GetLootSlotLink"), slot)
    if type(other) == "string" and not ns.IsSecret(other) and other == link then n = n + 1 end
  end
  return n
end

-- A random raider for an item nobody wanted: one master loot offers it to, else one of the group's
-- guild members (the loot master too). Returns the name or nil, why.
function GameDKP.RandomCandidate(link)
  local list = {}
  local slot = not GameDKP.demo and link and SlotFor(link)
  if slot then list = Candidates(slot) end
  if #list == 0 then list = GameDKP.GroupMembers() end
  if #list == 0 then return nil, ns.L.DKP_RANDOM_NONE end
  return list[math.random(#list)]
end

-- Gives link to name by master loot. Returns true, or false and why (the winner gets it by trade then).
function GameDKP.GiveLoot(link, name)
  if GameDKP.demo then return true end
  local give = rawget(_G, "GiveMasterLoot")
  if not give or not rawget(_G, "GetMasterLootCandidate") then return false, ns.L.DKP_ML_NO_API end
  if not GameDKP.IsMasterLooter() then return false, ns.L.DKP_ML_NOT_LOOTER end
  local slot = SlotFor(link)
  if not slot then return false, ns.L.DKP_ML_NOT_OPEN end
  local index, hidden = FindCandidate(slot, name)
  if not index then return false, hidden and ns.L.DKP_ML_HIDDEN or ns.L.DKP_ML_CANT:format(name) end
  local before = CountInLoot(link)
  local ok = pcall(give, slot, index)
  if not ok then return false, ns.L.DKP_ML_CANT:format(name) end
  -- the game may still refuse it (out of range, bags full): then the item stays in the loot window
  C_Timer.After(1.5, function()
    local open = (ns.Try(rawget(_G, "GetNumLootItems")) or 0) > 0
    if open and CountInLoot(link) >= before then
      ns.Print(ns.L.DKP_ML_REFUSED:format(tostring(link), name))
      ns.Fire("DKP_GIVE_FAILED", link, name)
    end
  end)
  ns.Fire("DKP_GIVEN", link, name)
  return true
end

-- The disenchanters (settings.dkpDisenchanter "Ana, Bob"): the later ones stand in when the first cannot
-- take the item
function GameDKP.Disenchanters()
  local list = {}
  for name in tostring(ns.Settings().dkpDisenchanter or ""):gmatch("[^,;]+") do
    name = ns.Names.Normalize(name)
    if name ~= "" then list[#list + 1] = name end
  end
  return list
end

-- The player's target as the disenchanter (shift: one more, or out again). Returns the name or nil, why.
function GameDKP.SetDisenchanterFromTarget(add)
  if not UnitExists("target") or not UnitIsPlayer("target") then return nil, ns.L.DKP_DE_TARGET end
  local name = ns.Names.FromUnit(UnitName("target"))
  if name == "" then return nil, ns.L.DKP_DE_TARGET end
  local list = add and GameDKP.Disenchanters() or {}
  local out, found = {}, false
  for _, other in ipairs(list) do
    if ns.Names.Same(other, name) then found = true else out[#out + 1] = other end
  end
  if not found then out[#out + 1] = name end
  ns.Settings().dkpDisenchanter = table.concat(out, ", ")
  ns.Fire("DKP_SESSION")
  return name
end

-- The first disenchanter who can take link now (the first one when the item is not in a loot window)
local function PickDisenchanter(link)
  local list = GameDKP.Disenchanters()
  if #list == 0 then return nil, ns.L.DKP_DE_NONE end
  local slot = not GameDKP.demo and SlotFor(link)
  if not slot then return list[1] end
  for _, name in ipairs(list) do
    if FindCandidate(slot, name) then return name end
  end
  return nil, ns.L.DKP_ML_CANT:format(table.concat(list, ", "))
end

-- chat ------------------------------------------------------------------------------------------------
-- Lines to the group one after the other (a short gap, the game drops a burst). The channel is the
-- player's choice (settings.dkpChannel), stepped down to one they may use: a raid warning without lead or
-- assist goes to the raid, the raid outside one to the party. In demo mode only printed here.

GameDKP.CHANNELS = { "auto", "RAID_WARNING", "RAID", "PARTY" }
local TICKS = { [10] = true, [5] = true, [3] = true, [2] = true, [1] = true }
local sayQueue, saying = {}, false

function GameDKP.Channel()
  local channel = ns.Settings().dkpChannel or "auto"
  local raid = IsInRaid and IsInRaid()
  local lead = UnitIsGroupLeader("player") or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))
  if channel == "auto" then channel = raid and "RAID_WARNING" or "PARTY" end
  if channel == "RAID_WARNING" and not (lead and raid) then channel = raid and "RAID" or "PARTY" end
  if channel == "RAID" and not raid then channel = "PARTY" end
  return channel
end

function GameDKP.NextChannel()
  local now = ns.Settings().dkpChannel or "auto"
  for i, channel in ipairs(GameDKP.CHANNELS) do
    if channel == now then
      ns.Settings().dkpChannel = GameDKP.CHANNELS[i % #GameDKP.CHANNELS + 1]
      return
    end
  end
  ns.Settings().dkpChannel = "auto"
end

local function Pump()
  local text = table.remove(sayQueue, 1)
  if not text then saying = false return end
  saying = true
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or rawget(_G, "SendChatMessage")
  if send and IsInGroup and IsInGroup() then pcall(send, text, GameDKP.Channel()) else ns.Print(text) end
  C_Timer.After(0.3, Pump)
end

local function Announce(text)
  if GameDKP.demo then return ns.Print("|cffff9933[Demo " .. GameDKP.Channel():lower() .. "]|r " .. text) end
  sayQueue[#sayQueue + 1] = text
  if not saying then Pump() end
end
GameDKP.Announce = Announce

local function NoteText(note)
  note = type(note) == "string" and note:match("^%s*(.-)%s*$") or ""
  return note ~= "" and (" – " .. note) or ""
end

-- loot sessions: the loot master's side ---------------------------------------------------------------
-- GameDKP.session = { sid, mode, link, slot, ends (GetTime), minBid, step, note, only = { [key] = name },
--   bids, rolls = { [key] = { name, kind, value, by, count } }, invalid = { [key] = "1-50" }, passed,
--   closed, done, result (a roll's DKP.RollResult once closed), winner, price }

GameDKP.session = nil
local sessionTimer
local lastTick

local function SessionChanged() ns.Fire("DKP_SESSION") end

local function Names(list) return table.concat(list, ", ") end

local function CloseSession()
  local s = GameDKP.session
  if not s or s.closed then return end
  s.closed, s.closedAt = true, GetTime()
  if sessionTimer then sessionTimer:Cancel(); sessionTimer = nil end
  -- a roll: the outcome, a tie is rolled again among the tied (unless switched off)
  if s.mode == "roll" then
    s.result = DKP.RollResult(s, GameDKP.PlusOne())
    if s.result.tie then
      Announce(ns.L.DKP_SAY_TIE:format(Names(s.result.tie), s.result.value))
      if ns.Settings().dkpAutoReroll ~= false then
        C_Timer.After(2, function()
          if GameDKP.session == s and not s.done then GameDKP.Reroll() end
        end)
      end
    elseif s.result.winner and s.sr ~= "hr" then -- (a hard reserve was said already)
      Announce(ns.L.DKP_SAY_ROLLED:format(s.result.winner, s.result.value, ns.L["DKP_" .. s.result.kind:upper()], s.link))
    end
  end
  SessionChanged()
end

local function Watch()
  if sessionTimer then sessionTimer:Cancel() end
  lastTick = nil
  sessionTimer = C_Timer.NewTicker(0.25, function()
    local s = GameDKP.session
    if not s or s.closed then return end
    local left = math.ceil(s.ends - GetTime())
    if left <= 0 then return CloseSession() end
    if left ~= lastTick then
      lastTick = left
      ns.Fire("DKP_TICK", left)
      if TICKS[left] and ns.Settings().dkpTicks ~= false then Announce(tostring(left)) end
    end
  end)
end

-- Starts an auction ("bid") or a roll ("roll") of an item. slot: its loot slot, or nil. only: names
-- (a reroll among them). openKey: the raid's open item it is (marked handed out with it). The note
-- (settings.dkpNote, "tank prio") goes into the announcement.
-- reason "sr": a roll among those who reserved the item (Game/SoftRes.lua), free of DKP
function GameDKP.StartSession(link, mode, slot, only, openKey, reason)
  if not GameDKP.CanEdit() then return false, "rights" end
  local s = GameDKP.session
  if s and not s.done then return false, "busy" end
  local config = GameDKP.Config()
  local seconds = mode == "bid" and config.bidTime or config.rollTime
  local sid = ("%x%x"):format(math.random(0, 65535), ns.Now() % 65536)
  local note = ns.Settings().dkpNote
  local onlyKeys
  if only then
    onlyKeys = {}
    for _, name in ipairs(only) do onlyKeys[ns.Names.Key(name)] = name end
  end
  GameDKP.session = { sid = sid, mode = mode, link = link, slot = slot, ends = GetTime() + seconds, note = note,
    minBid = config.minBid, step = config.step, bids = {}, rolls = {}, passed = {}, invalid = {}, only = onlyKeys,
    openKey = openKey, startedAt = GetTime(), pool = GameDKP.Pool(), sr = (reason == "sr" or reason == "hr") and reason or nil }
  Watch()
  SessionChanged()
  Send("AUC", { s = sid, m = mode, i = link, e = seconds, mb = config.minBid, st = config.step, p = GameDKP.session.pool,
    n = type(note) == "string" and note:sub(1, 60) or nil, o = only, sr = GameDKP.session.sr }, "GROUP", nil, true)
  if reason == "hr" and only then
    Announce(ns.L.RES_SAY_HARD:format(link, Names(only)))
  elseif reason == "sr" and only then
    Announce(ns.L.RES_SAY_ROLL:format(link, Names(only), seconds))
  elseif reason == "sr" then
    Announce(ns.L.RES_SAY_FREE:format(link, NoteText(note), seconds))
  elseif only then
    Announce(ns.L.DKP_SAY_REROLL:format(Names(only), link, seconds))
  elseif mode == "bid" then
    Announce(ns.L.DKP_SAY_AUCTION:format(link, NoteText(note), config.minBid, seconds))
  else
    Announce(ns.L.DKP_SAY_ROLL:format(link, NoteText(note), seconds))
  end
  return true
end

-- A roll again, among the tied only
function GameDKP.Reroll()
  local s = GameDKP.session
  if not s or s.mode ~= "roll" or not (s.result and s.result.tie) then return false end
  local tie, link, slot = s.result.tie, s.link, s.slot
  s.done = true
  -- (a soft reserve roll stays one: the tied are reservers)
  return GameDKP.StartSession(link, "roll", slot, tie, s.openKey, s.sr == "sr" and "sr" or nil)
end

-- The wrong button (auction instead of roll): in the first seconds, before anyone took part, the item
-- goes up again the other way, without "called off"
GameDKP.SWITCH_TIME = 5
function GameDKP.CanSwitch()
  local s = GameDKP.session
  return s ~= nil and not s.done and not s.closed and not s.only and GetTime() - (s.startedAt or 0) <= GameDKP.SWITCH_TIME
    and #s.bids == 0 and next(s.rolls) == nil
end

function GameDKP.SwitchMode()
  if not GameDKP.CanSwitch() then return false end
  local s = GameDKP.session
  s.done, s.closed = true, true
  if sessionTimer then sessionTimer:Cancel(); sessionTimer = nil end
  Send("CAN", { s = s.sid, q = true }, "GROUP", nil, true)
  return GameDKP.StartSession(s.link, s.mode == "bid" and "roll" or "bid", s.slot, nil, s.openKey)
end

-- Puts the item up again, as an auction or a roll (nobody bid, or the wrong way): the old one ends quietly
function GameDKP.Restart(mode)
  local s = GameDKP.session
  if not s or s.done then return false end
  s.done, s.closed = true, true
  if sessionTimer then sessionTimer:Cancel(); sessionTimer = nil end
  Send("CAN", { s = s.sid, q = true }, "GROUP", nil, true)
  return GameDKP.StartSession(s.link, mode or s.mode, s.slot, nil, s.openKey)
end

-- More time (also after it closed: it opens again)
function GameDKP.Extend(seconds)
  local s = GameDKP.session
  if not s or s.done then return end
  s.ends = math.max(s.ends, GetTime()) + seconds
  s.closed, s.result = false, nil
  Watch()
  SessionChanged()
  Send("AUX", { s = s.sid, e = math.ceil(s.ends - GetTime()) }, "GROUP", nil, true)
end

function GameDKP.CloseNow() CloseSession() end

function GameDKP.Cancel()
  local s = GameDKP.session
  if not s or s.done then return end
  s.done, s.closed = true, true
  if sessionTimer then sessionTimer:Cancel(); sessionTimer = nil end
  Send("CAN", { s = s.sid }, "GROUP", nil, true)
  SessionChanged()
end

-- Gives the item to name for amount DKP (0: free), writes it to the ledger and tells the group. The item
-- itself is handed out by master loot GIVE_DELAY seconds later, so a wrong click can still be taken back
-- (GameDKP.UndoAssign, within UNDO_TIME); without master loot it goes onto the list of trades.
-- how: nil (won), "self" (the loot master keeps it) or "de" (the disenchanter).
GameDKP.GIVE_DELAY = 3
GameDKP.UNDO_TIME = 10

local function HandOut(s)
  if s.undone or s.given ~= nil then return end
  local given, whyNot = GameDKP.GiveLoot(s.link, s.winner)
  s.given = given and true or false
  if given and GameDKP.demo then ns.Fire("DKP_GIVEN", s.link, s.winner) end
  if not given then
    ns.Print(ns.L.DKP_TRADE:format(s.winner) .. " (" .. tostring(whyNot) .. ")")
    AddTrade(s.link, s.winner)
  end
  SessionChanged()
end

-- The game refused the master loot give: the winner gets it by trade
ns.On("DKP_GIVE_FAILED", function(link, name)
  local s = GameDKP.session
  if s and s.link == link and s.winner and ns.Names.Same(s.winner, name) then s.given = false end
  AddTrade(link, name)
  SessionChanged()
end)

-- comment: a few words to the handing out (the disenchant's why), in the entry's reason and the announcement
function GameDKP.Assign(name, amount, how, comment)
  local s = GameDKP.session
  if not s or s.done then return false end
  amount = math.max(0, math.floor(tonumber(amount) or 0))
  local reason = (how == "de" and ns.L.DKP_REASON_DE) or (how == "self" and ns.L.DKP_REASON_SELF)
    or (how == "rnd" and ns.L.DKP_REASON_RANDOM) or (s.mode == "bid" and ns.L.DKP_REASON_AUCTION) or ns.L.DKP_REASON_ROLL
  comment = type(comment) == "string" and comment:gsub("|", ""):match("^%s*(.-)%s*$") or ""
  if comment ~= "" then reason = reason .. ": " .. comment:sub(1, 80) end
  local entry, why = GameDKP.Charge(name, amount, s.link, reason, s.pool or "", how)
  if not entry then return false, why end
  s.done, s.closed, s.winner, s.price, s.how = true, true, name, amount, how
  s.entryId, s.assignedAt, s.undone, s.given = entry.id, GetTime(), nil, nil
  if sessionTimer then sessionTimer:Cancel(); sessionTimer = nil end
  MarkOpen(s.openKey, { name = name, price = amount })
  Send("END", { s = s.sid, w = name, a = amount, i = s.link }, "GROUP", nil, true)
  if how == "de" then
    Announce(ns.L.DKP_ANNOUNCE_DE:format(s.link, name) .. (comment ~= "" and (" (" .. comment .. ")") or ""))
  elseif how == "self" then
    Announce(ns.L.DKP_ANNOUNCE_SELF:format(s.link, name))
  elseif how == "rnd" then
    Announce(ns.L.DKP_ANNOUNCE_RANDOM:format(s.link, name))
  elseif s.sr then
    Announce(ns.L.RES_ANNOUNCE:format(s.link, name))
  else
    Announce(ns.L.DKP_ANNOUNCE:format(s.link, name, amount))
  end
  -- soft reserves: the winner's reserve of the item (a hard reserve: the item's) is used up
  if s.sr and ns.GameSR then s.srUsed = ns.GameSR.UseUp(s.link, name) end
  C_Timer.After(GameDKP.GIVE_DELAY, function() HandOut(s) end)
  SessionChanged()
  RaidChanged()
  return true
end

-- Seconds left to take the last handing out back, nil when it is too late
function GameDKP.UndoLeft()
  local s = GameDKP.session
  if not s or not s.done or not s.entryId or s.undone then return nil end
  local left = GameDKP.UNDO_TIME - (GetTime() - (s.assignedAt or 0))
  return left > 0 and left or nil
end

-- Seconds until the item is handed out, nil once it is (or it was taken back)
function GameDKP.GiveLeft()
  local s = GameDKP.session
  if not s or not s.done or not s.entryId or s.undone or s.given ~= nil then return nil end
  return math.max(0, GameDKP.GIVE_DELAY - (GetTime() - (s.assignedAt or 0)))
end

-- Takes the handing out back: the DKP entry is undone, the group told, the item open again to give to
-- someone else. An item already handed out by master loot must come back by trade.
function GameDKP.UndoAssign()
  if not GameDKP.UndoLeft() then return false end
  local s = GameDKP.session
  GameDKP.Undo(s.entryId)
  s.undone = true
  if s.given then ns.Print(ns.L.DKP_UNDO_GIVEN:format(s.winner)) end
  RemoveTradeOf(s.link, s.winner)
  Announce(ns.L.DKP_SAY_UNDO:format(s.link, s.winner))
  if s.srUsed and ns.GameSR then ns.GameSR.Restore(s.srUsed) end
  s.srUsed = nil
  MarkOpen(s.openKey, nil)
  s.done, s.closed, s.closedAt = false, true, GetTime()
  s.winner, s.price, s.how, s.entryId, s.given = nil, nil, nil, nil, nil
  Send("REOPEN", { s = s.sid }, "GROUP", nil, true)
  SessionChanged()
  RaidChanged()
  return true
end

-- The loot master keeps it / the disenchanter gets it, for nothing
function GameDKP.AssignSelf() return GameDKP.Assign(ns.PlayerName(), 0, "self") end

-- Nobody wants it: a random raider gets it, for nothing
function GameDKP.AssignRandom()
  local s = GameDKP.session
  if not s or s.done then return false end
  local name, why = GameDKP.RandomCandidate(s.link)
  if not name then return false, why end
  return GameDKP.Assign(name, 0, "rnd")
end

function GameDKP.AssignDisenchanter(comment)
  local s = GameDKP.session
  if not s then return false end
  local name, why = PickDisenchanter(s.link)
  if not name then return false, why end
  return GameDKP.Assign(name, 0, "de", comment)
end

-- Nobody wants it: the session ends without a winner
function GameDKP.NoWinner()
  local s = GameDKP.session
  if not s or s.done then return end
  s.done, s.closed = true, true
  if sessionTimer then sessionTimer:Cancel(); sessionTimer = nil end
  MarkOpen(s.openKey, { none = true })
  Send("END", { s = s.sid, i = s.link }, "GROUP", nil, true)
  Announce(ns.L.DKP_ANNOUNCE_NONE:format(s.link))
  SessionChanged()
  RaidChanged()
end

-- The loot master's window is done with the session
function GameDKP.ClearSession()
  local s = GameDKP.session
  if s and not s.done then return end
  GameDKP.session = nil
  SessionChanged()
end

local function OpenFor(s, kind)
  return s and not s.done and not s.closed and s.mode == kind
end

-- Whether name may take part (a reroll: only the tied)
local function MayJoin(s, name)
  return not s.only or s.only[ns.Names.Key(name)] ~= nil
end

-- A bid reaches the loot master
local function TakeBid(sid, name, amount)
  local s = GameDKP.session
  if not s or s.sid ~= sid then return end
  if not OpenFor(s, "bid") then
    Send("REJ", { s = sid, r = "closed" }, "WHISPER", name, true)
    return
  end
  local config = GameDKP.Config()
  local why = DKP.CheckBid(s, name, amount, GameDKP.Balance(name, s.pool), config.negative)
  if why then
    Send("REJ", { s = sid, r = why }, "WHISPER", name, true)
    return
  end
  s.bids[#s.bids + 1] = { name = name, amount = amount, at = GetTime() }
  s.passed[ns.Names.Key(name)] = nil
  -- a late bid: everyone gets a few seconds to answer it
  if s.ends - GetTime() < DKP.SNIPE then
    s.ends = GetTime() + DKP.SNIPE
    Send("AUX", { s = sid, e = DKP.SNIPE }, "GROUP", nil, true)
  end
  Send("HIGH", { s = sid, n = name, a = amount }, "GROUP", nil, true)
  SessionChanged()
end

-- A roll counts once: a second one only shows as "rolled twice"
local function CountRoll(s, name, kind, value, by)
  if not MayJoin(s, name) then return end
  local key = ns.Names.Key(name)
  local entry = s.rolls[key] or { name = name }
  if entry.value then
    entry.count = (entry.count or 1) + 1
    SessionChanged()
    return
  end
  entry.kind, entry.value, entry.by, entry.count = kind or entry.kind or "ms", value, by, 1
  s.rolls[key] = entry
  s.passed[key] = nil
  Send("RL", { s = s.sid, n = name, k = entry.kind, v = value, b = by }, "GROUP", nil, true)
  SessionChanged()
end

-- "I roll": the game's /roll should follow; if it doesn't come (or can't be read), the loot master rolls
local function TakeRollIntent(sid, name, kind)
  local s = GameDKP.session
  if not s or s.sid ~= sid or not OpenFor(s, "roll") or not DKP.ROLL_RANGE[kind] or not MayJoin(s, name) then return end
  local key = ns.Names.Key(name)
  if s.rolls[key] and s.rolls[key].value then return end
  s.rolls[key] = { name = name, kind = kind }
  SessionChanged()
  C_Timer.After(ROLL_WAIT, function()
    local now = GameDKP.session
    if now ~= s or s.done then return end
    local entry = s.rolls[key]
    if entry and not entry.value then CountRoll(s, name, entry.kind, math.random(1, DKP.ROLL_RANGE[entry.kind]), "lm") end
  end)
end

-- The game's roll line, read by the loot master. A roll of another range does not count: it is marked,
-- and said in the chat once (settings.dkpAnnounceInvalid).
local rollPattern
local function OnSystemMessage(text)
  local s = GameDKP.session
  if not OpenFor(s, "roll") or type(text) ~= "string" or ns.IsSecret(text) then return end
  rollPattern = rollPattern or DKP.RollPattern(rawget(_G, "RANDOM_ROLL_RESULT"))
  if not rollPattern then return end
  local name, value, low, high = text:match(rollPattern)
  value, low, high = tonumber(value), tonumber(low), tonumber(high)
  if not name or not value then return end
  name = ns.Names.Normalize(name)
  local m = ns.Roster.Find(name)
  if m then name = m.name end
  -- the roll line may name the first name only: the one who said "I roll" with that first name
  if not m then
    local first = ns.Names.Key(name) .. " "
    for key, entry in pairs(s.rolls) do
      if key:sub(1, #first) == first then name = entry.name break end
    end
  end
  local kind = DKP.RollKind(low, high)
  if not kind then
    local key = ns.Names.Key(name)
    if not s.invalid[key] and MayJoin(s, name) then
      s.invalid[key] = { name = name, range = low .. "-" .. high }
      if ns.Settings().dkpAnnounceInvalid ~= false then Announce(ns.L.DKP_SAY_INVALID:format(name, low .. "-" .. high)) end
      SessionChanged()
    end
    return
  end
  CountRoll(s, name, kind, value, "roll")
end

-- A bid typed into the raid chat ("50"): for those without UnbrokenGM
local function OnGroupChat(text, sender)
  local s = GameDKP.session
  if not OpenFor(s, "bid") or ns.AnySecret(text, sender) or type(text) ~= "string" then return end
  local amount = tonumber(text:match("^%s*(%d+)%s*$"))
  if not amount then return end
  local name = ns.Names.Normalize(sender)
  local m = ns.Roster.Find(name)
  TakeBid(s.sid, m and m.name or name, amount)
end

-- loot sessions: everyone's side ----------------------------------------------------------------------
-- GameDKP.active = { sid, mode, link, ends (GetTime), lm, minBid, step, high = { name, amount },
--   rolls = { [key] = { name, kind, value } }, mine = "ms"|"os"|"pass"|amount, refused, result }

GameDKP.active = nil

local function ActiveChanged() ns.Fire("DKP_ACTIVE") end

function GameDKP.MyBalance() return GameDKP.Balance(ns.PlayerName()) end -- (the pool that counts now)

function GameDKP.Bid(amount)
  local a = GameDKP.active
  if not a or a.mode ~= "bid" or a.result then return end
  amount = math.floor(tonumber(amount) or 0)
  a.mine, a.refused = amount, nil
  Send("BID", { s = a.sid, a = amount }, "WHISPER", a.lm, true)
  ActiveChanged()
end

function GameDKP.Roll(kind)
  local a = GameDKP.active
  if not a or a.mode ~= "roll" or a.result or a.mine then return end
  a.mine = kind
  Send("ROLL", { s = a.sid, k = kind }, "WHISPER", a.lm, true)
  pcall(RandomRoll, 1, DKP.ROLL_RANGE[kind])
  ActiveChanged()
end

function GameDKP.Pass()
  local a = GameDKP.active
  if not a or a.result then return end
  a.mine = "pass"
  Send("PASS", { s = a.sid }, "WHISPER", a.lm, true)
  ActiveChanged()
end

-- Passed by mistake: in again while the time runs
function GameDKP.Unpass()
  local a = GameDKP.active
  if not a or a.result or a.mine ~= "pass" then return end
  a.mine = nil
  Send("UNPASS", { s = a.sid }, "WHISPER", a.lm, true)
  ActiveChanged()
end

function GameDKP.CloseActive()
  GameDKP.active = nil
  ActiveChanged()
end

-- The window closed by hand: the item stays up, the raid bar brings it back
function GameDKP.HideActive(hidden)
  local a = GameDKP.active
  if not a then return end
  a.hidden = hidden and true or nil
  if not hidden then a.deferred = nil end
  ActiveChanged()
end

local GROUP = {}
GameDKP.GROUP = GROUP -- (Game/SoftRes.lua adds its messages)

function GROUP.AUC(d, sender)
  if type(d.s) ~= "string" or (d.m ~= "bid" and d.m ~= "roll") or type(d.i) ~= "string" then return end
  if not MayLead(sender) then return end
  -- a reroll among the tied: who may roll
  local only
  if type(d.o) == "table" then
    only = {}
    for _, name in ipairs(d.o) do if type(name) == "string" then only[#only + 1] = name end end
  end
  GameDKP.active = { sid = d.s, mode = d.m, link = d.i:sub(1, 300), ends = GetTime() + math.min(300, tonumber(d.e) or 30),
    lm = sender, minBid = tonumber(d.mb) or 0, step = tonumber(d.st) or 1, rolls = {},
    note = type(d.n) == "string" and d.n:sub(1, 60) or nil, only = only, pool = type(d.p) == "string" and d.p or "",
    sr = (d.sr == "sr" or d.sr == "hr") and d.sr or nil } -- (soft reserves: a roll among the reservers / a hard reserve)
  ActiveChanged()
end

local function Mine(d, sender)
  local a = GameDKP.active
  return a and d.s == a.sid and ns.Names.Same(sender, a.lm) and a or nil
end

function GROUP.AUX(d, sender)
  local a = Mine(d, sender)
  if not a then return end
  a.ends = GetTime() + math.min(300, tonumber(d.e) or 0)
  ActiveChanged()
end

function GROUP.HIGH(d, sender)
  local a = Mine(d, sender)
  if not a or type(d.n) ~= "string" then return end
  a.high = { name = d.n, amount = tonumber(d.a) or 0 }
  -- every bid in order (the window lists them), and the player's own one that counted
  a.bids = a.bids or {}
  table.insert(a.bids, 1, { name = d.n, amount = a.high.amount })
  if ns.Names.Same(d.n, ns.PlayerName()) then
    a.myBid, a.refused = a.high.amount, nil
  end
  ActiveChanged()
end

function GROUP.RL(d, sender)
  local a = Mine(d, sender)
  if not a or type(d.n) ~= "string" then return end
  a.rolls[ns.Names.Key(d.n)] = { name = d.n, kind = d.k, value = tonumber(d.v), by = d.b }
  ActiveChanged()
end

function GROUP.END(d, sender)
  -- the raid bar's "last": who got what
  local info = GameDKP.raidInfo
  if info and ns.Names.Same(info.lm, sender) and type(d.i) == "string" then
    local a = GameDKP.active
    info.last = { link = d.i:sub(1, 300), name = type(d.w) == "string" and d.w or nil, amount = tonumber(d.a) or 0,
      sr = a and a.sid == d.s and a.sr or nil }
    RaidChanged()
  end
  local a = Mine(d, sender)
  if not a then return end
  a.result = { winner = type(d.w) == "string" and d.w or nil, amount = tonumber(d.a) or 0 }
  ActiveChanged()
end

function GROUP.CAN(d, sender)
  local a = Mine(d, sender)
  if not a then return end
  -- q: the loot master only switched auction and roll; the next AUC follows at once
  a.result = { cancelled = true, quiet = d.q and true or nil }
  ActiveChanged()
end

-- The loot master took the handing out back: the item is open again, he decides anew
function GROUP.REOPEN(d, sender)
  local a = Mine(d, sender)
  if not a then return end
  a.result, a.reopened = nil, true
  a.ends = GetTime()
  ActiveChanged()
end

-- the raid, as the loot master says
function GROUP.RAID(d, sender)
  if not MayLead(sender) then return end
  local info = GameDKP.raidInfo
  if d.on then
    local same = info and ns.Names.Same(info.lm, sender)
    GameDKP.raidInfo = { label = type(d.l) == "string" and d.l:sub(1, 40) or nil, lm = sender, pool = type(d.p) == "string" and d.p or "",
      start = ns.Now() - math.max(0, tonumber(d.st) or 0), last = same and info.last or nil,
      loot = (d.lt == "sr" or d.lt == "lc") and d.lt or d.lc and "lc" or "dkp",
      opts = DKP.LootOpts(d.o) }
  elseif info and ns.Names.Same(info.lm, sender) then
    GameDKP.raidInfo = nil
  end
  RaidChanged()
end

-- someone (after a /reload) asks whether a raid runs
function GROUP.RAIDQ()
  if GameDKP.Raid() then BroadcastRaid() end
end

function GROUP.UNPASS(d, sender)
  local s = GameDKP.session
  if not s or s.sid ~= d.s or s.done then return end
  s.passed[ns.Names.Key(sender)] = nil
  SessionChanged()
end

function GROUP.REJ(d, sender)
  local a = Mine(d, sender)
  if not a then return end
  a.refused = type(d.r) == "string" and d.r or "low"
  if a.mine and type(a.mine) == "number" then a.mine = nil end
  ActiveChanged()
end

-- to the loot master
function GROUP.BID(d, sender) TakeBid(d.s, sender, math.floor(tonumber(d.a) or -1)) end
function GROUP.ROLL(d, sender) TakeRollIntent(d.s, sender, d.k) end
function GROUP.PASS(d, sender)
  local s = GameDKP.session
  if not s or s.sid ~= d.s or s.done then return end
  s.passed[ns.Names.Key(sender)] = sender
  SessionChanged()
end

-- receiving -------------------------------------------------------------------------------------------

local assembler = Proto.NewAssembler()
local limiter = Proto.NewLimiter(60, 10)

-- One whole message: GUILD ones are the sync, the rest belongs to a loot session
function Dispatch(kind, data, sender, channel, own)
  if channel == "GUILD" then
    if own then return end
    local handler = SYNC[kind]
    if handler then ns.SafeCall(handler, data, sender) end
  else
    local handler = GROUP[kind]
    if handler then ns.SafeCall(handler, data, sender) end
  end
end

-- (the demo's invented raiders: their messages as if they came from the group)
GameDKP.Dispatch = function(...) return Dispatch(...) end

-- A roll of the game read for the session (the demo's raiders roll this way)
function GameDKP.CountRoll(name, kind, value)
  local s = GameDKP.session
  if OpenFor(s, "roll") then CountRoll(s, name, kind, value, "roll") end
end

function GameDKP.OnAddonMessage(prefix, text, channel, sender)
  if ns.AnySecret(prefix, text, channel, sender) then return end
  if prefix ~= GameDKP.PREFIX or not Proto.IsPart(text) then return end
  sender = ns.Names.Normalize(sender)
  local m = ns.Roster.Find(sender)
  if m then sender = m.name end
  local payload = Proto.AddPart(assembler, sender, text, ns.Now())
  if not payload then return end
  if not Proto.Allow(limiter, sender, ns.Now()) then return end
  local envelope = Proto.Decode(payload)
  if not envelope then return end
  Dispatch(envelope.t, envelope.d, sender, channel, ns.Names.Same(sender, ns.PlayerName()))
end

-- events ----------------------------------------------------------------------------------------------

local frame = ns.CreateFrame("Frame")
local EVENTS = {
  PLAYER_LOGIN = function()
    local register = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or rawget(_G, "RegisterAddonMessagePrefix")
    if register then pcall(register, GameDKP.PREFIX) end
    C_Timer.After(15, function() SendSummary(true) end)
    C_Timer.NewTicker(SUMMARY_EVERY, function() SendSummary() end)
    RememberGroup()
    -- after a /reload in a group: does a raid run? (the loot master answers with RAID)
    C_Timer.After(6, function()
      if IsInGroup and IsInGroup() then Send("RAIDQ", {}, "GROUP") end
      if GameDKP.Raid() then BroadcastRaid(true) end
      NoteInstance()
    end)
  end,
  PLAYER_ENTERING_WORLD = function() C_Timer.After(2, NoteInstance) end,
  ZONE_CHANGED_NEW_AREA = function() NoteInstance() end,
  PLAYER_REGEN_ENABLED = function() ns.Fire("DKP_COMBAT", false) end,
  PLAYER_REGEN_DISABLED = function() ns.Fire("DKP_COMBAT", true) end,
  CHAT_MSG_ADDON = GameDKP.OnAddonMessage,
  ENCOUNTER_END = function(...) GameDKP.OnEncounterEnd(...) end,
  LOOT_OPENED = OnLootOpened,
  LOOT_CLOSED = OnLootClosed,
  CHAT_MSG_SYSTEM = OnSystemMessage,
  CHAT_MSG_RAID = OnGroupChat,
  CHAT_MSG_RAID_LEADER = OnGroupChat,
  CHAT_MSG_PARTY = OnGroupChat,
  CHAT_MSG_PARTY_LEADER = OnGroupChat,
  GROUP_ROSTER_UPDATE = function()
    RememberGroup()
    -- newcomers learn of the raid; out of the group, the raid of someone else's is over for this player
    if GameDKP.Raid() then
      C_Timer.After(3, function() BroadcastRaid() end)
    elseif GameDKP.raidInfo and not GameDKP.demo and not (IsInGroup and IsInGroup()) then
      GameDKP.raidInfo = nil
    end
    RaidChanged()
  end,
}
frame:SetScript("OnEvent", function(_, event, ...)
  local handler = EVENTS[event]
  if handler then ns.SafeCall(handler, ...) end
end)
for event in pairs(EVENTS) do pcall(frame.RegisterEvent, frame, event) end

-- /dkp: the DKP tab; /dkp <item link>: an auction of it, /dkp roll <item link>: a roll;
-- /dkp groups: the raid groups; /dkp demo [loot | boss]: demo mode (Game/DKPDemo.lua)
SLASH_UNBROKENGMDKP1 = "/dkp"
SlashCmdList.UNBROKENGMDKP = function(msg)
  msg = (msg or ""):match("^%s*(.-)%s*$")
  local word, rest = msg:lower():match("^(%a+)%s*(.*)$")
  if word == "demo" then
    ns.GameDKPDemo.Command(rest)
    return
  elseif word == "hud" or word == "bar" then
    ns.UI.DKPHud.Toggle()
    return
  elseif word == "sound" or word == "sounds" then
    ns.UI.DKPSounds.Toggle()
    return
  elseif word == "groups" or word == "gruppen" then
    ns.UI.RaidGroups.Toggle()
    return
  end
  local link = msg:match("(|c.-|h|r)") or msg:match("(|H.-|h.-|h)")
  if link then
    local mode = msg:lower():match("^roll") and "roll" or "bid"
    local ok, why = GameDKP.StartSession(link, mode, nil)
    if not ok then ns.Print(ns.L["DKP_ERR_" .. (why or "rights"):upper()]) end
    return
  end
  if ns.UI.IsShown() then ns.UI.SelectTab("dkp") else ns.Print(ns.L.DKP_OPEN_HINT) end
end

-- For other addons -----------------------------------------------------------------------------------
-- auxLoot (the same author) leaves master loot to UnbrokenGM while a raid runs here: the player's own
-- (GameDKP.Raid) or the group loot master's (raidInfo). Optional on both sides: auxLoot checks for
-- UnbrokenGMAPI and goes on as before without it.
--   UnbrokenGMAPI.RaidRunning()   true while a DKP raid of UnbrokenGM runs in the group
--   UnbrokenGMAPI.HandlesLoot()   true when this client's loot master window takes the loot: the player's
--                                 own raid runs in a group and the player may edit it
--   UnbrokenGMAPI.LootMode()      "dkp" | "sr" | "lc": how that raid's loot goes
--   UnbrokenGMAPI.Listen(fn)      fn() after the raid starts or ends
local listeners = {}
-- A raid left running from an earlier session does not count while the player is solo.
local function OwnRaidInGroup()
  if GameDKP.demo then return GameDKP.Raid() ~= nil end
  return GameDKP.Raid() ~= nil and IsInGroup ~= nil and IsInGroup() == true
end
-- (added to the API table of Core/API.lua - never a new table: that one carries the member columns,
-- name formatters and more, and the plugins of Plugins/ found it empty when it was replaced here)
local API = _G.UnbrokenGMAPI
if type(API) ~= "table" then
  API = {}
  _G.UnbrokenGMAPI = API
end
API.RaidRunning = function() return OwnRaidInGroup() or GameDKP.raidInfo ~= nil end
-- the same test OnLootOpened makes before it lists the loot
API.HandlesLoot = function() return OwnRaidInGroup() and GameDKP.CanEdit() end
API.LootMode = function() return GameDKP.LootMode() end
API.Listen = function(fn) if type(fn) == "function" then listeners[#listeners + 1] = fn end end
ns.On("DKP_RAID", function()
  for _, fn in ipairs(listeners) do pcall(fn) end
end)
