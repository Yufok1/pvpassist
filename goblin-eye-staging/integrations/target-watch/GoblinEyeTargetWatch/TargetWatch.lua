local addonName, addon = ...
-- One page: three columns of twelve rows.
local perColumn = addon.RowsPerColumn
local pageSize = perColumn * addon.Columns
local rowPitch = 51
local panelWidth = 372
local settings
local nearby = {}
local tracked = {}
local usedTags, nextTag = {}, 1
local lockedPlate
local refresh

local anchor = CreateFrame("Frame", nil, UIParent)
anchor:SetSize(panelWidth, 38)
anchor:SetMovable(true)
anchor:SetClampedToScreen(true)
local panel = CreateFrame("Frame", "GoblinEyeTargetWatchFrame", anchor, "BackdropTemplate")
panel:SetSize(panelWidth, 38)
panel:SetPoint("TOPLEFT", anchor, "TOPLEFT")
panel:EnableMouse(true)
panel:RegisterForDrag("LeftButton")
panel:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
})
panel:SetBackdropColor(0.02, 0.03, 0.035, 0.94)
panel:SetBackdropBorderColor(0.18, 0.55, 0.38, 0.9)
panel:Hide()

-- Title strip: a pulsing "live" dot and a neon accent line along the bottom.
local goblinGreen = { 0.55, 1, 0.38 }
local accent = panel:CreateTexture(nil, "ARTWORK")
accent:SetPoint("BOTTOMLEFT", 1, 1)
accent:SetPoint("BOTTOMRIGHT", -1, 1)
accent:SetHeight(1)
addon.Gradient(accent, "HORIZONTAL", goblinGreen[1], goblinGreen[2], goblinGreen[3], 0.9,
    goblinGreen[1], goblinGreen[2], goblinGreen[3], 0)
local liveDot = panel:CreateTexture(nil, "OVERLAY")
liveDot:SetSize(6, 6)
liveDot:SetPoint("LEFT", 10, 0)
liveDot:SetColorTexture(goblinGreen[1], goblinGreen[2], goblinGreen[3], 1)
liveDot:SetBlendMode("ADD")
local livePulse = addon.Pulse(liveDot, 1, 0.2, 0.8)
panel:HookScript("OnShow", function() livePulse:Play() end)
panel:HookScript("OnHide", function() livePulse:Stop() end)

-- The panel is only the title strip. Each row draws its own bar, so a row
-- that is not in use leaves no visible box behind it.
local growLeft = false
local function rowPoint(position)
    local column = math.floor((position - 1) / perColumn)
    local row = (position - 1) % perColumn
    return 8 + (growLeft and -column or column) * panelWidth, -31 - row * rowPitch
end

local function textAt(parent, font, point, x, y, width, align)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint(point, parent, point, x, y)
    label:SetWidth(width)
    label:SetJustifyH(align)
    label:SetMaxLines(1)
    label:SetShadowColor(0, 0, 0, 1)
    label:SetShadowOffset(1, -1)
    return label
end

local title = textAt(panel, "GameFontNormal", "TOPLEFT", 22, -9, 130, "LEFT")
title:SetText("GOBLIN EYE")
title:SetTextColor(goblinGreen[1], goblinGreen[2], goblinGreen[3])
local status = textAt(panel, "GameFontHighlightSmall", "TOPRIGHT", -8, -10, 108, "RIGHT")
status:SetTextColor(0.78, 0.9, 0.82)

local function addBar(parent, x, y, width, height)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetPoint("TOPLEFT", x, y)
    bar:SetSize(width, height)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.16, 0.20, 0.21, 1)
    return bar
end

local function makeRow()
    local row = CreateFrame("Button", nil, panel)
    row:SetSize(panelWidth - 16, rowPitch - 3)
    row.surface = row:CreateTexture(nil, "BACKGROUND")
    row.surface:SetAllPoints()
    row.health = addBar(row, 35, -17, 309, 3)
    row.name = textAt(row, "GameFontHighlight", "TOPLEFT", 35, -3, 178, "LEFT")
    row.marker = row:CreateTexture(nil, "OVERLAY")
    row.marker:SetSize(14, 14)
    row.marker:SetPoint("TOPLEFT", 216, -3)
    row.marker:Hide()
    row.range = textAt(row, "GameFontHighlightSmall", "TOPRIGHT", -12, -5, 109, "RIGHT")
    row.identity = textAt(row, "GameFontHighlightSmall", "TOPLEFT", 35, -21, 183, "LEFT")
    row.identity:SetTextColor(0.75, 0.80, 0.81)
    row.cast = addBar(row, 35, -34, 183, 13)
    row.cast:SetStatusBarColor(0.85, 0.45, 0.12)
    row.castText = textAt(row.cast, "GameFontHighlightSmall", "LEFT", 4, 0, 175, "LEFT")
    row.detail = textAt(row, "GameFontHighlightSmall", "TOPRIGHT", -12, -21, 122, "RIGHT")
    row.detail:SetTextColor(0.87, 0.91, 0.91)
    row.contacts = textAt(row, "GameFontHighlightSmall", "BOTTOMRIGHT", -12, 2, 309, "RIGHT")
    -- Your target: a gold stripe with a gold haze fading across the row.
    row.current = row:CreateTexture(nil, "OVERLAY")
    row.current:SetColorTexture(1, 0.82, 0.22, 1)
    row.current:SetSize(4, rowPitch - 3)
    row.current:SetPoint("LEFT")
    row.current:Hide()
    row.currentHaze = row:CreateTexture(nil, "BORDER")
    row.currentHaze:SetPoint("TOPLEFT")
    row.currentHaze:SetPoint("BOTTOMLEFT")
    row.currentHaze:SetWidth(25)
    row.currentHaze:SetBlendMode("BLEND")
    addon.Gradient(row.currentHaze, "HORIZONTAL", 1, 0.82, 0.22, 0.28, 1, 0.82, 0.22, 0)
    row.currentHaze:Hide()
    row:Hide()
    return row
