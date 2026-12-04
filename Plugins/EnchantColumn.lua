-- Member list column "Enchants": x/y, the enchanted of the enchantable slots that hold an item (head, neck,
-- chest, legs, feet, wrists, hands, back, main hand, the off hand with a weapon, shield or off-hand item; Core/Gear.lua
-- Gear.ENCHANTABLE), from the synced gear (guild.gear). Green when all are there, else orange; empty
-- when the member's gear is not known. Built on the member column API of Core/API.lua.
local _, ns = ...

local API = UnbrokenGMAPI
if type(API) ~= "table" or type(API.RegisterMemberColumn) ~= "function" then return end

local L = ns.L

-- done, total for member m; nil when their gear is not known
local function Count(m)
  local guild = ns.GuildData and ns.GuildData()
  local rec = guild and type(guild.gear) == "table" and guild.gear[m.key]
  if type(rec) ~= "table" or type(rec.items) ~= "table" then return nil end
  local equipLoc = ns.GameGear and ns.GameGear.EquipLoc or function() return nil end
  local total, done = 0, 0
  for slot, kind in pairs(ns.Gear.ENCHANTABLE) do
    local item = rec.items[slot]
    if item and (kind == true or ns.Gear.OFFHAND_WEAPON[equipLoc(item.id) or ""]) then
      total = total + 1
      if (item.e or 0) ~= 0 then done = done + 1 end
    end
  end
  if total == 0 then return nil end
  return done, total
end
ns.EnchantCount = Count

API.RegisterMemberColumn("EnchantColumn", {
  key = "enchants",
  title = L.COL_ENCHANTS,
  width = 70,
  optional = false,
  tip = L.COL_ENCHANTS_TIP,
  text = function(m)
    local done, total = Count(m)
    if not done then return "" end
    local color = done == total and "|cff4ce64c" or (done >= total - 2 and "|cffff9933" or "|cffff5a4a")
    return color .. done .. "/" .. total .. "|r"
  end,
  -- by the share missing, most missing first when sorted down; unknown at the end
  sort = function(m)
    local done, total = Count(m)
    if not done then return -1 end
    return math.floor(done / total * 1000) + done / 100
  end,
})
