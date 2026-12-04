-- Call to arms (Game/CallToArms.lua): the window to call the guild to a dungeon group now (dungeon,
-- the character the player comes with, their role, whom they need, a note; then the answers with an
-- invite button each), and the popup the players in the level range get (the character to come with,
-- twinks included, and the role). Opened with the button in the main window's title bar or /cta.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local View = {}
UI.CallToArms = View

local WIDTH, PAD, ANSWERS = 440, 16, 8
local POP_W = 380
local win, pop

local function RoleName(role) return ns.L["CTA_ROLE_" .. (role or "dps"):upper()] end

local function CharText(char)
  return ("%s %d"):format(W.ClassName(char.name, char.classFile), char.level or 0)
end

local function Say(why)
  local key = "CTA_ERR_" .. tostring(why):upper()
  local text = ns.L[key]
  ns.Print(text ~= key and text or tostring(why))
end

local function RememberedRole(name)
  local roles = ns.Settings().ctaRoles
  return type(roles) == "table" and roles[ns.Names.Key(name)] or "dps"
end

local function RememberRole(name, role)
  local s = ns.Settings()
  if type(s.ctaRoles) ~= "table" then s.ctaRoles = {} end
  s.ctaRoles[ns.Names.Key(name)] = role
end

local function NeedText(need)
  local parts = {}
  if need.t > 0 then parts[#parts + 1] = need.t .. " " .. RoleName("tank") end
  if need.h > 0 then parts[#parts + 1] = need.h .. " " .. RoleName("heal") end
  if need.d > 0 then parts[#parts + 1] = need.d .. " " .. RoleName("dps") end
  return table.concat(parts, ", ")
end

local function Window(name, width, height)
  local f = W.Box(UIParent, 0.06, 0.95)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetSize(width, height)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  local close = ns.CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  f.CloseX = close
  _G[name] = f
  tinsert(UISpecialFrames, name)
  return f
end

local function Label(f, text, anchor, y)
  local label = W.Text(f, "GameFontNormalSmall", text)
  label:SetPoint("TOPLEFT", anchor or f, anchor and "BOTTOMLEFT" or "TOPLEFT", anchor and 0 or PAD, y)
  label:SetWidth(110)
  label:SetJustifyH("LEFT")
  return label
end

-- the window to call ---------------------------------------------------------------------------------

local function Build()
  local L = ns.L
  local C = ns.GameCTA
  win = Window("UnbrokenGMCallToArms", WIDTH, 250 + ANSWERS * 22)
  local f = win
  f:SetPoint("CENTER", 0, 60)
  f.Title = W.Text(f, "GameFontNormalLarge", L.CTA_TITLE)
  f.Title:SetPoint("TOPLEFT", PAD, -PAD)

  -- dungeon
  local dungeonLabel = Label(f, L.CTA_DUNGEON, nil, -50)
  f.Dungeon = W.MenuButton(f, L.CTA_PICK, function()
    local items = { { text = L.CTA_DUNGEON, isTitle = true } }
    local level = f.char and f.char.level or 0
    for _, d in ipairs(C.Dungeons()) do
      local fits = level >= d.min and level <= d.max
      items[#items + 1] = { text = ("%s  |cff999999(%d–%d)|r"):format(d.name, d.min, d.max), checked = f.dungeon == d.key,
        color = not fits and { 0.7, 0.7, 0.7 } or nil, onClick = function() f.dungeon = d.key; View.Refresh() end }
    end
    return items
  end, 260, 300)
  f.Dungeon:SetPoint("LEFT", dungeonLabel, "RIGHT", 4, 0)

  -- the character the player comes with
  local charLabel = Label(f, L.CTA_CHAR, dungeonLabel, -16)
  f.Char = W.MenuButton(f, "", function()
    local items = { { text = L.CTA_CHAR, isTitle = true } }
    for _, char in ipairs(C.MyChars()) do
      items[#items + 1] = { text = CharText(char), checked = f.char and f.char.name == char.name, onClick = function()
        f.char = char
        f.Role:SetValue(RememberedRole(char.name))
        f.role = RememberedRole(char.name)
        View.Refresh()
      end }
    end
    return items
  end, 260, 300)
  f.Char:SetPoint("LEFT", charLabel, "RIGHT", 4, 0)

  -- the player's role
  local roleLabel = Label(f, L.CTA_ROLE, charLabel, -16)
  f.Role = W.Segmented(f, {
    { value = "tank", text = L.CTA_ROLE_TANK }, { value = "heal", text = L.CTA_ROLE_HEAL }, { value = "dps", text = L.CTA_ROLE_DPS },
  }, function(value)
    f.role = value
    if f.char then RememberRole(f.char.name, value) end
  end)
  f.Role:SetPoint("LEFT", roleLabel, "RIGHT", 4, 0)

  -- whom the group needs
  local needLabel = Label(f, L.CTA_NEED, roleLabel, -16)
  f.Need = {}
  local previous = needLabel
  for i, role in ipairs(ns.GameCTA.ROLES) do
    local box = W.EditBox(f, 28, true)
    box:SetMaxLetters(1)
    box:SetJustifyH("CENTER")
    box:SetPoint("LEFT", previous, "RIGHT", i == 1 and 8 or 10, 0)
    local text = W.Text(f, "GameFontHighlightSmall", RoleName(role))
    text:SetPoint("LEFT", box, "RIGHT", 4, 0)
    box:SetScript("OnTextChanged", function() View.Refresh() end)
    f.Need[role] = box
    previous = text
  end
  f.Need.heal:SetText("1")
  f.Need.dps:SetText("3")
  f.Need.tank:SetText("0")

  f.Reach = W.Text(f, "GameFontDisableSmall")
  f.Reach:SetPoint("TOPLEFT", needLabel, "BOTTOMLEFT", 0, -12)
  f.Reach:SetPoint("RIGHT", -PAD, 0)
  f.Reach:SetJustifyH("LEFT")

  local noteLabel = Label(f, L.CTA_NOTE, f.Reach, -12)
  f.Note = W.EditBox(f, WIDTH - PAD * 2 - 120, false)
  f.Note:SetMaxLetters(80)
  f.Note:SetPoint("LEFT", noteLabel, "RIGHT", 6, 0)

  f.Send = W.Button(f, L.CTA_SEND, function()
    if C.mine and not C.mine.over then
      C.Stop()
      return
    end
    local need = {}
    for role, key in pairs({ tank = "t", heal = "h", dps = "d" }) do need[key] = tonumber(f.Need[role]:GetText()) or 0 end
    f.Note:ClearFocus()
    local ok, why = C.Start(f.dungeon, f.char, f.role, need, f.Note:GetText())
    if ok then
      local d = C.Dungeon(f.dungeon)
      ns.Print(L.CTA_SENT:format(d and d.name or "?"))
    else
      Say(why)
    end
  end, 150, { small = true })
  f.Send:SetPoint("TOPLEFT", noteLabel, "BOTTOMLEFT", -2, -14)
  f.State = W.Text(f, "GameFontHighlightSmall")
  f.State:SetPoint("LEFT", f.Send, "RIGHT", 10, 0)
  f.State:SetPoint("RIGHT", -PAD, 0)
  f.State:SetJustifyH("LEFT")

  -- the answers
  f.AnswersTitle = W.Text(f, "GameFontNormalSmall", L.CTA_ANSWERS)
  f.AnswersTitle:SetPoint("TOPLEFT", f.Send, "BOTTOMLEFT", 2, -14)
  f.Rows = {}
  for i = 1, ANSWERS do
    local row = ns.CreateFrame("Frame", nil, f)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", f.AnswersTitle, "BOTTOMLEFT", 0, -4 - (i - 1) * 22)
    row:SetPoint("RIGHT", -PAD, 0)
    row.Text = W.Text(row, "GameFontHighlightSmall")
    row.Text:SetPoint("LEFT", 0, 0)
    row.Text:SetPoint("RIGHT", -90, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)
    row.Invite = W.Button(row, L.CTA_INVITE, function() if row.name then C.Invite(row.name) end end, 80, { small = true })
    row.Invite:SetPoint("RIGHT", 0, 0)
    f.Rows[i] = row
  end

  f:SetScript("OnShow", function() View.Refresh() end)
  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 1 then return end
    elapsed = 0
    View.RefreshState()
  end)
  ns.On("CTA", function() if f:IsShown() then View.Refresh() end end)
  ns.On("ROSTER", function() if f:IsShown() then View.Refresh() end end)
end

function View.RefreshState()
  if not win then return end
  local L = ns.L
  local call = ns.GameCTA.mine
  if call and not call.over then
    local left = math.max(0, math.floor(call.ends - GetTime()))
    win.State:SetText(L.CTA_RUNNING:format(math.floor(left / 60), left % 60))
  elseif call then
    win.State:SetText(L.CTA_OVER)
  else
    win.State:SetText("")
  end
end

function View.Refresh()
  if not win then return end
  local L = ns.L
  local C = ns.GameCTA
  local f = win
  if not f.char then
    f.char = C.MyChars()[1]
    f.role = RememberedRole(f.char.name)
  end
  f.Role:SetValue(f.role or "dps")
  f.Char:SetText(CharText(f.char))
  -- a dungeon for the character's level when none is picked yet
  if not f.dungeon then
    for _, d in ipairs(C.Dungeons()) do
      if f.char.level >= d.min and f.char.level <= d.max then f.dungeon = d.key end
    end
  end
  local d = f.dungeon and C.Dungeon(f.dungeon)
  f.Dungeon:SetText(d and ("%s (%d–%d)"):format(d.name, d.min, d.max) or L.CTA_PICK)
  if d then
    local now, twink = C.Reach(d.min, d.max)
    f.Reach:SetText(L.CTA_REACH:format(d.min, d.max, now, twink))
  else
    f.Reach:SetText("")
  end

  local call = C.mine
  local running = call and not call.over
  f.Send:SetText(running and L.CTA_STOP or L.CTA_SEND)
  f.Send:SetEnabled(running or C.MayCall())
  View.RefreshState()

  local answers = call and call.answers or {}
  f.AnswersTitle:SetText(#answers > 0 and L.CTA_ANSWERS or (call and L.CTA_NO_ANSWERS or ""))
  for i, row in ipairs(f.Rows) do
    local a = answers[i]
    row:SetShown(a ~= nil)
    if a then
      if a.yes then
        local text = ("|cff66ff66+|r %s · %s"):format(CharText(a), RoleName(a.role))
        if a.twink then text = text .. "  |cff999999(" .. L.CTA_RELOG:format(ns.DisplayName(a.from) or a.from) .. ")|r" end
        row.Text:SetText(text)
        row.name = a.char
        row.Invite:Show()
      else
        row.Text:SetText("|cff999999– " .. L.CTA_DECLINED:format(ns.DisplayName(a.from) or a.from) .. "|r")
        row.name = nil
        row.Invite:Hide()
      end
    end
  end
end

function View.Show()
  if not ns.GameCTA.Enabled() then Say("off") return end
  if not win then Build() end
  win:Show()
  win:Raise()
  View.Refresh()
end

function View.Toggle()
  if win and win:IsShown() then win:Hide() else View.Show() end
end

-- the popup --------------------------------------------------------------------------------------------

local queue = {}

local function BuildPopup()
  local L = ns.L
  pop = Window("UnbrokenGMCallToArmsPopup", POP_W, 300)
  pop:SetFrameStrata("DIALOG")
  pop:SetPoint("TOP", 0, -140)
  pop.Icon = pop:CreateTexture(nil, "ARTWORK")
  pop.Icon:SetSize(22, 22)
  pop.Icon:SetPoint("TOPLEFT", PAD, -PAD + 2)
  pop.Icon:SetTexture("Interface\\Icons\\Ability_Warrior_BattleShout")
  pop.Title = W.Text(pop, "GameFontNormalLarge", L.CTA_POPUP_TITLE)
  pop.Title:SetPoint("LEFT", pop.Icon, "RIGHT", 6, 0)
  pop.Timer = W.Text(pop, "GameFontDisableSmall")
  pop.Timer:SetPoint("RIGHT", pop.CloseX, "LEFT", -4, 0)
  pop.Text = W.Text(pop, "GameFontHighlight")
  pop.Text:SetPoint("TOPLEFT", PAD, -46)
  pop.Text:SetPoint("RIGHT", -PAD, 0)
  pop.Text:SetJustifyH("LEFT")
  pop.Text:SetWordWrap(true)
  pop.Sub = W.Text(pop, "GameFontHighlightSmall")
  pop.Sub:SetPoint("TOPLEFT", pop.Text, "BOTTOMLEFT", 0, -6)
  pop.Sub:SetPoint("RIGHT", -PAD, 0)
  pop.Sub:SetJustifyH("LEFT")
  pop.Sub:SetWordWrap(true)
  pop.CharsTitle = W.Text(pop, "GameFontNormalSmall", L.CTA_POPUP_CHARS)
  pop.CharsTitle:SetPoint("TOPLEFT", pop.Sub, "BOTTOMLEFT", 0, -10)
  pop.Checks = {}
  for i = 1, 6 do
    local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, pop, "UICheckButtonTemplate"))
    check:SetSize(20, 20)
    check:SetPoint("TOPLEFT", pop.CharsTitle, "BOTTOMLEFT", -4, -2 - (i - 1) * 21)
    check.Label = W.Text(pop, "GameFontHighlightSmall")
    check.Label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    check.Label:SetPoint("RIGHT", pop, "RIGHT", -PAD, 0)
    check.Label:SetJustifyH("LEFT")
    check:SetScript("OnClick", function(self)
      for _, other in ipairs(pop.Checks) do other:SetChecked(other == self) end
      pop.char = self.char
      pop.role = RememberedRole(self.char.name)
      pop.Role:SetValue(pop.role)
    end)
    pop.Checks[i] = check
  end
  pop.RoleLabel = W.Text(pop, "GameFontNormalSmall", L.CTA_ROLE)
  pop.Role = W.Segmented(pop, {
    { value = "tank", text = L.CTA_ROLE_TANK }, { value = "heal", text = L.CTA_ROLE_HEAL }, { value = "dps", text = L.CTA_ROLE_DPS },
  }, function(value)
    pop.role = value
    if pop.char then RememberRole(pop.char.name, value) end
  end)
  pop.Role:SetPoint("LEFT", pop.RoleLabel, "RIGHT", 8, 0)
  pop.Yes = W.Button(pop, L.CTA_YES, function()
    if pop.call and pop.char then ns.GameCTA.Answer(pop.call.id, true, pop.char, pop.role) end
    View.ClosePopup()
  end, 130, { small = true })
  pop.Yes:SetPoint("BOTTOMRIGHT", -PAD, PAD + 22)
  pop.No = W.Button(pop, L.CTA_NO, function()
    if pop.call then ns.GameCTA.Answer(pop.call.id, false) end
    View.ClosePopup()
  end, 110, { small = true })
  pop.No:SetPoint("RIGHT", pop.Yes, "LEFT", -8, 0)
  pop.Mute = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, pop, "UICheckButtonTemplate"))
  pop.Mute:SetSize(18, 18)
  pop.Mute:SetPoint("BOTTOMLEFT", PAD - 4, PAD - 4)
  pop.Mute.Label = W.Text(pop, "GameFontDisableSmall", L.CTA_MUTE)
  pop.Mute.Label:SetPoint("LEFT", pop.Mute, "RIGHT", 2, 0)
  pop:SetScript("OnHide", function()
    if pop.Mute:GetChecked() then
      ns.GameCTA.MuteToday()
      wipe(queue)
    end
    pop.Mute:SetChecked(false)
    local call = pop.call
    pop.call = nil
    -- closed without an answer: the next call waiting
    if call then C_Timer.After(0.2, View.Next) end
  end)
  local elapsed = 0
  pop:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.5 then return end
    elapsed = 0
    local left = pop.shownUntil and math.floor(pop.shownUntil - GetTime()) or 0
    if left <= 0 then pop:Hide() return end
    pop.Timer:SetText(("%d:%02d"):format(math.floor(left / 60), left % 60))
  end)
