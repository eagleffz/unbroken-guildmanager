-- DKP, pure: the ledger, the standings worked out from it, the guild's DKP settings, and how an auction
-- or a roll is decided. The game side (sync, raid, loot, rolls) is Game/DKP.lua, the tab UI/TabDKP.lua.
--
-- The ledger is a set of entries, never changed once written; the standings are what replaying them
-- gives. That makes the sync between UnbrokenGM users simple: whoever lacks an entry gets it, in any order,
-- and every client ends on the same standings.
--   guild.dkp = {
--     entries = { [id] = Entry },
--     config  = { ts, by, boss, ontime, finish, decay, minBid, step, bidTime, rollTime, rollPrice, quality, negative },
--     raid    = { by, start, name } while the player leads a raid with DKP (local, not synced)
--   }
--   Entry = { id = "<authorKey>#<seq>", ts, by = author's name, k = kind, n = { names }, a = amount,
--             r = reason, i = item link (loot), p = percent (decay), u = id (undo) }
--   kinds: "award" (a to each of n), "loot" (n[1] pays a), "adjust" (a, + or -, to each of n),
--          "decay" (every balance loses p percent), "undo" (the entry u counts no more)
local _, ns = ...

local DKP = {}
ns.DKP = DKP

-- (raid: a raid that ran, written at its end: st = start, ts = end, a = boss kills, r = its name, n = who
-- was in it; it changes no balance)
-- (reset: every balance of its pool back to 0, g = "*" every pool; undone like any entry)
DKP.KINDS = { award = true, loot = true, adjust = true, decay = true, undo = true, raid = true, reset = true }
DKP.MAX_NAMES = 80        -- names in one entry (a raid of 40 and then some)
DKP.MAX_AMOUNT = 100000
DKP.MAX_TEXT = 120        -- reason and item link
DKP.SNIPE = 5             -- a bid in the last seconds of an auction gives it this many seconds again

DKP.DEFAULTS = {
  boss = 10,       -- per boss kill to everyone in the raid
  ontime = 5,      -- bonus "on time"
  finish = 5,      -- bonus "raid finished"
  decay = 10,      -- percent the decay button takes
  minBid = 10,     -- the lowest bid of an auction
  step = 5,        -- a bid beats the highest by at least this much
  bidTime = 30,    -- seconds an auction runs
  rollTime = 20,   -- seconds a roll runs
  rollPrice = 0,   -- DKP a rolled item costs
  quality = 4,     -- items from this quality on go to the loot master window (4 = epic)
  negative = false, -- bids beyond the bidder's balance
  plusOne = true,   -- main spec rolls: who got no item in this raid yet comes first (the "+1" rule)
  system = "dkp",   -- the loot system: "dkp" (auctions and rolls), "sr" (soft reserves, Game/SoftRes.lua), "lc" (loot
                    -- council, Game/LootCouncil.lua) or "both" (DKP or loot council, picked at each raid start)
  lcTime = 60,      -- loot council (system "lc", Game/LootCouncil.lua): seconds to answer
  lcVotes = "open", -- the council sees who voted for whom ("open") or only how many ("anon")
  lcPoints = true,  -- loot council with DKP for bosses and bonuses (false: no DKP at all, only the loot council)
  srMax = 1,        -- soft reserves per player
  hrMax = 0,        -- hard reserves a player may set himself (0: only the host gives them)
  srQuality = 4,    -- the reserve window suggests items from this quality on (4 = epic)
  cta = true,       -- call to arms (Game/CallToArms.lua): members call the guild to a dungeon group now
  ctaWho = "all",   -- who may call: "all" members or "officers" only
  ctaPause = 5,     -- minutes between two calls of one player (0: no pause)
  ctaChat = true,   -- a call is also told in the guild chat (each player can leave it out for their calls)
  rcFlask = "either", -- the raid check (Core/RaidCheck.lua): "flask" only, or a flask "either" both elixirs
  blacklist = true, -- the guild's blacklist (Game/Blacklist.lua): tab, warnings, tooltip line, menu entry
  tabRanks = true,  -- the Ranks tab for everyone (officers switch it off in the management tab)
  tabInfo = true,   -- the Info & Log tab for everyone
  decayDay = 0,     -- automatic decay (Game/DKPDecay.lua): weekday 1 = Monday .. 7 = Sunday, 0 = off
  decayHour = 20,   -- its hour (local time of the officer who runs it)
  decaySet = 0,     -- when day or hour was set: no decay is made up for before that
  -- who sees these tabs (UI.TabShown): "all", "officers" (who may edit DKP) or "off"; showInfo and showRanks
  -- take over tabInfo and tabRanks (still saved for older versions)
  showOverview = "officers",
  showFame = "all",
  showAttunes = "all",
  showRep = "all",
  showDkp = "all",
  showLc = "all",
  showReserves = "all",
  showInfo = "all",
  showRanks = "all",
  -- the officers' dashboard (Game/OfficerFeed.lua): days a member counts as new, days on the probation
  -- rank before the promotion is to be checked, days offline of every character for inactive; the
  -- probation rank: 0 the lowest, else its place from the top (1 = guild master)
  ofdNew = 14,
  ofdProb = 14,
  ofdInactive = 30,
  ofdProbRank = 0,
}
-- the choices of the text settings
local SHOW = { all = true, officers = true, off = true }
local CHOICES = {
  system = { dkp = true, sr = true, lc = true, both = true }, lcVotes = { open = true, anon = true }, ctaWho = { all = true, officers = true }, rcFlask = { flask = true, either = true },
  showOverview = SHOW, showFame = SHOW, showAttunes = SHOW, showRep = SHOW, showInfo = SHOW, showRanks = SHOW, showDkp = SHOW,
  showLc = SHOW, showReserves = SHOW,
}
-- the bounds of each number in the settings (DKP.LIMITS: the rules window shows them)
local LIMITS = {
  boss = { 0, 1000 }, ontime = { 0, 1000 }, finish = { 0, 1000 }, decay = { 0, 100 }, minBid = { 0, 10000 },
  step = { 1, 1000 }, bidTime = { 5, 300 }, rollTime = { 5, 300 }, rollPrice = { 0, 10000 }, quality = { 0, 5 },
  srMax = { 1, 10 }, lcTime = { 20, 300 }, hrMax = { 0, 5 }, srQuality = { 2, 5 }, ctaPause = { 0, 60 }, decayDay = { 0, 7 }, decayHour = { 0, 23 }, decaySet = { 0, 2147483647 },
  ofdNew = { 1, 90 }, ofdProb = { 1, 365 }, ofdInactive = { 3, 365 }, ofdProbRank = { 0, 10 },
}
DKP.LIMITS = LIMITS

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function Text(s) return type(s) == "string" and s:sub(1, DKP.MAX_TEXT) or nil end

