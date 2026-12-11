-- The raid archive in the raid planner (UI/TabRoster.lua; the logs: Game/RaidLog.lua). Below the drafts
-- and published raids the list has "Archive": its heading opens the history (all raids, loot per player),
-- under it the line-ups put away by hand, then every raid that ran. A raid shows over the groups:
--   top:     name (officers rename it), date, start and end, length, kills and wipes, items, players
--   bar:     the time line from start to end, kills green, wipes red, loot purple (tooltips)
--   left:    what happened, in order (kills, wipes, drops, who got what and how, DKP, who came and left)
--   right:   the loot: item, who got it, how (DKP, disenchanted, without the addon, not handed out)
--   bottom:  who was there
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local RA = {}
UI.RaidArchive = RA

local GAP = 8
local HEAD_H, BAR_H, PEOPLE_H = 64, 44, 54
local MARKS = 160

local function Gray(text) return "|cff9a917f" .. text .. "|r" end
local function RL() return ns.GameRaidLog end

local function Clock(ts) return date("%H:%M", ts) end
local function Day(ts) return date("%d.%m.%Y", ts) end
local function Length(secs)
  secs = math.max(0, math.floor(secs or 0))
  if secs >= 3600 then return ("%d:%02d h"):format(math.floor(secs / 3600), math.floor(secs % 3600 / 60)) end
  return ("%d:%02d"):format(math.floor(secs / 60), secs % 60)
end

-- items ---------------------------------------------------------------------------------------------------

