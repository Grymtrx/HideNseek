-- The seekers' black screen while hiders hide.

local _, ns = ...

local Blackout = {}
ns.Blackout = Blackout

local FADE = 1 -- seconds

local frame
local want, left = 0, 0

local function build()
    -- No parent, so hiding the interface (Alt-Z) doesn't hide it.
    frame = CreateFrame("Frame", "HideNseekBlackout")
    frame:SetAllPoints(WorldFrame)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetFrameLevel(9000)
    frame:EnableMouse(true) -- nothing under it can be pointed at
    local fill = frame:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0, 0, 0, 1)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    frame.text:SetPoint("CENTER")
    ns.Haunt(frame.text, 40)
    frame.alpha = 0
    frame:SetAlpha(0)
    frame:Hide()
    frame:SetScript("OnUpdate", function(self, elapsed)
        local step = elapsed / FADE
        if self.alpha < want then
            self.alpha = math.min(want, self.alpha + step)
        else
            self.alpha = math.max(want, self.alpha - step)
        end
        self:SetAlpha(self.alpha)
        self.text:SetText(want == 1 and ("The hiders are hiding\nStay where you are\n" .. left) or "Go find them!")
        if self.alpha == 0 and want == 0 then
            self:Hide()
        end
    end)
end

-- at once: skip the fade, for someone who reloaded to get rid of it.
function Blackout.Show(secondsLeft, atOnce)
    if not frame then
        build()
    end
    left = secondsLeft
    if want == 1 then
        return
    end
    want = 1
    if atOnce then
        frame.alpha = 1
        frame:SetAlpha(1)
    end
    frame:Show()
end

function Blackout.Hide()
    want = 0
end
