-- Overview tab (census): activity window switch, summary box, class bars, levels 1-60 stacked by class, profession
-- bars with the highest known skill, and below: last-online activity, joins and departures of the last
-- 30 days, and a class x level matrix. Everything grows with the window. Clicks open the members tab
-- filtered to the bar, bucket or cell.
-- That is the view of the level phase. Once the guild is at level 60 the tab shows the endgame view
-- (UI/OverviewEndgame.lua) instead; a switch in the toolbar changes between the two and the choice is
-- kept (settings.overviewPhase, unset = UnbrokenGM decides by the levels of the guild, Census.Phase).
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CHANGE_DAYS = 30

local function ClassLabel(classFile)
  local male = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
  return male and male[classFile] or classFile
end

-- { {kind, player1, player2, daysAgo} } from the guild event log
local function GuildEvents()
  local list = {}
  local count = ns.Try(rawget(_G, "GetNumGuildEvents")) or 0
  local getInfo = rawget(_G, "GetGuildEventInfo")
  for i = 1, count do
    local kind, player1, player2, _, years, months, days, hours = ns.Try(getInfo, i)
    if kind then
      list[#list + 1] = { kind = kind, player1 = ns.Anon.Name(ns.Names.Normalize(player1 or "?")),
        player2 = ns.Anon.Name(ns.Names.Normalize(player2 or "?")), daysAgo = ns.Census.DaysOffline(years, months, days, hours) }
    end
  end
  return list
end

-- { [skillLine] = rank } of a member (known ranks only)
local function RanksOf(m)
  local record = ns.TradeSkill.Record(m)
  local ranks = {}
  for skillLine, prof in pairs(record and record.profs or {}) do
    if type(prof.rank) == "number" then ranks[skillLine] = prof.rank end
  end
  return ranks
end

UI.OVERVIEW_CLASSES = CLASSES
UI.OverviewClassLabel = ClassLabel

