-- The look both windows share: a dark flat panel with a title bar, and flat buttons. From ChaChaSlide.

local _, ns = ...

local FLAT = "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 }
local TITLE_HEIGHT = 28

ns.GOLD = { 1, 0.82, 0 }

local PLAIN = { fill = { 0.16, 0.16, 0.19 }, hover = { 0.25, 0.25, 0.3 }, edge = { 0.3, 0.3, 0.35 } }
local PRIMARY = { fill = { 0.42, 0.32, 0.04 }, hover = { 0.56, 0.43, 0.06 }, edge = ns.GOLD }

-- A flat fill with a thin edge.
function ns.Box(frame, fill, alpha, edge)
    frame:SetBackdrop(BACKDROP)
    frame:SetBackdropColor(fill[1], fill[2], fill[3], alpha)
    frame:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
end

-- A plain coloured rectangle.
function ns.Fill(parent, layer, colour, alpha)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetColorTexture(colour[1], colour[2], colour[3], alpha)
    return texture
end

-- primary is true for the one button that matters most.
function ns.Button(parent, name, text, width, height, point, x, y, onClick, primary)
    local style = primary and PRIMARY or PLAIN
    local button = CreateFrame("Button", name, parent, "BackdropTemplate")
    button:SetSize(width, height)
    button:SetPoint(point, x, y)
    button:SetNormalFontObject(primary and "GameFontNormalLarge" or "GameFontHighlightSmall")
    button:SetText(text)
    button:SetPushedTextOffset(1, -1)
    ns.Box(button, style.fill, 1, style.edge)
    button:SetScript("OnEnter", function(self)
        self:SetBackdropColor(style.hover[1], style.hover[2], style.hover[3], 1)
    end)
    button:SetScript("OnLeave", function(self)
        self:SetBackdropColor(style.fill[1], style.fill[2], style.fill[3], 1)
    end)
    button:SetScript("OnClick", onClick)
    return button
end

-- A movable window. frame.header holds the title bar, so a view without one can hide it.
function ns.Panel(name, width, height, title)
    local frame = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    ns.Box(frame, { 0.06, 0.06, 0.08 }, 0.94, { 0.25, 0.25, 0.3 })

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(TITLE_HEIGHT)
    ns.Fill(header, "BACKGROUND", { 0.12, 0.12, 0.15 }, 1):SetAllPoints()
    local line = ns.Fill(header, "ARTWORK", ns.GOLD, 0.7)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    local heading = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("LEFT", 12, 0)
    heading:SetText(title)
    ns.Button(header, nil, "x", 20, 20, "TOPRIGHT", -4, -4, function()
        frame:Hide()
    end)
    frame.header = header
    return frame
end
