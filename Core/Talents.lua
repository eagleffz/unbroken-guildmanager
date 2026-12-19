-- Talent specs of guild members, pure: the record of points per talent tree, its wire form, merge, and
-- the spec decided from it (weights in Core/StatWeights.lua). The game side is Game/Talents.lua.
-- (Talent specs, not the profession specializations of Core/Specs.lua.)
--   guild.talents[nameKey] = { ts = when read, src = "self"|"seen"|"relay"|"api", trees = { p1, p2, p3 } }
--   p1..p3: points spent in the class's three talent trees, in the game's tab order
--   optional spec: the specialization ID of the main tree (tools/bnet-sync knows it from the API)
-- On the wire it rides in the GEAR message as k = { ts, src, p = { p1, p2, p3 }, s = specID? }
-- (Game/Sync.lua); older UnbrokenGM versions ignore the field, and records without s parse as before.
local _, ns = ...

local Talents = {}
ns.Talents = Talents

Talents.MIN_LEVEL = 10    -- the first talent point
Talents.MIN_POINTS = 5    -- points the main tree needs before it says anything
Talents.MAX_POINTS = 100  -- per tree (Classic has 51 at level 60)
Talents.MAX_AGE = 60 * 86400
Talents.SOURCES = { self = true, seen = true, relay = true, api = true }
-- feral cat or bear by the worn gear: bear with this much defense on it, or with stamina at least this
-- many times agility and strength together
Talents.BEAR_DEFENSE = 10
Talents.BEAR_STAMINA = 1.2

local STA, AGI, STR, DEF = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STRENGTH_SHORT",
  "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function IsPoints(n) return IsInt(n) and n >= 0 and n <= Talents.MAX_POINTS end

-- One talent tab of GetTalentTabInfo's results: { name, points }, nil when they make no sense. Classic
-- clients give name, icon, pointsSpent, fileName; later ones id, name, description, icon, pointsSpent, ...
function Talents.TabPoints(...)
  local a, b, c, _, e = ...
  local name, points
  if type(a) == "string" then
    name, points = a, c
  elseif type(b) == "string" then
    name, points = b, e
  end
  if not (name and IsPoints(points)) then return nil end
  return { name = name, points = points }
end

-- The trees { p1, p2, p3 } of three tabs (TabPoints), nil for anything else
function Talents.FromTabs(tabs)
  if type(tabs) ~= "table" or #tabs ~= 3 then return nil end
  local trees = {}
  for i = 1, 3 do
    local points = type(tabs[i]) == "table" and tabs[i].points
    if not IsPoints(points) then return nil end
    trees[i] = points
  end
  return trees
end

local function Trees(list)
  if type(list) ~= "table" or #list ~= 3 then return nil end
  for i = 1, 3 do
    if not IsPoints(list[i]) then return nil end
  end
  return { list[1], list[2], list[3] }
end

-- The single talents (since 2.4.0, for the talent view UI/TalentView.lua): a record may carry
--   ranks = { "nodeID:rank,nodeID:rank", "..." }  the nodes with points, per spec group (dual spec: two)
--   group = 1 | 2                                   the spec group in use (trees are its points)
-- and on the wire n = ranks, a = group. Where the nodes stand is the class's tree layout, the same for every
-- member of a class and kept account-wide: UnbrokenGMDB.talentTrees[classFile] = { s = layout, own = true? },
-- read from the own config or an inspect (Game/Talents.lua), or sent along with a member's own talents
-- (GEAR l = { c = classFile, s = layout }, Game/Sync.lua). A layout is "node;node;...", a node
-- "id,tab,col,row,maxRanks,spellID,iconID,target/target" (col and row from 0, targets: the nodes it leads to).
Talents.MAX_RANKS_LEN = 1500
Talents.MAX_LAYOUT_LEN = 6000
Talents.GROUPS = 2

local function IsRanks(s) return type(s) == "string" and #s <= Talents.MAX_RANKS_LEN and s:match("^[%d:,]*$") ~= nil end
function Talents.IsLayout(s)
  return type(s) == "string" and s ~= "" and #s <= Talents.MAX_LAYOUT_LEN and s:match("^[%d,;/]*$") ~= nil
end

-- { [nodeID] = rank } of a ranks string
function Talents.ParseRanks(s)
  local ranks = {}
  if type(s) ~= "string" then return ranks end
  for id, r in s:gmatch("(%d+):(%d+)") do ranks[tonumber(id)] = tonumber(r) end
  return ranks