-- The loot settings a raid can have of its own (the loot system "both": set per line-up in the raid planner)
DKP.LOOT_OPTS = { "srMax", "hrMax", "srQuality", "lcTime", "lcVotes" }
-- A raid's own loot settings, clean: only those set and valid ({} without any)
function DKP.LootOpts(raw)
  local out = {}
  if type(raw) ~= "table" then return out end
  for _, key in ipairs(DKP.LOOT_OPTS) do
    local value = raw[key]
    if CHOICES[key] then
      if CHOICES[key][value] then out[key] = value end
    elseif IsInt(value) and value >= LIMITS[key][1] and value <= LIMITS[key][2] then
      out[key] = value
    end
  end
  return out
end

-- The guild's settings: what is stored, each value within its bounds, else the default
function DKP.Config(stored)
  local config = {}
  stored = type(stored) == "table" and stored or {}
  for key, default in pairs(DKP.DEFAULTS) do
    local value = stored[key]
    if type(default) == "boolean" then
      -- (not stored: the default, so a switch that starts on stays on for settings saved before it)
      if value == nil then config[key] = default else config[key] = value == true end
    elseif type(default) == "string" then
      config[key] = (CHOICES[key] and CHOICES[key][value]) and value or default
    elseif IsInt(value) and value >= LIMITS[key][1] and value <= LIMITS[key][2] then
      config[key] = value
    else
      config[key] = default
    end
  end
  -- settings saved before showInfo and showRanks: the old switches
  if stored.showInfo == nil and stored.tabInfo == false then config.showInfo = "off" end
  if stored.showRanks == nil and stored.tabRanks == false then config.showRanks = "off" end
  -- older versions only know the switches: off there unless shown to everyone here
  config.tabInfo = config.showInfo == "all"
  config.tabRanks = config.showRanks == "all"
  config.ts = IsInt(stored.ts) and stored.ts or 0
  config.by = type(stored.by) == "string" and stored.by or nil
  return config
end

-- Settings from another client: taken when newer. Returns true when taken.
function DKP.MergeConfig(dkp, incoming)
  if type(incoming) ~= "table" or not IsInt(incoming.ts) then return false end
  local have = DKP.Config(dkp.config)
  if incoming.ts <= have.ts then return false end
  dkp.config = DKP.Config(incoming)
  return true
