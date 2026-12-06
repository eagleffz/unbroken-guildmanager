-- Reserves before the raid ("Kader-Reserves"): an officer opens reserves for a line-up of the roster
-- planner (Game/RosterPlan.lua); everyone planned there (bench included) reserves ahead, without a group,
-- from anywhere. Kept with the DKP data and shared with the whole guild like it (summary digest, then the
-- newer records):
--   data.preres = { lists = { [lid] = List }, picks = { [lid .. "|" .. charKey] = Pick } }
--   List = { id, name, ts, by, open, max, hmax, plan, raid, names = { "Name", ... }, hard = { { itemID, "Name" } },
--            deleted }                                    written by officers
--   Pick = { l, n, ts, by, s = { { itemID, ts } }, h = { { itemID, ts } } }   written by the character itself
--   GUILD: DSUM pl = { t, n } (lists), pp = { t, n } (picks); DPRL { l = { List, ... } }; DPRP { p = { Pick, ... } }
-- What counts is worked out the same way on every client (PRE.Resolve): the hard reserves the officers
-- gave first; then per item by time: a player's own hard reserve counts when nobody else reserved the item
-- before it (it then takes the item from the later soft reserves); else the soft reserves count.
-- In the raid the loot master takes the list over (PRE.ToLive): the live reserves of Game/SoftRes.lua start
-- with what counts, and the list is locked.
local _, ns = ...

local PRE = {}
ns.GameSRPre = PRE

local TEXT = 40
local MAX_NAMES = 60
local BATCH = 8

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function Text(s, max)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
  if s == "" then return nil end
  return s:sub(1, max or TEXT)
end

local function Store(data)
  if not data then return nil end
  if type(data.preres) ~= "table" then data.preres = {} end
  local p = data.preres
  if type(p.lists) ~= "table" then p.lists = {} end
  if type(p.picks) ~= "table" then p.picks = {} end
  return p
end
local function Real() return Store(ns.GameDKP.RealData()) end
local function Shown() return Store(ns.GameDKP.Data()) end

local function PickKey(lid, name) return lid .. "|" .. ns.Names.Key(name) end

local function Stamp(old)
  return math.max(ns.Now(), (type(old) == "table" and tonumber(old.ts) or 0) + 1)
end

-- validating ------------------------------------------------------------------------------------------

