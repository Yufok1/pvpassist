local _, addon = ...

-- Every option's default. A saved value of nil means the default, so older
-- saves and fresh installs behave the same.
addon.defaults = {
    reach = 100, spareSlots = 12, alarm = true, rares = true,
    alertSound = true, alarmGap = 120, vanish = true, vanishRange = 30, pvpAlerts = false, speech = false,
    scale = 100, locked = false, grow = "auto", plateNumbers = true, hoverFx = "full", autoPlates = true,
    exactStrip = false, cyclePacks = true,
    -- Options-page values kept elsewhere (settings.hidden, settings.playersOnly
    -- and settings.radarOnly); listed so the page's Defaults button restores them.
    shown = true, view = "targets",
}

function addon.Get(key)
    local db = GoblinEyeTargetWatchDB
    local value = db and db[key]
    if value == nil then return addon.defaults[key] end
    return value
end

local function store(key, value)
    GoblinEyeTargetWatchDB = GoblinEyeTargetWatchDB or {}
    GoblinEyeTargetWatchDB[key] = value
end

-- Battlegrounds and arenas.
function addon.InPvpInstance()
    if not IsInInstance then return false end
    local _, kind = IsInInstance()
    return not issecretvalue(kind) and (kind == "pvp" or kind == "arena")
end

-- Options → AddOns → Goblin Eye. Each control reads the live setting when
-- shown and applies a change at once (or after combat, where WoW requires
-- it), quietly: the slash commands are the ones that print.
local category

