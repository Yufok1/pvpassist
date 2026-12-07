local _, addon = ...

-- Experimental row targeting. WoW decides which nameplate receives a click.
local helpers = {}   -- token -> frame the plate's mouse area follows
local armed = {}     -- token -> plate frame whose mouse area follows its helper
local saved = {}     -- plate frame -> WoW's own mouse area anchors (false if unreadable)
local ours = setmetatable({}, { __mode = "k" })  -- plate frames pointing at a strip
local zoneRows = {}
local layouts = {} -- plate -> original dimensions and the visible unit frame
local boxes = setmetatable({}, { __mode = "k" })
local sizeSamples = 0
local trialWidth, trialHeight = 512, 256

addon.ExactTrial = 4

local function publicTrue(value) return not issecretvalue(value) and value == true end

-- Battlegrounds and dungeons hide nameplate frames from addons.
function addon.ExactStripOn()
    if not addon.Get("exactStrip") or addon.Get("hidden") or addon.Get("radarOnly") then return false end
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
    h.row, h.worldBar = nil, nil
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

local function size(frame)
    local ok, w, h = pcall(frame.GetSize, frame)
    if ok and not issecretvalue(w) and not issecretvalue(h)
        and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
        return w, h
    end
end

local function dimensions(frame)
    local w, h = size(frame)
    return w and ("%.1fx%.1f"):format(w, h) or "unavailable"
end

local function anchorBar(bar, region)
    bar:ClearAllPoints()
    bar:SetAllPoints(region)
end

local function restoreLayout(plate)
    local layout = layouts[plate]
    if not layout or InCombatLockdown() then return end
    local resized = pcall(plate.SetSize, plate, layout.w, layout.h)
    -- Blizzard pools unit frames independently of their base plates.
    local anchored = plate.UnitFrame ~= layout.bar or pcall(anchorBar, layout.bar, plate)
    if resized and anchored then layouts[plate] = nil end
end

-- Each eligible plate is enlarged individually so friendly plates and the
-- client's global nameplate preferences keep their normal click areas.
local function prepareLayout(token, plate)
    if InCombatLockdown() or layouts[plate] or not ours[plate] then return end
    local bar = plate.UnitFrame
    if type(bar) ~= "table" then return end
    local w, h = size(plate)
    local bw, bh = size(bar)
    if not w or not bw then return end
    local box = boxes[plate]
    if not box then
        box = CreateFrame("Frame", nil, plate)
        box:EnableMouse(false)
        box:SetPoint("BOTTOM", plate, "BOTTOM")
        boxes[plate] = box
    end
    local layout = { w = w, h = h, bar = bar, token = token }
    layouts[plate] = layout
    local ok, err = pcall(function()
        box:SetSize(bw, bh)
        anchorBar(bar, box)
        plate:SetSize(math.max(w, trialWidth), math.max(h, trialHeight))
        if plate.SetStackingBoundsFrame then plate:SetStackingBoundsFrame(bar) end
        -- A resize can reapply the stock mouse area. Finish with this row.
        if plate.ClearAllHitTestPoints then plate:ClearAllHitTestPoints() end
        plate:SetAllHitTestPoints(helpers[token])
    end)
    if not ok then
        restoreLayout(plate)
        note(token, err)
        return
    end
    if sizeSamples < 4 then
        sizeSamples = sizeSamples + 1
        local immediate = dimensions(plate)
        C_Timer.After(0.25, function()
            if layouts[plate] == layout and armed[token] == plate and plate.UnitFrame == bar then
                addon.Probe(("plate size %s: before %.1fx%.1f, requested %.1fx%.1f, immediate %s, after 0.25s %s, bar %s (was %.1fx%.1f)"):format(
                    token, w, h, math.max(w, trialWidth), math.max(h, trialHeight), immediate, dimensions(plate), dimensions(bar), bw, bh))
            end
        end)
    end
end

