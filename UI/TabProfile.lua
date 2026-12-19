-- Profile tab: what every player sets for themselves and tells the guild.
--   Discord:      the player's Discord name (Game/Profile.lua), one for all their characters
--   Main spec:    the primary spec of this character (Game/Profile.lua), before what the talents say
--   Main & alts:  the main and the alts of their characters (UI/Twinks.lua's panel, Game/Twinks.lua)
--   More:         the characters on this account and the own options (UI/Options.lua)
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local DISCORD_W = 340
local TWINKS_W = 420

local function DateText(ts)
  if type(ts) ~= "number" or ts <= 0 then return "?" end
  return date("%d.%m.%Y", ts)
end

local function Colored(name)
  local m = name and ns.Roster.Find(name)
  return m and W.ClassName(m.name, m.classFile) or (name or "?")
end

-- A titled box: title top left, a hairline under it
local function Section(parent, title)
  local box = W.Box(parent)
  box.Heading = W.Text(box, "GameFontNormal", title)
  box.Heading:SetPoint("TOPLEFT", 12, -10)
  local rule = box:CreateTexture(nil, "ARTWORK")
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", 10, -28)
  rule:SetPoint("TOPRIGHT", -10, -28)
  rule:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.25)
  return box
end

local function Wrapped(parent, font, text)
  local line = W.Text(parent, font, text)
  line:SetPoint("RIGHT", -14, 0)
  line:SetJustifyH("LEFT")
  line:SetWordWrap(true)
  return line
end

