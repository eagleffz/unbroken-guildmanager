-- The officers' roster planner (UI/TabRoster.lua): raid line-ups planned without a raid, eight groups of
-- five and a bench. Kept per guild (guild.rosterPlans) and shared among the officers only, on the officer
-- channel of the DKP messages (never the guild channel):
--   ROSD { d = { [id] = ts } }   what an officer has (after login, every few minutes)
--   ROSP { p = { Plan, ... } }   plans, new or changed ones; a deleted one as { id, ts, by, deleted }
--   ROSN { n = { [id] = Note } }  officer notes of line-ups (drafts and published ones; the digest has them as dn)
-- Note = { t = text (nil: none), ts, by }: guild.rosterNotes[plan id], apart from the plan, so a published
-- raid group (seen by the whole guild) never carries it.
--   ROSX { x = { [name key] = External } }  the list of players from outside the guild to pick from
--   (digest: dx); External = { n, c = classFile, r = role, ts, by, del }: guild.rosterExternals
-- Plan = { id, name, ts, by, size (10, 20, 40), raid (an id of the raid list, Game/RaidGroups.lua, or nil),
--   x = { { "Name", classFile } } (the class of players from outside the guild, set by hand),
--   s = { { slot 1..size, "Name", role }, ... }, b = { "Name", ... } }
-- Taken from officers (Roster.IsOfficer) only; the newer ts wins. Slot n sits in raid group ceil(n / 5).
local _, ns = ...

local RP = {}
ns.RosterPlan = RP

RP.SLOTS = 40
RP.BENCH = 15
local TEXT = 40
local ROLE_OK = { tank = true, heal = true, dps = true }
local SIZE_OK = { [10] = true, [20] = true, [40] = true }
local DIGEST_EVERY = 300

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function Text(s, max)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
  if s == "" then return nil end
  return s:sub(1, max or TEXT)
end

local function Plans()
  local guild = ns.GuildData()
  if not guild then return nil end
  if type(guild.rosterPlans) ~= "table" then guild.rosterPlans = {} end
  return guild.rosterPlans
end

