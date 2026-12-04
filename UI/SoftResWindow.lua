-- The soft reserve window (Game/SoftRes.lua): the reserves of the raid, the player's own (an item link
-- shift-clicked into the box, from the bags, the chat or a loot addon) and for officers the host's
-- buttons: open, lock / unlock, end. /ugm sr and /softres; it opens by itself when reserves start.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local SR = {}
UI.SoftRes = SR

local WIDTH, HEIGHT = 460, 690
local PAD = 12

local popup, tabView -- the window of its own, the tab
local frame         -- the one being filled now (SR.Refresh)

local function Gray(text) return "|cff9a917f" .. text .. "|r" end
local function Colored(name)
  local m = ns.GameDKP.Member(name)
  return m and W.ClassName(m.name, m.classFile) or (tostring(name):match("^[^-]+"))
end

local function Say(ok, why)
  if ok or not why then return end
  local text = ns.L["RES_ERR_" .. tostring(why):upper()]
  ns.Print(text or tostring(why))
end

local function ItemTooltip(owner, link)
  if not link or not link:find("|H") then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink(link)
  GameTooltip:Show()
end

-- The window's parts, in the popup or in the tab of the main window
local function BuildContent(f)
  local L = ns.L
  local GS = ns.GameSR

  f.Title = W.Text(f, "GameFontNormalLarge", L.RES_TITLE)
  f.Title:SetPoint("TOPLEFT", PAD, -PAD)
  f.State = W.Text(f, "GameFontHighlightSmall")
  f.State:SetPoint("TOPLEFT", f.Title, "BOTTOMLEFT", 0, -6)
  f.State:SetPoint("RIGHT", -PAD, 0)
  f.State:SetJustifyH("LEFT")
  f.State:SetWordWrap(true)

  -- the own reserves ----------------------------------------------------------------------------------
  f.MineTitle = W.Text(f, "GameFontNormal", L.RES_MINE)
  f.MineTitle:SetPoint("TOPLEFT", PAD, -84)
  f.MineCount = W.Text(f, "GameFontDisableSmall")
  f.MineCount:SetPoint("LEFT", f.MineTitle, "RIGHT", 8, 0)
  f.Mine = {}
  for i = 1, 5 do
    local row = ns.CreateFrame("Frame", nil, f)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", PAD, -104 - (i - 1) * 22)
    row:SetPoint("RIGHT", -PAD, 0)
    row:EnableMouse(true)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 4, 0)
    row.Link:SetPoint("RIGHT", -30, 0)
    row.Link:SetJustifyH("LEFT")
    row.Link:SetWordWrap(false)
    row.Remove = W.Button(row, "|cffff5a4aX|r", function(self)
      Say(GS.Remove(self:GetParent().index))
    end, 24, { small = true, pad = 8 })
    row.Remove:SetHeight(18)
    row.Remove:SetPoint("RIGHT", 0, 0)
    W.Tooltip(row.Remove, L.RES_REMOVE)
    row:SetScript("OnEnter", function(self) ItemTooltip(self, self.link) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.Mine[i] = row
  end

  -- adding: an item link into the box (shift-click), then Enter or the button
  f.Input = W.EditBox(f, 300)
  f.Input:SetPoint("TOPLEFT", PAD + 6, -220)
  f.Input.Hint = W.Text(f.Input, "GameFontDisableSmall", L.RES_INPUT_HINT)
  f.Input.Hint:SetPoint("LEFT", 2, 0)
  f.Input.Hint:SetPoint("RIGHT", -2, 0)
  f.Input.Hint:SetWordWrap(false)
  f.Input:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  local function Add()
    local text = f.Input:GetText() or ""
    local link = text:match("|H(item:[%d:%-]+)|h") or text
    local ok, why = GS.Add(link)
    if ok then
      f.Input:SetText("")
      f.Input:ClearFocus()
    end
    Say(ok, why)
  end
  f.Input:SetScript("OnEnterPressed", Add)
  f.Add = W.Button(f, L.RES_ADD, Add, 100, { small = true })
  f.Add:SetPoint("LEFT", f.Input, "RIGHT", 8, 0)
  -- a shift-click on an item puts its link into the box while the box has the focus
  if rawget(_G, "ChatEdit_InsertLink") then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
      if f:IsVisible() and type(link) == "string" and link:find("item:", 1, true) then
        if f.Input:HasFocus() then f.Input:SetText(link) end
        if f.HardItem and f.HardItem:HasFocus() then f.HardItem:SetText(link) end
      end
    end)
  end

  -- all reserves of the raid ---------------------------------------------------------------------------
  f.AllTitle = W.Text(f, "GameFontNormal", L.RES_ALL)
  f.AllTitle:SetPoint("TOPLEFT", PAD, -376)
  f.AllCount = W.Text(f, "GameFontDisableSmall")
  f.AllCount:SetPoint("LEFT", f.AllTitle, "RIGHT", 8, 0)
  f.All = W.ScrollList(f, 20, function(row)
    row:EnableMouse(true)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 4, 0)
    row.Link:SetWidth(190)
    row.Link:SetJustifyH("LEFT")
    row.Link:SetWordWrap(false)
    row.Names = W.Text(row, "GameFontHighlightSmall")
    row.Names:SetPoint("LEFT", 200, 0)
    row.Names:SetPoint("RIGHT", -4, 0)
    row.Names:SetJustifyH("LEFT")
    row.Names:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
      if not self.entry then return end
      ItemTooltip(self, self.entry.link)
      if GameTooltip:IsShown() then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.RES_RESERVED_BY:format(table.concat(self.names, ", ")), 0.3, 0.9, 0.3, true)
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, entry)
    row.entry = entry
    local names = {}
    for i, name in ipairs(entry.names) do names[i] = Colored(name) end
    row.names = names
    row.Link:SetText(entry.link)
    row.Names:SetText(#names .. "x  " .. table.concat(names, ", "))
  end)
  f.All:Place(PAD - 4, -396, -PAD, 112)
  f.Empty = W.Text(f, "GameFontDisableSmall", L.RES_NONE_YET)
  f.Empty:SetPoint("TOPLEFT", PAD, -402)

  -- the hard reserves: the item, who it goes to (the host: X takes it away)
  f.HardTitle = W.Text(f, "GameFontNormal", L.RES_HARD)
  f.HardTitle:SetPoint("TOPLEFT", PAD, -256)
  f.Hard = {}
  for i = 1, 4 do
    local row = ns.CreateFrame("Frame", nil, f)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", PAD, -276 - (i - 1) * 22)
    row:SetPoint("RIGHT", -PAD, 0)
    row:EnableMouse(true)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 4, 0)
    row.Link:SetWidth(240)
    row.Link:SetJustifyH("LEFT")
    row.Link:SetWordWrap(false)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 250, 0)
    row.Name:SetPoint("RIGHT", -30, 0)
    row.Name:SetJustifyH("LEFT")
    row.Remove = W.Button(row, "|cffff5a4aX|r", function(self)
      Say(ns.GameSR.SetHard(self:GetParent().id, nil))
    end, 24, { small = true, pad = 8 })
    row.Remove:SetHeight(18)
    row.Remove:SetPoint("RIGHT", 0, 0)
    row:SetScript("OnEnter", function(self) ItemTooltip(self, self.link) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.Hard[i] = row
  end
  f.HardNone = W.Text(f, "GameFontDisableSmall", L.RES_HARD_NONE)
  f.HardNone:SetPoint("TOPLEFT", PAD + 4, -280)

  -- the host adds one: an item (shift-click) and a name (or the target)
  f.HardItem = W.EditBox(f, 190)
  f.HardItem:SetPoint("BOTTOMLEFT", PAD + 6, 82)
  f.HardItem.Hint = W.Text(f.HardItem, "GameFontDisableSmall", L.RES_INPUT_HINT)
  f.HardItem.Hint:SetPoint("LEFT", 2, 0)
  f.HardItem.Hint:SetPoint("RIGHT", -2, 0)
  f.HardItem.Hint:SetWordWrap(false)
  f.HardItem:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  f.HardName = W.EditBox(f, 110)
  f.HardName:SetPoint("LEFT", f.HardItem, "RIGHT", 8, 0)
  f.HardName.Hint = W.Text(f.HardName, "GameFontDisableSmall", L.RES_HARD_NAME)
  f.HardName.Hint:SetPoint("LEFT", 2, 0)
  f.HardName:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  f.HardAdd = W.Button(f, L.RES_HARD_ADD, function()
    local name = f.HardName:GetText() or ""
    if name == "" and UnitExists("target") and UnitIsPlayer("target") then name = UnitName("target") end
    local ok, why = ns.GameSR.SetHard(f.HardItem:GetText() or "", name ~= "" and name or "")
    if ok then
      f.HardItem:SetText("")
      f.HardName:SetText("")
      f.HardItem:ClearFocus()
      f.HardName:ClearFocus()
    end
    Say(ok, why)
  end, 60, { small = true })
  f.HardAdd:SetPoint("LEFT", f.HardName, "RIGHT", 6, 0)
  W.Tooltip(f.HardAdd, L.RES_HARD_ADD, L.RES_HARD_TIP)

  -- the host (officers) --------------------------------------------------------------------------------
  f.HostLine = f:CreateTexture(nil, "ARTWORK")
  f.HostLine:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.3)
  f.HostLine:SetHeight(1)
  f.HostLine:SetPoint("BOTTOMLEFT", PAD, 108)
  f.HostLine:SetPoint("BOTTOMRIGHT", -PAD, 108)
  f.HostTitle = W.Text(f, "GameFontNormalSmall")
  f.HostTitle:SetJustifyH("LEFT")
  f.HostTitle:SetWordWrap(false)
  f.Label = W.EditBox(f, 190)
  f.Label:SetPoint("BOTTOMLEFT", PAD + 6, 46)
  f.Label:SetMaxLetters(60)
  f.Label.Hint = W.Text(f.Label, "GameFontDisableSmall", L.RES_LABEL_HINT)
  f.Label.Hint:SetPoint("LEFT", 2, 0)
  f.Label:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  f.Start = W.Button(f, L.RES_START, function()
    local function Go()
      Say(GS.Start(f.Label:GetText() or ""))
      f.Label:ClearFocus()
    end
    if GS.State() then
      UI.Confirm(L.RES_RESTART_CONFIRM, { run = Go }, L.RES_START, true)
    else
      Go()
    end
  end, 120, { small = true })
  f.Start:SetPoint("LEFT", f.Label, "RIGHT", 8, 0)
  W.Tooltip(f.Start, L.RES_START, L.RES_START_TIP)
  f.Lock = W.Button(f, L.RES_LOCK, function()
    local s = GS.State()
    if s then Say(GS.SetOpen(not s.open)) end
  end, 120, { small = true })
  f.Lock:SetPoint("BOTTOMLEFT", PAD, 14)
  W.Tooltip(f.Lock, L.RES_LOCK, L.RES_LOCK_TIP)
  f.Post = W.Button(f, L.RES_POST, function() SR.Post() end, 120, { small = true })
  f.Post:SetPoint("LEFT", f.Lock, "RIGHT", 6, 0)
  W.Tooltip(f.Post, L.RES_POST, L.RES_POST_TIP)
  f.End = W.Button(f, "|cffff5a4a" .. L.RES_END .. "|r", function()
    UI.Confirm(L.RES_END_CONFIRM, { run = function() GS.End() end }, L.RES_END, true)
  end, 120, { small = true })
  f.End:SetPoint("LEFT", f.Post, "RIGHT", 6, 0)
  f.Off = W.Text(f, "GameFontDisableSmall")
  f.Off:SetPoint("BOTTOMLEFT", PAD, 20)
  f.Off:SetPoint("RIGHT", -PAD, 0)
  f.Off:SetJustifyH("LEFT")
  f.Off:SetWordWrap(true)

