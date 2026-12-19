-- Raid cooldowns, the game's side: reads the own long cooldowns (live, also in combat), sends them to the
-- group (RCD) and takes in the others' (only from players with the Guildmanager). Asks the group with RCDQ
-- after joining and after /reload. Nothing is queued while the game locks addon messages (a boss fight);
-- afterwards the own state goes out once (CD-06). Running timers outlive /reload (UnbrokenGMDB.raidCDs,
-- CD-08). Rules and the bars' order: Core/RaidCooldowns.lua; the bars: UI/RaidCooldowns.lua.
local _, ns = ...

local GRCD = {}
ns.GameRaidCDs = GRCD

GRCD.state = {}    -- [nameKey] = { name, classFile, ts, s = { [key] = readyAt | 0 }, o, stale }
GRCD.manual = {}   -- [nameKey][key] = readyAt | 0: set by hand on this screen (CD-13)
GRCD.pullAt = nil  -- a boss fight's start (ns.Now): the bars are "as of the pull" (CD-05)
local own = {}     -- the own spells: [key] = readyAt | 0 (learned ones only)
local asked = {}   -- spell IDs others asked for (RCDQ): reported too, when learned

local function RCD() return ns.RaidCDs end
-- the demo: the cooldowns' own (/ugm cds demo, the demo window's button, the bars' menu), or the raid
-- check's or the DKP demo's invented raid
GRCD.demo = false
local function InDemo() return GRCD.demo or (ns.GameRaidCheck and ns.GameRaidCheck.InDemo()) or false end
GRCD.InDemo = InDemo
local function InGroup() return IsInGroup and IsInGroup() or false end

