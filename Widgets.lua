-- The look every window shares: haunted. Charcoal panels with a red glow, glowing red titles in the game's
-- quest-title font, and dark red buttons.

local _, ns = ...

local FLAT = "Interface\\Buttons\\WHITE8X8"
local SPOOKY = "Fonts\\MORPHEUS.TTF" -- the game's own quest-title font
local BACKDROP = { bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 }
local TITLE_HEIGHT = 28

ns.RED = { 1, 0.23, 0.23 }
ns.PALE = { 0.91, 0.89, 0.84 }   -- hiders, and ordinary text
ns.MUTED = { 0.79, 0.72, 0.72 }  -- the role line

local PLAIN = { fill = { 0.13, 0.10, 0.10 }, hover = { 0.22, 0.12, 0.12 }, edge = { 0.30, 0.12, 0.12 } }
local PRIMARY = { fill = { 0.23, 0.05, 0.05 }, hover = { 0.35, 0.08, 0.08 }, edge = { 0.63, 0.09, 0.09 } }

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

-- Red fading from strong to nothing, from top to bottom. Clients differ in how a gradient is set.
function ns.Glow(parent, layer, strength)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetTexture(FLAT)
    local r, g, b = 0.7, 0.04, 0.04
    local done = CreateColor and pcall(texture.SetGradient, texture, "VERTICAL",
        CreateColor(r, g, b, 0), CreateColor(r, g, b, strength))
    if not done then
        pcall(texture.SetGradientAlpha, texture, "VERTICAL", r, g, b, 0, r, g, b, strength)
    end
    return texture
end

-- Glowing red, in the quest-title font.
function ns.Haunt(text, size)
    text:SetFont(SPOOKY, size, "")
    text:SetTextColor(ns.RED[1], ns.RED[2], ns.RED[3])
    text:SetShadowColor(1, 0, 0, 0.6)
    text:SetShadowOffset(0, 0)
end

-- primary is true for the one button that matters most.
function ns.Button(parent, name, text, width, height, point, x, y, onClick, primary)
    local style = primary and PRIMARY or PLAIN
    local button = CreateFrame("Button", name, parent, "BackdropTemplate")
    button:SetSize(width, height)
    button:SetPoint(point, x, y)
    button:SetNormalFontObject(primary and "GameFontHighlightLarge" or "GameFontHighlightSmall")
    button:SetText(text)
    button:SetPushedTextOffset(1, -1)
    local label = button.GetFontString and button:GetFontString()
    if label then
        label:SetTextColor(1, 0.84, 0.84)
    end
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
    ns.Box(frame, { 0.07, 0.07, 0.08 }, 0.95, { 0.36, 0.06, 0.06 })

    local glow = ns.Glow(frame, "BACKGROUND", 0.25) -- red light from above
    glow:SetPoint("TOPLEFT", 1, -1)
    glow:SetPoint("TOPRIGHT", -1, -1)
    glow:SetHeight(70)

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(TITLE_HEIGHT)
    ns.Fill(header, "BACKGROUND", { 0.11, 0.06, 0.07 }, 0.85):SetAllPoints()
    local line = ns.Fill(header, "ARTWORK", { 0.63, 0.09, 0.09 }, 0.9)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    local heading = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("LEFT", 12, 0)
    ns.Haunt(heading, 16)
    heading:SetText(title)
    ns.Button(header, nil, "x", 20, 20, "TOPRIGHT", -4, -4, function()
        frame:Hide()
    end)
    frame.header = header
    return frame
end
