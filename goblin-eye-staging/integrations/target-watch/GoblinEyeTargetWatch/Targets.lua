local _, addon = ...
local slots = {}
local header
-- Pet and party targets are left out: they nearly always point at a mob
-- that already has its own nameplate row, and a secure button cannot be
-- hidden as a duplicate during combat, so they showed as phantom rows.
local tokens = {"focus"}
for i = 1, 5 do
    tokens[#tokens + 1] = "boss" .. i
    tokens[#tokens + 1] = "arena" .. i
end
local referenceCount = #tokens
function addon.EachReference()
    local index = 0
    return function()
        index = index + 1
        if index <= referenceCount then return tokens[index] end
    end
end
for i = 1, 40 do tokens[#tokens + 1] = "nameplate" .. i end

-- Secure layout: places the active buttons on one page of 36: three columns
-- of twelve. Extra columns grow toward the screen center ("growLeft"). It runs
-- on secure state changes and addon updates outside combat.
-- Nameplate buttons sit at a fixed "slot" chosen by the addon, so a row never
-- moves when another mob's plate comes or goes. Buttons without a slot
-- (focus, boss, arena) follow the highest slot in use ("plateRows").
local perColumn, columns, columnWidth = 12, 3, 372
addon.RowsPerColumn, addon.Columns, addon.ColumnWidth = perColumn, columns, columnWidth
local layout = ([[
    local perColumn, pageSize, columnWidth = %d, %d, %d
    local grow = self:GetAttribute("growLeft") and -1 or 1
    local size = self:GetAttribute("size")
    local plateRows = self:GetAttribute("plateRows") or 0
    local extra = 0
    for i = 1, size do
        local b = self:GetFrameRef("b"..i)
        if b:GetAttribute("state-enemy") == "yes" and not b:GetAttribute("slot") then extra = extra + 1 end
    end
    local pages = max(1, ceil((plateRows + extra) / pageSize))
    local page = min(max(1, self:GetAttribute("page") or 1), pages)
    self:SetAttribute("pages", pages)
    self:SetAttribute("page", page)
    local index = plateRows
    for i = 1, size do
        local b = self:GetFrameRef("b"..i)
        local position
        if b:GetAttribute("state-enemy") == "yes" then
            position = b:GetAttribute("slot")
            if not position then
                index = index + 1
                position = index
            end
        end
        local pos = position and (position - (page-1)*pageSize)
        if pos and pos >= 1 and pos <= pageSize then
            local column, row = 0, pos - 1
            while row >= perColumn do row = row - perColumn; column = column + 1 end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self, "TOPLEFT", 8 + grow*column*columnWidth, -31-row*51)
            b:Show()
        else
            b:Hide()
        end
    end
]]):format(perColumn, perColumn * columns, columnWidth)

-- Outside combat only: which way extra columns grow.
function addon.SetGrowLeft(growLeft)
    if not header or InCombatLockdown() then return end
    if (header:GetAttribute("growLeft") and true or false) ~= growLeft then
        header:SetAttribute("growLeft", growLeft or nil)
        header:Execute([[self:RunAttribute("layout")]])
    end
end
local buttonWidth = 0
function addon.InitTargets(anchor, width, height, onClick, beforeClick)
    if header or InCombatLockdown() then return end
    buttonWidth = width
    header = CreateFrame("Frame", nil, anchor, "SecureHandlerBaseTemplate")
    header:SetPoint("TOPLEFT", anchor, "TOPLEFT")
    header:SetSize(372, 30)
    header:SetFrameStrata("HIGH")
    header:EnableMouse(false)
    header:Hide()
    local previous = CreateFrame("Button", nil, header, "SecureActionButtonTemplate")
    previous:SetPoint("TOPLEFT", 162, -4)
    previous:SetSize(92, 21)
    local fill = previous:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.15, 0.21, 0.23, 1)
    local caption = previous:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("CENTER")
    caption:SetText("Previous target")
    previous:SetAttribute("type1", "macro")
    previous:SetAttribute("macrotext1", "/targetlasttarget")
    previous:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    previous.isPrevious = true
    previous:HookScript("PreClick", beforeClick)
    previous:HookScript("PostClick", onClick)
    previous:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Return to previous target")
        GameTooltip:AddLine("Select the last unit you targeted, including one behind you.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    previous:SetScript("OnLeave", function() GameTooltip:Hide() end)
    for i, unit in ipairs(tokens) do
        local b = CreateFrame("Button", nil, header, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
        b:SetSize(width, height)
        b.targetToken = unit
        b:SetAttribute("unit", unit)
        b:SetAttribute("type1", "target")
        -- Secure buttons act only on the click edge that matches WoW's
        -- ActionButtonUseKeyDown setting, so both edges must be registered.
        -- PostClick handlers below act once, on release.
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:HookScript("PreClick", beforeClick)
        b:HookScript("PostClick", onClick)
        b:SetMouseMotionEnabled(false)
        header:SetFrameRef("b"..i, b)
        slots[i] = b
    end
    header:SetAttribute("size", #slots)
    header:SetAttribute("layout", layout)
    for i, b in ipairs(slots) do
        b:SetAttribute("_onstate-enemy", [[self:GetParent():RunAttribute("layout")]])
        if tokens[i]:match("^nameplate") then
            -- Forever's secure macro conditions report nameplate units as absent
            -- ([@nameplate1,exists] is "no"), so a state driver never shows these
            -- buttons. The addon sets their state itself outside combat instead.
            b:SetAttribute("state-enemy", "no")
        else
            RegisterStateDriver(b, "enemy", ("[@%s,harm,nodead] yes; no"):format(tokens[i]))
        end
    end
    header:Execute([[self:RunAttribute("layout")]])
end

-- Outside combat only. A ready row is laid out by a state driver only while
-- you are in combat, so it never shows between fights. It starts invisible;
-- the addon reveals it when a mob with its name appears.
function addon.SetSpareSlot(button, slot)
    if InCombatLockdown() then return false end
    local changed = button:GetAttribute("slot") ~= slot or not button.spareDriver
    button:SetAttribute("slot", slot)
    button:SetAttribute("spare", "yes")
    if not button.spareDriver then
        RegisterStateDriver(button, "enemy", "[combat] yes; no")
        button.spareDriver = true
    end
    return changed
end

local function clearSpareDriver(button)
    if button.spareDriver then
        UnregisterStateDriver(button, "enemy")
        button.spareDriver = nil
    end
end

-- Outside combat only: put a button in a fixed slot (active), or take it out
-- (inactive). Returns true when anything changed.
function addon.SetTargetSlot(button, active, spare, slot)
    if InCombatLockdown() then return false end
    clearSpareDriver(button)
    local changed = false
    local function set(key, value)
        if button:GetAttribute(key) ~= value then
            button:SetAttribute(key, value)
            changed = true
        end
    end
    -- Slot before state: the state change runs the layout.
    if active then
        set("slot", slot)
        set("spare", spare and "yes" or "no")
        set("state-enemy", "yes")
    else
        set("state-enemy", "no")
        set("slot", nil)
        set("spare", "no")
    end
    return changed
end

function addon.SetPlateRows(count)
    if not header or InCombatLockdown() or header:GetAttribute("plateRows") == count then return false end
    header:SetAttribute("plateRows", count)
    return true
end

-- Outside combat, once: turn every button into a sorted-list row. Focus,
-- boss and arena contacts join the same list instead of keeping their own
-- state drivers.
local individualLayout = false
function addon.SetIndividualLayout()
    if individualLayout or not header or InCombatLockdown() then return false end
    individualLayout = true
    for i, row in ipairs(slots) do
        if i <= referenceCount then UnregisterStateDriver(row, "enemy") end
        addon.SetTargetSlot(row, false)
    end
    return true
end

function addon.RelayoutTargets()
    if header and not InCombatLockdown() then
        header:Execute([[self:RunAttribute("layout")]])
    end
end

function addon.ShowTargets(enabled)
    if header and not InCombatLockdown() then
        header:SetShown(enabled)
    end
end

-- Keep the prepared action reachable even when experimental plates are on.
-- A blank action can yield its physical slot to an exact nameplate instead.
function addon.SetTargetClickable(button, clickable)
    if InCombatLockdown() or button.acceptsClicks == clickable then return end
    button:SetHitRectInsets(0, clickable and 0 or buttonWidth, 0, 0)
    button.acceptsClicks = clickable
end

function addon.GetTargets()
    if header and header:IsShown() then
        return slots, header:GetAttribute("page") or 1, header:GetAttribute("pages") or 1
    end
end
