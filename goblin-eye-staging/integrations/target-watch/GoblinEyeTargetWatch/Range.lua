local _, addon = ...
local playerBook = Enum.SpellBookSpellBank.Player
local probes = {}

function addon.RefreshRangeProbes()
    probes = {}
    local seenSpells = {}
    for skill = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local line = C_SpellBook.GetSpellBookSkillLineInfo(skill)
        if line then
            for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                local item = C_SpellBook.GetSpellBookItemInfo(slot, playerBook)
                if item and item.itemType == Enum.SpellBookItemType.Spell and item.spellID
                    and not item.isPassive and not item.isOffSpec and not seenSpells[item.spellID]
                    and C_SpellBook.IsSpellBookItemHarmful(slot, playerBook)
                    and not C_SpellBook.IsSpellBookItemLowRank(slot, playerBook) then
                    seenSpells[item.spellID] = true
                    local info = C_Spell.GetSpellInfo(item.spellID)
                    if info and info.minRange == 0 and info.maxRange and info.maxRange > 0 then
                        probes[#probes + 1] = { yards = info.maxRange, slot = slot }
                    end
                end
            end
        end
    end
end

-- Returns label, lower, upper.
function addon.UnitRangeLabel(unit)
    local lower, upper, conflict
    for _, probe in ipairs(probes) do
        local answer = C_SpellBook.IsSpellBookItemInRange(probe.slot, playerBook, unit)
        if not issecretvalue(answer) then
            if answer == true then
                upper = math.min(upper or probe.yards, probe.yards)
            elseif answer == false then
                lower = math.max(lower or probe.yards, probe.yards)
            end
        end
        if lower and upper and lower >= upper then
            conflict = true
            break
        end
    end

    if conflict then
        return "Range unknown"
    elseif lower and upper then
        return ("~%g–%g yd"):format(lower, upper), lower, upper
    elseif upper then
        return ("≤ %g yd"):format(upper), nil, upper
    elseif lower then
        return ("> %g yd"):format(lower), lower, nil
    end
    return "Range unknown"
end
