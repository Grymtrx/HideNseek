-- Runs the round on this player's addon: the ready check, messages in and out, and the clock.
--
-- Messages, after the kind, protocol, round ID and sender:
--   OPEN                              a ready check has been opened
--   TEAM   start;send;area;hot;part;parts;list  who is on which team. start is 0 until hiding begins.
--                                     area is map/x/y/yards for the play area, or -. hot is 1 for hot or cold
--   READY  state                      wait, ready, combat, target or off
--   STATUS role;rev;reason;by         what I am, when it changes and every few seconds
--   CLAIM  hider;rev;sent             I found this hider
--   FORCE  player;role;rev;reason;by  a change for someone who can't make it: they're gone, or it's an undo
--   STOP                              the round is cancelled
--   NEED                              I just got here. What's going on?
--   AREA   map/x/y/yards              the waypoint a leader just dropped (round ID is -)

local _, ns = ...
local C, Round, Net, Roster, Announce = ns.Config, ns.Round, ns.Net, ns.Roster, ns.Announce

local Game = {}
ns.Game = Game

Game.setup = {} -- roles the leader picked for the next round. With no seekers in it, teams are random

local GONE_AFTER = 5  -- out of the raid this long means they left, not that the game is still loading
local LIMIT = 245     -- characters in one addon message: room to spare under the game's 255
local BELIEVE_GONE = 25 -- believe "they logged out" only if they've been quiet this long for us too

local db
local r              -- the round: a ready check, one being played, or one just finished
local ready = false  -- this player clicked Ready
local nextBeat = 0
local lastTick
local gone = {}      -- players missing from the raid, and since when
local outSince       -- when this player was last seen outside a raid
local lastClaim = {}
local lastNeed, lastTeam = -100, -100
local teamSend, teamDirty, parts = 0, nil, nil
local lastPhase
local notMine        -- a round we joined the raid too late for
local raidArea       -- the waypoint a leader last dropped, for everyone to walk to before a round
local areaCount, lastArea = 0, -100
local seen = {}      -- raid members who already know about this player's waypoint
local loadedAt = 0
local shareArea      -- defined with the play area, below

local function now()
    return GetServerTime()
end

---------------------------------------------------------------- questions others ask

function Game.Round() return r end
function Game.On() return db.on == true end
function Game.Now() return now() end

function Game.Phase()
    return r and Round.Phase(r, now())
end

function Game.MyRole()
    local mine = r and r.players[Roster.Me()]
    return mine and not mine.gone and mine.role or nil
end

function Game.IsHider(guid)
    return r ~= nil and Round.Is(r, guid, "H")
end

function Game.Starter()
    return r ~= nil and r.starter == Roster.Me()
end

local function playing()
    local phase = Game.Phase()
    return phase == "hiding" or phase == "seeking" or phase == "settling"
end
Game.Playing = playing

local function quietFor(guid)
    if guid == Roster.Me() then
        return 0
    end
    return now() - ((r.heard and r.heard[guid]) or now())
end

-- The one addon that posts to chat and decides for players who are gone: the raid leader, or else an
-- assistant, or else anyone. Every addon works this out the same way, so it passes on by itself.
function Game.Speaker()
    local best, bestRank
    for _, guid in ipairs(Round.Guids(r)) do
        local player = r.players[guid]
        local here = guid == Roster.Me() or (Roster.Online(guid) and quietFor(guid) < BELIEVE_GONE)
        if here and not player.gone and player.role ~= "X" and player.role ~= "D" then
            local rank = Roster.IsLeader(guid) and 1 or Roster.CanLead(guid) and 2 or 3
            if not bestRank or rank < bestRank then
                best, bestRank = guid, rank
            end
        end
    end
    return best
end

local function speaking()
    return Game.Speaker() == Roster.Me()
end

---------------------------------------------------------------- sending

local function areaText(a)
    return a and ("%s/%.1f/%.1f/%d"):format(tostring(a.map), a.x, a.y, a.yards) or "-"
end

local function readArea(text)
    local map, x, y, yards = (text or ""):match("^([^/]*)/([^/]*)/([^/]*)/([^/]*)$")
    x, y, yards = tonumber(x), tonumber(y), tonumber(yards)
    if x and y and yards then
        return { map = tonumber(map) or (map ~= "nil" and map or nil), x = x, y = y, yards = yards }
    end
