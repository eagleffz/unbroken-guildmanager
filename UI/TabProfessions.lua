-- Professions tab: the guild's recipe database. A rail with every profession (members, online, recipes
-- known); for the selected profession either
--   Recipes: a sortable, filterable list (skill, reagents, who knows it) and the selected recipe in detail
--            on the right: what it makes (item tooltip), reagents, how it is learned, every member who
--            knows it;
--   Members: the members of the profession (skill bar, recipe count, data age) and the recipes of the
--            selected member on the right.
-- The search at the top looks through the recipes of every profession (name, what they make, reagents).
-- Recipes come only from the own profession windows of UnbrokenGM users (Game/TradeSkill.lua, Game/Sync.lua);
-- Blizzard's recipe books behind profession links are no longer read or opened (since 1.24.0).
local _, ns = ...
local W = ns.Widgets
local UI = ns.UI

local RAIL_W, SIDE_W = W.SIDE, W.SIDE -- both sidebars as wide as in every other view
local RAIL_ROW, MEMBER_ROW, RECIPE_ROW, DB_ROW, CRAFTER_ROW = 44, 20, 20, 22, 18
local BAR_W = 110
local SKILL_SCALE = W.SKILL_SCALE -- the bar's full width: highest trainer cap of the game (UI/Widgets.lua)
local BOOK_ICON = "Interface\\Icons\\INV_Misc_Book_09"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local SEARCH_ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"
local ARROW_UP, ARROW_DOWN = "Interface\\Buttons\\Arrow-Up-Up", "Interface\\Buttons\\Arrow-Down-Up"
local DOT_ON, DOT_OFF = "Interface\\COMMON\\Indicator-Green", "Interface\\COMMON\\Indicator-Gray"
local GREEN, MUTED, GOLD = "|cff40e040", "|cff9a8f78", "|cffffd100"

-- the recipe list's columns, from the row's right end: who knows it, reagents (from WIDE on), skill
local MAX_REAGENTS = 6
local CRAFT_W, REAG_W, SKILL_W, VALUE_W = 150, MAX_REAGENTS * 18, 44, 110
local R_CRAFT = 4 + CRAFT_W
local R_REAG = R_CRAFT + 8 + REAG_W
local WIDE = 560
local DETAIL_REAGENTS = 8
local TIP_NAMES = 12 -- names in a recipe's tooltip before "+N more"

local function SourceText(src)
  local L = ns.L
  if src == "scan" or src == "self" then return L.SRC_SELF end
  if src == "link" then return L.SRC_LINK end
  if src == "note" then return L.SRC_NOTE end
  return L.SRC_RELAY
end

-- "über UnbrokenGM" for today's data, "vor 3 Tg. · über UnbrokenGM" for older (amber after a week). Second value:
-- the age alone, for a column too narrow for both
local function DataText(prof)
  if prof.src == "note" then return SourceText(prof.src) end
  local days = type(prof.ts) == "number" and math.floor((ns.Now() - prof.ts) / 86400) or nil
  if not days or days <= 0 then return SourceText(prof.src) end
  local age = ns.L.DAYS_AGO:format(days)
  if days > 7 then age = "|cffff9f2e" .. age .. "|r" end
  return age .. ns.L.SEP .. SourceText(prof.src), age
end

-- Items ---------------------------------------------------------------------------------------------

local pendingItems = false -- an item asked for was not loaded yet: the tab looks again a moment later

local function Plain(value, kind)
  if ns.IsSecret(value) or type(value) ~= kind then return nil end
  return value
end

-- name, quality, icon of an item; the name nil while the client has not loaded it (then it is asked for)
local function ItemInfo(id)
  if type(id) ~= "number" then return nil end
  local get = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
  local name, quality, icon
  if get then
    local n, _, q, _, _, _, _, _, _, tex = ns.Try(get, id)
    name, quality, icon = Plain(n, "string"), Plain(q, "number"), Plain(tex, "number") or Plain(tex, "string")
  end
  if not icon then
    local getIcon = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
    local tex = getIcon and ns.Try(getIcon, id)
    icon = Plain(tex, "number") or Plain(tex, "string")
  end
  if not name then
    local request = C_Item and C_Item.RequestLoadItemDataByID
    if request then ns.Try(request, id) end
    pendingItems = true
  end
  return name, quality, icon
end

local function QualityHex(quality)
  local colors = rawget(_G, "ITEM_QUALITY_COLORS")
  local color = colors and quality and colors[quality]
  return color and type(color.hex) == "string" and color.hex or nil
end

-- Icons of recipes: what they make where known; else the recipe spell's icon, unless that is a stand-in
-- (a "W", a blue swirl, the question mark ... different per profession): then the profession's icon.
local KNOWN_PLACEHOLDERS = {
  [136235] = true, [134400] = true,
  ["interface\\icons\\temp"] = true, ["interface\\icons\\inv_misc_questionmark"] = true,
}
local iconCache = {}  -- spellID -> icon as the client gives it (false: none)
local placeholders    -- skillLine -> set of stand-in icons; rebuilt on every refresh

local function RawIcon(spellID)
  if iconCache[spellID] == nil then
    local get = (C_Spell and C_Spell.GetSpellTexture) or rawget(_G, "GetSpellTexture")
    local icon = get and ns.Try(get, spellID)
    iconCache[spellID] = icon or false
  end
  return iconCache[spellID] or nil
end

