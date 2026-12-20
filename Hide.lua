-- Hides the things that give hiders away, and puts every player's own settings back afterwards.
--
-- db.saved holds the player's own settings. db.changed is true while ours are in their place, and nothing is
-- saved then, so our settings can never be mistaken for theirs.

local _, ns = ...
local Ask = ns.Ask

local Hide = {}
ns.Hide = Hide

local SETTINGS = { "nameplateShowFriendlyPlayers", "nameplateShowFriends", "UnitNameFriendlyPlayerName" }
local MAP_FRAMES = { "Minimap", "MinimapCluster" }
-- Protected: addons can't touch these in combat, so the game is given a rule to hide them by.
local GROUP_FRAMES = { "CompactRaidFrameManager", "CompactRaidFrameContainer", "CompactPartyFrame", "PartyFrame" }

local db
local active = false -- the frames are hidden
local waiting        -- "apply" or "restore", to do when combat ends
local cover

function Hide.Load(saved)
    db = saved
end

local function read(name)
    local value = Ask(C_CVar.GetCVar, name)
    return type(value) == "string" and value or nil
end

function Hide.Save()
    if db.changed then
        return
    end
    db.saved = {}
    for _, name in ipairs(SETTINGS) do
        db.saved[name] = read(name)
    end
end

-- Returns true if every setting is the player's own again.
local function settingsBack()
    local all = true
    for name, value in pairs(db.saved or {}) do
        pcall(C_CVar.SetCVar, name, value)
        all = all and read(name) == value
    end
    if all then
        db.changed = nil
    end
    return all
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
    db.changed = true
    for name in pairs(db.saved) do
        pcall(C_CVar.SetCVar, name, "0")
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
    if not active and not db.changed then
        db.shown = nil
        return
    elseif InCombatLockdown() then
        waiting = "restore"
        return
    end
    settingsBack()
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
    if db.changed then
        settingsBack()
    end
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
