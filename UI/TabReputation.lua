-- Reputation tab (data: Game/Reputation.lua).
--   "Guild": one row per member, one column per faction the officers chose, the standing as numbers in its color; a
--     click on a column's head sorts by it, the tooltip has the numbers.
--   "Mine":  every faction of one of the own characters with a bar, what was gained today and in 7 days,
--     and a goal with the days left at that pace (click a row).
-- UI.RepColumns.Show(): the officers' window that picks the columns (also from the Management tab).
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local ROW, MINE_ROW = 20, 24
local NAME_W = 190
local COL_MIN, COL_MAX = 52, 190
local COL_NAMED = 140 -- (columns this wide show the level's name before the numbers)
local UNKNOWN = "|cff5a5a5a?|r"
local DASH = "|cff5a5a5a–|r"
local GREY = "|cff8f8268"
-- Hated .. Exalted: text, bar (darker: white text on it stays readable)
local COLORS = {
  { 0.80, 0.20, 0.20 }, { 0.90, 0.30, 0.20 }, { 0.90, 0.50, 0.25 }, { 0.85, 0.80, 0.45 },
  { 0.40, 0.80, 0.35 }, { 0.30, 0.80, 0.65 }, { 0.40, 0.65, 1.00 }, { 0.80, 0.50, 1.00 },
}

local function Number(n)
  local big = rawget(_G, "BreakUpLargeNumbers")
  local text = big and ns.Try(big, math.abs(n)) or tostring(math.abs(n))
  return (n < 0 and "-" or "") .. text
end

local function LevelName(level)
  return rawget(_G, "FACTION_STANDING_LABEL" .. level) or ns.L["REP_LEVEL_" .. level]
end
local function LevelText(level)
  local c = COLORS[level]
  return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, LevelName(level))
end

-- A cell of the guild view: how far into its level, in the level's color ("Friendly (1,234 / 6,000)" where
-- the column is wide enough, else "(1,234 / 6,000)" alone; the tooltip names the level)
local function CellText(value, wide)
  local level, into, of = ns.GameRep.Level(value)
  local c = COLORS[level]
  local numbers = "(" .. Number(into) .. " / " .. Number(of) .. ")"
  if wide then numbers = LevelName(level) .. " " .. numbers end
  return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, numbers)
end

local function GainText(n)
  if n == 0 then return DASH end
  return (n > 0 and "|cff40e040+" or "|cffff5a4a") .. Number(n) .. "|r"
end

local function Label(parent, font, justify)
  local text = W.Text(parent, font)
  text:SetJustifyH(justify or "LEFT")
  text:SetWordWrap(false)
  return text
end

-- the window that picks the columns --------------------------------------------------------------------------

UI.RepColumns = {}
local win

