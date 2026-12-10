local addonName, addon = ...
local maxRows, rowPitch, panelWidth = addon.MaxRows, addon.RowPitch, addon.PanelWidth
local rowPoint = addon.RowPoint
local rowHeight = rowPitch - 3
local headerHeight = 30
local _, lastRowY = rowPoint(maxRows)
local columnHeight = rowHeight - lastRowY
local settings
local nearby = {}
local tracked = {}
local usedTags, nextTag = {}, 1
local lockedPlate
local refresh

local anchor = CreateFrame("Frame", nil, UIParent)
-- Keep the title draggable anywhere on-screen, even when rows extend below it.
anchor:SetSize(panelWidth, headerHeight)
anchor:SetMovable(true)
anchor:SetClampedToScreen(true)
local panel = CreateFrame("Frame", "GoblinEyeTargetWatchFrame", anchor, "BackdropTemplate")
panel:SetSize(panelWidth, headerHeight)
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

-- Title strip: a steady "live" dot and a neon accent line along the bottom.
-- Nothing moves at rest; motion is kept for changes that matter.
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
-- Enemy count, plus "1v3", "+3 incoming" and "2 on healer" while they stand.
local status = textAt(panel, "GameFontHighlightSmall", "TOPRIGHT", -8, -10, 230, "RIGHT")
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

-- Alert strip, just above the title: a red ON YOU block while enemy players
-- target you, and for four seconds the words the voice last said.
local alertStrip = CreateFrame("Frame", nil, panel, "BackdropTemplate")
alertStrip:SetSize(panelWidth, 20)
alertStrip:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", 0, 2)
alertStrip:SetClampedToScreen(true)
alertStrip:EnableMouse(false)
alertStrip:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
alertStrip:SetBackdropColor(0.02, 0.03, 0.035, 0.94)
alertStrip:SetBackdropBorderColor(0.18, 0.55, 0.38, 0.9)
alertStrip.block = alertStrip:CreateTexture(nil, "ARTWORK")
alertStrip.block:SetPoint("TOPLEFT", 1, -1)
alertStrip.block:SetPoint("BOTTOMLEFT", 1, 1)
alertStrip.block:SetWidth(78)
alertStrip.block:SetColorTexture(0.80, 0.08, 0.06, 1)
alertStrip.count = alertStrip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
alertStrip.count:SetPoint("CENTER", alertStrip.block, "CENTER")
alertStrip.count:SetTextColor(1, 1, 1)
alertStrip.caption = textAt(alertStrip, "GameFontHighlightSmall", "LEFT", 88, 0, panelWidth - 98, "LEFT")
alertStrip:Hide()
local caption = {text = nil, untilTime = 0}

-- The voice reports each line it speaks, with the row it is about.
function addon.ShowCaption(phrase, tier, label)
    local color = tier == "warning" and "ff5a4a" or "ffb050"
    caption.text = ("|cff%s%s|r%s"):format(color, phrase, label and ("  |cff9aa6a8#" .. label .. "|r") or "")
    caption.untilTime = GetTime() + 4
end

local function updateAlertStrip(onYou)
    local text = GetTime() < caption.untilTime and caption.text or nil
    if onYou == 0 and not text then
        alertStrip:Hide()
        return
    end
    alertStrip.block:SetShown(onYou > 0)
    alertStrip.count:SetShown(onYou > 0)
    alertStrip.count:SetText("ON YOU " .. onYou)
    alertStrip.caption:ClearAllPoints()
    alertStrip.caption:SetPoint("LEFT", alertStrip, "LEFT", onYou > 0 and 88 or 10, 0)
    alertStrip.caption:SetText(text or "")
    alertStrip:Show()
end

-- Your target when every row is taken (a full list in combat): its name,
-- health and cast sit just above the title strip until it gets a row.
local offList = CreateFrame("Frame", nil, panel, "BackdropTemplate")
offList:SetSize(panelWidth, 36)
offList:SetPoint("BOTTOMLEFT", alertStrip, "TOPLEFT", 0, 2)
offList:SetClampedToScreen(true)
offList:EnableMouse(false)
offList:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2,
})
offList:SetBackdropColor(0.10, 0.07, 0.01, 0.94)
offList:SetBackdropBorderColor(1, 0.80, 0.16, 1)
offList.name = textAt(offList, "GameFontNormal", "TOPLEFT", 10, -5, 230, "LEFT")
offList.name:SetTextColor(1, 0.82, 0.22)
offList.range = textAt(offList, "GameFontHighlightSmall", "TOPRIGHT", -10, -6, 110, "RIGHT")
offList.health = addBar(offList, 10, -19, panelWidth - 20, 3)
offList.health:SetStatusBarColor(0.30, 0.85, 0.35)
offList.cast = addBar(offList, 10, -23, panelWidth - 20, 10)
offList.cast:SetStatusBarColor(0.85, 0.45, 0.12)
offList.castText = textAt(offList.cast, "GameFontHighlightSmall", "LEFT", 4, 0, 175, "LEFT")
offList.castYou = textAt(offList.cast, "GameFontHighlightSmall", "RIGHT", -4, 0, 48, "RIGHT")
offList.castYou:SetText("→ YOU")
offList.castYou:SetTextColor(1, 0.25, 0.2)
offList.castYou:Hide()
offList.cast:Hide()
offList:Hide()

-- The target strip sits on the alert strip when that shows, else on the title.
local function stackStrips()
    local below = alertStrip:IsShown() and alertStrip or panel
    if offList.below ~= below then
        offList.below = below
        offList:ClearAllPoints()
        offList:SetPoint("BOTTOMLEFT", below, "TOPLEFT", 0, 2)
    end
end

