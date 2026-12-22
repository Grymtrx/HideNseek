-- Watches this player, and nobody else. A seeker finds hiders by clicking them. Breaking a rule, on either
-- side, gives a warning, and not stopping in time disqualifies.

local _, ns = ...
local C, Ask = ns.Config, ns.Ask

local Watch = {}
ns.Watch = Watch

local AFTER_UP = 0.2     -- a target change this soon after letting go of the mouse is still that click
local BEFORE_DOWN = 0.15 -- the mouse was on them this long before pressing: they moved, or the mouse did
local QUICK = 0.4        -- longer than this is holding the button to move the camera, not a click

local mouse = { held = false, world = false, downAt = -100, upAt = -100, over = {} }
local tagged             -- the hider this seeker clicked, and still has targeted
local unclear            -- a hider this seeker targeted with a click that might have been meant for them
local following          -- who this player is following
local breaking, breakAt  -- the rule this player is breaking, and since when
local movedAt, movedFor  -- the freeze countdown: since when, and how long
local lastSpot           -- where this player was half a second before the countdown ends

-- Not the freeze: it carries on through phase and role changes on its own terms (see freeze in place).
function Watch.Reset()
    tagged, unclear, breaking, breakAt = nil, nil, nil, nil
end

-- The rule being broken and the seconds left to stop, or nil. A freeze countdown comes first.
function Watch.Warning()
    if movedAt then
        return "moved", math.max(0, math.ceil(movedFor - (GetTime() - movedAt)))
    elseif breaking then
        return breaking, math.max(0, math.ceil(C.WARNING - (GetTime() - breakAt)))
    end
end

---------------------------------------------------------------- seekers

local function seekingNow()
    return ns.Game.Phase() == "seeking" and ns.Game.MyRole() == "S"
end

-- Only the game world counts. Raid frames, nameplates and every other window are something else.
local function overWorld()
    local foci = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
    return #foci == 0 or (#foci == 1 and foci[1] == WorldFrame)
end

local function noteMouseover()
    local guid = ns.Roster.GUID("mouseover")
    if guid and overWorld() then
        mouse.over[guid] = GetTime()
    end
    return guid
end

-- "click", "other", or "unclear" when a quick click landed but the player ran out from under it, or someone
-- else ran into it. Unclear is never a find and never an accusation.
local function judge(guid)
    local now = GetTime()
    if not mouse.world or not (mouse.held or now - mouse.upAt <= AFTER_UP) then
        return "other"
    elseif mouse.downGUID == guid or (mouse.over[guid] or -100) >= mouse.downAt - BEFORE_DOWN then
        return "click"
    elseif now - mouse.downAt <= QUICK then
        return "unclear"
    end
    return "other"
end

function Watch.MouseDown()
    mouse.held, mouse.downAt = true, GetTime()
    mouse.world = overWorld()
    mouse.downGUID = noteMouseover()
end

function Watch.MouseUp()
    mouse.held, mouse.upAt = false, GetTime()
    -- Clicking someone who's already your target doesn't change your target, so it's caught here.
    local guid = mouse.downGUID
    if guid and mouse.world and mouse.upAt - mouse.downAt <= QUICK and seekingNow()
        and guid == ns.Roster.GUID("target") and ns.Game.IsHider(guid) then
        tagged = guid
    end
end

-- Any other way of targeting a hider is caught by the rule check, which looks at the target every tick.
function Watch.TargetChanged()
    tagged, unclear = nil, nil
    if not seekingNow() then
        return
    end
    local guid = ns.Roster.GUID("target")
    if not guid or not ns.Game.IsHider(guid) then
        return
    end
    local how = judge(guid)
    if how == "click" then
        tagged = guid
    elseif how == "unclear" then
        unclear = guid
    end
end

function Watch.FocusChanged() end -- the rule check looks at the focus every tick

function Watch.StoppedFollowing()
    following = nil
end

function Watch.Following(name)
    following = nil
    name = ns.Plain(name)
    if type(name) ~= "string" then
        return
    end
    -- The game might give the first name, or both joined by a space or a dash.
    name = name:gsub("%-", " ")
    for _, guid in ipairs(ns.Roster.Guids()) do
        local full = ns.Roster.Name(guid)
        if full == name or full:match("^%S+") == name then
            following = guid
            return
        end
    end
end

---------------------------------------------------------------- hiders

-- Invisibility Potion, Lesser Invisibility Potion, Gnomish Cloaking Device, Shadowmeld.
local UNSEEN = { 11392, 3680, 4079, 20580 }

