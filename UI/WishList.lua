-- The tab "wishlist": the general wish list (Game/WishList.lua). "My list": the own items, any item, in
-- their order, with a note; what was got is marked and stays. "Guild": every list, by item (how many want it)
-- or by player. Items as everywhere: shift-click links, ctrl-click tries on.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local WLU = {}
UI.WishList = WLU

local function H() return UI.LootWish.H end
local function GW() return ns.GameWishList end
local function Gray(text) return "|cff9a917f" .. text .. "|r" end

local function Say(ok, why)
  if ok or not why then return end
  ns.Print(ns.L["WL_ERR_" .. tostring(why):upper()] or tostring(why))
end

local function ItemOf(text)
  text = text or ""
  return text:match("|H(item:[%d:%-]+)|h") or ns.MarketItems.Resolve(text) or text
end

-- where an item drops, as far as the loot lists know: "Raid · Boss" or ""
local function Where(id)
  local raidKey, boss = ns.LootTables.Where(id)
  local raid = raidKey and ns.LootTables.Raid(raidKey)
  return raid and (ns.LootTables.IconText(raidKey, 14) .. raid.name .. " · " .. boss) or ""
end

-- the level (BiS, upgrade, nice to have) as a short colored word, "" for none
local function Level(level) return GW().LevelText(level) end

local function GotText(ts)
  return "|cff4ce64c" .. ns.L.WL_GOT:format(date("%d.%m.%y", ts)) .. "|r"
end

-- an item row: rank, icon, link and a second line (note, where it drops)
local function ItemRow(row, withButtons)
  local h = H()
  row:EnableMouse(true)
  row.Sel = row:CreateTexture(nil, "BACKGROUND")
  row.Sel:SetAllPoints()
  row.Sel:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.14)
  row.Sel:Hide()
  row.Rank = W.Text(row, "GameFontNormal")
  row.Rank:SetPoint("LEFT", 4, 0)
  row.Rank:SetWidth(24)
  row.Rank:SetJustifyH("RIGHT")
  row.Icon = W.Icon(row, 22)
  row.Icon.Border:SetPoint("LEFT", 32, 0)
  row.Link = W.Text(row, "GameFontHighlightSmall")
  row.Link:SetPoint("TOPLEFT", 60, -3)
  row.Link:SetPoint("RIGHT", withButtons and -84 or -8, 0)
  row.Link:SetWordWrap(false)
  row.Sub = W.Text(row, "GameFontDisableSmall")
  row.Sub:SetPoint("BOTTOMLEFT", 60, 3)
  row.Sub:SetPoint("RIGHT", withButtons and -84 or -8, 0)
  row.Sub:SetWordWrap(false)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return h
end