local function makeRow()
    local row = CreateFrame("Button", nil, panel)
    row:SetSize(panelWidth - 16, rowHeight)
    row.surface = row:CreateTexture(nil, "BACKGROUND")
    row.surface:SetAllPoints()
    row.health = addBar(row, 35, -17, 309, 3)
    -- Mana, energy or rage: a thin strip directly under health.
    row.power = addBar(row, 35, -20, 309, 2)
    row.power:Hide()
    row.name = textAt(row, "GameFontHighlight", "TOPLEFT", 35, -3, 178, "LEFT")
    row.marker = row:CreateTexture(nil, "OVERLAY")
    row.marker:SetSize(14, 14)
    row.marker:SetPoint("TOPLEFT", 216, -3)
    row.marker:Hide()
    row.range = textAt(row, "GameFontHighlightSmall", "TOPRIGHT", -12, -5, 109, "RIGHT")
    -- Range trend: down while the gap closes, up while it opens.
    row.trend = row:CreateTexture(nil, "OVERLAY")
    row.trend:SetTexture("Interface\\Buttons\\UI-MicroStream-Yellow")
    row.trend:SetDesaturated(true)
    row.trend:SetSize(10, 10)
    row.trend:SetPoint("LEFT", row.range, "RIGHT", 1, 0)
    row.trend:Hide()
    row.identity = textAt(row, "GameFontHighlightSmall", "TOPLEFT", 35, -23, 183, "LEFT")
    row.identity:SetTextColor(0.75, 0.80, 0.81)
    row.cast = addBar(row, 35, -36, 183, 11)
    row.cast:SetStatusBarColor(0.85, 0.45, 0.12)
    row.castText = textAt(row.cast, "GameFontHighlightSmall", "LEFT", 4, 0, 175, "LEFT")
    -- The cast's own target is you (not the enemy's selected target).
    row.castYou = textAt(row.cast, "GameFontHighlightSmall", "RIGHT", -4, 0, 48, "RIGHT")
    row.castYou:SetText("→ YOU")
    row.castYou:SetTextColor(1, 0.25, 0.2)
    row.castYou:Hide()
    row.detail = textAt(row, "GameFontHighlightSmall", "TOPRIGHT", -12, -23, 122, "RIGHT")
    row.detail:SetTextColor(0.87, 0.91, 0.91)
    row.contacts = textAt(row, "GameFontHighlightSmall", "BOTTOMRIGHT", -12, 2, 309, "RIGHT")
    -- Targeting you: a red edge down the left and a red ON YOU badge.
    row.edge = row:CreateTexture(nil, "OVERLAY")
    row.edge:SetPoint("TOPLEFT", row.surface, "TOPLEFT")
    row.edge:SetPoint("BOTTOMLEFT", row.surface, "BOTTOMLEFT")
    row.edge:SetWidth(3)
    row.edge:SetColorTexture(1, 0.16, 0.12, 1)
    row.edge:Hide()
    row.onYou = CreateFrame("Frame", nil, row)
    row.onYou:SetSize(48, 12)
    row.onYou:EnableMouse(false)
    local onYouFill = row.onYou:CreateTexture(nil, "ARTWORK")
    onYouFill:SetAllPoints()
    onYouFill:SetColorTexture(0.80, 0.08, 0.06, 1)
    local onYouText = row.onYou:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    onYouText:SetPoint("CENTER")
    onYouText:SetText("ON YOU")
    onYouText:SetTextColor(1, 1, 1)
    row.onYou:Hide()
    row.current = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.current:SetAllPoints(row.surface)
    row.current:EnableMouse(false)
    row.current:SetBackdrop({edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2})
    row.current:SetBackdropBorderColor(1, 0.80, 0.16, 1)
    local badge = row.current:CreateTexture(nil, "ARTWORK")
    badge:SetSize(80, 14)
    badge:SetPoint("LEFT", row.identity, "LEFT", 100, 0)
    badge:SetColorTexture(1, 0.80, 0.16, 1)
    local caption = row.current:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    caption:SetPoint("CENTER", badge, "CENTER")
    caption:SetText("YOUR TARGET")
    caption:SetTextColor(0.10, 0.06, 0.01)
    caption:SetShadowOffset(0, 0)
    row.current:Hide()
    row:Hide()
    return row
end

local rows = {}
local visibleRows = 0
for index = 1, maxRows do
    rows[index] = makeRow()
    rows[index].position = index
    addon.CreateLink(rows[index])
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
    -- The visible rows and the protected click buttons share the same anchors.
    rows[index]:SetPoint("TOPLEFT", anchor, "TOPLEFT", rowPoint(index))
    -- A frozen targeting button can remain active after its row disappears.
    -- Catch clicks without painting anything or taking mouse motion.
    local guard = CreateFrame("Frame", nil, panel)
    guard:SetAllPoints(rows[index])
    guard:SetFrameStrata("DIALOG")
    guard:SetMouseMotionEnabled(false)
    guard:SetMouseClickEnabled(true)
    guard:Hide()
    rows[index].emptyGuard = guard
end

-- A card contains the actual member rows. Its heading fits inside the
-- first slot, so secure click rectangles retain their native coordinates.
local packCards = {}
local function rowAnchor(region, row, point, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, row, point, x, y)
end

local function styleMember(row, card, head)
    if row.card == card and row.cardHead == head then return end
    row.card, row.cardHead = card, head
    row:SetParent(card or panel)
    row.name:SetShown(not card)
    local y = card and (head and -18 or -7) or -3
    rowAnchor(row.key, row, "TOPLEFT", card and 12 or 7, y - 2)
    rowAnchor(row.identity, row, "TOPLEFT", card and 44 or 35, card and y or -23)
    rowAnchor(row.range, row, "TOPRIGHT", -12, y - 2)
    rowAnchor(row.health, row, "TOPLEFT", card and 44 or 35, y - 14)
    row.health:SetWidth(card and 299 or 309)
    rowAnchor(row.power, row, "TOPLEFT", card and 44 or 35, y - 17)
    row.power:SetWidth(card and 299 or 309)
    rowAnchor(row.cast, row, "TOPLEFT", card and 44 or 35, card and y - 20 or -36)
    row.cast:SetHeight(card and 9 or 11)
    row.detailY = card and y - 19 or -23
    rowAnchor(row.detail, row, "TOPRIGHT", -12, row.detailY)
    row.onYouState = nil
    row.surface:ClearAllPoints()
    row.surface:SetPoint("TOPLEFT", row, "TOPLEFT", card and 8 or 0, head and -15 or 0)
    row.surface:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", card and -3 or 0, 0)
