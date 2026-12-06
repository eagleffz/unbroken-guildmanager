-- The marketplace, after the one of our plugin GuildOS Unbroken (github.com/eagleffz/guildos_unbroken):
-- a tab of the window with two halves.
--   Looking for: one form for everything wanted. An item a recipe makes becomes a crafting order (take it,
--     deliver it; Game/Orders.lua), "for skilling" or a material group a skilling call ("if you don't need
--     it any more, send it to me"), anything else a plain request for an item or a service (Game/Market.lua).
--   Offering: an item (dragged from the bags, shift-clicked or typed) or a service, with a price.
-- Typing suggests items (Game/MarketItems.lua), the known services and the material groups. A small popup
-- tells of new entries. With the guild window closed, /markt and the dashboard open the same in a window
-- of its own.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local MK = {}
UI.Market = MK

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
local EMPTY_SLOT = "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
local ROW_H = 36
local BTN_W = 92
local SUG_N, SUG_H = 8, 20

local STATUS_COLOR = { open = "ffd9a94f", acc = "ff4fa3d9", dlv = "ff40c040", done = "ff808080", cxl = "ff804040" }
local STATUS_RANK = { open = 1, acc = 2, dlv = 3, done = 4, cxl = 5 }

local instances = {}

local function GM() return ns.GameMarket end
local function GO() return ns.GameOrders end
local function Gray(text) return "|cff9a917f" .. text .. "|r" end
local function Green(text) return "|cff40ff40" .. text .. "|r" end
local function Colored(name)
  local m = ns.Roster.Find(name)
  return m and W.ClassName(m.name, m.classFile) or (tostring(name):match("^[^-]+"))
end
local function Ago(ts)
  local d = ns.Now() - (ts or 0)
  local L = ns.L
  if d < 3600 then return L.MK_AGO_MIN:format(math.max(1, math.floor(d / 60))) end
  if d < 86400 then return L.MK_AGO_HOURS:format(math.floor(d / 3600)) end
  return L.MK_AGO_DAYS:format(math.floor(d / 86400))
end

-- an entry of the "Looking for" list is a crafting order or a skilling call rather than a market entry
local function IsOrder(o) return type(o.id) == "string" and o.id:sub(-2) == "-o" end
MK.IsOrder = IsOrder

-- "Offering" green, "Looking for" orange
function MK.Tag(o)
  if IsOrder(o) or GM().IsSeek(o) then return "|cffff9933" .. ns.L.MK_TAG_SEEK .. "|r" end
  return "|cff40c040" .. ns.L.MK_TAG_OFFER .. "|r"
end

function MK.Label(o) return IsOrder(o) and GO().Text(o) or GM().Label(o) end
function MK.Icon(o) return IsOrder(o) and GO().Icon(o) or GM().Icon(o) end
function MK.Link(o) return IsOrder(o) and GO().Link(o) or GM().Link(o) end

local function Section(tt, title)
  tt:AddLine(" ")
  tt:AddLine(title, 1, 0.82, 0)
end

local function OnlineLine(tt, name, right, online)
  tt:AddDoubleLine(Colored(name), right, 1, 1, 1, online and 0.25 or 0.5, online and 1 or 0.5, online and 0.25 or 0.5)
end

local function OrderTooltip(tt, o)
  local L, O = ns.L, GO()
  if o.it then tt:SetHyperlink("item:" .. o.it) else tt:SetText(o.cat and O.GroupLabel(o.cat) or o.txt, 1, 0.82, 0) end
  tt:AddLine(" ")
  tt:AddLine(MK.Tag(o) .. "  " .. Colored(o.by) .. "  ·  " .. Ago(o.c), 1, 1, 1)
  if o.note then tt:AddLine(o.note, 1, 1, 1, true) end
  if o.cat and not O.Mine(o) then
    local list = O.GroupHoldings(o.cat)
    if #list > 0 then
      Section(tt, L.MK_TT_HAVE)
      for i, h in ipairs(list) do
        if i > 12 then break end
        tt:AddDoubleLine(GetItemInfo(h[1]) or ("#" .. h[1]), h[2], 1, 1, 1, 0.25, 1, 0.25)
      end
    end
  end
  local crafters = not o.sk and O.Crafters(o)
  if crafters and #crafters > 0 then
    Section(tt, L.MK_TT_CRAFTERS)
    for i, c in ipairs(crafters) do
      if i > 12 then break end
      local prof = ns.TradeSkill.Name(c.skillLine) or ""
      local spec = O.CrafterSpec(c)
      if spec then prof = prof ~= "" and (prof .. " · " .. spec) or spec end
      OnlineLine(tt, c.member.name, prof, c.member.online)
    end
  end
  local mats = o.sk and {} or O.Mats(o)
  if #mats > 0 then
    Section(tt, L.MK_TT_MATS)
    for _, m in ipairs(mats) do
      local ok = m[3] >= m[2]
      tt:AddDoubleLine(m[2] .. "x " .. (GetItemInfo(m[1]) or ("#" .. m[1])), m[3] .. "/" .. m[2],
        1, 1, 1, ok and 0.25 or 1, ok and 1 or 0.3, ok and 0.25 or 0.3)
    end
  end
end

-- the entry's tooltip (the dashboard's lines and the popup too)
function MK.Tooltip(tt, o)
  if IsOrder(o) then return OrderTooltip(tt, o) end
  local L, M = ns.L, GM()
  local seek = M.IsSeek(o)
  local svc = not o.it and M.ServiceOf(o.txt)
  if o.it then
    tt:SetHyperlink("item:" .. o.it)
  else
    tt:SetText(svc and M.ServiceName(svc) or o.txt, 0.5, 0.75, 1)
    tt:AddLine(svc and L["MK_SVC_" .. svc.key .. "_TIP"] or L.MK_SERVICE, 0.7, 0.7, 0.7, true)
  end
  tt:AddLine(" ")
  tt:AddLine(MK.Tag(o) .. "  " .. Colored(o.by) .. "  ·  " .. Ago(o.c), 1, 1, 1)
  if o.it and (o.n or 1) > 1 then tt:AddLine(L.MK_QTY_LINE:format(o.n), 1, 1, 1) end
  if o.pr then tt:AddLine(L.MK_PRICE_LINE:format(o.pr), 1, 0.82, 0) end
  if o.note then tt:AddLine(o.note, 1, 1, 1, true) end
  local have = (seek and not M.Mine(o)) and M.Have(o) or 0
  if have > 0 then tt:AddLine(L.MK_YOU_HAVE:format(have), 0.25, 1, 0.25) end
  local answers = M.Answers(o)
  if #answers > 0 then
    Section(tt, seek and L.MK_HAD_BY or L.MK_WANTED_BY)
    for _, who in ipairs(answers) do
      local m = ns.Roster.Find(who)
      local on = m and m.online
      OnlineLine(tt, who, on and L.MK_ONLINE or L.MK_OFFLINE, on)
    end
  end
  -- a request for a known service: who in the guild can do it
  if seek and svc then
    local people = M.ServicePeople(svc)
    if #people > 0 then
      Section(tt, L.MK_SVC_CAN_DO)
      for i, m in ipairs(people) do
        if i > 10 then break end
        OnlineLine(tt, m.name, m.online and L.MK_ONLINE or L.MK_OFFLINE, m.online)
      end
    end
  end