local function restore(plate)
    restoreLayout(plate)
    local anchors = saved[plate]
    if not (anchors and pcall(plate.SetHitTestPoints, plate, anchors)) then
        pcall(plate.SetAllHitTestPoints, plate, plate)
    end
    saved[plate], ours[plate] = nil, nil
end

-- On a nameplate's first moment (any time) or outside combat.
function addon.ArmPlate(token)
    local plate = plateFrame(token)
    if not plate then return end
    if not addon.ExactStripOn() or not publicTrue(UnitCanAttack("player", token)) then
        -- A recycled plate still pointing at a strip gets WoW's own area back.
        if ours[plate] then
            local ok, can = pcall(plate.CanChangeHitTestPoints, plate)
            if ok and publicTrue(can) then restore(plate) end
        end
        return
    end
    local layout = layouts[plate]
    if layout and (layout.token ~= token or layout.bar ~= plate.UnitFrame) then
        restoreLayout(plate)
    end
    if armed[token] == plate and ours[plate] == token then
        prepareLayout(token, plate)
        return
    end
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
    local h = helper(token)
    local ok, err = pcall(plate.SetAllHitTestPoints, plate, h)
    if ok then
        armed[token], ours[plate] = plate, token
        prepareLayout(token, plate)
    else
        note(token, err)
    end
end

function addon.ReleasePlate(token)
    local plate = armed[token]
    if plate and ours[plate] == token and not InCombatLockdown() then restore(plate) end
    armed[token] = nil
    if helpers[token] then park(helpers[token]) end
end

-- A removal in lockdown parks the proxy immediately. Once combat ends,
-- restore frames that were released or recycled without another add event.
function addon.RestoreReleasedPlates()
    if InCombatLockdown() then return end
    for plate, token in pairs(ours) do
        if armed[token] ~= plate or plateFrame(token) ~= plate then restore(plate) end
    end
end

-- Outside combat: give every nameplate WoW's own mouse area back.
function addon.DisarmAll()
    for token in pairs(armed) do addon.ReleasePlate(token) end
    for plate in pairs(ours) do restore(plate) end
    for plate in pairs(layouts) do restoreLayout(plate) end
end

-- Ask the public game-wide size API what it accepts, then restore the
-- original setting in the same Lua call, before another frame is drawn.
-- Only the accepted dimensions are used for the per-enemy persistence test.
local function globalSize()
    local ok, w, h = pcall(C_NamePlate.GetNamePlateSize)
    if ok and not issecretvalue(w) and not issecretvalue(h)
        and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
        return w, h
    end
end

function addon.ProbeScreenSize()
    if InCombatLockdown() then return "Run the size probe outside combat." end
    if not addon.ExactStripOn() then return "Enable Exact clicks and show the targeting window outside an instance first." end
    local sw, sh = size(UIParent)
    local oldW, oldH = globalSize()
    if not sw or not oldW or not C_NamePlate.SetNamePlateSize then
        return "The client did not expose the nameplate or screen dimensions."
    end
    addon.DisarmAll()
    -- The plate grows up from its bottom center. Twice the screen width
    -- covers a window across the screen if the client accepts the request.
    local wantedW, wantedH = math.ceil(sw * 2), math.ceil(sh)
    local ok = pcall(C_NamePlate.SetNamePlateSize, wantedW, wantedH)
    local acceptedW, acceptedH = globalSize()
    if acceptedW ~= oldW or acceptedH ~= oldH then
        pcall(C_NamePlate.SetNamePlateSize, oldW, oldH)
        local restoredW, restoredH = globalSize()
        if restoredW ~= oldW or restoredH ~= oldH then
            addon.Probe("screen-size probe: could not confirm restoration of the original nameplate size")
            GoblinEyeTargetWatchDB.exactStrip = false
            addon.ApplyExactStrip()
            return "The client did not confirm restoration of its original nameplate size. Exact clicks are off; reload the UI."
        end
    end
    local message
    if ok and acceptedW and (acceptedW ~= oldW or acceptedH ~= oldH) then
        trialWidth, trialHeight = acceptedW, acceptedH
        sizeSamples = 0
        message = ("Requested %dx%d, client accepted %.1fx%.1f. Delayed plate and bar sizes will be logged."):format(
            wantedW, wantedH, acceptedW, acceptedH)
    else
        message = ("Requested %dx%d. Client refused or retained its original %.1fx%.1f size."):format(
            wantedW, wantedH, oldW, oldH)
    end
    addon.Probe("screen-size probe: " .. message)
    addon.ApplyExactStrip()
    return message