end

local function layoutGroups(displayed)
    local i, used = 1, 0
    while i <= maxRows do
        local first = displayed[i]
        if first and first.packSize and first.packSize > 1 then
            local last = i
            while last < maxRows and displayed[last + 1]
                and displayed[last + 1].mobName == first.mobName do last = last + 1 end
            used = used + 1
            local card = packCards[used]
            if not card then
                card = CreateFrame("Frame", nil, panel, "BackdropTemplate")
                card:EnableMouse(false)
                card:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
                card:SetBackdropColor(0.04, 0.14, 0.11, 0.98)
                card:SetBackdropBorderColor(0.28, 0.63, 0.45, 1)
                -- The heading is above the row artwork and passes clicks through.
                local strip = CreateFrame("Frame", nil, card)
                strip:SetFrameStrata("DIALOG")
                strip:SetFrameLevel(100)
                strip:EnableMouse(false)
                strip:SetPoint("TOPLEFT", 2, -1)
                strip:SetPoint("TOPRIGHT", -2, -1)
                strip:SetHeight(14)
                local fill = strip:CreateTexture(nil, "BACKGROUND")
                fill:SetAllPoints()
                fill:SetColorTexture(0.06, 0.20, 0.14, 1)
                card.title = textAt(strip, "GameFontHighlightSmall", "TOPLEFT", 8, 0, panelWidth - 44, "LEFT")
                packCards[used] = card
            end
            local x, y = rowPoint(i)
            if card.x ~= x or card.y ~= y then
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y)
                card.x, card.y = x, y
            end
            card:SetSize(panelWidth - 16, (last - i) * rowPitch + rowHeight)
            card.title:SetText(first.mobName)
            card:Show()
            for j = i, last do styleMember(rows[j], card, j == i) end
            i = last + 1
        else
            if first or rows[i].card then styleMember(rows[i], nil, false) end
            i = i + 1
        end
    end
    for j = used + 1, #packCards do packCards[j]:Hide() end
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

-- The ON YOU badge takes the right end of the cue line; the other cues
-- move left to make room.
local function setOnYou(row, onYou)
    local state = (onYou and "y" or "n") .. (row.card and "c" or "r") .. (row.detailY or 0)
    if row.onYouState == state then return end
    row.onYouState = state
    row.edge:SetShown(onYou)
    row.onYou:SetShown(onYou)
    row.onYou:ClearAllPoints()
    local x = onYou and -64 or -12
    if row.card then
        row.onYou:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, row.detailY + 1)
        rowAnchor(row.detail, row, "TOPRIGHT", x, row.detailY)
    else
        row.onYou:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -12, 3)
        rowAnchor(row.contacts, row, "BOTTOMRIGHT", x, 2)
        rowAnchor(row.detail, row, "TOPRIGHT", -12, row.detailY or -23)
    end
end

