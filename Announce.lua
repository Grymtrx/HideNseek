-- Tells everyone what happened. One addon (the speaker) posts it to chat. Every addon also shows it on its
-- own screen if no raid warning with the same words turns up, so nobody misses it or sees it twice.

local _, ns = ...

local Announce = {}
ns.Announce = Announce

local LIMIT = 250 -- characters in a chat message; the game allows 255
local WAIT = 1    -- seconds to wait for the raid warning

local pending = {}

local CHEATS = {
    mounted = "got on a mount",
    flight = "took a flight path",
    instance = "went into an instance",
    stealth = "used stealth",
    invisible = "went invisible",
    speed = "went too fast",
    target = "targeted a hider without clicking them",
    focus = "set a hider as focus",
    follow = "followed a hider",
}

function Announce.IsCheat(reason)
    return CHEATS[reason] ~= nil
end

-- What a change to a player sounds like, or nil for one nobody needs to hear about.
function Announce.Change(name, reason, byName, role)
    if CHEATS[reason] then
        return name .. " cheated (" .. CHEATS[reason] .. ") and is disqualified!"
    elseif reason == "found" then
        return name .. " has been found by " .. byName .. "!"
    elseif reason == "left" then
        return name .. " logged out or turned off HideNseek, and is now a seeker."
    elseif reason == "died" then
        return name .. " died and is now a seeker."
    elseif reason == "undo" then
        return name .. (role == "S" and " is a seeker again." or " is a hider again.")
    end
end

local CAUGHT = {
    target = "%s cheated: targeted %s without clicking them!",
    focus = "%s cheated: set %s as focus without clicking them!",
    follow = "%s cheated: used /follow on %s!",
}

function Announce.Caught(name, kind, hiderName)
    return CAUGHT[kind] and CAUGHT[kind]:format(name, hiderName)
end

local function post(text)
    local locked = C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    if not IsInRaid() or (issecretvalue and issecretvalue(locked)) or locked then
        return
    end
    local channel = ns.Roster.CanLead(ns.Roster.Me()) and "RAID_WARNING" or "RAID"
    pcall(C_ChatInfo.SendChatMessage, text, channel)
end

function Announce.Say(text, speaker)
    pending[#pending + 1] = { text = text, at = GetTime() + WAIT }
    if speaker then
        post(text)
    end
end

-- Names after a heading, over as many messages as it takes.
function Announce.List(heading, names, speaker)
    local line = heading
    for i, name in ipairs(names) do
        local more = (i == 1 and " " or ", ") .. name
        if #line + #more > LIMIT then
            Announce.Say(line .. ",", speaker)
            line, more = "", name
        end
        line = line .. more
    end
    Announce.Say(line, speaker)
end

function Announce.HeardWarning(text)
    text = ns.Plain(text)
    for i, notice in ipairs(pending) do
        if notice.text == text then
            table.remove(pending, i)
            return
        end
    end
end

function Announce.Tick()
    while pending[1] and GetTime() >= pending[1].at do
        local text = table.remove(pending, 1).text
        RaidNotice_AddMessage(RaidWarningFrame, text, ChatTypeInfo["RAID_WARNING"])
        PlaySound(SOUNDKIT.RAID_WARNING)
        ns.Print(text)
    end
end
