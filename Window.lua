-- Two windows: the lobby (turning on, picking teams, the ready check) and the score during a round.

local _, ns = ...
local C, Round, Roster, Game = ns.Config, ns.Round, ns.Roster, ns.Game

local Window = {}
ns.Window = Window

local WIDTH, ROW, TOP, BOTTOM = 460, 18, 66, 48
local AREA_ROW = 32 -- the play area controls, above the buttons
local PER_COLUMN, MAX_ROWS = 20, 40

local ICON = "|TInterface\\RaidFrame\\ReadyCheck-%s:14|t "
local READY, WAITING, NOT_READY = ICON:format("Ready"), ICON:format("Waiting"), ICON:format("NotReady")
local BLANK = "     "
local ROLE = { H = "", S = " |cffff4d4d(seeker)|r", X = " |cff808080(sitting out)|r" }

local WARNINGS = {
    mounted = "GET OFF YOUR MOUNT",
    flight = "NO FLIGHT PATHS",
    instance = "LEAVE THE INSTANCE",
    stealth = "LEAVE STEALTH",
    invisible = "CANCEL YOUR INVISIBILITY",
    speed = "SLOW DOWN",
    target = "CLEAR YOUR TARGET",
    focus = "CLEAR YOUR FOCUS",
    follow = "STOP FOLLOWING",
    bounds = "OUT OF BOUNDS",
    moved = "YOU MOVED",
}

local lobby, hud, alert, waypointBox, freeze
local hudClosed

local function report(problem)
    if problem then
        ns.Print(problem .. ".")
    end
end
Window.Report = report

---------------------------------------------------------------- the lobby

-- Saves what's typed in the boundary box, if it changed. Returns nothing, or why it can't. A refusal puts the
-- box back, so it isn't refused twice.
local function applyBoundary()
    local area = Game.Area()
    local saved = area and area.yards and tostring(area.yards) or ""
    local text = strtrim(lobby.boundary:GetText() or "")
    if text == saved then
        return
    end
    local problem = Game.SetBoundary(text)
    if problem then
        lobby.boundary:SetText(saved)
    end
    return problem
end