-- Bottom-right cues: who has you targeted, an enemy healer, the teammate
-- this enemy targets, and who is behind the camera. WoW hides enemy
-- positions, so there is no direction arrow.
local function updateDirection(row)
    local label = row.roleLabel
    if row.pinned then label = label and ("Pin · " .. label) or "Pinned" end
    local who = row.plateToken or row.shownUnit
    local onYou = who and publicTrue(UnitIsUnit(who .. "target", "player")) or false
    local key = row.plateToken and tracked[row.plateToken]
    local cues = {}
    if row.enemyHealer then cues[#cues + 1] = "|cff7fd8ffHealer|r" end
    if not onYou then
        local ally = addon.AllyTargetName(key)
        if addon.OnHealer(key) then
            cues[#cues + 1] = "|cff40ffa0On healer|r"
        elseif ally then
            cues[#cues + 1] = "|cffd9c9a3→ " .. ally .. "|r"
        end
    end
    if row.plateToken and behindCamera(row.plateToken) then cues[#cues + 1] = "Behind camera" end
    local direction = table.concat(cues, " · ")
    setOnYou(row, onYou)
    if row.card then
        row.contacts:Hide()
        if direction ~= "" then label = direction end
    else
        row.contacts:Show()
    end
    row.contacts:SetWidth((row.cast:IsShown() and 119 or 309) - (onYou and 52 or 0))
    local freeLine = not row.card and not row.cast:IsShown() and direction == "" and not onYou
    if row.allyNames and freeLine then
        row.contacts:SetJustifyH("LEFT")
        row.contacts:SetText("Targeted by " .. row.allyNames)
    else
        row.contacts:SetJustifyH("RIGHT")
        row.contacts:SetText(direction)
        if row.allyNames then row.identity:SetText("By " .. row.allyNames) end
    end
    row.detail:SetText(label or "")
    row.identity:SetWidth(row.isCurrent and 96 or (label and 183 or 309))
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
            -- WoW's own level colors: gray is no threat, red is far above you.
            local ok, color = pcall(GetQuestDifficultyColor, level)
            if ok and type(color) == "table" and type(color.r) == "number" then
                local function hex(v) return math.floor(math.max(0, math.min(1, v)) * 255 + 0.5) end
                parts[1] = ("|cff%02x%02x%02x%s|r"):format(hex(color.r), hex(color.g), hex(color.b), parts[1])
            end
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
    local names = {}
    for name, seen in pairs(recentSeen) do
        if now - seen > recentWindow then
            recentSeen[name], recentPlayer[name] = nil, nil
        elseif not listed[name] then
            names[#names+1] = name
        end
    end
    table.sort(names, function(a, b) return recentSeen[a] > recentSeen[b] end)
    while #names > limit do table.remove(names) end
    return names
end

-- Count readable names on the deduplicated roster before assigning slots.
-- Names used for targeting stay separate from the pack label shown on screen.
local function countContacts(roster)
    local counts, mobs = {}, {}
    for _, c in ipairs(roster) do
        c.name = plainName(c.unit)
        if c.name then
            counts[c.name] = (counts[c.name] or 0) + 1
            local player = UnitIsPlayer(c.plate or c.unit)
            if not issecretvalue(player) and not player then
                c.mobName = c.name
                mobs[c.name] = (mobs[c.name] or 0) + 1
            end
        end
    end
    for _, c in ipairs(roster) do
        c.duplicateName = c.name and counts[c.name] > 1
        c.packSize = c.mobName and mobs[c.mobName]
    end
    return counts
end

local packCursor = {}

-- Keep the first member's place in the ordering and bring its namesakes
-- beside it. Pack members keep their world numbers as distances change.
local function groupContacts(list)
    local byName, order = {}, {}
    for _, c in ipairs(list) do
        local name = c.mobName
        local group = name and byName[name]
        if not group then
            group = {}
            order[#order + 1] = group
            if name then byName[name] = group end
        end
        group[#group + 1] = c
    end
    local index = 0
    for _, group in ipairs(order) do
        if #group > 1 then
            table.sort(group, function(a, b)
                if a.id ~= b.id then return a.id < b.id end
                return a.unit < b.unit
            end)
        end
        for _, c in ipairs(group) do
            index = index + 1
            list[index] = c
        end
    end
end

local function syncIndividualButtons(roster, counts)
    local buttons = addon.GetTargets()
    if not buttons then return end
    local now = GetTime()
    for _, c in ipairs(roster) do
        if c.name then
            recentSeen[c.name] = now
            recentPlayer[c.name] = publicTrue(UnitIsPlayer(c.plate or c.unit))
        end
    end
    if InCombatLockdown() then return end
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
    local packs = {}
    if addon.Get("cyclePacks") then
        for _, c in ipairs(roster) do
            if c.packSize and c.packSize > 1 then
                local group = packs[c.mobName]
                if not group then
                    group = {name = c.mobName, members = {}}
                    packs[c.mobName] = group
                end
                local unit = c.plate or c.unit
                local ref = match(stable, unit) or match(volatileRefs(), unit)
                group.members[#group.members+1] = {unit = unit, ref = ref, id = c.id,
                    key = tracked[c.plate] or unit}
            end
        end
        for _, group in pairs(packs) do
            table.sort(group.members, function(a, b)
                if a.id ~= b.id then return a.id < b.id end
                return a.unit < b.unit
            end)
        end
    end
    for name in pairs(packCursor) do
        if not packs[name] then packCursor[name] = nil end
    end
    local count = math.min(#roster, maxRows)
    local spares = spareNames(counts, math.min(settings.spareSlots or defaultSpares, maxRows - count), now)
    local total = count + #spares
    for i, row in ipairs(buttons) do
        local slot = i <= total and i or nil
        row.slot = slot
        local c = i <= count and roster[i] or nil
        local action, cue = "", "Track only"
        row.combatRef, row.combatName, row.combatContact, row.spareName = nil, nil, nil, nil
        local spare = slot and not c and spares[i - count]
        row.pack = c and packs[c.mobName] or nil
        if spare then
            row.combatName, row.spareName = spare, spare
            action = (recentPlayer[spare] and "/target " or "/targetexact ") .. spare
            cue = "Ready if it shows"
        elseif row.pack then
            row.combatContact, row.combatName = tracked[c.plate], c.mobName
            action, cue = "/targetexact " .. c.mobName, "Pack · name only"
            for _, member in ipairs(row.pack.members) do
                if member.ref then cue = "Cycle pack"; break end
            end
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
                action = (player and "/target " or "/targetexact ") .. c.name
                cue = c.duplicateName and "Shared name · any copy" or (player and "Target player" or "Target by name")
            end
        end
        row.binding, row.bindingCue = action, cue
        -- A press released off the row never reaches PostClick, so a hold
        -- counts only while the left button is still down.
        if row.held and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then row.held = nil end
        if not row.held and row:GetAttribute("macrotext1") ~= action then row:SetAttribute("macrotext1", action) end
        addon.SetTargetClickable(row, true)
        if spare then
            addon.SetSpareSlot(row)
        else
            addon.SetTargetSlot(row, slot ~= nil)
        end
    end
end

-- Is this cast aimed at you? Only a readable true counts. Each kind of answer
-- (true, false, hidden, refused, unavailable) is noted once in the probe log.
local castOutcomes = {}
local function castAtPlayer(unit)
    local outcome, result = "unavailable", nil
    if type(PlayerIsSpellTarget) == "function" then
        local ok, value = pcall(PlayerIsSpellTarget, unit)
        if not ok then
            outcome = "refused"
        elseif issecretvalue(value) then
            outcome = "hidden"
        else
            result = value == true
            outcome = tostring(result)
        end
    end
    if not castOutcomes[outcome] then
        castOutcomes[outcome] = true
        addon.Probe(("cast target check: %s (combat=%s)"):format(outcome, tostring(InCombatLockdown())))
    end
    return result
end

-- Which cast is this? The cast ID, else its start time, else the count of
-- cast-start events for the unit, else how often a cast has appeared on the
-- row's contact. A new key means a new cast, so "on you" is spoken once each.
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
    if not exists(duration) then
        row.cast:Hide()
        row.castYou:Hide()
        return
    end
    row.cast:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, direction)
    if exists(label) then
        row.castText:SetText(label)
    else
        row.castText:SetText("Cast in progress")
    end
    local onYou = castAtPlayer(unit) == true
    row.castYou:SetShown(onYou)
    row.castText:SetWidth(onYou and 125 or 175)
    row.cast:Show()
end

-- Power: the unit's current type, values handed straight to the bar like
-- health, so a hidden amount still draws. A recycled row is always repainted
-- or cleared here.
local powerColors = {
    [0] = { 0.25, 0.55, 1.00 },  -- mana
    [1] = { 0.90, 0.20, 0.20 },  -- rage
    [2] = { 1.00, 0.55, 0.25 },  -- focus
    [3] = { 1.00, 0.88, 0.25 },  -- energy
    [6] = { 0.00, 0.82, 1.00 },  -- runic power
}
local unknownPower = { 0.55, 0.60, 0.65 }

local function clearPower(row)
    row.power:Hide()
    row.power:SetMinMaxValues(0, 1)
    row.power:SetValue(0)
    row.powerType = nil
end

local function updatePower(row, unit)
    local okType, powerType = pcall(UnitPowerType, unit)
    if not okType then return clearPower(row) end
    local known = not issecretvalue(powerType) and type(powerType) == "number"
    local kind = known and powerType or nil
    local okMax, maxPower = pcall(UnitPowerMax, unit, kind)
    local okPower, power = pcall(UnitPower, unit, kind)
    if not (okMax and okPower and exists(maxPower) and exists(power)) then return clearPower(row) end
    if not issecretvalue(maxPower) and (type(maxPower) ~= "number" or maxPower <= 0) then return clearPower(row) end
    local key = known and powerType or "hidden"
    if row.powerType ~= key then
        row.powerType = key
        local c = known and powerColors[powerType] or unknownPower
        row.power:SetStatusBarColor(c[1], c[2], c[3])
    end
    row.power:SetMinMaxValues(0, maxPower)
    row.power:SetValue(power)
    row.power:Show()
end

-- Range trend. A reading is a reliable spell-range band (at least one bound),
-- taken at most every 0.2 seconds. A new band counts once it is read twice in
-- a row, and shows an arrow only if it lies wholly nearer or wholly farther
-- than the band before it. The arrow describes the gap, which either of you
-- can change. History lives on the contact and goes when the contact does.
local trendHold, trendFade, trendSpacing = 2.5, 1, 0.2

local function sameBand(a, b) return a.lower == b.lower and a.upper == b.upper end

local function crossed(from, to)
    if to.upper and from.lower and to.upper <= from.lower then return "closing" end
    if to.lower and from.upper and to.lower >= from.upper then return "opening" end
end

local function noteRange(rec, lower, upper, now)
    local t = rec.trend
    if not t then
        t = { count = 0 }
        rec.trend = t
    end
    if t.at and now - t.at < trendSpacing then return end
    t.at = now
    if not lower and not upper then
        t.candidate, t.count = nil, 0
        return
    end
    local band = { lower = lower, upper = upper }
    if t.stable and sameBand(t.stable, band) then
        t.candidate, t.count = nil, 0
        return
    end
    if t.candidate and sameBand(t.candidate, band) then
        t.count = t.count + 1
    else
        t.candidate, t.count = band, 1
    end
    if t.count >= 2 then
        local direction = t.stable and crossed(t.stable, band)
        if direction then t.direction, t.since = direction, now end
        t.stable, t.candidate, t.count = band, nil, 0
    end
end

local function updateTrend(row, rec, now)
    local t = rec and rec.trend
    local age = t and t.direction and now - t.since
    if age and age >= trendHold + trendFade then
        t.direction, age = nil, nil
    end
    if not age then
        row.trend:Hide()
        row.trendDirection = nil
        return
    end
    if row.trendDirection ~= t.direction then
        row.trendDirection = t.direction
        if t.direction == "closing" then
            row.trend:SetTexCoord(0, 1, 0, 1)
            row.trend:SetVertexColor(1, 0.5, 0.2)
        else
            row.trend:SetTexCoord(0, 1, 1, 0)
            row.trend:SetVertexColor(0.45, 0.85, 1)
        end
    end
    row.trend:SetAlpha(age <= trendHold and 1 or 1 - (age - trendHold) / trendFade)
    row.trend:Show()
end

local function updateRow(row, unit, label, plateToken, range, contactInfo)
    row.shownUnit = unit
    local name = contactInfo.name or UnitName(unit)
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

    updatePower(row, unit)
    updateCast(row, unit)
    updateTrend(row, plateToken and tracked[plateToken], GetTime())
    row.pinned = plateToken and lockedPlate == plateToken
    row.current:SetShown(current)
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
    row.roleLabel = label
    local killed = player and addon.GrudgeCount(settings, plainName(unit))
    if killed then row.roleLabel = ("|cffffa040Death history: %d|r"):format(killed) end
    row.enemyHealer = player and addon.InPvpInstance() and addon.HealerSource(unit) == "scoreboard"
    row.allyNames = addon.TeamNames(contact)
    row.roleLabel = addon.TeamFocusLabel(contact) or row.roleLabel
    updateDirection(row)
    row:Show()
end

local function updateOffList(c)
    if not c then
        offList:Hide()
        return
    end
    local name = c.name or UnitName(c.unit)
    if exists(name) then offList.name:SetText(name) else offList.name:SetText("Your target") end
    offList.range:SetText(c.range or "")
    local maxHealth, health = UnitHealthMax(c.unit), UnitHealth(c.unit)
    if exists(maxHealth) and exists(health) and (issecretvalue(maxHealth) or maxHealth > 0) then
        offList.health:SetMinMaxValues(0, maxHealth)
        offList.health:SetValue(health)
    else
        offList.health:SetMinMaxValues(0, 1)
        offList.health:SetValue(0)
    end
    updateCast(offList, c.unit)
    offList:Show()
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
    -- The plate frame may be reused for another unit at once: drop its arrow.
    addon.UnmarkPlate(unit)
    if not tracked[unit] then
        return
    end
    -- A living enemy player close by whose plate dropped has likely stealthed.
    local rec = tracked[unit]
    if not silent and settings and rec.player and rec.name and not rec.dead and not publicTrue(UnitIsDeadOrGhost(unit))
        and rec.upper and rec.upper <= addon.Get("vanishRange") then
        addon.AlarmVanished(settings, rec.name, rec.upper, rec.onYouAt ~= nil and GetTime() - rec.onYouAt <= 5)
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
    if contact then noteRange(contact, lower, upper, GetTime()) end
    roster[#roster+1] = {
        unit = unit, role = role, plate = plateToken, range = range,
        band = upper and 1 or (lower and 2 or 3),
        distance = upper or lower or 0, lower = lower or 0, upper = upper,
        id = contact and contact.id or (unit == "target" and -2 or -1),
        key = contact or unit,
    }
end

local function protected(c) return c.priority or c.role == "Target" end

-- A full list sorted by range alone lets a crowd of near mobs hide an enemy
-- player or an attacker. Each one beyond the last row takes the place of the
-- farthest contact that is neither (nor your target).
local function keepPriority(roster)
    if #roster <= maxRows then return end
    local promoted = {}
    for i = maxRows + 1, #roster do
        if roster[i].priority then promoted[#promoted + 1] = roster[i] end
    end
    if #promoted == 0 then return end
    local bumped = {}
    for i = maxRows, 1, -1 do
        if #bumped == #promoted then break end
        if not protected(roster[i]) then bumped[#bumped + 1], bumped[roster[i]] = roster[i], true end
    end
    local kept, moved, out = {}, {}, {}
    for i = 1, maxRows do
        if not bumped[roster[i]] then kept[#kept + 1] = roster[i] end
    end
    for i, c in ipairs(promoted) do
        if i <= #bumped then moved[c] = true; kept[#kept + 1] = c end
    end
    for i = #bumped, 1, -1 do out[#out + 1] = bumped[i] end
    for i = maxRows + 1, #roster do
        if not moved[roster[i]] then out[#out + 1] = roster[i] end
    end
    for i = 1, #roster do roster[i] = kept[i] or out[i - #kept] end
    if #bumped > 0 then addon.ProbeOnce("crowded list", "kept enemy players or attackers in view") end
end

local function nearer(a, b)
    if a.band ~= b.band then return a.band < b.band end
    if a.distance ~= b.distance then return a.distance < b.distance end
    if a.lower ~= b.lower then return a.lower < b.lower end
    if a.id ~= b.id then return a.id < b.id end
    return a.unit < b.unit
end

-- Prefer direct references, then the original plate, then a name match.
local combatMatches = {
    function(button, contact)
        return button.combatRef and publicTrue(UnitIsUnit(button.combatRef, contact.plate or contact.unit))
    end,
    function(button, contact)
        return not button.combatRef and button.combatContact == contact.key
            and (not button.combatName or button.combatName == contact.name)
    end,
    function(button, contact)
        return button.combatName and button.combatName == contact.name
    end,
}

local function combatRows(roster, prepared, clickableSlots)
    local displayed, assigned, bindings, byKey = {}, {}, {}, {}
    local function place(position, contact)
        displayed[position], assigned[contact] = contact, true
    end
    for _, contact in ipairs(roster) do byKey[contact.key] = contact end
    for position, row in ipairs(rows) do
        local contact = byKey[row.contactKey]
        if contact then place(position, contact) end
    end

    for _, matches in ipairs(combatMatches) do
        for position = 1, maxRows do
            local button = prepared[position]
            if button and not bindings[position] then
                local contact = displayed[position]
                if contact then
                    if matches(button, contact) then bindings[position] = button end
                else
                    for _, candidate in ipairs(roster) do
                        if not assigned[candidate] and matches(button, candidate) then
                            place(position, candidate)
                            bindings[position] = button
                            break
                        end
                    end
                end
            end
        end
    end

    -- Keep unused prepared buttons available while open slots remain.
    local open, reserved = {}, {}
    for position = 1, maxRows do
        if not displayed[position] then
            local slots = clickableSlots[position] and reserved or open
            slots[#slots + 1] = position
        end
    end
    for _, position in ipairs(reserved) do open[#open + 1] = position end
    -- Your own target takes the first open row.
    for _, contact in ipairs(roster) do
        if contact.role == "Target" then
            if not assigned[contact] and open[1] then place(table.remove(open, 1), contact) end
            break
        end
    end
    local nextSlot = 1
    for _, contact in ipairs(roster) do
        if not assigned[contact] then
            local position = open[nextSlot]
            if not position then break end
            place(position, contact)
            nextSlot = nextSlot + 1
        end
    end
    -- Every row held: an enemy player or an attacker still gets one, taking
    -- the lowest row whose contact is neither (nor your target). That row
    -- tracks only, and it keeps blocking the frozen button underneath.
    for _, contact in ipairs(roster) do
        if contact.priority and not assigned[contact] then
            for position = maxRows, 1, -1 do
                local held = displayed[position]
                if held and not protected(held) then
                    assigned[held] = nil
                    place(position, contact)
                    bindings[position] = nil
                    addon.ProbeOnce("crowded list", "kept enemy players or attackers in view")
                    break
                end
            end
        end
    end
    return displayed, bindings
end

local function clearRow(row)
    addon.ClearLink(row)
    clearPower(row)
    updateTrend(row, nil)
    row.cast:Hide()
    row.castYou:Hide()
    row.enemyHealer = nil
    setOnYou(row, false)
    -- false, not nil: the next contact painted here always resets click handling.
    row.contactKey, row.actionButton = nil, false
    row:Hide()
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
    local players, onYou, now = {}, 0, GetTime()
    for _, c in ipairs(roster) do
        local who = c.plate or c.unit
        local isPlayer = publicTrue(UnitIsPlayer(who))
        local targetingYou = publicTrue(UnitIsUnit(who .. "target", "player"))
        -- Enemy players and anything targeting you always get a row.
        c.priority = isPlayer or targetingYou
        if isPlayer then
            local name = plainName(who)
            if targetingYou then onYou = onYou + 1 end
            if name then
                players[#players+1] = { name = name, unit = who,
                    behind = c.plate and behindCamera(c.plate) or false, onYou = targetingYou }
                local rec = c.plate and tracked[c.plate]
                if rec then
                    rec.name, rec.player, rec.upper = name, true, c.upper
                    if targetingYou then rec.onYouAt = now end
                end
            end
        end
    end
    for _, token in ipairs(nearby) do
        if tracked[token] and publicTrue(UnitIsDeadOrGhost(token)) then tracked[token].dead = true end
    end
    addon.AlarmArrivals(settings, players)
    addon.TrackWaves(players)
    local counts = countContacts(roster)
    local combat = InCombatLockdown()
    if not combat then
        groupContacts(roster)
        -- Your own target never falls off a full list.
        for i = maxRows + 1, #roster do
            if roster[i].role == "Target" then
                table.insert(roster, maxRows, table.remove(roster, i))
                break
            end
        end
        keepPriority(roster)
    end
    syncIndividualButtons(roster, counts)
    local prepared, clickableSlots = {}, {}
    for _, button in ipairs(addon.GetTargets() or {}) do
        button.smartContact = nil
        local position = button.slot
        if position and button:IsShown() then
            if button.individual then prepared[position] = button end
            if button.acceptsClicks then clickableSlots[position] = true end
        end
    end
    local displayed, bindings = roster, prepared
    if combat then displayed, bindings = combatRows(roster, prepared, clickableSlots) end
    -- The voice and team calls see every enemy in view, with a row or not.
    addon.SampleTeamFocus(roster, plainName)
    layoutGroups(displayed)
    local plateRow = {}
    visibleRows = 0
    for position, row in ipairs(rows) do
        local c, button = displayed[position], bindings[position]
        row.emptyGuard:SetShown(c == nil and clickableSlots[position] == true)
        if c then
            if button then button.smartContact = c end
            local shared = button and button.combatName and c.duplicateName or false
            if row.actionButton ~= button then
                row.actionButton = button
                row:SetMouseClickEnabled(button == nil)
            end
            updateRow(row, c.unit, button and button.pack and (combat and "Pack · name only" or button.bindingCue) or shared and "Shared name · any copy" or button and button.bindingCue or c.role or "Track only", c.plate, c.range, c)
            row.contactKey = c.key
            if c.plate then plateRow[c.plate] = row end
            visibleRows = visibleRows + 1
        elseif row:IsShown() then
            clearRow(row)
        end
    end
    -- Each live plate shows its row's number above it in the world.
    for plate, row in pairs(plateRow) do
        local team = addon.IsTeamFocus(tracked[plate]) and addon.TeamFocusLabel(tracked[plate])
        local marker = "#" .. tracked[plate].label
        addon.MarkPlate(plate, marker, row.color, plate == targetPlate, row.hovered, team)
    end
    addon.UnmarkOthers(plateRow)
    local mine
    for _, c in ipairs(roster) do
        if c.role == "Target" then mine = c; break end
    end
    for position = 1, maxRows do
        if mine and displayed[position] == mine then mine = nil end
    end
    updateOffList(mine)
    updateAlertStrip(onYou)
    stackStrips()
    local cues = {}
    -- Outnumbered by two or more: enemy players in view against you plus
    -- the teammates in range.
    local allies = addon.NearbyAllies()
    if allies and #players - (allies + 1) >= 2 then
        cues[#cues + 1] = ("|cffffa040%dv%d|r"):format(allies + 1, #players)
    end
    local wave = addon.CurrentWave()
    if wave then cues[#cues + 1] = ("|cffffa040+%d incoming|r"):format(wave.count) end
    local healer = addon.HealerPressure()
    if healer then cues[#cues + 1] = ("|cff40ffa0%d on healer|r"):format(healer.count) end
    cues[#cues + 1] = ("%d enemies"):format(#roster)
    status:SetText(table.concat(cues, " · "))
end

-- Pick once per press across every row in this pack. All unidentified
-- copies share one exact-name entry, so none can make the ring stall.
local function memberAvailable(member, name)
    local ref = member.ref
    return ref and isEnemy(ref) and plainName(ref) == name
        and publicTrue(UnitIsUnit(ref, member.unit))
        and (type(member.key) ~= "table" or tracked[member.unit] == member.key)
end

local function nextPackMember(pack)
    local choices, used = {}, {}
    local needsName, current, previous = false, nil, nil
    for _, member in ipairs(pack.members) do
        if memberAvailable(member, pack.name) then
            if not used[member.ref] then
                used[member.ref] = true
                choices[#choices+1] = member
                if publicTrue(UnitIsUnit("target", member.unit)) then current = #choices end
                if packCursor[pack.name] == member.key then previous = #choices end
            end
        else
            needsName = true
        end
    end
    if needsName then
        choices[#choices+1] = false
        if packCursor[pack.name] == false then previous = #choices end
    end
    if #choices == 0 then return end
    local member = choices[(previous or current or 0) % #choices + 1]
    packCursor[pack.name] = member and member.key or false
    return member
end

local function applyPackPress(row)
    local member = row.packPress
    if not row.pack or row.pressName ~= row.pack.name then
        row:SetAttribute("macrotext1", "")
        row.clickAction = "cancelled: pack changed"
        return
    end
    local action = row.binding
    row.requestedLabel = row.pack.name .. " (any copy)"
    if member and memberAvailable(member, row.pack.name) then
        row.requestedLabel = type(member.key) == "table" and ("#" .. member.key.label) or member.unit
        action = "/target [nocombat,@" .. member.ref .. ",harm,nodead]\n/targetexact [combat] " .. row.pack.name
    end
    if row:GetAttribute("macrotext1") ~= action then row:SetAttribute("macrotext1", action) end
    row.clickAction = action:gsub("\n", " | ")
end

local function beforeClick(row, button, down)
    if button ~= "LeftButton" or not (row.individual or row.isPrevious) then return end
    if not down then
        if row.pressName and not InCombatLockdown() then applyPackPress(row) end
        return
    end
    row.pressName, row.packPress = nil, nil
    row.clickBefore, row.clickGuid = plainName("target"), identity("target")
    row.clickAction = row:GetAttribute("macrotext1") or ""
    local c = row.smartContact
    local plate = c and c.plate
    row.clickRange = c and c.range
    row.clickBehind = plate and behindCamera(plate) or false
    local contact = tracked[plate]
    row.requestedLabel = c and (contact and ("#" .. contact.label) or c.unit) or row.combatName or row.combatRef
    if not row.individual or InCombatLockdown() then return end
    row.held = true
    if row.pack and c and row.pack.name == c.mobName then
        row.pressName = row.pack.name
        row.packPress = nextPackMember(row.pack)
        applyPackPress(row)
        return
    end
    -- Every row targets by its own binding. A "/targetlasttarget" shortcut for
    -- the previous target bounced straight back on Forever, so it is gone.
    local action = row.binding or ""
    if row:GetAttribute("macrotext1") ~= action then row:SetAttribute("macrotext1", action) end
end

local function afterClick(row, button, down)
    if down then return end
    row.held, row.pressName, row.packPress = nil, nil, nil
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
        log[#log + 1] = ("%s [%s] range=%s behind=%s before=[%s] atRelease=[%s %s] combat=%s %s action=[%s]"):format(
            date("%H:%M:%S"), row.requestedLabel or "Previous target", tostring(row.clickRange),
            tostring(row.clickBehind), tostring(row.clickBefore), tostring(after), actual, tostring(InCombatLockdown()), result, row.clickAction or "")
        while #log > 30 do table.remove(log, 1) end
    end
end

local function syncTargets()
    addon.InitTargets(anchor, panelWidth - 16, rowHeight, afterClick, beforeClick)
    addon.ShowTargets(not settings.hidden and not settings.radarOnly)
end

-- Place before creating secure buttons or outside combat. Saved x and y are
-- in UIParent units, while anchor offsets are in the window's scaled units.
local function placePanel()
    local screenWidth, screenHeight = UIParent:GetSize()
    local scale = math.max(50, math.min(150, tonumber(addon.Get("scale")) or 100)) / 100
    local margin = 8
    if screenWidth <= 2 * margin or screenHeight <= 2 * margin then return end
    scale = math.min(scale, (screenWidth - 2 * margin) / panelWidth, (screenHeight - 2 * margin) / columnHeight)
    local x = math.max(margin - screenWidth / 2, math.min(settings.x or 205, screenWidth / 2 - margin - panelWidth * scale))
    local top = screenHeight / 2 - margin
    local bottom = -top
    local defaultY = math.max(125, bottom + columnHeight * scale)
    local y = math.max(bottom + headerHeight * scale, math.min(settings.y or defaultY, top))
    anchor:SetScale(scale)
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "CENTER", x / scale, y / scale)
    syncTargets()
end

panel:SetScript("OnHide", function()
    lockedPlate = nil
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
    local scale = anchor:GetScale()
    settings.x, settings.y = anchor:GetLeft() * scale - x, anchor:GetTop() * scale - y
    placePanel()
end)

local elapsedSinceRefresh, elapsedSincePlateScan = 0, 0
panel:SetScript("OnUpdate", function(_, elapsed)
    elapsedSincePlateScan = elapsedSincePlateScan + elapsed
    if elapsedSincePlateScan >= 1 then
        elapsedSincePlateScan = 0
        reconcileNameplates()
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
    "DISPLAY_SIZE_CHANGED",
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
        placePanel()
        panel:SetShown(settings.hidden ~= true)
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
            local hitters, note, damage = addon.MeterKillers()
            addon.Probe("death: " .. note)
            local listed, hit, targeting = {}, {}, {}
            for _, name in ipairs(killers) do listed[name], targeting[#targeting+1] = true, name end
            for _, name in ipairs(hitters) do
                hit[name] = true
                if not listed[name] then killers[#killers+1], listed[name] = name, true end
            end
            addon.RecordGrudges(settings, killers, hit)
            addon.ShowRecap(targeting, hitters, damage)
        end
        C_Timer.After(2, function() finish(0) end)
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        addon.QuietAlarms()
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
    end
    if event == "NAME_PLATE_UNIT_REMOVED" then
        removeNameplate(unit)
    elseif event == "PLAYER_ENTERING_WORLD" then
        addon.ResetTeamFocus()
        lockedPlate = nil
        nearby, tracked, usedTags, nextTag = {}, {}, {}, 1
        addon.UnmarkOthers(nil)
        seedNameplates()
        addon.RefreshRangeProbes()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if settings.pendingView then
            settings.playersOnly = settings.pendingView == "players"
            settings.radarOnly = settings.pendingView == "radar"
            settings.pendingView = nil
        end
        placePanel()
        panel:SetShown(settings.hidden ~= true)
    elseif event == "DISPLAY_SIZE_CHANGED" and settings and not InCombatLockdown() then
        placePanel()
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

function addon.SetSpares(count)
    settings.spareSlots = math.max(0, math.min(12, math.floor(count + 0.5)))
    if panel:IsShown() then refresh() end
end

-- Apply scale and position outside combat.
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
    elseif command == "team" then
        addon.PrintTeam()
    elseif command == "focuslog" then
        local log = settings.teamFocusLog or {}
        print("Goblin Eye focus log: " .. (log[#log] or "waiting for a battleground sample with the radar open"))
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
        -- Nameplates above or below you drop past these heights (0 = no limit).
        print(("Goblin Eye: nameplate height limits %s near, %s at max range."):format(
            C_CVar.GetCVar("nameplateMaxVerticalDistance") or "unavailable",
            C_CVar.GetCVar("nameplateMaxVerticalDistanceAtMaxRange") or "unavailable"))
    elseif command == "distance" or command:match("^distance %d+$") then
        print(("Goblin Eye: WoW nameplate distance settings are general %s, players %s. Actual visibility can be shorter."):format(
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
    elseif command == "speech on" or command == "speech off" then
        settings.speech = command == "speech on"
        print(("Goblin Eye: spoken callouts %s."):format(settings.speech and "on" or "off"))
    elseif command == "grudges" then
        print(addon.GrudgeSummary())
    elseif command == "grudges clear" then
        addon.ClearGrudges()
        print("Goblin Eye: grudge list cleared.")
    elseif command == "reset" then
        if addon.ResetPosition() then print("Goblin Eye will move the window after combat.") end
    else
        print("Goblin Eye Enemy Radar: /gewatch options opens the settings. Commands: /gewatch, /gewatch targets, /gewatch players, /gewatch all, /gewatch radar, /gewatch status, /gewatch distance, /gewatch spares <0-12>, /gewatch alarm on|off, /gewatch speech on|off, /gewatch rares on|off, /gewatch grudges, /gewatch grudges clear, /gewatch reset.")
    end
end
