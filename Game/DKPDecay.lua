-- The automatic DKP decay: every week on the day and hour the officers set in the DKP rules
-- (config.decayDay 1 = Monday .. 7 = Sunday, 0 = off; config.decayHour), every pool loses config.decay
-- percent. Run by whichever officer is online then (or comes online within CATCH_UP after it): a decay
-- entry with g = "*" and ak = the day ("2026-12-07"). Two officers at once write two, but only the first
-- of a day counts (Core/DKP.lua Pools), and an automatic decay taken back (undo) is not made again.
-- No decay is made up for before the schedule was set (config.decaySet). Local time of the officer.
local _, ns = ...

local D = {}
ns.GameDKPDecay = D

local DAY = 86400
local CATCH_UP = 3 * DAY
local TICK = 300 -- seconds between two looks

-- 1 = Monday .. 7 = Sunday of a time
local function Weekday(t) return (t.wday + 5) % 7 + 1 end

local function At(t, dayShift, hour)
  return time({ year = t.year, month = t.month, day = t.day + dayShift, hour = hour, min = 0, sec = 0 })
end

-- The last time the decay was due (at or before now), nil when it is off
function D.LastDue(config, now)
  if not config or (config.decayDay or 0) < 1 then return nil end
  local t = date("*t", now)
  local back = (Weekday(t) - config.decayDay) % 7
  local due = At(t, -back, config.decayHour)
  if due > now then due = At(t, -back - 7, config.decayHour) end
  return due
end

-- The next time it is due, nil when it is off
function D.NextDue(config, now)
  local last = D.LastDue(config, now)
  if not last then return nil end
  return At(date("*t", last), 7, config.decayHour)
end

function D.Key(due) return date("%Y-%m-%d", due) end

-- The automatic decay of a day, if one was written (taken back or not)
function D.Done(data, key)
  for _, e in pairs(type(data) == "table" and type(data.entries) == "table" and data.entries or {}) do
    if e.k == "decay" and e.ak == key then return e end
  end
  return nil
end

-- Every decay of the ledger, newest first, at most n: { entry, undone = true/nil }
function D.Log(n)
  local data = ns.GameDKP.Data()
  if not data then return {} end
  local list = ns.DKP.Sorted(data)
  local undone = ns.DKP.Undone(list)
  local out = {}
  for i = #list, 1, -1 do
    local e = list[i]
    if e.k == "decay" then
      out[#out + 1] = { entry = e, undone = undone[e.id] }
      if n and #out >= n then break end
    end
  end
  return out
end

local pendingKey

function D.Check()
  local G = ns.GameDKP
  if G.demo or not G.CanEdit() then return end
  local data = G.RealData()
  if not data then return end
  local config = G.Config()
  if (config.decay or 0) <= 0 or (config.decayDay or 0) < 1 then return end
  local now = time()
  local due = D.LastDue(config, now)
  if not due or due < (config.decaySet or 0) or now - due > CATCH_UP then return end
  local key = D.Key(due)
  if D.Done(data, key) or pendingKey == key then return end
  -- a moment later: another officer may be at it, and the guild's ledger may still bring theirs
  pendingKey = key
  C_Timer.After(10 + math.random() * 50, function()
    pendingKey = nil
    if not G.CanEdit() or D.Done(G.RealData(), key) then return end
    local percent = G.Config().decay
    if (percent or 0) <= 0 then return end
    local entry = G.Write("decay", { p = percent, r = ns.L.DKP_REASON_DECAY_AUTO:format(percent), g = "*", ak = key })
    if entry then
      ns.Print(ns.L.DKP_DECAY_AUTO_DONE:format(percent))
      ns.Fire("DKP")
    end
  end)
end

local started
local frame = ns.CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function()
  if started then return end
  started = true
  -- first after the guild's ledger had time to come in, then every few minutes
  C_Timer.After(120, function()
    ns.SafeCall(D.Check)
    C_Timer.NewTicker(TICK, function() ns.SafeCall(D.Check) end)
  end)
end)
