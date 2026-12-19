-- Talent points of guild members from the game (record and spec decision in Core/Talents.lua, weights in
-- Core/StatWeights.lua). Talent specs, not the profession specializations of Core/Specs.lua.
-- Own talents: read with the own statistics (login, every 10 minutes) and a moment after points were spent
-- (CHARACTER_POINTS_CHANGED), src "self", shared like the own gear (only with settings.share).
-- Others: read inside the inspect Game/Stats.lua already runs, after INSPECT_READY, src "seen"; UnbrokenGM
-- never inspects for the talents alone. A client without the talent API, or one that gives no points to an
-- inspect, leaves the record alone. Any secret value stops a read: nothing secret is compared or stored.
-- Classic Era reads GetTalentTabInfo; WoW Forever has none and gives the points through C_Traits (below).
-- The trees' names in the client's language come from Core/TalentTreeNames.lua (generated from the static
-- game data by tools/bnet-sync/tree-names.mjs); for a language it lacks, the names the client gave are kept
-- per class (UnbrokenGMDB.talentNames = { locale, classes = { [classFile] = { name1, name2, name3 } } });
-- tools/bnet-sync writes them as well.
local _, ns = ...
local Tal = ns.Talents

local GameTalents = {}
ns.GameTalents = GameTalents

local REFRESH = 86400 -- unchanged own talents are stored and sent anew after this many seconds
local POINTS_WAIT = 10 -- seconds after points were spent: several points in a row are one reading

local function Locale() return ns.Try(rawget(_G, "GetLocale")) or "enUS" end

-- The talent tabs through GetTalentTabInfo (Classic Era): { { name, points } } ×3, nil without the API,
-- with anything secret or with other than three tabs
local function ClassicTabs(info, inspect)
  local numTabs = rawget(_G, "GetNumTalentTabs")
  local count = numTabs and ns.Try(numTabs, inspect) or 3
  if ns.IsSecret(count) or count ~= 3 then return nil end
  local tabs = {}
  for i = 1, 3 do
    local a, b, c, d, e = ns.Try(info, i, inspect)
    if ns.AnySecret(a, b, c, d, e) then return nil end
    tabs[i] = Tal.TabPoints(a, b, c, d, e)
    if not tabs[i] then return nil end
  end
  return tabs
end