-- my list's right side, "Loot lists": the loot council's drop tables (Core/LootTables.lua) by raid and boss,
-- trash too, filtered by type and name; a click puts an item on the list or takes it off, dragging it over
-- sorts it in where it is dropped. With Forever Leveling: its gains per spec line, as in the loot lists.
local function BuildDrops(v, frame, view)
  local L = ns.L
  local h = H()
  local d = {}
  v.drops = d
  local function Raid()
    local key = ns.Settings().wishRaid
    return ns.LootTables.Raid(key) or ns.LootTables.RAIDS[2] or ns.LootTables.RAIDS[1]
  end
  d.Raid = UI.LootWish.RaidMenu(frame, function(value)
    ns.Settings().wishRaid = value
    h.SetType(nil)
    view:Refresh()
  end)
  d.Raid:SetPoint("TOPLEFT", 8, -2)
  d.Type = W.MenuButton(frame, "", function()
    return h.TypeMenu(Raid(), function(filter)
      h.SetType(filter)
      view:Refresh()
    end)
  end, 110, 180)
  d.Type:SetPoint("TOPLEFT", 8, -30)
  W.Tooltip(d.Type, L.LW_TYPE, L.LW_TYPE_TIP)
  -- the council's priorities: the raid's items where the player's class (and tree) is on the list of one of
  -- the player's rosters, the best place first; one or all onto the wish list
  d.Take = W.MenuButton(frame, L.LW_TAKE, function()
    local LW = ns.GameLW
    local items = { { text = L.WL_TAKE_PRIO_TITLE, isTitle = true } }
    if not LW or not LW.SeesPrio() then
      items[2] = { text = Gray(L.LW_PRIO_HIDDEN), disabled = true }
      return items
    end
    local me = ns.PlayerName()
    local rosters = LW.RostersOf(me)
    local best, order = {}, {}
    for _, boss in ipairs(Raid().bosses) do
      for _, id in ipairs(boss.items) do
        for _, r in ipairs(rosters) do
          local p = LW.Prio(r.k, id)
          local place = p and LW.PrioRank(p, me)
          if place and (not best[id] or place < best[id]) then
            if not best[id] then order[#order + 1] = id end
            best[id] = place
          end
        end
      end
    end
    local list = {}
    for i, id in ipairs(order) do list[i] = { id = id, place = best[id], n = i } end
    table.sort(list, function(a, b)
      if a.place ~= b.place then return a.place < b.place end
      return a.n < b.n
    end)
    local mine = {}
    for _, e in ipairs(GW().List(me)) do mine[e.id] = true end
    local missing = {}
    for _, e in ipairs(list) do if not mine[e.id] then missing[#missing + 1] = e end end
    if #missing > 1 then
      items[#items + 1] = { text = L.LW_FROM_GENERAL_ALL:format(#missing), onClick = function()
        -- (BiS for a first place, else upgrade)
        local add = {}
        for _, e in ipairs(missing) do add[#add + 1] = { e.id, e.place == 1 and 1 or 2 } end
        Say(GW().AddMany(add))
      end }
    end
    for _, e in ipairs(list) do
      local id, place = e.id, e.place
      items[#items + 1] = { text = ns.GameSR.Link(id) .. Gray("  " .. L.LW_PRIO_N:format(place)), checked = mine[id] == true,
        disabled = mine[id] == true, onClick = function() Say(GW().Add(id, nil, nil, place == 1 and 1 or 2)) end }
    end
    if #list == 0 then items[#items + 1] = { text = Gray(L.LW_FROM_PRIO_NONE), disabled = true } end
    return items
  end, 100, 320)
  d.Take:SetPoint("LEFT", d.Type, "RIGHT", 8, 0)
  W.Tooltip(d.Take, L.LW_TAKE, L.WL_TAKE_PRIO_TIP)
  d.Search = W.EditBox(frame, 140)
  d.Search:SetPoint("TOPRIGHT", -10, -32)
  d.Search.Hint = W.Text(d.Search, "GameFontDisableSmall", L.LW_SEARCH)
  d.Search.Hint:SetPoint("LEFT", 2, 0)
  d.Search:HookScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    view:Refresh()
  end)

  local pull -- an item dragged over to the list
  local function Toggle(id)
    local have = GW().Has(ns.PlayerName(), id)
    if have then Say(GW().Remove(id)) else Say(GW().Add(id)) end
  end
  d.List = W.ScrollList(frame, 22, function(row)
    row:EnableMouse(true)
    row:RegisterForDrag("LeftButton")
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(0.5, 0.75, 1, 0.12)
    row.Boss = W.Text(row, "GameFontNormal")
    row.Boss:SetPoint("LEFT", 6, 0)
    row.Icon = W.Icon(row, 16)
    row.Icon.Border:SetPoint("LEFT", 8, 0)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 30, 0)
    row.Link:SetPoint("RIGHT", -90, 0)
    row.Link:SetWordWrap(false)
    row.Info = W.Text(row, "GameFontHighlightSmall")
    row.Info:SetPoint("RIGHT", -6, 0)
    row.Info:SetWidth(84)
    row.Info:SetJustifyH("RIGHT")
    row.Info:SetWordWrap(false)
    row.Gains = {}
    for i = 1, h.GAIN_COLS do
      local cell = W.Text(row, "GameFontHighlightSmall")
      cell:SetWidth(h.GAIN_W - 4)
      cell:SetJustifyH("RIGHT")
      cell:SetWordWrap(false)
      row.Gains[i] = cell
    end
    row:SetScript("OnMouseUp", function(self, button)
      if not self.id or UI.LootWish.ItemClick(self.id) then return end
      if button == "LeftButton" then Toggle(self.id) end
    end)
    row:SetScript("OnDragStart", function(self)
      if not self.id then return end
      pull = self.id
      self:SetAlpha(0.45)
    end)
    row:SetScript("OnDragStop", function(self)
      self:SetAlpha(1)
      local id = pull
      pull = nil
      if not id or not v.List:IsMouseOver() then return end
      local to = h.RowUnderMouse(v.List)
      local have = GW().Has(ns.PlayerName(), id)
      if have then
        if to and to ~= have.pos then Say(GW().Move(have.pos, to)) end
      else
        Say(GW().Add(id, nil, to))
      end
    end)
    row:SetScript("OnEnter", function(self)
      if not self.id then return end
      local lines = {}
      local others = 0
      for _, w in ipairs(GW().Wishers(self.id)) do if not w.got then others = others + 1 end end
      if others > 0 then lines[#lines + 1] = Gray(L.WL_IN_GUILD:format(others)) end
      lines[#lines + 1] = Gray(L.WL_DROPS_TIP)
      h.ItemTip(self, self.id, lines)
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, e)
    row.id = e.id
    if not e.id then
      row.Hl:Hide()
      row.Icon.Border:Hide()
      row.Link:SetText("")
      row.Info:SetText("")
      row.Boss:SetText(e.boss)
      for _, cell in ipairs(row.Gains) do cell:Hide() end
      return
    end
    row.Boss:SetText("")
    row.Icon.Border:Show()
    row.Icon:SetTexture(h.Icon(e.id))
    row.Link:SetText(ns.GameSR.Link(e.id))
    local have = d.ranks[e.id]
    row.Hl:SetShown(have ~= nil)
    local others = 0
    for _, w in ipairs(GW().Wishers(e.id)) do
      if not w.got and not ns.Names.Same(w.name, ns.PlayerName()) then others = others + 1 end
    end
    row.Info:SetText((have and ("|cff7fbfff#" .. have .. "|r") or "") .. (others > 0 and Gray("  +" .. others) or ""))
    for i, cell in ipairs(row.Gains) do
      local line = d.lines[i]
      cell:SetShown(line ~= nil)
      if line then
        cell:ClearAllPoints()
        cell:SetPoint("RIGHT", -(90 + (#d.lines - i) * h.GAIN_W), 0)
        cell:SetText(h.GainText(e.id, line.n))
      end
    end
    row.Link:SetPoint("RIGHT", -(90 + #d.lines * h.GAIN_W), 0)
  end)
  d.GainHeads = {}
  for i = 1, h.GAIN_COLS do
    local head = W.Text(frame, "GameFontDisableSmall")
    head:SetWidth(h.GAIN_W - 2)
    head:SetJustifyH("RIGHT")
    head:SetWordWrap(false)
    d.GainHeads[i] = head
  end

  function d.Refresh()
    local raid = Raid()
    d.Raid:SetValue(raid.key)
    d.Type:SetText(h.TypeText())
    d.ranks = {}
    for _, e in ipairs(GW().List(ns.PlayerName())) do d.ranks[e.id] = e.rank end
    d.lines = h.SpecLines()
    d.List:Place(4, #d.lines > 0 and -76 or -58, -4, 4)
    for i, head in ipairs(d.GainHeads) do
      local line = d.lines[i]
      head:SetShown(line ~= nil)
      if line then
        head:ClearAllPoints()
        head:SetPoint("BOTTOMRIGHT", d.List, "TOPRIGHT", -(90 + (#d.lines - i) * h.GAIN_W), 2)
        head:SetText((line.icon and ("|T" .. line.icon .. ":14:14|t ") or "") .. line.name)
      end
    end
    d.List:SetItems(h.LootRows(raid, d.Search:GetText()))
  end
end

-- my list --------------------------------------------------------------------------------------------------

-- the own list grouped by raid (in the loot lists' order, the items of no raid last): a head per raid,
-- each entry with the list places (pos) of its neighbours in the same raid (prev, next)
local function Grouped(list)
  local groups, order = {}, {}
  for _, raid in ipairs(ns.LootTables.RAIDS) do order[#order + 1] = raid.key end
  order[#order + 1] = "other"
  for _, e in ipairs(list) do
    local key = ns.LootTables.Where(e.id) or "other"
    groups[key] = groups[key] or {}
    table.insert(groups[key], e)
  end
  local out = {}
  for _, key in ipairs(order) do
    local g = groups[key]
    if g then
      out[#out + 1] = { head = key, n = #g }
      for i, e in ipairs(g) do
        e.prev = g[i - 1] and g[i - 1].pos or nil
        e.next = g[i + 1] and g[i + 1].pos or nil
        out[#out + 1] = e
      end
    end
  end
  return out
end

-- a raid's head in a grouped list (Grouped): AddHead on creating the row, ShowHead on filling it (true
-- when the row is a head)
local function AddHead(row)
  row.Head = W.Text(row, "GameFontNormal")
  row.Head:SetPoint("BOTTOMLEFT", 6, 4)
  row.Head:SetPoint("RIGHT", -8, 0)
  row.Head:SetJustifyH("LEFT")
  row.HeadLine = row:CreateTexture(nil, "ARTWORK")
  row.HeadLine:SetColorTexture(1, 0.82, 0, 0.25)
  row.HeadLine:SetHeight(1)
  row.HeadLine:SetPoint("BOTTOMLEFT", 4, 1)
  row.HeadLine:SetPoint("BOTTOMRIGHT", -4, 1)
end
local function ShowHead(row, e)
  local head = e.head ~= nil
  row.Head:SetShown(head)
  row.HeadLine:SetShown(head)
  for _, part in ipairs({ row.Rank, row.Icon.Border, row.Link, row.Sub, row.Count }) do part:SetShown(not head) end
  if not head then return false end
  row.Sel:Hide()
  local raid = ns.LootTables.Raid(e.head)
  row.Head:SetText((raid and (ns.LootTables.IconText(e.head) .. raid.name) or ns.L.WL_OTHER_ITEMS) .. Gray("  (" .. e.n .. ")"))
  return true
end

local function BuildMine(body, view)
  local L = ns.L
  local h = H()
  local frame = ns.CreateFrame("Frame", nil, body)
  frame:SetAllPoints()
  local v = { frame = frame }
  local left = h.Pane(frame, "left", 0.44, 0)
  local right = h.Pane(frame, "right", 0.44, 0)

  v.Title = W.Text(left, "GameFontNormal", L.WL_MINE_TITLE)
  v.Title:SetPoint("TOPLEFT", 8, -6)
  v.Count = W.Text(left, "GameFontDisableSmall")
  v.Count:SetPoint("LEFT", v.Title, "RIGHT", 8, 0)

  -- adding: shift-click an item into the box, or type its name (suggestions)
  v.AddBox = W.EditBox(left, 240)
  v.AddBox:SetPoint("TOPLEFT", 10, -28)
  v.AddBox.Hint = W.Text(v.AddBox, "GameFontDisableSmall", L.WL_ADD_HINT)
  v.AddBox.Hint:SetPoint("LEFT", 2, 0)
  v.AddBox:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  local function AddNow()
    local text = v.AddBox:GetText() or ""
    if text == "" then return end
    local ok, why = GW().Add(ItemOf(text))
    Say(ok, why)
    if ok then
      v.AddBox:SetText("")
      v.AddBox:ClearFocus()
    end
  end
  v.Drop = UI.Market.Suggestions(left, v.AddBox, function(text) return ns.MarketItems.SuggestLoot(text, 8) end,
    function(e)
      v.AddBox:SetText(ns.GameSR.Link(e.id))
      v.AddBox:SetFocus()
    end)
  v.AddBox:HookScript("OnTextChanged", function(self, userInput)
    if userInput then v.Drop:Update(self:GetText() or "", true) else v.Drop:Hide() end
  end)
  v.AddBox:SetScript("OnEnterPressed", function() if not v.Drop:Take() then AddNow() end end)
  v.Add = W.Button(left, L.WL_ADD, AddNow, 80, { small = true })
  v.Add:SetPoint("LEFT", v.AddBox, "RIGHT", 8, 0)
  -- a shift-click on an item anywhere goes into the box while it has the focus
  hooksecurefunc("ChatEdit_InsertLink", function(link)
    if v.AddBox:IsVisible() and v.AddBox:HasFocus() and type(link) == "string" and link:find("|Hitem:", 1, true) then
      v.AddBox:SetText(link)
    end
  end)

  v.List = W.ScrollList(left, 32, function(row)
    ItemRow(row, true)
    -- a raid's head (the list is grouped by raid; the places count in the raid)
    row.Head = W.Text(row, "GameFontNormal")
    row.Head:SetPoint("BOTTOMLEFT", 6, 4)
    row.Head:SetPoint("RIGHT", -8, 0)
    row.Head:SetJustifyH("LEFT")
    row.HeadLine = row:CreateTexture(nil, "ARTWORK")
    row.HeadLine:SetColorTexture(1, 0.82, 0, 0.25)
    row.HeadLine:SetHeight(1)
    row.HeadLine:SetPoint("BOTTOMLEFT", 4, 1)
    row.HeadLine:SetPoint("BOTTOMRIGHT", -4, 1)
    -- up and down: past the next one of the same raid
    h.RowButtons(row, function(self) if self.e.prev then Say(GW().Move(self.index, self.e.prev)) end end,
      function(self) if self.e.next then Say(GW().Move(self.index, self.e.next)) end end,
      function(self) Say(GW().Remove(self.id)) end)
    row:SetScript("OnEnter", function(self)
      if h.Dragging() or not self.id then return end
      local e = self.e
      local lines = { Gray(L.WL_ROW_TIP) }
      if e and e.note then table.insert(lines, 1, "|cffffd100" .. e.note .. "|r") end
      h.ItemTip(self, self.id, lines)
    end)
    row:SetScript("OnMouseUp", function(self, button)
      if not self.id or UI.LootWish.ItemClick(self.id) then return end
      if button == "RightButton" then
        local e = self.e
        W.OpenMenu(self, {
          { text = ns.GameSR.Link(self.id), isTitle = true },
          { text = e.got and L.WL_UNGOT or L.WL_SET_GOT, onClick = function() Say(GW().SetGot(self.id, not e.got)) end },
          { text = L.WL_EDIT_NOTE, onClick = function()
            v.sel = self.id
            view:Refresh()
            v.Note:SetFocus()
          end },
          { text = L.WL_LEVEL, isTitle = true },
          { text = Level(1), checked = e.level == 1, onClick = function() Say(GW().SetLevel(self.id, 1)) end },
          { text = Level(2), checked = e.level == 2, onClick = function() Say(GW().SetLevel(self.id, 2)) end },
          { text = Level(3), checked = e.level == 3, onClick = function() Say(GW().SetLevel(self.id, 3)) end },
          { text = Gray(L.WL_LVL_NONE), checked = not e.level, onClick = function() Say(GW().SetLevel(self.id, nil)) end },
          { text = L.WL_REMOVE, onClick = function() Say(GW().Remove(self.id)) end },
        }, 200)
        return
      end
      v.sel = self.id
      view:Refresh()
    end)
    h.Sortable(function() return v.List end, row, function(from, to) Say(GW().Move(from, to)) end)
  end, function(row, e)
    local head = e.head ~= nil
    row.Head:SetShown(head)
    row.HeadLine:SetShown(head)
    for _, part in ipairs({ row.Rank, row.Icon.Border, row.Link, row.Sub }) do part:SetShown(not head) end
    if head then
      row.index, row.id, row.e = nil, nil, nil
      row.Sel:Hide()
      h.ShowButtons(row, false)
      local raid = ns.LootTables.Raid(e.head)
      row.Head:SetText((raid and (ns.LootTables.IconText(e.head) .. raid.name) or L.WL_OTHER_ITEMS) .. Gray("  (" .. e.n .. ")"))
      return
    end
    -- (index: the place in the whole list, for moving; the number shown counts in the raid)
    row.index, row.id, row.e = e.pos, e.id, e
    row.Sel:SetShown(v.sel == e.id)
    row.Rank:SetText(e.rank .. ".")
    row.Icon:SetTexture(h.Icon(e.id))
    row.Icon:SetDesaturated(e.got ~= nil)
    row.Link:SetText(ns.GameSR.Link(e.id) .. (e.got and ("  " .. GotText(e.got)) or ""))
    local sub = {}
    if e.level then sub[#sub + 1] = Level(e.level) end
    if e.note then sub[#sub + 1] = "|cffffd100" .. e.note .. "|r" end
    local _, boss = ns.LootTables.Where(e.id)
    if boss then sub[#sub + 1] = boss end
    row.Sub:SetText(table.concat(sub, "  ·  "))
    h.ShowButtons(row, true, e.prev == nil, e.next == nil)
  end)
  v.List:Place(4, -58, -4, 4)
  v.Empty = W.Text(left, "GameFontDisableSmall", L.WL_MINE_EMPTY)
  v.Empty:SetPoint("TOPLEFT", 12, -66)
  v.Empty:SetPoint("RIGHT", -12, 0)
  v.Empty:SetJustifyH("LEFT")
  v.Empty:SetWordWrap(true)

  -- right: the item picked on top, the loot lists to add from below it
  local DETAIL_H = 196
  local detail = ns.CreateFrame("Frame", nil, right)
  detail:SetPoint("TOPLEFT", 0, 0)
  detail:SetPoint("RIGHT", 0, 0)
  detail:SetHeight(DETAIL_H)
  local line = right:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 0.82, 0, 0.25)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", 6, -DETAIL_H - 2)
  line:SetPoint("RIGHT", -6, 0)
  local drops = ns.CreateFrame("Frame", nil, right)
  drops:SetPoint("TOPLEFT", 0, -DETAIL_H - 6)
  drops:SetPoint("BOTTOMRIGHT", 0, 0)
  BuildDrops(v, drops, view)

  -- the item picked (note, got, who else wants it)
  v.DetailIcon = W.Icon(detail, 32)
  v.DetailIcon.Border:SetPoint("TOPLEFT", 10, -6)
  v.DetailLink = W.Text(detail, "GameFontHighlight")
  v.DetailLink:SetPoint("TOPLEFT", 50, -8)
  v.DetailLink:SetPoint("RIGHT", -8, 0)
  v.DetailLink:SetWordWrap(false)
  v.DetailWhere = W.Text(detail, "GameFontDisableSmall")
  v.DetailWhere:SetPoint("TOPLEFT", 50, -26)
  v.DetailWhere:SetPoint("RIGHT", -8, 0)
  v.DetailWhere:SetWordWrap(false)
  local area = ns.CreateFrame("Frame", nil, detail)
  area:SetPoint("TOPLEFT", 6, -2)
  area:SetPoint("RIGHT", -8, 0)
  area:SetHeight(40)
  area:EnableMouse(true)
  area:SetScript("OnEnter", function(self) H().ItemTip(self, v.sel) end)
  area:SetScript("OnLeave", function() GameTooltip:Hide() end)
  area:SetScript("OnMouseUp", function() if v.sel then UI.LootWish.ItemClick(v.sel) end end)
  v.NoteLabel = W.Text(detail, "GameFontNormalSmall", L.WL_NOTE)
  v.NoteLabel:SetPoint("TOPLEFT", 10, -52)
  v.Note = W.EditBox(detail, 200)
  v.Note:SetPoint("TOPLEFT", 60, -47)
  v.Note:SetPoint("RIGHT", -10, 0)
  v.Note:SetMaxLetters(GW().NOTE)
  W.Tooltip(v.Note, L.WL_NOTE, L.WL_NOTE_TIP)
  v.Note:SetScript("OnEnterPressed", function(self)
    if v.sel then Say(GW().SetNote(v.sel, self:GetText())) end
    self:ClearFocus()
  end)
  v.Note:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    view:Refresh()
  end)
  v.Got = W.Button(detail, L.WL_SET_GOT, function()
    local e = v.sel and GW().Has(ns.PlayerName(), v.sel)
    if e then Say(GW().SetGot(v.sel, not e.got)) end
  end, 150, { small = true })
  v.Got:SetPoint("TOPLEFT", 10, -100)
  -- how much the player wants it
  v.LevelLabel = W.Text(detail, "GameFontNormalSmall", L.WL_LEVEL)
  v.LevelLabel:SetPoint("TOPLEFT", 10, -78)
  v.Level = W.Segmented(detail, { { value = 1, text = L.WL_LVL_1 }, { value = 2, text = L.WL_LVL_2 },
    { value = 3, text = L.WL_LVL_3 }, { value = 0, text = L.WL_LVL_NONE } }, function(value)
    if v.sel then Say(GW().SetLevel(v.sel, value > 0 and value or nil)) end
  end)
  v.Level:SetPoint("TOPLEFT", 60, -72)
  W.Tooltip(v.Level, L.WL_LEVEL, L.WL_LEVEL_TIP)
  W.Tooltip(v.Got, L.WL_SET_GOT, L.WL_GOT_TIP)
  v.GotText = W.Text(detail, "GameFontHighlightSmall")
  v.GotText:SetPoint("LEFT", v.Got, "RIGHT", 10, 0)
  v.OthersTitle = W.Text(detail, "GameFontNormalSmall", L.WL_OTHERS)
  v.OthersTitle:SetPoint("TOPLEFT", 10, -128)
  v.Others = W.ScrollList(detail, 20, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 6, 0)
    row.Name:SetPoint("RIGHT", -6, 0)
    row.Name:SetWordWrap(false)
    row:SetScript("OnEnter", function(self)
      if not (self.w and self.w.note) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(H().Colored(self.w.name))
      GameTooltip:AddLine(self.w.note, 1, 0.82, 0, true)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, w)
    row.w = w
    row.Name:SetText(H().Colored(w.name) .. Gray("  #" .. w.rank) .. (w.level and ("  " .. Level(w.level)) or "") .. (w.got and ("  " .. GotText(w.got)) or "")
      .. (w.note and Gray("  " .. w.note) or ""))
  end)
  v.Others:Place(4, -142, -4, 0)
  v.OthersEmpty = W.Text(detail, "GameFontDisableSmall", L.WL_OTHERS_NONE)
  v.OthersEmpty:SetPoint("TOPLEFT", 14, -146)
  v.Pick = W.Text(detail, "GameFontDisableSmall", L.WL_PICK)
  v.Pick:SetPoint("TOPLEFT", 12, -12)
  v.Pick:SetPoint("RIGHT", -12, 0)
  v.Pick:SetJustifyH("LEFT")
  v.Pick:SetWordWrap(true)

  function v:Refresh()
    self.drops.Refresh()
    local list = GW().List(ns.PlayerName())
    self.count = #list
    local found = false
    for _, e in ipairs(list) do if e.id == self.sel then found = true end end
    if not found then self.sel = list[1] and list[1].id or nil end
    self.Count:SetText(Gray(L.WL_COUNT:format(#list, GW().MAX)))
    self.List:SetItems(Grouped(list))
    self.Empty:SetShown(#list == 0)
    local e = self.sel and GW().Has(ns.PlayerName(), self.sel)
    local shown = e ~= nil
    for _, part in ipairs({ self.DetailIcon.Border, self.DetailLink, self.DetailWhere, self.NoteLabel, self.Note, self.Got, self.LevelLabel, self.Level,
      self.GotText, self.OthersTitle, self.Others, area }) do part:SetShown(shown) end
    self.Pick:SetShown(not shown)
    self.OthersEmpty:Hide()
    if not shown then return end
    self.DetailIcon:SetTexture(H().Icon(e.id))
    self.DetailLink:SetText(ns.GameSR.Link(e.id))
    self.DetailWhere:SetText(Where(e.id))
    if not self.Note:HasFocus() then self.Note:SetText(e.note or "") end
    self.Got:SetText(e.got and L.WL_UNGOT or L.WL_SET_GOT)
    self.Level:SetValue(e.level or 0)
    self.GotText:SetText(e.got and GotText(e.got) or "")
    local others = {}
    for _, w in ipairs(GW().Wishers(e.id)) do
      if not ns.Names.Same(w.name, ns.PlayerName()) then others[#others + 1] = w end
    end
    self.Others:SetItems(others)
    self.OthersEmpty:SetShown(#others == 0)
  end
  return v
end

-- the guild ------------------------------------------------------------------------------------------------

local function BuildGuild(body, view)
  local L = ns.L
  local h = H()
  local frame = ns.CreateFrame("Frame", nil, body)
  frame:SetAllPoints()
  local v = { frame = frame, by = "items", open = true }
  local left = h.Pane(frame, "left", 0.5, 0)
  local right = h.Pane(frame, "right", 0.5, 0)

  v.By = W.Segmented(left, { { value = "items", text = L.WL_BY_ITEMS }, { value = "players", text = L.WL_BY_PLAYERS } },
    function(value)
      v.by = value
      v.sel = nil
      view:Refresh()
    end)
  v.By:SetPoint("TOPLEFT", 8, -4)
  v.Search = W.EditBox(left, 150)
  v.Search:SetPoint("TOPRIGHT", -10, -6)
  v.Search.Hint = W.Text(v.Search, "GameFontDisableSmall", L.WL_SEARCH)
  v.Search.Hint:SetPoint("LEFT", 2, 0)
  v.Search:HookScript("OnTextChanged", function(self)
    self.Hint:SetShown((self:GetText() or "") == "")
    view:Refresh()
  end)

  -- left: the items (most wanted first) or the players
  v.List = W.ScrollList(left, 32, function(row)
    ItemRow(row, false)
    row.Count = W.Text(row, "GameFontNormal")
    row.Count:SetPoint("RIGHT", -10, 0)
    AddHead(row)
    row.Link:SetPoint("RIGHT", -50, 0)
    row.Sub:SetPoint("RIGHT", -50, 0)
    row:SetScript("OnEnter", function(self)
      if self.id then h.ItemTip(self, self.id) end
    end)
    row:SetScript("OnMouseUp", function(self)
      if not self.key then return end
      if self.id and UI.LootWish.ItemClick(self.id) then return end
      v.sel = self.key
      view:Refresh()
    end)
  end, function(row, e, index)
    if ShowHead(row, e) then
      row.key, row.id = nil, nil
      return
    end
    row.key = e.key
    row.Sel:SetShown(v.sel == e.key)
    if e.id then
      row.id = e.id
      row.Rank:SetText((e.place or index) .. ".")
      row.Icon.Border:Show()
      row.Icon:SetDesaturated(false)
      row.Icon:SetTexture(h.Icon(e.id))
      row.Link:SetText(ns.GameSR.Link(e.id))
      local _, boss = ns.LootTables.Where(e.id)
      row.Sub:SetText((e.bis > 0 and (Level(1) .. " " .. e.bis .. (boss and "  ·  " or "")) or "") .. (boss or ""))
      row.Count:SetText(e.n .. (e.got > 0 and Gray(" +" .. e.got) or ""))
    else
      row.id = nil
      row.Rank:SetText("")
      row.Icon.Border:Hide()
      row.Link:SetText(h.Colored(e.name))
      row.Sub:SetText(L.WL_CHANGED:format(date("%d.%m.%y", e.ts)))
      row.Count:SetText(e.open .. Gray("/" .. e.n))
    end
  end)
  v.List:Place(4, -34, -4, 4)
  v.Empty = W.Text(left, "GameFontDisableSmall", L.WL_GUILD_EMPTY)
  v.Empty:SetPoint("TOPLEFT", 12, -42)

  -- right: who wants the item, or the player's list
  v.Title = W.Text(right, "GameFontNormal")
  v.Title:SetPoint("TOPLEFT", 8, -8)
  v.Title:SetPoint("RIGHT", -8, 0)
  v.Title:SetWordWrap(false)
  v.Detail = W.ScrollList(right, 32, function(row)
    ItemRow(row, false)
    AddHead(row)
    row:SetScript("OnEnter", function(self)
      local lines = {}
      if self.w and self.w.note then lines[1] = "|cffffd100" .. self.w.note .. "|r" end
      if self.id then h.ItemTip(self, self.id, lines) end
    end)
    row:SetScript("OnMouseUp", function(self)
      if self.id then UI.LootWish.ItemClick(self.id) end
    end)
  end, function(row, w)
    if ShowHead(row, w) then
      row.w, row.id = nil, nil
      return
    end
    row.w = w
    row.Sel:Hide()
    if v.by == "items" then
      row.id = v.sel
      row.Rank:SetText("#" .. w.rank)
      row.Icon.Border:Hide()
      row.Link:SetText(h.Colored(w.name) .. (w.level and ("  " .. Level(w.level)) or "") .. (w.got and ("  " .. GotText(w.got)) or ""))
      row.Sub:SetText((w.note and ("|cffffd100" .. w.note .. "|r  ·  ") or "") .. L.WL_SINCE:format(date("%d.%m.%y", w.added or 0)))
    else
      row.id = w.id
      row.Rank:SetText(w.rank .. ".")
      row.Icon.Border:Show()
      row.Icon:SetTexture(h.Icon(w.id))
      row.Icon:SetDesaturated(w.got ~= nil)
      row.Link:SetText(ns.GameSR.Link(w.id) .. (w.got and ("  " .. GotText(w.got)) or ""))
      local sub = {}
      if w.level then sub[#sub + 1] = Level(w.level) end
      if w.note then sub[#sub + 1] = "|cffffd100" .. w.note .. "|r" end
      local _, boss = ns.LootTables.Where(w.id)
      if boss then sub[#sub + 1] = boss end
      row.Sub:SetText(table.concat(sub, "  ·  "))
    end
  end)
  v.Detail:Place(4, -30, -4, 4)

  function v:Refresh()
    self.By:SetValue(self.by)
    local filter = (self.Search:GetText() or ""):lower()
    local list = {}
    if self.by == "items" then
      local seen = {}
      for _, it in ipairs(GW().Items()) do
        local raidKey = ns.LootTables.Where(it.id) or "other"
        seen[raidKey] = (seen[raidKey] or 0) + 1
        it.key, it.place = it.id, seen[raidKey]
        local text = h.Name(it.id):lower()
        if filter == "" or text:find(filter, 1, true) then list[#list + 1] = it end
      end
    else
      for _, p in ipairs(GW().Players()) do
        p.key = p.name
        if filter == "" or p.name:lower():find(filter, 1, true) then list[#list + 1] = p end
      end
    end
    local found = false
    for _, e in ipairs(list) do if e.key == self.sel then found = true end end
    if not found then self.sel = list[1] and list[1].key or nil end
    -- the items by raid (most wanted first, the places count in the raid)
    self.List:SetItems(self.by == "items" and Grouped(list) or list)
    self.Empty:SetShown(#list == 0)
    if not self.sel then
      self.Title:SetText("")
      self.Detail:SetItems({})
    elseif self.by == "items" then
      self.Title:SetText(ns.GameSR.Link(self.sel))
      self.Detail:SetItems(GW().Wishers(self.sel))
    else
      self.Title:SetText(L.WL_LIST_OF:format(h.Colored(self.sel)))
      self.Detail:SetItems(Grouped(GW().List(self.sel)))
    end
    view.Info:SetText(Gray(L.WL_GUILD_INFO:format(#GW().Players(), #GW().Items())))
  end
  return v
end

-- the tab --------------------------------------------------------------------------------------------------

local view
local function Build(panel)
  local L = ns.L
  view = { show = "mine" }
  local page = W.Page(panel)
  view.Show = page:Left(W.Segmented(page.Bar, { { value = "mine", text = L.WL_TAB_MINE }, { value = "guild", text = L.WL_TAB_GUILD } },
    function(value)
      view.show = value
      view:Refresh()
    end))
  view.Info = page:Fill(W.Text(page.Bar, "GameFontDisableSmall"))
  view.parts = { mine = BuildMine(page.Body, view), guild = BuildGuild(page.Body, view) }
  function view:Refresh()
    if not panel:IsVisible() then return end
    self.Show:SetValue(self.show)
    for key, part in pairs(self.parts) do part.frame:SetShown(key == self.show) end
    self.Info:SetText(self.show == "mine" and Gray(L.WL_MINE_INFO) or "")
    self.parts[self.show]:Refresh()
  end
  for _, event in ipairs({ "WISHLIST", "SOFTRES", "DKP" }) do ns.On(event, function() view:Refresh() end) end
  return view
end

-- opens the tab on an item (the officers' dashboard): the guild's view of it
function WLU.ShowItem(id)
  UI.SelectTab("wishlist")
  if not view then return end
  view.show = "guild"
  view.parts.guild.by = "items"
  view.parts.guild.sel = id
  view:Refresh()
end

UI.RegisterTab("wishlist", 10.35, "TAB_WISHLIST", Build)
