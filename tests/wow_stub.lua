-- A small stand-in for the WoW client, so the addon's Lua can run outside the game.
-- It proves the addon's own logic. It proves nothing about how WoW Forever really behaves.

STUB = {
    now = 1000, server = 500000, raid = {}, frames = {}, printed = {}, chat = {}, out = {}, notices = {},
    cvars = {
        nameplateShowFriendlyPlayers = "1", UnitNameFriendlyPlayerName = "1", Sound_EnableAllSound = "1",
        Sound_EnableMusic = "0", Sound_EnableSFX = "1", Sound_MusicVolume = "0.20999999642372", Sound_SFXVolume = "0.9",
        -- No UnitNameFriendlyMinionName: it stands for a setting this version of the game doesn't have.
        enablePings = "1", UnitNameFriendlyPetName = "1", UnitNameFriendlyGuardianName = "1",
        UnitNameFriendlyTotemName = "1", nameplateShowFriendlyPets = "1", nameplateShowFriendlyGuardians = "1",
        nameplateShowFriendlyTotems = "1", nameplateShowFriendlyMinions = "1", UnitNameNPC = "1",
        UnitNameHostleNPC = "1", UnitNameInteractiveNPC = "1", UnitNameFriendlySpecialNPCName = "1",
        UnitNameNonCombatCreatureName = "1",
    },
    sounds = {}, tracks = {},
    combat = false, buffs = {}, flags = {}, protectedTouched = {},
    ignored = {}, ignoreCalls = 0, -- the ignore list is kept by the server, so changes land a moment later
    ignoreLater = {},
}

local function noop() end
local methods = {}
local PROTECTED = { CompactRaidFrameManager = true, CompactRaidFrameContainer = true, PartyFrame = true }

local function touch(frame)
    if STUB.combat and PROTECTED[frame.name or ""] then
        table.insert(STUB.protectedTouched, frame.name)
    end
end

function methods:RegisterEvent(event) self.events[event] = true end
function methods:SetScript(kind, fn) self.scripts[kind] = fn end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:GetStringHeight() return 14 end
function methods:SetAlpha(alpha) self.alphaSet = alpha end
function methods:Show() touch(self) self.shown = true end
function methods:Hide()
    touch(self)
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetFrameStrata(strata) self.strata = strata end
function methods:SetFrameLevel(level) self.level = level end
function methods:EnableMouse(on) self.mouse = on end
function methods:SetValue(value) self.value = value end
function methods:GetValue() return self.value end
function methods:SetShown(shown) if shown then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:CreateFontString(name) return CreateFrame("FontString", name) end
function methods:CreateTexture(name) return CreateFrame("Texture", name) end

local meta = { __index = function(_, key)
    return methods[key] or (type(key) == "string" and key:match("^%u") and noop) or nil
end }

function CreateFrame(_, name)
    local frame = setmetatable({ name = name, events = {}, scripts = {}, shown = true }, meta)
    table.insert(STUB.frames, frame)
    if name then
        _G[name] = frame
    end
    return frame
end

for _, name in ipairs({ "UIParent", "WorldFrame", "Minimap", "MinimapCluster", "WorldMapFrame", "RaidWarningFrame",
    "CompactRaidFrameManager", "CompactRaidFrameContainer", "PartyFrame" }) do
    CreateFrame("Frame", name)
end

function STUB.fire(event, ...)
    for _, frame in ipairs(STUB.frames) do
        if frame.events[event] then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

function STUB.tick(elapsed)
    local later = STUB.ignoreLater
    STUB.ignoreLater = {}
    for _, change in ipairs(later) do
        STUB.ignored[change[1]] = change[2]
    end
    for _, frame in ipairs(STUB.frames) do
        if frame.scripts.OnUpdate and frame.shown then
            frame.scripts.OnUpdate(frame, elapsed)
        end
    end
end

function STUB.click(name)
    local frame = assert(_G[name], "no frame named " .. name)
    assert(frame.shown, name .. " isn't shown")
    frame.scripts.OnClick(frame, "LeftButton")
end

local function member(unit)
    local index = unit:match("^raid(%d+)$")
    if index then
        return STUB.raid[tonumber(index)]
    end
    local guid = STUB.me
    if unit ~= "player" then
        guid = STUB[unit]
    end
    for _, player in ipairs(STUB.raid) do
        if player.guid == guid then
            return player
        end
    end