local function ItemId(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or tonumber(link) end

local function Quality(id)
  local item = rawget(_G, "C_Item")
  local q = item and item.GetItemQualityByID and ns.Try(item.GetItemQualityByID, id)
  if ns.IsSecret(q) or type(q) ~= "number" then q = select(3, ns.Try(rawget(_G, "GetItemInfo"), id)) end
  return (not ns.IsSecret(q) and type(q) == "number") and q or nil
end

local function ItemText(id)
  if not id then return "?" end
  local name = ns.GameNews.ItemName(id) or ("item:" .. id)
  local q = Quality(id)
  local colors = rawget(_G, "ITEM_QUALITY_COLORS")
  local c = q and colors and colors[q]
  local hex = c and c.hex or "|cffa335ee"
  local icon = ns.GameNews.ItemIcon(id)
  return (icon and ("|T" .. icon .. ":14:14|t ") or "") .. hex .. "[" .. name .. "]|r"
end

local function Who(name)
  local m = name and ns.Roster.Find(name)
  return m and W.ClassName(name, m.classFile) or (name and name:match("^[^-]+") or "?")
end

-- one raid, worked out -----------------------------------------------------------------------------------
-- { rec, lines = { {t, text, kind} }, loot = { {t, id, who, how} }, marks = { {t, kind, tip} }, kills, wipes }

local function Work(rec)
  local L = ns.L
  local st = rec.st or 0
  local out = { rec = rec, lines = {}, loot = {}, marks = {}, kills = 0, wipes = 0 }
  local function Line(t, text, kind) out.lines[#out.lines + 1] = { t = t, text = text, kind = kind } end
  local function Mark(t, kind, tip) out.marks[#out.marks + 1] = { t = t, kind = kind, tip = tip } end
  Line(0, "|cffffd100" .. L.RA_START .. "|r", "start")
  -- the DKP entries: loot with how it went, DKP given
  local given = {} -- "id:name key" -> times the ledger has it (the chat's loot line of it is not counted twice)
  for _, e in ipairs(RL().Entries(rec)) do
    local t = (e.ts or st) - st
    if e.k == "loot" then
      local id, who = ItemId(e.i), e.n and e.n[1]
      local how = e.h == "de" and L.RA_HOW_DE or e.h == "self" and L.RA_HOW_SELF
        or (e.a or 0) > 0 and L.RA_HOW_DKP:format(e.a) or L.RA_HOW_FREE
      out.loot[#out.loot + 1] = { t = t, id = id, who = who, how = how }
      if id and who then
        local key = id .. ":" .. ns.Names.Key(who)
        given[key] = (given[key] or 0) + 1
      end
      Line(t, L.RA_LINE_LOOT:format(Who(who), ItemText(id), how), "loot")
      Mark(t, "loot", Who(who) .. ": " .. ItemText(id))
    else
      local sign = (e.a or 0) >= 0 and "+" or ""
      Line(t, Gray(L.RA_LINE_DKP:format(sign .. (e.a or 0), #(e.n or {}), e.r or "")), "dkp")
    end
  end
  -- the recorded events
  local got, dropped = {}, {}
  for _, ev in ipairs(rec.e or {}) do
    local t, k, a, b = ev[1], ev[2], ev[3], ev[4]
    if k == "kill" then
      out.kills = out.kills + 1
      Line(t, L.RA_LINE_KILL:format(tostring(a), Length(b)), k)
      Mark(t, k, L.RA_LINE_KILL:format(tostring(a), Length(b)))
    elseif k == "wipe" then
      out.wipes = out.wipes + 1
      Line(t, L.RA_LINE_WIPE:format(tostring(a), Length(b)), k)
      Mark(t, k, L.RA_LINE_WIPE:format(tostring(a), Length(b)))
    elseif k == "drop" then
      dropped[#dropped + 1] = { t = t, id = tonumber(a) }
      Line(t, L.RA_LINE_DROP:format(ItemText(tonumber(a)), b ~= "" and b or L.RA_TRASH), k)
    elseif k == "get" then
      local id = tonumber(a)
      local key = id and (id .. ":" .. ns.Names.Key(b))
      if key and (given[key] or 0) > 0 then
        given[key] = given[key] - 1 -- (the loot master's hand-out: already listed with its DKP)
      else
        out.loot[#out.loot + 1] = { t = t, id = id, who = b, how = L.RA_HOW_DIRECT }
        Line(t, L.RA_LINE_GET:format(Who(b), ItemText(id)), k)
        Mark(t, "loot", Who(b) .. ": " .. ItemText(id))
      end
      if id then got[id] = (got[id] or 0) + 1 end
    elseif k == "join" then
      Line(t, Gray(L.RA_LINE_JOIN:format(Who(a))), k)
    elseif k == "leave" then
      Line(t, Gray(L.RA_LINE_LEAVE:format(Who(a))), k)
    end
  end
  -- drops nobody got (as far as the loot lines tell)
  for _, l in ipairs(out.loot) do if l.id and l.how ~= L.RA_HOW_DIRECT then got[l.id] = (got[l.id] or 0) + 1 end end
  for _, d in ipairs(dropped) do
    if d.id and (got[d.id] or 0) > 0 then
      got[d.id] = got[d.id] - 1
    elseif d.id then
      out.loot[#out.loot + 1] = { t = d.t, id = d.id, how = L.RA_HOW_OPEN }
    end
  end
  if rec.en then Line(rec.en - st, "|cffffd100" .. L.RA_END .. "|r", "end") end
  table.sort(out.lines, function(a, b) return a.t < b.t end)
  table.sort(out.loot, function(a, b) return a.t < b.t end)
  return out
end

-- the panel --------------------------------------------------------------------------------------------------

local function Build(view, left)
  local L = ns.L
  local panel = W.Box(view.Body)
  panel:SetPoint("TOPLEFT", left, "TOPRIGHT", GAP, 0)
  panel:SetPoint("BOTTOMRIGHT", view.Body, "BOTTOMRIGHT", 0, 0)
  panel:SetFrameLevel(view.Body:GetFrameLevel() + 30)
  panel:EnableMouse(true)
  panel:Hide()
  RA.panel = panel

  -- one raid ---------------------------------------------------------------------------------------
  local one = ns.CreateFrame("Frame", nil, panel)
  one:SetAllPoints()
  panel.One = one
  one.Name = W.EditBox(one, 260)
  one.Name:SetPoint("TOPLEFT", 12, -10)
  one.Name:SetMaxLetters(40)
  one.Name:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    if panel.rec then RL().Rename(panel.rec.id, self:GetText()) end
    RA.Refresh()
  end)
  one.Name:SetScript("OnEscapePressed", function(self) self:ClearFocus() RA.Refresh() end)
  W.Tooltip(one.Name, L.RA_NAME, L.RA_NAME_TIP)
  one.Title = W.Text(one, "GameFontNormalLarge")
  one.Title:SetPoint("TOPLEFT", 14, -12)
  one.Info = W.Text(one, "GameFontHighlightSmall")
  one.Info:SetPoint("TOPLEFT", 14, -40)
  one.Info:SetPoint("RIGHT", -12, 0)
  one.Info:SetJustifyH("LEFT")
  one.Info:SetWordWrap(false)
  one.Delete = W.Button(one, "|cffff5a4a" .. L.RA_DELETE .. "|r", function()
    local rec = panel.rec
    if not rec then return end
    UI.Confirm(L.RA_DELETE_CONFIRM:format(rec.name or "?"), { run = function()
      RL().Delete(rec.id)
      RA.Show(view, "*")
    end }, L.RA_DELETE, true)
  end, 90, { small = true })
  one.Delete:SetPoint("TOPRIGHT", -10, -8)
  one.Csv = W.Button(one, L.EXPORT_BUTTON, function()
    local rec = panel.rec
    if rec and UI.Export and UI.Export.Raid then
      UI.Export.Raid({ k = "raid", st = rec.st, ts = rec.en or ns.Now(), r = rec.name, n = rec.n, by = rec.by })
    end
  end, 60, { small = true })
  one.Csv:SetPoint("RIGHT", one.Delete, "LEFT", -6, 0)
  W.Tooltip(one.Csv, L.EXPORT_BUTTON, L.EXPORT_THIS_RAID)
  one.Back = W.Button(one, L.RA_ALL, function() RA.Show(view, "*") end, 110, { small = true })
  one.Back:SetPoint("RIGHT", one.Csv, "LEFT", -6, 0)

  -- the time line
  local bar = ns.CreateFrame("Frame", nil, one)
  bar:SetPoint("TOPLEFT", 14, -HEAD_H)
  bar:SetPoint("TOPRIGHT", -14, -HEAD_H)
  bar:SetHeight(BAR_H - 14)
  one.Bar = bar
  bar.Line = bar:CreateTexture(nil, "BACKGROUND")
  bar.Line:SetPoint("LEFT", 0, 4)
  bar.Line:SetPoint("RIGHT", 0, 4)
  bar.Line:SetHeight(4)
  bar.Line:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.5)
  bar.From = W.Text(bar, "GameFontDisableSmall")
  bar.From:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, 6)
  bar.To = W.Text(bar, "GameFontDisableSmall")
  bar.To:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, 6)
  bar.marks = {}
  bar:SetScript("OnSizeChanged", function() if panel:IsVisible() then RA.Refresh() end end)
  for i = 1, MARKS do
    local m = ns.CreateFrame("Frame", nil, bar)
    m:SetSize(8, 16)
    m.Tex = m:CreateTexture(nil, "ARTWORK")
    m.Tex:SetPoint("CENTER")
    m:EnableMouse(true)
    m:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.time or "")
      GameTooltip:AddLine(self.tip or "", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    m:Hide()
    bar.marks[i] = m
  end

  -- what happened, the loot
  local top = -(HEAD_H + BAR_H)
  one.LinesTitle = W.Text(one, "GameFontNormal", L.RA_LINES)
  one.LinesTitle:SetPoint("TOPLEFT", 14, top)
  one.LootTitle = W.Text(one, "GameFontNormal", L.RA_LOOT)
  local linesBox = ns.CreateFrame("Frame", nil, one)
  linesBox:SetPoint("TOPLEFT", 8, top - 18)
  linesBox:SetPoint("BOTTOMRIGHT", one, "BOTTOM", -GAP / 2, PEOPLE_H)
  local lootBox = ns.CreateFrame("Frame", nil, one)
  lootBox:SetPoint("TOPLEFT", one, "TOP", GAP / 2, top - 18)
  lootBox:SetPoint("BOTTOMRIGHT", -8, PEOPLE_H)
  one.LootTitle:SetPoint("BOTTOMLEFT", lootBox, "TOPLEFT", 6, 4)
  one.Lines = W.ScrollList(linesBox, 18, function(row)
    row.Time = W.Text(row, "GameFontDisableSmall")
    row.Time:SetPoint("LEFT", 4, 0)
    row.Time:SetWidth(40)
    row.Time:SetJustifyH("LEFT")
    row.Text = W.Text(row, "GameFontHighlightSmall")
    row.Text:SetPoint("LEFT", 46, 0)
    row.Text:SetPoint("RIGHT", -4, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)
  end, function(row, item)
    row.Time:SetText(Clock((panel.rec.st or 0) + item.t))
    row.Text:SetText(item.text)
  end)
  one.Lines:Place(0, 0, 0, 0)
  one.Loot = W.ScrollList(lootBox, 20, function(row)
    row:EnableMouse(true)
    row.Item = W.Text(row, "GameFontHighlightSmall")
    row.Item:SetPoint("LEFT", 4, 0)
    row.Item:SetPoint("RIGHT", row, "CENTER", 10, 0)
    row.Item:SetJustifyH("LEFT")
    row.Item:SetWordWrap(false)
    row.Who = W.Text(row, "GameFontHighlightSmall")
    row.Who:SetPoint("LEFT", row, "CENTER", 16, 0)
    row.Who:SetWidth(90)
    row.Who:SetJustifyH("LEFT")
    row.Who:SetWordWrap(false)
    row.How = W.Text(row, "GameFontDisableSmall")
    row.How:SetPoint("LEFT", row.Who, "RIGHT", 4, 0)
    row.How:SetPoint("RIGHT", -4, 0)
    row.How:SetJustifyH("LEFT")
    row.How:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
      if not self.id then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. self.id)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.id = item.id
    row.Item:SetText(ItemText(item.id))
    row.Who:SetText(item.who and Who(item.who) or Gray("–"))
    row.How:SetText(item.how or "")
  end)
  one.Loot:Place(0, 0, 0, 0)
  one.LootEmpty = W.Text(lootBox, "GameFontDisableSmall", L.RA_NO_LOOT)
  one.LootEmpty:SetPoint("TOPLEFT", 6, -4)
  one.People = W.Text(one, "GameFontHighlightSmall")
  one.People:SetPoint("BOTTOMLEFT", 14, 8)
  one.People:SetPoint("RIGHT", -14, 0)
  one.People:SetHeight(PEOPLE_H - 14)
  one.People:SetJustifyH("LEFT")
  one.People:SetJustifyV("TOP")
  one.People:SetWordWrap(true)

  -- all raids (the history) ---------------------------------------------------------------------------
  local all = ns.CreateFrame("Frame", nil, panel)
  all:SetAllPoints()
  panel.All = all
  all.Title = W.Text(all, "GameFontNormalLarge", L.RA_TITLE)
  all.Title:SetPoint("TOPLEFT", 14, -12)
  all.Hint = W.Text(all, "GameFontDisableSmall", L.RA_HINT)
  all.Hint:SetPoint("TOPLEFT", 14, -36)
  all.Hint:SetPoint("RIGHT", -14, 0)
  all.Hint:SetJustifyH("LEFT")
  all.Hint:SetWordWrap(true)
  panel.filter, panel.since = nil, 0
  all.Filter = W.MenuButton(all, L.RA_FILTER_ALL, function()
    local items = { { text = L.RA_FILTER, isTitle = true },
      { text = L.RA_FILTER_ALL, checked = panel.filter == nil, onClick = function() panel.filter = nil RA.Refresh() end } }
    local names, seen = {}, {}
    for _, rec in ipairs(RL().List()) do
      if rec.name and not seen[rec.name] then seen[rec.name] = true names[#names + 1] = rec.name end
    end
    table.sort(names)
    for _, name in ipairs(names) do
      items[#items + 1] = { text = name, checked = panel.filter == name, onClick = function() panel.filter = name RA.Refresh() end }
    end
    return items
  end, 180, 260)
  all.Filter:SetPoint("TOPRIGHT", -10, -8)
  all.Since = W.Segmented(all, {
    { value = 28, text = L.RA_SINCE_4W }, { value = 91, text = L.RA_SINCE_3M }, { value = 0, text = L.RA_SINCE_ALL },
  }, function(value) panel.since = value RA.Refresh() end)
  all.Since:SetPoint("RIGHT", all.Filter, "LEFT", -8, 0)
  local listTop = -64
  all.RaidsTitle = W.Text(all, "GameFontNormal", L.RA_RAIDS)
  all.RaidsTitle:SetPoint("TOPLEFT", 14, listTop)
  all.PlayersTitle = W.Text(all, "GameFontNormal", L.RA_PLAYERS)
  local raidsBox = ns.CreateFrame("Frame", nil, all)
  raidsBox:SetPoint("TOPLEFT", 8, listTop - 18)
  raidsBox:SetPoint("BOTTOMRIGHT", all, "BOTTOM", 80, 8)
  local playersBox = ns.CreateFrame("Frame", nil, all)
  playersBox:SetPoint("TOPLEFT", all, "TOP", 80 + GAP, listTop - 18)
  playersBox:SetPoint("BOTTOMRIGHT", -8, 8)
  all.PlayersTitle:SetPoint("BOTTOMLEFT", playersBox, "TOPLEFT", 6, 4)
  all.Raids = W.ScrollList(raidsBox, 20, function(row)
    row:EnableMouse(true)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(1, 1, 1, 0.04)
    row.Text = W.Text(row, "GameFontHighlightSmall")
    row.Text:SetPoint("LEFT", 4, 0)
    row.Text:SetPoint("RIGHT", -4, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)
    row:SetScript("OnMouseUp", function(self) if self.rec then RA.Show(view, self.rec.id) end end)
  end, function(row, item)
    row.rec = item.rec
    row.Hl:SetShown(item.index % 2 == 0)
    row.Text:SetText(item.text)
  end)
  all.Raids:Place(0, 0, 0, 0)
  all.Empty = W.Text(raidsBox, "GameFontDisableSmall", L.RA_EMPTY)
  all.Empty:SetPoint("TOPLEFT", 6, -4)
  all.Empty:SetPoint("RIGHT", -6, 0)
  all.Empty:SetJustifyH("LEFT")
  all.Empty:SetWordWrap(true)
  all.Players = W.ScrollList(playersBox, 20, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(120)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Count = W.Text(row, "GameFontHighlightSmall")
    row.Count:SetPoint("LEFT", row.Name, "RIGHT", 4, 0)
    row.Count:SetPoint("RIGHT", -4, 0)
    row.Count:SetJustifyH("LEFT")
    row.Count:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
      local p = self.p
      if not p then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText(Who(p.name))
      GameTooltip:AddLine(L.RA_PLAYER_TIP:format(p.raids, p.items), 0.8, 0.8, 0.8)
      for i, l in ipairs(p.list) do
        if i > 15 then GameTooltip:AddLine("…", 0.6, 0.6, 0.6) break end
        GameTooltip:AddDoubleLine(ItemText(l.id), Gray(Day(l.ts) .. "  " .. (l.how or "")), 1, 1, 1, 1, 1, 1)
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.p = item
    row.Name:SetText(Who(item.name))
    row.Count:SetText(L.RA_PLAYER_ROW:format(item.items, item.raids))
  end)
  all.Players:Place(0, 0, 0, 0)

  -- items the client did not know yet: drawn again once it has them
  local pending = false
  local ev = ns.CreateFrame("Frame")
  ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  ev:SetScript("OnEvent", function()
    if pending or not panel:IsVisible() then return end
    pending = true
    C_Timer.After(0.5, function() pending = false RA.Refresh() end)
  end)
  ns.On("RAIDLOG", function() if panel:IsVisible() then RA.Refresh() end end)
end

local function FillOne(rec)
  local L = ns.L
  local panel = RA.panel
  local one = panel.One
  local can = ns.GameDKP.CanEdit()
  local w = Work(rec)
  local running = not rec.en
  local length = (rec.en or ns.Now()) - (rec.st or 0)
  one.Name:SetShown(can)
  one.Title:SetShown(not can)
  if can and not one.Name:HasFocus() then one.Name:SetText(rec.name or "") end
  one.Title:SetText(rec.name or "?")
  one.Delete:SetShown(can and not running)
  local items = 0
  for _, l in ipairs(w.loot) do if l.who then items = items + 1 end end
  local info = L.RA_INFO:format(Day(rec.st), Clock(rec.st), running and L.RA_RUNNING or Clock(rec.en), Length(length),
    w.kills, w.wipes, items, #(rec.n or {}))
  if running then info = "|cff40e040" .. info .. "|r" end
  one.Info:SetText(info)
  -- the marks on the line
  local bar = one.Bar
  local width = math.max(1, (bar:GetWidth() or 1) - 8)
  bar.From:SetText(Clock(rec.st))
  bar.To:SetText(running and L.RA_RUNNING or Clock(rec.en))
  local colors = { kill = { 0.25, 0.9, 0.25 }, wipe = { 1, 0.3, 0.25 }, loot = { 0.64, 0.21, 0.93 } }
  for i, m in ipairs(bar.marks) do
    local mark = w.marks[i]
    m:SetShown(mark ~= nil)
    if mark then
      local c = colors[mark.kind] or colors.loot
      local big = mark.kind ~= "loot"
      m.Tex:SetSize(big and 4 or 6, big and 16 or 6)
      m.Tex:SetColorTexture(c[1], c[2], c[3], 1)
      m:ClearAllPoints()
      m:SetPoint("CENTER", bar, "LEFT", 4 + width * math.min(1, mark.t / math.max(1, length)), big and 4 or -8)
      m:SetFrameLevel(bar:GetFrameLevel() + (big and 2 or 1))
      m.time, m.tip = Clock((rec.st or 0) + mark.t), mark.tip
    end
  end
  one.Lines:SetItems(w.lines)
  one.Loot:SetItems(w.loot)
  one.LootEmpty:SetShown(#w.loot == 0)
  local names = {}
  for _, name in ipairs(rec.n or {}) do names[#names + 1] = Who(name) end
  table.sort(names, function(a, b) return a:gsub("|c%x%x%x%x%x%x%x%x", "") < b:gsub("|c%x%x%x%x%x%x%x%x", "") end)
  one.People:SetText("|cffffd100" .. L.RA_PEOPLE:format(#names) .. "|r  " .. table.concat(names, ", "))
end

local function FillAll()
  local L = ns.L
  local panel = RA.panel
  local all = panel.All
  all.Filter:SetText(panel.filter or L.RA_FILTER_ALL)
  all.Since:SetValue(panel.since)
  local since = panel.since > 0 and ns.Now() - panel.since * 86400 or 0
  local rows, per, order = {}, {}, {}
  for _, rec in ipairs(RL().List()) do
    if (rec.st or 0) >= since and (not panel.filter or rec.name == panel.filter) then
      local w = Work(rec)
      local items = 0
      for _, l in ipairs(w.loot) do
        if l.who then
          items = items + 1
          local key = ns.Names.Key(l.who)
          local p = per[key]
          if not p then
            p = { name = l.who, items = 0, raids = 0, list = {}, seen = {} }
            per[key] = p
            order[#order + 1] = p
          end
          p.items = p.items + 1
          table.insert(p.list, 1, { id = l.id, ts = (rec.st or 0) + l.t, how = l.how })
        end
      end
      for _, name in ipairs(rec.n or {}) do
        local key = ns.Names.Key(name)
        local p = per[key]
        if not p then
          p = { name = name, items = 0, raids = 0, list = {}, seen = {} }
          per[key] = p
          order[#order + 1] = p
        end
        if not p.seen[rec.id] then p.seen[rec.id] = true p.raids = p.raids + 1 end
      end
      local length = (rec.en or ns.Now()) - (rec.st or 0)
      rows[#rows + 1] = { rec = rec, text = ("%s  %s  ·  %s  ·  %s  ·  %s"):format(Gray(Day(rec.st)), rec.name or "?",
        rec.en and Length(length) or ("|cff40e040" .. L.RA_RUNNING .. "|r"), L.RA_ROW_KILLS:format(w.kills, w.wipes),
        L.RA_ROW_ITEMS:format(items, #(rec.n or {}))) }
    end
  end
  for i, r in ipairs(rows) do r.index = i end
  table.sort(order, function(a, b)
    if a.items ~= b.items then return a.items > b.items end
    return a.name < b.name
  end)
  all.Raids:SetItems(rows)
  all.Empty:SetShown(#rows == 0)
  all.Players:SetItems(order)
end

-- the tab's hooks ------------------------------------------------------------------------------------------

-- Builds the panel (once, from UI/TabRoster.lua Build)
function RA.Attach(view, left)
  RA.view = view
  Build(view, left)
end

-- Shows a raid (its log id) or the history ("*"); nil: the panel goes and the groups show again
function RA.Show(view, what)
  view.log = what
  view:Refresh()
end

function RA.Refresh()
  local panel, view = RA.panel, RA.view
  if not panel or not view then return end
  local what = view.log
  local rec = what and what ~= "*" and RL().Get(what) or nil
  if what and what ~= "*" and not rec then what, view.log = "*", "*" end
  panel:SetShown(what ~= nil)
  if not what then return end
  panel.rec = rec
  panel.One:SetShown(rec ~= nil)
  panel.All:SetShown(rec == nil)
  if rec then FillOne(rec) else FillAll() end
end

-- The plans the list shows above the archive: those not put away
function RA.Visible(plans)
  local list = {}
  for _, p in ipairs(plans) do
    if not RL().Archived(p.id) then list[#list + 1] = p end
  end
  return list
end

-- The archive part of the list: the heading, the line-ups put away, the raids
function RA.ListItems(items, plans)
  local L = ns.L
  local logs = RL().List()
  local put = {}
  for _, p in ipairs(plans) do if RL().Archived(p.id) then put[#put + 1] = p end end
  items[#items + 1] = { head = L.RA_HEAD .. Gray("  (" .. #logs .. ")"), archive = true, s = {}, b = {} }
  for _, p in ipairs(put) do items[#items + 1] = p end
  for i, rec in ipairs(logs) do
    if i > 60 then break end
    items[#items + 1] = { log = rec, id = nil, s = {}, b = {} }
  end
end

-- A row of the archive part in the list: text, count
function RA.RowText(item)
  local rec = item.log
  local text = "  " .. Gray(date("%d.%m.", rec.st)) .. " " .. (rec.name or "?")
  if not rec.en then text = text .. " |cff40e040•|r" end
  local kills = 0
  for _, e in ipairs(rec.e or {}) do if e[2] == "kill" then kills = kills + 1 end end
  return text, kills > 0 and ("|cff40e040" .. kills .. "|r") or ""
end

-- The right-click menu of a line-up (officers): into the archive or back
function RA.PlanMenu(anchor, plan)
  local L = ns.L
  if not ns.GameDKP.CanEdit() or not plan or not plan.id then return end
  local archived = RL().Archived(plan.id)
  W.OpenMenu(anchor, { { text = plan.name, isTitle = true },
    { text = archived and L.RA_UNARCHIVE or L.RA_ARCHIVE, onClick = function()
      RL().SetArchived(plan.id, not archived)
      if RA.view then RA.view:Refresh() end
    end } }, 180)
end
