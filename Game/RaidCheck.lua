-- Raid check, the game's side: reads the buffs of everyone in the group or raid (out of combat only, at
-- most every READ_GAP seconds: in combat the client hides others' buffs), the own weapon oil, health and
-- mana for the bars, and reports what is missing to the raid or party chat, but only on a click (RC-06).
-- In combat the last reading stays and the dashboard says from when (RC-07). Rules: Core/RaidCheck.lua.
-- The demo (Game/DKPDemo.lua) gets invented members with invented buffs; nothing is sent then.
local _, ns = ...

local GRC = {}
ns.GameRaidCheck = GRC

GRC.READ_GAP = 2
GRC.members = {}     -- the last reading (Core/RaidCheck.lua's members)
GRC.at = nil         -- when (ns.Now) it was read
GRC.frozen = false   -- in combat: the reading is from before
GRC.bars = {}        -- RC-12: { raidHp, tankHp, raidMana, healMana, dpsMana, alive, aliveHeal, aliveTank } 0..1
local lastRead = -math.huge
local names = {}     -- spellId -> name in the client's language (cached)

local function RC() return ns.RaidCheck end
-- the demo: its own (/ugm check demo, the demo window's button) or the DKP demo's invented raid
GRC.demo = false
local function Demo() return GRC.demo or (ns.GameDKP and ns.GameDKP.demo) end
GRC.InDemo = Demo

local function SpellName(id)
  if names[id] ~= nil then return names[id] or nil end
  local name
  if C_Spell and C_Spell.GetSpellName then name = ns.Try(C_Spell.GetSpellName, id) end
  if not name then name = ns.Try(rawget(_G, "GetSpellInfo"), id) end
  if type(name) ~= "string" or ns.IsSecret(name) or name == "" then name = false end
  names[id] = name
  return name or nil
end
GRC.SpellName = SpellName

local function SpellIcon(id)
  if type(id) == "string" then return id end
  local icon
  if C_Spell and C_Spell.GetSpellTexture then icon = ns.Try(C_Spell.GetSpellTexture, id) end
  if not icon then icon = ns.Try(rawget(_G, "GetSpellTexture"), id) end
  if icon and not ns.IsSecret(icon) then return icon end
  return nil
end

-- The icons with names resolved in the client's language (names of the class buffs: every rank counts)
local defs
function GRC.Defs()
  if defs then return defs end
  defs = RC().Defs()
  for _, def in ipairs(defs) do
    def.names = {}
    for _, id in ipairs(def.nameIds or {}) do
      local name = SpellName(id)
      if name then def.names[#def.names + 1] = name end
    end
    if def.nameOf then def.names[#def.names + 1] = SpellName(def.nameOf) end
    def.texture = SpellIcon(def.icon) or def.iconPath or "Interface\\Icons\\INV_Misc_QuestionMark"
  end
  return defs
end

-- The name of an icon: the spell's in the client's language, else the text of Locales/RaidCheck.lua
function GRC.Label(def)
  local text = ns.L["RC_" .. def.key]
  if text and text ~= "RC_" .. def.key then return text end
  return (type(def.icon) == "number" and SpellName(def.icon)) or def.key
end

local function InCombat()
  return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end
GRC.InCombat = InCombat

local function Units()
  local units = {}
  local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
  if IsInRaid and IsInRaid() then
    for i = 1, count do units[#units + 1] = { unit = "raid" .. i, index = i } end
  else
    units[1] = { unit = "player" }
    for i = 1, math.max(0, count - 1) do units[#units + 1] = { unit = "party" .. i } end
  end
  return units
end

local function Num(v) if type(v) == "number" and not ns.IsSecret(v) then return v end end

-- The buffs on a unit: ids (spellId -> seconds left, 0 no end), names (name -> left)
local function ReadAuras(unit)
  local ids, byName = {}, {}
  local now = GetTime()
  local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
  for i = 1, 40 do
    local name, id, expires
    if get then
      local aura = ns.Try(get, unit, i, "HELPFUL")
      if type(aura) ~= "table" then break end
      name, id, expires = aura.name, aura.spellId, aura.expirationTime
    else
      local n, _, _, _, _, e, _, _, _, s = ns.Try(rawget(_G, "UnitBuff"), unit, i)
      if not n then break end
      name, id, expires = n, s, e
    end
    if not ns.AnySecret(name, id, expires) then
      local left = (type(expires) == "number" and expires > 0) and math.max(1, expires - now) or 0
      if type(id) == "number" then ids[id] = left end
      if type(name) == "string" then byName[name] = left end
    end
  end
  return ids, byName
end

-- The own weapon oil: seconds left, 0 none
local function OwnOil()
  local has, ms = ns.Try(rawget(_G, "GetWeaponEnchantInfo"))
  if ns.AnySecret(has, ms) or not has then return 0 end
  return math.max(1, (Num(ms) or 0) / 1000)
end

-- Invented members for the demo: each lacks a few things, the same ones for the whole demo
local demoMembers
local function DemoMembers()
  if demoMembers then return demoMembers end
  demoMembers = {}
  local list = {}
  for _, p in ipairs(ns.GameDKPDemo and ns.GameDKPDemo.PEOPLE or {}) do list[#list + 1] = { p[1], p[2] } end
  local _, class = UnitClass("player")
  table.insert(list, 1, { ns.PlayerName(), class })
  local all = GRC.Defs()
  for i, p in ipairs(list) do
    local m = { name = p[1], classFile = p[2], ids = {}, names = {}, oil = (i % 3 == 0) and 0 or 1800 }
    for j, def in ipairs(all) do
      -- most have it; some lack it, some see it running out
      -- every third has it all; the others lack a thing or two, or see it running out
      local roll = (i % 3 == 1) and 99 or (i * 7 + j * 3) % 13
      if def.ids and def.ids[1] and roll > 1 then m.ids[def.ids[1]] = roll == 2 and 300 or 3600 end
    end
    m.dead = i == 9
    m.afk = i == 5
    m.away = i == 12
    demoMembers[#demoMembers + 1] = m
  end
  return demoMembers
end
function GRC.DemoReset() demoMembers = nil end

-- The raid check's own demo: invented raiders with invented buffs and bars, nothing is sent (the reports
-- and whispers only printed). On: the dashboard opens; off: the real group again.
function GRC.DemoToggle(on)
  if on == nil then on = not GRC.demo end
  GRC.demo = on and true or false
  demoMembers = nil
  if ns.GameRaidCDs then ns.GameRaidCDs.DemoReset() end
  ns.Print(GRC.demo and ns.L.RC_DEMO_ON or ns.L.RC_DEMO_OFF)
  GRC.Read(true)
  if GRC.demo and ns.UI.RaidCheck then ns.UI.RaidCheck.Show() end
  ns.Fire("DEMO")
end

local function Avg(sum, n) return n > 0 and sum / n or nil end

-- RC-12: health and mana of the raid, by role (line-up or spec, Game/RaidGroups.lua). A secret value
-- keeps the bar at its last reading.
local function ReadBars(list)
  local hp, hpN, tankHp, tankN, mana, manaN, healMana, healN, dpsMana, dpsN = 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
  local alive, all, aliveHeal, heals, aliveTank, tanks = 0, 0, 0, 0, 0, 0
  local secret = false
  for _, u in ipairs(list) do
    local unit, m = u.unit, u.member
    if m and not m.offline then
      local role = ns.GameRaidGroups and ns.GameRaidGroups.RoleOf({ name = m.name, key = ns.Names.Key(m.name), classFile = m.classFile })
      all = all + 1
      if role == "heal" then heals = heals + 1 elseif role == "tank" then tanks = tanks + 1 end
      if not m.dead then
        alive = alive + 1
        if role == "heal" then aliveHeal = aliveHeal + 1 elseif role == "tank" then aliveTank = aliveTank + 1 end
      end
      local h, hm = ns.Try(UnitHealth, unit), ns.Try(UnitHealthMax, unit)
      local kind = ns.Try(UnitPowerType, unit)
      local p, pm = ns.Try(UnitPower, unit, 0), ns.Try(UnitPowerMax, unit, 0)
      if ns.AnySecret(h, hm, kind, p, pm) then
        secret = true
      else
        if Num(hm) and hm > 0 and not m.dead then
          hp, hpN = hp + h / hm, hpN + 1
          if role == "tank" then tankHp, tankN = tankHp + h / hm, tankN + 1 end
        end
        if kind == 0 and Num(pm) and pm > 0 and not m.dead then
          mana, manaN = mana + p / pm, manaN + 1
          if role == "heal" then healMana, healN = healMana + p / pm, healN + 1
          elseif role ~= "tank" then dpsMana, dpsN = dpsMana + p / pm, dpsN + 1 end
        end
      end
    end
  end
  if secret then return end
  local b = GRC.bars
  b.raidHp, b.tankHp, b.raidMana = Avg(hp, hpN), Avg(tankHp, tankN), Avg(mana, manaN)
  b.healMana, b.dpsMana = Avg(healMana, healN), Avg(dpsMana, dpsN)
  b.alive, b.aliveHeal, b.aliveTank = Avg(alive, all), Avg(aliveHeal, heals), Avg(aliveTank, tanks)
end

-- Reads the group anew (out of combat only, at most every READ_GAP seconds unless forced). Fires RAIDCHECK.
function GRC.Read(force)
  if Demo() then
    GRC.members, GRC.at, GRC.frozen = DemoMembers(), ns.Now(), false
    local b = GRC.bars
    b.raidHp, b.tankHp, b.raidMana, b.healMana, b.dpsMana = 0.92, 0.81, 0.74, 0.58, 0.86
    b.alive, b.aliveHeal, b.aliveTank = 14 / 15, 1, 1
    ns.Fire("RAIDCHECK")
    return
  end
  if InCombat() then
    if not GRC.frozen then GRC.frozen = true; ns.Fire("RAIDCHECK") end
    return
  end
  if not force and GetTime() - lastRead < GRC.READ_GAP then return end
  lastRead = GetTime()
  GRC.frozen = false
  local members, list = {}, {}
  local zone = ns.Try(rawget(_G, "GetRealZoneText"))
  if ns.IsSecret(zone) then zone = nil end
  local inGroup = IsInGroup and IsInGroup()
  if inGroup then
    for _, u in ipairs(Units()) do
      local name, last = ns.Try(UnitName, u.unit)
      if name and not ns.AnySecret(name, last) then
        local full = ns.Names.FromUnit(name, last)
        local _, classFile = ns.Try(UnitClass, u.unit)
        if ns.IsSecret(classFile) then classFile = nil end
        local m = { name = full, classFile = classFile }
        -- the role for the elixirs (line-up or spec, Game/RaidGroups.lua)
        if ns.GameRaidGroups then
          local ok, role = pcall(ns.GameRaidGroups.RoleOf, { name = full, key = ns.Names.Key(full), classFile = classFile })
          m.role = ok and role or nil
        end
        local connected = ns.Try(UnitIsConnected, u.unit)
        m.offline = connected == false
        if not m.offline then
          m.ids, m.names = ReadAuras(u.unit)
          local dead = ns.Try(UnitIsDeadOrGhost, u.unit)
          m.dead = not ns.IsSecret(dead) and dead == true
          local afk = ns.Try(UnitIsAFK, u.unit)
          m.afk = not ns.IsSecret(afk) and afk == true
          if u.index and zone then
            local _, _, _, _, _, _, theirZone = ns.Try(rawget(_G, "GetRaidRosterInfo"), u.index)
            m.away = type(theirZone) == "string" and not ns.IsSecret(theirZone) and theirZone ~= "" and theirZone ~= zone
          end
        else
          m.ids, m.names = {}, {}
        end
        -- the oil: the own one, the others' from their cooldown report (RCD, Game/RaidCooldowns.lua)
        if ns.Names.Same(full, ns.PlayerName()) then m.oil = OwnOil()
        elseif ns.GameRaidCDs then m.oil = ns.GameRaidCDs.OilOf(full) end
        members[#members + 1] = m
        list[#list + 1] = { unit = u.unit, member = m }
      end
    end
  end
  GRC.members, GRC.at = members, ns.Now()
  ReadBars(list)
  ns.Fire("RAIDCHECK")
end

-- The bars only (the dashboard asks every second while it is shown; in combat the values may be hidden)
function GRC.ReadBars()
  if Demo() or not (IsInGroup and IsInGroup()) then return end
  local list = {}
  local byName = {}
  for _, m in ipairs(GRC.members) do byName[ns.Names.Key(m.name)] = m end
  for _, u in ipairs(Units()) do
    local name, last = ns.Try(UnitName, u.unit)
    if name and not ns.AnySecret(name, last) then
      local m = byName[ns.Names.Key(ns.Names.FromUnit(name, last))]
      if m then
        local dead = ns.Try(UnitIsDeadOrGhost, u.unit)
        if not ns.IsSecret(dead) then m.dead = dead == true end
        list[#list + 1] = { unit = u.unit, member = m }
      end
    end
  end
  ReadBars(list)
end

-- The dashboard's numbers now (Core/RaidCheck.lua RC.Evaluate)
function GRC.Results()
  local config = ns.GameDKP.Config()
  return RC().Evaluate(GRC.members, GRC.Defs(), { flask = config.rcFlask or "either", off = ns.Settings().raidCheckOff })
end

function GRC.NotReady()
  if #GRC.members == 0 then return nil end
  return RC().NotReady(GRC.Results())
end

-- Switches an icon's check off or on again (RC-10); settings.raidCheckOff keeps only what is off
function GRC.ToggleOff(key)
  local s = ns.Settings()
  if type(s.raidCheckOff) ~= "table" then s.raidCheckOff = {} end
  s.raidCheckOff[key] = not s.raidCheckOff[key] or nil
  if next(s.raidCheckOff) == nil then s.raidCheckOff = nil end
  ns.Fire("RAIDCHECK")
end

-- Reporting -------------------------------------------------------------------------------------------------

function GRC.Blocked() return ns.ChatLockdown() end

local function Channel() return (IsInRaid and IsInRaid()) and "RAID" or "PARTY" end

local sending = {}
local function Pump()
  local line = table.remove(sending, 1)
  if not line then return end
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or rawget(_G, "SendChatMessage")
  if send then pcall(send, line.text, line.channel, nil, line.target) end
  if #sending > 0 then C_Timer.After(0.3, Pump) end
end
local function Send(text, channel, target)
  local idle = #sending == 0
  sending[#sending + 1] = { text = text, channel = channel, target = target }
  if idle then Pump() end -- (the first line inside the click, the rest a moment apart)
end

-- Reports what is missing (RC-05): kind "boss" | "trash"; only: one icon's key (shift-click). Returns
-- true, or nil and "blocked" | "none" | "group".
function GRC.Report(kind, only)
  if GRC.Blocked() then return nil, "blocked" end
  local L = ns.L
  local lines = RC().Lines(GRC.Results(), kind, GRC.Label, L.RC_REPORT_HEAD, only)
  if not lines then return nil, "none" end
  if Demo() then
    for _, line in ipairs(lines) do ns.Print("|cffff9933[Demo " .. Channel():lower() .. "]|r " .. line) end
    return true
  end
  if not (IsInGroup and IsInGroup()) then return nil, "group" end
  for _, line in ipairs(lines) do Send(line, Channel()) end
  return true
end

-- Whispers the members that lack one icon's buff (RC-10, ctrl-click)
function GRC.Whisper(key)
  if GRC.Blocked() then return nil, "blocked" end
  for _, r in ipairs(GRC.Results()) do
    if r.def.key == key and not r.dark and #r.missing > 0 then
      local text = ns.L.RC_WHISPER:format(GRC.Label(r.def))
      for _, name in ipairs(r.missing) do
        if Demo() then
          ns.Print("|cffff9933[Demo whisper " .. name .. "]|r " .. text)
        elseif not ns.Names.Same(name, ns.PlayerName()) then
          Send(text, "WHISPER", ns.Names.ToServer(name))
        end
      end
      return true
    end
  end
  return nil, "none"
end

-- A ready check (RC-09): leader and assistants only
function GRC.MayReadyCheck()
  if Demo() then return true end
  if not (IsInGroup and IsInGroup()) then return false end
  return (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (IsInRaid() and UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end

function GRC.ReadyCheck()
  if Demo() then ns.Print("|cffff9933[Demo]|r " .. ns.L.RC_READY_DEMO) return true end
  if not GRC.MayReadyCheck() then return nil end
  local run = rawget(_G, "DoReadyCheck")
  return run and pcall(run) or nil
end

-- /ugm check buffs: the own buffs with their spell IDs (RC-08), so the guild can add missing consumables
function GRC.ListOwn()
  local ids = ReadAuras("player")
  local list = {}
  for id, left in pairs(ids) do list[#list + 1] = { id = id, left = left } end
  table.sort(list, function(a, b) return a.id < b.id end)
  ns.Print(ns.L.RC_BUFFS_HEAD:format(#list))
  for _, e in ipairs(list) do
    ns.Print(("%d  %s%s"):format(e.id, SpellName(e.id) or "?", e.left > 0 and ("  (" .. math.floor(e.left / 60) .. " min)") or ""))
  end
end

-- Events --------------------------------------------------------------------------------------------------

local pending
local function Soon()
  if pending then return end
  pending = true
  C_Timer.After(GRC.READ_GAP, function()
    pending = nil
    ns.SafeCall(GRC.Read)
  end)
end

local events = {
  READY_CHECK = function()
    GRC.Read(true)
    if ns.Settings().raidCheckAuto ~= false and ns.UI.RaidCheck then ns.UI.RaidCheck.Show() end
  end,
  GROUP_ROSTER_UPDATE = Soon,
  UNIT_AURA = function(unit)
    if type(unit) == "string" and not ns.IsSecret(unit) and (unit == "player" or unit:match("^raid") or unit:match("^party")) then Soon() end
  end,
  UNIT_INVENTORY_CHANGED = function(unit) if unit == "player" then Soon() end end,
  PLAYER_REGEN_ENABLED = function() GRC.Read(true) end,
  PLAYER_REGEN_DISABLED = function() GRC.Read() end,
  ENCOUNTER_START = function() GRC.Read() end,
  ENCOUNTER_END = function() C_Timer.After(1, function() ns.SafeCall(GRC.Read, true) end) end,
  PLAYER_ENTERING_WORLD = Soon,
}
local frame = ns.CreateFrame("Frame")
for event in pairs(events) do pcall(frame.RegisterEvent, frame, event) end
frame:SetScript("OnEvent", function(_, event, ...) ns.SafeCall(events[event], ...) end)
