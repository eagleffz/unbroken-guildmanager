-- The windows of a loot session (Game/DKP.lua):
--   UI.DKPLootMaster: the loot master's window. Above: the items of the corpse he looted (an auction or
--     a roll for each); below: the running session with its bids or rolls, time, and who gets it.
--   UI.DKPBid: everyone's window while an item is up: bid (with the highest bid and one's own DKP) or
--     roll main spec / off spec, or pass. Shows who won and goes away by itself.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

-- The item's icon: GetItemInfoInstant knows it without the item loaded (its fifth value), then the
-- other ways the clients have
local function ItemIcon(link)
  local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
  if not id then return "Interface\\Icons\\INV_Misc_QuestionMark" end
  local icon = select(5, ns.Try(rawget(_G, "GetItemInfoInstant"), id))
  if not icon and C_Item then
    icon = select(5, ns.Try(C_Item.GetItemInfoInstant, id)) or ns.Try(C_Item.GetItemIconByID, id)
  end
  icon = icon or select(10, ns.Try(rawget(_G, "GetItemInfo"), id)) or ns.Try(rawget(_G, "GetItemIcon"), id)
  return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function LinkTooltip(frame, getLink)
  frame:EnableMouse(true)
  frame:SetScript("OnEnter", function(self)
    local link = getLink()
    if not link then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(link)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A movable dark window with a title and a close button
local function Window(width, height, title, settingsKey)
  local frame = W.Box(UIParent, 0.06, 0.9)
  -- (below DIALOG: UnbrokenGM's questions, UI.Confirm, must show above it)
  frame:SetFrameStrata("HIGH")
  -- a click brings it to the front of UnbrokenGM's windows and the raid bar (all HIGH), and so does
  -- showing it: otherwise the one made last stays on top whatever was clicked
  frame:SetToplevel(true)
  frame:HookScript("OnShow", function(self) self:Raise() end)
  frame:SetSize(width, height)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings()[settingsKey] = { point, relPoint, x, y }
  end)
  local saved = ns.Settings()[settingsKey]
  if type(saved) == "table" and saved[1] then
    frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    frame:SetPoint("CENTER", 0, 120)
  end
  frame.Title = W.Text(frame, "GameFontNormal", title)
  frame.Title:SetPoint("TOPLEFT", 12, -10)
  local close = ns.CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  frame.Close = close
  frame:Hide()
  return frame
end

local function TimeLeft(ends)
  return math.max(0, math.ceil((ends or 0) - GetTime()))
end

-- Shift+click: the link into the chat, Ctrl+click: try it on (the game's modified clicks, as auxLoot does)
local function ItemClicks(frame, getLink)
  frame:SetScript("OnMouseUp", function()
    local link = getLink()
    if link and (IsShiftKeyDown() or IsControlKeyDown()) then
      local handle = rawget(_G, "HandleModifiedItemClick")
      if handle then pcall(handle, link) end
    end
  end)
end

-- A first click arms the button (its text red, 3 s), the second does it: for what cannot be taken back
local function Armed(button) return button.armedUntil ~= nil and GetTime() < button.armedUntil end
local function Arm(button) button.armedUntil = GetTime() + 3 end
local function Disarm(button) button.armedUntil = nil end

-- loot master -----------------------------------------------------------------------------------------

local LM = {}
UI.DKPLootMaster = LM
local lm

local CHANNEL_LABELS = { auto = "DKP_CHANNEL_AUTO", RAID_WARNING = "DKP_CHANNEL_WARNING", RAID = "DKP_CHANNEL_RAID", PARTY = "DKP_CHANNEL_PARTY" }

-- small icons in button texts: enchanting (the disenchanter), the dice (random)
local ICON_DE = "|TInterface\\Icons\\Trade_Engraving:14:14:0:0:64:64:5:59:5:59|t "
local ICON_DICE = "|TInterface\\Buttons\\UI-GroupLoot-Dice-Up:16:16|t "

local function Colored(name)
  local m = ns.GameDKP.Member(name)
  return m and W.ClassName(m.name, m.classFile) or (name or "?")
end

local function Say(ok, why)
  if ok or not why then return end
  local key = "DKP_ERR_" .. tostring(why):upper()
  local text = ns.L[key]
  ns.Print(text ~= key and text or why)
end

local function BuildLootMaster()
  local L = ns.L
  local G = ns.GameDKP
  lm = Window(600, 540, L.DKP_LOOTMASTER, "dkpLootPoint")
  -- closed during a raid: how to get it back
  lm.Close:HookScript("OnClick", function() if G.Raid() then ns.Print(L.DKP_LM_REOPEN_HINT) end end)

  -- chat: the channel (click: the next one) and the countdown, the player's own choice
  lm.Countdown = W.Button(lm, "", function()
    ns.Settings().dkpTicks = (ns.Settings().dkpTicks == false) and nil or false
    LM.Refresh()
  end, 110, { small = true })
  lm.Countdown:SetPoint("TOPRIGHT", -34, -6)
  W.Tooltip(lm.Countdown, L.DKP_COUNTDOWN, L.DKP_COUNTDOWN_TIP)
  lm.Channel = W.Button(lm, "", function()
    G.NextChannel()
    LM.Refresh()
  end, 110, { small = true })
  lm.Channel:SetPoint("RIGHT", lm.Countdown, "LEFT", -4, 0)
  W.Tooltip(lm.Channel, L.DKP_CHANNEL, L.DKP_CHANNEL_TIP)
  lm.Standings = W.Button(lm, L.ST_BUTTON, function() UI.DKPStandings.Toggle() end, 56, { small = true })
  lm.Standings:SetPoint("RIGHT", lm.Channel, "LEFT", -4, 0)
  W.Tooltip(lm.Standings, L.ST_TITLE, L.ST_TIP)
  lm.Reserves = W.Button(lm, L.RES_BUTTON, function()
    if ns.GameLC.Enabled() then UI.LootCouncil.Toggle() else UI.SoftRes.Toggle() end
  end, 70, { small = true })
  lm.Reserves:SetPoint("RIGHT", lm.Standings, "LEFT", -4, 0)
  W.Tooltip(lm.Reserves, L.RES_TITLE, L.RES_BUTTON_TIP)

  -- the items: the open corpse's, then the open ones of earlier corpses; and the announcement's note
  local lootTitle = W.Text(lm, "GameFontNormalSmall", L.DKP_LOOT_ITEMS)
  lootTitle:SetPoint("TOPLEFT", 12, -36)
  lm.Note = W.EditBox(lm, 200)
  lm.Note:SetPoint("TOPRIGHT", -16, -32)
  lm.Note.Hint = W.Text(lm.Note, "GameFontDisableSmall", L.DKP_NOTE_HINT)
  lm.Note.Hint:SetPoint("LEFT", 2, 0)
  lm.Note:SetText(ns.Settings().dkpNote or "")
  lm.Note.Hint:SetShown((ns.Settings().dkpNote or "") == "")
  lm.Note:SetScript("OnTextChanged", function(self)
    local text = self:GetText() or ""
    self.Hint:SetShown(text == "")
    ns.Settings().dkpNote = text ~= "" and text or nil
  end)
  local noteLabel = W.Text(lm, "GameFontNormalSmall", L.DKP_NOTE)
  noteLabel:SetPoint("RIGHT", lm.Note, "LEFT", -10, 0)
  W.Tooltip(lm.Note, L.DKP_NOTE, L.DKP_NOTE_TIP)

  -- one row per item: the item, then either who got it, or the two ways to put it up
  -- soft reserves (Game/SoftRes.lua): a roll among those of the group who reserved it, else a free roll
  local function InGroup(name)
    for _, member in ipairs(G.GroupMembers()) do
      if ns.Names.Same(member, name) then return true end
    end
    local short = name:match("^[^-]+")
    return (UnitInRaid and UnitInRaid(short) ~= nil) or (UnitInParty and UnitInParty(short)) or false
  end
  local function Reservers(link)
    local present, seen = {}, {}
    for _, name in ipairs(ns.GameSR.Reservers(link)) do
      local key = ns.Names.Key(name)
      if not seen[key] and InGroup(name) then
        seen[key] = true
        present[#present + 1] = name
      end
    end
    return present
  end
  local function Start(row, mode)
    local s = G.session
    -- loot council (Game/LootCouncil.lua): the item goes to the council, its window opens
    if ns.GameLC.Enabled() then
      Say(ns.GameLC.Start(row.item.link, row.item.key, row.item.slot))
      UI.LootCouncil.Show()
      return
    end
    if ns.GameSR.Enabled() then
      -- a hard reserve of someone here: theirs, without a roll (counted as their roll, closed at once)
      local hard = ns.GameSR.Hard(row.item.link)
      if hard and InGroup(hard) then
        local ok, why = G.StartSession(row.item.link, "roll", row.item.slot, { hard }, row.item.key, "hr")
        if ok then
          G.CountRoll(hard, "ms", 100)
          G.CloseNow()
        end
        Say(ok, why)
        return
      end
      local only = Reservers(row.item.link)
      Say(G.StartSession(row.item.link, "roll", row.item.slot, #only > 0 and only or nil, row.item.key, "sr"))
    elseif s and not s.done and s.openKey == row.item.key and s.mode ~= mode then
      G.SwitchMode()
    else
      Say(G.StartSession(row.item.link, mode, row.item.slot, nil, row.item.key))
    end
  end
  lm.ReserversOf = Reservers
  lm.InGroup = InGroup
  lm.Loot = W.ScrollList(lm, 26, function(row)
    row.Icon = W.Icon(row, 20)
    row.Icon.Border:SetPoint("LEFT", 2, 0)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 28, 0)
    row.Link:SetPoint("RIGHT", -190, 0)
    row.Link:SetWordWrap(false)
    local area = ns.CreateFrame("Frame", nil, row)
    area:SetPoint("TOPLEFT")
    area:SetPoint("BOTTOMRIGHT", -190, 0)
    LinkTooltip(area, function() return row.item and row.item.link end)
    ItemClicks(area, function() return row.item and row.item.link end)
    row.Drop = W.Button(row, "x", nil, 22, { small = true, pad = 6 })
    row.Drop:SetPoint("RIGHT", -2, 0)
    row.Drop:SetScript("OnClick", function(self)
      if Armed(self) then Disarm(self); G.DropOpen(row.item.key) else Arm(self) end
      LM.Refresh()
    end)
    W.Tooltip(row.Drop, L.DKP_DROP, L.DKP_DROP_TIP)
    row.Roll = W.Button(row, L.DKP_ROLL, function() Start(row, "roll") end, 70, { small = true })
    row.Roll:SetPoint("RIGHT", row.Drop, "LEFT", -4, 0)
    row.Bid = W.Button(row, L.DKP_AUCTION, function() Start(row, "bid") end, 76, { small = true })
    row.Bid:SetPoint("RIGHT", row.Roll, "LEFT", -4, 0)
    row.Done = W.Text(row, "GameFontHighlightSmall")
    row.Done:SetPoint("RIGHT", -6, 0)
    row.Done:SetJustifyH("RIGHT")
  end, function(row, item)
    row.item = item
    row.Icon:SetTexture(item.icon or ItemIcon(item.link))
    row.Link:SetText(item.link .. ((not item.slot and not item.done and item.key) and ("  |cff888888" .. L.DKP_EARLIER .. "|r") or ""))
  end)
  lm.Loot:SetPoint("TOPLEFT", 8, -54)
  lm.Loot:SetPoint("RIGHT", lm, "RIGHT", -28, 0)
  lm.Loot:SetHeight(26 * 4)
  lm.NoLoot = W.Text(lm, "GameFontDisableSmall", L.DKP_NO_LOOT)
  lm.NoLoot:SetPoint("TOPLEFT", 14, -60)
  lm.NoLoot:SetPoint("RIGHT", -14, 0)

  -- the session
  local line = lm:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.3)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", 10, -166)
  line:SetPoint("TOPRIGHT", -10, -166)
  lm.ItemIcon = W.Icon(lm, 32)
  lm.ItemIcon.Border:SetPoint("TOPLEFT", 12, -176)
  lm.Item = W.Text(lm, "GameFontHighlight")
  lm.Item:SetPoint("TOPLEFT", 54, -178)
  lm.Item:SetPoint("RIGHT", -12, 0)
  lm.Item:SetWordWrap(false)
  local itemArea = ns.CreateFrame("Frame", nil, lm)
  itemArea:SetPoint("TOPLEFT", 12, -174)
  itemArea:SetSize(400, 36)
  LinkTooltip(itemArea, function() return G.session and G.session.link end)
  ItemClicks(itemArea, function() return G.session and G.session.link end)
  lm.State = W.Text(lm, "GameFontNormal")
  lm.State:SetPoint("TOPLEFT", 54, -196)
  lm.State:SetPoint("RIGHT", -12, 0)
  lm.State:SetWordWrap(false)

  -- the candidates; a click on someone else than the winner overrides the winner (on purpose only)
  lm.List = W.ScrollList(lm, 18, function(row)
    row:EnableMouse(true)
    row.Rank = W.Text(row, "GameFontDisableSmall")
    row.Rank:SetPoint("LEFT", 4, 0)
    row.Rank:SetWidth(18)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 24, 0)
    row.Name:SetWidth(170)
    row.Name:SetWordWrap(false)
    row.Value = W.Text(row, "GameFontHighlightSmall")
    row.Value:SetPoint("LEFT", 200, 0)
    row.Value:SetWidth(90)
    row.Extra = W.Text(row, "GameFontDisableSmall")
    row.Extra:SetPoint("LEFT", 296, 0)
    row.Extra:SetPoint("RIGHT", -4, 0)
    row.Extra:SetWordWrap(false)
    row.Pick = row:CreateTexture(nil, "BACKGROUND")
    row.Pick:SetAllPoints()
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row:SetScript("OnMouseUp", function(self, button)
      local item = self.item
      if not item then return end
      if button == "RightButton" then
        -- right click: give it to them instead of the winner, their DKP, a whisper
        local s = ns.GameDKP.session
        local open = s and not s.done and not item.invalid
        W.OpenMenu(self, {
          { text = Colored(item.name), isTitle = true },
          { text = ns.L.MENU_GIVE_THEM, disabled = not open or item.passed or item.waiting, onClick = function()
            lm.override = (not lm.winner or item.name ~= lm.winner.name) and item.name or nil
            Disarm(lm.Assign)
            LM.Refresh()
          end },
          { text = ns.L.MENU_DKP_ADJUST, onClick = function() UI.DKPAdjust.Open(item.name, s and s.pool or nil, "add") end },
          { text = ns.L.MENU_WHISPER, disabled = not ns.Roster.Find(item.name), onClick = function() UI.DKPWhisper(item.name) end },
        }, 210)
        return
      end
      if item.invalid or item.passed or item.waiting then return end
      if lm.winner and item.name == lm.winner.name then lm.override = nil else lm.override = item.name end
      Disarm(lm.Assign)
      LM.Refresh()
    end)
  end, function(row, item, index)
    row.item = item
    row.Rank:SetText((not item.passed and not item.invalid and not item.waiting) and (index .. ".") or "")
    row.Name:SetText(Colored(item.name))
    row.Value:SetText(item.value)
    row.Extra:SetText(item.extra or "")
    local isWinner = lm.winner and item.name == lm.winner.name
    local isOverride = lm.override and item.name == lm.override
    if isOverride then
      row.Pick:SetColorTexture(1, 0.5, 0.1, 0.3)
    else
      row.Pick:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.25)
    end
    row.Pick:SetShown((isWinner and not lm.override) or isOverride or false)
  end)
  lm.List:SetPoint("TOPLEFT", 8, -220)
  lm.List:SetPoint("BOTTOMRIGHT", -28, 118)

  -- row 1: the bidding (more time, stop), and the rarer ways in a menu on the right
  lm.Longer = W.Button(lm, L.DKP_LONGER, function() G.Extend(10) end, 60, { small = true, maxWidth = 80 })
  lm.Longer:SetPoint("BOTTOMLEFT", 10, 84)
  lm.Stop = W.Button(lm, L.DKP_STOP, function() G.CloseNow() end, 70, { small = true, maxWidth = 90 })
  lm.Stop:SetPoint("LEFT", lm.Longer, "RIGHT", 4, 0)
  W.Tooltip(lm.Stop, L.DKP_STOP, L.DKP_STOP_TIP)
  -- row 2: to someone other than the winner: the disenchanter, the loot master, a random raider
  -- straight to the disenchanter (for 0 DKP, can be undone like any handing out); without one set, the
  -- click makes the target the disenchanter. Right click: everyone in the group (else the guild online),
  -- class-colored, the one picked becomes the disenchanter.
  -- everyone in the group (else the guild online), class-colored, sorted; onPick(name) for the one clicked
  local function PickFromGroup(anchor, title, current, onPick)
    local names = G.GroupMembers()
    if #names <= 1 then
      names = {}
      for _, m in ipairs(ns.Roster.Members()) do if m.online then names[#names + 1] = m.name end end
    end
    table.sort(names, function(a, b) return ns.Names.Lower(a) < ns.Names.Lower(b) end)
    local items = { { text = title, isTitle = true } }
    for _, name in ipairs(names) do
      local m = G.Member(name)
      items[#items + 1] = { text = m and W.ClassName(m.name, m.classFile) or name,
        checked = current ~= nil and ns.Names.Same(current, name), onClick = function() onPick(name) end }
    end
    if #names == 0 then items[#items + 1] = { text = L.DKP_DE_NOBODY, disabled = true } end
    W.OpenMenu(anchor, items, 200)
  end
  local function PickDisenchanter(anchor)
    PickFromGroup(anchor, L.DKP_DE_PICK_TITLE, G.Disenchanters()[1], function(name)
      ns.Settings().dkpDisenchanter = name
      ns.Fire("DKP_SESSION")
      ns.Print(L.DKP_DE_SET:format(name))
      LM.Refresh()
    end)
  end
  lm.ToDE = W.Button(lm, ICON_DE .. L.DKP_TO_DE, function(self, mouse)
    if mouse == "RightButton" then return PickDisenchanter(self) end
    if #G.Disenchanters() == 0 then
      local name, why = G.SetDisenchanterFromTarget(false)
      ns.Print(name and L.DKP_DE_SET:format(name) or L.DKP_DE_NONE)
      LM.Refresh()
      return
    end
    local s = G.session
    if not s or s.done then return end
    LM.AskDE()
  end, 140, { small = true, maxWidth = 210 })
  lm.ToDE:SetPoint("BOTTOMLEFT", 10, 52)
  lm.ToDE:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  -- the two quick ways of handing out (for 0 DKP, can be undone like any): the loot master keeps it, or a
  -- random raider gets what nobody wanted
  lm.ToMe = W.Button(lm, L.DKP_TO_ME, function() Say(G.AssignSelf()) end, 70, { small = true, maxWidth = 90 })
  lm.ToMe:SetPoint("LEFT", lm.ToDE, "RIGHT", 4, 0)
  W.Tooltip(lm.ToMe, L.DKP_TO_ME, L.DKP_TO_ME_TIP)
  lm.ToRandom = W.Button(lm, ICON_DICE .. L.DKP_TO_RANDOM_SHORT, function() Say(G.AssignRandom()) end, 80, { small = true, maxWidth = 100 })
  lm.ToRandom:SetPoint("LEFT", lm.ToMe, "RIGHT", 4, 0)
  W.Tooltip(lm.ToRandom, L.DKP_TO_RANDOM, L.DKP_TO_RANDOM_TIP)
  -- the comment of a disenchant (optional, into the ledger and the announcement): a small box above the
  -- button, Enter gives it
  local box = W.Box(lm, 0.05, 1)
  box:SetFrameLevel((lm:GetFrameLevel() or 1) + 20)
  box:SetSize(330, 62)
  box:SetPoint("BOTTOMLEFT", lm.ToDE, "TOPLEFT", -4, 6)
  box.Title = W.Text(box, "GameFontNormalSmall")
  box.Title:SetPoint("TOPLEFT", 10, -8)
  box.Title:SetPoint("RIGHT", -10, 0)
  box.Title:SetWordWrap(false)
  box.Edit = W.EditBox(box, 200)
  box.Edit:SetPoint("BOTTOMLEFT", 14, 10)
  box.Edit.Hint = W.Text(box.Edit, "GameFontDisableSmall", L.DE_COMMENT_HINT)
  box.Edit.Hint:SetPoint("LEFT", 2, 0)
  box.Edit:SetScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  local function Give()
    local comment = box.Edit:GetText()
    box:Hide()
    Say(G.AssignDisenchanter(comment))
    LM.Refresh()
  end
  box.Edit:SetScript("OnEnterPressed", Give)
  box.Edit:SetScript("OnEscapePressed", function() box:Hide() end)
  box.Go = W.Button(box, L.DE_COMMENT_GO, Give, 90, { small = true })
  box.Go:SetPoint("LEFT", box.Edit, "RIGHT", 8, 0)
  box:Hide()
  -- always above the loot master window, also after it was raised
  box:HookScript("OnShow", function(self) self:SetFrameLevel((lm:GetFrameLevel() or 1) + 20) end)
  lm.DEBox = box
  W.Tooltip(lm.ToDE, L.DKP_TO_DE, function()
    local list = G.Disenchanters()
    return #list > 0 and L.DKP_TO_DE_TIP:format(table.concat(list, ", ")) or L.DKP_DE_NONE
  end)
  lm.More = W.MenuButton(lm, L.DKP_MORE, function()
    local s = G.session
    local running = s and not s.done
    local tie = s and s.result and s.result.tie
    local items = { { text = L.DKP_MORE_TITLE, isTitle = true } }
    items[#items + 1] = { text = L.DKP_REROLL, disabled = not (running and tie), onClick = function() G.Reroll() end }
    items[#items + 1] = { text = L.DKP_RESTART_BID, disabled = not running, onClick = function() G.Restart("bid") end }
    items[#items + 1] = { text = L.DKP_RESTART_ROLL, disabled = not running, onClick = function() G.Restart("roll") end }
    -- (the disenchanter: its button, right click picks; nobody: the big button closes the item once time is up)
    items[#items + 1] = { text = "|cffff5a4a" .. L.DKP_CALL_OFF .. "|r", disabled = not running, onClick = function()
      UI.Confirm(L.DKP_CALL_OFF_CONFIRM:format(s and s.link or "?"), { run = function() G.Cancel() end }, L.DKP_CALL_OFF, true)
    end }
    return items
  end, 90, 120)
  lm.More:SetPoint("BOTTOMRIGHT", -12, 84)
  W.Tooltip(lm.More, L.DKP_MORE, L.DKP_MORE_TIP)

  -- row 3: the price and the one obvious button: to the winner. Someone else: on purpose, twice.
  local priceLabel = W.Text(lm, "GameFontNormalSmall", L.DKP_PRICE)
  lm.PriceLabel = priceLabel
  priceLabel:SetPoint("BOTTOMLEFT", 12, 20)
  lm.Price = W.EditBox(lm, 44, true)
  lm.Price:SetPoint("LEFT", priceLabel, "RIGHT", 10, 0)
  lm.Assign = W.Button(lm, L.DKP_ASSIGN, nil, 290, { maxWidth = 300 })
  lm.Assign:SetHeight(26)
  lm.Assign:SetPoint("LEFT", lm.Price, "RIGHT", 8, 0)
  lm.Assign:SetScript("OnClick", function(self)
    local target = lm.override or (lm.winner and lm.winner.name)
    -- time up, nobody to give it to (and no tie): the button closes the item
    local s = G.session
    if not target and s and s.closed and not s.done and not (s.result and s.result.tie) then
      G.NoWinner()
      LM.Refresh()
      return
    end
    if not target then return end
    if lm.override and not Armed(self) then
      Arm(self)
      LM.Refresh()
      return
    end
    Disarm(self)
    Say(G.Assign(target, tonumber(lm.Price:GetText()) or 0))
    lm.override = nil
    LM.Refresh()
  end)
  lm.Back = W.Button(lm, "|TInterface\\Buttons\\UI-RefreshButton:14:14|t", function() lm.override = nil; Disarm(lm.Assign); LM.Refresh() end, 26, { small = true, pad = 8 })
  lm.Back:SetPoint("LEFT", lm.Assign, "RIGHT", 4, 0)
  W.Tooltip(lm.Back, L.DKP_BACK_TO_WINNER)
  -- after handing out: take it back (a few seconds), then the next item
  lm.Undo = W.Button(lm, L.HUD_UNDO, function() G.UndoAssign() end, 120, { small = true })
  lm.Undo:SetPoint("BOTTOMRIGHT", -12, 18)
  lm.Done = W.Button(lm, L.DKP_NEXT, function() G.ClearSession() end, 76, { small = true })
  lm.Done:SetPoint("BOTTOMRIGHT", -12, 18)

  -- the time left, four times a second
  local acc = 0
  lm:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then return end
    acc = 0
    local s = G.session
    -- (also once more after the undo's time ran out: its button goes, "Next" comes)
    if s and (not s.closed or G.UndoLeft() or lm.Undo:IsShown() or Armed(lm.Assign)) then LM.Refresh() end
    for _, row in pairs(lm.Loot.rows) do
      if row.Drop.armedUntil and not Armed(row.Drop) then Disarm(row.Drop); LM.Refresh() end
    end
    if lm.Assign.armedUntil and not Armed(lm.Assign) then Disarm(lm.Assign); LM.Refresh() end
  end)
end

-- The candidates of the session: bids highest first, or rolls best first (a tie marked); then those
-- waiting for their roll, the rolls that do not count and those who passed
local function Candidates(s)
  local L = ns.L
  local G = ns.GameDKP
  local list = {}
  -- items won in this raid: shown with every name; with the "+1" rule they order the main spec rolls
  local won = G.WonThisRaid()
  local function WonNote(name)
    local n = won[ns.Names.Key(name)] or 0
    return n > 0 and ("|cffff9a5a" .. L.DKP_WON_N:format(n) .. "|r  ") or ""
  end
  if s.mode == "bid" then
    local best = {}
    for _, bid in ipairs(s.bids) do
      local key = ns.Names.Key(bid.name)
      if not best[key] or bid.amount > best[key].amount then best[key] = bid end
    end
    for _, bid in pairs(best) do
      list[#list + 1] = { name = bid.name, amount = bid.amount, value = bid.amount .. " DKP",
        extra = WonNote(bid.name) .. L.DKP_HAS:format(G.Balance(bid.name)), at = bid.at }
    end
    table.sort(list, function(a, b)
      if a.amount ~= b.amount then return a.amount > b.amount end
      return a.at < b.at
    end)
  else
    local tied = {}
    for _, name in ipairs(s.result and s.result.tie or {}) do tied[ns.Names.Key(name)] = true end
    for _, roll in ipairs(ns.DKP.RollOrder(s, G.PlusOne())) do
      local notes = {}
      local wonNote = WonNote(roll.name)
      if wonNote ~= "" then notes[#notes + 1] = wonNote end
      if tied[ns.Names.Key(roll.name)] then notes[#notes + 1] = "|cffffd100" .. L.DKP_TIE .. "|r" end
      if roll.by == "lm" then notes[#notes + 1] = L.DKP_ROLLED_BY_LM end
      if (roll.count or 1) > 1 then notes[#notes + 1] = "|cffff9a5a" .. L.DKP_ROLLED_N:format(roll.count) .. "|r" end
      if not s.sr then notes[#notes + 1] = L.DKP_HAS:format(G.Balance(roll.name)) end -- (soft reserves: no DKP)
      list[#list + 1] = { name = roll.name, value = L["DKP_" .. roll.kind:upper()] .. " " .. roll.value,
        extra = table.concat(notes, "  "), tied = tied[ns.Names.Key(roll.name)] }
    end
    for _, roll in pairs(s.rolls) do
      if not roll.value then list[#list + 1] = { name = roll.name, value = L["DKP_" .. roll.kind:upper()] .. " ...", waiting = true } end
    end
    for key, bad in pairs(s.invalid or {}) do
      if not s.rolls[key] then
        list[#list + 1] = { name = bad.name, value = "|cffff5a4a/roll " .. bad.range .. "|r", extra = L.DKP_INVALID, invalid = true }
      end
    end
  end
  for _, name in pairs(s.passed) do list[#list + 1] = { name = name, value = "|cff777777" .. L.DKP_PASS .. "|r", passed = true } end
  return list
end

function LM.Refresh()
  if not lm or not lm:IsShown() then return end
  local L = ns.L
  local G = ns.GameDKP
  local s = G.session
  lm.Channel:SetText(L.DKP_CHANNEL_SHORT:format(L[CHANNEL_LABELS[ns.Settings().dkpChannel or "auto"] or "DKP_CHANNEL_AUTO"]))
  lm.Countdown:SetText(ns.Settings().dkpTicks == false and L.DKP_COUNTDOWN_OFF or L.DKP_COUNTDOWN_ON)
  -- soft reserves: no DKP standings button, the reserves button in its place
  local srMode = ns.GameSR.Enabled() or ns.GameLC.Enabled()
  lm.Reserves:SetShown(srMode)
  lm.Reserves:SetText(ns.GameLC.Enabled() and L.LC_BUTTON or L.RES_BUTTON)
  lm.Standings:SetShown(not srMode)
  lm.Reserves:ClearAllPoints()
  lm.Reserves:SetPoint("RIGHT", srMode and lm.Channel or lm.Standings, "LEFT", -4, 0)

  -- the items
  local items = G.LootList()
  lm.Loot:SetItems(items)
  lm.NoLoot:SetShown(#items == 0)
  local busy = s and not s.done
  local switch = G.CanSwitch()
  for _, row in pairs(lm.Loot.rows) do
    local item = row.item
    if item and row:IsShown() then
      local done = item.done
      row.Done:SetShown(done ~= nil)
      local sr = ns.GameSR.Enabled()
      local lc = ns.GameLC.Enabled()
      row.Bid:SetShown(not done and not sr and not lc)
      row.Roll:SetShown(not done)
      row.Roll:SetWidth((sr or lc) and 146 or 70)
      -- soft reserves: one tag what happens (HR / SR among n / free), who reserved but is not here
      local hard, kind
      if sr and not done then
        hard = ns.GameSR.Hard(item.link)
        local away = {}
        if hard and not lm.InGroup(hard) then
          away[1] = Colored(hard)
          hard = nil
        end
        local names = lm.ReserversOf(item.link)
        for _, name in ipairs(ns.GameSR.Reservers(item.link)) do
          if not lm.InGroup(name) then away[#away + 1] = Colored(name) end
        end
        for i, name in ipairs(names) do names[i] = Colored(name) end
        local tag
        if hard then
          kind = "hard"
          tag = "|cffff9933" .. L.RES_TAG_HARD:format(Colored(hard)) .. "|r"
        elseif #names > 0 then
          kind = "sr"
          tag = "|cff4ce64c" .. L.RES_TAG_SR:format(#names, table.concat(names, ", ")) .. "|r"
        else
          kind = "free"
          tag = "|cff888888" .. L.RES_TAG_FREE .. "|r"
        end
        if #away > 0 then tag = tag .. "  |cff888888" .. L.RES_TAG_AWAY:format(table.concat(away, ", ")) .. "|r" end
        row.Link:SetText(item.link .. "  " .. tag)
      end
      -- loot council: the roster's class priority and who of the group wishes for it (UI/LootWish.lua)
      if lc and not done and UI.LootWish then
        local tag = UI.LootWish.Tag(item.link, lm.InGroup)
        if tag ~= "" then row.Link:SetText(item.link .. "  " .. tag) end
      end
      row.Drop:SetShown(not done and item.key ~= nil)
      if done then
        row.Done:SetText((done.name and ((sr or lc) and L.RES_GIVEN_TO:format(Colored(done.name)) or L.DKP_GIVEN_TO:format(Colored(done.name), done.price or 0)))
          or (done.none and ("|cff888888" .. L.DKP_NOBODY .. "|r")) or ("|cff888888" .. L.DKP_DROPPED .. "|r"))
      else
        local mine = busy and s.openKey ~= nil and s.openKey == item.key
        -- while it is up: the other way only within the first seconds (a wrong click)
        row.Bid:SetEnabled(not busy or (mine and switch and s.mode ~= "bid"))
        row.Roll:SetEnabled(not busy or (mine and switch and s.mode ~= "roll"))
        row.Bid:SetText((mine and switch and s.mode ~= "bid") and ("» " .. L.DKP_AUCTION) or L.DKP_AUCTION)
        row.Roll:SetText((mine and switch and s.mode ~= "roll") and ("» " .. L.DKP_ROLL) or L.DKP_ROLL)
        row.Drop:SetText(Armed(row.Drop) and "|cffff5a4a?|r" or "x")
        if sr then
          row.Roll:SetEnabled(not busy)
          row.Roll:SetText((kind == "hard" and L.RES_GIVE) or (kind == "sr" and L.RES_ROLL_SR) or L.RES_ROLL_FREE)
        end
        if lc then
          local up = false
          for _, it in pairs(ns.GameLC.Items()) do
            if item.key and it.key == item.key and not it.done then up = true end
          end
          row.Roll:SetEnabled(not up)
          row.Roll:SetText(up and L.LC_ROW_UP or L.LC_ROW_START)
        end
      end
    end
  end

  local has = s ~= nil
  lm.ItemIcon:SetShown(has)
  lm.ItemIcon.Border:SetShown(has)
  for _, control in ipairs({ lm.Longer, lm.Stop, lm.ToDE, lm.ToMe, lm.ToRandom, lm.More, lm.Price, lm.Assign }) do control:SetShown(has) end
  if not has then
    lm.DEBox:Hide()
    lm.Item:SetText(L.DKP_NO_SESSION)
    lm.State:SetText("|cffaaaaaa" .. L.DKP_NO_SESSION_HINT .. "|r")
    lm.List:SetItems({})
    lm.Back:Hide()
    lm.Undo:Hide()
    lm.Done:Hide()
    return
  end
  if lm.sid ~= s.sid then
    lm.sid, lm.override, lm.priceFor = s.sid, nil, nil
    Disarm(lm.Assign)
  end
  lm.ItemIcon:SetTexture(ItemIcon(s.link))
  lm.Item:SetText(s.link)
  local list = Candidates(s)
  local tie = s.result and s.result.tie

  -- the winner: the highest bid, or the best roll (none while tied)
  local winner
  if not tie then
    for _, item in ipairs(list) do
      if not item.passed and not item.invalid and not item.waiting then winner = item break end
    end
  end
  lm.winner = winner
  local override
  for _, item in ipairs(list) do
    if lm.override and item.name == lm.override and not item.passed and not item.invalid then override = item end
  end
  if not override then lm.override = nil end

  -- the state
  local undo = G.UndoLeft()
  if s.done then
    if s.winner then
      local how = (s.how == "de" and L.DKP_STATE_DE) or (s.how == "self" and L.DKP_STATE_SELF) or (s.how == "rnd" and L.DKP_STATE_RANDOM) or L.DKP_STATE_WON
      local give = G.GiveLeft()
      lm.State:SetText(how:format(Colored(s.winner), s.price or 0) .. (give and ("  |cffaaaaaa" .. L.DKP_GIVING:format(math.ceil(give)) .. "|r") or ""))
    else
      lm.State:SetText(L.DKP_STATE_ENDED)
    end
  elseif tie then
    local names = {}
    for i, name in ipairs(tie) do names[i] = Colored(name) end
    lm.State:SetText(L.DKP_STATE_TIE:format(table.concat(names, ", "), s.result.value))
  elseif s.closed then
    if winner and s.sr == "hr" then
      lm.State:SetText(L.RES_STATE_HARD:format(Colored(winner.name)))
    else
      lm.State:SetText(winner and L.DKP_STATE_WINNER:format(Colored(winner.name), winner.amount or (s.result and s.result.value) or 0)
        or L.DKP_STATE_CLOSED)
    end
  else
    local text = (s.mode == "bid" and L.DKP_STATE_BID or L.DKP_STATE_ROLL):format(TimeLeft(s.ends))
    if s.only then
      local names = {}
      for _, name in pairs(s.only) do names[#names + 1] = name end
      text = text .. "  |cffaaaaaa" .. L.DKP_ONLY:format(table.concat(names, ", ")) .. "|r"
    end
    lm.State:SetText(text)
  end
  lm.List:SetItems(list)

  -- the buttons
  local running = not s.done
  lm.Longer:SetEnabled(running)
  lm.Stop:SetEnabled(running and not s.closed)
  local des = G.Disenchanters()
  lm.ToDE:SetEnabled(true) -- (right click picks the disenchanter at any time)
  lm.ToMe:SetEnabled(running)
  lm.ToRandom:SetEnabled(running)
  if not running then lm.DEBox:Hide() end
  lm.ToDE:SetText(ICON_DE .. (#des > 0 and L.DKP_TO_DE_NAME:format(des[1]) or L.DKP_DE_PICK))
  local target = override or winner
  -- the price: the target's bid, or a roll's price; it follows the target until the loot master types one
  if running and not lm.Price:HasFocus() then
    local price = s.mode == "bid" and (target and target.amount or 0) or (s.sr and 0) or G.Config().rollPrice
    local key = (target and target.name or "") .. "|" .. tostring(price) .. "|" .. s.sid
    if lm.priceFor ~= key then
      lm.priceFor = key
      lm.Price:SetText(tostring(price))
    end
  end
  lm.Price:SetEnabled(running)
  -- soft reserves: items cost nothing, the price stays 0 and out of sight
  lm.Price:SetShown(not s.sr)
  lm.PriceLabel:SetShown(not s.sr)
  local price = tonumber(lm.Price:GetText()) or 0
  lm.Assign:SetShown(running)
  if running then
    if not s.closed then
      lm.Assign:SetEnabled(false)
      lm.Assign:SetText(L.DKP_ASSIGN_RUNNING)
    elseif not target then
      -- a tie waits for its reroll; nobody at all: closing the item is the next step
      lm.Assign:SetEnabled(not tie)
      lm.Assign:SetText(tie and L.DKP_ASSIGN_TIE or L.DKP_ASSIGN_CLOSE)
    else
      lm.Assign:SetEnabled(true)
      if override then
        if s.sr then
          lm.Assign:SetText(Armed(lm.Assign) and ("|cffff5a4a" .. L.RES_ASSIGN_SURE:format(override.name) .. "|r")
            or ("|cffff9a5a" .. L.RES_ASSIGN_OTHER:format(override.name) .. "|r"))
        else
          lm.Assign:SetText(Armed(lm.Assign) and ("|cffff5a4a" .. L.DKP_ASSIGN_SURE:format(override.name, price) .. "|r")
            or ("|cffff9a5a" .. L.DKP_ASSIGN_OTHER:format(override.name, price) .. "|r"))
        end
      else
        lm.Assign:SetText(s.sr and L.RES_ASSIGN_WINNER:format(target.name) or L.DKP_ASSIGN_WINNER:format(target.name, price))
      end
    end
  end
  lm.Back:SetShown(running and override ~= nil)
  lm.Undo:SetShown(undo ~= nil)
  if undo then lm.Undo:SetText(L.HUD_UNDO_N:format(math.ceil(undo))) end
  lm.Done:SetShown(s.done and not undo or false)
end

-- The disenchant's comment box: open, empty, the cursor in it
function LM.AskDE()
  local G = ns.GameDKP
  local s = G.session
  local des = G.Disenchanters()
  if not lm or not s or s.done or #des == 0 then return end
  local box = lm.DEBox
  box.Title:SetText(ns.L.DE_COMMENT_TITLE:format(s.link, Colored(des[1])))
  box.Edit:SetText("")
  box:Show()
  box.Edit:SetFocus()
end

function LM.Show()
  if not ns.GameDKP.CanEdit() then return end
  if not lm then BuildLootMaster() end
  lm:Show()
  LM.Refresh()
end

function LM.Toggle()
  if lm and lm:IsShown() then lm:Hide() else LM.Show() end
end

ns.On("DKP_LOOT", function(open)
  if open then LM.Show() else LM.Refresh() end
end)
ns.On("DKP_SESSION", function()
  if ns.GameDKP.session then LM.Show() else LM.Refresh() end
end)
ns.On("DKP_RAID", function() LM.Refresh() end)

-- bid / roll window -----------------------------------------------------------------------------------
-- Everyone's window while an item is up. Above: the item and its time. An auction shows at a glance the
-- highest bid, one's own bid (leading or outbid), one's DKP and what is left after the bid typed in; then
-- the bids (or the rolls) one below the other, one's own line marked. Below: bid / main spec, off spec,
-- and apart from them "pass" (after a pass: "join again").
-- Against misclicks: for a moment after it appears it takes no clicks; in combat it does not appear at all
-- (the raid bar blinks, its "Open" brings it); a bid far above the rest needs a second click.

local BID = {}
UI.DKPBid = BID
local bid
local hideTimer

local REFUSED = { low = "DKP_REFUSED_LOW", funds = "DKP_REFUSED_FUNDS", winning = "DKP_REFUSED_WINNING", closed = "DKP_REFUSED_CLOSED" }
local ROWS = 6
local ROW_H = 16
local LOCK = 0.8 -- seconds without clicks after the window appears

local function InCombat()
  return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

local function BuildBid()
  local L = ns.L
  local G = ns.GameDKP
  bid = Window(330, 300, L.DKP_LOOT_UP, "dkpBidPoint")
  if not ns.Settings().dkpBidPoint then
    bid:ClearAllPoints()
    bid:SetPoint("TOP", UIParent, "TOP", 0, -140)
  end
  -- closing only hides it: the item stays up, the raid bar brings the window back
  bid.Close:SetScript("OnClick", function() G.HideActive(true) end)
  -- the raid group's DKP (the same window as the loot master's "DKP" button), beside the close button
  bid.Standings = W.Button(bid, L.ST_SHOW_BUTTON, function() UI.DKPStandings.Toggle() end, 70, { small = true, maxWidth = 100 })
  bid.Standings:SetPoint("TOPRIGHT", -30, -6)
  W.Tooltip(bid.Standings, L.ST_TITLE, L.ST_TIP)
  bid.Icon = W.Icon(bid, 36)
  bid.Icon.Border:SetPoint("TOPLEFT", 14, -32)
  bid.Item = W.Text(bid, "GameFontHighlight")
  bid.Item:SetPoint("TOPLEFT", 58, -34)
  bid.Item:SetPoint("RIGHT", -12, 0)
  bid.Item:SetWordWrap(false)
  local area = ns.CreateFrame("Frame", nil, bid)
  area:SetPoint("TOPLEFT", 12, -30)
  area:SetSize(300, 40)
  LinkTooltip(area, function() return G.active and G.active.link end)
  ItemClicks(area, function() return G.active and G.active.link end)
  bid.Time = W.Text(bid, "GameFontNormal")
  bid.Time:SetPoint("TOPLEFT", 58, -52)
  bid.Track = bid:CreateTexture(nil, "ARTWORK")
  bid.Track:SetColorTexture(0.13, 0.11, 0.08, 1)
  bid.Track:SetPoint("TOPLEFT", 14, -76)
  bid.Track:SetPoint("TOPRIGHT", -14, -76)
  bid.Track:SetHeight(6)
  bid.Fill = bid:CreateTexture(nil, "OVERLAY")
  bid.Fill:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.9)
  bid.Fill:SetPoint("TOPLEFT", bid.Track, "TOPLEFT")
  bid.Fill:SetHeight(6)

  -- the overview of an auction: label, number, note
  bid.Grid = {}
  for i, key in ipairs({ "HIGH", "MINE", "HAVE", "AFTER" }) do
    local label = W.Text(bid, "GameFontNormalSmall", L["DKP_GRID_" .. key])
    label:SetPoint("TOPLEFT", 16, -88 - (i - 1) * 18)
    local value = W.Text(bid, "GameFontHighlightLarge")
    value:SetPoint("TOPLEFT", 130, -86 - (i - 1) * 18)
    value:SetWidth(50)
    value:SetJustifyH("RIGHT")
    local note = W.Text(bid, "GameFontHighlightSmall")
    note:SetPoint("LEFT", value, "RIGHT", 10, 0)
    note:SetPoint("RIGHT", bid, "RIGHT", -12, 0)
    note:SetWordWrap(false)
    bid.Grid[key] = { label = label, value = value, note = note }
  end

  -- the bids or rolls, one below the other
  bid.ListTitle = W.Text(bid, "GameFontNormalSmall")
  bid.Rows = {}
  for i = 1, ROWS do
    local row = ns.CreateFrame("Frame", nil, bid)
    row:SetHeight(ROW_H)
    row.Mark = row:CreateTexture(nil, "BACKGROUND")
    row.Mark:SetAllPoints()
    row.Mark:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.22)
    row.Rank = W.Text(row, "GameFontDisableSmall")
    row.Rank:SetPoint("LEFT", 4, 0)
    row.Rank:SetWidth(18)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 24, 0)
    row.Name:SetWidth(180)
    row.Name:SetWordWrap(false)
    row.Value = W.Text(row, "GameFontHighlightSmall")
    row.Value:SetPoint("RIGHT", -6, 0)
    row.Value:SetJustifyH("RIGHT")
    bid.Rows[i] = row
  end
  bid.More = W.Text(bid, "GameFontDisableSmall")
  bid.Info = W.Text(bid, "GameFontHighlightSmall")
  bid.Info:SetPoint("RIGHT", -14, 0)
  bid.Info:SetWordWrap(true)
  bid.Note = W.Text(bid, "GameFontNormalSmall")
  bid.Note:SetPoint("RIGHT", -14, 0)

  -- auction controls; a bid far above the others needs a second click
  bid.Amount = W.EditBox(bid, 56, true)
  bid.Amount:SetPoint("BOTTOMLEFT", 20, 14)
  bid.Amount:SetScript("OnTextChanged", function() BID.Refresh() end)
  local function Send()
    local a = G.active
    local amount = tonumber(bid.Amount:GetText())
    if not a or not amount then return end
    local next = a.high and (a.high.amount + a.step) or a.minBid
    local wild = amount > math.max(G.MyBalance() / 2, next) or amount > next + 3 * a.step
    -- the highest bid is one's own already: raising it is allowed, on purpose (a second click)
    local leading = a.high and ns.Names.Same(a.high.name, ns.PlayerName())
    if (wild or leading) and not Armed(bid.Send) then
      bid.armReason = leading and "leading" or "wild"
      Arm(bid.Send)
      BID.Refresh()
      return
    end
    Disarm(bid.Send)
    bid.Amount:ClearFocus()
    G.Bid(amount)
  end
  bid.Amount:SetScript("OnEnterPressed", Send)
  bid.Plus = W.Button(bid, "+", function()
    local a = G.active
    if not a then return end
    bid.Amount:SetText(tostring((tonumber(bid.Amount:GetText()) or 0) + a.step))
  end, 28, { small = true, pad = 8 })
  bid.Plus:SetPoint("LEFT", bid.Amount, "RIGHT", 4, 0)
  bid.Send = W.Button(bid, L.DKP_BID, Send, 110, { small = true, maxWidth = 170 })
  bid.Send:SetPoint("LEFT", bid.Plus, "RIGHT", 4, 0)
  -- roll controls
  bid.MS = W.Button(bid, L.DKP_MS_BUTTON, function() G.Roll("ms") end, 96, { small = true })
  bid.MS:SetPoint("BOTTOMLEFT", 14, 14)
  bid.OS = W.Button(bid, L.DKP_OS_BUTTON, function() G.Roll("os") end, 96, { small = true })
  bid.OS:SetPoint("LEFT", bid.MS, "RIGHT", 6, 0)
  -- pass: small, grey, apart; after a pass "join again"
  bid.Pass = W.Button(bid, L.DKP_PASS, function()
    local a = G.active
    if a and a.mine == "pass" then G.Unpass() else G.Pass() end
  end, 64, { small = true })
  bid.Pass:SetPoint("BOTTOMRIGHT", -14, 14)

  local acc = 0
  bid:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.2 then return end
    acc = 0
    BID.Tick()
  end)
end

-- The time text and bar; the moments the buttons change by themselves (lock over, time up, arm over)
function BID.Tick()
  local a = ns.GameDKP.active
  if not bid or not a then return end
  local left = TimeLeft(a.ends)
  if bid.lockUntil and GetTime() >= bid.lockUntil then
    bid.lockUntil = nil
    return BID.Refresh()
  end
  if bid.Send.armedUntil and not Armed(bid.Send) then
    Disarm(bid.Send)
    return BID.Refresh()
  end
  if a.result then
    bid.Time:SetText("")
    bid.Fill:SetWidth(0.1)
    return
  end
  bid.Time:SetText(left > 0 and ns.L.DKP_TIME_LEFT:format(left) or ("|cffaaaaaa" .. ns.L.HUD_DECIDING .. "|r"))
  if left == 0 and not a.timeUp then
    a.timeUp = true
    return BID.Refresh()
  elseif left > 0 then
    a.timeUp = nil
  end
  a.total = math.max(a.total or left, left, 1)
  bid.Fill:SetWidth(math.max(0.1, (bid.Track:GetWidth() or 280) * math.max(0, a.ends - GetTime()) / a.total))
end

-- The lines of the list: { rank, name, value, mine }
local function ListLines(a)
  local L = ns.L
  local me = ns.PlayerName()
  local lines = {}
  -- items won in this raid ("+1"), beside the names
  local won = ns.GameDKP.WonThisRaid()
  if a.mode == "bid" then
    local best, order = {}, {}
    for _, b in ipairs(a.bids or {}) do
      local key = ns.Names.Key(b.name)
      if not best[key] then order[#order + 1] = key end
      if not best[key] or b.amount > best[key].amount then best[key] = b end
    end
    local list = {}
    for _, key in ipairs(order) do list[#list + 1] = best[key] end
    table.sort(list, function(x, y) return x.amount > y.amount end)
    for i, b in ipairs(list) do
      lines[i] = { rank = i, name = b.name, value = b.amount .. " DKP", mine = ns.Names.Same(b.name, me),
        won = won[ns.Names.Key(b.name)] }
    end
  else
    local rolls = {}
    for _, roll in pairs(a.rolls) do if roll.value then rolls[#rolls + 1] = roll end end
    for i, roll in ipairs(ns.DKP.RollOrder({ rolls = rolls }, ns.GameDKP.PlusOne())) do
      local kind = roll.kind or "ms"
      lines[i] = { rank = i, name = roll.name, value = (kind == "ms" and "|cffffffff" or "|cffaaaaaa") .. L["DKP_" .. kind:upper()]
        .. " " .. roll.value .. "|r", mine = ns.Names.Same(roll.name, me), won = won[ns.Names.Key(roll.name)] }
    end
  end
  return lines
end

function BID.Refresh()
  local L = ns.L
  local G = ns.GameDKP
  local a = G.active
  if not a then
    if bid then bid:Hide() end
    return
  end
  -- quietly switched between auction and roll: the next one follows at once
  if a.result and a.result.quiet then
    if bid then bid:Hide() end
    return
  end
  -- a new item: in combat only the raid bar knows of it
  if a.sid ~= BID.sid then
    BID.sid = a.sid
    if InCombat() and not a.hidden then a.deferred = true end
  end
  if a.hidden or a.deferred then
    if bid then bid:Hide() end
    return
  end
  -- soft reserves: a roll among the reservers or a hard reserve comes up only for those it is about
  if a.sr and a.only and not a.result then
    local mine = false
    for _, name in ipairs(a.only) do mine = mine or ns.Names.Same(name, ns.PlayerName()) end
    if not mine then
      if bid then bid:Hide() end
      return
    end
  end
  if not bid then BuildBid() end
  if hideTimer then hideTimer:Cancel(); hideTimer = nil end
  if not bid:IsShown() or bid.shownFor ~= a.sid then
    bid.shownFor = a.sid
    bid.lockUntil = GetTime() + LOCK
    Disarm(bid.Send)
  end
  bid:Show()
  bid.Icon:SetTexture(ItemIcon(a.link))
  bid.Item:SetText(a.link)
  local isBid = a.mode == "bid"
  bid.Title:SetText(isBid and L.DKP_AUCTION_TITLE or (a.sr == "hr" and L.RES_HARD_TITLE)
    or (a.sr and a.only and L.RES_ROLL_TITLE) or (a.sr and L.RES_FREE_TITLE) or L.DKP_ROLL_TITLE)
  bid.Standings:SetShown(not a.sr) -- (soft reserves: no DKP)

  -- who may take part (a reroll: only the tied), and whether the buttons take clicks now
  local allowed = true
  if a.only then
    allowed = false
    for _, name in ipairs(a.only) do allowed = allowed or ns.Names.Same(name, ns.PlayerName()) end
  end
  local locked = bid.lockUntil ~= nil and GetTime() < bid.lockUntil
  local open = not a.result and TimeLeft(a.ends) > 0 and allowed and not locked

  -- the overview of an auction
  local y = -88
  local mine = G.MyBalance()
  for _, cell in pairs(bid.Grid) do
    cell.label:SetShown(isBid)
    cell.value:SetShown(isBid)
    cell.note:SetShown(isBid)
  end
  if isBid then
    local me = ns.PlayerName()
    local high = a.high
    local leading = high and ns.Names.Same(high.name, me)
    local g = bid.Grid
    g.HIGH.value:SetText(high and tostring(high.amount) or "–")
    g.HIGH.note:SetText(high and (leading and ("|cff40e040" .. L.DKP_GRID_YOU .. "|r") or Colored(high.name))
      or ("|cffaaaaaa" .. L.DKP_GRID_FROM:format(a.minBid) .. "|r"))
    g.MINE.value:SetText(a.myBid and tostring(a.myBid) or "–")
    if not a.myBid then
      g.MINE.note:SetText("")
    elseif leading then
      g.MINE.note:SetText("|cff40e040" .. L.DKP_GRID_LEADING .. "|r")
    else
      g.MINE.note:SetText("|cffff5a4a" .. L.DKP_GRID_OUTBID .. "|r")
    end
    g.HAVE.value:SetText(tostring(mine))
    g.HAVE.note:SetText("|cffaaaaaa" .. G.PoolName(a.pool) .. "|r")
    local typed = tonumber(bid.Amount:GetText())
    local after = typed and (mine - typed) or nil
    g.AFTER.value:SetText(after and ((after < 0 and "|cffff5a4a" or "|cffffffff") .. after .. "|r") or "–")
    g.AFTER.note:SetText(typed and ("|cffaaaaaa" .. L.DKP_GRID_IF:format(typed) .. "|r") or "")
    y = -88 - 4 * 18 - 6
  end

  -- the list
  local lines = ListLines(a)
  bid.ListTitle:ClearAllPoints()
  bid.ListTitle:SetPoint("TOPLEFT", 16, y)
  bid.ListTitle:SetText(isBid and L.DKP_LIST_BIDS or L.DKP_LIST_ROLLS)
  y = y - 16
  local shown = math.min(ROWS, #lines)
  -- one's own line always in the list, also beyond the first rows
  local mineAt
  for i, line in ipairs(lines) do if line.mine then mineAt = i end end
  for i = 1, ROWS do
    local row = bid.Rows[i]
    local line = lines[i]
    if i == ROWS and mineAt and mineAt > ROWS then line = lines[mineAt] end
    if line and i <= shown then
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 12, y - (i - 1) * ROW_H)
      row:SetPoint("RIGHT", bid, "RIGHT", -12, 0)
      row.Rank:SetText(line.rank .. ".")
      row.Name:SetText(Colored(line.name) .. ((line.won or 0) > 0 and ("  |cffff9a5a+" .. line.won .. "|r") or ""))
      row.Value:SetText(line.value)
      row.Mark:SetShown(line.mine)
      row:Show()
    else
      row:Hide()
    end
  end
  if #lines == 0 then
    bid.More:ClearAllPoints()
    bid.More:SetPoint("TOPLEFT", 36, y)
    bid.More:SetText(isBid and L.DKP_NO_BIDS_YET or L.DKP_NO_ROLLS)
    bid.More:Show()
    shown = 1
  elseif #lines > ROWS then
    bid.More:ClearAllPoints()
    bid.More:SetPoint("TOPLEFT", 36, y - shown * ROW_H)
    bid.More:SetText(L.DKP_LIST_MORE:format(#lines - ROWS))
    bid.More:Show()
    shown = shown + 1
  else
    bid.More:Hide()
  end
  y = y - shown * ROW_H - 6

  -- the loot master's note, who may roll on a reroll
  local extra = {}
  if a.note then extra[#extra + 1] = "|cffffd100" .. a.note .. "|r" end
  if a.only and a.sr == "sr" then
    extra[#extra + 1] = "|cffaaaaaa" .. L.RES_ONLY:format(table.concat(a.only, ", ")) .. "|r"
  elseif a.only and not a.sr then
    extra[#extra + 1] = "|cffaaaaaa" .. L.DKP_ONLY:format(table.concat(a.only, ", ")) .. "|r"
  end
  bid.Info:ClearAllPoints()
  bid.Info:SetPoint("TOPLEFT", 16, y)
  bid.Info:SetPoint("RIGHT", -14, 0)
  bid.Info:SetText(table.concat(extra, "  "))
  if #extra > 0 then y = y - 16 end

  -- what happened to one's own part
  local note = ""
  if a.result then
    if a.result.cancelled then
      note = L.DKP_RESULT_CANCELLED
    elseif a.result.winner then
      local me = ns.Names.Same(a.result.winner, ns.PlayerName())
      local text = a.sr and L.RES_RESULT_WON:format(a.result.winner) or L.DKP_RESULT_WON:format(a.result.winner, a.result.amount)
      note = (me and "|cff40e040" or "") .. text .. (me and "|r" or "")
    else
      note = L.DKP_RESULT_NONE
    end
    local shownFor = a
    hideTimer = C_Timer.NewTimer(8, function()
      hideTimer = nil
      if G.active == shownFor then G.CloseActive() end
    end)
  elseif a.reopened and TimeLeft(a.ends) == 0 then
    note = "|cffaaaaaa" .. L.DKP_REOPENED .. "|r"
  elseif a.sr == "hr" then
    note = "|cffff9933" .. L.RES_HARD_YOURS .. "|r"
  elseif not allowed then
    note = "|cffaaaaaa" .. (a.sr and L.RES_NOT_RESERVED or L.DKP_NOT_IN_REROLL) .. "|r"
  elseif a.refused then
    note = "|cffff5a4a" .. L[REFUSED[a.refused] or "DKP_REFUSED_LOW"] .. "|r"
  elseif a.mine == "pass" then
    note = L.DKP_YOU_PASSED
  elseif a.mine == "ms" or a.mine == "os" then
    note = L.DKP_YOU_ROLLED:format(L["DKP_" .. a.mine:upper()])
  elseif a.sr == "sr" and a.only then
    note = "|cff4ce64c" .. L.RES_YOU_RESERVED .. "|r"
  elseif Armed(bid.Send) then
    note = "|cffff9a5a" .. (bid.armReason == "leading" and L.DKP_BID_LEADING or L.DKP_BID_WILD) .. "|r"
  end
  bid.Note:ClearAllPoints()
  bid.Note:SetPoint("TOPLEFT", 16, y)
  bid.Note:SetPoint("RIGHT", -14, 0)
  bid.Note:SetText(note)
  if note ~= "" then y = y - 16 end

  -- the buttons
  for _, control in ipairs({ bid.Amount, bid.Plus, bid.Send }) do control:SetShown(isBid and not a.result) end
  -- a hard reserve: nothing to roll; a roll among the reservers: main spec only
  local hard = a.sr == "hr"
  bid.MS:SetShown(not isBid and not a.result and not hard)
  bid.MS:SetText((a.sr and a.only) and L.RES_ROLL_BUTTON or L.DKP_MS_BUTTON)
  bid.OS:SetShown(not isBid and not a.result and not hard and not (a.sr and a.only))
  bid.Pass:SetShown(not a.result and not hard)
  bid.Pass:SetEnabled(open)
  bid.Pass:SetText(a.mine == "pass" and L.DKP_UNPASS or L.DKP_PASS)
  bid.MS:SetEnabled(open and a.mine == nil)
  bid.OS:SetEnabled(open and a.mine == nil)
  bid.Send:SetEnabled(open and a.mine ~= "pass")
  bid.Plus:SetEnabled(open)
  if isBid and not bid.Amount:HasFocus() then
    local nextBid = a.high and (a.high.amount + a.step) or a.minBid
    if bid.amountFor ~= (a.sid .. ":" .. nextBid) then
      bid.amountFor = a.sid .. ":" .. nextBid
      bid.Amount:SetText(tostring(nextBid))
    end
  end
  local typed = tonumber(bid.Amount:GetText())
  bid.Send:SetText(Armed(bid.Send) and ("|cffff5a4a" .. L.DKP_BID_SURE:format(typed or 0) .. "|r")
    or (typed and L.DKP_BID_N:format(typed) or L.DKP_BID))
  bid:SetHeight(-y + (a.result and 14 or 50))
  BID.Tick()
end

ns.On("DKP_ACTIVE", function() BID.Refresh() end)
-- the balance shown in the window changes with the ledger
ns.On("DKP", function() if bid and bid:IsShown() then BID.Refresh() end end)
-- out of combat: the item that came during the fight shows now
ns.On("DKP_COMBAT", function(fighting)
  local a = ns.GameDKP.active
  if not fighting and a and a.deferred and not a.result then
    a.deferred = nil
    BID.Refresh()
  end
end)

-- DKP of the raid group --------------------------------------------------------------------------------
-- A small window ("DKP" on the loot master window and the raid bar): the raid group's members by DKP,
-- with what they gained or spent in this raid and their part in the item up now.

local ST = {}
UI.DKPStandings = ST
local st

-- Who belongs to the raid group: the planned group of the raid, else whoever is in the group
local function RaidMembers()
  local G = ns.GameDKP
  local raid = G.Raid()
  local group = raid and raid.group and ns.GameRaidGroups.Get(raid.group)
  local names = {}
  if group then
    for _, entry in ipairs(group.members) do names[#names + 1] = entry.n end
  else
    names = G.GroupMembers()
  end
  return names, group
end

-- { [nameKey] = DKP gained (+) or spent (-) since start }, and { [nameKey] = { loot entries, oldest first } }
local function Since(start)
  local G = ns.GameDKP
  local data = G.Data()
  local map, loot = {}, {}
  if not data or not start then return map, loot end
  local _, undone = G.Standings()
  local pool = G.Pool()
  for _, e in pairs(data.entries) do
    if e.ts >= start and not undone[e.id] and e.n and ns.DKP.Pool(e) == pool then
      if e.k == "loot" then
        local key = ns.Names.Key(e.n[1])
        map[key] = (map[key] or 0) - e.a
        loot[key] = loot[key] or {}
        table.insert(loot[key], e)
      elseif e.k == "award" or e.k == "adjust" then
        for _, name in ipairs(e.n) do
          local key = ns.Names.Key(name)
          map[key] = (map[key] or 0) + e.a
        end
      end
    end
  end
  for _, list in pairs(loot) do table.sort(list, function(x, y) return x.ts < y.ts end) end
  return map, loot
end

local function BuildStandings()
  local L = ns.L
  st = Window(350, 380, L.ST_TITLE, "dkpStandingsPoint")
  st.Sub = W.Text(st, "GameFontDisableSmall")
  st.Sub:SetPoint("TOPLEFT", 12, -28)
  st.Sub:SetPoint("RIGHT", -12, 0)
  local head = { { L.DKP_COL_NAME, 28 }, { L.DKP_COL_DKP, 176 }, { L.ST_RAID, 226 }, { L.ST_ITEMS, 268 } }
  for _, h in ipairs(head) do
    local text = W.Text(st, "GameFontNormalSmall", h[1])
    text:SetPoint("TOPLEFT", h[2], -46)
  end
  st.List = W.ScrollList(st, 18, function(row)
    row.Rank = W.Text(row, "GameFontDisableSmall")
    row.Rank:SetPoint("LEFT", 2, 0)
    row.Rank:SetWidth(20)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 22, 0)
    row.Name:SetWidth(140)
    row.Name:SetWordWrap(false)
    row.DKP = W.Text(row, "GameFontHighlightSmall")
    row.DKP:SetPoint("LEFT", 160, 0)
    row.DKP:SetWidth(44)
    row.DKP:SetJustifyH("RIGHT")
    row.Raid = W.Text(row, "GameFontHighlightSmall")
    row.Raid:SetPoint("LEFT", 214, 0)
    row.Raid:SetWidth(40)
    row.Raid:SetJustifyH("RIGHT")
    -- the items they got in this raid: how many, the items themselves on mouseover
    row.Items = W.Text(row, "GameFontHighlightSmall")
    row.Items:SetPoint("LEFT", 262, 0)
    row.Items:SetWidth(36)
    row.Items:SetJustifyH("CENTER")
    row:SetScript("OnEnter", function(self)
      local loot = self.loot
      if not self.name then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(Colored(self.name))
      if not loot or #loot == 0 then
        GameTooltip:AddLine(ns.L.ST_NO_ITEMS, 0.6, 0.6, 0.6)
      else
        GameTooltip:AddLine(ns.L.ST_ITEMS_TIP:format(#loot), 1, 0.82, 0)
        for _, e in ipairs(loot) do
          local how = (e.h == "de" and ns.L.DKP_REASON_DE) or (e.h == "self" and ns.L.DKP_REASON_SELF)
            or (e.h == "rnd" and ns.L.DKP_REASON_RANDOM) or nil
          GameTooltip:AddDoubleLine((e.i or "?") .. (how and ("  |cffaaaaaa(" .. how .. ")|r") or ""),
            (e.a or 0) .. " DKP", 1, 1, 1, 0.8, 0.8, 0.8)
        end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- right click: adjust their DKP in the raid's pool, whisper
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", function(self, button)
      local name = self.name
      if button ~= "RightButton" or not name then return end
      W.OpenMenu(self, {
        { text = Colored(name), isTitle = true },
        { text = ns.L.MENU_DKP_ADJUST, disabled = not ns.GameDKP.CanEdit(), onClick = function() UI.DKPAdjust.Open(name, ns.GameDKP.Pool(), "add") end },
        { text = ns.L.MENU_WHISPER, disabled = not ns.Roster.Find(name), onClick = function() UI.DKPWhisper(name) end },
      }, 200)
    end)
    row.Mark = row:CreateTexture(nil, "BACKGROUND")
    row.Mark:SetAllPoints()
    row.Mark:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.22)
  end, function(row, item, index)
    row.name = item.name
    row.Rank:SetText(index .. ".")
    row.Name:SetText(Colored(item.name))
    row.Name:SetAlpha(item.here and 1 or 0.5)
    row.DKP:SetText(item.dkp)
    row.Raid:SetText(item.gain > 0 and ("|cff40e040+" .. item.gain .. "|r") or item.gain < 0 and ("|cffff5a4a" .. item.gain .. "|r") or "")
    row.loot = item.loot
    row.Items:SetText(item.loot and #item.loot > 0 and ("|cffffd100" .. #item.loot .. "|r") or "")
    row.Mark:SetShown(item.me)
  end)
  st.List:SetPoint("TOPLEFT", 8, -62)
  st.List:SetPoint("BOTTOMRIGHT", -28, 10)
  local acc = 0
  st:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 1 then return end
    acc = 0
    ST.Refresh()
  end)
end

function ST.Refresh()
  if not st or not st:IsShown() then return end
  local L = ns.L
  local G = ns.GameDKP
  local names, group = RaidMembers()
  local raid = G.Raid()
  local start = (raid and raid.start) or (G.raidInfo and G.raidInfo.start)
  local gains, loot = Since(start)
  local here = {}
  for _, name in ipairs(G.GroupMembers()) do here[ns.Names.Key(name)] = true end
  local items = {}
  for _, name in ipairs(names) do
    local key = ns.Names.Key(name)
    items[#items + 1] = { name = name, dkp = G.Balance(name), gain = gains[key] or 0, loot = loot[key],
      here = here[key] or false, me = ns.Names.Same(name, ns.PlayerName()) }
  end
  table.sort(items, function(x, y)
    if x.dkp ~= y.dkp then return x.dkp > y.dkp end
    return x.name < y.name
  end)
  st.List:SetItems(items)
  local present = 0
  for _, item in ipairs(items) do if item.here then present = present + 1 end end
  st.Sub:SetText(L.DKP_POOL_SHORT:format(G.PoolName(G.Pool())) .. " · " .. L.ST_SUB:format(#items, present))
end

function ST.Toggle()
  if st and st:IsShown() then st:Hide() return end
  if not st then BuildStandings() end
  st:Show()
  ST.Refresh()
end

ns.On("DKP", function() ST.Refresh() end)
ns.On("DKP_SESSION", function() ST.Refresh() end)
ns.On("DKP_ACTIVE", function() ST.Refresh() end)
-- Start raid --------------------------------------------------------------------------------------------
-- How a DKP raid starts, the same from everywhere (DKP tab, the raid bar's reminder, the raid groups):
--   1. the raid group (it decides the raid's DKP pool and who gets its boss kills and bonuses)
--   2. import the players signed up (to come: the button is there, not yet live)
--   3. start
-- UI.DKPStartRaid.Open(groupId) opens it, with that group picked.

local SR = {}
UI.DKPStartRaid = SR
local sr

local function BuildStartRaid()
  local L = ns.L
  local G = ns.GameRaidGroups
  sr = Window(440, 480, L.SR_TITLE, "dkpStartRaidPoint")
  if not ns.Settings().dkpStartRaidPoint then
    sr:ClearAllPoints()
    sr:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  end
  sr:SetFrameStrata("DIALOG")

  -- 1. the raid group
  local step1 = W.Text(sr, "GameFontNormal", L.SR_STEP_GROUP)
  step1:SetPoint("TOPLEFT", 14, -34)
  sr.List = W.ScrollList(sr, 34, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlight")
    row.Name:SetPoint("TOPLEFT", 8, -3)
    row.Name:SetPoint("RIGHT", -8, 0)
    row.Name:SetWordWrap(false)
    row.Info = W.Text(row, "GameFontDisableSmall")
    row.Info:SetPoint("TOPLEFT", 8, -19)
    row.Info:SetPoint("RIGHT", -8, 0)
    row.Info:SetWordWrap(false)
    row.Pick = row:CreateTexture(nil, "BACKGROUND")
    row.Pick:SetAllPoints()
    row.Pick:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.28)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row:SetScript("OnMouseUp", function(self)
      if self.group then sr.pick = self.group.id; SR.Refresh() end
    end)
  end, function(row, group)
    row.group = group
    local mine = ns.RaidGroups.Has(group, ns.PlayerName())
    row.Name:SetText(group.name .. (mine and ("  |cff40e040" .. L.RG_MINE .. "|r") or ""))
    -- the planned members already in the group
    local inGroup = {}
    for _, name in ipairs(ns.GameDKP.GroupMembers()) do inGroup[ns.Names.Key(name)] = true end
    local here = 0
    for _, entry in ipairs(group.members) do if inGroup[ns.Names.Key(entry.n)] then here = here + 1 end end
    row.Info:SetText(L.RG_ROW_INFO:format(G.RaidName(group) or "?", group.size, #group.members, group.size)
      .. (group.when and ("  · " .. group.when) or "") .. "  · " .. L.SR_HERE:format(here))
    row.Pick:SetShown(sr.pick == group.id)
  end)
  sr.List:SetPoint("TOPLEFT", 10, -52)
  sr.List:SetPoint("RIGHT", sr, "RIGHT", -30, 0)
  sr.List:SetHeight(34 * 5)
  sr.None = W.Text(sr, "GameFontDisable", L.SR_NO_GROUPS)
  sr.None:SetPoint("TOPLEFT", 16, -60)
  sr.None:SetPoint("RIGHT", -16, 0)
  sr.Groups = W.Button(sr, L.RG_TITLE, function() UI.RaidGroups.Show() end, 120, { small = true })
  sr.Groups:SetPoint("TOPRIGHT", -14, -30)
  W.Tooltip(sr.Groups, L.RG_TITLE, L.SR_GROUPS_TIP)

  -- 2. the players signed up
  local step2 = W.Text(sr, "GameFontNormal", L.SR_STEP_IMPORT)
  step2:SetPoint("TOPLEFT", 14, -236)
  sr.Import = W.Button(sr, L.SR_IMPORT, function() end, 200, { small = true })
  sr.Import:SetPoint("TOPLEFT", 14, -254)
  sr.Import:SetEnabled(false)
  W.Tooltip(sr.Import, L.SR_IMPORT, L.SR_IMPORT_SOON)
  local soon = W.Text(sr, "GameFontDisableSmall", L.SR_IMPORT_SOON)
  soon:SetPoint("LEFT", sr.Import, "RIGHT", 10, 0)
  soon:SetPoint("RIGHT", -14, 0)

  -- 3. the disenchanter (settings.dkpDisenchanter, as the loot master's "Disenchant" takes it): one of the
  -- raid group, enchanters first; or the target. A second one stands in when the first cannot take an item.
  local stepDE = W.Text(sr, "GameFontNormal", L.SR_STEP_DE)
  stepDE:SetPoint("TOPLEFT", 14, -290)
  local function DEItems(backup)
    local L = ns.L
    local group = sr.pick and ns.GameRaidGroups.Get(sr.pick)
    local items = { { text = backup and L.SR_DE_BACKUP or L.SR_DE, isTitle = true } }
    if not backup then
      items[#items + 1] = { text = L.SR_DE_NONE, onClick = function() ns.Settings().dkpDisenchanter = nil; SR.Refresh() end }
    end
    local list = {}
    for _, entry in ipairs(group and group.members or {}) do
      local m = ns.GameDKP.Member(entry.n)
      local profs = m and m.key and ns.Roster.Find(m.name) and ns.TradeSkill.ProfsOf(m) or nil
      list[#list + 1] = { name = entry.n, enchanter = profs and profs[333] and true or false }
    end
    table.sort(list, function(a, b)
      if a.enchanter ~= b.enchanter then return a.enchanter end
      return ns.Names.Lower(a.name) < ns.Names.Lower(b.name)
    end)
    local now = ns.GameDKP.Disenchanters()
    for _, entry in ipairs(list) do
      local chosen = false
      for _, name in ipairs(now) do chosen = chosen or ns.Names.Same(name, entry.name) end
      items[#items + 1] = { text = Colored(entry.name) .. (entry.enchanter and ("  |cff8fb0ff" .. L.SR_ENCHANTER .. "|r") or ""),
        checked = chosen, onClick = function()
          local out = backup and now or {}
          if backup then
            local keep = {}
            for _, name in ipairs(out) do if not ns.Names.Same(name, entry.name) then keep[#keep + 1] = name end end
            out = keep
            if #out == 0 then out = { entry.name } else table.insert(out, 2, entry.name) end
          else
            out = { entry.name }
            for i = 2, #now do if not ns.Names.Same(now[i], entry.name) then out[#out + 1] = now[i] end end
          end
          ns.Settings().dkpDisenchanter = table.concat(out, ", ")
          SR.Refresh()
        end }
    end
    if #list == 0 then items[#items + 1] = { text = L.SR_PICK, disabled = true } end
    return items
  end
  sr.DE = W.MenuButton(sr, L.SR_DE, function() return DEItems(false) end, 170, 240)
  sr.DE:SetPoint("TOPLEFT", 14, -308)
  sr.DEBackup = W.MenuButton(sr, L.SR_DE_BACKUP, function() return DEItems(true) end, 110, 180)
  sr.DEBackup:SetPoint("LEFT", sr.DE, "RIGHT", 6, 0)
  sr.DETarget = W.Button(sr, L.SR_DE_TARGET, function()
    local name, why = ns.GameDKP.SetDisenchanterFromTarget(false)
    if not name then ns.Print(why) end
    SR.Refresh()
  end, 90, { small = true })
  sr.DETarget:SetPoint("LEFT", sr.DEBackup, "RIGHT", 6, 0)
  sr.DENow = W.Text(sr, "GameFontHighlightSmall")
  sr.DENow:SetPoint("TOPLEFT", 16, -334)
  sr.DENow:SetPoint("RIGHT", -14, 0)
  sr.DENow:SetWordWrap(false)
  -- 3. start: what happens, then the button
  local step3 = W.Text(sr, "GameFontNormal", L.SR_STEP_START4)
  step3:SetPoint("TOPLEFT", 14, -350)
  sr.Summary = W.Text(sr, "GameFontHighlightSmall")
  sr.Summary:SetPoint("TOPLEFT", 14, -368)
  sr.Summary:SetPoint("RIGHT", -14, 0)
  sr.Summary:SetSpacing(3)
  sr.Start = W.Button(sr, L.SR_START, function(self)
    if not sr.pick then return end
    -- (loot system "both": the raid's loot type, set in the raid planner or asked here)
    local group = G.Get(sr.pick)
    UI.PickLoot(self, function(loot)
      if sr.pick and G.StartRaid(sr.pick, loot) then
        ns.Settings().dkpPool = sr.pick -- the DKP tab shows the raid's pool
        sr:Hide()
      end
    end, group and group.loot)
  end, 160)
  sr.Start:SetPoint("BOTTOMRIGHT", -14, 14)
  local cancel = W.Button(sr, L.DKP_CANCEL, function() sr:Hide() end, 100, { small = true })
  cancel:SetPoint("BOTTOMLEFT", 14, 16)
end

function SR.Refresh()
  if not sr or not sr:IsShown() then return end
  local L = ns.L
  local G = ns.GameRaidGroups
  local groups = G.Active()
  if sr.pick and not G.Get(sr.pick) then sr.pick = nil end
  sr.List:SetItems(groups)
  sr.None:SetShown(#groups == 0)
  local group = sr.pick and G.Get(sr.pick)
  sr.Start:SetEnabled(group ~= nil and ns.GameDKP.CanEdit() and not ns.GameDKP.Raid())
  local des = ns.GameDKP.Disenchanters()
  local shown = {}
  for i, name in ipairs(des) do shown[i] = Colored(name) end
  sr.DENow:SetText(#des > 0 and L.SR_DE_NOW:format(table.concat(shown, ", ")) or ("|cffaaaaaa" .. L.SR_DE_UNSET .. "|r"))
  sr.DEBackup:SetEnabled(#des > 0)
  if group then
    local config = ns.GameDKP.Config()
    sr.Summary:SetText(L.SR_SUMMARY:format(group.name, G.RaidName(group) or "?", #group.members, config.boss,
      ns.GameDKP.PoolName(group.id)))
  elseif ns.GameDKP.Raid() then
    sr.Summary:SetText("|cffff9a5a" .. L.SR_RUNNING .. "|r")
  else
    sr.Summary:SetText("|cffaaaaaa" .. L.SR_PICK .. "|r")
  end
end

function SR.Open(groupId)
  if not ns.GameDKP.CanEdit() then ns.Print(ns.L.DKP_ERR_RIGHTS) return end
  if not sr then BuildStartRaid() end
  -- the group asked for, else the last one picked, else the player's own
  local G = ns.GameRaidGroups
  sr.pick = (groupId and G.Get(groupId) and groupId) or (sr.pick and G.Get(sr.pick) and not ns.GameRaidLog.Archived(sr.pick) and sr.pick)
    or ((G.Mine()[1] or {}).id)
  sr:Show()
  SR.Refresh()
end

ns.On("DKP", function() SR.Refresh() end)
ns.On("DKP_RAID", function() SR.Refresh() end)
-- Boss popup -------------------------------------------------------------------------------------------
-- After a boss kill in a DKP raid (Game/DKP.lua GameDKP.PendingBosses): the boss, the DKP to give (the
-- settings' amount, to change), who gets them and into which pool. "Give" books, "Skip" (twice) gives
-- none, the x keeps it for later (the raid bar reminds). Several kills come one after the other.

local BP = {}
UI.DKPBossPopup = BP
local bp

local function BuildBossPopup()
  local L = ns.L
  local G = ns.GameDKP
  bp = Window(360, 196, L.BP_TITLE, "dkpBossPoint")
  if not ns.Settings().dkpBossPoint then
    bp:ClearAllPoints()
    bp:SetPoint("TOP", UIParent, "TOP", 0, -180)
  end
  bp.Boss = W.Text(bp, "GameFontNormalLarge")
  bp.Boss:SetPoint("TOPLEFT", 14, -34)
  bp.Boss:SetPoint("RIGHT", -14, 0)
  bp.Boss:SetWordWrap(false)
  bp.More = W.Text(bp, "GameFontDisableSmall")
  bp.More:SetPoint("TOPLEFT", bp.Boss, "BOTTOMLEFT", 0, -2)
  -- who gets it: a line, the names on hover
  bp.Who = ns.CreateFrame("Frame", nil, bp)
  bp.Who:SetPoint("TOPLEFT", 14, -74)
  bp.Who:SetPoint("RIGHT", -14, 0)
  bp.Who:SetHeight(18)
  bp.Who.Text = W.Text(bp.Who, "GameFontHighlightSmall")
  bp.Who.Text:SetAllPoints()
  bp.Who:EnableMouse(true)
  bp.Who:SetScript("OnEnter", function(self)
    local names = G.AwardTargets()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L.BP_WHO_TIP:format(#names))
    for i, name in ipairs(names) do
      if i > 40 then break end
      GameTooltip:AddLine(Colored(name))
    end
    GameTooltip:Show()
  end)
  bp.Who:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- the amount
  local label = W.Text(bp, "GameFontNormal", L.BP_AMOUNT)
  label:SetPoint("TOPLEFT", 14, -106)
  bp.Amount = W.EditBox(bp, 60, true)
  bp.Amount:SetPoint("LEFT", label, "RIGHT", 14, 0)
  bp.Amount:SetScript("OnTextChanged", function() BP.Refresh() end)
  bp.Amount:SetScript("OnEnterPressed", function(self) self:ClearFocus(); if bp.Give:IsEnabled() then bp.Give:Click() end end)
  bp.Minus = W.Button(bp, "-5", function() bp.Amount:SetText(tostring(math.max(0, (tonumber(bp.Amount:GetText()) or 0) - 5))) end, 34, { small = true, pad = 8 })
  bp.Minus:SetPoint("LEFT", bp.Amount, "RIGHT", 6, 0)
  bp.Plus = W.Button(bp, "+5", function() bp.Amount:SetText(tostring((tonumber(bp.Amount:GetText()) or 0) + 5)) end, 34, { small = true, pad = 8 })
  bp.Plus:SetPoint("LEFT", bp.Minus, "RIGHT", 4, 0)
  -- give / skip
  bp.Give = W.Button(bp, L.BP_GIVE, function()
    if bp.lockUntil and GetTime() < bp.lockUntil then return end
    G.BookBoss(1, tonumber(bp.Amount:GetText()) or 0)
  end, 190)
  bp.Give:SetHeight(26)
  bp.Give:SetPoint("BOTTOMLEFT", 14, 14)
  bp.Skip = W.Button(bp, L.BP_SKIP, function(self)
    if bp.lockUntil and GetTime() < bp.lockUntil then return end
    if Armed(self) then Disarm(self); G.SkipBoss(1) else Arm(self) end
    BP.Refresh()
  end, 110, { small = true })
  bp.Skip:SetPoint("BOTTOMRIGHT", -14, 16)
  local acc = 0
  bp:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then return end
    acc = 0
    if (bp.lockUntil and GetTime() >= bp.lockUntil) or (bp.Skip.armedUntil and not Armed(bp.Skip)) then
      bp.lockUntil = nil
      if not Armed(bp.Skip) then Disarm(bp.Skip) end
      BP.Refresh()
    end
  end)
end

function BP.Refresh()
  if not bp or not bp:IsShown() then return end
  local L = ns.L
  local G = ns.GameDKP
  local pending = G.PendingBosses()
  local boss = pending[1]
  if not boss then bp:Hide() return end
  -- a new boss: its amount from the settings, a moment without clicks
  if bp.bossAt ~= boss.at then
    bp.bossAt = boss.at
    bp.Amount:SetText(tostring(G.Config().boss))
    bp.lockUntil = GetTime() + 0.8
    Disarm(bp.Skip)
  end
  bp.Boss:SetText(L.BP_KILLED:format(boss.name))
  bp.More:SetText(#pending > 1 and L.BP_MORE:format(#pending - 1) or "")
  local names = G.AwardTargets()
  bp.Who.Text:SetText(L.BP_WHO:format(#names, G.PoolName(G.Pool())))
  local amount = tonumber(bp.Amount:GetText()) or 0
  local locked = bp.lockUntil ~= nil and GetTime() < bp.lockUntil
  bp.Give:SetEnabled(not locked and amount > 0 and #names > 0)
  bp.Give:SetText(L.BP_GIVE_N:format(amount))
  bp.Skip:SetEnabled(not locked)
  bp.Skip:SetText(Armed(bp.Skip) and ("|cffff5a4a" .. L.BP_SKIP_SURE .. "|r") or L.BP_SKIP)
end

function BP.Show()
  if not ns.GameDKP.CanEdit() or #ns.GameDKP.PendingBosses() == 0 then return end
  if not bp then BuildBossPopup() end
  bp:Show()
  BP.Refresh()
end

-- a boss died: the popup; a booked or skipped one: the next, or away
ns.On("DKP_BOSS", function()
  if #ns.GameDKP.PendingBosses() > 0 then BP.Show() elseif bp then bp:Hide() end
end)

-- Full wipe popup -----------------------------------------------------------------------------------
-- Another officer asks to wipe all DKP (Game/DKP.lua GameDKP.RequestWipe): "X wants to start a fullwipe",
-- what goes, and agree (two clicks) or refuse. The x answers nothing; the request ends by itself.
-- Several requests come one after the other.

local WP = {}
UI.DKPWipePopup = WP
local wp

local function BuildWipePopup()
  local L = ns.L
  wp = Window(400, 178, L.WIPE_TITLE, "dkpWipePoint")
  -- above the other windows: it asks something
  wp:SetFrameStrata("DIALOG")
  if not ns.Settings().dkpWipePoint then
    wp:ClearAllPoints()
    wp:SetPoint("TOP", UIParent, "TOP", 0, -160)
  end
  wp.Who = W.Text(wp, "GameFontNormalLarge")
  wp.Who:SetPoint("TOPLEFT", 14, -36)
  wp.Who:SetPoint("RIGHT", -14, 0)
  wp.Who:SetWordWrap(true)
  wp.Info = W.Text(wp, "GameFontHighlightSmall", L.WIPE_INFO)
  wp.Info:SetPoint("TOPLEFT", wp.Who, "BOTTOMLEFT", 0, -8)
  wp.Info:SetPoint("RIGHT", -14, 0)
  wp.Info:SetWordWrap(true)
  wp.Info:SetSpacing(2)
  wp.More = W.Text(wp, "GameFontDisableSmall")
  wp.More:SetPoint("BOTTOMLEFT", 16, 44)
  wp.Yes = W.Button(wp, L.WIPE_YES, function(self)
    if wp.lockUntil and GetTime() < wp.lockUntil then return end
    if Armed(self) then
      Disarm(self)
      ns.GameDKP.AnswerWipe(wp.id, true)
    else
      Arm(self)
    end
    WP.Refresh()
  end, 190)
  wp.Yes:SetHeight(26)
  wp.Yes:SetPoint("BOTTOMLEFT", 14, 12)
  wp.No = W.Button(wp, L.WIPE_NO, function()
    ns.GameDKP.AnswerWipe(wp.id, false)
  end, 150)
  wp.No:SetHeight(26)
  wp.No:SetPoint("BOTTOMRIGHT", -14, 12)
  local acc = 0
  wp:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then return end
    acc = 0
    if (wp.lockUntil and GetTime() >= wp.lockUntil) or (wp.Yes.armedUntil and not Armed(wp.Yes)) then
      wp.lockUntil = nil
      if not Armed(wp.Yes) then Disarm(wp.Yes) end
      WP.Refresh()
    end
  end)
end

function WP.Refresh()
  if not wp or not wp:IsShown() then return end
  local L = ns.L
  local asks = ns.GameDKP.wipeAsks
  local ask = asks[1]
  if not ask then wp:Hide() return end
  -- a new request: a moment without clicks
  if wp.id ~= ask.id then
    wp.id = ask.id
    wp.lockUntil = GetTime() + 1.5
    Disarm(wp.Yes)
  end
  local lc = ask.s == "lc"
  wp.Title:SetText(lc and L.LC_WIPE_TITLE or L.WIPE_TITLE)
  wp.Who:SetText((lc and L.LC_WIPE_ASKS or L.WIPE_ASKS):format(Colored(ask.by)))
  wp.Info:SetText(lc and L.LC_WIPE_INFO or L.WIPE_INFO)
  wp.More:SetText(#asks > 1 and L.WIPE_MORE:format(#asks - 1) or "")
  local locked = wp.lockUntil ~= nil and GetTime() < wp.lockUntil
  wp.Yes:SetEnabled(not locked)
  wp.No:SetEnabled(not locked)
  wp.Yes:SetText(Armed(wp.Yes) and ("|cffff5a4a" .. L.WIPE_YES_SURE .. "|r") or L.WIPE_YES)
end

function WP.Show()
  if #ns.GameDKP.wipeAsks == 0 then return end
  if not wp then BuildWipePopup() end
  local was = wp:IsShown()
  wp:Show()
  WP.Refresh()
  if not was then
    local sound = rawget(_G, "SOUNDKIT") and SOUNDKIT.RAID_WARNING or 8959
    pcall(PlaySound, sound, "Master")
  end
end

ns.On("DKP_WIPE_ASK", function() WP.Show() end)
ns.On("DKP_WIPE", function()
  if #ns.GameDKP.wipeAsks > 0 then WP.Show() elseif wp then wp:Hide() end
end)