end

-- The author key and sequence number of an id, nil for anything else
function DKP.SplitId(id)
  if type(id) ~= "string" then return nil end
  local author, seq = id:match("^(.+)#(%d+)$")
  seq = tonumber(seq)
  if not author or not seq or seq < 1 then return nil end
  return author, seq
end

-- A clean copy of an entry (from the channel or the store), nil when it can't be used. now: the time on
-- this client (an entry from more than a day ahead is garbage)
function DKP.Validate(raw, now)
  if type(raw) ~= "table" or not DKP.KINDS[raw.k] then return nil end
  local author = DKP.SplitId(raw.id)
  if not author or not IsInt(raw.ts) or raw.ts <= 0 or (now and raw.ts > now + 86400) then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or ns.Names.Key(raw.by) ~= author then return nil end
  local e = { id = raw.id, ts = raw.ts, by = raw.by, k = raw.k, r = Text(raw.r) }
  -- the pool: a raid group's id, none for the general one
  if type(raw.g) == "string" and raw.g ~= "" and #raw.g <= 60 then e.g = raw.g end
  if raw.k == "decay" then
    if not IsInt(raw.p) or raw.p < 1 or raw.p > 100 then return nil end
    e.p = raw.p
    -- the automatic decay's day ("2026-12-07"): one per day counts, whoever of the officers wrote it
    if type(raw.ak) == "string" and raw.ak:match("^%d%d%d%d%-%d%d%-%d%d$") then e.ak = raw.ak end
  elseif raw.k == "undo" then
    if not DKP.SplitId(raw.u) then return nil end
    e.u = raw.u
  elseif raw.k == "reset" then
    -- nothing more: its pool (g) says what it resets
  elseif raw.k == "raid" then
    if not IsInt(raw.st) or raw.st <= 0 or raw.st > raw.ts then return nil end
    e.st = raw.st
    e.a = IsInt(raw.a) and raw.a >= 0 and raw.a <= 1000 and raw.a or 0
    e.n = {}
    for _, name in ipairs(type(raw.n) == "table" and raw.n or {}) do
      if type(name) == "string" and name ~= "" and #name <= 60 and #e.n < DKP.MAX_NAMES then e.n[#e.n + 1] = name end
    end
  else
    if not IsInt(raw.a) or math.abs(raw.a) > DKP.MAX_AMOUNT then return nil end
    if raw.k ~= "adjust" and raw.a < 0 then return nil end
    if type(raw.n) ~= "table" or #raw.n < 1 or #raw.n > DKP.MAX_NAMES then return nil end
    e.n = {}
    for i, name in ipairs(raw.n) do
      if type(name) ~= "string" or name == "" or #name > 60 then return nil end
      e.n[i] = name
    end
    if raw.k == "loot" and #e.n ~= 1 then return nil end
    e.a = raw.a
    if raw.k == "loot" then
      e.i = Text(raw.i)
      -- how it was handed out when not won: "de" (disenchanter), "self" (the loot master kept it); those
      -- do not count as an item won for the "+1" rule; "rnd" (to a random raider, nobody wanted it)
      if raw.h == "de" or raw.h == "self" or raw.h == "rnd" then e.h = raw.h end
    end
  end
  return e
end

-- Stores an entry (validated). Returns true when it was new.
function DKP.Add(dkp, entry)
  dkp.entries = type(dkp.entries) == "table" and dkp.entries or {}
  if dkp.entries[entry.id] then return false end
  dkp.entries[entry.id] = entry
  return true
end

-- The next free sequence number of an author
function DKP.NextSeq(dkp, authorKey)
  local top = 0
  for id in pairs(type(dkp.entries) == "table" and dkp.entries or {}) do
    local author, seq = DKP.SplitId(id)
    if author == authorKey and seq > top then top = seq end
  end
  return top + 1
end

-- The order entries count in: by time, then by author, then by the author's number (#9 before #10)
function DKP.Before(a, b)
  if a.ts ~= b.ts then return a.ts < b.ts end
  local authorA, seqA = DKP.SplitId(a.id)
  local authorB, seqB = DKP.SplitId(b.id)
  if authorA ~= authorB then return (authorA or "") < (authorB or "") end
  return (seqA or 0) < (seqB or 0)
end

