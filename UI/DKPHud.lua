-- The raid bar: a small window that stays on the screen while a DKP raid runs (Game/DKP.lua).
--   everyone:  the raid, its time and loot master · own DKP, today's gain, place in the group · the item
--              up now with its time and highest bid or roll (in combat it only blinks here, "Open" brings
--              the bid window) · who got the last item
--   officers:  boss kills and their DKP · who of the planned group is there · reminders of what was
--              forgotten (click: do it, right click: away) · loot master, bonus, end of the raid (twice)
-- Movable, lockable, folds to its title line (settings.dkpHudPoint, dkpHudLocked, dkpHudFolded);
-- x closes it until the next raid;
-- /dkp hud hides or shows it (settings.dkpHud = false).
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local HUD = {}
UI.DKPHud = HUD
local hud

local WIDTH = 300
local LINE = 16
local ALERT = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:13:13:0:0|t "

local function Colored(name)
  local m = ns.GameDKP.Member(name)
  return m and W.ClassName(m.name, m.classFile) or (name or "?")
end

local function Clock(seconds)
  seconds = math.max(0, math.floor(seconds or 0))
  return ("%d:%02d h"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

-- A first click arms the button (red, 3 s), the second does it
local function Armed(button) return button.armedUntil and GetTime() < button.armedUntil end
local function ArmButton(button, run, armedText)
  button:SetScript("OnClick", function(self)
    if Armed(self) then
      self.armedUntil = nil
      run()
    else
      self.armedUntil = GetTime() + 3
    end
    HUD.Refresh()
  end)
  button.armedText = armedText
end

local function Build()
  local L = ns.L
  local G = ns.GameDKP
  hud = W.Box(UIParent, 0.06, 0.9)
  -- HIGH like the DKP windows (MEDIUM went under bags, action bars and the guild window); a click raises it
  hud:SetFrameStrata("HIGH")
  hud:SetToplevel(true)
  hud:SetWidth(WIDTH)
  hud:SetClampedToScreen(true)
  hud:EnableMouse(true)
  hud:SetMovable(true)
  hud:RegisterForDrag("LeftButton")
  hud:SetScript("OnDragStart", function(self) if not ns.Settings().dkpHudLocked then self:StartMoving() end end)
  hud:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().dkpHudPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().dkpHudPoint
  if type(saved) == "table" and saved[1] then hud:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else hud:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -240, -180) end

  -- title line: raid, time, loot master; fold and lock
  hud.Title = W.Text(hud, "GameFontNormal")
  hud.Title:SetPoint("TOPLEFT", 10, -8)
  hud.Title:SetPoint("RIGHT", -118, 0)
  hud.Title:SetWordWrap(false)
  local function Small(text, onClick, tip)
    local button = ns.CreateFrame("Button", nil, hud)
    button:SetSize(20, 18)
    button.Text = W.Text(button, "GameFontNormalSmall", text)
    button.Text:SetPoint("CENTER")
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    button:SetScript("OnClick", onClick)
    W.Tooltip(button, tip)
    return button
  end
  -- closes the bar for this raid; the next raid (or /dkp hud) brings it back
  hud.Close = Small("x", function()
    HUD.closedFor = HUD.RaidId()
    ns.Print(L.HUD_CLOSED)
    HUD.Refresh()
  end, L.HUD_CLOSE)
  hud.Close:SetPoint("TOPRIGHT", -6, -6)
  hud.Fold = Small("–", function()
    ns.Settings().dkpHudFolded = not ns.Settings().dkpHudFolded or nil
    HUD.Refresh()
  end, L.HUD_FOLD)
  hud.Fold:SetPoint("RIGHT", hud.Close, "LEFT", -2, 0)
  hud.Lock = Small("", function()
    ns.Settings().dkpHudLocked = not ns.Settings().dkpHudLocked or nil
    HUD.Refresh()
  end, L.HUD_LOCK)
  hud.Lock:SetPoint("RIGHT", hud.Fold, "LEFT", -2, 0)
  -- the raid group's DKP in a small window
  hud.Standings = W.Button(hud, L.ST_BUTTON, function()
    if ns.GameSR.Enabled() then UI.SoftRes.Toggle()
    elseif not ns.GameDKP.Points() then UI.LootCouncil.Open()
    else UI.DKPStandings.Toggle() end
  end, 40, { small = true, pad = 10 })
  hud.Standings:SetHeight(18)
  hud.Standings:SetPoint("RIGHT", hud.Lock, "LEFT", -4, 0)
  W.Tooltip(hud.Standings, L.ST_TITLE, L.ST_TIP)
  hud.Sub = W.Text(hud, "GameFontDisableSmall")
  hud.Sub:SetPoint("TOPLEFT", 10, -24)
  hud.Sub:SetPoint("RIGHT", -10, 0)
  hud.Sub:SetWordWrap(false)

  -- the lines below, placed by Refresh
  hud.Lines = {}
  local function Line(i)
    local line = hud.Lines[i]
    if line then return line end
    line = ns.CreateFrame("Button", nil, hud)
    line:SetHeight(LINE)
    line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    line.Text = W.Text(line, "GameFontHighlightSmall")
    line.Text:SetPoint("LEFT", 0, 0)
    line.Text:SetPoint("RIGHT", 0, 0)
    line.Text:SetWordWrap(false)
    line.Glow = line:CreateTexture(nil, "BACKGROUND")
    line.Glow:SetAllPoints()
    line.Glow:SetColorTexture(1, 0.82, 0, 0.18)
    line.Glow:Hide()
    line:SetScript("OnClick", function(self, mouse)
      if mouse == "RightButton" then
        if self.dismiss then self.dismiss() end
      elseif self.action then
        self.action()
      end
      HUD.Refresh()
    end)
    line:SetScript("OnEnter", function(self)
      if not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      if type(self.tip) == "function" then self.tip(GameTooltip) else GameTooltip:SetText(self.tip, 1, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hud.Lines[i] = line
    return line
  end
  hud.Line = Line

  -- the item up now: its own row with the "Open" button
  hud.Open = W.Button(hud, L.HUD_OPEN, function() G.HideActive(false) end, 60, { small = true })
  hud.Undo = W.Button(hud, L.HUD_UNDO, function() G.UndoAssign() end, 120, { small = true })

  -- officers' buttons
  hud.LootButton = W.Button(hud, L.DKP_LOOTMASTER, function() UI.DKPLootMaster.Toggle() end, 86, { small = true })
  hud.BonusButton = W.MenuButton(hud, L.HUD_BONUS, function()
    local config = G.Config()
    local raid = G.Raid() or { bonus = {} }
    return {
      { text = L.HUD_BONUS, isTitle = true },
      { text = L.DKP_ONTIME .. " +" .. config.ontime, checked = raid.bonus.ontime, onClick = function() G.Bonus("ontime") end },
      { text = L.DKP_FINISH .. " +" .. config.finish, checked = raid.bonus.finish, onClick = function() G.Bonus("finish") end },
    }
  end, 80, 120)
  hud.EndButton = W.Button(hud, L.DKP_RAID_END, nil, 100, { small = true })
  ArmButton(hud.EndButton, function() G.FinishRaid() end, function()
    local raid = G.Raid()
    if raid and not raid.bonus.finish and G.Config().finish > 0 then return L.HUD_END_BONUS:format(G.Config().finish) end
    return L.HUD_END_SURE
  end)

  -- four times a second: time, the item's countdown, blinking
  local acc = 0
  hud:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then return end
    acc = 0
    HUD.Refresh()
  end)
  hud:Hide()
end

-- The player's DKP gained since the raid started (entries of this raid), worked out once per change
local gainCache = {}
local function GainSince(start)
  local G = ns.GameDKP
  local data = G.Data()
  if not data or not start then return 0 end
  local pool = G.Pool()
  if gainCache.version == G.version and gainCache.start == start and gainCache.data == data and gainCache.pool == pool then
    return gainCache.value
  end
  local me, value = ns.Names.Key(ns.PlayerName()), 0
  local _, undone = G.Standings()
  for _, e in pairs(data.entries) do
    if ns.DKP.Pool(e) ~= pool then e = { ts = -1 } end -- (another pool's entry counts nothing here)
    if e.ts >= start and not undone[e.id] and e.n and (e.k == "award" or e.k == "adjust") then
      for _, name in ipairs(e.n) do if ns.Names.Key(name) == me then value = value + e.a end end
    elseif e.ts >= start and not undone[e.id] and e.k == "loot" and ns.Names.Key(e.n[1]) == me then
      value = value - e.a
    end
  end
  gainCache = { version = G.version, start = start, data = data, value = value, pool = pool }
  return value
end

-- The player's place by DKP among the guild members in the group
local function Place()
  local G = ns.GameDKP
  local members = G.GroupMembers()
  if #members < 2 then return nil end
  local list = {}
  for _, name in ipairs(members) do list[#list + 1] = { name = name, dkp = G.Balance(name) } end
  table.sort(list, function(a, b) return a.dkp > b.dkp end)
  for i, entry in ipairs(list) do
    if ns.Names.Same(entry.name, ns.PlayerName()) then return i, #list end
  end
  return nil
end

-- Who of the planned raid group is in the group: present, total, the names missing
local function Presence(raid)
  local group = raid and raid.group and ns.GameRaidGroups.Get(raid.group)
  if not group then return nil end
  local inGroup = {}
  for _, name in ipairs(ns.GameDKP.GroupMembers()) do inGroup[ns.Names.Key(name)] = true end
  local present, missing = 0, {}
  for _, entry in ipairs(group.members) do
    if inGroup[ns.Names.Key(entry.n)] then present = present + 1 else missing[#missing + 1] = entry.n end
  end
  return present, #group.members, missing
end

local seenReminders = {}

-- The running raid (own or the loot master's), told apart by its start: the bar closed with x stays
-- away for it only
function HUD.RaidId()
  local G = ns.GameDKP
  local raid, info = G.Raid(), G.raidInfo
  return (raid and raid.start) or (info and info.start) or 0
end

function HUD.Visible()
  local G = ns.GameDKP
  if HUD.closedFor and HUD.closedFor == HUD.RaidId() then return false end
  return (G.Raid() ~= nil or G.raidInfo ~= nil) and ns.Settings().dkpHud ~= false
end

function HUD.Refresh()
  if not HUD.Visible() then
    if hud then hud:Hide() end
    return
  end
  if not hud then Build() end
  hud:Show()
  local L = ns.L
  local G = ns.GameDKP
  local raid = G.Raid()
  local info = G.raidInfo
  local settings = ns.Settings()

  -- title
  local label = (raid and raid.label) or (info and info.label) or L.HUD_RAID
  local start = (raid and raid.start) or (info and info.start)
  local lm = raid and ns.PlayerName() or (info and info.lm)
  hud.Title:SetText((G.demo and "|cffff9933[Demo]|r " or "") .. label)
  hud.Sub:SetText(L.HUD_SUB:format(date("%H:%M", start or ns.Now()), Clock(ns.Now() - (start or ns.Now())), Colored(lm)))
  hud.Lock.Text:SetText(settings.dkpHudLocked and "|cffffd100L|r" or "|cff777777L|r")
  hud.Fold.Text:SetText(settings.dkpHudFolded and "+" or "–")
  -- soft reserves: the reserves window instead of the DKP standings
  hud.Standings:SetText(ns.GameSR.Enabled() and L.RES_HUD_BUTTON or (not ns.GameDKP.Points() and L.LC_BUTTON) or L.ST_BUTTON)

  local lines, n = {}, 0
  local function Add(text, opts)
    n = n + 1
    lines[n] = { text = text, opts = opts or {} }
  end

  if not settings.dkpHudFolded then
    if ns.GameSR.Enabled() then
      -- soft reserves: the player's reserves instead of DKP
      local links = {}
      for i, id in ipairs(ns.GameSR.Mine()) do links[i] = ns.GameSR.Link(id) end
      Add(#links > 0 and L.RES_HUD_MINE:format(table.concat(links, ", ")) or ("|cff999999" .. L.RES_HUD_NONE .. "|r"))
    elseif not G.Points() then
      -- the loot council without DKP: the items still waiting for the player's answer
      local open = #ns.GameLC.Unanswered()
      Add(open > 0 and ("|cffffd100" .. L.LC_HUD_OPEN:format(open) .. "|r") or ("|cff999999" .. L.LC_HUD_NONE .. "|r"),
        open > 0 and { action = function() UI.LootCouncil.Open() end } or nil)
    else
      -- the player's DKP
      local mine = G.MyBalance()
      local gain = GainSince(start)
      local place, of = Place()
      local gainText = gain ~= 0 and (" (" .. (gain > 0 and "|cff40e040+" or "|cffff5a4a") .. gain .. "|r " .. L.HUD_TODAY .. ")") or ""
      Add(L.HUD_MY_DKP:format(mine) .. " |cff999999(" .. G.PoolName(G.Pool()) .. ")|r" .. gainText
        .. (place and ("  ·  " .. L.HUD_PLACE:format(place, of)) or ""))
    end

    -- the item up now
    local a = G.active
    if a and not a.result then
      local left = math.max(0, math.ceil(a.ends - GetTime()))
      local state
      if a.mode == "bid" then
        state = a.high and L.HUD_HIGH:format(a.high.amount, Colored(a.high.name)) or L.HUD_NO_BID
      else
        -- the best as the loot master counts it: main spec first, the "+1" rule, then the number
        local rolls = {}
        for _, roll in pairs(a.rolls) do if roll.value then rolls[#rolls + 1] = roll end end
        local best = ns.DKP.RollOrder({ rolls = rolls }, G.PlusOne())[1]
        state = best and L.HUD_BEST_ROLL:format(best.value, Colored(best.name)) or L.HUD_NO_ROLL
      end
      Add(a.link .. "  " .. (left > 0 and (left .. " s") or L.HUD_DECIDING), { item = a.link })
      Add("   " .. state, { open = true, waiting = a.hidden or a.deferred })
    end

    -- the last item handed out
    local last = info and info.last
    if last and last.link then
      if last.sr or ns.GameSR.Enabled() then
        Add(L.RES_HUD_LAST:format(last.link, last.name and Colored(last.name) or L.HUD_NOBODY), { item = last.link })
      else
        Add(L.HUD_LAST:format(last.link, last.name and Colored(last.name) or L.HUD_NOBODY, last.amount or 0), { item = last.link })
      end
    end

    -- the raid check (UI/RaidCheck.lua): how many lack something; a click opens the dashboard
    local notReady = ns.GameRaidCheck and ns.GameRaidCheck.NotReady()
    if notReady then
      Add(notReady > 0 and ("|cffffd100" .. L.RC_HUD:format(notReady) .. "|r") or ("|cff999999" .. L.RC_HUD_OK .. "|r"),
        { action = function() UI.RaidCheck.Show() end })
    end

    -- officers: boss kills, presence, reminders
    if raid then
      local present, total, missing = Presence(raid)
      local text = G.Points() and L.HUD_BOSSES:format(raid.bosses or 0, raid.bossDkp or 0) or L.LC_HUD_BOSSES:format(raid.bosses or 0)
      if present then text = text .. "  ·  " .. L.HUD_PRESENT:format(present == total and "|cff40e040" or "|cffffd100", present, total) end
      Add(text, { tip = missing and #missing > 0 and function(tip)
        tip:SetText(L.HUD_MISSING)
        for _, name in ipairs(missing) do tip:AddLine(Colored(name)) end
      end or nil })
    end
    for _, reminder in ipairs(G.Reminders()) do
      Add(ALERT .. "|cffffd100" .. reminder.text .. "|r", { action = reminder.action, dismiss = function() G.Dismiss(reminder.key) end,
        tip = L.HUD_REMIND_TIP, remind = reminder.key })
    end
  end

  -- place the lines
  local y = -40
  local newReminder = false
  local blink = (math.floor(GetTime() * 2) % 2) == 0
  local openLine
  for i, entry in ipairs(lines) do
    local line = hud.Line(i)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 10, y)
    line:SetPoint("RIGHT", hud, "RIGHT", entry.opts.open and -72 or -10, 0)
    line.Text:SetText(entry.text)
    line.action, line.dismiss, line.tip = entry.opts.action, entry.opts.dismiss, entry.opts.tip
    if entry.opts.item then
      local link = entry.opts.item
      line.tip = function(tip) tip:SetHyperlink(link) end
    end
    line.Glow:SetShown(entry.opts.waiting and blink or false)
    line:Show()
    if entry.opts.open then openLine = line end
    if entry.opts.remind and not seenReminders[entry.opts.remind] then
      seenReminders[entry.opts.remind] = true
      newReminder = true
    end
    y = y - LINE - 2
  end
  for i = #lines + 1, #hud.Lines do hud.Lines[i]:Hide() end
  if newReminder and UI.DKPSounds then UI.DKPSounds.Play("remind") end

  -- the bid window's "Open" beside the item's line, while it is not shown
  local a = G.active
  hud.Open:ClearAllPoints()
  if openLine and a and (a.hidden or a.deferred) then
    hud.Open:SetPoint("LEFT", openLine, "RIGHT", 6, 0)
    hud.Open:Show()
  else
    hud.Open:Hide()
  end

  -- officers' buttons and the undo of the last handing out
  local buttonsY = y - 4
  local undo = raid and G.UndoLeft()
  if undo and not settings.dkpHudFolded then
    local s = G.session
    local give = G.GiveLeft()
    hud.Undo:ClearAllPoints()
    hud.Undo:SetPoint("TOPLEFT", 10, buttonsY)
    hud.Undo:SetText(give and L.HUD_UNDO_GIVE:format(s.winner or "?", math.ceil(give)) or L.HUD_UNDO_N:format(math.ceil(undo)))
    hud.Undo:Show()
    buttonsY = buttonsY - 26
  else
    hud.Undo:Hide()
  end
  local showButtons = raid ~= nil and not settings.dkpHudFolded
  -- (the bonuses are DKP: none with the loot council without DKP points)
  local bonus = showButtons and G.Points()
  for _, button in ipairs({ hud.LootButton, hud.EndButton }) do button:SetShown(showButtons) end
  hud.BonusButton:SetShown(bonus)
  if showButtons then
    hud.LootButton:ClearAllPoints()
    hud.LootButton:SetPoint("TOPLEFT", 10, buttonsY)
    hud.BonusButton:ClearAllPoints()
    hud.BonusButton:SetPoint("LEFT", hud.LootButton, "RIGHT", 4, 0)
    hud.EndButton:ClearAllPoints()
    hud.EndButton:SetPoint("LEFT", bonus and hud.BonusButton or hud.LootButton, "RIGHT", 4, 0)
    hud.EndButton:SetText(Armed(hud.EndButton) and ("|cffff5a4a" .. hud.EndButton.armedText() .. "|r") or L.DKP_RAID_END)
    buttonsY = buttonsY - 26
  end
  hud:SetHeight(-buttonsY + 6)
end

function HUD.Toggle()
  local settings = ns.Settings()
  -- closed with x for this raid: back again, and no more
  if HUD.closedFor and settings.dkpHud ~= false then
    HUD.closedFor = nil
    ns.Print(ns.L.HUD_ON)
    HUD.Refresh()
    return
  end
  HUD.closedFor = nil
  settings.dkpHud = (settings.dkpHud == false) and nil or false
  ns.Print(settings.dkpHud == false and ns.L.HUD_OFF or ns.L.HUD_ON)
  HUD.Refresh()
end

for _, event in ipairs({ "DKP", "DKP_RAID", "DKP_ACTIVE", "DKP_SESSION", "DKP_LOOT", "LC", "RAIDCHECK" }) do
  ns.On(event, function() HUD.Refresh() end)
end
