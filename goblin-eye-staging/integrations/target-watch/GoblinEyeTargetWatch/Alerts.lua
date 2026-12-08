local _, addon = ...

-- World-PvP alerts, from what WoW shows openly: a banner and sound when an
-- enemy player comes into view or vanishes close by; minimap
-- markers for bounties and rares; and a record of enemy players who killed
-- you. Alerts never add rows: the list only ever shows enemies that are there.

local white = { r = 1, g = 1, b = 1 }
local alertSound = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959

local function settings() return GoblinEyeTargetWatchDB or {} end

local function readable(value, kind)
    return not issecretvalue(value) and value ~= nil and (not kind or type(value) == kind)
end

-- The banner: a dark band fading out at both ends, accent lines in the
-- enemy's armor color, a zoom-in when it appears and a fade when it goes.
local banner = CreateFrame("Frame", nil, UIParent)
banner:SetSize(760, 66)
banner:SetPoint("TOP", UIParent, "TOP", 0, -130)
banner:SetFrameStrata("HIGH")
banner:EnableMouse(false)
banner:Hide()
local function halves(layer, height, anchor)
    local left = banner:CreateTexture(nil, layer)
    local right = banner:CreateTexture(nil, layer)
    if height then
        left:SetHeight(height); right:SetHeight(height)
        left:SetPoint(anchor .. "LEFT"); left:SetPoint(anchor .. "RIGHT", banner, anchor)
        right:SetPoint(anchor .. "RIGHT"); right:SetPoint(anchor .. "LEFT", banner, anchor)
    else
        left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMRIGHT", banner, "BOTTOM")
        right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMLEFT", banner, "BOTTOM")
    end
    return left, right
end
local bandLeft, bandRight = halves("BACKGROUND")
addon.Gradient(bandLeft, "HORIZONTAL", 0.01, 0.02, 0.02, 0, 0.01, 0.02, 0.02, 0.88)
addon.Gradient(bandRight, "HORIZONTAL", 0.01, 0.02, 0.02, 0.88, 0.01, 0.02, 0.02, 0)
local accents = { halves("ARTWORK", 2, "TOP") }
accents[3], accents[4] = halves("ARTWORK", 2, "BOTTOM")
for _, t in ipairs(accents) do t:SetTexture("Interface\\Buttons\\WHITE8X8") end

local pop = banner:CreateAnimationGroup()
local popScale = pop:CreateAnimation("Scale")
if popScale.SetScaleFrom then
    popScale:SetScaleFrom(1.35, 1.35)
    popScale:SetScaleTo(1, 1)
end
popScale:SetDuration(0.16)
popScale:SetSmoothing("OUT")
local popFade = pop:CreateAnimation("Alpha")
popFade:SetFromAlpha(0)
popFade:SetToAlpha(1)
popFade:SetDuration(0.12)
local fadeOut = banner:CreateAnimationGroup()
local outFade = fadeOut:CreateAnimation("Alpha")
outFade:SetFromAlpha(1)
outFade:SetToAlpha(0)
outFade:SetDuration(0.5)
fadeOut:SetScript("OnFinished", function() banner:Hide() end)

local nameText = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
nameText:SetPoint("TOP", banner, "TOP", 0, -9)
nameText:SetShadowOffset(2, -2)
local classText = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
classText:SetPoint("LEFT", nameText, "RIGHT", 10, 0)
classText:SetShadowOffset(2, -2)
local detailText = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
detailText:SetPoint("TOP", nameText, "BOTTOM", 0, -4)
detailText:SetTextColor(1, 0.82, 0.22)
detailText:SetShadowOffset(1, -1)

-- A hidden color or class name goes straight to the text, unread.
local function paint(text, color)
    if not pcall(text.SetTextColor, text, color.r, color.g, color.b) then text:SetTextColor(1, 1, 1) end
end

