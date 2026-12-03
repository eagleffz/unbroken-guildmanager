-- "Main & Twinks": every player sets the main and the twinks of their characters, officers those of
-- anyone (Game/Twinks.lua decides who may). Opens on a character: UI.Twinks.Open(name), without a name
-- the player's own. From the character page ("Edit" at the family) and /ugm twinks [name].
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local T = {}
UI.Twinks = T
local win

local function Colored(m)
  if type(m) == "table" then return W.ClassName(m.name, m.classFile) end
  local found = m and ns.Roster.Find(m)
  return found and W.ClassName(found.name, found.classFile) or (m or "?")
end

local function DateText(ts)
  if type(ts) ~= "number" or ts <= 0 then return "?" end
  return date("%d.%m.%Y", ts)
end

local function Say(ok, why)
  if ok then return end
  local text = ns.L["TWINK_ERR_" .. tostring(why):upper()]
  ns.Print(text or tostring(why))
end

local function Window()
  local frame = W.Box(UIParent, 0.06, 0.9)
  frame:SetFrameStrata("HIGH")
  frame:SetSize(400, 450)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint(1)
    ns.Settings().twinksPoint = { point, relPoint, x, y }
  end)
  local saved = ns.Settings().twinksPoint
  if type(saved) == "table" and saved[1] then
    frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
  else
    frame:SetPoint("CENTER", 0, 60)
  end
  frame.Title = W.Text(frame, "GameFontNormal", ns.L.TWINK_TITLE)
  frame.Title:SetPoint("TOPLEFT", 12, -10)
  local close = ns.CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  frame:Hide()
  return frame
end

local function Heading(parent, text, anchor, y)
  local heading = W.Text(parent, "GameFontNormal", text)
  heading:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
  return heading
end

local panels = {}

