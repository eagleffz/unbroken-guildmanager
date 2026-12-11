-- The guild's news in the game (Core/News.lua holds the rules): loot lines of guild members as this client
-- sees them (in a group the game shows everyone's, outside one only the own), legacy challenges completed
-- while playing, and members reaching the top level (Game/Ding.lua). Each new entry goes out at once
-- (Game/Sync.lua, message NEWS). Legacy challenges count for the whole account (a twink shows its main's
-- as done), so only the moment ACHIEVEMENT_EARNED fires tells who earned one: nothing is read at login.
local _, ns = ...

local GameNews = {}
ns.GameNews = GameNews

local Rules = ns.News

local function Book()
  local guild = ns.GuildData()
  return guild and Rules.Book(guild)
end

-- The name of an instance ID in the player's language, nil when the game has none
local function PlaceName(id)
  local name = ns.Try(rawget(_G, "GetRealZoneText"), id)
  if ns.AnySecret(name) or type(name) ~= "string" or name == "" then return nil end
  return name
end

-- The store without what has grown older than News.KEEP (nothing else removes it: Prune runs on a change),
-- and with the instance IDs of older entries filled in where their name is known (News.Repair)
function GameNews.Fresh()
  local book = Book()
  if book then
    Rules.Prune(book, ns.Now())
    Rules.Repair(book, PlaceName)
  end
  return book
end

-- The player as witness, only with settings.share (own data stays theirs)
local function Witness()
  return ns.Settings().share and { ns.PlayerName() } or {}
end

-- Stores an entry; shares it unless it is the player's own while sharing is off
local function Record(entry, own)
  local book = Book()
  if not book then return nil end
  local stored, changed = Rules.Add(book, entry, ns.Now())
  if not stored or not changed then return stored end
  ns.Fire("NEWS")
  if not own or ns.Settings().share then ns.Sync.ShareNews({ stored }) end
  return stored
end

local function Formats()
  return { item = rawget(_G, "LOOT_ITEM"), multiple = rawget(_G, "LOOT_ITEM_MULTIPLE"),
    self = rawget(_G, "LOOT_ITEM_SELF"), selfMultiple = rawget(_G, "LOOT_ITEM_SELF_MULTIPLE") }
end

local function IsMount(itemID)
  local journal = rawget(_G, "C_MountJournal")
  local mount = journal and journal.GetMountFromItem and ns.Try(journal.GetMountFromItem, itemID)
  return mount ~= nil and mount ~= false and not ns.AnySecret(mount)
end

-- The instance the player is in: its name as this client writes it and its ID (the same in every
-- language), nil outside one
local function Instance()
  local name, kind, _, _, _, _, _, id = ns.Try(rawget(_G, "GetInstanceInfo"))
  if ns.AnySecret(name, kind, id) or type(name) ~= "string" or name == "" or kind == "none" or kind == nil then
    return nil
  end
  if type(id) ~= "number" or id < 1 or id ~= math.floor(id) then id = nil end
  return name, id
end

-- CHAT_MSG_LOOT: an epic or better, or a mount, looted by a guild member
function GameNews.OnLoot(text)
  if ns.AnySecret(text) or not ns.GuildKey() then return end
  local loot = Rules.ParseLoot(text, Formats())
  if not loot then return end
  local m = ns.Roster.Find(loot.self and ns.PlayerName() or loot.name)
  if not m then return end
  local itemID, quality = Rules.LinkInfo(loot.link)
  if not itemID then return end
  if quality == nil then
    local item = rawget(_G, "C_Item")
    quality = item and item.GetItemQualityByID and ns.Try(item.GetItemQualityByID, itemID)
    if ns.AnySecret(quality) or type(quality) ~= "number" then quality = 0 end
  end
  local mount = IsMount(itemID)
  if quality < 4 and not mount then return end
  local p = ns.Names.Normalize(m.fullName)
  local zone, zoneId = Instance()
  Record({ k = "loot", p = p, at = ns.Now(), i = itemID, q = quality, m = mount or nil, z = zone, zi = zoneId,
    w = Witness() },
    ns.Names.Same(p, ns.PlayerName()))
end

-- ACHIEVEMENT_EARNED: the character playing completed a legacy challenge
function GameNews.OnAchievement(id)
  if ns.AnySecret(id) or type(id) ~= "number" or not ns.GuildKey() then return end
  local _, name = ns.Try(rawget(_G, "GetAchievementInfo"), id)
  if ns.AnySecret(name) or type(name) ~= "string" or name == "" then return end
  Record({ k = "legacy", p = ns.PlayerName(), at = ns.Now(), i = id, w = Witness() }, true)
end

-- A member reached the top level (Game/Ding.lua, once per member and session)
function GameNews.OnLevel(m)
  if type(m) ~= "table" or not ns.GuildKey() then return end
  local p = ns.Names.Normalize(m.fullName or m.name or "")
  if p == "" then return end
  Record({ k = "level", p = p, at = ns.Now(), i = ns.Census.MAX_LEVEL, w = Witness() },
    ns.Names.Same(p, ns.PlayerName()))
end

-- Names and icons for the feed ---------------------------------------------------------------------------

local wanted = {} -- itemID -> true: asked the client for it, the feed waits for its name; "failed": the game has none

-- An item's name, nil until the client has it (asked for once; its answer redraws the feed)
function GameNews.ItemName(itemID)
  local item = rawget(_G, "C_Item")
  local name = item and item.GetItemNameByID and ns.Try(item.GetItemNameByID, itemID)
  if not (type(name) == "string" and name ~= "") then name = ns.Try(rawget(_G, "GetItemInfo"), itemID) end
  if type(name) == "string" and name ~= "" and not ns.AnySecret(name) then return name end
  if not wanted[itemID] then
    wanted[itemID] = true
    if item and item.RequestLoadItemDataByID then ns.Try(item.RequestLoadItemDataByID, itemID) end
  end
  return nil
end

function GameNews.ItemIcon(itemID)
  local item = rawget(_G, "C_Item")
  local icon = item and item.GetItemIconByID and ns.Try(item.GetItemIconByID, itemID)
  if icon == nil then icon = ns.Try(rawget(_G, "GetItemIcon"), itemID) end
  return not ns.AnySecret(icon) and icon or nil
end

function GameNews.ChallengeName(id)
  local _, name = ns.Try(rawget(_G, "GetAchievementInfo"), id)
  return type(name) == "string" and not ns.AnySecret(name) and name or nil
end

-- GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT: an item the feed waited for has its name now
-- An item the game does not have stays a placeholder and is not asked for again: a redraw would ask anew,
-- and its answer would redraw again, for as long as the row is in view
function GameNews.OnItemInfo(itemID, success)
  if wanted[itemID] ~= true then return end
  if success == false then
    wanted[itemID] = "failed"
    return
  end
  wanted[itemID] = nil
  ns.Fire("NEWS")
end
