-- The texts of the talent view (UI/TalentView.lua), English and German, added to the language tables like
-- Locales/DKP.lua (other languages read the English ones). The talents' own names come from the client.
local _, ns = ...
ns.LocaleTables = ns.LocaleTables or {}

local TEXTS = {
  enUS = {
    TV_BUTTON = "Talents",
    TV_BUTTON_TIP = "Both specs' talent trees of this character",
    TV_TITLE = "Talents: %s",
    TV_SPEC = "Spec %d",
    TV_ACTIVE = "in use",
    TV_SPEC_TIP = "%s: %d / %d / %d",
    TV_NO_RANKS = "No single talents known of this character yet. They come once the player is online with Unbroken Guildmanager 2.4 or newer, or after an inspect.",
    TV_NO_LAYOUT = "The talent tree of this class is not known yet. It comes once a member of this class is online with Unbroken Guildmanager 2.4 or newer, or after an inspect of one.",
    TV_ONE_SPEC = "Only the spec in use is known.",
    TV_AS_OF = "As of %s · %s",
    TV_SRC_self = "from the player",
    TV_SRC_seen = "inspected",
    TV_SRC_relay = "passed on",
    TV_SRC_api = "from the armory",
    TV_RANK = "Rank %d/%d",
  },
  deDE = {
    TV_BUTTON = "Talente",
    TV_BUTTON_TIP = "Die Talentbäume beider Specs dieses Charakters",
    TV_TITLE = "Talente: %s",
    TV_SPEC = "Spec %d",
    TV_ACTIVE = "aktiv",
    TV_SPEC_TIP = "%s: %d / %d / %d",
    TV_NO_RANKS = "Von diesem Charakter sind noch keine einzelnen Talente bekannt. Sie kommen, sobald der Spieler mit Unbroken Guildmanager 2.4 oder neuer online ist, oder nach einem Betrachten.",
    TV_NO_LAYOUT = "Der Talentbaum dieser Klasse ist noch nicht bekannt. Er kommt, sobald ein Mitglied dieser Klasse mit Unbroken Guildmanager 2.4 oder neuer online ist, oder nach dem Betrachten eines solchen.",
    TV_ONE_SPEC = "Nur der aktive Spec ist bekannt.",
    TV_AS_OF = "Stand %s · %s",
    TV_SRC_self = "vom Spieler",
    TV_SRC_seen = "betrachtet",
    TV_SRC_relay = "weitergereicht",
    TV_SRC_api = "aus dem Arsenal",
    TV_RANK = "Rang %d/%d",
  },
}

for code, texts in pairs(TEXTS) do
  local target = ns.LocaleTables[code]
  if target then
    for key, text in pairs(texts) do target[key] = text end
  end
end
