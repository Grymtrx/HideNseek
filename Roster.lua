-- Who is in the raid. Players are known by GUID without its "Player-" start, because names on Forever come
-- in two parts and the game isn't consistent about how it joins them.

local _, ns = ...
local Ask = ns.Ask

local Roster = {}
ns.Roster = Roster

local units, names = {}, {}
local complete = false
local me

function Roster.Short(guid)
    return type(guid) == "string" and guid:match("^Player%-(.+)$") or nil
end

function Roster.GUID(unit)
    return Roster.Short(Ask(UnitGUID, unit))
end

function Roster.Me()
    me = me or Roster.GUID("player")
    return me
end

local function readName(unit)
    local ok, first, surname = pcall(UnitName, unit)
    first, surname = ns.Plain(first), ns.Plain(surname)
    if not ok or type(first) ~= "string" or first == "" or first == UNKNOWNOBJECT then
        return nil
    end
    if type(surname) == "string" and surname ~= "" then
        return first .. " " .. surname
    end
    return first
end

function Roster.Update()
    units = {}
    local count, found = IsInRaid() and GetNumGroupMembers() or 0, 0
    for i = 1, count do
        local unit = "raid" .. i
        local guid = Roster.GUID(unit)
        if guid then
            found = found + 1
            units[guid] = unit
            names[guid] = readName(unit) or names[guid]
        end
    end
    complete = count > 0 and found == count
end

-- False while the game is still loading the raid, when a missing player means nothing.
function Roster.Complete()
    return complete
end

function Roster.Unit(guid)
    return units[guid]
end

function Roster.Guids()
    local guids = {}
    for guid in pairs(units) do
        guids[#guids + 1] = guid
    end
    table.sort(guids)
    return guids
end

local function plainName(name)
    return type(name) == "string" and name:lower():gsub("[%s%-]", "") or nil
end

-- The raid member the game says sent a message, or nil if the name fits nobody, or more than one. The game
-- may give the first name alone, or with the surname joined by a dash or a space.
function Roster.FromSender(name)
    name = plainName(name)
    if not name or name == "" then
        return nil
    end
    local match
    for guid, unit in pairs(units) do
        local ok, first, surname = pcall(UnitName, unit)
        first, surname = ok and ns.Plain(first), ok and ns.Plain(surname)
        local spellings = { first, type(first) == "string" and type(surname) == "string" and first .. surname or nil,
            Ask(GetUnitName, unit, true), names[guid] }
        for _, spelling in pairs(spellings) do
            if plainName(spelling) == name then
                if match and match ~= guid then
                    return nil
                end
                match = guid
            end
        end
    end
    return match
end

-- The name the ignore list wants, as the game writes it, or nil.
function Roster.IgnoreName(guid)
    local unit = units[guid]
    local name = unit and Ask(GetUnitName, unit, true)
    return type(name) == "string" and name ~= "" and name ~= UNKNOWNOBJECT and name or nil
end

function Roster.Name(guid)
    return names[guid] or "Someone"
end

function Roster.Online(guid)
    local unit = units[guid]
    return unit ~= nil and Ask(UnitIsConnected, unit) ~= false
end

-- False when the game can't see them: too far away, or on another layer.
function Roster.Nearby(guid)
    local unit = units[guid]
    return unit ~= nil and Ask(UnitIsVisible, unit) ~= false
end

function Roster.IsLeader(guid)
    local unit = units[guid]
    return unit ~= nil and Ask(UnitIsGroupLeader, unit) == true
end

-- The raid leader or an assistant.
function Roster.CanLead(guid)
    local unit = units[guid]
    return unit ~= nil and (Ask(UnitIsGroupLeader, unit) == true or Ask(UnitIsGroupAssistant, unit) == true)
end

local function position(unit)
    local ok, y, x, _, map = pcall(UnitPosition, unit)
    if ok then
        return ns.Plain(x), ns.Plain(y), ns.Plain(map)
    end
end

-- x, y and map for a unit, or nil when the game won't say.
function Roster.Position(unit)
    local x, y, map = position(unit)
    if x and y then
        return x, y, map
    end
end

-- Yards from this player to a raid member: math.huge on another map, nil if either position is unknown.
function Roster.Distance(guid)
    local unit = units[guid]
    if not unit then
        return nil
    end
    local x1, y1, map1 = position("player")
    local x2, y2, map2 = position(unit)
    if not (x1 and y1 and x2 and y2) then
        return nil
    elseif map1 ~= map2 then
        return math.huge
    end
    return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2)
end

function Roster.Within(guid, yards)
    local unit = units[guid]
    if not unit then
        return false
    end
    local x1, y1, map1 = position("player")
    local x2, y2, map2 = position(unit)
    if x1 and y1 and x2 and y2 then
        return map1 == map2 and (x1 - x2) ^ 2 + (y1 - y2) ^ 2 <= yards * yards
    end
    -- Positions are hidden, so use the game's duel range: 8 to 10 yards, but better than no finds at
    -- all. It isn't allowed in combat.
    if InCombatLockdown() then
        return false
    end
    local near = Ask(CheckInteractDistance, unit, 3)
    return near == true or near == 1
end