end

function UnitGUID(unit)
    if unit == "player" then return "Player-" .. STUB.me end
    local player = member(unit)
    return player and "Player-" .. player.guid
end
function UnitName(unit)
    local player = member(unit)
    if player then return player.first, player.surname end
end
function GetUnitName(unit)
    local player = member(unit)
    if player then return player.first .. "-" .. player.surname end
end
function UnitExists(unit) return STUB[unit] ~= nil end
function UnitIsConnected(unit) return member(unit).online end
function UnitIsVisible(unit) return member(unit).visible ~= false end
function UnitIsGroupLeader(unit) return member(unit).leader or false end
function UnitIsGroupAssistant(unit) return member(unit).assistant or false end
function UnitPosition(unit)
    if STUB.noPositions then return nil end
    local player = member(unit)
    return player.y, player.x, 0, player.map or 0
end
function CheckInteractDistance() return STUB.duel end
function IsInRaid() return #STUB.raid > 0 end
function IsInGroup() return #STUB.raid > 0 end
function GetNumGroupMembers() return #STUB.raid end
function InCombatLockdown() return STUB.combat end
function GetTime() return STUB.now end
function GetServerTime() return math.floor(STUB.server) end
function IsMounted() return STUB.flags.mounted or false end
function GetUnitSpeed()
    local s = STUB.speed or {}
    return s.current or 0, s.run or 7, s.flight or 7, s.swim or 4.722
end
function IsStealthed() return STUB.flags.stealth or false end
function UnitOnTaxi() return STUB.flags.taxi or false end
function IsInInstance() return STUB.flags.instance or false, "none" end
function UnitIsDeadOrGhost() return STUB.flags.dead or false end
function UnitIsFeignDeath() return STUB.flags.feign or false end
function GetMouseFoci() return { STUB.focusFrame or WorldFrame } end
function RegisterStateDriver(frame) touch(frame) frame.shown = false end
function UnregisterStateDriver(frame) touch(frame) end
function RaidNotice_AddMessage(_, text) table.insert(STUB.notices, text) end
function PlaySound() end
function PlaySoundFile(file, channel)
    assert(channel == "SFX")
    table.insert(STUB.sounds, { file = file, at = STUB.now, volume = STUB.cvars.Sound_SFXVolume })
    return true, #STUB.sounds
end
function StopSound() end
function PlayMusic(file)
    STUB.music = file
    table.insert(STUB.tracks, { file = file, at = STUB.now, volume = STUB.cvars.Sound_MusicVolume })
end
function StopMusic() STUB.music = nil end
function strtrim(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
function print(text) table.insert(STUB.printed, text) end

SOUNDKIT = { RAID_WARNING = 1 }
ChatTypeInfo = { RAID_WARNING = {} }
UNKNOWNOBJECT = "Unknown"
SlashCmdList = {}
C_CVar = {
    GetCVar = function(name) return STUB.cvars[name] end,
    SetCVar = function(name, value) if not STUB.cvarsLocked then STUB.cvars[name] = value end end,
}
C_FriendList = {
    AddIgnore = function(name)
        STUB.ignoreCalls = STUB.ignoreCalls + 1
        if not STUB.ignoreFull then table.insert(STUB.ignoreLater, { name, true }) end
    end,
    DelIgnore = function(name) table.insert(STUB.ignoreLater, { name, nil }) end,
    IsIgnored = function(name) return STUB.ignored[name] == true end,
}
C_Spell = { GetSpellName = function(id) return "Spell " .. id end }
C_UnitAuras = { GetAuraDataByIndex = function(_, i) return STUB.buffs[i] end }
C_ChatInfo = {
    RegisterAddonMessagePrefix = noop,
    InChatMessagingLockdown = function() return false end,
    SendChatMessage = function(text, channel)
        assert(#text <= 255, "chat message too long")
        table.insert(STUB.chat, { text = text, channel = channel })
    end,
    SendAddonMessage = function(prefix, text, channel)
        assert(prefix == "HideNseek" and channel == "RAID" and #text <= 255, "bad addon message")
        if STUB.throttled then return 3 end
        table.insert(STUB.out, text)
        return 0
    end,
}
