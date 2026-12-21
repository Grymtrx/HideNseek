-- Hides the things that give hiders away, and puts every player's own settings back afterwards.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

local NAMES = {
    "nameplateShowFriendlyPlayers", "nameplateShowFriends", "UnitNameFriendlyPlayerName",
    "enablePings", -- a ping would point the way to a hider
    -- Pets and minions give away where their owner is.
    "UnitNameFriendlyPetName", "UnitNameFriendlyGuardianName", "UnitNameFriendlyTotemName",
    "UnitNameFriendlyMinionName", "nameplateShowFriendlyPets", "nameplateShowFriendlyGuardians",
    "nameplateShowFriendlyTotems", "nameplateShowFriendlyMinions",
    -- NPC names, so hiders can blend in. "Hostle" is how the game spells it.
    "UnitNameNPC", "UnitNameHostleNPC", "UnitNameInteractiveNPC", "UnitNameFriendlySpecialNPCName",
    "UnitNameNonCombatCreatureName",
}
local settings = ns.Settings.New("saved", "changed", NAMES)
local MAP_FRAMES = { "Minimap", "MinimapCluster" }
-- Protected: addons can't touch these in combat, so the game is given a rule to hide them by.
local GROUP_FRAMES = { "CompactRaidFrameManager", "CompactRaidFrameContainer", "CompactPartyFrame", "PartyFrame" }

local db
local active = false -- the frames are hidden
local waiting        -- "apply" or "restore", to do when combat ends
local cover

function Hide.Load(saved)
    db = saved
    settings:Load(saved)
end

function Hide.Save()
    settings:Save()
end

local function coverMap()
    if not WorldMapFrame then
        return
    end
    if not cover then
        cover = CreateFrame("Frame", "HideNseekMapCover", WorldMapFrame)
        cover:SetAllPoints()
        cover:SetFrameStrata("FULLSCREEN_DIALOG")
        cover:EnableMouse(true)
        cover:EnableMouseWheel(true)
        cover:SetScript("OnMouseWheel", function() end)
        local fill = cover:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(0, 0, 0, 1)
        local text = cover:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        text:SetPoint("CENTER")
        text:SetText("No map during hide and seek")
    end
    cover:Show()
end

local function eachFrame(names, fn)
    for _, name in ipairs(names) do
        if _G[name] then
            fn(_G[name], name)
        end
    end
end

function Hide.Apply()
    if active then
        waiting = nil
        return
    elseif InCombatLockdown() then
        waiting = "apply"
        return
    end
    waiting = nil
    Hide.Save()
    for _, name in ipairs(NAMES) do
        settings:Set(name, "0")
    end
    active = true
    -- Kept through a reload: right after one, the raid frames might not be up yet, and would look unused.
    local first = not db.shown
    db.shown = db.shown or {}
    eachFrame(MAP_FRAMES, function(frame, name)
        if first then
            db.shown[name] = frame:IsShown() and true or false
        end
        frame:Hide()
    end)
    eachFrame(GROUP_FRAMES, function(frame, name)
        if first then
            db.shown[name] = frame:IsShown() and true or false
        end
        RegisterStateDriver(frame, "visibility", "hide")
    end)
    coverMap()
end

function Hide.Restore()
    waiting = nil
    if not active and not settings:Changed() then
        db.shown = nil
        return
    elseif InCombatLockdown() then
        waiting = "restore"
        return
    end
    settings:Restore()
    if active then
        active = false
        eachFrame(MAP_FRAMES, function(frame, name)
            if db.shown[name] then
                frame:Show()
            end
        end)
        eachFrame(GROUP_FRAMES, function(frame, name)
            UnregisterStateDriver(frame, "visibility")
            if db.shown[name] and IsInGroup() then
                frame:Show()
            end
        end)
        if cover then
            cover:Hide()
        end
    end
    db.shown = nil
end

-- An addon that gets unticked in the AddOns list never runs again, so it leaves nothing changed behind.
function Hide.Logout()
    settings:Restore()
end

function Hide.CombatEnded()
    if waiting == "apply" then
        Hide.Apply()
    elseif waiting == "restore" then
        Hide.Restore()
    end
end

-- Other addons and the game can bring maps back, so keep putting them away.
function Hide.Tick()
    if not active or InCombatLockdown() then
        return
    end
    eachFrame(MAP_FRAMES, function(frame)
        if frame:IsShown() then
            frame:Hide()
        end
    end)
    if BattlefieldMapFrame and BattlefieldMapFrame:IsShown() then -- the small zone map shows the raid too
        BattlefieldMapFrame:Hide()
    end
    if not cover then
        coverMap()
    end
end
