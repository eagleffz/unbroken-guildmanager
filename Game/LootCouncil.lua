-- Loot council: the third loot system the officers can pick in the Management tab (config.system == "lc",
-- Core/DKP.lua) besides DKP and soft reserves.
--   The loot master puts items up for the council (from the loot master window, UI/DKPWindows.lua; several
--   at once). Everyone in the group answers per item: BiS, upgrade, small upgrade, off spec or pass, with a
--   note; the item they wear in its slot goes along. Without the addon: whisper the loot master
--   "!lc <number> bis|up|small|os|pass [note]". The council (the officers and the names the officers add)
--   sees the answers with the raid attendance and the loot of the last weeks (from the DKP ledger) and votes;
--   the loot master gives the item. It is booked in the ledger as loot (0 DKP) with the answer as reason:
--   that is the loot history.
--   Before the raid the council keeps a loot priority list (item -> a short text, "Warrior > Rogue").
-- Guild data, kept with the DKP data and shared with the whole guild like it (summary digest, then records;
-- after the loot council's wipe, three officers, Game/DKP.lua, nothing from before it is taken):
--   data.lcouncil = { council = Council, prio = { [itemID] = Prio } }
--   Council = { ts, by, names = { "Name", ... }, resp = { text1, .. text4 } ("" = the default) }  officers
--   Prio = { id, ts, by, t, deleted }                                                        the council
--   GUILD: DSUM lcc = ts (council), lcp = { t, n } (prio); DLCC { c = Council }; DLCP { p = { Prio, ... } }
-- On the group channel of the DKP messages (Game/DKP.lua Send / GROUP), during the raid:
--   LCO { i, l, e, n, pl }       an item up (again: more time): sid, link, seconds left, its number, line-up
--   LCR { i, r, t, e = { ids } } an answer (1..4, 5 = pass), its note, the items worn in the slot
--   LCF { i, n, r, t }           an answer the loot master got by whisper
--   LCV { i, c }                 a council member's vote for c ("" takes it back)
--   LCE { i, w }                 the item is given to w (no w: to nobody)
--   LCQ {} / LCS { item }        after a reload: what is up? / the loot master's answer, one per item
local _, ns = ...

local LC = {}
ns.GameLC = LC

LC.RESPONSES = 4  -- BiS, upgrade, small upgrade, off spec
LC.PASS = 5
LC.WEEKS = 4      -- the attendance and the loot of these last weeks
local NOTE = 60
local BATCH = 8
local KEEP = 6 * 3600 -- the loot master's items survive a reload this long

local function L() return ns.L end
local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function Text(s, max)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
  if s == "" then return nil end
  return s:sub(1, max or 40)
end
-- (after the loot council's wipe: always newer than it, see Cut)
local function Stamp(old)
  local cut = ns.GameDKP.LCWipe(ns.GameDKP.RealData()) or 0
  return math.max(ns.Now(), (type(old) == "table" and tonumber(old.ts) or 0) + 1, cut + 1)
end
-- Whether a record is from before the loot council's last wipe (Game/DKP.lua "full wipe"): not taken
local function Cut(ts, data)
  local cut = ns.GameDKP.LCWipe(data or ns.GameDKP.RealData())
  return cut ~= nil and (tonumber(ts) or 0) <= cut
end
local function Changed() ns.Fire("LC") end

-- The loot council decides the loot now: the loot system "lc", or "both" (picked per raid) in a raid the
-- loot master started with the loot council (Game/DKP.lua LootMode)
function LC.Enabled() return ns.GameDKP.LootMode() == "lc" end

-- The loot council is one of the guild's loot systems (its tab, its council and priorities): "lc" or "both"
function LC.Available()
  local system = ns.GameDKP.Config().system
  return system == "lc" or system == "both"
end


-- the guild's data ------------------------------------------------------------------------------------

local function Store(data)
  if not data then return nil end
  if type(data.lcouncil) ~= "table" then data.lcouncil = {} end
  local c = data.lcouncil
  if type(c.prio) ~= "table" then c.prio = {} end
  return c
end
local function Real() return Store(ns.GameDKP.RealData()) end
local function Shown() return Store(ns.GameDKP.Data()) end

function LC.ValidateCouncil(raw)
  if type(raw) ~= "table" then return nil end
  local by = Text(raw.by, 60)
  if not by or not IsInt(raw.ts) or raw.ts > ns.Now() + 86400 then return nil end
  local c = { ts = raw.ts, by = by, names = {}, resp = {} }
  local seen = {}
  for _, n in ipairs(type(raw.names) == "table" and raw.names or {}) do
    local name = Text(n, 60)
    if name and not seen[ns.Names.Key(name)] and #c.names < 40 then
      seen[ns.Names.Key(name)] = true
      c.names[#c.names + 1] = name
    end
  end
  local resp = type(raw.resp) == "table" and raw.resp or {}
  for i = 1, LC.RESPONSES do c.resp[i] = Text(resp[i], 24) or "" end
  return c
end

function LC.ValidatePrio(raw)
  if type(raw) ~= "table" then return nil end
  local by = Text(raw.by, 60)
  if not IsInt(raw.id) or raw.id <= 0 or not by or not IsInt(raw.ts) or raw.ts > ns.Now() + 86400 then return nil end
  if raw.deleted then return { id = raw.id, ts = raw.ts, by = by, deleted = true } end
  local t = Text(raw.t, 80)
  if not t then return nil end
  return { id = raw.id, ts = raw.ts, by = by, t = t }
end

function LC.Council()
  local c = Shown()
  return c and type(c.council) == "table" and c.council or nil
end

-- the names the officers added (the officers are always in the council)
function LC.CouncilNames()
  local c = LC.Council()
  return c and c.names or {}
end

local function InNames(name)
  for _, n in ipairs(LC.CouncilNames()) do
    if ns.Names.Same(n, name) then return true end
  end
  return false
end

function LC.IsCouncil(name)
  if ns.Names.Same(name, ns.PlayerName()) then return LC.CanVote() end
  return ns.Roster.IsOfficer(name) == true or InNames(name)
end

-- whether the player is in the council
function LC.CanVote()
  return ns.GameDKP.CanEdit() or InNames(ns.PlayerName())
end

-- an answer's text (1..4: the council's own words, else the default; 5: pass)
function LC.ResponseText(r)
  if r == LC.PASS then return L().LC_PASS end
  local c = LC.Council()
  local own = c and c.resp[r]
  if own and own ~= "" then return own end
  return L()["LC_RESP_" .. tostring(r)] or "?"
end

LC.COLORS = { "ff4ce64c", "ff3fa9ff", "ffd8c84a", "ffbb88ff", "ff888888" }
function LC.Colored(r)
  return "|c" .. (LC.COLORS[r] or "ffffffff") .. LC.ResponseText(r) .. "|r"
end

function LC.Prio(id)
  local c = Shown()
  local p = c and IsInt(id) and c.prio[id]
  if type(p) ~= "table" or p.deleted then return nil end
  return p
end

-- the priority list: { Prio, ... } by item name
function LC.PrioList()
  local out = {}
  for _, p in pairs((Shown() or {}).prio or {}) do
    if type(p) == "table" and not p.deleted then
      local link = ns.GameSR.Link(p.id)
      out[#out + 1] = { id = p.id, t = p.t, by = p.by, ts = p.ts, link = link, sort = (link:match("%[(.-)%]") or ""):lower() }
    end
  end
  table.sort(out, function(a, b) return a.sort < b.sort end)
  return out
end

-- sending the guild's data ----------------------------------------------------------------------------

local function SendCouncil(c) ns.GameDKP.Send("DLCC", { c = c }, "GUILD") end
local function SendPrio(list) ns.GameDKP.Send("DLCP", { p = list }, "GUILD") end

-- officers: the council's names and the answers' texts
function LC.SaveCouncil(names, resp)
  local c = Real()
  if not c or not ns.GameDKP.CanEdit() or ns.GameDKP.demo then return nil, "rights" end
  local council = LC.ValidateCouncil({ ts = Stamp(c.council), by = ns.PlayerName(), names = names, resp = resp })
  if not council then return nil, "invalid" end
  c.council = council
  ns.GameDKP.Changed()
  Changed()
  SendCouncil(council)
  return council
end

function LC.AddCouncil(name)
  name = ns.Names.Normalize((tostring(name or ""):gsub("[|%c]", "")))
  if name == "" then return nil, "name" end
  local m = ns.Roster.Find(name)
  if m then name = m.name end
  local names = {}
  for _, n in ipairs(LC.CouncilNames()) do
    if ns.Names.Same(n, name) then return nil, "twice" end
    names[#names + 1] = n
  end
  names[#names + 1] = name
  local c = LC.Council()
  return LC.SaveCouncil(names, c and c.resp or {})
end

function LC.RemoveCouncil(name)
  local names = {}
  for _, n in ipairs(LC.CouncilNames()) do
    if not ns.Names.Same(n, name) then names[#names + 1] = n end
  end
  local c = LC.Council()
  return LC.SaveCouncil(names, c and c.resp or {})
end

function LC.SaveResponses(resp)
  return LC.SaveCouncil(LC.CouncilNames(), resp)
end

-- the council: an item's priority (text nil or "": taken off the list)
function LC.SetPrio(link, text)
  local c = Real()
  if not c or not LC.CanVote() or ns.GameDKP.demo then return nil, "rights" end
  local id = ns.GameSR.ItemID(link)
  if not id then return nil, "item" end
  text = Text(text, 80)
  local raw = { id = id, ts = Stamp(c.prio[id]), by = ns.PlayerName(), t = text, deleted = not text or nil }
  local p = LC.ValidatePrio(raw)
  if not p then return nil, "item" end
  c.prio[id] = p
  ns.GameDKP.Changed()
  Changed()
  SendPrio({ p })
  return p
end

-- sync ------------------------------------------------------------------------------------------------

local function Digest(t)
  local ts, n = 0, 0
  for _, rec in pairs(t or {}) do
    if type(rec) == "table" and IsInt(rec.ts) then
      n = n + 1
      if rec.ts > ts then ts = rec.ts end
    end
  end
  return ts, n
end

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local c = Store(data)
  summary.lcc = type(c.council) == "table" and c.council.ts or 0
  local t, n = Digest(c.prio)
  summary.lcp = { t = t, n = n }
end)

local lastOffer = { council = -math.huge, prio = -math.huge }

table.insert(ns.GameDKP.summaryReaders, function(d)
  local c = Real()
  if not c then return end
  -- the council: one record, the newer wins
  local mine = type(c.council) == "table" and c.council.ts or 0
  local theirs = tonumber(d.lcc) or 0
  if theirs > mine then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
  elseif mine > theirs and GetTime() - lastOffer.council > 20 then
    lastOffer.council = GetTime()
    C_Timer.After(1 + math.random() * 4, function()
      local now = Real()
      if now and now.council then SendCouncil(now.council) end
    end)
  end
  -- the priorities: ask when theirs is newer, offer what is newer here
  local mt, mn = Digest(c.prio)
  local p = type(d.lcp) == "table" and d.lcp or {}
  local tt, tn = tonumber(p.t) or 0, tonumber(p.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastOffer.prio < 20 then return end
  lastOffer.prio = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = Real()
    if not now then return end
    local batch = {}
    for _, rec in pairs(now.prio) do
      if type(rec) == "table" and IsInt(rec.ts) and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = rec
        if #batch == BATCH then
          SendPrio(batch)
          batch = {}
        end
      end
    end
    if #batch > 0 then SendPrio(batch) end
  end)
end)

ns.GameDKP.SYNC.DLCC = function(d)
  local c = Real()
  local council = c and LC.ValidateCouncil(d.c)
  if not council or not ns.Roster.IsOfficer(council.by) or Cut(council.ts) then return end
  if type(c.council) == "table" and IsInt(c.council.ts) and c.council.ts >= council.ts then return end
  c.council = council
  ns.GameDKP.Changed()
  Changed()
end

ns.GameDKP.SYNC.DLCP = function(d)
  local c = Real()
  if not c or type(d.p) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.p) do
    if i > 40 then break end
    local p = LC.ValidatePrio(raw)
    local have = p and c.prio[p.id]
    if p and (ns.Roster.IsOfficer(p.by) or InNames(p.by)) and not Cut(p.ts)
      and not (p.deleted and ns.Now() - p.ts > 30 * 86400) -- (taken down long ago: cleaned up, Game/LootWish.lua)
      and not (type(have) == "table" and IsInt(have.ts) and have.ts >= p.ts) then
      c.prio[p.id] = p
      taken = true
    end
  end
  if taken then
    ns.GameDKP.Changed()
    Changed()
  end
end

-- what the council looks at -----------------------------------------------------------------------------

-- The raids and the loot of the last weeks, from the ledger: { raids = n, attended = { [key] = n },
-- loot = { [key] = n } } (loot: won items, not undone, not disenchanted nor kept by the loot master)
local statsCache = {}
function LC.Stats()
  local data = ns.GameDKP.Data()
  if not data then return { raids = 0, attended = {}, loot = {} } end
  if statsCache.version == ns.GameDKP.version and statsCache.data == data then return statsCache.stats end
  local since = ns.Now() - LC.WEEKS * 7 * 86400
  local _, undone = ns.GameDKP.Standings()
  local stats = { raids = 0, attended = {}, loot = {} }
  for id, e in pairs(data.entries or {}) do
    if type(e) == "table" and (e.ts or 0) >= since and not (undone and undone[id]) then
      if e.k == "raid" then
        stats.raids = stats.raids + 1
        for _, name in ipairs(e.n or {}) do
          local key = ns.Names.Key(name)
          stats.attended[key] = (stats.attended[key] or 0) + 1
        end
      elseif e.k == "loot" and not e.h and e.n and e.n[1] and not Cut(e.ts, data) then
        local key = ns.Names.Key(e.n[1])
        stats.loot[key] = (stats.loot[key] or 0) + 1
      end
    end
  end
  statsCache = { version = ns.GameDKP.version, data = data, stats = stats }
  return stats
end

-- Where a name is in the line-up the raid was started from: "plan", "bench", "none", or nil (unknown)
function LC.Kader(item, name)
  local plan = item and item.plan and ns.RosterPlan and ns.RosterPlan.Get(item.plan)
  if not plan then return nil end
  for _, e in ipairs(plan.s) do if ns.Names.Same(e[2], name) then return "plan" end end
  for _, n in ipairs(plan.b) do if ns.Names.Same(n, name) then return "bench" end end
  return "none"
end

-- The loot history: the loot entries of the ledger, newest first { ts, link, name, reason, how }
function LC.History(days)
  local data = ns.GameDKP.Data()
  local out = {}
  if not data then return out end
  local since = ns.Now() - (days or 90) * 86400
  local _, undone = ns.GameDKP.Standings()
  for id, e in pairs(data.entries or {}) do
    if type(e) == "table" and e.k == "loot" and (e.ts or 0) >= since and not (undone and undone[id]) and e.n and e.n[1]
      and not Cut(e.ts, data) then
      out[#out + 1] = { ts = e.ts, link = e.i, name = e.n[1], reason = e.r or "", how = e.h }
    end
  end
  table.sort(out, function(a, b) return a.ts > b.ts end)
  return out
end

-- the items worn in an item's slot(s): { itemID, ... }
local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 }, INVTYPE_CHEST = { 5 },
  INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
  INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
  INVTYPE_WEAPON = { 16, 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_2HWEAPON = { 16, 17 }, INVTYPE_WEAPONMAINHAND = { 16 },
  INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 },
  INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 },
}
-- Weapons: a two-hander goes against both hands (main and off hand go for it); an off hand item (off hand
-- weapon, shield, held in the off hand) against a two-hander worn, as that one goes for it
local OFF_HAND = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
function LC.Worn(link)
  local info = (C_Item and rawget(C_Item, "GetItemInfoInstant")) or rawget(_G, "GetItemInfoInstant")
  local equipLoc = info and select(4, ns.Try(info, link))
  local function In(slot)
    local worn = ns.Try(rawget(_G, "GetInventoryItemLink"), "player", slot)
    return type(worn) == "string" and not ns.IsSecret(worn) and worn or nil
  end
  local out = {}
  local function Add(worn)
    local id = worn and tonumber(worn:match("item:(%d+)"))
    if id then out[#out + 1] = id end
  end
  for _, slot in ipairs(SLOTS[equipLoc or ""] or {}) do Add(In(slot)) end
  if OFF_HAND[equipLoc or ""] and #out == 0 then
    local main = In(16)
    if main and info and select(4, ns.Try(info, main)) == "INVTYPE_2HWEAPON" then Add(main) end
  end
  return out
end

-- the items up -----------------------------------------------------------------------------------------
-- item = { sid, link, id, n, key (the raid's open item), lm, ends (ns.Now), plan, resp = { [key] =
--   { name, r, t, e = { ids }, ts } }, votes = { [voterKey] = { voter, cand } }, mine (own answer), done }

local function Items()
  -- (the demo, Game/DKPDemo.lua: items of its own in memory, the real ones stay as they are)
  local demo = ns.GameDKP.demo
  if demo then
    if type(demo.lcItems) ~= "table" then demo.lcItems = {} end
    return demo.lcItems
  end
  local settings = ns.Settings()
  if type(settings.lcItems) ~= "table" then settings.lcItems = {} end
  return settings.lcItems
end
LC.Items = Items

function LC.Get(sid) return Items()[sid] end

-- the items by number: all, or only those still open
function LC.List(openOnly)
  local out = {}
  for _, item in pairs(Items()) do
    if not (openOnly and item.done) then out[#out + 1] = item end
  end
  table.sort(out, function(a, b) return (a.n or 0) < (b.n or 0) end)
  return out
end

function LC.IsLM(item) return item ~= nil and ns.Names.Same(item.lm, ns.PlayerName()) end
function LC.Left(item) return math.max(0, (item.ends or 0) - ns.Now()) end

-- the open items whose answer the player still owes
function LC.Unanswered()
  local out = {}
  for _, item in ipairs(LC.List(true)) do
    if not item.mine then out[#out + 1] = item end
  end
  return out
end

local function Send(kind, data, channel, target) ns.GameDKP.Send(kind, data, channel, target, true) end
local function Announce(text) ns.GameDKP.Announce(text) end

local function MayLead(sender)
  if ns.GameDKP.demo then return ns.Names.Same(sender, ns.PlayerName()) end
  return ns.Roster.IsOfficer(sender) == true
end

-- the votes for each candidate: { [candKey] = { names } }
function LC.Votes(item)
  local out = {}
  for _, v in pairs(item and item.votes or {}) do
    local key = ns.Names.Key(v.cand)
    out[key] = out[key] or {}
    table.insert(out[key], v.voter)
  end
  return out
end

-- The candidates of an item, best answers first, then the most votes: { { name, r, t, e, votes = { } } }
function LC.Candidates(item)
  local votes = LC.Votes(item)
  local out = {}
  -- the roster's class priority and the wish lists (Game/LootWish.lua): pr, the place of the class (nil: not
  -- on it), wr, the place on the wish list (nil: not wished for); after the answer, before the votes
  local LW = ns.GameLW
  local roster = LW and LW.ItemRoster(item)
  local prio = roster and item and LW.Prio(roster.k, item.id)
  local wished = {}
  for _, w in ipairs(roster and item and LW.Wishers(roster.k, item.id) or {}) do wished[ns.Names.Key(w.name)] = w.rank end
  for key, rec in pairs(item and item.resp or {}) do
    out[#out + 1] = { key = key, name = rec.name, r = rec.r, t = rec.t, e = rec.e or {}, votes = votes[key] or {},
      pr = prio and LW.PrioRank(prio, rec.name) or nil, wr = wished[key] }
    -- the general wish list (Game/WishList.lua): gl, its place there while not got yet
    local gw = ns.GameWishList and item and ns.GameWishList.Has(rec.name, item.id)
    out[#out].gl = gw and not gw.got and gw.rank or nil
  end
  table.sort(out, function(a, b)
    if a.r ~= b.r then return a.r < b.r end
    if (a.pr or 99) ~= (b.pr or 99) then return (a.pr or 99) < (b.pr or 99) end
    if (a.wr or 99) ~= (b.wr or 99) then return (a.wr or 99) < (b.wr or 99) end
    if (a.gl or 99) ~= (b.gl or 99) then return (a.gl or 99) < (b.gl or 99) end
    if #a.votes ~= #b.votes then return #a.votes > #b.votes end
    return a.key < b.key
  end)
  return out
end

-- who of the group has not answered yet
function LC.Missing(item)
  local out = {}
  for _, name in ipairs(ns.GameDKP.GroupMembers()) do
    if not (item.resp or {})[ns.Names.Key(name)] then out[#out + 1] = name end
  end
  return out
end

local function Pack(item)
  local r, v = {}, {}
  for _, rec in pairs(item.resp) do r[#r + 1] = { rec.name, rec.r, rec.t or "", rec.e or {} } end
  for _, vote in pairs(item.votes) do v[#v + 1] = { vote.voter, vote.cand } end
  return { i = item.sid, l = item.link, e = LC.Left(item), n = item.n, pl = item.plan, ro = item.ro, r = r, v = v,
    w = item.done and item.done.name or nil, x = item.done and item.done.none or nil }
end

local function IdList(raw)
  local out = {}
  for _, id in ipairs(type(raw) == "table" and raw or {}) do
    if IsInt(id) and id > 0 and #out < 2 then out[#out + 1] = id end
  end
  return out
end

local function PutResponse(item, name, r, note, worn)
  if not IsInt(r) or r < 1 or r > LC.PASS or type(name) ~= "string" then return end
  item.resp[ns.Names.Key(name)] = { name = name, r = r, t = Text(note, NOTE), e = IdList(worn), ts = ns.Now() }
  if ns.Names.Same(name, ns.PlayerName()) then item.mine = r end
end

-- An item up (or its news): from LCO or LCS
local function Upsert(d, sender)
  if type(d.i) ~= "string" or type(d.l) ~= "string" then return nil end
  local items = Items()
  local item = items[d.i]
  local new = item == nil
  if new then
    item = { sid = d.i:sub(1, 20), link = d.l:sub(1, 300), id = ns.GameSR.ItemID(d.l), lm = sender, resp = {}, votes = {} }
    items[item.sid] = item
  elseif not ns.Names.Same(item.lm, sender) then
    return nil
  end
  item.n = tonumber(d.n) or item.n or 0
  item.plan = type(d.pl) == "string" and d.pl:sub(1, 60) or item.plan
  item.ro = type(d.ro) == "string" and d.ro:sub(1, 40) or item.ro
  item.ends = ns.Now() + math.min(600, math.max(0, tonumber(d.e) or 0))
  item.created = item.created or ns.Now()
  return item, new
end

-- loot master -------------------------------------------------------------------------------------------

local function NextNumber()
  local n = 0
  for _, item in pairs(Items()) do n = math.max(n, item.n or 0) end
  return n + 1
end

-- Puts an item of the loot master window up for the council (key: the raid's open item, slot: its loot slot)
function LC.Start(link, key, slot)
  if not ns.GameDKP.CanEdit() then return false, "rights" end
  if type(link) ~= "string" then return false, "item" end
  for _, item in pairs(Items()) do
    if key and item.key == key and not item.done and LC.IsLM(item) then return false, "up" end
  end
  local seconds = ns.GameDKP.LootOpt("lcTime") or 60
  local raid = ns.GameDKP.Raid()
  local item = { sid = ("%x%x"):format(math.random(0, 65535), ns.Now() % 65536) .. math.random(10, 99), link = link,
    id = ns.GameSR.ItemID(link), n = NextNumber(), key = key, slot = slot, lm = ns.PlayerName(), ends = ns.Now() + seconds,
    plan = raid and raid.plan or nil, ro = ns.GameLW and ns.GameLW.RaidRoster() or nil, resp = {}, votes = {}, created = ns.Now() }
  Items()[item.sid] = item
  Send("LCO", { i = item.sid, l = link, e = seconds, n = item.n, pl = item.plan, ro = item.ro }, "GROUP")
  Announce(L().LC_SAY:format(item.n, link, item.n))
  Changed()
  -- (the demo: its invented raiders answer, its invented council votes)
  if ns.GameDKP.demo and ns.GameDKPDemo then ns.GameDKPDemo.Council(item) end
  return true, item
end

-- Every item of the loot master window not handed out nor up yet
function LC.StartAll()
  local up = {}
  for _, item in pairs(Items()) do if item.key and not item.done then up[item.key] = true end end
  local count = 0
  for _, entry in ipairs(ns.GameDKP.LootList()) do
    if not entry.done and not (entry.key and up[entry.key]) then
      if LC.Start(entry.link, entry.key, entry.slot) then count = count + 1 end
    end
  end
  return count > 0, count == 0 and "nothing" or nil
end

function LC.Extend(sid, seconds)
  local item = LC.Get(sid)
  if not item or item.done or not LC.IsLM(item) then return false end
  item.ends = math.max(item.ends or 0, ns.Now()) + (seconds or 30)
  Send("LCO", { i = item.sid, l = item.link, e = LC.Left(item), n = item.n, pl = item.plan, ro = item.ro }, "GROUP")
  Changed()
  return true
end

-- Gives the item to name: booked as loot for 0 DKP with the answer (and the votes) as reason
function LC.Award(sid, name)
  local item = LC.Get(sid)
  if not item or item.done then return false, "none" end
  if not LC.IsLM(item) or not ns.GameDKP.CanEdit() then return false, "rights" end
  local rec = item.resp[ns.Names.Key(name)]
  local reason = L().LC_REASON
  if rec then reason = reason .. ": " .. LC.ResponseText(rec.r) end
  local votes = #(LC.Votes(item)[ns.Names.Key(name)] or {})
  if votes > 0 and ns.GameDKP.LootOpt("lcVotes") == "open" then reason = reason .. " (" .. L().LC_VOTES_N:format(votes) .. ")" end
  local entry, why = ns.GameDKP.Charge(name, 0, item.link, reason, ns.GameDKP.Pool(), nil)
  if not entry then return false, why end
  item.done = { name = name }
  ns.GameDKP.MarkOpen(item.key, { name = name, price = 0, lc = true })
  Send("LCE", { i = item.sid, w = name }, "GROUP")
  Announce(L().LC_ANNOUNCE:format(item.link, name))
  local given, whyNot = ns.GameDKP.GiveLoot(item.link, name)
  if not given then
    ns.Print(L().DKP_TRADE:format(name) .. " (" .. tostring(whyNot) .. ")")
    ns.GameDKP.AddTrade(item.link, name)
  end
  ns.Fire("DKP_RAID")
  Changed()
  return true
end

-- Nobody gets it (or it is disenchanted outside the addon)
function LC.Close(sid)
  local item = LC.Get(sid)
  if not item or item.done or not LC.IsLM(item) then return false end
  item.done = { none = true }
  ns.GameDKP.MarkOpen(item.key, { none = true })
  Send("LCE", { i = item.sid }, "GROUP")
  Announce(L().LC_SAY_NONE:format(item.link))
  ns.Fire("DKP_RAID")
  Changed()
  return true
end

-- The items done are cleared (all, when the loot master ends with the raid)
function LC.Clear(all)
  local items = Items()
  for sid, item in pairs(items) do
    if all or item.done then items[sid] = nil end
  end
  Changed()
end

-- players and the council -------------------------------------------------------------------------------

function LC.Respond(sid, r, note)
  local item = LC.Get(sid)
  if not item or item.done then return false, "none" end
  if not IsInt(r) or r < 1 or r > LC.PASS then return false end
  local worn = LC.Worn(item.link)
  note = Text(note, NOTE)
  PutResponse(item, ns.PlayerName(), r, note, worn)
  Send("LCR", { i = sid, r = r, t = note, e = worn }, "GROUP")
  Changed()
  return true
end

-- a vote for name (nil: taken back); one vote per council member and item
function LC.Vote(sid, name)
  local item = LC.Get(sid)
  if not item or item.done then return false, "none" end
  if not LC.CanVote() then return false, "rights" end
  local me = ns.PlayerName()
  item.votes[ns.Names.Key(me)] = name and { voter = me, cand = name } or nil
  Send("LCV", { i = sid, c = name or "" }, "GROUP")
  Changed()
  return true
end

function LC.MyVote(item)
  local v = item and item.votes[ns.Names.Key(ns.PlayerName())]
  return v and v.cand or nil
end

-- after a reload or joining: what is up?
function LC.Ask()
  if IsInGroup and IsInGroup() then Send("LCQ", {}, "GROUP") end
end

-- receiving ---------------------------------------------------------------------------------------------

local GROUP = ns.GameDKP.GROUP

function GROUP.LCO(d, sender)
  if not MayLead(sender) then return end
  local item, new = Upsert(d, sender)
  if not item then return end
  Changed()
  if new and not ns.Names.Same(sender, ns.PlayerName()) then ns.Fire("LC_NEW", item.sid) end
end

function GROUP.LCS(d, sender)
  if not MayLead(sender) then return end
  local item, new = Upsert(d, sender)
  if not item then return end
  for _, rec in ipairs(type(d.r) == "table" and d.r or {}) do
    if type(rec) == "table" then PutResponse(item, rec[1], rec[2], rec[3], rec[4]) end
  end
  for _, vote in ipairs(type(d.v) == "table" and d.v or {}) do
    if type(vote) == "table" and type(vote[1]) == "string" and type(vote[2]) == "string" then
      item.votes[ns.Names.Key(vote[1])] = { voter = vote[1], cand = vote[2] }
    end
  end
  if type(d.w) == "string" then item.done = { name = d.w } elseif d.x then item.done = { none = true } end
  Changed()
  if new and not item.done and not item.mine then ns.Fire("LC_NEW", item.sid) end
end

function GROUP.LCR(d, sender)
  local item = LC.Get(d.i)
  if not item or item.done then return end
  PutResponse(item, sender, d.r, d.t, d.e)
  Changed()
end

function GROUP.LCF(d, sender)
  local item = LC.Get(d.i)
  if not item or item.done or not ns.Names.Same(item.lm, sender) or type(d.n) ~= "string" then return end
  PutResponse(item, d.n, d.r, d.t, nil)
  Changed()
end

function GROUP.LCV(d, sender)
  local item = LC.Get(d.i)
  if not item or item.done or not LC.IsCouncil(sender) then return end
  local cand = Text(d.c, 60)
  item.votes[ns.Names.Key(sender)] = cand and { voter = sender, cand = cand } or nil
  Changed()
end

function GROUP.LCE(d, sender)
  local item = LC.Get(d.i)
  if not item or not ns.Names.Same(item.lm, sender) then return end
  item.done = type(d.w) == "string" and { name = d.w } or { none = true }
  Changed()
end

-- the loot master picked the raid's roster later (Game/LootWish.lua): the open items without one take it
function LC.SetOpenRoster(k)
  for _, item in pairs(Items()) do
    if LC.IsLM(item) and not item.done and item.ro ~= k then
      item.ro = k
      Send("LCS", Pack(item), "GROUP")
    end
  end
  Changed()
end

function GROUP.LCQ(_, sender)
  if ns.Names.Same(sender, ns.PlayerName()) then return end
  for _, item in pairs(Items()) do
    if LC.IsLM(item) and not item.done then Send("LCS", Pack(item), "WHISPER", sender) end
  end
end

-- whispers to the loot master: "!lc", "!lc <n> bis|up|small|os|pass [note]" ------------------------------

local WORDS = { bis = 1, ["1"] = 1, up = 2, upgrade = 2, ["2"] = 2, small = 3, klein = 3, minor = 3, ["3"] = 3,
  os = 4, off = 4, offspec = 4, ["4"] = 4, pass = 5, passe = 5, no = 5, nein = 5, ["5"] = 5 }

local function Whisper(name, text)
  if ns.GameDKP.demo then return end
  pcall(SendChatMessage, text, "WHISPER", nil, ns.Names.ToServer(name))
end

local function OnWhisper(text, sender)
  if type(text) ~= "string" or ns.IsSecret(text) or not LC.Enabled() then return end
  local rest = text:match("^!lc%s*(.*)$")
  if not rest then return end
  sender = ns.Names.Normalize(sender)
  local m = ns.Roster.Find(sender)
  if m then sender = m.name end
  local mine = {}
  for _, item in ipairs(LC.List(true)) do if LC.IsLM(item) then mine[#mine + 1] = item end end
  if #mine == 0 then return end
  local n, word, note = rest:match("^(%d+)%s+(%S+)%s*(.*)$")
  local r = word and WORDS[word:lower()]
  local item
  for _, it in ipairs(mine) do if it.n == tonumber(n) then item = it end end
  if not item or not r then
    local parts = {}
    for _, it in ipairs(mine) do parts[#parts + 1] = it.n .. ": " .. it.link end
    Whisper(sender, L().LC_WHISPER_HELP:format(table.concat(parts, "  ")))
    return
  end
  PutResponse(item, sender, r, note, nil)
  Send("LCF", { i = item.sid, n = sender, r = r, t = Text(note, NOTE) }, "GROUP")
  Whisper(sender, L().LC_WHISPER_OK:format(item.link, LC.ResponseText(r)))
  Changed()
end

local frame = ns.CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_WHISPER")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(_, event, text, sender)
  if event == "CHAT_MSG_WHISPER" then
    ns.SafeCall(OnWhisper, text, sender)
  elseif event == "PLAYER_LOGIN" then
    -- the loot master's own items stay over a reload (a while); the others' come again from the loot master
    local items = Items()
    for sid, item in pairs(items) do
      if type(item) ~= "table" or not ns.Names.Same(item.lm, ns.PlayerName()) or ns.Now() - (item.created or 0) > KEEP then
        items[sid] = nil
      else
        item.resp = type(item.resp) == "table" and item.resp or {}
        item.votes = type(item.votes) == "table" and item.votes or {}
      end
    end
    C_Timer.After(8, function() if LC.Enabled() then LC.Ask() end end)
  end
end)

-- the raid ends: its items go
ns.On("DKP_RAID", function()
  if not ns.GameDKP.Raid() then
    local any = false
    for _, item in pairs(Items()) do if LC.IsLM(item) then any = true end end
    if any then LC.Clear(true) end
  end
end)