function RP.Validate(raw)
  if type(raw) ~= "table" then return nil end
  local id, by = Text(raw.id, 60), Text(raw.by, 60)
  if not id or not by or not IsInt(raw.ts) then return nil end
  if raw.deleted then return { id = id, ts = raw.ts, by = by, deleted = true } end
  local size = SIZE_OK[raw.size] and raw.size or RP.SLOTS
  local plan = { id = id, ts = raw.ts, by = by, name = Text(raw.name) or "?", size = size, raid = Text(raw.raid, 24),
    when = Text(raw.when), pool = Text(raw.pool, 40), loot = ns.RaidGroups.LOOT_OK[raw.loot] and raw.loot or nil, opts = ns.DKP.LootOpts(raw.opts),
    s = {}, b = {} }
  local seen, used = {}, {}
  for _, e in ipairs(type(raw.s) == "table" and raw.s or {}) do
    local slot, name = type(e) == "table" and e[1], type(e) == "table" and Text(e[2], 60)
    local key = name and ns.Names.Key(name)
    if IsInt(slot) and slot >= 1 and slot <= size and key and not seen[key] and not used[slot] then
      seen[key], used[slot] = true, true
      plan.s[#plan.s + 1] = { slot, name, ROLE_OK[e[3]] and e[3] or nil }
    end
  end
  for _, n in ipairs(type(raw.b) == "table" and raw.b or {}) do
    local name = Text(n, 60)
    local key = name and ns.Names.Key(name)
    if key and not seen[key] and #plan.b < RP.BENCH then
      seen[key] = true
      plan.b[#plan.b + 1] = name
    end
  end
  plan.x = ns.RaidGroups.CleanExternals(raw.x, seen)
  return plan
end

-- A published raid (a raid group, Game/RaidGroups.lua) as a plan: { ..., published = true }. A group from
-- before the planner (members, no places) has its members in the first places, in order.
local function FromGroup(group)
  local plan = { id = group.id, ts = group.ts, by = group.by, name = group.name, size = group.size, raid = group.raid,
    when = group.when, pool = group.pool, loot = group.loot, opts = group.opts, s = {}, b = {}, published = true }
  if group.s and #group.s > 0 then
    for i, e in ipairs(group.s) do plan.s[i] = { e[1], e[2], e[3] } end
  else
    for i, entry in ipairs(group.members or {}) do plan.s[i] = { i, entry.n, entry.r } end
  end
  for i, n in ipairs(group.b or {}) do plan.b[i] = n end
  plan.x = group.x
  return plan
end

-- The drafts (officers only) and the published raids, each by name: { plan, ... } (plan.published)
function RP.List()
  local list = {}
  if ns.GameDKP.CanEdit() then
    for _, plan in pairs(Plans() or {}) do
      if type(plan) == "table" and not plan.deleted then list[#list + 1] = plan end
    end
  end
  for _, group in ipairs(ns.GameRaidGroups.Groups()) do list[#list + 1] = FromGroup(group) end
  table.sort(list, function(a, b)
    if (a.published or false) ~= (b.published or false) then return not a.published end
    if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
    return a.id < b.id
  end)
  return list
end

-- A draft (only officers have them) or a published raid, nil when there is none
local function Draft(id)
  local plan = id and (Plans() or {})[id]
  if type(plan) ~= "table" or plan.deleted then return nil end
  return plan
end
function RP.Get(id)
  local plan = Draft(id)
  if plan then return plan end
  local group = id and ns.GameRaidGroups.Get(id)
  return group and FromGroup(group) or nil
end

-- A plan to change: { id, name, slots = { [slot] = { n, r } }, bench = { names } }
function RP.Open(plan)
  local w = { id = plan.id, name = plan.name, size = plan.size or RP.SLOTS, raid = plan.raid, when = plan.when,
    pool = plan.pool, loot = plan.loot, opts = ns.DKP.LootOpts(plan.opts), published = plan.published, slots = {}, bench = {} }
  w.x = ns.RaidGroups.SetExternalClass(plan.x, "", nil) -- a copy
  for _, e in ipairs(plan.s) do w.slots[e[1]] = { n = e[2], r = e[3] } end
  for i, n in ipairs(plan.b) do w.bench[i] = n end
  return w
end

-- Where a name is in a plan being changed: "slot", slot / "bench", index / nil
function RP.Locate(w, name)
  for slot, e in pairs(w.slots) do
    if ns.Names.Same(e.n, name) then return "slot", slot end
  end
  for i, n in ipairs(w.bench) do
    if ns.Names.Same(n, name) then return "bench", i end
  end
  return nil
end

-- Puts a name into a slot (nil: onto the bench). Someone in that slot goes where the name came from (a
-- swap), or onto the bench when the name came from outside the plan.
function RP.Place(w, name, slot, role)
  local where, at = RP.Locate(w, name)
  if not slot and where ~= "bench" and #w.bench >= RP.BENCH then ns.Print(ns.L.ROS_BENCH_FULL:format(RP.BENCH)) return end
  local entry = where == "slot" and w.slots[at] or { n = name, r = role }
  if where == "slot" then w.slots[at] = nil elseif where == "bench" then table.remove(w.bench, at) end
  if not slot then
    table.insert(w.bench, where == "bench" and at or #w.bench + 1, name)
    return
  end
  local other = w.slots[slot]
  w.slots[slot] = entry
  if other then
    if where == "slot" then w.slots[at] = other else table.insert(w.bench, other.n) end
  end
end

-- A new size: the places beyond it go onto the bench (as far as it has room)
function RP.Resize(w, size)
  if not SIZE_OK[size] then return end
  w.size = size
  for slot = size + 1, RP.SLOTS do
    local e = w.slots[slot]
    if e then
      w.slots[slot] = nil
      local free = RP.FreeSlot(w)
      if free then w.slots[free] = e else w.bench[#w.bench + 1] = e.n end
    end
  end
end

-- The class of a player from outside the guild in a plan being changed: set (nil: none), read
function RP.SetClass(w, name, classFile)
  w.x = ns.RaidGroups.SetExternalClass(w.x, name, classFile)
end
function RP.ClassOf(w, name)
  return ns.RaidGroups.ExternalClass(w.x, name)
end

function RP.Remove(w, name)
  local where, at = RP.Locate(w, name)
  if where == "slot" then w.slots[at] = nil elseif where == "bench" then table.remove(w.bench, at) end
end

-- The first free slot (from group 1 on), nil when the raid is full
function RP.FreeSlot(w)
  for slot = 1, w.size or RP.SLOTS do
    if not w.slots[slot] then return slot end
  end
  return nil
end

-- sync ------------------------------------------------------------------------------------------------

local function Send(kind, data)
  if not ns.GameDKP.CanEdit() then return end
  ns.GameDKP.Send(kind, data, "OFFICER")
end

local function Digest()
  local d = {}
  for id, plan in pairs(Plans() or {}) do
    if type(plan) == "table" and IsInt(plan.ts) then d[id] = plan.ts end
  end
  return d
end

-- officer notes -------------------------------------------------------------------------------------
RP.NOTE = 500
local function Notes()
  local guild = ns.GuildData()
  if not guild then return nil end
  if type(guild.rosterNotes) ~= "table" then guild.rosterNotes = {} end
  return guild.rosterNotes
end
-- several lines; no escapes, no other control characters
local function NoteText(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("|", ""):gsub("\r", ""):gsub("[%z\1-\9\11-\31]", ""):gsub("\n\n\n+", "\n\n"):match("^%s*(.-)%s*$")
  if s == "" then return nil end
  return s:sub(1, RP.NOTE)
end
local function ValidNote(raw)
  if type(raw) ~= "table" or not IsInt(raw.ts) then return nil end
  local by = Text(raw.by, 60)
  if not by then return nil end
  return { t = NoteText(raw.t), ts = raw.ts, by = by }
end
local function NoteDigest()
  local d = {}
  for id, note in pairs(Notes() or {}) do
    if type(note) == "table" and IsInt(note.ts) then d[id] = note.ts end
  end
  return d
end

-- The officers' note of a line-up (officers only): text, by, ts; nil when there is none
function RP.Note(id)
  if not id or not ns.GameDKP.CanEdit() then return nil end
  local note = (Notes() or {})[id]
  if type(note) ~= "table" or not note.t then return nil end
  return note.t, note.by, note.ts
end

-- Sets the note of a line-up (nil or "": none). Returns true when it changed.
function RP.SetNote(id, text)
  local notes = Notes()
  if not id or not notes or not ns.GameDKP.CanEdit() then return false end
  local t = NoteText(text)
  local old = notes[id]
  if (type(old) == "table" and old.t or nil) == t then return false end
  local note = { t = t, ts = math.max(ns.Now(), (type(old) == "table" and tonumber(old.ts) or 0) + 1), by = ns.PlayerName() }
  notes[id] = note
  ns.Fire("ROSTERPLAN")
  Send("ROSN", { n = { [id] = note } })
  return true
end

-- the officers' list of players from outside the guild, to pick from in the planner ------------------
-- guild.rosterExternals[name key] = { n = "Name", c = classFile, r = role, ts, by, del = true (removed) }
local function Externals()
  local guild = ns.GuildData()
  if not guild then return nil end
  if type(guild.rosterExternals) ~= "table" then guild.rosterExternals = {} end
  return guild.rosterExternals
end
local function ValidExternal(raw)
  if type(raw) ~= "table" or not IsInt(raw.ts) then return nil end
  local n, by = Text(raw.n), Text(raw.by, 60)
  if not n or not by then return nil end
  local c = type(raw.c) == "string" and raw.c:match("^%u+$") and #raw.c <= 12 and raw.c or nil
  return { n = n, c = c, r = ROLE_OK[raw.r] and raw.r or nil, ts = raw.ts, by = by, del = raw.del and true or nil }
end
local function ExternalDigest()
  local d = {}
  for key, e in pairs(Externals() or {}) do
    if type(e) == "table" and IsInt(e.ts) then d[key] = e.ts end
  end
  return d
end

-- The list (officers only): { { n, c, r }, ... } by name
function RP.ExternalList()
  local list = {}
  if not ns.GameDKP.CanEdit() then return list end
  for _, e in pairs(Externals() or {}) do
    if type(e) == "table" and not e.del and e.n then list[#list + 1] = e end
  end
  table.sort(list, function(a, b) return a.n:lower() < b.n:lower() end)
  return list
end

local function PutExternal(name, raw)
  local all = Externals()
  local key = name and ns.Names.Key(name)
  if not all or not key or not ns.GameDKP.CanEdit() then return false end
  local old = all[key]
  raw.ts = math.max(ns.Now(), (type(old) == "table" and tonumber(old.ts) or 0) + 1)
  raw.by = ns.PlayerName()
  local e = ValidExternal(raw)
  if not e then return false end
  all[key] = e
  ns.Fire("ROSTERPLAN")
  Send("ROSX", { x = { [key] = e } })
  return true
end
-- Into the list (or changed there): name, class (nil: unknown), role
function RP.SaveExternal(name, classFile, role)
  local e = (Externals() or {})[name and ns.Names.Key(name) or ""]
  if type(e) == "table" and not e.del and e.n == name and e.c == classFile and e.r == role then return false end
  return PutExternal(name, { n = name, c = classFile, r = role })
end
function RP.ForgetExternal(name)
  return PutExternal(name, { n = name, del = true })
end

-- Once per guild and client (guild.rosterExtSeeded): the players from outside the guild already in the
-- line-ups (drafts and published ones) into the list, with their role and class there. Names the list
-- has (also removed ones) stay as they are. Needs the guild roster (who is outside the guild).
function RP.SeedExternals()
  local guild, all = ns.GuildData(), Externals()
  if not guild or not all or guild.rosterExtSeeded or not ns.GameDKP.CanEdit() then return end
  if #(ns.Roster.Members() or {}) == 0 then return end
  guild.rosterExtSeeded = true
  local found, batch, count = {}, {}, 0
  local function Add(name, role, x)
    local key = name and ns.Names.Key(name)
    if not key or all[key] or ns.Roster.Find(name) then return end
    local f = found[key]
    if not f then
      f = { n = name }
      found[key] = f
    end
    f.r = f.r or role
    f.c = f.c or ns.RaidGroups.ExternalClass(x, name)
  end
  for _, plan in ipairs(RP.List()) do
    for _, e in ipairs(plan.s or {}) do Add(e[2], e[3], plan.x) end
    for _, n in ipairs(plan.b or {}) do Add(n, nil, plan.x) end
  end
  local now, me = ns.Now(), ns.PlayerName()
  for key, f in pairs(found) do
    local e = ValidExternal({ n = f.n, c = f.c, r = f.r, ts = now, by = me })
    if e then
      all[key] = e
      batch[key], count = e, count + 1
      if count == 5 then
        Send("ROSX", { x = batch })
        batch, count = {}, 0
      end
    end
  end
  if count > 0 then Send("ROSX", { x = batch }) end
  if next(found) then ns.Fire("ROSTERPLAN") end
end

local lastDigest = 0
local function SendDigest(force)
  if not force and GetTime() - lastDigest < 20 then return end
  lastDigest = GetTime()
  Send("ROSD", { d = Digest(), dn = NoteDigest(), dx = ExternalDigest() })
end

local function Stamp(old)
  return math.max(ns.Now(), (type(old) == "table" and tonumber(old.ts) or 0) + 1)
end

local function Store(raw)
  local plans = Plans()
  if not plans or not ns.GameDKP.CanEdit() then return nil end
  raw.ts, raw.by = Stamp(plans[raw.id]), ns.PlayerName()
  local plan = RP.Validate(raw)
  if not plan then return nil end
  plans[plan.id] = plan
  ns.Fire("ROSTERPLAN")
  ns.Fire("ROSTERPLAN_SAVED", plan.id)
  Send("ROSP", { p = { plan } })
  return plan
end

-- Saves a plan being changed (RP.Open); returns the stored plan (a published one: its raid group)
function RP.Save(w)
  if w.published then return ns.GameRaidGroups.SaveLayout(w) end
  local s = {}
  for slot, e in pairs(w.slots) do s[#s + 1] = { slot, e.n, e.r } end
  table.sort(s, function(a, b) return a[1] < b[1] end)
  return Store({ id = w.id, name = w.name, size = w.size, raid = w.raid, when = w.when, pool = w.pool, loot = w.loot, opts = w.opts,
    s = s, b = w.bench, x = w.x })
end

-- A plan changed by change(w) and saved
function RP.Change(id, change)
  local plan = RP.Get(id)
  if not plan then return nil end
  local w = RP.Open(plan)
  change(w)
  return RP.Save(w)
end

local function NewId()
  return ns.Names.Key(ns.PlayerName()):gsub("[%s%-]", "") .. "-" .. ns.Now() .. "-" .. math.random(100, 999)
end

function RP.New(name)
  return Store({ id = NewId(), name = name or ns.L.ROS_NEW_NAME, s = {}, b = {} })
end

function RP.Copy(id)
  local plan = RP.Get(id)
  if not plan then return nil end
  local w = RP.Open(plan)
  w.id, w.name, w.published = NewId(), ns.L.ROS_COPY_NAME:format(plan.name), nil
  return RP.Save(w)
end

function RP.Delete(id)
  if not Draft(id) and ns.GameRaidGroups.Get(id) then return ns.GameRaidGroups.Delete(id) end
  local plans = Plans()
  if not plans or not plans[id] or not ns.GameDKP.CanEdit() then return end
  local plan = { id = id, ts = Stamp(plans[id]), by = ns.PlayerName(), deleted = true }
  plans[id] = plan
  ns.Fire("ROSTERPLAN")
  Send("ROSP", { p = { plan } })
end

-- Publishes a draft: it becomes a raid group (the whole guild sees it, everyone where he is planned),
-- with the same id (lists before the raid, Game/SoftResPre.lua, keep pointing at it). Returns the group.
function RP.Publish(id)
  local plan = Draft(id)
  if not plan or not ns.GameDKP.CanEdit() then return nil, "rights" end
  local w = RP.Open(plan)
  w.published = true
  local group = ns.GameRaidGroups.SaveLayout(w)
  if not group then return nil, "rights" end
  RP.Delete(id)
  ns.Fire("ROSTERPLAN")
  return group
end

-- The DKP pool a plan books in: "" (general) or a raid group's id. A draft with "its own pool" has
-- none yet: the general one until it is published.
function RP.PoolOf(plan)
  if not plan then return "" end
  if plan.published then return ns.GameRaidGroups.PoolOf(ns.GameRaidGroups.Get(plan.id)) end
  if plan.pool and plan.pool ~= "~" then
    local group = ns.GameRaidGroups.Get(plan.pool)
    return group and ns.GameRaidGroups.PoolOf(group) or ""
  end
  return ""
end

local GROUP = ns.GameDKP.GROUP
local seen = {} -- id -> ts that went over the channel lately (one officer answers, not all)

local function FromOfficer(sender)
  return not ns.Names.Same(sender, ns.PlayerName()) and ns.GameDKP.CanEdit() and ns.Roster.IsOfficer(sender)
end

-- keyed stores (notes, externals): { [key] = { ts, by, ... } }, the newer ts wins
local function Behind(mine, theirs)
  if type(theirs) ~= "table" then return false end
  mine = mine or {}
  for key, ts in pairs(theirs) do
    local have = mine[key]
    if tonumber(ts) and tonumber(ts) > ((type(have) == "table" and tonumber(have.ts)) or 0) then return true end
  end
  return false
end
local function SendNewer(mine, theirs, prefix, kind, field)
  theirs = type(theirs) == "table" and theirs or {}
  local batch, count = {}, 0
  for key, e in pairs(mine or {}) do
    if type(e) == "table" and IsInt(e.ts) and e.ts > (tonumber(theirs[key]) or 0) and (seen[prefix .. key] or 0) < e.ts then
      seen[prefix .. key] = e.ts
      batch[key], count = e, count + 1
      if count == 5 then
        Send(kind, { [field] = batch })
        batch, count = {}, 0
      end
    end
  end
  if count > 0 then Send(kind, { [field] = batch }) end
end
local function Take(mine, got, prefix, valid)
  if not mine or type(got) ~= "table" then return end
  local taken = false
  for id, raw in pairs(got) do
    local key = Text(id, 60)
    local e = key and valid(raw)
    if e and ns.Roster.IsOfficer(e.by) then
      seen[prefix .. key] = math.max(seen[prefix .. key] or 0, e.ts)
      local have = mine[key]
      if not (type(have) == "table" and IsInt(have.ts) and have.ts >= e.ts) then
        mine[key] = e
        taken = true
      end
    end
  end
  if taken then ns.Fire("ROSTERPLAN") end
end

function GROUP.ROSD(d, sender)
  if not FromOfficer(sender) or type(d.d) ~= "table" then return end
  local plans = Plans()
  if not plans then return end
  local behind = false
  for id, ts in pairs(d.d) do
    local have = plans[id]
    if tonumber(ts) and tonumber(ts) > ((type(have) == "table" and have.ts) or 0) then behind = true end
  end
  if Behind(Notes(), d.dn) or Behind(Externals(), d.dx) then behind = true end
  if behind then C_Timer.After(math.random(2, 6), function() SendDigest() end) end
  C_Timer.After(1 + math.random() * 4, function()
    local batch = {}
    for id, plan in pairs(Plans() or {}) do
      if type(plan) == "table" and IsInt(plan.ts) and plan.ts > (tonumber(d.d[id]) or 0) and (seen[id] or 0) < plan.ts then
        seen[id] = plan.ts
        batch[#batch + 1] = plan
        if #batch == 3 then
          Send("ROSP", { p = batch })
          batch = {}
        end
      end
    end
    if #batch > 0 then Send("ROSP", { p = batch }) end
    -- the notes and the externals the other is behind on
    SendNewer(Notes(), d.dn, "n:", "ROSN", "n")
    SendNewer(Externals(), d.dx, "x:", "ROSX", "x")
  end)
end

function GROUP.ROSN(d, sender)
  if FromOfficer(sender) then Take(Notes(), d.n, "n:", ValidNote) end
end

function GROUP.ROSX(d, sender)
  if FromOfficer(sender) then Take(Externals(), d.x, "x:", ValidExternal) end
end

function GROUP.ROSP(d, sender)
  if not FromOfficer(sender) or type(d.p) ~= "table" then return end
  local plans = Plans()
  if not plans then return end
  local taken = false
  for _, raw in ipairs(d.p) do
    local plan = RP.Validate(raw)
    if plan and ns.Roster.IsOfficer(plan.by) then
      seen[plan.id] = math.max(seen[plan.id] or 0, plan.ts)
      local have = plans[plan.id]
      if not (type(have) == "table" and IsInt(have.ts) and have.ts >= plan.ts) then
        plans[plan.id] = plan
        taken = true
      end
    end
  end
  if taken then ns.Fire("ROSTERPLAN") end
end

-- in the game -----------------------------------------------------------------------------------------

-- Invites the planned (not the bench) who are online. Returns how many are invited, how many are offline.
function RP.Invite(id)
  local plan = RP.Get(id)
  if not plan then return 0, 0 end
  local names, offline = {}, 0
  for _, e in ipairs(plan.s) do
    local m = ns.Roster.Find(e[2])
    if m and not m.online then offline = offline + 1 else names[#names + 1] = e[2] end
  end
  return ns.GameRaidGroups.InviteNames(names), offline
end

-- Starts the DKP raid for a line-up (Game/DKP.lua StartRaid) in the plan's DKP pool (RP.PoolOf). The raid's DKP go to everyone of the guild in the group (the line-up
-- decides who comes, not the raid group's member list). With soft reserves and a list before the raid
-- for the line-up (Game/SoftResPre.lua) and none running, the loot master takes the list over.
-- loot: with the loot system "both", "dkp", "sr" or "lc" (Game/DKP.lua StartRaid), else the line-up's own (plan.loot).
-- Returns true, or false and why.
function RP.StartRaid(id, loot)
  local plan = RP.Get(id)
  if not plan then return false, "none" end
  local DKP = ns.GameDKP
  if not DKP.CanEdit() then return false, "rights" end
  if DKP.Raid() then return false, "running" end
  local pool = RP.PoolOf(plan)
  if pool == "" then pool = nil end
  if not DKP.StartRaid(pool, plan.name, loot or plan.loot, plan.opts) then return false, "rights" end
  local raid = DKP.Raid()
  if raid then raid.plan = plan.id end
  local list = ns.GameSRPre and ns.GameSRPre.ForPlan(plan.id)
  if list and DKP.LootMode() == "sr" and not ns.GameSR.State() then
    local ok, why = ns.GameSRPre.ToLive(list.id)
    if not ok and why then ns.Print(ns.L["RES_ERR_" .. tostring(why):upper()] or tostring(why)) end
  end
  return true
end

-- Moves the raid's members into the groups of the plan, one change at a time (the game answers each with
-- a roster update). Needs the raid lead or an assistant. Returns false and why when it cannot start.
local arranging
function RP.Arrange(id)
  local plan = RP.Get(id)
  if not plan then return false, "none" end
  if not (IsInRaid and IsInRaid()) then return false, "raid" end
  if not ((UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))) then
    return false, "lead"
  end
  if InCombatLockdown() then return false, "combat" end
  local want = {}
  for _, e in ipairs(plan.s) do want[ns.Names.Key(e[2])] = math.floor((e[1] - 1) / 5) + 1 end
  local setGroup = rawget(_G, "SetRaidSubgroup")
  local swap = rawget(_G, "SwapRaidSubgroup")
  if not setGroup or not swap then return false, "api" end
  local function Step()
    local cur, count = {}, {}
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers()) or 0 do
      local name, _, sub = GetRaidRosterInfo(i)
      if name and not ns.AnySecret(name) then
        cur[i] = { key = ns.Names.Key(ns.Names.Normalize(name)), g = sub }
        count[sub] = (count[sub] or 0) + 1
      end
    end
    for i, c in pairs(cur) do
      local g = want[c.key]
      if g and g ~= c.g then
        if (count[g] or 0) < 5 then
          pcall(setGroup, i, g)
          return true
        end
        for j, o in pairs(cur) do
          if o.g == g and want[o.key] ~= g then
            pcall(swap, i, j)
            return true
          end
        end
      end
    end
    return false
  end
  if arranging then arranging:Cancel() end
  local steps = 0
  arranging = C_Timer.NewTicker(0.4, function(self)
    steps = steps + 1
    local ok, moved = pcall(Step)
    if not ok or not moved or steps >= 80 or InCombatLockdown() then
      self:Cancel()
      arranging = nil
      ns.Print(ns.L.ROS_ARRANGED)
    end
  end)
  return true
end

local frame = ns.CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function()
  C_Timer.After(25, function() SendDigest(true) end)
  C_Timer.NewTicker(DIGEST_EVERY, function() SendDigest() end)
end)
