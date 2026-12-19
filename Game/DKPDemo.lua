-- Demo mode of the DKP manager, for trying everything alone and without risk:
--   /dkp demo        on / off
--   /dkp demo loot   a corpse with epic items opens the loot master window
--   /dkp demo boss   a boss kill (DKP to the demo raid)
--   /dkp demo lc     the same with the loot council (also /lc demo): invented answers and votes
-- While it is on, GameDKP.Data() is a ledger of its own in memory (Game/DKP.lua): nothing is stored or
-- sent to the guild, the group messages stay on this client, the player may do what officers do, and
-- invented raiders bid in auctions and roll in rolls. Off again, everything is as before.
local _, ns = ...
local GameDKP = ns.GameDKP

local Demo = {}
ns.GameDKPDemo = Demo

-- the invented raiders: Forever's "First Last" names, one or two of each class
local PEOPLE = {
  { "Brakka Steinfaust", "WARRIOR" }, { "Tormund Eisenwall", "WARRIOR" }, { "Liora Sonnenglanz", "PALADIN" },
  { "Kael Dornhart", "HUNTER" }, { "Vexa Schattenklinge", "ROGUE" }, { "Selene Morgentau", "PRIEST" },
  { "Aldric Lichtwacht", "PRIEST" }, { "Zuljin Donnerruf", "SHAMAN" }, { "Mirella Frostweber", "MAGE" },
  { "Orrin Glutfeder", "MAGE" }, { "Morgana Aschenherz", "WARLOCK" }, { "Fenris Mondklaue", "DRUID" },
  { "Ysolde Wildblatt", "DRUID" }, { "Garrok Blutaxt", "WARRIOR" },
}
-- epic items for the loot (shown by the game when it knows them, else by the name here)
local ITEMS = {
  { 18814, "Choker of the Fire Lord" }, { 17076, "Bonereaver's Edge" }, { 16922, "Leggings of Transcendence" },
  { 18205, "Eskhandar's Collar" }, { 17063, "Band of Accuria" },
}

Demo.PEOPLE, Demo.ITEMS = PEOPLE, ITEMS -- (the soft reserve demo, Game/SoftRes.lua)

