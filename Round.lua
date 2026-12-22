-- One round: who is on which team, finds, and who won. No game calls here, so the tests can run many copies
-- against each other.
--
-- There's no referee. Each player has a role and a number (rev) that goes up with every change, and the
-- highest number wins everywhere. A player's own addon makes the changes for that player.
--
-- Roles: "H" hider, "S" seeker, "X" sitting out, "D" disqualified for cheating.

local _, ns = ...
local C = ns.Config

local Round = {}
ns.Round = Round

function Round.New(id, starter)
    return { id = id, starter = starter, players = {}, claims = {} }
end

-- "ready" before it starts, then "hiding", "seeking", "settling" (time's up, late messages landing), "over".
function Round.Phase(r, now)
    if r.result then
        return "over"
    elseif not r.start then
        return "ready"
    end
    local age = now - r.start
    if age < C.HIDE_TIME then
        return "hiding"
    elseif age < C.HIDE_TIME + C.SEEK_TIME then
        return "seeking"
    end
    return "settling"
end

-- Seconds left in the phase it's in.
function Round.Left(r, now)
    local phase = Round.Phase(r, now)
    if phase == "hiding" then
        return r.start + C.HIDE_TIME - now
    elseif phase == "seeking" then
        return r.start + C.HIDE_TIME + C.SEEK_TIME - now
    end
    return 0
end

function Round.Is(r, guid, role)
    local player = r.players[guid]
    return player ~= nil and not player.gone and player.role == role
end

function Round.Count(r)
    local hiders, seekers = 0, 0
    for guid in pairs(r.players) do
        if Round.Is(r, guid, "H") then
            hiders = hiders + 1
        elseif Round.Is(r, guid, "S") then
            seekers = seekers + 1
        end
    end
    return hiders, seekers
end

-- Deals everyone who isn't sitting out into random teams, always with at least one of each.
-- Returns false if there aren't two people to deal.
function Round.Shuffle(players)
    local guids = {}
    for guid, player in pairs(players) do
        if player.role ~= "X" then
            guids[#guids + 1] = guid
        end
    end
    if #guids < 2 then
        return false
    end
    table.sort(guids)
    for i = #guids, 2, -1 do
        local j = math.random(i)
        guids[i], guids[j] = guids[j], guids[i]
    end
    local seekers = math.floor(#guids * C.SEEKER_SHARE + 0.5)
    seekers = math.max(1, math.min(#guids - 1, seekers))
    for i, guid in ipairs(guids) do
        players[guid].role = i <= seekers and "S" or "H"
    end
    return true
end

-- Takes news about a player. Returns true if it changed anything. own is true when the news came from that
-- player: two addons can reach the same number for different reasons, and then theirs is the right one.
function Round.Merge(r, guid, role, rev, reason, by, own)
    local player = r.players[guid]
    if not player then
        return false
    end
    if rev > player.rev then
        if role == "D" and player.role ~= "D" then
            player.was = player.role -- for an undo
        end
        player.role, player.rev, player.reason, player.by = role, rev, reason, by
        r.claims[guid] = nil
        return true
    elseif own and rev == player.rev then
        player.role, player.reason, player.by = role, reason, by
    end
    return false
end

-- A seeker says they found a hider. Returns true if the claim is good. Of several, the earliest counts.
-- Someone found a moment ago can already find: their own word that they're a seeker may not be here yet.
function Round.Claim(r, hider, rev, by, sent, now)
    local from = r.start and r.start + C.HIDE_TIME
    if not (Round.Is(r, by, "S") or r.claims[by]) then
        return false
    elseif not from or sent < from or sent >= from + C.SEEK_TIME then
        return false
    elseif not Round.Is(r, hider, "H") or rev < r.players[hider].rev then
        return false
    end
    local claim = r.claims[hider]
    if not claim or rev > claim.rev then
        r.claims[hider] = { rev = rev, by = by, sent = sent, due = now + C.CLAIM_WAIT }
    elseif rev == claim.rev and (sent < claim.sent or (sent == claim.sent and by < claim.by)) then
        claim.by, claim.sent = by, sent
    end
    return true
end

-- Claims the hider's own addon never answered. The caller merges them.
function Round.DueClaims(r, now)
    local due = {}
    for hider, claim in pairs(r.claims) do
        if now >= claim.due then
            due[#due + 1] = { hider = hider, rev = claim.rev, by = claim.by }
        end
    end
    for _, claim in ipairs(due) do
        r.claims[claim.hider] = nil
    end
    return due
end

-- Ends the round if it's over. Returns who won the first time it is, then nil.
function Round.Finish(r, now)
    if r.result or not r.start then
        return nil
    end
    local hiders, seekers = Round.Count(r)
    if hiders == 0 and r.assumedAt and now < r.assumedAt + C.CLAIM_WAIT then
        return nil -- the last find was never answered: give a late refusal time to land
    elseif hiders == 0 then
        r.result = "seekers"
    elseif seekers == 0 then
        r.result = "hiders" -- the last seeker cheated or left: whoever is still hidden wins
    elseif now >= r.start + C.HIDE_TIME + C.SEEK_TIME + C.SETTLE then
        r.result = "hiders"
    end
    return r.result
end

-- GUIDs in a fixed order, so every addon lists and splits them the same way.
function Round.Guids(r, role)
    local guids = {}
    for guid in pairs(r.players) do
        if not role or Round.Is(r, guid, role) then
            guids[#guids + 1] = guid
        end
    end
    table.sort(guids)
    return guids
end
