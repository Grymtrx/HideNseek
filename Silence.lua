-- Keeps disqualified players on this player's ignore list until the round is over.
--
-- The ignore list is the player's own, kept by the server. So every name added is written down first, and only
-- those names are ever taken off: never someone the player had ignored themselves. Whatever ends the round (time,
-- a stop, an undo, a crash, turning the addon off), the next check takes the names back off.
--
-- The server changes the list a moment after it's asked to, so nothing here waits to see a change land. A name
-- stays written down until it's been taken off again, even if adding it seemed not to work.

local _, ns = ...
local Ask = ns.Ask

local Silence = {}
ns.Silence = Silence

local db

function Silence.Load(saved)
    db = saved
end

local function call(name, ...)
    local fn = C_FriendList and C_FriendList[name] or _G[name]
    return Ask(fn, ...)
end

-- Only asked before adding: someone already on the list was put there by the player.
local function ignored(name)
    return call("IsIgnored", name) == true
end

-- wanted: a set of names, { [name] = true }, to have ignored right now.
function Silence.Sync(wanted)
    local mine = db.ignored or {}
    for name in pairs(mine) do
        if not wanted[name] then
            call("DelIgnore", name) -- the list may not show it yet, so don't ask first
            mine[name] = nil
        end
    end
    for name in pairs(wanted) do
        if not mine[name] and not ignored(name) then
            mine[name] = true -- written down before adding, in case the game closes in between
            call("AddIgnore", name)
        end
    end
    db.ignored = next(mine) and mine or nil
end
