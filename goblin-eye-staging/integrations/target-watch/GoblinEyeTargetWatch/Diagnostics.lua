local addonName, addon = ...

-- Small logs saved with the settings and written on /reload or logout:
-- nameplate arrivals, this addon's errors and blocked actions, and what WoW
-- gives the newer features (minimap markers, damage meter).
local plates, errors = {}, {}
addon.probeLog = {}

local function text(value)
    if issecretvalue and issecretvalue(value) then return "<secret>" end
    return tostring(value)
end

local function push(log, line, cap)
    log[#log + 1] = line
    while #log > cap do table.remove(log, 1) end
end

function addon.Probe(line)
    push(addon.probeLog, date("%H:%M:%S ") .. line, 40)
end

-- The tracker keys each vote by the lifetime of a nameplate contact. Reusing
-- a nameplate token or a radar slot cannot transfer votes to a new enemy.
local focusCounts, pendingFocus, teamFocus = {}, nil, nil
local focusNames, teamLines = {}, {}
local nextSample, lastLine, lastWritten = 0, nil, 0

-- Healer watch: two or more enemy players targeting one allied healer. WoW's
-- group role, the battleground scoreboard, or the teammate's own habit of
-- keeping teammates targeted names the healers; no setup. A call needs two
-- samples in a row and ends after two samples without it.
local pressure, pendingHealer, healerMisses = nil, nil, 0
-- Per teammate name: samples with a target, and how many of those targeted a
-- teammate. Halved at 60 so the share follows recent play.
local targetHabits = {}
-- Per enemy contact: the first name of the teammate it targets.
local enemyTargets = {}
local nearAllies

function addon.ResetTeamFocus()
    addon.ResetTargetVoice()
    focusCounts, pendingFocus, teamFocus = {}, nil, nil
    focusNames, teamLines = {}, {}
    nextSample, lastLine, lastWritten = 0, nil, 0
    pressure, pendingHealer, healerMisses = nil, nil, 0
    targetHabits, enemyTargets, nearAllies = {}, {}, nil
end

local function probeBool(fn, ...)
    local ok, value = pcall(fn, ...)
    if not ok or issecretvalue(value) then return nil end
    return value and true or false
end

local function readableString(fn, ...)
    local ok, value = pcall(fn, ...)
    if ok and not issecretvalue(value) and type(value) == "string" and value ~= "" then return value end
end

local function groupUnits()
    local raid = probeBool(IsInRaid) == true
    local ok, members = pcall(GetNumGroupMembers)
    local size = raid and (ok and not issecretvalue(members) and type(members) == "number" and members or 0) or 4
    return raid, raid and "raid" or "party", size
end

-- Once per kind of answer and place, note what WoW reveals, for the probe log.
local probed = {}
local function probeOnce(what, outcome)
    local where = addon.InPvpInstance() and "battleground" or "world"
    local key = what .. outcome .. where
    if probed[key] then return end
    probed[key] = true
    addon.Probe(("%s: %s (%s)"):format(what, outcome, where))
end

addon.ProbeOnce = probeOnce

local function answer(fn, ...)
    if type(fn) ~= "function" then return "unavailable" end
    local ok, value = pcall(fn, ...)
    if not ok then return "refused" end
    if issecretvalue(value) then return "hidden" end
    return "readable"
end

-- As answer, with the value of a readable yes/no.
local function yesNo(fn, ...)
    local result = answer(fn, ...)
    if result ~= "readable" then return result end
    return (select(2, pcall(fn, ...)) and "readable, yes seen") or "readable, no"
end

-- Probe: can the addon see who a mob is attacking? Mob calls ("off pet",
-- "add on you") wait for this answer in the log.
local function probeMobs(mobs)
    local fight = InCombatLockdown() and " in combat" or ""
    local pet = probeBool(UnitExists, "pet")
    for _, c in ipairs(mobs) do
        probeOnce("mob target vs you" .. fight, yesNo(UnitIsUnit, c.plate .. "target", "player"))
        if pet then probeOnce("mob target vs pet" .. fight, yesNo(UnitIsUnit, c.plate .. "target", "pet")) end
    end
    if mobs[1] then
        probeOnce("mob rank", answer(UnitClassification, mobs[1].plate))
        probeOnce("mob health", answer(UnitHealth, mobs[1].plate))
    end
end

local function habitHealer(name)
    local h = name and targetHabits[name]
    return h and h.targeted >= 15 and h.friendly / h.targeted >= 0.55
end

-- Teammates: who each enemy player targets, who the healers are, which
-- healer is under pressure, and how many teammates are in range.
local function sampleGroup(candidates, nameOf)
    local raid, prefix, size = groupUnits()
    local members, roster = {}, {}
    local mine = nameOf("player")
    if mine then roster[mine] = true end
    for i = 1, size do
        local ally = prefix .. i
        if probeBool(UnitExists, ally) and not (raid and probeBool(UnitIsUnit, ally, "player") ~= false) then
            local name = nameOf(ally)
            members[#members + 1] = {unit = ally, name = name}
            if name then roster[name] = true end
        end
    end
    if candidates[1] then probeOnce("enemy power type", answer(UnitPowerType, candidates[1].plate)) end
    if members[1] then probeOnce("teammate range", answer(UnitInRange, members[1].unit)) end
    local healers, best, near, rangeKnown = {}, nil, 0, true
    enemyTargets = {}
    for _, m in ipairs(members) do
        local target = readableString(GetUnitName, m.unit .. "target", true)
        if target and m.name then
            local h = targetHabits[m.name] or {targeted = 0, friendly = 0}
            targetHabits[m.name] = h
            h.targeted = h.targeted + 1
            if roster[target:match("^[^-]+") or target] then h.friendly = h.friendly + 1 end
            if h.targeted >= 60 then h.targeted, h.friendly = h.targeted / 2, h.friendly / 2 end
        end
        local inRange = probeBool(UnitInRange, m.unit)
        if inRange == nil then rangeKnown = false elseif inRange then near = near + 1 end
        local attackers, count = {}, 0
        for _, c in ipairs(candidates) do
            if probeBool(UnitIsUnit, c.plate .. "target", m.unit) then
                attackers[c.key], count = true, count + 1
                enemyTargets[c.key] = m.name and (m.name:match("^%S+") or m.name) or "ally"
            end
        end
        local source = addon.HealerSource(m.unit) or (habitHealer(m.name) and "targets")
        if source then
            healers[#healers + 1] = m.unit .. " via " .. source .. (count > 0 and (" x" .. count) or "")
            if count >= 2 and (not best or count > best.count) then
                best = {unit = m.unit, count = count, keys = attackers}
            end
        end
    end
    nearAllies = (#members == 0 and 0) or (rangeKnown and near) or nil
    if best then
        if best.unit == pendingHealer or (pressure and pressure.unit == best.unit) then pressure = best end
        pendingHealer, healerMisses = best.unit, 0
    else
        pendingHealer, healerMisses = nil, healerMisses + 1
        if healerMisses >= 2 then pressure = nil end
    end
    if #healers > 0 then return table.concat(healers, ", ") end
    return ("none (scoreboard rows with spec %d, with healing %d)"):format(addon.ScoreboardSpecs())
end

-- The first name of the teammate this enemy targets, if any.
function addon.AllyTargetName(key) return key and enemyTargets[key] end

-- Teammates in range (not counting you); nil when WoW does not say.
function addon.NearbyAllies() return nearAllies end

function addon.HealerPressure() return pressure end

function addon.OnHealer(key)
    return key ~= nil and pressure ~= nil and pressure.keys[key] == true
end

function addon.SampleTeamFocus(displayed, nameOf)
    local now = GetTime()
    if now < nextSample then return end
    if now > nextSample + 1 then pendingFocus, pendingHealer = nil, nil end
    nextSample = now + 1

    local candidates, summary, assignments, mobs = {}, {}, {}, {}
    local byGuid, byName, guidOf = {}, {}, {}
    for i = 1, math.min(#displayed, 60) do
        local c = displayed[i]
        local player = c.plate and probeBool(UnitIsPlayer, c.plate)
        if player == false and #mobs < 20 then mobs[#mobs + 1] = c end
        if player then
            candidates[#candidates + 1] = c
            local guid = readableString(UnitGUID, c.plate)
            local name = readableString(GetUnitName, c.plate, true)
            if guid then byGuid[guid], guidOf[c] = c, guid end
            if name then
                if byName[name] == nil then byName[name] = c else byName[name] = false end
            end
        end
    end
    probeMobs(mobs)
    local healerNote = sampleGroup(candidates, nameOf)
    local raid, prefix, size = groupUnits()
    local counts, names, lines = {}, {}, {}
    for i = 1, size do
        local ally = prefix .. i
        local member = probeBool(UnitExists, ally)
        if member == nil then
            assignments[#assignments + 1] = ally .. "=roster restricted"
        elseif member then
            local self = raid and probeBool(UnitIsUnit, ally, "player")
            if self ~= true then
                local target = ally .. "target"
                local observed = probeBool(UnitExists, target)
                local result = "no visible target"
                local allyName = nameOf(ally) or ("Group member " .. i)
                if self == nil and raid then
                    result = "self check restricted"
                elseif observed == nil then
                    result = "target restricted"
                elseif observed then
                    result = "outside visible enemy rows"
                    local guid = readableString(UnitGUID, target)
                    local name = readableString(GetUnitName, target, true)
                    local match = guid and byGuid[guid]
                    local method = "ID"
                    for _, c in ipairs(candidates) do
                        if match then break end
                        local same = probeBool(UnitIsUnit, target, c.plate)
                        if same then
                            match, method = c, "unit"
                            break
                        elseif same == nil then
                            result = "match restricted"
                        end
                    end
                    local named = name and byName[name]
                    if not match and named and not (guid and guidOf[named])
                        and probeBool(UnitIsPlayer, target) and probeBool(UnitCanAttack, "player", target) then
                        match, method = named, "name"
                    end
                    if match then
                        local list = names[match.key] or {}
                        list[#list + 1] = allyName
                        names[match.key], counts[match.key] = list, #list
                        result = "#" .. match.key.label .. " via " .. method
                    else
                        result = result .. " (" .. (name or "name unavailable") .. ")"
                    end
                end
                assignments[#assignments + 1] = ally .. "(" .. allyName .. ")=" .. result
            end
        end
    end
    local best, high, tie = nil, 0, false
    for _, c in ipairs(candidates) do
        local n = counts[c.key] or 0
        summary[#summary + 1] = "#" .. c.key.label .. " " .. (c.name or "?") .. "=" .. n
        if n > 0 then
            lines[#lines + 1] = (c.name or ("Enemy #" .. c.key.label)) .. " targeted by " .. table.concat(names[c.key], ", ")
        end
        if n > high then
            best, high, tie = c.key, n, false
        elseif n > 0 and n == high then
            tie = true
        end
    end
    if high < 2 or tie then best = nil end
    teamFocus = best and best == pendingFocus and best or nil
    pendingFocus, focusCounts = best, counts
    focusNames, teamLines = names, lines
    local spoken = addon.UpdateTargetVoice(now, candidates, names, teamFocus, probeBool,
        {healer = pressure, wave = addon.CurrentWave()})
    local reason = teamFocus and ("#" .. teamFocus.label) or
        (tie and "split" or (best and "confirming" or "insufficient votes"))
    local mine = nameOf("target")
    for _, c in ipairs(candidates) do
        if probeBool(UnitIsUnit, "target", c.plate) then
            mine = "#" .. c.key.label .. " " .. (mine or "?")
            break
        end
    end
    local line = ("call=%s | yours=%s | enemies: %s | teammates: %s | healers: %s"):format(
        reason, mine or "unavailable", table.concat(summary, ", "), table.concat(assignments, ", "), healerNote)
    if pressure then line = line .. (" | on healer=%s x%d"):format(pressure.unit, pressure.count) end
    if spoken then line = line .. " | voice=" .. spoken end
    -- In the open world, only samples with enemy players in view are kept.
    local worth = addon.InPvpInstance() or #candidates > 0
    if worth and (line ~= lastLine or now - lastWritten >= 30) then
        local db = GoblinEyeTargetWatchDB
        db.teamFocusLog = db.teamFocusLog or {}
        push(db.teamFocusLog, date("%Y-%m-%d %H:%M:%S ") .. line, 900)
        lastLine, lastWritten = line, now
    end
end

function addon.TeamFocusLabel(key)
    local n = focusCounts[key]
    if not n then return nil end
    local count = n .. (n == 1 and " ally" or " allies")
    if key == teamFocus then return "|cff66ffffTEAM TARGET|r · " .. count end
    return count .. " targeting"
end

-- Two names fit under the enemy name in an ordinary row. Keep the full list
-- available as plain text in the private team readout.
function addon.TeamNames(key)
    local list = focusNames[key]
    if not list then return nil end
    local summary = table.concat(list, ", ", 1, math.min(2, #list))
    if #list > 2 then summary = summary .. " +" .. (#list - 2) end
    return summary
end

function addon.IsTeamFocus(key)
    return key ~= nil and key == teamFocus
end

function addon.PrintTeam()
    if #teamLines == 0 then print("Goblin Eye: no teammates matched to a visible enemy.") end
    for _, line in ipairs(teamLines) do print(line) end
end

-- Keep WoW's normal error handling; only copy this addon's own messages.
local previousHandler = geterrorhandler()
seterrorhandler(function(message, ...)
    pcall(function()
        local line = text(message)
        if line:find(addonName, 1, true) then push(errors, date("%H:%M:%S ") .. line:sub(1, 300), 10) end
    end)
    return previousHandler(message, ...)
end)

-- Settings left by earlier versions that nothing reads any more.
local retired = {
    "diagnostics", "hoverLog", "capabilities", "locationTest", "distanceApplied",
    "clickTargetWorks", "linkMode", "targetMode", "targetLadder", "exactStrip", "exactTrial",
}

local watcher = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_LOADED", "PLAYER_PVP_KILLS_CHANGED",
}) do
    pcall(watcher.RegisterEvent, watcher, event)
end
watcher:SetScript("OnEvent", function(self, event, a, b)
    if event == "ADDON_LOADED" then
        if a == addonName then
            GoblinEyeTargetWatchDB = GoblinEyeTargetWatchDB or {}
            local db = GoblinEyeTargetWatchDB
            for _, key in ipairs(retired) do db[key] = nil end
            db.plateLog, db.errorLog = plates, errors
            db.colorLog, db.probeLog = addon.colorLog, addon.probeLog
            self:UnregisterEvent(event)
        end
    elseif event == "PLAYER_PVP_KILLS_CHANGED" then
        -- Probe: does WoW tell the addon when you score an honorable kill?
        probeOnce("honorable kill event, session stats", answer(GetPVPSessionStats))
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if a == addonName then
            push(errors, ("%s %s %s"):format(date("%H:%M:%S"), event, text(b)), 10)
        end
    else
        local entry = date("%H:%M:%S ")
        if event == "PLAYER_REGEN_DISABLED" then
            entry = entry .. "combat start"
        elseif event == "PLAYER_REGEN_ENABLED" then
            entry = entry .. "combat end"
        else
            entry = entry .. (event == "NAME_PLATE_UNIT_ADDED" and "+" or "-") .. text(a)
        end
        push(plates, entry, 60)
    end
end)
