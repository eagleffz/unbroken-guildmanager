-- Raid groups, pure: the raids a guild runs (each for 10, 20 or 40 players) and the groups planned for
-- them, with who goes in which role. Game side in Game/RaidGroups.lua, window in UI/RaidGroups.lua.
--   guild.dkp.plan = {
--     raids  = { ts, by, list = { { id, name, size }, ... } },     -- the newest list wins
--     groups = { [gid] = Group },                                 -- each group: the newest wins
--   }
--   Group = { id, ts, by, name, size, raid = raid id, when = text, members = { { n = name, r = role } },
--             s = { { slot, name, role } } (the raid planner's places, UI/TabRoster.lua), b = { names } (bench),
--             x = { { name, classFile } } (the class given to players from outside the guild),
--             pool = nil (its own DKP pool) | "~" (the general pool) | another group's id,
--             loot = nil (the guild's loot system) | "dkp" | "sr" | "lc" (with the loot system "both": how its raid's loot goes),
--             opts = { srMax, hrMax, srQuality, lcTime, lcVotes } (with "both": the raid's own loot settings),
--             deleted = true (a removed group stays as a marker, so the sync does not bring it back) }
local _, ns = ...

local RG = {}
ns.RaidGroups = RG

RG.SIZES = { 10, 20, 40 }
RG.ROLES = { "tank", "heal", "dps" }
RG.MAX_TEXT = 40
RG.BENCH = 15
RG.LOOT_OK = { dkp = true, sr = true, lc = true }
-- what a guild starts with until an officer changes it (Forever's raids as UnbrokenGM knows them; the sizes
-- are a guess to correct in the game)
RG.DEFAULT_RAIDS = {
  { id = "barrow", name = "Barrow", size = 10 },
  { id = "hyjal", name = "Hyjal", size = 20 },
  { id = "onyxia", name = "Onyxia", size = 40 },
}
-- the role a member starts with, by class
local HEALERS = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true }

local SIZE_OK = { [10] = true, [20] = true, [40] = true }
local ROLE_OK = { tank = true, heal = true, dps = true }

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function Text(s, max)
  if type(s) ~= "string" then return nil end
  s = s:gsub("|", ""):match("^%s*(.-)%s*$")
  if s == "" then return nil end
  return s:sub(1, max or RG.MAX_TEXT)
end

function RG.DefaultRole(classFile, spec)
  local role = RG.RoleOf(spec, classFile)
  if role == "tank" or role == "heal" then return role end
  if role then return "dps" end
  return HEALERS[classFile] and "heal" or "dps"
end

-- The raid role of a talent spec (Core/Talents.lua, the keys of StatWeights.WEIGHTS): "tank", "heal",
-- "melee" or "ranged". Classes with one role have it without a spec; the others nil while it is unknown.
RG.SPEC_ROLE = {
  WARRIOR_TANK = "tank", PALADIN_PROT = "tank", DRUID_BEAR = "tank",
  PALADIN_HOLY = "heal", SHAMAN_RESTO = "heal", PRIEST_HEAL = "heal", DRUID_RESTO = "heal",
  WARRIOR_DPS = "melee", PALADIN_RET = "melee", SHAMAN_ENH = "melee", DRUID_CAT = "melee", ROGUE = "melee",
  SHAMAN_ELE = "ranged", PRIEST_SHADOW = "ranged", DRUID_BALANCE = "ranged", HUNTER = "ranged", MAGE = "ranged",
  WARLOCK = "ranged",
}
local CLASS_ROLE = { ROGUE = "melee", HUNTER = "ranged", MAGE = "ranged", WARLOCK = "ranged" }
RG.ROLE_ORDER = { "tank", "heal", "melee", "ranged" }

-- The raid buffs and what brings them: a class in the group (spell: its name in the client's language,
-- icon: when the spell is not known to the client). key: the text when neither is there.
-- The raid check (Core/RaidCheck.lua) looks for the buffs with `needs`: "all", or the classes that want
-- it (a start, the guild may change it: RC-03 of the raid check's requirements). alt: the group versions
-- (Prayer of Fortitude, Greater Blessings, ...), they count too. Auras, totems, Healthstone, Trueshot,
-- Thorns and Blood Pact are left out: they show only near their giver or are no buff on the player.
local MANA = { PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true, PALADIN = true, SHAMAN = true, HUNTER = true }
local CASTER = { PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true, PALADIN = true, SHAMAN = true }
local PHYSICAL = { WARRIOR = true, ROGUE = true, HUNTER = true }
local NOT_TANK = { PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true, PALADIN = true, SHAMAN = true, HUNTER = true,
  ROGUE = true }
RG.BUFFS = {
  { key = "FORT", class = "PRIEST", spell = 1243, icon = "Spell_Holy_WordFortitude", alt = { 21562 }, needs = "all" },
  { key = "SHADOWPROT", class = "PRIEST", spell = 976, icon = "Spell_Shadow_AntiShadow", alt = { 27683 }, needs = "all" },
  { key = "INTELLECT", class = "MAGE", spell = 1459, icon = "Spell_Holy_MagicalSentry", alt = { 23028 }, needs = MANA },
  { key = "WILD", class = "DRUID", spell = 1126, icon = "Spell_Nature_Regeneration", alt = { 21849 }, needs = "all" },
  { key = "KINGS", class = "PALADIN", spell = 20217, icon = "Spell_Magic_MageArmor", alt = { 25898 }, needs = "all" },
  { key = "MIGHT", class = "PALADIN", spell = 19740, icon = "Spell_Holy_FistOfJustice", alt = { 25782 }, needs = PHYSICAL },
  { key = "WINDFURY", class = "SHAMAN", spell = 8512, icon = "Spell_Nature_Windfury" },
  { key = "SHOUT", class = "WARRIOR", spell = 6673, icon = "Ability_Warrior_BattleShout", needs = PHYSICAL },
  { key = "HEALTHSTONE", class = "WARLOCK", spell = 6201, icon = "INV_Stone_04" },
  { key = "TRUESHOT", class = "HUNTER", spell = 19506, icon = "Ability_TrueShot", talent = true },
  { key = "WISDOM", class = "PALADIN", spell = 19742, icon = "Spell_Holy_SealOfWisdom", alt = { 25894 }, needs = CASTER },
  { key = "SALVATION", class = "PALADIN", spell = 1038, icon = "Spell_Holy_SealOfSalvation", alt = { 25895 }, needs = NOT_TANK },
  { key = "DEVOTION", class = "PALADIN", spell = 465, icon = "Spell_Holy_DevotionAura" },
  { key = "STRENGTH_EARTH", class = "SHAMAN", spell = 8075, icon = "Spell_Nature_EarthBindTotem" },
  { key = "GRACE_AIR", class = "SHAMAN", spell = 8835, icon = "Spell_Nature_InvisibilityTotem" },
  { key = "MANA_SPRING", class = "SHAMAN", spell = 5675, icon = "Spell_Nature_ManaRegenTotem" },
  { key = "THORNS", class = "DRUID", spell = 467, icon = "Spell_Nature_Thorns" },
  { key = "BLOOD_PACT", class = "WARLOCK", spell = 6307, icon = "Spell_Shadow_BloodBoil" },
  { key = "DIVINE_SPIRIT", class = "PRIEST", spell = 14752, icon = "Spell_Holy_DivineSpirit", talent = true, alt = { 27681 }, needs = CASTER },
}

-- The game's role icons (the group finder's), as text: "|T...|t"
local ROLE_ICON = "|TInterface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES:%d:%d:0:0:64:64:%s|t"
local ROLE_COORDS = { tank = "0:19:22:41", heal = "20:39:1:20", dps = "20:39:22:41", melee = "20:39:22:41", ranged = "20:39:22:41" }
function RG.RoleIcon(role, size)
  local coords = ROLE_COORDS[role]
  if not coords then return "" end
  size = size or 14
  return ROLE_ICON:format(size, size, coords)
end

-- The buffs with how many of the group bring each: { { buff, count } } in RG.BUFFS order
function RG.Buffs(classes)
  local list = {}
  for _, buff in ipairs(RG.BUFFS) do list[#list + 1] = { buff = buff, count = classes[buff.class] or 0 } end
  return list
end

function RG.RoleOf(spec, classFile)
  return (spec and RG.SPEC_ROLE[spec]) or CLASS_ROLE[classFile]
end

function RG.NextRole(role)
  for i, known in ipairs(RG.ROLES) do
    if known == role then return RG.ROLES[i % #RG.ROLES + 1] end
  end
  return "dps"
end

-- The raid list: what is stored and valid, else the default
function RG.Raids(stored)
  if type(stored) ~= "table" or type(stored.list) ~= "table" then
    return { ts = 0, list = RG.DEFAULT_RAIDS }
  end
  local list, seen = {}, {}
  for _, raid in ipairs(stored.list) do
    local id, name = type(raid) == "table" and Text(raid.id, 24), type(raid) == "table" and Text(raid.name)
    if id and name and SIZE_OK[raid.size] and not seen[id] then
      seen[id] = true
      list[#list + 1] = { id = id, name = name, size = raid.size }
    end
  end
  return { ts = IsInt(stored.ts) and stored.ts or 0, by = type(stored.by) == "string" and stored.by or nil, list = list }
end

-- The raids for a group size
function RG.RaidsFor(raids, size)
  local list = {}
  for _, raid in ipairs(raids.list) do
    if raid.size == size then list[#list + 1] = raid end
  end
  return list
end

function RG.RaidById(raids, id)
  for _, raid in ipairs(raids.list) do
    if raid.id == id then return raid end
  end
  return nil
end

-- A clean copy of a group, nil when it can't be used
function RG.Validate(raw, now)
  if type(raw) ~= "table" then return nil end
  local id = Text(raw.id, 40)
  if not id or not IsInt(raw.ts) or raw.ts <= 0 or (now and raw.ts > now + 86400) then return nil end
  if type(raw.by) ~= "string" or raw.by == "" then return nil end
  if raw.deleted then return { id = id, ts = raw.ts, by = raw.by, deleted = true } end
  if not SIZE_OK[raw.size] then return nil end
  local group = { id = id, ts = raw.ts, by = raw.by, size = raw.size, name = Text(raw.name) or "?",
    raid = Text(raw.raid, 24), when = Text(raw.when), members = {}, s = {}, b = {}, pool = Text(raw.pool, 40),
    loot = RG.LOOT_OK[raw.loot] and raw.loot or nil, opts = ns.DKP.LootOpts(raw.opts) }
  local seen = {}
  for _, entry in ipairs(type(raw.members) == "table" and raw.members or {}) do
    local name = type(entry) == "table" and Text(entry.n, 60)
    if name and not seen[ns.Names.Key(name)] and #group.members < raw.size then
      seen[ns.Names.Key(name)] = true
      group.members[#group.members + 1] = { n = name, r = ROLE_OK[entry.r] and entry.r or "dps" }
    end
  end
  -- the planner's places (slot 1..size, a group of five each) and the bench
  local placed, used = {}, {}
  for _, e in ipairs(type(raw.s) == "table" and raw.s or {}) do
    local slot, name = type(e) == "table" and e[1], type(e) == "table" and Text(e[2], 60)
    local key = name and ns.Names.Key(name)
    if IsInt(slot) and slot >= 1 and slot <= raw.size and key and not placed[key] and not used[slot] then
      placed[key], used[slot] = true, true
      group.s[#group.s + 1] = { slot, name, ROLE_OK[e[3]] and e[3] or nil }
    end
  end
  for _, n in ipairs(type(raw.b) == "table" and raw.b or {}) do
    local name = Text(n, 60)
    local key = name and ns.Names.Key(name)
    if key and not placed[key] and #group.b < RG.BENCH then
      placed[key] = true
      group.b[#group.b + 1] = name
    end
  end
  group.x = RG.CleanExternals(raw.x, placed)
  return group
end

-- Players from outside the guild in a line-up keep the class an officer gave them: x = { { name, classFile } }
RG.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLASS_OK = {}
for _, classFile in ipairs(RG.CLASSES) do CLASS_OK[classFile] = true end

-- A clean copy of x: only names in the line-up (inLineUp: { [nameKey] = true }), known classes, each once;
-- nil when none is left
function RG.CleanExternals(raw, inLineUp)
  if type(raw) ~= "table" then return nil end
  local list, seen = {}, {}
  for _, e in ipairs(raw) do
    local name = type(e) == "table" and Text(e[1], 60)
    local key = name and ns.Names.Key(name)
    if key and inLineUp[key] and not seen[key] and CLASS_OK[e[2]] and #list < 40 then
      seen[key] = true
      list[#list + 1] = { name, e[2] }
    end
  end
  return #list > 0 and list or nil
end

-- The class x gives name, nil when none
function RG.ExternalClass(x, name)
  local key = name and ns.Names.Key(name)
  for _, e in ipairs(type(x) == "table" and x or {}) do
    if ns.Names.Key(e[1]) == key then return e[2] end
  end
  return nil
end

-- x with name's class set (nil: taken out); a new list
function RG.SetExternalClass(x, name, classFile)
  local list, key = {}, ns.Names.Key(name)
  for _, e in ipairs(type(x) == "table" and x or {}) do
    if ns.Names.Key(e[1]) ~= key then list[#list + 1] = { e[1], e[2] } end
  end
  if CLASS_OK[classFile] then list[#list + 1] = { name, classFile } end
  return #list > 0 and list or nil
end

-- Takes a group when it is newer than the one stored. Returns true when taken.
function RG.Merge(groups, group)
  local have = groups[group.id]
  if type(have) == "table" and IsInt(have.ts) and have.ts >= group.ts then return false end
  groups[group.id] = group
  return true
end

-- { [gid] = ts } of the stored groups
function RG.Digest(groups)
  local digest = {}
  for id, group in pairs(type(groups) == "table" and groups or {}) do
    if type(group) == "table" and IsInt(group.ts) then digest[id] = group.ts end
  end
  return digest
end

-- The groups another client lacks or has older (by its digest)
function RG.Newer(groups, theirs)
  theirs = type(theirs) == "table" and theirs or {}
  local list = {}
  for id, group in pairs(type(groups) == "table" and groups or {}) do
    if type(group) == "table" and IsInt(group.ts) and group.ts > (tonumber(theirs[id]) or 0) then list[#list + 1] = group end
  end
  return list
end

-- Whether another client's digest names a group newer than mine
function RG.Behind(groups, theirs)
  for id, ts in pairs(type(theirs) == "table" and theirs or {}) do
    local have = type(groups) == "table" and groups[id]
    if tonumber(ts) and tonumber(ts) > ((type(have) == "table" and have.ts) or 0) then return true end
  end
  return false
end

-- The groups that are not deleted, by name
function RG.List(groups)
  local list = {}
  for _, group in pairs(type(groups) == "table" and groups or {}) do
    if type(group) == "table" and not group.deleted then list[#list + 1] = group end
  end
  table.sort(list, function(a, b)
    if a.name ~= b.name then return a.name:lower() < b.name:lower() end
    return a.id < b.id
  end)
  return list
end

-- How a group is made up: { tank, heal, dps, classes = { [classFile] = n } }; classOf(name) -> classFile
function RG.Composition(group, classOf)
  local counts = { tank = 0, heal = 0, dps = 0, classes = {} }
  for _, entry in ipairs(group.members or {}) do
    counts[entry.r] = (counts[entry.r] or 0) + 1
    local classFile = classOf and classOf(entry.n)
    if classFile then counts.classes[classFile] = (counts.classes[classFile] or 0) + 1 end
  end
  return counts
end

-- Whether name is in the group (on the bench too)
function RG.Has(group, name)
  local key = ns.Names.Key(name)
  for _, entry in ipairs(group.members or {}) do
    if ns.Names.Key(entry.n) == key then return true end
  end
  for _, n in ipairs(group.b or {}) do
    if ns.Names.Key(n) == key then return true end
  end
  return false
end