local function BuildWindow()
  local L = ns.L
  local R = ns.GameRep
  win = ns.Pad.Popup(W.Box(UIParent, 0.06, 0.96))
  win:SetFrameStrata("DIALOG")
  win:SetSize(340, 460)
  win:SetPoint("CENTER")
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetClampedToScreen(true)
  win.Title = W.Text(win, "GameFontNormal", L.REP_COLUMNS)
  win.Title:SetPoint("TOPLEFT", 14, -12)
  win.Hint = W.Text(win, "GameFontDisableSmall", L.REP_COLUMNS_HINT:format(R.MAX_COLS))
  win.Hint:SetPoint("TOPLEFT", win.Title, "BOTTOMLEFT", 0, -4)
  win.Hint:SetPoint("RIGHT", -14, 0)
  win.Hint:SetWordWrap(true)
  win.List = W.ScrollList(win, 24, function(row)
    row.Check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate"))
    row.Check:SetSize(22, 22)
    row.Check:SetPoint("LEFT", 0, 0)
    row.Name = Label(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", row.Check, "RIGHT", 4, 0)
    row.Name:SetPoint("RIGHT", -4, 0)
    row.Check:SetScript("OnClick", function(self)
      local list, on = {}, self:GetChecked() and true or false
      for _, id in ipairs(R.Columns()) do if id ~= row.id then list[#list + 1] = id end end
      if on and #list >= R.MAX_COLS then
        ns.Print(L.REP_COLUMNS_FULL:format(R.MAX_COLS))
      else
        if on then list[#list + 1] = row.id end
        if not R.SetColumns(list) then ns.Print(L.DKP_ERR_RIGHTS) end
      end
      win:Fill()
    end)
  end, function(row, item)
    row.id = item.id
    row.Name:SetText(item.name)
    row.Check:SetChecked(item.on)
  end)
  win.List:Place(14, -66, -14, 44)
  win.Close = W.Button(win, L.EXPORT_CLOSE, function() win:Hide() end, 90, { small = true })
  win.Close:SetPoint("BOTTOMRIGHT", -14, 12)
  function win:Fill()
    local on = {}
    for _, id in ipairs(R.Columns()) do on[id] = true end
    local items = R.Choices()
    for _, item in ipairs(items) do item.on = on[item.id] == true end
    self.List:SetItems(items)
  end
  ns.On("REPUTATION", function() if win:IsShown() then win:Fill() end end)
  _G.UnbrokenGMRepColumns = win
  tinsert(UISpecialFrames, "UnbrokenGMRepColumns")
end

function UI.RepColumns.Show()
  if not ns.GameDKP.CanEdit() then return end
  if not win then BuildWindow() end
  win:Show()
  win:Raise()
  win:Fill()
end

-- the tab ---------------------------------------------------------------------------------------------------------

-- "Guild": the members and the columns
local function BuildGuild(body, view)
  local L = ns.L
  local R = ns.GameRep
  local box = W.Box(body)
  box:SetAllPoints()
  local heads = {}
  local cols, colW = {}, COL_MAX

  local function ColumnX(i) return NAME_W + 10 + (i - 1) * colW end

  local function Head(i)
    local head = heads[i]
    if head then return head end
    head = ns.CreateFrame("Button", nil, box)
    head:SetHeight(44)
    head.Name = W.Text(head, "GameFontNormalSmall")
    head.Name:SetPoint("TOPLEFT", 0, 0)
    head.Name:SetPoint("TOPRIGHT", 0, 0)
    head.Name:SetHeight(28)
    head.Name:SetJustifyH("CENTER")
    head.Name:SetJustifyV("BOTTOM")
    head.Name:SetWordWrap(true)
    head.Count = Label(head, "GameFontDisableSmall", "CENTER")
    head.Count:SetPoint("BOTTOM", 0, 0)
    head:SetScript("OnClick", function(self)
      view.sortBy = view.sortBy ~= self.id and self.id or nil
      view:Refresh()
    end)
    head:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(R.Name(self.id))
      GameTooltip:AddLine(L.REP_EXALTED_N:format(self.have or 0, self.known or 0), 1, 1, 1)
      GameTooltip:AddLine(L.REP_SORT_TIP, 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    heads[i] = head
    return head
  end

  local nameHead = W.Text(box, "GameFontDisableSmall", L.AT_COL_NAME)
  nameHead:SetPoint("TOPLEFT", 12, -38)

  -- the cells of a row: made as columns come, moved when their width changes
  local function PlaceCells(row)
    for i = 1, math.max(#cols, #row.Cells) do
      local cell = row.Cells[i]
      if not cell then
        cell = Label(row, "GameFontHighlightSmall", "CENTER")
        row.Cells[i] = cell
      end
      cell:SetShown(i <= #cols)
      if i <= #cols then
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", ColumnX(i) - 8, 0)
        cell:SetWidth(colW - 4)
      end
    end
  end

  box.List = W.ScrollList(box, ROW, function(row)
    row.Cells = {}
    row.Name = Label(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(NAME_W - 8)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      local item = self.item
      if not item then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(W.ClassName(item.m.name, item.m.classFile))
      if not item.set then
        GameTooltip:AddLine(L.AT_UNKNOWN_TIP, 1, 1, 1, true)
      else
        for _, id in ipairs(cols) do
          local value = item.set[id]
          if value then
            local level, into, of = R.Level(value)
            local right = LevelText(level) .. " " .. Number(into) .. " / " .. Number(of)
            if level < R.EXALTED then
              right = right .. "  " .. GREY .. L.REP_TO_EXALTED:format(Number(R.Start(R.EXALTED) - value)) .. "|r"
            end
            GameTooltip:AddDoubleLine(R.Name(id), right, 1, 1, 1, 1, 1, 1)
          end
        end
        if item.ts then GameTooltip:AddLine(L.AT_READ_AT:format(date("%d.%m.%Y %H:%M", item.ts)), 0.6, 0.6, 0.6) end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.item = item
    local m = item.m
    row.Name:SetText(W.ClassName(m.name, m.classFile) .. "  " .. GREY .. (m.level or "") .. "|r"
      .. (m.online and "" or "  |cff707070" .. L.AT_OFFLINE .. "|r"))
    PlaceCells(row)
    for i, id in ipairs(cols) do
      local value = item.set and item.set[id]
      row.Cells[i]:SetText(not item.set and UNKNOWN or value and CellText(value, colW >= COL_NAMED) or DASH)
    end
  end)
  box.List:Place(8, -60, -8, 8)
  box.Empty = W.Text(box, "GameFontDisable", L.AT_EMPTY)
  box.Empty:SetPoint("CENTER")

  function box:Refresh()
    cols = R.Columns()
    local width = (self:GetWidth() or 0) - NAME_W - 44
    colW = math.max(COL_MIN, math.min(COL_MAX, math.floor(width / math.max(1, #cols))))
    local sortBy = nil
    for _, id in ipairs(cols) do if id == view.sortBy then sortBy = id end end

    local query = ns.Names.Lower(view.Search:GetText() or "")
    local items, exalted, known = {}, {}, 0
    for _, m in ipairs(ns.Roster.Members()) do
      local fits = view.show == "all" or (view.show == "60" and (m.level or 0) >= 60) or (view.show == "online" and m.online)
      if fits and (query == "" or ns.Names.Lower(m.name):find(query, 1, true)) then
        local set, ts = R.Of(m.name)
        local sum = 0
        if set then
          known = known + 1
          for _, id in ipairs(cols) do
            local value = set[id]
            if value then
              sum = sum + value
              if R.Level(value) == R.EXALTED then exalted[id] = (exalted[id] or 0) + 1 end
            end
          end
        end
        items[#items + 1] = { m = m, set = set, ts = ts, sum = sum }
      end
    end
    table.sort(items, function(a, b)
      if (a.set ~= nil) ~= (b.set ~= nil) then return a.set ~= nil end
      if sortBy and a.set then
        local x, y = a.set[sortBy] or -math.huge, b.set[sortBy] or -math.huge
        if x ~= y then return x > y end
      end
      if a.sum ~= b.sum then return a.sum > b.sum end
      return a.m.name < b.m.name
    end)

    for i, id in ipairs(cols) do
      local head = Head(i)
      head.id, head.have, head.known = id, exalted[id] or 0, known
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", ColumnX(i), -10)
      head:SetWidth(colW - 4)
      head.Name:SetText(R.Name(id))
      head.Count:SetText((sortBy == id and "|cffffd100" or "") .. head.have .. (sortBy == id and "|r" or ""))
      head:Show()
    end
    for i = #cols + 1, #heads do heads[i]:Hide() end
    view.Info:SetText(L.AT_INFO:format(known, #items))
    self.Empty:SetShown(#items == 0)
    self.List:SetItems(items)
  end
  box:SetScript("OnSizeChanged", function(self) if self:IsVisible() then self:Refresh() end end)
  return box
end

-- "Mine": the factions of one own character
local function BuildMine(body, view)
  local L = ns.L
  local R = ns.GameRep
  local GOAL_W, WEEK_W, TODAY_W = 270, 80, 80
  local RIGHT = GOAL_W + WEEK_W + TODAY_W
  local box = W.Box(body)
  box:SetAllPoints()
  local function HeadText(text, right, width, justify)
    local label = Label(box, "GameFontDisableSmall", justify)
    label:SetText(text)
    label:SetPoint("TOPRIGHT", -right - 12, -12)
    label:SetWidth(width - 12)
    return label
  end
  local nameHead = W.Text(box, "GameFontDisableSmall", L.REP_COL_FACTION)
  nameHead:SetPoint("TOPLEFT", 12, -12)
  HeadText(L.REP_COL_GOAL, 0, GOAL_W)
  HeadText(L.REP_COL_WEEK, GOAL_W, WEEK_W, "RIGHT")
  HeadText(L.REP_COL_TODAY, GOAL_W + WEEK_W, TODAY_W, "RIGHT")

  box.List = W.ScrollList(box, MINE_ROW, function(row)
    row.Name = Label(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(NAME_W - 8)
    row.Bar = ns.CreateFrame("StatusBar", nil, row)
    row.Bar:SetPoint("LEFT", NAME_W, 0)
    row.Bar:SetPoint("RIGHT", -RIGHT - 8, 0)
    row.Bar:SetHeight(16)
    row.Bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    row.Bar:SetMinMaxValues(0, 1)
    local back = row.Bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.45)
    row.Level = Label(row.Bar, "GameFontHighlightSmall")
    row.Level:SetPoint("LEFT", 6, 0)
    row.Numbers = Label(row.Bar, "GameFontHighlightSmall", "RIGHT")
    row.Numbers:SetPoint("RIGHT", -6, 0)
    local function Right(right, width, justify)
      local text = Label(row, "GameFontHighlightSmall", justify)
      text:SetPoint("RIGHT", -right - 4, 0)
      text:SetWidth(width - 12)
      return text
    end
    row.Goal = Right(0, GOAL_W)
    row.Week = Right(GOAL_W, WEEK_W, "RIGHT")
    row.Today = Right(GOAL_W + WEEK_W, TODAY_W, "RIGHT")
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", function(self)
      local item = self.item
      if not item then return end
      local char = R.Char(view.char)
      if not char then return end
      local now = R.Goal(char, item.id)
      local level = R.Level(item.value)
      local items = { { text = L.REP_GOAL_TITLE:format(item.name), isTitle = true } }
      for goal = math.max(5, level + 1), R.EXALTED do
        items[#items + 1] = { text = LevelText(goal), checked = now == goal,
          onClick = function() R.SetGoal(view.char, item.id, goal) end }
      end
      if #items == 1 and not now then return end -- (exalted: nothing left to aim for)
      items[#items + 1] = { text = L.REP_GOAL_NONE, checked = now == nil,
        onClick = function() R.SetGoal(view.char, item.id, nil) end }
      W.OpenMenu(self, items, 200)
    end)
    row:SetScript("OnEnter", function(self)
      local item = self.item
      if not item then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(item.name)
      local level, into, of = R.Level(item.value)
      GameTooltip:AddLine(LevelText(level) .. " " .. Number(into) .. " / " .. Number(of), 1, 1, 1)
      for goal = math.max(5, level + 1), R.EXALTED do
        GameTooltip:AddDoubleLine(L.REP_UNTIL:format(LevelName(goal)), Number(R.Start(goal) - item.value), 0.8, 0.8, 0.8, 1, 1, 1)
      end
      GameTooltip:AddLine(L.REP_GOAL_TIP, 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.item = item
    row.Name:SetText(item.name)
    local level, into, of = R.Level(item.value)
    local c = COLORS[level]
    row.Bar:SetStatusBarColor(c[1] * 0.6, c[2] * 0.6, c[3] * 0.6)
    row.Bar:SetValue(math.max(0, math.min(1, into / of)))
    row.Level:SetText(LevelName(level))
    row.Numbers:SetText(Number(into) .. " / " .. Number(of))
    row.Today:SetText(GainText(item.today))
    row.Week:SetText(GainText(item.week))
    local goal, missing, days = item.goal, item.missing, item.days
    if not goal then
      row.Goal:SetText(DASH)
    elseif missing == 0 then
      row.Goal:SetText(LevelText(goal) .. "  |cff40e040" .. L.REP_GOAL_DONE .. "|r")
    else
      row.Goal:SetText(LevelText(goal) .. "  " .. GREY .. L.REP_GOAL_LEFT:format(Number(missing))
        .. (days and ", " .. L.REP_GOAL_DAYS:format(days) or "") .. "|r")
    end
  end)
  box.List:Place(8, -30, -8, 8)
  box.Empty = W.Text(box, "GameFontDisable", L.REP_NONE)
  box.Empty:SetPoint("CENTER")

  function box:Refresh()
    local char = R.Char(view.char)
    if not char then
      view.char = R.Chars()[1]
      char = R.Char(view.char)
    end
    local items = {}
    for id, value in pairs(char and char.f or {}) do
      local today, week = R.Gain(char, id)
      local goal, missing, days = R.Goal(char, id)
      items[#items + 1] = { id = id, value = value, name = R.Name(id), today = today, week = week,
        goal = goal, missing = missing, days = days }
    end
    -- open goals first, then by standing
    table.sort(items, function(a, b)
      local x, y = a.goal ~= nil and a.missing > 0, b.goal ~= nil and b.missing > 0
      if x ~= y then return x end
      if a.value ~= b.value then return a.value > b.value end
      return a.name < b.name
    end)
    view.Char:SetText(char and W.ClassName(char.name or view.char, char.class) or L.REP_NO_CHAR)
    view.Info:SetText(L.REP_MINE_HINT)
    self.Empty:SetShown(#items == 0)
    self.List:SetItems(items)
  end
  return box
end

local function Build(panel)
  local L = ns.L
  local R = ns.GameRep
  local view = { mode = "guild", show = "60" }
  local page = W.Page(panel)

  view.Mode = page:Left(W.Segmented(page.Bar, {
    { value = "guild", text = L.REP_MODE_GUILD }, { value = "mine", text = L.REP_MODE_MINE },
  }, function(value)
    view.mode = value
    view:Refresh()
  end))
  view.Mode:SetValue(view.mode)
  view.Show = page:Left(W.Segmented(page.Bar, {
    { value = "60", text = L.AT_SHOW_60 }, { value = "online", text = L.AT_SHOW_ONLINE }, { value = "all", text = L.AT_SHOW_ALL },
  }, function(value)
    view.show = value
    view:Refresh()
  end), 16)
  view.Show:SetValue(view.show)
  view.Search = page:Left(W.EditBox(page.Bar, 160), 12)
  view.Search.Hint = W.Text(view.Search, "GameFontDisableSmall", L.AT_SEARCH)
  view.Search.Hint:SetPoint("LEFT", 2, 0)
  view.Search:HookScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    if view.Refresh then view:Refresh() end
  end)
  -- "Mine": whose factions, in the place of the filters
  view.Char = W.MenuButton(page.Bar, "", function()
    local items = { { text = L.REP_PICK_CHAR, isTitle = true } }
    for _, key in ipairs(R.Chars()) do
      local char = R.Char(key)
      items[#items + 1] = { text = W.ClassName(char.name or key, char.class), checked = view.char == key,
        onClick = function()
          view.char = key
          view:Refresh()
        end }
    end
    return items
  end, 180, 260)
  view.Char:SetPoint("LEFT", view.Mode, "RIGHT", 16, 0)
  view.Columns = page:Right(W.Button(page.Bar, L.REP_COLUMNS, function() UI.RepColumns.Show() end, 110, { small = true }))
  W.Tooltip(view.Columns, L.REP_COLUMNS, L.REP_COLUMNS_TIP)
  view.Info = page:Fill(W.Text(page.Bar, "GameFontDisableSmall"))
  view.Info:SetJustifyH("RIGHT")

  view.Guild = BuildGuild(page.Body, view)
  view.Mine = BuildMine(page.Body, view)

  function view:Refresh()
    if not panel:IsVisible() then return end
    local guild = self.mode == "guild"
    self.Show:SetShown(guild)
    self.Search:SetShown(guild)
    self.Char:SetShown(not guild)
    self.Columns:SetShown(guild and ns.GameDKP.CanEdit())
    self.Guild:SetShown(guild)
    self.Mine:SetShown(not guild)
    local part = guild and self.Guild or self.Mine
    part:Refresh()
  end

  function view:OnShow()
    ns.SafeCall(R.ReadOwn)
    self:Refresh()
  end

  ns.On("REPUTATION", function() view:Refresh() end)
  ns.On("ROSTER", function() view:Refresh() end)
  return view
end

UI.RegisterTab("reputation", 7.6, "TAB_REP", Build, nil, UI.TabShown("showRep"))
