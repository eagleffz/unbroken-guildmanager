-- The weekly state of every character: the raid IDs it is saved to (which raid, bosses killed, when the ID
-- resets) and the weekly quests done. Each character reads its own and tells the guild; the Keys tab shows
-- it (UI/TabAttunes.lua, view "Weeklies").
--   guild.dkp.weekly = { [charKey] = { ts, by, l = { Lockout, ... }, q = "12345,23456", p = Pix quest in the log
--     (0: none), i = "272017,272019" Pix items carried } }, kept on a DKP wipe
--   Lockout = { m = map ID (0: unknown), n = the raid's name as the reader's client gave it, r = when the ID
--     resets (server time), k = bosses killed, t = bosses, b = "Boss;Boss" killed (names, cut) }
--   DSUM carries wk = { t, n }; DWK { l = { { k, ts, by, l, q }, ... } }
-- Taken from the character itself only (by = that character). A lockout past its reset counts as free; quests
-- read before the last weekly reset count as not done. Raid IDs from GetSavedInstanceInfo (RequestRaidInfo
-- first), quests from C_QuestLog.IsQuestFlaggedCompleted.
local _, ns = ...

local WK = {}
ns.GameWeekly = WK

local BATCH = 5
local MAX_LOCKOUTS = 12
local MAX_BOSS_TEXT = 240
local WEEK = 7 * 86400

-- The weekly quests of WoW Forever: { id (column), q = { quest IDs, any one counts }, name (optional
-- locale key) }. The IDs are those the Forever quest database marks weekly (2026-12): Pix Xizzix's four
-- (Blackrock, Dire Maul, Scholomance/Stratholme, Titan relics), one of them each week, so one column.
-- 8193 (Master Angler, the fishing contest) is left out. Without a name: the game's quest title, else
-- QuestieDB's, else "Quest <id>".
WK.QUESTS = {
  { id = "pix", q = { 96075, 96076, 96087, 96088 }, name = "WK_Q_PIX" },
}

-- What each of Pix Xizzix's quests asks for: three quest items, each from a boss (locale WK_SRC_<item>
-- names boss and instance). From the quests' texts and objectives in the Forever quest database (2026-12).
-- A record's p is the Pix quest in the character's log, i the items of these it carries.
WK.PIX = {
  [96075] = { name = "WK_PIX_96075", items = { 272017, 272018, 272019 } }, -- Blackrock legal records
  [96076] = { name = "WK_PIX_96076", items = { 272020, 272021, 272022 } }, -- ancient elven curiosities
  [96087] = { name = "WK_PIX_96087", items = { 272023, 272024, 272025 } }, -- plague records
  [96088] = { name = "WK_PIX_96088", items = { 272026, 272027, 272028 } }, -- Titan relics
}
WK.QUESTS[1].parts = WK.PIX
WK.ITEM_NAMES = {
  [272017] = "Nefarian's Remit", [272018] = "Overseer's License", [272019] = "Bronzebeard Wedding Contract",
  [272020] = "Felvine Seed", [272021] = "Ancient Memento", [272022] = "Earthstone Diamond Pinky Ring",
  [272023] = "Headmaster's Records", [272024] = "Grain Shipment Records", [272025] = "Dathrohan's Correspondence",
  [272026] = "Ysera's Tear", [272027] = "Mark of Xavius", [272028] = "Freya's Sigil",
}
local PIX_ITEMS = {}
for _, p in pairs(WK.PIX) do
  for _, item in ipairs(p.items) do PIX_ITEMS[item] = true end
end
local QUEST_IDS = {}
for _, e in ipairs(WK.QUESTS) do
  for _, q in ipairs(e.q) do QUEST_IDS[q] = true end
end

local function IsInt(n) return type(n) == "number" and n == n and n == math.floor(n) end
local function Text(s, max)
  if type(s) ~= "string" or ns.IsSecret(s) then return nil end
  s = s:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
  if s == "" then return nil end
  return s:sub(1, max)
end

local function Store(data)
  if not data then return nil end
  if type(data.weekly) ~= "table" then data.weekly = {} end
  return data.weekly
