-- Loot council (Game/LootCouncil.lua), before the raid: rosters, the council's class priorities and the
-- players' wish lists, per roster, for the raids of Core/LootTables.lua. The view: UI/LootWish.lua (the
-- Lootcouncil tab); the windows of the raid show them (UI/LootCouncil.lua, UI/DKPWindows.lua).
--   Roster: a named group of players (Roster A, Roster B ...) with how many wishes each may make per raid;
--     line-ups of the raid planner (Game/RosterPlan.lua, by their id) belong to a roster, so a raid started
--     from one of them uses that roster's priorities and wishes. No members: everyone may wish.
--   Prio: per roster and item, the classes (and talent trees) in their order, set by the council.
--   Wish: per roster, raid and character, the items wished for, the most wanted first.
-- Guild data, kept with the DKP data in data.lcouncil and shared with the whole guild like the council's
-- priority list (summary digest, then records; nothing from before the loot council's wipe is taken):
--   rosters = { [k] = { k, ts, by, n = name, max = 1..20, m = { "Name", ... }, pl = { plan id, ... }, deleted } }
--   lprio   = { ["<roster>#<itemID>"] = { k, ts, by, l = { { classFile, tree 0..3 (0: any) }, ... }, deleted } }
--   wishes  = { ["<roster>#<raid>#<name key>"] = { k, ts, by = the character, i = { itemID, ... } } }
--   wopt    = { ts, by, pv = "all"|"council", wv = "council"|"all", lock = true|nil }   the officers' options
--   GUILD: DSUM lrs, lrp, lws = { t, n }, lwo = ts; DLRS { r = { Roster } }, DLRP { p = { Prio } },
--          DLWS { w = { Wish } }, DLWO { o = wopt }
-- Rosters and options are taken from officers, priorities from the council, a wish list from its character
-- only (the name in its key). Who sees what (pv, wv) is a matter of the view: the data reaches everyone.
local _, ns = ...

local LW = {}
ns.GameLW = LW

LW.MAX_DEFAULT = 5
LW.MAX_TOP = 20
LW.PRIO_MAX = 9
local MEMBERS = 80
local PLANS = 20

local CLASS_OK = {}
for _, classFile in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
  CLASS_OK[classFile] = true
end
LW.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function Text(s, max)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
  if s == "" then return nil end
  return s:sub(1, max or 40)
end
local function G() return ns.GameDKP end
local function Cut(ts, data)
  local cut = G().LCWipe(data or G().RealData())
  return cut ~= nil and (tonumber(ts) or 0) <= cut
end
local function Stamp(old)
  local cut = G().LCWipe(G().RealData()) or 0
  return math.max(ns.Now(), (type(old) == "table" and tonumber(old.ts) or 0) + 1, cut + 1)
end
local function Changed()
  G().Changed()
  ns.Fire("LC")
end

local function Store(data)
  if not data then return nil end
  if type(data.lcouncil) ~= "table" then data.lcouncil = {} end
  local c = data.lcouncil
  for _, field in ipairs({ "rosters", "lprio", "wishes", "wlog" }) do
    if type(c[field]) ~= "table" then c[field] = {} end
  end
  return c
end
local function Real() return Store(G().RealData()) end
local function Shown() return Store(G().Data()) end
-- a table of the shown data ({} when there is none)
local function Part(field)
  local c = Shown()
  return c and c[field] or {}
end

-- validation ------------------------------------------------------------------------------------------

local function Head(raw, keyMax)
  if type(raw) ~= "table" then return nil end
  local k, by = Text(raw.k, keyMax), Text(raw.by, 60)
  if not k or not by or not IsInt(raw.ts) or raw.ts > ns.Now() + 86400 then return nil end
  return { k = k, ts = raw.ts, by = by }
end

local function Names(raw, most)
  local out, seen = {}, {}
  for _, n in ipairs(type(raw) == "table" and raw or {}) do
    local name = Text(n, 60)
    local key = name and ns.Names.Key(name)
    if key and not seen[key] and #out < most then
      seen[key] = true
      out[#out + 1] = name
    end
  end
  return out
end

function LW.ValidRoster(raw)
  local r = Head(raw, 40)
  if not r then return nil end
  if raw.deleted then r.deleted = true return r end
  r.n = Text(raw.n, 24) or "Roster"
  r.max = IsInt(raw.max) and math.max(1, math.min(LW.MAX_TOP, raw.max)) or LW.MAX_DEFAULT
  r.m = Names(raw.m, MEMBERS)
  r.pl = Names(raw.pl, PLANS)
  r.lk = IsInt(raw.lk) and raw.lk > 0 and raw.lk or nil
  return r
end

function LW.ValidPrio(raw)
  local p = Head(raw, 60)
  if not p or not p.k:match("^[^#]+#%d+$") then return nil end
  if raw.deleted then p.deleted = true return p end
  p.l = {}
  local seen = {}
  for _, e in ipairs(type(raw.l) == "table" and raw.l or {}) do
    local c, t = type(e) == "table" and e[1], type(e) == "table" and e[2]
    if CLASS_OK[c] and IsInt(t) and t >= 0 and t <= 3 and not seen[c .. t] and #p.l < LW.PRIO_MAX then
      seen[c .. t] = true
      p.l[#p.l + 1] = { c, t }
    end
  end
  if #p.l == 0 then p.deleted = true end
  return p
end

function LW.ValidWish(raw)
  local w = Head(raw, 140)
  if not w then return nil end
  -- (the list of the character in its key only)
  local owner = w.k:match("^[^#]+#[^#]+#(.+)$")
  if not owner or owner ~= ns.Names.Key(w.by) then return nil end
  w.i = {}
  local seen = {}
  for _, id in ipairs(type(raw.i) == "table" and raw.i or {}) do
    if IsInt(id) and id > 0 and not seen[id] and #w.i < LW.MAX_TOP then
      seen[id] = true
      w.i[#w.i + 1] = id
    end
  end
  return w
end

function LW.ValidOptions(raw)
  if type(raw) ~= "table" then return nil end
  local by = Text(raw.by, 60)
  if not by or not IsInt(raw.ts) or raw.ts > ns.Now() + 86400 then return nil end
  return { ts = raw.ts, by = by, pv = raw.pv == "council" and "council" or "all",
    wv = raw.wv == "all" and "all" or "council", lock = raw.lock ~= false }
end

-- reading ---------------------------------------------------------------------------------------------

function LW.Options()
  local c = Shown()
  return c and type(c.wopt) == "table" and c.wopt or { pv = "all", wv = "council", lock = true }
end

-- the rosters, by name: { Roster, ... }
function LW.Rosters()
  local out = {}
  for _, r in pairs(Part("rosters")) do
    if type(r) == "table" and not r.deleted then out[#out + 1] = r end
  end
  table.sort(out, function(a, b)
    if a.n:lower() ~= b.n:lower() then return a.n:lower() < b.n:lower() end
    return a.k < b.k
  end)
  return out
end

function LW.Roster(k)
  local r = k and Part("rosters")[k]
  if type(r) ~= "table" or r.deleted then return nil end
  return r
end

-- The players of a roster's line-ups (their places and bench; the drafts only officers see): { [name key] = name }
local function PlanPlayers(r)
  local out = {}
  for _, id in ipairs(r and r.pl or {}) do
    local plan = ns.RosterPlan and ns.RosterPlan.Get(id)
    if plan then
      for _, e in ipairs(plan.s or {}) do if type(e[2]) == "string" then out[ns.Names.Key(e[2])] = e[2] end end
      for _, n in ipairs(plan.b or {}) do if type(n) == "string" then out[ns.Names.Key(n)] = n end end
    end
  end
  return out
end

-- The members of a roster: the ones added by hand, then the players of its line-ups (live: who joins a line-up
-- is in), by name: { { name, plan = true for a line-up's }, ... }
function LW.Members(r)
  local out, seen = {}, {}
  for _, n in ipairs(r and r.m or {}) do
    seen[ns.Names.Key(n)] = true
    out[#out + 1] = { name = n }
  end
  for key, n in pairs(PlanPlayers(r)) do
    if not seen[key] then out[#out + 1] = { name = n, plan = true } end
  end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  return out
end

-- whether name is in the roster: added by hand or in one of its line-ups; a roster with neither takes everyone
function LW.IsMember(r, name)
  if not r then return false end
  for _, n in ipairs(r.m) do if ns.Names.Same(n, name) then return true end end
  local plan = PlanPlayers(r)
  if plan[ns.Names.Key(name)] then return true end
  return #r.m == 0 and next(plan) == nil
end

-- the rosters name may wish in
function LW.RostersOf(name)
  local out = {}
  for _, r in ipairs(LW.Rosters()) do if LW.IsMember(r, name) then out[#out + 1] = r end end
  return out
end

-- the roster a line-up of the raid planner belongs to, nil when none
function LW.RosterOfPlan(planId)
  if type(planId) ~= "string" then return nil end
  for _, r in ipairs(LW.Rosters()) do
    for _, id in ipairs(r.pl) do if id == planId then return r end end
  end
  return nil
end

-- The roster of the running raid: the one the loot master picked (raid.ro), else of the line-up it was
-- started from (raid.plan), else of the raid group whose DKP pool it books in, else the only roster there is;
-- nil when none
function LW.RaidRoster()
  local raid = G().Raid()
  if not raid then return nil end
  local r = LW.Roster(raid.ro) or LW.RosterOfPlan(raid.plan) or LW.RosterOfPlan(raid.group)
  if not r then
    local all = LW.Rosters()
    if #all == 1 then r = all[1] end
  end
  return r and r.k or nil
end

-- the loot master: the running raid's roster (nil: as the raid planner says)
function LW.SetRaidRoster(k)
  local raid = G().Raid()
  if not raid then return nil, "noraid" end
  if not G().CanEdit() then return nil, "rights" end
  raid.ro = k and LW.Roster(k) and k or nil
  if ns.GameLC.SetOpenRoster then ns.GameLC.SetOpenRoster(LW.RaidRoster()) end
  Changed()
  return true
end

-- The roster of an item up for the council: the one the loot master sent, else of its line-up
function LW.ItemRoster(item)
  if not item then return nil end
  local r = (item.ro and LW.Roster(item.ro)) or LW.RosterOfPlan(item.plan)
  return r
end

local function PrioKey(rk, id) return rk .. "#" .. id end
local function WishKey(rk, raidKey, name) return rk .. "#" .. raidKey .. "#" .. ns.Names.Key(name) end

-- the council's priority of an item in a roster: { k, ts, by, l } or nil
function LW.Prio(rk, id)
  local p = rk and IsInt(id) and Part("lprio")[PrioKey(rk, id)]
  if type(p) ~= "table" or p.deleted then return nil end
  return p
end

-- a character's wish list in a roster and raid: { itemID, ... } (the most wanted first)
function LW.Wish(rk, raidKey, name)
  local w = rk and raidKey and name and Part("wishes")[WishKey(rk, raidKey, name)]
  return type(w) == "table" and w.i or {}
end

-- Who wishes for an item in a roster: { { name, rank }, ... } by rank, then name
function LW.Wishers(rk, id)
  local out = {}
  if not rk or not IsInt(id) then return out end
  local raidKey = ns.LootTables.Where(id)
  local prefix = rk .. "#" .. (raidKey or "") .. "#"
  for k, w in pairs(Part("wishes")) do
    if type(w) == "table" and k:sub(1, #prefix) == prefix then
      for rank, have in ipairs(w.i or {}) do
        -- (got it since wishing for it: not wished for any more, Got)
        if have == id and not LW.GotSinceWish(rk, id, w.by) then out[#out + 1] = { name = w.by, rank = rank } end
      end
    end
  end
  table.sort(out, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.name < b.name
  end)
  return out
end

-- The class of a character and its talent tree (1..3) as UnbrokenGM knows it (Game/Gear.lua), tree nil when
-- unknown; class nil for someone not in the guild
function LW.SpecOf(name)
  local m = ns.Roster.Find(name)
  if not m then return nil end
  local guild = ns.GuildData()
  local tal = guild and type(guild.talents) == "table" and guild.talents[m.key] or nil
  local rec = guild and type(guild.gear) == "table" and guild.gear[m.key] or nil
  local tree
  if ns.GameGear and ns.GameGear.SpecFor then
    local ok, _, t = pcall(ns.GameGear.SpecFor, m, rec, type(tal) == "table" and tal or nil)
    if ok and IsInt(t) then tree = t end
  end
  return m.classFile, tree
end

-- The place of a character's class (and tree) in a priority: 1.., nil when not on it. A tree not known
-- matches any entry of the class.
function LW.PrioRank(p, name)
  if not p then return nil end
  local classFile, tree = LW.SpecOf(name)
  if not classFile then return nil end
  for i, e in ipairs(p.l) do
    if e[1] == classFile and (e[2] == 0 or not tree or e[2] == tree) then return i end
  end
  return nil
end

-- what the player may see
function LW.SeesPrio() return LW.Options().pv ~= "council" or ns.GameLC.CanVote() end
function LW.SeesWishes() return LW.Options().wv == "all" or ns.GameLC.CanVote() end

-- Whether a roster's wishes and priorities are closed now, and why: "roster" (an officer locked it, for
-- everyone) or "raid" (its raid runs; the officers' option, on unless turned off)
function LW.Locked(rk)
  local r = LW.Roster(rk)
  if not r then return false end
  if r.lk then return true, "roster" end
  if LW.Options().lock ~= false and LW.RaidRoster() == rk then return true, "raid" end
  return false
end

-- a class (and tree) as text: "Warrior", "Warrior · Fury"
-- the talent trees' icons (the talent window's tabs, in tab order)
LW.TREE_ICON = {
  WARRIOR = { "Ability_Warrior_SavageBlow", "Ability_Warrior_InnerRage", "INV_Shield_06" },
  PALADIN = { "Spell_Holy_HolyBolt", "Spell_Holy_DevotionAura", "Spell_Holy_AuraOfLight" },
  HUNTER = { "Ability_Hunter_BeastTaming", "Ability_Marksmanship", "Ability_Hunter_SwiftStrike" },
  ROGUE = { "Ability_Rogue_Eviscerate", "Ability_BackStab", "Ability_Stealth" },
  PRIEST = { "Spell_Holy_WordFortitude", "Spell_Holy_HolyBolt", "Spell_Shadow_ShadowWordPain" },
  SHAMAN = { "Spell_Nature_Lightning", "Spell_Nature_LightningShield", "Spell_Nature_MagicImmunity" },
  MAGE = { "Spell_Holy_MagicalSentry", "Spell_Fire_FireBolt02", "Spell_Frost_FrostBolt02" },
  WARLOCK = { "Spell_Shadow_DeathCoil", "Spell_Shadow_Metamorphosis", "Spell_Shadow_RainOfFire" },
  DRUID = { "Spell_Nature_StarFall", "Ability_Racial_BearForm", "Spell_Nature_HealingTouch" },
}

-- An icon in a text: the tree's, or (tree nil or 0) the class's; size in points
function LW.Icon(classFile, tree, size)
  size = size or 14
  local icons = LW.TREE_ICON[classFile]
  if tree and tree > 0 and icons and icons[tree] then
    return ("|TInterface\\Icons\\%s:%d:%d|t"):format(icons[tree], size, size)
  end
  local coords = rawget(_G, "CLASS_ICON_TCOORDS") and CLASS_ICON_TCOORDS[classFile]
  if not coords then return "" end
  return ("|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:%d:%d:0:0:256:256:%d:%d:%d:%d|t"):format(size, size,
    coords[1] * 256, coords[2] * 256, coords[3] * 256, coords[4] * 256)
end

-- A class (and tree) as text: "Warrior", "Warrior · Fury"; colored: in the class color; icon: the tree's
-- (or the class's) icon before it
function LW.ClassText(classFile, tree, colored, icon)
  local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
  local text = names and names[classFile] or classFile
  if tree and tree > 0 then text = text .. " · " .. ns.L["LW_TREE_" .. classFile .. "_" .. tree] end
  if colored then
    local c = rawget(_G, "RAID_CLASS_COLORS") and RAID_CLASS_COLORS[classFile]
    if c then text = ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, text) end
  end
  if icon then text = LW.Icon(classFile, tree) .. " " .. text end
  return text
end

-- a priority as one line: "1. Warrior · Fury  2. Rogue"
function LW.PrioText(p)
  if not p then return "" end
  local parts = {}
  for i, e in ipairs(p.l) do parts[i] = "|cff9a917f" .. i .. ".|r " .. LW.ClassText(e[1], e[2], true, true) end
  return table.concat(parts, "  ")
end

-- sending ---------------------------------------------------------------------------------------------

local TABLES -- (below)
local function SendRecords(t, list) G().Send(t.msg, { [t.slot] = list }, "GUILD") end
local function SendOptions(o) G().Send("DLWO", { o = o }, "GUILD") end

local function Put(t, rec)
  local c = Real()
  c[t.field][rec.k] = rec
  Changed()
  SendRecords(t, { rec })
  return rec
end

-- writing: officers -----------------------------------------------------------------------------------

local function Officer() return G().CanEdit() and not G().demo end

local function SaveRoster(fields)
  local c = Real()
  if not c or not Officer() then return nil, "rights" end
  local old = c.rosters[fields.k]
  local raw = { k = fields.k, ts = Stamp(old), by = ns.PlayerName(), n = fields.n, max = fields.max, m = fields.m,
    pl = fields.pl, lk = fields.lk, deleted = fields.deleted }
  local r = LW.ValidRoster(raw)
  if not r then return nil, "invalid" end
  return Put(TABLES.rosters, r)
end

local function Copy(r)
  local m, pl = {}, {}
  for i, n in ipairs(r.m) do m[i] = n end
  for i, n in ipairs(r.pl) do pl[i] = n end
  return { k = r.k, n = r.n, max = r.max, m = m, pl = pl, lk = r.lk }
end

-- a new roster, named name (when free) or after the next letter (Roster A, Roster B ...); ok, why, its key
function LW.NewRoster(wanted)
  local used = {}
  for _, r in ipairs(LW.Rosters()) do used[r.n] = true end
  local name = "Roster"
  wanted = type(wanted) == "string" and wanted:sub(1, 24) or ""
  if wanted ~= "" and not used[wanted] then
    name = wanted
  else
    for i = 0, 25 do
      local n = "Roster " .. string.char(65 + i)
      if not used[n] then name = n break end
    end
  end
  local k = ("r%x%d"):format(ns.Now(), math.random(10, 99))
  local ok, why = SaveRoster({ k = k, n = name, max = LW.MAX_DEFAULT, m = {}, pl = {} })
  return ok, why, k
end

-- change(copy) on a copy of a roster, then saved
function LW.ChangeRoster(k, change)
  local r = LW.Roster(k)
  if not r then return nil, "none" end
  local copy = Copy(r)
  change(copy)
  return SaveRoster(copy)
end

function LW.DeleteRoster(k)
  if not LW.Roster(k) then return nil, "none" end
  local done, why = SaveRoster({ k = k, deleted = true })
  if done then LW.Purge(Real(), k) end
  return done, why
end

-- officers: closes the roster's wishes and priorities for everyone (on) or opens them again
function LW.SetLock(k, on)
  return LW.ChangeRoster(k, function(r) r.lk = on and Stamp(LW.Roster(k)) or nil end)
end

function LW.SetMax(k, n) return LW.ChangeRoster(k, function(r) r.max = n end) end
function LW.Rename(k, name) return LW.ChangeRoster(k, function(r) r.n = name end) end

function LW.AddMember(k, name)
  name = ns.Names.Normalize((tostring(name or ""):gsub("[|%c]", "")))
  if name == "" then return nil, "name" end
  local m = ns.Roster.Find(name)
  if m then name = m.name end
  return LW.ChangeRoster(k, function(r)
    for _, n in ipairs(r.m) do if ns.Names.Same(n, name) then return end end
    r.m[#r.m + 1] = name
  end)
end

function LW.RemoveMember(k, name)
  return LW.ChangeRoster(k, function(r)
    for i, n in ipairs(r.m) do if ns.Names.Same(n, name) then table.remove(r.m, i) return end end
  end)
end

-- A line-up of the raid planner goes to roster k (nil: to none); it leaves any other roster
function LW.SetPlanRoster(planId, k)
  if type(planId) ~= "string" or not Officer() then return nil, "rights" end
  for _, r in ipairs(LW.Rosters()) do
    local at
    for i, id in ipairs(r.pl) do if id == planId then at = i end end
    if at and r.k ~= k then LW.ChangeRoster(r.k, function(copy) table.remove(copy.pl, at) end) end
  end
  if k then
    return LW.ChangeRoster(k, function(copy)
      for _, id in ipairs(copy.pl) do if id == planId then return end end
      copy.pl[#copy.pl + 1] = planId
    end)
  end
  return true
end

function LW.SetOption(key, value)
  local c = Real()
  if not c or not Officer() then return nil, "rights" end
  local o = LW.Options()
  local raw = { ts = Stamp(c.wopt), by = ns.PlayerName(), pv = o.pv, wv = o.wv, lock = o.lock }
  raw[key] = value
  local opts = LW.ValidOptions(raw)
  c.wopt = opts
  Changed()
  SendOptions(opts)
  return opts
end

-- the log ---------------------------------------------------------------------------------------------
-- Every change of a wish list or a priority leaves entries, shared like the rest:
--   wlog = { ["<name key>-<ts>-<n>"] = { k, ts, by, r = roster, a = "add"|"del"|"move"|"prio", i = itemID,
--            p = place (add, move), d = raid key (wishes), l = the new order (prio; empty: removed) } }
-- An entry is taken from its writer only (the name in its key; a priority's from the council). The newest
-- LOG_MAX entries are kept, none older than LOG_DAYS.
LW.LOG_MAX = 1000
LW.LOG_DAYS = 120
local ACTION_OK = { add = true, del = true, move = true, prio = true }

local function PrioList(raw)
  local out, seen = {}, {}
  for _, e in ipairs(type(raw) == "table" and raw or {}) do
    local c, t = type(e) == "table" and e[1], type(e) == "table" and e[2]
    if CLASS_OK[c] and IsInt(t) and t >= 0 and t <= 3 and not seen[c .. t] and #out < LW.PRIO_MAX then
      seen[c .. t] = true
      out[#out + 1] = { c, t }
    end
  end
  return out
end

function LW.ValidLog(raw)
  local e = Head(raw, 90)
  if not e then return nil end
  local owner = e.k:match("^(.+)%-%d+%-%d+$")
  if not owner or owner ~= ns.Names.Key(e.by) then return nil end
  e.r = Text(raw.r, 40)
  e.a = ACTION_OK[raw.a] and raw.a or nil
  e.i = IsInt(raw.i) and raw.i > 0 and raw.i or nil
  if not e.r or not e.a or not e.i then return nil end
  e.p = IsInt(raw.p) and raw.p >= 1 and raw.p <= LW.MAX_TOP and raw.p or nil
  e.d = Text(raw.d, 8)
  if e.a == "prio" then e.l = PrioList(raw.l) end
  return e
end

-- drops the entries beyond LOG_MAX and older than LOG_DAYS
local function PruneLog(c)
  local list = {}
  local oldest = ns.Now() - LW.LOG_DAYS * 86400
  for k, e in pairs(c.wlog) do
    if type(e) ~= "table" or not IsInt(e.ts) or e.ts < oldest then c.wlog[k] = nil else list[#list + 1] = e end
  end
  if #list <= LW.LOG_MAX then return end
  table.sort(list, function(a, b) return a.ts > b.ts end)
  for i = LW.LOG_MAX + 1, #list do c.wlog[list[i].k] = nil end
end

local logCount = 0
-- writes entries ({ { a, i, p, d, l }, ... }) for roster rk and sends them
local function Log(rk, entries)
  local c = Real()
  if not c or #entries == 0 then return end
  local me = ns.PlayerName()
  local now = ns.Now()
  local out = {}
  for _, e in ipairs(entries) do
    logCount = logCount + 1
    local rec = LW.ValidLog({ k = ns.Names.Key(me) .. "-" .. now .. "-" .. logCount, ts = now, by = me, r = rk,
      a = e.a, i = e.i, p = e.p, d = e.d, l = e.l })
    if rec then
      c.wlog[rec.k] = rec
      out[#out + 1] = rec
    end
  end
  PruneLog(c)
  for i = 1, #out, 12 do
    local batch = {}
    for j = i, math.min(#out, i + 11) do batch[#batch + 1] = out[j] end
    G().Send("DLWL", { l = batch }, "GUILD")
  end
end

-- The entries between an old and a new wish list
local function WishDiff(old, new, raidKey)
  local was, now = {}, {}
  for i, id in ipairs(old) do was[id] = i end
  for i, id in ipairs(new) do now[id] = i end
  local out = {}
  for i, id in ipairs(new) do
    if not was[id] then out[#out + 1] = { a = "add", i = id, p = i, d = raidKey }
    elseif was[id] ~= i then out[#out + 1] = { a = "move", i = id, p = i, d = raidKey } end
  end
  for _, id in ipairs(old) do
    if not now[id] then out[#out + 1] = { a = "del", i = id, d = raidKey } end
  end
  -- (one item moved pushes the others one place: only the one moved the farthest; an add or a removal
  -- pushes the rest: no moves then)
  local changed, keep = false, nil
  for _, e in ipairs(out) do
    if e.a ~= "move" then
      changed = true
    elseif not keep or math.abs(was[e.i] - e.p) > math.abs(was[keep.i] - keep.p) then
      keep = e
    end
  end
  local final = {}
  for _, e in ipairs(out) do
    if e.a ~= "move" or (not changed and e == keep) then final[#final + 1] = e end
  end
  return final
end

-- The log of a roster, newest first, what the player may see: { entry, ... }
function LW.Log(rk)
  local out = {}
  local seesPrio, seesWishes = LW.SeesPrio(), LW.SeesWishes()
  local me = ns.PlayerName()
  for _, e in pairs(Part("wlog")) do
    if type(e) == "table" and e.r == rk then
      local ok = e.a == "prio" and seesPrio or (e.a ~= "prio" and (seesWishes or ns.Names.Same(e.by, me)))
      if ok then out[#out + 1] = e end
    end
  end
  table.sort(out, function(a, b)
    if a.ts ~= b.ts then return a.ts > b.ts end
    return a.k > b.k
  end)
  return out
end

-- When name put an item on their wish list (the latest "add" of the log), nil when unknown
function LW.WishedSince(rk, id, name)
  local best
  for _, e in pairs(Part("wlog")) do
    if type(e) == "table" and e.a == "add" and e.r == rk and e.i == id and ns.Names.Same(e.by, name) then
      if not best or e.ts > best then best = e.ts end
    end
  end
  return best
end

-- writing: the council and the players ----------------------------------------------------------------

-- the council: an item's priority in a roster (list: { { classFile, tree }, ... }; empty: none)
function LW.SetPrio(rk, id, list)
  local c = Real()
  if not c or not ns.GameLC.CanVote() or G().demo then return nil, "rights" end
  if not LW.Roster(rk) or not IsInt(id) then return nil, "none" end
  if LW.Locked(rk) then return nil, "locked" end
  local k = PrioKey(rk, id)
  local p = LW.ValidPrio({ k = k, ts = Stamp(c.lprio[k]), by = ns.PlayerName(), l = list })
  if not p then return nil, "invalid" end
  local done = Put(TABLES.lprio, p)
  Log(rk, { { a = "prio", i = id, l = p.l or {} } })
  return done
end

-- change(list) on a copy of the priority's list, then saved
function LW.ChangePrio(rk, id, change)
  local p = LW.Prio(rk, id)
  local list = {}
  for i, e in ipairs(p and p.l or {}) do list[i] = { e[1], e[2] } end
  change(list)
  return LW.SetPrio(rk, id, list)
end

-- the player's wish list in a roster and raid (ids: the most wanted first)
function LW.SetWish(rk, raidKey, ids)
  local c = Real()
  if not c or G().demo then return nil, "rights" end
  local r = LW.Roster(rk)
  local me = ns.PlayerName()
  if not r or not ns.LootTables.Raid(raidKey) then return nil, "none" end
  if not LW.IsMember(r, me) then return nil, "member" end
  if LW.Locked(rk) then return nil, "locked" end
  local list = {}
  for _, id in ipairs(ids or {}) do
    if #list < r.max and ns.LootTables.Where(id) == raidKey then list[#list + 1] = id end
  end
  local k = WishKey(rk, raidKey, me)
  local old = type(c.wishes[k]) == "table" and c.wishes[k].i or {}
  local w = LW.ValidWish({ k = k, ts = Stamp(c.wishes[k]), by = me, i = list })
  if not w then return nil, "invalid" end
  local diff = WishDiff(old, w.i, raidKey)
  if #diff == 0 then return w end
  local done = Put(TABLES.wishes, w)
  Log(rk, diff)
  return done
end

-- change(list) on a copy of the player's wish list, then saved
function LW.ChangeWish(rk, raidKey, change)
  local list = {}
  for i, id in ipairs(LW.Wish(rk, raidKey, ns.PlayerName())) do list[i] = id end
  change(list)
  return LW.SetWish(rk, raidKey, list)
end

-- sync ------------------------------------------------------------------------------------------------

local function MayWrite(t, rec, c)
  if t.field == "rosters" then return ns.Roster.IsOfficer(rec.by) == true end
  -- a locked roster (an officer's lock): nothing written after it is taken
  local rk = t.field == "wlog" and rec.r or rec.k:match("^([^#]+)#")
  local r = rk and c.rosters[rk]
  if type(r) == "table" and r.deleted then return false end
  if type(r) == "table" and IsInt(r.lk) and rec.ts > r.lk then return false end
  if t.field == "lprio" or (t.field == "wlog" and rec.a == "prio") then return ns.GameLC.IsCouncil(rec.by) end
  return true -- (a wish list or its log: its character, checked by ValidWish, ValidLog)
end

TABLES = {
  rosters = { field = "rosters", msg = "DLRS", slot = "r", sum = "lrs", valid = LW.ValidRoster, batch = 2 },
  lprio = { field = "lprio", msg = "DLRP", slot = "p", sum = "lrp", valid = LW.ValidPrio, batch = 10 },
  wishes = { field = "wishes", msg = "DLWS", slot = "w", sum = "lws", valid = LW.ValidWish, batch = 6 },
  wlog = { field = "wlog", msg = "DLWL", slot = "l", sum = "lwl", valid = LW.ValidLog, batch = 12 },
}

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

table.insert(G().summaryParts, function(summary, data)
  local c = Store(data)
  for _, t in pairs(TABLES) do
    local ts, n = Digest(c[t.field])
    summary[t.sum] = { t = ts, n = n }
  end
  summary.lwo = type(c.wopt) == "table" and c.wopt.ts or 0
end)

local lastOffer = {}

table.insert(G().summaryReaders, function(d)
  local c = Real()
  if not c then return end
  local ask = false
  for _, t in pairs(TABLES) do
    local mt, mn = Digest(c[t.field])
    local p = type(d[t.sum]) == "table" and d[t.sum] or {}
    local tt, tn = tonumber(p.t) or 0, tonumber(p.n) or 0
    if not (mt == tt and mn == tn) then
      if tt > mt or (tt == mt and tn > mn) then
        ask = true
      elseif GetTime() - (lastOffer[t.field] or -math.huge) >= 20 then
        lastOffer[t.field] = GetTime()
        C_Timer.After(1 + math.random() * 4, function()
          local now = Real()
          if not now then return end
          local batch = {}
          for _, rec in pairs(now[t.field]) do
            if type(rec) == "table" and IsInt(rec.ts) and (rec.ts > tt or mt == tt) then
              batch[#batch + 1] = rec
              if #batch == t.batch then
                SendRecords(t, batch)
                batch = {}
              end
            end
          end
          if #batch > 0 then SendRecords(t, batch) end
        end)
      end
    end
  end
  local mine = type(c.wopt) == "table" and c.wopt.ts or 0
  local theirs = tonumber(d.lwo) or 0
  if theirs > mine then
    ask = true
  elseif mine > theirs and GetTime() - (lastOffer.wopt or -math.huge) >= 20 then
    lastOffer.wopt = GetTime()
    C_Timer.After(1 + math.random() * 4, function()
      local now = Real()
      if now and now.wopt then SendOptions(now.wopt) end
    end)
  end
  if ask then C_Timer.After(math.random(2, 6), function() G().SendSummary() end) end
end)

for _, t in pairs(TABLES) do
  G().SYNC[t.msg] = function(d)
    local c = Real()
    local list = c and type(d[t.slot]) == "table" and d[t.slot]
    if not list then return end
    local taken = false
    for i, raw in ipairs(list) do
      if i > 40 then break end
      local rec = t.valid(raw)
      local have = rec and c[t.field][rec.k]
      if rec and MayWrite(t, rec, c) and not Cut(rec.ts) and not LW.Stale(t.field, rec, ns.Now())
        and not (type(have) == "table" and IsInt(have.ts) and have.ts >= rec.ts) then
        c[t.field][rec.k] = rec
        taken = true
        if t.field == "rosters" and rec.deleted then LW.Purge(c, rec.k) end
      end
    end
    if taken then 
      if t.field == "wlog" then PruneLog(c) end
      Changed()
    end
  end
end

G().SYNC.DLWO = function(d)
  local c = Real()
  local o = c and LW.ValidOptions(d.o)
  if not o or not ns.Roster.IsOfficer(o.by) or Cut(o.ts) then return end
  if type(c.wopt) == "table" and IsInt(c.wopt.ts) and c.wopt.ts >= o.ts then return end
  c.wopt = o
  Changed()
end

-- items given, rosters deleted ----------------------------------------------------------------------------

-- When name got item id last (the loot council's or a DKP award in the ledger, not undone, not disenchanted
-- nor kept by the loot master; LC.History), nil when not in the last LOG_DAYS
local gotCache
function LW.Got(name, id)
  if not gotCache then
    gotCache = {}
    for _, e in ipairs(ns.GameLC.History(LW.LOG_DAYS)) do
      local item = ns.GameSR.ItemID(e.link)
      if item and e.name and e.how ~= "de" and e.how ~= "self" then
        local key = ns.Names.Key(e.name) .. "#" .. item
        if not gotCache[key] or e.ts > gotCache[key] then gotCache[key] = e.ts end
      end
    end
  end
  return gotCache[ns.Names.Key(name) .. "#" .. id]
end

-- whether name got the item after wishing for it (wished for again after getting it: still wanted)
function LW.GotSinceWish(rk, id, name)
  local got = LW.Got(name, id)
  return got ~= nil and got >= (LW.WishedSince(rk, id, name) or 0)
end

-- The player's own wish lists lose the items they got since wishing for them (no log entry: the award is in
-- the log already). Not held back by a lock.
local function CleanOwn()
  local c = Real()
  if not c or G().demo then return end
  local me = ns.PlayerName()
  for k, w in pairs(c.wishes) do
    if type(w) == "table" and type(w.i) == "table" and ns.Names.Same(w.by, me) then
      local rk = k:match("^([^#]+)#")
      local keep, changed = {}, false
      for _, id in ipairs(w.i) do
        if LW.GotSinceWish(rk, id, me) then changed = true else keep[#keep + 1] = id end
      end
      if changed then
        local rec = LW.ValidWish({ k = k, ts = Stamp(w), by = me, i = keep })
        if rec then Put(TABLES.wishes, rec) end
      end
    end
  end
end

local cleanPending = false
ns.On("DKP", function()
  gotCache = nil
  if cleanPending then return end
  cleanPending = true
  C_Timer.After(3, function()
    cleanPending = false
    ns.SafeCall(CleanOwn)
  end)
end)

-- A deleted roster takes its priorities, wish lists and log with it
local function Purge(c, rk)
  local prefix = rk .. "#"
  for _, field in ipairs({ "lprio", "wishes" }) do
    for k in pairs(c[field]) do
      if type(k) == "string" and k:sub(1, #prefix) == prefix then c[field][k] = nil end
    end
  end
  for k, e in pairs(c.wlog) do
    if type(e) ~= "table" or e.r == rk then c.wlog[k] = nil end
  end
end
LW.Purge = Purge

-- cleanup -----------------------------------------------------------------------------------------------
-- So the guild's data stays small (it goes into every member's SavedVariables and over the sync), at the
-- login and every hour: deleted rosters and priorities (also the notes of the old priority list) after
-- KEEP_GONE; wish lists unchanged for KEEP_WISH, empty ones after KEEP_GONE, and those of characters no longer
-- in the guild after KEEP_GONE; the log beyond LOG_MAX and LOG_DAYS. Records that old are not taken from the
-- sync either, so a member who was away long does not bring them back.
LW.KEEP_GONE = 30 * 86400
LW.KEEP_WISH = 180 * 86400

local function Stale(field, rec, now)
  if type(rec) ~= "table" or not IsInt(rec.ts) then return true end
  local age = now - rec.ts
  if field == "rosters" or field == "lprio" then return rec.deleted == true and age > LW.KEEP_GONE end
  if field == "wishes" then
    if age > LW.KEEP_WISH then return true end
    if age <= LW.KEEP_GONE then return false end
    if type(rec.i) ~= "table" or #rec.i == 0 then return true end
    -- (gone from the guild: only when the member list has been read)
    local members = ns.Roster.Members and ns.Roster.Members() or {}
    return #members > 0 and ns.Roster.Find(rec.by) == nil
  end
  if field == "wlog" then return age > LW.LOG_DAYS * 86400 end
  return false
end
LW.Stale = Stale

-- removes what is no longer needed; returns how many records went
function LW.Cleanup()
  local c = Real()
  if not c or G().demo then return 0 end
  local now, n = ns.Now(), 0
  for _, field in ipairs({ "rosters", "lprio", "wishes", "wlog" }) do
    for k, rec in pairs(c[field]) do
      if Stale(field, rec, now) then
        c[field][k] = nil
        n = n + 1
      end
    end
  end
  -- what belongs to a deleted roster
  for k, r in pairs(c.rosters) do
    if type(r) == "table" and r.deleted then Purge(c, k) end
  end
  PruneLog(c)
  CleanOwn()
  -- the notes of the old priority list (Game/LootCouncil.lua): taken down ones
  for id, p in pairs(type(c.prio) == "table" and c.prio or {}) do
    if type(p) ~= "table" or (p.deleted and now - (tonumber(p.ts) or 0) > LW.KEEP_GONE) then
      c.prio[id] = nil
      n = n + 1
    end
  end
  return n
end

local cleaner = ns.CreateFrame("Frame")
cleaner:RegisterEvent("PLAYER_LOGIN")
cleaner:SetScript("OnEvent", function()
  C_Timer.After(30, function() ns.SafeCall(LW.Cleanup) end)
  if C_Timer.NewTicker then C_Timer.NewTicker(3600, function() ns.SafeCall(LW.Cleanup) end) end
end)
