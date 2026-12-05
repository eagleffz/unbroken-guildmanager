-- Call to arms: a member starts a dungeon group now and calls the guild. Every UnbrokenGM user with a
-- character in the dungeon's level range (the one logged in or a twink of theirs in the guild) gets a
-- popup and answers yes or no; the caller sees the answers and invites. Officers switch it on and off for
-- the guild and say who may call (the DKP settings, Core/DKP.lua: cta, ctaWho, ctaPause; sent as DCFG).
-- On the DKP channel (Game/DKP.lua):
--   GUILD:   CTA  {id, d = dungeon key, mn, mx, c = character, cl = class, lv, r = role, nd = {t, h, d}, n = note, e = seconds}
--            CTAX {id}                       the call is over (group full or called off)
--   WHISPER: CTAR {id, a = "yes"|"no", c = character, cl, lv, r = role, tw = true (a twink: relogs)}
local _, ns = ...

local CTA = {}
ns.GameCTA = CTA

CTA.RUN = 300          -- seconds a call runs
CTA.POPUP = 60         -- seconds the popup stays
CTA.MAX_NEED = 4       -- a group of five: the caller and four more
local ROLES = { tank = true, heal = true, dps = true }
CTA.ROLES = { "tank", "heal", "dps" }

CTA.mine = nil         -- the player's own call: { id, dungeon, min, max, char, role, need, note, ends, answers = { {...} } }
CTA.incoming = {}      -- calls of others still running: [id] = call
local lastCall = {}    -- sender key -> GetTime() of their last call (the pause)
local counter = 0

local function G() return ns.GameDKP end
local function Config() return G().Config() end

local function Changed() ns.Fire("CTA") end

-- Whether the guild uses calls to arms at all
function CTA.Enabled() return Config().cta == true end

