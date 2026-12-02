-- DKP tab: the standings (left) and the ledger (right). Officers start and end a raid, give bonuses,
-- add or take DKP from the members they picked, run the decay, change the settings and take entries
-- back (right click in the ledger). Everyone else reads. Rules in Core/DKP.lua, the game in Game/DKP.lua,
-- the loot master and bid windows in UI/DKPWindows.lua.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local ROW = 18
local COLS = {
  { key = "name", width = 160 },
  { key = "dkp", width = 60, desc = true },
  { key = "earned", width = 70, desc = true },
  { key = "spent", width = 70, desc = true },
  { key = "last", width = 90, desc = true },
}

local function DateText(ts)
  if type(ts) ~= "number" or ts <= 0 then return "" end
  return date("%d.%m. %H:%M", ts)
end

local function Signed(n)
  if n > 0 then return "|cff40e040+" .. n .. "|r" end
  if n < 0 then return "|cffff5a4a" .. n .. "|r" end
  return "0"
end

-- The settings: one number field per value, the checkbox for bids beyond the balance
local FIELDS = { "boss", "ontime", "finish", "decay", "minBid", "step", "bidTime", "rollTime", "rollPrice", "quality" }
local settingsPanel
local function OpenSettings()
  local L = ns.L
  if not settingsPanel then
    local panel = W.Box(UIParent, 0.06, 0.9)
    -- (below DIALOG: the reset's question, UI.Confirm, shows above it)
    panel:SetFrameStrata("HIGH")
    panel:SetSize(320, 64 + #FIELDS * 24 + 60)
    panel:SetPoint("CENTER")
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    local title = W.Text(panel, "GameFontNormalLarge", L.DKP_SETTINGS)
    title:SetPoint("TOP", 0, -12)
    panel.Fields = {}
    for i, key in ipairs(FIELDS) do
      local label = W.Text(panel, "GameFontHighlightSmall", L["DKP_CFG_" .. key:upper()])
      label:SetPoint("TOPLEFT", 16, -42 - (i - 1) * 24)
      label:SetWidth(200)
      local box = W.EditBox(panel, 70, true)
      box:SetPoint("TOPRIGHT", -20, -38 - (i - 1) * 24)
      panel.Fields[key] = box
    end
    local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate"))
    check:SetSize(22, 22)
    check:SetPoint("TOPLEFT", 12, -38 - #FIELDS * 24)
    local checkLabel = W.Text(panel, "GameFontHighlightSmall", L.DKP_CFG_NEGATIVE)
    checkLabel:SetPoint("LEFT", check, "RIGHT", 2, 0)
    panel.Negative = check
    local save = W.Button(panel, L.DKP_SAVE, function()
      local values = { negative = panel.Negative:GetChecked() and true or false }
      for key, box in pairs(panel.Fields) do values[key] = tonumber(box:GetText()) end
      if ns.GameDKP.SaveConfig(values) then panel:Hide() end
    end, 100)
    save:SetPoint("BOTTOMRIGHT", panel, "BOTTOM", -4, 12)
    local cancel = W.Button(panel, L.DKP_CANCEL, function() panel:Hide() end, 100)
    cancel:SetPoint("BOTTOMLEFT", panel, "BOTTOM", 4, 12)
    -- resetting DKP: officers only (the settings are theirs), a pool or all of them, then the red question
    -- with what it touches. An entry in the ledger like any other, so it can be undone there.
    local reset = W.Button(panel, "|cffff5a4a" .. L.RESET_BUTTON .. "|r", nil, 140, { small = true })
    reset:SetPoint("BOTTOM", panel, "BOTTOM", 0, 44)
    reset:SetScript("OnClick", function(self)
      local G = ns.GameDKP
      if not G.CanEdit() then ns.Print(L.DKP_ERR_RIGHTS) return end
      local function Ask(pool)
        local count = 0
        if pool == "*" then
          for _, book in pairs(G.AllPools()) do for _ in pairs(book) do count = count + 1 end end
        else
          for _ in pairs(G.Standings(pool)) do count = count + 1 end
        end
        local what = pool == "*" and L.RESET_ALL or G.PoolName(pool)
        UI.Confirm(L.RESET_CONFIRM:format(what, count), { run = function()
          -- the DKP tab shows the pool reset (or the overview) when the reset redraws it
          ns.Settings().dkpPool = pool
          local entry, why = G.Reset(pool)
          if entry then
            ns.Print(L.RESET_DONE:format(what))
            settingsPanel:Hide()
          elseif why then
            ns.Print(L["DKP_ERR_" .. why:upper()])
          end
        end }, L.RESET_BUTTON, true)
      end
      -- every pool there is: those with DKP (also of groups deleted since), then the planned groups
      local items, listed = { { text = L.RESET_WHICH, isTitle = true } }, {}
      local function Item(pool)
        if listed[pool] then return end
        listed[pool] = true
        local count = 0
        for _ in pairs(G.Standings(pool)) do count = count + 1 end
        items[#items + 1] = { text = G.PoolName(pool) .. "  |cff999999(" .. count .. ")|r", onClick = function() Ask(pool) end }
      end
      if G.AllPools()[""] then Item("") end
      for _, group in ipairs(ns.GameRaidGroups.Groups()) do Item(group.id) end
      for pool in pairs(G.AllPools()) do Item(pool) end
      items[#items + 1] = { text = "|cffff5a4a" .. L.RESET_ALL .. "|r", onClick = function() Ask("*") end }
      W.OpenMenu(self, items, 220)
    end)
    W.Tooltip(reset, L.RESET_BUTTON, L.RESET_TIP)
    panel:SetHeight(panel:GetHeight() + 30)
    settingsPanel = panel
  end
  local config = ns.GameDKP.Config()
  for key, box in pairs(settingsPanel.Fields) do box:SetText(tostring(config[key])) end
  settingsPanel.Negative:SetChecked(config.negative)
  settingsPanel:Show()
end

-- Whispering someone from a right click menu (the chat's own way)
function UI.DKPWhisper(name)
  local tell = rawget(_G, "ChatFrame_SendTell") or (rawget(_G, "ChatFrameUtil") and ChatFrameUtil.SendTell)
  if tell then pcall(tell, ns.Names.ToServer(name)) end
end

-- Adjusting one player: "+/-" an amount or "set to" a value, in a pool, with a reason; the new balance
-- shown before it is booked. UI.DKPAdjust.Open(name, pool, mode)
local ADJ = {}
UI.DKPAdjust = ADJ
local adj

local function BuildAdjust()
  local L = ns.L
  adj = W.Box(UIParent, 0.06, 0.9)
  adj:SetFrameStrata("DIALOG")
  adj:SetSize(340, 236)
  adj:SetPoint("CENTER", 0, 80)
  adj:EnableMouse(true)
  adj:SetMovable(true)
  adj:RegisterForDrag("LeftButton")
  adj:SetScript("OnDragStart", adj.StartMoving)
  adj:SetScript("OnDragStop", adj.StopMovingOrSizing)
  adj.Title = W.Text(adj, "GameFontNormalLarge", L.ADJ_TITLE)
  adj.Title:SetPoint("TOPLEFT", 14, -12)
  local close = ns.CreateFrame("Button", nil, adj, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  adj.Who = W.Text(adj, "GameFontHighlight")
  adj.Who:SetPoint("TOPLEFT", 14, -38)
  adj.Who:SetPoint("RIGHT", -14, 0)
  adj.Who:SetWordWrap(false)
  adj.Now = W.Text(adj, "GameFontNormalSmall")
  adj.Now:SetPoint("TOPLEFT", 14, -58)
  adj.Mode = W.Segmented(adj, { { value = "add", text = L.ADJ_ADD }, { value = "set", text = L.ADJ_SET } }, function(value)
    adj.mode = value
    ADJ.Refresh()
  end)
  adj.Mode:SetPoint("TOPLEFT", 14, -80)
  local amountLabel = W.Text(adj, "GameFontNormalSmall", L.ADJ_AMOUNT)
  amountLabel:SetPoint("TOPLEFT", 14, -114)
  adj.Amount = W.EditBox(adj, 70)
  adj.Amount:SetPoint("LEFT", amountLabel, "RIGHT", 12, 0)
  adj.Amount:SetScript("OnTextChanged", function() ADJ.Refresh() end)
  adj.After = W.Text(adj, "GameFontHighlight")
  adj.After:SetPoint("LEFT", adj.Amount, "RIGHT", 14, 0)
  local reasonLabel = W.Text(adj, "GameFontNormalSmall", L.DKP_REASON_HINT)
  reasonLabel:SetPoint("TOPLEFT", 14, -146)
  adj.Reason = W.EditBox(adj, 230)
  adj.Reason:SetPoint("LEFT", reasonLabel, "RIGHT", 12, 0)
  local function Book()
    local value = tonumber(adj.Amount:GetText())
    if not value then return end
    local reason = adj.Reason:GetText()
    reason = reason ~= "" and reason or ns.L.DKP_REASON_MANUAL
    local entry, why
    if adj.mode == "set" then
      entry, why = ns.GameDKP.SetBalance(adj.name, value, reason, adj.pool)
    else
      entry, why = ns.GameDKP.Adjust({ adj.name }, math.floor(value), reason, adj.pool)
    end
    if entry then adj:Hide() elseif why then ns.Print(ns.L["DKP_ERR_" .. why:upper()]) end
  end
  adj.Amount:SetScript("OnEnterPressed", Book)
  adj.Reason:SetScript("OnEnterPressed", Book)
  adj.Book = W.Button(adj, L.ADJ_BOOK, Book, 140)
  adj.Book:SetPoint("BOTTOMRIGHT", -14, 14)
  local cancel = W.Button(adj, L.DKP_CANCEL, function() adj:Hide() end, 100, { small = true })
  cancel:SetPoint("BOTTOMLEFT", 14, 16)
  adj:Hide()
end

function ADJ.Refresh()
  if not adj or not adj:IsShown() then return end
  local L = ns.L
  local G = ns.GameDKP
  local m = G.Member(adj.name)
  adj.Who:SetText((m and W.ClassName(m.name, m.classFile) or adj.name) .. "  |cffaaaaaa" .. L.DKP_POOL_SHORT:format(G.PoolName(adj.pool)) .. "|r")
  local now = G.Balance(adj.name, adj.pool)
  adj.Now:SetText(L.ADJ_NOW:format(now))
  adj.Mode:SetValue(adj.mode)
  local value = tonumber(adj.Amount:GetText())
  local after = value and (adj.mode == "set" and math.floor(value) or now + math.floor(value)) or nil
  adj.After:SetText(after and L.ADJ_AFTER:format(after, after - now) or "")
  adj.Book:SetEnabled(after ~= nil and after ~= now)
end

function ADJ.Open(name, pool, mode)
  if not ns.GameDKP.CanEdit() then ns.Print(ns.L.DKP_ERR_RIGHTS) return end
  if not adj then BuildAdjust() end
  adj.name, adj.pool, adj.mode = name, pool or ns.GameDKP.Pool(), mode or "add"
  adj.Amount:SetText(adj.mode == "set" and tostring(ns.GameDKP.Balance(name, adj.pool)) or "")
  adj.Reason:SetText("")
  adj:Show()
  adj.Amount:SetFocus()
  ADJ.Refresh()
end

local function Build(panel)
  local L = ns.L
  local GameDKP = ns.GameDKP
  local view = { query = "", sort = "dkp", desc = true, picked = {} }

  -- toolbar ---------------------------------------------------------------------------------------------
  local page = W.Page(panel)
  local search = page:Left(W.EditBox(page.Bar, 180), 6)
  search.Hint = W.Text(search, "GameFontDisableSmall", L.DKP_SEARCH)
  search.Hint:SetPoint("LEFT", 2, 0)
  search:SetScript("OnTextChanged", function(self)
    view.query = (self:GetText() or ""):lower()
    self.Hint:SetShown(view.query == "")
    view:Refresh()
  end)

  local function Check(label, anchor, onClick)
    local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, page.Bar, "UICheckButtonTemplate"))
    check:SetSize(24, 24)
    check:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
    check:SetScript("OnClick", onClick)
    check.Label = W.Text(page.Bar, "GameFontHighlightSmall", label)
    check.Label:SetPoint("LEFT", check, "RIGHT", 0, 0)
    return check
  end
  view.GroupCheck = Check(L.DKP_ONLY_GROUP, search, function(self) view.onlyGroup = self:GetChecked() or nil; view:Refresh() end)
  view.AllCheck = Check(L.DKP_ALL_MEMBERS, view.GroupCheck.Label, function(self) view.all = self:GetChecked() or nil; view:Refresh() end)

  -- the pool: every raid group has DKP of its own (Game/DKP.lua). "*" the overview of all pools side by
  -- side, "" the general pool, else a raid group's id. Kept in settings.dkpPool.
  function view:Pool()
    local pool = ns.Settings().dkpPool
    if pool == nil then return "*" end
    if pool ~= "*" and pool ~= "" and not ns.GameRaidGroups.Get(pool) and not GameDKP.AllPools()[pool] then return "*" end
    return pool
  end
  function view:SetPool(pool)
    ns.Settings().dkpPool = pool
    self.picked = {}
    self:Refresh()
  end
  -- The raid group of the pool picked, nil for the overview, the general pool or one deleted since
  function view:FilterGroup()
    local pool = self:Pool()
    return pool ~= "*" and pool ~= "" and ns.GameRaidGroups.Get(pool) or nil
  end
  view.GroupFilter = W.MenuButton(page.Bar, L.DKP_POOL_ALL, function()
    local chosen = view:Pool()
    local items = { { text = L.DKP_POOL, isTitle = true },
      { text = L.DKP_POOL_ALL, checked = chosen == "*", onClick = function() view:SetPool("*") end } }
    -- the general pool only while something is booked in it (the DKP from before pools; raids book
    -- into their group's pool)
    if GameDKP.AllPools()[""] or chosen == "" then
      items[#items + 1] = { text = L.DKP_POOL_GENERAL, checked = chosen == "", onClick = function() view:SetPool("") end }
    end
    for _, group in ipairs(ns.GameRaidGroups.Groups()) do
      local mine = ns.RaidGroups.Has(group, ns.PlayerName())
      local raid = ns.GameRaidGroups.RaidName(group)
      items[#items + 1] = { text = group.name .. (raid and raid ~= group.name and (" · " .. raid) or "")
        .. (mine and ("  |cff40e040" .. L.RG_MINE .. "|r") or ""), checked = chosen == group.id,
        onClick = function() view:SetPool(group.id) end }
    end
    return items
  end, 150, 240)
  view.GroupFilter:SetPoint("LEFT", view.AllCheck.Label, "RIGHT", 12, 0)
  W.Tooltip(view.GroupFilter, L.DKP_POOL, L.DKP_POOL_TIP)

  view.SettingsButton = page:Right(W.Button(page.Bar, L.DKP_SETTINGS, OpenSettings, 90, { small = true }))
  view.DecayButton = page:Right(W.Button(page.Bar, L.DKP_DECAY, function()
    local percent = GameDKP.Config().decay
    local pool = view:Pool()
    if percent <= 0 then return end
    if pool == "*" then ns.Print(L.DKP_POOL_PICK) return end
    UI.Confirm(L.DKP_DECAY_CONFIRM_POOL:format(percent, GameDKP.PoolName(pool)), { run = function() GameDKP.Decay(percent, pool) end },
      L.DKP_DECAY, true)
  end, 70, { small = true }))
  -- a raid for whoever is in the group, or for one of the planned raid groups
  -- start: the raid group first (UI.DKPStartRaid); end: twice, with the raid end bonus when it is missing
  view.RaidButton = page:Right(W.Button(page.Bar, L.DKP_RAID_START, function(self)
    if not GameDKP.Raid() then
      UI.DKPStartRaid.Open(view:FilterGroup() and view:FilterGroup().id or nil)
      return
    end
    if self.armedUntil and GetTime() < self.armedUntil then
      self.armedUntil = nil
      GameDKP.FinishRaid()
    else
      self.armedUntil = GetTime() + 3
      self:SetText("|cffff5a4a" .. L.HUD_END_SURE .. "|r")
      C_Timer.After(3, function() if self.armedUntil and GetTime() >= self.armedUntil then self.armedUntil = nil; view:Refresh() end end)
    end
  end, 110, { small = true, maxWidth = 220, fit = { L.DKP_RAID_START, L.DKP_RAID_END } }))
  view.GroupsButton = page:Right(W.Button(page.Bar, L.RG_TITLE, function() UI.RaidGroups.Toggle() end, 90, { small = true }))
  W.Tooltip(view.GroupsButton, L.RG_TITLE, L.RG_TIP)
  view.LootButton = page:Right(W.Button(page.Bar, L.DKP_LOOTMASTER, function() UI.DKPLootMaster.Toggle() end, 90, { small = true }))
  -- the bonuses only while a raid runs: last in the row, so they leave no gap when hidden
  view.FinishButton = page:Right(W.Button(page.Bar, L.DKP_FINISH, function() GameDKP.Bonus("finish") end, 90, { small = true }))
  view.OnTimeButton = page:Right(W.Button(page.Bar, L.DKP_ONTIME, function() GameDKP.Bonus("ontime") end, 90, { small = true }))
  W.Tooltip(view.OnTimeButton, L.DKP_ONTIME, function() return L.DKP_BONUS_TIP:format(GameDKP.Config().ontime) end)
  W.Tooltip(view.FinishButton, L.DKP_FINISH, function() return L.DKP_BONUS_TIP:format(GameDKP.Config().finish) end)
  W.Tooltip(view.DecayButton, L.DKP_DECAY, function() return L.DKP_DECAY_TIP:format(GameDKP.Config().decay) end)
  W.Tooltip(view.RaidButton, L.DKP_RAID_START, L.DKP_RAID_TIP)
  W.Tooltip(view.LootButton, L.DKP_LOOTMASTER, L.DKP_LOOTMASTER_TIP)

  -- standings (left) ------------------------------------------------------------------------------------
  local left = W.Box(page.Body)
  left:SetPoint("TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", 0, 0)
  local right = W.Box(page.Body)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", W.GAP, 0)
  right:SetPoint("BOTTOMRIGHT", 0, 0)

  local header = ns.CreateFrame("Frame", nil, left)
  header:SetPoint("TOPLEFT", 8, -6)
  header:SetPoint("RIGHT", left, "RIGHT", -8, 0)
  header:SetHeight(20)
  view.Headers = {}
  local x = 0
  for _, col in ipairs(COLS) do
    local button = ns.CreateFrame("Button", nil, header)
    button:SetPoint("LEFT", x, 0)
    button:SetSize(col.width, 20)
    button.Text = W.Text(button, "GameFontNormalSmall")
    button.Text:SetAllPoints()
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    button:SetScript("OnClick", function()
      if view.sort == col.key then view.desc = not view.desc else view.sort, view.desc = col.key, col.desc or false end
      view:Refresh()
    end)
    view.Headers[col.key] = button
    col.x = x
    x = x + col.width + 6
  end

  view.Standings = W.ScrollList(left, ROW, function(row)
    row:EnableMouse(true)
    row.Cells = {}
    for _, col in ipairs(COLS) do
      local cell = W.Text(row, "GameFontHighlightSmall")
      cell:SetPoint("LEFT", col.x + 4, 0)
      cell:SetWidth(col.width)
      cell:SetWordWrap(false)
      row.Cells[col.key] = cell
    end
    row.Pick = row:CreateTexture(nil, "BACKGROUND")
    row.Pick:SetAllPoints()
    row.Pick:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.25)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row:SetScript("OnMouseUp", function(self, button)
      if not self.item then return end
      if button == "RightButton" then return view:PlayerMenu(self, self.item.name, { view:Pool() }) end
      local key = self.item.key
      if IsShiftKeyDown() or IsControlKeyDown() then
        view.picked[key] = not view.picked[key] and self.item.name or nil
      else
        local only = view.picked[key] and next(view.picked, nil) == key and next(view.picked, key) == nil
        view.picked = {}
        if not only then view.picked[key] = self.item.name end
      end
      view:Refresh()
    end)
  end, function(row, item)
    row.item = item
    local c = row.Cells
    c.name:SetText(item.classFile and W.ClassName(item.name, item.classFile) or ("|cff999999" .. item.name .. "|r"))
    c.dkp:SetText(item.dkp)
    c.dkp:SetTextColor(item.dkp < 0 and 1 or 1, item.dkp < 0 and 0.35 or 0.82, item.dkp < 0 and 0.3 or 0)
    c.earned:SetText(item.earned)
    c.spent:SetText(item.spent)
    c.last:SetText(DateText(item.last))
    row.Pick:SetShown(view.picked[item.key] ~= nil)
  end)
  view.Standings:SetPoint("TOPLEFT", 6, -30)
  view.Standings:SetPoint("BOTTOMRIGHT", -26, 64)
  view.Header = header

  -- the overview of all pools: one row per member, one column per pool (who has how much where), by name.
  -- A click on a pool's heading opens that pool.
  local MAX_POOLS, POOL_W, NAME_W = 7, 66, 150
  local matrixHeader = ns.CreateFrame("Frame", nil, left)
  matrixHeader:SetPoint("TOPLEFT", 8, -6)
  matrixHeader:SetPoint("RIGHT", left, "RIGHT", -8, 0)
  matrixHeader:SetHeight(20)
  local nameHead = W.Text(matrixHeader, "GameFontNormalSmall", L.DKP_COL_NAME)
  nameHead:SetPoint("LEFT", 4, 0)
  view.PoolHeads = {}
  for i = 1, MAX_POOLS do
    local button = ns.CreateFrame("Button", nil, matrixHeader)
    button:SetPoint("LEFT", NAME_W + (i - 1) * POOL_W, 0)
    button:SetSize(POOL_W - 4, 20)
    button.Text = W.Text(button, "GameFontNormalSmall")
    button.Text:SetAllPoints()
    button.Text:SetJustifyH("RIGHT")
    button.Text:SetWordWrap(false)
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    button:SetScript("OnClick", function(self) if self.pool then view:SetPool(self.pool) end end)
    button:SetScript("OnEnter", function(self)
      if not self.pool then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(GameDKP.PoolName(self.pool))
      GameTooltip:AddLine(L.DKP_POOL_OPEN, 0.8, 0.8, 0.8)
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    view.PoolHeads[i] = button
  end
  view.MatrixHeader = matrixHeader
  view.Matrix = W.ScrollList(left, ROW, function(row)
    row:EnableMouse(true)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 4, 0)
    row.Name:SetWidth(NAME_W - 8)
    row.Name:SetWordWrap(false)
    row.Cells = {}
    for i = 1, MAX_POOLS do
      local cell = W.Text(row, "GameFontHighlightSmall")
      cell:SetPoint("LEFT", NAME_W - 4 + (i - 1) * POOL_W, 0)
      cell:SetWidth(POOL_W - 4)
      cell:SetJustifyH("RIGHT")
      row.Cells[i] = cell
    end
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    -- right click: the player's menu, with an adjustment in each pool shown
    row:SetScript("OnMouseUp", function(self, button)
      if button == "RightButton" and self.item then view:PlayerMenu(self, self.item.name, view.pools or {}) end
    end)
  end, function(row, item)
    row.item = item
    row.Name:SetText(item.classFile and W.ClassName(item.name, item.classFile) or ("|cff999999" .. item.name .. "|r"))
    for i = 1, MAX_POOLS do
      local value = item.values[i]
      local cell = row.Cells[i]
      if value == nil then
        cell:SetText(view.pools[i] and "|cff555555–|r" or "")
      else
        cell:SetText((value < 0 and "|cffff5a4a" or "|cffffd100") .. value .. "|r")
      end
    end
  end)
  view.Matrix:SetPoint("TOPLEFT", 6, -30)
  view.Matrix:SetPoint("BOTTOMRIGHT", -26, 6)
  view.MAX_POOLS = MAX_POOLS

  -- officer actions under the standings
  local actions = ns.CreateFrame("Frame", nil, left)
  actions:SetPoint("BOTTOMLEFT", 8, 8)
  actions:SetPoint("BOTTOMRIGHT", -8, 8)
  actions:SetHeight(52)
  view.Actions = actions
  view.PickedText = W.Text(actions, "GameFontNormalSmall")
  view.PickedText:SetPoint("TOPLEFT", 0, -2)
  local pickGroup = W.Button(actions, L.DKP_PICK_GROUP, function()
    view.picked = {}
    -- the chosen raid group's members, else whoever is in the group now
    local planned = view:FilterGroup()
    if planned then
      for _, entry in ipairs(planned.members) do view.picked[ns.Names.Key(entry.n)] = entry.n end
    else
      for _, name in ipairs(GameDKP.GroupMembers()) do view.picked[ns.Names.Key(name)] = name end
    end
    view:Refresh()
  end, 90, { small = true })
  pickGroup:SetPoint("TOPRIGHT", 0, 2)
  local pickNone = W.Button(actions, L.DKP_PICK_NONE, function() view.picked = {}; view:Refresh() end, 70, { small = true })
  pickNone:SetPoint("RIGHT", pickGroup, "LEFT", -4, 0)
  view.Amount = W.EditBox(actions, 60)
  view.Amount:SetPoint("BOTTOMLEFT", 6, 2)
  view.Amount:SetText("10")
  view.Reason = W.EditBox(actions, 200)
  view.Reason:SetPoint("LEFT", view.Amount, "RIGHT", 10, 0)
  view.Reason.Hint = W.Text(view.Reason, "GameFontDisableSmall", L.DKP_REASON_HINT)
  view.Reason.Hint:SetPoint("LEFT", 2, 0)
  view.Reason:SetScript("OnTextChanged", function(self) self.Hint:SetShown((self:GetText() or "") == "") end)
  view.Give = W.Button(actions, L.DKP_GIVE, function()
    local amount = math.floor(tonumber(view.Amount:GetText()) or 0)
    local names = {}
    for _, name in pairs(view.picked) do names[#names + 1] = name end
    table.sort(names)
    local reason = view.Reason:GetText()
    local pool = view:Pool()
    if amount == 0 or #names == 0 then return end
    if pool == "*" then ns.Print(L.DKP_POOL_PICK) return end
    GameDKP.Adjust(names, amount, reason ~= "" and reason or L.DKP_REASON_MANUAL, pool)
    view.Reason:SetText("")
    view.Reason:ClearFocus()
  end, 90, { small = true })
  view.Give:SetPoint("LEFT", view.Reason, "RIGHT", 8, 0)
  W.Tooltip(view.Give, L.DKP_GIVE, L.DKP_GIVE_TIP)

  -- ledger (right) --------------------------------------------------------------------------------------
  view.LedgerTitle = W.Text(right, "GameFontNormal", L.DKP_LEDGER)
  view.LedgerTitle:SetPoint("TOPLEFT", 10, -8)
  view.Ledger = W.ScrollList(right, ROW, function(row)
    row:EnableMouse(true)
    row.When = W.Text(row, "GameFontDisableSmall")
    row.When:SetPoint("LEFT", 4, 0)
    row.When:SetWidth(78)
    row.Amount = W.Text(row, "GameFontHighlightSmall")
    row.Amount:SetPoint("LEFT", 84, 0)
    row.Amount:SetWidth(50)
    row.Amount:SetJustifyH("RIGHT")
    row.Text = W.Text(row, "GameFontHighlightSmall")
    row.Text:SetPoint("LEFT", 142, 0)
    row.Text:SetPoint("RIGHT", -4, 0)
    row.Text:SetWordWrap(false)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row:SetScript("OnEnter", function(self)
      local e = self.entry
      if not e then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      if e.i then
        GameTooltip:SetHyperlink(e.i)
        GameTooltip:AddLine(" ")
      else
        GameTooltip:SetText(L["DKP_KIND_" .. e.k:upper()])
      end
      if e.r then GameTooltip:AddLine(e.r, 1, 1, 1, true) end
      if e.n then GameTooltip:AddLine(table.concat(e.n, ", "), 0.8, 0.8, 0.8, true) end
      GameTooltip:AddLine(L.DKP_BY:format(e.by, DateText(e.ts)), 0.6, 0.6, 0.6)
      if self.undone then GameTooltip:AddLine(L.DKP_UNDONE, 1, 0.35, 0.3) end
      if GameDKP.CanEdit() and e.k ~= "undo" and e.k ~= "raid" then GameTooltip:AddLine(L.DKP_UNDO_HINT, 0.6, 0.6, 0.6) end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
      local e = self.entry
      if button ~= "RightButton" or not e or e.k == "undo" or e.k == "raid" or not GameDKP.CanEdit() then return end
      W.OpenMenu(self, {
        { text = L["DKP_KIND_" .. e.k:upper()], isTitle = true },
        { text = self.undone and L.DKP_REDO or L.DKP_UNDO, onClick = function()
          -- an entry undone is brought back by taking back the undo
          if self.undone then
            local _, undone = GameDKP.Standings()
            for id, other in pairs(GameDKP.Data().entries) do
              if other.k == "undo" and other.u == e.id and not undone[id] then GameDKP.Undo(id) return end
            end
          else
            GameDKP.Undo(e.id)
          end
        end },
      }, 180)
    end)
  end, function(row, e)
    row.entry = e
    local _, undone = GameDKP.Standings()
    row.undone = undone[e.id] == true
    row.When:SetText(DateText(e.ts))
    local text
    if e.k == "decay" then
      row.Amount:SetText("|cffff9933-" .. e.p .. "%|r")
      text = L.DKP_KIND_DECAY
    elseif e.k == "undo" then
      row.Amount:SetText("")
      local target = GameDKP.Data().entries[e.u]
      text = L.DKP_KIND_UNDO .. (target and (": " .. (target.r or L["DKP_KIND_" .. target.k:upper()])) or "")
    elseif e.k == "reset" then
      row.Amount:SetText("|cffff5a4a0|r")
      text = "|cffff5a4a" .. L.DKP_KIND_RESET .. "|r: " .. (e.g == "*" and L.RESET_ALL or GameDKP.PoolName(ns.DKP.Pool(e)))
    elseif e.k == "raid" then
      -- a raid that ran: name, start and end, its length, boss kills, how many were in it
      row.Amount:SetText("")
      local minutes = math.floor((e.ts - (e.st or e.ts)) / 60)
      text = "|cffffd100" .. L.DKP_KIND_RAID .. ": " .. (e.r or "?") .. "|r  " .. L.DKP_RAID_LINE:format(date("%H:%M", e.st or e.ts),
        date("%H:%M", e.ts), math.floor(minutes / 60), minutes % 60, e.a or 0, #(e.n or {}))
    elseif e.k == "loot" then
      row.Amount:SetText(Signed(-e.a))
      text = e.n[1] .. ": " .. (e.i or "?")
      -- how it went, where it says more than "auction" / "roll": disenchanted (with its comment), kept
      if e.r and e.r ~= L.DKP_REASON_AUCTION and e.r ~= L.DKP_REASON_ROLL then
        text = text .. "  |cffaaaaaa(" .. e.r .. ")|r"
      end
    else
      row.Amount:SetText(Signed(e.a))
      local who = #e.n == 1 and e.n[1] or L.DKP_N_MEMBERS:format(#e.n)
      text = who .. (e.r and ("  |cffaaaaaa" .. e.r .. "|r") or "")
    end
    -- in the overview every entry says its pool
    if view:Pool() == "*" and e.k ~= "undo" and e.k ~= "reset" then
      text = "|cff8fb0ff[" .. GameDKP.PoolName(ns.DKP.Pool(e)) .. "]|r " .. text
    end
    if row.undone then text = "|cff777777" .. text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. " (" .. L.DKP_UNDONE .. ")|r" end
    row.Text:SetText(text)
  end)
  view.Ledger:SetPoint("TOPLEFT", 6, -28)
  view.Ledger:SetPoint("BOTTOMRIGHT", -26, 6)

  -- behaviour -------------------------------------------------------------------------------------------
  function view:Layout()
    local width = page.Body:GetWidth() or 0
    if width < 100 then return end
    left:SetWidth(math.max(480, math.floor(width * 0.55)))
  end

  local GETTERS = {
    name = function(item) return item.name:lower() end,
    dkp = function(item) return item.dkp end,
    earned = function(item) return item.earned end,
    spent = function(item) return item.spent end,
    last = function(item) return item.last end,
  }

  -- A player's right click menu: adjust or set in each of the pools given, the ledger of only them, the
  -- character page, a whisper
  function view:PlayerMenu(anchor, name, pools)
    local can = GameDKP.CanEdit()
    local m = GameDKP.Member(name)
    local items = { { text = m and W.ClassName(m.name, m.classFile) or name, isTitle = true } }
    for _, pool in ipairs(pools) do
      if pool ~= "*" then
        local suffix = #pools > 1 and ("  |cffaaaaaa" .. GameDKP.PoolName(pool) .. "|r") or ""
        items[#items + 1] = { text = L.MENU_ADJUST .. suffix, disabled = not can, onClick = function() UI.DKPAdjust.Open(name, pool, "add") end }
        items[#items + 1] = { text = L.MENU_SET .. suffix, disabled = not can, onClick = function() UI.DKPAdjust.Open(name, pool, "set") end }
      end
    end
    if #pools == 1 and pools[1] ~= "*" then
      items[#items + 1] = { text = L.MENU_LEDGER, onClick = function()
        view.picked = { [ns.Names.Key(name)] = name }
        view:Refresh()
      end }
    end
    if ns.Roster.Find(name) then
      items[#items + 1] = { text = L.MENU_CHARACTER, onClick = function() UI.MemberClick(ns.Roster.Find(name)) end }
      items[#items + 1] = { text = L.MENU_WHISPER, onClick = function() UI.DKPWhisper(name) end }
    end
    W.OpenMenu(anchor, items, 220)
  end

  -- The overview: the pools as columns (general, the raid groups, pools of groups deleted since), the
  -- members of any pool or planned group as rows; a planned member without DKP there has 0, "–" is "not
  -- in that pool"
  function view:RefreshOverview()
    local books = GameDKP.AllPools()
    local pools = {}
    if books[""] then pools[#pools + 1] = "" end
    for _, group in ipairs(ns.GameRaidGroups.Groups()) do pools[#pools + 1] = group.id end
    for id in pairs(books) do
      if id ~= "" and not ns.GameRaidGroups.Get(id) then pools[#pools + 1] = id end
    end
    self.pools = {}
    for i = 1, math.min(#pools, self.MAX_POOLS) do self.pools[i] = pools[i] end
    for i, head in ipairs(self.PoolHeads) do
      local p = self.pools[i]
      head.pool = p
      head:SetShown(p ~= nil)
      if p then head.Text:SetText(GameDKP.PoolName(p)) end
    end
    local rows, byKey = {}, {}
    local function Row(name)
      local key = ns.Names.Key(name)
      local row = byKey[key]
      if not row then
        local m = GameDKP.Member(name)
        row = { key = key, name = m and m.name or name, classFile = m and m.classFile, values = {} }
        byKey[key] = row
        rows[#rows + 1] = row
      end
      return row
    end
    for i, p in ipairs(self.pools) do
      for _, rec in pairs(books[p] or {}) do Row(rec.name).values[i] = rec.dkp end
      local group = p ~= "" and ns.GameRaidGroups.Get(p)
      if group then
        for _, entry in ipairs(group.members) do
          local row = Row(entry.n)
          if row.values[i] == nil then row.values[i] = 0 end
        end
      end
    end
    local inGroup
    if self.onlyGroup then
      inGroup = {}
      for _, name in ipairs(GameDKP.GroupMembers()) do inGroup[ns.Names.Key(name)] = true end
    end
    local shown = {}
    for _, row in ipairs(rows) do
      if (self.query == "" or row.name:lower():find(self.query, 1, true)) and (not inGroup or inGroup[row.key]) then
        shown[#shown + 1] = row
      end
    end
    table.sort(shown, function(a, b) return ns.Names.Lower(a.name) < ns.Names.Lower(b.name) end)
    self.Matrix:SetItems(shown)
  end

  function view:Refresh()
    self:Layout()
    local can = GameDKP.CanEdit()
    local raid = GameDKP.Raid()
    local config = GameDKP.Config()
    if not (self.RaidButton.armedUntil and GetTime() < self.RaidButton.armedUntil) then
      self.RaidButton:SetText(raid and L.DKP_RAID_END or L.DKP_RAID_START)
    end
    for _, button in ipairs({ self.SettingsButton, self.DecayButton, self.RaidButton, self.LootButton }) do button:SetShown(can) end
    self.OnTimeButton:SetShown(can and raid ~= nil)
    self.FinishButton:SetShown(can and raid ~= nil)
    self.OnTimeButton:SetText(L.DKP_ONTIME .. " +" .. config.ontime)
    self.FinishButton:SetText(L.DKP_FINISH .. " +" .. config.finish)
    local pool = self:Pool()
    local overview = pool == "*"
    self.GroupFilter:SetText(overview and L.DKP_POOL_ALL or L.DKP_POOL_SHORT:format(GameDKP.PoolName(pool)))
    self.Actions:SetShown(can and not overview)
    self.DecayButton:SetEnabled(not overview)
    self.Standings:SetPoint("BOTTOMRIGHT", -26, can and 64 or 6)
    self.Header:SetShown(not overview)
    self.Standings:SetShown(not overview)
    self.MatrixHeader:SetShown(overview)
    self.Matrix:SetShown(overview)
    if overview then self:RefreshOverview() end

    -- the standings of the pool with the members of the guild (class colors), and those no longer in it
    local book = overview and {} or GameDKP.Standings(pool)
    local items, seen = {}, {}
    local group
    if self.onlyGroup then
      group = {}
      for _, name in ipairs(GameDKP.GroupMembers()) do group[ns.Names.Key(name)] = true end
    end
    -- the raid group chosen in the toolbar: only its members, all of them
    local planned = self:FilterGroup()
    local plannedKeys
    if planned then
      plannedKeys = {}
      for _, entry in ipairs(planned.members) do plannedKeys[ns.Names.Key(entry.n)] = entry.n end
    end
    local function Add(key, rec, m)
      if seen[key] then return end
      seen[key] = true
      local name = m and m.name or rec.name
      if self.query ~= "" and not name:lower():find(self.query, 1, true) then return end
      if group and not group[key] then return end
      if plannedKeys and not plannedKeys[key] then return end
      items[#items + 1] ={ key = key, name = name, classFile = m and m.classFile, dkp = rec.dkp, earned = rec.earned,
        spent = rec.spent, last = rec.last }
    end
    for key, rec in pairs(book) do Add(key, rec, GameDKP.Member(rec.name)) end
    for key, name in pairs(plannedKeys or {}) do
      local m = GameDKP.Member(name)
      Add(key, { name = m and m.name or name, dkp = 0, earned = 0, spent = 0, last = 0 }, m)
    end
    if self.all or group then
      for _, m in ipairs(ns.Roster.Members()) do
        Add(m.key, { name = m.name, dkp = 0, earned = 0, spent = 0, last = 0 }, m)
      end
      for _, person in pairs(GameDKP.demo and GameDKP.demo.people or {}) do
        Add(person.key, { name = person.name, dkp = 0, earned = 0, spent = 0, last = 0 }, person)
      end
    end
    local get = GETTERS[self.sort] or GETTERS.dkp
    local desc = self.desc
    table.sort(items, function(a, b)
      local p, q = get(a), get(b)
      if p ~= q then if desc then return p > q else return p < q end end
      return a.name < b.name
    end)
    self.Standings:SetItems(items)
    for _, col in ipairs(COLS) do
      local text = L["DKP_COL_" .. col.key:upper()]
      if col.key == self.sort then text = text .. (self.desc and " v" or " ^") end
      self.Headers[col.key].Text:SetText(text)
    end

    local count, only = 0, nil
    for key in pairs(self.picked) do count, only = count + 1, key end
    self.PickedText:SetText(L.DKP_PICKED:format(count))

    -- the ledger, newest first: the pool's entries (all in the overview); with one member picked only theirs
    local data = GameDKP.Data()
    local list = data and ns.DKP.Sorted(data) or {}
    local entries = {}
    for i = #list, 1, -1 do
      local e = list[i]
      local target = e.k == "undo" and data.entries[e.u] or e
      -- (a reset of every pool belongs to each one's ledger)
      local keep = overview or (target ~= nil and (ns.DKP.Pool(target) == pool or target.g == "*"))
      if keep and count == 1 then
        -- (what touches everyone of the pool stays in one member's ledger too)
        keep = e.k == "decay" or e.k == "undo" or e.k == "reset"
        for _, name in ipairs(e.n or {}) do keep = keep or ns.Names.Key(name) == only end
      end
      if keep then entries[#entries + 1] = e end
    end
    self.Ledger:SetItems(entries)
    local title = count == 1 and L.DKP_LEDGER_OF:format(self.picked[only]) or L.DKP_LEDGER
    if not overview then title = title .. "  |cffaaaaaa(" .. GameDKP.PoolName(pool) .. ")|r" end
    -- demo mode and the planned groups of the player, where there are any
    local mine = {}
    for _, planned in ipairs(ns.GameRaidGroups.Mine()) do mine[#mine + 1] = planned.name end
    if #mine > 0 then title = title .. "   |cff999999" .. L.RG_YOU_IN:format(table.concat(mine, ", ")) .. "|r" end
    if GameDKP.demo then title = "|cffff9933" .. L.DKP_DEMO_BANNER .. "|r  " .. title end
    self.LedgerTitle:SetText(title)
    self.GroupsButton:SetShown(true)
  end

  function view:OnShow() GameDKP.SendSummary() end
  function view:OnResize() self:Refresh() end

  ns.On("DKP", function() if panel:IsVisible() then view:Refresh() end end)
  return view
end

-- (before the communities, 11: a side tab without a button in the bottom row, which the buttons after it
-- would be anchored to)
UI.RegisterTab("dkp", 10.5, "TAB_DKP", Build)
