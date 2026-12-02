-- Sounds of a loot session (Game/DKP.lua), the game's own sound kits, on the master channel so they are
-- heard with the effects off. Off for this player with /dkp sound (settings.dkpSound = false).
--   everyone:        an item is up · outbid · the last seconds · won · not won
--   the loot master: a bid or roll came in · the time is up
local _, ns = ...

local Sounds = {}
ns.UI.DKPSounds = Sounds

-- SOUNDKIT names in order, the first one this client has plays (stand-ins as in auxLoot's Sound.lua);
-- the number at the end is the classic id for clients without SOUNDKIT
local KITS = {
  start = { "READY_CHECK", "IG_PLAYER_INVITE", 8960 },
  outbid = { "RAID_WARNING", "TELL_MESSAGE", 8959 },
  hurry = { "ALARM_CLOCK_WARNING_3", "MAP_PING", 12889 },
  won = { "UI_EPICLOOT_TOAST", "LEVELUPSOUND", "LEVEL_UP", 888 },
  lost = { "IG_QUEST_LOG_CLOSE", 846 },
  incoming = { "IG_MAINMENU_OPTION_CHECKBOX_ON", "MAP_PING", 856 },
  tick = { "IG_MAINMENU_OPTION_CHECKBOX_ON", "MAP_PING", 856 },
  closed = { "AUCTION_WINDOW_CLOSE", "IG_QUEST_LOG_OPEN", 5275 },
  given = { "LOOT_WINDOW_COIN_SOUND", "IG_BACKPACK_OPEN", 120 },
  remind = { "MAP_PING", "TELL_MESSAGE", 3175 },
}

local function Id(kit)
  local kits = rawget(_G, "SOUNDKIT")
  for _, name in ipairs(kit) do
    if type(name) == "number" then return name end
    if kits and kits[name] then return kits[name] end
  end
  return nil
end

function Sounds.On()
  return ns.Settings().dkpSound ~= false
end

function Sounds.Toggle()
  local settings = ns.Settings()
  settings.dkpSound = (settings.dkpSound == false) and nil or false
  ns.Print(Sounds.On() and ns.L.DKP_SOUND_ON or ns.L.DKP_SOUND_OFF)
  if Sounds.On() then Sounds.Play("start") end
end

local lastPlayed = {}
function Sounds.Play(kind)
  if not Sounds.On() then return end
  local kit = KITS[kind]
  if not kit then return end
  -- the same sound not twice within a moment (a burst of bids)
  local now = GetTime()
  if lastPlayed[kind] and now - lastPlayed[kind] < 0.6 then return end
  lastPlayed[kind] = now
  local id = Id(kit)
  if id then pcall(PlaySound, id, "Master") end
end

-- everyone: the item up for them --------------------------------------------------------------------
local seen = {} -- what was heard of the session: { sid, leading, result, hurry }

ns.On("DKP_ACTIVE", function()
  local a = ns.GameDKP.active
  if not a then return end
  if seen.sid ~= a.sid then
    seen = { sid = a.sid }
    Sounds.Play("start")
  end
  local me = ns.PlayerName()
  -- outbid: the highest bid was mine and is someone else's now
  local leading = a.high and ns.Names.Same(a.high.name, me) or false
  if seen.leading and not leading and a.high then Sounds.Play("outbid") end
  seen.leading = leading
  if a.result and not seen.result then
    seen.result = true
    if a.result.winner and ns.Names.Same(a.result.winner, me) then
      Sounds.Play("won")
    elseif a.mine and a.mine ~= "pass" then
      Sounds.Play("lost")
    end
  end
end)

-- the last seconds, once per session, for those who have not passed
local ticker = C_Timer.NewTicker(0.5, function()
  local a = ns.GameDKP.active
  if not a or a.result or seen.sid ~= a.sid or seen.hurry or a.mine == "pass" then return end
  local left = (a.ends or 0) - GetTime()
  if left > 0 and left <= 5 then
    seen.hurry = true
    Sounds.Play("hurry")
  end
end)
Sounds.ticker = ticker

-- the loot master -----------------------------------------------------------------------------------
local lm = {} -- { sid, count, closed }

ns.On("DKP_SESSION", function()
  local s = ns.GameDKP.session
  if not s then return end
  local count = #s.bids
  for _, roll in pairs(s.rolls) do if roll.value then count = count + 1 end end
  if lm.sid ~= s.sid then
    lm = { sid = s.sid, count = count, closed = s.closed }
    return
  end
  if count > lm.count then Sounds.Play("incoming") end
  lm.count = count
  if s.closed and not lm.closed and not s.done then Sounds.Play("closed") end
  lm.closed = s.closed
end)

-- the loot master: the last three seconds tick, an item handed out
ns.On("DKP_TICK", function(left) if left and left <= 3 then Sounds.Play("tick") end end)
ns.On("DKP_GIVEN", function() Sounds.Play("given") end)
