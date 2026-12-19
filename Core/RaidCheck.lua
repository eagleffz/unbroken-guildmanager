-- Raid check: the rules of what each member of the group or raid lacks before the pull (flask, food,
-- elixirs, weapon oil, class buffs), and the lines that report it. No game calls here: Game/RaidCheck.lua
-- reads the group into members and the spells into names, this file only compares.
--   member = { name, classFile, ids = { [spellId] = seconds left (0: no end) }, names = { [aura name] = left },
--              oil = seconds left | 0 (none) | nil (not known: only the own client sees it),
--              dead, offline, afk, away (another zone) }
--   def    = { key, kind = "consume" | "buff", ids = { spellIds }, names = { names }, needs = "all" | {classes},
--              class (who gives it), givers = { names in the group } }
-- The consumables' spell IDs are Classic's (to be checked in WoW Forever: /ugm check buffs lists the own
-- buffs with their IDs, so missing ones can be added here).
local _, ns = ...

local RC = {}
ns.RaidCheck = RC

RC.SOON = 600       -- a buff running out within 10 minutes counts as missing (RC-11)
RC.LINE_MAX = 255   -- a chat line
RC.PER_ROW = 5      -- icons in a row of the dashboard

-- The consumables, in the dashboard's order (RC-02). icon: a spell or item to take the icon from. The buff
-- IDs are WoW Forever's, from the wowsims Forever database (2026-12-17; Forever gave food, many elixirs and
-- the new flasks new spell IDs), plus the Classic ones Forever may still have. Missing ones: /ugm check buffs.
-- Forever knows no battle and guardian elixirs: an elixir belongs to a group by what it gives (as in
-- wowsims), one of each group works at a time. Each group is an icon of its own, asked only of the roles
-- it is for (roles: "phys" melee and hunters, "caster" damage casters, "heal", "tank"; "all").
RC.CONSUMES = {
  -- Titans, Distilled Wisdom, Supreme Power, Chromatic Resistance; Natural Accuracy, Aggression, Precision,
  -- Swiftness
  { key = "FLASK", kind = "consume", icon = 17626, ids = { 17626, 17627, 17628, 17629, 1293740, 1293741, 1293742,
    1293743 } },
  -- food: every food buff of the database (Forever's 12484xx/12495xx/12499xx and the Classic ones); also found
  -- by the name "Well Fed" (the spell 19705's)
  { key = "FOOD", kind = "consume", icon = 19705, nameOf = 19705, ids = { 1248377, 1248378, 1248379, 1248380, 1248381,
    1248382, 1248383, 1248384, 1248386, 1248387, 1248388, 1248389, 1248390, 1248391, 1248392, 1248393, 1248394, 1248395,
    1248396, 1248397, 1248398, 1248399, 1248400, 1248401, 1249500, 1249501, 1249503, 1249504, 1249506, 1249507, 1249509,
    1249510, 1249512, 1249513, 1249515, 1249516, 1249522, 1249914, 1249915, 1249916, 1249917, 1249918, 1249919, 1249920,
    1249921, 1249922, 1249923, 1249924, 1249925, 5004, 5020, 5257, 6114, 10256, 15852, 18124, 18140, 21149, 23698,
    25037, 25660, 25722, 25804, 26030, 29334, 19705, 19706, 19708, 19709, 19710, 19711, 18125, 18141, 18191, 18192, 18193,
    18194, 18222, 22730, 23697, 24799, 24870, 25661, 25694, 25941 } },
  -- the elixir groups
  -- Agility: (Minor, Lesser, Greater) Agility, Cunning
  { key = "E_AGILITY", kind = "consume", elixir = true, roles = { phys = true }, icon = 11334,
    iconPath = "Interface\\Icons\\INV_Potion_94", ids = { 11334, 11328, 3160, 2374, 1250918 } },
  -- Strength: (Minor, Greater) Strength, Ogre Strength, Giant Growth, Brute Force, Ferocity; Juju Power
  { key = "E_STRENGTH", kind = "consume", elixir = true, roles = { phys = true, tank = true }, icon = 11405,
    iconPath = "Interface\\Icons\\INV_Potion_61", ids = { 11405, 1250984, 1250985, 17537, 8212, 3164, 2367, 16323 } },
  -- Attack Power: Winterfall / Distilled Firewater; Juju Might
  { key = "E_ATTACK", kind = "consume", elixir = true, roles = { phys = true }, icon = 17038,
    iconPath = "Interface\\Icons\\INV_Potion_92", ids = { 17038, 16329 } },
  -- Critical Strike: Mongoose, Sages, Grizzly, Owl, Whale
  { key = "E_CRIT", kind = "consume", elixir = true, roles = "all", icon = 17538,
    iconPath = "Interface\\Icons\\INV_Potion_32", ids = { 17538, 1250941, 1250986, 1250940, 1250981 } },
  -- Spell Power: (Minor, Lesser, Greater) Arcane Elixir
  { key = "E_SPELL", kind = "consume", elixir = true, roles = { caster = true }, icon = 17539,
    iconPath = "Interface\\Icons\\INV_Potion_25", ids = { 17539, 11390, 1250971, 1245244 } },
  -- the school's power: Shadow, Fire, Frost, Nature, Holy Power; Greater Firepower
  { key = "E_SCHOOL", kind = "consume", elixir = true, roles = { caster = true }, icon = 11474,
    iconPath = "Interface\\Icons\\INV_Potion_46", ids = { 11474, 7844, 26276, 21920, 1250972, 1310077 } },
  -- Intellect: (Lesser, Greater) Intellect, Wisdom, the Sages
  { key = "E_INTELLECT", kind = "consume", elixir = true, roles = { caster = true, heal = true }, icon = 11396,
    iconPath = "Interface\\Icons\\INV_Potion_10", ids = { 11396, 1250989, 1250988, 17535, 3166 } },
  -- Mana Regeneration: (Minor, Lesser, Greater) Mageblood; Mageblood Potion
  { key = "E_MANA", kind = "consume", elixir = true, roles = { heal = true }, icon = 24363,
    iconPath = "Interface\\Icons\\INV_Potion_45", ids = { 1250948, 1250944, 1250942, 24363 } },
  -- Healing: (Minor, Lesser, Greater) Cleric's Elixir
  { key = "E_HEALING", kind = "consume", elixir = true, roles = { heal = true }, icon = 1250926,
    iconPath = "Interface\\Icons\\INV_Potion_51", ids = { 1250926, 1250925, 1250924, 1250922 } },
  -- Health: (Minor, Lesser, Greater) Fortitude, Phalanx
  { key = "E_HEALTH", kind = "consume", elixir = true, roles = { tank = true }, icon = 3593,
    iconPath = "Interface\\Icons\\INV_Potion_43", ids = { 1250931, 1250928, 1250920, 3593, 2378 } },
  -- Armor: (Minor, Lesser, Greater) Defense
  { key = "E_ARMOR", kind = "consume", elixir = true, roles = { tank = true }, icon = 11348,
    iconPath = "Interface\\Icons\\INV_Potion_86", ids = { 11348, 11349, 3220, 673 } },
  -- weapon oil, sharpening stone, weightstone, imbue: only the own client sees it (counted for members with the
  -- Guildmanager)
  { key = "OIL", kind = "consume", icon = "Interface\\Icons\\INV_Potion_105", oil = true },
}

-- What a member is for the elixirs: "phys", "caster", "heal", "tank" (member.role from the line-up or spec,
-- else the class's usual role), nil when not known
function RC.Kind(member)
  local role = member.role or (ns.RaidGroups and ns.RaidGroups.RoleOf(nil, member.classFile))
  if role == "heal" or role == "tank" then return role end
  if role == "melee" or member.classFile == "HUNTER" or member.classFile == "ROGUE" then return "phys" end
  -- (a warrior without a known role: damage; tanks come from the line-up or the spec)
  if role == nil and member.classFile == "WARRIOR" then return "phys" end
  if role == "ranged" then return "caster" end
  return nil
end

local function ElixirFor(def, member)
  if def.roles == "all" then return true end
  local kind = RC.Kind(member)
  return kind ~= nil and def.roles[kind] == true
end
RC.ElixirFor = ElixirFor

-- The class buffs to check: RG.BUFFS with `needs` (Core/RaidGroups.lua), group versions included
function RC.BuffDefs()
  local list = {}
  for _, buff in ipairs(ns.RaidGroups and ns.RaidGroups.BUFFS or {}) do
    if buff.needs then
      local ids = { buff.spell }
      for _, id in ipairs(buff.alt or {}) do ids[#ids + 1] = id end
      list[#list + 1] = { key = buff.key, kind = "buff", icon = buff.spell, iconPath = "Interface\\Icons\\" .. buff.icon,
        ids = ids, nameIds = ids, needs = buff.needs, class = buff.class, talent = buff.talent }
    end
  end
  return list
end

-- All icons in order: consumables, then class buffs
function RC.Defs()
  local list = {}
  for _, def in ipairs(RC.CONSUMES) do list[#list + 1] = def end
  for _, def in ipairs(RC.BuffDefs()) do list[#list + 1] = def end
  return list
end

local function Needs(def, member)
  if def.needs == nil or def.needs == "all" then return true end
  return def.needs[member.classFile or ""] == true
end

-- Seconds left of a def on a member: by spell ID, else by name; nil when it is not on them
local function Left(def, member)
  for _, id in ipairs(def.ids or {}) do
    local left = member.ids and member.ids[id]
    if left then return left end
  end
  for _, name in ipairs(def.names or {}) do
    local left = member.names and member.names[name]
    if left then return left end
  end
  return nil
end
RC.Left = Left

-- How a member stands with a def: "ok", "soon" (runs out within RC.SOON), "missing", or nil (not asked of
-- them, or not known). flask: the guild's rule, "flask" or "either" (a flask, or elixirs: any of the groups
-- asked of the member stands in for the flask; with a flask no elixir is asked).
local function State(def, member, byKey, flask)
  if member.offline then return nil end
  local function Of(left)
    if left == nil then return "missing" end
    if left > 0 and left < RC.SOON then return "soon" end
    return "ok"
  end
  if def.oil then
    if member.oil == nil then return nil end
    return Of(member.oil > 0 and member.oil or nil)
  end
  if def.kind == "buff" then
    if not Needs(def, member) then return nil end
    return Of(Left(def, member))
  end
  local hasFlask = Left(byKey.FLASK, member)
  if def.key == "FLASK" then
    if hasFlask or flask == "flask" then return Of(hasFlask) end
    -- "either": the elixirs stand in for the flask (the one running out first counts)
    local best
    for _, other in pairs(byKey) do
      if other.elixir and ElixirFor(other, member) then
        local left = Left(other, member)
        if left then
          left = left == 0 and math.huge or left
          best = best and math.min(best, left) or left
        end
      end
    end
    if best then return Of(best == math.huge and 0 or best) end
    return "missing"
  end
  if def.elixir then
    if flask == "flask" or hasFlask or not ElixirFor(def, member) then return nil end
    return Of(Left(def, member))
  end
  return Of(Left(def, member))
end

-- The dashboard's numbers. opts = { flask = "either" | "flask", off = { [key] = true } }
-- Returns { { def, missing = { names }, soon = { { name, left } }, givers = { names }, dark, off, n } } in
-- RC.Defs order. dark: not asked for (the class that gives it is not in the group, or elixirs under the
-- flask-only rule); off: switched off by the player (RC-10).
function RC.Evaluate(members, defs, opts)
  opts = opts or {}
  local byKey = {}
  for _, def in ipairs(defs) do byKey[def.key] = def end
  local classes = {}
  for _, m in ipairs(members) do
    if m.classFile and not m.offline then classes[m.classFile] = (classes[m.classFile] or 0) + 1 end
  end
  local results = {}
  for _, def in ipairs(defs) do
    local r = { def = def, missing = {}, soon = {}, givers = {}, n = 0, off = opts.off and opts.off[def.key] == true }
    if def.kind == "buff" then
      r.dark = (classes[def.class] or 0) == 0
      for _, m in ipairs(members) do
        if m.classFile == def.class and not m.offline then r.givers[#r.givers + 1] = m.name end
      end
    elseif def.elixir then
      -- dark under the flask-only rule, or when nobody in the group has the role it is for
      r.dark = opts.flask == "flask"
      if not r.dark then
        r.dark = true
        for _, m in ipairs(members) do
          if not m.offline and ElixirFor(def, m) then r.dark = false break end
        end
      end
    end
    if not r.dark then
      for _, m in ipairs(members) do
        local state = State(def, m, byKey, opts.flask)
        if state == "missing" then
          r.missing[#r.missing + 1] = m.name
        elseif state == "soon" then
          r.missing[#r.missing + 1] = m.name
          r.soon[#r.soon + 1] = { name = m.name, left = Left(def, m) or m.oil }
        end
      end
    end
    r.n = (r.dark or r.off) and 0 or #r.missing
    results[#results + 1] = r
  end
  return results
end

-- How many members lack anything that counts (the raid bar's "4 not ready")
function RC.NotReady(results)
  local who = {}
  for _, r in ipairs(results) do
    if not r.dark and not r.off then
      for _, name in ipairs(r.missing) do who[ns.Names.Key(name)] = true end
    end
  end
  local n = 0
  for _ in pairs(who) do n = n + 1 end
  return n
end

-- RC-14: dead, offline, AFK, in another zone
function RC.Extras(members)
  local out = { dead = 0, offline = 0, afk = 0, away = 0 }
  for _, m in ipairs(members) do
    if m.offline then out.offline = out.offline + 1
    else
      if m.dead then out.dead = out.dead + 1 end
      if m.afk then out.afk = out.afk + 1 end
      if m.away then out.away = out.away + 1 end
    end
  end
  return out
end

local function First(name) return (name or ""):match("^(%S+)") or name or "" end
RC.First = First

-- The chat lines of a report (RC-05): kind "boss" all that is missing, "trash" the class buffs only; only:
-- one key alone (shift-click on an icon). label(def) gives a def's name. Lines of at most RC.LINE_MAX
-- characters, each starting with head; nil when nothing is missing.
function RC.Lines(results, kind, label, head, only)
  local parts = {}
  for _, r in ipairs(results) do
    local wanted = (only and r.def.key == only) or (not only and (kind == "boss" or r.def.kind == "buff"))
    if wanted and not r.dark and (only or not r.off) and #r.missing > 0 then
      local names = {}
      for i, name in ipairs(r.missing) do names[i] = First(name) end
      parts[#parts + 1] = label(r.def) .. ": " .. table.concat(names, ", ")
    end
  end
  if #parts == 0 then return nil end
  local lines, line = {}, head
  for _, part in ipairs(parts) do
    local add = (line == head and " " or " · ") .. part
    if #line + #add > RC.LINE_MAX and line ~= head then
      lines[#lines + 1] = line
      line = head .. " " .. part
    else
      line = line .. add
    end
    -- a single part longer than a line: cut at a name
    while #line > RC.LINE_MAX do
      local cut = line:sub(1, RC.LINE_MAX):match("^(.*), ") or line:sub(1, RC.LINE_MAX)
      lines[#lines + 1] = cut
      line = head .. " " .. line:sub(#cut + 3)
    end
  end
  if line ~= head then lines[#lines + 1] = line end
  return lines
end
