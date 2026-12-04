-- The marketplace window (Game/Market.lua): put up an offer ("Offering") or a request ("Looking for"),
-- an item (shift-click, drag from the bags, or type its name) or a service (just type it), and see the
-- guild's with one-click answers. The dashboard shows the newest of both (UI/Dashboard.lua) and opens it.
-- /ugm market, /markt.
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local MK = {}
UI.Market = MK

local WIDTH, HEIGHT = 660, 520
local PAD = 12
local ROW_H = 36

local win
local kind = "offer"   -- what a new entry is: "offer" or "seek"
local filter = "all"   -- the list: "all", "offer", "seek", "mine"
local picked           -- { id, text }: the item taken, while the box shows it

local function Gray(text) return "|cff9a917f" .. text .. "|r" end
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

-- "Offering" green, "Looking for" orange
function MK.Tag(o)
  if ns.GameMarket.IsSeek(o) then return "|cffff9933" .. ns.L.MK_TAG_SEEK .. "|r" end
  return "|cff40c040" .. ns.L.MK_TAG_OFFER .. "|r"
end

-- the entry's tooltip (the dashboard's lines too)
function MK.Tooltip(tt, o)
  local L, GM = ns.L, ns.GameMarket
  local seek = GM.IsSeek(o)
  if o.it then
    tt:SetHyperlink("item:" .. o.it)
  else
    tt:SetText(o.txt, 0.5, 0.75, 1)
    tt:AddLine(L.MK_SERVICE, 0.7, 0.7, 0.7)
  end
  tt:AddLine(" ")
  tt:AddLine(MK.Tag(o) .. "  " .. Colored(o.by) .. "  ·  " .. Ago(o.c), 1, 1, 1)
  if o.it and (o.n or 1) > 1 then tt:AddLine(L.MK_QTY_LINE:format(o.n), 1, 1, 1) end
  if o.pr then tt:AddLine(L.MK_PRICE_LINE:format(o.pr), 1, 0.82, 0) end
  if o.note then tt:AddLine(o.note, 1, 1, 1, true) end
  local have = (seek and not GM.Mine(o)) and GM.Have(o) or 0
  if have > 0 then tt:AddLine(L.MK_YOU_HAVE:format(have), 0.25, 1, 0.25) end
  local answers = GM.Answers(o)
  if #answers > 0 then
    tt:AddLine(" ")
    tt:AddLine(seek and L.MK_HAD_BY or L.MK_WANTED_BY, 1, 0.82, 0)
    for _, who in ipairs(answers) do
      local m = ns.Roster.Find(who)
      local on = m and m.online
      tt:AddDoubleLine(Colored(who), on and L.MK_ONLINE or L.MK_OFFLINE, 1, 1, 1,
        on and 0.25 or 0.5, on and 1 or 0.5, on and 0.25 or 0.5)
    end
  end
end