-- the spells tracked (the list's and the added ones, CD-09)
local defs, defsFor
function GRCD.Defs()
  local added = ns.Settings().raidCDsOwn
  local sig = type(added) == "table" and table.concat(added, ",") or ""
  if defs and defsFor == sig then return defs end
  defs, defsFor = RCD().Defs(type(added) == "table" and added or nil), sig
  return defs
end

function GRCD.Name(def)
  local name = ns.GameRaidCheck and ns.GameRaidCheck.SpellName(tonumber(def.key))
  if not name and def.casts then name = ns.GameRaidCheck.SpellName(def.casts[1]) end
  return name or ("#" .. def.key)
end

function GRCD.Icon(def)
  if def.texture then return def.texture end
  local id = tonumber(def.key)
  local icon
  if C_Spell and C_Spell.GetSpellTexture then icon = ns.Try(C_Spell.GetSpellTexture, id) end
  if not icon then icon = ns.Try(rawget(_G, "GetSpellTexture"), id) end
  if not icon or ns.IsSecret(icon) then return "Interface\\Icons\\INV_Misc_QuestionMark" end
  def.texture = icon
  return icon
end

-- Reading the own cooldowns ----------------------------------------------------------------------------

-- A cooldown begun before the client started can come with a start 2^32 ms in the future (as in
-- Game/Cooldowns.lua); it is turned back. Never more than the duration.
local WRAP = 2 ^ 32 / 1000
local function Remaining(start, duration)
  local now = GetTime()
  if start > now then start = start - WRAP end
  return math.min(duration, math.max(0, start + duration - now))
end

local function Known(id)
  local known = ns.Try(rawget(_G, "IsPlayerSpell"), id)
  if known == nil then known = ns.Try(rawget(_G, "IsSpellKnown"), id) end
  if ns.IsSecret(known) then return nil end
  return known == true
end

-- seconds left of a spell's or item's cooldown, nil when hidden
local function SpellLeft(id)
  local start, duration
  local cs = rawget(_G, "C_Spell")
  local info = cs and ns.Try(rawget(cs, "GetSpellCooldown"), id)
  if type(info) == "table" then start, duration = info.startTime, info.duration
  else start, duration = ns.Try(rawget(_G, "GetSpellCooldown"), id) end
  if ns.AnySecret(start, duration) then return nil end
  if type(start) ~= "number" or type(duration) ~= "number" or duration <= 2 or start <= 0 then return 0 end
  return Remaining(start, duration)
end

local function ItemLeft(id)
  local container = rawget(_G, "C_Container")
  local get = (container and rawget(container, "GetItemCooldown")) or rawget(_G, "GetItemCooldown")
  if not get then return 0 end
  local start, duration = ns.Try(get, id)
  if ns.AnySecret(start, duration) then return nil end
  if type(start) ~= "number" or type(duration) ~= "number" or duration <= 2 or start <= 0 then return 0 end
  return Remaining(start, duration)
end

-- Reads the own spells anew (a hidden value keeps the last one). Returns true when something changed.
function GRCD.ReadOwn()
  local now = ns.Now()
  local changed = false
  for _, def in ipairs(GRCD.Defs()) do
    local rank
    for _, id in ipairs(def.ranks) do
      if Known(id) then rank = id end
    end
    if not rank then
      if own[def.key] ~= nil then own[def.key] = nil; changed = true end
    elseif rank then
      local left = SpellLeft(rank)
      for _, item in ipairs(def.items or {}) do
        local l = ItemLeft(item)
        if l == nil then left = nil break end
        if left and l > left then left = l end
      end
      if left ~= nil then
        local at = left > 0 and math.floor(now + left + 0.5) or 0
        -- (a second off is the clock's rounding, not a change)
        if own[def.key] == nil or math.abs((own[def.key] or 0) - at) > 2 then changed = true end
        own[def.key] = at
      end
    end
  end
  for key in pairs(asked) do
    local id = tonumber(key)
    if id and own[key] == nil and Known(id) then
      local left = SpellLeft(id)
      if left then own[key] = left > 0 and math.floor(now + left + 0.5) or 0; changed = true end
    end
  end
  return changed
end

local function OilUntil()
  local has, ms = ns.Try(rawget(_G, "GetWeaponEnchantInfo"))
  if ns.AnySecret(has, ms) or not has or type(ms) ~= "number" then return 0 end
  return math.floor(ns.Now() + ms / 1000)
end

local function OwnState()
  local _, classFile = UnitClass("player")
  local s = {}
  for key, at in pairs(own) do s[key] = at end
  return { name = ns.PlayerName(), classFile = classFile, ts = ns.Now(), s = s, o = OilUntil() }
end

-- Keeping the running timers over /reload (CD-08) ------------------------------------------------------

local function Save()
  local db = ns.DB()
  if not db then return end
  local now, keep = ns.Now(), {}
  for key, st in pairs(GRCD.state) do
    local s, any = {}, false
    for spell, at in pairs(st.s or {}) do
      if at > now then s[spell] = at; any = true end
    end
    if any then keep[key] = { name = st.name, classFile = st.classFile, ts = st.ts, s = s } end
  end
  db.raidCDs = next(keep) and keep or nil
end

local function Load()
  local db = ns.DB()
  local saved = db and db.raidCDs
  if type(saved) ~= "table" then return end
  local now = ns.Now()
  for key, st in pairs(saved) do
    if type(st) == "table" and type(st.s) == "table" and type(st.name) == "string" then
      local s, any = {}, false
      for spell, at in pairs(st.s) do
        if type(spell) == "string" and type(at) == "number" and at > now then s[spell] = at; any = true end
      end
      if any and not GRCD.state[key] then
        GRCD.state[key] = { name = st.name, classFile = st.classFile, ts = st.ts, s = s, stale = true }
      end
    end
  end
  Save() -- (the expired ones go)
end

-- Sending ---------------------------------------------------------------------------------------------

local pendingLock = false -- the state is owed once the lock ends
local sendTimer

local function SendNow()
  sendTimer = nil
  if InDemo() and not (ns.GameDKP and ns.GameDKP.demo) then return end -- (the raid check's demo: nothing goes out)
  if not InGroup() and not (ns.GameDKP and ns.GameDKP.demo) then return end
  if ns.ChatLockdown() then pendingLock = true return end
  pendingLock = false
  local st = OwnState()
  ns.GameDKP.Send("RCD", { s = st.s, o = st.o }, "GROUP")
end

-- Sends the own state a moment later (several reasons at once go out as one)
function GRCD.Send(delay)
  if sendTimer then return end
  sendTimer = true
  C_Timer.After(delay or 1, function() ns.SafeCall(SendNow) end)
end

function GRCD.Ask()
  if InDemo() or not InGroup() or ns.ChatLockdown() then return end
  local added = ns.Settings().raidCDsOwn
  ns.GameDKP.Send("RCDQ", { w = type(added) == "table" and added or {} }, "GROUP")
end

local GROUP = ns.GameDKP.GROUP

function GROUP.RCD(d, sender)
  if ns.Names.Same(sender, ns.PlayerName()) then return end
  local now = ns.Now()
  local st = RCD().Check(d, now)
  if not st then return end
  local key = ns.Names.Key(sender)
  local old = GRCD.state[key]
  st.name, st.ts = sender, now
  st.classFile = old and old.classFile or nil
  local m = ns.GameDKP.Member and ns.GameDKP.Member(sender)
  if m and m.classFile then st.classFile = m.classFile end
  GRCD.state[key] = st
  GRCD.manual[key] = nil -- (the real report wins over a timer set by hand, CD-13)
  Save()
  ns.Fire("RAIDCDS")
end

local replyTimer
function GROUP.RCDQ(d, sender)
  if ns.Names.Same(sender, ns.PlayerName()) then return end
  for _, key in ipairs(RCD().CheckAsk(d)) do asked[key] = true end
  if replyTimer then return end
  replyTimer = true
  -- answers spread over 1 to 3 seconds, so a raid does not answer at once
  C_Timer.After(1 + math.random() * 2, function()
    replyTimer = nil
    GRCD.ReadOwn()
    ns.SafeCall(SendNow)
  end)
end

-- The group and the bars ---------------------------------------------------------------------------------

local demoStates
local function DemoStates()
  if demoStates then return demoStates end
  demoStates = {}
  local now = ns.Now()
  for i, p in ipairs(ns.GameDKPDemo and ns.GameDKPDemo.PEOPLE or {}) do
    local key = ns.Names.Key(p[1])
    -- every fourth without the Guildmanager: grey bars
    if i % 4 ~= 0 then
      local s = {}
      for j, def in ipairs(RCD().SPELLS) do
        if def.class == p[2] and (not def.talent or i % 2 == 0) then
          local roll = (i * 5 + j * 3) % 7
          s[def.key] = roll < 3 and math.floor(now + def.cd * (roll + 1) / 4) or 0
        end
      end
      demoStates[key] = { name = p[1], classFile = p[2], ts = now - (i * 37) % 600, s = s, o = (i % 3 == 0) and 0 or now + 1500 }
    end
  end
  return demoStates
end
function GRCD.DemoReset() demoStates = nil end

-- The cooldowns' own demo: invented raiders with invented timers that run down (some ready, some running,
-- every fourth without the Guildmanager: grey). Nothing is sent. The bars show even when hidden.
function GRCD.DemoToggle(on)
  if on == nil then on = not GRCD.demo end
  GRCD.demo = on and true or false
  demoStates = nil
  GRCD.manual = {}
  ns.Print(GRCD.demo and ns.L.RCD_DEMO_ON or ns.L.RCD_DEMO_OFF)
  ns.Fire("RAIDCDS")
  ns.Fire("DEMO")
end

-- the group's members: { name, key, classFile }
local lastMembers = {}
function GRCD.Members()
  local list = {}
  local _, myClass = UnitClass("player")
  local me = ns.PlayerName()
  list[1] = { name = me, key = ns.Names.Key(me), classFile = myClass }
  if InDemo() then
    for _, p in ipairs(ns.GameDKPDemo and ns.GameDKPDemo.PEOPLE or {}) do
      list[#list + 1] = { name = p[1], key = ns.Names.Key(p[1]), classFile = p[2] }
    end
    return list
  end
  if not InGroup() then return list end
  local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
  local raid = IsInRaid and IsInRaid()
  local secret = false
  for i = 1, raid and count or math.max(0, count - 1) do
    local unit = raid and ("raid" .. i) or ("party" .. i)
    local name, last = ns.Try(UnitName, unit)
    if ns.AnySecret(name, last) then secret = true
    elseif name then
      local full = ns.Names.FromUnit(name, last)
      if not ns.Names.Same(full, me) then
        local _, classFile = ns.Try(UnitClass, unit)
        if ns.IsSecret(classFile) then classFile = nil end
        list[#list + 1] = { name = full, key = ns.Names.Key(full), classFile = classFile }
      end
    end
  end
  -- (names hidden in an instance: the ones last read stand in)
  if secret then return lastMembers end
  lastMembers = list
  return list
end

-- The bars now (Core/RaidCooldowns.lua RCD.Bars)
function GRCD.Bars()
  local members = GRCD.Members()
  local states = {}
  local source = InDemo() and DemoStates() or GRCD.state
  for key, st in pairs(source) do states[key] = st end
  for _, m in ipairs(members) do
    if states[m.key] and not states[m.key].classFile then states[m.key].classFile = m.classFile end
  end
  local me = OwnState()
  states[ns.Names.Key(me.name)] = me
  return RCD().Bars(members, states, GRCD.Defs(), { now = ns.Now(), off = ns.Settings().raidCDsOff, manual = GRCD.manual })
end

-- The weapon oil of a member as Game/RaidCheck.lua counts it: seconds left, 0 none, nil unknown
function GRCD.OilOf(name)
  local source = InDemo() and DemoStates() or GRCD.state
  local st = source[ns.Names.Key(name)]
  if not st or st.stale or type(st.o) ~= "number" then return nil end
  local left = st.o - ns.Now()
  return left > 0 and left or 0
end

-- A click on a bar (CD-13): a running timer is cleared, a ready one started, on this screen only
function GRCD.Toggle(bar)
  if ns.Names.Same(bar.name, ns.PlayerName()) then return end
  GRCD.manual[bar.key] = GRCD.manual[bar.key] or {}
  if bar.status == "running" then
    GRCD.manual[bar.key][bar.def.key] = 0
  else
    local cd = bar.def.cd > 0 and bar.def.cd or 300
    GRCD.manual[bar.key][bar.def.key] = ns.Now() + cd
  end
  ns.Fire("RAIDCDS")
end

-- Spells switched off and added (CD-09) ----------------------------------------------------------------

function GRCD.ToggleOff(key)
  local s = ns.Settings()
  if type(s.raidCDsOff) ~= "table" then s.raidCDsOff = {} end
  s.raidCDsOff[key] = not s.raidCDsOff[key] or nil
  if next(s.raidCDsOff) == nil then s.raidCDsOff = nil end
  ns.Fire("RAIDCDS")
end

-- Adds a spell by ID (true) or takes an added one out again (false); asks the group for it
function GRCD.Add(id, add)
  id = tonumber(id)
  if not id or id <= 0 or id > 99999999 then return nil end
  local s = ns.Settings()
  local list = type(s.raidCDsOwn) == "table" and s.raidCDsOwn or {}
  local key = tostring(id)
  local at
  for i, k in ipairs(list) do if k == key then at = i end end
  if add and not at then
    if #list >= RCD().MAX_SPELLS then return nil end
    list[#list + 1] = key
  elseif not add and at then
    table.remove(list, at)
  else
    return nil
  end
  s.raidCDsOwn = #list > 0 and list or nil
  GRCD.ReadOwn()
  if add then GRCD.Ask() end
  ns.Fire("RAIDCDS")
  return true
end

-- The announcing macros (CD-12): one per own spell of the list, out of combat only. Returns the count
-- made or nil and "combat".
function GRCD.MakeMacros()
  if InCombatLockdown and InCombatLockdown() then return nil, "combat" end
  local create, edit, find = rawget(_G, "CreateMacro"), rawget(_G, "EditMacro"), rawget(_G, "GetMacroIndexByName")
  if not (create and edit and find) then return nil, "api" end
  local made = 0
  for _, def in ipairs(GRCD.Defs()) do
    if own[def.key] ~= nil and not def.added then
      local spell = GRCD.Name(def)
      local name = ("UGM " .. spell):sub(1, 16)
      local body = ("#showtooltip %s\n/ra %s\n/cast %s"):format(spell, ns.L.RCD_MACRO_LINE:format(spell), spell)
      local index = ns.Try(find, name)
      local ok
      if type(index) == "number" and index > 0 then
        ok = pcall(edit, index, name, "INV_Misc_QuestionMark", body)
      else
        ok = pcall(create, name, "INV_Misc_QuestionMark", body, true)
      end
      if ok then made = made + 1 end
    end
  end
  return made
end

-- Events --------------------------------------------------------------------------------------------------

local wasInGroup = false
local wasLocked = false
local readTimer

local function ReadSoon()
  if readTimer then return end
  readTimer = true
  C_Timer.After(0.5, function()
    readTimer = nil
    if GRCD.ReadOwn() then
      ns.Fire("RAIDCDS")
      GRCD.Send()
    end
  end)
end

local events = {
  PLAYER_LOGIN = function()
    Load()
    C_Timer.After(6, function()
      wasInGroup = InGroup()
      GRCD.ReadOwn()
      if wasInGroup then GRCD.Send(0); GRCD.Ask() end
      ns.Fire("RAIDCDS")
    end)
    -- the lock's end (CD-06): the own state goes out once
    C_Timer.NewTicker(1, function()
      local locked = ns.ChatLockdown()
      if wasLocked and not locked and (pendingLock or InGroup()) then GRCD.Send(0.5) end
      wasLocked = locked
    end)
  end,
  GROUP_ROSTER_UPDATE = function()
    local now = InGroup()
    if now and not wasInGroup then
      GRCD.ReadOwn()
      GRCD.Send(2)
      C_Timer.After(2, GRCD.Ask)
    end
    wasInGroup = now
    ns.Fire("RAIDCDS")
  end,
  READY_CHECK = function() GRCD.ReadOwn(); GRCD.Send() end,
  PLAYER_REGEN_ENABLED = function() GRCD.ReadOwn(); GRCD.Send(1.5) end,
  ENCOUNTER_START = function()
    GRCD.pullAt = ns.Now()
    ns.Fire("RAIDCDS")
  end,
  ENCOUNTER_END = function()
    GRCD.pullAt = nil
    GRCD.ReadOwn()
    GRCD.Send(2)
    ns.Fire("RAIDCDS")
  end,
  UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spellID)
    if unit ~= "player" or ns.AnySecret(unit, spellID) or type(spellID) ~= "number" then return end
    local def = RCD().DefOf(GRCD.Defs(), spellID)
    if not def then return end
    -- the timer starts at once; the client's value corrects it a moment later
    if def.cd > 0 then own[def.key] = ns.Now() + def.cd end
    ns.Fire("RAIDCDS")
    C_Timer.After(1, ReadSoon)
    GRCD.Send(1.5)
  end,
  SPELL_UPDATE_COOLDOWN = ReadSoon,
}
local frame = ns.CreateFrame("Frame")
for event in pairs(events) do pcall(frame.RegisterEvent, frame, event) end
frame:SetScript("OnEvent", function(_, event, ...) ns.SafeCall(events[event], ...) end)
