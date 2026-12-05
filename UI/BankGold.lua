-- The gold book, for officers: who put how much gold into the guild bank and when, from the bank's money
-- log as UnbrokenGM keeps it (Core/Bank.lua: every reading at a guild banker joined to the ones before and
-- shared between UnbrokenGM users; the game itself only tells the newest 25 entries). Left what every
-- member (or every player, the twinks with their main) put in over the period, right every deposit, of
-- the picked member or of all. A gap in the log (more than 25 movements between two readings) is shown
-- where it is: deposits may be missing there. CSV export of what is shown.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets
local B = ns.Bank

local ROW = 20
local SUM_W = 420
local GREY = "|cff999999"
local PERIODS = { 7, 30, 90, 0 } -- days, 0: everything known

local view

local function Bank()
  local guild = ns.GuildData()
  return guild and type(guild.bank) == "table" and guild.bank or nil
end

local function Money(copper) return UI.BankMoney(copper) end

local function Who(name)
  if not name then return GREY .. ns.L.BANK_GUILD .. "|r" end
  local m = ns.Roster.Find(name)
  return m and W.ClassName(m.name, m.classFile) or ns.Anon.Name(name)
end

-- when it was: the log tells ages in whole hours, older ones in days
local function When(e)
  if (e.at or e.ts) - e.ts < 86400 then return date("%d.%m.%Y  %H:00", e.ts) end
  return date("%d.%m.%Y", e.ts)
end

-- the key a deposit counts for: the member, or with twinks together their main
local function Owner(name, together, mains)
  local key = ns.Names.Key(name)
  if together then key = mains[key] or key end
  return key
end

local function OwnerName(key, fallback)
  local m = ns.Roster.Find(key)
  return m and m.name or fallback
end

