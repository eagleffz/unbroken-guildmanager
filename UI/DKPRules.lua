-- The guild's DKP rules in one small window: DKP per boss, the bonuses, decay, lowest bid, bid step, the
-- times of auctions and rolls, the price of a rolled item, the loot quality and the two switches. Officers
-- (GameDKP.CanEdit) change and save them for the whole guild (GameDKP.SaveConfig, sent as DCFG); everyone
-- else reads them. Opened from the DKP tab ("Settings") and the management tab.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local Rules = {}
UI.DKPRules = Rules

local WIDTH, PAD, ROW = 440, 16, 26
-- the numbers, in this order: key, locale key
local NUMBERS = {
  { "boss", "DKP_CFG_BOSS" }, { "ontime", "DKP_CFG_ONTIME" }, { "finish", "DKP_CFG_FINISH" },
  { "decay", "DKP_CFG_DECAY" }, { "decayDay", "DKP_CFG_DECAY_DAY", menu = "day" },
  { "decayHour", "DKP_CFG_DECAY_HOUR", menu = "hour" }, { "minBid", "DKP_CFG_MINBID" }, { "step", "DKP_CFG_STEP" },
  { "bidTime", "DKP_CFG_BIDTIME" }, { "rollTime", "DKP_CFG_ROLLTIME" }, { "rollPrice", "DKP_CFG_ROLLPRICE" },
  { "quality", "DKP_CFG_QUALITY", menu = "quality" },
}
local SWITCHES = { { "negative", "DKP_CFG_NEGATIVE" }, { "plusOne", "DKP_CFG_PLUSONE", "DKP_CFG_PLUSONE_TIP" } }

local win

local function Say(why)
  local key = "DKP_ERR_" .. tostring(why):upper()
  local text = ns.L[key]
  ns.Print(text ~= key and text or tostring(why))
end

-- An item quality in its color, by the game's own name ("Episch", "Rare")
local function QualityText(q)
  local colors = rawget(_G, "ITEM_QUALITY_COLORS")
  local c = colors and colors[q]
  local name = rawget(_G, "ITEM_QUALITY" .. tostring(q) .. "_DESC") or tostring(q)
  local hex = c and c.hex
  return hex and (hex .. name .. "|r") or name
end

