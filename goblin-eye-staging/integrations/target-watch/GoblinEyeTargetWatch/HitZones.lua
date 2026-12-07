local _, addon = ...

-- Exact clicks, even among enemies that share a name. WoW Forever lets an
-- addon say where the mouse interacts with a nameplate
-- (NamePlate:SetAllHitTestPoints). Each enemy's nameplate mouse area is moved
-- onto its whole row: hovering the row is hovering that exact enemy, and
-- clicking it targets that enemy the way a click on its nameplate does. In
-- combat WoW allows the change only on the moment a nameplate first appears,
-- which is when the radar sets it.

local helpers = {}   -- token -> frame the plate's mouse area follows
local armed = {}     -- token -> plate frame whose mouse area follows its helper
local saved = {}     -- plate frame -> WoW's own mouse area anchors (false if unreadable)
local ours = setmetatable({}, { __mode = "k" })  -- plate frames pointing at a strip
local zoneRows = {}
local bounded = setmetatable({}, { __mode = "k" })  -- plate frames whose stacking bounds are ours

-- Bump when the experiment changes: it gets one fresh trial.
addon.ExactTrial = 3

local function publicTrue(value) return not issecretvalue(value) and value == true end

-- Battlegrounds and dungeons hide nameplate frames from addons.
function addon.ExactStripOn()
    if not addon.Get("exactStrip") then return false end
    local inInstance = IsInInstance and IsInInstance()
    return not publicTrue(inInstance)
end

local function plateFrame(token)
    local plate = C_NamePlate.GetNamePlateForUnit(token)
    if not plate or plate:IsForbidden() or not plate.SetAllHitTestPoints then return nil end
    return plate
end

local refusals = 0
local function note(token, what)
    if refusals < 6 then
        refusals = refusals + 1
        addon.Probe(("exact click setup %s: %s (combat=%s)"):format(token, tostring(what), tostring(InCombatLockdown())))
    end
end

-- Each parked helper gets its own spot off screen, so no two overlap.
local parked = 0
local function park(h)
    if not h.spot then
        parked = parked + 1
        h.spot = parked
    end
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", -50 - h.spot * 4, -50)
    h:SetSize(1, 1)
    h.row = nil
end

local function helper(token)
    local h = helpers[token]
    if not h then
        h = CreateFrame("Frame", nil, UIParent)
        h:EnableMouse(false)
        park(h)
        helpers[token] = h
    end
    return h
end

local function restore(plate)
    local anchors = saved[plate]
    if not (anchors and pcall(plate.SetHitTestPoints, plate, anchors)) then
        pcall(plate.SetAllHitTestPoints, plate, plate)
    end
    if bounded[plate] then
        local unitFrame = type(plate.UnitFrame) == "table" and plate.UnitFrame or plate
        pcall(plate.SetStackingBoundsFrame, plate, unitFrame)
        bounded[plate] = nil
    end
    ours[plate] = nil
end

-- Experiment 2: WoW clamps a nameplate's mouse area to "the bounds of the
-- nameplate". The stacking bounds frame may be what defines them, so the
-- row becomes that frame too.
local boundsLogged = 0
local function setBounds(token, plate, h)
    if not plate.SetStackingBoundsFrame then return end
    local ok, err = pcall(plate.SetStackingBoundsFrame, plate, h)
    if ok then bounded[plate] = true end
    if boundsLogged < 3 then
        boundsLogged = boundsLogged + 1
        addon.Probe(("exact click bounds %s: %s (combat=%s)"):format(
            token, ok and "set to row" or ("refused: " .. tostring(err)), tostring(InCombatLockdown())))
    end
end

-- On a nameplate's first moment (any time) or outside combat.
function addon.ArmPlate(token)
    local plate = plateFrame(token)
    if not plate then return end
    if not addon.ExactStripOn() then
        -- A recycled plate still pointing at a strip gets WoW's own area back.
        if ours[plate] then
            local ok, can = pcall(plate.CanChangeHitTestPoints, plate)
            if ok and publicTrue(can) then restore(plate) end
        end
        return
    end
    if armed[token] == plate then return end
    if plate.CanChangeHitTestPoints then
        local ok, can = pcall(plate.CanChangeHitTestPoints, plate)
        if not ok or not publicTrue(can) then
            note(token, ok and "WoW refused the change now" or can)
            return
        end
    end
    if saved[plate] == nil then
        local ok, anchors = pcall(plate.GetHitTestPoints, plate)
        saved[plate] = ok and not issecretvalue(anchors) and type(anchors) == "table" and anchors or false
    end
    addon.ProbePlateGeometry(token, plate)
    local h = helper(token)
    local ok, err = pcall(plate.SetAllHitTestPoints, plate, h)
    if ok then
        armed[token], ours[plate] = plate, true
        setBounds(token, plate, h)
    else
        note(token, err)
    end