end

-- The ranks string of { [nodeID] = rank }: the nodes with points, by ID
function Talents.RanksString(ranks)
  local ids = {}
  for id, r in pairs(ranks) do if r > 0 then ids[#ids + 1] = id end end
  table.sort(ids)
  for i, id in ipairs(ids) do ids[i] = id .. ":" .. ranks[id] end
  return table.concat(ids, ",")
end

-- A layout string worked out: { nodes = { { id, tab, col, row, max, spell, icon, to = { id } } }, byId,
-- cols = { highest column per tab }, rows = highest row }, nil when it holds no node. Parsed once per string.
local parsed = {}
function Talents.ParseLayout(s)
  if not Talents.IsLayout(s) then return nil end
  if parsed[s] then return parsed[s] end
  local layout = { nodes = {}, byId = {}, cols = { 0, 0, 0 }, rows = 0 }
  for part in s:gmatch("[^;]+") do
    local id, tab, col, row, most, spell, icon, to = part:match("^(%d+),(%d),(%d+),(%d+),(%d+),(%d+),(%d+),([%d/]*)$")
    id, tab, col, row = tonumber(id), tonumber(tab), tonumber(col), tonumber(row)
    if id and tab and tab >= 1 and tab <= 3 and col <= 9 and row <= 15 then
      local node = { id = id, tab = tab, col = col, row = row, max = math.max(1, tonumber(most)),
        spell = tonumber(spell), icon = tonumber(icon), to = {} }
      if node.spell == 0 then node.spell = nil end
      if node.icon == 0 then node.icon = nil end
      for target in to:gmatch("%d+") do node.to[#node.to + 1] = tonumber(target) end
      layout.nodes[#layout.nodes + 1] = node
      layout.byId[id] = node
      layout.cols[tab] = math.max(layout.cols[tab], col)
      layout.rows = math.max(layout.rows, row)
    end
  end
  if #layout.nodes == 0 then return nil end
  parsed[s] = layout
  return layout
end

-- The kept layout of classFile, worked out (ParseLayout), or nil
function Talents.LayoutOf(classFile)
  local db = ns.DB()
  local trees = db and db.talentTrees
  local kept = type(trees) == "table" and type(classFile) == "string" and trees[classFile]
  return type(kept) == "table" and Talents.ParseLayout(kept.s) or nil
end

function Talents.LayoutString(classFile)
  local db = ns.DB()
  local kept = db and type(db.talentTrees) == "table" and db.talentTrees[classFile]
  return type(kept) == "table" and Talents.IsLayout(kept.s) and kept.s or nil
end

-- Keeps the layout s of classFile; own: read in this client (wins over one sent by others). True when taken.
function Talents.KeepLayout(classFile, s, own)
  local db = ns.DB()
  if not db or type(classFile) ~= "string" or not classFile:match("^%u+$") or not Talents.IsLayout(s) then return false end
  if not Talents.ParseLayout(s) then return false end
  if type(db.talentTrees) ~= "table" then db.talentTrees = {} end
  local have = db.talentTrees[classFile]
  if type(have) == "table" and have.s == s then
    if own then have.own = true end
    return false
  end
  if type(have) == "table" and have.own and not own then return false end
  db.talentTrees[classFile] = { s = s, own = own or nil }
  return true
end

-- Points per tab of a ranks string in a layout: { p1, p2, p3 }
function Talents.Spent(layout, s)
  local spent, ranks = { 0, 0, 0 }, Talents.ParseRanks(s)
  for _, node in ipairs(layout and layout.nodes or {}) do
    local r = ranks[node.id]
    if r then spent[node.tab] = spent[node.tab] + math.min(r, node.max) end
  end
  return spent
end

local function RanksList(raw)
  if type(raw) ~= "table" then return nil end
  local list = {}
  for i = 1, Talents.GROUPS do
    if raw[i] ~= nil then
      if not IsRanks(raw[i]) then return nil end
      list[i] = raw[i]
    end
  end
  return list[1] and list or nil
end

-- A record from the guild (wire form) as stored, or nil
function Talents.Validate(raw, now)
  if type(raw) ~= "table" or not IsInt(raw.ts) or raw.ts <= 0 or raw.ts > now + 300 then return nil end
  local trees = Trees(raw.p)
  if not trees then return nil end
  local rec = { ts = raw.ts, src = Talents.SOURCES[raw.src] and raw.src or "relay", trees = trees }
  if IsInt(raw.s) and raw.s > 0 then rec.spec = raw.s end
  local ranks = RanksList(raw.n)
  if ranks then
    rec.ranks = ranks
    rec.group = IsInt(raw.a) and raw.a >= 1 and raw.a <= Talents.GROUPS and ranks[raw.a] and raw.a or 1
  end
  return rec
end

-- The wire form of a stored record (s: the main tree's specialization ID, where known; n, a: the single
-- talents per spec group and the group in use)
function Talents.Wire(rec)
  local ranks = RanksList(rec.ranks)
  return { ts = rec.ts, src = rec.src, p = { rec.trees[1], rec.trees[2], rec.trees[3] },
    s = IsInt(rec.spec) and rec.spec > 0 and rec.spec or nil, n = ranks, a = ranks and rec.group or nil }
end

-- Newer wins; at the same time the member's own reading wins. True when rec was taken.
function Talents.Merge(book, key, rec)
  if type(rec) ~= "table" or not Trees(rec.trees) or not IsInt(rec.ts) then return false end
  local have = book[key]
  if type(have) == "table" and type(have.ts) == "number" then
    if have.ts > rec.ts then return false end
    if have.ts == rec.ts and (rec.src ~= "self" or have.src == "self") then return false end
  end
  book[key] = rec
  return true
end

-- Whether two records hold the same points
function Talents.Same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" or type(a.trees) ~= "table" or type(b.trees) ~= "table" then return false end
  for i = 1, 3 do
    if a.trees[i] ~= b.trees[i] then return false end
  end
  local ar, br = type(a.ranks) == "table" and a.ranks or {}, type(b.ranks) == "table" and b.ranks or {}
  for i = 1, Talents.GROUPS do
    if ar[i] ~= br[i] then return false end
  end
  return (a.group or 1) == (b.group or 1)
end

-- { [nameKey] = ts } of the records younger than MAX_AGE
function Talents.Digest(book, now)
  local digest = {}
  for key, rec in pairs(type(book) == "table" and book or {}) do
    if type(rec) == "table" and type(rec.ts) == "number" and now - rec.ts <= Talents.MAX_AGE then digest[key] = rec.ts end
  end
  return digest
end

-- Removes the records of members not in keep. Returns how many were removed.
function Talents.Prune(book, keep)
  local removed = 0
  for key in pairs(book) do
    if not keep[key] then
      book[key] = nil
      removed = removed + 1
    end
  end
  return removed
end

-- Cat or bear by the worn pieces' stats (a list of stat tables): bear with defense or a stamina-heavy set
local function Feral(worn)
  local sta, agiStr, def = 0, 0, 0
  for _, stats in ipairs(worn or {}) do
    local function N(key) local v = stats[key] return type(v) == "number" and v > 0 and v or 0 end
    sta, agiStr, def = sta + N(STA), agiStr + N(AGI) + N(STR), def + N(DEF)
  end
  if def >= Talents.BEAR_DEFENSE or (sta > 0 and sta >= Talents.BEAR_STAMINA * agiStr) then return "DRUID_BEAR" end
  return "DRUID_CAT"
end

-- The spec (a key of StatWeights.WEIGHTS) of a member of classFile at level with rec (a talent record),
-- and the main tree's number; nil below MIN_LEVEL, with fewer than MIN_POINTS in the main tree, for a tie
-- between trees of different specs, or without a record. worn: the worn pieces' stats (feral cat or bear).
function Talents.Decide(classFile, level, rec, worn)
  local specs = classFile and ns.StatWeights.TREES[classFile]
  local trees = specs and type(rec) == "table" and Trees(rec.trees)
  if not trees or (level or 0) < Talents.MIN_LEVEL then return nil end
  local top = math.max(trees[1], trees[2], trees[3])
  if top < Talents.MIN_POINTS then return nil end
  local spec, tree
  for i = 1, 3 do
    if trees[i] == top then
      if not spec then
        spec, tree = specs[i], i
      elseif specs[i] ~= spec then
        return nil
      end
    end
  end
  if spec == "DRUID_FERAL" then spec = Feral(worn) end
  return spec, tree
end
