-- The talent view: a member's talents in the game's three trees side by side, for each spec group (dual
-- spec), opened with "Talents" on the character page (UI/CharacterPage.lua). The class's tree layout and the
-- member's ranks come from Core/Talents.lua (read by Game/Talents.lua, shared by Game/Sync.lua). A talent:
-- its icon, gold edged when full, green with points, grey and pale without; the rank at the bottom right;
-- lines lead from a talent to the ones it opens, gold once it is full. Hover: the spell and the rank.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local View = {}
UI.TalentView = View

local ICON, CELL = 32, 44      -- a talent's icon, and the grid step it stands in
local TREE_PAD, TREE_GAP = 12, 8
local TOP, TREE_HEAD, FOOT = 64, 24, 26
local LINE = 3
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local GOLD, GREEN, GREY = { 1, 0.82, 0 }, { 0.25, 1, 0.25 }, { 0.35, 0.35, 0.35 }

local win
local Render

local function Record(key)
  local guild = ns.GuildData()
  local rec = guild and type(guild.talents) == "table" and guild.talents[key]
  return type(rec) == "table" and rec or nil
end

local function IconOf(node)
  if node.icon then return node.icon end
  if node.spell then
    local spells = rawget(_G, "C_Spell")
    local fn = type(spells) == "table" and spells.GetSpellTexture or rawget(_G, "GetSpellTexture")
    local tex = fn and ns.Try(fn, node.spell)
    if tex and not ns.IsSecret(tex) then return tex end
  end
  return QUESTION
end

local function NodeTip(self)
  local node = self.node
  if not node then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  local shown = node.spell and pcall(GameTooltip.SetSpellByID, GameTooltip, node.spell)
  if not shown then GameTooltip:SetText("?") end
  local color = self.rank >= node.max and GOLD or self.rank > 0 and GREEN or { 0.6, 0.6, 0.6 }
  GameTooltip:AddLine(ns.L.TV_RANK:format(self.rank, node.max), color[1], color[2], color[3])
  GameTooltip:Show()
end

