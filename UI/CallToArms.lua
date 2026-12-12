-- Call to arms (Game/CallToArms.lua): the tab to call the guild to a dungeon or battleground group now (dungeon, the
-- character the player comes with, their role, whom they need, a note; then the answers with an invite
-- button each, and the calls of others still running), and the popup the players in the level range get
-- (the character to come with, twinks included, and the role). The tab shows while the guild uses calls
-- to arms (the officers' switch); the title bar button and /cta open it.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local View = {}
UI.CallToArms = View

local PAD, ANSWERS = 16, 12
local POP_W = 380
local pop

local function RoleName(role) return ns.L["CTA_ROLE_" .. (role or "dps"):upper()] end

local function CharText(char)
  return ("%s %d"):format(W.ClassName(char.name, char.classFile), char.level or 0)
end

local function Say(why, most)
  local key = "CTA_ERR_" .. tostring(why):upper()
  local text = ns.L[key]
  if why == "need" then text = text:format(most or 4) end
  ns.Print(text ~= key and text or tostring(why))
end

-- The role of a character by its talent spec as UnbrokenGM knows it (the logged-in one as read now,
-- twinks as last seen; Game/Gear.lua SpecFor, Core/Events.lua RoleOf), nil when it is not known
local function SpecRole(char)
  if not (char and char.name and ns.GameGear and ns.GameGear.SpecFor and ns.Events) then return nil end
  local guild = ns.GuildData()
  local key = ns.Names.Key(char.name)
  local tal = guild and type(guild.talents) == "table" and guild.talents[key] or nil
  local rec = guild and type(guild.gear) == "table" and guild.gear[key] or nil
  local m = { name = char.name, key = key, classFile = char.classFile, level = char.level }
  local ok, spec = pcall(ns.GameGear.SpecFor, m, rec, tal)
  return ns.Events.RoleOf(ok and spec or nil, char.classFile)
end

-- The role to fill in for a character: the one the player picked by hand while the character had the
-- spec it has now, else the spec's role, else the one picked last, else damage. A new spec (healer to
-- shadow) fills in its own role again.
local function RememberedRole(char)
  local s = ns.Settings()
  local key = ns.Names.Key(char.name)
  local picked = type(s.ctaRoles) == "table" and s.ctaRoles[key] or nil
  local pickedUnder = type(s.ctaRoleSpecs) == "table" and s.ctaRoleSpecs[key] or nil
  local bySpec = SpecRole(char)
  if picked and (not bySpec or pickedUnder == bySpec) then return picked end
  return bySpec or picked or "dps"
end

local function RememberRole(char, role)
  local s = ns.Settings()
  if type(s.ctaRoles) ~= "table" then s.ctaRoles = {} end
  if type(s.ctaRoleSpecs) ~= "table" then s.ctaRoleSpecs = {} end
  local key = ns.Names.Key(char.name)
  s.ctaRoles[key] = role
  s.ctaRoleSpecs[key] = SpecRole(char) or false
end

-- Whom a group still needs besides the caller: one tank, one healer, three damage; in a group of ten
-- (Upper Blackrock Spire) two, two and six, as for the events (UI/TabEvents.lua Needs)
local GROUP = { tank = 1, heal = 1, dps = 3 }
local GROUP_TEN = { tank = 2, heal = 2, dps = 6 }
-- (a battleground: four more players of any role, no healer asked for by default)
local function NeedFor(role, bg, size)
  if bg then return { tank = 0, heal = 0, dps = 4 } end
  local need = {}
  for r, n in pairs(size == 10 and GROUP_TEN or GROUP) do need[r] = r == role and n - 1 or n end
  return need
end

