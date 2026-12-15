-- Loot council (Game/LootCouncil.lua): the windows and the tab.
--   UI.LootCouncil.Respond: everyone's answer to the items up (BiS, upgrade, small upgrade, off spec, pass,
--     a note); opens by itself when the loot master puts an item up.
--   UI.LootCouncil (Show/Toggle): the council's window: the items up, per item the answers with the item
--     worn, the attendance and the loot of the last weeks, the line-up and the votes; the loot master gives.
--   The tab "lootcouncil" (with the guild on loot council): the loot lists (UI/LootWish.lua) with their log of wishes, priorities and the loot given, the council.
-- /lc opens the council window for the council, the answer window for the others.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local LCW = {}
UI.LootCouncil = LCW

local function Gray(text) return "|cff9a917f" .. text .. "|r" end
local function Colored(name)
  local m = ns.GameDKP.Member(name) or ns.Roster.Find(name)
  return m and W.ClassName(m.name, m.classFile) or (tostring(name):match("^[^-]+"))
end
local function Say(ok, why)
  if ok or not why then return end
  local text = ns.L["LC_ERR_" .. tostring(why):upper()] or ns.L["RES_ERR_" .. tostring(why):upper()]
  ns.Print(text or tostring(why))
end
local function ItemTooltip(owner, link)
  if not link or not link:find("|H") then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink(link)
  GameTooltip:Show()
end
local function ItemIcon(link)
  local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
  local info = (C_Item and rawget(C_Item, "GetItemInfoInstant")) or rawget(_G, "GetItemInfoInstant")
  local icon = id and info and select(5, ns.Try(info, id))
  return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function Clock(seconds)
  seconds = math.max(0, math.floor(seconds or 0))
  return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- A movable window with a title and a close button
local function Window(name, width, height, key, x, y)
  local f = W.Box(UIParent, 0.06, 0.92)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetSize(width, height)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, px, py = self:GetPoint(1)
    ns.Settings()[key] = { point, relPoint, px, py }
  end)
  local saved = ns.Settings()[key]
  if type(saved) == "table" and saved[1] then
    f:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    f:SetPoint("CENTER", x or 0, y or 0)
  end
  local close = ns.CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  _G[name] = f
  tinsert(UISpecialFrames, name)
  f:HookScript("OnShow", function(self) self:Raise() end)
  f:Hide()
  return f
end

-- the answer window ------------------------------------------------------------------------------------

local RW = {}
LCW.Respond = RW
local rw
local rwSid -- the item shown

