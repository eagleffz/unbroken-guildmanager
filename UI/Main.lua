-- The UnbrokenGM window: ButtonFrameTemplate with portrait, side tabs, the tab content area and bottom
-- tabs. Resizable via a grip; size and position are saved. Opening selects the tab that was open last
-- in this session; every login or reload starts on the chat tab.
--
-- UnbrokenGM lives inside Blizzard's guild window (CommunitiesFrame): J, the guild micro button and
-- Escape open and close Blizzard's window as always, and UnbrokenGM's window is a child of it, drawn on
-- top while Blizzard's own drawing is at alpha 0. Blizzard's window lies under UnbrokenGM's (same top left
-- corner, covered by it) at a lower frame level. So Blizzard's own frames (note boxes, invite button, text
-- editor) are part of the same window and can be laid over UnbrokenGM's controls: on Forever the parts of
-- a window are drawn and hit at the strata of the window itself, so a Blizzard frame could never lie
-- over a separate UnbrokenGM window (found in game 2026-11-09). Blizzard's window is only ever opened and
-- closed by Blizzard's own code (key binding, micro button, its close button), so it stays untainted.
local _, ns = ...
local W = ns.Widgets

local UI = {}
ns.UI = UI

-- UnbrokenGM's frame level above Blizzard's window: above all of its parts (its chat edit box sits at 1200,
-- the member panel at 1000), so none of them catches a click meant for UnbrokenGM
local LEVEL_ABOVE_HOST = 1300
local HOST_DIALOGS = { "NotificationSettingsDialog", "EditStreamDialog" }

local tabs = {}      -- {key, label, builder, button, panel, view}
local byKey = {}
local frame
local current
local history, goingBack = {}, false -- the tabs shown before (UI.Back), newest last
local blizzardMode -- the player asked for Blizzard's own window (UI.ShowBlizzard) until it closes
local placingHost  -- UnbrokenGM itself is moving Blizzard's window (its hooks ignore that)
local hostGeometry -- Blizzard's window's anchors and size before UnbrokenGM moved it
local returnTab    -- side tab on Blizzard's own window back to UnbrokenGM (UI.ShowBlizzard)
local lockdownTold -- the hint for Blizzard's window in battlegrounds was printed (HookHost)
local lastTab -- this session's; the first opening after a login or reload goes to UI.StartTab()
local noGuild, forcedCommunities -- without a guild only the communities (UpdateGuildState)
local bankMode, tabBeforeBank    -- shown at the guild banker without Blizzard's window (UI.ShowAtBank)

-- The tabs as a column on the left of the window (ns.Settings().tabsLeft, on unless switched off in the
-- options): the bottom row never had room for all of them. Each guild tab gets a button here (tab.nav)
-- beside its bottom tab (tab.button); LayoutTabs shows the one or the other.
local NAV_W, NAV_H = 132, 22

local function TabsLeft()
  return ns.Settings().tabsLeft ~= false
end

local function NavButton(parent, text, onClick)
  local button = ns.CreateFrame("Button", nil, parent)
  button:SetHeight(NAV_H)
  button:RegisterForClicks("LeftButtonUp")
  button.Bg = button:CreateTexture(nil, "BACKGROUND")
  button.Bg:SetAllPoints()
  button.Bg:SetColorTexture(1, 1, 1, 0.03)
  button.Selected = button:CreateTexture(nil, "BORDER")
  button.Selected:SetAllPoints()
  button.Selected:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.22)
  button.Selected:Hide()
  button.Bar = button:CreateTexture(nil, "ARTWORK")
  button.Bar:SetPoint("TOPLEFT")
  button.Bar:SetPoint("BOTTOMLEFT")
  button.Bar:SetWidth(3)
  button.Bar:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 1)
  button.Bar:Hide()
  -- a tab with something new (UI.SetTabFlash): a pulsing glow
  button.Flash = button:CreateTexture(nil, "BORDER")
  button.Flash:SetAllPoints()
  button.Flash:SetColorTexture(1, 0.82, 0, 0.25)
  button.Flash:Hide()
  local highlight = button:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.08)
  button.Text = W.Text(button, "GameFontNormalSmall", text)
  button.Text:SetPoint("LEFT", 10, 0)
  button.Text:SetPoint("RIGHT", -4, 0)
  button.Text:SetJustifyH("LEFT")
  button.Text:SetWordWrap(false)
  button:SetScript("OnClick", onClick)
  local pulse = ns.CreateFrame("Frame", nil, button)
  pulse.elapsed = 0
  pulse:SetScript("OnUpdate", function(self, elapsed)
    self.elapsed = (self.elapsed + (elapsed or 0)) % 1.6
    button.Flash:SetAlpha(0.3 + 0.7 * math.abs(math.sin(self.elapsed / 1.6 * math.pi)))
  end)
  pulse:SetScript("OnShow", function() button.Flash:Show() end)
  pulse:SetScript("OnHide", function() button.Flash:Hide() end)
  pulse:Hide()
  button.Pulse = pulse
  return button
end

-- the column's buttons: the tab shown is marked
local function MarkNav()
  for _, tab in ipairs(tabs) do
    local nav = tab.nav
    if nav then
      local on = tab == current
      nav.Selected:SetShown(on)
      nav.Bar:SetShown(on)
      nav.Text:SetFontObject(on and "GameFontHighlightSmall" or "GameFontNormalSmall")
    end
  end
end

-- the button that stands for a tab now: its button in the column, else its bottom tab
local function TabButton(tab)
  if not tab then return nil end
  if tab.nav and tab.nav:IsShown() then return tab.nav end
  return tab.button
end

local page    -- a page shown instead of a tab (UI.ShowPage); kept while the window is closed, so
              -- opening it again in this session comes back to the page

-- overview needs ~520 px height; the Hall of Fame's dungeon table needs ~1130 px width for all 32
-- dungeons and raids at 26 px each (UI/TabFame.lua)
-- no fixed upper limit: the window may be as large as the screen (the grip stops there, UI/Widgets.lua),
-- which gives the boards of the tabs more room on a large monitor
UI.MIN_W, UI.MIN_H, UI.MAX_W, UI.MAX_H = 1130, 560, 4000, 2400