-- WoW Forever has no GetTalentTabInfo (and one specialization per class in C_SpecializationInfo): the
-- talent points live in the trait system. A config (C_ClassTalents.GetActiveConfigID for the player,
-- Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID = -1 for the inspected unit) lists treeIDs.
-- The real shape (/ugm talentprobe, 2026-11, own feral druid 7/31/0): ONE tree (1089) with 52 nodes and
-- no subtrees. The classic tabs are three blocks of node columns side by side: posX 1020-2820, 5020-6820,
-- 9080-10880, four columns 600 apart in each block, about 2200 between the blocks. groupIDs are no clean
-- per-tab key, every entry costs the same currency (3820), and C_SpecializationInfo.GetSpecIDs gives an
-- empty table, so the trees' names come from Core/TalentTreeNames.lua. So the tabs are read by x position
-- (TabsByX), for the own config and the inspect config alike. Three trees (in the config's order) and one
-- tree whose nodes name their tab by subTreeID (on the node, or on its entry; ordered by ID) are read as
-- well, should a client have them. Anything secret stops the read.

-- A function of a C_ namespace, nil when there is none
local function Api(space, name)
  local t = rawget(_G, space)
  if type(t) ~= "table" or ns.IsSecret(t) then return nil end
  local fn = rawget(t, name)
  return type(fn) == "function" and fn or nil
end

-- t[key] of a table that is not secret, nil else; the value may itself be secret
local function Field(t, key)
  if type(t) ~= "table" or ns.IsSecret(t) then return nil end
  return t[key]
end

local function InspectConfigID()
  local id = Field(Field(rawget(_G, "Constants"), "TraitConsts"), "INSPECT_TRAIT_CONFIG_ID")
  return type(id) == "number" and not ns.IsSecret(id) and id or -1
end

local RANK_FIELDS = { "ranksPurchased", "activeRank", "currentRank" }
-- The ranks spent in a node (GetNodeInfo): a number, or nil, true when secret
local function NodeRanks(node)
  for _, key in ipairs(RANK_FIELDS) do
    local v = Field(node, key)
    if ns.IsSecret(v) then return nil, true end
    if type(v) == "number" then return v end
  end
  return 0
end

-- The entry ID of a node: its active entry, else its first
local function EntryOf(node)
  local entry = Field(Field(node, "activeEntry"), "entryID")
  if type(entry) ~= "number" or ns.IsSecret(entry) then entry = Field(Field(node, "entryIDs"), 1) end
  return type(entry) == "number" and not ns.IsSecret(entry) and entry or nil
end

-- The subtree a node belongs to: an ID, nil without one, nil, true when secret
local function SubTreeOf(configID, node)
  local sub = Field(node, "subTreeID")
  if ns.IsSecret(sub) then return nil, true end
  if type(sub) == "number" and sub ~= 0 then return sub end
  local entryInfo = Api("C_Traits", "GetEntryInfo")
  local entry = EntryOf(node)
  if not (entryInfo and entry) then return nil end
  local info = ns.Try(entryInfo, configID, entry)
  if ns.IsSecret(info) then return nil, true end
  sub = Field(info, "subTreeID")
  if ns.IsSecret(sub) then return nil, true end
  return type(sub) == "number" and sub ~= 0 and sub or nil
end

local function SubTreeName(configID, sub)
  local name = Field(ns.Try(Api("C_Traits", "GetSubTreeInfo"), configID, sub), "name")
  return type(name) == "string" and not ns.IsSecret(name) and name ~= "" and name or nil
end

-- The ranks of configID: { trees = { [i] = { id, ranks, nodes = { nodeInfo } } }, subs = { [subTreeID] =
-- ranks }, subOrder = { subTreeID } }, nil without the API or config, with anything secret
local function ReadConfig(configID)
  local getConfig, getNodes, getNode = Api("C_Traits", "GetConfigInfo"), Api("C_Traits", "GetTreeNodes"),
    Api("C_Traits", "GetNodeInfo")
  if not (getConfig and getNodes and getNode) or type(configID) ~= "number" or ns.IsSecret(configID) then return nil end
  local info = ns.Try(getConfig, configID)
  local treeIDs = Field(info, "treeIDs")
  if type(treeIDs) ~= "table" or ns.IsSecret(treeIDs) then return nil end
  local read = { info = info, trees = {}, subs = {}, subOrder = {} }
  for i, treeID in ipairs(treeIDs) do
    if ns.IsSecret(treeID) then return nil end
    local nodes = ns.Try(getNodes, treeID)
    if type(nodes) ~= "table" or ns.IsSecret(nodes) then return nil end
    local tree = { id = treeID, ranks = 0, nodes = {}, nodeIDs = nodes }
    read.trees[i] = tree
    for _, nodeID in ipairs(nodes) do
      if ns.IsSecret(nodeID) then return nil end
      local node = ns.Try(getNode, configID, nodeID)
      if ns.IsSecret(node) then return nil end
      if type(node) == "table" then
        local ranks, secret = NodeRanks(node)
        if secret then return nil end
        tree.ranks = tree.ranks + ranks
        tree.nodes[#tree.nodes + 1] = node
        local sub, subSecret = SubTreeOf(configID, node)
        if subSecret then return nil end
        if sub then
          if not read.subs[sub] then
            read.subs[sub] = 0
            read.subOrder[#read.subOrder + 1] = sub
          end
          read.subs[sub] = read.subs[sub] + ranks
        end
      end
    end
  end
  table.sort(read.subOrder)
  return read
end

-- The three tabs of one tree that has no subtrees, by the nodes' x position (the layout WoW Forever has):
-- the distinct posX of all nodes, sorted, split at the gaps between them that are more than X_GAP times the
-- median gap; { p1, p2, p3 } left to right, nil unless there are exactly two such gaps, or when a node has
-- no readable posX
local X_GAP = 2
-- A node's x position; Forever has a talent ten times too far right (posX 102800 for 10280, Lightning
-- Reflexes as AltsForever found), every real one lies below X_MAX
local X_MAX = 20000
local function PosX(node)
  local x = Field(node, "posX")
  if type(x) ~= "number" or ns.IsSecret(x) then return nil end
  if x > X_MAX then x = x / 10 end
  return x
end

-- The two x positions that part the three tabs, nil unless there are exactly two such gaps
local function Cuts(nodes)
  local seen, xs = {}, {}
  for _, node in ipairs(nodes) do
    local x = PosX(node)
    if not x then return nil end
    if not seen[x] then
      seen[x] = true
      xs[#xs + 1] = x
    end
  end
  table.sort(xs)
  if #xs < 3 then return nil end
  local gaps, sorted = {}, {}
  for i = 1, #xs - 1 do
    gaps[i] = xs[i + 1] - xs[i]
    sorted[i] = gaps[i]
  end
  table.sort(sorted)
  local n = #sorted
  local median = n % 2 == 1 and sorted[(n + 1) / 2] or (sorted[n / 2] + sorted[n / 2 + 1]) / 2
  local cuts = {}
  for i, gap in ipairs(gaps) do
    if gap > X_GAP * median then cuts[#cuts + 1] = (xs[i] + xs[i + 1]) / 2 end
  end
  if #cuts ~= 2 then return nil end
  return cuts
end

local function TabsByX(nodes)
  local cuts = Cuts(nodes)
  if not cuts then return nil end
  local points = { 0, 0, 0 }
  for _, node in ipairs(nodes) do
    local x = PosX(node)
    local tab = x < cuts[1] and 1 or x < cuts[2] and 2 or 3
    points[tab] = points[tab] + (NodeRanks(node))
  end
  return points
end

-- The three tabs { { name?, points } } of a config read (ReadConfig) and how they were found ("subtrees",
-- "trees" or "x position"), nil when it is neither three subtrees, nor three trees, nor one tree whose
-- nodes stand in three blocks
local function TabsOf(configID, read)
  if not read then return nil end
  if #read.subOrder == 3 then
    local tabs = {}
    for i, sub in ipairs(read.subOrder) do tabs[i] = { name = SubTreeName(configID, sub), points = read.subs[sub] } end
    return tabs, "subtrees"
  end
  if #read.trees == 3 then
    return { { points = read.trees[1].ranks }, { points = read.trees[2].ranks }, { points = read.trees[3].ranks } }, "trees"
  end
  if #read.trees == 1 and #read.subOrder == 0 then
    local points = TabsByX(read.trees[1].nodes)
    if points then return { { points = points[1] }, { points = points[2] }, { points = points[3] } }, "x position" end
  end
  return nil
end

local function TraitTabs(inspect)
  local configID
  if inspect then
    configID = InspectConfigID()
  else
    configID = ns.Try(Api("C_ClassTalents", "GetActiveConfigID"))
  end
  if type(configID) ~= "number" or ns.IsSecret(configID) then return nil end
  return (TabsOf(configID, ReadConfig(configID)))
end

-- The single talents (the talent view, UI/TalentView.lua; record and layout format in Core/Talents.lua) ------
-- Forever's dual spec: C_SpecializationInfo.GetActiveSpecGroup() names the group in use, GetNumSpecGroups()
-- how many there are, and C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group) each group's config (the
-- way the game's own talent window finds it). Without them: the active config as the one group.

local function NodeID(node)
  local id = Field(node, "ID")
  return type(id) == "number" and not ns.IsSecret(id) and id or nil
end

local function Round(v) return math.floor(v + 0.5) end

-- The grid's step: the smallest gap above 50 between two values, 600 (Forever's) when there is none
local function Step(values)
  table.sort(values)
  local step
  for i = 2, #values do
    local d = values[i] - values[i - 1]
    if d > 50 and (not step or d < step) then step = d end
  end
  return step or 600
end

-- tabOf(node) of a config read: by subtree, by tree, or by x position; nil when none gives three tabs
local function TabFinder(configID, read)
  if #read.subOrder == 3 then
    local index = {}
    for i, sub in ipairs(read.subOrder) do index[sub] = i end
    return function(node) local sub = SubTreeOf(configID, node) return sub and index[sub] end
  end
  if #read.trees == 3 then
    local index = {}
    for i, tree in ipairs(read.trees) do
      for _, node in ipairs(tree.nodes) do index[node] = i end
    end
    return function(node) return index[node] end
  end
  if #read.trees == 1 and #read.subOrder == 0 then
    local cuts = Cuts(read.trees[1].nodes)
    if cuts then
      return function(node)
        local x = PosX(node)
        return x and (x < cuts[1] and 1 or x < cuts[2] and 2 or 3)
      end
    end
  end
  return nil
end

-- The ranks string (Core/Talents.lua) of a config read
local function RanksOf(read)
  local ranks = {}
  for _, tree in ipairs(read.trees) do
    for _, node in ipairs(tree.nodes) do
      local id, r = NodeID(node), NodeRanks(node)
      if id and type(r) == "number" and r > 0 then ranks[id] = r end
    end
  end
  return Tal.RanksString(ranks)
end

-- A talent's spell and icon: its entry's definition (0 where the game gives none)
local function SpellOf(configID, node)
  local entry = EntryOf(node)
  local entryInfo, defInfo = Api("C_Traits", "GetEntryInfo"), Api("C_Traits", "GetDefinitionInfo")
  if not (entry and entryInfo and defInfo) then return 0, 0 end
  local def = Field(ns.Try(entryInfo, configID, entry), "definitionID")
  if type(def) ~= "number" or ns.IsSecret(def) then return 0, 0 end
  local info = ns.Try(defInfo, def)
  local spell, icon = Field(info, "spellID"), Field(info, "overrideIcon")
  if type(spell) ~= "number" or ns.IsSecret(spell) then spell = 0 end
  if type(icon) ~= "number" or ns.IsSecret(icon) then icon = 0 end
  if icon == 0 and spell > 0 then
    local tex = ns.Try(Api("C_Spell", "GetSpellTexture"), spell)
    if tex == nil then tex = ns.Try(rawget(_G, "GetSpellTexture"), spell) end
    if type(tex) == "number" and not ns.IsSecret(tex) then icon = tex end
  end
  return spell, icon
end

-- The layout string (Core/Talents.lua) of a config read: columns count from each tab's leftmost talent,
-- rows from the tree's top one; nil when the tabs cannot be told apart or no node has a position
local function LayoutOf(configID, read)
  local tabOf = TabFinder(configID, read)
  if not tabOf then return nil end
  local list, left, xs, ys, minY = {}, {}, { {}, {}, {} }, {}, nil
  for _, tree in ipairs(read.trees) do
    for _, node in ipairs(tree.nodes) do
      local id, x, y, t = NodeID(node), PosX(node), Field(node, "posY"), tabOf(node)
      if Field(node, "isVisible") ~= false and id and x and t and type(y) == "number" and not ns.IsSecret(y) then
        list[#list + 1] = { node = node, id = id, x = x, y = y, t = t }
        left[t] = math.min(left[t] or x, x)
        xs[t][#xs[t] + 1] = x
        ys[#ys + 1] = y
        minY = math.min(minY or y, y)
      end
    end
  end
  if #list == 0 then return nil end
  local stepX, stepY = math.min(Step(xs[1]), Step(xs[2]), Step(xs[3])), Step(ys)
  local parts = {}
  for _, e in ipairs(list) do
    local col = math.max(0, math.min(9, Round((e.x - left[e.t]) / stepX)))
    local row = math.max(0, math.min(15, Round((e.y - minY) / stepY)))
    local most = Field(e.node, "maxRanks")
    if type(most) ~= "number" or ns.IsSecret(most) or most < 1 then most = 1 end
    local spell, icon = SpellOf(configID, e.node)
    local to = {}
    local edges = Field(e.node, "visibleEdges")
    if type(edges) == "table" and not ns.IsSecret(edges) then
      for _, edge in ipairs(edges) do
        local target = Field(edge, "targetNode")
        if type(target) == "number" and not ns.IsSecret(target) then to[#to + 1] = target end
      end
    end
    parts[#parts + 1] = table.concat({ e.id, e.t, col, row, most, spell, icon, table.concat(to, "/") }, ",")
  end
  return table.concat(parts, ";")
end

-- The configs of the spec groups { [group] = configID } and the group in use, nil without the group API
local function GroupConfigs()
  local byGroup = Api("C_SpecializationInfo", "GetCombatConfigIDForSpecGroup")
  local active = ns.Try(Api("C_SpecializationInfo", "GetActiveSpecGroup"))
  if not byGroup or type(active) ~= "number" or ns.IsSecret(active) then return nil end
  local count = ns.Try(rawget(_G, "GetNumSpecGroups"))
  if count == nil then count = ns.Try(Api("C_SpecializationInfo", "GetNumSpecGroups")) end
  if type(count) ~= "number" or ns.IsSecret(count) then count = active end
  count = math.min(Tal.GROUPS, math.max(1, active, count))
  local configs = {}
  for group = 1, count do
    local id = ns.Try(byGroup, group)
    if type(id) == "number" and not ns.IsSecret(id) then configs[group] = id end
  end
  if not configs[active] then return nil end
  return configs, active
end

-- The own single talents { ranks = { s1, s2? }, group }, the class's layout kept on the way; nil on a client
-- with the old talent API (points only there) or when nothing could be read
local function OwnSingle(classFile)
  if rawget(_G, "GetTalentTabInfo") then return nil end
  local configs, active = GroupConfigs()
  if not configs then
    local id = ns.Try(Api("C_ClassTalents", "GetActiveConfigID"))
    if type(id) ~= "number" or ns.IsSecret(id) then return nil end
    configs, active = { id }, 1
  end
  local ranks = {}
  for group = 1, Tal.GROUPS do
    local id = configs[group]
    local read = id and ReadConfig(id)
    if read then
      ranks[group] = RanksOf(read)
      if group == active and classFile then
        local layout = LayoutOf(id, read)
        if layout and Tal.KeepLayout(classFile, layout, true) then ns.Fire("TALENTS") end
      end
    end
  end
  if not ranks[active] then return nil end
  if not ranks[1] then return { ranks = { ranks[active] }, group = 1 } end
  return { ranks = ranks, group = active }
end

-- The three talent tabs of the player (inspect false) or of the inspected unit (inspect true): { { name?,
-- points } }, nil without a talent API, with anything secret or with other than three tabs
local function ReadTabs(inspect)
  local info = rawget(_G, "GetTalentTabInfo")
  if info then return ClassicTabs(info, inspect) end
  return TraitTabs(inspect)
end

-- The names of classID's three specializations in tab order (C_SpecializationInfo.GetSpecIDs, then
-- GetSpecializationInfoByID), nil unless all three are known
local function SpecNames(classID)
  if type(classID) ~= "number" or ns.IsSecret(classID) then return nil end
  local ids = ns.Try(Api("C_SpecializationInfo", "GetSpecIDs"), classID)
  if type(ids) ~= "table" or ns.IsSecret(ids) or #ids ~= 3 then return nil end
  local byID = rawget(_G, "GetSpecializationInfoByID") or Api("C_SpecializationInfo", "GetSpecializationInfoByID")
  if not byID then return nil end
  local names = {}
  for i = 1, 3 do
    local specID = ids[i]
    if type(specID) ~= "number" or ns.IsSecret(specID) then return nil end
    local id, name = ns.Try(byID, specID)
    if ns.AnySecret(id, name) or id ~= specID or type(name) ~= "string" or name == "" then return nil end
    names[i] = name
  end
  return names
end

-- The tree names of the tabs, else of the class's specializations; nil unless all three are known
local function NamesOf(tabs, classID)
  if tabs[1].name and tabs[2].name and tabs[3].name then return { tabs[1].name, tabs[2].name, tabs[3].name } end
  return SpecNames(classID)
end

-- Keeps the tree names of classFile (the client's language)
local function RememberNames(classFile, names)
  local db = ns.DB()
  if not db or not names or type(classFile) ~= "string" or classFile == "" then return end
  local locale = Locale()
  local cache = db.talentNames
  if type(cache) ~= "table" or cache.locale ~= locale or type(cache.classes) ~= "table" then
    cache = { locale = locale, classes = {} }
    db.talentNames = cache
  end
  cache.classes[classFile] = names
end

-- The name of classFile's talent tree in the client's language: from Core/TalentTreeNames.lua, else from the
-- names kept in UnbrokenGMDB.talentNames; nil when not known
function GameTalents.TreeName(classFile, tree)
  local static = ns.TalentTreeNames and ns.TalentTreeNames.names[Locale()]
  local fixed = static and static[classFile]
  if type(fixed) == "table" and type(fixed[tree]) == "string" then return fixed[tree] end
  local db = ns.DB()
  local cache = db and db.talentNames
  if type(cache) ~= "table" or cache.locale ~= Locale() or type(cache.classes) ~= "table" then return nil end
  local names = cache.classes[classFile]
  local name = type(names) == "table" and names[tree]
  return type(name) == "string" and name ~= "" and name or nil
end

-- The talent book of the current guild, created on first use
local function Book(guild)
  if type(guild.talents) ~= "table" then guild.talents = {} end
  return guild.talents
end

local function Share(key)
  if ns.Sync and ns.Sync.ShareGear then ns.Sync.ShareGear(key) end
end

-- Own talents, called with the own statistics (Game/Stats.lua) and after points were spent. force: stored
-- and sent anew even when unchanged (someone holds a newer record of this character, Game/Sync.lua)
function GameTalents.ReadOwn(force)
  if ns.Anon.on then return end
  local guild = ns.GuildData()
  if not guild then return end
  local tabs = ReadTabs(false)
  local trees = Tal.FromTabs(tabs)
  if not trees then return end
  local _, classFile, classID = ns.Try(rawget(_G, "UnitClass"), "player")
  if ns.AnySecret(classFile, classID) then
    classFile, classID = nil, nil
  else
    RememberNames(classFile, NamesOf(tabs, classID))
  end
  local key = ns.Names.Key(ns.PlayerName())
  local book = Book(guild)
  local have = book[key]
  local rec = { src = "self", trees = trees }
  local single = OwnSingle(classFile)
  if single then rec.ranks, rec.group = single.ranks, single.group end
  if not force and type(have) == "table" and have.src == "self" and Tal.Same(have, rec) and type(have.ts) == "number"
    and ns.Now() - have.ts < REFRESH then return end
  rec.ts = math.max(ns.Now(), type(have) == "table" and type(have.ts) == "number" and have.ts + 1 or 0)
  book[key] = rec
  ns.Fire("TALENTS", key)
  if ns.Settings().share then Share(key) end
end

local pointsTimer
-- CHARACTER_POINTS_CHANGED: read again a moment later
function GameTalents.OnPointsChanged()
  if pointsTimer then pointsTimer:Cancel() end
  pointsTimer = C_Timer.NewTimer(POINTS_WAIT, function()
    pointsTimer = nil
    ns.SafeCall(GameTalents.ReadOwn)
  end)
end

-- The talents of the member UnbrokenGM inspects, read while unit shows them (guid): { trees, classFile }, nil
-- when the game gives none (no API, secret, no points at all: an inspect that brought no talents)
function GameTalents.ReadInspect(unit, guid)
  local now = ns.Try(rawget(_G, "UnitGUID"), unit)
  if not guid or ns.AnySecret(now, guid) or now ~= guid then return nil end
  local tabs = ReadTabs(true)
  local trees = Tal.FromTabs(tabs)
  if not trees or trees[1] + trees[2] + trees[3] == 0 then return nil end
  local _, classFile, classID = ns.Try(rawget(_G, "UnitClass"), unit)
  if ns.AnySecret(classFile, classID) then classFile, classID = nil, nil end
  if classFile then RememberNames(classFile, NamesOf(tabs, classID)) end
  -- the single talents of the group the member uses (an inspect shows only that one), the layout on the way
  local ranks
  if not rawget(_G, "GetTalentTabInfo") then
    local id = InspectConfigID()
    local read = ReadConfig(id)
    if read then
      ranks = RanksOf(read)
      local layout = classFile and LayoutOf(id, read)
      if layout and Tal.KeepLayout(classFile, layout, true) then ns.Fire("TALENTS") end
    end
  end
  return { trees = trees, classFile = classFile, ranks = ranks }
end

-- /ugm talentprobe: what the trait system of this client looks like, for the own active config and,
-- with a target that was inspected, the inspect config: config fields, trees with node count and ranks,
-- the first nodes' fields and their entries', and what UnbrokenGM reads from it
local function Show(value, depth)
  if ns.IsSecret(value) then return "<secret>" end
  if type(value) ~= "table" then return tostring(value) end
  if (depth or 0) > 0 then return "{…}" end
  local keys = {}
  for k in pairs(value) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local parts = {}
  for _, k in ipairs(keys) do
    parts[#parts + 1] = (type(k) == "number" and "" or tostring(k) .. "=") .. Show(value[k], (depth or 0) + 1)
    if #parts >= 30 then parts[#parts + 1] = "…" break end
  end
  return "{" .. table.concat(parts, ", ") .. "}"
end

local function ProbeConfig(label, configID)
  local P = ns.Print
  if type(configID) ~= "number" or ns.IsSecret(configID) then
    P(("%s: no config (%s)"):format(label, Show(configID)))
    return
  end
  local info = ns.Try(Api("C_Traits", "GetConfigInfo"), configID)
  P(("%s: config %d info %s"):format(label, configID, Show(info)))
  local read = ReadConfig(configID)
  if not read then
    P(label .. ": nothing readable (no treeIDs, or something secret)")
    return
  end
  local entryInfo = Api("C_Traits", "GetEntryInfo")
  for _, tree in ipairs(read.trees) do
    P(("%s: tree %s, %d nodes, ranksPurchased sum %d"):format(label, Show(tree.id), #tree.nodeIDs, tree.ranks))
    for i = 1, math.min(3, #tree.nodes) do
      local node = tree.nodes[i]
      P(("  node %s"):format(Show(node)))
      local entry = EntryOf(node)
      if entry and entryInfo then P(("  entry %d %s"):format(entry, Show(ns.Try(entryInfo, configID, entry)))) end
    end
  end
  for _, sub in ipairs(read.subOrder) do
    P(("%s: subTreeID %s ranks %d, name %s"):format(label, Show(sub), read.subs[sub], tostring(SubTreeName(configID, sub))))
  end
  -- what could tell the three classic tabs apart in one tree: node groups, the x positions, the currency
  -- an entry costs, the tree's currencies
  for _, tree in ipairs(read.trees) do
    local groups, xs, costs = {}, {}, {}
    for _, node in ipairs(tree.nodes) do
      local ranks = type(node.ranksPurchased) == "number" and not ns.IsSecret(node.ranksPurchased) and node.ranksPurchased or 0
      local posX = node.posX
      if ns.IsSecret(posX) or type(posX) ~= "number" then posX = nil end
      local groupIDs = node.groupIDs
      if ns.IsSecret(groupIDs) or type(groupIDs) ~= "table" then groupIDs = {} end
      for _, g in ipairs(groupIDs) do
        if not ns.IsSecret(g) then
          local s = groups[g] or { n = 0, r = 0 }
          s.n, s.r = s.n + 1, s.r + ranks
          s.lo, s.hi = math.min(s.lo or posX or 0, posX or 0), math.max(s.hi or 0, posX or 0)
          groups[g] = s
        end
      end
      if posX then xs[posX] = (xs[posX] or 0) + ranks end
      local entry = EntryOf(node)
      local entryData = entry and entryInfo and ns.Try(entryInfo, configID, entry)
      local cost = entryData and type(entryData.entryCost) == "table" and entryData.entryCost[1]
      local cid = type(cost) == "table" and cost.ID or "-"
      if not ns.IsSecret(cid) then
        local s = costs[cid] or { n = 0, r = 0 }
        s.n, s.r = s.n + 1, s.r + ranks
        costs[cid] = s
      end
    end
    local parts = {}
    for g, s in pairs(groups) do parts[#parts + 1] = ("%s:%dn/%dr x%s-%s"):format(tostring(g), s.n, s.r, tostring(s.lo), tostring(s.hi)) end
    table.sort(parts)
    P(("%s: groups %s"):format(label, #parts > 0 and table.concat(parts, "  ") or "none"))
    local xl = {}
    for x, r in pairs(xs) do xl[#xl + 1] = { x, r } end
    table.sort(xl, function(a, b) return a[1] < b[1] end)
    for i, v in ipairs(xl) do xl[i] = v[1] .. "=" .. v[2] end
    P(("%s: posX=ranks %s"):format(label, table.concat(xl, " ")))
    parts = {}
    for c, s in pairs(costs) do parts[#parts + 1] = ("%s:%dn/%dr"):format(tostring(c), s.n, s.r) end
    table.sort(parts)
    P(("%s: entry cost currency %s"):format(label, table.concat(parts, "  ")))
    local currencies = ns.Try(Api("C_Traits", "GetTreeCurrencyInfo"), configID, tree.id, false)
    P(("%s: tree currencies %s"):format(label, Show(currencies)))
    if type(currencies) == "table" then
      for _, c in ipairs(currencies) do P(("%s:   currency %s"):format(label, Show(c))) end
    end
  end
  local tabs, how = TabsOf(configID, read)
  if tabs then
    P(("%s: UnbrokenGM reads %d/%d/%d (by %s)"):format(label, tabs[1].points, tabs[2].points, tabs[3].points, how))
  else
    P(("%s: UnbrokenGM reads nothing: %d trees, %d subTreeIDs (wants 3 of either, or one tree whose nodes stand in three blocks by x position)"):format(label, #read.trees, #read.subOrder))
  end
end

function GameTalents.Probe()
  local P = ns.Print
  P(("talentprobe: GetTalentTabInfo %s, C_Traits %s, C_ClassTalents %s, GetNumSpecializations %s"):format(
    tostring(rawget(_G, "GetTalentTabInfo") ~= nil), type(rawget(_G, "C_Traits")), type(rawget(_G, "C_ClassTalents")),
    Show(ns.Try(rawget(_G, "GetNumSpecializations")))))
  if not Api("C_Traits", "GetConfigInfo") then
    P("talentprobe: no C_Traits.GetConfigInfo on this client")
    return
  end
  ProbeConfig("own", ns.Try(Api("C_ClassTalents", "GetActiveConfigID")))
  local _, _, classID = ns.Try(rawget(_G, "UnitClass"), "player")
  P(("own: class %s, spec IDs %s, names %s"):format(Show(classID),
    Show(ns.Try(Api("C_SpecializationInfo", "GetSpecIDs"), classID)), Show(SpecNames(classID))))
  if ns.Try(rawget(_G, "UnitExists"), "target") then
    ProbeConfig("inspect (target, after an inspect)", InspectConfigID())
  else
    P("inspect: no target")
  end
end

-- Stores the talents read for request's member (ReadInspect); true when they were taken. Sharing goes with
-- the gear read in the same inspect (Game/Gear.lua), or the caller's.
function GameTalents.StoreInspect(request, read)
  if ns.Anon.on or type(read) ~= "table" then return false end
  local guild = ns.GuildData()
  if not guild then return false end
  local rec = { ts = ns.Now(), src = "seen", trees = read.trees }
  if type(read.ranks) == "string" then
    -- an inspect sees the group in use only: the other one of what was known stays
    local have = Book(guild)[request.key]
    local known = type(have) == "table" and type(have.ranks) == "table" and have.ranks or nil
    if known and known[1] and known[2] then
      local group = known[2] == read.ranks and 2 or known[1] == read.ranks and 1 or (have.group == 2 and 2 or 1)
      rec.ranks = { known[1], known[2] }
      rec.ranks[group] = read.ranks
      rec.group = group
    else
      rec.ranks, rec.group = { read.ranks }, 1
    end
  end
  if Tal.Merge(Book(guild), request.key, rec) then
    ns.Fire("TALENTS", request.key)
    return true
  end
  return false
end