-- Ranks taken out of the overview with the "Ranks" menu (settings.overviewRanks = { [rankIndex] = true }).
-- The ranks the guild's members hold, the guild master's first: { { index, name } }
function UI.OverviewRanks()
  local names = {}
  for _, m in ipairs(ns.Roster.Members()) do
    if type(m.rankIndex) == "number" and not names[m.rankIndex] then names[m.rankIndex] = m.rank or "?" end
  end
  local list = {}
  for index, name in pairs(names) do list[#list + 1] = { index = index, name = name } end
  table.sort(list, function(a, b) return a.index < b.index end)
  return list
end

-- The ranks left out, as the members tab's filter takes them (nil: none)
function UI.OverviewNotRank()
  local out = ns.Settings().overviewRanks
  if type(out) ~= "table" or next(out) == nil then return nil end
  local copy = {}
  for index in pairs(out) do copy[index] = true end
  return copy
end

-- The members the overview counts: without the ranks left out
function UI.OverviewMembers()
  local out = ns.Settings().overviewRanks
  local members = ns.Roster.Members()
  if type(out) ~= "table" or next(out) == nil then return members end
  local list = {}
  for _, m in ipairs(members) do
    if not out[m.rankIndex] then list[#list + 1] = m end
  end
  return list
end

-- A filter for the members tab from a click in the overview, with the ranks left out
local function Drill(filter)
  filter.notRank = UI.OverviewNotRank()
  UI.FilterMembers(filter)
end
UI.OverviewDrill = Drill

-- The view the overview shows: "level" or "endgame". For the pictures of a screenshot run the endgame
-- can be shown without touching the setting (UI.SetShotPhase).
local shotPhase
function UI.OverviewPhase()
  return shotPhase or ns.Census.Phase(ns.Roster.Members(), ns.Settings().overviewPhase)
end

function UI.SetShotPhase(phase)
  shotPhase = phase
  local view = UI.TabView("overview")
  if view and view.Refresh then view:Refresh() end
end

-- Box "Last online": one bar per bucket of Census.ACTIVITY, a click shows who. :Arrange(height) spreads
-- the rows over the box, :Fill(counts) sets them.
function UI.OverviewOnlineBox(parent)
  local L = ns.L
  local box = W.Box(parent)
  local title = W.Text(box, "GameFontNormal", L.ACTIVITY)
  title:SetPoint("TOPLEFT", 10, -8)
  local hint = W.Text(box, "GameFontDisableSmall", L.ACTIVITY_HINT)
  hint:SetPoint("LEFT", title, "RIGHT", 8, 0)
  box.Hint = hint
  box.Rows = {}
  for bucket = 1, #ns.Census.ACTIVITY do
    local row = W.BarRow(box, 110)
    row:SetScript("OnClick", function() UI.OverviewDrill({ activity = bucket, activeDays = ns.Settings().activityDays or nil }) end)
    box.Rows[bucket] = row
  end
  function box:Arrange(height)
    local step = math.min(28, math.max(16, (height - 34) / #self.Rows))
    for i, row in ipairs(self.Rows) do
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -28 - (i - 1) * step)
      row:SetPoint("RIGHT", self, "RIGHT", -10, 0)
    end
  end
  -- windowDays: the overview's time window (nil: all members), named in the hint
  function box:Fill(counts, windowDays)
    self.Hint:SetText(windowDays and L.ACTIVITY_HINT_WINDOW:format(windowDays) or L.ACTIVITY_HINT)
    local max = 1
    for _, count in ipairs(counts) do max = math.max(max, count) end
    for bucket, row in ipairs(self.Rows) do
      local green = 1 - (bucket - 1) / (#self.Rows - 1)
      row:SetData(L["ACTIVITY_" .. bucket], counts[bucket] or 0, max, 1 - green * 0.6, 0.35 + green * 0.5, 0.25)
      row.Label:SetTextColor(1, 1, 1)
    end
  end
  return box
end

-- Box "News": joins and departures of the last CHANGE_DAYS days from the event log of the guild, with the
-- guild news of those days in between (loot, legacy challenges, level 60: Core/News.lua, the rows as in
-- Info & Log). :Fill() reads the log anew.
local NEWS_MARKS = { legacy = "|cffffd14d*|r ", level = "|cff66d9ff^|r " }
function UI.OverviewChangesBox(parent)
  local L = ns.L
  local box = W.Box(parent)
  local title = W.Text(box, "GameFontNormal", L.CHANGES:format(CHANGE_DAYS))
  title:SetPoint("TOPLEFT", 10, -8)
  box.Title = title
  box.Summary = W.Text(box, "GameFontDisableSmall")
  box.Summary:SetPoint("LEFT", title, "RIGHT", 8, 0)
  box.List = W.ScrollList(box, 18, function(row)
    row.Text = W.Text(row, "GameFontHighlightSmall")
    row.Text:SetPoint("LEFT", 4, 0)
    row.Text:SetPoint("RIGHT", -70, 0)
    row.Text:SetWordWrap(false)
    row.When = W.Text(row, "GameFontDisableSmall")
    row.When:SetPoint("RIGHT", -4, 0)
    row.When:SetJustifyH("RIGHT")
    -- a member still in the guild: their activity score in the shared panel (UI/ScorePanel.lua)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      if self.link then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        ns.Try(GameTooltip.SetHyperlink, GameTooltip, self.link)
        GameTooltip:Show()
      elseif self.memberKey then
        UI.ScorePanel.Show(self, self.memberKey, "right")
      end
    end)
    row:SetScript("OnLeave", function()
      UI.ScorePanel.Hide()
      GameTooltip:Hide()
    end)
  end, function(row, change)
    row.link = nil
    if change.e then
      local e = change.e
      local m = ns.Roster.Find(e.p)
      row.memberKey = m and m.key or nil
      row.link = UI.NewsLink({ e = e })
      local mark = NEWS_MARKS[e.k]
      if e.k == "loot" then
        local icon = ns.GameNews.ItemIcon(e.i)
        mark = icon and ("|T" .. icon .. ":14:14|t ") or ""
      end
      row.Text:SetText(mark .. UI.NewsRowText({ row = "entry", e = e }))
      row.When:SetText(ns.Roster.LastOnlineText({ online = false, daysOffline = math.max(0, ns.Now() - e.at) / 86400 }))
      return
    end
    local m = ns.Roster.Find(change.name)
    row.memberKey = m and m.key or nil
    local name = m and W.ClassName(m.name, m.classFile) or change.name
    if change.kind == "join" then
      row.Text:SetText("|cff40e040+|r " .. L.CHANGE_JOIN:format(name))
    elseif change.kind == "quit" then
      row.Text:SetText("|cffff5a4a-|r " .. L.CHANGE_QUIT:format(name))
    else
      row.Text:SetText("|cffff5a4ax|r " .. L.CHANGE_REMOVE:format(name, change.by or "?"))
    end
    row.When:SetText(ns.Roster.LastOnlineText({ online = false, daysOffline = change.daysAgo }))
  end)
  box.List:SetPoint("TOPLEFT", 8, -28)
  box.List:SetPoint("BOTTOMRIGHT", -28, 8)
  box.Empty = W.Text(box, "GameFontDisable", L.CHANGES_EMPTY)
  box.Empty:SetPoint("TOPLEFT", 12, -32)
  -- windowDays: the overview's time window (false/nil: the whole log); members of ranks left out of the
  -- overview are left out here too (those gone have no rank any more and stay)
  function box:Fill(windowDays)
    local days = windowDays or math.huge
    self.Title:SetText(windowDays and L.CHANGES:format(windowDays) or L.CHANGES_ALL)
    local out = ns.Settings().overviewRanks
    local list = {}
    for _, change in ipairs(ns.Census.Changes(GuildEvents(), days)) do
      local m = ns.Roster.Find(change.name)
      if not (m and type(out) == "table" and out[m.rankIndex]) then list[#list + 1] = change end
    end
    local joins, gone = 0, 0
    local now = ns.Now()
    for _, change in ipairs(list) do
      if change.kind == "join" then joins = joins + 1 else gone = gone + 1 end
      change.at = now - change.daysAgo * 86400
    end
    for _, entry in ipairs(ns.News.Sorted(ns.GameNews.Fresh() or {})) do
      if entry.at >= now - CHANGE_DAYS * 86400 then list[#list + 1] = { e = entry, at = entry.at } end
    end
    for n, item in ipairs(list) do item.order = n end
    table.sort(list, function(a, b)
      if a.at ~= b.at then return a.at > b.at end
      return a.order < b.order
    end)
    self.Summary:SetText(L.CHANGES_SUMMARY:format(joins, gone))
    self.items = list
    self.List:SetItems(list)
    self.Empty:SetShown(#list == 0)
  end
  return box
end

local function Build(panel)
  local L = ns.L
  local view = {}

  local page = W.Page(panel)
  -- the boxes live in the body, one frame per view; the toolbar holds the switch and the time window
  view.Level = ns.CreateFrame("Frame", nil, page.Body)
  view.Level:SetAllPoints()
  view.Endgame = ns.CreateFrame("Frame", nil, page.Body)
  view.Endgame:SetAllPoints()
  view.Endgame:Hide()
  panel = view.Level
  view.Phase = W.Segmented(page.Bar, {
    { value = "level", text = L.PHASE_LEVEL }, { value = "endgame", text = L.PHASE_ENDGAME },
  }, function(value)
    ns.Settings().overviewPhase = value
    view:Refresh()
  end)
  page:Left(view.Phase, 2)
  page:Left(W.Text(page.Bar, "GameFontNormalSmall", L.ACTIVE_IN), 16)
  -- the time window as a dropdown (seven choices are too many for a row of buttons)
  local WINDOWS = {
    { value = 3, text = L.WINDOW_3D }, { value = 7, text = L.WINDOW_7D },
    { value = 30, text = L.WINDOW_1M }, { value = 90, text = L.WINDOW_3M },
    { value = 180, text = L.WINDOW_6M }, { value = false, text = L.WINDOW_ALL },
  }
  view.Window = W.MenuButton(page.Bar, L.WINDOW_ALL, function()
    local now = ns.Settings().activityDays or false
    local items = { { text = L.ACTIVE_IN, isTitle = true } }
    for _, window in ipairs(WINDOWS) do
      items[#items + 1] = { text = window.text, checked = now == window.value, onClick = function()
        ns.Settings().activityDays = window.value or nil
        view:Refresh()
      end }
    end
    return items
  end, 100, 160)
  -- (Refresh sets the shown choice as with the buttons before)
  function view.Window:SetValue(value)
    for _, window in ipairs(WINDOWS) do
      if window.value == (value or false) then self:SetText(window.text) return end
    end
    self:SetText(L.WINDOW_ALL)
  end
  page:Left(view.Window, 8)

  -- which ranks count: a check per rank, a click keeps the menu open for the next one
  local function RankItems()
    local out = ns.Settings().overviewRanks or {}
    local items = { { text = L.OV_RANKS, isTitle = true },
      { text = L.OV_RANKS_ALL, checked = next(out) == nil, onClick = function()
        ns.Settings().overviewRanks = nil
        view:Refresh()
      end } }
    for _, rank in ipairs(UI.OverviewRanks()) do
      items[#items + 1] = { text = rank.name, checked = not out[rank.index], onClick = function()
        local set = ns.Settings().overviewRanks or {}
        set[rank.index] = not set[rank.index] or nil
        ns.Settings().overviewRanks = next(set) and set or nil
        view:Refresh()
        W.OpenMenu(view.RankFilter, RankItems(), 180, RankItems)
      end }
    end
    return items
  end
  view.RankFilter = W.MenuButton(page.Bar, L.OV_RANKS, RankItems, 90, 180)
  page:Left(view.RankFilter, 16)
  W.Tooltip(view.RankFilter, L.OV_RANKS, L.OV_RANKS_TIP)

  -- row 1: summary, classes, levels ---------------------------------------------------------------
  local summary = W.Box(panel)
  summary:SetPoint("TOPLEFT", 0, 0)
  summary:SetWidth(170)
  view.Summary = summary
  view.Big = W.Text(summary, "GameFontNormalHuge")
  view.Big:SetPoint("TOPLEFT", 12, -12)
  view.BigSub = W.Text(summary, "GameFontDisableSmall")
  view.BigSub:SetPoint("TOPLEFT", view.Big, "BOTTOMLEFT", 0, -2)
  view.Stats = W.Text(summary, "GameFontHighlightSmall")
  view.Stats:SetPoint("TOPLEFT", view.BigSub, "BOTTOMLEFT", 0, -12)
  view.Stats:SetPoint("RIGHT", -10, 0)
  view.Stats:SetSpacing(5)

  local classes = W.Box(panel)
  classes:SetPoint("TOPLEFT", summary, "TOPRIGHT", 8, 0)
  classes:SetPoint("BOTTOM", summary, "BOTTOM", 0, 0)
  local classTitle = W.Text(classes, "GameFontNormal", L.CLASSES)
  classTitle:SetPoint("TOPLEFT", 10, -8)
  view.ClassRows = {}
  for _, classFile in ipairs(CLASSES) do
    local row = W.BarRow(classes, 90)
    row:SetScript("OnClick", function() UI.OverviewDrill({ classFile = classFile, activeDays = ns.Settings().activityDays or nil }) end)
    view.ClassRows[#view.ClassRows + 1] = row
    row.classFile = classFile
  end

  -- the raid roles beside the classes: tanks, healers, melee and ranged damage by the members' talents
  -- (Core/RaidGroups.lua RoleOf), those whose talents UnbrokenGM does not know yet apart
  view.RoleArea = ns.CreateFrame("Frame", nil, classes)
  view.RoleArea:SetPoint("TOPRIGHT", -10, 0)
  view.RoleArea:SetPoint("BOTTOMRIGHT", -10, 0)
  local roleTitle = W.Text(view.RoleArea, "GameFontNormal", L.OV_ROLES)
  roleTitle:SetPoint("TOPLEFT", 0, -8)
  view.RoleHint = W.Text(view.RoleArea, "GameFontDisableSmall", L.OV_ROLES_HINT)
  view.RoleHint:SetPoint("LEFT", roleTitle, "RIGHT", 6, 0)
  view.RoleRows = {}
  for _, role in ipairs({ "tank", "heal", "melee", "ranged", "unknown" }) do
    local row = W.BarRow(view.RoleArea, 70)
    row.role = role
    row:SetScript("OnEnter", function(self)
      if not self.names or #self.names == 0 then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(L["OV_ROLE_" .. role:upper()])
      for i, entry in ipairs(self.names) do
        if i > 30 then GameTooltip:AddLine(L.DKP_LIST_MORE:format(#self.names - 30), 0.6, 0.6, 0.6) break end
        GameTooltip:AddLine(W.ClassName(entry.name, entry.classFile) .. "  |cff999999" .. entry.level .. "|r")
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    view.RoleRows[#view.RoleRows + 1] = row
  end

  local levels = W.Box(panel)
  levels:SetPoint("TOPLEFT", classes, "TOPRIGHT", 8, 0)
  levels:SetPoint("BOTTOMRIGHT", summary, "BOTTOMRIGHT", 0, 0)
  levels:SetPoint("RIGHT", panel, "RIGHT", 0, 0)
  local levelTitle = W.Text(levels, "GameFontNormal", L.LEVELS)
  levelTitle:SetPoint("TOPLEFT", 10, -8)
  -- one column per level, stacked by class in class colours
  view.Columns = {}
  view.Axis = {}
  for level = 1, ns.Census.MAX_LEVEL do
    local column = ns.CreateFrame("Button", nil, levels)
    column.level = level
    column.Segments = {}
    for i, classFile in ipairs(CLASSES) do
      local segment = column:CreateTexture(nil, "ARTWORK")
      local cr, cg, cb = W.ClassColor(classFile)
      segment:SetColorTexture(cr, cg, cb, 0.9)
      segment:Hide()
      column.Segments[i] = segment
    end
    column.Glow = column:CreateTexture(nil, "HIGHLIGHT")
    column.Glow:SetAllPoints()
    column.Glow:SetColorTexture(1, 1, 1, 0.12)
    column:SetScript("OnClick", function(self)
      UI.OverviewDrill({ level = self.level, activeDays = ns.Settings().activityDays or nil })
    end)
    column:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(L.LEVEL_TIP:format(self.level, self.total or 0))
      for _, classFile in ipairs(CLASSES) do
        local count = self.counts and self.counts[classFile]
        if count and count > 0 then
          local cr, cg, cb = W.ClassColor(classFile)
          GameTooltip:AddDoubleLine(ClassLabel(classFile), count, cr, cg, cb, 1, 1, 1)
        end
      end
      GameTooltip:AddLine(L.LEVEL_CLICK, 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    column:SetScript("OnLeave", function() GameTooltip:Hide() end)
    view.Columns[level] = column
  end
  for i, level in ipairs({ 1, 10, 20, 30, 40, 50, 60 }) do
    local tick = W.Text(levels, "GameFontDisableSmall", tostring(level))
    tick:SetJustifyH("CENTER")
    tick.level = level
    view.Axis[i] = tick
  end
  view.LevelMax = W.Text(levels, "GameFontDisableSmall")
  view.LevelMax:SetPoint("TOPRIGHT", -10, -10)

  -- row 2: professions (count and highest known skill) ---------------------------------------------
  local profs = W.Box(panel)
  profs:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -8)
  profs:SetPoint("RIGHT", 0, 0)
  profs:SetHeight(4 * 20 + 36)
  local profTitle = W.Text(profs, "GameFontNormal", L.PROFESSIONS)
  profTitle:SetPoint("TOPLEFT", 10, -8)
  local profHint = W.Text(profs, "GameFontDisableSmall", L.PROF_OVERVIEW_HINT)
  profHint:SetPoint("LEFT", profTitle, "RIGHT", 8, 0)
  view.ProfRows = {}
  for i, skillLine in ipairs(ns.Professions.ORDER) do
    local row = W.BarRow(profs, 100)
    row.Count:SetWidth(64)
    row.skillLine = skillLine
    row:SetScript("OnClick", function() UI.OverviewDrill({ skillLine = skillLine, activeDays = ns.Settings().activityDays or nil }) end)
    view.ProfRows[i] = row
  end

  -- row 3: activity, joins and departures, class x level -------------------------------------------
  local activity = UI.OverviewOnlineBox(panel)
  activity:SetPoint("TOPLEFT", profs, "BOTTOMLEFT", 0, -8)
  activity:SetPoint("BOTTOM", 0, 0)

  local changes = UI.OverviewChangesBox(panel)
  changes:SetPoint("TOPLEFT", activity, "TOPRIGHT", 8, 0)
  changes:SetPoint("BOTTOM", 0, 0)

  local matrix = W.Box(panel)
  matrix:SetPoint("TOPLEFT", changes, "TOPRIGHT", 8, 0)
  matrix:SetPoint("BOTTOMRIGHT", 0, 0)
  local matrixTitle = W.Text(matrix, "GameFontNormal", L.CLASS_LEVEL)
  matrixTitle:SetPoint("TOPLEFT", 10, -8)
  view.MatrixHeads = {}
  for bracket = 1, ns.Census.BRACKETS do
    local head = W.Text(matrix, "GameFontDisableSmall", ns.Census.BracketLabel(bracket))
    head:SetJustifyH("CENTER")
    view.MatrixHeads[bracket] = head
  end
  view.MatrixNames, view.Cells = {}, {}
  for i, classFile in ipairs(CLASSES) do
    local name = W.Text(matrix, "GameFontHighlightSmall", ClassLabel(classFile))
    name:SetTextColor(W.ClassColor(classFile))
    name:SetWordWrap(false)
    view.MatrixNames[i] = name
    view.Cells[i] = {}
    for bracket = 1, ns.Census.BRACKETS do
      local cell = ns.CreateFrame("Button", nil, matrix)
      cell.Bg = cell:CreateTexture(nil, "BACKGROUND")
      cell.Bg:SetAllPoints()
      cell.Text = W.Text(cell, "GameFontHighlightSmall")
      cell.Text:SetPoint("CENTER")
      cell:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      cell:SetScript("OnClick", function()
        UI.OverviewDrill({ classFile = classFile, bracket = bracket, activeDays = ns.Settings().activityDays or nil })
      end)
      view.Cells[i][bracket] = cell
    end
  end

  -- layout ----------------------------------------------------------------------------------------
  function view:LayoutLevel()
    local width, height = panel:GetWidth() or 0, panel:GetHeight() or 0
    if width < 100 or height < 100 then return end
    -- row 1 takes 45 % of what remains after the profession row, at least 180 (window minimum: UI.MIN_H)
    local rest = height - 8 - profs:GetHeight() - 8
    local topHeight = math.max(180, math.floor(rest * 0.45))
    summary:SetHeight(topHeight)
    -- row 1 shares the thirds of row 3: summary and classes over its first two boxes, levels over the third
    classes:SetWidth(2 * (width - 16) / 3 + 8 - summary:GetWidth() - 8)
    local step = math.min(26, math.max(16, (topHeight - 34) / #self.ClassRows))
    -- the classes take the left part of their box, the roles the rest
    local roleWidth = math.max(170, math.floor((classes:GetWidth() or 400) * 0.42))
    self.RoleArea:SetWidth(roleWidth)
    for i, row in ipairs(self.ClassRows) do
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", classes, "TOPLEFT", 10, -26 - (i - 1) * step)
      row:SetPoint("RIGHT", self.RoleArea, "LEFT", -16, 0)
    end
    local roleStep = math.min(26, math.max(18, (topHeight - 34) / #self.RoleRows))
    for i, row in ipairs(self.RoleRows) do
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", self.RoleArea, "TOPLEFT", 0, -26 - (i - 1) * roleStep)
      row:SetPoint("RIGHT", self.RoleArea, "RIGHT", 0, 0)
    end
    -- level columns: 60 slim columns over the box, level ticks below
    local levelWidth = math.max(60, (levels:GetWidth() or 300) - 20)
    self.columnHeight = math.max(40, topHeight - 30 - 22)
    local columnStep = levelWidth / ns.Census.MAX_LEVEL
    for level, column in ipairs(self.Columns) do
      column:ClearAllPoints()
      column:SetPoint("BOTTOMLEFT", levels, "BOTTOMLEFT", 10 + (level - 1) * columnStep, 22)
      column:SetSize(math.max(1, columnStep - 1), self.columnHeight)
    end
    for _, tick in ipairs(self.Axis) do
      tick:ClearAllPoints()
      tick:SetPoint("BOTTOM", levels, "BOTTOMLEFT", 10 + (tick.level - 0.5) * columnStep, 6)
    end
    -- professions: three columns
    local colWidth = math.max(300, width - 20) / 3
    for i, row in ipairs(self.ProfRows) do
      local col, line = (i - 1) % 3, math.floor((i - 1) / 3)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", profs, "TOPLEFT", 10 + col * colWidth, -28 - line * 20)
      row:SetWidth(colWidth - 14)
    end
    -- row 3: three boxes of equal width
    local boxWidth = (width - 16) / 3
    activity:SetWidth(boxWidth)
    changes:SetWidth(boxWidth)
    local bottomHeight = height - topHeight - 8 - profs:GetHeight() - 8
    activity:Arrange(bottomHeight)
    -- matrix: class names + 6 cells per row
    local nameWidth = 82
    local cellWidth = math.max(18, (boxWidth - 20 - nameWidth) / ns.Census.BRACKETS)
    local cellHeight = math.min(22, math.max(12, (bottomHeight - 52) / #CLASSES))
    for bracket, head in ipairs(self.MatrixHeads) do
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", matrix, "TOPLEFT", 10 + nameWidth + (bracket - 1) * cellWidth, -28)
      head:SetWidth(cellWidth)
    end
    for i, name in ipairs(self.MatrixNames) do
      local y = -44 - (i - 1) * cellHeight
      name:ClearAllPoints()
      name:SetPoint("TOPLEFT", matrix, "TOPLEFT", 10, y - (cellHeight - 12) / 2)
      name:SetWidth(nameWidth - 4)
      for bracket, cell in ipairs(self.Cells[i]) do
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", matrix, "TOPLEFT", 10 + nameWidth + (bracket - 1) * cellWidth + 1, y)
        cell:SetSize(cellWidth - 2, cellHeight - 2)
      end
    end
  end

  function view:Layout()
    if self.EndgameView and UI.OverviewPhase() == "endgame" then self.EndgameView:Layout() else self:LayoutLevel() end
  end

  function view:Refresh()
    local phase = UI.OverviewPhase()
    self.Phase:SetValue(phase)
    self.Window:SetValue(ns.Settings().activityDays)
    self.Level:SetShown(phase == "level")
    self.Endgame:SetShown(phase == "endgame")
    if phase == "endgame" then
      self.EndgameView = self.EndgameView or UI.BuildOverviewEndgame(self.Endgame)
      self.EndgameView:Refresh()
    else
      self:RefreshLevel()
    end
  end

  function view:RefreshLevel()
    self:LayoutLevel()
    local settings = ns.Settings()
    local windowDays = settings.activityDays
    local r = ns.Census.Compute(UI.OverviewMembers(), windowDays, ns.TradeSkill.ProfsOf, RanksOf)
    self.Big:SetText(r.active)
    self.BigSub:SetText(windowDays and L.ACTIVE_OF:format(r.total) or L.MEMBERS_TOTAL)
    self.Stats:SetText(table.concat({
      L.STAT_ONLINE:format(r.online),
      L.STAT_AVG_LEVEL:format(r.avgLevel),
      L.STAT_NEW:format(r.newCount),
      L.STAT_PROFS_KNOWN:format(r.withProfessions, r.active),
    }, "\n"))

    local maxClass = 1
    for _, count in pairs(r.classes) do maxClass = math.max(maxClass, count) end
    for _, row in ipairs(self.ClassRows) do
      local cr, cg, cb = W.ClassColor(row.classFile)
      row:SetData(ClassLabel(row.classFile), r.classes[row.classFile] or 0, maxClass, cr, cg, cb)
    end

    -- the roles: the active members from level 10 on (the first talent point), the same ranks and time
    local roles = { tank = {}, heal = {}, melee = {}, ranged = {}, unknown = {} }
    for _, m in ipairs(UI.OverviewMembers()) do
      if ns.Census.IsActive(m, windowDays) and (tonumber(m.level) or 0) >= 10 then
        local role = ns.GameRaidGroups and ns.GameRaidGroups.RoleOf(m) or nil
        local list = roles[role or "unknown"]
        list[#list + 1] = { name = m.name, classFile = m.classFile, level = m.level or "?" }
      end
    end
    local maxRole = 1
    for _, list in pairs(roles) do maxRole = math.max(maxRole, #list) end
    local ROLE_COLOR = { tank = { 0.45, 0.65, 1 }, heal = { 0.3, 0.9, 0.3 }, melee = { 1, 0.55, 0.3 },
      ranged = { 0.85, 0.5, 1 }, unknown = { 0.5, 0.5, 0.5 } }
    for _, row in ipairs(self.RoleRows) do
      local list = roles[row.role]
      table.sort(list, function(a, b) return a.name < b.name end)
      row.names = list
      local c = ROLE_COLOR[row.role]
      row:SetData(L["OV_ROLE_" .. row.role:upper()], #list, maxRole, c[1], c[2], c[3])
    end

    local maxLevel = 1
    for _, total in pairs(r.levelTotals) do maxLevel = math.max(maxLevel, total) end
    self.LevelMax:SetText(L.LEVEL_MAX:format(maxLevel))
    for level, column in ipairs(self.Columns) do
      local counts = r.levels[level] or {}
      column.counts, column.total = counts, r.levelTotals[level] or 0
      local y = 0
      for i, classFile in ipairs(CLASSES) do
        local segment = column.Segments[i]
        local count = counts[classFile] or 0
        if count > 0 then
          local h = self.columnHeight * count / maxLevel
          segment:ClearAllPoints()
          segment:SetPoint("BOTTOMLEFT", column, "BOTTOMLEFT", 0, y)
          segment:SetPoint("BOTTOMRIGHT", column, "BOTTOMRIGHT", 0, y)
          segment:SetHeight(h)
          segment:Show()
          y = y + h
        else
          segment:Hide()
        end
      end
    end

    local maxProf = 1
    for _, count in pairs(r.professions) do maxProf = math.max(maxProf, count) end
    for _, row in ipairs(self.ProfRows) do
      local name = "|T" .. ns.Professions.ICONS[row.skillLine] .. ":14|t " .. ns.TradeSkill.Name(row.skillLine)
      local count = r.professions[row.skillLine] or 0
      row:SetData(name, count, maxProf, 0.85, 0.7, 0.35)
      local best = r.maxRank[row.skillLine]
      row.Count:SetText(count .. (best and ("|cff999999" .. ns.L.SEP .. best .. "|r") or ""))
    end

    activity:Fill(r.activity, windowDays)
    changes:Fill(windowDays)

    local maxCell = 1
    for _, row in pairs(r.matrix) do
      for _, count in pairs(row) do maxCell = math.max(maxCell, count) end
    end
    for i, classFile in ipairs(CLASSES) do
      local cr, cg, cb = W.ClassColor(classFile)
      for bracket, cell in ipairs(self.Cells[i]) do
        local count = r.matrix[classFile] and r.matrix[classFile][bracket] or 0
        if count > 0 then
          cell.Bg:SetColorTexture(cr, cg, cb, 0.15 + 0.6 * count / maxCell)
          cell.Text:SetText(count)
        else
          cell.Bg:SetColorTexture(1, 1, 1, 0.03)
          cell.Text:SetText("")
        end
      end
    end
  end

  function view:OnShow()
    ns.Ask("QueryGuildEventLog", rawget(_G, "QueryGuildEventLog"))
  end

  function view:OnResize() self:Refresh() end

  return view
end

UI.RegisterTab("overview", 4, "TAB_OVERVIEW", Build)