end

function addon.ReleasePlate(token)
    armed[token] = nil
    if helpers[token] then park(helpers[token]) end
end

-- Outside combat: give every nameplate WoW's own mouse area back.
function addon.DisarmAll()
    for token, plate in pairs(armed) do
        restore(plate)
        addon.ReleasePlate(token)
    end
end

-- The row's mouse area for its enemy, and an outline that shows on hover:
-- gold when the mouse reaches that exact enemy, red for a different one,
-- grey when it reaches none.
function addon.AddZone(row, width)
    local z = CreateFrame("Frame", nil, row)
    z:SetAllPoints()
    z:EnableMouse(false)
    row.zone, row.zoneWidth = z, width
    row.zoneLines = {}
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = row:CreateTexture(nil, "OVERLAY")
        if i <= 2 then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(2)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(2)
        end
        t:Hide()
        row.zoneLines[i] = t
    end
    zoneRows[#zoneRows + 1] = row
end

local looks = {
    exact = { 1, 0.82, 0.22, 0.95 },
    other = { 1, 0.25, 0.20, 0.95 },
    none = { 0.6, 0.6, 0.6, 0.7 },
}
local function setLook(row, state)
    if row.zoneLook == state then return end
    row.zoneLook = state
    local look = looks[state]
    for _, t in ipairs(row.zoneLines) do
        if look then
            t:SetColorTexture(look[1], look[2], look[3], look[4])
            t:Show()
        else
            t:Hide()
        end
    end
end

-- Per refresh, for each visible row (token nil for rows without a nameplate).
-- The row lets the mouse through to its enemy's nameplate area only while
-- that area is on this row. Returns true when the row clicks exactly.
function addon.SetRowZone(row, token)
    if not row.zone then return false end
    local live = token and armed[token] and armed[token] == plateFrame(token) and addon.ExactStripOn()
    row.zoneToken = live and token or nil
    if live then
        row:SetHitRectInsets(0, row.zoneWidth, 0, 0)
    else
        row:SetHitRectInsets(0, 0, 0, 0)
        setLook(row, nil)
    end
    return live and true or false
end

-- plateRow: token -> the visible row showing it. Every other helper is parked
-- off screen, so a nameplate without a row takes no clicks from the window.
function addon.PlaceZones(plateRow)
    for token, h in pairs(helpers) do
        local row = plateRow[token]
        if row and row.zoneToken == token then
            if h.row ~= row then
                h:ClearAllPoints()
                h:SetAllPoints(row.zone)
                h.row = row
            end
        elseif h.row then
            park(h)
        end
    end
end

-- Hover feedback and a record of what WoW did, for the probe log.
local hoverRow, hoverSince, hoverState, reported
local hits, misses, logged, announced = 0, 0, 0, false

local function focusNote(token)
    local focus
    if GetMouseFoci then
        local ok, foci = pcall(GetMouseFoci)
        focus = ok and type(foci) == "table" and foci[1]
    elseif GetMouseFocus then
        local ok, f = pcall(GetMouseFocus)
        focus = ok and f
    end
    if not focus then return "none" end
    if focus == armed[token] then return "its nameplate" end
    local ok, name = pcall(focus.GetName, focus)
    return ok and type(name) == "string" and name or "unnamed frame"
end

-- Is the mouse inside the enemy's own nameplate frame? Tells apart "the row
-- reaches the mob" from "the mob's nameplate happened to sit behind the row".
local function overPlate(plate)
    if not plate then return "no plate" end
    local ok, over = pcall(plate.IsMouseOver, plate)
    if not ok then return "refused" end
    if issecretvalue(over) then return "secret" end
    return tostring(over)
end

-- Which listed enemy the mouse reached instead, if any.
local function mouseoverToken()
    for token in pairs(armed) do
        if publicTrue(UnitIsUnit("mouseover", token)) then return token end
    end
    return publicTrue(UnitExists("mouseover")) and "an unlisted unit" or "nothing"
end

local function record(state, row)
    local token = row.zoneToken
    local plate = token and armed[token]
    local okShown, shown = false, nil
    if plate then okShown, shown = pcall(plate.IsVisible, plate) end
    local visible = okShown and publicTrue(shown)
    if state == "exact" or state == "other" then
        hits = hits + 1
    elseif visible or not okShown then
        misses = misses + 1
    end
    if logged < 30 then
        logged = logged + 1
        local h = helpers[token]
        addon.Probe(("exact click hover %s (%s): %s, reached %s, inside its nameplate frame=%s, helper on row=%s, combat=%s"):format(
            tostring(row.tag), tostring(token), state, mouseoverToken(), overPlate(plate),
            tostring(h ~= nil and h.row == row), tostring(InCombatLockdown())))
    end
    if state == "exact" and not announced then
        announced = true
        print("Goblin Eye: exact clicks work. Click a row to target that exact enemy.")
    end
    if hits == 0 and misses >= 8 and not InCombatLockdown() and addon.Get("exactStrip") then
        GoblinEyeTargetWatchDB.exactStrip = false
        print("Goblin Eye: WoW didn't pass the mouse to the nameplates, so exact clicks are off and rows target by name again. You can turn them back on in the options.")
        if addon.ApplyExactStrip then addon.ApplyExactStrip() end
    end
end

-- The row takes no mouse while its enemy's area is on it, so hover effects
-- come from here.
local function enter(row)
    local script = row:GetScript("OnEnter")
    if script then script(row) end
end
local function leave(row)
    local script = row:GetScript("OnLeave")
    if script then script(row) end
end

function addon.CheckZoneHover()
    local row
    for _, r in ipairs(zoneRows) do
        if r.zoneToken and r:IsVisible() and r.zone:IsMouseOver() then row = r break end
    end
    if row ~= hoverRow then
        if hoverRow then
            setLook(hoverRow, nil)
            leave(hoverRow)
        end
        hoverRow, hoverSince, hoverState, reported = row, GetTime(), nil, false
        if row then enter(row) end
    end
    if not row then return end
    local token = row.zoneToken
    local state
    if publicTrue(UnitIsUnit("mouseover", token)) then
        state = "exact"
    elseif publicTrue(UnitExists("mouseover")) then
        state = "other"
    else
        state = "none"
    end
    if state ~= hoverState then
        hoverState = state
        setLook(row, state)
    end
    if not reported and (state ~= "none" or GetTime() - hoverSince > 0.4) then
        reported = true
        record(state, row)
    end
end

-- A failure here stops the check and is logged once, never repeated.
local driver = CreateFrame("Frame")
local acc = 0
driver:SetScript("OnUpdate", function(self, elapsed)
    acc = acc + elapsed
    if acc < 0.05 then return end
    acc = 0
    local ok, err = pcall(addon.CheckZoneHover)
    if not ok then
        self:SetScript("OnUpdate", nil)
        addon.Probe("exact click hover check stopped: " .. tostring(err))
    end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
local clicksLogged = 0
events:SetScript("OnEvent", function()
    if not hoverRow or clicksLogged >= 15 then return end
    clicksLogged = clicksLogged + 1
    local token = hoverRow.zoneToken
    local result = token and publicTrue(UnitIsUnit("target", token)) and "that enemy" or "a different unit"
    addon.Probe(("exact click %s: targeted %s, combat=%s"):format(
        tostring(hoverRow.tag), result, tostring(InCombatLockdown())))
end)

function addon.ResetZoneStats()
    hits, misses, logged, announced = 0, 0, 0, false
end

local function describe(frame)
    if type(frame) ~= "table" then return "absent" end
    local okName, name = pcall(frame.GetName, frame)
    local okType, kind = pcall(frame.GetObjectType, frame)
    return (okName and tostring(name) or "name?") .. " " .. (okType and tostring(kind) or "type?")
end

-- A value as text, marking secret ones instead of touching them.
local function show(value)
    if issecretvalue(value) then return "secret" end
    if type(value) == "number" then return ("%.1f"):format(value) end
    if type(value) == "table" then return describe(value) end
    return tostring(value)
end

-- Once per session, on the first nameplate armed outside combat: what an
-- addon may do to a nameplate's frame, for the next experiments. Every
-- change is undone on the spot, before the screen draws.
local geometryProbed = false
function addon.ProbePlateGeometry(token, plate)
    if geometryProbed or InCombatLockdown() then return end
    geometryProbed = true
    local parts = {}
    local function add(label, ok, ...)
        if not ok then parts[#parts + 1] = label .. "=refused" return end
        local values = {}
        for i = 1, select("#", ...) do values[i] = show((select(i, ...))) end
        parts[#parts + 1] = label .. "=" .. table.concat(values, ",")
    end
    add("points", pcall(plate.GetNumPoints, plate))
    add("point1", pcall(plate.GetPoint, plate, 1))
    local okSize, w, h = pcall(plate.GetSize, plate)
    add("size", okSize, w, h)
    if okSize and type(w) == "number" and type(h) == "number" and not issecretvalue(w) and not issecretvalue(h) then
        local okSet = pcall(plate.SetSize, plate, w * 8, h * 8)
        if okSet then add("size x8", pcall(plate.GetSize, plate)) else add("size x8", false) end
        pcall(plate.SetSize, plate, w, h)
    end
    local okScale, scale = pcall(plate.GetScale, plate)
    if okScale and type(scale) == "number" and not issecretvalue(scale) then
        local okSet = pcall(plate.SetScale, plate, scale * 4)
        if okSet then add("scale x4", pcall(plate.GetScale, plate)) else add("scale x4", false) end
        pcall(plate.SetScale, plate, scale)
    end
    local unitFrame = type(plate.UnitFrame) == "table" and plate.UnitFrame or nil
    if unitFrame then
        add("unitframe points", pcall(unitFrame.GetNumPoints, unitFrame))
        add("unitframe point1", pcall(unitFrame.GetPoint, unitFrame, 1))
        add("unitframe size", pcall(unitFrame.GetSize, unitFrame))
    end
    for _, name in ipairs({ "nameplateGlobalScale", "nameplateMinScale", "nameplateMaxScale", "nameplateLargerScale",
        "nameplateSelectedScale", "nameplateOverlapV", "nameplateOtherTopInset", "nameplateOtherBottomInset" }) do
        local ok, value = pcall(C_CVar.GetCVar, name)
        parts[#parts + 1] = name .. "=" .. (ok and tostring(value) or "refused")
    end
    addon.Probe(("plate geometry %s: %s"):format(token, table.concat(parts, " ")))
end

-- What this client offers, once per session, for the next round of ideas.
local probedApis = false
local function probeApis()
    local names = {}
    for _, name in ipairs({ "FlipCameraYaw", "MoveViewLeftStart", "MoveViewRightStart", "SetView", "GetMouseFoci",
        "GetMouseFocus", "MouselookStart", "TargetUnit", "SetRaidTarget", "GetCursorPosition" }) do
        names[#names + 1] = name .. "=" .. type(_G[name])
    end
    addon.Probe("apis: " .. table.concat(names, " "))
    local okSize, w, h = pcall(C_NamePlate.GetNamePlateSize)
    local insets = "n/a"
    if C_NamePlateManager and C_NamePlateManager.GetNamePlateHitTestInsets and Enum.NamePlateType then
        local ok, l, r, t, b = pcall(C_NamePlateManager.GetNamePlateHitTestInsets, Enum.NamePlateType.Enemy)
        insets = ok and ("%s,%s,%s,%s"):format(tostring(l), tostring(r), tostring(t), tostring(b)) or "refused"
    end
    local motion = C_CVar.GetCVar("nameplateMotion")
    addon.Probe(("plate size %s x %s, enemy hit insets %s, nameplateMotion=%s"):format(
        okSize and tostring(w) or "refused", okSize and tostring(h) or "", insets, tostring(motion)))
end
-- Never allowed to break the event that calls it.
function addon.ProbeTargetingApis()
    if probedApis then return end
    probedApis = true
    local ok, err = pcall(probeApis)
    if not ok then addon.Probe("api probe failed: " .. tostring(err)) end
end
