-- Every time (in seconds) and distance (in yards). Everyone in the raid needs the same numbers, so raise
-- PROTOCOL when you change one: the ready check then shows people with a different copy as "old version".

local _, ns = ...

ns.Config = {
    PROTOCOL = 6,

    HIDE_TIME = 30,
    SEEK_TIME = 300,
    FIND_YARDS = 5,
    FIND_SLACK = 3,       -- a found hider refuses a find from further than FIND_YARDS + this (for lag)
    SEEKER_SHARE = 2 / 5, -- random teams: two seekers and three hiders in every five
    VOLUME = 0.3,         -- music and effects sliders during a round, 0 to 1
    MUSIC_FADE = 2,       -- fading out, and then the same again fading in
    FINAL_TIME = 30,      -- the music changes when this much is left

    WARNING = 5,          -- a player has this long to stop breaking a rule
    RUN_SPEED = 7,        -- normal running, in yards a second
    SWIM_SPEED = 4.722,   -- normal swimming
    SPEED_LIMIT = 1.15,   -- more than 15% faster than either is a rule broken
    FREEZE_YARDS = 2,     -- frozen players may drift this far from their spot
    STRIKES = { 5, 3 },   -- seconds to stop after the first and second strike; the third disqualifies
    FREEZE_GRACE = 1,     -- seconds to come to a stop once frozen, before strikes start
    FREEZE_SHOW = 3,      -- how long FREEZE IN PLACE stays up
    HOT_TIME = 60,        -- hot or cold glows for seekers when this much is left
    HOT_FAR = 100,        -- all blue at this many yards from the nearest hider, or more
    HOT_NEAR = 20,        -- all red at this many, or fewer
    MIN_BOUNDARY = 20,    -- the smallest play area, in yards from the waypoint
    EDGE = 0.9,           -- the scoreboard's distance turns red past this share of the boundary
    HIDER_AWAY = 60,      -- a hider who logs out has this long to come back
    SEEKER_QUIET = 30,    -- a seeker's addon silent this long is announced

    BEAT = 10,            -- how often each player's addon says what they are
    CLAIM_WAIT = 3,       -- how long a found hider's addon has to answer
    SETTLE = 5,           -- after 0:00, how long to wait for late messages
    NO_ADDON = 3,         -- no answer to a ready check in this long means no addon
}

-- Some answers are hidden from addons ("secret values"), and even comparing one is an error.
function ns.Plain(value)
    if issecretvalue and issecretvalue(value) then
        return nil
    end
    return value
end

-- Calls a game function that might be missing, refuse, or hide its answer. All of those give nil.
function ns.Ask(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, value = pcall(fn, ...)
    if ok then
        return ns.Plain(value)
    end
end

function ns.Print(text)
    print("|cffffd100HideNseek:|r " .. text)
end
