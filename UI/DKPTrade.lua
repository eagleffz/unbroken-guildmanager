-- Trade helper: items the loot master still owes by trade (master loot was not possible, Game/DKP.lua
-- raid.trades). When the trade window opens with someone who is owed items, a small panel beside it lists
-- them: "Put in" finds the item in the bags and puts it into the next free trade slot, "all" does each.
-- Once the trade is complete, the items put in are taken off the list.
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local Trade = {}
UI.DKPTrade = Trade
local panel
local partner          -- the trade partner's name
local placed = {}      -- links put into this trade

local C = rawget(_G, "C_Container")

local function NumSlots(bag)
  if C and C.GetContainerNumSlots then return ns.Try(C.GetContainerNumSlots, bag) or 0 end
  return ns.Try(rawget(_G, "GetContainerNumSlots"), bag) or 0
end

local function LinkAt(bag, slot)
  if C and C.GetContainerItemLink then return ns.Try(C.GetContainerItemLink, bag, slot) end
  return ns.Try(rawget(_G, "GetContainerItemLink"), bag, slot)
end

local function Locked(bag, slot)
  if C and C.GetContainerItemInfo then
    local info = ns.Try(C.GetContainerItemInfo, bag, slot)
    return type(info) == "table" and info.isLocked or false
  end
  return select(3, ns.Try(rawget(_G, "GetContainerItemInfo"), bag, slot)) and true or false
end

local function Pickup(bag, slot)
  local pick = (C and C.PickupContainerItem) or rawget(_G, "PickupContainerItem")
  return pick and pcall(pick, bag, slot)
end

-- The bag slot of an item by its id (not one already in the trade, which is locked)
local function FindInBags(link)
  local id = type(link) == "string" and link:match("item:(%d+)")
  if not id then return nil end
  for bag = 0, (rawget(_G, "NUM_BAG_SLOTS") or 4) do
    for slot = 1, NumSlots(bag) do
      local other = LinkAt(bag, slot)
      if type(other) == "string" and other:match("item:(%d+)") == id and not Locked(bag, slot) then return bag, slot end
    end
  end
  return nil
end

local function FreeTradeSlot()
  local get = rawget(_G, "GetTradePlayerItemLink")
  for i = 1, 6 do
    if not ns.Try(get, i) then return i end
  end
  return nil
end

