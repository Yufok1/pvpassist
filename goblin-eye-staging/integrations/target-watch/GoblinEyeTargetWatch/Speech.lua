local _, addon = ...

-- Spoken callouts through WoW's own text-to-speech. Opt-in, short phrases.
-- A callout never cuts in on one of equal or higher priority; a higher one
-- (an urgent cast warning) stops the current phrase and speaks at once. A
-- new cast warning also replaces an older one: the newest cast is the threat.
addon.SpeechPriority = { marker = 1, arrival = 1, lost = 2, cast = 3 }

local speaking -- { priority, untilTime } while a phrase is playing

local function number(value)
    return not issecretvalue(value) and type(value) == "number" and value or nil
end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return number(value) end
end

-- The voice chosen in WoW's text-to-speech settings, else the first voice.
local function voice()
    local settings = C_TTSSettings
    local kind = Enum and Enum.TtsVoiceType and Enum.TtsVoiceType.Standard
    local id = settings and kind and call(settings.GetVoiceOptionID, kind)
    if id then return id end
    local ok, voices = pcall(C_VoiceChat.GetTtsVoices)
    if ok and not issecretvalue(voices) and type(voices) == "table" and type(voices[1]) == "table" then
        return number(voices[1].voiceID)
    end
end

-- Returns true when the phrase was handed to WoW.
function addon.Speak(text, priority)
    if not addon.Get("speech") or type(text) ~= "string" or text == "" then return false end
    if not (C_VoiceChat and C_VoiceChat.SpeakText) then return false end
    local db = GoblinEyeTargetWatchDB
    if db and db.alarm == false then return false end
    priority = priority or 1
    local now = GetTime()
    if speaking and now < speaking.untilTime then
        local urgent = addon.SpeechPriority.cast
        if priority < speaking.priority or (priority == speaking.priority and priority < urgent) then
            return false
        end
        if C_VoiceChat.StopSpeakingText then pcall(C_VoiceChat.StopSpeakingText) end
    end
    local id = voice()
    if not id then return false end
    local settings = C_TTSSettings
    local rate = settings and call(settings.GetSpeechRate) or 0
    local volume = settings and call(settings.GetSpeechVolume) or 100
    if not pcall(C_VoiceChat.SpeakText, id, text, rate, volume, false) then return false end
    -- WoW reports the end of playback; the estimate covers a missing report.
    speaking = { priority = priority, untilTime = now + 1 + #text * 0.08 }
    return true
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "VOICE_CHAT_TTS_PLAYBACK_FINISHED", "VOICE_CHAT_TTS_PLAYBACK_FAILED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function() speaking = nil end)
