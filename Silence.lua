-- Keeps disqualified players on this player's ignore list until the round is over.
--
-- The ignore list is the player's own, kept by the server. So every name added is written down first, and only
-- those names are ever taken off: never someone the player had ignored themselves. Whatever ends the round (time,
-- a stop, an undo, a crash, turning the addon off), the next check takes the names back off.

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

local function ignored(name)
    return call("IsIgnored", name) == true
end

-- wanted: a set of names, { [name] = true }, to have ignored right now.
function Silence.Sync(wanted)
    local mine = db.ignored or {}
    for name in pairs(mine) do
        if not wanted[name] then
            if ignored(name) then
                call("DelIgnore", name)
            end
            mine[name] = nil
        end
    end
    for name in pairs(wanted) do
        if not mine[name] and not ignored(name) then
            mine[name] = true -- written down before adding, in case the game closes in between
            call("AddIgnore", name)
            if not ignored(name) then
                mine[name] = nil -- the list is full, or the game said no
            end
        end
    end
    db.ignored = next(mine) and mine or nil
end