local function NeedText(need, bg)
  local parts = {}
  if need.t > 0 then parts[#parts + 1] = need.t .. " " .. RoleName("tank") end
  if need.h > 0 then parts[#parts + 1] = need.h .. " " .. RoleName("heal") end
  if need.d > 0 then parts[#parts + 1] = need.d .. " " .. (bg and ns.L.CTA_ROLE_ANY or RoleName("dps")) end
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

-- the tab -----------------------------------------------------------------------------------------------
-- Left: the call (dungeon, character, role, whom the group needs, a note, send / end). Right: the answers
-- to the player's call with an invite button each, below them the calls of others still running.

local FORM_W, OTHERS = 470, 5
local view

local function Build(panel)
  local L = ns.L
  local C = ns.GameCTA
  view = {}
  local page = W.Page(panel)
  local body = page.Body

  -- the call
  local f = W.Box(body)
  view.form = f
  f:SetPoint("TOPLEFT", 0, 0)
  f:SetPoint("BOTTOMLEFT", 0, 0)
  f:SetWidth(FORM_W)
  local title = W.Text(f, "GameFontNormal", L.CTA_TITLE)
  title:SetPoint("TOPLEFT", 12, -10)
  local intro = W.Text(f, "GameFontHighlightSmall", L.CTA_TIP)
  intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  intro:SetPoint("RIGHT", -12, 0)
  intro:SetJustifyH("LEFT")
  intro:SetWordWrap(true)

  -- dungeon or battleground
  local kindLabel = Label(f, L.CTA_KIND, intro, -18)
  f.kind = "dungeon"
  f.Kind = W.Segmented(f, { { value = "dungeon", text = L.CTA_KIND_DUNGEON }, { value = "bg", text = L.CTA_KIND_BG } },
    function(value)
      if value == f.kind then return end
      f.kind = value
      f.LayoutNeed()
      f.FillNeed(f.role or "dps")
      view:Refresh()
    end)
  f.Kind:SetPoint("LEFT", kindLabel, "RIGHT", 4, 0)

  -- dungeon (or battleground and its bracket)
  local dungeonLabel = Label(f, L.CTA_DUNGEON, kindLabel, -16)
  f.Dungeon = W.MenuButton(f, L.CTA_PICK, function()
    local level = f.char and f.char.level or 0
    if f.kind == "bg" then
      local items = { { text = L.CTA_KIND_BG, isTitle = true } }
      for _, b in ipairs(C.Battlegrounds()) do
        items[#items + 1] = { text = ("%s  |cff999999(%d–%d)|r"):format(b.name, b.min, b.max), checked = f.bg == b.key,
          color = level < b.min and { 0.7, 0.7, 0.7 } or nil, onClick = function()
            f.bg = b.key
            f.bracket, f.bracketFor = C.BracketFor(b, level), f.char and f.char.name
            view:Refresh()
          end }
      end
      local b = C.Dungeon(f.bg or "bg")
      items[#items + 1] = { text = L.CTA_BRACKET, isTitle = true }
      for _, r in ipairs(C.Brackets(b)) do
        items[#items + 1] = { text = r.min == r.max and tostring(r.min) or ("%d–%d"):format(r.min, r.max),
          checked = f.bracket and f.bracket.min == r.min and f.bracket.max == r.max,
          onClick = function() f.bracket, f.bracketFor = r, f.char and f.char.name; view:Refresh() end }
      end
      return items
    end
    local items = { { text = L.CTA_DUNGEON, isTitle = true } }
    for _, d in ipairs(C.Dungeons()) do
      local fits = level >= d.min and level <= d.max
      local size = C.Size(d.key) == 10 and (", " .. L.EV_UBRS_SIZE) or ""
      items[#items + 1] = { text = ("%s  |cff999999(%d–%d%s)|r"):format(d.name, d.min, d.max, size), checked = f.dungeon == d.key,
        color = not fits and { 0.7, 0.7, 0.7 } or nil, onClick = function() f.dungeon = d.key; view:Refresh() end }
    end
    return items
  end, 280, 320)
  f.Dungeon:SetPoint("LEFT", dungeonLabel, "RIGHT", 4, 0)

  -- the character the player comes with
  local charLabel = Label(f, L.CTA_CHAR, dungeonLabel, -16)
  f.Char = W.MenuButton(f, "", function()
    local items = { { text = L.CTA_CHAR, isTitle = true } }
    for _, char in ipairs(C.MyChars()) do
      items[#items + 1] = { text = CharText(char), checked = f.char and f.char.name == char.name, onClick = function()
        f.char = char
        view:Refresh()
      end }
    end
    return items
  end, 280, 320)
  f.Char:SetPoint("LEFT", charLabel, "RIGHT", 4, 0)

  -- the player's role
  local roleLabel = Label(f, L.CTA_ROLE, charLabel, -16)
  f.Role = W.Segmented(f, {
    { value = "tank", text = L.CTA_ROLE_TANK }, { value = "heal", text = L.CTA_ROLE_HEAL }, { value = "dps", text = L.CTA_ROLE_DPS },
  }, function(value)
    f.role = value
    if f.char then RememberRole(f.char, value) end
    f.FillNeed(value)
  end)
  f.Role:SetPoint("LEFT", roleLabel, "RIGHT", 4, 0)

  -- whom the group needs
  local needLabel = Label(f, L.CTA_NEED, roleLabel, -16)
  f.Need, f.NeedText = {}, {}
  for _, role in ipairs(C.ROLES) do
    local box = W.EditBox(f, 28, true)
    box:SetMaxLetters(1)
    box:SetJustifyH("CENTER")
    local text = W.Text(f, "GameFontHighlightSmall", RoleName(role))
    text:SetPoint("LEFT", box, "RIGHT", 4, 0)
    f.Need[role], f.NeedText[role] = box, text
  end
  -- a battleground asks for no tank, and damage becomes "any role"
  function f.LayoutNeed()
    local bg = f.kind == "bg"
    local previous, first = needLabel, true
    for _, role in ipairs(C.ROLES) do
      local box, text = f.Need[role], f.NeedText[role]
      local shown = not (bg and role == "tank")
      box:SetShown(shown)
      text:SetShown(shown)
      if shown then
        box:ClearAllPoints()
        box:SetPoint("LEFT", previous, "RIGHT", first and 8 or 10, 0)
        previous, first = text, false
      end
    end
    f.NeedText.dps:SetText(bg and L.CTA_ROLE_ANY or RoleName("dps"))
  end
  f.LayoutNeed()
  -- whom the group needs, filled in for the caller's role and the size of the dungeon (five or ten)
  function f.FillNeed(role)
    f.size = C.Size(f.kind == "bg" and "bg" or f.dungeon or "")
    for r, n in pairs(NeedFor(role, f.kind == "bg", f.size)) do f.Need[r]:SetText(tostring(n)) end
  end
  f.FillNeed("dps")

  f.Reach = W.Text(f, "GameFontDisableSmall")
  f.Reach:SetPoint("TOPLEFT", needLabel, "BOTTOMLEFT", 0, -12)
  f.Reach:SetPoint("RIGHT", -12, 0)
  f.Reach:SetJustifyH("LEFT")

  local noteLabel = Label(f, L.CTA_NOTE, f.Reach, -14)
  f.Note = W.EditBox(f, FORM_W - PAD * 2 - 120, false)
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
    local key = f.kind == "bg" and f.bg or f.dungeon
    local ok, why, most = C.Start(key, f.char, f.role, need, f.Note:GetText(), f.kind == "bg" and f.bracket or nil)
    if ok then
      local d = C.Dungeon(key)
      ns.Print(L.CTA_SENT:format(d and d.name or "?"))
    else
      Say(why, most)
    end
  end, 160, { small = true })
  f.Send:SetPoint("TOPLEFT", noteLabel, "BOTTOMLEFT", -2, -16)
  f.State = W.Text(f, "GameFontHighlightSmall")
  f.State:SetPoint("LEFT", f.Send, "RIGHT", 10, 0)
  f.State:SetPoint("RIGHT", -12, 0)
  f.State:SetJustifyH("LEFT")

  -- the line in the guild chat (when the officers allow it): each player can leave it out
  f.Chat = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate"))
  f.Chat:SetSize(22, 22)
  f.Chat:SetPoint("TOPLEFT", f.Send, "BOTTOMLEFT", -2, -8)
  f.Chat.Label = W.Text(f, "GameFontHighlightSmall", L.CTA_CHAT)
  f.Chat.Label:SetPoint("LEFT", f.Chat, "RIGHT", 2, 0)
  f.Chat:SetScript("OnClick", function(self) ns.Settings().ctaChat = self:GetChecked() and true or false end)
  W.Tooltip(f.Chat, L.CTA_CHAT, L.CTA_CHAT_TIP)

  -- the answers, and the calls of others
  local right = W.Box(body)
  right:SetPoint("TOPLEFT", f, "TOPRIGHT", W.GAP, 0)
  right:SetPoint("BOTTOMRIGHT", 0, 0)
  view.AnswersTitle = W.Text(right, "GameFontNormal", L.CTA_ANSWERS)
  view.AnswersTitle:SetPoint("TOPLEFT", 12, -10)
  view.AnswersHint = W.Text(right, "GameFontDisableSmall")
  view.AnswersHint:SetPoint("TOPLEFT", view.AnswersTitle, "BOTTOMLEFT", 0, -6)
  view.Rows = {}
  for i = 1, ANSWERS do
    local row = ns.CreateFrame("Frame", nil, right)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", view.AnswersTitle, "BOTTOMLEFT", 0, -6 - (i - 1) * 20)
    row:SetPoint("RIGHT", -12, 0)
    row.Text = W.Text(row, "GameFontHighlightSmall")
    row.Text:SetPoint("LEFT", 0, 0)
    row.Text:SetPoint("RIGHT", -90, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)
    row.Invite = W.Button(row, L.CTA_INVITE, function() if row.name then C.Invite(row.name) end end, 80, { small = true })
    row.Invite:SetPoint("RIGHT", 0, 0)
    view.Rows[i] = row
  end

  view.OthersTitle = W.Text(right, "GameFontNormal", L.CTA_OTHERS)
  view.OthersTitle:SetPoint("TOPLEFT", view.AnswersTitle, "BOTTOMLEFT", 0, -6 - ANSWERS * 20 - 10)
  view.OthersHint = W.Text(right, "GameFontDisableSmall", L.CTA_OTHERS_NONE)
  view.OthersHint:SetPoint("TOPLEFT", view.OthersTitle, "BOTTOMLEFT", 0, -6)
  view.Others = {}
  for i = 1, OTHERS do
    local row = ns.CreateFrame("Frame", nil, right)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", view.OthersTitle, "BOTTOMLEFT", 0, -6 - (i - 1) * 22)
    row:SetPoint("RIGHT", -12, 0)
    row.Text = W.Text(row, "GameFontHighlightSmall")
    row.Text:SetPoint("LEFT", 0, 0)
    row.Text:SetPoint("RIGHT", -110, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)
    row.Answer = W.Button(row, L.CTA_ANSWER, function() if row.call then View.Popup(row.call, true) end end, 100, { small = true })
    row.Answer:SetPoint("RIGHT", 0, 0)
    view.Others[i] = row
  end

  local elapsed = 0
  panel:HookScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 1 then return end
    elapsed = 0
    view:RefreshTimes()
  end)
  ns.On("CTA", function() if panel:IsVisible() then view:Refresh() end end)
  ns.On("ROSTER", function() if panel:IsVisible() then view:Refresh() end end)

  function view:RefreshTimes()
    local call = C.mine
    if call and not call.over then
      local left = math.max(0, math.floor(call.ends - GetTime()))
      f.State:SetText(L.CTA_RUNNING:format(math.floor(left / 60), left % 60))
    elseif call then
      f.State:SetText(L.CTA_OVER)
    else
      f.State:SetText("")
    end
  end

  function view:Refresh()
    if not f.char then f.char = C.MyChars()[1] end
    -- a dungeon for the character's level when none is picked yet
    if not f.dungeon then
      for _, d in ipairs(C.Dungeons()) do
        if f.char.level >= d.min and f.char.level <= d.max then f.dungeon = d.key end
      end
    end
    -- the role by the character's spec (or as picked by hand under that spec); a new role or a dungeon of
    -- another size fills in whom the group needs anew, numbers typed by hand stay while both are the same
    local role = RememberedRole(f.char)
    if role ~= f.role or f.size ~= C.Size(f.kind == "bg" and "bg" or f.dungeon or "") then
      f.role = role
      f.FillNeed(role)
    end
    f.Role:SetValue(f.role or "dps")
    f.Kind:SetValue(f.kind)
    f.Char:SetText(CharText(f.char))
    local d = f.dungeon and C.Dungeon(f.dungeon)
    if f.kind == "bg" then
      -- a battleground: any one by default, the bracket of the character's level
      f.bg = f.bg or "bg"
      local b = C.Dungeon(f.bg)
      if not f.bracket or f.bracketFor ~= f.char.name then
        f.bracket, f.bracketFor = C.BracketFor(b, f.char.level or 60), f.char.name
      end
      d = { name = b.name, min = f.bracket.min, max = f.bracket.max }
    end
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
    local allowed = C.ChatAllowed()
    f.Chat:SetShown(allowed)
    f.Chat.Label:SetShown(allowed)
    f.Chat:SetChecked(ns.Settings().ctaChat ~= false)
    self:RefreshTimes()

    -- (who comes first, those who declined below)
    local answers = {}
    for _, yes in ipairs({ true, false }) do
      for _, a in ipairs(call and call.answers or {}) do if a.yes == yes then answers[#answers + 1] = a end end
    end
    self.AnswersHint:SetText(#answers > 0 and "" or (call and L.CTA_NO_ANSWERS or L.CTA_ANSWERS_HINT))
    for i, row in ipairs(self.Rows) do
      local a = answers[i]
      row:SetShown(a ~= nil)
      if a then
        if a.yes then
          -- (an answer keeps the character's name as char: Game/CallToArms.lua)
          local text = ("|cff66ff66+|r %s · %s"):format(CharText({ name = a.char or a.from, classFile = a.classFile,
            level = a.level }), RoleName(a.role))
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

    -- the calls of others still running, newest first
    local list = {}
    for _, other in pairs(C.incoming) do if other.ends > GetTime() then list[#list + 1] = other end end
    table.sort(list, function(a, b) return a.ends > b.ends end)
    self.OthersHint:SetShown(#list == 0)
    for i, row in ipairs(self.Others) do
      local other = list[i]
      row:SetShown(other ~= nil)
      row.call = other
      if other then
        row.Text:SetText(("%s: %s (%d–%d) · %s"):format(W.ClassName(other.char, other.classFile), other.name,
          other.min, other.max, NeedText(other.need, other.bg)))
      end
    end
  end

  return view
end

UI.RegisterTab("cta", 9.5, "TAB_CTA", Build, nil, function() return ns.GameCTA and ns.GameCTA.Enabled() end)

-- Opens the tab (the title bar button, /cta)
function View.Show()
  if not ns.GameCTA.Enabled() then Say("off") return end
  if not UI.IsShown() then ns.Print(ns.L.OPEN_WITH_J) return end
  UI.SelectTab("cta")
end

function View.Toggle() View.Show() end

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
      pop.role = RememberedRole(self.char)
      pop.Role:SetValue(pop.role)
    end)
    pop.Checks[i] = check
  end
  pop.RoleLabel = W.Text(pop, "GameFontNormalSmall", L.CTA_ROLE)
  pop.Role = W.Segmented(pop, {
    { value = "tank", text = L.CTA_ROLE_TANK }, { value = "heal", text = L.CTA_ROLE_HEAL }, { value = "dps", text = L.CTA_ROLE_DPS },
  }, function(value)
    pop.role = value
    if pop.char then RememberRole(pop.char, value) end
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
  local sub = L.CTA_POPUP_NEED:format(NeedText(call.need, call.bg))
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
  pop.role = pop.char and RememberedRole(pop.char) or "dps"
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

-- A call came in: shown now, or after the one on screen, or (in combat) once the fight is over
-- (now: the player asked for it, from the tab)
-- No popup now: in combat, or in a dungeon or raid (settings.ctaNoInstance, on by default)
local function Waits()
  if InCombatLockdown() then return true end
  if ns.Settings().ctaNoInstance == false then return false end
  local inside, kind = IsInInstance()
  return inside and (kind == "party" or kind == "raid") or false
end

function View.Popup(call, now)
  if not now and (Waits() or (pop and pop:IsShown() and pop.call)) then
    if not tContains(queue, call.id) then queue[#queue + 1] = call.id end
    return
  end
  ShowCall(call)
end

-- The next call still running and not answered (none in combat: they wait for its end)
function View.Next()
  if Waits() or (pop and pop:IsShown() and pop.call) then return end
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

-- the fight is over, or the dungeon left: the calls that came meanwhile (if still running)
local combat = ns.CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:RegisterEvent("PLAYER_ENTERING_WORLD")
combat:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_ENTERING_WORLD" and not queue[1] then return end
  C_Timer.After(event == "PLAYER_ENTERING_WORLD" and 3 or 1, View.Next)
end)