end

-- the window of its own
local function Build()
  local f = W.Box(UIParent, 0.06, 0.92)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetSize(WIDTH, HEIGHT)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().srPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().srPoint
  if type(saved) == "table" and saved[1] then
    f:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    f:SetPoint("CENTER", 220, 40)
  end
  local close = ns.CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  _G.UnbrokenGMSoftRes = f
  tinsert(UISpecialFrames, "UnbrokenGMSoftRes")
  popup = f
  BuildContent(f)
  f:SetScript("OnShow", function(self)
    self:Raise()
    SR.Refresh()
  end)
  f:Hide()
end

-- the tab of the main window (with the guild on soft reserves, in the DKP tab's place)
local function BuildTab(panel)
  local v = ns.CreateFrame("Frame", nil, panel)
  v:SetPoint("TOPLEFT", 0, -2)
  v:SetPoint("BOTTOMRIGHT", 0, 0)
  tabView = v
  BuildContent(v)
  v:SetScript("OnShow", function() SR.Refresh() end)
  return { Refresh = function() SR.Refresh() end }
end

-- The reserves into the raid chat, one line per item (the host)
function SR.Post()
  local GS = ns.GameSR
  local list = GS.ByItem()
  if #list == 0 then return end
  for _, entry in ipairs(list) do
    local names = {}
    for i, name in ipairs(entry.names) do names[i] = name:match("^[^-]+") end
    ns.GameDKP.Announce(entry.link .. ": " .. table.concat(names, ", "))
  end
end

local function Fill()
  local L = ns.L
  local GS = ns.GameSR
  local s = GS.State()
  local officer = ns.GameDKP.CanEdit()
  local enabled = GS.Enabled()
  local isHost = GS.IsHost()
  local function Top(widget, x, y)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", x, y)
  end
  local function Bottom(widget, x, y)
    widget:ClearAllPoints()
    widget:SetPoint("BOTTOMLEFT", x, y)
  end

  -- 1. the state: which raid, open or locked, who leads
  if s then
    local host = Colored(s.host)
    local label = s.label ~= "" and ("|cffffd100" .. s.label .. "|r  ·  ") or ""
    frame.State:SetText(label .. (s.open and ("|cff4ce64c" .. L.RES_OPEN .. "|r") or ("|cffff9933" .. L.RES_LOCKED .. "|r"))
      .. "  ·  " .. L.RES_HOST:format(host) .. "\n" .. Gray(s.open and L.RES_HOW:format(s.max) or L.RES_HOW_LOCKED))
  else
    frame.State:SetText(Gray(enabled and L.RES_NO_SESSION or L.RES_DISABLED))
  end
  local y = -84

  -- 2. my reserves: only while reserves are up; as many slots as allowed, the box right below
  local mine = GS.Mine()
  local max = s and s.max or GS.Max()
  local showMine = s ~= nil
  frame.MineTitle:SetShown(showMine)
  frame.MineCount:SetShown(showMine)
  frame.Input:SetShown(showMine)
  frame.Add:SetShown(showMine)
  local slots = 0
  if showMine then
    Top(frame.MineTitle, PAD, y)
    frame.MineCount:SetText(Gray(#mine .. " / " .. max))
    y = y - 20
  end
  for i, row in ipairs(frame.Mine) do
    local id = mine[i]
    row.index = i
    if showMine and (id or i <= max) then
      slots = slots + 1
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", PAD, y - (i - 1) * 22)
      row:SetPoint("RIGHT", -PAD, 0)
      row.link = id and GS.Link(id) or nil
      row.Link:SetText(id and row.link or Gray(L.RES_EMPTY_SLOT))
      row.Remove:SetShown(id ~= nil)
      row.Remove:SetEnabled(s.open)
      row:Show()
    else
      row:Hide()
    end
  end
  if showMine then
    y = y - slots * 22 - 4
    Top(frame.Input, PAD + 6, y)
    local canAdd = s.open and #mine < max
    frame.Input:SetEnabled(canAdd)
    frame.Add:SetEnabled(canAdd)
    frame.Input.Hint:SetText(not s.open and L.RES_LOCKED_HINT or (#mine >= max and L.RES_FULL_HINT) or L.RES_INPUT_HINT)
    y = y - 36
  end

  -- 3. the hard reserves: shown when there are any (or for the host, who sets them below)
  local hardList = GS.HardList()
  local showHard = s ~= nil and (#hardList > 0 or isHost)
  frame.HardTitle:SetShown(showHard)
  frame.HardNone:SetShown(showHard and #hardList == 0)
  if showHard then
    Top(frame.HardTitle, PAD, y)
    y = y - 20
    if #hardList == 0 then Top(frame.HardNone, PAD + 4, y - 2) end
  end
  local hardRows = 0
  for i, row in ipairs(frame.Hard) do
    local entry = showHard and hardList[i] or nil
    row:SetShown(entry ~= nil)
    if entry then
      hardRows = hardRows + 1
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", PAD, y - (i - 1) * 22)
      row:SetPoint("RIGHT", -PAD, 0)
      row.id, row.link = entry.id, entry.link
      row.Link:SetText(entry.link)
      row.Name:SetText("|cffff9933" .. L.RES_HARD_FOR:format(Colored(entry.name)) .. "|r")
      row.Remove:SetShown(isHost)
    end
  end
  if showHard then y = y - math.max(hardRows, 1) * 22 - 10 end

  -- 5. the bottom: the host's next step (officers), else how it works without the addon
  local footer
  local hostSteps = officer and enabled
  for _, control in ipairs({ frame.HostLine, frame.HostTitle, frame.Label, frame.Start, frame.HardItem, frame.HardName,
    frame.HardAdd, frame.Lock, frame.Post, frame.End, frame.Off }) do control:Hide() end
  local function Step(at, title)
    frame.HostLine:ClearAllPoints()
    frame.HostLine:SetPoint("BOTTOMLEFT", PAD, at)
    frame.HostLine:SetPoint("BOTTOMRIGHT", -PAD, at)
    frame.HostLine:Show()
    frame.HostTitle:ClearAllPoints()
    frame.HostTitle:SetPoint("BOTTOMLEFT", PAD, at - 16)
    frame.HostTitle:SetPoint("RIGHT", -PAD, 0)
    frame.HostTitle:SetText(title)
    frame.HostTitle:Show()
  end
  if hostSteps and not s then
    -- step 1: name the raid, open
    Step(58, L.RES_STEP_OPEN)
    Bottom(frame.Label, PAD + 6, 14)
    frame.Label:Show()
    frame.Start:Show()
    footer = 64
  elseif hostSteps and isHost then
    -- step 2: hard reserves while it is open; step 3: lock before the pull, post; end after the raid
    Step(104, s.open and L.RES_STEP_RUN or L.RES_STEP_LOCKED)
    Bottom(frame.HardItem, PAD + 6, 50)
    Bottom(frame.Lock, PAD, 14)
    frame.End:ClearAllPoints()
    frame.End:SetPoint("LEFT", frame.Post, "RIGHT", 6, 0)
    for _, control in ipairs({ frame.HardItem, frame.HardName, frame.HardAdd, frame.Lock, frame.Post, frame.End }) do
      control:Show()
    end
    frame.Lock:SetText(s.open and L.RES_LOCK or L.RES_UNLOCK)
    frame.Post:SetEnabled(#GS.ByItem() > 0)
    footer = 110
  elseif hostSteps then
    -- another officer leads: only ending it (say the host went offline)
    Step(58, L.RES_STEP_OTHER:format(Colored(s.host)))
    frame.End:ClearAllPoints()
    frame.End:SetPoint("BOTTOMLEFT", PAD, 14)
    frame.End:Show()
    footer = 64
  else
    frame.Off:SetText(enabled and L.RES_WHISPER_INFO or L.RES_DISABLED)
    frame.Off:Show()
    footer = 52
  end

  -- 4. all reserves: the room left between
  local all = GS.ByItem()
  local count = 0
  for _, entry in ipairs(all) do count = count + #entry.names end
  frame.AllTitle:SetShown(s ~= nil)
  frame.AllCount:SetShown(s ~= nil)
  frame.All:SetShown(s ~= nil)
  frame.Empty:SetShown(s ~= nil and #all == 0)
  if s then
    Top(frame.AllTitle, PAD, y)
    frame.AllCount:SetText(Gray(L.RES_ALL_COUNT:format(count, #all)))
    frame.All:Place(PAD - 4, y - 20, -PAD, footer)
    frame.All:SetItems(all)
    Top(frame.Empty, PAD, y - 26)
  end
end

function SR.Refresh()
  for _, v in ipairs({ popup or false, tabView or false }) do
    if v and v:IsVisible() then
      frame = v
      Fill()
    end
  end
end

function SR.Show()
  if not popup then Build() end
  popup:Show()
end

function SR.Toggle()
  if popup and popup:IsShown() then popup:Hide() else SR.Show() end
end

UI.RegisterTab("reserves", 10.51, "TAB_RESERVES", BuildTab, nil, function() return ns.GameSR.Enabled() end)

ns.On("SOFTRES", function() SR.Refresh() end)
ns.On("DKP", function() SR.Refresh() end)

SLASH_UNBROKENGMSOFTRES1 = "/softres"
SlashCmdList.UNBROKENGMSOFTRES = function() SR.Toggle() end
