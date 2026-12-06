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
  frame:SetSize(420, 420)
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

local panels = {}
local ROW_H = 22

-- The controls, built into win (the window, or a box on the profile tab, UI/TabProfile.lua): the room
-- below 32 px from its top. One list: all characters of the player, the main first ("Main"), every
-- other one a twink of it; "Make main" picks another main, X takes a twink out, the box below adds one.
-- Returns win with win:Select(name) and win:Refresh().
-- opts.noPicker: without the character box (the profile tab picks whose characters show in its toolbar)
function T.Panel(win, opts)
  local L = ns.L
  local noPicker = opts and opts.noPicker

  -- the character whose player is shown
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
  if noPicker then
    for _, part in ipairs({ label, win.Who, win.ShowButton, win.Me }) do part:Hide() end
  end

  -- the player's characters
  win.Head = W.Text(win, "GameFontNormal")
  win.Head:SetPoint("TOPLEFT", 14, noPicker and -40 or -72)
  win.Head:SetPoint("RIGHT", -14, 0)
  win.Head:SetJustifyH("LEFT")
  win.Head:SetWordWrap(false)
  win.List = W.ScrollList(win, ROW_H, function(row)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(120)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Source = W.Text(row, "GameFontDisableSmall")
    row.Source:SetPoint("LEFT", 128, 0)
    row.Source:SetPoint("RIGHT", -116, 0)
    row.Source:SetJustifyH("LEFT")
    row.Source:SetWordWrap(false)
    -- X: out of this player's characters (a twink; one outside the guild loses its link)
    row.Remove = W.Button(row, "|cffff5a4aX|r", function(self)
      local item = self:GetParent().item
      if item then T.Act(win, item) end
    end, 24, { small = true, pad = 8 })
    row.Remove:SetHeight(18)
    row.Remove:SetPoint("RIGHT", -2, 0)
    W.Tooltip(row.Remove, L.TWINK_REMOVE, L.TWINK_REMOVE_TIP)
    -- the main: a gold "Main"; the others: "Make main" (or "Assign" for one of this account outside)
    row.MainTag = W.Text(row, "GameFontNormalSmall", L.TWINK_MAIN_TAG)
    row.MainTag:SetPoint("RIGHT", -32, 0)
    row.MakeMain = W.Button(row, L.TWINK_MAKE_MAIN, function(self)
      local item = self:GetParent().item
      if not item then return end
      if item.assign then T.Act(win, item) else Say(ns.GameTwinks.SwitchMain(item.m.name)) end
    end, 80, { small = true })
    row.MakeMain:SetHeight(18)
    row.MakeMain:SetPoint("RIGHT", -30, 0)
    W.Tooltip(row.MakeMain, function() return row.item and row.item.assign and L.TWINK_ASSIGN or L.TWINK_MAKE_MAIN end,
      function() return row.item and row.item.assign and L.TWINK_ASSIGN_TIP or L.TWINK_MAKE_MAIN_TIP end)
    row:EnableMouse(true)
    -- left: show it here; right: its menu
    row:SetScript("OnMouseUp", function(self, button)
      local item = self.item
      if not item or item.header then return end
      if button == "RightButton" then T.RowMenu(win, item, self) elseif item.m then win:Select(item.m.name) end
    end)
  end, function(row, item)
    row.item = item
    if item.header then
      row.Name:SetWidth(360)
      row.Name:SetText(item.header)
      for _, part in ipairs({ row.Source, row.MainTag, row.MakeMain, row.Remove }) do part:Hide() end
      return
    end
    row.Name:SetWidth(120)
    row.Source:Show()
    local mark = (item.m and item.m.key == win.key) and "|cffffd100» |r" or ""
    if item.m then
      row.Name:SetText(mark .. Colored(item.m) .. (item.m.online and "" or " |cff777777·|r"))
    else
      row.Name:SetText("|cff9d9d9d" .. item.name .. "|r")
    end
    row.Source:SetText(item.source)
    row.MainTag:SetShown(item.isMain == true)
    row.MakeMain:SetShown(not item.isMain and (item.assign or item.m ~= nil))
    row.MakeMain:SetText(item.assign and L.TWINK_ASSIGN or L.TWINK_MAKE_MAIN)
    row.MakeMain:SetEnabled(item.assign and item.may or (not item.assign and item.mayMain))
    row.Remove:SetShown(not item.isMain and not item.assign)
    row.Remove:SetEnabled(item.may)
  end)

  -- adding a twink, right below the list
  win.AddBox = W.EditBox(win, 140)
  win.AddBox.Hint = W.Text(win.AddBox, "GameFontDisableSmall", L.TWINK_ADD_HINT)
  win.AddBox.Hint:SetPoint("LEFT", 2, 0)
  win.AddBox.Hint:SetPoint("RIGHT", -2, 0)
  win.AddBox.Hint:SetWordWrap(false)
  win.AddBox:HookScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  win.Add = W.Button(win, L.TWINK_ADD, function()
    local typed = win.AddBox:GetText()
    local ok, why, outside = ns.GameTwinks.AddAlt(typed, win.mainName)
    Say(ok, why)
    if ok then
      win.AddBox:SetText("")
      if outside then ns.Print(L.TWINK_ADDED_OUTSIDE:format(ns.Names.Normalize(typed))) end
    end
    win.AddBox:ClearFocus()
  end, 130, { small = true })
  win.Add:SetPoint("LEFT", win.AddBox, "RIGHT", 8, 0)
  W.Tooltip(win.Add, L.TWINK_ADD, L.TWINK_ADD_TIP)
  win.AddBox:SetScript("OnEnterPressed", function() win.Add:Click() end)

  win.Hint = W.Text(win, "GameFontDisableSmall", L.TWINK_HINT)
  win.Hint:SetPoint("TOPLEFT", win.AddBox, "BOTTOMLEFT", -6, -10)
  win.Hint:SetPoint("RIGHT", -14, 0)
  win.Hint:SetJustifyH("LEFT")
  win.Hint:SetWordWrap(true)
  win.Hint:SetSpacing(2)

  win.Select = T.Select
  win.Refresh = T.RefreshPanel
  panels[#panels + 1] = win
  return win
end

-- What set a link, for the lines: "set by X on date"
local function SetBy(link)
  return ns.L.TWINK_SET_BY:format(Colored(link.by), DateText(link.ts))
end

-- A row's X: a twink in the guild stands on its own ("solo"), one outside loses its link ("auto");
-- "Assign": a character of this account outside the guild becomes a twink of the main
function T.Act(win, item)
  if item.assign then
    Say(ns.GameTwinks.AddAlt(item.name, win.mainName))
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
    if not item.isMain then
      items[#items + 1] = { text = L.TWINK_MAKE_MAIN, disabled = not item.mayMain,
        onClick = function() Say(GT.SwitchMain(m.name)) end }
    end
    items[#items + 1] = { text = L.WHISPER, disabled = not m.online, onClick = function() UI.Whisper(m.fullName) end }
  end
  if item.assign then
    items[#items + 1] = { text = L.TWINK_ASSIGN, disabled = not item.may, onClick = function() T.Act(win, item) end }
  elseif not item.isMain then
    items[#items + 1] = { text = L.TWINK_REMOVE, disabled = not item.may, onClick = function() T.Act(win, item) end }
  end
  -- set by hand: back to what notes and character lists say
  local name = item.m and item.m.name or item.name
  local link = GT.Links()[item.m and item.m.key or item.key]
  if link and link.s ~= "auto" then
    items[#items + 1] = { text = L.TWINK_AUTO, disabled = not GT.MaySet(name, "auto"),
      onClick = function() Say(GT.Set(name, "auto")) end }
  end
  items[#items + 1] = { text = L.COPY_NAME, onClick = function() UI.CopyText(name) end }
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

-- The list as high as its rows (as far as the room goes), the box right below it
local function PlaceList(win, rows)
  local room = math.floor(((win:GetHeight() or 400) - 92 - 96) / ROW_H)
  local shown = math.max(1, math.min(rows, math.max(room, 3)))
  win.List:ClearAllPoints()
  win.List:SetPoint("TOPLEFT", win.Head, "BOTTOMLEFT", -4, -6)
  win.List:SetPoint("RIGHT", win, "RIGHT", rows > shown and -30 or -10, 0)
  win.List:SetHeight(shown * ROW_H)
  win.AddBox:ClearAllPoints()
  win.AddBox:SetPoint("TOPLEFT", win.List, "BOTTOMLEFT", 10, -10)
end

function T.RefreshPanel(win)
  if not win:IsVisible() then return end
  local L = ns.L
  local GT = ns.GameTwinks
  local m = ns.Roster.Find(win.name or "")
  if not m then
    win.Head:SetText("|cffff5a4a" .. L.TWINK_ERR_MEMBER .. "|r")
    win.List:SetItems({})
    PlaceList(win, 1)
    win.Add:SetEnabled(false)
    return
  end
  win.name, win.key = m.name, m.key
  local links = GT.Links()
  local main, twinks, outside = GT.FamilyOf(m.name)
  win.mainName = main.name

  local function Source(key)
    local link = links[key]
    if link and (link.s == "alt" or link.s == "main") then return SetBy(link) end
    return L.TWINK_FOUND
  end
  -- the main first, then its twinks, then those outside the guild
  local count = #twinks
  for _, o in ipairs(outside) do if o.link then count = count + 1 end end
  local items = { { header = "|cffffd100" .. L.TWINK_MAIN_TAG .. "|r" },
    { m = main, isMain = true, source = (#twinks > 0 or links[main.key]) and Source(main.key) or "" },
    { header = "|cffffd100" .. L.TWINK_LIST_HEAD:format(count) .. "|r" } }
  for _, t in ipairs(twinks) do
    items[#items + 1] = { m = t, source = Source(t.key), may = GT.MaySet(t.name, "solo"),
      mayMain = GT.MaySet(t.name, "main") }
  end
  for _, o in ipairs(outside) do
    if o.link then
      items[#items + 1] = { name = o.name, key = o.key, source = L.TWINK_OUTSIDE_SET:format(Colored(o.link.by)),
        may = GT.MaySet(o.name, "auto") }
    else
      items[#items + 1] = { name = o.name, key = o.key, source = L.TWINK_OUTSIDE_ACCOUNT, assign = true,
        may = GT.MaySet(o.name, "alt", main.name) }
    end
  end
  if count == 0 and #outside == 0 then items[#items + 1] = { header = "|cff888888" .. L.TWINK_NONE .. "|r" } end
  win.Head:SetText(L.TWINK_FAMILY:format(main.name and Colored(main) or "?", count))
  PlaceList(win, #items)
  win.List:SetItems(items)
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