end
local function All() return Store(ns.GameDKP.Data()) or {} end

-- The start of the running week (server time), nil when the client does not tell
function WK.LastReset()
  local dt = rawget(_G, "C_DateAndTime")
  local secs = type(dt) == "table" and ns.Try(dt.GetSecondsUntilWeeklyReset)
  if type(secs) ~= "number" or ns.IsSecret(secs) or secs < 0 or secs > WEEK then return nil end
  return ns.Now() + math.floor(secs) - WEEK
end
function WK.NextReset()
  local last = WK.LastReset()
  return last and last + WEEK or nil
end

-- A lockout's column key: the map ID where known, else the name
function WK.LockoutKey(l) return (IsInt(l.m) and l.m > 0) and ("m" .. l.m) or ("n" .. tostring(l.n)) end

-- reading the own character --------------------------------------------------------------------------

local function ReadLockouts()
  local count = ns.Try(rawget(_G, "GetNumSavedInstances"))
  if ns.IsSecret(count) or not IsInt(count) then return nil end
  local list = {}
  local now = ns.Now()
  for i = 1, math.min(count, 40) do
    local name, _, reset, _, locked, _, _, isRaid, _, _, numEncounters, encounterProgress, _, mapID =
      ns.Try(rawget(_G, "GetSavedInstanceInfo"), i)
    if ns.AnySecret(name, reset, locked, isRaid, numEncounters, encounterProgress, mapID) then return nil end
    if Text(name, 60) and locked and isRaid ~= false and type(reset) == "number" and reset > 0 then
      local killed = {}
      for j = 1, math.min(tonumber(numEncounters) or 0, 40) do
        local boss, _, isKilled = ns.Try(rawget(_G, "GetSavedInstanceEncounterInfo"), i, j)
        if ns.AnySecret(boss, isKilled) then return nil end
        if isKilled and Text(boss, 40) then killed[#killed + 1] = Text(boss, 40) end
      end
      list[#list + 1] = { m = IsInt(mapID) and mapID or 0, n = Text(name, 60), r = now + math.floor(reset),
        k = IsInt(encounterProgress) and encounterProgress or #killed, t = IsInt(numEncounters) and numEncounters or 0,
        b = table.concat(killed, ";"):sub(1, MAX_BOSS_TEXT) }
      if #list >= MAX_LOCKOUTS then break end
    end
  end
  table.sort(list, function(a, b) return WK.LockoutKey(a) < WK.LockoutKey(b) end)
  return list
end

local function QuestDone(id)
  local done = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or rawget(_G, "IsQuestFlaggedCompleted")
  return done and ns.Try(done, id) == true
end

local function ReadQuests()
  local ids = {}
  for id in pairs(QUEST_IDS) do
    if QuestDone(id) then ids[#ids + 1] = id end
  end
  table.sort(ids)
  return table.concat(ids, ",")
end

local function OnQuest(id)
  if C_QuestLog and C_QuestLog.IsOnQuest then return ns.Try(C_QuestLog.IsOnQuest, id) == true end
  local index = rawget(_G, "GetQuestLogIndexByID")
  return index and (tonumber(ns.Try(index, id)) or 0) > 0 or false
end

local function ItemCount(id)
  local count = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
  local n = count and ns.Try(count, id)
  return type(n) == "number" and not ns.IsSecret(n) and n or 0
end

-- The Pix quest in the log (0: none) and the Pix items carried ("272017,272019")
local function ReadPix()
  local active = 0
  for id in pairs(WK.PIX) do
    if OnQuest(id) then active = id end
  end
  local held = {}
  for item in pairs(PIX_ITEMS) do
    if ItemCount(item) > 0 then held[#held + 1] = item end
  end
  table.sort(held)
  return active, table.concat(held, ",")
end

-- what changes when the state changes (the reset times move by a second or two between readings)
local function Shape(l, q, p, i)
  local parts = { q or "", tostring(p or 0), i or "" }
  for _, e in ipairs(l or {}) do
    parts[#parts + 1] = WK.LockoutKey(e) .. ":" .. tostring(e.k) .. ":" .. tostring(math.floor((e.r or 0) / 3600))
  end
  return table.concat(parts, "|")
end

local function Send(list) ns.GameDKP.Send("DWK", { l = list }, "GUILD") end

-- Reads the own character (after RequestRaidInfo answered); stores and shares it when it changed
function WK.ReadOwn()
  if not IsInGuild() or (ns.Anon and ns.Anon.on) then return end
  local all = Store(ns.GameDKP.RealData())
  if not all then return end
  local me = ns.PlayerName()
  if not me then return end
  local l = ReadLockouts()
  if not l then return end
  local q = ReadQuests()
  local p, i = ReadPix()
  local key = ns.Names.Key(me)
  local old = all[key]
  local lastReset = WK.LastReset()
  -- unchanged, and read in this week: nothing to tell
  if old and Shape(old.l, old.q, old.p, old.i) == Shape(l, q, p, i) and (not lastReset or (old.ts or 0) > lastReset) then return end
  local rec = { l = l, q = q, p = p, i = i, by = me, ts = math.max(ns.Now(), (old and old.ts or 0) + 1) }
  all[key] = rec
  ns.Fire("WEEKLY")
  Send({ { k = key, ts = rec.ts, by = rec.by, l = rec.l, q = rec.q, p = rec.p, i = rec.i } })
end

local pending
local function Later(delay)
  if pending then return end
  pending = true
  C_Timer.After(delay or 5, function()
    pending = nil
    if InCombatLockdown() then Later(10) return end
    ns.Try(rawget(_G, "RequestRaidInfo")) -- answered by UPDATE_INSTANCE_INFO
  end)
end

local frame = ns.CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BOSS_KILL", "ENCOUNTER_END", "QUEST_TURNED_IN", "QUEST_ACCEPTED",
  "QUEST_REMOVED", "BAG_UPDATE_DELAYED", "UPDATE_INSTANCE_INFO" }) do
  pcall(frame.RegisterEvent, frame, event)
end
-- The reminder (1.56.0): a level 60 character with no Pix quest in the log and none turned in this week
-- gets a chat line, once a day per character (settings.wkRemind, default on; "Meine Chars" > notices)
local reminded = false
function WK.Remind()
  if reminded or ns.Settings().wkRemind == false then return end
  local level = UnitLevel("player")
  if type(level) ~= "number" or ns.IsSecret(level) or level < 60 then return end
  reminded = true
  for id in pairs(WK.PIX) do
    if OnQuest(id) or QuestDone(id) then return end
  end
  local s = ns.Settings()
  if type(s.wkReminded) ~= "table" then s.wkReminded = {} end
  local key, today = ns.Names.Key(ns.PlayerName()), date("%Y-%m-%d")
  if s.wkReminded[key] == today then return end
  s.wkReminded[key] = today
  ns.Print(ns.L.WK_REMIND)
end

frame:SetScript("OnEvent", function(_, event)
  if event == "UPDATE_INSTANCE_INFO" then
    ns.SafeCall(WK.ReadOwn)
    ns.SafeCall(WK.Remind)
  else
    Later(event == "PLAYER_ENTERING_WORLD" and 20 or 5)
  end
end)

-- reading the guild's ------------------------------------------------------------------------------------

-- The state of a character: rec (nil: nothing known), and the lockouts still running { [columnKey] = l }
function WK.Of(name)
  local rec = name and All()[ns.Names.Key(name)]
  if type(rec) ~= "table" then return nil end
  local now, running = ns.Now(), {}
  for _, l in ipairs(rec.l or {}) do
    if (l.r or 0) > now then running[WK.LockoutKey(l)] = l end
  end
  return rec, running
end

-- The Pix quest a record has in its log (nil: none) and its three items { { id, has } }
function WK.PixOf(rec)
  local p = type(rec) == "table" and WK.PIX[rec.p]
  if not p then return nil end
  local held = {}
  for id in tostring(rec.i or ""):gmatch("%d+") do held[tonumber(id)] = true end
  local list = {}
  for _, item in ipairs(p.items) do list[#list + 1] = { id = item, has = held[item] == true } end
  return rec.p, list
end

local function ItemIcon(id)
  local icon = (C_Item and C_Item.GetItemIconByID and ns.Try(C_Item.GetItemIconByID, id))
    or (rawget(_G, "GetItemIcon") and ns.Try(GetItemIcon, id))
  return icon or "Interface\Icons\INV_Misc_QuestionMark"
end

-- An item's name as the game gives it, else the English one from the quest text
function WK.ItemName(id)
  local info = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
  local name = info and ns.Try(info, id)
  if type(name) == "string" and name ~= "" and not ns.IsSecret(name) then return name end
  return WK.ITEM_NAMES[id] or tostring(id)
end

-- The cell of the Pix column while not done: the quest's three items as icons, bright where carried
function WK.PixIcons(rec, size)
  local _, list = WK.PixOf(rec)
  if not list then return nil end
  local parts = {}
  for _, e in ipairs(list) do
    local c = e.has and "255:255:255" or "70:70:70"
    parts[#parts + 1] = ("|T%s:%d:%d:0:0:64:64:5:59:5:59:%s|t"):format(ItemIcon(e.id), size, size, c)
  end
  return table.concat(parts, " ")
end

-- The tooltip lines of the Pix column: the quest's name, then per item icon, name, where it drops, carried
function WK.PixLines(rec)
  local quest, list = WK.PixOf(rec)
  if not list then return nil end
  local L = ns.L
  local lines = { { L[WK.PIX[quest].name], 1, 0.82, 0 } }
  for _, e in ipairs(list) do
    local mark = e.has and "|cff40e040" .. L.WK_ITEM_HAS .. "|r" or "|cffff5a4a" .. L.AT_PART_MISSING .. "|r"
    lines[#lines + 1] = { ("|T%s:14:14|t %s  |cff8f8268%s|r  %s"):format(ItemIcon(e.id), WK.ItemName(e.id),
      L["WK_SRC_" .. e.id], mark), 1, 1, 1 }
  end
  return lines
end

-- Whether a character's record says quest entry e is done this week (nil: not known)
function WK.QuestDone(rec, e)
  if type(rec) ~= "table" then return nil end
  local lastReset = WK.LastReset()
  if lastReset and (rec.ts or 0) <= lastReset then return false end
  for id in tostring(rec.q or ""):gmatch("%d+") do
    for _, q in ipairs(e.q) do
      if tonumber(id) == q then return true end
    end
  end
  return false
end

-- The raids anybody's record names (also past lockouts, so the columns stay): { { key, name } } by name
function WK.Raids()
  local seen, list = {}, {}
  for _, rec in pairs(All()) do
    for _, l in ipairs(type(rec) == "table" and rec.l or {}) do
      local key = WK.LockoutKey(l)
      if not seen[key] then
        seen[key] = { key = key, name = l.n, at = rec.ts or 0 }
        list[#list + 1] = seen[key]
      elseif (rec.ts or 0) > seen[key].at and ns.Names.Same(rec.by, ns.PlayerName()) then
        seen[key].name = l.n -- the own client's name of it, where it has one
      end
    end
  end
  table.sort(list, function(a, b) return tostring(a.name) < tostring(b.name) end)
  return list
end

-- A quest entry's name: the quest title from the game (asked to load it when not cached yet), else
-- QuestieDB's, else "Quest <id>"
local asked = {}
function WK.QuestName(e)
  if e.name then return ns.L[e.name] end
  local id = e.q[1]
  local get = C_QuestLog and C_QuestLog.GetTitleForQuestID
  local title = get and ns.Try(get, id)
  if type(title) == "string" and title ~= "" and not ns.IsSecret(title) then return title end
  if not asked[id] and C_QuestLog and C_QuestLog.RequestLoadQuestByID then
    asked[id] = true
    ns.Try(C_QuestLog.RequestLoadQuestByID, id)
    C_Timer.After(2, function() ns.Fire("WEEKLY") end)
  end
  local db = rawget(_G, "LibQuestieDB")
  local quest = type(db) == "table" and db.Quest
  if type(quest) == "table" and quest.Get then
    local ok, name = pcall(quest.Get, id, "name")
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  return ns.L.WK_QUEST_ID:format(id)
end

-- sync ------------------------------------------------------------------------------------------------

local function CleanLockouts(raw)
  local list = {}
  for _, e in ipairs(type(raw) == "table" and raw or {}) do
    if #list >= MAX_LOCKOUTS then break end
    local n = type(e) == "table" and Text(e.n, 60)
    if n and IsInt(e.r) and IsInt(e.k) and IsInt(e.t) and e.k >= 0 and e.t >= 0 and e.k <= 60 and e.t <= 60 then
      list[#list + 1] = { m = IsInt(e.m) and e.m >= 0 and e.m or 0, n = n, r = e.r, k = e.k, t = e.t,
        b = type(e.b) == "string" and (Text(e.b, MAX_BOSS_TEXT) or "") or "" }
    end
  end
  return list
end

local function Validate(raw, now)
  if type(raw) ~= "table" or type(raw.k) ~= "string" or raw.k == "" or #raw.k > 60 then return nil end
  if not IsInt(raw.ts) or raw.ts <= 0 or raw.ts > now + 86400 then return nil end
  if type(raw.by) ~= "string" or raw.by == "" or #raw.by > 60 then return nil end
  local q = type(raw.q) == "string" and #raw.q <= 300 and raw.q:gsub("[^%d,]", "") or ""
  local p = IsInt(raw.p) and WK.PIX[raw.p] and raw.p or 0
  local i = type(raw.i) == "string" and #raw.i <= 120 and raw.i:gsub("[^%d,]", "") or ""
  return raw.k, { ts = raw.ts, by = raw.by, l = CleanLockouts(raw.l), q = q, p = p, i = i }
end

local function Newer(a, b)
  if not b then return true end
  if a.ts ~= b.ts then return a.ts > b.ts end
  return a.by > b.by
end

local function Digest(all)
  local t, n = 0, 0
  for _, rec in pairs(all or {}) do
    if type(rec) == "table" and type(rec.ts) == "number" then
      n = n + 1
      if rec.ts > t then t = rec.ts end
    end
  end
  return t, n
end

local lastOffer = -math.huge

table.insert(ns.GameDKP.summaryParts, function(summary, data)
  local t, n = Digest(Store(data))
  summary.wk = { t = t, n = n }
end)

table.insert(ns.GameDKP.summaryReaders, function(d, _, data)
  local mt, mn = Digest(Store(data))
  local theirs = type(d.wk) == "table" and d.wk or {}
  local tt, tn = tonumber(theirs.t) or 0, tonumber(theirs.n) or 0
  if mt == tt and mn == tn then return end
  if tt > mt or (tt == mt and tn > mn) then
    C_Timer.After(math.random(2, 6), function() ns.GameDKP.SendSummary() end)
    return
  end
  if GetTime() - lastOffer < 20 then return end
  lastOffer = GetTime()
  C_Timer.After(1 + math.random() * 4, function()
    local now = Store(ns.GameDKP.RealData())
    if not now then return end
    local batch = {}
    for key, rec in pairs(now) do
      if type(rec) == "table" and type(rec.ts) == "number" and (rec.ts > tt or mt == tt) then
        batch[#batch + 1] = { k = key, ts = rec.ts, by = rec.by, l = rec.l, q = rec.q, p = rec.p, i = rec.i }
        if #batch == BATCH then
          Send(batch)
          batch = {}
        end
      end
    end
    if #batch > 0 then Send(batch) end
  end)
end)

ns.GameDKP.SYNC.DWK = function(d)
  local all = Store(ns.GameDKP.RealData())
  if not all or type(d.l) ~= "table" then return end
  local taken = false
  for i, raw in ipairs(d.l) do
    if i > 20 then break end
    local key, rec = Validate(raw, ns.Now())
    if key and Newer(rec, all[key]) and ns.Names.Key(rec.by) == key then
      all[key] = rec
      taken = true
    end
  end
  if taken then ns.Fire("WEEKLY") end
end