local function Link(id, name)
  local link = select(2, ns.Try(rawget(_G, "GetItemInfo"), id))
  if type(link) == "string" then return link end
  return ("|cffa335ee|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(id, name)
end

local function Seed(demo)
  demo.people = {}
  for _, person in ipairs(PEOPLE) do
    local name = person[1]
    demo.people[ns.Names.Key(name)] = { name = name, key = ns.Names.Key(name), classFile = person[2], online = true, level = 60 }
  end
  -- two planned groups, each with a pool of its own: a 20 with everyone, a 10 with the first nine
  local function Plan(size, name, when, count)
    local group = ns.GameRaidGroups.New(size, name)
    if not group then return nil end
    return ns.GameRaidGroups.Change(group.id, function(copy)
      copy.when = when
      copy.members = { { n = ns.PlayerName(), r = "dps" } }
      for i, person in ipairs(PEOPLE) do
        if i <= count then
          local role = (person[2] == "WARRIOR" and #copy.members < 3) and "tank" or ns.RaidGroups.DefaultRole(person[2])
          copy.members[#copy.members + 1] = { n = person[1], r = role }
        end
      end
    end)
  end
  local hyjal = Plan(20, "Demo: Hyjal", "Mi 20:00", #PEOPLE)
  local barrow = Plan(10, "Demo: Barrow", "So 19:00", 9)
  -- a short history in each pool: raid evenings, some loot, a correction; a little in the general one
  local function History(group, nights, bossDkp, charges)
    if not group then return end
    local names = {}
    for _, entry in ipairs(group.members) do names[#names + 1] = entry.n end
    for night = 1, nights do
      GameDKP.Award(names, 5, ns.L.DKP_REASON_ONTIME .. " (Demo " .. night .. ")", group.id)
      GameDKP.Award(names, bossDkp, ns.L.DKP_REASON_BOSS:format(group.name) .. " (Demo " .. night .. ")", group.id)
      GameDKP.Award(names, 5, ns.L.DKP_REASON_FINISH .. " (Demo " .. night .. ")", group.id)
    end
    for i = 1, charges do
      local person = group.members[i * 2 + 1]
      local item = ITEMS[(i - 1) % #ITEMS + 1]
      if person then GameDKP.Charge(person.n, 10 + i * 5, Link(item[1], item[2]), ns.L.DKP_REASON_AUCTION, group.id) end
    end
  end
  History(hyjal, 3, 10, 4)
  History(barrow, 2, 15, 2)
  GameDKP.Adjust({ PEOPLE[2][1] }, 15, ns.L.DKP_REASON_MANUAL, "")
  demo.group = hyjal and hyjal.id
end

local function Reset()
  GameDKP.session, GameDKP.active, GameDKP.loot = nil, nil, {}
  ns.Fire("DKP_SESSION")
  ns.Fire("DKP_ACTIVE")
  ns.Fire("DKP_LOOT", false)
end

function Demo.On() return GameDKP.demo ~= nil end

function Demo.Toggle()
  Reset()
  if GameDKP.demo then
    GameDKP.demo = nil
    GameDKP.Changed()
    if ns.GameSR then ns.GameSR.DemoOff() end
    ns.Print(ns.L.DKP_DEMO_OFF)
    return
  end
  if not Demo.Allowed() then
    ns.Print(ns.L.DKP_DEMO_OFFICERS)
    return
  end
  GameDKP.demo = { entries = {}, plan = { groups = {} } }
  Seed(GameDKP.demo)
  GameDKP.Changed()
  ns.Print(ns.L.DKP_DEMO_ON)
end

-- Every demo off at once: the DKP demo (with the loot council's) and the soft reserve demo; true when one ran
function Demo.StopAll()
  local any = false
  if GameDKP.demo then
    Demo.Toggle() -- (off; it ends the soft reserve demo as well)
    any = true
  end
  if ns.GameSR and ns.GameSR.DemoOn() then
    ns.GameSR.DemoOff()
    any = true
  end
  if ns.GameRaidCheck and ns.GameRaidCheck.demo then
    ns.GameRaidCheck.DemoToggle(false)
    any = true
  end
  if ns.GameRaidCDs and ns.GameRaidCDs.demo then
    ns.GameRaidCDs.DemoToggle(false)
    any = true
  end
  ns.Print(any and ns.L.DEMO_ALL_OFF or ns.L.DEMO_NONE)
  ns.Fire("DEMO")
  return any
end

-- whether any demo runs
function Demo.Any()
  return GameDKP.demo ~= nil or (ns.GameSR ~= nil and ns.GameSR.DemoOn())
end

local function EnsureRaid()
  -- the demo's raid runs for its 20 group, so its DKP pool counts
  if GameDKP.Raid() then return end
  local id = GameDKP.demo and GameDKP.demo.group
  if id and ns.GameRaidGroups.Get(id) then ns.GameRaidGroups.StartRaid(id) else GameDKP.StartRaid(nil, "Demo") end
end

-- A corpse with three of the items
function Demo.Loot()
  if not GameDKP.demo then Demo.Toggle() end
  if not GameDKP.demo then return end
  EnsureRaid()
  -- a corpse of its own each time: its items become the raid's open items as with real loot
  GameDKP.loot = {}
  local raid = GameDKP.Raid()
  local corpse = "demo" .. GetTime()
  -- (the loot council demo: items of its loot list, Seed below)
  local pool = GameDKP.demo.lcDrops or ITEMS
  for i = 1, 3 do
    local item = pool[math.random(#pool)]
    local key = corpse .. ":" .. i .. ":" .. item[1]
    local link = Link(item[1], item[2])
    GameDKP.loot[i] = { key = key, link = link, slot = nil }
    if raid then raid.open[key] = { key = key, link = link, at = ns.Now() } end
  end
  ns.Fire("DKP_LOOT", true)
  ns.Fire("DKP_RAID")
end

function Demo.Boss()
  if not GameDKP.demo then Demo.Toggle() end
  if not GameDKP.demo then return end
  EnsureRaid()
  GameDKP.OnEncounterEnd(math.random(100000, 999999), "Demo-Boss", 0, 0, 1)
end

-- Demo mode is for officers only (it can always be turned off again)
function Demo.Allowed()
  return ns.Roster.IsOfficer(ns.PlayerName()) == true
end

function Demo.Command(rest)
  rest = (rest or ""):lower()
  if not GameDKP.demo and not Demo.Allowed() then
    ns.Print(ns.L.DKP_DEMO_OFFICERS)
    return
  end
  if rest == "loot" then
    Demo.Loot()
  elseif rest == "lc" or rest == "council" then
    Demo.LC()
  elseif rest == "boss" then
    Demo.Boss()
  elseif rest == "wipe" then
    -- an invented officer asks for a full wipe: the popup to agree (only the demo's DKP goes)
    if not GameDKP.demo then Demo.Toggle() end
    GameDKP.DemoWipeAsk()
  else
    Demo.Toggle()
  end
end

-- the invented raiders at a session ------------------------------------------------------------------

-- Raiders of the running raid's group only (others have no DKP in its pool), the player left out
local function Bots(count)
  local list = {}
  local raid = GameDKP.Raid()
  local group = raid and raid.group and ns.GameRaidGroups.Get(raid.group)
  for _, person in ipairs(PEOPLE) do
    if not group or ns.RaidGroups.Has(group, person[1]) then list[#list + 1] = person[1] end
  end
  for i = #list, 2, -1 do
    local j = math.random(i)
    list[i], list[j] = list[j], list[i]
  end
  for i = #list, count + 1, -1 do list[i] = nil end
  return list
end

local function Live(sid)
  local s = GameDKP.session
  return GameDKP.demo and s and s.sid == sid and not s.closed and not s.done
end

-- Some raiders bid in turns, each up to part of their balance
local function Auction(s)
  local seconds = math.max(4, s.ends - GetTime() - 2)
  for _, name in ipairs(Bots(math.random(3, 6))) do
    -- up to part of their DKP in the item's pool (at least the lowest bid, when they have that much)
    local balance = GameDKP.Balance(name, s.pool)
    local limit = math.min(balance, math.max(s.minBid, math.floor(balance * (0.3 + math.random() * 0.6))))
    local function Try(delay)
      C_Timer.After(delay, function()
        if not Live(s.sid) then return end
        local best = ns.DKP.Highest(s)
        if best and ns.Names.Same(best.name, name) then return end
        local amount = ns.DKP.NextBid(s) + s.step * math.random(0, 2)
        if amount > limit then return end
        GameDKP.Dispatch("BID", { s = s.sid, a = amount }, name, "SELF", false)
        -- maybe again later, when someone outbid them
        if math.random() < 0.7 then Try(1.5 + math.random() * seconds / 3) end
      end)
    end
    Try(1 + math.random() * seconds * 0.6)
  end
end

-- Most raiders roll, some pass
local function Roll(s)
  local seconds = math.max(3, s.ends - GetTime() - 2)
  -- a reroll: the tied raiders roll again (the player rolls by hand)
  local who = Bots(math.random(5, 10))
  if s.only then
    who = {}
    for _, name in pairs(s.only) do
      if not ns.Names.Same(name, ns.PlayerName()) then who[#who + 1] = name end
    end
  end
  -- now and then two raiders roll the same top number, so the tie and its reroll can be tried
  local tieValue = not s.only and math.random() < 0.35 and math.random(96, 100) or nil
  for i, name in ipairs(who) do
    C_Timer.After(0.5 + math.random() * seconds * 0.8, function()
      if not Live(s.sid) then return end
      if tieValue and i <= 2 then
        GameDKP.CountRoll(name, "ms", tieValue)
        return
      end
      local luck = math.random()
      if luck < 0.12 then
        GameDKP.Dispatch("PASS", { s = s.sid }, name, "SELF", false)
      else
        local kind = luck < 0.75 and "ms" or "os"
        -- (below the tie, so it stays the top)
        local high = tieValue and math.min(ns.DKP.ROLL_RANGE[kind], tieValue - 1) or ns.DKP.ROLL_RANGE[kind]
        GameDKP.CountRoll(name, kind, math.random(1, high))
      end
    end)
  end
end

local lastSid
ns.On("DKP_SESSION", function()
  local s = GameDKP.session
  if not GameDKP.demo or not s or s.sid == lastSid then return end
  lastSid = s.sid
  if s.mode == "bid" then Auction(s) else Roll(s) end
end)

-- the loot council demo ---------------------------------------------------------------------------------
-- /dkp demo lc (or /lc demo): the demo with the loot council as its loot system (a setting of the demo's
-- own, demo.config: the guild's stays as it is), three invented raiders in its council and a corpse.
-- An item put up for the council: the invented raiders answer within its time, the council votes.

local NOTES = { "", "", "", "2/8 T2", "BiS", "Main spec", "for my tank set", "upgrade over the blue one" }

-- The loot lists of the demo (Game/LootWish.lua, Game/WishList.lua): a roster for everyone with the
-- council's class priorities, wishes of the invented raiders and the player, a few log lines, a note, and
-- general wish lists; the corpse drops items of Barrow Deeps then, so all of it shows in the windows.
local LC_ITEMS = {
  { 278934, "Dreadspun Legwraps" }, { 278933, "Riptide Pendant" }, { 278659, "Webwoven Sash" },
  { 278938, "Venomclasp Gauntlets" }, { 278992, "Barrow Bastion" }, { 278961, "Earthshaker Sabatons" },
}
local PRIOS = {
  [278934] = { { "MAGE", 0 }, { "WARLOCK", 0 }, { "PRIEST", 3 } },
  [278933] = { { "ROGUE", 0 }, { "HUNTER", 0 }, { "WARRIOR", 2 } },
  [278659] = { { "PRIEST", 1 }, { "MAGE", 0 } },
  [278938] = { { "WARRIOR", 3 }, { "PALADIN", 2 } },
  [278992] = { { "WARRIOR", 3 }, { "PALADIN", 2 } },
  [278961] = { { "WARRIOR", 3 }, { "PALADIN", 1 } },
}
-- by PEOPLE index (0: the player): the roster's wishes, the general wish list (id, got)
local WISHES = {
  [9] = { 278934, 278659 }, [10] = { 278659, 278934 }, [11] = { 278934 }, [5] = { 278933 },
  [1] = { 278938, 278992, 278961 }, [3] = { 278992 }, [6] = { 278659 }, [0] = { 278933 },
}
local GENERAL = {
  [4] = { { 278933 }, { 17076 } }, [7] = { { 278934 }, { 278659, true } }, [2] = { { 278992 }, { 278961 } },
  [14] = { { 278938 } }, [11] = { { 18814 }, { 278934 } }, [0] = { { 18814 }, { 278934 } },
}

local function SeedLists(demo)
  local now = ns.Now()
  local rk = "demo"
  local c = demo.lcouncil
  local function NameOf(i) return i == 0 and ns.PlayerName() or PEOPLE[i][1] end
  c.rosters = { [rk] = { k = rk, ts = now - 86400 * 7, by = ns.PlayerName(), n = ns.L.DKP_DEMO_ROSTER, max = 5, m = {}, pl = {} } }
  c.lprio, c.wishes, c.wlog = {}, {}, {}
  for id, list in pairs(PRIOS) do
    c.lprio[rk .. "#" .. id] = { k = rk .. "#" .. id, ts = now - 86400 * 5, by = PEOPLE[1][1], l = list }
    c.wlog["demo-p-" .. id] = { k = "demo-p-" .. id, ts = now - 86400 * 5, by = PEOPLE[1][1], r = rk, a = "prio", i = id, l = list }
  end
  local n = 0
  for i, ids in pairs(WISHES) do
    local name = NameOf(i)
    local k = rk .. "#bd#" .. ns.Names.Key(name)
    c.wishes[k] = { k = k, ts = now - 86400 * 3, by = name, i = ids }
    for place, id in ipairs(ids) do
      n = n + 1
      local ts = now - 86400 * (2 + (n % 9))
      c.wlog["demo-w-" .. n] = { k = "demo-w-" .. n, ts = ts, by = name, r = rk, a = "add", i = id, p = place, d = "bd" }
    end
  end
  -- the council's note on an item
  c.prio[278992] = { id = 278992, ts = now - 86400 * 4, by = PEOPLE[1][1], t = ns.L.DKP_DEMO_NOTE }
  -- the general wish lists
  demo.gwish = {}
  for i, list in pairs(GENERAL) do
    local name = NameOf(i)
    local entries = {}
    for place, e in ipairs(list) do
      entries[place] = { e[1], now - 86400 * (10 + place), e[2] and now - 86400 or 0,
        place == 1 and i == 7 and ns.L.DKP_DEMO_WISHNOTE or "", place == 1 and 1 or (place == 2 and 2 or 3) }
    end
    demo.gwish[ns.Names.Key(name)] = { k = ns.Names.Key(name), ts = now - 86400, by = name, i = entries }
  end
  demo.lcDrops = LC_ITEMS -- (not lcItems: the items up, Game/LootCouncil.lua)
end

function Demo.LC()
  if not GameDKP.demo then Demo.Toggle() end
  local demo = GameDKP.demo
  if not demo then return end
  demo.config = { system = "lc", lcTime = 45, lcPoints = true }
  -- the council: the player (an officer) and three invented raiders
  demo.lcouncil = { council = { ts = ns.Now(), by = "Demo", names = { PEOPLE[1][1], PEOPLE[6][1], PEOPLE[9][1] }, resp = {} },
    prio = {} }
  SeedLists(demo)
  GameDKP.Changed()
  ns.Fire("LC")
  ns.Print(ns.L.DKP_DEMO_LC_ON)
  Demo.Loot()
end

local function LcLive(sid)
  local item = GameDKP.demo and ns.GameLC.Get(sid)
  return item and not item.done and item or nil
end

-- An item up for the council: most invented raiders answer (some pass), each now and then with a note and
-- the item they wear; then the invented council votes for one of the best answers
function Demo.Council(item)
  local seconds = math.max(8, ns.GameLC.Left(item) * 0.7)
  local sid = item.sid
  for _, person in ipairs(PEOPLE) do
    local luck = math.random()
    local r = luck < 0.15 and 1 or luck < 0.45 and 2 or luck < 0.65 and 3 or luck < 0.85 and 4 or 5
    local worn = math.random() < 0.6 and { ITEMS[math.random(#ITEMS)][1] } or {}
    C_Timer.After(1 + math.random() * seconds, function()
      if not LcLive(sid) then return end
      GameDKP.Dispatch("LCR", { i = sid, r = r, t = r < 5 and NOTES[math.random(#NOTES)] or nil, e = worn },
        person[1], "SELF", false)
    end)
  end
  local council = GameDKP.demo and GameDKP.demo.lcouncil and GameDKP.demo.lcouncil.council
  for _, voter in ipairs(council and council.names or {}) do
    C_Timer.After(seconds + 1 + math.random() * 5, function()
      local live = LcLive(sid)
      if not live then return end
      -- one of the best answers (a vote among the top two answer kinds)
      local list = ns.GameLC.Candidates(live)
      local pick = {}
      local best = list[1] and list[1].r
      for _, cand in ipairs(list) do
        if cand.r < ns.GameLC.PASS and best and cand.r <= best + 1 then pick[#pick + 1] = cand.name end
      end
      if #pick == 0 then return end
      GameDKP.Dispatch("LCV", { i = sid, c = pick[math.random(#pick)] }, voter, "SELF", false)
    end)
  end
end
