-- Management tab: what only officers (and higher) do for the whole guild. Only officers see the tab at
-- all (UI.RegisterTab's visible); everything here also checks the rights again when used.
--   DKP data: the ledger in numbers, sync now, decay, reset of a pool, the full wipe (two more officers
--   (also the custom columns, the raids of the event planner and the officers' message board)
--             agree, Game/DKP.lua) and the last full wipe
-- (The DKP rules are in their own window, UI/DKPRules.lua, opened from here and from the DKP tab.)
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local BOX_W = 390

local function DateText(ts)
  if type(ts) ~= "number" or ts <= 0 then return "?" end
  return date("%d.%m.%Y %H:%M", ts)
end

local function Colored(name)
  local m = ns.GameDKP.Member(name)
  return m and W.ClassName(m.name, m.classFile) or (name or "?")
end

local function Say(why)
  if not why then return end
  local key = "DKP_ERR_" .. tostring(why):upper()
  local text = ns.L[key]
  ns.Print(text ~= key and text or why)
end

-- Every pool there is: those with DKP (also of groups deleted since), then the planned groups
local function PoolItems(onPick, withAll)
  local L = ns.L
  local G = ns.GameDKP
  local items, listed = {}, {}
  local function Item(pool)
    if listed[pool] then return end
    listed[pool] = true
    local count = 0
    for _ in pairs(G.Standings(pool)) do count = count + 1 end
    items[#items + 1] = { text = G.PoolName(pool) .. "  |cff999999(" .. count .. ")|r", onClick = function() onPick(pool) end }
  end
  if G.AllPools()[""] then Item("") end
  for _, group in ipairs(ns.GameRaidGroups.Pools()) do Item(group.id) end
  for pool in pairs(G.AllPools()) do Item(pool) end
  if withAll then items[#items + 1] = { text = "|cffff5a4a" .. L.RESET_ALL .. "|r", onClick = function() onPick("*") end } end
  return items
end

-- A titled box: title top left, a hairline under it
local function Section(parent, title)
  local box = W.Box(parent)
  box.Title = W.Text(box, "GameFontNormal", title)
  box.Title:SetPoint("TOPLEFT", 12, -10)
  local rule = box:CreateTexture(nil, "ARTWORK")
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", 10, -28)
  rule:SetPoint("TOPRIGHT", -10, -28)
  rule:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.25)
  return box
end

local function Build(panel)
  local L = ns.L
  local G = ns.GameDKP
  local view = {}

  local page = W.Page(panel)
  view.Hint = page:Fill(W.Text(page.Bar, "GameFontDisableSmall", L.MANAGE_HINT))
  local body = page.Body

  -- DKP data ----------------------------------------------------------------------------------------
  local data = Section(body, L.MANAGE_DATA)
  data:SetPoint("TOPLEFT", 0, 0)
  data:SetPoint("BOTTOMLEFT", 0, 0)
  data:SetWidth(BOX_W)
  view.Stats = W.Text(data, "GameFontHighlightSmall")
  view.Stats:SetPoint("TOPLEFT", 14, -40)
  view.Stats:SetPoint("RIGHT", -12, 0)
  view.Stats:SetJustifyH("LEFT")
  view.Stats:SetWordWrap(true)
  view.Stats:SetSpacing(3)
  view.Sync = W.Button(data, L.MANAGE_SYNC, function()
    G.SendSummary(true)
    ns.Print(L.MANAGE_SYNC_DONE)
  end, 150, { small = true })
  view.Sync:SetPoint("TOPLEFT", 12, -100)
  W.Tooltip(view.Sync, L.MANAGE_SYNC, L.MANAGE_SYNC_TIP)
  -- the DKP rules (lowest bid, decay, DKP per boss, ...) in their own window (UI/DKPRules.lua)
  view.Rules = W.Button(data, L.DKP_RULES_BUTTON, function() UI.DKPRules.Show() end, 150, { small = true })
  view.Rules:SetPoint("LEFT", view.Sync, "RIGHT", 8, 0)
  W.Tooltip(view.Rules, L.DKP_RULES_TITLE, L.DKP_RULES_TIP)

  -- decay: a pool, then the question
  view.Decay = W.Button(data, L.DKP_DECAY, function(self)
    local percent = G.Config().decay
    if percent <= 0 then return end
    W.OpenMenu(self, PoolItems(function(pool)
      UI.Confirm(L.DKP_DECAY_CONFIRM_POOL:format(percent, G.PoolName(pool)), { run = function()
        local ok, why = G.Decay(percent, pool)
        if not ok then Say(why) end
      end }, L.DKP_DECAY, true)
    end), 220)
  end, 150, { small = true })
  view.Decay:SetPoint("TOPLEFT", view.Sync, "BOTTOMLEFT", 0, -6)
  W.Tooltip(view.Decay, L.DKP_DECAY, function() return L.DKP_DECAY_TIP:format(G.Config().decay) end)

  -- reset: a pool or all, then the red question (an entry in the ledger, undone there)
  view.Reset = W.Button(data, "|cffff5a4a" .. L.RESET_BUTTON .. "|r", function(self)
    if not G.CanEdit() then Say("rights") return end
    local items = PoolItems(function(pool)
      local count = 0
      if pool == "*" then
        for _, book in pairs(G.AllPools()) do for _ in pairs(book) do count = count + 1 end end
      else
        for _ in pairs(G.Standings(pool)) do count = count + 1 end
      end
      local what = pool == "*" and L.RESET_ALL or G.PoolName(pool)
      UI.Confirm(L.RESET_CONFIRM:format(what, count), { run = function()
        ns.Settings().dkpPool = pool -- the DKP tab shows what was reset
        local entry, why = G.Reset(pool)
        if entry then ns.Print(L.RESET_DONE:format(what)) else Say(why) end
      end }, L.RESET_BUTTON, true)
    end, true)
    table.insert(items, 1, { text = L.RESET_WHICH, isTitle = true })
    W.OpenMenu(self, items, 220)
  end, 150, { small = true })
  view.Reset:SetPoint("LEFT", view.Decay, "RIGHT", 8, 0)
  W.Tooltip(view.Reset, L.RESET_BUTTON, L.RESET_TIP)

  -- the decay log: every decay of the ledger (by hand or automatic), newest first
  view.DecayLog = W.Button(data, L.DKP_DECAY_LOG, function(self)
    local items = { { text = L.DKP_DECAY_LOG, isTitle = true } }
    for _, row in ipairs(ns.GameDKPDecay.Log(15)) do
      local e = row.entry
      local m = G.Member and G.Member(e.by)
      local who = m and W.ClassName(m.name, m.classFile) or e.by
      local where = e.g == "*" and L.RESET_ALL or G.PoolName(e.g or "")
      local text = ("%s  -%d%%  %s  ·  %s%s"):format(date("%d.%m.%Y %H:%M", e.ts), e.p or 0, where, who,
        e.ak and ("  |cff8fbfff" .. L.DKP_DECAY_AUTO_MARK .. "|r") or "")
      if row.undone then text = "|cff808080" .. text .. "  (" .. L.DKP_DECAY_UNDONE .. ")|r" end
      items[#items + 1] = { text = text, disabled = true }
    end
    if #items == 1 then items[2] = { text = L.DKP_DECAY_LOG_NONE, disabled = true } end
    W.OpenMenu(self, items, 380)
  end, 150, { small = true })
  view.DecayLog:SetPoint("TOPLEFT", view.Decay, "BOTTOMLEFT", 0, -6)
  -- the schedule: off, or the day and hour with the next and the last time
  view.DecayInfo = W.Text(data, "GameFontDisableSmall")
  view.DecayInfo:SetPoint("TOPLEFT", view.DecayLog, "BOTTOMLEFT", 2, -5)
  view.DecayInfo:SetPoint("RIGHT", data, "RIGHT", -12, 0)
  view.DecayInfo:SetJustifyH("LEFT")
  view.DecayInfo:SetWordWrap(true)
  function view:RefreshDecay()
    local config = G.Config()
    local D = ns.GameDKPDecay
    local last = D.Log(1)[1]
    local lastText = last and L.DKP_DECAY_LAST:format(date("%d.%m. %H:%M", last.entry.ts),
      last.entry.ak and L.DKP_DECAY_AUTO_MARK or L.DKP_DECAY_HAND) or L.DKP_DECAY_LAST_NONE
    if (config.decayDay or 0) < 1 or (config.decay or 0) <= 0 then
      self.DecayInfo:SetText(L.DKP_DECAY_AUTO_OFF .. "  ·  " .. lastText)
    else
      local nextDue = D.NextDue(config, time())
      self.DecayInfo:SetText(L.DKP_DECAY_AUTO_ON:format(config.decay, L["DKP_DAY_" .. config.decayDay],
        config.decayHour, date("%d.%m. %H:%M", nextDue)) .. "  ·  " .. lastText)
    end
  end

  -- the loot system: DKP auctions and rolls, or soft reserves (Game/SoftRes.lua), for the whole guild
  local function SaveSetting(key, value)
    if not G.CanEdit() then Say("rights") return end
    local values = {}
    for k, v in pairs(G.Config()) do values[k] = v end
    values[key] = value
    if not G.SaveConfig(values) then Say("rights") end
    view:Refresh()
  end
  local lootTitle = W.Text(data, "GameFontNormal", L.LOOT_SYSTEM)
  lootTitle:SetPoint("TOPLEFT", view.DecayInfo, "BOTTOMLEFT", 0, -14)
  view.LootSystem = W.Segmented(data, {
    { value = "dkp", text = L.LOOT_SYSTEM_DKP }, { value = "sr", text = L.LOOT_SYSTEM_SR },
    { value = "lc", text = L.LOOT_SYSTEM_LC }, { value = "both", text = L.LOOT_SYSTEM_BOTH },
  }, function(value)
    if value == G.Config().system then return end
    UI.Confirm(L.LOOT_SYSTEM_CONFIRM:format(value == "sr" and L.LOOT_SYSTEM_SR or value == "lc" and L.LOOT_SYSTEM_LC
      or value == "both" and L.LOOT_SYSTEM_BOTH or L.LOOT_SYSTEM_DKP),
      { run = function() SaveSetting("system", value) end }, L.LOOT_SYSTEM, false)
    view:Refresh()
  end)
  view.LootSystem:SetPoint("TOPLEFT", lootTitle, "BOTTOMLEFT", -2, -6)
  -- each system explains itself on its button
  for i, key in ipairs({ "DKP", "SR", "LC", "BOTH" }) do
    local button = view.LootSystem.buttons[i]
    if button then W.Tooltip(button, L["LOOT_SYSTEM_" .. key], L["LOOT_SYSTEM_" .. key .. "_INFO"]) end
  end
  -- what the system picked does, in a line or three
  view.LootInfo = W.Text(data, "GameFontHighlightSmall")
  view.LootInfo:SetPoint("TOPLEFT", view.LootSystem, "BOTTOMLEFT", 2, -8)
  view.LootInfo:SetPoint("RIGHT", -12, 0)
  view.LootInfo:SetJustifyH("LEFT")
  view.LootInfo:SetWordWrap(true)
  -- the settings of the system picked, grouped in a box: a label left, its value right (Refresh lays out
  -- the rows of the system shown)
  view.LootBox = W.Box(data, 0.05, 0.45)
  view.LootBox:SetPoint("TOPLEFT", view.LootSystem, "BOTTOMLEFT", 0, -8)
  view.LootBox:SetPoint("RIGHT", -12, 0)
  view.LootBox.Title = W.Text(view.LootBox, "GameFontNormalSmall")
  view.LootBox.Title:SetPoint("TOPLEFT", 10, -7)
  local box = view.LootBox
  local function Row(key, labelKey, button)
    button.Label = W.Text(box, "GameFontHighlightSmall", L[labelKey])
    button.Label:SetWidth(150)
    button.Label:SetWordWrap(false)
    button.key = key
    return button
  end
  view.SrMax = Row("sr", "LOOT_OPT_SOFT", W.MenuButton(box, "", function()
    local items = { { text = L.RES_MAX_TITLE, isTitle = true } }
    for n = 1, 5 do
      items[#items + 1] = { text = tostring(n), checked = G.Config().srMax == n, onClick = function() SaveSetting("srMax", n) end }
    end
    return items
  end, 190, 190))
  W.Tooltip(view.SrMax, L.RES_MAX_TITLE, L.RES_MAX_TIP)
  -- the hard reserves a player may set himself (the host may change both when opening a raid's reserves)
  view.HrMax = Row("sr", "LOOT_OPT_HARD", W.MenuButton(box, "", function()
    local items = { { text = L.RES_HMAX_TITLE, isTitle = true } }
    for n = 0, ns.GameSR.MAX_HARD do
      items[#items + 1] = { text = n == 0 and L.RES_HMAX_HOST or tostring(n), checked = G.Config().hrMax == n,
        onClick = function() SaveSetting("hrMax", n) end }
    end
    return items
  end, 190, 190))
  W.Tooltip(view.HrMax, L.RES_HMAX_TITLE, L.RES_HMAX_TIP)
  -- from which quality on the reserve window suggests items
  local function QualityText(q)
    local colors = rawget(_G, "ITEM_QUALITY_COLORS")
    local c = colors and colors[q]
    local name = rawget(_G, "ITEM_QUALITY" .. q .. "_DESC") or tostring(q)
    return c and c.hex and (c.hex .. name .. "|r") or name
  end
  view.QualityText = QualityText
  view.SrQuality = Row("sr", "LOOT_OPT_QUALITY", W.MenuButton(box, "", function()
    local items = { { text = L.RES_QUALITY_TITLE, isTitle = true } }
    for q = 2, 5 do
      items[#items + 1] = { text = QualityText(q), checked = G.Config().srQuality == q,
        onClick = function() SaveSetting("srQuality", q) end }
    end
    return items
  end, 190, 190))
  W.Tooltip(view.SrQuality, L.RES_QUALITY_TITLE, L.RES_QUALITY_TIP)
  -- loot council (Game/LootCouncil.lua): with DKP or without, the time to answer, the votes open or not
  view.LcPoints = Row("lc", "LOOT_OPT_POINTS", W.MenuButton(box, "", function()
    return { { text = L.LC_POINTS_TITLE, isTitle = true },
      { text = L.LC_POINTS_ON, checked = G.Config().lcPoints, onClick = function() SaveSetting("lcPoints", true) end },
      { text = L.LC_POINTS_OFF, checked = not G.Config().lcPoints, onClick = function() SaveSetting("lcPoints", false) end } }
  end, 190, 190))
  W.Tooltip(view.LcPoints, L.LC_POINTS_TITLE, L.LC_POINTS_TIP)
  view.LcTime = Row("lc", "LOOT_OPT_TIME", W.MenuButton(box, "", function()
    local items = { { text = L.LC_TIME_TITLE, isTitle = true } }
    for _, n in ipairs({ 30, 45, 60, 90, 120, 180 }) do
      items[#items + 1] = { text = L.LOOT_VAL_SECONDS:format(n), checked = G.Config().lcTime == n,
        onClick = function() SaveSetting("lcTime", n) end }
    end
    return items
  end, 190, 190))
  W.Tooltip(view.LcTime, L.LC_TIME_TITLE, L.LC_TIME_TIP)
  view.LcVotes = Row("lc", "LOOT_OPT_VOTES", W.MenuButton(box, "", function()
    return { { text = L.LC_VOTES_TITLE, isTitle = true },
      { text = L.LOOT_VAL_OPEN, checked = G.Config().lcVotes == "open", onClick = function() SaveSetting("lcVotes", "open") end },
      { text = L.LOOT_VAL_ANON, checked = G.Config().lcVotes == "anon", onClick = function() SaveSetting("lcVotes", "anon") end } }
  end, 190, 190))
  W.Tooltip(view.LcVotes, L.LC_VOTES_TITLE, L.LC_VOTES_TIP)
  view.LootRows = { view.SrMax, view.HrMax, view.SrQuality, view.LcPoints, view.LcTime, view.LcVotes }
  -- the box holds the rows of the system shown; DKP has its settings in the DKP rules (no box)
  function view:LayoutLoot(system)
    local n = 0
    for _, button in ipairs(self.LootRows) do
      -- (per raid: the settings are the raid's own, in the raid planner; no box here)
      local shown = button.key == system
      button:SetShown(shown)
      button.Label:SetShown(shown)
      if shown then
        n = n + 1
        local y = -24 - (n - 1) * 24
        button.Label:ClearAllPoints()
        button.Label:SetPoint("TOPLEFT", 12, y - 5)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 166, y)
      end
    end
    box:SetShown(n > 0)
    box:SetHeight(30 + n * 24)
    -- the explanation: as text only for DKP (no box); else on the buttons' tooltips
    self.LootInfo:SetShown(n == 0)
    box.Title:SetText(system == "sr" and L.LOOT_BOX_SR or system == "both" and L.LOOT_BOX_BOTH or L.LOOT_BOX_LC)
    self.LootEnd:ClearAllPoints()
    self.LootEnd:SetPoint("TOPLEFT", n > 0 and box or self.LootInfo, "BOTTOMLEFT", n > 0 and 2 or 0, n > 0 and 0 or 0)
  end
  view.LootEnd = ns.CreateFrame("Frame", nil, data)
  view.LootEnd:SetSize(1, 1)
  view.LootEnd:SetPoint("TOPLEFT", view.LootInfo, "BOTTOMLEFT", 0, 0)

  -- call to arms (Game/CallToArms.lua): on or off for the guild, who may call, the pause between calls
  local ctaTitle = W.Text(data, "GameFontNormal", L.CTA_MANAGE_TITLE)
  ctaTitle:SetPoint("TOPLEFT", view.LootEnd, "TOPLEFT", 0, -16)
  view.Cta = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, data, "UICheckButtonTemplate"))
  view.Cta:SetSize(22, 22)
  view.Cta:SetPoint("TOPLEFT", ctaTitle, "BOTTOMLEFT", -4, -4)
  view.Cta.Label = W.Text(data, "GameFontHighlightSmall", L.CTA_MANAGE_ON)
  view.Cta.Label:SetPoint("LEFT", view.Cta, "RIGHT", 2, 0)
  view.Cta:SetScript("OnClick", function(self) SaveSetting("cta", self:GetChecked() and true or false) end)
  W.Tooltip(view.Cta, L.CTA_MANAGE_TITLE, L.CTA_MANAGE_ON_TIP)
  -- the line in the guild chat with every call (each player can leave it out for their own)
  view.CtaChat = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, data, "UICheckButtonTemplate"))
  view.CtaChat:SetSize(22, 22)
  view.CtaChat:SetPoint("LEFT", view.Cta.Label, "RIGHT", 16, 0)
  view.CtaChat.Label = W.Text(data, "GameFontHighlightSmall", L.CTA_MANAGE_CHAT)
  view.CtaChat.Label:SetPoint("LEFT", view.CtaChat, "RIGHT", 2, 0)
  view.CtaChat:SetScript("OnClick", function(self) SaveSetting("ctaChat", self:GetChecked() and true or false) end)
  W.Tooltip(view.CtaChat, L.CTA_MANAGE_CHAT, L.CTA_MANAGE_CHAT_TIP)
  view.CtaWho = W.MenuButton(data, "", function()
    local items = { { text = L.CTA_MANAGE_TITLE, isTitle = true } }
    for _, who in ipairs({ "all", "officers" }) do
      items[#items + 1] = { text = L["CTA_WHO_" .. who:upper()], checked = G.Config().ctaWho == who,
        onClick = function() SaveSetting("ctaWho", who) end }
    end
    return items
  end, 170, 240)
  -- (a line of their own: beside the check they ran past the box's edge)
  view.CtaWho:SetPoint("TOPLEFT", view.Cta, "BOTTOMLEFT", 4, -6)
  view.CtaPause = W.MenuButton(data, "", function()
    local items = { { text = L.CTA_PAUSE_TIP, isTitle = true } }
    for _, n in ipairs({ 0, 2, 5, 10, 15, 30 }) do
      items[#items + 1] = { text = n == 0 and L.CTA_PAUSE_NONE or L.CTA_PAUSE:format(n), checked = G.Config().ctaPause == n,
        onClick = function() SaveSetting("ctaPause", n) end }
    end
    return items
  end, 110, 200)
  view.CtaPause:SetPoint("LEFT", view.CtaWho, "RIGHT", 6, 0)
  W.Tooltip(view.CtaPause, L.CTA_MANAGE_TITLE, L.CTA_PAUSE_TIP)

  -- the blacklist (Game/Blacklist.lua): on or off for the whole guild
  local blTitle = W.Text(data, "GameFontNormal", L.TABS_MANAGE_TITLE)
  blTitle:SetPoint("TOPLEFT", view.CtaWho, "BOTTOMLEFT", 0, -14)
  view.Blacklist = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, data, "UICheckButtonTemplate"))
  view.Blacklist:SetSize(22, 22)
  view.Blacklist:SetPoint("TOPLEFT", blTitle, "BOTTOMLEFT", -4, -4)
  view.Blacklist.Label = W.Text(data, "GameFontHighlightSmall", L.BL_MANAGE_ON)
  view.Blacklist.Label:SetPoint("LEFT", view.Blacklist, "RIGHT", 2, 0)
  view.Blacklist:SetScript("OnClick", function(self) SaveSetting("blacklist", self:GetChecked() and true or false) end)
  W.Tooltip(view.Blacklist, L.BL_MANAGE_TITLE, L.BL_MANAGE_ON_TIP)
  -- who sees these tabs (UI.TabShown): everyone, the officers only or nobody; two to a row, the first
  -- beside the blacklist switch
  local SHOWS = { "all", "officers", "off" }
  view.Shows = {}
  local cells = {
    { "showOverview", "TAB_OVERVIEW", 0, 1 }, { "showFame", "TAB_FAME", 1, 0 }, { "showAttunes", "TAB_ATTUNES", 1, 1 },
    { "showInfo", "TAB_INFO", 2, 0 }, { "showRanks", "TAB_RANKS", 2, 1 }, { "showDkp", "TAB_DKP", 3, 0 },
    { "showLc", "TAB_LOOTCOUNCIL", 3, 1 }, { "showReserves", "TAB_RESERVES", 4, 0 }, { "showRep", "TAB_REP", 4, 1 },
  }
  for _, cell in ipairs(cells) do
    local key, label, row, col = cell[1], L[cell[2]], cell[3], cell[4]
    local x, y = col * 185, -4 - row * 26
    local text = W.Text(data, "GameFontHighlightSmall", label)
    text:SetPoint("TOPLEFT", blTitle, "BOTTOMLEFT", x, y - 5)
    text:SetWidth(76)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    local menu
    menu = W.MenuButton(data, "", function()
      local items = { { text = label, isTitle = true } }
      for _, who in ipairs(SHOWS) do
        items[#items + 1] = { text = L["TABS_SHOW_" .. who:upper()], checked = G.Config()[key] == who,
          onClick = function() SaveSetting(key, who) end }
      end
      return items
    end, 100, 100)
    menu:SetPoint("TOPLEFT", blTitle, "BOTTOMLEFT", x + 80, y)
    menu.key = key
    view.Shows[#view.Shows + 1] = menu
  end

  -- the full wipe
  local wipeTitle = W.Text(data, "GameFontNormal", L.WIPE_TITLE)
  wipeTitle:SetPoint("TOPLEFT", blTitle, "BOTTOMLEFT", 0, -148)
  wipeTitle:SetTextColor(1, 0.35, 0.29)
  view.WipeInfo = W.Text(data, "GameFontHighlightSmall", L.WIPE_INFO)
  view.WipeInfo:SetPoint("TOPLEFT", wipeTitle, "BOTTOMLEFT", 0, -6)
  view.WipeInfo:SetPoint("RIGHT", -12, 0)
  view.WipeInfo:SetJustifyH("LEFT")
  view.WipeInfo:SetWordWrap(true)
  view.Wipe = W.Button(data, "", function()
    if G.wipeAsk then
      if G.wipeAsk.s == "dkp" then G.CancelWipe() end
      return
    end
    if not G.CanEdit() then Say("rights") return end
    UI.Confirm(L.WIPE_CONFIRM:format(G.WIPE_NEED), { run = function()
      local ok, why = G.RequestWipe()
      if ok then ns.Print(L.WIPE_ASKED:format(G.WIPE_NEED)) else Say(why) end
    end }, L.WIPE_REQUEST, true)
  end, 220, { small = true })
  view.Wipe:SetPoint("TOPLEFT", view.WipeInfo, "BOTTOMLEFT", -2, -8)
  W.Tooltip(view.Wipe, L.WIPE_REQUEST, L.WIPE_TIP)
  -- the loot council's data (council, priorities, its loot history): the same three-officer rule
  view.WipeLC = W.Button(data, "", function()
    if G.wipeAsk then
      if G.wipeAsk.s == "lc" then G.CancelWipe() end
      return
    end
    if not G.CanEdit() then Say("rights") return end
    UI.Confirm(L.LC_WIPE_CONFIRM:format(G.WIPE_NEED), { run = function()
      local ok, why = G.RequestWipe("lc")
      if ok then ns.Print(L.LC_WIPE_ASKED:format(G.WIPE_NEED)) else Say(why) end
    end }, L.LC_WIPE_REQUEST, true)
  end, 220, { small = true })
  view.WipeLC:SetPoint("TOPLEFT", view.Wipe, "BOTTOMLEFT", 0, -4)
  W.Tooltip(view.WipeLC, L.LC_WIPE_REQUEST, L.LC_WIPE_TIP)
  view.Answer = W.Button(data, L.MANAGE_WIPE_ANSWER, function() UI.DKPWipePopup.Show() end, 120, { small = true })
  view.Answer:SetPoint("LEFT", view.Wipe, "RIGHT", 6, 0)
  view.WipeState = W.Text(data, "GameFontHighlightSmall")
  view.WipeState:SetPoint("TOPLEFT", view.WipeLC, "BOTTOMLEFT", 2, -8)
  view.WipeState:SetPoint("RIGHT", -12, 0)
  view.WipeState:SetJustifyH("LEFT")
  view.WipeState:SetWordWrap(true)
  view.WipeState:SetSpacing(3)


  -- the officers' own columns of the member list (Game/CustomFields.lua): a name each, and whether
  -- every player sees it (else the officers only)
  local F = ns.GameFields
  local fields = Section(body, L.FIELDS_TITLE)
  fields:SetPoint("TOPLEFT", data, "TOPRIGHT", W.GAP, 0)
  fields:SetPoint("BOTTOMLEFT", data, "BOTTOMRIGHT", W.GAP, 0)
  fields:SetWidth(BOX_W)
  local fieldsInfo = W.Text(fields, "GameFontHighlightSmall", L.FIELDS_INFO)
  fieldsInfo:SetPoint("TOPLEFT", 14, -40)
  fieldsInfo:SetPoint("RIGHT", -12, 0)
  fieldsInfo:SetJustifyH("LEFT")
  fieldsInfo:SetWordWrap(true)
  view.Fields = {}
  local anchor = fieldsInfo
  for i = 1, F.COUNT do
    local label = W.Text(fields, "GameFontNormalSmall", L.FIELD_N:format(i))
    label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", anchor == fieldsInfo and 0 or 0, anchor == fieldsInfo and -16 or -14)
    local edit = W.EditBox(fields, 170)
    edit:SetMaxLetters(F.TITLE_MAX)
    edit:SetPoint("LEFT", label, "LEFT", 60, 0)
    local function Save()
      local ok, why = F.SetTitle(i, edit:GetText() or "")
      edit:ClearFocus()
      if not ok then Say(why) end
      view:Refresh()
    end
    edit:SetScript("OnEnterPressed", Save)
    edit:SetScript("OnEditFocusLost", function() if (edit:GetText() or "") ~= (F.Title(i) or "") then Save() end end)
    local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, fields, "UICheckButtonTemplate"))
    check:SetSize(22, 22)
    check:SetPoint("LEFT", edit, "RIGHT", 10, 0)
    check:SetScript("OnClick", function(self)
      local ok, why = F.SetPublic(i, self:GetChecked() and true or false)
      if not ok then Say(why) end
      view:Refresh()
    end)
    check.Label = W.Text(fields, "GameFontHighlightSmall", L.FIELD_PUBLIC)
    check.Label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    W.Tooltip(check, L.FIELD_PUBLIC, L.FIELD_PUBLIC_TIP)
    view.Fields[i] = { edit = edit, check = check }
    anchor = label
  end
  -- saves every name at once (Enter and leaving a box save it too)
  view.FieldsSave = W.Button(fields, L.DKP_SAVE, function()
    local changed, failed = 0, nil
    for i, row in ipairs(view.Fields) do
      row.edit:ClearFocus()
      local text = row.edit:GetText() or ""
      if text ~= (F.Title(i) or "") then
        local ok, why = F.SetTitle(i, text)
        if ok then changed = changed + 1 else failed = why end
      end
    end
    if failed then Say(failed) else ns.Print(changed > 0 and L.FIELDS_SAVED or L.FIELDS_UNCHANGED) end
    view:Refresh()
  end, 100, { small = true })
  view.FieldsSave:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 60, -14)
  local fieldsHint = W.Text(fields, "GameFontDisableSmall", L.FIELDS_HINT)
  fieldsHint:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -48)
  fieldsHint:SetPoint("RIGHT", -12, 0)
  fieldsHint:SetJustifyH("LEFT")
  fieldsHint:SetWordWrap(true)

  -- the raids the event planner offers (UI/TabEvents.lua): ticked ones show, for the whole guild
  local raidsTitle = W.Text(fields, "GameFontNormal", L.EV_RAIDS_TITLE)
  raidsTitle:SetPoint("TOPLEFT", fieldsHint, "BOTTOMLEFT", 0, -22)
  local raidsInfo = W.Text(fields, "GameFontHighlightSmall", L.EV_RAIDS_INFO)
  raidsInfo:SetPoint("TOPLEFT", raidsTitle, "BOTTOMLEFT", 0, -6)
  raidsInfo:SetPoint("RIGHT", -12, 0)
  raidsInfo:SetJustifyH("LEFT")
  raidsInfo:SetWordWrap(true)
  view.Raids = {}
  local n = 0
  for _, def in ipairs(ns.Stats.ALL_DUNGEONS or ns.Stats.DUNGEONS or {}) do
    local name = UI.DungeonTitle and UI.DungeonTitle(def)
    if def.raid and type(name) == "string" and name ~= "" and not name:match("^#") then
      local check = ns.Skin.Apply("Checkbox", ns.CreateFrame("CheckButton", nil, fields, "UICheckButtonTemplate"))
      check:SetSize(22, 22)
      check:SetPoint("TOPLEFT", raidsInfo, "BOTTOMLEFT", (n % 2) * 200 - 2, -8 - math.floor(n / 2) * 24)
      check.key = def.key
      check:SetScript("OnClick", function(self)
        local ok, why = F.SetRaidHidden(self.key, not self:GetChecked())
        if not ok then Say(why) end
        view:Refresh()
      end)
      check.Label = W.Text(fields, "GameFontHighlightSmall", name)
      check.Label:SetPoint("LEFT", check, "RIGHT", 2, 0)
      view.Raids[#view.Raids + 1] = check
      n = n + 1
    end
  end

  -- the officers' message board (Game/OfficerBoard.lua): write a message to the whole guild, take
  -- one down. Everyone reads them on the dashboard (UI/Dashboard.lua).
  local B = ns.GameBoard
  local board = Section(body, L.BOARD_TITLE)
  board:SetPoint("TOPLEFT", fields, "TOPRIGHT", W.GAP, 0)
  board:SetPoint("BOTTOMRIGHT", 0, 0)
  local boardInfo = W.Text(board, "GameFontHighlightSmall", L.MANAGE_BOARD_INFO)
  boardInfo:SetPoint("TOPLEFT", 14, -40)
  boardInfo:SetPoint("RIGHT", -12, 0)
  boardInfo:SetJustifyH("LEFT")
  boardInfo:SetWordWrap(true)
  view.BoardEdit = W.EditBox(board, 200)
  view.BoardEdit:SetMaxLetters(B.TEXT_MAX)
  view.BoardEdit:SetPoint("TOPLEFT", boardInfo, "BOTTOMLEFT", 4, -12)
  view.BoardEdit:SetPoint("RIGHT", board, "RIGHT", -16, 0)
  view.BoardCount = W.Text(board, "GameFontDisableSmall", "0 / " .. B.TEXT_MAX)
  view.BoardCount:SetPoint("TOPRIGHT", view.BoardEdit, "BOTTOMRIGHT", 0, -6)
  view.BoardEdit:HookScript("OnTextChanged", function(self)
    view.BoardCount:SetText(#(self:GetText() or "") .. " / " .. B.TEXT_MAX)
  end)
  local function Post()
    local ok, why = B.Post(view.BoardEdit:GetText() or "")
    if ok then
      view.BoardEdit:SetText("")
      view.BoardEdit:ClearFocus()
      ns.Print(L.MANAGE_BOARD_SENT)
    elseif why ~= "empty" then
      Say(why)
    end
  end
  view.BoardEdit:SetScript("OnEnterPressed", Post)
  view.BoardSend = W.Button(board, L.BOARD_SEND, Post, 100, { small = true })
  view.BoardSend:SetPoint("TOPLEFT", view.BoardEdit, "BOTTOMLEFT", -4, -6)
  local listTitle = W.Text(board, "GameFontNormal", L.MANAGE_BOARD_LIST)
  listTitle:SetPoint("TOPLEFT", view.BoardSend, "BOTTOMLEFT", 2, -16)
  view.BoardRows = {}
  local BOARD_ROWS = 6 -- (the O-Dashboard's settings below)
  for i = 1, BOARD_ROWS do
    local row = ns.CreateFrame("Frame", nil, board)
    row:SetPoint("TOPLEFT", i == 1 and listTitle or view.BoardRows[i - 1], "BOTTOMLEFT", 0, i == 1 and -8 or -6)
    row:SetPoint("RIGHT", board, "RIGHT", -12, 0)
    row:SetHeight(16)
    row.Remove = W.Button(row, "|cffff5a4aX|r", nil, 24, { small = true, pad = 8 })
    row.Remove:SetHeight(18)
    row.Remove:SetPoint("TOPRIGHT", 0, 1)
    W.Tooltip(row.Remove, L.BOARD_REMOVE)
    row.Text = W.Text(row, "GameFontHighlightSmall")
    row.Text:SetPoint("TOPLEFT", 0, 0)
    row.Text:SetPoint("RIGHT", row.Remove, "LEFT", -6, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(true)
    -- who read it (the popup, UI/BoardPopup.lua): the names in the tooltip
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      local msg = self.msg
      if not msg then return end
      local read, open = B.Readers(msg.id)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText(L.BOARD_READ_TITLE)
      local names = {}
      for i, r in ipairs(read) do names[i] = Colored(r.name) end
      GameTooltip:AddLine(L.BOARD_READ_BY:format(#read), 0.3, 0.9, 0.3)
      if #names > 0 then GameTooltip:AddLine(table.concat(names, ", "), 1, 1, 1, true) end
      local rest = {}
      for i, m in ipairs(open) do
        if i > 40 then rest[#rest + 1] = "..." break end
        rest[#rest + 1] = W.ClassName(m.name, m.classFile)
      end
      GameTooltip:AddLine(L.BOARD_READ_OPEN:format(#open), 1, 0.6, 0.2)
      if #rest > 0 then GameTooltip:AddLine(table.concat(rest, ", "), 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.Remove:SetScript("OnClick", function(self)
      local msg = self:GetParent().msg
      if not msg then return end
      local shown = #msg.text > 60 and (msg.text:sub(1, 57) .. "...") or msg.text
      local m = G.Member(msg.by)
      UI.Confirm(L.BOARD_REMOVE_CONFIRM:format(m and m.name or msg.by or "?", shown),
        { run = function() B.Remove(msg.id) end }, L.BOARD_REMOVE, true)
    end)
    view.BoardRows[i] = row
  end
  view.BoardEmpty = W.Text(board, "GameFontDisableSmall", L.BOARD_EMPTY)
  view.BoardEmpty:SetPoint("TOPLEFT", listTitle, "BOTTOMLEFT", 0, -8)

  -- the O-Dashboard (UI/OfficerDashboard.lua): its thresholds, for every officer (the guild's settings)
  local ofdTitle = W.Text(board, "GameFontNormal", L.OFD_MANAGE_TITLE)
  ofdTitle:SetPoint("BOTTOMLEFT", 14, 124)
  view.Ofd = {}
  local ofdCells = {
    { "ofdNew", L.OFD_MANAGE_NEW, { 7, 14, 21, 30 }, 0, 0 },
    { "ofdProb", L.OFD_MANAGE_PROB, { 7, 14, 21, 30, 60 }, 1, 0 },
    { "ofdInactive", L.OFD_MANAGE_INACTIVE, { 14, 21, 30, 60, 90 }, 2, 0 },
  }
  for _, cell in ipairs(ofdCells) do
    local key, label, choices, row, col = cell[1], cell[2], cell[3], cell[4], cell[5]
    local text = W.Text(board, "GameFontHighlightSmall", label)
    text:SetPoint("TOPLEFT", ofdTitle, "BOTTOMLEFT", col, -9 - row * 26)
    text:SetWidth(130)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    local menu = W.MenuButton(board, "", function()
      local items = { { text = label, isTitle = true } }
      for _, n in ipairs(choices) do
        items[#items + 1] = { text = L.OFD_DAYS_WINDOW:format(n), checked = G.Config()[key] == n,
          onClick = function() SaveSetting(key, n) end }
      end
      return items
    end, 80, 90)
    menu:SetPoint("TOPLEFT", ofdTitle, "BOTTOMLEFT", 134, -4 - row * 26)
    menu.key = key
    view.Ofd[#view.Ofd + 1] = menu
  end
  -- the probation rank: the lowest, or one of the guild's ranks (not the guild master's)
  local rankText = W.Text(board, "GameFontHighlightSmall", L.OFD_MANAGE_RANK)
  rankText:SetPoint("TOPLEFT", ofdTitle, "BOTTOMLEFT", 0, -9 - 3 * 26)
  rankText:SetWidth(130)
  rankText:SetJustifyH("LEFT")
  rankText:SetWordWrap(false)
  local function RankName(place)
    if place == 0 then return L.OFD_MANAGE_RANK_LOWEST end
    return ns.Try(rawget(_G, "GuildControlGetRankName"), place) or tostring(place)
  end
  view.OfdRank = W.MenuButton(board, "", function()
    local items = { { text = L.OFD_MANAGE_RANK, isTitle = true } }
    items[#items + 1] = { text = L.OFD_MANAGE_RANK_LOWEST, checked = G.Config().ofdProbRank == 0,
      onClick = function() SaveSetting("ofdProbRank", 0) end }
    for place = 2, math.min(10, ns.Roster.NumRanks() or 0) do
      items[#items + 1] = { text = RankName(place), checked = G.Config().ofdProbRank == place,
        onClick = function() SaveSetting("ofdProbRank", place) end }
    end
    return items
  end, 140, 170)
  view.OfdRank:SetPoint("TOPLEFT", ofdTitle, "BOTTOMLEFT", 134, -4 - 3 * 26)
  W.Tooltip(view.OfdRank, L.OFD_MANAGE_RANK, L.OFD_MANAGE_RANK_TIP)
  function view:RefreshOfd()
    local config, can = G.Config(), G.CanEdit()
    for _, menu in ipairs(self.Ofd) do
      menu:SetText(L.OFD_DAYS_WINDOW:format(config[menu.key] or 0))
      menu:SetEnabled(can)
    end
    self.OfdRank:SetText(RankName(config.ofdProbRank or 0))
    self.OfdRank:SetEnabled(can)
  end

  function view:RefreshBoard()
    local may = B.MayPost()
    self.BoardEdit:SetEnabled(may)
    self.BoardSend:SetEnabled(may)
    local list = B.List()
    for i, row in ipairs(self.BoardRows) do
      local msg = list[i]
      row.msg = msg
      if msg then
        row.Text:SetText(Colored(msg.by) .. " |cff999999" .. date("%d.%m. %H:%M", msg.first) .. "|r  |cff4ce64c" .. L.BOARD_READ_N:format(#(B.Readers(msg.id))) .. "|r\n" .. msg.text)
        row:SetHeight(math.max(18, (row.Text:GetStringHeight() or 14) + 2))
        row.Remove:SetEnabled(may)
        row:Show()
      else
        row:Hide()
      end
    end
    self.BoardEmpty:SetShown(#list == 0)
  end

  function view:RefreshFields()
    for i, row in ipairs(self.Fields) do
      if not row.edit:HasFocus() then row.edit:SetText(F.Title(i) or "") end
      row.check:SetChecked(F.Public(i))
    end
    for _, check in ipairs(self.Raids) do check:SetChecked(not F.RaidHidden(check.key)) end
  end
  function view:Refresh()
    if not panel:IsVisible() then return end
    local can = G.CanEdit()
    local stored = G.RealData()
    local entries, players = 0, {}
    for _ in pairs(stored and stored.entries or {}) do entries = entries + 1 end
    local pools = 0
    for _, book in pairs(G.AllPools()) do
      pools = pools + 1
      for key in pairs(book) do players[key] = true end
    end
    local playerCount = 0
    for _ in pairs(players) do playerCount = playerCount + 1 end
    local stats = L.MANAGE_STATS:format(entries, pools, playerCount)
    if G.demo then stats = stats .. "\n|cffff9a5a" .. L.MANAGE_DEMO .. "|r" end
    self.Stats:SetText(stats)
    self.Sync:SetEnabled(not G.demo)
    self.Decay:SetEnabled(can and G.Config().decay > 0)
    self.Reset:SetEnabled(can)
    self:RefreshDecay()
    local config = G.Config()
    self.LootSystem:SetValue(config.system)
    self.LootInfo:SetText(config.system == "sr" and L.LOOT_SYSTEM_SR_INFO or config.system == "lc" and L.LOOT_SYSTEM_LC_INFO
      or config.system == "both" and L.LOOT_SYSTEM_BOTH_INFO or L.LOOT_SYSTEM_DKP_INFO)
    self.SrMax:SetText(tostring(config.srMax))
    self.HrMax:SetText(config.hrMax == 0 and L.RES_HMAX_HOST or tostring(config.hrMax))
    self.SrQuality:SetText(self.QualityText(config.srQuality))
    self.LcPoints:SetText(config.lcPoints and L.LOOT_VAL_DKP_ON or L.LOOT_VAL_DKP_OFF)
    self.LcTime:SetText(L.LOOT_VAL_SECONDS:format(config.lcTime))
    self.LcVotes:SetText(config.lcVotes == "open" and L.LOOT_VAL_OPEN or L.LOOT_VAL_ANON)
    for _, button in ipairs(self.LootRows) do button:SetEnabled(can) end
    self:LayoutLoot(config.system)
    self.Cta:SetChecked(config.cta)
    self.Cta:SetEnabled(can)
    self.CtaWho:SetText(L["CTA_WHO_" .. config.ctaWho:upper()])
    self.CtaWho:SetEnabled(can and config.cta)
    self.CtaPause:SetText(config.ctaPause == 0 and L.CTA_PAUSE_NONE or L.CTA_PAUSE:format(config.ctaPause))
    self.CtaPause:SetEnabled(can and config.cta)
    self.CtaChat:SetChecked(config.ctaChat)
    self.CtaChat:SetEnabled(can and config.cta)
    self.Blacklist:SetChecked(config.blacklist)
    self.Blacklist:SetEnabled(can)
    for _, menu in ipairs(self.Shows) do
      menu:SetText(L["TABS_SHOW_" .. tostring(config[menu.key]):upper()] or "")
      menu:SetEnabled(can)
    end

    local ask = G.wipeAsk
    for _, it in ipairs({ { self.Wipe, "dkp", L.WIPE_REQUEST }, { self.WipeLC, "lc", L.LC_WIPE_REQUEST } }) do
      local button, s, text = it[1], it[2], it[3]
      if ask and ask.s == s then
        button:SetText(L.WIPE_CANCEL:format(#ask.ok, G.WIPE_NEED))
      else
        button:SetText("|cffff5a4a" .. text .. "|r")
      end
      button:SetEnabled((can and not ask) or (ask ~= nil and ask.s == s))
    end
    self.Answer:SetShown(#G.wipeAsks > 0)
    local lines = {}
    if ask then
      local ok = {}
      for i, name in ipairs(ask.ok) do ok[i] = Colored(name) end
      lines[#lines + 1] = L.MANAGE_WIPE_MINE:format(#ask.ok, G.WIPE_NEED, #ok > 0 and table.concat(ok, ", ") or "-")
      if #ask.no > 0 then
        local no = {}
        for i, name in ipairs(ask.no) do no[i] = Colored(name) end
        lines[#lines + 1] = L.MANAGE_WIPE_NO:format(table.concat(no, ", "))
      end
    end
    for _, item in ipairs(G.wipeAsks) do
      local asks = item.s == "lc" and L.LC_WIPE_ASKS or L.WIPE_ASKS
      lines[#lines + 1] = "|cffff9a5a" .. asks:format(Colored(item.by)) .. "|r"
    end
    local last = stored and type(stored.wipe) == "table" and stored.wipe
    if last then
      local ok = {}
      for i, name in ipairs(last.ok or {}) do ok[i] = Colored(name) end
      lines[#lines + 1] = "|cffaaaaaa" .. L.MANAGE_WIPE_LAST:format(DateText(last.ts), Colored(last.by), table.concat(ok, ", ")) .. "|r"
    else
      lines[#lines + 1] = "|cffaaaaaa" .. L.MANAGE_WIPE_NEVER .. "|r"
    end
    local lastLC = stored and type(stored.lcwipe) == "table" and stored.lcwipe
    if lastLC then
      local ok = {}
      for i, name in ipairs(lastLC.ok or {}) do ok[i] = Colored(name) end
      lines[#lines + 1] = "|cffaaaaaa" .. L.LC_WIPE_LAST:format(DateText(lastLC.ts), Colored(lastLC.by), table.concat(ok, ", ")) .. "|r"
    end
    self.WipeState:SetText(table.concat(lines, "\n"))
    self:RefreshFields()
    self:RefreshBoard()
    self:RefreshOfd()
  end

  for _, event in ipairs({ "DKP", "DKP_WIPE", "DKP_WIPE_ASK", "PROFILE", "BOARD", "ROSTER" }) do
    ns.On(event, function() view:Refresh() end)
  end

  return view
end

-- officers and higher only (the rank may read the officer chat; in demo mode the player)
UI.RegisterTab("manage", 10.8, "TAB_MANAGE", Build, nil, function() return ns.GameDKP.CanEdit() end)