local function buildLobby()
    lobby = ns.Panel("HideNseekLobby", WIDTH, 200, "HideNseek")
    lobby.info = lobby:CreateFontString("HideNseekInfo", "OVERLAY", "GameFontHighlight")
    lobby.info:SetPoint("TOPLEFT", 14, -38)
    lobby.info:SetWidth(WIDTH - 28)
    lobby.info:SetJustifyH("LEFT")
    lobby.rows = {}
    for i = 1, MAX_ROWS do
        local row = CreateFrame("Button", "HideNseekRow" .. i, lobby)
        row:SetSize(WIDTH / 2 - 16, ROW)
        local column = i > PER_COLUMN and 1 or 0
        row:SetPoint("TOPLEFT", 12 + column * (WIDTH / 2 - 8), -TOP - (i - 1 - column * PER_COLUMN) * ROW)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetAllPoints()
        row.text:SetJustifyH("LEFT")
        row.text:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            if self.guid then
                Game.Cycle(self.guid)
                Window.Refresh()
            end
        end)
        lobby.rows[i] = row
    end
    lobby.power = ns.Button(lobby, "HideNseekPower", "", 90, 24, "BOTTOMLEFT", 12, 12, function()
        Game.SetOn(not Game.On())
        Window.Refresh()
    end)
    lobby.stop = ns.Button(lobby, "HideNseekCancel", "Cancel", 80, 24, "BOTTOMLEFT", 110, 12, function()
        report(Game.Stop())
        Window.Refresh()
    end)
    lobby.shuffle = ns.Button(lobby, "HideNseekShuffle", "Shuffle", 80, 24, "BOTTOMLEFT", 198, 12, function()
        report(Game.Shuffle())
        Window.Refresh()
    end)
    lobby.hotCold = ns.Button(lobby.header, "HideNseekHotColdButton", "", 104, 20, "TOPRIGHT", -28, -4, function()
        Game.SetHotCold(not Game.HotCold())
        Window.Refresh()
    end)
    -- The play area: a waypoint where you stand, and a boundary around it.
    lobby.waypoint = ns.Button(lobby, "HideNseekWaypoint", "Drop waypoint", 110, 22, "BOTTOMLEFT", 12, 46, function()
        report(Game.SetWaypoint())
        Window.Refresh()
    end)
    lobby.boundaryLabel = lobby:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lobby.boundaryLabel:SetPoint("BOTTOMLEFT", 132, 51)
    lobby.boundaryLabel:SetText("Boundary")
    lobby.boundary = CreateFrame("EditBox", "HideNseekBoundary", lobby, "BackdropTemplate")
    lobby.boundary:SetSize(46, 20)
    lobby.boundary:SetPoint("BOTTOMLEFT", 186, 47)
    lobby.boundary:SetAutoFocus(false)
    lobby.boundary:SetNumeric(true)
    lobby.boundary:SetMaxLetters(4)
    lobby.boundary:SetFontObject("GameFontHighlightSmall")
    lobby.boundary:SetTextInsets(5, 5, 0, 0)
    ns.Box(lobby.boundary, { 0.13, 0.10, 0.10 }, 1, { 0.30, 0.12, 0.12 })
    lobby.boundary:SetScript("OnEnterPressed", function(self)
        report(applyBoundary())
        self:ClearFocus()
        Window.Refresh()
    end)
    lobby.boundary:SetScript("OnEditFocusLost", function()
        report(applyBoundary())
        Window.Refresh()
    end)
    lobby.boundary:SetScript("OnHide", function(self)
        self:ClearFocus()
    end)
    lobby.boundary:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    lobby.yards = lobby:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lobby.yards:SetPoint("BOTTOMLEFT", 238, 51)
    lobby.yards:SetText("yds")
    lobby.area = lobby:CreateFontString("HideNseekArea", "OVERLAY", "GameFontHighlightSmall")
    lobby.area:SetPoint("BOTTOMLEFT", 266, 51)
    lobby.area:SetWidth(WIDTH - 278)
    lobby.area:SetJustifyH("LEFT")

    lobby.main = ns.Button(lobby, "HideNseekMain", "", 150, 28, "BOTTOMRIGHT", -12, 10, function()
        if Game.Phase() == "ready" then
            report(Game.Ready())
        else
            local problem = applyBoundary() -- typed, but Enter never pressed
            report(problem or Game.Open())
        end
        Window.Refresh()
    end, true)
end

local function rowText(guid, role, checking)
    local name = Roster.Name(guid)
    if not checking then
        return BLANK .. name .. ROLE[role]
    end
    local problem, warning = Game.Problem(guid)
    local icon = role == "X" and BLANK or (not problem or warning) and READY
        or problem == "waiting" and WAITING or NOT_READY
    local note = problem and problem ~= "waiting" and " |cffff4040(" .. problem .. ")|r" or ""
    return icon .. name .. ROLE[role] .. note
end

local function info(phase, leads)
    if phase == "ready" then
        local hiders, seekers = Round.Count(Game.Round())
        if hiders == 0 or seekers == 0 then
            return "There has to be at least one hider and one seeker."
        elseif Game.Starter() then
            return "Starts when everyone's ready. Click a name to change it: hider, seeker, sitting out."
        elseif not Game.On() then
            return Roster.Name(Game.Round().starter) .. " wants to play. Ready also turns HideNseek on for you."
        end
        return "Click Ready. Hiding starts when everyone has."
    elseif Game.Playing() then
        return "A round is running."
    elseif not Game.On() then
        return "HideNseek is off and changes nothing. Turn it on to play: your own settings are saved first, "
            .. "and put back after each round."
    elseif not IsInRaid() then
        return "Join a raid to play."
    elseif leads then
        return "Open the ready check for random teams. Or pick the seekers yourself by clicking names."
    end
    return "You're all set. Waiting for the raid leader or an assistant to start."
end

