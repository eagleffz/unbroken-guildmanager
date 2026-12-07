-- The real character stats of guild members, pure: what the game's character pane shows (talents, base
-- stats, gear, enchantments and set bonuses in it), read by each member's own UnbrokenGM out of combat
-- (Game/CharStats.lua) and sent beside their gear. Buffs active at the reading are in it too; a reading
-- with fewer buffs replaces one with more until the gear, the talents or the level change.
--   guild.charStats[nameKey] = { ts = when read, src = "self"|"relay", b = helpful buffs at the reading,
--     sig = what the reading belongs to (own record only, never sent), v = { [key] = number } }
-- On the wire it rides in the GEAR message as v = { ts, src, b, v } (Game/Sync.lua); older UnbrokenGM
-- versions ignore the field.
local _, ns = ...

local CharStats = {}
ns.CharStats = CharStats

CharStats.MAX_AGE = 60 * 86400
CharStats.MAX_BUFFS = 100

-- the classes for whom a group of stats means something
local MELEE = { WARRIOR = true, ROGUE = true, HUNTER = true, PALADIN = true, SHAMAN = true, DRUID = true }
local CASTER = { MAGE = true, WARLOCK = true, PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true }
local RANGED = { HUNTER = true }
local PARRY = { WARRIOR = true, PALADIN = true, ROGUE = true, HUNTER = true, SHAMAN = true }
local BLOCK = { WARRIOR = true, PALADIN = true, SHAMAN = true }

-- The stats in the order shown: key, text key, pct = a chance in percent, always = shown at 0 too,
-- classes = only for these classes (any class when the member's class is unknown)
CharStats.LIST = {
  { "hp", "GS_HEALTH", always = true },
  { "mana", "GS_MANA", classes = CASTER },
  { "sta", "GS_STAMINA", always = true },
  { "arm", "GS_ARMOR", always = true },
  { "str", "GS_STRENGTH" },
  { "agi", "GS_AGILITY" },
  { "int", "GS_INTELLECT", classes = CASTER },
  { "spi", "GS_SPIRIT" },
  { "ap", "GS_AP", classes = MELEE },
  { "rap", "GS_RAP", classes = RANGED },
  { "hit", "GS_HIT", pct = true, classes = MELEE, always = true },
  { "crit", "GS_CRIT", pct = true, classes = MELEE },
  { "rcrit", "GS_RANGED_CRIT", pct = true, classes = RANGED },
  { "sp", "GS_SPELL_POWER", classes = CASTER },
  { "heal", "GS_HEALING", classes = CASTER },
  { "shit", "GS_SPELL_HIT", pct = true, classes = CASTER, always = true },
  { "scrit", "GS_SPELL_CRIT", pct = true, classes = CASTER },
  { "mp5", "GS_MP5", classes = CASTER },
  { "def", "GS_DEFENSE" },
  { "dodge", "GS_DODGE", pct = true },
  { "parry", "GS_PARRY", pct = true, classes = PARRY },
  { "block", "GS_BLOCK", pct = true, classes = BLOCK },
  { "bv", "GS_BLOCK_VALUE", classes = BLOCK },
  { "rfire", "GS_RES_FIRE" },
  { "rnat", "GS_RES_NATURE" },
  { "rfrost", "GS_RES_FROST" },
  { "rshad", "GS_RES_SHADOW" },
  { "rarc", "GS_RES_ARCANE" },
}
local KNOWN = {}
for _, stat in ipairs(CharStats.LIST) do KNOWN[stat[1]] = stat end

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function IsValue(n) return type(n) == "number" and n == n and n > -1e7 and n < 1e7 end

-- A value as stored and sent: chances to two decimals, everything else whole
function CharStats.Round(key, value)
  local stat = KNOWN[key]
  if not stat or not IsValue(value) then return nil end
  if stat.pct then return math.floor(value * 100 + 0.5) / 100 end
  return math.floor(value + 0.5)
end

local function Values(raw)
  if type(raw) ~= "table" then return nil end
  local v, any = {}, false
  for key, value in pairs(raw) do
    local n = type(key) == "string" and CharStats.Round(key, value)
    if n then
      v[key] = n
      any = true
    end
  end
  return any and v or nil
end

-- A record from the guild (wire form) as stored, or nil
function CharStats.Validate(raw, now)
  if type(raw) ~= "table" or not IsInt(raw.ts) or raw.ts <= 0 or raw.ts > now + 300 then return nil end
  local v = Values(raw.v)
  if not v then return nil end
  local b = IsInt(raw.b) and raw.b >= 0 and raw.b <= CharStats.MAX_BUFFS and raw.b or nil
  return { ts = raw.ts, src = raw.src == "self" and "self" or "relay", b = b, v = v }
end

-- The wire form of a stored record
function CharStats.Wire(rec)
  return { ts = rec.ts, src = rec.src, b = rec.b, v = rec.v }
end

-- A stored record young enough to show and send, else nil
function CharStats.Usable(rec, now)
  if type(rec) ~= "table" or not IsInt(rec.ts) or type(rec.v) ~= "table" then return nil end
  if now - rec.ts > CharStats.MAX_AGE then return nil end
  return rec
end

-- Newer wins; at the same time the member's own reading wins. True when rec was taken.
function CharStats.Merge(book, key, rec)
  if type(rec) ~= "table" or not IsInt(rec.ts) or type(rec.v) ~= "table" then return false end
  local have = book[key]
  if type(have) == "table" and type(have.ts) == "number" then
    if have.ts > rec.ts then return false end
    if have.ts == rec.ts and (rec.src ~= "self" or have.src == "self") then return false end
  end
  book[key] = rec
  return true
end

-- Whether two value tables hold the same numbers
function CharStats.SameValues(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  for key, value in pairs(a) do
    if b[key] ~= value then return false end
  end
  for key in pairs(b) do
    if a[key] == nil then return false end
  end
  return true
end

-- Whether a new own reading (values v, buffs b, signature sig) replaces the stored one (have): another
-- signature (gear, talents, level), fewer buffs, as many buffs with other values, or a day old
function CharStats.Takes(have, v, b, sig, now, refresh)
  if type(have) ~= "table" or have.src ~= "self" or type(have.v) ~= "table" or have.sig ~= sig then return true end
  local hb = IsInt(have.b) and have.b or CharStats.MAX_BUFFS
  if b < hb then return true end
  if b > hb then return false end
  if not CharStats.SameValues(have.v, v) then return true end
  return type(have.ts) ~= "number" or now - have.ts >= refresh
end

-- The rows to show of record rec for class classFile: { { textKey, value, pct } }
function CharStats.Rows(rec, classFile)
  local rows = {}
  for _, stat in ipairs(CharStats.LIST) do
    local value = rec.v[stat[1]]
    local fits = not stat.classes or not classFile or stat.classes[classFile]
    if fits and (value and value ~= 0 or (stat.always and value)) then
      rows[#rows + 1] = { stat[2], value, stat.pct }
    end
  end
  return rows
end

-- Removes the records of members not in keep. Returns how many were removed.
function CharStats.Prune(book, keep)
  local removed = 0
  for key in pairs(book) do
    if not keep[key] then
      book[key] = nil
      removed = removed + 1
    end
  end
  return removed
end