local function Build(panel)
  local L = ns.L
  local P = ns.GameProfile
  local view = {}

  local page = W.Page(panel)
  -- whose profile: the player's own; officers pick anyone's (UI.ShowProfile, the member menu)
  local function Who() return view.target or ns.PlayerName() end
  local function Other() return view.target ~= nil and not ns.Names.Same(view.target, ns.PlayerName()) end
  local function Officer() return ns.GameDKP.demo or ns.Roster.IsOfficer(ns.PlayerName()) == true end
  local function Pick(name)
    name = ns.Names.Trim and ns.Names.Trim(name or "") or (name or "")
    local m = name ~= "" and ns.Roster.Find(name)
    if name ~= "" and not m then
      ns.Print(L.TWINK_ERR_MEMBER)
      return
    end
    view.target = (m and not ns.Names.Same(m.name, ns.PlayerName())) and m.name or nil
    view.Pick:SetText(view.target or "")
    view.Pick:ClearFocus()
    view.twinksShown = nil
    view:OnShow()
    view:Refresh()
  end
  view.PickMe = page:Right(W.Button(page.Bar, L.TWINK_ME, function() Pick("") end, 60, { small = true }))
  view.PickShow = page:Right(W.Button(page.Bar, L.TWINK_SHOW, function() Pick(view.Pick:GetText()) end, 70, { small = true }), 4)
  view.Pick = page:Right(W.EditBox(page.Bar, 140), 8)
  view.Pick:SetScript("OnEnterPressed", function(self) Pick(self:GetText()) end)
  view.PickLabel = page:Right(W.Text(page.Bar, "GameFontHighlightSmall", L.PROFILE_PICK), 10)
  W.Tooltip(view.Pick, L.PROFILE_PICK, L.PROFILE_PICK_TIP)
  view.Hint = page:Fill(W.Text(page.Bar, "GameFontDisableSmall", L.PROFILE_HINT))
  view.Pick_ = Pick
  local body = page.Body

  -- the player's own details: Discord, main spec, real name ----------------------------------------
  local discord = Section(body, L.PROFILE_SECTION)
  discord:SetPoint("TOPLEFT", 0, 0)
  discord:SetPoint("BOTTOMLEFT", 0, 0)
  discord:SetWidth(DISCORD_W)
  local discordTitle = W.Text(discord, "GameFontNormal", L.PROFILE_DISCORD)
  discordTitle:SetPoint("TOPLEFT", 14, -40)
  local info = Wrapped(discord, "GameFontHighlightSmall", L.PROFILE_DISCORD_INFO)
  info:SetPoint("TOPLEFT", discordTitle, "BOTTOMLEFT", 0, -6)
  local label = W.Text(discord, "GameFontHighlightSmall", L.PROFILE_DISCORD_NAME)
  label:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -14)
  view.Discord = W.EditBox(discord, 200)
  view.Discord:SetMaxLetters(P.MAX_DISCORD)
  view.Discord:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 6, -6)
  view.Discord:HookScript("OnTextChanged", function(_, user) if user then view:RefreshDiscord() end end)
  local function Save()
    local ok, why = P.SetDiscord(view.Discord:GetText(), Who())
    view.Discord:ClearFocus()
    if ok then
      local name = P.Discord(Who())
      ns.Print(name and L.PROFILE_DISCORD_SAVED:format(name) or L.PROFILE_DISCORD_CLEARED)
    else
      ns.Print(L["TWINK_ERR_" .. tostring(why):upper()] or tostring(why))
    end
    view:RefreshDiscord(true)
  end
  view.Discord:SetScript("OnEnterPressed", Save)
  view.Save = W.Button(discord, L.DKP_SAVE, Save, 90, { small = true })
  view.Save:SetPoint("LEFT", view.Discord, "RIGHT", 8, 0)
  view.Clear = W.Button(discord, L.PROFILE_DISCORD_CLEAR, function()
    view.Discord:SetText("")
    Save()
  end, 90, { small = true })
  view.Clear:SetPoint("TOPLEFT", view.Discord, "BOTTOMLEFT", -6, -6)
  view.DiscordState = Wrapped(discord, "GameFontDisableSmall")
  view.DiscordState:SetPoint("TOPLEFT", view.Clear, "BOTTOMLEFT", 2, -10)
  view.DiscordState:SetSpacing(3)

  -- primary spec of this character: goes before what the talents say (spec column, tooltip, raid roles)
  local specTitle = W.Text(discord, "GameFontNormal", L.PROFILE_SPEC)
  specTitle:SetPoint("TOPLEFT", view.DiscordState, "BOTTOMLEFT", 0, -20)
  local specInfo = Wrapped(discord, "GameFontHighlightSmall", L.PROFILE_SPEC_INFO)
  specInfo:SetPoint("TOPLEFT", specTitle, "BOTTOMLEFT", 0, -6)
  local function MyClass()
    if Other() then
      local m = ns.Roster.Find(Who())
      return m and m.classFile
    end
    local _, classFile = UnitClass("player")
    return classFile
  end
  view.Spec = W.MenuButton(discord, L.PROFILE_SPEC_NONE, function()
    local mine = P.Spec(Who())
    local items = { { text = L.PROFILE_SPEC, isTitle = true } }
    for _, choice in ipairs(P.SpecChoices(MyClass())) do
      items[#items + 1] = { text = choice.label, checked = mine == choice.value, onClick = function()
        local ok, why = P.SetSpec(choice.value, Who())
        if ok then ns.Print(L.PROFILE_SPEC_SAVED:format(choice.label)) else ns.Print(L["TWINK_ERR_" .. tostring(why):upper()] or tostring(why)) end
        view:RefreshSpec()
      end }
    end
    items[#items + 1] = { text = L.PROFILE_SPEC_AUTO, checked = mine == nil, onClick = function()
      P.SetSpec("", Who())
      view:RefreshSpec()
    end }
    return items
  end, 240)
  view.Spec:SetPoint("TOPLEFT", specInfo, "BOTTOMLEFT", -2, -8)

  function view:RefreshSpec()
    local mine = P.Spec(Who())
    local text = L.PROFILE_SPEC_AUTO
    for _, choice in ipairs(P.SpecChoices(MyClass())) do
      if choice.value == mine then text = choice.label end
    end
    self.Spec:SetText(text)
  end

  -- the real name: one for all the player's characters, a column of the member list
  local realTitle = W.Text(discord, "GameFontNormal", L.PROFILE_REALNAME)
  realTitle:SetPoint("TOPLEFT", view.Spec, "BOTTOMLEFT", 2, -20)
  local realInfo = Wrapped(discord, "GameFontHighlightSmall", L.PROFILE_REALNAME_INFO)
  realInfo:SetPoint("TOPLEFT", realTitle, "BOTTOMLEFT", 0, -6)
  view.RealName = W.EditBox(discord, 200)
  view.RealName:SetMaxLetters(P.MAX_REALNAME)
  view.RealName:SetPoint("TOPLEFT", realInfo, "BOTTOMLEFT", 6, -8)
  local function SaveReal()
    local ok, why = P.SetRealName(view.RealName:GetText(), Who())
    view.RealName:ClearFocus()
    if ok then
      local name = P.RealName(Who())
      ns.Print(name and L.PROFILE_REALNAME_SAVED:format(name) or L.PROFILE_REALNAME_CLEARED)
    else
      ns.Print(L["TWINK_ERR_" .. tostring(why):upper()] or tostring(why))
    end
    view:RefreshReal(true)
  end
  view.RealName:SetScript("OnEnterPressed", SaveReal)
  view.RealName:HookScript("OnTextChanged", function(_, user) if user then view:RefreshReal() end end)
  view.SaveReal = W.Button(discord, L.DKP_SAVE, SaveReal, 90, { small = true })
  view.SaveReal:SetPoint("LEFT", view.RealName, "RIGHT", 8, 0)

  function view:RefreshReal(force)
    local stored = P.RealName(Who()) or ""
    if force or not self.RealName:HasFocus() then self.RealName:SetText(stored) end
    self.SaveReal:SetEnabled((P.CleanRealName(self.RealName:GetText()) or "") ~= stored)
  end

  -- more: the characters on this account, the own options
  local moreTitle = W.Text(discord, "GameFontNormal", L.PROFILE_MORE)
  view.MoreTitle = moreTitle
  moreTitle:SetPoint("TOPLEFT", view.RealName, "BOTTOMLEFT", -4, -24)
  local chars = W.Button(discord, L.PROFILE_ACCOUNT, function() UI.ShowOptions("members") end, 200, { small = true })
  chars:SetPoint("TOPLEFT", moreTitle, "BOTTOMLEFT", -2, -8)
  W.Tooltip(chars, L.PROFILE_ACCOUNT, L.OPTIONS_PLAYERS_TIP)
  local options = W.Button(discord, L.PROFILE_OPTIONS, function() UI.ShowOptions() end, 200, { small = true })
  options:SetPoint("TOPLEFT", chars, "BOTTOMLEFT", 0, -6)
  view.Chars, view.Options = chars, options

  -- main & alts --------------------------------------------------------------------------------------
  local twinks = Section(body, L.FAMILY)
  twinks:SetPoint("TOPLEFT", discord, "TOPRIGHT", W.GAP, 0)
  twinks:SetPoint("BOTTOMLEFT", discord, "BOTTOMRIGHT", W.GAP, 0)
  twinks:SetWidth(TWINKS_W)
  view.Twinks = UI.Twinks.Panel(twinks, { noPicker = true })

  -- popups and notices: every switch of this player in one place (the same settings the marketplace, the
  -- options and the call to arms window set). on = true means "default on" (~= false), else opt-in (== true).
  local notes = Section(body, L.NOTIFY_SECTION)
  notes:SetPoint("TOPLEFT", twinks, "TOPRIGHT", W.GAP, 0)
  notes:SetPoint("BOTTOMRIGHT", 0, 0)
  view.Notes = notes
  local SWITCHES = {
    { head = L.NOTIFY_POPUPS },
    { key = "orderPopup", text = L.NOTIFY_ORDER_POPUP, on = true },
    { key = "marketPopup", text = L.NOTIFY_MARKET_POPUP, on = true },
    { key = "ctaPopup", text = L.NOTIFY_CTA_POPUP, on = true },
    { key = "raidCheckAuto", text = L.NOTIFY_RAIDCHECK, on = true },
    { key = "ctaNoInstance", text = L.NOTIFY_CTA_INSTANCE, on = true, quiet = true }, -- (on is the quiet way)
    { key = "ding60", text = L.NOTIFY_DING, tip = L.OPTIONS_DING, on = true },
    { head = L.NOTIFY_CHAT },
    { key = "marketNotify", text = L.NOTIFY_MARKET_CHAT, on = true },
    { key = "orderNotifyAll", text = L.NOTIFY_ORDER_ALL },
    { key = "blacklistAlert", text = L.NOTIFY_BLACKLIST, tip = L.OPTIONS_BLACKLIST_ALERT, on = true },
    { key = "eventRemind", text = L.NOTIFY_EVENT_REMIND, tip = L.OPTIONS_EVENT_REMIND, on = true },
    { key = "eventPost", text = L.NOTIFY_EVENT_POST, tip = L.OPTIONS_EVENT_POST, on = true },
    { key = "wkRemind", text = L.NOTIFY_WK_REMIND, on = true },
    { key = "ctaChat", text = L.NOTIFY_CTA_CHAT, on = true },
    { key = "dkpSound", text = L.NOTIFY_DKP_SOUND, on = true },
  }
  local function IsOn(s) local v = ns.Settings()[s.key] if s.on then return v ~= false end return v == true end
  local function SetOn(s, on) ns.Settings()[s.key] = on and true or false end
  view.Switches = {}
  local last, y = nil, -40
  for _, s in ipairs(SWITCHES) do
    if s.head then
      local head = W.Text(notes, "GameFontNormalSmall", s.head)
      head:SetPoint("TOPLEFT", 14, last and y - 10 or y)
      y = (last and y - 10 or y) - 18
      last = head
    else
      local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, notes, "UICheckButtonTemplate"))
      check:SetSize(22, 22)
      check:SetPoint("TOPLEFT", 10, y)
      check.Label = W.Text(notes, "GameFontHighlightSmall", s.text)
      check.Label:SetPoint("LEFT", check, "RIGHT", 2, 0)
      check.Label:SetPoint("RIGHT", notes, "RIGHT", -12, 0)
      check.Label:SetJustifyH("LEFT")
      check.Label:SetWordWrap(false)
      check:SetScript("OnClick", function(self)
        SetOn(s, self:GetChecked())
        if ns.UI.Market and ns.UI.Market.Refresh then ns.SafeCall(ns.UI.Market.Refresh) end
      end)
      W.Tooltip(check, s.text, s.tip or L["NOTIFY_TIP_" .. s.key])
      check.s = s
      view.Switches[#view.Switches + 1] = check
      y = y - 24
      last = check
    end
  end
  local function All(on)
    -- off: every one off; nil: back to the defaults (the opt-in ones stay off)
    for _, check in ipairs(view.Switches) do SetOn(check.s, on == nil and check.s.on or check.s.quiet or false) end
    view:RefreshNotes()
    if ns.UI.Market and ns.UI.Market.Refresh then ns.SafeCall(ns.UI.Market.Refresh) end
  end
  view.AllOff = W.Button(notes, L.NOTIFY_ALL_OFF, function() All(false) end, 96, { small = true })
  view.AllOff:SetPoint("TOPLEFT", 12, y - 10)
  view.AllOn = W.Button(notes, L.NOTIFY_DEFAULTS, function() All(nil) end, 96, { small = true })
  view.AllOn:SetPoint("LEFT", view.AllOff, "RIGHT", 6, 0)
  view.NotesHint = Wrapped(notes, "GameFontDisableSmall", L.NOTIFY_HINT)
  view.NotesHint:SetPoint("TOPLEFT", view.AllOff, "BOTTOMLEFT", 2, -10)

  function view:RefreshNotes()
    for _, check in ipairs(self.Switches) do check:SetChecked(IsOn(check.s)) end
  end

  -- the field as stored (not while the player types, unless force)
  function view:RefreshDiscord(force)
    local stored = P.Discord(Who()) or ""
    if force or not self.Discord:HasFocus() and not self.typing then self.Discord:SetText(stored) end
    local typed = P.CleanDiscord(self.Discord:GetText()) or ""
    self.Save:SetEnabled(typed ~= stored)
    self.Clear:SetEnabled(stored ~= "")
    local lines = {}
    local mainKey = P.MainKey(Who())
    local main = ns.Roster.Find(mainKey)
    if main and main.key ~= ns.Names.Key(Who()) then
      lines[#lines + 1] = L.PROFILE_DISCORD_MAIN:format(Colored(main.name))
    else
      lines[#lines + 1] = L.PROFILE_DISCORD_ALL
    end
    local rec = P.Record(Who())
    if rec and rec.d ~= "" then lines[#lines + 1] = L.TWINK_SET_BY:format(Colored(rec.by), DateText(rec.ts)) end
    self.DiscordState:SetText(table.concat(lines, "\n"))
  end

  -- whose profile shows: the picker for officers, the hint, the own-only buttons
  function view:RefreshWho()
    if self.target and not Officer() then self.target = nil end
    local officer = Officer()
    for _, part in ipairs({ self.PickLabel, self.Pick, self.PickShow, self.PickMe }) do part:SetShown(officer) end
    self.PickMe:SetEnabled(Other())
    if not self.Pick:HasFocus() then self.Pick:SetText(self.target or "") end
    self.Hint:SetText(Other() and ("|cffff9933" .. L.PROFILE_HINT_OTHER:format(Colored(Who())) .. "|r") or L.PROFILE_HINT)
    for _, part in ipairs({ self.MoreTitle, self.Chars, self.Options, self.Notes }) do part:SetShown(not Other()) end
  end

  function view:Refresh()
    if not panel:IsVisible() then return end
    self:RefreshWho()
    self:RefreshDiscord()
    self:RefreshSpec()
    self:RefreshReal()
    if not self.twinksShown then
      self.twinksShown = true
      self.Twinks:Select(Who())
    else
      self.Twinks:Refresh()
    end
  end

  function view:OnShow()
    self:RefreshNotes()
    self:RefreshWho()
    self:RefreshDiscord(true)
    self:RefreshSpec()
    self:RefreshReal(true)
  end

  for _, event in ipairs({ "PROFILE", "TWINKS", "FAMILY" }) do
    ns.On(event, function() view:Refresh() end)
  end

  return view
end

-- every player
UI.RegisterTab("profile", 10.4, "TAB_PROFILE", Build)

-- Opens the profile tab on another player's profile (officers; others get their own)
function UI.ShowProfile(name)
  if UI.IsShown and not UI.IsShown() and UI.Show then UI.Show() end
  if UI.SelectTab then UI.SelectTab("profile") end
  local view = UI.TabView and UI.TabView("profile")
  if view and view.Pick_ then view.Pick_(name) end
end