-- The controls, built into win (the window, or a box on the profile tab, UI/TabProfile.lua): the room
-- below 32 px from its top. Returns win with win:Select(name) and win:Refresh().
function T.Panel(win)
  local L = ns.L

  -- the character shown
  local label = W.Text(win, "GameFontHighlightSmall", L.TWINK_CHAR)
  label:SetPoint("TOPLEFT", 14, -40)
  win.Who = W.EditBox(win, 140)
  win.Who:SetPoint("LEFT", label, "RIGHT", 10, 0)
  win.Who:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    win:Select(self:GetText())
  end)
  win.ShowButton = W.Button(win, L.TWINK_SHOW, function() win:Select(win.Who:GetText()) end, 70, { small = true })
  win.ShowButton:SetPoint("LEFT", win.Who, "RIGHT", 6, 0)
  win.Me = W.Button(win, L.TWINK_ME, function() win:Select(ns.PlayerName()) end, 60, { small = true })
  win.Me:SetPoint("LEFT", win.ShowButton, "RIGHT", 4, 0)

  win.State = W.Text(win, "GameFontHighlightSmall")
  win.State:SetPoint("TOPLEFT", 14, -68)
  win.State:SetPoint("RIGHT", -14, 0)
  win.State:SetJustifyH("LEFT")
  win.State:SetWordWrap(true)
  win.State:SetSpacing(3)

  -- this character's main
  local mainHead = W.Text(win, "GameFontNormal", L.TWINK_MAIN_HEAD)
  mainHead:SetPoint("TOPLEFT", 14, -112)
  win.MainBox = W.EditBox(win, 140)
  win.MainBox:SetPoint("TOPLEFT", mainHead, "BOTTOMLEFT", 6, -6)
  win.SetMain = W.Button(win, L.TWINK_SET_MAIN, function()
    Say(ns.GameTwinks.Set(win.name, "alt", win.MainBox:GetText()))
    win.MainBox:ClearFocus()
  end, 150, { small = true })
  win.SetMain:SetPoint("LEFT", win.MainBox, "RIGHT", 8, 0)
  W.Tooltip(win.SetMain, L.TWINK_SET_MAIN, L.TWINK_SET_MAIN_TIP)
  win.MainBox:SetScript("OnEnterPressed", function() win.SetMain:Click() end)
  win.IsMain = W.Button(win, L.TWINK_IS_MAIN, function() Say(ns.GameTwinks.Set(win.name, "main")) end, 110, { small = true })
  win.IsMain:SetPoint("TOPLEFT", win.MainBox, "BOTTOMLEFT", -6, -6)
  W.Tooltip(win.IsMain, L.TWINK_IS_MAIN, L.TWINK_IS_MAIN_TIP)
  win.Solo = W.Button(win, L.TWINK_SOLO, function() Say(ns.GameTwinks.Set(win.name, "solo")) end, 110, { small = true })
  win.Solo:SetPoint("LEFT", win.IsMain, "RIGHT", 6, 0)
  W.Tooltip(win.Solo, L.TWINK_SOLO, L.TWINK_SOLO_TIP)
  win.Auto = W.Button(win, L.TWINK_AUTO, function() Say(ns.GameTwinks.Set(win.name, "auto")) end, 110, { small = true })
  win.Auto:SetPoint("LEFT", win.Solo, "RIGHT", 6, 0)
  W.Tooltip(win.Auto, L.TWINK_AUTO, L.TWINK_AUTO_TIP)

  -- the main's twinks
  win.TwinkHead = Heading(win, "", win.IsMain, -16)
  win.List = W.ScrollList(win, 20, function(row)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(120)
    row.Name:SetWordWrap(false)
    row.Source = W.Text(row, "GameFontDisableSmall")
    row.Source:SetPoint("LEFT", 128, 0)
    row.Source:SetWidth(140)
    row.Source:SetWordWrap(false)
    -- the row's one action: "Remove" for a twink, "Assign" for a character of this account outside
    -- the guild that is only shown
    row.Action = W.Button(row, L.TWINK_REMOVE, function(self)
      local item = self:GetParent().item
      if item then T.Act(win, item) end
    end, 70, { small = true })
    row.Action:SetPoint("RIGHT", -2, 0)
    row.Action:SetHeight(18)
    W.Tooltip(row.Action, function() return row.item and row.item.assign and L.TWINK_ASSIGN or L.TWINK_REMOVE end,
      function() return row.item and row.item.assign and L.TWINK_ASSIGN_TIP or L.TWINK_REMOVE_TIP end)
    row:EnableMouse(true)
    -- left: show the twink here; right: its menu
    row:SetScript("OnMouseUp", function(self, button)
      local item = self.item
      if not item then return end
      if button == "RightButton" then T.RowMenu(win, item, self) elseif item.m then win:Select(item.m.name) end
    end)
  end, function(row, item)
    row.item = item
    if item.m then
      row.Name:SetText(Colored(item.m) .. (item.m.online and "" or " |cff777777·|r"))
    else
      row.Name:SetText("|cff9d9d9d" .. item.name .. "|r")
    end
    row.Source:SetText(item.source)
    row.Action:SetText(item.assign and L.TWINK_ASSIGN or L.TWINK_REMOVE)
    row.Action:SetEnabled(item.may)
  end)
  win.List:SetPoint("TOPLEFT", win.TwinkHead, "BOTTOMLEFT", -6, -6)
  win.List:SetPoint("RIGHT", win, "RIGHT", -30, 0)
  win.List:SetPoint("BOTTOM", win, "BOTTOM", 0, 74)
  win.Empty = W.Text(win, "GameFontDisableSmall", L.TWINK_NONE)
  win.Empty:SetPoint("TOPLEFT", win.TwinkHead, "BOTTOMLEFT", 0, -8)

  -- adding a twink to the main
  win.AddBox = W.EditBox(win, 140)
  win.AddBox:SetPoint("BOTTOMLEFT", 20, 44)
  win.Add = W.Button(win, L.TWINK_ADD, function()
    local typed = win.AddBox:GetText()
    local ok, why, outside = ns.GameTwinks.Set(typed, "alt", win.mainName)
    Say(ok, why)
    if ok then
      win.AddBox:SetText("")
      if outside then ns.Print(L.TWINK_ADDED_OUTSIDE:format(ns.Names.Normalize(typed))) end
    end
    win.AddBox:ClearFocus()
  end, 150, { small = true })
  win.Add:SetPoint("LEFT", win.AddBox, "RIGHT", 8, 0)
  W.Tooltip(win.Add, L.TWINK_ADD, L.TWINK_ADD_TIP)
  win.AddBox:SetScript("OnEnterPressed", function() win.Add:Click() end)

  local hint = W.Text(win, "GameFontDisableSmall", L.TWINK_HINT)
  hint:SetPoint("BOTTOMLEFT", 14, 10)
  hint:SetPoint("RIGHT", -14, 0)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)

  win.Select = T.Select
  win.Refresh = T.RefreshPanel
  panels[#panels + 1] = win
  return win
end

-- What set a link, for the lines: "set by X on date"
local function SetBy(link)
  return ns.L.TWINK_SET_BY:format(Colored(link.by), DateText(link.ts))
end

-- A row's action: a twink in the guild stands on its own ("solo"), one outside loses its link ("auto"),
-- a character of this account outside the guild becomes a twink of the main
function T.Act(win, item)
  if item.assign then
    Say(ns.GameTwinks.Set(item.name, "alt", win.mainName))
  elseif item.m then
    Say(ns.GameTwinks.Set(item.m.name, "solo"))
  else
    Say(ns.GameTwinks.Set(item.name, "auto"))
  end
end

-- The right-click menu of a row
function T.RowMenu(win, item, anchor)
  local L = ns.L
  local GT = ns.GameTwinks
  local items = { { text = item.m and Colored(item.m) or ("|cff9d9d9d" .. item.name .. "|r"), isTitle = true } }
  if item.m then
    local m = item.m
    items[#items + 1] = { text = L.TWINK_MENU_SHOW, onClick = function() win:Select(m.name) end }
    items[#items + 1] = { text = L.MEMBER_OPEN_PAGE, onClick = function() UI.ShowMember(m) end }
    items[#items + 1] = { text = L.TWINK_MENU_MAKE_MAIN, disabled = not GT.MaySet(m.name, "main"),
      onClick = function() Say(GT.Set(m.name, "main")) end }
    items[#items + 1] = { text = L.WHISPER, disabled = not m.online, onClick = function() UI.Whisper(m.fullName) end }
  end
  items[#items + 1] = { text = item.assign and L.TWINK_ASSIGN or L.TWINK_REMOVE, disabled = not item.may,
    onClick = function() T.Act(win, item) end }
  items[#items + 1] = { text = L.COPY_NAME, onClick = function() UI.CopyText(item.m and item.m.name or item.name) end }
  W.OpenMenu(anchor or UI.CursorAnchor(), items, 200)
end

-- Shows character name in a panel
function T.Select(win, name)
  name = ns.Names.Trim and ns.Names.Trim(name or "") or (name or "")
  if name == "" then name = ns.PlayerName() end
  local m = ns.Roster.Find(name)
  win.name = m and m.name or name
  win.Who:SetText(win.name)
  win.Who:ClearFocus()
  win:Refresh()
end

function T.RefreshPanel(win)
  if not win:IsVisible() then return end
  local L = ns.L
  local GT = ns.GameTwinks
  local m = ns.Roster.Find(win.name or "")
  if not m then
    win.State:SetText("|cffff5a4a" .. L.TWINK_ERR_MEMBER .. "|r")
    win.List:SetItems({})
    win.TwinkHead:SetText("")
    win.Empty:Hide()
    for _, b in ipairs({ win.SetMain, win.IsMain, win.Solo, win.Auto, win.Add }) do b:SetEnabled(false) end
    return
  end
  win.name = m.name
  local links = GT.Links()
  local link = links[m.key]
  local main, twinks, outside = GT.FamilyOf(m.name)
  win.mainName = main.name

  -- the state of this character
  local lines = {}
  if main.key ~= m.key then
    lines[1] = L.TWINK_STATE_ALT:format(Colored(m), Colored(main))
  elseif #twinks > 0 then
    lines[1] = L.TWINK_STATE_MAIN:format(Colored(m), #twinks)
  else
    lines[1] = L.TWINK_STATE_ALONE:format(Colored(m))
  end
  if link and link.s ~= "auto" then
    lines[2] = "|cffaaaaaa" .. L["TWINK_KIND_" .. link.s:upper()] .. " · " .. SetBy(link) .. "|r"
  else
    lines[2] = "|cffaaaaaa" .. L.TWINK_KIND_AUTO .. "|r"
  end
  win.State:SetText(table.concat(lines, "\n"))
  if not win.MainBox:HasFocus() then win.MainBox:SetText(main.key ~= m.key and main.name or "") end

  win.SetMain:SetEnabled(true) -- the rights depend on the main typed; Set says why not
  win.IsMain:SetEnabled(GT.MaySet(m.name, "main"))
  win.Solo:SetEnabled(GT.MaySet(m.name, "solo"))
  win.Auto:SetEnabled(link ~= nil and link.s ~= "auto" and GT.MaySet(m.name, "auto"))

  -- the twinks of the main
  win.TwinkHead:SetText(L.TWINK_LIST:format(Colored(main)))
  local items = {}
  for _, t in ipairs(twinks) do
    local own = links[t.key]
    local source = (own and own.s == "alt") and SetBy(own) or L.TWINK_FOUND
    items[#items + 1] = { m = t, source = source, may = GT.MaySet(t.name, "solo") }
  end
  -- outside the guild: only shown; set by hand, or (this account's) ready to be assigned
  for _, o in ipairs(outside) do
    if o.link then
      items[#items + 1] = { name = o.name, key = o.key, source = L.TWINK_OUTSIDE_SET:format(Colored(o.link.by)),
        may = GT.MaySet(o.name, "auto") }
    else
      items[#items + 1] = { name = o.name, key = o.key, source = L.TWINK_OUTSIDE_ACCOUNT, assign = true,
        may = GT.MaySet(o.name, "alt", main.name) }
    end
  end
  win.List:SetItems(items)
  win.Empty:SetShown(#items == 0)
  win.Add:SetEnabled(true) -- the rights depend on the name typed; Set says why not
end

-- The window, on character name (default: the player's own)
function T.Open(name)
  if not win then
    win = Window()
    T.Panel(win)
  end
  win:Show()
  win:Select(name)
end

function T.Toggle(name)
  if win and win:IsShown() and not name then win:Hide() return end
  T.Open(name)
end

function T.Refresh()
  for _, panel in ipairs(panels) do panel:Refresh() end
end

for _, event in ipairs({ "TWINKS", "FAMILY", "ROSTER" }) do
  ns.On(event, function() T.Refresh() end)
end