end

local function ShowCall(call)
  local L = ns.L
  if not pop then BuildPopup() end
  pop.call = call
  pop.shownUntil = math.min(call.ends, GetTime() + ns.GameCTA.POPUP)
  local who = W.ClassName(call.char, call.classFile)
  pop.Text:SetText(L.CTA_POPUP_TEXT:format(who, call.name, call.min, call.max))
  local sub = L.CTA_POPUP_NEED:format(NeedText(call.need))
  if call.note ~= "" then sub = sub .. "\n\"" .. call.note .. "\"" end
  pop.Sub:SetText(sub)
  pop.char = nil
  local shown = 0
  for i, check in ipairs(pop.Checks) do
    local char = call.chars[i]
    check:SetShown(char ~= nil)
    check.Label:SetShown(char ~= nil)
    if char then
      shown = i
      check.char = char
      local tag
      if not char.fits then
        tag = char.level > call.max and L.CTA_TOO_HIGH or L.CTA_TOO_LOW
      else
        tag = char.current and L.CTA_LOGGED_IN or L.CTA_TWINK
      end
      local text = CharText(char) .. "  |cff999999" .. tag .. "|r"
      check.Label:SetText(char.fits and text or ("|cff777777" .. char.name .. " " .. char.level .. "  " .. tag .. "|r"))
      check:SetEnabled(char.fits)
      local pick = char.fits and not pop.char
      check:SetChecked(pick)
      if pick then pop.char = char end
    end
  end
  pop.role = pop.char and RememberedRole(pop.char.name) or "dps"
  pop.Role:SetValue(pop.role)
  pop.RoleLabel:ClearAllPoints()
  pop.RoleLabel:SetPoint("TOPLEFT", pop.CharsTitle, "BOTTOMLEFT", 0, -10 - shown * 21)
  -- as tall as what it holds (title, the two texts, the characters, the role, the buttons)
  local textH = (pop.Text:GetStringHeight() or 14) + (pop.Sub:GetStringHeight() or 12)
  pop:SetHeight(math.max(220, 46 + textH + 6 + 10 + 14 + shown * 21 + 10 + 22 + 22 + PAD + 30))
  pop:Show()
  pop:Raise()
  local play = rawget(_G, "PlaySound")
  if play then pcall(play, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master") end
end

-- A call came in: shown now, or after the one on screen
function View.Popup(call)
  if pop and pop:IsShown() and pop.call then
    queue[#queue + 1] = call.id
    return
  end
  ShowCall(call)
end

-- The next call still running and not answered
function View.Next()
  while queue[1] do
    local id = table.remove(queue, 1)
    local call = ns.GameCTA.incoming[id]
    if call and call.ends > GetTime() then ShowCall(call) return end
  end
end

function View.ClosePopup()
  if not pop then return end
  pop.call = nil
  pop:Hide()
  C_Timer.After(0.2, View.Next)
end

-- A call ended by its caller: its popup goes
function View.Closed(id)
  if pop and pop:IsShown() and pop.call and pop.call.id == id then View.ClosePopup() end
end