end

-- The row's mouse area for its enemy, and an outline that shows on hover:
-- gold when the mouse reaches that exact enemy, red for a different one,
-- grey when it reaches none.
function addon.AddZone(row, width)
    local z = CreateFrame("Frame", nil, row)
    z:SetAllPoints()
    z:EnableMouse(false)
    -- A click-only child can absorb a miss without taking mouse motion
    -- away from the underlying world plate that supplies the mouseover unit.
    local guard = CreateFrame("Frame", nil, row)
    guard:SetAllPoints(z)
    guard:SetMouseClickEnabled(true)
    guard:SetMouseMotionEnabled(false)
    guard:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or not row.zoneToken then return end
        local same = publicTrue(UnitIsUnit("mouseover", row.zoneToken))
        local other = publicTrue(UnitExists("mouseover"))
        addon.Probe(("blocked row %s (%s): mouseover %s, combat=%s"):format(
            tostring(row.tag), row.zoneToken, same and "matched at press" or (other and "different" or "empty"),
            tostring(InCombatLockdown())))
    end)
    guard:Hide()
    row.zone, row.zoneWidth, row.zoneGuard = z, width, guard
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
    local live = token and armed[token] and armed[token] == plateFrame(token) and ours[armed[token]] == token and addon.ExactStripOn()
    local nextToken = live and token or nil
    if row.zoneToken ~= nextToken then
        row.zoneGuard:SetShown(nextToken ~= nil)
        setLook(row, nil)
    end
    row.zoneToken = nextToken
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
            if h.row ~= row or h.worldBar then
                h:ClearAllPoints()
                h:SetAllPoints(row.zone)
                h.row, h.worldBar = row, nil
            end
        elseif row and row.nativePlate == token and armed[token] and ours[armed[token]] == token then
            -- This row has a secure action. Return the plate mouse area to
            -- the visible world bar while its invisible base is enlarged.
            local bar = armed[token].UnitFrame
            if bar and h.worldBar ~= bar then
                h:ClearAllPoints()
                h:SetAllPoints(bar)
                h.row, h.worldBar = nil, bar
            elseif not bar and (h.row or h.worldBar) then park(h) end
        elseif h.row or h.worldBar then
            park(h)
        end
    end
end

-- Hover feedback and a record of what WoW did, for the probe log.
local hoverRow, hoverToken, hoverSince, hoverState, reported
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
    if state == "exact" then
        hits = hits + 1
    elseif state == "other" or visible or not okShown then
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
        print("Goblin Eye: the pointer reached this row's enemy.")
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
    local token = row and row.zoneToken
    if row ~= hoverRow or token ~= hoverToken then
        if hoverRow then
            hoverRow.zoneGuard:SetShown(hoverRow.zoneToken ~= nil)
            setLook(hoverRow, nil)
            leave(hoverRow)
        end
        hoverRow, hoverToken, hoverSince, hoverState, reported = row, token, GetTime(), nil, false
        if row then enter(row) end
    end
    if not row then return end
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
        row.zoneGuard:SetShown(state ~= "exact")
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
        if hoverRow then hoverRow.zoneGuard:SetShown(hoverRow.zoneToken ~= nil) end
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
    addon.Probe(("target change over row %s: targeted %s, combat=%s"):format(
        tostring(hoverRow.tag), result, tostring(InCombatLockdown())))
end)

function addon.ResetZoneStats()
    hits, misses, logged, announced = 0, 0, 0, false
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
