-- The own character stats from the game (record in Core/CharStats.lua): what the character pane shows,
-- talents, base stats, gear, enchantments and set bonuses in it. Read out of combat only (in combat the
-- game gives them secret), a few seconds after login, gear or talent changes and once a minute; stored
-- when Core/CharStats.lua's CharStats.Takes says so and sent beside the own gear (only with
-- settings.share). Buffs count into what the game gives: their number goes with the reading, and one with
-- fewer buffs replaces one with more. On WoW Forever hit is the gear's rating converted by the game
-- (GetCombatRatingBonus) plus the talents' modifier, as the character pane adds them; a client without
-- ratings gives the modifier alone. Any secret value stops a reading: nothing secret is stored.
local _, ns = ...
local CS = ns.CharStats

local GameCharStats = {}
ns.GameCharStats = GameCharStats

local REFRESH = 86400 -- unchanged own stats are stored and sent anew after this many seconds
local WAIT = 3        -- seconds after an event: several events in a row are one reading
local TICK = 60       -- seconds between readings without an event
local SHARE_WAIT = 20 -- seconds between sends of the own stats (buffs coming and going)

local G = _G
local function Call(name, ...) return ns.Try(rawget(G, name), ...) end

local secret = false -- a value of the reading running now was secret

-- the sum of numbers, nil when any is secret (the reading then stores nothing); nil values count as 0
local function Sum(...)
  local total = 0
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if ns.IsSecret(v) then
      secret = true
      return nil
    end
    if type(v) == "number" then total = total + v end
  end
  return total
end

local function Num(v)
  if ns.IsSecret(v) then
    secret = true
    return nil
  end
  return type(v) == "number" and v or nil
end

-- the highest of fn(2) .. fn(7) (the spell schools without physical)
local function BestSchool(name)
  local best
  for school = 2, 7 do
    local v = Num(Call(name, school))
    if v and (not best or v > best) then best = v end
  end
  return best
end

local function Rating(id)
  local cr = rawget(G, id)
  if type(cr) ~= "number" then return 0 end
  return Num(Call("GetCombatRatingBonus", cr)) or 0
end

-- The helpful auras on the player, nil when the game gives none or a secret
local function Buffs()
  local count = 0
  local auras = rawget(G, "C_UnitAuras")
  local byIndex = type(auras) == "table" and auras.GetAuraDataByIndex
  for i = 1, 80 do
    local data
    if byIndex then
      data = ns.Try(byIndex, "player", i, "HELPFUL")
    else
      data = Call("UnitBuff", "player", i)
    end
    if ns.IsSecret(data) then return nil end
    if not data then break end
    count = count + 1
  end
  return math.min(count, CS.MAX_BUFFS)
end

