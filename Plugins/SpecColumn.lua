-- Spec column: a column "Spec" in the member list with each member's current talent spec (icon and tree
-- name, e.g. "Feral (Bear)"), from the synced talent data. Built on the member column API of Core/API.lua
-- (UnbrokenGMAPI.RegisterMemberColumn), the way an addon of its own would add one.
-- The column is hidden at first: Members > Customize, then "+" > "Spec".
-- (Unbroken Guildmanager 1.0.0, 2026-12-02: the former separate plugin Guildy_Spec, now part of the addon)

local TEXTS = {
  enUS = { title = "Spec", tip = "The member's current talent spec (main tree), from the synced talent data." },
  deDE = { title = "Spec", tip = "Die aktuelle Talent-Spezialisierung (Hauptbaum) des Mitglieds, aus den abgeglichenen Talentdaten." },
}
local T = TEXTS[GetLocale()] or TEXTS.enUS

local API = UnbrokenGMAPI
if type(API) ~= "table" or type(API.RegisterMemberColumn) ~= "function" or type(API.TalentSpec) ~= "function" then return end

local ICON = "|T%s:14:14:0:0:64:64:5:59:5:59|t "

API.RegisterMemberColumn("SpecColumn", {
  key = "spec",
  title = T.title,
  width = 120,
  optional = true,
  tip = T.tip,
  text = function(m)
    local spec = API.TalentSpec(m)
    if not spec then return "" end
    return (spec.icon and ICON:format(spec.icon) or "") .. (spec.name or "?")
  end,
  -- by the spec's name, members without a known spec at the end
  sort = function(m)
    local spec = API.TalentSpec(m)
    return spec and spec.name or "\255"
  end,
})