local run = 0
local function show(unit, name, detail, sound)
    run = run + 1
    local mine = run
    local color = unit and addon.PlayerColor(unit) or white
    nameText:SetText(name)
    paint(nameText, color)
    classText:SetText("")
    if unit then
        local className = UnitClass(unit)
        pcall(classText.SetText, classText, className)
        paint(classText, color)
    end
    detailText:SetText(detail or "")
    -- Accent lines in the enemy's armor color; gold for markers.
    local accentColor = unit and color or { r = 1, g = 0.82, b = 0.22 }
    for _, t in ipairs(accents) do
        if not pcall(t.SetVertexColor, t, accentColor.r, accentColor.g, accentColor.b, 0.95) then
            t:SetVertexColor(1, 0.82, 0.22, 0.95)
        end
    end
    fadeOut:Stop()
    banner:Show()
    pop:Play()
    C_Timer.After(2.6, function() if run == mine then fadeOut:Play() end end)
    if PlaySound and sound and addon.Get("alertSound") then pcall(PlaySound, sound, "Master") end
end

-- An enemy player alarms again only after some time out of view (two
-- minutes by default). Right after login, a reload or a zone change, the
-- players already around are noted without an alarm.
local lastSeen, quietUntil = {}, 0
function addon.QuietAlarms() quietUntil = GetTime() + 3 end
addon.QuietAlarms()

-- Battlegrounds and arenas are full of enemy players: no player alerts there
-- unless the player turns them on.
local function playerAlertsMuted(settings)
    return settings.alarm == false or (addon.InPvpInstance() and not addon.Get("pvpAlerts"))
end

