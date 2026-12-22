-- Hot or cold: in the last minute, seekers' screens glow at the edges, blue when the nearest hider is far away
-- and red when close. Like the low-health glow, but the addon's own.

local _, ns = ...
local C, Round, Roster, Game = ns.Config, ns.Round, ns.Roster, ns.Game

local HotCold = {}
ns.HotCold = HotCold

local FLAT = "Interface\\Buttons\\WHITE8X8"
local COLD, HOT = { 0.2, 0.45, 1 }, { 1, 0.1, 0.1 }
local THICK, STRENGTH = 140, 0.55 -- how far in the glow reaches, and how strong it is at the edge

local frame, edges, shownColour

-- Blue at HOT_FAR or more, red at HOT_NEAR or less, and a straight blend between.
function HotCold.Color(yards)
    local t = (C.HOT_FAR - yards) / (C.HOT_FAR - C.HOT_NEAR)
    t = math.max(0, math.min(1, t))
    return COLD[1] + (HOT[1] - COLD[1]) * t, COLD[2] + (HOT[2] - COLD[2]) * t, COLD[3] + (HOT[3] - COLD[3]) * t
end

-- Yards to the closest player still hiding, or nil if nobody can be measured.
function HotCold.Nearest()
    local round, nearest = Game.Round(), nil
    if not round then
        return nil
    end
    for _, guid in ipairs(Round.Guids(round, "H")) do
        local yards = Roster.Distance(guid)
        if yards and (not nearest or yards < nearest) then
            nearest = yards
        end
    end
    return nearest
end

-- outer: which end of the gradient is at the screen's edge.
local function paint(texture, orientation, outerFirst, r, g, b)
    local a1, a2 = 0, STRENGTH
    if outerFirst then
        a1, a2 = STRENGTH, 0
    end
    local done = CreateColor and pcall(texture.SetGradient, texture, orientation,
        CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
    if not done then
        pcall(texture.SetGradientAlpha, texture, orientation, r, g, b, a1, r, g, b, a2)
    end
end

local function build()
    -- No parent, so hiding the interface (Alt-Z) doesn't hide it. Under the warnings, over the world.
    frame = CreateFrame("Frame", "HideNseekHotCold")
    frame:SetAllPoints(WorldFrame)
    frame:SetFrameStrata("FULLSCREEN")
    edges = {}
    local sides = {
        { "TOPLEFT", "TOPRIGHT", "VERTICAL", false, "height" },  -- a vertical gradient's first colour is the bottom
        { "BOTTOMLEFT", "BOTTOMRIGHT", "VERTICAL", true, "height" },
        { "TOPLEFT", "BOTTOMLEFT", "HORIZONTAL", true, "width" }, -- a horizontal one's is the left
        { "TOPRIGHT", "BOTTOMRIGHT", "HORIZONTAL", false, "width" },
    }
    for _, side in ipairs(sides) do
        local texture = frame:CreateTexture(nil, "BACKGROUND")
        texture:SetTexture(FLAT)
        texture:SetPoint(side[1])
        texture:SetPoint(side[2])
        if side[5] == "height" then
            texture:SetHeight(THICK)
        else
            texture:SetWidth(THICK)
        end
        edges[#edges + 1] = { texture = texture, orientation = side[3], outerFirst = side[4] }
    end
    frame:Hide()
end

-- Five times a second.
function HotCold.Refresh()
    if not frame then
        build()
    end
    local round = Game.Round()
    local yards = round and round.hot and Game.MyRole() == "S" and Game.Phase() == "seeking"
        and Round.Left(round, Game.Now()) <= C.HOT_TIME and HotCold.Nearest()
    if not yards then
        frame:Hide()
        return
    end
    local r, g, b = HotCold.Color(yards)
    local colour = ("%.2f/%.2f/%.2f"):format(r, g, b)
    if colour ~= shownColour then
        shownColour = colour
        for _, edge in ipairs(edges) do
            paint(edge.texture, edge.orientation, edge.outerFirst, r, g, b)
        end
    end
    frame:Show()
end