end

local function sendTeam(urgent)
    local list = {}
    for _, guid in ipairs(Round.Guids(r)) do
        local player = r.players[guid]
        list[#list + 1] = (player.gone and "X" or player.role) .. player.rev .. ":" .. guid
    end
    teamSend = teamSend + 1
    Net.Drop("TEAM")
    -- Everything but the list, with two digits each for the piece numbers, sets how much list fits.
    local area, hot = areaText(r.area), r.hot and 1 or 0
    local header = table.concat({ "TEAM", C.PROTOCOL, r.id, Roster.Me(), r.start or 0, teamSend, area, hot, 99, 99, "" },
        ";")
    local pieces = Net.Pieces(list, LIMIT - #header)
    for i, piece in ipairs(pieces) do
        Net.Send("TEAM" .. i, urgent, "TEAM", r.id, r.start or 0, teamSend, area, hot, i, #pieces, piece)
    end
end

local function sendStatus(urgent)
    local mine = r.players[Roster.Me()]
    if mine and mine.role ~= "X" and not mine.gone then
        Net.Send("STATUS", urgent, "STATUS", r.id, mine.role, mine.rev, mine.reason or "", mine.by or "")
    end
    nextBeat = now() + C.BEAT
end

local function sendForce(guid)
    local player = r.players[guid]
    Net.Send("FORCE" .. guid, true, "FORCE", r.id, guid, player.role, player.rev, player.reason or "", player.by or "")
end

local function myState()
    if not db.on then
        return "off"
    elseif InCombatLockdown() then
        return "combat"
    elseif ns.Ask(UnitExists, "target") or ns.Ask(UnitExists, "focus") then
        return "target" -- nobody starts with a hider already picked out
    elseif r and r.area and (Game.Distance() or 0) > r.area.yards then
        return "bounds"
    end
    return ready and "ready" or "wait"
end

local function sendReady()
    if Game.Phase() ~= "ready" then
        return
    end
    local state = myState()
    if r.ready[Roster.Me()] ~= state then
        r.ready[Roster.Me()] = state
        Net.Send("READY", false, "READY", r.id, state)
    end
end

local function askWhatsGoingOn(roundId)
    -- Also with the addon off: they still need the waypoint.
    if (not roundId or roundId ~= notMine) and IsInRaid() and GetTime() - lastNeed > 10 then
        lastNeed = GetTime()
        Net.Send("NEED", false, "NEED", r and r.id or "-")
    end
end

---------------------------------------------------------------- changes

local function say(text)
    if text then
        Announce.Say(text, speaking())
    end
end

local function hearEveryone()
    r.heard = {}
    for guid in pairs(r.players) do
        r.heard[guid] = now()
    end
end

local function change(guid, role, rev, reason, by, own)
    if not Round.Merge(r, guid, role, rev, reason, by, own) then
        return false
    end
    if guid == Roster.Me() then
        ns.Watch.Reset()
        sendStatus(true)
    end
    say(Announce.Change(Roster.Name(guid), reason, Roster.Name(by), role))
    if reason == "found" then
        ns.Sound.Play("found")
    elseif Announce.IsCheat(reason) then
        ns.Sound.Play("cheat")
    end
    return true
end

local function changeMe(role, reason, by)
    local mine = r.players[Roster.Me()]
    change(Roster.Me(), role, mine.rev + 1, reason, by, true)
end

-- A disqualified player can't stop or undo. Their messages may not even reach everyone (ignoring can block them).
local function disqualified(guid)
    return r ~= nil and Round.Is(r, guid, "D")
end

-- Out of the round, for whatever reason. Nothing stays hidden.
local function drop()
    r, db.round, ready, lastPhase, parts = nil, nil, false, nil, nil
    ns.Watch.Reset()
    ns.Blackout.Hide()
    ns.Hide.Restore()
    ns.Sound.Quiet()
end

local function begin(start)
    r.start = start
    r.claims, r.quiet, r.parts = {}, {}, nil
    hearEveryone()
    gone, lastClaim, lastPhase = {}, {}, nil
    nextBeat = now() + math.random(1, C.BEAT) -- spread out, so forty players don't all send at once
    db.round = r
end

local function finish(result)
    r.result = result
    r.winners = Round.Guids(r, "H")
    db.round = nil
    ns.Watch.Reset()
    ns.Blackout.Hide()
    ns.Hide.Restore()
    ns.Sound.Finish(result ~= "stopped")
    if result == "seekers" then
        say("Every hider has been found. The seekers win!")
    elseif result == "hiders" then
        local names = {}
        for _, guid in ipairs(r.winners) do
            names[#names + 1] = Roster.Name(guid)
        end
        local _, seekers = Round.Count(r)
        local heading = (seekers == 0 and "No seekers left! The winning " or "Time's up! The winning ")
            .. (#names == 1 and "hider:" or "hiders:")
        Announce.List(heading, names, speaking())
    else
        say("Hide and seek was stopped.")
    end
end

---------------------------------------------------------------- what this player does

-- Returns nothing, or why it can't.
function Game.Open()
    Roster.Update()
    if not db.on then
        return "turn HideNseek on first"
    elseif not IsInRaid() then
        return "you need to be in a raid"
    elseif not Roster.CanLead(Roster.Me()) then
        return "only the raid leader and assistants can start a round"
    elseif IsInInstance() then
        return "rounds only work out in the world"
    elseif playing() or Game.Phase() == "ready" then
        return "a round is already running"
    elseif not Roster.Complete() then
        return "the raid is still loading, try again in a moment"
    end
    local fresh = Round.New(Roster.Me() .. "-" .. now(), Roster.Me())
    for _, guid in ipairs(Roster.Guids()) do
        fresh.players[guid] = { role = Roster.Online(guid) and Game.setup[guid] or "H", rev = 0 }
        if not Roster.Online(guid) then
            fresh.players[guid].role = "X"
        end
    end
    local hiders, seekers = Round.Count(fresh)
    if hiders + seekers < 2 then
        return "you need at least two people to play"
    elseif seekers == 0 then
        Round.Shuffle(fresh.players)
    elseif hiders == 0 then
        return "somebody has to hide"
    end
    fresh.hot = Game.HotCold()
    local area = db.area
    if area and area.x and area.yards then
        fresh.area = { map = area.map, x = area.x, y = area.y, yards = area.yards }
    end
    r = fresh
    if r.area then
        shareArea() -- everyone's box shows the waypoint this round will use
    end
    r.ready, r.openedAt = {}, now()
    ready = false
    Net.Send("OPEN", true, "OPEN", r.id)
    sendTeam(true)
    sendReady()
end

local NEXT_ROLE = { H = "S", S = "X", X = "H" }

-- Clicking a name: hider, seeker, sitting out, and round again.
function Game.Cycle(guid)
    if Game.Phase() == "ready" then
        if Game.Starter() and r.players[guid] then
            r.players[guid].role = NEXT_ROLE[r.players[guid].role]
            Game.setup[guid] = r.players[guid].role
            teamDirty = GetTime()
        end
    elseif not playing() then
        Game.setup[guid] = NEXT_ROLE[Game.setup[guid] or "H"]
    end
end

-- New random teams. Before the ready check this fills in the list, so the leader can look and change it.
-- Returns nothing, or why it can't.
function Game.Shuffle()
    local players
    if Game.Phase() == "ready" then
        if not Game.Starter() then
            return "only the person who opened the ready check can shuffle"
        end
        players = r.players
        teamDirty = GetTime()
    else
        players = {}
        for _, guid in ipairs(Roster.Guids()) do
            players[guid] = { role = Roster.Online(guid) and Game.setup[guid] or "H" }
            if not Roster.Online(guid) then
                players[guid].role = "X"
            end
        end
    end
    if not Round.Shuffle(players) then
        return "you need at least two people to play"
    end
    if Game.Phase() ~= "ready" then
        for guid, player in pairs(players) do
            if Roster.Online(guid) then
                Game.setup[guid] = player.role
            end
        end
    end
end

-- Returns nothing, or why it can't start yet.
function Game.Ready()
    if Game.Phase() ~= "ready" then
        return
    end
    ready = true
    if not db.on then
        Game.SetOn(true)
    end
    sendReady()
    local waiting = Game.WaitingOn()
    if waiting == "bounds" then
        return "get inside the boundary first. You'll be ready as soon as you are"
    elseif waiting == "focus" then
        return "clear your focus first (type /clearfocus). You'll be ready as soon as you do"
    elseif waiting then
        return "clear your target first (press Escape). You'll be ready as soon as you do"
    end
end

-- Clicked Ready, but still has a "target" or a "focus" (Escape doesn't clear a focus), or is outside the
-- boundary ("bounds"). Or nil.
function Game.WaitingOn()
    if Game.Phase() ~= "ready" or not ready then
        return nil
    end
    local state = myState()
    if state == "target" then
        return ns.Ask(UnitExists, "target") and "target" or "focus"
    elseif state == "bounds" then
        return "bounds"
    end
end

function Game.SetOn(on)
    if on == Game.On() then
        return
    end
    if on then
        ns.Hide.Save()
        db.on = true
        if Game.Phase() == "ready" then
            sendReady()
        else
            askWhatsGoingOn()
        end
    else
        db.on = nil
        ready = false
        if Game.Phase() == "ready" then
            sendReady()
        else
            drop()
        end
        ns.Hide.Restore()
    end
end

---------------------------------------------------------------- the play area

-- The waypoint and boundary this player would start a round with: { map, x, y, yards }, or nil.
function Game.Area()
    return db.area
end

-- Hot or cold for the rounds this player opens. On unless turned off.
function Game.HotCold()
    return db.hotCold ~= false
end

function Game.SetHotCold(on)
    db.hotCold = on and true or false
end

-- The waypoint a leader last dropped in this raid: { map, x, y, yards, from, id }, or nil.
function Game.RaidArea()
    return raidArea
end

local function sameArea(a, b)
    return a and b and a.map == b.map and a.yards == b.yards
        and math.abs(a.x - b.x) < 0.05 and math.abs(a.y - b.y) < 0.05
end

-- A resend of the same waypoint keeps its id, so a box someone closed stays closed.
local function takeArea(area, from)
    if sameArea(area, raidArea) then
        raidArea.from = from
        return
    end
    areaCount = areaCount + 1
    area.from, area.id = from, areaCount
    raidArea = area
end

-- Tells the raid about this player's waypoint, so everyone can see how far away they are.
function shareArea()
    Roster.Update()
    local a = db.area
    if not (a and a.x and IsInRaid() and Roster.CanLead(Roster.Me())) then
        return
    end
    takeArea({ map = a.map, x = a.x, y = a.y, yards = a.yards }, Roster.Me())
    db.shared = true -- so a reload shares it again
    for _, guid in ipairs(Roster.Guids()) do
        seen[guid] = true
    end
    Net.Send("AREA", true, "AREA", "-", areaText({ map = a.map, x = a.x, y = a.y, yards = a.yards or 0 }))
end

-- Returns nothing, or why it can't.
function Game.SetWaypoint()
    local x, y, map = Roster.Position("player")
    if not x then
        return "your game won't say where you are, so a waypoint can't be dropped here"
    end
    db.area = db.area or {}
    db.area.x, db.area.y, db.area.map = x, y, map
    shareArea()
end

-- text: yards, or empty for no boundary. Returns nothing, or why it can't.
function Game.SetBoundary(text)
    text = strtrim(text or "")
    if text == "" then
        if db.area then
            db.area.yards = nil
        end
        return shareArea()
    end
    local yards = tonumber(text)
    if not yards or yards < C.MIN_BOUNDARY then
        return ("the boundary has to be at least %d yards"):format(C.MIN_BOUNDARY)
    end
    db.area = db.area or {}
    db.area.yards = math.floor(yards)
    shareArea()
end

-- Yards from this round's waypoint: math.huge in another zone, nil if the round has none or the game won't say.
function Game.Distance()
    return Game.DistanceTo(r and r.area)
end

-- The same, from any waypoint.
function Game.DistanceTo(area)
    if not (area and area.x) then
        return nil
    end
    local x, y, map = Roster.Position("player")
    if not x then
        return nil
    elseif map ~= area.map then
        return math.huge
    end
    return math.sqrt((x - area.x) ^ 2 + (y - area.y) ^ 2)
end

-- Returns nothing, or why it can't.
function Game.Stop()
    if not r or r.result then
        return "no round is running"
    elseif Game.MyRole() == "D" then
        return "you're disqualified this round"
    elseif not Roster.CanLead(Roster.Me()) and not Game.Starter() then
        return "only the raid leader and assistants can stop a round"
    end
    Net.Drop("")
    Net.Send("STOP", true, "STOP", r.id)
    if playing() then
        finish("stopped")
    else
        drop()
    end
end

-- Returns nothing, or why it can't.
function Game.Undo(text)
    text = strtrim(text or ""):lower()
    if not playing() then
        return "no round is running"
    elseif not Roster.CanLead(Roster.Me()) then
        return "only the raid leader and assistants can undo"
    elseif Game.MyRole() == "D" then
        return "you're disqualified this round"
    elseif text == "" then
        return "type /hns undo and a name"
    end
    local exact, partial = {}, {}
    local changed = Round.Guids(r, "S")
    for _, guid in ipairs(Round.Guids(r, "D")) do
        changed[#changed + 1] = guid
    end
    for _, guid in ipairs(changed) do
        local name = Roster.Name(guid):lower()
        if r.players[guid].rev > 0 and name:sub(1, #text) == text then
            partial[#partial + 1] = guid
            if name == text then
                exact[#exact + 1] = guid
            end
        end
    end
    local found = #exact > 0 and exact or partial
    if #found == 0 then
        return "nobody called " .. text .. " was turned into a seeker this round"
    elseif #found > 1 then
        local names = {}
        for i, guid in ipairs(found) do
            names[i] = Roster.Name(guid)
        end
        return "which one: " .. table.concat(names, ", ") .. "?"
    end
    local guid = found[1]
    local player = r.players[guid]
    local role = player.role == "D" and player.was or "H"
    if change(guid, role, player.rev + 1, "undo", Roster.Me()) then
        r.heard[guid] = now() -- a fresh minute, if they were only offline
        sendForce(guid)
    end
end

-- Watch.lua calls these about this player.
function Game.Found(hider)
    local rev = r.players[hider].rev
    local last = lastClaim[hider]
    if last and last.rev == rev and now() - last.at < 5 then
        return
    end
    lastClaim[hider] = { rev = rev, at = now() }
    if Round.Claim(r, hider, rev, Roster.Me(), now(), now()) then
        Net.Send("CLAIM" .. hider, true, "CLAIM", r.id, hider, rev, now())
    end
end

-- Dying makes a hider a seeker. Breaking a rule disqualifies.
function Game.Break(reason)
    changeMe(reason == "died" and "S" or "D", reason)
end

---------------------------------------------------------------- messages

local handlers = {}

-- A ready check we can join, or nil.
local function joinCheck(roundId, sender)
    if r and r.id == roundId then
        return r
    elseif playing() or not Roster.CanLead(sender) then
        return nil
    elseif Game.Phase() == "ready" and r.starter < sender and now() - r.openedAt <= 3 then
        return nil -- two people opened one at the same moment: everyone keeps the same one
    end
    r = Round.New(roundId, sender)
    r.ready, r.openedAt = {}, now()
    ready, parts = false, nil
    sendReady()
    if ns.Window then
        ns.Window.Open()
    end
    return r
end

function handlers.OPEN(roundId, sender)
    joinCheck(roundId, sender)
end

-- Returns the whole list once every part of one send has arrived.
local function collect(sender, send, part, total, list)
    local key = sender .. "/" .. send
    if not parts or parts.key ~= key then
        parts = { key = key, count = 0 }
    end
    if not parts[part] then
        parts[part] = list
        parts.count = parts.count + 1
    end
    if parts.count < total then
        return nil
    end
    local players = {}
    for i = 1, total do
        for role, rev, guid in parts[i]:gmatch("(%u)(%d+):([^,]+)") do
            players[guid] = { role = role, rev = tonumber(rev) }
        end
    end
    parts = nil
    return players
end

function handlers.TEAM(roundId, sender, start, send, area, hot, part, total, list)
    start, part, total = tonumber(start), tonumber(part), tonumber(total)
    if not (start and part and total and list) then
        return
    end
    local started = start > 0
    if started and not db.on then
        if r and r.id == roundId then
            drop() -- they started without us
        end
        return
    end
    local same = r and r.id == roundId
    if not same then
        if playing() or (started and now() >= start + C.HIDE_TIME + C.SEEK_TIME) then
            return
        elseif not started and not joinCheck(roundId, sender) then
            return
        end
    end
    local players = collect(sender, send, part, total, list)
    if not players then
        return
    end
    if same and r.start then -- catching up: take anything newer, without announcing old news
        for guid, player in pairs(players) do
            Round.Merge(r, guid, player.role, player.rev)
        end
        r.area = r.area or readArea(area)
        if r.hot == nil then
            r.hot = hot == "1"
        end
        return
    elseif same and sender ~= r.starter then
        return
    end
    if not same and started then
        if not players[Roster.Me()] then
            notMine = roundId
            return
        end
        r = Round.New(roundId, sender)
        r.ready = {}
    end
    r.players = players
    r.area = readArea(area)
    r.hot = hot == "1"
    if started then
        begin(start)
    end
end

function handlers.READY(roundId, sender, state)
    if r and r.id == roundId and r.ready then
        r.ready[sender] = state
    end
end

function handlers.STATUS(roundId, sender, role, rev, reason, by)
    rev = tonumber(rev)
    if not (r and r.id == roundId and playing()) then
        if not playing() and not (r and r.id == roundId) then
            askWhatsGoingOn(roundId)
        end
        return
    end
    local player = r.players[sender]
    if not player or not rev then
        return
    end
    if rev < player.rev then
        if speaking() then
            sendForce(sender) -- they missed something about themselves
        end
        return
    end
    change(sender, role, rev, reason ~= "" and reason or nil, by ~= "" and by or nil, true)
end

function handlers.CLAIM(roundId, sender, hider, rev, sent)
    rev, sent = tonumber(rev), tonumber(sent)
    if not (r and r.id == roundId and r.start and not r.result and rev and sent) then
        return
    end
    if not (Round.Claim(r, hider, rev, sender, sent, now()) and hider == Roster.Me()) then
        return
    end
    -- This player's own word decides: a find from clearly too far away is refused. Two numbers up, so it still
    -- wins on addons that gave up waiting and counted the find (they used one up). A position nobody can read
    -- is no reason to refuse.
    local yards = Roster.Distance(sender)
    if yards and yards > C.FIND_YARDS + C.FIND_SLACK then
        change(Roster.Me(), "H", r.players[Roster.Me()].rev + 2, "refused", sender, true)
        ns.Print(("%s's find was refused: they were %s."):format(Roster.Name(sender),
            yards == math.huge and "on another continent" or ("%d yards away"):format(math.floor(yards + 0.5))))
    else
        changeMe("S", "found", sender)
    end
end

function handlers.FORCE(roundId, sender, guid, role, rev, reason, by)
    rev = tonumber(rev)
    if not (r and r.id == roundId and r.start and not r.result and rev) or not r.players[guid] then
        return
    end
    local allowed
    if reason == "undo" then
        allowed = Roster.CanLead(by) and not disqualified(by)
    else
        allowed = guid == Roster.Me() or not Roster.Online(guid) or quietFor(guid) >= BELIEVE_GONE
    end
    if allowed and change(guid, role, rev, reason ~= "" and reason or nil, by ~= "" and by or nil) and reason == "undo" then
        r.heard[guid] = now()
    end
end

function handlers.STOP(roundId, sender)
    if not (r and r.id == roundId) or r.result or not (Roster.CanLead(sender) or sender == r.starter)
        or disqualified(sender) then
        return
    end
    if playing() then
        finish("stopped")
    else
        drop()
    end
end

function handlers.AREA(_, sender, text)
    local area = Roster.CanLead(sender) and readArea(text)
    if area then
        area.yards = area.yards > 0 and area.yards or nil
        takeArea(area, sender)
        db.shared = nil -- someone else's is the one in use now
    end
end

function handlers.NEED(roundId)
    if raidArea and raidArea.from == Roster.Me() and GetTime() - lastArea > 1 then
        lastArea = GetTime()
        shareArea() -- someone new, or back from a reload: they need the waypoint too
    end
    if not r or GetTime() - lastTeam <= 3 then
        return
    elseif not r.result then
        if playing() and speaking() or Game.Phase() == "ready" and Game.Starter() then
            lastTeam = GetTime()
            sendTeam(false)
        end
    elseif r.id == roundId then
        -- Back after a crash, to a round that ended without them: tell them, so nothing stays hidden or ignored.
        if r.result == "stopped" and Roster.CanLead(Roster.Me()) then
            lastTeam = GetTime()
            Net.Send("STOP", true, "STOP", r.id)
        elseif r.result ~= "stopped" and speaking() then
            lastTeam = GetTime()
            sendTeam(false)
        end
    end
end

-- from: the sender's name, as the game gives it. A message whose name belongs to someone else is a forgery.
function Game.Receive(text, from)
    local kind, protocol, roundId, sender, rest = Net.Read(text)
    if not kind or not handlers[kind] or sender == Roster.Me() then
        return
    end
    local real = Roster.FromSender(from)
    if real and real ~= sender then
        return
    end
    if not Roster.Unit(sender) then
        Roster.Update()
        if not Roster.Unit(sender) then
            return
        end
    end
    if protocol ~= C.PROTOCOL then
        if kind == "READY" and r and r.id == roundId and r.ready then
            r.ready[sender] = "old"
        elseif kind == "OPEN" then
            Net.Send("READY", false, "READY", roundId, "wait") -- so they see an old version, not no addon
            ns.Print("the raid is using a different version of HideNseek. Make sure you have the newest one.")
        end
        return
    elseif not db.on and kind ~= "OPEN" and kind ~= "TEAM" and kind ~= "READY" and kind ~= "STOP" and kind ~= "AREA"
        and kind ~= "NEED" then
        return
    end
    if r and r.heard and r.id == roundId then
        r.heard[sender] = now()
        if r.quiet then
            r.quiet[sender] = nil
        end
    end
    handlers[kind](roundId, sender, unpack(rest))
end

---------------------------------------------------------------- the clock

-- What stands between a player and starting, or nil. Second value: true if it only warns.
function Game.Problem(guid)
    if r.players[guid].role == "X" then
        return nil
    end
    local state = r.ready[guid]
    if not state then
        return now() - r.openedAt >= C.NO_ADDON and "no addon" or "waiting"
    elseif state == "off" then
        return "turned off"
    elseif state == "old" then
        return "old version"
    elseif state == "combat" then
        return "in combat"
    elseif state == "target" then
        return "has a target"
    elseif state == "bounds" then
        return "out of bounds"
    elseif state ~= "ready" then
        return "waiting"
    elseif not Roster.Nearby(guid) then
        return "not nearby", true
    end
end

local function tickReady()
    if Roster.Complete() and (not Roster.Online(r.starter) or (not Game.Starter() and not Roster.CanLead(r.starter))) then
        ns.Print("the ready check was cancelled.")
        return drop()
    end
    sendReady()
    if not Game.Starter() then
        return
    end
    for guid, player in pairs(r.players) do
        if player.role ~= "X" and Roster.Complete() and not Roster.Online(guid) then
            player.role = "X"
            teamDirty = teamDirty or GetTime()
        end
    end
    if teamDirty then
        if GetTime() - teamDirty >= 0.5 then
            teamDirty = nil
            sendTeam(false)
        end
        return
    end
    local hiders, seekers = Round.Count(r)
    if hiders == 0 or seekers == 0 then
        return
    end
    for guid in pairs(r.players) do
        local problem, warning = Game.Problem(guid)
        if problem and not warning then
            return
        end
    end
    for guid, role in pairs(Game.setup) do -- the next round gets new teams, but keep who's sitting out
        if role ~= "X" then
            Game.setup[guid] = nil
        end
    end
    begin(now())
    sendTeam(true)
end

-- Players who left the raid are out of the round.
local function checkGone()
    if not Roster.Complete() then
        return
    end
    for guid, player in pairs(r.players) do
        if Roster.Unit(guid) then
            gone[guid] = nil
        elseif not player.gone then
            gone[guid] = gone[guid] or now()
            if now() - gone[guid] >= GONE_AFTER then
                player.gone = true
                if player.role ~= "X" then
                    say(Roster.Name(guid) .. " left the raid.")
                end
            end
        end
    end
end

local function checkQuiet()
    for _, guid in ipairs(Round.Guids(r)) do
        local quiet = quietFor(guid)
        if Round.Is(r, guid, "H") and quiet >= C.HIDER_AWAY and speaking() then
            change(guid, "S", r.players[guid].rev + 1, "left")
            sendForce(guid)
        elseif Round.Is(r, guid, "S") and quiet >= C.SEEKER_QUIET and not r.quiet[guid] then
            r.quiet[guid] = true
            if r.players[guid].reason ~= "left" then
                say(Roster.Name(guid) .. "'s HideNseek went quiet. They logged out or turned it off.")
            end
        end
    end
end

local function enter(phase)
    local hiders, seekers = Round.Count(r)
    local back = lastPhase == nil and now() - r.start > 5 -- joined partway, after a reload
    lastPhase = phase
    ns.Watch.Reset()
    if phase == "hiding" and not back then
        say(("Hide! The seekers come looking in %d seconds."):format(C.HIDE_TIME))
        ns.Sound.Play("hide")
    elseif phase == "seeking" and not back then
        say(("Ready or not, here they come! Hiders: %d. Seekers: %d."):format(hiders, seekers))
        ns.Sound.Play("release")
    elseif phase == "settling" then
        nextBeat = now() + math.random(0, 2) -- everyone says where they ended up
    end
end

local function tickPlaying()
    local phase = Game.Phase()
    if Game.MyRole() and Game.MyRole() ~= "X" then
        ns.Hide.Apply()
        ns.Sound.Update(phase, Round.Left(r, now()))
    end
    if phase ~= lastPhase then
        enter(phase)
    end
    local role = Game.MyRole()
    if phase == "hiding" and (role == "S" and r.players[Roster.Me()].rev == 0 or role == "D") then
        ns.Blackout.Show(Round.Left(r, now()), now() - r.start > 3)
    else
        ns.Blackout.Hide()
    end
    checkGone()
    checkQuiet()
    for _, claim in ipairs(Round.DueClaims(r, now())) do
        change(claim.hider, "S", claim.rev + 1, "found", claim.by)
        r.assumedAt = now() -- the hider never answered: they may yet refuse it
    end
    if now() >= nextBeat then
        sendStatus(false)
    end
    local result = Round.Finish(r, now())
    if result then
        finish(result)
    end
end

-- Disqualified players to ignore: only while this player is in a round that's being played.
local function silenced()
    local names = {}
    if db.on and r and playing() and r.players[Roster.Me()] then
        for _, guid in ipairs(Round.Guids(r, "D")) do
            local name = guid ~= Roster.Me() and Roster.IgnoreName(guid)
            if name then
                names[name] = true
            end
        end
    end
    return names
end

local function tick()
    if r and r.heard and lastTick and now() - lastTick > 5 then
        hearEveryone() -- a loading screen: we were away, not them
    end
    lastTick = now()
    Roster.Update()
    if not IsInRaid() then
        raidArea, db.shared, seen = nil, nil, {}
        outSince = outSince or now()
        if r and not r.result and now() - outSince >= GONE_AFTER then
            ns.Print("you left the raid, so you're out of the round.")
            drop()
        end
        return
    end
    outSince = nil
    if not Roster.Me() or not r then
        return
    elseif Game.Phase() == "ready" then
        tickReady()
    elseif playing() and db.on then
        tickPlaying()
    end
end

-- The player who dropped the waypoint shares it again with anyone who joins, and after their own reload.
local function keepAreaShared()
    if not (db.shared and IsInRaid() and Roster.Complete()) or playing() or GetTime() - lastArea <= 1 then
        return
    end
    local again = not raidArea and GetTime() - loadedAt > 3 -- back from a reload, and nobody else has one
    if raidArea and raidArea.from == Roster.Me() then
        for _, guid in ipairs(Roster.Guids()) do
            again = again or not seen[guid]
        end
    end
    if again then
        lastArea = GetTime()
        shareArea()
    end
end

-- Twice a second. The ignore list is checked last, so a round that just ended adds nobody.
function Game.Tick()
    tick()
    keepAreaShared()
    ns.Silence.Sync(silenced())
end

-- At login and after every reload.
function Game.Load(saved)
    db = saved
    loadedAt = GetTime()
    local round = db.round
    db.round = nil
    if db.on and round and round.start and not round.result
        and now() < round.start + C.HIDE_TIME + C.SEEK_TIME + C.SETTLE then
        r = round
        db.round = r
        hearEveryone()
    end
end

-- Once the world is up. A round that ended while we were away has already been put right by Hide.
function Game.Arrived(justLoaded)
    if r and r.heard then
        hearEveryone()
    end
    if not playing() then
        ns.Hide.Restore()
        ns.Sound.Arrived()
    end
    if justLoaded then
        askWhatsGoingOn()
    end
end
