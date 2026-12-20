-- Addon messages to the raid. The game limits them to a burst of ten and then one a second, so messages
-- queue here, and important ones go first.

local _, ns = ...
local C = ns.Config

local Net = {}
ns.Net = Net

Net.PREFIX = "HideNseek"

local BURST = 8 -- under the game's ten, to leave room
local TRIES = 5
local BACK_OFF = 1

local queue = {}
local tokens, filledAt = BURST, 0
local waitUntil = 0

-- key: a newer message with the same key replaces one that hasn't gone yet.
function Net.Send(key, urgent, kind, roundId, ...)
    local text = table.concat({ kind, C.PROTOCOL, roundId, ns.Roster.Me(), ... }, ";")
    for _, item in ipairs(queue) do
        if item.key == key then
            item.text = text
            return Net.Flush()
        end
    end
    local at = #queue + 1
    if urgent then
        at = 1
        while queue[at] and queue[at].urgent do
            at = at + 1
        end
    end
    table.insert(queue, at, { key = key, urgent = urgent, text = text, tries = 0 })
    Net.Flush()
end

-- Forgets queued messages whose key starts with this.
function Net.Drop(start)
    for i = #queue, 1, -1 do
        if queue[i].key:sub(1, #start) == start then
            table.remove(queue, i)
        end
    end
end

function Net.Flush()
    local now = GetTime()
    tokens = math.min(BURST, tokens + (now - filledAt))
    filledAt = now
    if not IsInRaid() then
        queue = {}
        return
    end
    while queue[1] and tokens >= 1 and now >= waitUntil do
        local item = queue[1]
        local ok, result = pcall(C_ChatInfo.SendAddonMessage, Net.PREFIX, item.text, "RAID")
        tokens = tokens - 1
        if ok and (result == nil or result == true or result == 0) then
            table.remove(queue, 1)
        else -- sent too fast, or the game is blocking addon messages for now
            item.tries = item.tries + 1
            waitUntil = now + BACK_OFF
            if item.tries >= TRIES then
                table.remove(queue, 1)
            end
        end
    end
end

-- Returns kind, protocol, round ID, sender, and a list of the rest.
function Net.Read(text)
    local fields = {}
    for field in (text .. ";"):gmatch("([^;]*);") do
        fields[#fields + 1] = field
    end
    local kind, protocol, roundId, sender = fields[1], tonumber(fields[2]), fields[3], fields[4]
    if not (kind and protocol and roundId and sender) then
        return nil
    end
    return kind, protocol, roundId, sender, { select(5, unpack(fields)) }
end

-- Splits a list into pieces that fit in one message.
function Net.Pieces(items, size)
    local pieces, piece = {}, ""
    for _, item in ipairs(items) do
        if piece ~= "" and #piece + 1 + #item > size then
            pieces[#pieces + 1] = piece
            piece = ""
        end
        piece = piece == "" and item or piece .. "," .. item
    end
    pieces[#pieces + 1] = piece
    return pieces
end