local function ItemList(raw, max)
  local out, seen = {}, {}
  for _, e in ipairs(type(raw) == "table" and raw or {}) do
    local id, ts = type(e) == "table" and e[1], type(e) == "table" and e[2]
    if IsInt(id) and id > 0 and IsInt(ts) and not seen[id] and #out < max then
      seen[id] = true
      out[#out + 1] = { id, ts }
    end
  end
  return out
end

function PRE.ValidateList(raw)
  if type(raw) ~= "table" then return nil end
  local id, by = Text(raw.id, 60), Text(raw.by, 60)
  if not id or not by or not IsInt(raw.ts) or raw.ts > ns.Now() + 86400 then return nil end
  if raw.deleted then return { id = id, ts = raw.ts, by = by, deleted = true } end
  local list = { id = id, ts = raw.ts, by = by, name = Text(raw.name) or "?", open = raw.open == true,
    max = math.max(1, math.min(10, tonumber(raw.max) or 1)),
    hmax = math.max(0, math.min(ns.GameSR.MAX_HARD, tonumber(raw.hmax) or 0)),
    plan = Text(raw.plan, 60), raid = Text(raw.raid, 24), names = {}, hard = {} }
  local seen = {}
  for _, n in ipairs(type(raw.names) == "table" and raw.names or {}) do
    local name = Text(n, 60)
    if name and not seen[ns.Names.Key(name)] and #list.names < MAX_NAMES then
      seen[ns.Names.Key(name)] = true
      list.names[#list.names + 1] = name
    end
  end
  local items = {}
  for _, e in ipairs(type(raw.hard) == "table" and raw.hard or {}) do
    local item, name = type(e) == "table" and e[1], type(e) == "table" and Text(e[2], 60)
    if IsInt(item) and item > 0 and name and not items[item] and #list.hard < 40 then
      items[item] = true
      list.hard[#list.hard + 1] = { item, name }
    end
  end
  return list
end

function PRE.ValidatePick(raw)
  if type(raw) ~= "table" then return nil end
  local l, n, by = Text(raw.l, 60), Text(raw.n, 60), Text(raw.by, 60)
  if not l or not n or not by or not IsInt(raw.ts) or raw.ts > ns.Now() + 86400 then return nil end
  return { l = l, n = n, ts = raw.ts, by = by, s = ItemList(raw.s, 10), h = ItemList(raw.h, ns.GameSR.MAX_HARD) }
end

-- reading ---------------------------------------------------------------------------------------------

function PRE.Get(lid)
  local p = Shown()
  local list = p and lid and p.lists[lid]
  if type(list) ~= "table" or list.deleted then return nil end
  return list
end

-- The lists that are not deleted, newest first
function PRE.Lists()
  local out = {}
  for _, list in pairs((Shown() or {}).lists or {}) do
    if type(list) == "table" and not list.deleted then out[#out + 1] = list end
  end
  table.sort(out, function(a, b) return a.ts > b.ts end)
  return out
end

function PRE.Allowed(list, name)
  for _, n in ipairs(list and list.names or {}) do
    if ns.Names.Same(n, name) then return true end
  end
  return false
end

-- The list a player sees first: the newest open one with them in it, else the newest
function PRE.Default(name)
  local lists = PRE.Lists()
  for _, list in ipairs(lists) do
    if list.open and PRE.Allowed(list, name or ns.PlayerName()) then return list.id end
  end
  return lists[1] and lists[1].id or nil
end

function PRE.Pick(lid, name)
  local p = Shown()
  local pick = p and p.picks[PickKey(lid, name or ns.PlayerName())]
  return type(pick) == "table" and pick or nil
end

-- What counts of a list: res = { [charKey] = { name, items } }, hard = { [itemID] = "Name" },
-- given = { [itemID] = true } (by the officers), lost = { [charKey] = { [itemID] = "why" } }
function PRE.Resolve(lid)
  local list = PRE.Get(lid)
  local out = { res = {}, hard = {}, given = {}, lost = {} }
  if not list then return out end
  for _, e in ipairs(list.hard) do
    out.hard[e[1]] = e[2]
    out.given[e[1]] = true
  end
  local p = Shown()
  local byItem = {}
  for _, name in ipairs(list.names) do
    local pick = p and p.picks[PickKey(list.id, name)]
    if type(pick) == "table" then
      local soft, hard = {}, {}
      for _, e in ipairs(pick.s) do soft[#soft + 1] = e end
      for _, e in ipairs(pick.h) do hard[#hard + 1] = e end
      table.sort(soft, function(a, b) return a[2] < b[2] end)
      table.sort(hard, function(a, b) return a[2] < b[2] end)
      local key = ns.Names.Key(name)
      for i, e in ipairs(soft) do
        if i <= list.max then
          byItem[e[1]] = byItem[e[1]] or {}
          table.insert(byItem[e[1]], { ts = e[2], name = name, key = key, hard = false })
        end
      end
      for i, e in ipairs(hard) do
        if i <= list.hmax then
          byItem[e[1]] = byItem[e[1]] or {}
          table.insert(byItem[e[1]], { ts = e[2], name = name, key = key, hard = true })
        end
      end
    end
  end
  local function Lose(entry, why)
    out.lost[entry.key] = out.lost[entry.key] or {}
    out.lost[entry.key][entry.id] = why
  end
  for id, entries in pairs(byItem) do
    for _, entry in ipairs(entries) do entry.id = id end
    table.sort(entries, function(a, b)
      if a.ts ~= b.ts then return a.ts < b.ts end
      return a.key < b.key
    end)
    if out.given[id] then
      for _, entry in ipairs(entries) do
        if not ns.Names.Same(entry.name, out.hard[id]) then Lose(entry, "hard") end
      end
    else
      -- the first hard reserve nobody else came before
      local winner
      for _, entry in ipairs(entries) do
        if entry.hard then
          local before = false
          for _, other in ipairs(entries) do
            if other.ts < entry.ts and other.key ~= entry.key then before = true end
          end
          if not before then winner = entry break end
        end
      end
      if winner then
        out.hard[id] = winner.name
        for _, entry in ipairs(entries) do
          if entry ~= winner and entry.key ~= winner.key then Lose(entry, "hard") end
        end
      else
        for _, entry in ipairs(entries) do
          if entry.hard then
            Lose(entry, "taken")
          else
            local rec = out.res[entry.key] or { name = entry.name, items = {} }
            rec.items[#rec.items + 1] = id
            out.res[entry.key] = rec
          end
        end
      end
    end
  end
  return out
end

-- A list as Game/SoftRes.lua shows a state (UI/SoftResWindow.lua): read only, pre = true
function PRE.State(lid)
  local list = PRE.Get(lid)
  if not list then return nil end
  local r = PRE.Resolve(lid)
  return { id = list.id, pre = true, host = list.by, label = list.name, max = list.max, hmax = list.hmax,
    open = list.open, ts = list.ts, res = r.res, hard = r.hard, given = r.given, lost = r.lost, list = list }
end

-- The player's own entries of a list (what they set, counted or not): soft, hard = { itemID, ... }
function PRE.Own(lid, name)
  local pick = PRE.Pick(lid, name)
  local soft, hard = {}, {}
  if pick then
    local s, h = {}, {}
    for _, e in ipairs(pick.s) do s[#s + 1] = e end
    for _, e in ipairs(pick.h) do h[#h + 1] = e end
    table.sort(s, function(a, b) return a[2] < b[2] end)
    table.sort(h, function(a, b) return a[2] < b[2] end)
    for _, e in ipairs(s) do soft[#soft + 1] = e[1] end
    for _, e in ipairs(h) do hard[#hard + 1] = e[1] end
  end
  return soft, hard
end

-- sending ---------------------------------------------------------------------------------------------

local function SendLists(lists) ns.GameDKP.Send("DPRL", { l = lists }, "GUILD") end
local function SendPicks(picks) ns.GameDKP.Send("DPRP", { p = picks }, "GUILD") end

local function Changed()
  ns.GameDKP.Changed()
  ns.Fire("SOFTRES")
end

local function SaveList(raw)
  local p = Real()
  if not p or not ns.GameDKP.CanEdit() or ns.GameDKP.demo then return nil, "rights" end
  raw.ts, raw.by = Stamp(p.lists[raw.id]), ns.PlayerName()
  local list = PRE.ValidateList(raw)
  if not list then return nil, "item" end
  p.lists[list.id] = list
  Changed()
  SendLists({ list })
  return list
end

local function CopyList(list)
  local raw = {}
  for k, v in pairs(list) do raw[k] = v end
  raw.names, raw.hard = {}, {}
  for i, n in ipairs(list.names) do raw.names[i] = n end
  for i, e in ipairs(list.hard) do raw.hard[i] = { e[1], e[2] } end
  return raw
end

-- The names of a roster plan: its places and its bench
local function PlanNames(plan)
  local names = {}
  for _, e in ipairs(plan.s) do names[#names + 1] = e[2] end
  for _, n in ipairs(plan.b) do names[#names + 1] = n end
  return names
end

-- officers --------------------------------------------------------------------------------------------

-- Opens reserves for a roster plan (max, hmax: nil for the guild's settings). Returns the list.
function PRE.Create(planId, max, hmax)
  local plan = ns.RosterPlan.Get(planId)
  if not plan then return nil, "none" end
  local raid = plan.raid and ns.RaidGroups.RaidById(ns.GameRaidGroups.Raids(), plan.raid)
  local id = ns.Names.Key(ns.PlayerName()):gsub("[%s%-|]", "") .. "-" .. ns.Now() .. "-" .. math.random(100, 999)
  local list, why = SaveList({ id = id, name = raid and raid.name or plan.name, open = true,
    -- (the line-up's own loot settings first: the loot system "both", set in the raid planner)
    max = max or (plan.opts and plan.opts.srMax) or ns.GameSR.Max(),
    hmax = hmax or (plan.opts and plan.opts.hrMax) or ns.GameSR.HardMax(), plan = plan.id, raid = plan.raid,
    names = PlanNames(plan), hard = {} })
  if list then
    local say = ns.L.RES_PRE_SAY_OPEN:format(list.name, list.max) .. (list.hmax > 0 and (" " .. ns.L.RES_SAY_OPEN_HARD:format(list.hmax)) or "")
    pcall(SendChatMessage, say, "GUILD")
  end
  return list, why
end

function PRE.SetOpen(lid, open)
  local list = PRE.Get(lid)
  if not list then return nil, "none" end
  local raw = CopyList(list)
  raw.open = open and true or false
  return SaveList(raw)
end

-- The names again from the roster plan (who was planned since, who left)
function PRE.SyncNames(lid)
  local list = PRE.Get(lid)
  local plan = list and list.plan and ns.RosterPlan.Get(list.plan)
  if not plan then return nil, "plan" end
  local raw = CopyList(list)
  raw.names = PlanNames(plan)
  return SaveList(raw)
end

function PRE.Delete(lid)
  local p = Real()
  if not p or not p.lists[lid] or not ns.GameDKP.CanEdit() then return nil, "rights" end
  local list = { id = lid, ts = Stamp(p.lists[lid]), by = ns.PlayerName(), deleted = true }
  p.lists[lid] = list
  Changed()
  SendLists({ list })
  return true
end

-- A hard reserve an officer gives (name nil: taken back)
function PRE.SetHard(lid, link, name)
  local list = PRE.Get(lid)
  if not list then return nil, "none" end
  local id = ns.GameSR.ItemID(link)
  if not id then return nil, "item" end
  local raw = CopyList(list)
  local kept = {}
  for _, e in ipairs(raw.hard) do if e[1] ~= id then kept[#kept + 1] = e end end
  if name then
    name = ns.Names.Normalize((tostring(name):gsub("[|%c]", "")))
    if name == "" then return nil, "name" end
    local m = ns.Roster.Find(name)
    if m then name = m.name end
    kept[#kept + 1] = { id, name }
  end
  raw.hard = kept
  return SaveList(raw)
end

-- In the raid: the live reserves start with what counts on the list; the list is locked
function PRE.ToLive(lid)
  local list = PRE.Get(lid)
  if not list then return nil, "none" end
  if not ns.GameDKP.CanEdit() then return nil, "rights" end
  local r = PRE.Resolve(lid)
  local ok, why = ns.GameSR.Start(list.name, list.max, list.hmax)
  if not ok then return nil, why end
  ns.GameSR.Load(r.res, r.hard, r.given, lid)
  if list.open then PRE.SetOpen(lid, false) end
  return true
end

-- The newest list of a roster plan, or nil
function PRE.ForPlan(planId)
  for _, list in ipairs(PRE.Lists()) do
    if list.plan == planId then return list end
  end
  return nil
end

-- players ---------------------------------------------------------------------------------------------

local function SavePick(lid, soft, hard)
  local p = Real()
  if not p then return nil, "guild" end
  local me = ns.PlayerName()
  local key = PickKey(lid, me)
  local pick = PRE.ValidatePick({ l = lid, n = me, by = me, ts = Stamp(p.picks[key]), s = soft, h = hard })
  if not pick then return nil, "item" end
  p.picks[key] = pick
  Changed()
  SendPicks({ pick })
  return true
end

local function Entries(lid)
  local pick = PRE.Pick(lid)
  local soft, hard = {}, {}
  for _, e in ipairs(pick and pick.s or {}) do soft[#soft + 1] = { e[1], e[2] } end
  for _, e in ipairs(pick and pick.h or {}) do hard[#hard + 1] = { e[1], e[2] } end
  return soft, hard
end

-- A reserve of the player's own on a list (hard: a hard reserve)
function PRE.Add(lid, link, hard)
  local list = PRE.Get(lid)
  if not list then return nil, "none" end
  if not list.open then return nil, "locked" end
  local me = ns.PlayerName()
  if not PRE.Allowed(list, me) then return nil, "notplanned" end
  local id = ns.GameSR.ItemID(link)
  if not id then return nil, "item" end
  local soft, hardList = Entries(lid)
  for _, e in ipairs(soft) do if e[1] == id then return nil, "twice" end end
  for _, e in ipairs(hardList) do if e[1] == id then return nil, "twice" end end
  local r = PRE.Resolve(lid)
  if r.hard[id] and not ns.Names.Same(r.hard[id], me) then return nil, "hard" end
  if hard then
    if list.hmax < 1 then return nil, "nohard" end
    if #hardList >= list.hmax then return nil, "hardfull" end
    for key, rec in pairs(r.res) do
      if key ~= ns.Names.Key(me) then
        for _, item in ipairs(rec.items) do if item == id then return nil, "taken" end end
      end
    end
    hardList[#hardList + 1] = { id, ns.Now() }
    -- (a soft reserve of the same item becomes this hard one)
    local kept = {}
    for _, e in ipairs(soft) do if e[1] ~= id then kept[#kept + 1] = e end end
    soft = kept
  else
    if #soft >= list.max then return nil, "full" end
    soft[#soft + 1] = { id, ns.Now() }
  end
  return SavePick(lid, soft, hardList)
end

function PRE.Remove(lid, id, hard)
  local list = PRE.Get(lid)
  if not list then return nil, "none" end
  if not list.open then return nil, "locked" end
  local soft, hardList = Entries(lid)
  local function Without(t)
    local out = {}
    for _, e in ipairs(t) do if e[1] ~= id then out[#out + 1] = e end end
    return out
  end
  if hard then hardList = Without(hardList) else soft = Without(soft) end
  return SavePick(lid, soft, hardList)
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
  local p = Store(data)
  local lt, ln = Digest(p.lists)
  local pt, pn = Digest(p.picks)
  summary.pl = { t = lt, n = ln }
  summary.pp = { t = pt, n = pn }
end)

local lastOffer = { lists = -math.huge, picks = -math.huge }

-- one kind (lists or picks): ask when theirs is newer, offer what is newer here
local function Compare(kind, theirs, send)
  local p = Real()
  if not p then return end
  local mt, mn = Digest(p[kind])
  theirs = type(theirs) == "table" and theirs or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastOffer[kind] < 20 then return end
  lastOffer[kind] = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = Real()
    if not now then return end
    local batch = {}
    for _, rec in pairs(now[kind]) do
      if type(rec) == "table" and IsInt(rec.ts) and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = rec
        if #batch == BATCH then
          send(batch)
          batch = {}
        end
      end
    end
    if #batch > 0 then send(batch) end
  end)
end

table.insert(ns.GameDKP.summaryReaders, function(d)
  Compare("lists", d.pl, SendLists)
  Compare("picks", d.pp, SendPicks)
end)

ns.GameDKP.SYNC.DPRL = function(d)
  local p = Real()
  if not p or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 20 then break end
    local list = PRE.ValidateList(raw)
    local have = list and p.lists[list.id]
    if list and ns.Roster.IsOfficer(list.by) and not (type(have) == "table" and IsInt(have.ts) and have.ts >= list.ts) then
      p.lists[list.id] = list
      taken = true
    end
  end
  if taken then Changed() end
end

ns.GameDKP.SYNC.DPRP = function(d)
  local p = Real()
  if not p or type(d.p) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.p) do
    if i > 40 then break end
    local pick = PRE.ValidatePick(raw)
    -- only the character itself writes its reserves
    if pick and ns.Names.Same(pick.by, pick.n) then
      local key = PickKey(pick.l, pick.n)
      local have = p.picks[key]
      if not (type(have) == "table" and IsInt(have.ts) and have.ts >= pick.ts) then
        p.picks[key] = pick
        taken = true
      end
    end
  end
  if taken then Changed() end
end

-- a line-up changed by this officer: its open lists get the new names
ns.On("ROSTERPLAN_SAVED", function(planId)
  if not ns.GameDKP.CanEdit() then return end
  for _, list in ipairs(PRE.Lists()) do
    if list.plan == planId and list.open then
      local plan = ns.RosterPlan.Get(planId)
      local names = plan and PlanNames(plan) or {}
      local same = #names == #list.names
      for i, n in ipairs(names) do same = same and ns.Names.Same(n, list.names[i]) end
      if plan and not same then PRE.SyncNames(list.id) end
    end
  end
end)