local function unseen()
    local ids, names = {}, {}
    for _, id in ipairs(UNSEEN) do
        ids[id] = true
        local name = Ask(C_Spell and C_Spell.GetSpellName, id)
        if name then
            names[name] = true
        end
    end
    for i = 1, 60 do
        local buff = Ask(C_UnitAuras and C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if type(buff) ~= "table" then
            return false
        end
        local id, name = ns.Plain(buff.spellId), ns.Plain(buff.name)
        if (id and ids[id]) or (name and names[name]) then
            return true
        end
    end
    return false
end

---------------------------------------------------------------- everyone

-- The speeds the player can move at, not how fast they're moving now, so falls and knockbacks don't count.
local function tooFast()
    local ok, _, run, _, swim = pcall(GetUnitSpeed, "player")
    if not ok then
        return false
    end
    run, swim = ns.Plain(run), ns.Plain(swim)
    local limit = C.SPEED_LIMIT
    return (type(run) == "number" and run > C.RUN_SPEED * limit + 0.01)
        or (type(swim) == "number" and swim > C.SWIM_SPEED * limit + 0.01)
end

-- An unknown position is never out of bounds.
local function outOfBounds()
    local round, distance = ns.Game.Round(), ns.Game.Distance()
    return round ~= nil and round.area ~= nil and distance ~= nil and distance > round.area.yards
end

local function isHider(unit)
    local guid = ns.Roster.GUID(unit)
    return guid ~= nil and ns.Game.IsHider(guid) and guid
end

local function brokenRule(role)
    if Ask(UnitOnTaxi, "player") then -- before mounts, because the game calls a flight path a mount too
        return "flight"
    elseif Ask(IsMounted) then
        return "mounted"
    elseif tooFast() then
        return "speed"
    elseif outOfBounds() then
        return "bounds"
    elseif role == "H" then
        if Ask(IsInInstance) then
            return "instance"
        elseif Ask(IsStealthed) then
            return "stealth"
        elseif unseen() then
            return "invisible"
        end
    else
        local target = isHider("target")
        if target and target ~= tagged and target ~= unclear then
            return "target"
        elseif isHider("focus") then
            return "focus"
        elseif following and ns.Game.IsHider(following) then
            return "follow"
        end
    end
end

---------------------------------------------------------------- freeze in place

-- Hiders once the seekers are let loose, and seekers while their screen is black.
local function frozen(phase, role)
    return (phase == "seeking" and role == "H") or (phase == "hiding" and role == "S")
end

local STILL = 0.5 -- seconds, and yards: moving less than this in the last half second is standing still

-- Kept on the round, which is saved, so a reload keeps the strikes and the spot. A new phase or role means a
-- new spot: freeze.key says which one it's for.
local function state(round, phase, role)
    round.freeze = round.freeze or { strikes = 0 }
    local freeze = round.freeze
    if freeze.key ~= phase .. role then
        freeze.key, freeze.spot = phase .. role, nil
        freeze.graceEnd = GetTime() + C.FREEZE_GRACE
        movedAt, lastSpot = nil, nil
    end
    return freeze
end

function Watch.Strikes()
    local round = ns.Game.Round()
    return round and round.freeze and round.freeze.strikes or 0
end

local function movingNow()
    local ok, current = pcall(GetUnitSpeed, "player")
    current = ok and ns.Plain(current)
    return type(current) == "number" and current > 0
end

local function here()
    local x, y = ns.Roster.Position("player")
    return x and { x = x, y = y } or true
end

local function apart(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

-- Walked off the spot: further than FREEZE_YARDS, flat. Without a position, any movement at all.
local function offSpot(freeze)
    local now = here()
    if now == true then
        return movingNow()
    elseif type(freeze.spot) ~= "table" then -- positions just came back: the spot is here
        freeze.spot = now
        return false
    end
    return apart(now, freeze.spot) > C.FREEZE_YARDS
end

-- Still moving as a countdown ends: by position if there is one, so jumping or turning in place isn't moving.
local function stillMoving()
    local now = here()
    if now == true or type(lastSpot) ~= "table" then
        return movingNow()
    end
    return apart(now, lastSpot) > STILL
end

-- A second of grace first, to stop. Then strikes one and two give a countdown to stop; still moving when it ends, or a third strike, disqualifies.
-- Returns true if this player was disqualified.
local function checkFreeze(phase, role)
    local freeze = state(ns.Game.Round(), phase, role)
    if GetTime() < (freeze.graceEnd or 0) then -- still coming to a stop: the spot is wherever they end up
        freeze.spot = nil
        return false
    elseif movedAt then
        local gone = GetTime() - movedAt
        if gone >= movedFor - STILL and not lastSpot then
            lastSpot = here()
        end
        if gone < movedFor then
            return false
        end
        movedAt = nil
        if stillMoving() then
            ns.Game.Break("moved")
            return true
        end
        freeze.spot = here() -- stopped in time: wherever they stopped is the new spot
    elseif not freeze.spot then
        freeze.spot = here()
    elseif offSpot(freeze) then
        freeze.strikes = freeze.strikes + 1
        if freeze.strikes > #C.STRIKES then
            ns.Game.Break("moved")
            return true
        end
        movedAt, movedFor, lastSpot = GetTime(), C.STRIKES[freeze.strikes], nil
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
    return false
end

local function checkPlayer(role, phase)
    if Ask(UnitIsDeadOrGhost, "player") and not Ask(UnitIsFeignDeath, "player") then
        breaking, breakAt = nil, nil
        if role == "H" then
            ns.Game.Break("died")
        end
        return
    end
    if frozen(phase, role) then
        if checkFreeze(phase, role) then
            return
        end
    else
        movedAt = nil
    end
    local rule = brokenRule(role)
    if not rule then
        breaking, breakAt = nil, nil
        return
    end
    if not breaking then
        breakAt = GetTime()
        PlaySound(SOUNDKIT.RAID_WARNING)
    end
    breaking = rule
    if GetTime() - breakAt >= C.WARNING then
        breaking, breakAt = nil, nil
        ns.Game.Break(rule)
    end
end

---------------------------------------------------------------- ten times a second

function Watch.Tick()
    local phase, role = ns.Game.Phase(), ns.Game.MyRole()
    if (role == "H" or role == "S") and (phase == "hiding" or phase == "seeking") then
        checkPlayer(role, phase)
    else
        breaking, breakAt, movedAt = nil, nil, nil
    end
    if tagged then
        if not seekingNow() or not ns.Game.IsHider(tagged) or ns.Roster.GUID("target") ~= tagged then
            tagged = nil
        elseif not breaking and ns.Roster.Within(tagged, C.FIND_YARDS) then -- no finds while warned
            ns.Game.Found(tagged)
        end
    end
end

Watch.Frame = noteMouseover -- every frame