local function build()
    if category or not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting) then
        return
    end
    local cat, layout = Settings.RegisterVerticalLayoutCategory("Goblin Eye")
    category = cat
    local VarType = Settings.VarType or {}

    local function header(text)
        if layout and CreateSettingsListSectionHeaderInitializer then
            pcall(function() layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text)) end)
        end
    end

    local function register(key, varType, label, get, apply)
        local variable = "GOBLIN_EYE_" .. key:upper()
        local last
        local function set(value)
            -- The same change can arrive twice (setter and callback).
            if value == nil or (value == last and value == get()) then return end
            last = value
            apply(value)
        end
        local setting = Settings.RegisterProxySetting(cat, variable, varType, label, addon.defaults[key], get, set)
        -- Some clients only report changes through this callback.
        if Settings.SetOnValueChangedCallback then
            Settings.SetOnValueChangedCallback(variable, function(_, _, value) set(value) end)
        end
        return setting
    end

    local function plain(key) return function() return addon.Get(key) end end
    local function save(key) return function(value) store(key, value) end end

    local function checkbox(key, label, tooltip, get, apply)
        local setting = register(key, VarType.Boolean, label, get or plain(key), apply or save(key))
        local create = Settings.CreateCheckbox or Settings.CreateCheckBox
        create(cat, setting, tooltip)
    end

    local function dropdown(key, varType, label, tooltip, choices, get, apply)
        local setting = register(key, varType, label, get or plain(key), apply or save(key))
        local create = Settings.CreateDropdown or Settings.CreateDropDown
        create(cat, setting, function()
            local container = Settings.CreateControlTextContainer()
            for _, choice in ipairs(choices) do container:Add(choice[1], choice[2]) end
            return container:GetData()
        end, tooltip)
    end

    -- A slider where the client has one; otherwise a list of the same steps.
    local function slider(key, label, tooltip, low, high, step, text, get, apply)
        local setting = register(key, VarType.Number, label, get or plain(key), apply or save(key))
        local made = Settings.CreateSlider and Settings.CreateSliderOptions and pcall(function()
            local options = Settings.CreateSliderOptions(low, high, step)
            if options.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
                options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, text)
            end
            Settings.CreateSlider(cat, setting, options, tooltip)
        end)
        if not made then
            local create = Settings.CreateDropdown or Settings.CreateDropDown
            create(cat, setting, function()
                local container = Settings.CreateControlTextContainer()
                for value = low, high, step do container:Add(value, text(value)) end
                return container:GetData()
            end, tooltip)
        end
    end

    local function button(label, caption, tooltip, onClick)
        if layout and CreateSettingsButtonInitializer then
            layout:AddInitializer(CreateSettingsButtonInitializer(label, caption, onClick, tooltip, true))
        end
    end

    local function yards(v) return ("%d yd"):format(v) end
    local function seconds(v)
        if v < 60 then return ("%d s"):format(v) end
        if v % 60 == 0 then return ("%d min"):format(v / 60) end
        return ("%d min %d s"):format(math.floor(v / 60), v % 60)
    end

    header("Window")
    checkbox("shown", "Show radar", "Show the enemy list. While it is hidden the radar also leaves your nameplate setting alone.",
        function() return not (GoblinEyeTargetWatchDB and GoblinEyeTargetWatchDB.hidden) end,
        function(value) addon.SetShown(value) end)
    dropdown("view", VarType.String, "What to list", "Which enemies get rows, and whether a click targets them.", {
        { "targets", "Enemies: players and NPCs, click to target" },
        { "players", "Enemy players only, click to target" },
        { "radar", "Display only, no click targeting" },
    }, function() return addon.CurrentView() end, function(value) addon.SetView(value) end)
    slider("scale", "Window scale", "Size of the enemy list. Applied outside combat.", 50, 150, 5,
        function(v) return ("%d%%"):format(v) end,
        nil, function(value) store("scale", value); addon.ApplyLayout() end)
    checkbox("locked", "Lock window position", "Stop the window from moving when dragged.")
    dropdown("grow", VarType.String, "Extra columns grow", "Where the second and third columns of 12 go.", {
        { "auto", "Toward the screen center" },
        { "right", "To the right" },
        { "left", "To the left" },
    }, nil, function(value) store("grow", value); addon.ApplyLayout() end)
    button("Window position", "Reset", "Move the window back to its starting place.", function() addon.ResetPosition() end)

    header("Detection")
    slider("reach", "Detection distance", "Nameplate distance the radar asks WoW for. The game can still cap it.", 20, 200, 10, yards,
        nil, function(value) addon.SetReach(value) end)
    slider("spareSlots", "Ready rows for enemies joining a fight", "Hidden rows kept ready so enemies that show up mid-fight stay clickable.", 0, 12, 1,
        function(v) return tostring(v) end, nil, function(value) addon.SetSpares(value) end)
    checkbox("autoPlates", "Turn enemy nameplates back on", "The radar only sees enemies with nameplates. If they are switched off, turn them on again outside combat.")

    header("Targeting")
    checkbox("cyclePacks", "Cycle same-named packs",
        "Click any member row to advance through matching targets with a unit reference outside combat. In combat a prepared pack button targets by exact name.",
        nil, function(value) store("cyclePacks", value); addon.RefreshNow() end)
    checkbox("exactStrip", "Exact clicks (experimental)",
        "Off by default and unreliable. Experimental row targeting uses a larger invisible nameplate area outside combat. The visible bar keeps its size. A gold outline indicates that the pointer reaches the intended enemy. Combat targeting of same-named enemies still needs in-game verification. Disabled in instances.",
        nil, function(value) store("exactStrip", value); addon.ApplyExactStrip() end)

    header("World markers")
    checkbox("plateNumbers", "Numbers above nameplates", "Show each row's number above its enemy in the world.",
        nil, function(value) store("plateNumbers", value); addon.RefreshNow() end)
    dropdown("hoverFx", VarType.String, "Hovering a row", "What appears on the enemy's nameplate while the mouse is over its row.", {
        { "full", "Brackets, ripple and arrow" },
        { "simple", "Brackets only" },
        { "off", "Nothing" },
    })

    header("Alerts")
    checkbox("alarm", "Alerts", "Banners and sounds for enemy players, bounties, rares and treasures.")
    checkbox("alertSound", "Alert sound", "Play a sound with each banner.")
    checkbox("speech", "Spoken callouts",
        "Read short alerts aloud with WoW's text-to-speech: enemy players arriving, lost contact close by, casts aimed at you, and bounty, rare and treasure markers. Follows the alert settings on this page.")
    checkbox("rares", "Rare and treasure alerts", "Banners for rares and treasures on the minimap.")
    checkbox("vanish", "Stealth warning", "Warn when a living enemy player close by suddenly drops off the radar.")
    slider("vanishRange", "Stealth warning range", "How close a vanished player must have been.", 10, 40, 5, yards)
    slider("alarmGap", "Alert again for the same player after", "Time a player must be out of view before alerting again.", 30, 600, 30, seconds)
    checkbox("pvpAlerts", "Player alerts in battlegrounds and arenas", "Off by default: big fights would alert constantly. Bounty, rare and treasure alerts are unaffected.")

    header("Grudges")
    button("Players who killed you", "Show in chat", "List the grudge list in the chat window.", function() print(addon.GrudgeSummary()) end)
    button("Grudge list", "Clear", "Forget every recorded grudge.", function()
        addon.ClearGrudges()
        print("Goblin Eye: grudge list cleared.")
    end)

    Settings.RegisterAddOnCategory(cat)
end

function addon.OpenOptions()
    build()
    if category and Settings.OpenToCategory and category.GetID and pcall(Settings.OpenToCategory, category:GetID()) then
        return
    end
    print("Goblin Eye: open Options, then AddOns, then Goblin Eye.")
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event)
    self:UnregisterEvent(event)
    build()
end)
