-- Run from the workspace with Lua 5.1/LuaJIT or nvim -l.
-- Pass an extracted GoblinEyeTargetWatch directory to check a release ZIP.
local dir = (arg[1] or "goblin-eye-staging/integrations/target-watch/GoblinEyeTargetWatch") .. "/"
local addon, frames, units = {}, {}, {}
local combat, heard = false, 0
local function noop() end

-- Only UI state used by the assertions is implemented. WoW owns rendering
-- and secure state drivers, so both still require an in-game check.
local methods = {}
local function widget(kind, name, parent)
    local frame = setmetatable({
        kind = kind, parent = parent, attrs = {}, scripts = {}, events = {}, globalName = name,
        shown = true, alpha = 1, mouseMotion = kind == "Button", mouseClick = kind == "Button",
    }, {__index = function(_, key)
        if methods[key] then return methods[key] end
        if key:match("^[A-Z]") then return noop end
    end})
    frames[#frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end
CreateFrame = widget
UIParent = widget()
UIParent.width, UIParent.height = 2400, 1800
SlashCmdList = {}
for _, method in ipairs({"CreateTexture", "CreateFontString", "CreateAnimation", "CreateAnimationGroup"}) do
    methods[method] = function(self) return widget(nil, nil, self) end
end
function methods:SetText(value) self.txt = value end
function methods:GetText() return self.txt end
function methods:SetTextColor(r, g, b) self.rgb = {r, g, b} end
function methods:SetColorTexture(r, g, b, a) self.rgba = {r, g, b, a} end
function methods:SetMouseMotionEnabled(value) self.mouseMotion = value end
function methods:SetMouseClickEnabled(value) self.mouseClick = value end
function methods:IsVisible()
    return self.shown and (not self.parent or self.parent:IsVisible())
end
function methods:SetAlpha(value) self.alpha = value end
function methods:GetAlpha() return self.alpha end
function methods:SetParent(parent) self.parent = parent end
function methods:SetShown(value) self.shown = value end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:IsShown() return self.shown end
function methods:SetScript(kind, fn) self.scripts[kind] = fn end
methods.HookScript = methods.SetScript
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:GetAttribute(key) return self.attrs[key] end
function methods:SetAttribute(key, value)
    assert(not combat, "Unexpected protected attribute change in combat")
    self.attrs[key] = value
    if key == "state-enemy" then self.shown = value == "yes" end
end
function methods:GetCenter() return 100, 100 end
function methods:GetName() return self.globalName end
function methods:GetLeft() return 300 end
function methods:GetTop() return self.top or 400 end
function methods:SetScale(value) self.scale = value end
function methods:GetScale() return self.scale end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:GetSize() return self.width, self.height end
function methods:SetPoint(...) self.point = {...} end
function methods:SetClampedToScreen(value) self.clamped = value end
function methods:SetTexture(value) self.texture = value end
function methods:StartMoving() self.moving = true end
function methods:StopMovingOrSizing() self.moving = false end
function RegisterStateDriver(frame, _, condition)
    frame.combatDriver = condition == "[combat] yes; no"
    frame.shown = frame.combatDriver and combat or false
    frame.attrs["state-enemy"] = frame.shown and "yes" or "no"
end
function UnregisterStateDriver(frame) frame.combatDriver = nil end
function geterrorhandler() return noop end
seterrorhandler = noop
date, time = os.date, os.time
function GetTime() return 200 end
function InCombatLockdown() return combat end
function issecretvalue() return false end
function UnitName(unit) return unit == "player" and "Player" or units[unit] end
function UnitExists(unit) return units[unit] ~= nil end
function UnitCanAttack(_, unit) return UnitExists(unit) end
function UnitIsUnit(a, b) return UnitExists(a) and a == b end
function UnitGUID(unit) return unit end
for _, name in ipairs({
    "UnitIsPlayer", "UnitIsDeadOrGhost", "UnitLevel", "UnitHealth", "UnitHealthMax",
    "UnitClassification", "UnitClass", "UnitRace", "UnitCastingDuration", "UnitChannelDuration",
    "UnitChannelInfo", "GetRaidTargetIndex", "UnitCreatureType", "IsInRaid",
}) do _G[name] = noop end
C_PlayerInfo = {GetContentDifficultyCreatureForPlayer = noop}
C_Timer = {After = noop}
C_SpellBook = {GetNumSpellBookSkillLines = function() return 0 end}
C_NamePlate = {GetNamePlates = function() return {} end, GetNamePlateForUnit = noop}
local cvars = {
    nameplateShowEnemies = "0", nameplateShowOffscreen = "0",
    nameplateMaxDistance = "45", nameplatePlayerMaxDistance = "40", nameplateStyle = "1",
}
local cvarWrites = {}
C_CVar = {
    GetCVar = function(name) return cvars[name] end,
    GetCVarInfo = function(name) return cvars[name] end,
    SetCVar = function(name, value)
        cvarWrites[#cvarWrites + 1] = name
        cvars[name] = value
    end,
}
SetCVar = C_CVar.SetCVar
Enum = {
    SpellBookSpellBank = {Player = 1}, StatusBarTimerDirection = {}, StatusBarInterpolation = {},
    DamageMeterType = {DamageTaken = 2}, DamageMeterSessionType = {Current = 1},
}
SOUNDKIT = {RAID_WARNING = 1, MAP_PING = 2}
function PlaySound() heard = heard + 1 end
for line in io.lines(dir .. "GoblinEyeTargetWatch.toc") do
    local filename = line:match("^([%w]+%.lua)")
    if filename then assert(loadfile(dir .. filename))("GoblinEyeTargetWatch", addon) end
end
local function event(name, ...)
    for _, frame in ipairs(frames) do
        if frame.events[name] then frame.scripts.OnEvent(frame, name, ...) end
    end
end
local function shows(label)
    for _, row in ipairs(frames) do
        if row.name and row.name.txt == label and row.shown and row.alpha == 1 then return true end
    end
    return false
end
event("ADDON_LOADED", "GoblinEyeTargetWatch")
event("PLAYER_ENTERING_WORLD")
assert(#cvarWrites == 0, "A fresh login changed WoW settings: " .. table.concat(cvarWrites, ", "))
local cmd = SlashCmdList.GOBLINEYETARGETWATCH
cmd("spares 0")
local rowLimit = 20
assert(addon.MaxRows == rowLimit)
local fixedPanel = GoblinEyeTargetWatchFrame
local panelPoint = fixedPanel.point
for i = 1, rowLimit do
    local unit = "nameplate" .. i
    units[unit] = "Mob " .. i
    event("NAME_PLATE_UNIT_ADDED", unit)
end
assert(shows("Mob 20"))
combat = true
local function visibleContactRows(expected)
    local displayed, count = {}, 0
    for _, row in ipairs(frames) do
        if row.name and row.shown and row.alpha == 1 then
            local slot = assert(row.slot or row.position)
            assert(not displayed[slot], "Overlapping visible rows")
            assert(row.shownUnit and row.mouseMotion and row:IsVisible())
            assert(row.mouseClick == (row.actionButton == nil))
            displayed[slot] = row
            count = count + 1
        end
    end
    assert(count == expected, ("Expected %d visible rows, found %d"):format(expected, count))
    for _, button in ipairs(addon.GetTargets() or {}) do
        assert(not button.mouseMotion and not button.scripts.OnEnter and not button.glow)
    end
    return displayed
end
local function compactRows(expected)
    local displayed = visibleContactRows(expected)
    for i = 1, expected do assert(displayed[i], "Empty position " .. i) end
    return displayed
end
local initialRows = compactRows(rowLimit)
assert(#addon.GetTargets() == rowLimit)
for index, row in ipairs(initialRows) do
    local button = assert(row.actionButton)
    assert(row.point[4] == 8 and row.point[5] == -31 - (index - 1) * 51)
    assert(row.width == 356 and row.height == 48 and button.width == row.width and button.height == row.height)
    assert(button.point[2].parent == row.point[2] and button.point[4] == row.point[4] and button.point[5] == row.point[5],
        "The secure button must stay aligned with its row")
end
local oldLast = initialRows[rowLimit]
local lastAction = assert(oldLast.actionButton)
oldLast.scripts.OnEnter(oldLast)
assert(oldLast.hovered and oldLast.glow.shown)
local removals = {2, 3, 4, 5, 6, 7, 8, 1}
for i = 9, rowLimit - 1 do removals[#removals + 1] = i end
for removed, id in ipairs(removals) do
    local unit = "nameplate" .. id
    units[unit] = nil
    event("NAME_PLATE_UNIT_REMOVED", unit)
    local displayed = visibleContactRows(rowLimit - removed)
    local cleared = initialRows[id]
    assert(not displayed[id] and not cleared:IsVisible() and not cleared.actionButton)
    assert(cleared.emptyGuard:IsVisible() and cleared.emptyGuard.mouseClick and not cleared.emptyGuard.mouseMotion,
        "An empty row must block its old targeting button without taking hover")
    cleared.scripts.OnEnter(cleared)
    assert(not cleared.hovered and not cleared.glow.shown, "An empty position reacted to hover")
    assert(displayed[rowLimit] == oldLast and oldLast.actionButton == lastAction and oldLast.hovered and oldLast.glow.shown)
    if removed == 7 then
        assert(displayed[1].name.txt == "Mob 1" and displayed[9].name.txt == "Mob 9")
    end
end
units.nameplate2 = "Mob 1"
event("NAME_PLATE_UNIT_ADDED", "nameplate2")
local pair = visibleContactRows(2)
assert(pair[1].name.txt == "Mob 1" and pair[1].actionButton.attrs.macrotext1 == "/targetexact Mob 1")
assert(pair[rowLimit] == oldLast and not pair[1].emptyGuard:IsVisible())
units.nameplate1 = "Fresh opponent"
event("NAME_PLATE_UNIT_ADDED", "nameplate1")
local three = visibleContactRows(3)
assert(three[2].name.txt == "Fresh opponent" and three[2].plateToken == "nameplate1")
assert(not three[2].actionButton and three[2].roleLabel == "Track only" and three[2].mouseClick)
assert(three[rowLimit] == oldLast and three[1] == pair[1])
combat = false
event("PLAYER_REGEN_ENABLED")
for _, row in ipairs(compactRows(3)) do assert(row.actionButton and row.actionButton.binding ~= "" and not row.mouseClick) end
event("NAME_PLATE_UNIT_REMOVED", "nameplate1")
assert(not shows("Fresh opponent"))

-- Reserve spare buttons, enter combat, and reveal a previously seen name.
units.nameplate1 = nil
cmd("spares 12")
local spare
for _, button in ipairs(addon.GetTargets()) do
    if button.spareName then spare = button; break end
end
assert(spare)
combat = true
local function resolveSpares(state)
    for _, button in ipairs(addon.GetTargets()) do
        if button.combatDriver then
            local onState = assert(loadstring(button.attrs["_onstate-enemy"]))
            setfenv(onState, {self = button, newstate = state})()
            button.attrs["state-enemy"] = state
        end
    end
end
resolveSpares("yes")
event("PLAYER_TARGET_CHANGED")
compactRows(2)
assert(initialRows[spare.slot].emptyGuard:IsVisible(), "The empty spare can intercept a click")
units.nameplate1 = spare.spareName
event("NAME_PLATE_UNIT_ADDED", "nameplate1")
local preparedArrival = visibleContactRows(3)[spare.slot]
assert(preparedArrival and preparedArrival.name.txt == spare.spareName and preparedArrival.actionButton == spare)
assert(not preparedArrival.emptyGuard:IsVisible())
combat = false
resolveSpares("no")
assert(not spare:IsShown(), "A spare click button stayed visible after combat")
event("PLAYER_REGEN_ENABLED")
do
    -- Range changes must not reorder even the display-only view in combat.
    cmd("radar")
    local before = compactRows(3)
    local first, last = before[1].plateToken, before[3].plateToken
    local originalRange = addon.UnitRangeLabel
    addon.UnitRangeLabel = function(unit)
        if unit == last then return "≤ 5 yd", nil, 5 end
        return "Range unknown"
    end
    combat = true
    addon.RefreshNow()
    local during = compactRows(3)
    assert(during[1].plateToken == first and during[3].plateToken == last, "Range change reordered the radar")
    combat = false
    event("PLAYER_REGEN_ENABLED")
    assert(compactRows(3)[1].plateToken == last, "Range sorting did not return after combat")
    addon.UnitRangeLabel = originalRange
    cmd("targets")
end
for i = 1, 40 do
    local unit = "nameplate" .. i
    units[unit] = "Crowd " .. i
    event("NAME_PLATE_UNIT_ADDED", unit)
end
compactRows(rowLimit)
assert(fixedPanel.width == 372 and fixedPanel.height == 30 and fixedPanel.point == panelPoint,
    "The header expanded or moved as contacts filled the column")
local totalShown = false
for _, frame in ipairs(frames) do
    if frame.txt == "40 enemies" then totalShown = true end
end
assert(totalShown, "Header should count contacts beyond the 20 visible rows")

local current = compactRows(rowLimit)[1]
local selectedUnit = assert(current.plateToken)
local normalIsUnit = UnitIsUnit
UnitIsUnit = function(a, b)
    if b == "target" then return a == selectedUnit end
    return normalIsUnit(a, b)
end
event("PLAYER_TARGET_CHANGED")
assert(current.isCurrent and current.current.shown)
current.scripts.OnEnter(current)
for _, label in ipairs({current.name, current.key, current.identity}) do
    assert(label.rgb[1] == 1 and label.rgb[2] == 1 and label.rgb[3] == 1)
end
assert(current.surface.rgba[4] == 1 and current.surface.rgba[1] > 0.25 and not current.glow.shown)
local targetCaption
for _, region in ipairs(frames) do
    if region.parent == current.current and region.txt == "YOUR TARGET" then targetCaption = region end
end
assert(targetCaption and targetCaption:IsVisible(), "Selected row should have a readable target badge")
UnitIsUnit = normalIsUnit
event("PLAYER_TARGET_CHANGED")
assert(not current.isCurrent and current.name.rgb[1] ~= 1)
assert(not targetCaption:IsVisible(), "A cleared target should lose its badge, even under the pointer")
current.scripts.OnLeave(current)
local markerInfo
C_VignetteInfo = {GetVignetteInfo = function() return markerInfo end}
local function checkMarker(guid, kind, atlas, expected)
    local before = heard
    markerInfo = {onMinimap = true, isDead = false, name = "Marker", type = kind, atlasName = atlas}
    event("VIGNETTE_MINIMAP_UPDATED", guid, true)
    assert(heard - before == expected, guid)
end
cmd("alarm off")
checkMarker("muted treasure", 3, nil, 0)
checkMarker("muted rare", 0, "VignetteKill", 0)
checkMarker("muted bounty", 1, nil, 0)
cmd("alarm on")
checkMarker("ordinary", 0, "TaxiNode", 0)
checkMarker("unknown type", 99, "VignetteKill", 0)
checkMarker("rare", 0, "VignetteKillElite", 1)
checkMarker("rare", 0, "VignetteKillElite", 0)
checkMarker("treasure", 3, nil, 1)
checkMarker("loot icon", 0, "VignetteLoot", 1)
cmd("rares off")
checkMarker("quiet rare", 0, "vignettekill", 0)
checkMarker("quiet treasure", 3, nil, 0)
checkMarker("bounty", 1, nil, 1)

local secret = {}
issecretvalue = function(value) return value == secret end
UnitName = function() return "Ash", "Vale" end
local spells = {}
C_DamageMeter = {GetCombatSessionSourceFromType = function() return {combatSpells = spells} end}
local function hit(name, mob, pet, amount)
    return {combatSpellDetails = {unitName = name, isMob = mob, isPet = pet}, totalAmount = amount}
end
spells = {
    {creatureName = "Dummy", totalAmount = 900},
    hit("Wolf", true, false, 800), hit("Pet", false, true, 800),
    hit("Unclassified", nil, false, 700), hit("Hidden type", secret, false, 500),
    hit("Ash Vale", false, false, 300), hit("Ash", false, false, 300),
    hit("Ash Reed", false, false, 8), hit("Ash Reed", false, false, 5),
    hit("River Glen", false, false, 10), hit("No damage", false, false, 0),
}
local hitters = addon.MeterKillers()
assert(#hitters == 2 and hitters[1] == "Ash Reed" and hitters[2] == "River Glen")

UnitIsPlayer = function() return true end
local surname = "Vale"
UnitName = function() return "Ash", surname end
UnitGUID = function() return "GUID-" .. surname end
GetUnitName = function() return "Ash" end
UnitClass = function() return "Class", surname == "Vale" and "MAGE" or secret, secret end
local row = compactRows(rowLimit)[1]
addon.PaintLink(row, "nameplate1", "nameplate1", "MAGE", true, false, "01")
surname = "Reed"
addon.PaintLink(row, "nameplate2", "nameplate2", secret, true, false, "02")
assert(row.color.r == 1 and row.color.g == 1 and row.color.b == 1)
assert(addon.PlayerColor("nameplate2") == row.color)
surname = "Vale"
UnitGUID = noop
UnitClass = function() return "Class", secret, secret end
assert(addon.PlayerColor("nameplate1") == addon.ArmorColor("MAGE"))

-- Battleground: the class is hidden even out of combat and no curve helps.
-- The scoreboard identifies players by exact name, or by a first name that
-- no one else in the match shares with a different class.
UnitClass = function() return "Class", secret, secret end
IsInInstance = function() return true, "pvp" end
local requested = 0
RequestBattlefieldScoreData = function() requested = requested + 1 end
local roster = {
    {name = "Goofy", classToken = "MAGE"},
    {name = "Stav Heartwood-Realm", classToken = "WARRIOR"},
    {name = "Ralek", classToken = "PRIEST"},
    {name = "Bo Vale", classToken = "PALADIN"}, {name = "Bo Reed", classToken = "MAGE"},
}
GetNumBattlefieldScores = function() return #roster end
C_PvP = {GetScoreInfo = function(i) return roster[i] end}
event("PLAYER_ENTERING_WORLD")
assert(requested == 1, "Entering a battleground requests the scoreboard")
event("UPDATE_BATTLEFIELD_SCORE")
local function bgColor(first, last)
    UnitName = function() return first, last end
    GetUnitName = function() return first end
    return addon.PlayerColor("nameplate1")
end
local function isWhite(c) return c.r == 1 and c.g == 1 and c.b == 1 end
assert(bgColor("Goofy") == addon.ArmorColor("MAGE"), "One-word name")
assert(bgColor("Stav", "Heartwood") == addon.ArmorColor("WARRIOR"), "Full name with realm suffix")
assert(bgColor("Ralek", "Wolfe") == addon.ArmorColor("PRIEST"), "Scoreboard without surname")
assert(bgColor("Bo", "Vale") == addon.ArmorColor("PALADIN"), "Exact name beats a shared first name")
assert(isWhite(bgColor("Bo", "Stone")), "A shared first name with different classes stays white")
assert(addon.KnownClass("nameplate1") == nil)
UnitName = function() return "Goofy" end
assert(addon.KnownClass("nameplate1") == "MAGE")
-- Leaving the instance forgets the scoreboard; it never reaches the open world.
IsInInstance = function() return false, "none" end
event("PLAYER_ENTERING_WORLD")
assert(requested == 1 and isWhite(bgColor("Goofy")))

-- Saved options from 0.36.0 and old distance commands must leave WoW's
-- settings alone at login, on periodic scans, and when combat ends.
local db = GoblinEyeTargetWatchDB
db.autoPlates, db.reach = true, 200
local radar = GoblinEyeTargetWatchFrame
local realPrint = print
combat = true
event("PLAYER_ENTERING_WORLD")
cmd("distance 150")
combat = false
event("PLAYER_REGEN_ENABLED")
radar.scripts.OnUpdate(radar, 1)
event("PLAYER_ENTERING_WORLD")
local distanceReport
print = function(message) distanceReport = message end
cmd("distance 180")
assert(distanceReport and distanceReport:find("general 45, players 40", 1, true), "Distance should report the current game settings")
print = realPrint
cmd("")
event("PLAYER_ENTERING_WORLD")
cmd("")
assert(#cvarWrites == 0, "An upgraded profile changed WoW settings: " .. table.concat(cvarWrites, ", "))
db.autoPlates, db.reach = nil, nil

-- Player alerts: muted in battlegrounds and arenas unless turned on; repeat
-- time, sound and stealth warning follow their options.
local clock = 1000
GetTime = function() return clock end
local function arrival(name)
    local before = heard
    addon.AlarmArrivals(db, {{name = name}})
    return heard - before
end
local function vanished(name)
    local before = heard
    addon.AlarmVanished(db, name, 20)
    return heard - before
end
assert(addon.Get("pvpAlerts") == false and addon.Get("alarmGap") == 120 and addon.Get("vanishRange") == 30)
IsInInstance = function() return true, "pvp" end
assert(arrival("BG foe") == 0 and vanished("BG foe") == 0, "Battleground player alert")
IsInInstance = function() return true, "arena" end
assert(arrival("Arena foe") == 0, "Arena player alert")
db.pvpAlerts = true
assert(arrival("BG friend's foe") == 1 and vanished("BG foe") == 1)
db.pvpAlerts = nil
IsInInstance = function() return false, "none" end
assert(arrival("World foe") == 1 and vanished("World foe") == 1)
clock = 1060
assert(arrival("World foe") == 0, "Re-alerted inside the default gap")
db.alarmGap = 30
clock = 1100
assert(arrival("World foe") == 1, "Shorter gap not used")
db.alarmGap = nil
db.vanish = false
assert(vanished("World foe") == 0)
db.vanish = nil
db.alertSound = false
assert(arrival("Silent foe") == 0, "Sound played with alert sound off")
db.alertSound = nil
local bannerShown = false
for _, frame in ipairs(frames) do
    if frame.txt == "Silent foe" then bannerShown = true end
end
assert(bannerShown, "The banner must still show without sound")

-- World markers: numbers above nameplates and the hover effect.
local plate = CreateFrame("Frame")
C_NamePlate.GetNamePlateForUnit = function() return plate end
local function numberShown(label)
    for _, frame in ipairs(frames) do
        if frame.text and frame.text.txt == label and frame.shown then return true end
    end
    return false
end
addon.MarkPlate("nameplate39", "#39")
assert(numberShown("#39"))
db.plateNumbers = false
addon.MarkPlate("nameplate39", "#39")
assert(not numberShown("#39"), "Numbers above nameplates switched off")
db.plateNumbers = nil
-- The hover arrow is created before any row; rows reuse its texture for
-- their range-trend arrows.
local arrow
for _, frame in ipairs(frames) do
    if frame.texture == "Interface\\Buttons\\UI-MicroStream-Yellow" and not arrow then arrow = frame end
end
local lock = arrow.parent
addon.HighlightPlate("nameplate39")
assert(lock.shown and arrow.shown)
db.hoverFx = "simple"
addon.HighlightPlate("nameplate39")
assert(lock.shown and not arrow.shown, "Brackets only")
db.hoverFx = "off"
addon.HighlightPlate("nameplate39")
assert(not lock.shown, "Hover effect switched off")
db.hoverFx = nil
addon.HighlightPlate(nil)
addon.UnmarkPlate("nameplate39")
C_NamePlate.GetNamePlateForUnit = noop

-- Window scale, fitting the default position, and saving a low drag position.
local panel = GoblinEyeTargetWatchFrame
local anchor = panel.parent
db.scale = 150
db.grow = "left" -- legacy configuration
combat = true
assert(addon.ApplyLayout() == "after combat" and anchor.scale ~= 1.5)
combat = false
event("PLAYER_REGEN_ENABLED")
assert(anchor.scale == 1.5 and anchor.point[4] == 205 / 1.5 and panel.point == panelPoint)
db.scale = 50
addon.ApplyLayout()
assert(anchor.scale == 0.5 and panel.point == panelPoint)
db.grow = nil
db.scale = 150
UIParent.height = 768
event("DISPLAY_SIZE_CHANGED")
local columnHeight = oldLast.height - oldLast.point[5]
assert(anchor.clamped and anchor.height == panel.height, "Only the header bounds should limit dragging")
assert(anchor.scale == (768 - 16) / columnHeight, "The full column should fit a short window at its default position")
assert(math.abs(anchor.point[5] * anchor.scale - (768 / 2 - 8)) < 0.001, "The default position should show the last row")
local lowY = -300
local _, centerY = UIParent:GetCenter()
anchor.top = (centerY + lowY) / anchor.scale
panel.scripts.OnDragStart(panel)
panel.scripts.OnDragStop(panel)
anchor.top = nil
assert(math.abs(db.y - lowY) < 0.001)
assert(math.abs(anchor.point[5] * anchor.scale - lowY) < 0.001, "A low drag should keep its position after release")
event("DISPLAY_SIZE_CHANGED")
assert(math.abs(anchor.point[5] * anchor.scale - lowY) < 0.001, "A saved low position should be restored")
addon.ResetPosition()
UIParent.height = 1800
event("DISPLAY_SIZE_CHANGED")
db.scale = nil
db.locked = true
panel.scripts.OnDragStart(panel)
panel.scripts.OnDragStop(panel)
assert(not anchor.moving and db.x == nil, "Locked window moved")
db.locked = nil
db.scale = 150
addon.ApplyLayout()
panel.scripts.OnDragStart(panel)
assert(anchor.moving)
panel.scripts.OnDragStop(panel)
assert(db.x == 300 * 1.5 - 100 and db.y == 400 * 1.5 - 100 and anchor.point[4] == db.x / 1.5)
addon.ResetPosition()
db.scale = nil
addon.ApplyLayout()

-- The options page, built against a stand-in for WoW's Settings API without
-- sliders, so every slider falls back to a list of steps.
local proxies, controls, buttons, opened = {}, {}, {}, nil
Settings = {
    VarType = {Boolean = "boolean", String = "string", Number = "number"},
    RegisterVerticalLayoutCategory = function()
        return {GetID = function() return 42 end},
            {AddInitializer = function(_, init) buttons[#buttons + 1] = init end}
    end,
    RegisterProxySetting = function(_, variable, varType, label, default, get, set)
        proxies[variable] = {varType = varType, default = default, get = get, set = set}
        return proxies[variable]
    end,
    SetOnValueChangedCallback = function(variable, fn) proxies[variable].changed = fn end,
    CreateCheckbox = function(_, setting) controls[setting] = "checkbox" end,
    CreateDropdown = function(_, setting, options) controls[setting] = options() end,
    CreateControlTextContainer = function()
        local data = {}
        return {Add = function(_, value, label) data[#data + 1] = {value = value, label = label} end,
            GetData = function() return data end}
    end,
    RegisterAddOnCategory = noop,
    OpenToCategory = function(id) opened = id end,
}
CreateSettingsButtonInitializer = function(label, _, onClick) return {label = label, onClick = onClick} end
db.rares = nil
event("PLAYER_LOGIN")
local function proxy(key) return assert(proxies["GOBLIN_EYE_" .. key:upper()], key) end
for key, default in pairs(addon.defaults) do
    local p = proxy(key)
    assert(p.default == default and p.get() == default, "Default for " .. key)
    if type(controls[p]) == "table" then
        local listed = false
        for _, choice in ipairs(controls[p]) do listed = listed or choice.value == default end
        assert(listed, "Default missing from the choices for " .. key)
    end
end
assert(#controls[proxy("scale")] == 21 and controls[proxy("scale")][11].label == "100%")
assert(controls[proxy("pvpAlerts")] == "checkbox" and #buttons == 3)
assert(not proxies.GOBLIN_EYE_AUTOPLATES and not proxies.GOBLIN_EYE_REACH and not proxies.GOBLIN_EYE_GROW)
proxy("scale").set(120)
proxy("scale").changed(nil, nil, 120)
assert(db.scale == 120 and anchor.scale == 1.2)
proxy("view").set("players")
assert(db.playersOnly and not db.radarOnly and addon.CurrentView() == "players")
combat = true
proxy("view").set("radar")
assert(addon.CurrentView() == "radar" and db.playersOnly, "View changed in combat")
combat = false
event("PLAYER_REGEN_ENABLED")
assert(db.radarOnly and addon.CurrentView() == "radar")
proxy("shown").set(false)
assert(db.hidden and not panel.shown)
-- The Settings page's Defaults button: every option back to its default.
for key, default in pairs(addon.defaults) do proxy(key).set(default) end
assert(not db.hidden and panel.shown and addon.CurrentView() == "targets" and anchor.scale == 1)
assert(#cvarWrites == 0, "Options changed WoW settings: " .. table.concat(cvarWrites, ", "))
cmd("options")
assert(opened == 42)
for _, b in ipairs(buttons) do
    if b.label == "Grudge list" then b.onClick() end
end
assert(next(db.grudges) == nil)

-- Same-named mobs: a pet's target gives one copy a direct binding; the rest
-- target by exact name in and out of combat. Pack mode shares a cursor
-- across member rows, handles both click edges and keeps positions stable.
do
    function methods:SetHitRectInsets(left, right) self.insets = {left, right} end
    function methods:SetAllPoints(target) self.allPoints = target end
    function methods:GetScript(kind) return self.scripts[kind] end
    for i = 1, 40 do
        units["nameplate" .. i] = nil
        event("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i)
    end
    UnitIsPlayer = noop
    UnitName = function(unit) return unit == "player" and "Player" or units[unit] end
    UnitGUID = function(unit) return unit end
    db.cyclePacks = false
    local function rowFor(token)
        for _, frame in ipairs(frames) do
            if frame.power and frame.plateToken == token and frame.shown then return frame end
        end
    end
    local function put(n, name)
        local unit = "nameplate" .. n
        units[unit] = name
        event("NAME_PLATE_UNIT_ADDED", unit)
    end
    for i = 1, 4 do put(i, "Snapjaw") end
    local sameUnit = UnitIsUnit
    units.pettarget = "Snapjaw"
    UnitIsUnit = function(a, b)
        if a == "pettarget" and b == "nameplate2" then return true end
        return sameUnit(a, b)
    end
    event("PLAYER_REGEN_ENABLED")
    local direct = assert(rowFor("nameplate2"))
    assert(direct.actionButton and direct.actionButton.binding == "/target [@pettarget,harm,nodead]")
    units.pettarget = nil
    UnitIsUnit = sameUnit
    for _, fighting in ipairs({false, true}) do
        combat = fighting
        event("PLAYER_REGEN_ENABLED")
        addon.RefreshNow()
        for i = 1, 4 do
            local r = assert(rowFor("nameplate" .. i))
            local b = assert(r.actionButton)
            assert(r.name.txt == "Snapjaw")
            assert(b.attrs.macrotext1 == "/targetexact Snapjaw" and b.acceptsClicks)
            assert(not r.mouseClick)
            assert(r.roleLabel == "Shared name · any copy" or r.shownUnit == "target")
        end
    end
    combat = false
    -- Pack mode shares a cursor across rows and handles both click edges.
    db.cyclePacks = true
    local originalSame = UnitIsUnit
    local aliases = {pettarget = "nameplate1", party1target = "nameplate2", party2target = "nameplate1"}
    units.pettarget, units.party1target, units.party2target = "Snapjaw", "Snapjaw", "Snapjaw"
    units.party3target = "Snapjaw Scout"
    UnitIsUnit = function(a, b) return originalSame(aliases[a] or a, aliases[b] or b) end
    addon.RefreshNow()
    local function press(i, expectedRef)
        local r = assert(rowFor("nameplate" .. i))
        local b = assert(r.actionButton)
        assert(not r.mouseClick and b.acceptsClicks)
        b.scripts.PreClick(b, "LeftButton", true)
        local action = b.attrs.macrotext1
        if expectedRef then
            assert(action == "/target [nocombat,@" .. expectedRef .. ",harm,nodead]\n/targetexact [combat] Snapjaw", action)
        else
            assert(action == "/targetexact Snapjaw", action)
        end
        b.scripts.PreClick(b, "LeftButton", false)
        assert(b.attrs.macrotext1 == action, "Release advanced a second time")
        b.scripts.PostClick(b, "LeftButton", false)
        assert(b.attrs.macrotext1 == "/targetexact Snapjaw")
    end
    press(1, "pettarget")
    press(2, "party1target")
    press(1, nil)
    press(1, "pettarget")
    local b = assert(rowFor("nameplate1").actionButton)
    b.scripts.PreClick(b, "LeftButton", true)
    units.party1target = "Snapjaw Scout"
    aliases.party1target = nil
    b.scripts.PreClick(b, "LeftButton", false)
    assert(b.attrs.macrotext1 == "/targetexact Snapjaw", "A reassigned reference could select another type")
    b.scripts.PostClick(b, "LeftButton", false)
    b.scripts.PreClick(b, "LeftButton", true)
    local originalPack = b.pack
    b.pack = {name = "Snapjaw Scout"}
    b.scripts.PreClick(b, "LeftButton", false)
    assert(b.attrs.macrotext1 == "", "Changing the pack during a press must cancel it")
    b.pack = originalPack
    b.scripts.PostClick(b, "LeftButton", false)
    combat = true
    press(1, nil)
    combat = false
    UnitIsUnit = originalSame
    units.pettarget, units.party1target, units.party2target, units.party3target = nil, nil, nil, nil
    addon.RefreshNow()
    press(1, nil)
    local first = assert(rowFor("nameplate1"))
    local position, tag = first.position, first.tag
    for i = 4, 2, -1 do
        units["nameplate" .. i] = nil
        event("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i)
        assert(first.name.txt == "Snapjaw")
        assert(first.position == position and first.tag == tag)
    end
    -- Start with separate contacts, then let two names collide in combat.
    -- Grouping must preserve position and never activate the old binding.
    units.nameplate1 = "Ash"
    put(2, "Cinder")
    put(3, "Oak")
    put(4, "Birch")
    local oak = assert(rowFor("nameplate3"))
    local cinder = assert(rowFor("nameplate2"))
    local oakTag = oak.tag
    combat = true
    units.nameplate3 = "Ash"
    addon.RefreshNow()
    local ash1, ash2 = rowFor("nameplate1"), rowFor("nameplate3")
    assert(ash1.card and ash2.card and ash1.card ~= ash2.card)
    assert(ash1.card.title.txt == "Ash" and ash2.card.title.txt == "Ash" and ash2.tag == oakTag)
    assert(ash2 == oak and rowFor("nameplate2") == cinder, "Grouping moved an existing contact")
    assert(not ash2.actionButton and ash2.mouseClick, "A changed name reused the old binding")
    assert(not cinder.card and cinder.name.shown)
    combat = false
    units.nameplate4 = "Cinder"
    event("PLAYER_REGEN_ENABLED")
    local c1, c2 = rowFor("nameplate2"), rowFor("nameplate4")
    assert(c1.card and c1.card == c2.card and c1.card.title.txt == "Cinder")
    for i = 1, 4 do
        local r = rowFor("nameplate" .. i)
        assert(r.actionButton.smartContact.plate == r.plateToken)
    end
    -- A large pack stays in one column under one heading.
    for i = 1, 14 do put(i, "Ash") end
    local tags, packCard = {}, assert(rowFor("nameplate1").card)
    for i = 1, 14 do
        local r = assert(rowFor("nameplate" .. i))
        assert(r:IsVisible() and r.parent == packCard and r.card == packCard and r.card.title.txt == "Ash")
        assert(r.cardHead == (r.position == 1) and r.point[4] == 8)
        assert(not tags[r.tag])
        tags[r.tag] = true
    end
    for i = 2, 14 do
        units["nameplate" .. i] = nil
        event("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i)
    end
    local remaining = rowFor("nameplate1")
    assert(not remaining.card and remaining.name.shown and remaining.name.txt == "Ash")
    assert(not packCard.shown)
end

-- Shared helpers for the power, trend, speech and cast checks below.
function methods:SetMinMaxValues(low, high) self.minMax = {low, high} end
function methods:SetValue(value) self.value = value end
function methods:SetStatusBarColor(r, g, b) self.barColor = {r, g, b} end
local function clearPlates()
    for i = 1, 40 do
        units["nameplate" .. i] = nil
        event("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i)
    end
end
local function rowOf(token)
    for _, frame in ipairs(frames) do
        if frame.power and frame.plateToken == token and frame.shown then return frame end
    end
end
local function sameColor(a, b) return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] end
UnitName = function(unit) return unit == "player" and "Player" or units[unit] end
GetUnitName = function(unit) return units[unit] end
UnitIsPlayer = noop
clock = clock + 100

-- Enemy power: the unit's current type, hidden amounts passed straight to
-- the bar, form changes repainted, and no stale strip on a reused row.
do
    clearPlates()
    local powers = {}
    UnitPowerType = function(unit)
        local p = powers[unit]
        if p then return p.kind, "TOKEN" end
    end
    UnitPowerMax = function(unit, kind)
        local p = powers[unit]
        if p and (kind == nil or kind == p.kind) then return p.max end
        return 0
    end
    UnitPower = function(unit, kind)
        local p = powers[unit]
        if p and (kind == nil or kind == p.kind) then return p.now end
        return 0
    end
    units.nameplate1 = "Shifter"
    powers.nameplate1 = {kind = 0, now = 40, max = 100}
    event("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local shifter = assert(rowOf("nameplate1"))
    local mana = shifter.power.barColor
    assert(shifter.power.shown and shifter.power.value == 40 and shifter.power.minMax[2] == 100, "Mana strip")
    assert(shifter.power.point[4] == 35 and shifter.power.point[5] == -20, "Strip sits under health")
    powers.nameplate1 = {kind = 1, now = 10, max = 100}
    addon.RefreshNow()
    local rage = shifter.power.barColor
    assert(shifter.power.value == 10 and not sameColor(rage, mana), "Bear form kept the mana color")
    powers.nameplate1 = {kind = 3, now = 80, max = 100}
    addon.RefreshNow()
    assert(shifter.power.value == 80 and not sameColor(shifter.power.barColor, rage), "Cat form kept the rage color")
    powers.nameplate1 = {kind = 0, now = 35, max = 100}
    addon.RefreshNow()
    assert(sameColor(shifter.power.barColor, mana) and shifter.power.value == 35, "Caster form")
    powers.nameplate1 = {kind = 0, now = secret, max = secret}
    addon.RefreshNow()
    assert(shifter.power.shown and shifter.power.value == secret and shifter.power.minMax[2] == secret,
        "Hidden amounts must reach the bar unread")
    powers.nameplate1 = {kind = secret, now = 5, max = 10}
    addon.RefreshNow()
    assert(shifter.power.shown and shifter.power.value == 5 and shifter.powerType == "hidden", "Hidden power type")
    local normalType = UnitPowerType
    UnitPowerType = function() error("restricted") end
    addon.RefreshNow()
    assert(not shifter.power.shown and shifter.power.value == 0, "A refused read left a stale strip")
    UnitPowerType = normalType
    -- A contact without power takes over the row of one with mana.
    powers.nameplate1 = {kind = 0, now = 70, max = 100}
    units.nameplate2 = "Boulder"
    event("NAME_PLATE_UNIT_ADDED", "nameplate2")
    assert(rowOf("nameplate1") == shifter and shifter.power.value == 70)
    units.nameplate1 = nil
    event("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    assert(rowOf("nameplate2") == shifter, "Expected the first row to be reused")
    assert(not shifter.power.shown and shifter.power.value == 0 and shifter.powerType == nil,
        "The reused row kept the previous enemy's strip")
    -- Grouped rows get their own strips in the member layout.
    units.nameplate3, units.nameplate4 = "Pack", "Pack"
    powers.nameplate3 = {kind = 3, now = 50, max = 100}
    powers.nameplate4 = {kind = 3, now = 60, max = 100}
    event("NAME_PLATE_UNIT_ADDED", "nameplate3")
    event("NAME_PLATE_UNIT_ADDED", "nameplate4")
    local m1, m2 = assert(rowOf("nameplate3")), assert(rowOf("nameplate4"))
    assert(m1.card and m1.card == m2.card, "Expected a grouped card")
    assert(m1.power.shown and m2.power.shown and m1.power.value == 50 and m2.power.value == 60)
    assert(m1.power.point[4] == 44 and m2.power.point[4] == 44 and m1.power.point[5] == m1.health.point[5] - 3)
    clearPlates()
    UnitPowerType, UnitPowerMax, UnitPower = noop, noop, noop
end

-- Range trend: confirmed band changes only, fading, and per-contact history.
local normalRange = addon.UnitRangeLabel
do
    clearPlates()
    local bands = {}
    addon.UnitRangeLabel = function(unit)
        local b = bands[unit]
        if not b then return "Range unknown" end
        return "band", b[1], b[2]
    end
    local function read(lower, upper)
        bands.nameplate5 = (lower or upper) and {lower, upper} or nil
        clock = clock + 0.3
        addon.RefreshNow()
        return assert(rowOf("nameplate5"))
    end
    units.nameplate5 = "Runner"
    bands.nameplate5 = {24, 30}
    event("NAME_PLATE_UNIT_ADDED", "nameplate5")
    read(24, 30)
    local r = read(24, 30)
    assert(not r.trend.shown, "First band is history, not movement")
    r = read(nil, 24)
    assert(not r.trend.shown, "Arrow before the change was confirmed")
    r = read(nil, 24)
    assert(r.trend.shown and r.trendDirection == "closing" and r.trend.alpha == 1, "Closing gap")
    local since = clock
    clock = since + 2
    addon.RefreshNow()
    assert(r.trend.shown and r.trend.alpha == 1)
    clock = since + 3
    addon.RefreshNow()
    assert(r.trend.shown and math.abs(r.trend.alpha - 0.5) < 0.01, "Arrow should be fading")
    clock = since + 3.6
    addon.RefreshNow()
    assert(not r.trend.shown, "Arrow should be gone after its interval")
    -- Flicker between neighbouring bands is never confirmed.
    for _ = 1, 4 do
        read(24, 30)
        r = read(nil, 24)
    end
    assert(not r.trend.shown, "A flickering edge produced an arrow")
    -- Still stable at ≤ 24. An unreadable reading breaks the confirmation.
    read(24, 30)
    read(36, nil)
    read(nil, nil)
    r = read(36, nil)
    assert(not r.trend.shown, "Confirmation survived an unreadable reading")
    r = read(36, nil)
    assert(r.trend.shown and r.trendDirection == "opening", "Opening gap")
    -- Readings closer together than 0.2 s count once.
    clock = clock + 5
    bands.nameplate5 = {nil, 30}
    addon.RefreshNow()
    addon.RefreshNow()
    assert(not rowOf("nameplate5").trend.shown, "Two refreshes at once confirmed a change")
    r = read(nil, 30)
    assert(r.trend.shown and r.trendDirection == "closing")
    -- A narrower band inside the old one is a better reading, not movement.
    clock = clock + 5
    read(24, 30)
    r = read(24, 30)
    assert(not r.trend.shown, "Refinement shown as movement")
    -- History goes with the contact: a new contact on that row starts fresh.
    read(nil, 24)
    r = read(nil, 24)
    assert(r.trend.shown)
    units.nameplate5 = nil
    event("NAME_PLATE_UNIT_REMOVED", "nameplate5")
    units.nameplate6 = "Stranger"
    bands.nameplate6 = {36, nil}
    event("NAME_PLATE_UNIT_ADDED", "nameplate6")
    assert(rowOf("nameplate6") == r and not r.trend.shown, "A new contact inherited an arrow")
    units.nameplate5 = "Runner"
    bands.nameplate5 = {36, nil}
    event("NAME_PLATE_UNIT_ADDED", "nameplate5")
    read(36, nil)
    r = read(36, nil)
    assert(not r.trend.shown, "A returning contact kept its old band")
    clearPlates()
end

-- One private voice, three tiers. Warnings (enemies on you) cut in;
-- cautions wait their turn, at most three per thirty seconds; everything
-- else stays on screen.
local spoken, voiceUsed, stops = {}, nil, 0
C_VoiceChat = {
    SpeakText = function(id, phrase) voiceUsed = id; spoken[#spoken + 1] = phrase end,
    StopSpeakingText = function() stops = stops + 1 end,
    GetTtsVoices = function() return {{voiceID = 7}} end,
}
do
    local ash = {name = "Ash Vale", plate = "nameplate1", key = {label = "01"}}
    local mia = {name = "Mia Stone", plate = "nameplate2", key = {label = "02"}}
    local allies = {[ash.key] = {"Mira", "Rook"}}
    local attackers = {nameplate2target = true}
    local victim = "player"
    local function sample(now)
        return addon.UpdateTargetVoice(now, {ash, mia}, allies, ash.key,
            function(fn, unit, other)
                return attackers[unit] and ((fn == UnitIsUnit and other == victim) or
                    (fn == UnitInParty and victim == "party2")) or false
            end)
    end
    sample(100); sample(101)
    assert(#spoken == 0)
    cmd("speech on")
    clock = clock + 100
    addon.AlarmArrivals(db, {{name = "Quiet Foe"}})
    addon.AlarmVanished(db, "Quiet Foe", 10)
    checkMarker("silent bounty", 1, nil, 1)
    assert(#spoken == 0, "Ambient alerts should stay visual or use their configured chime")
    sample(102)
    assert(#spoken == 0, "One sample is not a confirmed call")
    sample(103)
    assert(#spoken == 1 and spoken[1] == "Mia on you" and voiceUsed == 7)
    for t = 104, 109 do sample(t) end
    assert(#spoken == 1, "Calls should have breathing room")
    sample(110)
    assert(spoken[2] == "2 on Ash")
    for t = 111, 120 do sample(t) end
    assert(#spoken == 2, "Holding the same targets should be quiet")
    -- An enemy on a teammate stays on screen only.
    victim = "party2"
    for t = 121, 135 do sample(t) end
    assert(#spoken == 2, "Enemy on an ally should not be spoken")
    -- Back on you after ten seconds away: named again, at once.
    victim = "player"
    sample(136); sample(137)
    assert(spoken[3] == "Mia on you", tostring(spoken[3]))
    -- A second enemy on you: counted, cutting off whatever was playing.
    attackers.nameplate1target = true
    local before = stops
    for t = 138, 141 do sample(t) end
    assert(spoken[4] == "2 on you" and stops > before, tostring(spoken[4]))
    -- A count that dips by one and comes back is not news.
    attackers.nameplate1target = nil
    for t = 142, 145 do sample(t) end
    attackers.nameplate1target = true
    for t = 146, 150 do sample(t) end
    assert(#spoken == 4, "A count inside the deadband should be quiet: " .. table.concat(spoken, " | "))
    -- A one-ally target is shown, not spoken.
    attackers = {}
    allies[ash.key] = {"Cole"}
    for t = 151, 170 do sample(t) end
    assert(#spoken == 4, "One ally on a target is not a call")
    -- Cautions: at most three in thirty seconds, the same words not within
    -- twenty seconds, and a call that cannot speak within three seconds drops.
    allies[ash.key] = nil
    for i, t in ipairs({200, 207, 214}) do
        addon.VoiceEvent(({"Ash back", "Bo back", "Cy back"})[i], 3.3)
        sample(t)
    end
    assert(spoken[5] == "Ash back" and spoken[6] == "Bo back" and spoken[7] == "Cy back")
    addon.VoiceEvent("Di back", 3.3)
    sample(221)
    assert(#spoken == 7, "A fourth caution inside thirty seconds")
    clock = clock + 4
    sample(231)
    assert(#spoken == 7, "A stale call should drop, not play late")
    addon.VoiceEvent("Cy back", 3.3)
    sample(232)
    assert(#spoken == 7, "The same words inside twenty seconds")
    addon.VoiceEvent("Ash vanished", 3.4)
    sample(233)
    assert(spoken[8] == "Ash vanished")
    cmd("alarm off")
    addon.VoiceEvent("Ash back", 3.3)
    allies[ash.key] = {"Cole", "Rook"}
    sample(260); sample(261)
    assert(#spoken == 8)
    cmd("alarm on")
    C_TTSSettings = {GetVoiceOptionID = function() return 3 end}
    Enum.TtsVoiceType = {Standard = 0}
    sample(262); sample(263)
    assert(spoken[9] == "2 on Ash" and voiceUsed == 3, tostring(spoken[9]))
    addon.ResetTargetVoice()
end

-- A spell aimed at you has its own visual cue and never invents a targeting call.
do
    clearPlates()
    local casting, channeling, onMe = {}, {}, {}
    UnitCastingDuration = function(unit) return casting[unit] and {} or nil end
    UnitCastingInfo = function(unit)
        local c = casting[unit]
        if c then return c.name, c.name, 0, c.start, c.start, false, c.id end
    end
    UnitChannelDuration = function(unit) return channeling[unit] and {} or nil end
    UnitChannelInfo = function(unit)
        local c = channeling[unit]
        if c then return c.name, c.name, 0, c.start, c.start, false, false, 1 end
    end
    PlayerIsSpellTarget = function(unit) return onMe[unit] end
    local selectsMe = false
    local normalSame = UnitIsUnit
    UnitIsUnit = function(a, b)
        if b == "player" and a:match("target$") then return selectsMe end
        return normalSame(a, b)
    end
    units.nameplate1 = "Duelist"
    event("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local function cast(id, start, atMe, name)
        casting.nameplate1 = {id = id, start = start, name = name or "Shadow Bolt"}
        onMe.nameplate1 = atMe
        clock = clock + 0.5
        addon.RefreshNow()
        return assert(rowOf("nameplate1"))
    end
    -- Selected by the enemy: the red ON YOU badge and edge, not words.
    local function targetingYou(row)
        assert(row.onYou.shown == row.edge.shown)
        assert(not (row.contacts.txt or ""):find("Targeting you", 1, true))
        return row.onYou.shown == true
    end
    local count = #spoken
    local row = cast("c1", 1000, true)
    assert(row.castYou.shown and row.castYou.txt == "→ YOU" and row.cast.shown, "Cast on you")
    -- The enemy selecting you is a different cue.
    selectsMe = true
    row = cast("c3", 4000, false)
    assert(not row.castYou.shown and targetingYou(row) and #spoken == count, "Selection treated as a cast on you")
    -- Duel check in miniature: the enemy keeps your pet selected and
    -- alternates casts at the pet and at you.
    selectsMe = false
    for i, atMe in ipairs({false, true, false, true}) do
        row = cast("pet-owner " .. i, 5000 + i * 1500, atMe)
        assert(row.castYou.shown == atMe and not targetingYou(row), "Pet and owner casts mixed up")
    end
    assert(#spoken == count)
    -- Hidden, refused and unavailable answers show nothing and stay quiet.
    row = cast("hidden", 12000, secret)
    assert(not row.castYou.shown and #spoken == count)
    PlayerIsSpellTarget = function() error("restricted") end
    row = cast("refused", 13500, true)
    assert(not row.castYou.shown and #spoken == count)
    PlayerIsSpellTarget = nil
    row = cast("unavailable", 15000, true)
    assert(not row.castYou.shown and #spoken == count)
    local probes = table.concat(addon.probeLog, " | ")
    for _, outcome in ipairs({"true", "false", "hidden", "refused", "unavailable"}) do
        assert(probes:find("cast target check: " .. outcome, 1, true), "Missing probe for " .. outcome)
    end
    PlayerIsSpellTarget = function(unit) return onMe[unit] end
    -- The same visual cue applies to channels.
    casting.nameplate1 = nil
    channeling.nameplate1 = {start = 20000, name = "Drain Life"}
    onMe.nameplate1 = true
    addon.RefreshNow()
    assert(rowOf("nameplate1").castYou.shown)
    channeling.nameplate1 = nil
    units.nameplate2 = "Silent Caster"
    event("NAME_PLATE_UNIT_ADDED", "nameplate2")
    assert(#spoken == count, "Casts should not compete with the targeting voice")
    -- A reused row does not keep "→ YOU".
    casting.nameplate1, casting.nameplate2 = nil, nil
    units.nameplate1 = nil
    event("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    local reused = assert(rowOf("nameplate2"))
    assert(not reused.castYou.shown and not reused.cast.shown)
    cmd("speech off")
    UnitIsUnit = normalSame
    PlayerIsSpellTarget = nil
    UnitCastingDuration, UnitCastingInfo, UnitChannelDuration, UnitChannelInfo = noop, noop, noop, noop
    clearPlates()
end
do
    local oldTime, oldRaid, oldGroup = GetTime, IsInRaid, GetNumGroupMembers
    local oldInstance, oldExists, oldSame, oldPlayer = IsInInstance, UnitExists, UnitIsUnit, UnitIsPlayer
    local oldSecret = issecretvalue
    local now, restricted = 10, {}
    local votes = {raid1target = "a", raid2target = "a", raid3target = "a", raid4target = "b", raid5target = "b"}
    local a, b = {label = "01"}, {label = "02"}
    local enemies = {{plate = "a", key = a, name = "Alpha"}, {plate = "b", key = b, name = "Bravo"}}
    IsInInstance = function() return true, "pvp" end
    GetTime = function() return now end
    IsInRaid = function() return true end
    GetNumGroupMembers = function() return 5 end
    UnitIsPlayer = function() return true end
    UnitExists = function(unit) return votes[unit] ~= nil or unit:match("^raid%d$") ~= nil end
    issecretvalue = function(v) return v == restricted end
    UnitIsUnit = function(u, v)
        if v == "player" then return u == "raid1" end
        if u == "target" then return v == "b" end
        if votes[u] == restricted then return restricted end
        return votes[u] == v
    end
    addon.ResetTeamFocus()
    local function sample()
        now = now + 1
        addon.SampleTeamFocus(enemies, function(u) return u end)
    end
    sample()
    assert(addon.TeamFocusLabel(a) == "2 allies targeting" and addon.TeamFocusLabel(b) == "2 allies targeting")
    votes.raid5target = restricted
    sample()
    assert(addon.TeamFocusLabel(a) == "2 allies targeting")
    sample()
    assert(addon.TeamFocusLabel(a):find("TEAM TARGET") and addon.TeamFocusLabel(b) == "1 ally targeting")
    local last = db.teamFocusLog[#db.teamFocusLog]
    assert(last:find("call=#01") and last:find("yours=#02") and last:find("match restricted"))
    assert(addon.TeamNames(a) == "raid2, raid3" and addon.IsTeamFocus(a))
    assert(not addon.TeamFocusLabel({label = "01"}), "A recycled plate must not inherit votes")
    votes.raid5target = "b"
    sample()
    assert(addon.TeamFocusLabel(a) == "2 allies targeting")
    local oldGuid, oldName, oldAttack = UnitGUID, GetUnitName, UnitCanAttack
    UnitIsUnit = function(u, v) return u == "raid1" and v == "player" end
    UnitGUID = function(u)
        if u == "a" or u == "raid2target" then return "enemy-A" end
        return restricted
    end
    GetUnitName = function(u)
        if u == "raid3target" or u == "b" then return "Bravo-Realm" end
    end
    UnitCanAttack = function() return true end
    sample()
    assert(addon.TeamNames(a) == "raid2" and addon.TeamNames(b) == "raid3")
    assert(db.teamFocusLog[#db.teamFocusLog]:find("via ID") and db.teamFocusLog[#db.teamFocusLog]:find("via name"))
    GetUnitName = function() return "Duplicate" end
    sample()
    assert(addon.TeamNames(a) == "raid2" and not addon.TeamNames(b))
    UnitGUID, GetUnitName, UnitCanAttack = oldGuid, oldName, oldAttack
    addon.ResetTeamFocus()
    GetTime, IsInRaid, GetNumGroupMembers = oldTime, oldRaid, oldGroup
    IsInInstance, UnitExists, UnitIsUnit, UnitIsPlayer = oldInstance, oldExists, oldSame, oldPlayer
    issecretvalue = oldSecret
end
-- Healer and wave calls arrive confirmed, so they speak on first sight; a
-- healer call repeats only when more enemies join in, and replaces the
-- vaguer "on an ally".
do
    cmd("speech on")
    addon.ResetTargetVoice()
    local before = #spoken
    local ash = {name = "Ash", plate = "nameplate1", key = {label = "01"}}
    local onYou, healer, wave = false, {unit = "raid3", count = 2, keys = {}}, nil
    local function sample(now)
        return addon.UpdateTargetVoice(now, {ash}, {}, nil, function(fn, _, other)
            if fn == UnitIsUnit and other == "player" then return onYou end
            return fn == UnitInRaid
        end, {healer = healer, wave = wave})
    end
    sample(1000)
    assert(spoken[before + 1] == "2 on healer", tostring(spoken[before + 1]))
    for t = 1001, 1006 do sample(t) end
    assert(#spoken == before + 1, "A standing healer call repeated")
    healer.count = 3
    sample(1008)
    assert(spoken[before + 2] == "3 on healer")
    healer.count = 2
    for t = 1009, 1018 do sample(t) end
    assert(#spoken == before + 2, "Fewer enemies on the healer is not news: " .. tostring(spoken[#spoken]))
    wave = {id = 1, count = 4}
    sample(1019)
    assert(spoken[before + 3] == "4 incoming")
    wave, healer = nil, nil
    onYou = true
    sample(1030)
    assert(#spoken == before + 3, "On you still needs a second reading")
    sample(1031)
    assert(spoken[before + 4] == "Ash on you")
    addon.ResetTargetVoice()
    cmd("speech off")
end

-- Healers come from WoW's group role or the battleground scoreboard spec,
-- in the client's language; English spec names are the fallback.
do
    local oldName = UnitName
    GetNumClasses = function() return 1 end
    GetClassInfo = function() return "Druide", "DRUID", 11 end
    GetNumSpecializationsForClassID = function() return 2 end
    GetSpecializationInfoForClassID = function(_, i)
        if i == 1 then return 102, "Gleichgewicht", "", 0, "DAMAGER" end
        return 105, "Wiederherstellung", "", 0, "HEALER"
    end
    IsInInstance = function() return true, "pvp" end
    local board = {
        {name = "Mira Vale", classToken = "DRUID", talentSpec = "Wiederherstellung"},
        {name = "Odo Fenn-Realm", classToken = "PRIEST", talentSpec = "Holy"},
        {name = "Kip Dunn", classToken = "DRUID", talentSpec = "Gleichgewicht"},
    }
    GetNumBattlefieldScores = function() return #board end
    C_PvP = {GetScoreInfo = function(i) return board[i] end}
    event("PLAYER_ENTERING_WORLD")
    event("UPDATE_BATTLEFIELD_SCORE")
    local names = {raid1 = {"Mira", "Vale"}, raid2 = {"Odo", "Fenn"}, raid3 = {"Kip", "Dunn"}}
    UnitName = function(unit) return unpack(names[unit] or {}) end
    assert(addon.HealerSource("raid1") == "scoreboard", "Localized healer spec")
    assert(addon.HealerSource("raid2") == "scoreboard", "English spec name with a realm suffix")
    assert(addon.HealerSource("raid3") == nil, "A damage spec counted as a healer")
    UnitGroupRolesAssigned = function(unit) return unit == "raid3" and "HEALER" or "NONE" end
    assert(addon.HealerSource("raid3") == "role")
    UnitGroupRolesAssigned = nil
    -- Forever leaves the spec blank: healing against damage decides instead.
    board = {
        {name = "Mira Vale", classToken = "DRUID", healingDone = 90000, damageDone = 8000},
        {name = "Odo Fenn", classToken = "PRIEST", healingDone = 30000, damageDone = 70000},
        {name = "Kip Dunn", classToken = "DRUID", healingDone = 4000, damageDone = 1000},
    }
    event("PLAYER_ENTERING_WORLD")
    event("UPDATE_BATTLEFIELD_SCORE")
    assert(addon.HealerSource("raid1") == "scoreboard", "Healing well above damage")
    assert(addon.HealerSource("raid2") == nil, "A damage dealer who also heals")
    assert(addon.HealerSource("raid3") == nil, "A trickle of healing is not a healer")
    assert(table.concat(addon.probeLog, " | "):find("scoreboard row: classToken:string damageDone:number", 1, true))
    -- The older scoreboard call: class token, then damage, then healing.
    C_PvP = {}
    GetBattlefieldScore = function(i)
        local r = board[i]
        return r.name, 1, 2, 3, 4, 0, "Race", "Class", r.classToken, r.damageDone, r.healingDone
    end
    event("PLAYER_ENTERING_WORLD")
    event("UPDATE_BATTLEFIELD_SCORE")
    assert(addon.HealerSource("raid1") == "scoreboard" and addon.HealerSource("raid2") == nil)
    GetBattlefieldScore = nil
    IsInInstance = function() return false, "none" end
    event("PLAYER_ENTERING_WORLD")
    assert(addon.HealerSource("raid1") == nil, "The scoreboard carried into the open world")
    UnitName = oldName
    GetNumClasses, GetClassInfo, GetNumSpecializationsForClassID, GetSpecializationInfoForClassID = nil, nil, nil, nil
end

-- In the open world with a party: three enemy players arrive together, two
-- of them target the party's healer. The rows say "On healer", the title
-- strip carries "+3 incoming" and "2 on healer", and nothing needs setup.
do
    clearPlates()
    local normalSame, oldPlayer = UnitIsUnit, UnitIsPlayer
    local attacks = {nameplate1 = "party2", nameplate2 = "party2", nameplate3 = "party1"}
    UnitIsUnit = function(a, b)
        local plate = a:match("^(nameplate%d+)target$")
        if plate then return attacks[plate] == b end
        return normalSame(a, b)
    end
    UnitIsPlayer = function(unit) return unit:match("^nameplate") ~= nil and units[unit] ~= nil end
    UnitGroupRolesAssigned = function(unit) return unit == "party2" and "HEALER" or "NONE" end
    units.party1, units.party2 = "Tank Ally", "Heal Ally"
    clock = clock + 1000
    addon.ResetTeamFocus()
    for i = 1, 3 do
        units["nameplate" .. i] = "Foe " .. i
        event("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
    end
    local function status()
        for _, f in ipairs(frames) do
            if type(f.txt) == "string" and f.txt:find("enemies", 1, true) then return f.txt end
        end
    end
    local logged = #(db.teamFocusLog or {})
    addon.RefreshNow()
    assert(status():find("+3 incoming", 1, true), status())
    -- The plate events already took this second's sample, with fewer plates.
    clock = clock + 1.1
    addon.RefreshNow()
    assert(not addon.HealerPressure(), "One sample is not a call")
    clock = clock + 1.1
    addon.RefreshNow()
    local pressure = assert(addon.HealerPressure(), "Two samples should confirm the healer call")
    assert(pressure.unit == "party2" and pressure.count == 2)
    assert(status():find("2 on healer", 1, true) and status():find("3 enemies", 1, true), status())
    local function onHealer(token) return (rowOf(token).contacts.txt or ""):find("On healer", 1, true) ~= nil end
    assert(onHealer("nameplate1") and onHealer("nameplate2") and not onHealer("nameplate3"))
    -- The open world keeps the log while enemy players are in view.
    assert(#db.teamFocusLog > logged and db.teamFocusLog[#db.teamFocusLog]:find("on healer=party2 x2", 1, true))
    -- The enemy on the other teammate is tagged with that teammate's name.
    assert(rowOf("nameplate3").contacts.txt:find("→ Tank", 1, true), rowOf("nameplate3").contacts.txt)
    -- Odds: teammates in range against enemy players in view.
    assert(not status():find("v3", 1, true), "Odds shown while WoW gives no range")
    UnitInRange = function(unit) return unit == "party1" end
    clock = clock + 1.1
    addon.RefreshNow()
    assert(not status():find("v3", 1, true), "Outnumbered by one is not shown")
    UnitInRange = function() return false end
    clock = clock + 1.1
    addon.RefreshNow()
    assert(status():find("1v3", 1, true), status())
    UnitInRange = nil
    local probes = table.concat(addon.probeLog, " | ")
    assert(probes:find("enemy power type:", 1, true) and probes:find("teammate range: readable (world)", 1, true))
    -- One sample without it keeps the call; the second ends it.
    attacks.nameplate2 = nil
    clock = clock + 1.1
    addon.RefreshNow()
    assert(addon.HealerPressure())
    clock = clock + 1.1
    addon.RefreshNow()
    assert(not addon.HealerPressure() and not onHealer("nameplate1"))
    -- The wave leaves the title strip, and the same names returning soon after
    -- (a flickering plate) are not a new wave.
    clock = clock + 9
    addon.RefreshNow()
    assert(not status():find("incoming", 1, true))
    clearPlates()
    for i = 1, 3 do
        units["nameplate" .. i] = "Foe " .. i
        event("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
    end
    clock = clock + 1
    addon.RefreshNow()
    assert(not addon.CurrentWave(), "Returning names counted as a wave")
    -- New names join a standing wave instead of starting another.
    clock = clock + 60
    addon.TrackWaves({{name = "N1"}, {name = "N2"}})
    assert(not addon.CurrentWave(), "Two is not a wave")
    clock = clock + 1
    addon.TrackWaves({{name = "N1"}, {name = "N2"}, {name = "N3"}})
    local first = assert(addon.CurrentWave())
    assert(first.count == 3)
    clock = clock + 1
    addon.TrackWaves({{name = "N1"}, {name = "N2"}, {name = "N3"}, {name = "N4"}})
    assert(addon.CurrentWave() == first and first.count == 4)
    UnitIsUnit, UnitIsPlayer, UnitGroupRolesAssigned = normalSame, oldPlayer, nil
    units.party1, units.party2 = nil, nil
    addon.ResetTeamFocus()
    clearPlates()
end

-- Your own target is never pushed off a full list. Out of combat it takes the
-- last row; in combat, with every row held, it shows above the title strip
-- until a row opens, and then takes that row.
do
    clearPlates()
    local normalSame = UnitIsUnit
    local selected = "nameplate22"
    UnitIsUnit = function(a, b)
        if a == "target" then a = selected end
        if b == "target" then b = selected end
        return normalSame(a, b)
    end
    for i = 1, 23 do units["nameplate" .. i] = "Crowd " .. i end
    for i = 1, 22 do event("NAME_PLATE_UNIT_ADDED", "nameplate" .. i) end
    units.target = units[selected]
    addon.RefreshNow()
    assert(rowOf("nameplate22"), "Your target fell off a full list")
    assert(not rowOf("nameplate21"))
    local function strip()
        for _, f in ipairs(frames) do
            if f.castYou and not f.power and f.range and f.shown then return f end
        end
    end
    assert(not strip(), "The off-list strip showed while your target had a row")
    combat = true
    selected = "nameplate23"
    units.target = units[selected]
    event("NAME_PLATE_UNIT_ADDED", "nameplate23")
    addon.RefreshNow()
    assert(not rowOf("nameplate23"))
    local off = assert(strip(), "A target with no free row must show above the title strip")
    assert(off.name.txt == "Crowd 23")
    units.nameplate1 = nil
    event("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    addon.RefreshNow()
    assert(rowOf("nameplate23") and not strip(), "Your target should take the first open row")
    combat = false
    event("PLAYER_REGEN_ENABLED")
    UnitIsUnit = normalSame
    units.target = nil
    clearPlates()
end

-- Enemies on you: the alert strip counts them and repeats the voice's words;
-- each row gets the red badge and edge. A teammate who keeps teammates
-- targeted is treated as a healer. In the open world during a fight one new
-- enemy is a wave. Returning killers and a vanish right after targeting you
-- are spoken. A death to players opens a recap card.
do
    clearPlates()
    cmd("speech on")
    local base = #spoken
    local strip
    for _, f in ipairs(frames) do
        if f.block and f.caption then strip = f end
    end
    assert(strip and not strip.shown)
    local normalSame, oldPlayer = UnitIsUnit, UnitIsPlayer
    local aims = {nameplate1 = "player", nameplate2 = "player"}
    UnitIsUnit = function(a, b)
        local plate = a:match("^(nameplate%d+)target$")
        if plate then return aims[plate] == b end
        return normalSame(a, b)
    end
    UnitIsPlayer = function(unit) return unit:match("^nameplate") ~= nil and units[unit] ~= nil end
    clock = clock + 100
    for i = 1, 3 do
        units["nameplate" .. i] = "Raider " .. i
        event("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
    end
    clock = clock + 1.1
    addon.RefreshNow()
    clock = clock + 1.1
    addon.RefreshNow()
    assert(strip.shown and strip.block.shown and strip.count.txt == "ON YOU 2", tostring(strip.count.txt))
    -- The first enemy was in view a sample earlier, so it is confirmed first;
    -- the count follows once the second is confirmed and the 2 s gap passes.
    assert(spoken[base + 1] == "Raider on you", tostring(spoken[base + 1]))
    clock = clock + 1.1
    addon.RefreshNow()
    clock = clock + 1.1
    addon.RefreshNow()
    assert(spoken[base + 2] == "2 on you", tostring(spoken[base + 2]))
    addon.RefreshNow()
    assert(strip.caption.txt:find("2 on you", 1, true), "The strip should repeat the spoken words")
    local r1 = rowOf("nameplate1")
    assert(r1.onYou.shown and r1.edge.shown and not rowOf("nameplate3").onYou.shown)
    aims = {}
    clock = clock + 1.1
    addon.RefreshNow()
    assert(strip.shown and not strip.block.shown, "The words stay four seconds")
    assert(not r1.onYou.shown and not r1.edge.shown)
    clock = clock + 4
    addon.RefreshNow()
    assert(not strip.shown)

    -- Level colors come from WoW.
    UnitLevel = function() return 20 end
    GetQuestDifficultyColor = function() return {r = 0.5, g = 0.5, b = 0.5} end
    addon.RefreshNow()
    assert(rowOf("nameplate3").identity.txt:find("|cff808080Lv 20|r", 1, true), rowOf("nameplate3").identity.txt)
    UnitLevel, GetQuestDifficultyColor = noop, nil

    -- Healer by habit: fifteen samples, most of them with a teammate targeted.
    units.party1, units.party2 = "Mender Ally", "Tank Ally"
    units.party1target, units.party2target = "Tank Ally", "Raider 1"
    addon.ResetTeamFocus()
    aims = {nameplate1 = "party1", nameplate2 = "party1"}
    for _ = 1, 14 do
        clock = clock + 1.1
        addon.RefreshNow()
    end
    assert(not addon.HealerPressure(), "Fourteen samples are too few")
    for _ = 1, 2 do
        clock = clock + 1.1
        addon.RefreshNow()
    end
    local pressure = assert(addon.HealerPressure(), "A teammate who keeps teammates targeted heals")
    assert(pressure.unit == "party1" and pressure.count == 2)
    assert(db.teamFocusLog[#db.teamFocusLog]:find("party1 via targets x2", 1, true), db.teamFocusLog[#db.teamFocusLog])
    assert(spoken[#spoken] == "2 on healer", tostring(spoken[#spoken]))

    -- In a world fight, one newcomer is a wave; the banner keeps quiet
    -- while the voice speaks.
    clock = clock + 8
    combat = true
    local chimes = heard
    units.nameplate4 = "Late Raider"
    event("NAME_PLATE_UNIT_ADDED", "nameplate4")
    addon.RefreshNow()
    assert(addon.CurrentWave() and addon.CurrentWave().count == 1)
    assert(spoken[#spoken] == "1 incoming" and heard == chimes, tostring(spoken[#spoken]))
    combat = false
    event("PLAYER_REGEN_ENABLED")

    -- Vanish is spoken only for an enemy that had you targeted.
    local flush = function()
        return addon.UpdateTargetVoice(GetTime(), {}, {}, nil, function() return false end)
    end
    clock = clock + 8
    addon.AlarmVanished(db, "Sly Foe", 10, false)
    assert(flush() == nil)
    addon.AlarmVanished(db, "Sly Foe", 10, true)
    assert(flush() == "Sly vanished")

    -- Returning killers: damage confirmed by the meter, or two deaths.
    local quietPrint = print
    print = noop
    addon.RecordGrudges(db, {"Old Foe", "Bystander Two"}, {["Old Foe"] = true})
    print = quietPrint
    assert(db.grudges["Old Foe"].hit and not db.grudges["Bystander Two"].hit)
    clock = clock + 31 -- past the three-per-thirty-seconds cap
    addon.AlarmArrivals(db, {{name = "Bystander Two"}})
    assert(flush() == nil, "One death without damage is not a call")
    addon.AlarmArrivals(db, {{name = "Old Foe"}})
    assert(flush() == "Old back")
    db.grudges["Old Foe"], db.grudges["Bystander Two"] = nil, nil

    -- Death recap card.
    local card = assert(GoblinEyeDeathRecap)
    assert(not card.shown)
    C_DeathRecap = {
        HasRecapEvents = function(id) return id <= 3 end,
        GetRecapEvents = function() return {{sourceName = "Ash Vale", spellName = "Shadow Bolt", amount = 4210}} end,
    }
    event("PLAYER_REGEN_DISABLED")
    clock = clock + 42
    event("PLAYER_DEAD")
    addon.ShowRecap({}, {}, nil)
    assert(not card.shown, "A death without enemy players opens no card")
    addon.ShowRecap({"Ash Vale"}, {"Ash Vale", "Bo Reed"}, {["Ash Vale"] = 12300, ["Bo Reed"] = 800})
    local texts = {}
    for _, f in ipairs(frames) do
        if f.parent == card and type(f.txt) == "string" and f.txt ~= "" then texts[#texts + 1] = f.txt end
    end
    local all = table.concat(texts, " | ")
    assert(card.shown and all:find("Ash Vale · Shadow Bolt 4.2k", 1, true) and all:find("Ash 12.3k · Bo 800", 1, true)
        and all:find("Targeting you|r  Ash Vale", 1, true) and all:find("0:42 fight", 1, true), all)
    assert(table.concat(addon.probeLog, " | "):find("death recap: recap 3: 1 events, source string", 1, true))
    UnitIsGhost = function() return true end
    event("PLAYER_ALIVE")
    assert(card.shown, "Releasing as a ghost keeps the card")
    event("PLAYER_UNGHOST")
    assert(not card.shown)
    C_DeathRecap, UnitIsGhost = nil, nil

    -- Probe: the honorable-kill event and what it reveals.
    GetPVPSessionStats = function() return 3, 120 end
    event("PLAYER_PVP_KILLS_CHANGED")
    assert(table.concat(addon.probeLog, " | "):find("honorable kill event, session stats: readable (world)", 1, true))
    GetPVPSessionStats = nil

    cmd("speech off")
    UnitIsUnit, UnitIsPlayer = normalSame, oldPlayer
    units.party1, units.party2, units.party1target, units.party2target = nil, nil, nil, nil
    addon.ResetTeamFocus()
    clearPlates()
end

-- A crowd of near mobs never hides an enemy player or an attacker: out of
-- combat they take the farthest mobs' rows; in combat, with every row held,
-- the lowest mob row, tracking only. The voice hears every enemy in view.
-- The probe log records whether mob targets are readable.
do
    clearPlates()
    cmd("speech on")
    local base = #spoken
    local normalSame, oldPlayer = UnitIsUnit, UnitIsPlayer
    local onMe = {nameplate21 = true}
    UnitIsPlayer = function(unit) return unit == "nameplate21" or unit == "nameplate23" end
    UnitIsUnit = function(a, b)
        local plate = a:match("^(nameplate%d+)target$")
        if plate and b == "player" then return onMe[plate] == true end
        return normalSame(a, b)
    end
    addon.UnitRangeLabel = function(unit)
        if unit == "nameplate21" or unit == "nameplate23" then return "band", 30, 35 end
        if unit:match("^nameplate") then return "band", 5, 10 end
        return "Range unknown"
    end
    for i = 1, 22 do
        units["nameplate" .. i] = i == 21 and "Ash Vale" or ("Wolf " .. i)
        event("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
    end
    for _ = 1, 3 do
        clock = clock + 1.1
        addon.RefreshNow()
    end
    local ash = assert(rowOf("nameplate21"), "A far enemy player was hidden by near mobs")
    assert(ash.onYou.shown and ash.actionButton, "Out of combat the kept row is clickable")
    assert(spoken[base + 1] == "Ash on you", tostring(spoken[base + 1]))
    local probes = table.concat(addon.probeLog, " | ")
    assert(probes:find("crowded list: kept enemy players or attackers in view", 1, true))
    assert(probes:find("mob target vs you: readable, no (world)", 1, true), probes)
    -- A mob that targets you outranks a farther one.
    onMe.nameplate22 = true
    addon.RefreshNow()
    assert(rowOf("nameplate22") and rowOf("nameplate22").onYou.shown, "An attacking mob fell off the list")
    assert(table.concat(addon.probeLog, " | "):find("mob target vs you: readable, yes seen (world)", 1, true))
    -- In combat every row is held; a new player on you takes the lowest
    -- mob row, track only, and the voice counts both.
    combat = true
    units.nameplate23 = "Mia Stone"
    onMe.nameplate23 = true
    event("NAME_PLATE_UNIT_ADDED", "nameplate23")
    for _ = 1, 3 do
        clock = clock + 1.1
        addon.RefreshNow()
    end
    local mia = assert(rowOf("nameplate23"), "A player joining a full fight was hidden")
    assert(not mia.actionButton and mia.mouseClick, "The taken row must block its frozen button")
    assert(rowOf("nameplate21") and rowOf("nameplate22"))
    assert(spoken[#spoken] == "2 on you", tostring(spoken[#spoken]))
    combat = false
    event("PLAYER_REGEN_ENABLED")
    cmd("speech off")
    UnitIsUnit, UnitIsPlayer = normalSame, oldPlayer
    addon.ResetTeamFocus()
    clearPlates()
end

addon.UnitRangeLabel = normalRange
print("Passed stable combat rows and bindings, marker filtering and muting, death attribution, armor identity, battleground scoreboard, enemy-nameplate, alert option, world marker, window layout, options page, same-name pack, power strip, range trend, spoken callout, cast-on-you, healer watch, reinforcement, off-list target, alert strip, habit healer, world wave, back and vanish voice, death recap and crowded list checks.")
