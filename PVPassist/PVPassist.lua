SLASH_PVPASSIST1 = "/pvpassist"

SlashCmdList.PVPASSIST = function()
    local version, build, _, interface = GetBuildInfo()
    print(("PvP Assist loaded. WoW %s (build %s, interface %d)."):format(version, build, interface))
end