local function Placeholders()
  if placeholders then return placeholders end
  placeholders = {}
  local guild = ns.GuildData()
  local seen = {}
  for _, record in pairs(guild and guild.members or {}) do
    for skillLine, prof in pairs(record.profs or {}) do
      seen[skillLine] = seen[skillLine] or {}
      for _, spellID in ipairs(prof.recipes or {}) do seen[skillLine][spellID] = true end
    end
  end
  for skillLine, spells in pairs(seen) do
    local icons = {}
    for spellID in pairs(spells) do
      local icon = RawIcon(spellID)
      if icon then icons[#icons + 1] = icon end
    end
    placeholders[skillLine] = ns.Professions.PlaceholderIcons(icons)
  end
  return placeholders
end

local function SpellIcon(spellID, skillLine)
  local made = ns.TradeSkill.RecipeIcon(spellID)
  if made then return made end
  local icon = RawIcon(spellID)
  local key = type(icon) == "string" and icon:lower() or icon
  local standIns = Placeholders()[skillLine]
  if icon and not KNOWN_PLACEHOLDERS[key] and not (standIns and standIns[icon]) then return icon end
  return ns.Professions.ICONS[skillLine] or UNKNOWN_ICON
end

local function InsertRecipeLink(spellID)
  local getLink = (C_Spell and C_Spell.GetSpellLink) or rawget(_G, "GetSpellLink")
  local link = getLink and ns.Try(getLink, spellID)
  local insert = rawget(_G, "ChatEdit_InsertLink") or (ChatFrameUtil and ChatFrameUtil.InsertLink)
  if link and insert then pcall(insert, link) end
end

-- Recipe rows ----------------------------------------------------------------------------------------

-- crafters: online first, the highest skill, then by name
local function SortCrafters(list)
  table.sort(list, function(a, b)
    if a.member.online ~= b.member.online then return a.member.online end
    local ra, rb = a.prof.rank or -1, b.prof.rank or -1
    if ra ~= rb then return ra > rb end
    return a.member.name < b.member.name
  end)
end

-- One row of the database: the index entry (TradeSkill.RecipeIndex), the details, name and skill
local function RowFor(e)
  local d = ns.TradeSkill.RecipeDetail(e.spellID, e.skillLine)
  local skill = e.low
  if d and type(d.l) == "number" and (not skill or d.l < skill) then skill = d.l end
  local name = ns.TradeSkill.RecipeName(e.spellID) or ("#" .. e.spellID)
  SortCrafters(e.crafters)
  return { e = e, d = d, name = name, lower = ns.Names.Lower(name), skill = skill }
end

local function SkillText(row)
  if not row.skill then return MUTED .. "–|r" end
  return tostring(row.skill) -- (learned at this skill or below: the detail says so)
end

local function ReagentText(reagents)
  local parts = {}
  for _, r in ipairs(reagents or {}) do
    local name = ItemInfo(r[1])
    parts[#parts + 1] = r[2] .. "x " .. (name or ("#" .. r[1]))
  end
  return table.concat(parts, ", ")
end

-- the query in the recipe's name, in what it makes or in one of its reagents
local function Matches(row, query)
  if query == "" or row.lower:find(query, 1, true) then return true end
  local d = row.d
  local made = d and d.i and ItemInfo(d.i)
  if made and ns.Names.Lower(made):find(query, 1, true) then return true end
  for _, r in ipairs(d and d.r or {}) do
    local name = ItemInfo(r[1])
    if name and ns.Names.Lower(name):find(query, 1, true) then return true end
  end
  return false
end

local SORTS = {
  name = function(a, b) return a.lower < b.lower end,
  skill = function(a, b) return (a.skill or math.huge) < (b.skill or math.huge) end,
  crafters = function(a, b) return #a.e.crafters < #b.e.crafters end,
  value = function(a, b) return (a.statValue or -1) < (b.statValue or -1) end,
}
local function SortRows(rows, key, desc)
  local less = SORTS[key] or SORTS.skill
  table.sort(rows, function(a, b)
    if less(a, b) then return not desc end
    if less(b, a) then return desc end
    if a.lower ~= b.lower then return a.lower < b.lower end
    return a.e.spellID < b.e.spellID
  end)
end

-- Recipes by slot: what the made item is worn as (head, hands, feet ...), then the rest by item type.
-- { order, label } for a recipe row; the order keeps the slots as in the character window.
local SLOT_GROUPS = {
  INVTYPE_HEAD = { 1, "INVTYPE_HEAD" }, INVTYPE_NECK = { 2, "INVTYPE_NECK" }, INVTYPE_SHOULDER = { 3, "INVTYPE_SHOULDER" },
  INVTYPE_CLOAK = { 4, "INVTYPE_CLOAK" }, INVTYPE_CHEST = { 5, "INVTYPE_CHEST" }, INVTYPE_ROBE = { 5, "INVTYPE_CHEST" },
  INVTYPE_BODY = { 6, "INVTYPE_BODY" }, INVTYPE_TABARD = { 6, "INVTYPE_BODY" }, INVTYPE_WRIST = { 7, "INVTYPE_WRIST" },
  INVTYPE_HAND = { 8, "INVTYPE_HAND" }, INVTYPE_WAIST = { 9, "INVTYPE_WAIST" }, INVTYPE_LEGS = { 10, "INVTYPE_LEGS" },
  INVTYPE_FEET = { 11, "INVTYPE_FEET" }, INVTYPE_FINGER = { 12, "INVTYPE_FINGER" }, INVTYPE_TRINKET = { 13, "INVTYPE_TRINKET" },
  INVTYPE_WEAPON = { 14, "WEAPON" }, INVTYPE_2HWEAPON = { 14, "WEAPON" }, INVTYPE_WEAPONMAINHAND = { 14, "WEAPON" },
  INVTYPE_WEAPONOFFHAND = { 14, "WEAPON" }, INVTYPE_SHIELD = { 15, "INVTYPE_SHIELD" }, INVTYPE_HOLDABLE = { 15, "INVTYPE_HOLDABLE" },
  INVTYPE_RANGED = { 16, "INVTYPE_RANGED" }, INVTYPE_RANGEDRIGHT = { 16, "INVTYPE_RANGED" }, INVTYPE_THROWN = { 16, "INVTYPE_RANGED" },
  INVTYPE_AMMO = { 17, "INVTYPE_AMMO" }, INVTYPE_BAG = { 18, "INVTYPE_BAG" }, INVTYPE_QUIVER = { 18, "INVTYPE_BAG" },
}
local function GlobalText(key, fallback)
  local text = rawget(_G, key)
  return type(text) == "string" and text ~= "" and text or fallback
end
-- Enchants make no item: the slot is in their name ("Enchant Boots - Agility", "Stiefel verzaubern -
-- Beweglichkeit"). Words of the name (English, German) and the slot; the first found wins.
local ENCHANT_SLOTS = {
  { "2h", "INVTYPE_2HWEAPON" }, { "zweihand", "INVTYPE_2HWEAPON" },
  { "boots", "INVTYPE_FEET" }, { "stiefel", "INVTYPE_FEET" },
  { "bracer", "INVTYPE_WRIST" }, { "armschiene", "INVTYPE_WRIST" },
  { "gloves", "INVTYPE_HAND" }, { "handschuh", "INVTYPE_HAND" },
  { "chest", "INVTYPE_CHEST" }, { "brust", "INVTYPE_CHEST" },
  { "cloak", "INVTYPE_CLOAK" }, { "umhang", "INVTYPE_CLOAK" },
  { "shield", "INVTYPE_SHIELD" }, { "schild", "INVTYPE_SHIELD" },
  { "weapon", "INVTYPE_WEAPON" }, { "waffe", "INVTYPE_WEAPON" },
}
local function EnchantSlot(row)
  local name = row.lower or (type(row.name) == "string" and row.name:lower())
  if type(name) ~= "string" or not (name:find("enchant", 1, true) or name:find("verzauber", 1, true)) then return nil end
  for _, pair in ipairs(ENCHANT_SLOTS) do
    if name:find(pair[1], 1, true) then
      if pair[2] == "INVTYPE_2HWEAPON" then return 14.5, GlobalText("INVTYPE_2HWEAPON", "Two-Hand") end
      local slot = SLOT_GROUPS[pair[2]]
      return slot[1], GlobalText(slot[2], slot[2])
    end
  end
  return nil
end
-- Food, potions and elixirs: grouped by the stat they give ("Well Fed: +10 Agility and Spirit"), read from
-- the description of the item's use spell (the client's language; English and German words as fallback).
-- Orders from 200 on mark stat groups (the menu then says "stat" instead of "slot").
local STATS = {
  { 1, "SPELL_STAT1_NAME", { "strength", "stärke" } },
  { 2, "SPELL_STAT2_NAME", { "agility", "beweglichkeit" } },
  { 3, "SPELL_STAT3_NAME", { "stamina", "ausdauer" } },
  { 4, "SPELL_STAT4_NAME", { "intellect", "intelligenz" } },
  { 5, "SPELL_STAT5_NAME", { "spirit", "willenskraft" } },
  { 6, "RDB_STAT_AP", { "attack power", "angriffskraft" } },
  { 7, "RDB_STAT_SPELL", { "spell damage", "damage done by", "zauberschaden", "schaden, den" } },
  { 8, "RDB_STAT_HEAL", { "healing done", "healing spells", "heilzauber", "heilung durch" } },
  { 9, "RDB_STAT_MANA", { "mana every 5", "mana per 5", "mana alle 5" } },
}
local function SpellText(id)
  local GetItemSpell = (C_Item and rawget(C_Item, "GetItemSpell")) or rawget(_G, "GetItemSpell")
  if not GetItemSpell then return nil end
  local ok, _, spellID = pcall(GetItemSpell, id)
  if not ok or type(spellID) ~= "number" then return nil end
  local describe = (C_Spell and rawget(C_Spell, "GetSpellDescription")) or rawget(_G, "GetSpellDescription")
  local okD, text = pcall(describe, spellID)
  if okD and type(text) == "string" and text ~= "" then return text:lower() end
  -- not loaded yet: asked for, the group comes at the next refresh
  local request = C_Spell and rawget(C_Spell, "RequestLoadSpellData")
  if request then pcall(request, spellID) end
  return false
end
-- The amount of a stat named at text[at..stop]: the number right before it ("gain 20 Strength", "+10
-- Agility") or the one after "by" / "um" behind it ("increases your Agility by 25", "Beweglichkeit 1 Std.
-- lang um 25", "healing done by spells by up to 30")
local function StatAmount(text, at, stop)
  local before = text:sub(math.max(1, at - 12), at - 1):match("(%d+)%s*$")
  if before then return tonumber(before) end
  local after = text:sub(stop + 1, stop + 45)
  local value = after:match("^.-by%s+[^%d]-(%d+)") or after:match("^.-%sum%s+[^%d]-(%d+)")
  return tonumber(value)
end
-- order, label of the stat group of consumable id, then the amounts ("+20 Stärke") and the largest for
-- sorting; nil for none; false while its text is not loaded
local function StatGroup(id)
  local text = SpellText(id)
  if text == nil or text == false then return text end
  local found, names, amounts, first, most = {}, {}, {}, nil, nil
  for _, stat in ipairs(STATS) do
    local words = { unpack(stat[3]) }
    local name = rawget(_G, stat[2])
    if type(name) == "string" and name ~= "" then words[#words + 1] = name:lower() else name = ns.L[stat[2]] end
    for _, word in ipairs(words) do
      local at, stop = text:find(word, 1, true)
      if at and not found[stat[1]] then
        found[stat[1]] = true
        names[#names + 1] = name or stat[3][1]
        first = first or stat[1]
        local amount = StatAmount(text, at, stop)
        if amount then
          amounts[#amounts + 1] = { amount, name or stat[3][1] }
          most = math.max(most or 0, amount)
        end
      end
    end
  end
  if not first then return 290, ns.L.RDB_STAT_NONE end
  -- one stat: "+20 Stärke"; more: shortened, "+20 Stä +20 Wil"
  local parts = {}
  for _, a in ipairs(amounts) do
    local label = a[2]
    if #amounts > 1 then
      local chars = {}
      for char in label:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars + 1] = char
        if #chars == 3 then break end
      end
      label = table.concat(chars)
    end
    parts[#parts + 1] = "+" .. a[1] .. " " .. label
  end
  return 200 + first * 10 + #names, table.concat(names, " + "), table.concat(parts, " "), most
end
local function SlotGroupOf(row)
  local id = row.d and row.d.i
  if type(id) ~= "number" then
    local order, label = EnchantSlot(row)
    if order then return order, label end
    return 100, ns.L.RDB_GROUP_OTHER
  end
  local instant = (C_Item and rawget(C_Item, "GetItemInfoInstant")) or rawget(_G, "GetItemInfoInstant")
  local ok, itemType, equipLoc, classID = false, nil, nil, nil
  if instant then
    local result = { pcall(instant, id) }
    ok, itemType, equipLoc, classID = result[1], result[3], result[5], result[7]
  end
  if not ok then return 100, ns.L.RDB_GROUP_OTHER end
  local slot = type(equipLoc) == "string" and SLOT_GROUPS[equipLoc]
  if slot then return slot[1], GlobalText(slot[2], slot[2]) end
  -- food, potions, elixirs: by stat (false: the text is not loaded yet, asked again next time)
  if classID == 0 then
    local order, label, amount, most = StatGroup(id)
    if order == false then
      pendingItems = true -- (the tab looks again a moment later)
      return 290, ns.L.RDB_STAT_NONE, true
    end
    if order then return order, label, nil, amount, most end
  end
  if type(itemType) == "string" and itemType ~= "" then return 50, itemType end
  return 100, ns.L.RDB_GROUP_OTHER
end
local function SlotGroup(row)
  if not row.slotLabel then
    local order, label, again, amount, most = SlotGroupOf(row)
    if again then return order, label end
    row.slotOrder, row.slotLabel = order, label
    row.statText, row.statValue = amount ~= "" and amount or nil, most
  end
  return row.slotOrder, row.slotLabel
end

-- The groups closed by a click on their heading (by name, kept over sessions)
local function Closed()
  local settings = ns.Settings()
  if type(settings.recipeClosed) ~= "table" then settings.recipeClosed = {} end
  return settings.recipeClosed
end

-- The rows with a heading before each slot (kept in their order within it), the rows of a closed group
-- left out; none with a single group. Also the groups: { { order, label, count }, ... }
local function Grouped(rows)
  local groups, byLabel = {}, {}
  for _, row in ipairs(rows) do
    local order, label = SlotGroup(row)
    local group = byLabel[label]
    if not group then
      group = { order = order, label = label, rows = {}, first = #groups }
      byLabel[label] = group
      groups[#groups + 1] = group
    end
    group.rows[#group.rows + 1] = row
  end
  table.sort(groups, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.label < b.label
  end)
  if #groups < 2 then return rows, groups end
  local closed = Closed()
  local out = {}
  for _, group in ipairs(groups) do
    out[#out + 1] = { header = group.label, count = #group.rows, closed = closed[group.label] == true }
    if not closed[group.label] then
      for _, row in ipairs(group.rows) do out[#out + 1] = row end
    end
  end
  return out, groups
end

local function RecipeTooltip(owner, row, anchor)
  local L = ns.L
  local e, d = row.e, row.d
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  if d and d.i then
    GameTooltip:SetHyperlink("item:" .. d.i)
  elseif not pcall(GameTooltip.SetSpellByID, GameTooltip, e.spellID) then
    GameTooltip:SetText(row.name)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(ns.TradeSkill.Name(e.skillLine) .. (row.skill and (ns.L.SEP .. L.RDB_SKILL .. ": " .. SkillText(row)) or ""),
    1, 0.82, 0)
  if d and d.r and #d.r > 0 then GameTooltip:AddLine(L.RDB_REAGENTS .. ": " .. ReagentText(d.r), 1, 1, 1, true) end
  if #e.crafters > 0 then
    GameTooltip:AddLine(L.RDB_KNOWN_BY:format(#e.crafters), 1, 0.82, 0)
    for i, c in ipairs(e.crafters) do
      if i > TIP_NAMES then
        GameTooltip:AddLine(L.FAMILY_MORE:format(#e.crafters - TIP_NAMES), 0.6, 0.6, 0.6)
        break
      end
      GameTooltip:AddLine(W.ClassName(c.member.name, c.member.classFile)
        .. (c.member.online and ("  |cff4ce64c" .. L.ONLINE .. "|r") or ""))
    end
  else
    GameTooltip:AddLine(L.RDB_NOBODY, 0.6, 0.6, 0.6, true)
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(L.RDB_ROW_HINT, 0.6, 0.6, 0.6, true)
  GameTooltip:Show()
end

-- Professions -----------------------------------------------------------------------------------------

-- One entry per profession somebody has: its members (online first, skill desc, name), the numbers for
-- the rail and how many recipes of it the guild knows
local function Groups(index)
  local guild = ns.GuildData()
  local groups = {}
  if not guild then return groups end
  for _, skillLine in ipairs(ns.Professions.ORDER) do
    local members, online, best, books = {}, 0, nil, 0
    for key, record in pairs(guild.members) do
      local prof = record.profs and record.profs[skillLine]
      local m = prof and ns.Roster.Find(key)
      if m then
        members[#members + 1] = { member = m, prof = prof }
        if m.online then online = online + 1 end
        if prof.rank and (not best or prof.rank > best) then best = prof.rank end
        if prof.recipes and #prof.recipes > 0 then books = books + 1 end
      end
    end
    local recipes = 0
    for _, e in pairs(index[skillLine] or {}) do
      if not e.missing then recipes = recipes + 1 end
    end
    if #members > 0 then
      SortCrafters(members)
      groups[#groups + 1] = { skillLine = skillLine, members = members, online = online, best = best, books = books,
        recipes = recipes }
    end
  end
  return groups
end

local dotTextures
local function Dot(parent)
  if dotTextures == nil then dotTextures = W.TextureExists(DOT_ON) and W.TextureExists(DOT_OFF) end
  local dot = parent:CreateTexture(nil, "ARTWORK")
  dot:SetSize(12, 12)
  function dot:SetOnline(on)
    if dotTextures then
      self:SetTexture(on and DOT_ON or DOT_OFF)
    else -- small square in the client's online green / grey
      self:SetSize(6, 6)
      if on then self:SetColorTexture(0.25, 0.88, 0.25, 1) else self:SetColorTexture(0.4, 0.4, 0.4, 1) end
    end
    self:SetAlpha(on and 1 or 0.6)
  end
  return dot
end

local function Build(panel)
  local L = ns.L
  local view = { query = "", recipeQuery = "", filter = "all", skill = nil, memberKey = nil,
    mode = "recipes", dbQuery = "", show = "all", category = nil, sort = "skill", desc = false, recipeID = nil,
    retries = 0, wide = true }

  -- Menu for a member's profession: whisper, invite, their recipes in the members view
  -- the item a recipe row makes (its detail), nil when unknown or not an item
  local function MadeItem(row)
    local d = row and (row.d or ns.TradeSkill.RecipeDetail(row.e.spellID, row.e.skillLine))
    return type(d) == "table" and tonumber(d.i) or nil
  end

  -- "Order in the marketplace": the item in the marketplace's "Looking for", ready to send
  local function OrderEntry(row, crafter)
    local itemID = MadeItem(row)
    if not (itemID and ns.UI.Market and ns.UI.Market.Order) then return nil end
    return { text = "|cffff9933" .. L.MK_ORDER_ITEM .. "|r", onClick = function()
      ns.UI.Market.Order(itemID, row.name, crafter and L.MK_ORDER_FROM:format(ns.DisplayName(crafter.name) or crafter.name) or nil)
    end }
  end

  local function ProfessionMenu(anchor, m, skillLine, fromRecipes, row)
    local items = {
      { text = W.ClassName(m.name, m.classFile) .. ns.L.SEP .. ns.TradeSkill.Name(skillLine), isTitle = true },
      { text = L.WHISPER, disabled = not m.online, onClick = function() UI.Whisper(m.fullName) end },
      { text = L.GROUP_INVITE, disabled = not m.online, onClick = function() ns.Roster.GroupInvite(m) end },
    }
    local order = row and OrderEntry(row, m)
    if order then items[#items + 1] = order end
    if fromRecipes then
      items[#items + 1] = { text = L.RDB_SHOW_BOOK, onClick = function()
        view.mode, view.skill, view.memberKey, view.recipeQuery = "members", skillLine, m.key, ""
        view.BookSearch:SetText("")
        if view.query ~= "" then view.Search:SetText("") else view:Refresh() end
      end }
    end
    W.OpenMenu(anchor, items, 230)
  end

  -- every crafter of a recipe, a click whispers them
  local function CraftersMenu(anchor, row)
    local items = { { text = row.name, isTitle = true } }
    local order = OrderEntry(row)
    if order then items[#items + 1] = order end
    for _, c in ipairs(row.e.crafters) do
      local m = c.member
      items[#items + 1] = {
        text = W.ClassName(m.name, m.classFile) .. (m.online and ("  |cff4ce64c" .. L.ONLINE .. "|r") or ""),
        disabled = not m.online,
        onClick = function() UI.Whisper(m.fullName) end,
      }
    end
    if #row.e.crafters == 0 then items[#items + 1] = { text = L.RDB_NOBODY, disabled = true } end
    W.OpenMenu(anchor, items, 220)
  end

  -- top row: search over every profession, hint ---------------------------------------------------------
  local page = W.Page(panel)
  panel = page.Body
  local search = page:Left(W.EditBox(page.Bar, W.SEARCH_W), 6)
  search.Hint = W.Text(search, "GameFontDisableSmall", L.SEARCH_RECIPES)
  search.Hint:SetPoint("LEFT", 2, 0)
  search.Hint:SetPoint("RIGHT", -2, 0)
  search.Hint:SetWordWrap(false)
  search:SetScript("OnTextChanged", function(self)
    view.query = self:GetText() or ""
    self.Hint:SetShown(view.query == "")
    view:Refresh()
  end)
  search:SetScript("OnEnterPressed", search.ClearFocus)
  -- shift-clicking an item or recipe link fills the search that has the focus
  if rawget(_G, "ChatEdit_InsertLink") then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
      if type(link) ~= "string" then return end
      if search:IsVisible() and search:HasFocus() then search:SetText(link) end
      if view.Filter and view.Filter:IsVisible() and view.Filter:HasFocus() then view.Filter:SetText(link) end
    end)
  end
  view.Search = search
  -- UI.ShowInProfessions: the recipe search over every profession, filled from elsewhere (the marketplace)
  UI.ProfessionsSearch = function(text)
    search:SetText(text or "")
    search:ClearFocus()
  end
  view.Info = page:Fill(W.Text(page.Bar, "GameFontDisableSmall"))

  -- rail: one row per profession ------------------------------------------------------------------------
  local rail = W.Box(panel)
  rail:SetPoint("TOPLEFT", 0, 0)
  rail:SetPoint("BOTTOMLEFT", 0, 0)
  rail:SetWidth(RAIL_W)
  view.Rail = W.ScrollList(rail, RAIL_ROW, function(row)
    row:EnableMouse(true)
    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(1, 0.82, 0, 0.16)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.08)
    row.Icon = W.Icon(row, 30)
    row.Icon.Border:SetPoint("LEFT", 6, 0)
    row.Name = W.Text(row, "GameFontHighlight")
    row.Name:SetPoint("TOPLEFT", 46, -7)
    row.Name:SetPoint("RIGHT", -50, 0)
    row.Name:SetWordWrap(false)
    row.Counts = W.Text(row, "GameFontDisableSmall")
    row.Counts:SetPoint("TOPLEFT", row.Name, "BOTTOMLEFT", 0, -3)
    row.Counts:SetPoint("RIGHT", -50, 0)
    row.Counts:SetWordWrap(false)
    row.Best = W.Text(row, "GameFontDisableSmall")
    row.Best:SetPoint("RIGHT", -6, 0)
    row.Best:SetJustifyH("RIGHT")
    row:SetScript("OnEnter", function(self)
      local group = self.group
      if not group then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(ns.TradeSkill.Name(group.skillLine))
      GameTooltip:AddLine(L.RDB_RECIPES_N:format(group.recipes), 1, 1, 1)
      if group.best then GameTooltip:AddLine(L.COL_SKILL .. ": " .. group.best, 1, 1, 1) end
      local bySpec, order = {}, {}
      for _, e in ipairs(group.members) do
        local name = UI.SpecName(e.prof)
        if name then
          if not bySpec[name] then
            bySpec[name] = {}
            order[#order + 1] = name
          end
          table.insert(bySpec[name], W.ClassName(e.member.name, e.member.classFile))
        end
      end
      if #order > 0 then
        table.sort(order)
        GameTooltip:AddLine(L.SPECS_TITLE, 1, 0.82, 0)
        for _, name in ipairs(order) do
          GameTooltip:AddLine(name .. ": |cffffffff" .. table.concat(bySpec[name], ", ") .. "|r", 0.85, 0.78, 0.63, true)
        end
      end
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self)
      if not self.group then return end
      if self.group.skillLine ~= view.skill then
        view.memberKey, view.recipeID, view.category = nil, nil, nil
      end
      view.skill, view.recipeQuery, view.dbQuery = self.group.skillLine, "", ""
      view.BookSearch:SetText("")
      view.Filter:SetText("")
      if view.query ~= "" then view.Search:SetText("") else view:Refresh() end
    end)
  end, function(row, group)
    row.group = group
    local selected = view.query == "" and group.skillLine == view.skill
    row.Selected:SetShown(selected)
    row.Icon:SetTexture(ns.Professions.ICONS[group.skillLine])
    row.Name:SetText(ns.TradeSkill.Name(group.skillLine))
    if selected then row.Name:SetTextColor(1, 0.82, 0) else row.Name:SetTextColor(1, 1, 1) end
    row.Counts:SetText(#group.members .. "  " .. GREEN .. L.ONLINE_N:format(group.online) .. "|r")
    row.Best:SetText(group.recipes > 0 and ("|T" .. BOOK_ICON .. ":12|t " .. group.recipes) or "")
  end)
  view.Rail:Place(4, -4, -4, 4)

  -- the box in the middle -------------------------------------------------------------------------------
  local main = W.Box(panel)
  main:SetPoint("TOPLEFT", rail, "TOPRIGHT", W.GAP, 0)
  view.MainBox = main
  local header = ns.CreateFrame("Frame", nil, main)
  header:SetPoint("TOPLEFT", 8, -8)
  header:SetPoint("RIGHT", -8, 0)
  header:SetHeight(40)
  header.Icon = W.Icon(header, 36)
  header.Icon.Border:SetPoint("LEFT", 2, 0)
  header.Title = W.Text(header, "GameFontNormalLarge")
  header.Title:SetPoint("TOPLEFT", 48, -2)
  header.Counts = W.Text(header, "GameFontHighlightSmall")
  header.Counts:SetPoint("TOPLEFT", header.Title, "BOTTOMLEFT", 0, -4)
  header.Counts:SetWordWrap(false)
  header.Mode = W.Segmented(header, {
    { value = "recipes", text = L.RDB_MODE_RECIPES }, { value = "members", text = L.RDB_MODE_MEMBERS },
  }, function(value)
    view.mode = value
    view:Refresh()
  end)
  header.Mode:SetPoint("RIGHT", 0, 0)
  header.Counts:SetPoint("RIGHT", header.Mode, "LEFT", -8, 0)
  view.Header = header

  -- filter row: the recipes' filters or the members' ------------------------------------------------------
  local filterRow = ns.CreateFrame("Frame", nil, main)
  filterRow:SetPoint("TOPLEFT", 8, -54)
  filterRow:SetPoint("RIGHT", -8, 0)
  filterRow:SetHeight(22)
  view.FilterRow = filterRow

  local filter = W.EditBox(filterRow, 170)
  filter:SetPoint("LEFT", 6, 0)
  filter.Hint = W.Text(filter, "GameFontDisableSmall", L.RDB_FILTER)
  filter.Hint:SetPoint("LEFT", 2, 0)
  filter.Hint:SetPoint("RIGHT", -2, 0)
  filter.Hint:SetWordWrap(false)
  filter:SetScript("OnTextChanged", function(self)
    view.dbQuery = self:GetText() or ""
    self.Hint:SetShown(view.dbQuery == "")
    if view.group and view.mode == "recipes" and not view.searching then view:RenderRecipes(view.group) end
  end)
  view.Filter = filter

  view.Category = W.MenuButton(filterRow, L.RDB_CAT_ALL, function()
    local items = { { text = L.RDB_CAT_ALL, checked = view.category == nil, onClick = function()
      view.category = nil
      view:Refresh()
    end } }
    for _, name in ipairs(view.categories or {}) do
      items[#items + 1] = { text = name, checked = view.category == name, onClick = function()
        view.category = name
        view:Refresh()
      end }
    end
    return items
  end, 120, 170)
  view.Category:SetPoint("LEFT", filter, "RIGHT", 8, 0)

  -- the slot (the groups of the list): all, or one
  view.Slot = W.MenuButton(filterRow, L.RDB_SLOT_ALL, function()
    local items = { { text = view.byStat and L.RDB_STAT_ALL or L.RDB_SLOT_ALL, checked = view.slot == nil, onClick = function()
      view.slot = nil
      view:Refresh()
    end } }
    for _, g in ipairs(view.slots or {}) do
      items[#items + 1] = { text = g.label .. "  |cff999999" .. #g.rows .. "|r", checked = view.slot == g.label, onClick = function()
        view.slot = g.label
        view:Refresh()
      end }
    end
    return items
  end, 120, 170)
  view.Slot:SetPoint("LEFT", view.Category, "RIGHT", 8, 0)

  view.Show = W.Segmented(filterRow, {
    { value = "all", text = L.RDB_SHOW_ALL }, { value = "online", text = L.RDB_SHOW_ONLINE },
    { value = "missing", text = L.RDB_SHOW_MISSING },
  }, function(value)
    view.show = value
    view:Refresh()
  end)
  view.Show:SetPoint("RIGHT", 0, 0)
  W.Tooltip(view.Show.buttons[3], L.RDB_SHOW_MISSING, L.RDB_SHOW_MISSING_TIP)

  view.MemberFilter = W.Segmented(filterRow, {
    { value = "all", text = L.ALL }, { value = "online", text = L.FILTER_ONLINE }, { value = "book", text = L.FILTER_BOOKS },
  }, function(value)
    view.filter = value
    view:Refresh()
  end)
  view.MemberFilter:SetPoint("LEFT", 0, 0)

  -- headings: the recipes' (click: sort) and the members' --------------------------------------------------
  local columns = ns.CreateFrame("Frame", nil, main)
  columns:SetPoint("TOPLEFT", 4, -82)
  columns:SetPoint("RIGHT", -4, 0) -- as wide as the list without its bar (W.ScrollList Place)
  columns:SetHeight(16)
  local line = columns:CreateTexture(nil, "ARTWORK")
  line:SetPoint("BOTTOMLEFT", 0, -2)
  line:SetPoint("BOTTOMRIGHT", 0, -2)
  line:SetHeight(1)
  line:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.3)
  view.Columns = columns

  local sortHeads = {}
  local function SortHead(text, key)
    local head = ns.CreateFrame("Button", nil, columns)
    head:SetHeight(16)
    head.Label = W.Text(head, "GameFontDisableSmall", text)
    head.Label:SetPoint("LEFT", 0, 0)
    head.Arrow = head:CreateTexture(nil, "ARTWORK")
    head.Arrow:SetSize(10, 10)
    head.Arrow:SetPoint("LEFT", head.Label, "RIGHT", 2, 0)
    head:SetWidth((head.Label:GetStringWidth() or 40) + 14)
    head.key = key
    head:SetScript("OnClick", function()
      if view.sort == key then view.desc = not view.desc else view.sort, view.desc = key, key == "crafters" or key == "value" end
      view:Refresh()
    end)
    head:SetScript("OnEnter", function(self) self.Label:SetTextColor(1, 1, 1) end)
    head:SetScript("OnLeave", function(self) view:MarkSort() end)
    sortHeads[#sortHeads + 1] = head
    return head
  end
  local recipeHeads = {
    name = SortHead(L.RDB_COL_RECIPE, "name"),
    skill = SortHead(L.RDB_COL_SKILL, "skill"),
    crafters = SortHead(L.RDB_COL_CRAFTERS, "crafters"),
    value = SortHead(L.RDB_COL_VALUE, "value"), -- (food, potions: what the stat amounts to)
  }
  recipeHeads.reagents = W.Text(columns, "GameFontDisableSmall", L.RDB_COL_REAGENTS)
  recipeHeads.name:SetPoint("LEFT", 26, 0)
  recipeHeads.crafters:SetPoint("LEFT", columns, "RIGHT", -R_CRAFT, 0)

  function view:MarkSort()
    for _, head in ipairs(sortHeads) do
      local on = head.key == self.sort
      if on then head.Label:SetTextColor(1, 0.82, 0) else head.Label:SetTextColor(0.6, 0.6, 0.6) end
      head.Arrow:SetShown(on and W.TextureExists(ARROW_UP))
      head.Arrow:SetTexture(self.desc and ARROW_DOWN or ARROW_UP)
    end
  end

  -- the skill heading and the reagents column follow the room there is; the value column is there only
  -- while the groups are stats
  function view:PlaceHeadings()
    local skillRight = self.wide and R_REAG or R_CRAFT
    recipeHeads.skill:ClearAllPoints()
    recipeHeads.skill:SetPoint("RIGHT", columns, "RIGHT", -(skillRight + 8), 0)
    recipeHeads.value:ClearAllPoints()
    recipeHeads.value:SetPoint("LEFT", columns, "RIGHT", -(skillRight + 8 + SKILL_W + 6 + VALUE_W), 0)
    recipeHeads.value:SetShown(self.byStat == true and self.listing == "recipes")
    recipeHeads.reagents:ClearAllPoints()
    recipeHeads.reagents:SetPoint("LEFT", columns, "RIGHT", -R_REAG, 0)
    recipeHeads.reagents:SetShown(self.wide and self.listing == "recipes")
  end

  local NAME_X, SKILL_X, RECIPES_X, DATA_X = 22, 182, 404, 456
  local memberHeads = {}
  for _, col in ipairs({ { L.COL_MEMBER, NAME_X }, { L.COL_SKILL, SKILL_X }, { L.COL_RECIPES, RECIPES_X }, { L.COL_DATA, DATA_X } }) do
    local label = W.Text(columns, "GameFontDisableSmall", col[1])
    label:SetPoint("LEFT", col[2], 0)
    memberHeads[#memberHeads + 1] = { label = label, x = col[2] }
  end
  local function ShowHeadings(listing)
    view.listing = listing
    for _, head in pairs(recipeHeads) do head:SetShown(listing == "recipes") end
    local width = columns:GetWidth() or 0
    for _, entry in ipairs(memberHeads) do
      entry.label:SetShown(listing == "members" and (width <= 1 or entry.x + (entry.label:GetStringWidth() or 0) <= width))
    end
    view:PlaceHeadings()
  end

  -- the recipe database ------------------------------------------------------------------------------------
  local function PlaceRecipeRow(row, wide, byStat)
    row.wide, row.byStat = wide, byStat
    local skillRight = wide and R_REAG or R_CRAFT
    row.Skill:ClearAllPoints()
    row.Skill:SetPoint("RIGHT", row, "RIGHT", -(skillRight + 8), 0)
    row.Value:ClearAllPoints()
    row.Value:SetPoint("RIGHT", row, "RIGHT", -(skillRight + 8 + SKILL_W + 6), 0)
    row.Name:ClearAllPoints()
    row.Name:SetPoint("LEFT", 28, 0)
    row.Name:SetPoint("RIGHT", row, "RIGHT", -(skillRight + 8 + SKILL_W + 6 + (byStat and VALUE_W + 6 or 0)), 0)
  end

  view.DB = W.ScrollList(main, DB_ROW, function(row)
    row:EnableMouse(true)
    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(1, 0.82, 0, 0.18)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.08)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(18, 18)
    row.Icon:SetPoint("LEFT", 4, 0)
    row.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.Badge = row:CreateTexture(nil, "OVERLAY")
    row.Badge:SetSize(10, 10)
    row.Badge:SetPoint("BOTTOMRIGHT", row.Icon, "BOTTOMRIGHT", 3, -2)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetWordWrap(false)
    row.Skill = W.Text(row, "GameFontHighlightSmall")
    row.Skill:SetWidth(SKILL_W)
    row.Skill:SetJustifyH("RIGHT")
    row.Value = W.Text(row, "GameFontHighlightSmall")
    row.Value:SetWidth(VALUE_W)
    row.Value:SetJustifyH("LEFT")
    row.Value:SetWordWrap(false)
    row.Reagents = {}
    for k = 1, MAX_REAGENTS do
      local icon = row:CreateTexture(nil, "ARTWORK")
      icon:SetSize(16, 16)
      icon:SetPoint("LEFT", row, "RIGHT", -R_REAG + (k - 1) * 18, 0)
      icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      icon.Count = W.Text(row, "NumberFontNormalSmall")
      icon.Count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -1)
      row.Reagents[k] = icon
    end
    row.Dot = Dot(row)
    row.Dot:SetPoint("LEFT", row, "RIGHT", -R_CRAFT, 0)
    row.Crafters = W.Text(row, "GameFontHighlightSmall")
    row.Crafters:SetPoint("LEFT", row, "RIGHT", -R_CRAFT + 15, 0)
    row.Crafters:SetPoint("RIGHT", -4, 0)
    row.Crafters:SetWordWrap(false)
    PlaceRecipeRow(row, true, false)
    row:SetScript("OnEnter", function(self)
      if self.item then
        RecipeTooltip(self, self.item)
      elseif self.header then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.header)
        GameTooltip:AddLine(L.RDB_GROUP_TIP, 1, 1, 1, true)
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
      local item = self.item
      if not item then
        -- a group heading: open or close it; right-click: all at once
        local label = self.header
        if not label then return end
        local closed = Closed()
        if button == "RightButton" then
          W.OpenMenu(self, {
            { text = L.RDB_GROUPS_OPEN, onClick = function()
              for _, g in ipairs(view.slots or {}) do closed[g.label] = nil end
              view:Refresh()
            end },
            { text = L.RDB_GROUPS_CLOSE, onClick = function()
              for _, g in ipairs(view.slots or {}) do closed[g.label] = true end
              view:Refresh()
            end },
          }, 180)
        else
          closed[label] = not closed[label] or nil
          view:Refresh()
        end
        return
      end
      if IsShiftKeyDown() then
        InsertRecipeLink(item.e.spellID)
      elseif button == "RightButton" then
        CraftersMenu(self, item)
      else
        view.recipeID = item.e.spellID
        view.DB:SetItems(view.DB.items)
        view:RenderDetail(item)
      end
    end)
  end, function(row, item)
    -- a slot heading: its name and count, nothing to click
    local isHeader = item.header ~= nil
    for _, part in ipairs({ row.Icon, row.Skill, row.Crafters }) do part:SetShown(not isHeader) end
    row.Value:SetShown(not isHeader and view.byStat == true)
    row.header = item.header
    if isHeader then
      row.item = nil
      row.Selected:Hide()
      row.Badge:Hide()
      row.Dot:Hide()
      for _, icon in ipairs(row.Reagents) do icon:Hide(); icon.Count:Hide() end
      local sign = item.closed and "Interface\Buttons\UI-PlusButton-Up" or "Interface\Buttons\UI-MinusButton-Up"
      row.Name:SetText("|T" .. sign .. ":14:14|t |cffffd100" .. item.header .. "|r  " .. MUTED .. item.count .. "|r")
      return
    end
    row.item = item
    if row.wide ~= view.wide or row.byStat ~= (view.byStat == true) then PlaceRecipeRow(row, view.wide, view.byStat == true) end
    local e, d = item.e, item.d
    row.Selected:SetShown(e.spellID == view.recipeID)
    local made, quality, madeIcon
    if d and d.i then made, quality, madeIcon = ItemInfo(d.i) end
    row.Icon:SetTexture(madeIcon or SpellIcon(e.spellID, e.skillLine))
    row.Icon:SetDesaturated(e.missing == true)
    row.Badge:SetShown(view.searching == true)
    row.Badge:SetTexture(ns.Professions.ICONS[e.skillLine])
    local hex = QualityHex(quality)
    row.Name:SetText((hex or "") .. item.name .. (hex and "|r" or ""))
    if not hex then
      if e.missing then row.Name:SetTextColor(0.6, 0.6, 0.6) else row.Name:SetTextColor(0.85, 0.78, 0.63) end
    end
    row.Skill:SetText(SkillText(item))
    row.Value:SetText(item.statText and ("|cff66ff66" .. item.statText .. "|r") or (MUTED .. "–|r"))
    local reagents = d and d.r or {}
    for k, icon in ipairs(row.Reagents) do
      local r = view.wide and reagents[k]
      if r then
        local _, _, tex = ItemInfo(r[1])
        icon:SetTexture(tex or UNKNOWN_ICON)
        icon.Count:SetText(r[2] > 1 and r[2] or "")
        icon:Show()
        icon.Count:Show()
      else
        icon:Hide()
        icon.Count:Hide()
      end
    end
    local first = e.crafters[1]
    row.Dot:SetShown(first ~= nil)
    if first then
      row.Dot:SetOnline(e.online > 0)
      local more = #e.crafters - 1
      local name = W.ClassName(first.member.name, first.member.classFile)
      row.Crafters:SetText(more > 0 and (name .. MUTED .. "  +" .. more .. "|r") or name)
    else
      row.Crafters:SetText(MUTED .. "–|r")
    end
  end)

  -- members of the selected profession ----------------------------------------------------------------------
  view.Members = W.ScrollList(main, MEMBER_ROW, function(row)
    row:EnableMouse(true)
    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetColorTexture(1, 0.82, 0, 0.18)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.08)
    row.Dot = Dot(row)
    row.Dot:SetPoint("LEFT", 6, 0)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", NAME_X, 0)
    row.Name:SetWidth(SKILL_X - NAME_X - 6)
    row.Name:SetWordWrap(false)
    row.Skill = W.Text(row, "GameFontHighlightSmall")
    -- as wide as its text, ending where the bar begins: with a fixed width "278/300" broke into two
    -- lines at some window sizes (seen in game 2026-11-13)
    row.Skill:SetPoint("RIGHT", row, "LEFT", SKILL_X + 52, 0)
    row.Skill:SetJustifyH("RIGHT")
    row.Skill:SetWordWrap(false)
    row.Bar = W.SkillBar(row, BAR_W)
    row.Bar:SetPoint("LEFT", SKILL_X + 58, 0)
    row.Trainer = W.Text(row, "GameFontNormalSmall", L.TRAINER)
    row.Trainer:SetPoint("LEFT", row.Bar, "RIGHT", 5, 0)
    row.Book = row:CreateTexture(nil, "ARTWORK")
    row.Book:SetSize(13, 13)
    row.Book:SetPoint("LEFT", RECIPES_X, 0)
    row.Book:SetTexture(BOOK_ICON)
    row.Book:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.Recipes = W.Text(row, "GameFontNormalSmall")
    row.Recipes:SetPoint("LEFT", RECIPES_X + 17, 0)
    row.Data = W.Text(row, "GameFontDisableSmall")
    row.Data:SetPoint("LEFT", DATA_X, 0)
    row.Data:SetPoint("RIGHT", -4, 0)
    row.Data:SetWordWrap(false)
    -- offline divider: one label over the whole row
    row.Divider = W.Text(row, "GameFontDisableSmall")
    row.Divider:SetPoint("LEFT", 6, 0)
    row:SetScript("OnEnter", function(self)
      local item = self.item
      if not (item and item.member) then return end
      UI.MemberTooltip(self, item.member, L.PROF_MEMBER_HINT)
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
      local item = self.item
      if not (item and item.member) then return end
      if button == "RightButton" then
        ProfessionMenu(self, item.member, view.skill)
        return
      end
      view.memberKey, view.recipeQuery = item.member.key, ""
      view.BookSearch:SetText("")
      view:Refresh()
    end)
  end, function(row, item)
    row.item = item
    local isMember = item.member ~= nil
    for _, part in ipairs({ row.Dot, row.Name, row.Skill, row.Bar, row.Data }) do part:SetShown(isMember) end
    row.Divider:SetShown(not isMember)
    row.Selected:SetShown(isMember and item.member.key == view.memberKey)
    if not isMember then
      row.Trainer:Hide()
      row.Book:Hide()
      row.Recipes:SetText("")
      row.Divider:SetText(L.OFFLINE_N:format(item.offline))
      return
    end
    local m, prof = item.member, item.prof
    row.Dot:SetOnline(m.online)
    local tag = UI.SpecTag(prof)
    row.Name:SetText(W.ClassName(m.name, m.classFile) .. (tag and ("  |cff8f8268" .. tag .. "|r") or ""))
    row.Name:SetAlpha(m.online and 1 or 0.7)
    if prof.rank then
      row.Skill:SetText(prof.rank .. (prof.max and (MUTED .. "/" .. prof.max .. "|r") or ""))
      row.Bar:SetSkill(prof.rank, prof.max)
    else
      row.Skill:SetText(MUTED .. "–|r")
      row.Bar:Hide()
    end
    row.Trainer:SetShown(prof.rank ~= nil and prof.max ~= nil and prof.rank >= prof.max and prof.max < SKILL_SCALE)
    local count = prof.recipes and #prof.recipes or 0
    row.Book:SetShown(count > 0)
    row.Recipes:SetText(count > 0 and count or (MUTED .. "–|r"))
    row.Recipes:ClearAllPoints()
    row.Recipes:SetPoint("LEFT", count > 0 and (RECIPES_X + 17) or RECIPES_X, 0)
    local data, short = DataText(prof)
    W.Shorten(row.Data, data, short or data)
  end)

  view.Empty = W.Text(main, "GameFontDisable")
  view.Empty:SetWordWrap(true)

  -- with or without the filter row: the headings and lists below it
  local function PlaceMain(withFilters)
    local top = withFilters and -82 or -54
    columns:ClearAllPoints()
    columns:SetPoint("TOPLEFT", 4, top)
    columns:SetPoint("RIGHT", -4, 0)
    view.DB:Place(4, top - 18, -4, 4)
    view.Members:Place(4, top - 18, -4, 4)
    view.Empty:ClearAllPoints()
    view.Empty:SetPoint("TOPLEFT", 14, top - 28)
    view.Empty:SetPoint("RIGHT", -14, 0)
  end
  PlaceMain(true)

  local function MeasureWide()
    local width = main:GetWidth() or 0
    return width <= 1 or width >= WIDE
  end
  main:HookScript("OnSizeChanged", function()
    local wide = MeasureWide()
    if wide ~= view.wide then
      view.wide = wide
      view:PlaceHeadings()
      if view.DB:IsShown() then view.DB:SetItems(view.DB.items) end
    end
    if view.listing then ShowHeadings(view.listing) end
  end)

  -- the selected recipe in detail ------------------------------------------------------------------------------
  local detail = W.Box(panel)
  detail:SetPoint("TOPRIGHT", 0, 0)
  detail:SetPoint("BOTTOMRIGHT", 0, 0)
  detail:SetWidth(SIDE_W)
  view.DetailBox = detail
  detail.Icon = W.Icon(detail, 36)
  detail.Icon.Border:SetPoint("TOPLEFT", 9, -9)
  detail.IconHit = ns.CreateFrame("Frame", nil, detail)
  detail.IconHit:SetAllPoints(detail.Icon.Border)
  detail.IconHit:EnableMouse(true)
  detail.IconHit:SetScript("OnEnter", function(self)
    if detail.row then RecipeTooltip(self, detail.row, "ANCHOR_LEFT") end
  end)
  detail.IconHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  detail.IconHit:SetScript("OnMouseUp", function()
    if detail.row and IsShiftKeyDown() then InsertRecipeLink(detail.row.e.spellID) end
  end)
  detail.Title = W.Text(detail, "GameFontNormal")
  detail.Title:SetPoint("TOPLEFT", 54, -10)
  detail.Title:SetPoint("RIGHT", -10, 0)
  detail.Sub = W.Text(detail, "GameFontDisableSmall")
  detail.Sub:SetPoint("TOPLEFT", detail.Title, "BOTTOMLEFT", 0, -3)
  detail.Sub:SetPoint("RIGHT", -10, 0)
  detail.Sub:SetWordWrap(false)
  detail.Facts = W.Text(detail, "GameFontHighlightSmall")
  detail.Facts:SetPoint("RIGHT", -10, 0)
  detail.Facts:SetSpacing(3)
  detail.ReagHead = W.Text(detail, "GameFontNormalSmall", L.RDB_REAGENTS)
  detail.Reagents = {}
  for k = 1, DETAIL_REAGENTS do
    local line = ns.CreateFrame("Frame", nil, detail)
    line:SetHeight(18)
    line:EnableMouse(true)
    line.Icon = line:CreateTexture(nil, "ARTWORK")
    line.Icon:SetSize(16, 16)
    line.Icon:SetPoint("LEFT", 0, 0)
    line.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    line.Text = W.Text(line, "GameFontHighlightSmall")
    line.Text:SetPoint("LEFT", 22, 0)
    line.Text:SetPoint("RIGHT", 0, 0)
    line.Text:SetWordWrap(false)
    line:SetScript("OnEnter", function(self)
      if not self.itemID then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetHyperlink("item:" .. self.itemID)
      GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    line:SetScript("OnMouseUp", function(self)
      if self.itemID and IsShiftKeyDown() then
        local _, link = ns.Try((C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo"), self.itemID)
        local insert = rawget(_G, "ChatEdit_InsertLink") or (ChatFrameUtil and ChatFrameUtil.InsertLink)
        if type(link) == "string" and insert then pcall(insert, link) end
      end
    end)
    detail.Reagents[k] = line
  end
  detail.CraftHead = W.Text(detail, "GameFontNormalSmall")
  detail.Crafters = W.ScrollList(detail, CRAFTER_ROW, function(row)
    row:EnableMouse(true)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.08)
    row.Dot = Dot(row)
    row.Dot:SetPoint("LEFT", 4, 0)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 20, 0)
    row.Name:SetPoint("RIGHT", -44, 0)
    row.Name:SetWordWrap(false)
    row.Rank = W.Text(row, "GameFontDisableSmall")
    row.Rank:SetPoint("RIGHT", -4, 0)
    row.Rank:SetJustifyH("RIGHT")
    row:SetScript("OnEnter", function(self)
      if self.crafter then UI.MemberTooltip(self, self.crafter.member, L.RDB_CRAFTER_HINT) end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self, button)
      local c = self.crafter
      if not c then return end
      if button == "RightButton" then
        ProfessionMenu(self, c.member, detail.row and detail.row.e.skillLine or view.skill, true, detail.row)
      elseif c.member.online then
        UI.Whisper(c.member.fullName)
      end
    end)
  end, function(row, c)
    row.crafter = c
    row.Dot:SetOnline(c.member.online)
    local tag = UI.SpecTag(c.prof)
    row.Name:SetText(W.ClassName(c.member.name, c.member.classFile) .. (tag and ("  |cff8f8268" .. tag .. "|r") or ""))
    row.Name:SetAlpha(c.member.online and 1 or 0.7)
    row.Rank:SetText(c.prof.rank or "")
  end)
  detail.Empty = W.Text(detail, "GameFontDisable")
  detail.Empty:SetWordWrap(true)

  local function Height(fontString, minimum)
    local h = fontString:GetStringHeight()
    return math.max(minimum or 0, type(h) == "number" and h or 0)
  end

  function view:RenderDetail(row)
    detail.row = row
    local shown = row ~= nil
    for _, part in ipairs({ detail.Icon, detail.Icon.Border, detail.IconHit, detail.Title, detail.Sub, detail.Facts,
      detail.CraftHead, detail.Crafters }) do
      part:SetShown(shown)
    end
    detail.ReagHead:Hide()
    for _, line in ipairs(detail.Reagents) do line:Hide() end
    if not row then
      detail.Crafters:SetItems({})
      detail.Empty:ClearAllPoints()
      detail.Empty:SetPoint("TOPLEFT", 12, -14)
      detail.Empty:SetPoint("RIGHT", -12, 0)
      detail.Empty:SetText(L.RDB_PICK)
      detail.Empty:Show()
      return
    end
    local e, d = row.e, row.d
    local made, quality, madeIcon
    if d and d.i then made, quality, madeIcon = ItemInfo(d.i) end
    detail.Icon:SetTexture(madeIcon or SpellIcon(e.spellID, e.skillLine))
    local hex = QualityHex(quality)
    detail.Title:SetText((hex or "") .. row.name .. (hex and "|r" or ""))
    local sub = ns.TradeSkill.Name(e.skillLine)
    if d and d.c then sub = sub .. ns.L.SEP .. d.c end
    detail.Sub:SetText(sub)

    local facts = {}
    if row.skill then
      facts[#facts + 1] = GOLD .. L.RDB_SKILL .. ":|r " .. L.RDB_SKILL_AT_MOST:format(row.skill)
    end
    if d and d.i then
      local count = d.mn and (d.mx and d.mx > d.mn and (d.mn .. "–" .. d.mx) or d.mn) or 1
      facts[#facts + 1] = GOLD .. L.RDB_MAKES .. ":|r " .. count .. "x " .. (hex or "") .. (made or ("#" .. d.i))
        .. (hex and "|r" or "")
    end
    if d and d.src then facts[#facts + 1] = GOLD .. L.RDB_SOURCE .. ":|r " .. d.src:gsub("|n", " ") end
    if not (d and (d.i or (d.r and #d.r > 0))) then facts[#facts + 1] = MUTED .. L.RDB_NO_DETAILS .. "|r" end
    detail.Facts:SetText(table.concat(facts, "\n"))

    local y = 10 + math.max(38, Height(detail.Title, 12) + Height(detail.Sub, 10) + 6) + 8
    detail.Facts:ClearAllPoints()
    detail.Facts:SetPoint("TOPLEFT", 12, -y)
    detail.Facts:SetPoint("RIGHT", -10, 0)
    y = y + Height(detail.Facts, 12) + 10

    local reagents = d and d.r or {}
    if #reagents > 0 then
      detail.ReagHead:ClearAllPoints()
      detail.ReagHead:SetPoint("TOPLEFT", 12, -y)
      detail.ReagHead:Show()
      y = y + 16
      for k, line in ipairs(detail.Reagents) do
        local r = reagents[k]
        if r then
          local name, q, tex = ItemInfo(r[1])
          local rhex = QualityHex(q)
          line.itemID = r[1]
          line.Icon:SetTexture(tex or UNKNOWN_ICON)
          line.Text:SetText(r[2] .. "x " .. (rhex or "") .. (name or ("#" .. r[1])) .. (rhex and "|r" or ""))
          line:ClearAllPoints()
          line:SetPoint("TOPLEFT", 14, -y)
          line:SetPoint("RIGHT", -10, 0)
          line:Show()
          y = y + 18
        end
      end
      y = y + 8
    end

    detail.CraftHead:ClearAllPoints()
    detail.CraftHead:SetPoint("TOPLEFT", 12, -y)
    detail.CraftHead:SetText(L.RDB_KNOWN_BY:format(#e.crafters))
    y = y + 18
    detail.Crafters:Place(6, -y, -4, 6)
    detail.Crafters:SetItems(e.crafters)
    detail.Empty:ClearAllPoints()
    detail.Empty:SetPoint("TOPLEFT", 12, -(y + 4))
    detail.Empty:SetPoint("RIGHT", -12, 0)
    detail.Empty:SetText(L.RDB_NOBODY)
    detail.Empty:SetShown(#e.crafters == 0)
  end

  -- recipe book of the selected member (members view) ---------------------------------------------------------
  local book = W.Box(panel)
  book:SetPoint("TOPRIGHT", 0, 0)
  book:SetPoint("BOTTOMRIGHT", 0, 0)
  book:SetWidth(SIDE_W)
  view.BookBox = book
  book.Dot = Dot(book)
  book.Dot:SetPoint("TOPLEFT", 10, -11)
  book.Who = W.Text(book, "GameFontNormal")
  book.Who:SetPoint("LEFT", book.Dot, "RIGHT", 4, 0)
  book.Who:SetPoint("RIGHT", -10, 0)
  book.Who:SetWordWrap(false)
  book.Meta = W.Text(book, "GameFontHighlightSmall")
  book.Meta:SetPoint("TOPLEFT", 10, -30)
  book.Meta:SetPoint("RIGHT", -10, 0)
  book.Meta:SetWordWrap(false)
  -- specialization and cooldowns of the selected member's profession; what follows moves down with it
  book.Extra = W.Text(book, "GameFontHighlightSmall")
  book.Extra:SetPoint("TOPLEFT", 10, -46)
  book.Extra:SetPoint("RIGHT", -10, 0)
  book.Extra:SetJustifyH("LEFT")
  book.Extra:SetSpacing(2)
  local function Selected()
    return view.memberKey and ns.Roster.Find(view.memberKey)
  end
  book.Whisper = W.Button(book, L.WHISPER, function()
    local m = Selected()
    if m then UI.Whisper(m.fullName) end
  end, 90, { small = true })
  book.Invite = W.Button(book, L.GROUP_INVITE_SHORT, function()
    local m = Selected()
    if m then ns.Roster.GroupInvite(m) end
  end, 90, { small = true })
  book.Whisper:SetPoint("TOPLEFT", 8, -48)
  book.Invite:SetPoint("LEFT", book.Whisper, "RIGHT", 4, 0)

  local bookSearch = W.EditBox(book, SIDE_W - 30)
  bookSearch:SetPoint("TOPLEFT", 16, -78)
  bookSearch.Hint = W.Text(bookSearch, "GameFontDisableSmall")
  bookSearch.Hint:SetPoint("LEFT", 2, 0)
  bookSearch:SetScript("OnTextChanged", function(self)
    view.recipeQuery = self:GetText() or ""
    self.Hint:SetShown(view.recipeQuery == "")
    view:RenderBook()
  end)
  view.BookSearch = bookSearch

  view.Recipes = W.ScrollList(book, RECIPE_ROW, function(row)
    row:EnableMouse(true)
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.82, 0, 0.1)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(16, 16)
    row.Icon:SetPoint("LEFT", 4, 0)
    row.Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.Name = W.Text(row, "GameFontHighlightSmall")
    row.Name:SetPoint("LEFT", 26, 0)
    row.Name:SetPoint("RIGHT", -4, 0)
    row.Name:SetWordWrap(false)
    row.Name:SetTextColor(0.85, 0.78, 0.63)
    row:SetScript("OnEnter", function(self)
      if not self.spellID then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.spellID) then GameTooltip:SetText(self.Name:GetText() or "?") end
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(L.RECIPE_CLICK_HINT, 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnMouseUp", function(self)
      if self.spellID and IsShiftKeyDown() then InsertRecipeLink(self.spellID) end
    end)
  end, function(row, recipe)
    row.spellID = recipe.spellID
    row.Icon:SetTexture(SpellIcon(recipe.spellID, recipe.skillLine))
    row.Name:SetText(recipe.name)
  end)
  view.Recipes:Place(6, -104, -4, 6)

  view.BookEmpty = W.Text(book, "GameFontDisable")
  view.BookEmpty:SetPoint("TOPLEFT", 12, -110)
  view.BookEmpty:SetPoint("RIGHT", -12, 0)
  view.BookEmpty:SetWordWrap(true)

  -- rendering -------------------------------------------------------------------------------------------

  -- the box on the right: the recipe in detail, or the selected member's book
  function view:Layout(showDetail)
    self.DetailBox:SetShown(showDetail)
    self.BookBox:SetShown(not showDetail)
    main:ClearAllPoints()
    main:SetPoint("TOPLEFT", rail, "TOPRIGHT", W.GAP, 0)
    main:SetPoint("BOTTOMRIGHT", showDetail and self.DetailBox or self.BookBox, "BOTTOMLEFT", -W.GAP, 0)
  end

  -- the buttons, the search and the list below the extra line (off = its height)
  local function PlaceBook(off)
    book.Whisper:ClearAllPoints()
    book.Whisper:SetPoint("TOPLEFT", 8, -48 - off)
    bookSearch:ClearAllPoints()
    bookSearch:SetPoint("TOPLEFT", 16, -78 - off)
    view.Recipes:Place(6, -104 - off, -4, 6)
    view.BookEmpty:ClearAllPoints()
    view.BookEmpty:SetPoint("TOPLEFT", 12, -110 - off)
    view.BookEmpty:SetPoint("RIGHT", -12, 0)
  end

  -- whether a book holds a craft with a cooldown of its profession
  local function HasCooldownCraft(prof, skillLine)
    local watched = ns.Cooldowns.Watched(ns.DB() and ns.DB().cooldownSpells)
    for _, id in ipairs(prof.recipes or {}) do
      if watched[id] == skillLine and not UI.CooldownHidden(id) then return true end
    end
    return false
  end

  -- specialization and cooldowns of a member's profession, line by line
  local function ExtraLines(m, prof, skillLine)
    local lines = {}
    local spec = UI.SpecName(prof)
    if spec then lines[#lines + 1] = GOLD .. L.SPECIALIZATION .. ":|r " .. spec end
    local cooldowns, readAt = UI.CooldownsOf(m, skillLine)
    if cooldowns and #cooldowns > 0 then
      for _, entry in ipairs(cooldowns) do
        lines[#lines + 1] = (ns.TradeSkill.RecipeName(entry.spell) or ("#" .. entry.spell)) .. ": " .. UI.CooldownLeft(entry)
      end
      local age = UI.CooldownAge(readAt)
      if age then lines[#lines + 1] = MUTED .. age .. "|r" end
    elseif not cooldowns and HasCooldownCraft(prof, skillLine) then
      lines[#lines + 1] = MUTED .. L.CD_UNKNOWN .. "|r"
    end
    return lines
  end

  function view:RenderBook()
    local group = self.group
    local entry
    for _, e in ipairs(group and group.members or {}) do
      if e.member.key == self.memberKey then entry = e end
    end
    local box = self.BookBox
    local hasMember = entry ~= nil
    for _, part in ipairs({ box.Dot, box.Who, box.Meta, box.Whisper, box.Invite }) do part:SetShown(hasMember) end
    local lines = entry and ExtraLines(entry.member, entry.prof, group.skillLine) or {}
    box.Extra:SetText(table.concat(lines, "\n"))
    box.Extra:SetShown(#lines > 0)
    local height = box.Extra:GetStringHeight()
    PlaceBook(#lines > 0 and math.max(#lines * 14, type(height) == "number" and height or 0) + 6 or 0)
    if not entry then
      self.BookSearch:Hide()
      self.Recipes:SetItems({})
      self.BookEmpty:SetText(L.BOOK_PICK)
      self.BookEmpty:Show()
      return
    end
    local m, prof = entry.member, entry.prof
    box.Dot:SetOnline(m.online)
    box.Who:SetText(W.ClassName(m.name, m.classFile) .. MUTED .. ns.L.SEP .. ns.TradeSkill.Name(group.skillLine) .. "|r")
    local meta = { UI.ProfLevel(prof) }
    if prof.recipes then meta[#meta + 1] = L.RECIPES_COUNT:format(#prof.recipes) end
    meta[#meta + 1] = prof.src == "note" and SourceText(prof.src) or (SourceText(prof.src) .. ", " .. UI.Age(prof.ts))
    box.Meta:SetText(table.concat(meta, ns.L.SEP))
    box.Whisper:SetEnabled(m.online)
    box.Invite:SetEnabled(m.online)

    local recipes = {}
    local query = ns.Search.Normalize(self.recipeQuery)
    for _, spellID in ipairs(prof.recipes or {}) do
      local name = ns.TradeSkill.RecipeName(spellID) or ("#" .. spellID)
      if query == "" or ns.Search.Normalize(name):find(query, 1, true) then
        recipes[#recipes + 1] = { spellID = spellID, name = name, skillLine = group.skillLine }
      end
    end
    table.sort(recipes, function(a, b) return a.name < b.name end)
    local known = prof.recipes and #prof.recipes or 0
    self.BookSearch:SetShown(known > 0)
    self.BookSearch.Hint:SetText(L.BOOK_SEARCH:format(known))
    self.Recipes:SetItems(recipes)
    if known == 0 then
      self.BookEmpty:SetText(L.BOOK_NONE)
    elseif #recipes == 0 then
      self.BookEmpty:SetText(L.BOOK_NO_MATCH)
    end
    self.BookEmpty:SetShown(known == 0 or #recipes == 0)
  end

  -- the header for a profession
  local function ProfessionHeader(group, extra)
    header.Icon:SetTexture(ns.Professions.ICONS[group.skillLine])
    header.Title:SetText(ns.TradeSkill.Name(group.skillLine))
    local counts = { L.MEMBERS_COUNT:format(#group.members), GREEN .. L.ONLINE_N:format(group.online) .. "|r" }
    if extra then counts[#counts + 1] = extra end
    header.Counts:SetText(table.concat(counts, "   "))
    header.Mode:Show()
    header.Mode:SetValue(view.mode)
  end

  local function ShowFilters(kind)
    view.FilterRow:SetShown(kind ~= nil)
    for _, part in ipairs({ view.Filter, view.Category, view.Slot, view.Show }) do part:SetShown(kind == "recipes") end
    view.MemberFilter:SetShown(kind == "members")
    PlaceMain(kind ~= nil)
  end

  -- the selected recipe among rows (the first one when it is not there)
  local function PickRecipe(rows)
    for _, row in ipairs(rows) do
      if row.e.spellID == view.recipeID then return row end
    end
    view.recipeID = rows[1] and rows[1].e.spellID or nil
    return rows[1]
  end

  function view:RenderRecipes(group)
    self.searching = false
    self.Members:Hide()
    self.Members:SetItems({})
    self.DB:Show()
    ShowFilters("recipes")
    ShowHeadings("recipes")
    self:MarkSort()
    local line = self.index[group.skillLine] or {}
    -- the categories of this profession, for the menu
    local categories, seenCategory, anyMissing = {}, {}, false
    local all = {}
    for _, e in pairs(line) do
      local row = RowFor(e)
      all[#all + 1] = row
      if e.missing then anyMissing = true end
      local c = row.d and row.d.c
      if c and not seenCategory[c] then
        seenCategory[c] = true
        categories[#categories + 1] = c
      end
    end
    table.sort(categories)
    self.categories = categories
    if self.category and not seenCategory[self.category] then self.category = nil end
    self.Category:SetShown(#categories > 0)
    self.Category:SetText(self.category and L.RDB_CAT:format(self.category) or L.RDB_CAT_ALL)
    self.Show.buttons[3]:SetShown(anyMissing)
    if self.show == "missing" and not anyMissing then self.show = "all" end
    self.Show:SetValue(self.show)

    local query = ns.Search.Normalize(self.dbQuery)
    local rows, base, known, online = {}, {}, 0, 0
    for _, row in ipairs(all) do
      local e = row.e
      if not e.missing then
        known = known + 1
        if e.online > 0 then online = online + 1 end
      end
      local keep
      if self.show == "missing" then keep = e.missing == true
      elseif self.show == "online" then keep = e.online > 0
      else keep = not e.missing end
      if keep and self.category and not (row.d and row.d.c == self.category) then keep = false end
      if keep and not Matches(row, query) then keep = false end
      if keep then base[#base + 1] = row end -- (for the slot menu)
      if keep and self.slot and select(2, SlotGroup(row)) ~= self.slot then keep = false end
      if keep then rows[#rows + 1] = row end
    end
    -- the slots of the profession, for the slot menu (first: they also read the stat amounts the value
    -- column shows and sorts by)
    local _, slots = Grouped(base)
    self.slots = slots
    if self.slot then
      local found = false
      for _, g in ipairs(slots) do if g.label == self.slot then found = true end end
      if not found then self.slot = nil end
    end
    self.Slot:SetShown(#slots > 1)
    self.Slot:ClearAllPoints()
    self.Slot:SetPoint("LEFT", self.Category:IsShown() and self.Category or self.Filter, "RIGHT", 8, 0)
    local byStat = false -- (food, potions: the groups are stats, not slots)
    for _, g in ipairs(slots) do if g.order >= 200 then byStat = true end end
    self.byStat = byStat
    if not byStat and self.sort == "value" then self.sort, self.desc = "skill", false end
    self:MarkSort()
    self:PlaceHeadings()
    SortRows(rows, self.sort, self.desc)
    ProfessionHeader(group, L.RDB_COUNT_ONLINE:format(known, online))
    local selected = PickRecipe(rows)
    self.DB:SetItems((Grouped(rows)))
    self.Slot:SetText(self.slot and (byStat and L.RDB_STAT or L.RDB_SLOT):format(self.slot) or (byStat and L.RDB_STAT_ALL or L.RDB_SLOT_ALL))
    if known == 0 and not anyMissing then
      self.Empty:SetText(L.RDB_NONE)
    elseif self.show == "missing" and #rows == 0 then
      self.Empty:SetText(L.RDB_NO_MISSING)
    else
      self.Empty:SetText(L.RDB_NO_MATCH)
    end
    self.Empty:SetShown(#rows == 0)
    self:RenderDetail(selected)
  end

  function view:RenderSearch()
    self.searching = true
    self.byStat = false -- (no value column in the search)
    self.Members:Hide()
    self.Members:SetItems({})
    self.DB:Show()
    ShowFilters(nil)
    ShowHeadings("recipes")
    self:MarkSort()
    header.Icon:SetTexture(SEARCH_ICON)
    header.Title:SetText(L.RDB_SEARCH_TITLE)
    header.Mode:Hide()
    local query = ns.Search.Normalize(self.query)
    local rows = {}
    for _, line in pairs(self.index) do
      for _, e in pairs(line) do
        if not e.missing then
          local row = RowFor(e)
          if Matches(row, query) then rows[#rows + 1] = row end
        end
      end
    end
    SortRows(rows, self.sort, self.desc)
    header.Counts:SetText(L.RESULTS_COUNT:format(#rows))
    self.Info:SetText(L.RESULTS_COUNT:format(#rows))
    local selected = PickRecipe(rows)
    self.DB:SetItems(rows)
    self.Empty:SetText(L.NO_RESULTS)
    self.Empty:SetShown(#rows == 0)
    self:RenderDetail(selected)
  end

  function view:RenderMembers(group)
    self.searching = false
    self.DB:Hide()
    self.DB:SetItems({})
    self.Members:Show()
    ShowFilters("members")
    ShowHeadings("members")
    local counts = group.books > 0 and L.BOOKS_KNOWN:format(group.books) or nil
    ProfessionHeader(group, counts)
    self.MemberFilter:SetValue(self.filter)

    local items, offline, divider = {}, 0, nil
    local selectedVisible = false
    for _, e in ipairs(group.members) do
      local keep = self.filter == "all" or (self.filter == "online" and e.member.online)
        or (self.filter == "book" and e.prof.recipes and #e.prof.recipes > 0)
      if keep then
        if not e.member.online then
          offline = offline + 1
          if not divider and #items > 0 then
            divider = { offline = 0 }
            items[#items + 1] = divider
          end
        end
        items[#items + 1] = e
        if e.member.key == self.memberKey then selectedVisible = true end
      end
    end
    if divider then divider.offline = offline end
    -- without a (visible) selection the first member with recipes, else the first one, fills the book
    if not selectedVisible then
      self.memberKey = nil
      for _, item in ipairs(items) do
        if item.member and item.prof.recipes and #item.prof.recipes > 0 then
          self.memberKey = item.member.key
          break
        end
      end
      if not self.memberKey and items[1] then self.memberKey = items[1].member.key end
    end
    self.Members:SetItems(items)
    self.Empty:SetText(L.NO_FILTER_MATCH)
    self.Empty:SetShown(#items == 0)
    self:RenderBook()
  end

  function view:Refresh(event)
    if event ~= "RETRY" then self.retries = 0 end
    placeholders = nil -- new recipes may have come in
    pendingItems = false
    self.wide = MeasureWide()
    local searching = ns.Search.Normalize(self.query) ~= ""
    self.index = ns.TradeSkill.RecipeIndex()
    local groups = Groups(self.index)
    self.Rail:SetItems(groups)
    self:Layout(searching or self.mode == "recipes")
    if searching then
      self:RenderSearch()
    else
      self.Info:SetText(#groups == 0 and "" or L.RDB_HINT)
      local group
      for _, g in ipairs(groups) do
        if g.skillLine == self.skill then group = g end
      end
      if not group then
        group = groups[1]
        self.skill = group and group.skillLine
      end
      self.group = group
      header:SetShown(group ~= nil)
      columns:SetShown(group ~= nil)
      if not group then
        ShowFilters(nil)
        self.DB:SetItems({})
        self.Members:SetItems({})
        self.Empty:SetText(L.NO_PROFESSION_DATA)
        self.Empty:Show()
        self.memberKey = nil
        self:RenderDetail(nil)
        self:RenderBook()
      elseif self.mode == "members" then
        self:RenderMembers(group)
      else
        self:RenderRecipes(group)
      end
    end
    if searching then
      header:Show()
      columns:Show()
    end
    -- items the client had not loaded yet: names and icons a moment later (a few times at most)
    if pendingItems and not self.retryPending and self.retries < 5 then
      self.retryPending = true
      C_Timer.After(1.5, function()
        self.retryPending = nil
        self.retries = self.retries + 1
        if main:IsVisible() then self:Refresh("RETRY") end
      end)
    end
  end

  return view
end

UI.RegisterTab("professions", 5, "TAB_PROFESSIONS", Build)

-- The professions tab searching for text (an item the marketplace names): its recipe and who crafts it.
-- The guild window opens only through J (UI.Show says so) — without it, nothing but that hint.
function UI.ShowInProfessions(text)
  if not UI.IsShown() then
    ns.Print(ns.L.OPEN_WITH_J)
    return
  end
  UI.SelectTab("professions")
  if UI.ProfessionsSearch then UI.ProfessionsSearch(text) end
end
