-- Keys and attunements: one row per member, one column per attunement or key (Game/Attunes.lua). A green
-- tick: has it, a dash: does not, grey "?": nothing known (the member's UnbrokenGM has not told it yet).
-- The column heads tell how many have it; a click on a head sorts by it (who has it first).
-- The switch in the bar shows the weeklies instead (Game/Weekly.lua): a column per raid anybody has an ID of
-- (green "free", red "3/10" while saved, the tooltip with bosses and reset). Pix Xizzix's weekly is the keys
-- view's first column ("Weekly": tick when done, its three items as icons while in the log).
-- A key with parts (UBRS: the Unadorned Seal and three gemstones) shows their icons while it is missing,
-- bright for a part there, dark for one missing; the tooltip names them.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local ROW = 20
local NAME_W = 190
local COL_W = 34
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"
local DASH = "|cff5a5a5a–|r"
local UNKNOWN = "|cff5a5a5a?|r"
local PART_ICON = 12 -- a key part's icon in the cell

-- A key part as a small icon: bright when had, dark when missing (a coloured square where the game gives
-- no icon)
local function PartIcon(part, has, size)
  local id = part.it and part.it[1]
  local get = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
  local icon = id and get and ns.Try(get, id)
  local tint = has and "255:255:255" or "60:60:60"
  if not icon or ns.IsSecret(icon) then
    icon = "Interface\\Buttons\\WHITE8X8"
    tint = has and "80:200:80" or "60:60:60"
  end
  return ("|T%s:%d:%d:0:0:64:64:5:59:5:59:%s|t"):format(tostring(icon), size, size, tint)
end

local function Build(panel)
  local L = ns.L
  local A = ns.GameAttunes
  local view = { show = "60", sortBy = nil }
  local page = W.Page(panel)
  local body = page.Body

  -- keys and attunements, or the weeklies (raid IDs, weekly quests: Game/Weekly.lua)
  view.mode = "keys"
  view.Mode = page:Left(W.Segmented(page.Bar, {
    { value = "keys", text = L.AT_MODE_KEYS }, { value = "weekly", text = L.AT_MODE_WEEKLY },
  }, function(value)
    view.mode = value
    if value == "weekly" then ns.Try(rawget(_G, "RequestRaidInfo")) end
    view:Refresh()
  end))
  view.Mode:SetValue(view.mode)
  view.Show = page:Left(W.Segmented(page.Bar, {
    { value = "60", text = L.AT_SHOW_60 }, { value = "online", text = L.AT_SHOW_ONLINE }, { value = "all", text = L.AT_SHOW_ALL },
  }, function(value)
    view.show = value
    view:Refresh()
  end), 12)
  view.Show:SetValue(view.show)
  view.Search = page:Left(W.EditBox(page.Bar, 160), 12)
  view.Search.Hint = W.Text(view.Search, "GameFontDisableSmall", L.AT_SEARCH)
  view.Search.Hint:SetPoint("LEFT", 2, 0)
  view.Search:SetScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    view:Refresh()
  end)
  view.Info = page:Fill(W.Text(page.Bar, "GameFontDisableSmall"))
  view.Info:SetJustifyH("RIGHT")

  local box = W.Box(body)
  box:SetAllPoints()

  -- the column heads: an icon per entry, a gap between attunements and keys
  local heads = {}
  -- first the weekly (Pix Xizzix, below), then the attunements and keys
  local pixX, pixW = NAME_W + 10, math.max(COL_W, 3 * PART_ICON + 14)
  local x = pixX + pixW + 14
  local lastKind
  local offsets, widths = {}, {}
  for _, e in ipairs(A.LIST) do
    if lastKind and lastKind ~= e.kind then x = x + 14 end
    lastKind = e.kind
    offsets[e.id] = x
    -- a key with parts is as wide as their icons
    local w = A.PARTS[e.id] and math.max(COL_W, #A.PARTS[e.id] * PART_ICON + 8) or COL_W
    widths[e.id] = w
    local head = ns.CreateFrame("Button", nil, box)
    head:SetSize(w - 4, 24)
    head:SetPoint("TOPLEFT", x, -20)
    head.Icon = head:CreateTexture(nil, "ARTWORK")
    head.Icon:SetSize(20, 20)
    head.Icon:SetPoint("TOP", 0, 0)
    head.Icon:SetTexture(A.Icon(e))
    head.Count = W.Text(head, "GameFontDisableSmall")
    head.Count:SetPoint("TOP", head.Icon, "BOTTOM", 0, -2)
    head.e = e
    head:SetScript("OnClick", function(self)
      view.sortBy = view.sortBy ~= self.e.id and self.e.id or nil
      view:Refresh()
    end)
    head:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(A.Name(self.e.id))
      GameTooltip:AddLine(self.e.kind == "att" and L.AT_KIND_ATT or L.AT_KIND_KEY, 0.7, 0.7, 0.7)
      GameTooltip:AddLine(L.AT_HAVE_N:format(self.have or 0, self.known or 0), 1, 1, 1)
      GameTooltip:AddLine(L.AT_SORT_TIP, 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    heads[#heads + 1] = head
    x = x + w
  end
  local attLabel = W.Text(box, "GameFontNormalSmall", L.AT_ATTUNES)
  attLabel:SetPoint("BOTTOMLEFT", heads[1], "TOPLEFT", 0, 2)

  -- the first column, under "Weekly": Pix Xizzix's weekly (Game/Weekly.lua): a tick when done this week,
  -- the quest's three items while it is in the log (bright where carried), a dash without it
  local WKQ = ns.GameWeekly
  local pixEntry = WKQ.QUESTS[1]
  local pixHead = ns.CreateFrame("Button", nil, box)
  pixHead:SetSize(pixW - 4, 24)
  pixHead:SetPoint("TOPLEFT", pixX, -20)
  pixHead.Icon = pixHead:CreateTexture(nil, "ARTWORK")
  pixHead.Icon:SetSize(20, 20)
  pixHead.Icon:SetPoint("TOP", 0, 0)
  pixHead.Icon:SetTexture("Interface\\Icons\\INV_Misc_Note_02")
  pixHead.Count = W.Text(pixHead, "GameFontDisableSmall")
  pixHead.Count:SetPoint("TOP", pixHead.Icon, "BOTTOM", 0, -2)
  pixHead:SetScript("OnClick", function()
    view.sortBy = view.sortBy ~= "pix" and "pix" or nil
    view:Refresh()
  end)
  pixHead:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L.WK_Q_PIX)
    GameTooltip:AddLine(L.WK_KIND_QUEST, 0.7, 0.7, 0.7)
    GameTooltip:AddLine(L.WK_DONE_N:format(self.have or 0, self.known or 0), 1, 1, 1)
    GameTooltip:AddLine(L.AT_SORT_TIP, 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  pixHead:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local weeklyLabel = W.Text(box, "GameFontNormalSmall", L.AT_WEEKLY)
  weeklyLabel:SetPoint("BOTTOMLEFT", pixHead, "TOPLEFT", 0, 2)
  -- the Pix cell of a member: weekly record or nil
  local function PixText(wrec)
    if not wrec then return UNKNOWN end
    if WKQ.QuestDone(wrec, pixEntry) then return TICK end
    return WKQ.PixIcons(wrec, PART_ICON) or DASH
  end
  local nameHead = W.Text(box, "GameFontDisableSmall", L.AT_COL_NAME)
  nameHead:SetPoint("TOPLEFT", 12, -34)

  view.List = W.ScrollList(box, ROW, function(row)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(1, 1, 1, 0.04)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(NAME_W - 8)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Marks = {}
    for _, e in ipairs(A.LIST) do
      local mark = W.Text(row, "GameFontHighlightSmall")
      mark:SetPoint("CENTER", row, "LEFT", offsets[e.id] - 8 + (widths[e.id] - 4) / 2, 0)
      row.Marks[e.id] = mark
    end
    row.Pix = W.Text(row, "GameFontHighlightSmall")
    row.Pix:SetPoint("CENTER", row, "LEFT", pixX - 8 + (pixW - 4) / 2, 0)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      local item = self.item
      if not item then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(W.ClassName(item.m.name, item.m.classFile))
      if not item.set then
        GameTooltip:AddLine(L.AT_UNKNOWN_TIP, 1, 1, 1, true)
      else
        for _, e in ipairs(A.LIST) do
          if item.set[e.id] then GameTooltip:AddLine("|T" .. A.Icon(e) .. ":14:14|t " .. A.Name(e.id), 1, 1, 1) end
        end
        -- the keys not had yet that have parts: how far, what is missing
        for _, e in ipairs(A.LIST) do
          local have, of = A.Parts(item.set, e.id)
          if have and not item.set[e.id] then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.AT_PARTS:format(A.Name(e.id), have, of), 1, 0.6, 0.2, true)
            for _, part in ipairs(A.PARTS[e.id]) do
              local has = item.set[part.id]
              local c = has and 1 or 0.5
              GameTooltip:AddLine(PartIcon(part, has, 14) .. " " .. A.PartName(part) .. (has and "" or "  |cffff5a4a" .. L.AT_PART_MISSING .. "|r"), c, c, c)
            end
          end
        end
        if item.rec and item.rec.ts then GameTooltip:AddLine(L.AT_READ_AT:format(date("%d.%m.%Y", item.rec.ts)), 0.6, 0.6, 0.6) end
      end
      -- the weekly: Pix Xizzix, done or what the quest still needs
      if item.wrec then
        local done = WKQ.QuestDone(item.wrec, pixEntry)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine((done and TICK or DASH) .. " " .. L.AT_WEEKLY .. ": " .. L.WK_Q_PIX, 1, 0.82, 0)
        local lines = not done and WKQ.PixLines(item.wrec)
        if lines then
          for _, line in ipairs(lines) do GameTooltip:AddLine("   " .. line[1], line[2], line[3], line[4]) end
        elseif not done then
          GameTooltip:AddLine("   " .. L.WK_PIX_NONE, 0.6, 0.6, 0.6)
        end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.item = item
    row.Hl:SetShown(item.index % 2 == 0)
    local m = item.m
    row.Name:SetText(W.ClassName(m.name, m.classFile) .. "  |cff8f8268" .. (m.level or "") .. "|r"
      .. (m.online and "" or "  |cff707070" .. L.AT_OFFLINE .. "|r"))
    for _, e in ipairs(A.LIST) do
      local text = not item.set and UNKNOWN or (item.set[e.id] and TICK or DASH)
      -- a key with parts, not had yet: an icon per part, bright when there, dark when missing
      if item.set and not item.set[e.id] and A.PARTS[e.id] then
        local icons = {}
        for _, part in ipairs(A.PARTS[e.id]) do icons[#icons + 1] = PartIcon(part, item.set[part.id], PART_ICON) end
        text = table.concat(icons)
      end
      row.Marks[e.id]:SetText(text)
    end
    row.Pix:SetText(PixText(item.wrec))
  end)
  view.List:Place(8, -54, -8, 8)
  -- the list rows are as wide as the box: the marks sit at the heads' x (offsets are from the box's left)
  view.Empty = W.Text(box, "GameFontDisable", L.AT_EMPTY)
  view.Empty:SetPoint("CENTER")

  -- the weeklies: a column per raid anybody has an ID of, then one per weekly quest --------------------------
  local WK = ns.GameWeekly
  local WCOL_W, WMAX = 80, 14
  local wbox = W.Box(body)
  wbox:SetAllPoints()
  wbox:Hide()
  local function TimeLeft(seconds)
    seconds = math.max(0, seconds or 0)
    local d, h = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600)
    if d > 0 then return L.WK_DAYS_HOURS:format(d, h) end
    return L.WK_HOURS_MIN:format(h, math.floor(seconds % 3600 / 60))
  end
  view.wcols = {}
  local wheads = {}
  for i = 1, WMAX do
    local head = ns.CreateFrame("Button", nil, wbox)
    head:SetSize(WCOL_W - 6, 28)
    head.Text = W.Text(head, "GameFontNormalSmall")
    head.Text:SetAllPoints()
    head.Text:SetJustifyH("CENTER")
    head.Text:SetJustifyV("BOTTOM")
    head.Text:SetWordWrap(true)
    head:SetScript("OnClick", function(self)
      view.wsort = view.wsort ~= self.col.key and self.col.key or nil
      view:Refresh()
    end)
    head:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(self.col.name)
      GameTooltip:AddLine(self.col.quest and L.WK_KIND_QUEST or L.WK_KIND_RAID, 0.7, 0.7, 0.7)
      GameTooltip:AddLine((self.col.quest and L.WK_DONE_N or L.WK_LOCKED_N):format(self.count or 0, self.known or 0), 1, 1, 1)
      GameTooltip:AddLine(L.AT_SORT_TIP, 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    head:Hide()
    wheads[i] = head
  end
  local wNameHead = W.Text(wbox, "GameFontDisableSmall", L.AT_COL_NAME)
  wNameHead:SetPoint("TOPLEFT", 12, -34)
  view.WEmpty = W.Text(wbox, "GameFontDisable", L.WK_EMPTY)
  view.WEmpty:SetPoint("CENTER")
  view.WEmpty:SetWidth(460)
  view.WEmpty:SetWordWrap(true)

  -- a cell: raid: green "free", red "3/10" while saved, "?" unknown; quest: tick, dash, "?"; Pix: while
  -- not done and the quest is in the log, its three items (bright where carried)
  local function CellText(item, col)
    if not item.rec then return UNKNOWN end
    if col.quest then
      if WK.QuestDone(item.rec, col.quest) then return TICK end
      return col.quest.parts and WK.PixIcons(item.rec, 14) or DASH
    end
    local l = item.running[col.key]
    if l then return "|cffff5a4a" .. (l.k or 0) .. "/" .. (l.t or 0) .. "|r" end
    return "|cff40e040" .. L.WK_FREE .. "|r"
  end

  view.WList = W.ScrollList(wbox, ROW, function(row)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(1, 1, 1, 0.04)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(NAME_W - 8)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Marks = {}
    for i = 1, WMAX do row.Marks[i] = W.Text(row, "GameFontHighlightSmall") end
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      local item = self.item
      if not item then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(W.ClassName(item.m.name, item.m.classFile))
      if not item.rec then
        GameTooltip:AddLine(L.WK_UNKNOWN_TIP, 1, 1, 1, true)
      else
        local any = false
        for _, col in ipairs(view.wcols) do
          local l = not col.quest and item.running[col.key]
          if l then
            any = true
            GameTooltip:AddLine(L.WK_LOCK_LINE:format(col.name, l.k or 0, l.t or 0, TimeLeft((l.r or 0) - ns.Now())), 1, 0.4, 0.3)
            if l.b and l.b ~= "" then GameTooltip:AddLine("   " .. l.b:gsub(";", ", "), 0.7, 0.7, 0.7, true) end
          end
        end
        if not any then GameTooltip:AddLine(L.WK_NO_LOCKS, 0.4, 0.9, 0.4) end
        for _, col in ipairs(view.wcols) do
          if col.quest then
            local done = WK.QuestDone(item.rec, col.quest)
            GameTooltip:AddLine((done and TICK or DASH) .. " " .. col.name, 1, 1, 1)
            local lines = not done and col.quest.parts and WK.PixLines(item.rec)
            if lines then
              for _, line in ipairs(lines) do GameTooltip:AddLine("   " .. line[1], line[2], line[3], line[4]) end
            elseif not done and col.quest.parts then
              GameTooltip:AddLine("   " .. L.WK_PIX_NONE, 0.6, 0.6, 0.6)
            end
          end
        end
        if item.rec.ts then GameTooltip:AddLine(L.AT_READ_AT:format(date("%d.%m.%Y %H:%M", item.rec.ts)), 0.6, 0.6, 0.6) end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.item = item
    row.Hl:SetShown(item.index % 2 == 0)
    local m = item.m
    row.Name:SetText(W.ClassName(m.name, m.classFile) .. "  |cff8f8268" .. (m.level or "") .. "|r"
      .. (m.online and "" or "  |cff707070" .. L.AT_OFFLINE .. "|r"))
    for i, mark in ipairs(row.Marks) do
      local col = view.wcols[i]
      if col then
        mark:ClearAllPoints()
        mark:SetPoint("CENTER", row, "LEFT", col.x - 8 + (WCOL_W - 6) / 2, 0)
        mark:SetText(CellText(item, col))
        mark:Show()
      else
        mark:Hide()
      end
    end
  end)
  view.WList:Place(8, -54, -8, 8)

  function view:RefreshWeekly()
    -- the columns: the raids, a gap, the quests
    local cols, x = {}, NAME_W + 10
    for _, raid in ipairs(WK.Raids()) do
      if #cols < WMAX then
        cols[#cols + 1] = { key = raid.key, name = raid.name, x = x }
        x = x + WCOL_W
      end
    end
    local quests = 0
    for _, e in ipairs(WK.QUESTS) do if not e.parts then quests = quests + 1 end end
    if #cols > 0 and quests > 0 then x = x + 14 end
    for _, e in ipairs(WK.QUESTS) do
      if #cols < WMAX and not e.parts then -- (Pix Xizzix: on the keys view)
        cols[#cols + 1] = { key = "q:" .. e.id, name = WK.QuestName(e), quest = e, x = x }
        x = x + WCOL_W
      end
    end
    self.wcols = cols
    local query = ns.Names.Lower(self.Search:GetText() or "")
    local items, known = {}, 0
    local counts = {}
    for _, m in ipairs(ns.Roster.Members()) do
      local fits = (self.show == "all") or (self.show == "60" and (m.level or 0) >= 60) or (self.show == "online" and m.online)
      if fits and (query == "" or ns.Names.Lower(m.name):find(query, 1, true)) then
        local rec, running = WK.Of(m.name)
        local item = { m = m, rec = rec, running = running or {} }
        items[#items + 1] = item
        if rec then
          known = known + 1
          for _, col in ipairs(cols) do
            local yes = col.quest and WK.QuestDone(rec, col.quest) or (not col.quest and item.running[col.key] ~= nil)
            if yes then counts[col.key] = (counts[col.key] or 0) + 1 end
          end
        end
      end
    end
    local sortKey = self.wsort
    local function Has(item)
      for _, col in ipairs(cols) do
        if col.key == sortKey then
          if col.quest then return WK.QuestDone(item.rec, col.quest) and 1 or 0 end
          return item.running[col.key] and 1 or 0
        end
      end
      return 0
    end
    table.sort(items, function(a, b)
      if sortKey then
        local x1, y1 = Has(a), Has(b)
        if x1 ~= y1 then return x1 > y1 end
      end
      if (a.rec ~= nil) ~= (b.rec ~= nil) then return a.rec ~= nil end
      return a.m.name < b.m.name
    end)
    for i, item in ipairs(items) do item.index = i end
    for i, head in ipairs(wheads) do
      local col = cols[i]
      head:SetShown(col ~= nil)
      if col then
        head.col, head.count, head.known = col, counts[col.key] or 0, known
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", col.x, -8)
        head.Text:SetText((sortKey == col.key and "|cffffd100" or "|cffe0d0a0") .. col.name .. "|r")
      end
    end
    local nextReset = WK.NextReset()
    self.Info:SetText(nextReset and L.WK_NEXT_RESET:format(date("%d.%m. %H:%M", nextReset), TimeLeft(nextReset - ns.Now()))
      or L.AT_INFO:format(known, #items))
    self.WEmpty:SetShown(#cols == 0)
    self.WList:SetItems(items)
  end

  function view:Refresh()
    if not panel:IsVisible() then return end
    box:SetShown(self.mode ~= "weekly")
    wbox:SetShown(self.mode == "weekly")
    if self.mode == "weekly" then return self:RefreshWeekly() end
    local query = ns.Names.Lower(self.Search:GetText() or "")
    local items = {}
    local have, known = {}, 0
    local pixHave, pixKnown = 0, 0
    for _, m in ipairs(ns.Roster.Members()) do
      local fits = (self.show == "all") or (self.show == "60" and (m.level or 0) >= 60) or (self.show == "online" and m.online)
      if fits and (query == "" or ns.Names.Lower(m.name):find(query, 1, true)) then
        local set, rec = A.Of(m.name)
        local wrec = WKQ.Of(m.name)
        local pixDone = WKQ.QuestDone(wrec, pixEntry) == true
        items[#items + 1] = { m = m, set = set, rec = rec, wrec = wrec, pix = pixDone }
        if set then
          known = known + 1
          for id in pairs(set) do have[id] = (have[id] or 0) + 1 end
        end
        if wrec then pixKnown = pixKnown + 1 end
        if pixDone then pixHave = pixHave + 1 end
      end
    end
    local sortBy = self.sortBy
    local function Count(item)
      local n = 0
      for _, e in ipairs(A.LIST) do
        if item.set and item.set[e.id] then n = n + 1 end
      end
      return n
    end
    table.sort(items, function(a, b)
      if sortBy == "pix" then
        if a.pix ~= b.pix then return a.pix end
      elseif sortBy then
        local x, y = a.set and a.set[sortBy] and 1 or 0, b.set and b.set[sortBy] and 1 or 0
        if x ~= y then return x > y end
      end
      if (a.set ~= nil) ~= (b.set ~= nil) then return a.set ~= nil end
      local ca, cb = Count(a), Count(b)
      if ca ~= cb then return ca > cb end
      return a.m.name < b.m.name
    end)
    for i, item in ipairs(items) do item.index = i end
    for _, head in ipairs(heads) do
      head.have, head.known = have[head.e.id] or 0, known
      head.Count:SetText((sortBy == head.e.id and "|cffffd100" or "") .. (have[head.e.id] or 0) .. (sortBy == head.e.id and "|r" or ""))
    end
    pixHead.have, pixHead.known = pixHave, pixKnown
    pixHead.Count:SetText((sortBy == "pix" and "|cffffd100" or "") .. pixHave .. (sortBy == "pix" and "|r" or ""))
    self.Info:SetText(L.AT_INFO:format(known, #items))
    self.Empty:SetShown(#items == 0)
    self.List:SetItems(items)
  end

  function view:OnShow()
    if A.ReadOwn then ns.SafeCall(A.ReadOwn) end
    if self.mode == "weekly" then ns.Try(rawget(_G, "RequestRaidInfo")) end
    self:Refresh()
  end

  ns.On("ATTUNES", function() view:Refresh() end)
  ns.On("WEEKLY", function() view:Refresh() end)
  return view
end

UI.RegisterTab("attunes", 7.5, "TAB_ATTUNES", Build, nil, UI.TabShown("showAttunes"))