-- What the reading belongs to: level, the worn items and the talent points
local function Signature(guild, key)
  local parts = { tostring(Call("UnitLevel", "player")) }
  for slot = 1, 19 do
    local link = Call("GetInventoryItemLink", "player", slot)
    if ns.IsSecret(link) then return nil end
    parts[#parts + 1] = type(link) == "string" and (link:match("item:([%-%d:]+)") or link) or "-"
  end
  local tal = type(guild.talents) == "table" and guild.talents[key]
  if type(tal) == "table" and type(tal.trees) == "table" then
    parts[#parts + 1] = table.concat({ tostring(tal.trees[1]), tostring(tal.trees[2]), tostring(tal.trees[3]) }, "/")
  end
  return table.concat(parts, ";")
end

-- The own stats as the game gives them now: { [key] = number }, nil in combat or when any is secret
function GameCharStats.Read()
  if Call("InCombatLockdown") or Call("UnitAffectingCombat", "player") then return nil end
  local check = rawget(G, "C_Secrets")
  if type(check) == "table" and ns.Try(check.ShouldUnitStatsBeSecret) == true then return nil end
  secret = false
  local raw = {}
  local function Stat(index) return Num((select(2, Call("UnitStat", "player", index)))) end
  raw.str, raw.agi, raw.sta, raw.int, raw.spi = Stat(1), Stat(2), Stat(3), Stat(4), Stat(5)
  raw.hp = Num(Call("UnitHealthMax", "player"))
  local powerType = Num((Call("UnitPowerType", "player")))
  if powerType == 0 then raw.mana = Num(Call("UnitPowerMax", "player", 0)) end
  raw.arm = Num((select(2, Call("UnitArmor", "player"))))
  raw.ap = Num(Sum(Call("UnitAttackPower", "player")))
  raw.rap = Num(Sum(Call("UnitRangedAttackPower", "player")))
  raw.hit = Num(Sum(Rating("CR_HIT_MELEE"), Call("GetHitModifier")))
  raw.crit = Num(Call("GetCritChance"))
  raw.rcrit = Num(Call("GetRangedCritChance"))
  raw.sp = BestSchool("GetSpellBonusDamage")
  raw.heal = Num(Call("GetSpellBonusHealing"))
  raw.shit = Num(Sum(Rating("CR_HIT_SPELL"), Call("GetSpellHitModifier")))
  raw.scrit = BestSchool("GetSpellCritChance")
  if powerType == 0 then
    local regen = Num((Call("GetManaRegen")))
    raw.mp5 = regen and regen * 5 or nil
  end
  local defense = rawget(G, "UnitDefenseSkill") and Sum(Call("UnitDefenseSkill", "player"))
    or Sum(Call("UnitDefense", "player"))
  raw.def = Num(defense)
  raw.dodge = Num(Call("GetDodgeChance"))
  raw.parry = Num(Call("GetParryChance"))
  raw.block = Num(Call("GetBlockChance"))
  raw.bv = Num(Call("GetShieldBlock"))
  local function Resist(index) return Num((select(2, Call("UnitResistance", "player", index)))) end
  raw.rfire, raw.rnat, raw.rfrost, raw.rshad, raw.rarc = Resist(2), Resist(3), Resist(4), Resist(5), Resist(6)
  if secret then return nil end
  local v, any = {}, false
  for key, value in pairs(raw) do
    local n = CS.Round(key, value)
    if n then
      v[key] = n
      any = true
    end
  end
  -- health 0 or nothing at all: the client has not loaded the character yet
  if not any or not v.hp or v.hp <= 0 then return nil end
  return v
end

local function Book(guild)
  if type(guild.charStats) ~= "table" then guild.charStats = {} end
  return guild.charStats
end

local shareTimer
local function Share(key)
  if shareTimer or not (ns.Sync and ns.Sync.ShareGear) then return end
  shareTimer = C_Timer.NewTimer(SHARE_WAIT, function()
    shareTimer = nil
    if ns.Settings().share then ns.Sync.ShareGear(key) end
  end)
end

-- Reads the own stats and stores them when they replace the stored ones. force: stored and sent anew even
-- when unchanged (someone holds a newer record of this character, Game/Sync.lua)
function GameCharStats.ReadOwn(force)
  if ns.Anon.on then return end
  local guild = ns.GuildData()
  if not guild then return end
  local v = GameCharStats.Read()
  if not v then return end
  local b = Buffs()
  local key = ns.Names.Key(ns.PlayerName())
  local sig = Signature(guild, key)
  if not b or not sig then return end
  local book = Book(guild)
  local have = book[key]
  local now = ns.Now()
  if not force and not CS.Takes(have, v, b, sig, now, REFRESH) then return end
  local ts = math.max(now, type(have) == "table" and type(have.ts) == "number" and have.ts + 1 or 0)
  book[key] = { ts = ts, src = "self", b = b, sig = sig, v = v }
  ns.Fire("CHARSTATS", key)
  if ns.Settings().share then Share(key) end
end

local timer
local function Soon()
  if timer then return end
  timer = C_Timer.NewTimer(WAIT, function()
    timer = nil
    ns.SafeCall(GameCharStats.ReadOwn)
  end)
end

local events = ns.CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "CHARACTER_POINTS_CHANGED",
  "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED", "TRAIT_CONFIG_UPDATED" }) do
  pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", Soon)
C_Timer.NewTicker(TICK, Soon)