end

local rows = {}
local visibleRows = 0
for index = 1, pageSize do
    rows[index] = makeRow()
    addon.CreateLink(rows[index])
    addon.AddZone(rows[index], panelWidth - 16)
    -- Above the click buttons, so an invisible button underneath never takes the click.
    rows[index]:SetFrameStrata("DIALOG")
    rows[index]:SetScript("OnMouseDown", function(row)
        row.pressedContact = tracked[row.plateToken] or false
    end)
    rows[index]:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    rows[index]:SetScript("OnClick", function(row, button)
        if button == "LeftButton" then
            if settings.radarOnly then
                print("Goblin Eye: this view is display-only. Type /gewatch targets to click enemies into your target.")
            elseif InCombatLockdown() then
                print("Goblin Eye: this row is track only during combat. Click the enemy's world nameplate to target it.")
            elseif row.shownUnit ~= "target" then
                print("Goblin Eye: WoW gives no clickable unit for this contact. Click its world nameplate.")
            end
            return
        end
        local pressed = row.pressedContact
        row.pressedContact = nil
        if pressed ~= nil and pressed ~= tracked[row.plateToken] then return end
        if row.plateToken and tracked[row.plateToken] then
            if lockedPlate == row.plateToken then
                lockedPlate = nil
            else
                lockedPlate = row.plateToken
            end
            refresh()
        end
    end)
    -- Anchored to the fixed anchor, like the click buttons, so the title
    -- strip can widen without moving the rows.
    rows[index]:SetPoint("TOPLEFT", anchor, "TOPLEFT", rowPoint(index))
end

local function publicTrue(value)
    return not issecretvalue(value) and value == true
end

local function exists(value)
    return issecretvalue(value) or value ~= nil
end

local function behindCamera(unit)
    return C_NamePlateManager and C_NamePlateManager.IsNamePlateUnitBehindCamera
        and publicTrue(C_NamePlateManager.IsNamePlateUnitBehindCamera(unit))
end

-- Bottom-right cues: who has you targeted, and who is behind the camera.
-- WoW hides enemy positions, so there is no direction arrow.
local function updateDirection(row)
    local label = row.roleLabel
    if row.pinned then label = label and ("Pin · " .. label) or "Pinned" end
    -- Window clicks reach what your camera faces, so a click button for an
    -- enemy behind the camera says how to make it work.
    local behind = row.plateToken and behindCamera(row.plateToken)
    local direction = behind and (row.actionButton and "Swing camera to click" or "Behind camera") or ""
    local who = row.plateToken or row.shownUnit
    if who and publicTrue(UnitIsUnit(who .. "target", "player")) then
        direction = "|cffff4040Targeting you|r" .. ((direction and direction ~= "") and (" · " .. direction) or "")
    end
    row.contacts:SetText(direction or "")
    row.detail:SetText(label or "")
    row.identity:SetWidth(label and 183 or 309)
end

local ranks = {
    elite = "Elite", rareelite = "Rare elite", rare = "Rare", worldboss = "Boss", trivial = "Trivial",
}

local function addText(parts, value)
    if not issecretvalue(value) and type(value) == "string" and value ~= "" then
        parts[#parts + 1] = value
    end
end

local function updateIdentity(row, unit, player, className, rank)
    local parts = {}
    local level = UnitLevel(unit)
    if not issecretvalue(level) and type(level) == "number" then
        if level > 0 then
            parts[1] = ("Lv %d"):format(level)
        elseif level == -1 then
            parts[1] = "Lv ??"
        end
    end
    if player then
        addText(parts, UnitRace(unit))
        addText(parts, className)
    else
        addText(parts, UnitCreatureType(unit))
        if not issecretvalue(rank) then addText(parts, ranks[rank]) end
    end
    row.identity:SetText(table.concat(parts, " · "))
    -- WoW hides enemy players' classes, but still lets the addon display the
    -- hidden class name without reading it.
    if player and issecretvalue(className) then
        pcall(row.identity.SetText, row.identity, className)
    end
    local mark = GetRaidTargetIndex(unit)
    if not issecretvalue(mark) and type(mark) == "number" and mark >= 1 and mark <= 8 then
        row.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. mark)
        row.marker:Show()
    else
        row.marker:Hide()
    end
end

local function isEnemy(unit)
    return publicTrue(UnitExists(unit)) and publicTrue(UnitCanAttack("player", unit))
        and not publicTrue(UnitIsDeadOrGhost(unit))
end

-- Forever player names are "First Last". UnitName's second return is a surname.
local function plainName(unit)
    local first, last = UnitName(unit)
    local player = UnitIsPlayer(unit)
    if issecretvalue(player) then return nil end
    if player then
        local ok, full = pcall(GetUnitName, unit, false)
        if ok and not issecretvalue(full) and type(full) == "string" and full ~= ""
            and (issecretvalue(first) or full ~= first) then return full end
        if issecretvalue(last) then return nil end
        if not issecretvalue(first) and type(first) == "string" and type(last) == "string" and last ~= "" then
            return first .. " " .. last
        end
    end
    if not issecretvalue(first) and type(first) == "string" and first ~= "" then return first end
end

-- Forever hides nameplate units from secure macro conditions, so no state
-- driver can show these buttons. Outside combat the addon shows, hides and
-- binds them itself. During combat WoW freezes every button as it is.
--
-- Each button represents one sorted contact, bound outside combat; WoW
-- freezes the bindings during a fight. A contact's plate record survives
-- sorting and target changes, and expires when that plate leaves.
local defaultSpares = 12
local function identity(unit)
    local ok, guid = pcall(UnitGUID, unit)
    if ok and not issecretvalue(guid) and type(guid) == "string" then return guid end
end

