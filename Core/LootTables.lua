-- The raids' loot lists for the loot council's wish lists and class priorities (Game/LootWish.lua):
-- item IDs by raid and boss, from the public loot lists of thatsmybis.com (as of 2026-12-17; item IDs and
-- boss names only); the trash groups and the Barrow Deeps bosses behind the Brooch of the Wardens from
-- foreverchanges.pro and wowhead.com (item IDs only; as of 2026-12-17 still one group for the three, which
-- drops what was not known yet). Left out: the Barrow Deeps shards, the Heads of Onyxia, the sacks of gems
-- and Draconic for Dummies (quest items and junk, no one wishes for them). Item names and icons come from
-- the game (GameSR.Link).
local _, ns = ...

local LT = {}
ns.LootTables = LT

LT.RAIDS = {
  { key = "ony", name = "Onyxia's Lair", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black", bosses = {
    { name = "Onyxia", items = { 17067, 279047, 278549, 279033, 279032, 279031, 17068, 228162, 228165, 18205, 278552, 228166,
      278551, 18705, 17966, 278553, 278550, 18813, 17078, 278548, 17064, 17075,
      22890, 22891, } },
  } },
  { key = "bd", name = "Barrow Deeps", icon = "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01", bosses = {
    { name = "Chillhowl", items = { 278607, 279493, 278615, 278666, 278555, 278657, 18204, 278611, 278656, 278616, } },
    { name = "Elder Tangleclaw", items = { 278669, 278960, 278961, 278958, 278947, 278962, 278959, 278668, 278963, 279497, } },
    { name = "Khalith the Dreadspinner", items = { 279496, 278934, 278664, 278942, 278936, 278935, 278939, 278660, 278938, 278659, } },
    { name = "Well of Sorrow", items = { 278931, 278661, 279495, 278928, 278929, 278927, 278933, 278667, 278930, 278932, } },
    { name = "Amethrax", items = { 278663, 278914, 278658, 278662, 278918, 278919, 278921, 278614, 278920, 279494, } },
    -- the three bosses behind the Brooch of the Wardens: which of them drops what is not known yet
    { name = "Sonya, Del'lynar, Ravus & Darlissa", items = { 269027, 278981, 278941, 278665, 278670, 278671, 278678, 278924, 278925,
      278937, 278943, 278945, 278951, 278957, 278966, 278969, 278970, 278971, 278975, 278978, 278980, 278985, 279498,
      279499, 279503, } },
    { name = "Trash", items = { 278992, 279511, 279512, 279302, 279304, 279321, 279297, 279300, 279318, } },
  } },
  { key = "hs", name = "Hyjal Summit", icon = "Interface\\Icons\\Spell_Nature_ProtectionformNature", bosses = {
    { name = "Bandalar", items = { 278209, 278513, 278215, 278206, 278202, 18202, 278211, 278207, 278205, 278212, 278210, 278203,
      278214, 278208, 278496, 278213, 278509, 278519, 278204, } },
    { name = "Ancient of Decay", items = { 278251, 278216, 278497, 278270, 279486, 278253, 279485, 278239, 278247, 278511, 278248, 278237,
      278236, 278240, 278271, 279484, 278250, 278238, 272403, 278217, } },
    { name = "Time-Lost Battalion", items = { 278498, 278539, 278269, 278256, 278255, 278254, 278268, 278258, 278267, 278266, 278520, 278526,
      278259, 278218, 278257, 278263, 279489, 278264, 278260, } },
    { name = "Sylvestris Dusksong", items = { 278296, 278272, 278275, 278294, 18203, 278219, 278295, 278537, 278277, 278499, 278278, 278547,
      278273, 278546, 278298, 278220, 278274, 278280, 278297, } },
    { name = "Old Gloomlurker", items = { 278416, 278503, 278227, 278424, 278422, 278426, 278417, 278508, 278413, 278414, 278419, 278425,
      278420, 278514, 278421, 278418, 278510, 278226, } },
    { name = "Gharalis the Abyssal", items = { 280206, 278435, 279492, 278428, 278545, 278504, 278228, 278432, 278436, 278433, 278439, 278431,
      278430, 278438, 278434, 279491, 278442, 278440, } },
    { name = "Kathris the Haunted", items = { 279030, 279029, 279028, 278474, 278450, 278505, 278463, 278229, 278449, 278445, 278453, } },
    { name = "Anara Chillwind", items = { 278300, 278500, 278302, 278221, 278310, 278524, 278308, 278306, 278538, 278301, 278304, 278311,
      278299, 278303, 279487, 278309, 278307, 278305, } },
    { name = "Elder Minderel", items = { 278322, 278222, 278501, 278314, 278313, 278542, 278480, 278316, 278312, 278323, 278318, 278315,
      278319, 278317, 278321, 278541, 278320, 278544, } },
    { name = "Tracker Stillwind", items = { 278412, 279042, 279041, 279040, 278451, 278390, 278411, 278410, 278502, 16665, 278389, 278224, } },
    { name = "Council of Thorns", items = { 278409, 278454, 278408, 278455, 278407, 278443, 279488, 278506, 278456, 278447, 278457, 279490, } },
    { name = "Nythus the Dreambound", items = { 278395, 278405, 278394, 278507, 278429, 278464, 278475, 278461, 278473, 266151, } },
    { name = "The Wild King", items = { 280207, 279026, 279025, 279024, 280213, 278481, 279482, 278477, 278488, 291869, 278487, 278427, } },
    { name = "Trash", items = { 279513, 279518, 279515, 279517, 279514, 279516, 279519, 278392, 278522, } },
  } },
}

-- the raid of a key, nil when unknown
function LT.Raid(key)
  for _, raid in ipairs(LT.RAIDS) do if raid.key == key then return raid end end
  return nil
end

-- the raid and boss an item drops in: raidKey, bossName (nil when on no list)
local where
function LT.Where(id)
  if not where then
    where = {}
    for _, raid in ipairs(LT.RAIDS) do
      for _, boss in ipairs(raid.bosses) do
        for _, item in ipairs(boss.items) do where[item] = where[item] or { raid.key, boss.name } end
      end
    end
  end
  local w = where[id]
  if w then return w[1], w[2] end
  return nil
end

-- The raids' icons, also for the raid planner's raids (Core/RaidGroups.lua: barrow, hyjal, onyxia) and for
-- "all raids": a texture path, nil when there is none
LT.ALIAS = { onyxia = "ony", barrow = "bd", hyjal = "hs" }
LT.ALL_ICON = "Interface\\Icons\\INV_Misc_Map_01"
function LT.IconOf(key)
  if key == "all" then return LT.ALL_ICON end
  local raid = LT.Raid(LT.ALIAS[key] or key)
  return raid and raid.icon or nil
end

-- the icon as text ("|T...|t "), "" when there is none
function LT.IconText(key, size)
  local icon = LT.IconOf(key)
  if not icon then return "" end
  size = size or 16
  return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t "):format(icon, size, size)
end