local function BuildRespond()
  local L = ns.L
  local LC = ns.GameLC
  rw = Window("UnbrokenGMLootCouncilAnswer", 400, 236, "lcAnswerPoint", 0, 160)
  -- closed with answers still missing: how to get it back
  rw:HookScript("OnHide", function() if LC.Unanswered()[1] then ns.Print(L.LC_REOPEN_HINT) end end)
  rw.Title = W.Text(rw, "GameFontNormalLarge", L.LC_TITLE)
  rw.Title:SetPoint("TOPLEFT", 12, -12)
  rw.Count = W.Text(rw, "GameFontDisableSmall")
  rw.Count:SetPoint("LEFT", rw.Title, "RIGHT", 8, 0)
  rw.Icon = W.Icon(rw, 30)
  rw.Icon.Border:SetPoint("TOPLEFT", 12, -40)
  rw.Link = W.Text(rw, "GameFontHighlight")
  rw.Link:SetPoint("TOPLEFT", 52, -42)
  rw.Link:SetPoint("RIGHT", -60, 0)
  rw.Link:SetWordWrap(false)
  local area = ns.CreateFrame("Frame", nil, rw)
  area:SetPoint("TOPLEFT", 10, -38)
  area:SetSize(330, 34)
  area:EnableMouse(true)
  area:SetScript("OnEnter", function(self) local item = rwSid and LC.Get(rwSid); ItemTooltip(self, item and item.link) end)
  area:SetScript("OnMouseUp", function() local item = rwSid and LC.Get(rwSid); if item then UI.LootWish.ItemClick(item.link) end end)
  area:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rw.Time = W.Text(rw, "GameFontHighlightSmall")
  rw.Time:SetPoint("TOPRIGHT", -14, -44)
  rw.Worn = W.Text(rw, "GameFontHighlightSmall")
  rw.Worn:SetPoint("TOPLEFT", 52, -58)
  rw.Worn:SetPoint("RIGHT", -12, 0)
  rw.Worn:SetWordWrap(false)
  rw.Prio = W.Text(rw, "GameFontNormalSmall")
  rw.Prio:SetPoint("TOPLEFT", 14, -82)
  rw.Prio:SetPoint("RIGHT", -12, 0)
  rw.Prio:SetWordWrap(false)
  rw.Note = W.EditBox(rw, 366)
  rw.Note:SetPoint("TOPLEFT", 18, -104)
  rw.Note:SetMaxLetters(60)
  rw.Note.Hint = W.Text(rw.Note, "GameFontDisableSmall", L.LC_NOTE_HINT)
  rw.Note.Hint:SetPoint("LEFT", 2, 0)
  rw.Note:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  rw.Buttons = {}
  local function Answer(r)
    if not rwSid then return end
    local ok, why = LC.Respond(rwSid, r, rw.Note:GetText())
    Say(ok, why)
    if not ok then return end
    rw.Note:SetText("")
    rw.Note:ClearFocus()
    -- on to the next item without an answer; none left: the window goes
    local next = LC.Unanswered()[1]
    if next then
      rwSid = next.sid
      RW.Refresh()
    else
      C_Timer.After(0.6, function() if rw:IsShown() and not LC.Unanswered()[1] then rw:Hide() end end)
      RW.Refresh()
    end
  end
  for r = 1, LC.PASS do
    local b = W.Button(rw, "", function() Answer(r) end, 88, { small = true })
    if r <= 4 then
      b:SetPoint("TOPLEFT", 12 + (r - 1) * 94, -136)
    else
      b:SetPoint("TOPLEFT", 12, -164)
    end
    rw.Buttons[r] = b
  end
  local function Step(dir)
    local list = LC.List(true)
    if #list == 0 then return end
    local at = 1
    for i, item in ipairs(list) do if item.sid == rwSid then at = i end end
    at = ((at - 1 + dir) % #list) + 1
    rwSid = list[at].sid
    RW.Refresh()
  end
  rw.Prev = W.Button(rw, "<", function() Step(-1) end, 30, { small = true })
  rw.Prev:SetPoint("TOPRIGHT", -48, -164)
  rw.Next = W.Button(rw, ">", function() Step(1) end, 30, { small = true })
  rw.Next:SetPoint("LEFT", rw.Prev, "RIGHT", 4, 0)
  rw.Info = W.Text(rw, "GameFontDisableSmall", L.LC_ANSWER_INFO)
  rw.Info:SetPoint("BOTTOMLEFT", 14, 12)
  rw.Info:SetPoint("RIGHT", -12, 0)
  rw.Info:SetWordWrap(true)
  rw:SetScript("OnShow", function(self) self:Raise(); RW.Refresh() end)
  rw.elapsed = 0
  rw:SetScript("OnUpdate", function(self, dt)
    self.elapsed = self.elapsed + dt
    if self.elapsed > 1 then self.elapsed = 0; RW.Refresh() end
  end)
end

function RW.Refresh()
  if not rw or not rw:IsShown() then return end
  local L = ns.L
  local LC = ns.GameLC
  local list = LC.List(true)
  local item = rwSid and LC.Get(rwSid)
  if not item or item.done then
    item = LC.Unanswered()[1] or list[1]
    rwSid = item and item.sid or nil
  end
  if not item then
    rw.Count:SetText("")
    rw.Link:SetText(Gray(L.LC_NOTHING_UP))
    rw.Icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    rw.Time:SetText("")
    rw.Worn:SetText("")
    rw.Prio:SetText("")
    for _, b in ipairs(rw.Buttons) do b:SetEnabled(false) end
    rw.Prev:SetEnabled(false)
    rw.Next:SetEnabled(false)
    return
  end
  local at = 1
  for i, it in ipairs(list) do if it.sid == item.sid then at = i end end
  rw.Count:SetText(Gray(("%d / %d"):format(at, #list)))
  rw.Icon:SetTexture(ItemIcon(item.link))
  rw.Link:SetText(item.link)
  local left = LC.Left(item)
  rw.Time:SetText(left > 0 and Clock(left) or ("|cffff9933" .. L.LC_TIME_UP .. "|r"))
  local worn = {}
  for i, id in ipairs(LC.Worn(item.link)) do worn[i] = ns.GameSR.Link(id) end
  rw.Worn:SetText(#worn > 0 and (L.LC_WORN:format(table.concat(worn, ", "))) or "")
  rw.Prio:SetText(LCW.MyLine(item))
  for r, b in ipairs(rw.Buttons) do
    b:SetEnabled(true)
    b:SetText((item.mine == r and "» " or "") .. LC.Colored(r))
  end
  rw.Prev:SetEnabled(#list > 1)
  rw.Next:SetEnabled(#list > 1)
end

function RW.Show(sid)
  if not rw then BuildRespond() end
  if sid then rwSid = sid end
  rw:Show()
  RW.Refresh()
end

-- The priority line of an item: the roster's class priority and who set it (Game/LootWish.lua), then the
-- council's note of the old priority list
function LCW.PrioLine(item)
  local L = ns.L
  local LW = ns.GameLW
  local parts = {}
  local r = LW and LW.ItemRoster(item)
  local p = r and LW.SeesPrio() and LW.Prio(r.k, item.id)
  if p then
    parts[#parts + 1] = L.LW_PRIO_LINE:format(r.n, LW.PrioText(p)) .. Gray("  " .. L.LW_SET_BY:format(Colored(p.by), date("%d.%m.", p.ts)))
  end
  local note = ns.GameLC.Prio(item.id)
  if note then parts[#parts + 1] = L.LC_PRIO_LINE:format(note.t) end
  return table.concat(parts, "   ")
end

-- the player's own general wish list (Game/WishList.lua): "on your wish list, #n", nil when not
local function GeneralWish(item)
  local gw = ns.GameWishList and item and ns.GameWishList.Has(ns.PlayerName(), item.id)
  if not gw or gw.got then return nil end
  return "|cff7fbfff" .. ns.L.WL_YOU_ON_LIST:format(gw.rank) .. "|r"
end

-- The answer window's line: where the player stands, the class's place and the own wish
function LCW.MyLine(item)
  local L = ns.L
  local LW = ns.GameLW
  local r = LW and LW.ItemRoster(item)
  if not r then
    local gw = GeneralWish(item)
    local prio = LCW.PrioLine(item)
    if gw then return prio ~= "" and (gw .. " · " .. prio) or gw end
    return prio
  end
  local parts = {}
  local p = LW.SeesPrio() and LW.Prio(r.k, item.id)
  local place = p and LW.PrioRank(p, ns.PlayerName())
  if place then parts[#parts + 1] = "|cff4ce64c" .. L.LW_YOU_PRIO:format(place) .. "|r"
  elseif p then parts[#parts + 1] = Gray(L.LW_YOU_NO_PRIO) end
  local raidKey = ns.LootTables.Where(item.id)
  for i, id in ipairs(raidKey and LW.Wish(r.k, raidKey, ns.PlayerName()) or {}) do
    if id == item.id then parts[#parts + 1] = "|cffffd100" .. L.LW_YOU_WISH:format(i) .. "|r" end
  end
  local gw = GeneralWish(item)
  if gw then parts[#parts + 1] = gw end
  if #parts == 0 then return LCW.PrioLine(item) end
  return table.concat(parts, " · ")
end

-- the council's window ---------------------------------------------------------------------------------

local cw
local cwSid -- the item picked
local LEFT_W = 236

local COLS = { name = 4, resp = 118, ilvl = 212, worn = 254, att = 366, loot = 420, kader = 458, votes = 518, prio = 560, wish = 608 }

-- The candidate's average item level as the member list shows it (the synced stats, Core/Stats.lua),
-- as text ("61,4"), nil when not known (a player from outside the guild, no Guildmanager)
local function ItemLevelText(name)
  local guild = ns.GuildData and ns.GuildData()
  local record = guild and guild.members[ns.Names.Key(name)]
  local values = record and type(record.stats) == "table" and record.stats.v
  local level = values and ns.Stats.GearLevel(values)
  if not level or level <= 0 then return nil end
  return (string.format("%.1f", level / 10):gsub("%.", ns.L.DECIMAL_MARK))
end

local function BuildCouncil()
  local L = ns.L
  local LC = ns.GameLC
  cw = Window("UnbrokenGMLootCouncil", 1080, 510, "lcCouncilPoint", 0, 40)
  -- closed with items still up: how to get it back
  cw:HookScript("OnHide", function() if LC.List(true)[1] then ns.Print(L.LC_REOPEN_HINT) end end)
  cw.Title = W.Text(cw, "GameFontNormalLarge", L.LC_COUNCIL_TITLE)
  cw.Title:SetPoint("TOPLEFT", 12, -12)
  -- the raid's roster of the loot lists (Game/LootWish.lua): its priorities and wishes; the loot master can
  -- pick it when the raid planner does not say (a raid started without a line-up)
  cw.Roster = W.MenuButton(cw, "", function()
    local LW = ns.GameLW
    local now = LW.RaidRoster()
    local items = { { text = L.LW_RAID_ROSTER, isTitle = true } }
    for _, r in ipairs(LW.Rosters()) do
      items[#items + 1] = { text = r.n, checked = now == r.k, onClick = function() Say(LW.SetRaidRoster(r.k)) end }
    end
    if #items == 1 then items[2] = { text = Gray(L.LW_NO_ROSTER), disabled = true } end
    return items
  end, 120, 200)
  cw.Roster:SetPoint("TOPRIGHT", -40, -10)
  W.Tooltip(cw.Roster, L.LW_RAID_ROSTER, L.LW_RAID_ROSTER_TIP)
  cw.RosterLabel = W.Text(cw, "GameFontNormalSmall", L.LW_ROSTER)
  cw.RosterLabel:SetPoint("RIGHT", cw.Roster, "LEFT", -6, 0)

  -- left: the items up
  local itemsTitle = W.Text(cw, "GameFontNormal", L.LC_ITEMS)
  itemsTitle:SetPoint("TOPLEFT", 12, -42)
  cw.Items = W.ScrollList(cw, 24, function(row)
    row:EnableMouse(true)
    row.Hl = row:CreateTexture(nil, "BACKGROUND")
    row.Hl:SetAllPoints()
    row.Hl:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.18)
    row.Icon = W.Icon(row, 18)
    row.Icon.Border:SetPoint("LEFT", 2, 0)
    row.State = W.Text(row, "GameFontDisableSmall")
    row.State:SetPoint("RIGHT", -4, 0)
    row.State:SetWordWrap(false)
    -- (the link up to the state: a winner's name is longer than the time left and ran over the link)
    row.Link = W.Text(row, "GameFontHighlightSmall")
    row.Link:SetPoint("LEFT", 26, 0)
    row.Link:SetPoint("RIGHT", row.State, "LEFT", -6, 0)
    row.Link:SetWordWrap(false)
    row:SetScript("OnMouseUp", function(self)
      if UI.LootWish.ItemClick(self.item.link) then return end
      cwSid = self.item.sid
      LCW.Refresh()
    end)
    row:SetScript("OnEnter", function(self) ItemTooltip(self, self.item and self.item.link) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, item)
    row.item = item
    row.Hl:SetShown(item.sid == cwSid)
    row.Icon:SetTexture(ItemIcon(item.link))
    row.Link:SetText(item.n .. ". " .. item.link)
    local count = 0
    for _ in pairs(item.resp) do count = count + 1 end
    if item.done then
      row.State:SetText(item.done.name and Colored(item.done.name) or Gray(L.LC_NOBODY))
    else
      row.State:SetText(Gray(count .. "  " .. Clock(LC.Left(item))))
    end
  end)
  cw.Items:Place(8, -60, -(1080 - LEFT_W), 50)
  cw.NoItems = W.Text(cw, "GameFontDisableSmall", L.LC_NOTHING_UP)
  cw.NoItems:SetPoint("TOPLEFT", 14, -64)
  cw.NoItems:SetWidth(LEFT_W - 20)
  cw.NoItems:SetWordWrap(true)

  -- right: the item picked
  local x0 = LEFT_W + 12
  cw.Icon = W.Icon(cw, 28)
  cw.Icon.Border:SetPoint("TOPLEFT", x0, -38)
  cw.Link = W.Text(cw, "GameFontHighlight")
  cw.Link:SetPoint("TOPLEFT", x0 + 38, -40)
  cw.Link:SetPoint("RIGHT", -40, 0)
  cw.Link:SetWordWrap(false)
  local area = ns.CreateFrame("Frame", nil, cw)
  area:SetPoint("TOPLEFT", x0, -36)
  area:SetSize(400, 32)
  area:EnableMouse(true)
  area:SetScript("OnEnter", function(self) local item = cwSid and LC.Get(cwSid); ItemTooltip(self, item and item.link) end)
  area:SetScript("OnMouseUp", function() local item = cwSid and LC.Get(cwSid); if item then UI.LootWish.ItemClick(item.link) end end)
  area:SetScript("OnLeave", function() GameTooltip:Hide() end)
  cw.State = W.Text(cw, "GameFontHighlightSmall")
  cw.State:SetPoint("TOPLEFT", x0 + 38, -56)
  cw.State:SetPoint("RIGHT", -14, 0)
  cw.State:SetWordWrap(false)
  -- the council's note on the item (free text, every raid): edited in place of the priority line
  cw.NoteButton = W.Button(cw, L.LW_NOTE_EDIT, function()
    local item = cwSid and LC.Get(cwSid)
    if not item then return end
    local note = LC.Prio(item.id)
    cw.NoteEdit:SetText(note and note.t or "")
    cw.NoteEdit:Show()
    cw.Prio:Hide()
    cw.NoteEdit:SetFocus()
  end, 70, { small = true })
  cw.NoteButton:SetHeight(18)
  cw.NoteButton:SetPoint("TOPRIGHT", -14, -72)
  W.Tooltip(cw.NoteButton, L.LW_NOTE, L.LW_NOTE_TIP)
  cw.Prio = W.Text(cw, "GameFontNormalSmall")
  cw.Prio:SetPoint("TOPLEFT", x0, -76)
  cw.Prio:SetPoint("RIGHT", cw.NoteButton, "LEFT", -8, 0)
  cw.Prio:SetWordWrap(false)
  cw.NoteEdit = W.EditBox(cw, 300)
  cw.NoteEdit:SetPoint("TOPLEFT", x0 + 4, -72)
  cw.NoteEdit:SetPoint("RIGHT", cw.NoteButton, "LEFT", -8, 0)
  cw.NoteEdit:SetMaxLetters(80)
  cw.NoteEdit:Hide()
  local function NoteDone()
    cw.NoteEdit:Hide()
    cw.Prio:Show()
    LCW.Refresh()
  end
  cw.NoteEdit:SetScript("OnEnterPressed", function(self)
    local item = cwSid and LC.Get(cwSid)
    if item then Say(LC.SetPrio(item.id, self:GetText())) end
    self:ClearFocus()
    NoteDone()
  end)
  cw.NoteEdit:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    NoteDone()
  end)
  -- the council's own answer to the item picked (the council has no answer window of its own): five
  -- answers and a note, the answer given marked; it can be changed while the item is up
  cw.MyLabel = W.Text(cw, "GameFontNormalSmall", L.LC_MY_ANSWER_LINE)
  cw.MyLabel:SetPoint("TOPLEFT", x0, -100)
  cw.MyButtons = {}
  local anchor = cw.MyLabel
  for r = 1, LC.PASS do
    local b = W.Button(cw, "", function()
      if not cwSid then return end
      local ok, why = LC.Respond(cwSid, r, cw.MyNote:GetText())
      Say(ok, why)
      if ok then
        cw.MyNote:SetText("")
        cw.MyNote:ClearFocus()
      end
      LCW.Refresh()
    end, 84, { small = true })
    b:SetPoint("LEFT", anchor, "RIGHT", anchor == cw.MyLabel and 10 or 4, 0)
    cw.MyButtons[r] = b
    anchor = b
  end
  cw.MyNote = W.EditBox(cw, 160)
  cw.MyNote:SetPoint("LEFT", anchor, "RIGHT", 12, 0)
  cw.MyNote:SetPoint("RIGHT", cw, "RIGHT", -16, 0)
  cw.MyNote:SetMaxLetters(60)
  cw.MyNote.Hint = W.Text(cw.MyNote, "GameFontDisableSmall", L.LC_NOTE_HINT_SHORT)
  cw.MyNote.Hint:SetPoint("LEFT", 2, 0)
  cw.MyNote:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  -- the column heads
  cw.Heads = {}
  local heads = { name = L.LC_COL_NAME, resp = L.LC_COL_RESP, ilvl = L.COL_ILVL, worn = L.LC_COL_WORN, att = L.LC_COL_ATT,
    loot = L.LC_COL_LOOT, kader = L.LC_COL_KADER, votes = L.LC_COL_VOTES, prio = L.LW_COL_PRIO, wish = L.LW_COL_WISH }
  for key, text in pairs(heads) do
    local h = W.Text(cw, "GameFontDisableSmall", text)
    h:SetPoint("TOPLEFT", x0 + COLS[key], -124)
    cw.Heads[key] = h
  end
  local function Cell(row, key, width)
    local t = W.Text(row, "GameFontHighlightSmall")
    t:SetPoint("LEFT", COLS[key], 0)
    t:SetWidth(width)
    t:SetWordWrap(false)
    return t
  end
  cw.List = W.ScrollList(cw, 22, function(row)
    row:EnableMouse(true)
    row.Name = Cell(row, "name", 110)
    row.Resp = Cell(row, "resp", 90)
    row.Ilvl = Cell(row, "ilvl", 38)
    row.Worn = Cell(row, "worn", 108)
    row.Att = Cell(row, "att", 50)
    row.Loot = Cell(row, "loot", 36)
    row.Kader = Cell(row, "kader", 56)
    row.Votes = Cell(row, "votes", 40)
    row.PrioRank = Cell(row, "prio", 44)
    row.WishRank = Cell(row, "wish", 44)
    row.Give = W.Button(row, L.LC_GIVE, function(self)
      local c = self:GetParent().cand
      if not c or not cwSid then return end
      local item = LC.Get(cwSid)
      UI.Confirm(L.LC_GIVE_CONFIRM:format(item and item.link or "?", Colored(c.name)), { run = function()
        Say(LC.Award(cwSid, c.name))
      end }, L.LC_GIVE, false)
    end, 68, { small = true })
    row.Give:SetHeight(18)
    row.Give:SetPoint("RIGHT", -2, 0)
    row.Vote = W.Button(row, L.LC_VOTE, function(self)
      local c = self:GetParent().cand
      local item = cwSid and LC.Get(cwSid)
      if not c or not item then return end
      local mine = LC.MyVote(item)
      Say(LC.Vote(item.sid, (mine and ns.Names.Same(mine, c.name)) and nil or c.name))
    end, 60, { small = true })
    row.Vote:SetHeight(18)
    row.Vote:SetPoint("RIGHT", row.Give, "LEFT", -4, 0)
    row:SetScript("OnEnter", function(self)
      local c = self.cand
      if not c then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(Colored(c.name) .. "  " .. LC.Colored(c.r))
      local ilvl = ItemLevelText(c.name)
      if ilvl then GameTooltip:AddLine(L.STAT_ILVL .. ": " .. ilvl, 0.7, 0.7, 0.7) end
      if c.t then GameTooltip:AddLine(c.t, 1, 1, 1, true) end
      -- the wish and since when (the log, Game/LootWish.lua)
      local LW = ns.GameLW
      local item = cwSid and LC.Get(cwSid)
      local roster = c.wr and LW and LW.SeesWishes() and LW.ItemRoster(item)
      if roster then
        local since = LW.WishedSince(roster.k, item.id, c.name)
        GameTooltip:AddLine(L.LW_WISH_SINCE:format(c.wr, since and date("%d.%m.%y", since) or "?"), 1, 0.82, 0)
      end
      local gw = ns.GameWishList and item and ns.GameWishList.Has(c.name, item.id)
      if gw and not gw.got then
        GameTooltip:AddLine(L.WL_ON_LIST:format(gw.rank, date("%d.%m.%y", gw.added or 0))
          .. (gw.level and ("  " .. ns.GameWishList.LevelText(gw.level)) or "") .. (gw.note and ("  " .. gw.note) or ""), 0.7, 0.85, 1, true)
      end
      for _, id in ipairs(c.e) do GameTooltip:AddLine(L.LC_WORN:format(ns.GameSR.Link(id))) end
      if #c.votes > 0 then
        if ns.GameDKP.LootOpt("lcVotes") == "open" or LC.IsLM(LC.Get(cwSid)) then
          local names = {}
          for i, n in ipairs(c.votes) do names[i] = Colored(n) end
          GameTooltip:AddLine(L.LC_VOTED_BY:format(table.concat(names, ", ")), 0.3, 0.9, 0.3, true)
        else
          GameTooltip:AddLine(L.LC_VOTES_N:format(#c.votes), 0.3, 0.9, 0.3)
        end
      end
      local dkp = ns.GameDKP.Balance(c.name)
      if dkp and dkp ~= 0 then GameTooltip:AddLine(L.DKP_HAS:format(dkp), 0.7, 0.7, 0.7) end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end, function(row, c)
    row.cand = c
    local item = cwSid and LC.Get(cwSid)
    local stats = LC.Stats()
    row.Name:SetText(Colored(c.name))
    row.Resp:SetText(LC.Colored(c.r) .. (c.t and " |cffaaaaaa*|r" or ""))
    row.Ilvl:SetText(ItemLevelText(c.name) or Gray("-"))
    local worn = {}
    for i, id in ipairs(c.e) do worn[i] = ns.GameSR.Link(id) end
    row.Worn:SetText(#worn > 0 and table.concat(worn, " ") or Gray("-"))
    local att = stats.attended[c.key] or 0
    row.Att:SetText(stats.raids > 0 and (math.floor(att / stats.raids * 100 + 0.5) .. "%") or Gray("-"))
    row.Loot:SetText(tostring(stats.loot[c.key] or 0))
    local kader = LC.Kader(item, c.name)
    row.Kader:SetText(kader and (kader == "plan" and ("|cff4ce64c" .. L.LC_KADER_PLAN .. "|r") or kader == "bench"
      and ("|cffd8c84a" .. L.LC_KADER_BENCH .. "|r") or Gray(L.LC_KADER_NONE)) or Gray("-"))
    local mine = item and LC.MyVote(item)
    local voted = mine and ns.Names.Same(mine, c.name)
    row.Votes:SetText((#c.votes > 0 and ("|cff4ce64c" .. #c.votes .. "|r") or Gray("0")) .. (voted and " |cffffd100*|r" or ""))
    local open = item and not item.done
    row.Vote:SetShown(open and LC.CanVote() and c.r ~= LC.PASS)
    row.Vote:SetText(voted and ("» " .. L.LC_VOTE) or L.LC_VOTE)
    row.Give:SetShown(open and LC.IsLM(item))
    row.PrioRank:SetText(c.pr and ns.GameLW.SeesPrio() and ("|cff4ce64c" .. c.pr .. ".|r") or Gray("-"))
    -- the roster's wish (gold), else the general wish list (gray, in brackets)
    row.WishRank:SetText(c.wr and ns.GameLW.SeesWishes() and ("|cffffd100#" .. c.wr .. "|r") or c.gl and Gray("(#" .. c.gl .. ")") or Gray("-"))
  end)
  cw.List:Place(x0 - 4, -140, -14, 74)
  cw.Empty = W.Text(cw, "GameFontDisableSmall", L.LC_NO_ANSWERS)
  cw.Empty:SetPoint("TOPLEFT", x0, -146)
  cw.Missing = W.Text(cw, "GameFontDisableSmall")
  cw.Missing:SetPoint("BOTTOMLEFT", x0, 52)
  cw.Missing:SetPoint("RIGHT", -14, 0)
  cw.Missing:SetJustifyH("LEFT")
  cw.Missing:SetWordWrap(false)

  -- the bottom: the loot master's buttons
  cw.All = W.Button(cw, L.LC_ALL, function() Say(LC.StartAll()) end, 150, { small = true })
  cw.All:SetPoint("BOTTOMLEFT", 12, 14)
  W.Tooltip(cw.All, L.LC_ALL, L.LC_ALL_TIP)
  cw.Clear = W.Button(cw, L.LC_CLEAR, function() LC.Clear(false) end, 120, { small = true })
  cw.Clear:SetPoint("LEFT", cw.All, "RIGHT", 6, 0)
  cw.Longer = W.Button(cw, L.LC_LONGER, function() if cwSid then LC.Extend(cwSid, 30) end end, 70, { small = true })
  -- (after the loot master's two, not at the column's edge: with their texts they ran into it)
  cw.Longer:SetPoint("LEFT", cw.Clear, "RIGHT", 16, 0)
  cw.None = W.Button(cw, L.LC_NONE, function()
    local item = cwSid and LC.Get(cwSid)
    if not item then return end
    UI.Confirm(L.LC_NONE_CONFIRM:format(item.link), { run = function() LC.Close(item.sid) end }, L.LC_NONE, true)
  end, 130, { small = true })
  cw.None:SetPoint("LEFT", cw.Longer, "RIGHT", 6, 0)

  cw:SetScript("OnShow", function(self) self:Raise(); LCW.Refresh() end)
  cw.elapsed = 0
  cw:SetScript("OnUpdate", function(self, dt)
    self.elapsed = self.elapsed + dt
    if self.elapsed > 1 then self.elapsed = 0; LCW.Refresh() end
  end)
end

function LCW.Refresh()
  RW.Refresh()
  if not cw or not cw:IsShown() then return end
  local L = ns.L
  local LC = ns.GameLC
  local list = LC.List(false)
  cw.Title:SetText((ns.GameDKP.demo and ("|cffff9933" .. L.DKP_DEMO_BANNER .. "|r  ") or "") .. L.LC_COUNCIL_TITLE)
  local raidRoster = ns.GameLW.Roster(ns.GameLW.RaidRoster())
  local hasRaid = ns.GameDKP.Raid() ~= nil and #ns.GameLW.Rosters() > 0
  cw.Roster:SetShown(hasRaid)
  cw.RosterLabel:SetShown(hasRaid)
  cw.Roster:SetText(raidRoster and raidRoster.n or Gray(L.LW_NO_ROSTER))
  cw.Roster:SetEnabled(ns.GameDKP.CanEdit() and not ns.GameDKP.demo)
  local item = cwSid and LC.Get(cwSid)
  if not item then
    item = LC.List(true)[1] or list[#list]
    cwSid = item and item.sid or nil
  end
  cw.Items:SetItems(list)
  cw.NoItems:SetShown(#list == 0)
  local lm = false
  for _, it in pairs(LC.Items()) do if LC.IsLM(it) then lm = true end end
  local can = ns.GameDKP.CanEdit()
  cw.All:SetShown(can)
  cw.Clear:SetShown(can and lm)
  cw.Longer:SetShown(item ~= nil and not item.done and LC.IsLM(item))
  cw.None:SetShown(item ~= nil and not item.done and LC.IsLM(item))
  local answering = item ~= nil and not item.done
  cw.MyLabel:SetShown(answering)
  cw.MyNote:SetShown(answering)
  for r, b in ipairs(cw.MyButtons) do
    b:SetShown(answering)
    if answering then b:SetText((item.mine == r and "» " or "") .. LC.Colored(r)) end
  end
  if not item then
    cw.Icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    cw.Link:SetText(Gray(L.LC_NOTHING_UP))
    cw.State:SetText("")
    cw.Prio:SetText("")
    cw.NoteButton:Hide()
    cw.List:SetItems({})
    cw.Empty:Hide()
    cw.Missing:SetText("")
    return
  end
  cw.Icon:SetTexture(ItemIcon(item.link))
  cw.Link:SetText(item.n .. ". " .. item.link)
  local cands = LC.Candidates(item)
  local passed = 0
  for _, c in ipairs(cands) do if c.r == LC.PASS then passed = passed + 1 end end
  local state
  if item.done then
    state = item.done.name and L.LC_GIVEN:format(Colored(item.done.name)) or Gray(L.LC_NOBODY)
  else
    local left = LC.Left(item)
    state = L.LC_STATE:format(Colored(item.lm), left > 0 and Clock(left) or ("|cffff9933" .. L.LC_TIME_UP .. "|r"), #cands - passed, passed)
  end
  cw.State:SetText(state)
  cw.Prio:SetText(LCW.PrioLine(item))
  cw.NoteButton:SetShown(LC.CanVote() and not ns.GameDKP.demo)
  cw.List:SetItems(cands)
  cw.Empty:SetShown(#cands == 0)
  local missing = item.done and {} or LC.Missing(item)
  -- who wishes for it but has not answered yet: first, with their wish
  local wish = {}
  local LW = ns.GameLW
  local roster = LW.SeesWishes() and LW.ItemRoster(item)
  for _, w in ipairs(roster and LW.Wishers(roster.k, item.id) or {}) do wish[ns.Names.Key(w.name)] = w.rank end
  -- (else the general wish list: after them, 50 + its place)
  local general, generalLevel = {}, {}
  for _, name in ipairs(missing) do
    local gw = ns.GameWishList and ns.GameWishList.Has(name, item.id)
    if gw and not gw.got and not wish[ns.Names.Key(name)] then
      general[ns.Names.Key(name)] = gw.rank
      generalLevel[ns.Names.Key(name)] = gw.level
    end
  end
  table.sort(missing, function(a, b)
    local ka, kb = ns.Names.Key(a), ns.Names.Key(b)
    local wa = wish[ka] or (general[ka] and 50 + general[ka]) or 999
    local wb = wish[kb] or (general[kb] and 50 + general[kb]) or 999
    if wa ~= wb then return wa < wb end
    return a < b
  end)
  for i, name in ipairs(missing) do
    local rank = wish[ns.Names.Key(name)]
    local gl = general[ns.Names.Key(name)]
    missing[i] = Colored(name) .. (rank and ("|cffffd100 (" .. L.LW_WISH_N:format(rank) .. ")|r")
      or gl and ("|cff7fbfff (" .. L.WL_LIST_N:format(gl) .. "|r"
        .. (generalLevel[ns.Names.Key(name)] and (", " .. ns.GameWishList.LevelText(generalLevel[ns.Names.Key(name)])) or "")
        .. "|cff7fbfff)|r") or "")
  end
  cw.Missing:SetText(#missing > 0 and L.LC_MISSING:format(#missing, table.concat(missing, ", ")) or "")
end

function LCW.Show(sid)
  if not cw then BuildCouncil() end
  if sid then cwSid = sid end
  cw:Show()
  LCW.Refresh()
end

function LCW.Toggle()
  if cw and cw:IsShown() then cw:Hide() else LCW.Show() end
end

-- /lc: the council its window, the others their answers
function LCW.Open()
  if ns.GameLC.CanVote() then LCW.Show() else RW.Show() end
end

ns.On("LC", function() LCW.Refresh() end)
ns.On("DKP", function() LCW.Refresh() end)
-- an item up: everyone answers; the council's window opens for the council
ns.On("LC_NEW", function(sid)
  local LC = ns.GameLC
  local item = LC.Get(sid)
  if not item then return end
  -- (the council answers in its own window: the line above its table)
  if LC.CanVote() then
    LCW.Show(cw and cw:IsShown() and cwSid or sid)
  elseif not item.mine then
    RW.Show(sid)
  end
end)

SLASH_UNBROKENGMLOOTCOUNCIL1 = "/lc"
SLASH_UNBROKENGMLOOTCOUNCIL2 = "/lootcouncil"
SlashCmdList.UNBROKENGMLOOTCOUNCIL = function(msg)
  -- /lc demo: the loot council demo (Game/DKPDemo.lua; again: off)
  if (msg or ""):lower():match("^%s*demo") then
    if ns.GameDKP.demo and ns.GameDKP.Config().system == "lc" then ns.GameDKPDemo.Toggle() else ns.GameDKPDemo.Command("lc") end
    return
  end
  LCW.Open()
end

-- the tab: the loot lists (UI/LootWish.lua; its log has the loot given too), the council ---------------------

local function Hinted(box, hint)
  box.Hint = W.Text(box, "GameFontDisableSmall", hint)
  box.Hint:SetPoint("LEFT", 2, 0)
  box.Hint:SetPoint("RIGHT", -2, 0)
  box.Hint:SetWordWrap(false)
  box:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  return box
end

local function BuildTab(panel)
  local L = ns.L
  local LC = ns.GameLC
  local view = { show = "wishes" }
  local page = W.Page(panel)
  local body = page.Body

  view.Show = page:Left(W.Segmented(page.Bar, {
    { value = "wishes", text = L.LW_TAB_WISHES }, { value = "lists", text = L.LW_TAB_LISTS },
    { value = "log", text = L.LW_TAB_LOG }, { value = "rosters", text = L.LW_TAB_ROSTERS },
    { value = "council", text = L.LC_TAB_COUNCIL },
  }, function(value)
    view.show = value
    view:Refresh()
  end))
  view.Open = page:Right(W.Button(page.Bar, L.LC_OPEN_WINDOW, function() LCW.Open() end, 130, { small = true }))
  -- the demo (Game/DKPDemo.lua): officers try the loot council alone, nothing is stored or sent
  view.Demo = page:Right(W.Button(page.Bar, L.LC_DEMO, function()
    if ns.GameDKP.demo then ns.GameDKPDemo.Toggle() else ns.GameDKPDemo.LC() end
  end, 110, { small = true }))
  W.Tooltip(view.Demo, L.LC_DEMO, L.LC_DEMO_TIP)
  view.Info = page:Fill(W.Text(page.Bar, "GameFontDisableSmall"))

  -- the loot lists (UI/LootWish.lua): my wishes, the lists with the council's priorities, the rosters
  local lists = UI.LootWish.Build(body, view)

  -- the council: its names (officers always), the answers' words
  local council = ns.CreateFrame("Frame", nil, body)
  council:SetAllPoints()
  local namesTitle = W.Text(council, "GameFontNormal", L.LC_COUNCIL_NAMES)
  namesTitle:SetPoint("TOPLEFT", 10, -8)
  local namesInfo = W.Text(council, "GameFontDisableSmall", L.LC_COUNCIL_INFO)
  namesInfo:SetPoint("TOPLEFT", namesTitle, "BOTTOMLEFT", 0, -4)
  namesInfo:SetWidth(320)
  namesInfo:SetWordWrap(true)
  view.AddName = Hinted(W.EditBox(council, 200), L.LC_COUNCIL_ADD_HINT)
  view.AddName:SetPoint("TOPLEFT", 16, -64)
  local function AddName()
    local name = view.AddName:GetText() or ""
    if name == "" and UnitExists("target") and UnitIsPlayer("target") then name = UnitName("target") end
    local ok, why = LC.AddCouncil(name)
    if ok then
      view.AddName:SetText("")
      view.AddName:ClearFocus()
    end
    Say(ok, why)
  end
  view.AddName:SetScript("OnEnterPressed", AddName)
  view.Add = W.Button(council, L.LC_COUNCIL_ADD, AddName, 90, { small = true })
  view.Add:SetPoint("LEFT", view.AddName, "RIGHT", 8, 0)
  view.Names = W.ScrollList(council, 20, function(row)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 6, 0)
    row.Remove = W.Button(row, "|cffff5a4aX|r", function(self) Say(LC.RemoveCouncil(self:GetParent().name)) end, 24,
      { small = true, pad = 8 })
    row.Remove:SetHeight(18)
    row.Remove:SetPoint("RIGHT", -2, 0)
  end, function(row, e)
    row.name = e.name
    row.Name:SetText(Colored(e.name) .. (e.officer and Gray("  " .. L.LC_COUNCIL_OFFICER) or ""))
    row.Remove:SetShown(not e.officer and ns.GameDKP.CanEdit())
  end)
  view.Names:Place(10, -92, -420, 10)
  local respTitle = W.Text(council, "GameFontNormal", L.LC_RESP_TITLE)
  view.RespTitle = respTitle
  view.Resp = {}
  for r = 1, LC.RESPONSES do
    local label = W.Text(council, "GameFontHighlightSmall", L["LC_RESP_" .. r])
    local box = W.EditBox(council, 180)
    box:SetMaxLetters(24)
    box.Label = label
    view.Resp[r] = box
  end
  view.RespSave = W.Button(council, L.LC_RESP_SAVE, function()
    local resp = {}
    for r, box in ipairs(view.Resp) do resp[r] = box:GetText() or "" end
    Say(LC.SaveResponses(resp))
  end, 100, { small = true })
  -- the right half: the answers' words
  local function LayoutRight()
    local w = council:GetWidth() or 800
    local x = math.max(380, math.floor(w / 2))
    view.Names:Place(10, -92, -(w - x + 20), 10)
    respTitle:ClearAllPoints()
    respTitle:SetPoint("TOPLEFT", x, -8)
    for r, box in ipairs(view.Resp) do
      box.Label:ClearAllPoints()
      box.Label:SetPoint("TOPLEFT", x, -36 - (r - 1) * 28)
      box:ClearAllPoints()
      box:SetPoint("TOPLEFT", x + 120, -32 - (r - 1) * 28)
    end
    view.RespSave:ClearAllPoints()
    view.RespSave:SetPoint("TOPLEFT", x + 120, -36 - LC.RESPONSES * 28)
  end
  council:SetScript("OnSizeChanged", LayoutRight)

  function view:Refresh()
    if not panel:IsVisible() then return end
    self.Show:SetValue(self.show)
    council:SetShown(self.show == "council")
    for key, part in pairs(lists) do part.frame:SetShown(self.show == key) end
    local can = ns.GameDKP.CanEdit()
    self.Demo:SetShown(ns.GameDKPDemo.Allowed() or ns.GameDKP.demo ~= nil)
    self.Demo:SetText(ns.GameDKP.demo and L.LC_DEMO_OFF or L.LC_DEMO)
    if lists[self.show] then
      lists[self.show]:Refresh()
      self.Info:SetText("")
    else
      LayoutRight()
      local names = {}
      for _, m in ipairs(ns.Roster.Members and ns.Roster.Members() or {}) do
        if ns.Roster.IsOfficer(m.name) then names[#names + 1] = { name = m.name, officer = true } end
      end
      table.sort(names, function(a, b) return a.name < b.name end)
      for _, n in ipairs(LC.CouncilNames()) do names[#names + 1] = { name = n } end
      self.Names:SetItems(names)
      self.AddName:SetShown(can)
      self.Add:SetShown(can)
      local c = LC.Council()
      for r, box in ipairs(self.Resp) do
        if not box:HasFocus() then box:SetText(c and c.resp[r] or "") end
        box:SetEnabled(can)
        box.Label:SetText(L["LC_RESP_" .. r] .. Gray(":"))
      end
      self.RespSave:SetShown(can)
      self.Info:SetText(Gray(L.LC_COUNCIL_BAR:format(ns.GameDKP.LootOpt("lcTime"),
        ns.GameDKP.LootOpt("lcVotes") == "open" and L.LC_VOTES_OPEN or L.LC_VOTES_ANON)))
    end
  end
  function view:OnShow() self:Refresh() end
  panel:HookScript("OnShow", function() view:Refresh() end)
  ns.On("LC", function() view:Refresh() end)
  ns.On("DKP", function() view:Refresh() end)
  ns.On("SOFTRES", function() view:Refresh() end) -- (item names that came in)
  ns.On("ROSTERPLAN", function() view:Refresh() end)
  return view
end

-- (who sees it: the officers' switch in the Management tab, showLc; and only with the loot council in use)
local shownByOfficers = UI.TabShown("showLc")
UI.RegisterTab("lootcouncil", 10.52, "TAB_LOOTCOUNCIL", BuildTab, nil, function()
  return shownByOfficers() and ns.GameLC.Available()
end)

-- With the loot system "both" (picked per raid): how a raid's loot goes, DKP, soft reserves or the loot council,
-- then run(loot) ("dkp" | "sr" | "lc"). preset: the raid's own choice (the raid planner), taken without asking.
-- With any other system run(nil) at once. (The raid start: the raid planner, the start window.)
function UI.PickLoot(anchor, run, preset)
  if ns.GameDKP.Config().system ~= "both" then
    run(nil)
    return
  end
  if preset then
    run(preset)
    return
  end
  local L = ns.L
  W.OpenMenu(anchor, { { text = L.LOOT_PICK_TITLE, isTitle = true },
    { text = L.LOOT_PICK_DKP, onClick = function() run("dkp") end },
    { text = L.LOOT_PICK_SR, onClick = function() run("sr") end },
    { text = L.LOOT_PICK_LC, onClick = function() run("lc") end } }, 220)
end
