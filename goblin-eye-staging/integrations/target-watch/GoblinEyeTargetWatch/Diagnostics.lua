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
    "clickTargetWorks", "linkMode", "targetMode", "targetLadder",
}

local watcher = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_LOADED",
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