-- the row's two lines: what (tag, item, price), who and the answers
function MK.RowText(o)
  local L, GM = ns.L, ns.GameMarket
  local seek = GM.IsSeek(o)
  local answers, mine = GM.Answers(o)
  local title = MK.Tag(o) .. "  " .. GM.Label(o) .. (o.pr and ("  |cffffd100" .. o.pr .. "|r") or "")
  local meta = { Colored(o.by), Ago(o.c) }
  if #answers > 0 then
    local names = {}
    for i = 1, math.min(3, #answers) do names[i] = Colored(answers[i]) end
    meta[#meta + 1] = (seek and L.MK_HAVE_IT_N or L.MK_WANT_IT_N):format(#answers,
      table.concat(names, ", ") .. (#answers > 3 and " …" or ""))
  end
  if mine then meta[#meta + 1] = "|cff40ff40" .. (seek and L.MK_YOU_HAVE_IT or L.MK_YOU_WANT_IT) .. "|r" end
  local have = (seek and not GM.Mine(o) and not mine) and GM.Have(o) or 0
  if have > 0 then meta[#meta + 1] = "|cff40ff40" .. L.MK_YOU_HAVE:format(have) .. "|r" end
  if o.note then meta[#meta + 1] = "|cffffffff\"" .. o.note .. "\"|r" end
  return title, table.concat(meta, Gray(" · "))
end

-- what the player can do with an entry: { { text, fn }, ... } (own: done, take down; others': the answer, whisper)
function MK.Actions(o)
  local L, GM = ns.L, ns.GameMarket
  local seek = GM.IsSeek(o)
  local out = {}
  if GM.Mine(o) then
    out[1] = { seek and L.MK_GOT or L.MK_SOLD, function() GM.Done(o) end }
    out[2] = { L.MK_REMOVE, function() GM.Remove(o) end }
    out[3] = { L.MK_RENEW, function() GM.Renew(o) end }
  else
    local _, mine = GM.Answers(o)
    if mine then
      out[1] = { seek and L.MK_UNHAVE or L.MK_UNWANT, function() GM.Answer(o, false) end }
    else
      out[1] = { seek and L.MK_HAVE or L.MK_WANT, function() GM.Answer(o, true) end }
    end
    out[2] = { L.MK_WHISPER, function() UI.Whisper(o.by) end }
  end
  return out
end

-- the actions as a menu (the dashboard's lines, a row's right click)
function MK.Menu(o, anchor)
  local items = { { text = ns.GameMarket.Label(o), isTitle = true } }
  for _, action in ipairs(MK.Actions(o)) do items[#items + 1] = { text = action[1], onClick = action[2] } end
  W.OpenMenu(anchor or UI.CursorAnchor(), items, 200)
end

-- building ---------------------------------------------------------------------------------------------

local function SetItem(id, link)
  local GetItemInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
  local name, l = GetItemInfo(id)
  link = link or l
  picked = { id = id, text = link or name or ("item:" .. id) }
  win.What.quiet = true
  win.What:SetText(picked.text)
  win.What.quiet = nil
  win.What:ClearFocus()
  win.Slot:SetTexture(ns.GameMarket.Icon({ it = id }))
  win.Price:SetFocus()
end

local function TakeCursor()
  local what, id, link = GetCursorInfo()
  if what ~= "item" or not id then return false end
  ClearCursor()
  SetItem(id, link)
  return true
end

local function Hinted(box, hint)
  box.Hint = W.Text(box, "GameFontDisableSmall", hint)
  box.Hint:SetPoint("LEFT", 2, 0)
  box.Hint:SetPoint("RIGHT", -2, 0)
  box.Hint:SetWordWrap(false)
  box:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  return box
end

local function Submit()
  local L = ns.L
  local still = picked and win.What:GetText() == picked.text
  local o, why = ns.GameMarket.Create(win.What:GetText(), win.Qty:GetText(), win.Price:GetText(), win.Note:GetText(),
    still and picked.id or nil, kind == "seek")
  if not o then
    ns.Print(why == "guild" and L.MK_ERR_GUILD or L.MK_ERR_EMPTY)
    return
  end
  for _, box in ipairs({ win.What, win.Price, win.Note }) do box:SetText(""); box:ClearFocus() end
  win.Qty:SetText("1")
  win.Qty:ClearFocus()
  picked = nil
  win.Slot:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
  -- the new entry in view
  if filter ~= "all" and filter ~= "mine" and filter ~= kind then
    filter = "all"
    win.Filter:SetValue(filter)
  end
  MK.Refresh()
end

local function Build()
  local L = ns.L
  win = W.Box(UIParent, 0.06, 0.92)
  local f = win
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
  f.Title:SetPoint("TOPLEFT", PAD, -PAD)
  f.Sub = W.Text(f, "GameFontDisableSmall", L.MK_SUB)
  f.Sub:SetPoint("LEFT", f.Title, "RIGHT", 10, -1)
  f.Sub:SetPoint("RIGHT", -36, 0)
  f.Sub:SetWordWrap(false)

  -- line 1: what a new entry is
  f.NewLabel = W.Text(f, "GameFontNormal", L.MK_NEW)
  f.NewLabel:SetPoint("TOPLEFT", PAD, -44)
  f.Kind = W.Segmented(f, { { text = L.MK_TAG_OFFER, value = "offer" }, { text = L.MK_TAG_SEEK, value = "seek" } },
    function(value)
      kind = value
      f.Create:SetText(value == "seek" and L.MK_CREATE_SEEK or L.MK_CREATE_OFFER)
    end)
  f.Kind:SetPoint("LEFT", f.NewLabel, "RIGHT", 10, 0)
  f.Kind:SetValue(kind)

  -- line 2: the item / service, quantity, price, note, put it up
  f.SlotBorder = ns.CreateFrame("Button", nil, f)
  f.SlotBorder:SetSize(22, 22)
  f.SlotBorder:SetPoint("TOPLEFT", PAD, -72)
  f.Slot = f.SlotBorder:CreateTexture(nil, "ARTWORK")
  f.Slot:SetAllPoints()
  f.Slot:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
  f.Slot:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.SlotBorder:SetScript("OnReceiveDrag", TakeCursor)
  f.SlotBorder:SetScript("OnClick", function() if not TakeCursor() then f.What:SetFocus() end end)
  W.Tooltip(f.SlotBorder, L.MK_SLOT, L.MK_SLOT_TIP)
  f.What = Hinted(W.EditBox(f, 200), L.MK_WHAT_HINT)
  f.What:SetPoint("LEFT", f.SlotBorder, "RIGHT", 10, 0)
  f.What:SetMaxLetters(255)
  f.What:SetScript("OnReceiveDrag", TakeCursor)
  f.What:HookScript("OnMouseUp", function() TakeCursor() end)
  f.What:HookScript("OnTextChanged", function(self)
    if self.quiet then return end
    if picked and self:GetText() ~= picked.text then
      picked = nil
      f.Slot:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
    end
  end)
  f.Qty = W.EditBox(f, 40, true)
  f.Qty:SetPoint("LEFT", f.What, "RIGHT", 8, 0)
  f.Qty:SetMaxLetters(4)
  f.Qty:SetText("1")
  W.Tooltip(f.Qty, L.MK_QTY, L.MK_QTY_TIP)
  f.Price = Hinted(W.EditBox(f, 100), L.MK_PRICE_HINT)
  f.Price:SetPoint("LEFT", f.Qty, "RIGHT", 8, 0)
  f.Price:SetMaxLetters(30)
  f.Create = W.Button(f, L.MK_CREATE_OFFER, Submit, 110, { small = true })
  f.Create:SetPoint("TOPRIGHT", -PAD, -71)
  f.Note = Hinted(W.EditBox(f, 100), L.MK_NOTE_HINT)
  f.Note:SetPoint("LEFT", f.Price, "RIGHT", 8, 0)
  f.Note:SetPoint("RIGHT", f.Create, "LEFT", -10, 0)
  f.Note:SetMaxLetters(150)
  for _, box in ipairs({ f.What, f.Qty, f.Price, f.Note }) do box:SetScript("OnEnterPressed", Submit) end
  f.What:SetScript("OnTabPressed", function() f.Qty:SetFocus() end)
  f.Qty:SetScript("OnTabPressed", function() f.Price:SetFocus() end)
  f.Price:SetScript("OnTabPressed", function() f.Note:SetFocus() end)
  f.Note:SetScript("OnTabPressed", function() f.What:SetFocus() end)
  -- a shift-click on an item while the window shows: into the box (unless a chat line is being typed)
  if rawget(_G, "HandleModifiedItemClick") then
    hooksecurefunc("HandleModifiedItemClick", function(link)
      if type(link) ~= "string" or not f:IsVisible() or not IsShiftKeyDown() then return end
      local id = tonumber(link:match("item:(%d+)"))
      if not id then return end
      local chat = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
      if chat and not f.What:HasFocus() then return end
      SetItem(id, link)
    end)
  end

  -- line 3: the list's filter, news in the chat
  f.Line = f:CreateTexture(nil, "ARTWORK")
  f.Line:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.3)
  f.Line:SetHeight(1)
  f.Line:SetPoint("TOPLEFT", PAD, -104)
  f.Line:SetPoint("TOPRIGHT", -PAD, -104)
  f.Filter = W.Segmented(f, { { text = L.MK_F_ALL, value = "all" }, { text = L.MK_TAG_OFFER, value = "offer" },
    { text = L.MK_TAG_SEEK, value = "seek" }, { text = L.MK_F_MINE, value = "mine" } },
    function(value)
      filter = value
      MK.Refresh()
    end)
  f.Filter:SetPoint("TOPLEFT", PAD, -114)
  f.Filter:SetValue(filter)
  f.Count = W.Text(f, "GameFontDisableSmall")
  f.Count:SetPoint("LEFT", f.Filter, "RIGHT", 10, 0)
  local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate"))
  check:SetSize(22, 22)
  check:SetScript("OnClick", function(self) ns.Settings().marketNotify = self:GetChecked() and true or false end)
  f.Notify = check
  local notifyLabel = W.Text(f, "GameFontHighlightSmall", L.MK_NOTIFY)
  notifyLabel:SetPoint("TOPRIGHT", -PAD, -118)
  check:SetPoint("RIGHT", notifyLabel, "LEFT", -2, 0)
  W.Tooltip(check, L.MK_NOTIFY, L.MK_NOTIFY_TIP)

  -- the list
  f.List = W.ScrollList(f, ROW_H, function(row)
    row.Icon = W.Icon(row, 26)
    row.Icon.Border:SetPoint("LEFT", 4, 0)
    row.B1 = W.Button(row, "", function(self) local a = self.action; if a then a[2]() end end, 86, { small = true })
    row.B1:SetHeight(20)
    row.B1:SetPoint("RIGHT", -4, 0)
    row.B2 = W.Button(row, "", function(self) local a = self.action; if a then a[2]() end end, 86, { small = true })
    row.B2:SetHeight(20)
    row.B2:SetPoint("RIGHT", row.B1, "LEFT", -4, 0)
    row.Title = W.Text(row, "GameFontHighlightSmall")
    row.Title:SetPoint("TOPLEFT", 40, -4)
    row.Title:SetPoint("RIGHT", row.B2, "LEFT", -8, 0)
    row.Title:SetWordWrap(false)
    row.Meta = W.Text(row, "GameFontDisableSmall")
    row.Meta:SetPoint("TOPLEFT", 40, -19)
    row.Meta:SetPoint("RIGHT", row.B2, "LEFT", -8, 0)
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
    row.Icon:SetTexture(ns.GameMarket.Icon(o))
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
  f.List:Place(PAD - 4, -142, -PAD, 14)
  f.Empty = W.Text(f, "GameFontDisableSmall")
  f.Empty:SetPoint("TOPLEFT", PAD, -150)

  f:SetScript("OnShow", function(self)
    self:Raise()
    MK.Refresh()
  end)
  f:Hide()
end

function MK.Refresh()
  if not (win and win:IsVisible()) then return end
  local L, GM = ns.L, ns.GameMarket
  local list
  if filter == "mine" then
    list = GM.List(nil, true)
  else
    list = GM.List(filter ~= "all" and filter or nil)
  end
  win.List:SetItems(list)
  win.Count:SetText(Gray(L.MK_COUNT:format(#list)))
  win.Empty:SetShown(#list == 0)
  win.Empty:SetText(filter == "mine" and L.MK_EMPTY_MINE or L.MK_EMPTY)
  win.Notify:SetChecked(ns.Settings().marketNotify ~= false)
end

-- Shows the window; newKind "offer" / "seek": ready for a new entry of that kind
function MK.Show(newKind)
  if not win then Build() end
  if newKind == "offer" or newKind == "seek" then
    kind = newKind
    win.Kind:SetValue(kind)
    win.Create:SetText(kind == "seek" and ns.L.MK_CREATE_SEEK or ns.L.MK_CREATE_OFFER)
  end
  win:Show()
  if newKind then win.What:SetFocus() end
end

function MK.Toggle()
  if win and win:IsShown() then win:Hide() else MK.Show() end
end

ns.On("MARKET", function() MK.Refresh() end)
ns.On("ROSTER", function() MK.Refresh() end)

SLASH_UNBROKENGMMARKET1 = "/markt"
SLASH_UNBROKENGMMARKET2 = "/ugmmarket"
SlashCmdList.UNBROKENGMMARKET = function() MK.Toggle() end