-- the deposits of the period, newest first: { e }, and the gaps among them: { e } with e.k == "gap"
local function Deposits(bank, since)
  local rows = {}
  for _, e in ipairs(bank and bank.logs[B.MONEY] or {}) do
    if (e.ts or 0) >= since and (e.k == "gap" or (e.k == "deposit" and e.w and (e.c or 0) > 0)) then
      rows[#rows + 1] = e
    end
  end
  table.sort(rows, function(x, y) return x.ts > y.ts end)
  return rows
end

local function Build(panel)
  local L = ns.L
  view = { days = 30, together = true }
  local page = W.Page(panel)
  local body = page.Body

  view.Period = page:Left(W.Segmented(page.Bar, {
    { value = 7, text = L.GB_DAYS:format(7) }, { value = 30, text = L.GB_DAYS:format(30) },
    { value = 90, text = L.GB_DAYS:format(90) }, { value = 0, text = L.GB_ALL },
  }, function(value)
    view.days = value
    view:Refresh()
  end))
  view.Period:SetValue(view.days)
  view.Together = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, page.Bar, "UICheckButtonTemplate"))
  view.Together:SetSize(22, 22)
  page:Left(view.Together, 14)
  view.Together:SetChecked(true)
  view.Together:SetScript("OnClick", function(self)
    view.together = self:GetChecked() and true or false
    view.pick = nil
    view:Refresh()
  end)
  W.Tooltip(view.Together, L.GB_TOGETHER, L.GB_TOGETHER_TIP)
  local togetherLabel = W.Text(page.Bar, "GameFontHighlightSmall", L.GB_TOGETHER)
  page:Left(togetherLabel, 1)
  view.Export = page:Right(W.Button(page.Bar, L.GB_EXPORT, function() view:ExportCSV() end, 110, { small = true }))
  W.Tooltip(view.Export, L.GB_EXPORT, L.GB_EXPORT_TIP)
  view.Status = page:Fill(W.Text(page.Bar, "GameFontDisableSmall"))
  view.Status:SetJustifyH("RIGHT")

  -- left: the sums per member ------------------------------------------------------------------------
  local sums = W.Box(body)
  sums:SetPoint("TOPLEFT", 0, 0)
  sums:SetPoint("BOTTOMLEFT", 0, 0)
  sums:SetWidth(SUM_W)
  local sumsTitle = W.Text(sums, "GameFontNormal", L.GB_SUMS)
  sumsTitle:SetPoint("TOPLEFT", 10, -8)
  sums.Total = W.Text(sums, "GameFontNormalSmall")
  sums.Total:SetPoint("TOPRIGHT", -12, -10)
  local heads = {
    { L.GB_COL_WHO, 8, "LEFT" }, { L.GB_COL_SUM, 230, "RIGHT" }, { L.GB_COL_COUNT, 285, "RIGHT" }, { L.GB_COL_LAST, 386, "RIGHT" },
  }
  for _, h in ipairs(heads) do
    local text = W.Text(sums, "GameFontDisableSmall", h[1])
    if h[3] == "LEFT" then text:SetPoint("TOPLEFT", h[2], -32) else text:SetPoint("TOPRIGHT", sums, "TOPLEFT", h[2], -32) end
  end
  sums.List = W.ScrollList(sums, ROW, function(row)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.18)
    row.Who = W.Text(row, "GameFontHighlightSmall")
    row.Who:SetPoint("LEFT", 2, 0)
    row.Who:SetWidth(150)
    row.Who:SetJustifyH("LEFT")
    row.Who:SetWordWrap(false)
    row.Sum = W.Text(row, "GameFontNormalSmall")
    row.Sum:SetPoint("RIGHT", row, "LEFT", 224, 0)
    row.Count = W.Text(row, "GameFontHighlightSmall")
    row.Count:SetPoint("RIGHT", row, "LEFT", 279, 0)
    row.Last = W.Text(row, "GameFontDisableSmall")
    row.Last:SetPoint("RIGHT", row, "LEFT", 380, 0)
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", function(self)
      if not self.item then return end
      view.pick = view.pick ~= self.item.key and self.item.key or nil
      view:Refresh()
    end)
    row:SetScript("OnEnter", function(self)
      local item = self.item
      if not item or #item.chars < 2 then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(item.name, 1, 0.82, 0)
      for _, c in ipairs(item.chars) do GameTooltip:AddDoubleLine(Who(c.name), Money(c.sum), 1, 1, 1, 1, 0.82, 0) end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.item = item
    row.Hl:SetShown(view.pick == item.key)
    local extra = #item.chars > 1 and (GREY .. " +" .. (#item.chars - 1) .. "|r") or ""
    row.Who:SetText(Who(item.name) .. extra)
    row.Sum:SetText(Money(item.sum))
    row.Count:SetText(item.count)
    row.Last:SetText(date("%d.%m.%Y", item.last))
  end)
  sums.List:Place(6, -48, -6, 8)
  sums.Empty = W.Text(sums, "GameFontDisable", L.GB_NONE)
  sums.Empty:SetPoint("TOPLEFT", 12, -54)
  sums.Empty:SetPoint("RIGHT", -12, 0)
  sums.Empty:SetJustifyH("LEFT")
  sums.Empty:SetWordWrap(true)

  -- right: every deposit -----------------------------------------------------------------------------------
  local list = W.Box(body)
  list:SetPoint("TOPLEFT", sums, "TOPRIGHT", W.GAP, 0)
  list:SetPoint("BOTTOMRIGHT", 0, 0)
  list.Title = W.Text(list, "GameFontNormal", L.GB_LIST)
  list.Title:SetPoint("TOPLEFT", 10, -8)
  list.Clear = W.Button(list, L.GB_SHOW_ALL, function() view.pick = nil; view:Refresh() end, 110, { small = true })
  list.Clear:SetHeight(20)
  list.Clear:SetPoint("TOPRIGHT", -8, -5)
  list.Count = W.Text(list, "GameFontDisableSmall")
  list.Count:SetPoint("RIGHT", list.Clear, "LEFT", -10, 0)
  for _, h in ipairs({ { L.GB_COL_WHEN, 8 }, { L.GB_COL_WHO, 150 } }) do
    local text = W.Text(list, "GameFontDisableSmall", h[1])
    text:SetPoint("TOPLEFT", h[2], -32)
  end
  local amountHead = W.Text(list, "GameFontDisableSmall", L.GB_COL_AMOUNT)
  amountHead:SetPoint("TOPRIGHT", -34, -32)
  list.List = W.ScrollList(list, ROW, function(row)
    row.When = W.Text(row, "GameFontHighlightSmall")
    row.When:SetPoint("LEFT", 2, 0)
    row.When:SetWidth(136)
    row.When:SetJustifyH("LEFT")
    row.Who = W.Text(row, "GameFontHighlightSmall")
    row.Who:SetPoint("LEFT", 144, 0)
    row.Who:SetPoint("RIGHT", -110, 0)
    row.Who:SetJustifyH("LEFT")
    row.Who:SetWordWrap(false)
    row.Amount = W.Text(row, "GameFontNormalSmall")
    row.Amount:SetPoint("RIGHT", -4, 0)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      local e = self.e
      if not e then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if e.k == "gap" then
        GameTooltip:SetText(L.GB_GAP, 1, 0.6, 0.3)
        GameTooltip:AddLine(L.GB_GAP_TIP, 1, 1, 1, true)
      else
        GameTooltip:SetText(Who(e.w))
        GameTooltip:AddLine(L.GB_READ_BY:format(e.by and Who(e.by) or "?", e.at and date("%d.%m.%Y %H:%M", e.at) or "?"), 0.8, 0.8, 0.8, true)
        if (e.at or e.ts) - e.ts >= 86400 then GameTooltip:AddLine(L.GB_DAY_ONLY, 0.6, 0.6, 0.6, true) end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, e)
    row.e = e
    if e.k == "gap" then
      row.When:SetText("|cffff9a5a" .. When(e) .. "|r")
      row.Who:SetText("|cffff9a5a" .. L.GB_GAP .. "|r")
      row.Amount:SetText("")
    else
      row.When:SetText(When(e))
      row.Who:SetText(Who(e.w))
      row.Amount:SetText("|cff40e040+" .. Money(e.c) .. "|r")
    end
  end)
  list.List:Place(6, -48, -6, 8)
  list.Empty = W.Text(list, "GameFontDisable", L.GB_NONE_LIST)
  list.Empty:SetPoint("TOPLEFT", 12, -54)

  -- reading -------------------------------------------------------------------------------------------------

  -- the period's deposits, the sums per member or player, the rows on the right
  function view:Collect()
    local bank = Bank()
    local now = ns.Now()
    local since = self.days > 0 and now - self.days * 86400 or 0
    local mains = self.together and ns.GameTwinks and ns.GameTwinks.Mains() or {}
    local all = Deposits(bank, since)
    local by, sumsList, total = {}, {}, 0
    for _, e in ipairs(all) do
      if e.k ~= "gap" then
        local key = Owner(e.w, self.together, mains)
        local item = by[key]
        if not item then
          item = { key = key, name = OwnerName(key, e.w), sum = 0, count = 0, last = 0, chars = {}, charBy = {} }
          by[key] = item
          sumsList[#sumsList + 1] = item
        end
        item.sum, item.count, item.last = item.sum + e.c, item.count + 1, math.max(item.last, e.ts)
        local ck = ns.Names.Key(e.w)
        local c = item.charBy[ck]
        if not c then
          c = { name = e.w, sum = 0 }
          item.charBy[ck] = c
          item.chars[#item.chars + 1] = c
        end
        c.sum = c.sum + e.c
        total = total + e.c
      end
    end
    for _, item in ipairs(sumsList) do table.sort(item.chars, function(x, y) return x.sum > y.sum end) end
    table.sort(sumsList, function(x, y)
      if x.sum ~= y.sum then return x.sum > y.sum end
      return x.name < y.name
    end)
    if self.pick and not by[self.pick] then self.pick = nil end
    local rows = {}
    for _, e in ipairs(all) do
      if e.k == "gap" or not self.pick or Owner(e.w, self.together, mains) == self.pick then rows[#rows + 1] = e end
    end
    -- gaps at the ends say nothing about the rows shown
    while rows[1] and rows[1].k == "gap" do table.remove(rows, 1) end
    while rows[#rows] and rows[#rows].k == "gap" do table.remove(rows) end
    return bank, sumsList, rows, total, by
  end

  function view:Refresh()
    if not panel:IsVisible() then return end
    local bank, sumsList, rows, total, by = self:Collect()
    sums.List:SetItems(sumsList)
    sums.Empty:SetShown(#sumsList == 0)
    sums.Total:SetText(L.GB_TOTAL:format(Money(total)))
    local deposits = 0
    for _, e in ipairs(rows) do if e.k ~= "gap" then deposits = deposits + 1 end end
    list.List:SetItems(rows)
    list.Empty:SetShown(#rows == 0)
    list.Title:SetText(self.pick and L.GB_LIST_OF:format(Who(by[self.pick].name)) or L.GB_LIST)
    list.Count:SetText(L.GB_COUNT:format(deposits))
    list.Clear:SetShown(self.pick ~= nil)
    if bank and bank.at then
      self.Status:SetText(GREY .. L.GB_STATUS:format(date("%d.%m.%Y %H:%M", bank.at), bank.by and Who(bank.by) or "?") .. "|r")
    else
      self.Status:SetText(GREY .. L.GB_NEVER .. "|r")
    end
  end

  function view:ExportCSV()
    local _, _, rows = self:Collect()
    local out = {}
    for _, e in ipairs(rows) do
      if e.k == "gap" then
        out[#out + 1] = { date("%Y-%m-%d", e.ts), "", L.GB_GAP, "" }
      else
        out[#out + 1] = { date("%Y-%m-%d", e.ts), (e.at or e.ts) - e.ts < 86400 and date("%H:00", e.ts) or "",
          e.w, ("%.2f"):format(e.c / 10000) }
      end
    end
    UI.Export.Show(L.GB_TITLE, { L.GB_CSV_DATE, L.GB_CSV_TIME, L.GB_COL_WHO, L.GB_CSV_GOLD }, out)
  end

  function view:OnShow() self:Refresh() end

  return view
end

-- officers and higher only, like the management tab
UI.RegisterTab("goldbook", 10.85, "TAB_GOLDBOOK", Build, nil, function() return ns.GameDKP.CanEdit() end)
