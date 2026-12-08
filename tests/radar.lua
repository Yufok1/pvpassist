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
function methods:GetTop() return 400 end
function methods:SetScale(value) self.scale = value end
function methods:SetPoint(...) self.point = {...} end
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
C_CVar = {GetCVar = noop, GetCVarInfo = noop}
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
-- Exact clicks start off; the checks below exercise them explicitly.
assert(not addon.Get("exactStrip") and not addon.ExactStripOn(), "Exact clicks must be off by default")
GoblinEyeTargetWatchDB.exactStrip = true
event("PLAYER_ENTERING_WORLD")
local cmd = SlashCmdList.GOBLINEYETARGETWATCH
cmd("spares 0")
for i = 1, 36 do
    local unit = "nameplate" .. i
    units[unit] = "Mob " .. i
    event("NAME_PLATE_UNIT_ADDED", unit)
end
assert(shows("Mob 36"))
combat = true
local function compactRows(expected)
    local displayed = {}
    for _, row in ipairs(frames) do
        if row.name and row.shown and row.alpha == 1 then
            local slot = assert(row.slot or row.position)
            assert(slot <= expected and not displayed[slot], "Gap or overlapping visible rows")
            displayed[slot] = row
        end
    end
    for i = 1, expected do
        local row = assert(displayed[i], "Empty position " .. i)
        assert(row.shownUnit and row.mouseMotion and row:IsVisible())
        assert(row.mouseClick == (row.actionButton == nil))
    end
    for _, button in ipairs(addon.GetTargets() or {}) do
        assert(not button.mouseMotion and not button.scripts.OnEnter and not button.glow)
    end
    return displayed