-- players: { name, unit, behind, onYou } for each enemy player in view.
function addon.AlarmArrivals(settings, players)
    local now = GetTime()
    local gap = addon.Get("alarmGap")
    local first, extra = nil, 0
    for _, p in ipairs(players) do
        local before = lastSeen[p.name]
        lastSeen[p.name] = now
        if (not before or now - before > gap) and now >= quietUntil then
            if first then extra = extra + 1 else first = p end
        end
    end
    if not first or playerAlertsMuted(settings) then return end
    local parts = {}
    local killed = addon.GrudgeCount(settings, first.name)
    if killed then parts[#parts + 1] = ("Seen at %d of your deaths"):format(killed) end
    if first.onYou then parts[#parts + 1] = "targeting you" end
    if first.behind then parts[#parts + 1] = "behind you" end
    if extra > 0 then parts[#parts + 1] = ("+%d more"):format(extra) end
    show(first.unit, first.name, table.concat(parts, " · "), alertSound)
    addon.Speak("Enemy " .. first.name .. (first.onYou and ", targeting you" or "")
        .. (extra > 0 and (", plus %d"):format(extra) or ""), addon.SpeechPriority.arrival)
end

-- A living enemy player close by whose nameplate dropped: likely stealth.
-- The radar can't confirm stealth, so the spoken phrase only says what it saw.
function addon.AlarmVanished(settings, name, upper)
    if playerAlertsMuted(settings) or not addon.Get("vanish") then return end
    show(nil, name, upper and ("vanished within %g yd"):format(upper) or "vanished nearby", alertSound)
    addon.Speak("Lost contact, close", addon.SpeechPriority.lost)
end

-- A cast aimed at you: spoken only, once per cast (the caller tracks casts).
-- The row's cast bar carries the visual cue.
function addon.AlarmCastOnYou(settings, spell)
    if playerAlertsMuted(settings) then return false end
    local phrase = readable(spell, "string") and spell ~= "" and (spell .. " on you") or "Cast on you"
    return addon.Speak(phrase, addon.SpeechPriority.cast)
end

function addon.GrudgeCount(settings, name)
    local g = name and settings.grudges and settings.grudges[name]
    return g and g.count
end

-- names: enemy players who killed you.
function addon.RecordGrudges(settings, names)
    settings.grudges = settings.grudges or {}
    for _, name in ipairs(names) do
        local g = settings.grudges[name] or { count = 0 }
        g.count, g.last = g.count + 1, time()
        settings.grudges[name] = g
        print(("Goblin Eye: %s recorded at your death (%d total)."):format(name, g.count))
    end
end

-- After a death: the players whose damage you took in that fight, most
-- damage first, from WoW's own damage meter. Returns names and a note on
-- what the meter gave, for the probe log.
function addon.MeterKillers()
    if not (C_DamageMeter and C_DamageMeter.GetCombatSessionSourceFromType and Enum.DamageMeterType) then
        return {}, "no damage meter"
    end
    local okGuid, me = pcall(UnitGUID, "player")
    local ok, source = pcall(C_DamageMeter.GetCombatSessionSourceFromType,
        Enum.DamageMeterSessionType.Current, Enum.DamageMeterType.DamageTaken, okGuid and me or nil)
    if not ok then return {}, "meter error: " .. tostring(source) end
    if not readable(source, "table") then return {}, "meter session hidden or empty" end
    local spells = source.combatSpells
    if not readable(spells, "table") then return {}, "meter spells hidden" end
    local myName, myFullName = UnitName("player"), addon.FullPlayerName("player")
    local damage, order, hidden = {}, {}, 0
    for _, spell in ipairs(spells) do
        local details = readable(spell, "table") and spell.combatSpellDetails
        if not readable(details, "table") or not readable(details.isMob, "boolean")
            or not readable(details.isPet, "boolean") or not readable(details.unitName, "string")
            or not readable(spell.totalAmount, "number") then
            hidden = hidden + 1
        elseif not details.isMob and not details.isPet and spell.totalAmount > 0 then
            local name = details.unitName
            if name ~= "" and name ~= myFullName and (not readable(myName, "string") or name ~= myName) then
                if not damage[name] then order[#order + 1] = name end
                damage[name] = (damage[name] or 0) + spell.totalAmount
            end
        end
    end
    table.sort(order, function(a, b) return damage[a] > damage[b] end)
    local names = {}
    for i = 1, math.min(3, #order) do names[i] = order[i] end
    return names, ("meter: %d spells, %d hidden, players %s"):format(#spells, hidden,
        #names > 0 and table.concat(names, ", ") or "none")
end

-- Minimap markers: bountied players, rares and treasures, once each.
local seenMarker, markersProbed = {}, 0
local markerTypes = Enum.VignetteType or { Normal = 0, PvPBounty = 1, Treasure = 3 }
local atlasLabels = {
    vignettekill = "rare nearby", vignettekillelite = "rare nearby",
    vignetteloot = "treasure nearby", vignettelootelite = "treasure nearby",
}
local function marker(guid)
    if not readable(guid) or seenMarker[guid] or not C_VignetteInfo then return end
    local ok, info = pcall(C_VignetteInfo.GetVignetteInfo, guid)
    if not ok or not readable(info, "table") or not readable(info.onMinimap, "boolean")
        or not info.onMinimap or not readable(info.type, "number") then return end
    local kind, name = info.type, readable(info.name, "string") and info.name or "Unknown"
    if markersProbed < 6 then
        markersProbed = markersProbed + 1
        addon.Probe(("minimap marker type %s: %s"):format(tostring(kind), name))
    end
    if issecretvalue(info.isDead) or info.isDead then return end
    local label
    if kind == markerTypes.PvPBounty then
        label = "bounty nearby"
    elseif kind == markerTypes.Treasure then
        label = "treasure nearby"
    elseif kind == markerTypes.Normal and readable(info.atlasName, "string") then
        label = atlasLabels[info.atlasName:lower()]
    end
    if not label then return end
    seenMarker[guid] = true
    local s = settings()
    if s.alarm == false then return end
    local phrase = label:sub(1, 1):upper() .. label:sub(2)
    if kind == markerTypes.PvPBounty then
        show(nil, name, label, alertSound)
        addon.Speak(phrase, addon.SpeechPriority.marker)
    elseif s.rares ~= false then
        show(nil, name, label, SOUNDKIT and SOUNDKIT.MAP_PING)
        addon.Speak(phrase, addon.SpeechPriority.marker)
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "VIGNETTE_MINIMAP_UPDATED", "VIGNETTES_UPDATED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, guid, onMinimap)
    if event == "VIGNETTE_MINIMAP_UPDATED" then
        if onMinimap then marker(guid) end
    elseif C_VignetteInfo and C_VignetteInfo.GetVignettes then
        local ok, guids = pcall(C_VignetteInfo.GetVignettes)
        if ok and readable(guids, "table") then
            for _, g in ipairs(guids) do marker(g) end
        end
    end
end)
