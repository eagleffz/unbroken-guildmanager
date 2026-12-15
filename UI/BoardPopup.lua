-- The officers' messages (Game/OfficerBoard.lua) as a popup: after the login, and when a new one comes in,
-- each message the player has not marked as read yet, one at a time. Only when it does not get in the way:
-- out of combat, no boss fight, not while loading, a few seconds after the login; in combat it waits for
-- its end. "Read" marks it (the officers see who read it, the Management tab); "Later" closes the popup
-- until the next login (or a new message).
local _, ns = ...

local UI = ns.UI
local W = ns.Widgets

local popup
local later = false     -- "Later" was clicked: not again before the next login or a new message
local ready = false     -- a few seconds after the login
local pending = false

local function Busy()
  if InCombatLockdown and InCombatLockdown() then return true end
  if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
  local encounter = rawget(_G, "IsEncounterInProgress")
  if encounter and encounter() then return true end
  return false
end

local function Colored(name)
  local m = ns.Roster.Find(name)
  return m and W.ClassName(m.name, m.classFile) or (tostring(name):match("^[^-]+"))
end

local function Build()
  local L = ns.L
  popup = W.Box(UIParent, 0.06, 0.95)
  popup:SetFrameStrata("DIALOG")
  popup:SetToplevel(true)
  popup:SetSize(460, 220)
  popup:SetPoint("TOP", 0, -140)
  popup:SetClampedToScreen(true)
  popup:EnableMouse(true)
  popup:SetMovable(true)
  popup:RegisterForDrag("LeftButton")
  popup:SetScript("OnDragStart", popup.StartMoving)
  popup:SetScript("OnDragStop", popup.StopMovingOrSizing)
  popup.Title = W.Text(popup, "GameFontNormalLarge", L.BOARD_POPUP_TITLE)
  popup.Title:SetPoint("TOPLEFT", 14, -12)
  popup.Count = W.Text(popup, "GameFontDisableSmall")
  popup.Count:SetPoint("TOPRIGHT", -14, -16)
  popup.From = W.Text(popup, "GameFontHighlightSmall")
  popup.From:SetPoint("TOPLEFT", 14, -40)
  popup.From:SetPoint("RIGHT", -14, 0)
  popup.From:SetJustifyH("LEFT")
  popup.Text = W.Text(popup, "GameFontHighlight")
  popup.Text:SetPoint("TOPLEFT", 14, -62)
  popup.Text:SetPoint("RIGHT", -14, 0)
  popup.Text:SetJustifyH("LEFT")
  popup.Text:SetJustifyV("TOP")
  popup.Text:SetWordWrap(true)
  popup.Read = W.Button(popup, L.BOARD_POPUP_READ, function()
    if popup.msg then ns.GameBoard.MarkRead(popup.msg.id) end
    UI.BoardPopup.Check()
  end, 160)
  popup.Read:SetPoint("BOTTOMRIGHT", -14, 12)
  popup.Later = W.Button(popup, L.BOARD_POPUP_LATER, function()
    later = true
    popup:Hide()
  end, 100, { small = true })
  popup.Later:SetPoint("BOTTOMLEFT", 14, 14)
  W.Tooltip(popup.Later, L.BOARD_POPUP_LATER, L.BOARD_POPUP_LATER_TIP)
  popup:Hide()
end

local function ShowNext()
  local list = ns.GameBoard.Unread()
  local msg = list[1]
  if not msg then
    if popup then popup:Hide() end
    return
  end
  if not popup then Build() end
  local L = ns.L
  popup.msg = msg
  popup.Count:SetText(#list > 1 and L.BOARD_POPUP_MORE:format(#list - 1) or "")
  popup.From:SetText(L.BOARD_POPUP_FROM:format(Colored(msg.by), date("%d.%m.%y %H:%M", msg.first)))
  popup.Text:SetText(msg.text)
  popup:SetHeight(math.max(150, (popup.Text:GetStringHeight() or 14) + 116))
  popup:Show()
end

local UIB = {}
UI.BoardPopup = UIB

-- shows the next unread message when nothing is in the way, else as soon as it is
function UIB.Check()
  if not ready or later or ns.GameDKP.demo then return end
  if not (ns.GameBoard and ns.GameBoard.Unread()[1]) then
    if popup then popup:Hide() end
    return
  end
  if Busy() then
    pending = true
    return
  end
  pending = false
  ShowNext()
end

local events = ns.CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("ENCOUNTER_END")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    -- (after the login's flood of windows and the guild's data have come in)
    C_Timer.After(10, function()
      ready = true
      UIB.Check()
    end)
  elseif pending then
    C_Timer.After(2, UIB.Check)
  end
end)

local known = {}
ns.On("BOARD", function()
  -- a message not seen before: shows even after "Later"
  for _, msg in ipairs(ns.GameBoard.List()) do
    if not known[msg.id] then
      if next(known) ~= nil or ready then later = false end
      known[msg.id] = true
    end
  end
  if popup and popup:IsShown() and popup.msg and ns.GameBoard.IsRead(popup.msg.id) then ShowNext() end
  UIB.Check()
end)
