-- Raid cooldowns, the rules (no game calls): the long cooldowns tracked (CD-04), checking the RCD
-- messages of others, and the bars in their fixed order (CD-01, CD-02, CD-07). Reading, sending and
-- receiving: Game/RaidCooldowns.lua; the bars: UI/RaidCooldowns.lua.
local _, ns = ...

local RCD = {}
ns.RaidCDs = RCD

RCD.MAX_SPELLS = 20      -- spells in one message, more are thrown away
RCD.MAX_AHEAD = 2 * 3600 -- "ready at" at most this far ahead
RCD.ROWS = 18            -- bars in a column (settings.raidCDsRows)

-- The spells at the start (the document's list). key: rank 1's ID (as text in messages: json.lua breaks on
-- numbers as keys); ranks: every rank's ID (learned: any of them, CD-04); cd: the cooldown in seconds, a
-- start value only (the client's counts); talent: from a talent (players without the Guildmanager get no
-- grey bar for it); casts: other spell IDs whose cast starts it; items: items whose cooldown it is.
-- Names and icons come from the client in its language.
RCD.SPELLS = {
  { key = "20484", class = "DRUID", cd = 1800, ranks = { 20484, 20739, 20742, 20747, 20748 } },  -- Rebirth
  { key = "29166", class = "DRUID", cd = 360, ranks = { 29166 } },                               -- Innervate
  { key = "740", class = "DRUID", cd = 300, ranks = { 740, 8918, 9862, 9863 } },                 -- Tranquility
  { key = "633", class = "PALADIN", cd = 3600, ranks = { 633, 2800, 10310 } },                   -- Lay on Hands
  { key = "19752", class = "PALADIN", cd = 3600, ranks = { 19752 } },                            -- Divine Intervention
  { key = "1022", class = "PALADIN", cd = 300, ranks = { 1022, 5599, 10278 } },                  -- Blessing of Protection
  { key = "20608", class = "SHAMAN", cd = 3600, ranks = { 20608 }, casts = { 21169 } },          -- Reincarnation
  { key = "16190", class = "SHAMAN", cd = 300, talent = true, ranks = { 16190, 17354, 17359 } }, -- Mana Tide Totem
  -- Soulstone Resurrection: learned with Create Soulstone; the cooldown is the soulstone's
  { key = "20707", class = "WARLOCK", cd = 1800, ranks = { 693, 20752, 20755, 20756, 20757 },
    casts = { 20707, 20762, 20763, 20764, 20765 }, items = { 5232, 16892, 16893, 16895, 16896 } },
  { key = "10060", class = "PRIEST", cd = 180, talent = true, ranks = { 10060 } },               -- Power Infusion
  { key = "871", class = "WARRIOR", cd = 900, ranks = { 871 } },                                 -- Shield Wall
  { key = "12975", class = "WARRIOR", cd = 180, talent = true, ranks = { 12975 } },              -- Last Stand
}

-- The spells tracked: the list's and the ones added by ID (settings.raidCDsOwn, CD-09; their class is
-- unknown: only reports show them)
function RCD.Defs(own)
  local list = {}
  local seen = {}
  for i, def in ipairs(RCD.SPELLS) do
    def.order = i
    list[#list + 1] = def
    seen[def.key] = true
  end
  for _, key in ipairs(own or {}) do
    local id = tonumber(key)
    if id and not seen[tostring(id)] then
      seen[tostring(id)] = true
      list[#list + 1] = { key = tostring(id), cd = 0, ranks = { id }, added = true, order = 100 + #list }
    end
  end
  return list
end

-- The def of a spell ID: its own, a rank's or a cast's
function RCD.DefOf(defs, id)
  for _, def in ipairs(defs) do
    if def.key == tostring(id) then return def end
    for _, r in ipairs(def.ranks) do if r == id then return def end end
    for _, c in ipairs(def.casts or {}) do if c == id then return def end end
  end
end

-- Checks an RCD message: { s = { [key] = readyAt (0 ready) }, o = oil until (0 none) }. Returns the clean
-- state or nil (CD: at most 20 spells, "ready at" at most 2 hours ahead, else thrown away).
function RCD.Check(d, now)
  if type(d) ~= "table" or type(d.s) ~= "table" then return nil end
  local s, count = {}, 0
  for key, at in pairs(d.s) do
    count = count + 1
    if count > RCD.MAX_SPELLS then return nil end
    if type(key) ~= "string" or not key:match("^%d+$") or #key > 8 then return nil end
    if type(at) ~= "number" or at < 0 or at > now + RCD.MAX_AHEAD then return nil end
    s[key] = (at > now) and math.floor(at) or 0
  end
  local o = d.o
  if type(o) ~= "number" or o < 0 or o > now + RCD.MAX_AHEAD then o = nil end
  return { s = s, o = o }
end

-- Checks an RCDQ message: { w = { "5209", … } }; returns the IDs asked for (text) or an empty list
function RCD.CheckAsk(d)
  local list = {}
  if type(d) ~= "table" or type(d.w) ~= "table" then return list end
  for i, key in ipairs(d.w) do
    if i > RCD.MAX_SPELLS then break end
    if type(key) == "string" and key:match("^%d+$") and #key <= 8 then list[#list + 1] = key end
  end
  return list
end

local function First(name) return (name or ""):match("^(%S+)") or name or "" end
RCD.First = First

-- The bars (CD-01, CD-02, CD-07): for each member of the group, each spell not switched off:
--   a report from the member: a bar for each spell in it, "ready" or "running" (readyAt)
--   no report: a grey "unknown" bar for the class's spells that come without a talent
-- members: { name, key, classFile }; states: [key] = { s, ts, o }; manual: [key][spellKey] = readyAt (0
-- cleared), set by hand on this screen only (CD-13). Sorted by spell (the list's order), then name.
function RCD.Bars(members, states, defs, opts)
  opts = opts or {}
  local now, off, manual = opts.now or 0, opts.off or {}, opts.manual or {}
  local bars = {}
  for _, m in ipairs(members) do
    local state = states[m.key]
    for _, def in ipairs(defs) do
      if not off[def.key] then
        local at = state and state.s and state.s[def.key]
        local hand = manual[m.key] and manual[m.key][def.key]
        local bar
        if at ~= nil or (hand ~= nil and (state or def.class == m.classFile)) then
          local readyAt = at or 0
          if hand ~= nil then readyAt = hand end
          bar = { status = readyAt > now and "running" or "ready", readyAt = readyAt, manual = hand ~= nil }
        elseif not state and def.class and def.class == m.classFile and not def.talent then
          bar = { status = "unknown" }
        end
        if bar then
          bar.def, bar.name, bar.key, bar.classFile = def, m.name, m.key, m.classFile
          bar.ts = state and state.ts
          bars[#bars + 1] = bar
        end
      end
    end
  end
  table.sort(bars, function(a, b)
    if a.def.order ~= b.def.order then return a.def.order < b.def.order end
    return a.name < b.name
  end)
  return bars
end

-- How many of a spell are ready (the raid bar's line): { [key] = { ready, all } }
function RCD.Count(bars)
  local count = {}
  for _, bar in ipairs(bars) do
    local c = count[bar.def.key] or { ready = 0, all = 0 }
    count[bar.def.key] = c
    c.all = c.all + 1
    if bar.status == "ready" then c.ready = c.ready + 1 end
  end
  return count
end