-- WoW forbids new click buttons during combat, so an enemy first seen
-- mid-fight has no button. Before each fight, spare rows hold the names of
-- enemies the radar saw recently: one that shows up mid-fight takes its row.
local recentSeen, recentPlayer = {}, {}
local recentWindow = 600

local function spareNames(listed, limit, now)
    local fresh, again = {}, {}
    for name, seen in pairs(recentSeen) do
        if now - seen > recentWindow then
            recentSeen[name], recentPlayer[name] = nil, nil
        elseif listed[name] then
            -- Listed now: a second copy may join the fight.
            again[#again+1] = name
        else
            fresh[#fresh+1] = name
        end
    end
    local function newest(a, b) return recentSeen[a] > recentSeen[b] end
    table.sort(fresh, newest)
    table.sort(again, newest)
    local names = {}
    for _, list in ipairs({ fresh, again }) do
        for _, name in ipairs(list) do
            if #names >= limit then return names end
            names[#names+1] = name
        end
    end
    return names
end

local function syncIndividualButtons(roster)
    local buttons = addon.GetTargets()
    if not buttons then return end
    local counts = {}
    local now = GetTime()
    for _, c in ipairs(roster) do
        c.name = plainName(c.unit)
        if c.name then
            counts[c.name] = (counts[c.name] or 0) + 1
            recentSeen[c.name] = now
            recentPlayer[c.name] = publicTrue(UnitIsPlayer(c.plate or c.unit))
        end
    end
    if InCombatLockdown() then return end
    addon.SetIndividualLayout()
    -- Focus, boss and arena units keep pointing at the same enemy. Pet and
    -- group targets follow a teammate's choice and can switch mid-fight, so
    -- they bind only an NPC whose name cannot single it out.
    local function enemies(list)
        local found = {}
        for _, unit in ipairs(list) do
            if isEnemy(unit) then found[#found+1] = unit end
        end
        return found
    end
    local stable = {}
    for unit in addon.EachReference() do stable[#stable+1] = unit end
    stable = enemies(stable)
    local volatile
    local function volatileRefs()
        if not volatile then
            local list = {"pettarget"}
            local raid = IsInRaid()
            local prefix, size = raid and "raid" or "party", raid and GetNumGroupMembers() or 4
            for i = 1, size do list[#list+1] = prefix .. i .. "target" end
            volatile = enemies(list)
        end
        return volatile
    end
    local function match(refs, unit)
        for _, ref in ipairs(refs) do
            if publicTrue(UnitIsUnit(ref, unit)) then return ref end
        end
    end
    -- One page only: the twelve nearest enemies get rows, and ready rows fill
    -- whatever is left of it.
    local count = math.min(#buttons, #roster, pageSize)
    -- Ready rows only fill the rest of the current column, so the invisible
    -- buttons stay inside the list's own footprint.
    local room = math.min(pageSize - count, count == 0 and perColumn or (perColumn - count % perColumn) % perColumn)
    local spares = spareNames(counts, math.min(settings.spareSlots or defaultSpares, #buttons - count, room), now)
    local total = count + #spares
    local changed = false
    for i, row in ipairs(buttons) do
        local slot = i <= total and i or nil
        row.slot = slot
        if not row.individual then
            row.individual = true
            row:SetAttribute("unit", nil)
            row:SetAttribute("type1", "macro")
        end
        local c = i <= count and roster[i] or nil
        local action, cue = "", "Track only"
        row.combatRef, row.combatName, row.combatContact, row.spareName = nil, nil, nil, nil
        local spare = slot and not c and spares[i - count]
        if spare then
            row.combatName, row.spareName = spare, spare
            action = (recentPlayer[spare] and "/target " or "/targetexact ") .. spare
            cue = "Ready if it shows"
        elseif c then
            local unit = c.plate or c.unit
            local player = publicTrue(UnitIsPlayer(unit))
            row.combatContact = tracked[c.plate]
            row.combatRef = match(stable, unit)
            if not row.combatRef and not (c.name and (player or counts[c.name] == 1)) then
                row.combatRef = match(volatileRefs(), unit)
            end
            if row.combatRef then
                action, cue = "/target [@" .. row.combatRef .. ",harm,nodead]", "Direct target"
            elseif c.name then
                row.combatName = c.name
                if not player and counts[c.name] > 1 then
                    -- WoW picks which copy a name lands on, from what the camera
                    -- faces; one click always gives an immediate target.
                    action, cue = "/targetexact " .. c.name, "Same name · aim camera"
                else
                    action = (player and "/target " or "/targetexact ") .. c.name
                    cue = player and "Target player" or "Target by name"
                end
            end
        end
        row.binding, row.bindingCue = action, cue
        -- A press released off the row never reaches PostClick, so a hold
        -- counts only while the left button is still down.
        if row.held and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then row.held = nil end
        if not row.held and row:GetAttribute("macrotext1") ~= action then row:SetAttribute("macrotext1", action) end
        if spare then
            if addon.SetSpareSlot(row, slot) then changed = true end
        elseif addon.SetTargetSlot(row, slot ~= nil, false, slot) then
            changed = true
        end
    end
    if addon.SetPlateRows(total) then changed = true end
    if changed then addon.RelayoutTargets() end
end

local function updateCast(row, unit)
    local duration = UnitCastingDuration(unit)
    local direction = Enum.StatusBarTimerDirection.ElapsedTime
    local label
    if exists(duration) then
        label = UnitCastingInfo(unit)
    else
        duration = UnitChannelDuration(unit)
        direction = Enum.StatusBarTimerDirection.RemainingTime
        label = UnitChannelInfo(unit)
    end
    if exists(duration) then
        row.cast:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, direction)
        if exists(label) then
            row.castText:SetText(label)
        else
            row.castText:SetText("Cast in progress")
        end
        row.cast:Show()
    else
        row.cast:Hide()
    end
end

local function updateRow(row, unit, label, plateToken, range)
    row.shownUnit = unit
    local name = plainName(unit) or UnitName(unit)
    if exists(name) then
        row.name:SetText(name)
    else
        row.name:SetText("Enemy")
    end
    row.range:SetText(range)
    local current = publicTrue(UnitIsUnit(unit, "target"))
    local contrast = (current or range ~= "Range unknown") and 0.95 or 0.65
    row.range:SetTextColor(contrast, contrast, contrast)

    local className, classFile
    local player = publicTrue(UnitIsPlayer(unit))
    className, classFile = UnitClass(unit)
    local rank
    if not player then rank = UnitClassification(unit) end
    updateIdentity(row, unit, player, className, rank)
    local maxHealth = UnitHealthMax(unit)
    local health = UnitHealth(unit)
    if exists(maxHealth) and exists(health) then
        if issecretvalue(maxHealth) or maxHealth > 0 then
            row.health:SetMinMaxValues(0, maxHealth)
            row.health:SetValue(health)
        else
            row.health:SetMinMaxValues(0, 1)
            row.health:SetValue(0)
        end
    else
        row.health:SetMinMaxValues(0, 1)
        row.health:SetValue(0)
    end

    updateCast(row, unit)
    row.pinned = plateToken and lockedPlate == plateToken
    row.current:SetShown(current)
    row.currentHaze:SetShown(current)
    row.contacts:SetWidth(row.cast:IsShown() and 119 or 309)
    local contact = tracked[plateToken]
    local selected = current or row.pinned
    -- A button's number is its fixed slot, so a row and its world badge keep
    -- their number while the mob stays. Plain rows (no button) show "+".
    local tag
    if contact then
        tag = contact.label
    elseif row.actionButton then
        tag = ("%02d"):format(row.position)
    elseif plateToken then
        tag = "+"
    else
        tag = unit == "focus" and "F" or (unit == "target" and "T" or "·")
    end
    addon.PaintLink(row, unit, plateToken, classFile, player, selected, tag, current)
    row.roleLabel = current and (contact and ("Target #" .. contact.label) or "Target") or label
    local killed = player and addon.GrudgeCount(settings, plainName(unit))
    if killed then row.roleLabel = ("|cffff4040Death history: %d|r"):format(killed) end
    updateDirection(row)
    row:Show()
end

local function addNameplate(unit)
    if issecretvalue(unit) or type(unit) ~= "string" or not unit:match("^nameplate%d+$") or tracked[unit] then
        return
    end
    while usedTags[nextTag] do nextTag = nextTag + 1 end
    tracked[unit] = { token = unit, id = nextTag, label = ("%02d"):format(nextTag) }
    usedTags[nextTag] = true
    nextTag = nextTag % 99 + 1
    nearby[#nearby + 1] = unit
end

local function removeNameplate(unit, silent)
    if issecretvalue(unit) or not unit then return end
    addon.ReleasePlate(unit)
    -- The plate frame may be reused for another unit at once: drop its arrow.
    addon.UnmarkPlate(unit)
    if not tracked[unit] then
        return
    end
    -- A living enemy player close by whose plate dropped has likely stealthed.
    local rec = tracked[unit]
    if not silent and settings and rec.player and rec.name and not rec.dead and not publicTrue(UnitIsDeadOrGhost(unit))
        and rec.upper and rec.upper <= addon.Get("vanishRange") then
        addon.AlarmVanished(settings, rec.name, rec.upper)
    end
    usedTags[tracked[unit].id] = nil
    tracked[unit] = nil
    if lockedPlate == unit then lockedPlate = nil end
    for index, token in ipairs(nearby) do
        if token == unit then
            table.remove(nearby, index)
            break
        end
    end
end

-- Events remain the fast path. Reloads and zone transitions can leave existing
-- plate tokens without an add event or an accessible nameplate frame.
local plateTokens = {}
for i = 1, 40 do plateTokens[i] = "nameplate" .. i end
local function reconcileNameplates()
    for _, unit in ipairs(plateTokens) do
        local present = UnitExists(unit)
        if not issecretvalue(present) then
            if present then
                if not tracked[unit] then addNameplate(unit) end
            elseif tracked[unit] then
                removeNameplate(unit, true)
            end
        end
    end
end

local function seedNameplates()
    reconcileNameplates()
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = not plate:IsForbidden() and plate.GetUnit and plate:GetUnit()
        if issecretvalue(unit) or unit then
            addNameplate(unit)
        elseif not plate:IsForbidden() then
            addNameplate(plate.unitToken)
        end
    end
end

local function addContact(roster, unit, role, plateToken)
    local range, lower, upper = addon.UnitRangeLabel(plateToken or unit)
    local contact = tracked[plateToken]
    roster[#roster+1] = {
        unit = unit, role = role, plate = plateToken, range = range,
        band = upper and 1 or (lower and 2 or 3),
        distance = upper or lower or 0, lower = lower or 0, upper = upper,
        id = contact and contact.id or (unit == "target" and -2 or -1),
    }
end

local function nearer(a, b)
    if a.band ~= b.band then return a.band < b.band end
    if a.distance ~= b.distance then return a.distance < b.distance end
    if a.lower ~= b.lower then return a.lower < b.lower end
    if a.id ~= b.id then return a.id < b.id end
    return a.unit < b.unit
end

refresh = function()
    local roster = {}
    local target = isEnemy("target") and (not settings.playersOnly or publicTrue(UnitIsPlayer("target")))
    local focus = isEnemy("focus") and (not settings.playersOnly or publicTrue(UnitIsPlayer("focus")))
    local targetPlate, focusPlate
    -- When WoW keeps "are these the same unit?" secret, never risk listing a
    -- mob twice: drop the separate Target/Focus row and keep the plate row.
    local targetUnsure, focusUnsure = false, false
    for _, unit in ipairs(nearby) do
        if target and not targetPlate then
            local same = UnitIsUnit(unit, "target")
            if issecretvalue(same) then targetUnsure = true elseif same then targetPlate = unit end
        end
        if focus and not focusPlate then
            local same = UnitIsUnit(unit, "focus")
            if issecretvalue(same) then focusUnsure = true elseif same then focusPlate = unit end
        end
        if (not target or targetPlate) and (not focus or focusPlate) then break end
    end
    if target and (targetPlate or not targetUnsure) then
        addContact(roster, "target", "Target", targetPlate)
    end
    local focusRow = focus and (focusPlate or not focusUnsure)
    if focusRow and target then
        local same = UnitIsUnit("focus", "target")
        if issecretvalue(same) or same then focusRow = false end
    end
    if focusRow then
        addContact(roster, "focus", "Focus", focusPlate)
    else
        focusPlate = nil
    end
    for _, unit in ipairs(nearby) do
        if unit ~= targetPlate and unit ~= focusPlate and isEnemy(unit)
            and (not settings.playersOnly or publicTrue(UnitIsPlayer(unit))) then
            addContact(roster, unit, nil, unit)
        end
    end
    local function addReference(unit)
        if unit == "focus" or not isEnemy(unit) then return end
        if settings.playersOnly and not publicTrue(UnitIsPlayer(unit)) then return end
        for _, c in ipairs(roster) do
            local same = UnitIsUnit(c.unit, unit)
            if issecretvalue(same) or same then return end
        end
        addContact(roster, unit, nil, nil)
    end
    -- Group members' targets are not listed: in a battleground they can be
    -- anywhere on the map. They only help bind a contact that has a row.
    for unit in addon.EachReference() do addReference(unit) end
    table.sort(roster, nearer)
    -- Alerts: enemy players in view, and what the vanish check needs to know
    -- about each plate when it drops.
    local players = {}
    for _, c in ipairs(roster) do
        local who = c.plate or c.unit
        if publicTrue(UnitIsPlayer(who)) then
            local name = plainName(who)
            if name then
                players[#players+1] = { name = name, unit = who,
                    behind = c.plate and behindCamera(c.plate) or false,
                    onYou = publicTrue(UnitIsUnit(who .. "target", "player")) }
                local rec = c.plate and tracked[c.plate]
                if rec then rec.name, rec.player, rec.upper = name, true, c.upper end
            end
        end
    end
    for _, token in ipairs(nearby) do
        if tracked[token] and publicTrue(UnitIsDeadOrGhost(token)) then tracked[token].dead = true end
    end
    addon.AlarmArrivals(settings, players)
    syncIndividualButtons(roster)
    local buttons = addon.GetTargets()
    local individualView = buttons and buttons[1].individual
    -- Only the first N positions are on screen. A matching frozen binding
    -- beyond N must yield its contact to a display-only row inside the list.
    local visibleSlots = math.min(#roster, pageSize)
    local covered, assigned = {}, {}
    if individualView then
        -- Bindings freeze in combat. Reserve matching reference units first,
        -- then surviving plates, then replacements for frozen name actions.
        local function assign(row, c)
            assigned[row], covered[c] = c, true
        end
        for _, row in ipairs(buttons) do
            if row.slot and row.slot <= visibleSlots and row:IsShown() then
                if not InCombatLockdown() then
                    if roster[row.slot] then assign(row, roster[row.slot]) end
                elseif row.combatRef then
                    for _, c in ipairs(roster) do
                        if not covered[c] and publicTrue(UnitIsUnit(row.combatRef, c.plate or c.unit)) then
                            assign(row, c)
                            break
                        end
                    end
                end
            end
        end
        if InCombatLockdown() then
            for _, row in ipairs(buttons) do
                if row.slot and row.slot <= visibleSlots and row:IsShown() and not row.combatRef and row.combatContact then
                    for _, c in ipairs(roster) do
                        if not covered[c] and tracked[c.plate] == row.combatContact
                            and (not row.combatName or c.name == row.combatName) then
                            assign(row, c)
                            break
                        end
                    end
                end
            end
            for _, row in ipairs(buttons) do
                if row.slot and row.slot <= visibleSlots and row:IsShown() and not assigned[row] and row.combatName then
                    for _, c in ipairs(roster) do
                        if not covered[c] and c.name == row.combatName then assign(row, c) break end
                    end
                end
            end
        end
    end
    local plateRow = {}   -- nameplate token -> visible row for its world number
    -- Only live contacts receive a painted row and a mouse-motion region.
    -- The protected layer underneath handles clicks only.
    local bindings = {}
    for _, button in ipairs(buttons or {}) do
        button.smartContact = assigned[button]
        if button.smartContact then bindings[button.slot] = button end
    end
    local nextContact = 1
    for position = 1, visibleSlots do
        local row, button = rows[position], bindings[position]
        local c = button and button.smartContact
        if not c then
            while covered[roster[nextContact]] do nextContact = nextContact + 1 end
            c = roster[nextContact]
            nextContact = nextContact + 1
        end
        if row.actionButton ~= button or not row.position then
            row.actionButton = button
            row:SetMouseClickEnabled(button == nil)
        end
        if row.position ~= position then
            row.position = position
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", anchor, "TOPLEFT", rowPoint(position))
        end
        local exact = addon.SetRowZone(row, c.plate)
        updateRow(row, c.unit, exact and "Exact click" or (button and button.bindingCue or c.role or "Track only"), c.plate, c.range)
        if c.plate then plateRow[c.plate] = row end
    end
    addon.PlaceZones(plateRow)
    -- Each live plate shows its row's number above it in the world.
    for plate, row in pairs(plateRow) do
        addon.MarkPlate(plate, "#" .. tracked[plate].label, row.color, plate == targetPlate, row.hovered)
    end
    addon.UnmarkOthers(plateRow)
    for index = visibleSlots + 1, visibleRows do
        addon.ClearLink(rows[index])
        addon.SetRowZone(rows[index], nil)
        rows[index]:Hide()
    end
    visibleRows = visibleSlots
    status:SetText(("%d enemies"):format(#roster))
    -- The title strip spans the columns in use; rows draw their own bars.
    local columnsUsed = math.max(1, math.ceil(visibleSlots / perColumn))
    if panel.columnsUsed ~= columnsUsed or panel.growsLeft ~= growLeft then
        panel.columnsUsed, panel.growsLeft = columnsUsed, growLeft
        local point = growLeft and "TOPRIGHT" or "TOPLEFT"
        panel:ClearAllPoints()
        panel:SetPoint(point, anchor, point)
        panel:SetSize(columnsUsed * panelWidth, 30)
    end
end

-- Request Blizzard's own offscreen combat plates once, outside combat.
local function enableOffscreen()
    if settings.offscreenConfigured or InCombatLockdown() then return end
    local value = C_CVar.GetCVar("nameplateShowOffscreen")
    if value == nil then return end
    if value ~= "1" then
        local ok = pcall(C_CVar.SetCVar, "nameplateShowOffscreen", "1")
        if not ok then return end
    end
    settings.offscreenConfigured = C_CVar.GetCVar("nameplateShowOffscreen") == "1"
end

-- Enemy nameplates are the radar's only source of nearby enemies; with them
-- off it sees nothing. While the radar is shown, turn them back on outside
-- combat and say so once per session. Hiding the radar leaves them alone.
local platesNoticed = false
local function ensureEnemyPlates()
    if not settings or settings.hidden or not addon.Get("autoPlates") or InCombatLockdown() then return end
    local value = C_CVar.GetCVar("nameplateShowEnemies")
    if value == nil or value == "1" then return end
    if not pcall(C_CVar.SetCVar, "nameplateShowEnemies", "1") then return end
    if C_CVar.GetCVar("nameplateShowEnemies") == "1" and not platesNoticed then
        platesNoticed = true
        print("Goblin Eye: enemy nameplates were off, so the radar turned them back on. Type /gewatch to hide the radar if you want them off.")
    end
end

-- Nameplates are the radar's only source of nearby enemies, so their
-- distance is its reach. Request it outside combat on every login; WoW keeps
-- its own ceiling, and a higher value set elsewhere is left alone. A stored
-- CVar is a request, not a measurement of the engine's visibility radius.
local defaultReach = 100
local distanceCVars = {"nameplateMaxDistance", "nameplatePlayerMaxDistance"}
local requestedThisSession, reachPending = {}, false
local function extendDetection(force)
    if InCombatLockdown() then return end
    force = force or reachPending
    reachPending = false
    local reach = settings.reach or defaultReach
    for _, name in ipairs(distanceCVars) do
        local value, _, _, _, locked, _, readOnly = C_CVar.GetCVarInfo(name)
        local current = tonumber(value)
        -- Ask once per session: a client that caps the value lower would
        -- otherwise be asked again after every fight.
        if current and not locked and not readOnly and (force or (current < reach
            and requestedThisSession[name] ~= reach)) then
            pcall(C_CVar.SetCVar, name, tostring(reach))
            requestedThisSession[name] = reach
        end
    end
end

local function beforeClick(row, button, down)
    if not down or button ~= "LeftButton" or not (row.individual or row.isPrevious) then return end
    row.clickBefore, row.clickGuid = plainName("target"), identity("target")
    local c = row.smartContact
    local plate = c and c.plate
    row.clickRange = c and c.range
    row.clickBehind = plate and behindCamera(plate) or false
    local contact = tracked[plate]
    row.requestedLabel = c and (contact and ("#" .. contact.label) or c.unit) or row.combatName or row.combatRef
    if not row.individual or InCombatLockdown() then return end
    row.held = true
    -- Every row targets by its own binding. A "/targetlasttarget" shortcut for
    -- the previous target bounced straight back on Forever, so it is gone.
    local action = row.binding or ""
    if row:GetAttribute("macrotext1") ~= action then row:SetAttribute("macrotext1", action) end
end

local function afterClick(row, button, down)
    if down then return end
    row.held = nil
    if button == "RightButton" then
        local plate = row.smartContact and row.smartContact.plate
        if plate then
            if lockedPlate == plate then lockedPlate = nil else lockedPlate = plate end
            refresh()
        end
    elseif button == "LeftButton" and (row.individual or row.isPrevious) then
        if row.individual and not InCombatLockdown() and row:GetAttribute("macrotext1") ~= row.binding then
            row:SetAttribute("macrotext1", row.binding)
        end
        local after, guid = plainName("target"), identity("target")
        local actual = "unconfirmed"
        for _, plate in ipairs(nearby) do
            if publicTrue(UnitIsUnit(plate, "target")) then
                actual = "#" .. tracked[plate].label
                break
            end
        end
        local result = "identity unknown"
        if guid and row.clickGuid then result = guid == row.clickGuid and "same mob" or "switched mob" end
        local log = settings.ladderLog
        log[#log + 1] = ("%s [%s] range=%s behind=%s before=[%s] atRelease=[%s %s] combat=%s %s%s"):format(
            date("%H:%M:%S"), row.requestedLabel or "Previous target", tostring(row.clickRange),
            tostring(row.clickBehind), tostring(row.clickBefore), tostring(after), actual, tostring(InCombatLockdown()), result, "")
        while #log > 30 do table.remove(log, 1) end
    end
end

local function syncTargets()
    addon.InitTargets(anchor, panelWidth - 16, rowPitch - 3, afterClick, beforeClick)
    addon.ShowTargets(not settings.hidden and not settings.radarOnly)
end

-- The "Window scale" option, saved as a percent.
local function windowScale()
    return math.max(50, math.min(150, tonumber(addon.Get("scale")) or 100)) / 100
end

-- Outside combat only: the window holds secure buttons. Saved x and y are in
-- screen (UIParent) units; anchor offsets are in the window's scaled units.
local function placePanel()
    local scale = windowScale()
    anchor:SetScale(scale)
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "CENTER", (settings.x or 205) / scale, (settings.y or 125) / scale)
    local screenX = UIParent:GetCenter()
    local panelX = anchor:GetCenter()
    local offset = panelX and screenX and (panelX * scale - screenX) or ((settings.x or 205) + panelWidth * scale / 2)
    syncTargets()
    -- Extra columns grow toward the screen center unless set otherwise.
    local grow = addon.Get("grow")
    if grow == "left" then growLeft = true
    elseif grow == "right" then growLeft = false
    else growLeft = offset >= 0 end
    addon.SetGrowLeft(growLeft)
    for _, row in ipairs(rows) do row.position = nil end
end

panel:SetScript("OnHide", function()
    lockedPlate = nil
    addon.PlaceZones({})
    for _, row in ipairs(rows) do addon.ClearLink(row) end
    addon.UnmarkOthers(nil)
end)

local dragging = false
panel:SetScript("OnDragStart", function()
    if InCombatLockdown() or addon.Get("locked") then return end
    dragging = true
    anchor:StartMoving()
end)
panel:SetScript("OnDragStop", function()
    if not dragging or InCombatLockdown() then return end
    dragging = false
    anchor:StopMovingOrSizing()
    local x, y = UIParent:GetCenter()
    local scale = windowScale()
    settings.x, settings.y = anchor:GetLeft() * scale - x, anchor:GetTop() * scale - y
    placePanel()
end)

local elapsedSinceRefresh, elapsedSincePlateScan = 0, 0
panel:SetScript("OnUpdate", function(_, elapsed)
    elapsedSincePlateScan = elapsedSincePlateScan + elapsed
    if elapsedSincePlateScan >= 1 then
        elapsedSincePlateScan = 0
        ensureEnemyPlates()
        reconcileNameplates()
        if not InCombatLockdown() then
            for _, unit in ipairs(nearby) do addon.ArmPlate(unit) end
        end
    end
    elapsedSinceRefresh = elapsedSinceRefresh + elapsed
    if elapsedSinceRefresh >= 0.25 then
        elapsedSinceRefresh = 0
        refresh()
    end
end)

local events = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD",
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED",
    "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "INSTANCE_ENCOUNTER_ENGAGE_UNIT", "UNIT_TARGET",
}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(self, event, unit)
    if event == "ADDON_LOADED" then
        if unit ~= addonName then
            return
        end
        self:UnregisterEvent(event)
        GoblinEyeTargetWatchDB = GoblinEyeTargetWatchDB or {}
        settings = GoblinEyeTargetWatchDB
        settings.ladderLog = settings.ladderLog or {}
        settings.grudges = settings.grudges or {}
        -- Each new exact-click experiment gets one fresh trial; it switches
        -- itself off again after three hovers that reach nothing.
        if settings.exactTrial ~= addon.ExactTrial then
            settings.exactTrial, settings.exactStrip = addon.ExactTrial, nil
        end
        placePanel()
        panel:SetShown(settings.hidden ~= true)
        addon.ApplyExactStrip()
        return
    end
    if event == "PLAYER_DEAD" then
        -- Enemy players targeting you as you die go on the grudge list.
        local killers = {}
        for _, token in ipairs(nearby) do
            if publicTrue(UnitIsPlayer(token)) and publicTrue(UnitCanAttack("player", token))
                and publicTrue(UnitIsUnit(token .. "target", "player")) then
                local name = plainName(token)
                if name then killers[#killers+1] = name end
            end
        end
        -- Once the fight is over, WoW's damage meter can add the players
        -- whose damage you took, even if they were not targeting you.
        local function finish(tries)
            if InCombatLockdown() and tries < 10 then
                C_Timer.After(3, function() finish(tries + 1) end)
                return
            end
            local hitters, note = addon.MeterKillers()
            addon.Probe("death: " .. note)
            local listed = {}
            for _, name in ipairs(killers) do listed[name] = true end
            for _, name in ipairs(hitters) do
                if not listed[name] then killers[#killers+1], listed[name] = name, true end
            end
            addon.RecordGrudges(settings, killers)
        end
        C_Timer.After(2, function() finish(0) end)
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        addon.QuietAlarms()
        addon.ProbeTargetingApis()
    end
    if event == "UNIT_TARGET" and (issecretvalue(unit) or type(unit) ~= "string" or
        (unit ~= "pet" and not unit:match("^party[1-4]$"))) then return end
    if event == "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED" then
        if settings and panel:IsShown() and not issecretvalue(unit) and tracked[unit] then
            for _, row in ipairs(rows) do
                if row.plateToken == unit then updateDirection(row) end
            end
        end
        return
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        addNameplate(unit)
        -- The one moment WoW lets the radar move this plate's mouse area in combat.
        if not issecretvalue(unit) and type(unit) == "string" then
            addon.ArmPlate(unit)
        end
    end
    if event == "NAME_PLATE_UNIT_REMOVED" then
        removeNameplate(unit)
    elseif event == "PLAYER_ENTERING_WORLD" then
        ensureEnemyPlates()
        enableOffscreen()
        extendDetection()
        lockedPlate = nil
        nearby, tracked, usedTags, nextTag = {}, {}, {}, 1
        addon.UnmarkOthers(nil)
        seedNameplates()
        addon.ApplyExactStrip()
        addon.RefreshRangeProbes()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if settings.pendingView then
            settings.playersOnly = settings.pendingView == "players"
            settings.radarOnly = settings.pendingView == "radar"
            settings.pendingView = nil
        end
        placePanel()
        panel:SetShown(settings.hidden ~= true)
        addon.ApplyExactStrip()
        ensureEnemyPlates()
        enableOffscreen()
        extendDetection()
    elseif event == "SPELLS_CHANGED" then
        addon.RefreshRangeProbes()
    end
    if settings and panel:IsShown() then
        refresh()
    end
end)

-- Shared by /gewatch and the options page. They apply quietly (WoW defers
-- some changes until combat ends); the slash commands print.
function addon.SetShown(shown)
    settings.hidden = not shown
    if InCombatLockdown() then return "after combat" end
    syncTargets()
    panel:SetShown(shown)
    if shown then
        seedNameplates()
        refresh()
    end
end

function addon.CurrentView()
    local pending = settings and settings.pendingView
    if pending then return pending == "all" and "targets" or pending end
    if settings and settings.radarOnly then return "radar" end
    if settings and settings.playersOnly then return "players" end
    return "targets"
end

function addon.SetView(view)
    if view == "all" then view = "targets" end
    if InCombatLockdown() then
        settings.pendingView = view
        return "after combat"
    end
    settings.pendingView = nil
    lockedPlate = nil
    settings.playersOnly = view == "players"
    settings.radarOnly = view == "radar"
    placePanel()
    if panel:IsShown() then refresh() end
end

function addon.SetReach(yards)
    settings.reach = math.max(20, math.min(200, math.floor(yards + 0.5)))
    if InCombatLockdown() then
        reachPending = true
        return "after combat"
    end
    extendDetection(true)
end

function addon.SetSpares(count)
    settings.spareSlots = math.max(0, math.min(12, math.floor(count + 0.5)))
    if panel:IsShown() then refresh() end
end

-- Scale, column direction and position: outside combat only.
function addon.ApplyLayout()
    if not settings then return end
    if InCombatLockdown() then return "after combat" end
    placePanel()
    if panel:IsShown() then refresh() end
end

function addon.ResetPosition()
    settings.x, settings.y = nil, nil
    return addon.ApplyLayout()
end

-- Exact clicks: outside combat, the click buttons stand aside and every
-- nameplate's mouse area is moved onto its row (or given back).
function addon.ApplyExactStrip()
    if not settings then return end
    if InCombatLockdown() then return "after combat" end
    local on = addon.ExactStripOn()
    addon.SetTargetsClickable(not on)
    if on then
        for _, unit in ipairs(nearby) do addon.ArmPlate(unit) end
    else
        addon.DisarmAll()
    end
    if panel:IsShown() then refresh() end
end

function addon.RefreshNow()
    if settings and panel:IsShown() then refresh() end
end

function addon.GrudgeSummary()
    local names = {}
    for name, g in pairs(settings.grudges or {}) do names[#names+1] = ("%s %d×"):format(name, g.count) end
    table.sort(names)
    return "Goblin Eye grudges: " .. (#names > 0 and table.concat(names, ", ") or "none")
end

function addon.ClearGrudges()
    settings.grudges = {}
end

SLASH_GOBLINEYETARGETWATCH1 = "/gewatch"
SlashCmdList.GOBLINEYETARGETWATCH = function(message)
    local command = message:match("^%s*(.-)%s*$"):lower()
    if command == "" then
        if addon.SetShown(settings.hidden == true) then print("Goblin Eye will change visibility after combat.") end
    elseif command == "options" or command == "config" or command == "settings" then
        addon.OpenOptions()
    elseif command == "players" or command == "all" or command == "radar" or command == "targets" then
        if addon.SetView(command) then
            print("Goblin Eye will switch views after combat.")
        elseif settings.radarOnly then
            print("Goblin Eye: this view is display-only. Type /gewatch targets to click enemies into your target.")
        end
    elseif command == "status" then
        local plateCount, hostiles = 0, 0
        for _, unit in ipairs(plateTokens) do
            if publicTrue(UnitExists(unit)) then
                plateCount = plateCount + 1
                if isEnemy(unit) then hostiles = hostiles + 1 end
            end
        end
        local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")
        print(("Goblin Eye %s: enemy nameplates %s, active plate tokens %d, attackable living plates %d, visible rows %d, window %s."):format(
            version or "", C_CVar.GetCVar("nameplateShowEnemies") or "unknown", plateCount, hostiles, visibleRows,
            panel:IsShown() and "shown" or "hidden"))
    elseif command == "distance" or command:match("^distance %d+$") then
        local yards = tonumber(command:match("%d+"))
        if yards and addon.SetReach(yards) then
            print(("Goblin Eye will request %d yards after this fight."):format(settings.reach))
            return
        end
        print(("Goblin Eye reach: requested %d yd. WoW kept general %s, players %s. The game can still cap or hide farther enemies."):format(
            settings.reach or defaultReach,
            C_CVar.GetCVar("nameplateMaxDistance") or "unavailable", C_CVar.GetCVar("nameplatePlayerMaxDistance") or "unavailable"))
    elseif command:match("^spares %d+$") then
        addon.SetSpares(tonumber(command:match("%d+")))
        print(("Goblin Eye: up to %d hidden ready rows for enemies that join a fight%s."):format(
            settings.spareSlots, InCombatLockdown() and ", after this fight" or ""))
    elseif command == "rares on" or command == "rares off" then
        settings.rares = command == "rares on"
        print(("Goblin Eye: rare and treasure alerts %s."):format(settings.rares and "on" or "off"))
    elseif command == "alarm on" or command == "alarm off" then
        settings.alarm = command == "alarm on"
        print(("Goblin Eye: all alerts %s."):format(settings.alarm and "on" or "off"))
    elseif command == "grudges" then
        print(addon.GrudgeSummary())
    elseif command == "grudges clear" then
        addon.ClearGrudges()
        print("Goblin Eye: grudge list cleared.")
    elseif command == "reset" then
        if addon.ResetPosition() then print("Goblin Eye will move the window after combat.") end
    else
        print("Goblin Eye Enemy Radar: /gewatch options opens the settings. Commands: /gewatch, /gewatch targets, /gewatch players, /gewatch all, /gewatch radar, /gewatch status, /gewatch distance [yards], /gewatch spares <0-12>, /gewatch alarm on|off, /gewatch rares on|off, /gewatch grudges, /gewatch grudges clear, /gewatch reset.")
    end
end