end

local function OrderRowText(o)
  local L, O = ns.L, GO()
  local item = O.Text(o)
  local title
  if o.sk then
    title = "|cffb080ff" .. L.MK_STANDING .. "|r  " .. (O.Mine(o) and L.MK_SKILL_MINE:format(item) or L.MK_SKILL_TITLE:format(item))
  else
    title = MK.Tag(o) .. "  " .. item .. "  |c" .. STATUS_COLOR[o.st] .. L["MK_ST_" .. o.st] .. "|r"
  end
  local meta = { Colored(o.by) }
  if o.acc and not o.sk then meta[#meta + 1] = L.MK_TAKEN_BY:format(Colored(o.acc)) end
  if o.sk and (o.dn or 0) > 0 then meta[#meta + 1] = L.MK_SENT_N:format(o.dn) end
  meta[#meta + 1] = Ago(o.c)
  if o.sk then
    local have = not O.Mine(o) and O.Have(o) or 0
    if have > 0 then meta[#meta + 1] = Green(L.MK_YOU_HAVE:format(have)) end
  else
    meta[#meta + 1] = o.ms and L.MK_MATS_BY_REQUESTER or L.MK_MATS_BY_CRAFTER
    local crafters = O.Crafters(o)
    local text
    if crafters then
      local on = 0
      for _, c in ipairs(crafters) do if c.member.online then on = on + 1 end end
      text = L.MK_CRAFTERS:format(#crafters, on)
    elseif o.it then
      text = L.MK_NO_CRAFTERS
    end
    if text then meta[#meta + 1] = (o.st == "open" and not O.Mine(o) and O.ICanCraft(o)) and Green(text) or text end
  end
  if o.note then meta[#meta + 1] = "|cffffffff\"" .. o.note .. "\"|r" end
  return title, table.concat(meta, Gray(" · "))
end

-- the row's two lines: what (tag, item, price), who and the answers
function MK.RowText(o)
  if IsOrder(o) then return OrderRowText(o) end
  local L, M = ns.L, GM()
  local seek = M.IsSeek(o)
  local answers, mine = M.Answers(o)
  local title = MK.Tag(o) .. "  " .. M.Label(o) .. (o.pr and ("  |cffffd100" .. o.pr .. "|r") or "")
    .. (o.it and "" or ("  " .. Gray(L.MK_SERVICE)))
  local meta = { Colored(o.by), Ago(o.c) }
  if #answers > 0 then
    local names = {}
    for i = 1, math.min(3, #answers) do names[i] = Colored(answers[i]) end
    meta[#meta + 1] = (seek and L.MK_HAVE_IT_N or L.MK_WANT_IT_N):format(#answers,
      table.concat(names, ", ") .. (#answers > 3 and " …" or ""))
  end
  if mine then meta[#meta + 1] = Green(seek and L.MK_YOU_HAVE_IT or L.MK_YOU_WANT_IT) end
  local have = (seek and not M.Mine(o) and not mine) and M.Have(o) or 0
  if have > 0 then meta[#meta + 1] = Green(L.MK_YOU_HAVE:format(have))
  elseif not mine and M.SeekForMe(o) then meta[#meta + 1] = Green(L.MK_SVC_YOU_CAN) end
  if o.note then meta[#meta + 1] = "|cffffffff\"" .. o.note .. "\"|r" end
  return title, table.concat(meta, Gray(" · "))
end

local function OrderActions(o)
  local L, O = ns.L, GO()
  local me = ns.PlayerName()
  local out = {}
  local function Add(text, fn) out[#out + 1] = { text, fn } end
  local function Whisper(who) return function() UI.Whisper(who) end end
  if o.sk and (o.st == "open" or o.st == "acc") then
    -- a skilling call is never taken by one crafter: anyone just sends something
    if O.Mine(o) then Add(L.MK_END, function() O.Cancel(o) end)
    else Add(L.MK_SENT, function() O.SendLeftover(o) end); Add(L.MK_WHISPER, Whisper(o.by)) end
  elseif o.st == "open" then
    if O.Mine(o) then Add(L.MK_CANCEL, function() O.Cancel(o) end)
    else Add(L.MK_ACCEPT, function() O.Accept(o) end); Add(L.MK_WHISPER, Whisper(o.by)) end
  elseif o.st == "acc" then
    if o.acc and ns.Names.Same(o.acc, me) then
      Add(L.MK_DELIVER, function() O.Deliver(o) end); Add(L.MK_RETURN, function() O.Return(o) end)
    elseif O.Mine(o) then
      Add(L.MK_WHISPER, Whisper(o.acc)); Add(L.MK_CANCEL, function() O.Cancel(o) end)
    end
  end
  return out
end

-- what the player can do with an entry: { { text, fn }, ... }
function MK.Actions(o)
  if IsOrder(o) then return OrderActions(o) end
  local L, M = ns.L, GM()
  local seek = M.IsSeek(o)
  local out = {}
  if M.Mine(o) then
    out[1] = { seek and L.MK_GOT or L.MK_SOLD, function() M.Done(o) end }
    out[2] = { L.MK_REMOVE, function() M.Remove(o) end }
    out[3] = { L.MK_RENEW, function() M.Renew(o) end }
  else
    local _, mine = M.Answers(o)
    if mine then
      out[1] = { seek and L.MK_UNHAVE or L.MK_UNWANT, function() M.Answer(o, false) end }
    else
      out[1] = { seek and L.MK_HAVE or L.MK_WANT, function() M.Answer(o, true) end }
    end
    out[2] = { L.MK_WHISPER, function() UI.Whisper(o.by) end }
  end
  return out
end

-- the actions as a menu (the dashboard's lines, a row's right click)
function MK.Menu(o, anchor)
  local items = { { text = MK.Label(o), isTitle = true } }
  for _, action in ipairs(MK.Actions(o)) do items[#items + 1] = { text = action[1], onClick = action[2] } end
  -- an item a guild recipe makes: its recipe and crafters in the professions tab
  local it = type(o.it) == "number" and o.it or nil
  if it and GO().Craftable(it) and UI.ShowInProfessions then
    items[#items + 1] = { text = ns.L.MK_IN_PROFESSIONS, onClick = function()
      UI.ShowInProfessions(GetItemInfo(it) or o.txt or "")
    end }
  end
  W.OpenMenu(anchor or UI.CursorAnchor(), items, 220)
end

-- the lists ------------------------------------------------------------------------------------------------

local function SeekList(filter)
  local O, M = GO(), GM()
  local list = {}
  for _, o in ipairs(O.List()) do
    local ok = filter == "all"
      or (filter == "forme" and O.ForMe(o))
      or (filter == "items" and (o.it or o.cat))
      or (filter == "services" and not o.it and not o.cat)
      or (filter == "mine" and (O.Mine(o) or (o.acc and ns.Names.Same(o.acc, ns.PlayerName()))))
    if ok then list[#list + 1] = o end
  end
  for _, o in ipairs(M.List("seek")) do
    local ok = filter == "all"
      or (filter == "forme" and M.ForMe(o))
      or (filter == "items" and o.it)
      or (filter == "services" and not o.it)
      or (filter == "mine" and (M.Mine(o) or select(2, M.Answers(o))))
    if ok then list[#list + 1] = o end
  end
  local function Rank(o) return IsOrder(o) and STATUS_RANK[o.st] or 1 end
  table.sort(list, function(a, b)
    if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
    if (a.c or 0) ~= (b.c or 0) then return (a.c or 0) > (b.c or 0) end
    return a.id > b.id
  end)
  return list
end

local function OfferList(filter)
  local M = GM()
  if filter == "mine" then return M.List("offer", true) end
  local list = {}
  for _, o in ipairs(M.List("offer")) do
    if filter == "all" or (filter == "items" and o.it) or (filter == "services" and not o.it) then list[#list + 1] = o end
  end
  return list
end

local function CountSeek() return #GO().List() + #GM().List("seek") end
local function CountOffer() return #GM().List("offer") end

-- building blocks -----------------------------------------------------------------------------------------

local function Hinted(box, hint)
  box.Hint = W.Text(box, "GameFontDisableSmall", hint)
  box.Hint:SetPoint("LEFT", 2, 0)
  box.Hint:SetPoint("RIGHT", -2, 0)
  box.Hint:SetJustifyH("LEFT")
  box.Hint:SetWordWrap(false)
  local function Update(self) self.Hint:SetShown((self:GetText() or "") == "" and not self:HasFocus()) end
  box:HookScript("OnTextChanged", Update)
  box:HookScript("OnEditFocusGained", Update)
  box:HookScript("OnEditFocusLost", Update)
  return box
end

local function Check(parent, label, title, tip, onClick)
  local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate"))
  check:SetSize(22, 22)
  check.Label = W.Text(parent, "GameFontHighlightSmall", label)
  check.Label:SetPoint("LEFT", check, "RIGHT", 1, 0)
  check:SetScript("OnClick", function(self) if onClick then onClick(self:GetChecked() and true or false) end end)
  W.Tooltip(check, title, tip)
  return check
end

-- the suggestion list under an item box: build(text) gives the entries, pick(entry) takes one
local function Suggestions(parent, box, build, pick)
  local drop = W.Box(parent, 0.04, 0.98)
  drop:SetFrameStrata("DIALOG")
  drop:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -4, -2)
  drop:SetWidth(360)
  drop:Hide()
  drop.buttons, drop.items, drop.sel = {}, {}, 0
  local function Paint() for i, b in ipairs(drop.buttons) do b.Hl:SetShown(i == drop.sel) end end
  for i = 1, SUG_N do
    local b = ns.CreateFrame("Button", nil, drop)
    b:SetHeight(SUG_H)
    b:SetPoint("TOPLEFT", 3, -3 - (i - 1) * SUG_H)
    b:SetPoint("RIGHT", drop, "RIGHT", -3, 0)
    b.Hl = b:CreateTexture(nil, "BACKGROUND")
    b.Hl:SetAllPoints()
    b.Hl:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.2)
    b.Hl:Hide()
    b.Icon = b:CreateTexture(nil, "ARTWORK")
    b.Icon:SetSize(16, 16)
    b.Icon:SetPoint("LEFT", 4, 0)
    b.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.Info = W.Text(b, "GameFontDisableSmall")
    b.Info:SetPoint("RIGHT", -6, 0)
    b.Name = W.Text(b, "GameFontHighlightSmall")
    b.Name:SetPoint("LEFT", b.Icon, "RIGHT", 6, 0)
    b.Name:SetPoint("RIGHT", b.Info, "LEFT", -6, 0)
    b.Name:SetJustifyH("LEFT")
    b.Name:SetWordWrap(false)
    b:SetScript("OnEnter", function() drop.sel = i; Paint() end)
    b:SetScript("OnClick", function() local e = drop.items[i]; drop:Hide(); if e then pick(e) end end)
    drop.buttons[i] = b
  end
  function drop:Update(text, preselect)
    local L = ns.L
    local list = text:find("|H", 1, true) and {} or build(text)
    self.items = list
    for i, b in ipairs(self.buttons) do
      local e = list[i]
      b:SetShown(e ~= nil)
      if e then
        if e.svc then
          b.Icon:SetTexture(e.icon)
          b.Name:SetText("|cff80c0ff" .. e.name .. "|r")
          b.Info:SetText(Gray(L.MK_SERVICE))
        elseif e.cat then
          b.Icon:SetTexture(GO().GROUPS[e.cat].icon)
          b.Name:SetText("|cffffd100" .. e.name .. "|r")
          b.Info:SetText("|cffb080ff" .. L.MK_GROUP .. "|r")
        else
          b.Icon:SetTexture(GM().Icon({ it = e.id }))
          b.Name:SetText(e.color and (e.color .. e.name .. "|r") or e.name)
          b.Info:SetText((e.crafters or 0) > 0 and Green(L.MK_SUG_CRAFTERS:format(e.crafters)) or "")
        end
      end
    end
    self.sel = (preselect and #list > 0) and 1 or 0
    Paint()
    self:SetHeight(#list * SUG_H + 6)
    self:SetShown(#list > 0)
  end
  function drop:Move(delta)
    if not self:IsShown() then return end
    self.sel = math.max(1, math.min(#self.items, self.sel + delta))
    Paint()
  end
  -- Enter or Tab: takes the marked entry; false when none is marked
  function drop:Take()
    local e = self:IsShown() and self.items[self.sel]
    self:Hide()
    if e then pick(e) return true end
    return false
  end
  box:SetScript("OnArrowPressed", function(_, key) drop:Move(key == "UP" and -1 or key == "DOWN" and 1 or 0) end)
  box:SetScript("OnEscapePressed", function(self) if drop:IsShown() then drop:Hide() else self:ClearFocus() end end)
  box:HookScript("OnEditFocusLost", function()
    -- a click on the list takes the focus first: let the click land
    C_Timer.After(0.3, function() if not box:HasFocus() and not drop:IsMouseOver() then drop:Hide() end end)
  end)
  parent:HookScript("OnHide", function() drop:Hide() end)
  return drop
end

-- (the reserve window uses the same list: UI/SoftResWindow.lua)
MK.Suggestions = Suggestions

local function List(parent, top)
  local list = W.ScrollList(parent, ROW_H, function(row)
    row.Icon = W.Icon(row, 26)
    row.Icon.Border:SetPoint("LEFT", 4, 0)
    local function Click(self) local a = self.action; if a then a[2]() end end
    row.B1 = W.Button(row, "", Click, BTN_W, { small = true })
    row.B1:SetHeight(20)
    row.B1:SetPoint("RIGHT", -4, 0)
    row.B2 = W.Button(row, "", Click, BTN_W, { small = true })
    row.B2:SetHeight(20)
    row.B2:SetPoint("RIGHT", row.B1, "LEFT", -4, 0)
    row.Title = W.Text(row, "GameFontHighlightSmall")
    row.Title:SetPoint("TOPLEFT", 40, -4)
    row.Title:SetPoint("RIGHT", row.B2, "LEFT", -8, 0)
    row.Title:SetJustifyH("LEFT")
    row.Title:SetWordWrap(false)
    row.Meta = W.Text(row, "GameFontDisableSmall")
    row.Meta:SetPoint("TOPLEFT", 40, -19)
    row.Meta:SetPoint("RIGHT", row.B2, "LEFT", -8, 0)
    row.Meta:SetJustifyH("LEFT")
    row.Meta:SetWordWrap(false)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      if not self.entry then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      MK.Tooltip(GameTooltip, self.entry)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
      if button == "RightButton" and self.entry then MK.Menu(self.entry, self) end
    end)
  end, function(row, o)
    row.entry = o
    row.Icon:SetTexture(MK.Icon(o))
    local title, meta = MK.RowText(o)
    row.Title:SetText(title)
    row.Meta:SetText(meta)
    local actions = MK.Actions(o)
    for i, button in ipairs({ row.B1, row.B2 }) do
      local a = actions[i]
      button.action = a
      button:SetShown(a ~= nil)
      if a then button:SetText(a[1]) end
    end
  end)
  list:Place(0, top, 0, 0)
  list.Empty = W.Text(parent, "GameFontDisableSmall")
  list.Empty:SetPoint("TOPLEFT", 6, top - 8)
  return list
end

-- the "Looking for" half --------------------------------------------------------------------------------

local function BuildSeek(inst, f)
  local L = ns.L
  local picked -- { id, cat, svc, text }: the suggestion taken, while the box still shows its text

  f.What = Hinted(W.EditBox(f, 260), L.MK_SEEK_HINT)
  f.What:SetPoint("TOPLEFT", 6, -4)
  f.What:SetMaxLetters(255)
  f.Qty = W.EditBox(f, 40, true)
  f.Qty:SetPoint("LEFT", f.What, "RIGHT", 8, 0)
  f.Qty:SetMaxLetters(4)
  f.Qty:SetText("1")
  W.Tooltip(f.Qty, L.MK_QTY, L.MK_SEEK_QTY_TIP)
  f.Create = W.Button(f, L.MK_CREATE_SEEK, nil, 120, { small = true })
  f.Create:SetPoint("TOPRIGHT", -4, -3)
  f.Note = Hinted(W.EditBox(f, 100), L.MK_NOTE_HINT)
  f.Note:SetPoint("LEFT", f.Qty, "RIGHT", 8, 0)
  f.Note:SetPoint("RIGHT", f.Create, "LEFT", -10, 0)
  f.Note:SetMaxLetters(150)

  f.Filter = W.Segmented(f, { { text = L.MK_F_ALL, value = "all" }, { text = L.MK_F_FORME, value = "forme" },
    { text = L.MK_F_ITEMS, value = "items" }, { text = L.MK_F_SERVICES, value = "services" },
    { text = L.MK_F_MINE, value = "mine" } }, function(value)
      f.filter = value
      inst:Refresh()
    end)
  f.Filter:SetPoint("TOPLEFT", 2, -32)
  f.filter = "all"
  f.Filter:SetValue("all")

  f.Skill = Check(f, L.MK_SKILL, L.MK_SKILL_LONG, L.MK_SKILL_TIP, function(on)
    -- ticked with an empty box: the material groups right away
    if on and f.What:GetText() == "" then
      f.What:SetFocus()
      f.Drop:Update("", true)
    end
  end)
  f.Skill:SetPoint("LEFT", f.Filter, "RIGHT", 14, 0)
  f.Mats = Check(f, L.MK_MATS_MINE, L.MK_MATS_MINE, L.MK_MATS_TIP)
  f.Mats:SetPoint("LEFT", f.Skill.Label, "RIGHT", 10, 0)
  f.NotifyAll = Check(f, L.MK_NOTIFY_ALL, L.MK_NOTIFY_ALL, L.MK_NOTIFY_ALL_TIP, function(on) ns.Settings().orderNotifyAll = on end)
  f.NotifyAll:SetPoint("LEFT", f.Mats.Label, "RIGHT", 10, 0)
  f.Popup = Check(f, L.MK_POPUP, L.MK_POPUP, L.MK_POPUP_SEEK_TIP, function(on) ns.Settings().orderPopup = on end)
  f.Popup:SetPoint("LEFT", f.NotifyAll.Label, "RIGHT", 10, 0)

  local function Pick(e)
    local text = e.name
    if e.id then
      local _, link = GetItemInfo(e.id)
      text = link or e.name
    end
    picked = { id = e.id, cat = e.cat, svc = e.svc, text = text }
    f.What.quiet = true
    f.What:SetText(text)
    f.What.quiet = nil
    if e.cat then
      f.Skill:SetChecked(true) -- a group only makes sense as a skilling call
      f.Note:SetFocus()
    elseif e.svc then
      f.Note:SetFocus()
    else
      f.Qty:SetFocus()
      f.Qty:HighlightText()
    end
  end
  f.Drop = Suggestions(f, f.What, function(text)
    local list = {}
    local skill = f.Skill:GetChecked()
    if not skill then
      for _, s in ipairs(GM().SuggestServices(text)) do list[#list + 1] = s end
    end
    for _, g in ipairs(GO().SuggestGroups(text, skill)) do list[#list + 1] = g end
    for _, e in ipairs(ns.MarketItems.Suggest(text, SUG_N - #list)) do list[#list + 1] = e end
    return list
  end, Pick)
  f.What:HookScript("OnTextChanged", function(self, userInput)
    if self.quiet then return end
    picked = nil
    if userInput then f.Drop:Update(self:GetText(), true) else f.Drop:Hide() end
  end)

  -- One form for everything wanted: a skilling call (ticked, or a material group), a crafting order (an
  -- item a recipe makes), else a plain request for an item or a service.
  local function Submit()
    local text = f.What:GetText()
    local still = picked and text == picked.text
    local sk = f.Skill:GetChecked()
    local cat = still and picked.cat or GO().GroupByName(text)
    local it = still and picked.id or nil
    if not (sk or cat) and not (still and picked.svc) and not GM().ServiceOf(text) then
      it = it or ns.MarketItems.Resolve(text)
    end
    local o, why
    if sk or cat or (it and GO().Craftable(it)) then
      o, why = GO().Create(text, f.Qty:GetText(), f.Note:GetText(), f.Mats:GetChecked(), it, sk, cat)
    else
      o, why = GM().Create(text, f.Qty:GetText(), nil, f.Note:GetText(), it, true)
    end
    if not o then
      ns.Print(why == "guild" and L.MK_ERR_GUILD or L.MK_ERR_EMPTY)
      return
    end
    for _, box in ipairs({ f.What, f.Note, f.Qty }) do box:SetText(""); box:ClearFocus() end
    f.Qty:SetText("1")
    f.Skill:SetChecked(false)
    f.Mats:SetChecked(false)
    picked = nil
    f.Drop:Hide()
    if f.filter ~= "all" and f.filter ~= "mine" then
      f.filter = "all"
      f.Filter:SetValue("all")
    end
    inst:Refresh()
  end
  f.Create:SetScript("OnClick", Submit)
  f.What:SetScript("OnEnterPressed", function() if not f.Drop:Take() then Submit() end end)
  f.What:SetScript("OnTabPressed", function() if not f.Drop:Take() then f.Qty:SetFocus() end end)
  f.Qty:SetScript("OnEnterPressed", Submit)
  f.Note:SetScript("OnEnterPressed", Submit)
  f.Qty:SetScript("OnTabPressed", function() f.Note:SetFocus() end)
  f.Note:SetScript("OnTabPressed", function() f.What:SetFocus() end)

  -- an item ordered from elsewhere (the professions tab's menus, MK.Order): ready to send, quantity next
  function f:Prefill(id, text, note)
    picked = { id = id, text = text }
    f.What.quiet = true
    f.What:SetText(text)
    f.What.quiet = nil
    f.Drop:Hide()
    f.Skill:SetChecked(false)
    f.Note:SetText(note or "")
    f.Qty:SetText("1")
    f.Qty:SetFocus()
    f.Qty:HighlightText()
  end

  -- a shift-clicked item (bags, chat, tooltips) while this half shows
  function f:TakeItem(id, link)
    picked = nil
    f.What.quiet = true
    f.What:SetText(link)
    f.What.quiet = nil
    f.Drop:Hide()
    f.Qty:SetFocus()
    f.Qty:HighlightText()
  end

  f.List = List(f, -60)

  function f:Refresh()
    local list = SeekList(self.filter)
    self.List:SetItems(list)
    self.List.Empty:SetShown(#list == 0)
    self.List.Empty:SetText(self.filter == "mine" and L.MK_EMPTY_MINE or L.MK_EMPTY_SEEK)
    self.NotifyAll:SetChecked(ns.Settings().orderNotifyAll == true)
    self.Popup:SetChecked(ns.Settings().orderPopup ~= false)
    return list
  end
end

-- the "Offering" half ---------------------------------------------------------------------------------------

local function BuildOffer(inst, f)
  local L = ns.L
  local picked -- { id, text }: the item taken, while the box shows it

  f.SlotBorder = ns.CreateFrame("Button", nil, f)
  f.SlotBorder:SetSize(22, 22)
  f.SlotBorder:SetPoint("TOPLEFT", 4, -3)
  f.Slot = f.SlotBorder:CreateTexture(nil, "ARTWORK")
  f.Slot:SetAllPoints()
  f.Slot:SetTexture(EMPTY_SLOT)
  f.Slot:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  W.Tooltip(f.SlotBorder, L.MK_SLOT, L.MK_SLOT_TIP)
  f.What = Hinted(W.EditBox(f, 220), L.MK_WHAT_HINT)
  f.What:SetPoint("LEFT", f.SlotBorder, "RIGHT", 10, 0)
  f.What:SetMaxLetters(255)
  f.Qty = W.EditBox(f, 40, true)
  f.Qty:SetPoint("LEFT", f.What, "RIGHT", 8, 0)
  f.Qty:SetMaxLetters(4)
  f.Qty:SetText("1")
  W.Tooltip(f.Qty, L.MK_QTY, L.MK_QTY_TIP)
  f.Price = Hinted(W.EditBox(f, 110), L.MK_PRICE_HINT)
  f.Price:SetPoint("LEFT", f.Qty, "RIGHT", 8, 0)
  f.Price:SetMaxLetters(30)
  f.Create = W.Button(f, L.MK_CREATE_OFFER, nil, 120, { small = true })
  f.Create:SetPoint("TOPRIGHT", -4, -3)
  f.Note = Hinted(W.EditBox(f, 100), L.MK_NOTE_HINT)
  f.Note:SetPoint("LEFT", f.Price, "RIGHT", 8, 0)
  f.Note:SetPoint("RIGHT", f.Create, "LEFT", -10, 0)
  f.Note:SetMaxLetters(150)

  local function SetItem(id, link)
    local name, l = GetItemInfo(id)
    picked = { id = id, text = link or l or name or ("item:" .. id) }
    f.What.quiet = true
    f.What:SetText(picked.text)
    f.What.quiet = nil
    f.What:ClearFocus()
    f.Slot:SetTexture(GM().Icon({ it = id }))
    f.Drop:Hide()
    f.Price:SetFocus()
  end
  local function TakeCursor()
    local what, id, link = GetCursorInfo()
    if what ~= "item" or not id then return false end
    ClearCursor()
    SetItem(id, link)
    return true
  end
  f.SlotBorder:SetScript("OnReceiveDrag", TakeCursor)
  f.SlotBorder:SetScript("OnClick", function() if not TakeCursor() then f.What:SetFocus() end end)
  f.What:SetScript("OnReceiveDrag", TakeCursor)
  f.What:HookScript("OnMouseUp", function() TakeCursor() end)

  f.Drop = Suggestions(f, f.What, function(text)
    local list = {}
    for _, s in ipairs(GM().SuggestServices(text)) do list[#list + 1] = s end
    for _, e in ipairs(ns.MarketItems.Suggest(text, SUG_N - #list)) do list[#list + 1] = e end
    return list
  end, function(e)
    if e.svc then
      f.What.quiet = true
      f.What:SetText(e.name)
      f.What.quiet = nil
      f.Price:SetFocus()
    else
      SetItem(e.id)
    end
  end)
  f.What:HookScript("OnTextChanged", function(self, userInput)
    if self.quiet then return end
    picked = nil
    f.Slot:SetTexture(EMPTY_SLOT)
    -- nothing marked: Enter keeps the typed text (a service)
    if userInput then f.Drop:Update(self:GetText(), false) else f.Drop:Hide() end
  end)

  f.Filter = W.Segmented(f, { { text = L.MK_F_ALL, value = "all" }, { text = L.MK_F_ITEMS, value = "items" },
    { text = L.MK_F_SERVICES, value = "services" }, { text = L.MK_F_MINE, value = "mine" } }, function(value)
      f.filter = value
      inst:Refresh()
    end)
  f.Filter:SetPoint("TOPLEFT", 2, -32)
  f.filter = "all"
  f.Filter:SetValue("all")
  f.Notify = Check(f, L.MK_NOTIFY, L.MK_NOTIFY, L.MK_NOTIFY_TIP, function(on) ns.Settings().marketNotify = on end)
  f.Notify:SetPoint("LEFT", f.Filter, "RIGHT", 14, 0)
  f.Popup = Check(f, L.MK_POPUP, L.MK_POPUP, L.MK_POPUP_OFFER_TIP, function(on) ns.Settings().marketPopup = on end)
  f.Popup:SetPoint("LEFT", f.Notify.Label, "RIGHT", 10, 0)

  local function Submit()
    local still = picked and f.What:GetText() == picked.text
    local o, why = GM().Create(f.What:GetText(), f.Qty:GetText(), f.Price:GetText(), f.Note:GetText(),
      still and picked.id or nil, false)
    if not o then
      ns.Print(why == "guild" and L.MK_ERR_GUILD or L.MK_ERR_EMPTY)
      return
    end
    for _, box in ipairs({ f.What, f.Price, f.Note, f.Qty }) do box:SetText(""); box:ClearFocus() end
    f.Qty:SetText("1")
    picked = nil
    f.Slot:SetTexture(EMPTY_SLOT)
    f.Drop:Hide()
    if f.filter == "services" and o.it or f.filter == "items" and not o.it then
      f.filter = "all"
      f.Filter:SetValue("all")
    end
    inst:Refresh()
  end
  f.Create:SetScript("OnClick", Submit)
  f.What:SetScript("OnEnterPressed", function() if not f.Drop:Take() then f.Price:SetFocus() end end)
  f.What:SetScript("OnTabPressed", function() if not f.Drop:Take() then f.Qty:SetFocus() end end)
  for _, box in ipairs({ f.Qty, f.Price, f.Note }) do box:SetScript("OnEnterPressed", Submit) end
  f.Qty:SetScript("OnTabPressed", function() f.Price:SetFocus() end)
  f.Price:SetScript("OnTabPressed", function() f.Note:SetFocus() end)
  f.Note:SetScript("OnTabPressed", function() f.What:SetFocus() end)

  function f:TakeItem(id, link) SetItem(id, link) end

  f.List = List(f, -60)

  function f:Refresh()
    local list = OfferList(self.filter)
    self.List:SetItems(list)
    self.List.Empty:SetShown(#list == 0)
    self.List.Empty:SetText(self.filter == "mine" and L.MK_EMPTY_MINE or L.MK_EMPTY_OFFER)
    self.Notify:SetChecked(ns.Settings().marketNotify ~= false)
    self.Popup:SetChecked(ns.Settings().marketPopup ~= false)
    return list
  end
end

-- one marketplace (in the tab, or in the window of its own) ---------------------------------------------

local function Build(page)
  local L = ns.L
  local inst = { subs = {} }
  instances[#instances + 1] = inst
  inst.body = page.Body
  inst.Sub = page:Left(W.Segmented(page.Bar, { { text = L.MK_TAG_SEEK, value = "seek" }, { text = L.MK_TAG_OFFER, value = "offer" } },
    function(value) inst:ShowSub(value) end))
  W.Tooltip(inst.Sub, L.MK_TITLE, L.MK_SUBS_TIP)
  inst.Count = page:Fill(W.Text(page.Bar, "GameFontDisableSmall"))
  inst.Count:SetJustifyH("RIGHT")
  for _, key in ipairs({ "seek", "offer" }) do
    local f = ns.CreateFrame("Frame", nil, page.Body)
    f:SetAllPoints()
    f:Hide()
    inst.subs[key] = f
  end
  BuildSeek(inst, inst.subs.seek)
  BuildOffer(inst, inst.subs.offer)

  function inst:ShowSub(key)
    if not self.subs[key] then return end
    self.current = key
    ns.Settings().marketSub = key
    self.Sub:SetValue(key)
    for k, f in pairs(self.subs) do f:SetShown(k == key) end
    self:Refresh()
  end

  function inst:Visible() return self.body:IsVisible() end

  function inst:Refresh()
    if not self:Visible() then return end
    self.Sub:SetLabel("seek", L.MK_TAG_SEEK .. "  " .. Gray("(" .. CountSeek() .. ")"))
    self.Sub:SetLabel("offer", L.MK_TAG_OFFER .. "  " .. Gray("(" .. CountOffer() .. ")"))
    local f = self.subs[self.current]
    local list = f and f:Refresh() or {}
    self.Count:SetText(Gray(L.MK_COUNT:format(#list)))
  end

  inst:ShowSub(ns.Settings().marketSub == "offer" and "offer" or "seek")
  return inst
end

local function Each(fn)
  for _, inst in ipairs(instances) do if inst:Visible() then ns.SafeCall(fn, inst) end end
end

for _, event in ipairs({ "MARKET", "ROSTER", "PROFS" }) do
  ns.On(event, function() Each(function(inst) inst:Refresh() end) end)
end

-- item names and icons come a moment after first use; bags change "you have N"
local ev = ns.CreateFrame("Frame")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
pcall(ev.RegisterEvent, ev, "BAG_UPDATE_DELAYED")
local soon
ev:SetScript("OnEvent", function(_, event, id)
  if soon then return end
  local shown = false
  for _, inst in ipairs(instances) do if inst:Visible() then shown = true end end
  if not shown then return end
  if event == "GET_ITEM_INFO_RECEIVED" then
    -- the background item walk loads thousands of items: only those on the lists matter
    local hit = false
    for _, list in ipairs({ GM().List(), GO().List() }) do
      for _, o in ipairs(list) do if o.it == id then hit = true break end end
    end
    if not hit then return end
  end
  soon = true
  C_Timer.After(0.3, function()
    soon = nil
    Each(function(inst) inst:Refresh() end)
  end)
end)

-- a shift-click on an item while a marketplace shows goes into its form (unless a chat line is typed)
if rawget(_G, "HandleModifiedItemClick") then
  hooksecurefunc("HandleModifiedItemClick", function(link)
    if type(link) ~= "string" or not IsShiftKeyDown() then return end
    local id = tonumber(link:match("item:(%d+)"))
    if not id then return end
    for _, inst in ipairs(instances) do
      local f = inst:Visible() and inst.subs[inst.current]
      if f then
        local chat = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
        if not chat or f.What:HasFocus() then f:TakeItem(id, link) end
        return
      end
    end
  end)
end

-- the tab ---------------------------------------------------------------------------------------------------

local tabInst
UI.RegisterTab("market", 4.5, "MK_TITLE", function(panel)
  tabInst = Build(W.Page(panel))
  return { Refresh = function() tabInst:Refresh() end }
end)

-- the window of its own (the guild window closed) ---------------------------------------------------------

local win, winInst
local function BuildWindow()
  local L = ns.L
  win = W.Box(UIParent, 0.06, 0.92)
  local f = win
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetSize(860, 540)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().marketPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().marketPoint
  if type(saved) == "table" and saved[1] then
    f:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    f:SetPoint("CENTER", 0, 40)
  end
  local close = ns.CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  _G.UnbrokenGMMarket = f
  tinsert(UISpecialFrames, "UnbrokenGMMarket")
  f.Title = W.Text(f, "GameFontNormalLarge", L.MK_TITLE)
  f.Title:SetPoint("TOPLEFT", 12, -12)
  f.Sub = W.Text(f, "GameFontDisableSmall", L.MK_SUB)
  f.Sub:SetPoint("LEFT", f.Title, "RIGHT", 10, -1)
  -- the page's toolbar starts right of a portrait the window has not: moved left by that much
  local inner = ns.CreateFrame("Frame", nil, f)
  inner:SetPoint("TOPLEFT", 12 - W.BAR_X, -38)
  inner:SetPoint("BOTTOMRIGHT", -12, 12)
  local page = W.Page(inner)
  page.Body:SetPoint("TOPLEFT", inner, "TOPLEFT", W.BAR_X, -(W.BAR_H + 6))
  winInst = Build(page)
  f:SetScript("OnShow", function(self)
    self:Raise()
    winInst:Refresh()
  end)
  f:Hide()
end

-- Shows the marketplace: the tab with the guild window open, else the window of its own.
-- sub: "seek" / "offer", ready for a new entry of that kind
function MK.Show(sub)
  local inst
  if UI.IsShown() then
    UI.SelectTab("market")
    inst = tabInst
  else
    if not win then BuildWindow() end
    win:Show()
    inst = winInst
  end
  if not inst then return end
  if sub == "seek" or sub == "offer" then
    inst:ShowSub(sub)
    inst.subs[sub].What:SetFocus()
  end
  inst:Refresh()
  return inst
end

-- Opens "Looking for" with an item filled in (the professions tab's right-click menus): the player sets
-- the quantity and sends it; an item a guild recipe makes becomes a crafting order. note: optional.
function MK.Order(itemID, name, note)
  if type(itemID) ~= "number" then return end
  local _, link = GetItemInfo(itemID)
  local inst = MK.Show("seek")
  local f = inst and inst.subs and inst.subs.seek
  if f and f.Prefill then f:Prefill(itemID, link or name or ("item:" .. itemID), note) end
end

function MK.Toggle()
  if win and win:IsShown() then win:Hide() else MK.Show() end
end

function MK.Refresh() Each(function(inst) inst:Refresh() end) end

SLASH_UNBROKENGMMARKET1 = "/markt"
SLASH_UNBROKENGMMARKET2 = "/ugmmarket"
SLASH_UNBROKENGMMARKET3 = "/gco"
SlashCmdList.UNBROKENGMMARKET = function() MK.Toggle() end

-- the popup -----------------------------------------------------------------------------------------------
-- A small window for a new entry of someone else; it closes by itself after a while, can be dragged, and
-- switched off right in it or with the "Popup" check of each half. Nothing pops up in combat: the newest
-- one waits until the fight is over.

local SHOW_FOR = 25
local pop, popEntry, popMore, popHideAt, popPending = nil, nil, 0, 0, nil

local function PopupFor(o)
  local L = ns.L
  if IsOrder(o) then
    return o.sk and L.MK_POPUP_SKILL or L.MK_POPUP_ORDER, "orderPopup"
  end
  if GM().IsSeek(o) then return o.it and L.MK_POPUP_SEEK_ITEM or L.MK_POPUP_SEEK_SERVICE, "orderPopup" end
  return o.it and L.MK_POPUP_OFFER_ITEM or L.MK_POPUP_OFFER_SERVICE, "marketPopup"
end

local function BuildPopup()
  local L = ns.L
  pop = W.Box(UIParent, 0.06, 0.95)
  pop:SetFrameStrata("DIALOG")
  pop:SetSize(380, 96)
  pop:SetClampedToScreen(true)
  local pos = ns.Settings().marketPopupPos
  if type(pos) == "table" and pos[1] then pop:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else pop:SetPoint("TOP", 0, -140) end
  pop:EnableMouse(true)
  pop:SetMovable(true)
  pop:RegisterForDrag("LeftButton")
  pop:SetScript("OnDragStart", pop.StartMoving)
  pop:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    ns.Settings().marketPopupPos = { point, rel, x, y }
  end)
  pop:SetScript("OnEnter", function(self)
    if not popEntry then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    MK.Tooltip(GameTooltip, popEntry)
    GameTooltip:Show()
  end)
  pop:SetScript("OnLeave", function() GameTooltip:Hide() end)
  pop.Icon = W.Icon(pop, 32)
  pop.Icon.Border:SetPoint("TOPLEFT", 10, -10)
  local close = ns.CreateFrame("Button", nil, pop, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() pop:Hide() end)
  pop.Head = W.Text(pop, "GameFontNormalSmall")
  pop.Head:SetPoint("TOPLEFT", pop.Icon, "TOPRIGHT", 8, 0)
  pop.Head:SetPoint("RIGHT", close, "LEFT", -4, 0)
  pop.Head:SetJustifyH("LEFT")
  pop.Head:SetWordWrap(false)
  pop.Text = W.Text(pop, "GameFontHighlightSmall")
  pop.Text:SetPoint("TOPLEFT", pop.Head, "BOTTOMLEFT", 0, -3)
  pop.Text:SetPoint("RIGHT", -10, 0)
  pop.Text:SetJustifyH("LEFT")
  pop.Text:SetJustifyV("TOP")
  pop.Text:SetHeight(26)
  pop.Text:SetWordWrap(true)
  pop.Show = W.Button(pop, L.MK_POPUP_SHOW, function()
    local o = popEntry
    pop:Hide()
    if o then MK.Show((IsOrder(o) or GM().IsSeek(o)) and "seek" or "offer") end
  end, 90, { small = true })
  pop.Show:SetHeight(20)
  pop.Show:SetPoint("BOTTOMRIGHT", -8, 8)
  pop.Act = W.Button(pop, "", function(self)
    local a = self.action
    pop:Hide()
    if a then a[2]() end
  end, 100, { small = true })
  pop.Act:SetHeight(20)
  pop.Act:SetPoint("RIGHT", pop.Show, "LEFT", -6, 0)
  pop.Off = W.Button(pop, L.MK_POPUP_OFF, function()
    local o = popEntry
    pop:Hide()
    if not o then return end
    local _, key = PopupFor(o)
    ns.Settings()[key] = false
    ns.Print(key == "orderPopup" and L.MK_POPUP_OFF_SEEK_MSG or L.MK_POPUP_OFF_OFFER_MSG)
    MK.Refresh()
  end, 110, { small = true })
  pop.Off:SetHeight(20)
  pop.Off:SetPoint("BOTTOMLEFT", 8, 8)
  pop:SetScript("OnUpdate", function(self)
    if GetTime() > popHideAt and not self:IsMouseOver() then self:Hide() end
  end)
  pop:SetScript("OnHide", function() popEntry, popMore = nil, 0 end)
  pop:Hide()
end

local function ShowPopup(o)
  local L = ns.L
  if not pop then BuildPopup() end
  local head = PopupFor(o)
  if pop:IsShown() and popEntry and popEntry ~= o then popMore = popMore + 1 end
  popEntry = o
  pop.Icon:SetTexture(MK.Icon(o))
  pop.Head:SetText(head .. (popMore > 0 and ("  " .. Gray(L.MK_POPUP_MORE:format(popMore))) or ""))
  local text = Colored(o.by) .. ": " .. MK.Label(o)
  if not IsOrder(o) and o.pr then text = text .. "  |cffffd100" .. o.pr .. "|r" end
  if o.note then text = text .. "  |cffffffff\"" .. o.note .. "\"|r" end
  pop.Text:SetText(text)
  local a = MK.Actions(o)[1]
  pop.Act.action = a
  pop.Act:SetShown(a ~= nil)
  if a then pop.Act:SetText(a[1]) end
  popHideAt = GetTime() + SHOW_FOR
  pop:Show()
  pop:Raise()
end

local function Wanted(o)
  local _, key = PopupFor(o)
  return ns.Settings()[key] ~= false
end

-- a new entry of someone else (Game/Market.lua, Game/Orders.lua); order: a crafting order or skilling call.
-- Never in combat: what comes during a fight waits for its end, all of it (the newest shown, "+N more").
function MK.Popup(o)
  if not Wanted(o) then return end
  if InCombatLockdown() then
    popPending = popPending or {}
    popPending[#popPending + 1] = o
    return
  end
  ShowPopup(o)
end

local combat = ns.CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function()
  local list = popPending
  popPending = nil
  C_Timer.After(1, function()
    if InCombatLockdown() then
      -- a new fight already: they wait again
      popPending = popPending or {}
      for _, o in ipairs(list or {}) do popPending[#popPending + 1] = o end
      return
    end
    for _, o in ipairs(list or {}) do
      -- still wanted, still running, switched on (a switch may have changed meanwhile)
      local live = IsOrder(o) and GO().Live(o) or (not IsOrder(o) and GM().Live(o))
      if live and Wanted(o) and ns.Now() - (o.u or o.c or 0) < 1800 then ns.SafeCall(ShowPopup, o) end
    end
  end)
end)