-- Tab modules call this at load time; builder(panel) returns a view with Refresh(event) and optional
-- OnShow() / OnHide(). side: no button in the bottom row (reached by a side tab, the communities)
-- label: the key of the tab's name (the text is read when the window is built, in the language then in force)
-- visible: optional function, the tab (and its button) only while it returns true (the management tab:
-- officers only); such a tab goes last in the row, so hiding it leaves no gap
function UI.RegisterTab(key, order, label, builder, side, visible)
  local tab = { key = key, order = order, label = label, builder = builder, side = side, visible = visible }
  tabs[#tabs + 1] = tab
  byKey[key] = tab
  table.sort(tabs, function(a, b) return a.order < b.order end)
end

-- The tab the first opening after a login or reload shows (settings.startTab, Options, General): a tab's
-- key, or "last" for the tab the window was left on, also in an earlier session (settings.leftTab, kept
-- only while "last" is chosen; settings.lastTab of older versions is dropped by Core/Store.lua).
-- Chat when nothing (else that exists) is chosen. Opening the window again in a session comes back to
-- where it was left, whatever is chosen.
function UI.StartTab()
  local settings = ns.Settings()
  local key = settings.startTab
  if key == "last" then key = settings.leftTab end
  local tab = type(key) == "string" and byKey[key]
  return (tab and not tab.side) and key or "chat"
end

-- Selects tab key: at once while the window is shown, else UnbrokenGM opens on it with the next J (the window
-- after a login, UI/Away.lua: Blizzard's guild window cannot be opened from addon code)
function UI.SelectTabLater(key)
  if not byKey[key] then return end
  if frame and frame:IsVisible() then
    UI.SelectTab(key)
    return
  end
  if page then
    page:Hide()
    page = nil
  end
  lastTab = key
end

-- The tabs of the bottom row in their order: { key, label } (label: the key of the name)
function UI.GuildTabs()
  local list = {}
  for _, tab in ipairs(tabs) do
    if not tab.side then list[#list + 1] = { key = tab.key, label = tab.label } end
  end
  return list
end

-- Blizzard's guild window, UnbrokenGM's host (load on demand: nil until the player opened it once)
local function Host()
  return rawget(_G, "CommunitiesFrame")
end
UI.Host = Host

-- Blizzard's window under UnbrokenGM's top left corner. Its size stays Blizzard's (814 x 426, always
-- smaller than UnbrokenGM's minimum): it is one of Blizzard's managed panels, which lay out by width. By
-- coordinates, never anchored to UnbrokenGM's frame (UnbrokenGM is its child).
-- A few units below UnbrokenGM's top edge: Blizzard's close and minimize buttons stand 3 units above its
-- window and, invisible at alpha 0, took clicks just above UnbrokenGM's title bar (GitHub issue #5,
-- measured with /ugm holes 2026-12-07). UnbrokenGM is taller than Blizzard's window by far.
UI.HOST_DROP = 8
local function PlaceHost()
  local host = Host()
  if not (host and frame) or blizzardMode then return end
  local left, top = frame:GetLeft(), frame:GetTop()
  if not (left and top) then return end
  -- UnbrokenGM's corner is in its own units: with a size of its own (UI.SetScale) they differ from the host's
  local scale = frame.GetScale and frame:GetScale()
  if type(scale) == "number" and scale > 0 then left, top = left * scale, top * scale end
  placingHost = true
  host:ClearAllPoints()
  host:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top - UI.HOST_DROP)
  placingHost = false
  if UI.Notes and UI.Notes.Follow then UI.Notes.Follow() end -- Blizzard's member panel beside UnbrokenGM
  UI.ScheduleHostCheck()
end
UI.PlaceHost = PlaceHost

-- An addon that moves windows (EnhanceQoL's Mover, GitHub issue #5, 2026-12-09) puts Blizzard's window
-- back where the player once dragged it, after UnbrokenGM placed it. Under UnbrokenGM nothing shows; once UnbrokenGM
-- is dragged elsewhere the invisible window swallows the clicks there. One frame after each placing
-- UnbrokenGM looks (UI.Holes): what sticks out is placed once more, and what still sticks out after that
-- takes no mouse until Blizzard's window shows itself or closes (UI.RestoreHostMouse).
local hostCheckDue, hostRetried = false, false
local mutedHost = {} -- frame -> true: mouse switched off by UnbrokenGM
function UI.MuteHostHoles(found)
  if InCombatLockdown() then return end
  for _, hole in ipairs(found) do
    local f = hole.frame
    if f.IsMouseEnabled and f:IsMouseEnabled() and not (f.IsProtected and f:IsProtected()) then
      f:EnableMouse(false)
      mutedHost[f] = true
    end
  end
end

function UI.RestoreHostMouse()
  if InCombatLockdown() then return end
  for f in pairs(mutedHost) do
    f:EnableMouse(true)
    mutedHost[f] = nil
  end
end

function UI.CheckHost()
  hostCheckDue = false
  if blizzardMode or not (frame and frame:IsVisible()) or not UI.Holes then return end
  local found = UI.Holes()
  if not found or #found == 0 then
    hostRetried = false
    return
  end
  if not hostRetried then
    hostRetried = true
    PlaceHost() -- checks again one frame later
    return
  end
  hostRetried = false
  UI.MuteHostHoles(found)
end

function UI.ScheduleHostCheck()
  if hostCheckDue then return end
  hostCheckDue = true
  C_Timer.After(0, function() ns.SafeCall(UI.CheckHost) end)
end

local function SavePosition()
  local settings = ns.Settings()
  local point, _, relPoint, x, y = frame:GetPoint(1)
  settings.point = { point, relPoint, x, y }
  settings.width, settings.height = frame:GetWidth(), frame:GetHeight()
end

-- Size of the whole window, texts included ---------------------------------------------------------------
-- UnbrokenGM's texts are the game's own small fonts in a layout made for them, so "larger text" is the
-- window as a whole made larger (settings.scale, nil: as the game draws it). Only sizes at which the
-- smallest window still fits the screen can be chosen (the slider in the options ends there).
UI.SCALE_MIN, UI.SCALE_MAX, UI.SCALE_STEP = 0.8, 1.5, 0.02

function UI.Scale()
  local scale = ns.Settings().scale
  if type(scale) ~= "number" or scale < 0.5 or scale > 2 then return 1 end
  return scale
end

-- Screen units (UIParent's) per unit of UnbrokenGM's window at scale 1: its host may have a scale of its own
local function HostScale()
  local own = frame and frame.GetEffectiveScale and frame:GetEffectiveScale()
  local set = frame and frame.GetScale and frame:GetScale()
  local base = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
  if type(own) ~= "number" or type(set) ~= "number" or type(base) ~= "number" or set <= 0 or base <= 0 then return 1 end
  return own / set / base
end

-- The largest scale at which the window at its smallest size still fits the screen (at least 1)
function UI.MaxScale()
  local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
  if type(screenW) ~= "number" or type(screenH) ~= "number" then return 1 end
  local host = HostScale()
  return math.max(1, math.min((screenW - 80) / (UI.MIN_W * host), (screenH - 20) / (UI.MIN_H * host)))
end

-- The window no larger than the screen at the scale in force
local function FitScreen()
  local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
  if type(screenW) ~= "number" or type(screenH) ~= "number" then return end
  local unit = HostScale() * UI.Scale()
  local maxW, maxH = math.max(UI.MIN_W, (screenW - 80) / unit), math.max(UI.MIN_H, (screenH - 20) / unit)
  local width, height = frame:GetWidth(), frame:GetHeight()
  if width > maxW or height > maxH then frame:SetSize(math.min(width, maxW), math.min(height, maxH)) end
end

local function ApplyBounds()
  if frame.SetResizeBounds then
    frame:SetResizeBounds(UI.MIN_W, UI.MIN_H, UI.MAX_W, UI.MAX_H)
  else
    if frame.SetMinResize then frame:SetMinResize(UI.MIN_W, UI.MIN_H) end
    if frame.SetMaxResize then frame:SetMaxResize(UI.MAX_W, UI.MAX_H) end
  end
end

-- Side tab exactly like the ones on Blizzard's profession window (LargeSideTabButtonTemplate: rounded tab
-- art, gold frame when selected, hover art), sitting outside the right edge. Falls back to the classic
-- spellbook side tab when the template is missing. tab.sideTab marks it for tooltips beside the tab.
local function SideTab(parent, texture, tooltip, onClick)
  local ok, tab = pcall(ns.CreateFrame, "Frame", nil, parent, "LargeSideTabButtonTemplate")
  if ok and tab and tab.Icon then
    tab.tooltipText = tooltip
    if tab.SetFillToInterior then tab:SetFillToInterior(true) end
    if texture then tab.Icon:SetTexture(texture) end
    if tab.SetCustomOnMouseUpHandler then
      tab:SetCustomOnMouseUpHandler(function(self, button, upInside)
        if button == "LeftButton" and upInside ~= false and onClick then onClick(self) end
      end)
    end
    -- (Blizzard's tab art also with EllesmereUI's look: it leaves the side tabs of its own windows as they are)
    -- lit from the outside while the secure overlay covers it (UI/Commands.lua)
    function tab:SetHover(on)
      if not self.HighlightTexture then return end
      self.HighlightTexture:SetDrawLayer(on and "OVERLAY" or "HIGHLIGHT")
      self.HighlightTexture:SetShown(true)
    end
  else
    tab = ns.CreateFrame("CheckButton", nil, parent)
    tab:SetSize(32, 32)
    local back = tab:CreateTexture(nil, "BACKGROUND")
    back:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
    back:SetSize(64, 64)
    back:SetPoint("TOPLEFT", -3, 11)
    tab.Icon = tab:CreateTexture(nil, "ARTWORK")
    tab.Icon:SetAllPoints()
    if texture then tab.Icon:SetTexture(texture) end
    tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    tab:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight", "ADD")
    tab:SetScript("OnClick", function(self)
      self:SetChecked(self.keepChecked or false)
      if onClick then onClick(self) end
    end)
    W.Tooltip(tab, tooltip)
  end
  tab.sideTab = true
  return tab
end

-- Icon of the communities side tab: the first one this client has
local COMMUNITIES_ICONS = {
  "Interface\\Icons\\Achievement_GuildPerk_HaveGroup WillTravel",
  "Interface\\Icons\\INV_Misc_GroupLooking",
  "Interface\\Icons\\INV_Letter_15",
}
function UI.CommunitiesIcon()
  for _, icon in ipairs(COMMUNITIES_ICONS) do
    if W.TextureExists(icon) then return icon end
  end
  return COMMUNITIES_ICONS[#COMMUNITIES_ICONS]
end

-- The guild emblem drawn into a side tab's icon spot, clipped by the tab's own mask
local function TabEmblem(tab)
  local size = 46
  local bg = tab:CreateTexture(nil, "ARTWORK", nil, 1)
  bg:SetTexture("Interface\\GuildFrame\\GuildFrame")
  bg:SetTexCoord(0.63183594, 0.69238281, 0.61914063, 0.74023438)
  bg:SetSize(size, size)
  bg:SetPoint("CENTER", tab.Icon, "CENTER")
  local emblem = tab:CreateTexture(nil, "ARTWORK", nil, 2)
  emblem:SetSize(size * 56 / 60, size * 64 / 60)
  emblem:SetPoint("CENTER", tab.Icon, "CENTER", 0, -1)
  local border = tab:CreateTexture(nil, "ARTWORK", nil, 3)
  border:SetTexture("Interface\\GuildFrame\\GuildFrame")
  border:SetTexCoord(0.63183594, 0.69238281, 0.74414063, 0.86523438)
  border:SetSize(size, size * 59 / 60)
  border:SetPoint("CENTER", tab.Icon, "CENTER")
  if tab.Mask then
    for _, texture in ipairs({ bg, emblem, border }) do texture:AddMaskTexture(tab.Mask) end
  end
  local holder = { Background = bg, Emblem = emblem, Border = border }
  function holder:Update()
    local set = rawget(_G, "SetLargeGuildTabardTextures")
    self.ok = set ~= nil and IsInGuild() and (pcall(set, "player", self.Emblem, self.Background, self.Border)) or false
    for _, texture in ipairs({ self.Background, self.Emblem, self.Border }) do texture:SetShown(self.ok) end
    tab.Icon:SetShown(not self.ok)
  end
  holder:Update()
  return holder
end

-- The guild's emblem drawn with Blizzard's SetLargeGuildTabardTextures (background, emblem, border).
-- holder.ok is false when the client lacks the function (then the caller keeps its own icon).
function UI.GuildEmblem(parent, size)
  local holder = ns.CreateFrame("Frame", nil, parent)
  holder:SetSize(size, size)
  holder.Background = holder:CreateTexture(nil, "BACKGROUND", nil, 1)
  holder.Background:SetTexture("Interface\\GuildFrame\\GuildFrame")
  holder.Background:SetTexCoord(0.63183594, 0.69238281, 0.61914063, 0.74023438)
  holder.Background:SetAllPoints()
  holder.Emblem = holder:CreateTexture(nil, "BACKGROUND", nil, 2)
  holder.Emblem:SetSize(size * 56 / 60, size * 64 / 60)
  holder.Emblem:SetPoint("CENTER", holder, "TOPLEFT", size * 30 / 60, -size * 31 / 60)
  holder.Border = holder:CreateTexture(nil, "BACKGROUND", nil, 3)
  holder.Border:SetTexture("Interface\\GuildFrame\\GuildFrame")
  holder.Border:SetTexCoord(0.63183594, 0.69238281, 0.74414063, 0.86523438)
  holder.Border:SetPoint("TOPLEFT", 0, -1)
  holder.Border:SetSize(size, size * 59 / 60)
  local mask = holder.CreateMaskTexture and holder:CreateMaskTexture()
  if mask then
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints()
    for _, texture in ipairs({ holder.Background, holder.Emblem, holder.Border }) do texture:AddMaskTexture(mask) end
  end
  function holder:Update()
    local set = rawget(_G, "SetLargeGuildTabardTextures")
    self.ok = set ~= nil and IsInGuild() and (pcall(set, "player", self.Emblem, self.Background, self.Border)) or false
    self:SetShown(self.ok)
  end
  holder:Update()
  return holder
end

local function UpdateTitle()
  local guildName = IsInGuild() and ns.Anon.Guild(GetGuildInfo("player")) or nil
  local title = guildName and (guildName .. ns.L.SEP .. "Unbroken Guildmanager") or "Unbroken Guildmanager"
  if frame.SetTitle then frame:SetTitle(title) elseif frame.TitleText then frame.TitleText:SetText(title) end
  if frame.Emblem then frame.Emblem:Update() end
  if frame.GuildTab and frame.GuildTab.Emblem then frame.GuildTab.Emblem:Update() end
end

-- The shown tab is hidden: it lets go of what it watched (club streams)
local function TellHidden()
  -- with a page open the tab was already told it is hidden
  if not page and current and current.view and current.view.OnHide then ns.SafeCall(current.view.OnHide, current.view) end
  if ns.Chat then ns.Chat.Focus(false) end
end

-- The version text in the window's title bar; a newer release in the guild is said in the chat only at
-- the login: the one remembered from earlier sessions, or one seen in the first minute (members answer
-- the login then). Later in the session it only shows in the title bar, the chat is not interrupted.
local LOGIN_WINDOW = 60
local announced, loginAt
function UI.VersionOnLogin()
  loginAt, announced = GetTime(), nil
  -- a moment later: the chat frame is ready and the first answers of the guild are in
  C_Timer.After(10, function() ns.SafeCall(UI.UpdateVersion) end)
end

function UI.UpdateVersion()
  local L = ns.L
  local newer = ns.Sync and ns.Sync.NewerVersion()
  if frame and frame.Version then
    local text = L.VERSION_SHOWN:format(ns.Version())
    if newer then text = text .. " " .. L.SEP .. " |cffff9933" .. L.UPDATE_AVAILABLE:format(newer) .. "|r" end
    frame.Version.Text:SetText(text)
    -- only as wide as its text: the rest of the title bar stays free for dragging the window
    frame.Version:SetWidth(math.max(40, (frame.Version.Text:GetStringWidth() or 0) + 4))
  end
  if newer and not announced and loginAt and GetTime() - loginAt <= LOGIN_WINDOW then
    announced = newer
    ns.Print(L.UPDATE_CHAT:format(newer, ns.Version()))
  end
end

local function Build()
  frame = ns.CreateFrame("Frame", "UnbrokenGMFrame", Host() or UIParent, "ButtonFrameTemplate")
  frame:Hide()
  ns.Skin.Apply("Window", frame) -- EllesmereUI's look (UI/Skin.lua), before UnbrokenGM draws into the frame
  local settings = ns.Settings()
  -- a saved size outside the bounds (older versions, a jumped resize) comes back inside them
  frame:SetSize(math.min(UI.MAX_W, math.max(UI.MIN_W, settings.width or 1000)),
    math.min(UI.MAX_H, math.max(UI.MIN_H, settings.height or 600)))
  if frame.SetScale then frame:SetScale(math.min(UI.Scale(), UI.MaxScale())) end
  local p = settings.point
  if type(p) == "table" and p[1] then
    frame:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
  else
    frame:SetPoint("CENTER", 0, 40)
  end
  if UI.Scale() ~= 1 then FitScreen() end -- at the game's own size the window is as it always was
  -- strata and frame level come from Blizzard's window (UI.Embed); no SetToplevel: a click must never
  -- raise UnbrokenGM above the Blizzard frames it lays over its own controls
  frame:SetClampedToScreen(true)
  frame:SetClampRectInsets(0, 60, 0, 0) -- keep the side tabs right of the window on screen
  frame:SetMovable(true)
  frame:SetResizable(true)
  ApplyBounds()
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  -- while dragging, Blizzard's member panel beside UnbrokenGM follows every frame. Blizzard's window itself
  -- (drawn at alpha 0 under UnbrokenGM, nothing to click during a drag) follows once at the end: moved on
  -- every frame, a guild of 958 lagged badly while dragging (reported 2026-11-23)
  local function Follow()
    if UI.Notes and UI.Notes.Follow then UI.Notes.Follow() end
  end
  frame:SetScript("OnDragStart", function(self)
    self:StartMoving()
    self:SetScript("OnUpdate", Follow)
  end)
  frame:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    self:StopMovingOrSizing()
    SavePosition()
    PlaceHost()
  end)
  if frame.SetPortraitToAsset then
    frame:SetPortraitToAsset(W.LOGO)
  elseif frame.portrait then
    frame.portrait:SetTexture(W.LOGO)
  end
  if rawget(_G, "ButtonFrameTemplate_HideButtonBar") then ButtonFrameTemplate_HideButtonBar(frame) end
  if frame.Inset then frame.Inset:Hide() end
  -- no UISpecialFrames entry: Escape closes Blizzard's window, and UnbrokenGM with it. The close button
  -- clicks Blizzard's own close button (secure click, UI/Commands.lua), so Blizzard's code closes it.
  frame.Close = frame.CloseButton or rawget(_G, "UnbrokenGMFrameCloseButton")
  ns.Skin.Apply("CloseButton", frame.Close)
  if type(frame.Close) == "table" and frame.Close.SetScript and UI.SecureAction then
    UI.SecureAction(frame.Close, function()
      if bankMode then return nil end -- no Blizzard window to close: the click closes UnbrokenGM itself
      local host = Host()
      local close = host and (host.CloseButton or rawget(_G, "CommunitiesFrameCloseButton"))
      return close and { click = close } or nil
    end)
    -- a click that reaches the button itself (in combat no secure button lies over it): close directly,
    -- closing is allowed in combat
    frame.Close:SetScript("OnClick", function() UI.Hide() end)
  end

  -- the gear left of the close button: UnbrokenGM's options (UI/Options.lua)
  -- a red panel button with a gold cog, like the close button beside it (the cog without a background
  -- of its own where the client has one)
  local cog = "Interface\\Scenarios\\ScenarioIcon-Interact"
  if not W.TextureExists(cog) then cog = "Interface\\Buttons\\UI-OptionsButton" end
  frame.OptionsButton = W.IconButton(frame, cog, 22, function() UI.ToggleOptions() end, ns.L.OPTIONS_TITLE)
  frame.OptionsButton:SetSize(28, 22)
  frame.OptionsButton.Icon:SetSize(15, 15)
  frame.OptionsButton.Icon:SetTexCoord(0, 1, 0, 1)
  if type(frame.Close) == "table" and frame.Close.GetObjectType then
    frame.OptionsButton:SetPoint("RIGHT", frame.Close, "LEFT", -1, 0)
    -- the template's border and title bar lie 500 levels above the frame, the close button above them;
    -- two levels above the close button's, so the bar's art never covers the button's own
    frame.OptionsButton:SetFrameLevel(frame.Close:GetFrameLevel() + 2)
  else
    frame.OptionsButton:SetPoint("TOPRIGHT", -30, -1)
    frame.OptionsButton:SetFrameLevel(frame:GetFrameLevel() + 510)
  end

  -- sync now, left of the cog: the own summaries go out at once (the guild data and the DKP channel:
  -- DKP, raid groups, mains & alts, Discord names), whoever has more answers; the member list is asked
  -- for anew. At most every 15 seconds.
  local refresh = "Interface\\Buttons\\UI-RefreshButton"
  frame.SyncButton = W.IconButton(frame, W.TextureExists(refresh) and refresh or cog, 22, function()
    if UI.lastSyncNow and GetTime() - UI.lastSyncNow < 15 then
      ns.Print(ns.L.SYNC_NOW_WAIT)
      return
    end
    UI.lastSyncNow = GetTime()
    if ns.Sync and ns.Sync.SendSummary then ns.SafeCall(ns.Sync.SendSummary) end
    if ns.GameDKP and ns.GameDKP.SendSummary then ns.SafeCall(ns.GameDKP.SendSummary, true) end
    -- (through the roster's gap like every other request: two rosters within seconds got "too fast")
    ns.Roster.Request(true, true)
    ns.Print(ns.L.SYNC_NOW_DONE)
  end, ns.L.SYNC_NOW, ns.L.SYNC_NOW_TIP)
  frame.SyncButton:SetSize(28, 22)
  frame.SyncButton.Icon:SetSize(14, 14)
  frame.SyncButton:SetPoint("RIGHT", frame.OptionsButton, "LEFT", -2, 0)
  frame.SyncButton:SetFrameLevel(frame.OptionsButton:GetFrameLevel())

  -- the player dashboard (UI/Dashboard.lua), left of the sync button
  frame.DashButton = W.IconButton(frame, "Interface\\Icons\\INV_Misc_Book_09", 22, function() UI.SelectTab("dashboard") end,
    ns.L.DASH_TITLE, ns.L.DASH_BUTTON_TIP)
  frame.DashButton:SetSize(28, 22)
  frame.DashButton.Icon:SetSize(15, 15)
  frame.DashButton:SetPoint("RIGHT", frame.SyncButton, "LEFT", -2, 0)
  frame.DashButton:SetFrameLevel(frame.OptionsButton:GetFrameLevel())

  -- Blizzard's own guild window, left of the dashboard button (UI.ShowBlizzard: the side tab with the
  -- UnbrokenGM emblem on Blizzard's window leads back)
  frame.BlizzButton = W.IconButton(frame, "Interface\\Icons\\INV_Shirt_GuildTabard_01", 22, function()
    UI.ShowBlizzard()
  end, ns.L.OPEN_BLIZZARD, ns.L.OPEN_BLIZZARD_TIP)
  frame.BlizzButton:SetSize(28, 22)
  frame.BlizzButton.Icon:SetSize(15, 15)
  frame.BlizzButton:SetPoint("RIGHT", frame.DashButton, "LEFT", -2, 0)
  frame.BlizzButton:SetFrameLevel(frame.OptionsButton:GetFrameLevel())

  -- guild emblem in the portrait (Blizzard's own drawing; the grey helmet when the guild has none)
  frame.Emblem = UI.GuildEmblem(frame, 60)
  frame.Emblem:SetPoint("TOPLEFT", -5, 8)
  frame.Emblem:SetFrameLevel(frame:GetFrameLevel() + 300)
  if frame.Emblem.ok then
    local portrait = frame.PortraitContainer and frame.PortraitContainer.portrait or frame.portrait
    if portrait then portrait:SetAlpha(0) end
  end
  -- EllesmereUI's windows have no portrait: no emblem in its place either
  if ns.Skin.Active() then frame.Emblem:SetAlpha(0) end

  -- side tabs outside the right edge, exactly like Blizzard's profession window: UnbrokenGM with the guild
  -- emblem, the communities.
  -- back from the communities to the guild tab used last
  frame.GuildTab = SideTab(frame, W.LOGO, ns.L.ICON_GUILD, function() UI.SelectTab(UI.lastGuildTab or "chat") end)
  frame.GuildTab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -60)
  frame.GuildTab:SetChecked(true)
  frame.GuildTab.Emblem = TabEmblem(frame.GuildTab)
  -- with a community picked in Blizzard's window (communities view), the guild tab picks the guild there
  -- again first (UI/Commands.lua), so notes and invites work on the guild
  UI.OptionalAction(frame.GuildTab, function()
    return UI.Action.SelectGuild(function() UI.SelectTab(UI.lastGuildTab or "chat") end)
  end)
  -- the communities under it: UnbrokenGM covers Blizzard's guild window, which also held the player's
  -- communities, so they get UnbrokenGM's own view (UI/TabCommunities.lua)
  frame.CommunitiesTab = SideTab(frame, UI.CommunitiesIcon(), ns.L.ICON_COMMUNITIES, function() UI.SelectTab("communities") end)
  frame.CommunitiesTab:SetChecked(false)
  -- something new in a community: the mark Blizzard's window shows next to it, here on the side tab
  local dot = frame.CommunitiesTab:CreateTexture(nil, "OVERLAY", nil, 7)
  dot:SetSize(14, 14)
  dot:SetPoint("TOPRIGHT", frame.CommunitiesTab.Icon, "TOPRIGHT", 4, 4)
  if C_Texture and C_Texture.GetAtlasExists and C_Texture.GetAtlasExists("communities-icon-notification") then
    dot:SetAtlas("communities-icon-notification")
  else
    dot:SetTexture("Interface\\AddOns\\" .. ns.ADDON .. "\\Textures\\Dot")
    dot:SetVertexColor(0.35, 0.78, 1)
  end
  dot:Hide()
  frame.CommunitiesTab.Dot = dot
  UpdateTitle()

  -- content area (the portrait overlaps its top-left corner; tabs keep their first row clear of it)
  frame.Content = ns.CreateFrame("Frame", nil, frame)
  frame.Content:SetPoint("TOPLEFT", 12, -30)
  frame.Content:SetPoint("BOTTOMRIGHT", -10, 12)

  -- the installed version at the left of the title bar (right of the portrait), and a note when a
  -- guild member already uses a newer release (Game/Sync.lua). On the title bar's level like the cog.
  frame.Version = ns.CreateFrame("Frame", nil, frame)
  frame.Version:SetSize(280, 16)
  frame.Version:SetPoint("TOPLEFT", 66, -3)
  frame.Version:SetFrameLevel(frame.OptionsButton:GetFrameLevel())
  -- back: the tab shown before (UI.Back), right of the version
  frame.BackButton = W.IconButton(frame, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up", 22, function() UI.Back() end,
    ns.L.BACK, ns.L.BACK_TIP)
  frame.BackButton:SetSize(28, 22)
  frame.BackButton.Icon:SetSize(20, 20)
  -- the page icon is a button of its own (a frame around an arrow): inside the panel button it looked like
  -- two buttons (seen in game 2026-12-04). Only the arrow of Blizzard's square buttons, where there is one.
  local arrows = "Interface\\Buttons\\SquareButtonTextures"
  if W.TextureExists(arrows) then
    local known = rawget(_G, "SQUARE_BUTTON_TEXCOORDS")
    local c = (known and known.LEFT) or { 0.234375, 0.421875, 0.015625, 0.203125 }
    frame.BackButton.Icon:SetTexture(arrows)
    frame.BackButton.Icon:SetTexCoord(c[1], c[2], c[3], c[4])
    frame.BackButton.Icon:SetSize(12, 12)
    frame.BackButton.Icon:SetVertexColor(1, 0.82, 0)
    -- grey while there is nothing to go back to
    hooksecurefunc(frame.BackButton, "SetEnabled", function(self, on)
      if on then self.Icon:SetVertexColor(1, 0.82, 0) else self.Icon:SetVertexColor(0.5, 0.5, 0.5) end
    end)
  else
    frame.BackButton.Icon:SetTexCoord(0.25, 0.75, 0.25, 0.75)
  end
  frame.BackButton:SetPoint("LEFT", frame.Version, "RIGHT", 4, 0)
  frame.BackButton:SetFrameLevel(frame.OptionsButton:GetFrameLevel())
  frame.BackButton:SetEnabled(false)
  frame.Version.Text = W.Text(frame.Version, "GameFontDisableSmall")
  frame.Version.Text:SetPoint("LEFT")
  frame.Version:EnableMouse(true)
  frame.Version:SetScript("OnEnter", function(self)
    local newer = ns.Sync and ns.Sync.NewerVersion()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(ns.L.VERSION_SHOWN:format(ns.Version()), 1, 0.82, 0)
    GameTooltip:AddLine(newer and ns.L.UPDATE_TIP:format(newer) or ns.L.VERSION_CURRENT, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame.Version:SetScript("OnLeave", function() GameTooltip:Hide() end)
  UI.UpdateVersion()

  -- the tabs' column on the left (TabsLeft)
  frame.Nav = ns.CreateFrame("Frame", nil, frame)
  -- (below the guild emblem in the portrait, which reaches about 52 down; with EllesmereUI there is none)
  frame.Nav:SetPoint("TOPLEFT", 12, ns.Skin.Active() and -30 or -58)
  frame.Nav:SetPoint("BOTTOMLEFT", 12, 12)
  frame.Nav:SetWidth(NAV_W)

  local buttons = 0
  for _, tab in ipairs(tabs) do
    tab.panel = ns.CreateFrame("Frame", nil, frame.Content)
    tab.panel:SetAllPoints()
    tab.panel:Hide()
    if not tab.side then
      buttons = buttons + 1
      tab.index = buttons
      tab.button = W.Tab(frame, buttons, ns.L[tab.label], function() UI.SelectTab(tab.key) end)
      UI.OptionalAction(tab.button, function()
        if bankMode then return nil end -- no Blizzard window to pick the guild in
        return UI.Action.SelectGuild(function() UI.SelectTab(tab.key) end)
      end)
      tab.nav = NavButton(frame.Nav, ns.L[tab.label], function() UI.SelectTab(tab.key) end)
      UI.OptionalAction(tab.nav, function()
        if bankMode then return nil end
        return UI.Action.SelectGuild(function() UI.SelectTab(tab.key) end)
      end)
    end
  end
  if rawget(_G, "PanelTemplates_SetNumTabs") then pcall(PanelTemplates_SetNumTabs, frame, buttons) end
  for key, on in pairs(UI.tabFlash) do UI.SetTabFlash(key, on) end

  W.ResizeGrip(frame, function() SavePosition() end)
  frame:SetScript("OnSizeChanged", function()
    PlaceHost()
    if current and current.view and current.view.OnResize then ns.SafeCall(current.view.OnResize, current.view) end
  end)
  -- (no sounds of its own: Blizzard's window plays its open and close sounds)
  frame:SetScript("OnHide", function()
    if UI.HideOverlay then UI.HideOverlay() end
    if UI.HideOptions then UI.HideOptions() end -- the options are a window of their own (UI/Options.lua)
    if bankMode then -- the next opening with J comes back to where the window was before the banker
      bankMode = nil
      lastTab = tabBeforeBank
    end
    -- Blizzard's own window instead (UI.ShowBlizzard): its chat shows the same club stream UnbrokenGM
    -- focused, and unfocusing it here left Blizzard's chat empty. Told when Blizzard's window closes.
    if blizzardMode then return end
    TellHidden()
  end)
  frame:SetScript("OnShow", function()
    if not page and current and current.view and current.view.OnShow then ns.SafeCall(current.view.OnShow, current.view) end
  end)
  UI.frame = frame
end

-- Sets the size of the window (nil or 1: as the game draws it); its top left corner stays where it is
function UI.SetScale(scale)
  if type(scale) ~= "number" or scale == 1 then scale = nil end
  if scale then scale = math.min(scale, UI.MaxScale()) end
  ns.Settings().scale = scale
  if frame and frame.SetScale then
    local was = frame:GetEffectiveScale()
    local left, top = frame:GetLeft(), frame:GetTop()
    frame:SetScale(UI.Scale())
    local now = frame:GetEffectiveScale()
    if left and top and type(was) == "number" and type(now) == "number" and now > 0 then
      frame:ClearAllPoints()
      frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * was / now, top * was / now)
    end
    FitScreen()
    SavePosition()
    PlaceHost()
  end
  if UI.OptionsScaleChanged then UI.OptionsScaleChanged() end
end

-- Makes the window taller or lower by delta (a board that needs more rows, UI/Board.lua): its top edge
-- stays, it never leaves the screen and never gets lower than its smallest size. Returns what it changed by.
function UI.GrowWindow(delta)
  if not frame or type(delta) ~= "number" or delta == 0 then return 0 end
  local screenH = UIParent:GetHeight()
  local most = UI.MAX_H
  if type(screenH) == "number" then most = math.max(UI.MIN_H, (screenH - 20) / (HostScale() * UI.Scale())) end
  local was = frame:GetHeight()
  local to = math.max(UI.MIN_H, math.min(most, was + delta))
  if math.abs(to - was) < 0.5 then return 0 end
  local left, top = frame:GetLeft(), frame:GetTop()
  if left and top then
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  end
  frame:SetHeight(to)
  SavePosition()
  PlaceHost()
  return to - was
end

-- Controller: left and right go along a view's toolbar (W.Page), its controls as they stand from left to
-- right. The game's nearest button sideways was at times one in the row below.
function UI.LinkToolbar(panel)
  local shell = panel and rawget(panel, "UnbrokenGMPage")
  if shell then ns.Pad.RowOf(shell.Bar) end
end

-- A page shown in the content area instead of a tab (the character page). It hides the current tab
-- and remembers it; selecting any tab hides the page again.
function UI.ShowPage(newPage)
  if not frame then UI.Show() end
  if page and page ~= newPage then page:Hide() end
  if current and current.panel:IsShown() then
    if current.view and current.view.OnHide then ns.SafeCall(current.view.OnHide, current.view) end
    current.panel:Hide()
  end
  page = newPage
  page:Show()
  UI.LinkToolbar(page)
end

function UI.Content()
  if not frame then Build() end
  return frame.Content
end

-- Who sees a tab the officers set (the guild's settings, Core/DKP.lua show...): a visible function for
-- UI.RegisterTab. "officers" are those who may edit DKP.
function UI.TabShown(setting)
  return function()
    local G = ns.GameDKP
    local who = G and G.Config and G.Config()[setting] or "all"
    if who == "off" then return false end
    if who == "officers" then return G.CanEdit() == true end
    return true
  end
end

local function TabVisible(tab)
  return not tab.visible or tab.visible() == true
end

-- Back to the tab shown before (one that can still be shown)
function UI.Back()
  while #history > 0 do
    local key = table.remove(history)
    local tab = byKey[key]
    if tab and TabVisible(tab) and tab ~= current then
      goingBack = true
      local ok, err = pcall(UI.SelectTab, key)
      goingBack = false
      if not ok then ns.SafeCall(error, err) end
      return
    end
  end
  if frame and frame.BackButton then frame.BackButton:SetEnabled(false) end
end

function UI.SelectTab(key)
  if noGuild and byKey.communities and not (byKey[key] and byKey[key].side) then key = "communities" end
  if byKey[key] and not TabVisible(byKey[key]) then key = "chat" end
  local tab = byKey[key]
  if not tab or not frame then return end
  if page then
    page:Hide()
    page = nil
  end
  if current and current ~= tab then
    if current.view and current.view.OnHide then ns.SafeCall(current.view.OnHide, current.view) end
    current.panel:Hide()
  end
  local built = not tab.view
  if built then
    local ok, view = ns.Perf.Call("build", key, pcall, tab.builder, tab.panel)
    if not ok then
      ns.SafeCall(error, view)
      view = {}
    end
    tab.view = view or {}
  end
  if current and current ~= tab and not goingBack then
    history[#history + 1] = current.key
    if #history > 20 then table.remove(history, 1) end
  end
  current = tab
  MarkNav()
  if frame.BackButton then frame.BackButton:SetEnabled(#history > 0) end
  if not tab.side then UI.lastGuildTab = key end
  if frame.GuildTab then frame.GuildTab:SetChecked(not tab.side) end
  if frame.CommunitiesTab then frame.CommunitiesTab:SetChecked(key == "communities") end
  lastTab = key -- opening the window again in this session comes back here; a login or reload: UI.StartTab
  if not tab.side and not bankMode and ns.Settings().startTab == "last" then ns.Settings().leftTab = key end
  ns.Perf.Mark("tab " .. tostring(key) .. ": panel shown")
  tab.panel:Show()
  -- a side tab (communities) leaves no bottom tab selected
  if rawget(_G, "PanelTemplates_SetTab") then pcall(PanelTemplates_SetTab, frame, tab.index or 0) end
  ns.Perf.Mark("tab " .. tostring(key) .. ": OnShow")
  if tab.view.OnShow then ns.Perf.Call("show", key, ns.SafeCall, tab.view.OnShow, tab.view) end
  ns.Perf.Mark("tab " .. tostring(key) .. ": refresh")
  if tab.view.Refresh then ns.Perf.Call("refresh", key, ns.SafeCall, tab.view.Refresh, tab.view) end
  if built and UI.RefreshGamepad then UI.RefreshGamepad() end -- (defined further down)
  UI.LinkToolbar(tab.panel)
  if UI.LinkUpForGamepad then UI.LinkUpForGamepad(tab.view) end
  -- (a hitch named this: the time went after all of UnbrokenGM's work for the tab, to the game or others)
  ns.Perf.Mark("tab " .. tostring(key) .. ": done")
end

function UI.Current()
  return current and current.key
end

-- A bottom tab glows (pulsing) while it has something new, e.g. an event not yet seen (UI/TabEvents.lua).
-- Kept while the window is not built yet and applied once it is.
UI.tabFlash = {}
local FLASH_PERIOD = 1.2
local FLASH_COLOR = { 1, 0.62, 0.12 } -- a warm gold, unlike any other tab

-- A copy of each of the tab's own texture pieces (left, middle, right, active or not), drawn added on top in
-- FLASH_COLOR: the whole tab lights up in its own outline. Each copy shows while its piece shows.
local function GlowCopies(button)
  local copies = {}
  local regions = { button:GetRegions() }
  for _, region in ipairs(regions) do
    if type(region) == "table" and region.GetObjectType and region:GetObjectType() == "Texture" and region ~= button:GetHighlightTexture() then
      local atlas = region.GetAtlas and region:GetAtlas()
      local file = region.GetTexture and region:GetTexture()
      if atlas or file then
        local copy = button:CreateTexture(nil, "OVERLAY", nil, 2)
        if atlas then copy:SetAtlas(atlas) else copy:SetTexture(file) end
        if not atlas and region.GetTexCoord then copy:SetTexCoord(region:GetTexCoord()) end
        copy:SetAllPoints(region)
        if copy.SetBlendMode then copy:SetBlendMode("ADD") end
        copy:SetVertexColor(FLASH_COLOR[1], FLASH_COLOR[2], FLASH_COLOR[3])
        copies[#copies + 1] = { copy = copy, source = region }
      end
    end
  end
  return copies
end

function UI.SetTabFlash(key, on)
  on = on and true or nil
  UI.tabFlash[key] = on
  local tab = byKey[key]
  if tab and tab.nav then tab.nav.Pulse:SetShown(on == true) end
  local button = tab and tab.button
  if not button then return end
  if on and not rawget(button, "guildyGlow") then
    local copies = GlowCopies(button)
    rawset(button, "guildyGlow", copies)
    local label = button.GetFontString and button:GetFontString()
    local pulse = ns.CreateFrame("Frame", nil, button)
    pulse.elapsed = 0
    pulse:SetScript("OnUpdate", function(self, elapsed)
      self.elapsed = (self.elapsed + (elapsed or 0)) % FLASH_PERIOD
      local wave = math.abs(math.sin(self.elapsed / FLASH_PERIOD * math.pi))
      for _, entry in ipairs(copies) do
        entry.copy:SetShown(entry.source:IsShown())
        entry.copy:SetAlpha(0.35 + 0.65 * wave)
      end
      -- the tab's name brightens with it
      if label and label.SetTextColor then label:SetTextColor(1, 0.82 + 0.18 * wave, 0.2 + 0.8 * wave) end
    end)
    pulse:SetScript("OnHide", function()
      for _, entry in ipairs(copies) do entry.copy:Hide() end
      if label and label.SetTextColor then label:SetTextColor(1, 0.82, 0) end
    end)
    rawset(button, "guildyPulse", pulse)
  end
  local pulse = rawget(button, "guildyPulse")
  if pulse then pulse:SetShown(on == true) end
end

-- The view of a tab once it was built (tests, cross-tab calls)
function UI.TabView(key)
  local tab = byKey[key]
  return tab and tab.view
end

-- Without a guild only the communities make sense: the other tab buttons go away and the window
-- shows the communities. Joining a guild brings them back (and the chat, when the communities were forced).
local function LayoutTabs()
  -- side tabs: guild, communities; without a guild the communities in the guild tab's place
  frame.GuildTab:SetShown(not noGuild and not bankMode)
  frame.CommunitiesTab:SetShown(not bankMode)
  frame.CommunitiesTab:ClearAllPoints()
  if noGuild then
    frame.CommunitiesTab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -60)
  else
    frame.CommunitiesTab:SetPoint("TOPLEFT", frame.GuildTab, "BOTTOMLEFT", 0, -8)
  end
  -- the column on the left (TabsLeft): the shown tabs one below the other, the view right of it; the
  -- bottom row then stays hidden
  local left = TabsLeft() and not noGuild
  frame.Nav:SetShown(left)
  frame.Content:ClearAllPoints()
  frame.Content:SetPoint("TOPLEFT", left and (12 + NAV_W + 8) or 12, -30)
  frame.Content:SetPoint("BOTTOMRIGHT", -10, 12)
  local above
  for _, tab in ipairs(tabs) do
    local nav = tab.nav
    if nav then
      local shown = left and TabVisible(tab)
      nav:SetShown(shown)
      if shown then
        nav:ClearAllPoints()
        if above then
          nav:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -2)
        else
          nav:SetPoint("TOPLEFT", frame.Nav, "TOPLEFT", 0, -4)
        end
        nav:SetPoint("RIGHT", frame.Nav, "RIGHT", 0, 0)
        above = nav
      end
    end
  end
  MarkNav()
  -- bottom row: hidden without a guild or with the column; the shown ones side by side (tabs for some
  -- ranks or one loot system only leave no gap)
  local previous
  for _, tab in ipairs(tabs) do
    local button = tab.button
    if button then
      local shown = not noGuild and not left and TabVisible(tab)
      button:SetShown(shown)
      if shown then
        button:ClearAllPoints()
        -- wide enough for its name with room on both sides
        local label = button.GetFontString and button:GetFontString()
        local textW = label and label:GetStringWidth() or 0
        if type(textW) == "number" and textW > 0 and (button:GetWidth() or 0) < textW + 28 then
          button:SetWidth(textW + 28)
        end
        if previous then
          -- side by side, never on top of each other: an overlap (Blizzard's slanted tab art was meant
          -- for -14, -4 still covered the neighbour on WoW Forever, seen in game 2026-12-04) hid names
          button:SetPoint("LEFT", previous, "RIGHT", 2, 0)
        else
          button:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2)
        end
        previous = button
      end
    end
  end
  -- more than the window is wide (many tabs, a narrow window): the tabs tighter around their names
  local total, shownTabs = 12, {}
  for _, tab in ipairs(tabs) do
    local button = tab.button
    if button and button:IsShown() then
      total = total + (button:GetWidth() or 0) + 2
      shownTabs[#shownTabs + 1] = button
    end
  end
  local room = (frame:GetWidth() or 0) - 12
  if room > 0 and total > room then
    for _, button in ipairs(shownTabs) do
      local label = button.GetFontString and button:GetFontString()
      local textW = label and label:GetStringWidth() or 0
      if type(textW) == "number" and textW > 0 then button:SetWidth(textW + 14) end
    end
  end
end

local function UpdateGuildState()
  if not frame then return end
  local was = noGuild
  noGuild = not IsInGuild()
  LayoutTabs()
  if not frame:IsShown() then return end
  if noGuild and not (current and current.side) then
    forcedCommunities = true
    UI.SelectTab("communities")
  elseif was and not noGuild and forcedCommunities then
    forcedCommunities = nil
    UI.SelectTab("chat")
  end
end

-- Controller mode (UI/Gamepad.lua) ---------------------------------------------------------------------
-- An alpha of 0 still counts as visible for the game's cursor, so it also went to Blizzard's buttons under
-- UnbrokenGM and to its lists there (seen with Blizzard's own debug view, SmartNavigationDebug, 2026-11-24).
-- While UnbrokenGM covers the window, Blizzard's parts are ignored by it; its window shown again
-- (UI.ShowBlizzard) clears that. Kept: UnbrokenGM, the dialogs and the member panel over or beside UnbrokenGM.
local function HostForGamepad(ignored)
  local host = Host()
  if not (host and frame) or not ns.Pad.Active() then return end
  local keep = { [frame] = true }
  for _, key in ipairs(HOST_DIALOGS) do
    local dialog = rawget(host, key)
    if dialog then keep[dialog] = true end
  end
  local detail = rawget(host, "GuildMemberDetailFrame")
  if detail then keep[detail] = true end
  for _, child in ipairs({ host:GetChildren() }) do
    if not keep[child] then ns.Pad.Ignore(child, ignored) end
  end
end

-- Left and right on a bottom tab go to the tab beside it: the game's nearest button from the bank tab was
-- the chat's input line above (seen 2026-11-24). Set whenever the window opens, for the tabs shown then.
local function LinkTabsForGamepad()
  if not (frame and ns.Pad.Active()) then return end
  if TabsLeft() then return end -- (the column: the game's own up and down)
  local buttons = {}
  for _, tab in ipairs(tabs) do buttons[#buttons + 1] = tab.button end
  ns.Pad.Row(buttons)
end

-- Between the bottom tabs and the view shown above them: up from any bottom tab goes to the view's entry,
-- its input line (chat, communities; a view can name another as view.GamepadEntry), down from it to the
-- tab of the view. The chat's lines are no button: up went to the dropdown at the top, and down from the
-- input line to nothing (seen 2026-11-24). Views without an entry keep the game's own choice.
local function LinkUpForGamepad(view)
  if not (frame and ns.Pad.Active()) then return end
  local entry = view and (rawget(view, "GamepadEntry") or rawget(view, "Input"))
  if not TabsLeft() then
    for _, tab in ipairs(tabs) do
      if tab.button then ns.Pad.Jump(tab.button, "UP", entry) end
    end
  end
  local tab = current
  local button = tab and (TabButton(tab) or (tab.key == "communities" and frame.CommunitiesTab))
  if entry then ns.Pad.Jump(entry, "DOWN", button) end
end
UI.LinkUpForGamepad = LinkUpForGamepad

-- The game collects the window's buttons again (a tab built for the first time: its buttons are new, and
-- ns.CreateFrame keeps the game from collecting them one frame at a time)
local function RefreshGamepad()
  if blizzardMode then return end
  ns.Pad.Refresh(Host())
end
UI.RefreshGamepad = RefreshGamepad

-- Where the cursor starts when the window opens: the tab of the view shown (the chat, as usually), not the
-- button the game found top left (the cog of the options, seen 2026-11-24). One frame later: the game sets
-- up the window for the controller after it was shown.
local function FocusGamepad()
  if blizzardMode or not (frame and frame:IsShown()) then return end
  local tab = current
  local button = tab and (TabButton(tab) or (tab.key == "communities" and frame.CommunitiesTab))
  if button and button:IsShown() then ns.Pad.Target(Host(), button) end
end
UI.FocusGamepad = FocusGamepad

-- L1 and R1 (the shoulder buttons) stay the game's and other addons'. UnbrokenGM bound them to its bottom
-- tabs as override bindings for a while (1.13.0): that took them from controller addons like
-- Controller Forever, came back after every fight even with the window closed, and Blizzard's gamepad
-- code reported UnbrokenGM for a blocked SetPreferredGamepadInteractTarget when the window closed (seen
-- 2026-11-24). The tabs are reached with the cursor.

-- UnbrokenGM's window inside Blizzard's: child of it, drawn on top (Blizzard's own drawing at alpha 0),
-- Blizzard's window placed exactly under UnbrokenGM's
local function Embed()
  local host = Host()
  if not (host and frame) then return end
  if not hostGeometry then
    local points = {}
    for i = 1, host:GetNumPoints() or 0 do points[i] = { host:GetPoint(i) } end
    hostGeometry = { points = points }
  end
  if frame:GetParent() ~= host then frame:SetParent(host) end
  frame:SetIgnoreParentAlpha(true)
  -- Blizzard's window (and with it UnbrokenGM's and the controls borrowed from it) up to HIGH: on MEDIUM the
  -- frames of other addons (unit frames, meters) showed through the window. Its children follow it.
  local strata = host:GetFrameStrata()
  if strata ~= "HIGH" and strata ~= "DIALOG" and strata ~= "FULLSCREEN" and strata ~= "FULLSCREEN_DIALOG"
    and not InCombatLockdown() then
    pcall(host.SetFrameStrata, host, "HIGH")
  end
  frame:SetFrameStrata(host:GetFrameStrata())
  frame:SetFrameLevel(host:GetFrameLevel() + LEVEL_ABOVE_HOST)
  host:SetAlpha(0)
  -- Blizzard's dialogs that are parts of its window (opened from its menus, such as a community's
  -- notification settings) stay visible over UnbrokenGM: they have their own DIALOG strata, only the
  -- window's alpha 0 hid them (the same as Blizzard's member panel, UI/Notes.lua)
  for _, key in ipairs(HOST_DIALOGS) do
    local dialog = rawget(host, key)
    if type(dialog) == "table" and dialog.SetIgnoreParentAlpha then dialog:SetIgnoreParentAlpha(true) end
  end
  HostForGamepad(true)
  PlaceHost()
end

-- /ugm holes: the parts of Blizzard's window that are invisible (its alpha 0) but still take the
-- mouse outside UnbrokenGM's window, where they swallow clicks meant for the world (GitHub issue #5)
function UI.Holes()
  local host = Host()
  if not (host and frame and frame:IsVisible()) then return nil end
  local base = UIParent:GetEffectiveScale()
  local function Rect(f)
    local l, b, w, h = f:GetRect()
    if not l then return nil end
    local s = f:GetEffectiveScale() / base
    return l * s, b * s, (l + w) * s, (b + h) * s
  end
  local gl, gb, gr, gt = Rect(frame)
  if not gl then return nil end
  local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
  local found = {}
  local function Walk(f)
    for _, child in ipairs({ f:GetChildren() }) do
      if child ~= frame and child:IsVisible() then
        local l, b, r, t = Rect(child)
        -- (parked off screen, such as Blizzard's member list: nothing to click there)
        local onScreen = l and r > 0 and l < sw and t > 0 and b < sh
        if onScreen and child:IsMouseEnabled() and (child:GetEffectiveAlpha() or 1) < 0.05 and r - l > 1 and t - b > 1
          and (l < gl - 1 or b < gb - 1 or r > gr + 1 or t > gt + 1) then
          found[#found + 1] = { frame = child, name = child:GetDebugName(), rect = { l, b, r, t } }
        end
        Walk(child)
      end
    end
  end
  local l, b, r, t = Rect(host)
  if l and host:IsMouseEnabled() and (l < gl - 1 or b < gb - 1 or r > gr + 1 or t > gt + 1) then
    found[#found + 1] = { frame = host, name = host:GetDebugName(), rect = { l, b, r, t } }
  end
  Walk(host)
  return found, { gl, gb, gr, gt }, { l, b, r, t }
end

-- (in a window to copy from: the lines go to a bug report)
function UI.PrintHoles()
  local found, guildy, blizzard = UI.Holes()
  if not found then ns.Print("holes: open Guildmanager's window first (" .. ns.GuildWindowKey() .. ")") return end
  local function Box(r) return r[1] and ("left %d bottom %d right %d top %d"):format(r[1], r[2], r[3], r[4]) or "?" end
  local host = Host()
  local lines = {
    ("Guildmanager %s, scale %.2f"):format(Box(guildy), frame:GetScale()),
    ("Blizzard %s, scale %.2f, effective %.2f, UIParent %.2f, screen %d x %d"):format(Box(blizzard), host:GetScale(),
      host:GetEffectiveScale(), UIParent:GetEffectiveScale(), UIParent:GetWidth(), UIParent:GetHeight()),
  }
  if #found == 0 then lines[#lines + 1] = "none: nothing invisible of Blizzard's window takes clicks outside Guildmanager" end
  for _, hole in ipairs(found) do lines[#lines + 1] = ("%s  %s"):format(hole.name, Box(hole.rect)) end
  UI.CopyLines(table.concat(lines, "\n"), "Guildmanager holes")
end

-- Fills UnbrokenGM's window when Blizzard's window shows: the tab or page of this session, the
-- communities without a guild
local function Open()
  if not frame then Build() end
  if bankMode then -- J at the banker: from here on the whole window
    bankMode = nil
    lastTab = "bank"
  end
  if returnTab then returnTab:Hide() end
  Embed()
  if UI.Notes then ns.SafeCall(UI.Notes.Prepare) end
  UpdateTitle()
  UI.UpdateUnread()
  if ns.Roster then ns.Roster.Request() end
  frame:Show()
  noGuild = not IsInGuild()
  LayoutTabs()
  LinkTabsForGamepad()
  if ns.GamepadUI() then C_Timer.After(0, FocusGamepad) end
  if noGuild then
    -- only the communities work without a guild
    forcedCommunities = UI.Current() ~= "communities" or forcedCommunities
    UI.SelectTab("communities")
    return
  end
  -- back to where the window was left in this session: the open page (character page) or the tab
  if page then
    page:Show()
    if page.Render then ns.SafeCall(page.Render, page) end
    return
  end
  UI.SelectTab(byKey[lastTab] and lastTab or UI.StartTab())
end

-- Hooks Blizzard's window once it exists (Blizzard_Communities loads on demand)
local hostHooked = false
local function HookHost()
  local host = Host()
  if hostHooked or not host then return end
  hostHooked = true
  host:HookScript("OnShow", function()
    if blizzardMode then return end
    -- Options, General: J opens Blizzard's own window; UnbrokenGM's window is not even built until its
    -- UnbrokenGM tab is clicked (GitHub issue #6). Everything else, sharing included, works as always.
    if ns.Settings().blizzardWindow then
      UI.ShowBlizzard(nil, true)
      return
    end
    ns.Perf.Call("open", "window", ns.SafeCall, Open)
    -- battlegrounds and instances: the game hides the guild chat from addons (chat messaging lockdown,
    -- Core/Runtime.lua), Blizzard's own window still shows it, so it opens instead; its UnbrokenGM tab brings
    -- UnbrokenGM back for the rest. Said once per session.
    if ns.ChatLockdown() then
      UI.ShowBlizzard(ns.L.CHAT_LOCKDOWN_OPENED, lockdownTold)
      lockdownTold = true
    end
  end)
  host:HookScript("OnHide", function()
    UI.RestoreHostMouse()
    -- next time UnbrokenGM again
    if blizzardMode then
      blizzardMode = nil
      TellHidden()
      if returnTab then returnTab:Hide() end
      if frame then frame:Show() end
    end
  end)
  -- Blizzard's panel layout moves its window (other panels opening): back under UnbrokenGM's
  hooksecurefunc(host, "SetPoint", function()
    if not placingHost and not blizzardMode and frame and host:IsShown() then C_Timer.After(0, PlaceHost) end
  end)
  if host:IsShown() and not blizzardMode then
    if ns.Settings().blizzardWindow then UI.ShowBlizzard(nil, true) else ns.SafeCall(Open) end
  end
end

local hostWatch = ns.CreateFrame("Frame")
hostWatch:RegisterEvent("ADDON_LOADED")
hostWatch:RegisterEvent("PLAYER_LOGIN")
hostWatch:SetScript("OnEvent", function(_, event, name)
  if event == "PLAYER_LOGIN" or name == "Blizzard_Communities" then HookHost() end
end)

-- UnbrokenGM is shown with Blizzard's guild window, which only Blizzard's own code opens (J, the guild
-- micro button): opening it from addon code would taint it. Called while it is open, this brings
-- UnbrokenGM back; otherwise it says how to open it.
function UI.Show()
  local host = Host()
  if host and host:IsShown() then
    blizzardMode = nil
    Open()
  else
    ns.Print(ns.WithGuildKey(ns.L.OPEN_WITH_J))
  end
end

-- At the guild banker (Game/Bank.lua): UnbrokenGM on its Bank tab beside the bank, when switched on
-- (settings.bankOpen == true, off by default since 2.0.1). Blizzard's guild window cannot be opened from addon code without
-- tainting it, so here UnbrokenGM's window shows without it, as a window of its own; it closes with the
-- bank. All tabs can be read; what works through Blizzard's own buttons (notes, inviting, editing
-- texts: UI/Commands.lua) waits for the window opened with J, and the communities stay away. With the guild window already open, its Bank tab is selected.
function UI.ShowAtBank()
  if ns.Settings().bankOpen ~= true or not IsInGuild() or blizzardMode then return end
  local host = Host()
  if host and host:IsShown() then
    if frame and frame:IsShown() then UI.SelectTab("bank") end
    return
  end
  if InCombatLockdown() then return end
  if not frame then Build() end
  if not bankMode then tabBeforeBank = lastTab end
  bankMode = true
  if frame:GetParent() ~= UIParent then frame:SetParent(UIParent) end
  frame:SetIgnoreParentAlpha(false)
  -- (HIGH: nothing of other addons shows through; the DKP windows and the dashboard, HIGH and toplevel,
  -- come to the front when clicked)
  frame:SetFrameStrata("HIGH")
  frame:SetFrameLevel(5)
  UpdateTitle()
  frame:Show()
  noGuild = false
  LayoutTabs()
  UI.SelectTab("bank")
end

-- The bank closed: UnbrokenGM with it, when the bank was what opened it
function UI.HideAtBank()
  if bankMode and frame then frame:Hide() end
end

function UI.AtBank()
  return bankMode == true
end

-- Closes Blizzard's window and UnbrokenGM with it (UnbrokenGM's close button normally clicks Blizzard's own)
function UI.Hide()
  local host = Host()
  if host and host:IsShown() then host:Hide() elseif frame then frame:Hide() end
end

function UI.Toggle()
  if UI.IsShown() then UI.Hide() else UI.Show() end
end

function UI.IsShown()
  return frame and frame:IsVisible() or false
end

-- Side tab on Blizzard's own window, where UnbrokenGM's guild tab sits on UnbrokenGM's: back to UnbrokenGM without
-- closing the window. Only shown while Blizzard's window is visible (at alpha 0 it would still catch clicks).
local function ReturnTab(host)
  if returnTab then return returnTab end
  returnTab = SideTab(host, W.LOGO, ns.L.ICON_BACK_TO_GUILDY, function() UI.Show() end)
  -- under Blizzard's own side tabs: placed each time the tab shows (UI.ShowBlizzard), because how
  -- many of them there are depends on the client and on what is picked in the window
  returnTab:SetChecked(false)
  returnTab.Emblem = TabEmblem(returnTab)
  returnTab:Hide()
  return returnTab
end

-- Blizzard's own guild window instead of UnbrokenGM until it closes or its UnbrokenGM tab is clicked
-- (Info tab, member menu, joining a community)
function UI.ShowBlizzard(message, quiet) -- message: said instead of the general hint; quiet: nothing said
  local host = Host()
  if not (host and host:IsShown()) then return end
  blizzardMode = true
  if frame then frame:Hide() end
  if UI.Notes then ns.SafeCall(UI.Notes.Release) end -- Blizzard's member list, and with it its chat
  UI.RestoreHostMouse()
  host:SetAlpha(1)
  HostForGamepad(false)
  if hostGeometry then
    placingHost = true
    host:ClearAllPoints()
    for _, p in ipairs(hostGeometry.points) do host:SetPoint(unpack(p)) end
    placingHost = false
  end
  local back = ReturnTab(host)
  -- Under the lowest of Blizzard's side tabs. At a fixed spot it sat behind Blizzard's fourth tab on
  -- Forever (the guild info), which took its clicks and hid it (seen in game 2026-11-10).
  -- Found by where they are, not by name: every shown child of Blizzard's window that starts at or
  -- beyond its right edge (Forever has a tab the usual names do not cover).
  local lowest
  local right = host:GetRight()
  for _, child in ipairs({ host:GetChildren() }) do
    if child ~= back and child ~= frame and child.IsShown and child:IsShown() and child.GetLeft then
      local left, bottom = child:GetLeft(), child:GetBottom()
      if right and left and bottom and left >= right - 6 and (not lowest or bottom < lowest:GetBottom()) then
        lowest = child
      end
    end
  end
  back:ClearAllPoints()
  if lowest then
    back:SetPoint("TOPLEFT", lowest, "BOTTOMLEFT", 0, -20)
  else
    back:SetPoint("TOPLEFT", host, "TOPRIGHT", 0, -250)
  end
  back.Emblem:Update()
  back:Show()
  if not quiet then ns.Print(message or ns.L.BLIZZARD_OPENED) end
end

-- The side tab on Blizzard's window back to UnbrokenGM (tests)
function UI.ReturnTab()
  return returnTab
end

-- Data changes refresh the visible tab
-- What other UnbrokenGM users send comes as a stream of small messages (after a login dozens of records in a
-- few seconds, more the more members and UnbrokenGM users a guild has). Redrawing the tab for each of them
-- was most of the stutter a guild of 1000 reported (2026-11-16): those events redraw the tab at most
-- once per SYNC_REFRESH seconds while they come from the addon channel (ns.Sync.receiving); the player's
-- own reads (bank, recipe book) still show at once.
local SYNC_EVENTS = { PROFS = true, STATS = true, FAMILY = true, BANK = true, USERS = true, BLACKLIST = true, NEWS = true,
  FAME = true }
UI.SYNC_REFRESH = 1
local syncTimer
local function Refresh(event, ...)
  if not UI.IsShown() or not current or not current.view or not current.view.Refresh then return end
  -- (a drop in a raid redraws no other tab)
  if event == "NEWS" and current.key ~= "info" and current.key ~= "overview" then return end
  if event == "FAME" and current.key ~= "fame" then return end
  ns.Perf.Call("refresh", current.key, ns.SafeCall, current.view.Refresh, current.view, event, ...)
end
local function RefreshLater(event)
  if not UI.IsShown() then return end
  if syncTimer then syncTimer.event = event return end
  syncTimer = { event = event }
  local pending = syncTimer
  C_Timer.After(UI.SYNC_REFRESH, function()
    if syncTimer ~= pending then return end
    syncTimer = nil
    Refresh(pending.event)
  end)
end
-- The data events that wait for the next redraw, redrawn now (tests)
function UI.FlushRefresh()
  local pending = syncTimer
  syncTimer = nil
  if pending then Refresh(pending.event) end
end
for _, event in ipairs({ "ROSTER", "PROFS", "CHAT", "INFO", "HARVEST", "STATS", "USERS", "FAMILY", "PROFILE", "GUILD", "COMMUNITY", "BANK", "BLACKLIST", "NEWS", "EVENTS", "NAMES", "FAME", "MYNOTE" }) do
  if SYNC_EVENTS[event] then
    ns.On(event, function(...)
      if ns.Sync and ns.Sync.receiving then RefreshLater(event) else Refresh(event, ...) end
    end)
  else
    ns.On(event, function(...) Refresh(event, ...) end)
  end
end
-- The mark on the communities side tab while a community has something new
function UI.UpdateUnread()
  local tab = frame and frame.CommunitiesTab
  if tab and tab.Dot then tab.Dot:SetShown(ns.Communities.AnyUnread()) end
end
ns.On("COMMUNITY", function() UI.UpdateUnread() end)
ns.On("CHAT", function(kind) if kind == "community" then UI.UpdateUnread() end end)

ns.On("ROSTER", function()
  if not frame then return end
  UpdateTitle()
  -- a rank changed: tabs for some ranks only (management) come or go
  LayoutTabs()
  if current and not TabVisible(current) and frame:IsShown() then UI.SelectTab("chat") end
end)
-- the guild's loot system changed (Management tab): the DKP tab or the reserves tab
ns.On("DKP", function()
  if not frame then return end
  LayoutTabs()
  if current and not TabVisible(current) and frame:IsShown() then
    local other = current.key == "dkp" and (ns.GameLC and ns.GameLC.Available() and "lootcouncil" or "reserves") or current.key == "reserves" and "dkp" or "chat"
    UI.SelectTab(other)
  end
end)
ns.On("SOFTRES", function()
  if frame then LayoutTabs() end
end)
-- EllesmereUI's skin came after the tabs were laid out for Blizzard's overlapping art (UI/Skin.lua):
-- they covered each other (seen in game 2026-12-04)
ns.On("SKIN", function()
  if frame then LayoutTabs() end
end)
ns.On("VERSION", function() UI.UpdateVersion() end)
ns.On("GUILD", function()
  if not frame then return end
  UpdateTitle()
  UpdateGuildState()
end)

-- Shows the members tab with a filter (from overview bars)
function UI.FilterMembers(filter)
  UI.SelectTab("members")
  local tab = byKey.members
  if tab and tab.view and tab.view.SetFilter then tab.view:SetFilter(filter) end
end

-- The tabs on the left or at the bottom again (the options' switch, ns.Settings().tabsLeft)
function UI.RelayoutTabs()
  if not frame then return end
  LayoutTabs()
  LinkTabsForGamepad()
end