function DKP.Sorted(dkp)
  local list = {}
  for _, entry in pairs(type(dkp.entries) == "table" and dkp.entries or {}) do list[#list + 1] = entry end
  table.sort(list, DKP.Before)
  return list
end

-- The ids that an undo takes back (an undo of an undo brings the entry back)
function DKP.Undone(list)
  local undone = {}
  for i = #list, 1, -1 do
    local entry = list[i]
    if entry.k == "undo" and not undone[entry.id] then undone[entry.u] = true end
  end
  return undone
end

local function Round(x)
  if x >= 0 then return math.floor(x + 0.5) end
  return -math.floor(-x + 0.5)
end

-- The standings: { [nameKey] = { name, dkp, earned, spent, last = ts } } after replaying the ledger
-- The pool (account) of an entry: "" for the guild's general one, else a raid group's id
function DKP.Pool(entry) return entry.g or "" end

-- The standings of every pool: { [pool] = { [nameKey] = { name, dkp, earned, spent, last } } } after
-- replaying the ledger; a decay only touches its own pool
function DKP.Pools(dkp)
  local list = DKP.Sorted(dkp)
  local undone = DKP.Undone(list)
  local books = {}
  local autoDone = {} -- automatic decays counted: the first of a day counts, a second (two officers) not
  for _, entry in ipairs(list) do
    if not undone[entry.id] and entry.k == "decay" and entry.ak and autoDone[entry.ak] then
      -- (the same day's automatic decay again: nothing)
    elseif not undone[entry.id] and entry.k == "decay" and entry.g == "*" then
      -- a decay of every pool (the automatic one)
      if entry.ak then autoDone[entry.ak] = true end
      for _, book in pairs(books) do
        for _, rec in pairs(book) do rec.dkp = Round(rec.dkp * (100 - entry.p) / 100) end
      end
    elseif not undone[entry.id] and entry.k == "reset" then
      -- a reset: the balances of its pool (or of every pool) start again from 0
      for pool, book in pairs(books) do
        if entry.g == "*" or DKP.Pool(entry) == pool then
          for _, rec in pairs(book) do rec.dkp, rec.earned, rec.spent = 0, 0, 0 end
        end
      end
    elseif not undone[entry.id] and entry.k ~= "undo" and entry.k ~= "raid" then
      local pool = DKP.Pool(entry)
      local book = books[pool] or {}
      books[pool] = book
      local function Of(name)
        local key = ns.Names.Key(name)
        local rec = book[key]
        if not rec then
          rec = { name = name, dkp = 0, earned = 0, spent = 0, last = 0 }
          book[key] = rec
        end
        return rec
      end
      if entry.k == "decay" then
        if entry.ak then autoDone[entry.ak] = true end
        for _, rec in pairs(book) do rec.dkp = Round(rec.dkp * (100 - entry.p) / 100) end
      elseif entry.k == "loot" then
        local rec = Of(entry.n[1])
        rec.dkp, rec.spent, rec.last = rec.dkp - entry.a, rec.spent + entry.a, entry.ts
      else
        for _, name in ipairs(entry.n) do
          local rec = Of(name)
          rec.dkp, rec.last = rec.dkp + entry.a, entry.ts
          if entry.a > 0 then rec.earned = rec.earned + entry.a end
        end
      end
    end
  end
  return books, undone
end

-- The standings of one pool (default the general one), and the undone ids
function DKP.Standings(dkp, pool)
  local books, undone = DKP.Pools(dkp)
  return books[pool or ""] or {}, undone
end


-- What this client has, for the summary: { [authorKey] = n } with n the highest sequence number up to
-- which it has every entry of that author (gaps from lost messages stay visible that way)
function DKP.Digest(dkp)
  local seqs = {}
  for id in pairs(type(dkp.entries) == "table" and dkp.entries or {}) do
    local author, seq = DKP.SplitId(id)
    if author then
      seqs[author] = seqs[author] or {}
      seqs[author][seq] = true
    end
  end
  local digest = {}
  for author, have in pairs(seqs) do
    local n = 0
    while have[n + 1] do n = n + 1 end
    digest[author] = n
  end
  return digest
end

-- The entries another client lacks by its digest, oldest first, at most max
function DKP.Missing(dkp, theirs, max)
  theirs = type(theirs) == "table" and theirs or {}
  local list = {}
  for id, entry in pairs(type(dkp.entries) == "table" and dkp.entries or {}) do
    local author, seq = DKP.SplitId(id)
    local upTo = tonumber(theirs[author]) or 0
    if author and seq > upTo then list[#list + 1] = entry end
  end
  table.sort(list, DKP.Before)
  if max and #list > max then
    for i = #list, max + 1, -1 do list[i] = nil end
  end
  return list
end

-- Whether another client's digest names entries this one lacks
function DKP.Behind(dkp, theirs)
  local mine = DKP.Digest(dkp)
  for author, n in pairs(type(theirs) == "table" and theirs or {}) do
    if type(author) == "string" and tonumber(n) and tonumber(n) > (mine[author] or 0) then return true end
  end
  return false
end

-- Auctions --------------------------------------------------------------------------------------------
-- auction = { bids = { { name, amount, at } }, minBid, step }; bids in the order they came

-- The highest bid (the earlier one of two equal ones), nil without bids
function DKP.Highest(auction)
  local best
  for _, bid in ipairs(auction.bids or {}) do
    if not best or bid.amount > best.amount then best = bid end
  end
  return best
end

-- The least the next bid must be
function DKP.NextBid(auction)
  local best = DKP.Highest(auction)
  if not best then return auction.minBid or 0 end
  return best.amount + (auction.step or 1)
end

-- Whether a bid counts: nil when it does, else why not ("low", "funds"). Everyone may bid more whenever
-- they want, also over their own highest bid.
function DKP.CheckBid(auction, name, amount, balance, negative)
  if not IsInt(amount) or amount < DKP.NextBid(auction) then return "low" end
  if not negative and amount > (balance or 0) then return "funds" end
  return nil
end

-- Rolls -----------------------------------------------------------------------------------------------
-- roll = { rolls = { [nameKey] = { name, kind = "ms"|"os", value, by = "roll"|"lm" } } }

DKP.ROLL_RANGE = { ms = 100, os = 99 }
local ROLL_RANK = { ms = 2, os = 1 }

-- The rolls best first: main spec before off spec, then the higher number, then the name
-- won: { [nameKey] = items won in this raid } for the "+1" rule, nil without it. With it, main spec
-- rolls go by fewer items first (none, then one, ...), then by the number; off spec stays as it is.
local function Won(won, entry)
  if not won or entry.kind ~= "ms" then return 0 end
  return won[ns.Names.Key(entry.name)] or 0
end
DKP.Won = Won

function DKP.RollOrder(roll, won)
  local list = {}
  for _, entry in pairs(roll.rolls or {}) do
    if entry.value then list[#list + 1] = entry end
  end
  table.sort(list, function(a, b)
    if ROLL_RANK[a.kind] ~= ROLL_RANK[b.kind] then return ROLL_RANK[a.kind] > ROLL_RANK[b.kind] end
    local x, y = Won(won, a), Won(won, b)
    if x ~= y then return x < y end
    if a.value ~= b.value then return a.value > b.value end
    return a.name < b.name
  end)
  return list
end

-- The outcome of a roll: { winner = name } or { tie = { names }, value }, or {} without rolls.
-- A tie: the best rolls of the same kind, number and (with the "+1" rule) items won (the idea from
-- auxLoot's RollTracker.Result).
function DKP.RollResult(roll, won)
  local list = DKP.RollOrder(roll, won)
  local top = list[1]
  if not top then return {} end
  local tied = { top.name }
  for i = 2, #list do
    if list[i].kind == top.kind and list[i].value == top.value and Won(won, list[i]) == Won(won, top) then
      tied[#tied + 1] = list[i].name
    end
  end
  if #tied > 1 then return { tie = tied, value = top.value, kind = top.kind } end
  return { winner = top.name, value = top.value, kind = top.kind }
end

-- The kind of a /roll by its range: 1-100 main spec, 1-99 off spec, anything else nil
function DKP.RollKind(low, high)
  if low ~= 1 then return nil end
  if high == DKP.ROLL_RANGE.ms then return "ms" end
  if high == DKP.ROLL_RANGE.os then return "os" end
  return nil
end

-- A Lua pattern for the game's roll line (RANDOM_ROLL_RESULT, "%s rolls %d (%d-%d)"): name, value, low, high
function DKP.RollPattern(format)
  if type(format) ~= "string" or format == "" then return nil end
  -- the magic characters escaped ("(" becomes "%("), then the placeholders: "%s" and "%d", and the
  -- positional "%1$s" of other languages (its "$" is "%$" by then)
  local pattern = format:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
  -- (tokens first: a "(%d+)" put in must not be matched by the next replacement)
  pattern = pattern:gsub("%%%d%%%$s", "\1"):gsub("%%%d%%%$d", "\2")
  pattern = pattern:gsub("%%s", "\1"):gsub("%%d", "\2")
  pattern = pattern:gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
  return "^" .. pattern .. "$"
end
