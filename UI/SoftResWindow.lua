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

-- The item a box means: a link in it, else an item number or a name the game knows (Game/MarketItems.lua)
local function ItemOf(text)
  text = text or ""
  return text:match("|H(item:[%d:%-]+)|h") or ns.MarketItems.Resolve(text) or text
end

-- The suggestion list under an item box (the marketplace's, UI/Market.lua): typing two letters lists
-- items from green on, the best first; a pick puts its link into the box. Enter takes the marked entry,
-- else runs enter (the box holds an item already).
local function Suggest(f, box, enter)
  local drop = UI.Market.Suggestions(f, box, function(text) return ns.MarketItems.SuggestLoot(text, 8) end,
    function(e)
      box:SetText(ns.GameSR.Link(e.id))
      box:SetFocus()
    end)
  box:HookScript("OnTextChanged", function(self, userInput)
    if userInput then drop:Update(self:GetText() or "", true) else drop:Hide() end
  end)
  box:SetScript("OnEnterPressed", function()
    if not drop:Take() then enter() end
  end)
  return drop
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
  -- reserves before the raid (Game/SoftResPre.lua): which list of a line-up is shown (no live reserves)
  f.ListPick = W.MenuButton(f, "", function()
    local PRE = ns.GameSRPre
    local items = { { text = L.RES_PRE_LISTS, isTitle = true } }
    for _, list in ipairs(PRE.Lists()) do
      local mark = list.open and ("|cff4ce64c" .. L.RES_OPEN .. "|r") or ("|cffff9933" .. L.RES_LOCKED .. "|r")
      items[#items + 1] = { text = list.name .. "  " .. mark, checked = GS.view == list.id,
        onClick = function() GS.view = list.id; SR.Refresh() end }
    end
    if ns.GameDKP.CanEdit() then
      items[#items + 1] = { text = L.RES_PRE_FREE, checked = GS.view == false,
        onClick = function() GS.view = false; SR.Refresh() end }
    end
    return items
  end, 170, 260)
  f.ListPick:SetPoint("TOPRIGHT", -PAD - 26, -PAD + 2)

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
  f.Input = W.EditBox(f, 270)
  f.Input:SetPoint("TOPLEFT", PAD + 6, -220)
  f.Input.Hint = W.Text(f.Input, "GameFontDisableSmall", L.RES_INPUT_HINT)
  f.Input.Hint:SetPoint("LEFT", 2, 0)
  f.Input.Hint:SetPoint("RIGHT", -2, 0)
  f.Input.Hint:SetWordWrap(false)
  f.Input:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  local function Add(hard)
    local link = ItemOf(f.Input:GetText())
    local ok, why
    if hard then ok, why = GS.AddHard(link) else ok, why = GS.Add(link) end
    if ok then
      f.Input:SetText("")
      f.Input:ClearFocus()
    end
    Say(ok, why)
  end
  f.Add = W.Button(f, L.RES_ADD, function() Add(false) end, 80, { small = true })
  f.Add:SetPoint("LEFT", f.Input, "RIGHT", 8, 0)
  W.Tooltip(f.Add, L.RES_ADD, L.RES_ADD_TIP)
  f.AddHard = W.Button(f, L.RES_ADD_HARD, function() Add(true) end, 70, { small = true })
  f.AddHard:SetPoint("LEFT", f.Add, "RIGHT", 4, 0)
  W.Tooltip(f.AddHard, L.RES_ADD_HARD, L.RES_ADD_HARD_TIP)
  -- typing suggests items (the item names the game knows, Game/MarketItems.lua); Enter takes the marked one
  Suggest(f, f.Input, function() Add(false) end)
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
  for i = 1, 8 do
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
      -- the host takes any back (before the raid: the officers those they gave), a player his own
      local id = self:GetParent().id
      if self:GetParent().byHost then Say(ns.GameSR.SetHard(id, nil)) else Say(ns.GameSR.RemoveHard(id)) end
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
    local ok, why = ns.GameSR.SetHard(ItemOf(f.HardItem:GetText()), name ~= "" and name or "")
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
  Suggest(f, f.HardItem, function() f.HardName:SetFocus() end)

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
      Say(GS.Start(f.Label:GetText() or "", f.openSoft, f.openHard))
      f.Label:ClearFocus()
      f.openSoft, f.openHard = nil, nil
    end
    if GS.State() then
      UI.Confirm(L.RES_RESTART_CONFIRM, { run = Go }, L.RES_START, true)
    else
      Go()
    end
  end, 120, { small = true })
  f.Start:SetPoint("LEFT", f.Label, "RIGHT", 8, 0)
  W.Tooltip(f.Start, L.RES_START, L.RES_START_TIP)
  -- soft and hard reserves per player for this raid: the guild's settings (Management tab) until changed here
  f.OpenSoft = W.MenuButton(f, "", function()
    local items = { { text = L.RES_MAX_TITLE, isTitle = true } }
    for n = 1, 5 do
      items[#items + 1] = { text = tostring(n), checked = (f.openSoft or GS.Max()) == n,
        onClick = function() f.openSoft = n; SR.Refresh() end }
    end
    return items
  end, 120, 200)
  f.OpenHard = W.MenuButton(f, "", function()
    local items = { { text = L.RES_HMAX_TITLE, isTitle = true } }
    for n = 0, GS.MAX_HARD do
      items[#items + 1] = { text = n == 0 and L.RES_HMAX_HOST or tostring(n), checked = (f.openHard or GS.HardMax()) == n,
        onClick = function() f.openHard = n; SR.Refresh() end }
    end
    return items
  end, 120, 200)
  f.OpenHard:SetPoint("LEFT", f.OpenSoft, "RIGHT", 6, 0)
  -- reserves before the raid for a line-up of the roster planner (Game/SoftResPre.lua)
  f.ForPlan = W.MenuButton(f, L.RES_PRE_OPEN, function()
    local items = { { text = L.RES_PRE_OPEN_TITLE, isTitle = true } }
    for _, plan in ipairs(UI.RaidArchive.Visible(ns.RosterPlan.List())) do
      items[#items + 1] = { text = plan.name, onClick = function()
        local list, why = ns.GameSRPre.Create(plan.id, f.openSoft, f.openHard)
        if list then
          GS.view = list.id
          f.openSoft, f.openHard = nil, nil
          SR.Refresh()
        end
        Say(list, why)
      end }
    end
    if #items == 1 then items[2] = { text = L.RES_PRE_NO_PLANS, disabled = true } end
    return items
  end, 160, 260)
  f.ForPlan:SetPoint("LEFT", f.OpenHard, "RIGHT", 6, 0)
  W.Tooltip(f.ForPlan, L.RES_PRE_OPEN, L.RES_PRE_OPEN_TIP)
  -- an officer's buttons for a list before the raid
  local function List() return ns.GameSR.view and ns.GameSRPre.Get(ns.GameSR.view) end
  f.PreLock = W.Button(f, L.RES_LOCK, function()
    local list = List()
    if list then Say(ns.GameSRPre.SetOpen(list.id, not list.open)) end
  end, 100, { small = true })
  f.PreSync = W.Button(f, L.RES_PRE_SYNC, function()
    local list = List()
    if list then Say(ns.GameSRPre.SyncNames(list.id)) end
  end, 100, { small = true })
  f.PreSync:SetPoint("LEFT", f.PreLock, "RIGHT", 6, 0)
  W.Tooltip(f.PreSync, L.RES_PRE_SYNC, L.RES_PRE_SYNC_TIP)
  f.PreLive = W.Button(f, L.RES_PRE_LIVE, function()
    local list = List()
    if list then Say(ns.GameSRPre.ToLive(list.id)) end
  end, 100, { small = true })
  f.PreLive:SetPoint("LEFT", f.PreSync, "RIGHT", 6, 0)
  W.Tooltip(f.PreLive, L.RES_PRE_LIVE, L.RES_PRE_LIVE_TIP)
  f.PreDelete = W.Button(f, "|cffff5a4a" .. L.ROS_DELETE .. "|r", function()
    local list = List()
    if not list then return end
    UI.Confirm(L.RES_PRE_DELETE_CONFIRM:format(list.name), { run = function()
      Say(ns.GameSRPre.Delete(list.id))
      ns.GameSR.view = nil
    end }, L.ROS_DELETE, true)
  end, 100, { small = true })
  f.PreDelete:SetPoint("LEFT", f.PreLive, "RIGHT", 6, 0)
  f.Lock =W.Button(f, L.RES_LOCK, function()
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
  local PRE = ns.GameSRPre
  local officer = ns.GameDKP.CanEdit()
  local enabled = GS.Enabled()
  local me = ns.PlayerName()
  -- no live reserves: a list before the raid (the newest open one the player is planned in), if any
  local live = GS.State()
  local lists = PRE.Lists()
  if not live and GS.view ~= false and not (GS.view and PRE.Get(GS.view)) then GS.view = PRE.Default(me) end
  if GS.view == false and not officer then GS.view = PRE.Default(me) end
  local s = GS.Shown()
  local pre = s ~= nil and s.pre == true
  local isHost = GS.IsHost() or (pre and officer)
  local function Top(widget, x, y)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", x, y)
  end
  local function Bottom(widget, x, y)
    widget:ClearAllPoints()
    widget:SetPoint("BOTTOMLEFT", x, y)
  end

  -- the list chooser (no live reserves, lists there)
  frame.ListPick:SetShown(not live and #lists > 0)
  frame.ListPick:SetText(pre and s.label or L.RES_PRE_FREE)

  -- 1. the state: which raid, open or locked, who leads
  local planned = not pre or PRE.Allowed(s.list, me)
  if s then
    local host = Colored(s.host)
    local label = s.label ~= "" and ("|cffffd100" .. s.label .. "|r  ·  ") or ""
    local how
    if not s.open then how = L.RES_HOW_LOCKED
    elseif not planned then how = L.RES_PRE_NOTPLANNED
    else how = L.RES_HOW:format(s.max) .. ((s.hmax or 0) > 0 and (" " .. L.RES_HOW_HARD:format(s.hmax)) or "") end
    frame.State:SetText(label .. (s.open and ("|cff4ce64c" .. L.RES_OPEN .. "|r") or ("|cffff9933" .. L.RES_LOCKED .. "|r"))
      .. "  ·  " .. (pre and L.RES_PRE_BY:format(host, #s.list.names) or L.RES_HOST:format(host)) .. "\n" .. Gray(how))
  else
    frame.State:SetText(Gray(enabled and L.RES_NO_SESSION or L.RES_DISABLED))
  end
  local y = -84

  -- 2. my reserves: only while reserves are up; as many slots as allowed, the box right below
  local mine = GS.Mine()
  local max = s and s.max or GS.Max()
  local showMine = s ~= nil and planned
  local lost = pre and s.lost[ns.Names.Key(me)] or {}
  frame.MineTitle:SetShown(showMine)
  frame.MineCount:SetShown(showMine)
  frame.Input:SetShown(showMine)
  frame.Add:SetShown(showMine)
  local hmax = s and s.hmax or 0
  local mineHard = GS.MineHard(nil, true)
  frame.AddHard:SetShown(showMine and hmax > 0)
  local slots = 0
  if showMine then
    Top(frame.MineTitle, PAD, y)
    frame.MineCount:SetText(Gray(#mine .. " / " .. max .. (hmax > 0 and ("  ·  " .. L.RES_HARD_COUNT:format(#mineHard, hmax)) or "")))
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
      local note = id and lost[id] and ("  |cffff5a4a" .. (L["RES_PRE_LOST_" .. lost[id]:upper()] or "") .. "|r") or ""
      row.Link:SetText(id and (row.link .. note) or Gray(L.RES_EMPTY_SLOT))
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
    local canSoft = s.open and #mine < max
    local canHard = s.open and #mineHard < hmax
    frame.Input:SetEnabled(canSoft or canHard)
    frame.Add:SetEnabled(canSoft)
    frame.AddHard:SetEnabled(canHard)
    frame.Input.Hint:SetText(not s.open and L.RES_LOCKED_HINT or (not (canSoft or canHard) and L.RES_FULL_HINT) or L.RES_INPUT_HINT)
    y = y - 36
  end

  -- 3. the hard reserves: shown when there are any (or for the host, who sets them below); before the
  -- raid also the player's own that do not count (someone reserved the item first)
  local hardList = GS.HardList()
  if pre then
    for _, id in ipairs(mineHard) do
      if not (s.hard[id] and ns.Names.Same(s.hard[id], me)) then
        hardList[#hardList + 1] = { id = id, link = GS.Link(id), name = me, lost = lost[id] or "taken" }
      end
    end
  end
  local showHard = s ~= nil and (#hardList > 0 or isHost or (s.hmax or 0) > 0)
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
      if entry.lost then
        row.Name:SetText("|cffff5a4a" .. (L["RES_PRE_LOST_" .. entry.lost:upper()] or "") .. "|r")
      else
        row.Name:SetText("|cffff9933" .. L.RES_HARD_FOR:format(Colored(entry.name)) .. "|r")
      end
      -- a player takes back his own hard reserves, not those the host gave him; before the raid the
      -- officers take back those they gave
      local given = s.given and s.given[entry.id]
      local own = ns.Names.Same(entry.name, me) and (s.hmax or 0) > 0 and not given
      row.byHost = (not pre and isHost) or (pre and given and officer)
      row.Remove:SetShown(row.byHost or own)
      row.Remove:SetEnabled(row.byHost or s.open)
    end
  end
  if showHard then y = y - math.max(hardRows, 1) * 22 - 10 end

  -- 5. the bottom: the host's next step (officers), else how it works without the addon
  local footer
  local hostSteps = officer and enabled
  for _, control in ipairs({ frame.HostLine, frame.HostTitle, frame.Label, frame.Start, frame.OpenSoft, frame.OpenHard, frame.HardItem, frame.HardName,
    frame.HardAdd, frame.Lock, frame.Post, frame.End, frame.Off, frame.ForPlan, frame.PreLock, frame.PreSync, frame.PreLive,
    frame.PreDelete }) do control:Hide() end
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
  if hostSteps and pre then
    -- a list before the raid: hard reserves given ahead; lock, the line-up again, take it over in the raid
    Step(104, s.open and L.RES_PRE_STEP or L.RES_PRE_STEP_LOCKED)
    Bottom(frame.HardItem, PAD + 6, 50)
    Bottom(frame.PreLock, PAD, 14)
    for _, control in ipairs({ frame.HardItem, frame.HardName, frame.HardAdd, frame.PreLock, frame.PreSync, frame.PreLive,
      frame.PreDelete }) do control:Show() end
    frame.PreLock:SetText(s.open and L.RES_LOCK or L.RES_UNLOCK)
    frame.PreSync:SetEnabled(s.list.plan ~= nil and ns.RosterPlan.Get(s.list.plan) ~= nil)
    footer = 110
  elseif hostSteps and not s then
    -- step 1: name the raid, open (or open for a line-up, before the raid)
    Step(88, L.RES_STEP_OPEN)
    Bottom(frame.OpenSoft, PAD, 44)
    Bottom(frame.Label, PAD + 6, 14)
    local hardN = frame.openHard or GS.HardMax()
    frame.OpenSoft:SetText(L.RES_MAX:format(frame.openSoft or GS.Max()))
    frame.OpenHard:SetText(hardN == 0 and L.RES_HMAX_NONE or L.RES_HMAX:format(hardN))
    for _, control in ipairs({ frame.Label, frame.Start, frame.OpenSoft, frame.OpenHard, frame.ForPlan }) do control:Show() end
    footer = 94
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
    frame.Off:SetText(not enabled and L.RES_DISABLED or (pre and L.RES_PRE_INFO) or L.RES_WHISPER_INFO)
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

-- (who sees it: the officers' switch in the Management tab, showReserves; and only with soft reserves in use)
local shownByOfficers = UI.TabShown("showReserves")
UI.RegisterTab("reserves", 10.51, "TAB_RESERVES", BuildTab, nil, function()
  return shownByOfficers() and ns.GameSR.Available()
end)

ns.On("SOFTRES", function() SR.Refresh() end)
ns.On("DKP", function() SR.Refresh() end)

SLASH_UNBROKENGMSOFTRES1 = "/softres"
SlashCmdList.UNBROKENGMSOFTRES = function() SR.Toggle() end