-- the texts of a menu's values: quality, weekday (0 off, 1 Monday .. 7 Sunday), hour
local MENU_TEXT = {
  quality = QualityText,
  day = function(v)
    if v == 0 then return ns.L.DKP_DECAY_OFF end
    return ns.L["DKP_DAY_" .. v] or tostring(v)
  end,
  hour = function(v) return ("%02d:00"):format(v) end,
}
local function Build()
  local L = ns.L
  local G = ns.GameDKP
  win = W.Box(UIParent, 0.06, 0.95)
  local f = win
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetSize(WIDTH, 120 + #NUMBERS * ROW + #SWITCHES * ROW + 70)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetPoint("CENTER", 0, 40)
  local close = ns.CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  _G.UnbrokenGMDKPRules = f
  tinsert(UISpecialFrames, "UnbrokenGMDKPRules")

  f.Title = W.Text(f, "GameFontNormalLarge", L.DKP_RULES_TITLE)
  f.Title:SetPoint("TOPLEFT", PAD, -PAD)
  f.Sub = W.Text(f, "GameFontHighlightSmall")
  f.Sub:SetPoint("TOPLEFT", f.Title, "BOTTOMLEFT", 0, -8)
  f.Sub:SetPoint("RIGHT", -PAD, 0)
  f.Sub:SetJustifyH("LEFT")
  f.Sub:SetWordWrap(true)

  f.Boxes = {}
  local top = -76
  for i, def in ipairs(NUMBERS) do
    local key = def[1]
    local label = W.Text(f, "GameFontHighlightSmall", L[def[2]])
    label:SetPoint("TOPLEFT", PAD, top - (i - 1) * ROW - 4)
    label:SetPoint("RIGHT", f, "RIGHT", -170, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    local limits = ns.DKP.LIMITS and ns.DKP.LIMITS[key]
    local box
    if def.menu then
      -- a menu of the values (the loot quality in its colors, the decay's weekday and hour); box.value holds it
      local Show = MENU_TEXT[def.menu]
      box = W.MenuButton(f, "", function()
        local items = { { text = L[def[2]], isTitle = true } }
        for q = limits and limits[1] or 0, limits and limits[2] or 5 do
          items[#items + 1] = { text = Show(q), checked = box.value == q, onClick = function() box:SetValue(q) end }
        end
        return items
      end, 150)
      box:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, top - (i - 1) * ROW + 2)
      function box:SetValue(q)
        self.value = tonumber(q)
        self:SetText(self.value and Show(self.value) or "")
      end
    else
      box = W.EditBox(f, 70, true)
      box:SetMaxLetters(6)
      box:SetPoint("TOPRIGHT", f, "TOPRIGHT", -96, top - (i - 1) * ROW)
      box:SetJustifyH("RIGHT")
      local range = W.Text(f, "GameFontDisableSmall", limits and L.DKP_RULES_RANGE:format(limits[1], limits[2]) or "")
      range:SetPoint("LEFT", box, "RIGHT", 8, 0)
    end
    box.key = key
    f.Boxes[#f.Boxes + 1] = box
  end
  -- Tab moves to the next box (menus left out)
  local typed = {}
  for _, box in ipairs(f.Boxes) do if not box.SetValue then typed[#typed + 1] = box end end
  for i, box in ipairs(typed) do
    box:SetScript("OnTabPressed", function() typed[i % #typed + 1]:SetFocus() end)
  end

  f.Checks = {}
  local switchTop = top - #NUMBERS * ROW - 6
  for i, def in ipairs(SWITCHES) do
    local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate"))
    check:SetSize(22, 22)
    check:SetPoint("TOPLEFT", PAD - 4, switchTop - (i - 1) * ROW)
    check.Label = W.Text(f, "GameFontHighlightSmall", L[def[2]])
    check.Label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    check.Label:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
    check.Label:SetJustifyH("LEFT")
    if def[3] then W.Tooltip(check, L[def[2]], L[def[3]]) end
    check.key = def[1]
    f.Checks[#f.Checks + 1] = check
  end

  f.Save = W.Button(f, L.DKP_SAVE, function()
    if not G.CanEdit() then Say("rights") return end
    local values = {}
    for k, v in pairs(G.Config()) do values[k] = v end
    local bad = {}
    for _, box in ipairs(f.Boxes) do
      local n
      if box.SetValue then
        n = box.value
      else
        box:ClearFocus()
        n = tonumber(box:GetText() or "")
      end
      local limits = ns.DKP.LIMITS and ns.DKP.LIMITS[box.key]
      if n and limits and n >= limits[1] and n <= limits[2] then
        values[box.key] = math.floor(n)
      else
        bad[#bad + 1] = box.key
      end
    end
    for _, check in ipairs(f.Checks) do values[check.key] = check:GetChecked() and true or false end
    -- the automatic decay's day or hour changed: from now on (nothing made up for before)
    local old = G.Config()
    if values.decayDay ~= old.decayDay or values.decayHour ~= old.decayHour then values.decaySet = ns.Now() end
    if #bad > 0 then
      ns.Print(L.DKP_RULES_BAD)
      Rules.Refresh(true)
      return
    end
    if G.SaveConfig(values) then ns.Print(L.DKP_RULES_SAVED) else Say("rights") end
    Rules.Refresh()
  end, 110, { small = true })
  f.Save:SetPoint("BOTTOMLEFT", PAD - 2, PAD)
  f.Defaults = W.Button(f, L.DKP_RULES_DEFAULTS, function()
    for _, box in ipairs(f.Boxes) do
      if box.SetValue then box:SetValue(ns.DKP.DEFAULTS[box.key]) else box:SetText(tostring(ns.DKP.DEFAULTS[box.key])) end
    end
    for _, check in ipairs(f.Checks) do check:SetChecked(ns.DKP.DEFAULTS[check.key] == true) end
  end, 110, { small = true })
  f.Defaults:SetPoint("LEFT", f.Save, "RIGHT", 8, 0)
  W.Tooltip(f.Defaults, L.DKP_RULES_DEFAULTS, L.DKP_RULES_DEFAULTS_TIP)
  f.State = W.Text(f, "GameFontDisableSmall")
  f.State:SetPoint("BOTTOMLEFT", f.Save, "TOPLEFT", 2, 8)
  f.State:SetPoint("RIGHT", -PAD, 0)
  f.State:SetJustifyH("LEFT")

  f:SetScript("OnShow", function() Rules.Refresh() end)
  ns.On("DKP", function() if f:IsShown() then Rules.Refresh(true) end end)
end

-- keepTyped: boxes that have the focus keep what is typed there
function Rules.Refresh(keepTyped)
  if not win then return end
  local L = ns.L
  local G = ns.GameDKP
  local config = G.Config()
  local can = G.CanEdit()
  for _, box in ipairs(win.Boxes) do
    if box.SetValue then
      box:SetValue(config[box.key])
    elseif not (keepTyped and box:HasFocus()) then
      box:SetText(tostring(config[box.key] or ""))
    end
    box:SetEnabled(can)
  end
  for _, check in ipairs(win.Checks) do
    check:SetChecked(config[check.key] == true)
    check:SetEnabled(can)
  end
  win.Save:SetEnabled(can)
  win.Defaults:SetShown(can)
  win.Sub:SetText(can and L.DKP_RULES_SUB or L.DKP_RULES_SUB_READ)
  if config.by and config.ts > 0 then
    local m = G.Member and G.Member(config.by)
    local who = m and W.ClassName(m.name, m.classFile) or config.by
    win.State:SetText(L.DKP_RULES_BY:format(who, date("%d.%m.%Y %H:%M", config.ts)))
  else
    win.State:SetText(L.DKP_RULES_STANDARD)
  end
end

function Rules.Show()
  if not win then Build() end
  win:Show()
  win:Raise()
  Rules.Refresh()
end

function Rules.Toggle()
  if win and win:IsShown() then win:Hide() else Rules.Show() end
end