end
local oldLast = compactRows(36)[36]
oldLast.scripts.OnEnter(oldLast)
assert(oldLast.hovered and oldLast.glow.shown)
local removals = {2, 3, 4, 5, 6, 7, 8, 1}
for i = 9, 35 do removals[#removals + 1] = i end
for removed, id in ipairs(removals) do
    local unit = "nameplate" .. id
    units[unit] = nil
    event("NAME_PLATE_UNIT_REMOVED", unit)
    local displayed = compactRows(36 - removed)
    if removed == 1 then
        assert(not oldLast:IsVisible() and not oldLast.hovered and not oldLast.glow.shown)
        oldLast.scripts.OnEnter(oldLast)
        assert(not oldLast.hovered and not oldLast.glow.shown, "An empty position reacted to hover")
    end
    if removed == 7 then
        assert(displayed[1].name.txt == "Mob 1" and displayed[9].name.txt == "Mob 9")
    end
end
units.nameplate1 = "Fresh opponent"
event("NAME_PLATE_UNIT_ADDED", "nameplate1")
assert(shows("Fresh opponent") and shows("Mob 36"))
local pair = compactRows(2)
assert(not pair[1].actionButton and not pair[2].actionButton)
assert(pair[1].roleLabel == "Track only" and pair[2].roleLabel == "Track only")
units.nameplate2 = "Mob 1"
event("NAME_PLATE_UNIT_ADDED", "nameplate2")
assert(shows("Fresh opponent") and shows("Mob 1"))
local three = compactRows(3)
assert(three[1].name.txt == "Mob 1" and three[1].actionButton.attrs.macrotext1 == "/targetexact Mob 1")
combat = false
event("PLAYER_REGEN_ENABLED")
for _, row in ipairs(compactRows(3)) do assert(row.actionButton and row.actionButton.binding ~= "" and not row.mouseClick) end
event("NAME_PLATE_UNIT_REMOVED", "nameplate1")
assert(not shows("Fresh opponent"))

-- Reserve spare buttons, enter combat, and reveal a previously seen name.
units.nameplate1 = nil
cmd("spares 12")
combat = true
for _, frame in ipairs(frames) do
    if frame.combatDriver then frame.shown, frame.attrs["state-enemy"] = true, "yes" end
end
event("PLAYER_TARGET_CHANGED")
compactRows(2)
units.nameplate1 = "Fresh opponent"
event("NAME_PLATE_UNIT_ADDED", "nameplate1")
compactRows(3)
assert(shows("Fresh opponent"))
combat = false
for _, frame in ipairs(frames) do
    if frame.combatDriver then frame.shown, frame.attrs["state-enemy"] = false, "no" end
end
event("PLAYER_REGEN_ENABLED")
for i = 1, 40 do
    local unit = "nameplate" .. i
    units[unit] = "Crowd " .. i
    event("NAME_PLATE_UNIT_ADDED", unit)
end
compactRows(36)
local totalShown = false
for _, frame in ipairs(frames) do
    if frame.txt == "40 enemies" then totalShown = true end
end
assert(totalShown, "Header should count contacts beyond the 36 visible rows")

local current = compactRows(36)[1]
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
assert(current.surface.rgba[4] == 1 and current.surface.rgba[1] < 0.05 and not current.glow.shown)
UnitIsUnit = normalIsUnit
event("PLAYER_TARGET_CHANGED")
assert(not current.isCurrent and current.name.rgb[1] ~= 1)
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
local row = compactRows(36)[1]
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

-- Enemy nameplates off: turned back on outside combat only, announced once,
-- and left alone while the radar is hidden.
local cvars, said = {nameplateShowEnemies = "0"}, 0
C_CVar = {GetCVar = function(name) return cvars[name] end, GetCVarInfo = noop,
    SetCVar = function(name, value) cvars[name] = value end}
local realPrint = print
print = function(text)
    if tostring(text):find("enemy nameplates were off", 1, true) then said = said + 1 end
end
combat = true
event("PLAYER_ENTERING_WORLD")
assert(cvars.nameplateShowEnemies == "0", "Nameplate setting changed in combat")
combat = false
event("PLAYER_ENTERING_WORLD")
assert(cvars.nameplateShowEnemies == "1" and said == 1)
cvars.nameplateShowEnemies = "0"
event("PLAYER_REGEN_ENABLED")
assert(cvars.nameplateShowEnemies == "1" and said == 1, "Restored again, announced only once")
cmd("")
cvars.nameplateShowEnemies = "0"
event("PLAYER_ENTERING_WORLD")
assert(cvars.nameplateShowEnemies == "0", "A hidden radar must leave nameplates alone")
cmd("")
local db = GoblinEyeTargetWatchDB
db.autoPlates = false
event("PLAYER_ENTERING_WORLD")
assert(cvars.nameplateShowEnemies == "0", "Auto-enable switched off must leave nameplates alone")
db.autoPlates = nil
print = realPrint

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

-- Window scale, column direction and lock. Saved positions stay in screen
-- units at every scale.
local panel = GoblinEyeTargetWatchFrame
local anchor = panel.parent
local grewLeft
local realGrow = addon.SetGrowLeft
addon.SetGrowLeft = function(value) grewLeft = value; realGrow(value) end
db.scale = 150
combat = true
assert(addon.ApplyLayout() == "after combat" and anchor.scale ~= 1.5)
combat = false
event("PLAYER_REGEN_ENABLED")
assert(anchor.scale == 1.5 and anchor.point[4] == 205 / 1.5 and grewLeft == true)
db.grow = "right"
addon.ApplyLayout()
assert(grewLeft == false)
db.grow = "left"
db.scale = 50
addon.ApplyLayout()
assert(grewLeft == true and anchor.scale == 0.5)
db.grow = nil
addon.ApplyLayout()
assert(grewLeft == false, "Auto growth follows the window side")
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
addon.SetGrowLeft = realGrow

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
db.rares, db.exactStrip = nil, nil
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
proxy("reach").set(250)
assert(db.reach == 200)
-- The Settings page's Defaults button: every option back to its default.
for key, default in pairs(addon.defaults) do proxy(key).set(default) end
assert(not db.hidden and panel.shown and addon.CurrentView() == "targets" and anchor.scale == 1 and db.reach == 100)
cmd("options")
assert(opened == 42)
for _, b in ipairs(buttons) do
    if b.label == "Grudge list" then b.onClick() end
end
assert(next(db.grudges) == nil)

-- Exact-click strip: each enemy's nameplate mouse area follows a strip at the
-- right end of its row, so same-named enemies are told apart by the strip.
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
    db.exactStrip = true -- off by default; these checks exercise it
    db.cyclePacks = false -- exercise the individual nameplate experiment first
    local plates, addTick = {}, false
    local delayed = {}
    local normalAfter = C_Timer.After
    C_Timer.After = function(seconds, fn)
        if seconds == 0.25 then delayed[#delayed+1] = fn end
    end
    function methods:SetSize(w, h) self.width, self.height = w, h end
    function methods:GetSize() return self.width, self.height end
    local function newPlate(token)
        local p = CreateFrame("Frame", (token:gsub("nameplate", "NamePlate")))
        p.SetAllHitTestPoints = function(self, region) self.hit = region end
        p.SetHitTestPoints = function(self, anchors) self.hit = anchors end
        p.GetHitTestPoints = function() return {"wow"} end
        p.CanChangeHitTestPoints = function() return not combat or addTick end
        p.SetStackingBoundsFrame = function(self, frame) self.bounds = frame end
        p:SetSize(140, 50)
        p.UnitFrame = CreateFrame("Button")
        p.UnitFrame:SetSize(140, 50)
        plates[token] = p
        return p
    end
    C_NamePlate.GetNamePlateForUnit = function(token) return plates[token] end
    local function rowFor(token)
        for _, frame in ipairs(frames) do
            if frame.zone and frame.plateToken == token and frame.shown then return frame end
        end
    end
    event("PLAYER_REGEN_ENABLED")

    for i = 1, 2 do
        units["nameplate" .. i] = "Snapjaw"
        newPlate("nameplate" .. i)
        event("NAME_PLATE_UNIT_ADDED", "nameplate" .. i)
    end
    -- A pet targeting one of these copies supplies an exact unit reference.
    local sameUnit = UnitIsUnit
    units.pettarget = "Snapjaw"
    UnitIsUnit = function(a, b)
        if a == "pettarget" and b == "nameplate2" then return true end
        return sameUnit(a, b)
    end
    event("PLAYER_REGEN_ENABLED")
    local direct = assert(rowFor("nameplate2"))
    assert(direct.actionButton and direct.actionButton.binding == "/target [@pettarget,harm,nodead]")
    assert(direct.actionButton.insets[2] == 0 and not direct.zoneToken and not direct.zoneGuard.shown)
    assert(plates.nameplate2.hit.allPoints == plates.nameplate2.UnitFrame)
    assert(rowFor("nameplate1").zoneToken == "nameplate1", "Only the unbound copy should use its plate")
    units.pettarget = nil
    UnitIsUnit = sameUnit
    event("PLAYER_REGEN_ENABLED")
    local row1, row2 = assert(rowFor("nameplate1")), assert(rowFor("nameplate2"))
    local sharedButtons = 0
    for _, b in ipairs(addon.GetTargets()) do
        assert(not (b.binding or ""):find("Snapjaw", 1, true), "A shared name cannot identify a particular mob")
        if b.bindingCue == "Shared name" then sharedButtons = sharedButtons + 1 end
    end
    assert(sharedButtons >= 1, "Expected an ambiguous fallback binding")
    for i = 1, 2 do
        local p = plates["nameplate" .. i]
        local box = p.UnitFrame.allPoints
        assert(p.width == 512 and p.height == 256)
        assert(box.width == 140 and box.height == 50 and box.point[1] == "BOTTOM")
        assert(p.bounds == p.UnitFrame and p.bounds ~= p.hit)
    end
    -- Model one accepted size and one client reset before the delayed read.
    plates.nameplate2:SetSize(140, 50)
    for _, fn in ipairs(delayed) do fn() end
    local samples = table.concat(addon.probeLog, " | ")
    assert(samples:find("after 0.25s 512.0x256.0", 1, true))
    assert(samples:find("after 0.25s 140.0x50.0", 1, true))
    for i, row in ipairs({row1, row2}) do
        local helper = plates["nameplate" .. i].hit
        assert(helper and helper.allPoints == row.zone, "Nameplate mouse area must follow its own row's strip")
        assert(row.insets[2] == 356 and row.zoneToken == "nameplate" .. i and row.identity)
    end

    -- In combat WoW allows the change only on the moment a plate appears.
    combat = true
    units.nameplate3 = "Snapjaw"
    newPlate("nameplate3")
    addTick = true
    event("NAME_PLATE_UNIT_ADDED", "nameplate3")
    addTick = false
    assert(plates.nameplate3.hit and plates.nameplate3.hit.allPoints == assert(rowFor("nameplate3")).zone)
    units.nameplate4 = "Snapjaw"
    newPlate("nameplate4")
    event("NAME_PLATE_UNIT_ADDED", "nameplate4")
    assert(plates.nameplate4.hit == nil, "Changed a mouse area in combat when WoW refused it")
    assert(plates.nameplate3.width == 140, "Layout changed in combat")
    combat = false
    event("PLAYER_REGEN_ENABLED")
    assert(plates.nameplate3.width == 512, "Deferred layout missing")
    assert(plates.nameplate4.hit, "Armed after combat")

    -- Hover feedback; a strip that never reaches the nameplate turns itself off.
    local over, mouseover = nil, nil
    function methods:IsMouseOver() return self == over end
    local normalIsUnit = UnitIsUnit
    UnitIsUnit = function(a, b)
        if a == "mouseover" then return mouseover == b end
        if a == "target" then return b == "nameplate2" end
        return normalIsUnit(a, b)
    end
    local said = {}
    print = function(text) said[#said + 1] = tostring(text) end
    for _ = 1, 9 do
        over = row1.zone
        addon.CheckZoneHover()
        clock = clock + 1
        addon.CheckZoneHover()
        over = nil
        addon.CheckZoneHover()
    end
    assert(db.exactStrip == false and plates.nameplate1.hit[1] == "wow", "Unreached strip should give WoW its area back")
    assert(plates.nameplate1.bounds == plates.nameplate1.UnitFrame, "Stacking bounds not given back")
    for _, b in ipairs(addon.GetTargets()) do assert(b.insets[2] == 0) end
    assert(row1.insets[2] == 0 and not row1.zoneToken)
    assert(said[1]:find("exact clicks are off", 1, true))
    -- After automatic fallback, all three namesake buttons must actually
    -- receive clicks and carry a nonempty macro, including during combat.
    for _, fighting in ipairs({false, true}) do
        combat = fighting
        addon.RefreshNow()
        for i = 1, 3 do
            local r = assert(rowFor("nameplate" .. i))
            local b = assert(r.actionButton)
            assert(r.name.txt == "Snapjaw")
            assert(b.attrs.macrotext1 == "/targetexact Snapjaw" and b.insets[2] == 0)
            assert(not r.mouseClick and not r.zoneToken and not r.zoneGuard.shown)
            assert(r.roleLabel == "Shared name · any copy" or r.shownUnit == "target")
        end
    end
    combat = false
    db.exactStrip = true
    addon.ApplyExactStrip()
    assert(plates.nameplate1.hit.allPoints == row1.zone and row1.zoneToken == "nameplate1")
    -- Reaching the right enemy lights the strip gold without a chat message.
    units.mouseover, mouseover, over = "Snapjaw", "nameplate2", row2.zone
    addon.CheckZoneHover()
    assert(not row2.zoneGuard.shown and not row2.zoneGuard.mouseMotion)
    assert(row2.zoneLook == "exact" and row2.hovered and #said == 1)
    event("PLAYER_TARGET_CHANGED")
    local logged = table.concat(addon.probeLog, " | ")
    assert(logged:find("hover", 1, true) and logged:find("targeted that enemy", 1, true))
    mouseover = "nameplate1"
    addon.CheckZoneHover()
    assert(row2.zoneGuard.shown and row2.zoneGuard.mouseClick)
    assert(row2.zoneLook == "other", "A strip leading to another enemy must show red")
    over, units.mouseover, mouseover = nil, nil, nil
    addon.CheckZoneHover()
    assert(row2.zoneLook == nil and not row2.hovered and #said == 1)
    print = realPrint
    UnitIsUnit = normalIsUnit

    -- The public size API may cap the request. Only the accepted size is
    -- tried on individual plates and the game-wide setting is restored.
    UIParent:SetSize(900, 600)
    local globalW, globalH, calls = 140, 50, 0
    C_NamePlate.GetNamePlateSize = function() return globalW, globalH end
    C_NamePlate.SetNamePlateSize = function(w, h)
        calls = calls + 1
        globalW, globalH = math.min(w, 800), math.min(h, 300)
    end
    combat = true
    assert(addon.ProbeScreenSize():find("outside combat") and calls == 0)
    combat = false
    assert(addon.ProbeScreenSize():find("800.0x300.0", 1, true))
    assert(calls == 2 and globalW == 140 and globalH == 50)
    assert(plates.nameplate1.width == 800 and plates.nameplate1.height == 300)
    C_NamePlate.SetNamePlateSize = function() error("unavailable") end
    assert(addon.ProbeScreenSize():find("refused") and globalW == 140)

    -- Turned off in the options: every nameplate gets WoW's own area back.
    db.exactStrip = false
    addon.ApplyExactStrip()
    for i = 1, 4 do assert(plates["nameplate" .. i].hit[1] == "wow") end
    for i = 1, 4 do
        local p = plates["nameplate" .. i]
        assert(p.width == 140 and p.height == 50 and p.UnitFrame.allPoints == p)
    end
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
        assert(not r.zoneToken and not r.mouseClick and b.acceptsClicks)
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
    -- Frozen click slots must not act for the member that used to be there.
    local function put(n, name)
        local unit = "nameplate" .. n
        units[unit] = name
        newPlate(unit)
        event("NAME_PLATE_UNIT_ADDED", unit)
    end
    units.nameplate1 = "Ash"
    put(2, "Cinder")
    put(3, "Oak")
    put(4, "Birch")
    local oakTag = rowFor("nameplate3").tag
    combat = true
    units.nameplate3 = "Ash"
    addon.RefreshNow()
    local ash1, ash2 = rowFor("nameplate1"), rowFor("nameplate3")
    local group = assert(ash1.card)
    assert(ash1.parent == group and ash2.parent == group and group.title.txt == "Ash")
    assert(ash1.cardHead and not ash2.cardHead and ash2.position == ash1.position + 1)
    assert(not ash1.name.shown and not ash2.name.shown and ash2.tag == oakTag)
    assert(not ash2.actionButton and ash2.mouseClick, "Moved row let the old slot select Cinder")
    assert(not rowFor("nameplate2").card and rowFor("nameplate2").name.shown)
    combat = false
    units.nameplate4 = "Cinder"
    event("PLAYER_REGEN_ENABLED")
    local c1, c2 = rowFor("nameplate2"), rowFor("nameplate4")
    assert(c1.card and c1.card ~= group and c1.card == c2.card and c1.card.title.txt == "Cinder")
    for i = 1, 4 do
        local r = rowFor("nameplate" .. i)
        assert(r.actionButton.smartContact.plate == r.plateToken)
    end
    -- A pack across a column boundary shows each member once under its heading.
    for i = 1, 14 do put(i, "Ash") end
    local tags, cards = {}, {}
    for i = 1, 14 do
        local r = assert(rowFor("nameplate" .. i))
        assert(r:IsVisible() and r.parent == r.card and r.card.title.txt == "Ash")
        assert(r.cardHead == ((r.position - 1) % 12 == 0))
        assert(not tags[r.tag])
        tags[r.tag], cards[r.card] = true, true
    end
    local numberOfCards = 0
    for _ in pairs(cards) do numberOfCards = numberOfCards + 1 end
    assert(numberOfCards == 2)
    for i = 2, 14 do
        units["nameplate" .. i] = nil
        event("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i)
    end
    local remaining = rowFor("nameplate1")
    assert(not remaining.card and remaining.name.shown and remaining.name.txt == "Ash")
    for card in pairs(cards) do assert(not card.shown) end
    C_Timer.After = normalAfter
    db.exactStrip = nil
    C_NamePlate.GetNamePlateForUnit = noop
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

-- Spoken callouts: opt-in, short, muted with the alerts, and prioritized.
local spoken, stops, voiceUsed = {}, 0, nil
C_VoiceChat = {
    SpeakText = function(voice, text) voiceUsed = voice; spoken[#spoken + 1] = text end,
    StopSpeakingText = function() stops = stops + 1 end,
    GetTtsVoices = function() return {{voiceID = 7, name = "Default"}} end,
}
local function lastSaid() return spoken[#spoken] end
local function finished() event("VOICE_CHAT_TTS_PLAYBACK_FINISHED") end
do
    clock = clock + 100
    addon.AlarmArrivals(db, {{name = "Quiet Foe"}})
    assert(#spoken == 0, "Speech must be opt-in")
    cmd("speech on")
    assert(db.speech == true and addon.Get("speech"))
    addon.AlarmArrivals(db, {{name = "Rook Hollow", onYou = true}})
    assert(lastSaid() == "Enemy Rook Hollow, targeting you" and voiceUsed == 7)
    finished()
    addon.AlarmArrivals(db, {{name = "Ash Reed"}, {name = "Bo Vale"}})
    assert(lastSaid() == "Enemy Ash Reed, plus 1")
    finished()
    local count = #spoken
    cmd("alarm off")
    addon.AlarmArrivals(db, {{name = "Muted Foe"}})
    addon.AlarmVanished(db, "Muted Foe", 10)
    assert(not addon.AlarmCastOnYou(db, "Frostbolt") and #spoken == count, "Alarm off must silence speech")
    cmd("alarm on")
    IsInInstance = function() return true, "pvp" end
    addon.AlarmArrivals(db, {{name = "BG Foe"}})
    addon.AlarmVanished(db, "BG Foe", 10)
    assert(#spoken == count, "Battleground player alerts are off by default")
    IsInInstance = function() return false, "none" end
    addon.AlarmVanished(db, "Rook Hollow", 15)
    assert(lastSaid() == "Lost contact, close")
    finished()
    db.vanish = false
    addon.AlarmVanished(db, "Rook Hollow", 15)
    assert(#spoken == count + 1, "Stealth warning switched off")
    db.vanish = nil
    -- A cast warning cuts in on an arrival; nothing lower cuts in on it.
    addon.AlarmArrivals(db, {{name = "First Wave"}})
    local before = stops
    assert(addon.AlarmCastOnYou(db, "Frostbolt"))
    assert(stops == before + 1 and lastSaid() == "Frostbolt on you")
    local bannerBefore = heard
    addon.AlarmArrivals(db, {{name = "Second Wave"}})
    addon.AlarmVanished(db, "Second Wave", 10)
    assert(lastSaid() == "Frostbolt on you" and heard > bannerBefore, "Arrival cut into a cast warning")
    assert(addon.AlarmCastOnYou(db, secret) and lastSaid() == "Cast on you", "A newer cast replaces the old one")
    clock = clock + 10 -- the estimate expires even without a finished report
    addon.AlarmArrivals(db, {{name = "Third Wave"}})
    assert(lastSaid() == "Enemy Third Wave")
    finished()
    checkMarker("spoken bounty", 1, nil, 1)
    assert(lastSaid() == "Bounty nearby")
    finished()
    count = #spoken
    db.rares = false
    checkMarker("quiet spoken rare", 0, "VignetteKill", 0)
    assert(#spoken == count, "Rare alerts off must silence the rare callout")
    db.rares = nil
    C_TTSSettings = {
        GetVoiceOptionID = function(kind) return kind == 0 and 3 or nil end,
        GetSpeechRate = function() return 2 end, GetSpeechVolume = function() return 80 end,
    }
    Enum.TtsVoiceType = {Standard = 0}
    addon.AlarmVanished(db, "Voice Check", 10)
    assert(voiceUsed == 3, "WoW's chosen voice should be used")
    finished()
end

-- Casts aimed at you: a readable true from PlayerIsSpellTarget only, spoken
-- once per cast, and separate from the enemy's selected target.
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
    local function targetingYou(row) return (row.contacts.txt or ""):find("Targeting you", 1, true) ~= nil end
    local count = #spoken
    local row = cast("c1", 1000, true)
    assert(row.castYou.shown and row.castYou.txt == "→ YOU" and row.cast.shown, "Cast on you")
    assert(#spoken == count + 1 and lastSaid() == "Shadow Bolt on you")
    addon.RefreshNow()
    clock = clock + 0.3
    addon.RefreshNow()
    assert(#spoken == count + 1, "The same cast was announced twice")
    row = cast("c2", 2500, true)
    assert(row.castYou.shown and #spoken == count + 2, "A consecutive cast must be announced again")
    -- The start time hidden: a readable cast ID alone separates casts.
    row = cast("id-only 1", secret, true)
    assert(row.castYou.shown and #spoken == count + 3)
    cast("id-only 2", secret, true)
    assert(#spoken == count + 4, "A readable cast ID must separate consecutive casts")
    count = count + 2
    -- The enemy selecting you is a different cue.
    selectsMe = true
    row = cast("c3", 4000, false)
    assert(not row.castYou.shown and targetingYou(row) and #spoken == count + 2, "Selection treated as a cast on you")
    -- Duel check in miniature: the enemy keeps your pet selected and
    -- alternates casts at the pet and at you.
    selectsMe = false
    for i, atMe in ipairs({false, true, false, true}) do
        row = cast("pet-owner " .. i, 5000 + i * 1500, atMe)
        assert(row.castYou.shown == atMe and not targetingYou(row), "Pet and owner casts mixed up")
    end
    assert(#spoken == count + 4)
    -- Hidden, refused and unavailable answers show nothing and stay quiet.
    row = cast("hidden", 12000, secret)
    assert(not row.castYou.shown and #spoken == count + 4)
    PlayerIsSpellTarget = function() error("restricted") end
    row = cast("refused", 13500, true)
    assert(not row.castYou.shown and #spoken == count + 4)
    PlayerIsSpellTarget = nil
    row = cast("unavailable", 15000, true)
    assert(not row.castYou.shown and #spoken == count + 4)
    local probes = table.concat(addon.probeLog, " | ")
    for _, outcome in ipairs({"true", "false", "hidden", "refused", "unavailable"}) do
        assert(probes:find("cast target check: " .. outcome, 1, true), "Missing probe for " .. outcome)
    end
    PlayerIsSpellTarget = function(unit) return onMe[unit] end
    -- Channels: one announcement for the whole channel.
    casting.nameplate1 = nil
    channeling.nameplate1 = {start = 20000, name = "Drain Life"}
    onMe.nameplate1 = true
    addon.RefreshNow()
    clock = clock + 0.5
    addon.RefreshNow()
    row = assert(rowOf("nameplate1"))
    assert(row.castYou.shown and lastSaid() == "Drain Life on you" and #spoken == count + 5)
    channeling.nameplate1 = nil
    -- No readable cast ID or start time: cast-start events tell casts apart.
    event("UNIT_SPELLCAST_START", "nameplate1")
    row = cast(secret, secret, true, secret)
    assert(row.castYou.shown and lastSaid() == "Cast on you" and #spoken == count + 6)
    addon.RefreshNow()
    assert(#spoken == count + 6)
    event("UNIT_SPELLCAST_START", "nameplate1")
    cast(secret, secret, true, secret)
    assert(#spoken == count + 7, "Event-counted cast not announced")
    -- Without events either, a cast that reappears counts as a new one.
    units.nameplate2 = "Silent Caster"
    event("NAME_PLATE_UNIT_ADDED", "nameplate2")
    casting.nameplate1 = nil
    casting.nameplate2 = {id = secret, start = secret, name = "Frostbolt"}
    onMe.nameplate2 = true
    clock = clock + 0.5
    addon.RefreshNow()
    assert(assert(rowOf("nameplate2")).castYou.shown and #spoken == count + 8)
    addon.RefreshNow()
    assert(#spoken == count + 8)
    casting.nameplate2 = nil
    addon.RefreshNow()
    assert(not rowOf("nameplate2").castYou.shown)
    casting.nameplate2 = {id = secret, start = secret, name = "Frostbolt"}
    addon.RefreshNow()
    assert(#spoken == count + 9, "A reappearing cast was not announced")
    -- Alerts off: the bar still says so, but nothing is spoken.
    cmd("alarm off")
    row = cast("muted", 30000, true)
    assert(row.castYou.shown and #spoken == count + 9)
    cmd("alarm on")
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
addon.UnitRangeLabel = normalRange
print("Passed combat gap and binding, marker filtering and muting, death attribution, armor identity, battleground scoreboard, enemy-nameplate, alert option, world marker, window layout, options page, exact-click, power strip, range trend, spoken callout and cast-on-you checks.")