local function refreshLobby()
    local phase = Game.Phase()
    local checking = phase == "ready"
    local leads = IsInRaid() and Roster.CanLead(Roster.Me())
    local picking = Game.On() and leads and not Game.Playing() and not checking
    local guids = checking and Round.Guids(Game.Round()) or picking and Roster.Guids() or {}
    table.sort(guids, function(a, b)
        local x, y = Roster.Name(a), Roster.Name(b)
        return x == y and a < b or x < y
    end)
    local round = Game.Round()
    for i, row in ipairs(lobby.rows) do
        local guid = guids[i]
        row.guid = guid
        row:SetShown(guid ~= nil)
        if guid then
            local role = checking and round.players[guid].role or Game.setup[guid] or "H"
            row.text:SetText(rowText(guid, role, checking))
        end
    end
    local title = ""
    if checking then
        local count, total = 0, 0
        for guid, player in pairs(round.players) do
            if player.role ~= "X" then
                total = total + 1
                count = count + (round.ready[guid] == "ready" and 1 or 0)
            end
        end
        title = "   |cffff3b3bReady " .. count .. "/" .. total .. "|r"
    end
    lobby.info:SetText(info(phase, leads) .. title)
    lobby:SetHeight(TOP + math.min(PER_COLUMN, #guids) * ROW + BOTTOM + 8 + (picking and AREA_ROW or 0))
    lobby.hotCold:SetText(Game.HotCold() and "Hot or cold: on" or "Hot or cold: off")
    for _, part in ipairs({ lobby.waypoint, lobby.boundaryLabel, lobby.boundary, lobby.yards, lobby.area, lobby.hotCold }) do
        part:SetShown(picking or false)
    end
    local area = Game.Area()
    if not (area and area.x) then
        lobby.area:SetText("No waypoint.")
    else
        local boundary = area.yards and ("Boundary %d yds."):format(area.yards) or "No boundary."
        local away = Game.DistanceTo(area)
        if away == math.huge then
            lobby.area:SetText("Waypoint is on another continent. " .. boundary)
        elseif away and area.yards and away > area.yards then
            lobby.area:SetText(("Waypoint is %d yds from you. "):format(math.floor(away + 0.5)) .. boundary)
        else
            lobby.area:SetText("Waypoint set. " .. boundary)
        end
    end
    if not lobby.boundary:HasFocus() then
        lobby.boundary:SetText(area and area.yards and tostring(area.yards) or "")
    end
    lobby.power:SetText(Game.On() and "Turn off" or "Turn on")
    lobby.stop:SetShown((checking and (Game.Starter() or leads)) or (Game.Playing() and leads) or false)
    lobby.stop:SetText(Game.Playing() and "Stop round" or "Cancel")
    lobby.shuffle:SetShown(picking or (checking and Game.Starter()) or false)
    lobby.main:SetShown(checking or picking or false)
    local ready = checking and round.ready[Roster.Me()] == "ready"
    local waiting = Game.WaitingOn()
    local label = waiting == "bounds" and "Get inside the boundary" or waiting == "focus" and "Clear your focus"
        or waiting and "Clear your target"
        or ready and "You're ready" or "Ready"
    lobby.main:SetText(checking and label or "Open ready check")
end

---------------------------------------------------------------- the score

local function buildHud()
    hud = ns.Panel("HideNseekScore", 230, 96, "HIDE & SEEK")
    hud:ClearAllPoints()
    hud:SetPoint("TOP", 0, -40)
    hud:SetScript("OnHide", function(self)
        if not self:IsShown() then -- closed, rather than the whole interface being hidden
            hudClosed = Game.Round() and Game.Round().id
        end
    end)
    hud.clock = hud.header:CreateFontString("HideNseekClock", "OVERLAY", "GameFontNormalLarge")
    hud.clock:SetPoint("RIGHT", -32, 0)
    ns.Haunt(hud.clock, 18)
    -- Something is watching.
    for i, x in ipairs({ -7, 7 }) do
        local eye = hud:CreateTexture(nil, "ARTWORK")
        eye:SetSize(5, 5)
        eye:SetPoint("TOP", x, -33)
        eye:SetColorTexture(1, 0.16, 0.16, 1)
        hud["eye" .. i] = eye
    end
    hud.score = hud:CreateFontString("HideNseekCounts", "OVERLAY", "GameFontHighlightLarge")
    hud.score:SetPoint("TOP", 0, -42)
    hud.role = hud:CreateFontString("HideNseekRole", "OVERLAY", "GameFontNormal")
    hud.role:SetPoint("TOP", 0, -66)
    hud.role:SetWidth(210)
    hud.role:SetTextColor(ns.MUTED[1], ns.MUTED[2], ns.MUTED[3])
    hud.distance = hud:CreateFontString("HideNseekDistance", "OVERLAY", "GameFontHighlight")
    hud.dq = hud:CreateFontString("HideNseekDQ", "OVERLAY", "GameFontNormalSmall")
    hud.dq:SetWidth(210)
    hud.dq:SetTextColor(0.6, 0.42, 0.42)

    hud.music = CreateFrame("Slider", "HideNseekMusic", hud, "BackdropTemplate")
    hud.music:SetOrientation("HORIZONTAL")
    hud.music:SetSize(120, 10)
    hud.music:SetMinMaxValues(0, 1)
    hud.music:SetValueStep(0.05)
    hud.music:SetObeyStepOnDrag(true)
    hud.music:EnableMouse(true)
    ns.Box(hud.music, { 0.16, 0.08, 0.08 }, 1, { 0.36, 0.06, 0.06 })
    local thumb = hud.music:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(8, 14)
    thumb:SetColorTexture(1, 0.16, 0.16, 1)
    hud.music:SetThumbTexture(thumb)
    local label = hud.music:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("RIGHT", hud.music, "LEFT", -8, 0)
    label:SetText("Music")
    hud.musicValue = hud.music:CreateFontString("HideNseekMusicValue", "OVERLAY", "GameFontHighlightSmall")
    hud.musicValue:SetPoint("LEFT", hud.music, "RIGHT", 8, 0)
    hud.music:SetScript("OnValueChanged", function(_, value, userInput)
        if userInput then
            ns.Sound.SetLevel(value)
        end
        hud.musicValue:SetText(("%d%%"):format(math.floor(value * 100 + 0.5)))
    end)
    hud.music:SetValue(ns.Sound.Level())
    hud.musicValue:SetText(("%d%%"):format(math.floor(ns.Sound.Level() * 100 + 0.5)))

    hud.newRound = ns.Button(hud, "HideNseekNewRound", "New round", 120, 24, "BOTTOM", 0, 10, function()
        report(Game.Open())
        Window.Open()
    end, true)
    hud.waiting = hud:CreateFontString("HideNseekWaiting", "OVERLAY", "GameFontHighlightSmall")
    hud.waiting:SetPoint("BOTTOM", 0, 14)
    hud.waiting:SetWidth(210)
    hud.waiting:SetTextColor(ns.MUTED[1], ns.MUTED[2], ns.MUTED[3])
    hud.waiting:SetText("Waiting for the raid leader to start a new round")
end

-- The big warning. Over everything, the black screen included, and kept when the interface is hidden (Alt-Z) or
-- the scoreboard is closed: missing it means being disqualified.
local function buildAlert()
    alert = CreateFrame("Frame", "HideNseekAlert")
    alert:SetSize(700, 90)
    alert:SetPoint("CENTER", 0, 160)
    alert:SetFrameStrata("TOOLTIP")
    alert:SetFrameLevel(9100) -- the black screen is 9000
    alert.text = alert:CreateFontString("HideNseekAlertText", "OVERLAY", "GameFontNormalHuge")
    alert.text:SetAllPoints()
    ns.Haunt(alert.text, 36)
end

-- FREEZE IN PLACE, in big blue letters, for hiders as the seekers are let loose.
local function refreshFreeze()
    local round = Game.Round()
    local show = Game.Phase() == "seeking" and Game.MyRole() == "H"
        and Round.Left(round, Game.Now()) > C.SEEK_TIME - C.FREEZE_SHOW
    if not freeze then
        freeze = CreateFrame("Frame", "HideNseekFreeze")
        freeze:SetSize(800, 90)
        freeze:SetPoint("CENTER", 0, 60)
        freeze:SetFrameStrata("TOOLTIP")
        freeze:SetFrameLevel(9100) -- over the black screen, like the warnings
        freeze.text = freeze:CreateFontString("HideNseekFreezeText", "OVERLAY", "GameFontNormalHuge")
        freeze.text:SetAllPoints()
        ns.Haunt(freeze.text, 48)
        freeze.text:SetTextColor(0.35, 0.65, 1)
        freeze.text:SetShadowColor(0.2, 0.5, 1, 0.6)
        freeze.text:SetText("FREEZE IN PLACE")
    end
    freeze:SetShown(show)
end

local function refreshAlert()
    if not alert then
        buildAlert()
    end
    local rule, left = ns.Watch.Warning()
    local waiting = Game.WaitingOn()
    if waiting == "bounds" then
        local round, distance = Game.Round(), Game.Distance()
        alert:Show()
        alert.text:SetText("OUTSIDE THE BOUNDARY\n" .. (distance == math.huge and "Another continent"
            or ("%d / %d yds"):format(math.floor((distance or 0) + 0.5), round.area.yards)))
    elseif waiting then
        alert:Show()
        alert.text:SetText(waiting == "focus" and "CLEAR YOUR FOCUS\nType /clearfocus" or "CLEAR YOUR TARGET\nPress Escape")
    else
        alert:SetShown(rule ~= nil)
        if rule then
            alert.text:SetText(WARNINGS[rule] .. "\n" .. left)
        end
    end
end

local function clock(seconds)
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function roleText(round, phase)
    if phase == "over" then
        if round.result == "seekers" then
            return "The seekers win!"
        elseif round.result == "stopped" then
            return "The round was stopped."
        end
        local names = {}
        for i, guid in ipairs(round.winners) do
            names[i] = Roster.Name(guid)
        end
        return "Winners: " .. table.concat(names, ", ")
    elseif phase == "settling" then
        return "Time's up!"
    end
    local role = Game.MyRole()
    if role == "D" then
        return "You're disqualified."
    end
    if role == "H" then
        return phase == "hiding" and "|cffe8e2d6Hide!|r Nothing faster than running." or "|cffe8e2d6You're hiding.|r"
    elseif role == "S" then
        return phase == "hiding" and "|cffff4d4dYou're a seeker.|r Wait..."
            or ("|cffff4d4dYou're a seeker.|r Click a hider within %d yards."):format(C.FIND_YARDS)
    end
    return "You're sitting out."
end

-- "142 / 200 yds", red near the edge.
local function distanceText(yards, distance)
    if not distance then
        return ("? / %d yds"):format(yards)
    elseif distance == math.huge then
        return ("|cffff4d4dOther zone / %d yds|r"):format(yards)
    end
    local text = ("%d / %d yds"):format(math.floor(distance + 0.5), yards)
    return distance > yards * C.EDGE and "|cffff4d4d" .. text .. "|r" or text
end

---------------------------------------------------------------- the waypoint box

local boxClosed -- the waypoint whose box was closed

local function buildWaypointBox()
    waypointBox = ns.Panel("HideNseekWaypointBox", 190, 58, "Waypoint")
    waypointBox:ClearAllPoints()
    waypointBox:SetPoint("TOP", 0, -40)
    waypointBox:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self.moved = true
    end)
    waypointBox:SetScript("OnHide", function(self)
        -- Closed by the player: not put away by us, and not the whole interface hiding (Alt-Z, a cutscene).
        if not self.hiding and not self:IsShown() then
            boxClosed = Game.RaidArea() and Game.RaidArea().id
        end
    end)
    waypointBox.text = waypointBox:CreateFontString("HideNseekWaypointDistance", "OVERLAY", "GameFontHighlightLarge")
    waypointBox.text:SetPoint("TOP", 0, -34)
end

local function putAway(frame)
    frame.hiding = true
    frame:Hide()
    frame.hiding = nil
end

-- "Waypoint: 142 / 200 yds" before a round, so everyone can get into place.
local function refreshWaypointBox()
    local area = Game.RaidArea()
    local show = area and not Game.Playing() and boxClosed ~= area.id
    if not show then
        if waypointBox and waypointBox:IsShown() then
            putAway(waypointBox)
        end
        return
    end
    if not waypointBox then
        buildWaypointBox()
    end
    waypointBox:Show()
    if not waypointBox.moved then -- under the scoreboard when it's showing, else where the scoreboard goes
        waypointBox:ClearAllPoints()
        if hud and hud:IsShown() then
            waypointBox:SetPoint("TOP", hud, "BOTTOM", 0, -8)
        else
            waypointBox:SetPoint("TOP", 0, -40)
        end
    end
    local distance = Game.DistanceTo(area)
    local text
    if distance == math.huge then
        text = "another continent"
    elseif not distance then
        text = "?"
    else
        text = ("%d"):format(math.floor(distance + 0.5))
    end
    text = text .. (area.yards and (" / %d yds"):format(area.yards) or (distance == math.huge and "" or " yds"))
    if area.yards and distance and distance > area.yards then -- red while outside
        text = "|cffff4d4d" .. text .. "|r"
    end
    waypointBox.text:SetText("Waypoint: " .. text)
end

local function refreshHud()
    refreshAlert()
    local round, phase = Game.Round(), Game.Phase()
    local show = round and phase ~= "ready" and round.start and hudClosed ~= round.id and Game.On()
    if not show then
        if hud and hud:IsShown() then
            local closed = hudClosed
            hud:Hide()
            hudClosed = closed
        end
        return
    end
    if not hud then
        buildHud()
    end
    hud:Show()
    local hiders, seekers = Round.Count(round)
    hud.clock:SetText(phase == "over" and "" or clock(Round.Left(round, Game.Now())))
    hud.score:SetText(("Hiders |cff40ff40%d|r    Seekers |cffff4d4d%d|r"):format(hiders, seekers))
    hud.role:SetText(roleText(round, phase))
    local y = 66 + math.max(16, math.ceil(hud.role:GetStringHeight() or 0)) + 6
    hud.distance:SetShown(round.area ~= nil and phase ~= "over")
    if round.area and phase ~= "over" then
        hud.distance:SetText(distanceText(round.area.yards, Game.Distance()))
        hud.distance:ClearAllPoints()
        hud.distance:SetPoint("TOP", 0, -y)
        y = y + 20
    end
    local dqs = {}
    for _, guid in ipairs(Round.Guids(round, "D")) do
        dqs[#dqs + 1] = Roster.Name(guid)
    end
    hud.dq:SetShown(#dqs > 0)
    if #dqs > 0 then
        hud.dq:SetText("DQ'd: " .. table.concat(dqs, ", "))
        hud.dq:ClearAllPoints()
        hud.dq:SetPoint("TOP", 0, -y)
        y = y + math.ceil(hud.dq:GetStringHeight() or 0) + 6
    end
    hud.music:ClearAllPoints()
    hud.music:SetPoint("TOP", 0, -y - 2)
    y = y + 22
    local over = phase == "over" and IsInRaid()
    local again = over and Roster.CanLead(Roster.Me()) or false
    hud.newRound:SetShown(again)
    hud.waiting:SetShown(over and not again or false)
    if over then
        y = y + 32
    end
    hud:SetHeight(y + 4)
end

---------------------------------------------------------------- what the rest uses

function Window.Open()
    if not lobby then
        buildLobby()
    end
    Roster.Update()
    lobby.duringRound = Game.Playing()
    lobby:Show()
    Window.Refresh()
end

function Window.Toggle()
    if lobby and lobby:IsShown() then
        lobby:Hide()
        return
    end
    if Game.Playing() then
        hudClosed = nil -- bring the score back too
    end
    Window.Open()
end

-- Five times a second.
function Window.Refresh()
    if lobby and lobby:IsShown() then
        if Game.Playing() and not lobby.duringRound then
            lobby:Hide() -- the round has started, so it's done its job
        end
        refreshLobby()
    end
    if lobby then
        lobby.duringRound = Game.Playing()
    end
    refreshHud()
    refreshFreeze()
    refreshWaypointBox()
end