-- Whether name may call (the officers' choice "all" or "officers")
function CTA.MayCall(name)
  if not CTA.Enabled() then return false end
  name = name or ns.PlayerName()
  if not ns.Roster.IsMember(name) and not G().demo then return false end
  if Config().ctaWho == "officers" then return ns.Roster.IsOfficer(name) == true or G().demo ~= nil end
  return true
end

-- The dungeons to call to (not the raids): { {key, name, min, max}, ... }
function CTA.Dungeons()
  local list = {}
  for _, def in ipairs(ns.Stats.DUNGEONS or ns.Stats.ALL_DUNGEONS or {}) do
    if not def.raid and def.min and def.max then
      local name = ns.UI.DungeonTitle and ns.UI.DungeonTitle(def)
      if type(name) ~= "string" or name == "" or name:match("^#") then name = def.key end
      list[#list + 1] = { key = def.key, name = name, min = def.min, max = def.max }
    end
  end
  return list
end

function CTA.Dungeon(key)
  for _, d in ipairs(CTA.Dungeons()) do if d.key == key then return d end end
  return nil
end

-- The player's characters in the guild: the one logged in first, then the main and the twinks (Game/Twinks.lua)
-- { {name, classFile, level, current = true or nil}, ... }
function CTA.MyChars()
  local me = ns.PlayerName()
  local list, seen = {}, {}
  local function Add(name, classFile, level, current)
    local key = ns.Names.Key(name)
    if seen[key] then return end
    seen[key] = true
    list[#list + 1] = { name = name, classFile = classFile, level = level or 0, current = current }
  end
  local _, classFile = UnitClass("player")
  Add(me, classFile, UnitLevel("player"), true)
  local main, twinks = nil, {}
  if ns.GameTwinks and ns.GameTwinks.FamilyOf then main, twinks = ns.GameTwinks.FamilyOf(me) end
  if main then Add(main.name, main.classFile, main.level) end
  for _, m in ipairs(twinks or {}) do Add(m.name, m.classFile, m.level) end
  return list
end

local function Fits(char, call) return char.level >= call.min and char.level <= call.max end

-- How many other players online have a character in the range: by the one logged in, by a twink only
function CTA.Reach(min, max)
  local mains = ns.GameTwinks and ns.GameTwinks.Mains() or {}
  local meKey = ns.Names.Key(ns.PlayerName())
  local myPlayer = mains[meKey] or meKey
  local online, playerOf = {}, {}
  for _, m in ipairs(ns.Roster.Members()) do
    local player = mains[m.key] or m.key
    playerOf[m.key] = player
    if m.online and player ~= myPlayer then online[player] = online[player] or "none" end
  end
  for _, m in ipairs(ns.Roster.Members()) do
    local player = playerOf[m.key]
    local state = online[player]
    if state and (m.level or 0) >= min and (m.level or 0) <= max then
      if m.online then online[player] = "now" elseif state == "none" then online[player] = "twink" end
    end
  end
  local now, twink = 0, 0
  for _, state in pairs(online) do
    if state == "now" then now = now + 1 elseif state == "twink" then twink = twink + 1 end
  end
  return now, twink
end

local function Clean(s, n) return type(s) == "string" and s:sub(1, n) or nil end
local function Count(v) v = math.floor(tonumber(v) or 0); return math.max(0, math.min(CTA.MAX_NEED, v)) end

-- Starts a call. Returns true, or false and why ("off", "rights", "pause", "dungeon", "need", "running")
function CTA.Start(dungeonKey, char, role, need, note)
  if not CTA.Enabled() then return false, "off" end
  if not CTA.MayCall() then return false, "rights" end
  if CTA.mine and CTA.mine.ends > GetTime() then return false, "running" end
  local d = CTA.Dungeon(dungeonKey)
  if not d then return false, "dungeon" end
  need = { t = Count(need and need.t), h = Count(need and need.h), d = Count(need and need.d) }
  if need.t + need.h + need.d == 0 or need.t + need.h + need.d > CTA.MAX_NEED then return false, "need" end
  local pause = Config().ctaPause * 60
  local key = ns.Names.Key(ns.PlayerName())
  if lastCall[key] and GetTime() - lastCall[key] < pause then return false, "pause" end
  lastCall[key] = GetTime()
  counter = counter + 1
  char = char or CTA.MyChars()[1]
  local id = ("%s#%d#%d"):format(key, ns.Now(), counter)
  CTA.mine = { id = id, dungeon = d.key, min = d.min, max = d.max, char = char, role = ROLES[role] and role or "dps",
    need = need, note = Clean(note, 80) or "", ends = GetTime() + CTA.RUN, answers = {} }
  G().Send("CTA", { id = id, d = d.key, mn = d.min, mx = d.max, c = char.name, cl = char.classFile, lv = char.level,
    r = CTA.mine.role, nd = need, n = CTA.mine.note, e = CTA.RUN }, "GUILD")
  if CTA.ChatOn() then CTA.ChatLine(d, need, CTA.mine.note) end
  Changed()
  return true
end

-- Whether a call goes into the guild chat too: the officers allow it, the player did not leave it out
function CTA.ChatAllowed() return Config().ctaChat == true end
function CTA.ChatOn() return CTA.ChatAllowed() and ns.Settings().ctaChat ~= false end

-- The line in the guild chat, for everyone (also those without UnbrokenGM): where, whom the group needs
function CTA.ChatLine(d, need, note)
  local L = ns.L
  local parts = {}
  if need.t > 0 then parts[#parts + 1] = need.t .. " " .. L.CTA_ROLE_TANK end
  if need.h > 0 then parts[#parts + 1] = need.h .. " " .. L.CTA_ROLE_HEAL end
  if need.d > 0 then parts[#parts + 1] = need.d .. " " .. L.CTA_ROLE_DPS end
  local text = L.CTA_CHAT_LINE:format(d.name, d.min, d.max, table.concat(parts, ", "))
  if note and note ~= "" then text = text .. " \"" .. note .. "\"" end
  text = text:gsub("|", "")
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or rawget(_G, "SendChatMessage")
  if send then pcall(send, text:sub(1, 255), "GUILD") end
end

-- Ends the player's own call (group full or called off)
function CTA.Stop()
  local call = CTA.mine
  if not call then return end
  CTA.mine = nil
  G().Send("CTAX", { id = call.id }, "GUILD")
  Changed()
end

-- Answers a call: yes with a character and role, or no
function CTA.Answer(id, yes, char, role)
  local call = CTA.incoming[id]
  if not call then return end
  CTA.incoming[id] = nil
  local data = { id = id, a = yes and "yes" or "no" }
  if yes and char then
    data.c, data.cl, data.lv = char.name, char.classFile, char.level
    data.r = ROLES[role] and role or "dps"
    data.tw = not char.current or nil
  end
  G().Send("CTAR", data, "WHISPER", call.sender, true)
  Changed()
end

-- No more calls today (the popup's check)
function CTA.MuteToday()
  local s = ns.Settings()
  s.ctaMuted = date("%Y-%m-%d")
end

local function Muted() return ns.Settings().ctaMuted == date("%Y-%m-%d") end

-- Invites an answer's character
function CTA.Invite(name)
  local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or rawget(_G, "InviteUnit")
  if invite then pcall(invite, ns.Names.ToServer(name)) end
end

-- receiving -------------------------------------------------------------------------------------------

G().SYNC.CTA = function(d, sender)
  if not CTA.Enabled() or not CTA.MayCall(sender) then return end
  if type(d.id) ~= "string" or #d.id > 80 or CTA.incoming[d.id] then return end
  local dungeon = CTA.Dungeon(d.d)
  local mn, mx = tonumber(d.mn), tonumber(d.mx)
  if not dungeon or not mn or not mx then return end
  local key = ns.Names.Key(sender)
  local pause = Config().ctaPause * 60
  if lastCall[key] and GetTime() - lastCall[key] < pause then return end
  lastCall[key] = GetTime()
  local nd = type(d.nd) == "table" and d.nd or {}
  local call = { id = d.id, sender = sender, dungeon = dungeon.key, name = dungeon.name, min = mn, max = mx,
    char = Clean(d.c, 60) or sender, classFile = Clean(d.cl, 20), level = tonumber(d.lv) or 0,
    role = ROLES[d.r] and d.r or "dps", need = { t = Count(nd.t), h = Count(nd.h), d = Count(nd.d) },
    note = Clean(d.n, 80) or "", ends = GetTime() + math.min(CTA.RUN, tonumber(d.e) or CTA.RUN) }
  -- the player's characters in the range (the logged in one first)
  local chars, fit = CTA.MyChars(), false
  for _, char in ipairs(chars) do
    char.fits = Fits(char, call)
    if char.fits then fit = true end
  end
  if not fit or Muted() then return end
  call.chars = chars
  CTA.incoming[call.id] = call
  Changed()
  -- (settings.ctaPopup false: the call shows in the tab, no popup; "Meine Chars" > Popups & notices)
  if ns.UI.CallToArms and ns.Settings().ctaPopup ~= false then ns.UI.CallToArms.Popup(call) end
end

G().SYNC.CTAX = function(d)
  if type(d.id) ~= "string" or not CTA.incoming[d.id] then return end
  CTA.incoming[d.id] = nil
  Changed()
  if ns.UI.CallToArms then ns.UI.CallToArms.Closed(d.id) end
end

G().GROUP.CTAR = function(d, sender)
  local call = CTA.mine
  if not call or d.id ~= call.id or call.ends < GetTime() then return end
  local key = ns.Names.Key(sender)
  local answer = { from = sender, yes = d.a == "yes", char = Clean(d.c, 60) or sender, classFile = Clean(d.cl, 20),
    level = tonumber(d.lv) or 0, role = ROLES[d.r] and d.r or "dps", twink = d.tw == true }
  for i, old in ipairs(call.answers) do
    if ns.Names.Key(old.from) == key then table.remove(call.answers, i) break end
  end
  call.answers[#call.answers + 1] = answer
  if answer.yes then
    local play = rawget(_G, "PlaySound")
    if play then pcall(play, SOUNDKIT and SOUNDKIT.READY_CHECK or 8960, "Master") end
  end
  Changed()
end

-- calls that ran out
C_Timer.NewTicker(5, function()
  local now, changed = GetTime(), false
  for id, call in pairs(CTA.incoming) do
    if call.ends < now then CTA.incoming[id] = nil; changed = true end
  end
  if CTA.mine and CTA.mine.ends < now and not CTA.mine.over then CTA.mine.over = true; changed = true end
  if changed then Changed() end
end)

-- /cta: the window to call
SLASH_UNBROKENGMCTA1 = "/cta"
SlashCmdList.UNBROKENGMCTA = function() ns.UI.CallToArms.Toggle() end