-- Puts link into the trade; true when it went in
local function PutIn(link)
  local bag, slot = FindInBags(link)
  if not bag then ns.Print(ns.L.TRADE_NOT_IN_BAGS:format(link)) return false end
  local free = FreeTradeSlot()
  if not free then ns.Print(ns.L.TRADE_FULL) return false end
  if not Pickup(bag, slot) then return false end
  local click = rawget(_G, "ClickTradeButton")
  if not click or not pcall(click, free) then
    local clear = rawget(_G, "ClearCursor")
    if clear then pcall(clear) end
    return false
  end
  placed[#placed + 1] = link
  return true
end

-- The items owed to the partner: { index in raid.trades, link }
local function Owed()
  local list = {}
  if not partner then return list end
  for i, trade in ipairs(ns.GameDKP.Trades()) do
    if ns.Names.Same(trade.name, partner) then list[#list + 1] = { index = i, link = trade.link } end
  end
  return list
end

local function Build()
  local L = ns.L
  panel = W.Box(UIParent, 0.06, 0.9)
  panel:SetFrameStrata("HIGH")
  panel:SetToplevel(true)
  panel:SetSize(260, 60)
  panel.Title = W.Text(panel, "GameFontNormal", L.TRADE_TITLE)
  panel.Title:SetPoint("TOPLEFT", 10, -8)
  panel.Rows = {}
  panel.All = W.Button(panel, L.TRADE_ALL, function()
    for _, owed in ipairs(Owed()) do PutIn(owed.link) end
    Trade.Refresh()
  end, 120, { small = true })
  panel:Hide()
end

local function Row(i)
  local row = panel.Rows[i]
  if row then return row end
  row = ns.CreateFrame("Frame", nil, panel)
  row:SetHeight(22)
  row.Link = W.Text(row, "GameFontHighlightSmall")
  row.Link:SetPoint("LEFT", 0, 0)
  row.Link:SetPoint("RIGHT", -84, 0)
  row.Link:SetWordWrap(false)
  row.Put = W.Button(row, ns.L.TRADE_PUT, function()
    if row.link then PutIn(row.link) end
    Trade.Refresh()
  end, 80, { small = true })
  row.Put:SetPoint("RIGHT", 0, 0)
  panel.Rows[i] = row
  return row
end

function Trade.Refresh()
  local owed = Owed()
  if #owed == 0 then
    if panel then panel:Hide() end
    return
  end
  if not panel then Build() end
  local anchor = rawget(_G, "TradeFrame")
  panel:ClearAllPoints()
  if anchor and anchor:IsShown() then panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0) else panel:SetPoint("CENTER", 300, 0) end
  local inTrade = {}
  for _, link in ipairs(placed) do inTrade[link] = (inTrade[link] or 0) + 1 end
  for i, item in ipairs(owed) do
    local row = Row(i)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 24)
    row:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    row.link = item.link
    row.Link:SetText(item.link)
    local done = (inTrade[item.link] or 0) > 0
    if done then inTrade[item.link] = inTrade[item.link] - 1 end
    row.Put:SetEnabled(not done)
    row.Put:SetText(done and ns.L.TRADE_IN or ns.L.TRADE_PUT)
    row:Show()
  end
  for i = #owed + 1, #panel.Rows do panel.Rows[i]:Hide() end
  panel.All:ClearAllPoints()
  panel.All:SetPoint("TOPLEFT", 10, -28 - #owed * 24 - 2)
  panel:SetHeight(28 + #owed * 24 + 34)
  panel:Show()
end

-- The trade completed: the items put in are no longer owed
local function Completed()
  for _, link in ipairs(placed) do
    for _, owed in ipairs(Owed()) do
      if owed.link == link then ns.GameDKP.RemoveTrade(owed.index) break end
    end
  end
  placed = {}
end

local frame = ns.CreateFrame("Frame")
for _, event in ipairs({ "TRADE_SHOW", "TRADE_CLOSED", "TRADE_PLAYER_ITEM_CHANGED", "UI_INFO_MESSAGE" }) do
  pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event, a, b)
  if event == "TRADE_SHOW" then
    placed = {}
    local name, last = UnitName("NPC")
    partner = (not ns.AnySecret(name, last) and name) and ns.Names.FromUnit(name, last) or nil
    ns.SafeCall(Trade.Refresh)
  elseif event == "TRADE_CLOSED" then
    partner = nil
    if panel then panel:Hide() end
  elseif event == "TRADE_PLAYER_ITEM_CHANGED" then
    -- an item taken out again by hand: what is in the trade now
    local get = rawget(_G, "GetTradePlayerItemLink")
    local now = {}
    for i = 1, 6 do
      local link = ns.Try(get, i)
      if link then now[#now + 1] = link end
    end
    local kept = {}
    for _, link in ipairs(placed) do
      for i, other in ipairs(now) do
        if other == link or (other:match("item:(%d+)") == link:match("item:(%d+)")) then
          kept[#kept + 1] = link
          table.remove(now, i)
          break
        end
      end
    end
    placed = kept
    ns.SafeCall(Trade.Refresh)
  elseif event == "UI_INFO_MESSAGE" then
    -- (type, text) on newer clients, text alone on older ones
    local text = type(b) == "string" and b or a
    if type(text) == "string" and not ns.IsSecret(text) and text == rawget(_G, "ERR_TRADE_COMPLETE") then
      ns.SafeCall(Completed)
    end
  end
end)

ns.On("DKP_RAID", function() if partner then ns.SafeCall(Trade.Refresh) end end)
