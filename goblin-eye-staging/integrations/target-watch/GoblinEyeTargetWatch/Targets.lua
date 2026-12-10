local _, addon = ...
local slots = {}
local header
-- Pet and party targets are left out: they nearly always point at a mob
-- that already has its own nameplate row, and a secure button cannot be
-- hidden as a duplicate during combat, so they showed as phantom rows.
local references = {"focus"}
for i = 1, 5 do
    references[#references + 1] = "boss" .. i
    references[#references + 1] = "arena" .. i
end
function addon.EachReference()
    local index = 0
    return function()
        index = index + 1
        return references[index]
    end
end

-- The drawn rows and their secure buttons share these fixed anchors.
addon.MaxRows, addon.RowPitch, addon.PanelWidth = 20, 51, 372
function addon.RowPoint(index)
    return 8, -31 - (index - 1) * addon.RowPitch
end

local buttonWidth = 0
function addon.InitTargets(anchor, width, height, onClick, beforeClick)
    if header or InCombatLockdown() then return end
    buttonWidth = width
    header = CreateFrame("Frame", nil, anchor, "SecureHandlerBaseTemplate")
    header:SetPoint("TOPLEFT", anchor, "TOPLEFT")
    header:SetSize(addon.PanelWidth, 30)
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
    for i = 1, addon.MaxRows do
        local b = CreateFrame("Button", nil, header, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
        b:SetSize(width, height)
        b:SetPoint("TOPLEFT", header, "TOPLEFT", addon.RowPoint(i))
        b.individual = true
        b:SetAttribute("type1", "macro")
        b:SetAttribute("_onstate-enemy", [[
            if newstate == "yes" then self:Show() else self:Hide() end
        ]])
        -- Secure buttons act only on the click edge that matches WoW's
        -- ActionButtonUseKeyDown setting, so both edges must be registered.
        -- PostClick handlers below act once, on release.
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:HookScript("PreClick", beforeClick)
        b:HookScript("PostClick", onClick)
        b:SetMouseMotionEnabled(false)
        b:Hide()
        slots[i] = b
    end
end

-- Outside combat only. A ready row is laid out by a state driver only while
-- you are in combat, so it never shows between fights. It starts invisible;
-- the addon reveals it when a mob with its name appears.
function addon.SetSpareSlot(button)
    if InCombatLockdown() or button.spareDriver then return end
    button:Hide()
    button:SetAttribute("state-enemy", "no")
    RegisterStateDriver(button, "enemy", "[combat] yes; no")
    button.spareDriver = true
end

function addon.SetTargetSlot(button, active)
    if InCombatLockdown() then return end
    if button.spareDriver then
        UnregisterStateDriver(button, "enemy")
        button.spareDriver = nil
    end
    if button:IsShown() ~= active then button:SetShown(active) end
end

function addon.ShowTargets(enabled)
    if header and not InCombatLockdown() then
        header:SetShown(enabled)
    end
end

-- A prepared button takes clicks across the whole row.
function addon.SetTargetClickable(button, clickable)
    if InCombatLockdown() or button.acceptsClicks == clickable then return end
    button:SetHitRectInsets(0, clickable and 0 or buttonWidth, 0, 0)
    button.acceptsClicks = clickable
end

function addon.GetTargets()
    if header and header:IsShown() then return slots end
end