local function MakeNode(parent)
  local b = ns.CreateFrame("Button", nil, parent)
  b:SetSize(ICON + 4, ICON + 4)
  b.Edge = b:CreateTexture(nil, "BACKGROUND")
  b.Edge:SetAllPoints()
  b.Edge:SetColorTexture(1, 1, 1, 1)
  b.Inner = b:CreateTexture(nil, "BORDER")
  b.Inner:SetPoint("TOPLEFT", 1, -1)
  b.Inner:SetPoint("BOTTOMRIGHT", -1, 1)
  b.Inner:SetColorTexture(0, 0, 0, 1)
  b.Icon = b:CreateTexture(nil, "ARTWORK")
  b.Icon:SetPoint("TOPLEFT", 2, -2)
  b.Icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.Plate = b:CreateTexture(nil, "OVERLAY")
  b.Plate:SetColorTexture(0, 0, 0, 0.8)
  b.Rank = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.Rank:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 3, -3)
  b.Plate:SetPoint("TOPLEFT", b.Rank, "TOPLEFT", -2, 1)
  b.Plate:SetPoint("BOTTOMRIGHT", b.Rank, "BOTTOMRIGHT", 2, -1)
  b.Glow = b:CreateTexture(nil, "HIGHLIGHT")
  b.Glow:SetAllPoints(b.Icon)
  b.Glow:SetColorTexture(1, 1, 1, 0.15)
  b:SetScript("OnEnter", NodeTip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function PaintNode(b, node, rank)
  b.node, b.rank = node, rank
  b.Icon:SetTexture(IconOf(node))
  local full, some = rank >= node.max, rank > 0
  local edge = full and GOLD or some and GREEN or GREY
  b.Edge:SetVertexColor(edge[1], edge[2], edge[3], 1)
  b.Icon:SetDesaturated(not some)
  b.Icon:SetAlpha(some and 1 or 0.55)
  if some then
    b.Rank:SetText(("%d/%d"):format(rank, node.max))
    b.Rank:SetTextColor(edge[1], edge[2], edge[3])
    b.Rank:Show()
    b.Plate:Show()
  else
    b.Rank:Hide()
    b.Plate:Hide()
  end
end

-- the centre of a grid cell inside a tree panel
local function Centre(col, row)
  return TREE_PAD + col * CELL + ICON / 2 + 2, -(TREE_HEAD + 8 + row * CELL + ICON / 2 + 2)
end

-- a straight line piece (only across or down) from (x1, y1) to (x2, y2)
local function Piece(tree, x1, y1, x2, y2, color)
  tree.lineCount = tree.lineCount + 1
  local t = tree.Lines[tree.lineCount]
  if not t then
    t = tree:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(1, 1, 1, 1)
    tree.Lines[tree.lineCount] = t
  end
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", tree, "TOPLEFT", math.min(x1, x2) - LINE / 2, math.max(y1, y2) + LINE / 2)
  t:SetSize(math.abs(x2 - x1) + LINE, math.abs(y2 - y1) + LINE)
  t:SetVertexColor(color[1], color[2], color[3], 0.85)
  t:Show()
end

local function SpecButton(index)
  local b = W.Button(win, "", function()
    win.group = index
    Render()
  end, 190, { small = true })
  return b
end

local function Build()
  local L = ns.L
  win = ns.CreateFrame("Frame", "UnbrokenGMTalents", UIParent, "ButtonFrameTemplate")
  win:Hide()
  if ns.Pad and ns.Pad.Popup then ns.Pad.Popup(win) end
  ns.Skin.Apply("Window", win)
  if win.SetScale then win:SetScale(UI.Scale()) end
  win:SetFrameStrata("DIALOG")
  if win.SetToplevel then win:SetToplevel(true) end
  win:EnableMouse(true)
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
  if win.SetPortraitToAsset then pcall(win.SetPortraitToAsset, win, W.LOGO) end
  if rawget(_G, "ButtonFrameTemplate_HideButtonBar") then ButtonFrameTemplate_HideButtonBar(win) end
  if win.Inset then win.Inset:Hide() end
  local close = win.CloseButton or rawget(_G, "UnbrokenGMTalentsCloseButton")
  ns.Skin.Apply("CloseButton", close)
  if type(close) == "table" and close.SetScript then close:SetScript("OnClick", function() win:Hide() end) end
  tinsert(UISpecialFrames, "UnbrokenGMTalents")

  win.Spec = { SpecButton(1), SpecButton(2) }
  win.Spec[1]:SetPoint("TOPLEFT", win, "TOPLEFT", 70, -32)
  win.Spec[2]:SetPoint("LEFT", win.Spec[1], "RIGHT", 6, 0)
  for i, b in ipairs(win.Spec) do
    b:SetScript("OnEnter", function(self)
      if not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(L.TV_SPEC:format(i))
      GameTooltip:AddLine(self.tip, 1, 1, 1)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end

  win.Empty = W.Text(win, "GameFontHighlight")
  win.Empty:SetPoint("TOPLEFT", 24, -TOP - 10)
  win.Empty:SetPoint("RIGHT", -24, 0)
  win.Empty:SetJustifyH("CENTER")
  win.Empty:SetWordWrap(true)

  win.Foot = W.Text(win, "GameFontDisableSmall")
  win.Foot:SetPoint("BOTTOMLEFT", 16, 10)
  win.Foot:SetPoint("RIGHT", -16, 0)
  win.Foot:SetWordWrap(false)

  win.Trees = {}
  for tab = 1, 3 do
    local tree = W.Box(win)
    tree.Title = W.Text(tree, "GameFontNormal")
    tree.Title:SetPoint("TOPLEFT", TREE_PAD, -6)
    tree.Title:SetPoint("RIGHT", -TREE_PAD, 0)
    tree.Title:SetJustifyH("CENTER")
    tree.Title:SetWordWrap(false)
    tree.Nodes, tree.Lines = {}, {}
    win.Trees[tab] = tree
  end
end

function Render()
  if not win or not win.member then return end
  local L, m = ns.L, win.member
  local rec = Record(m.key)
  local layout = ns.Talents.LayoutOf(m.classFile)
  local ranks = rec and type(rec.ranks) == "table" and rec.ranks or nil
  if win.SetTitle then win:SetTitle(L.TV_TITLE:format(m.name or m.key)) end

  -- the spec buttons: one per known group, the one in use marked
  local groups = ranks and (ranks[2] and 2 or 1) or 0
  if not win.group or not (ranks and ranks[win.group]) then win.group = rec and ranks and ranks[rec.group or 1] and (rec.group or 1) or 1 end
  for i, b in ipairs(win.Spec) do
    if i <= groups and layout then
      local p = ns.Talents.Spent(layout, ranks[i])
      local text = ("%s  (%d/%d/%d)"):format(L.TV_SPEC:format(i), p[1], p[2], p[3])
      if (rec.group or 1) == i then text = text .. " · " .. L.TV_ACTIVE end
      b:SetText(i == win.group and ("|cffffd100" .. text .. "|r") or text)
      if b.LockHighlight then if i == win.group then b:LockHighlight() else b:UnlockHighlight() end end
      b.tip = L.TV_SPEC_TIP:format(L.TV_SPEC:format(i), p[1], p[2], p[3])
      b:Show()
    else
      b:Hide()
    end
  end

  local function Clear()
    for _, tree in ipairs(win.Trees) do tree:Hide() end
  end
  if not layout or not ranks then
    Clear()
    win.Empty:SetText(not ranks and L.TV_NO_RANKS or L.TV_NO_LAYOUT)
    win.Empty:Show()
    win.Foot:SetText("")
    win:SetSize(520, 200)
    return
  end
  win.Empty:Hide()

  local have = ns.Talents.ParseRanks(ranks[win.group])
  local spent = ns.Talents.Spent(layout, ranks[win.group])
  local cols = math.max(layout.cols[1], layout.cols[2], layout.cols[3]) + 1
  local treeW = 2 * TREE_PAD + (cols - 1) * CELL + ICON + 4
  local treeH = TREE_HEAD + 8 + layout.rows * CELL + ICON + 4 + 12
  for tab, tree in ipairs(win.Trees) do
    tree:ClearAllPoints()
    tree:SetPoint("TOPLEFT", win, "TOPLEFT", 14 + (tab - 1) * (treeW + TREE_GAP), -TOP)
    tree:SetSize(treeW, treeH)
    local name = ns.GameTalents.TreeName(m.classFile, tab) or L.TALENT_TREE:format(tab)
    tree.Title:SetText(("%s  |cffffffff%d|r"):format(name, spent[tab]))
    for _, b in ipairs(tree.Nodes) do b:Hide() end
    for _, t in ipairs(tree.Lines) do t:Hide() end
    tree.nodeCount, tree.lineCount = 0, 0
    tree:Show()
  end
  -- the lines first (below the talents), then the talents
  for _, node in ipairs(layout.nodes) do
    local tree = win.Trees[node.tab]
    local x1, y1 = Centre(node.col, node.row)
    local open = (have[node.id] or 0) >= node.max
    for _, id in ipairs(node.to) do
      local target = layout.byId[id]
      if target and target.tab == node.tab then
        local x2, y2 = Centre(target.col, target.row)
        local color = open and GOLD or GREY
        if x1 ~= x2 then Piece(tree, x1, y1, x2, y1, color) end
        if y1 ~= y2 then Piece(tree, x2, y1, x2, y2, color) end
      end
    end
  end
  for _, node in ipairs(layout.nodes) do
    local tree = win.Trees[node.tab]
    tree.nodeCount = tree.nodeCount + 1
    local b = tree.Nodes[tree.nodeCount] or MakeNode(tree)
    tree.Nodes[tree.nodeCount] = b
    local x, y = Centre(node.col, node.row)
    b:ClearAllPoints()
    b:SetPoint("CENTER", tree, "TOPLEFT", x, y)
    b:SetFrameLevel(tree:GetFrameLevel() + 2)
    PaintNode(b, node, math.min(have[node.id] or 0, node.max))
    b:Show()
  end

  local src = L["TV_SRC_" .. tostring(rec.src)] or rec.src or ""
  local foot = L.TV_AS_OF:format(date("%d.%m.%Y %H:%M", rec.ts or 0), src)
  if groups == 1 and rec.src ~= "self" then foot = foot .. " · " .. L.TV_ONE_SPEC end
  win.Foot:SetText(foot)
  win:SetSize(28 + 3 * treeW + 2 * TREE_GAP, TOP + treeH + FOOT + 10)
end

-- Opens the view for roster member m (a second click on the same member closes it)
function View.Open(m)
  if not m or not m.key then return end
  if not win then Build() end
  if win:IsShown() and win.member and win.member.key == m.key then
    win:Hide()
    return
  end
  if not (win.member and win.member.key == m.key) then win.group = nil end
  win.member = m
  win:Show()
  Render()
end

ns.On("TALENTS", function(key)
  if win and win:IsShown() and win.member and (key == nil or key == win.member.key) then Render() end
end)
