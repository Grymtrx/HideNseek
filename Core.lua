-- Saved data, events and commands.

local addonName, ns = ...

local function every(seconds, fn)
    local wait = 0
    return function(elapsed)
        wait = wait - elapsed
        if wait <= 0 then
            wait = seconds
            fn()
        end
    end
end

local jobs = {
    ns.Watch.Frame,
    every(0.1, function()
        ns.Net.Flush()
        ns.Watch.Tick()
        ns.Announce.Tick()
        ns.Sound.Tick()
    end),
    every(0.2, function()
        ns.Window.Refresh()
        ns.HotCold.Refresh()
    end),
    every(0.5, function()
        ns.Game.Tick()
        ns.Hide.Tick()
    end),
}

local loaded = false
local on = {}

function on.ADDON_LOADED(name)
    if name ~= addonName then
        return
    end
    HideNseekCharDB = HideNseekCharDB or {}
    ns.Hide.Load(HideNseekCharDB)
    ns.Sound.Load(HideNseekCharDB)
    ns.Game.Load(HideNseekCharDB)
    ns.Silence.Load(HideNseekCharDB)
    C_ChatInfo.RegisterAddonMessagePrefix(ns.Net.PREFIX)
    loaded = true
end

function on.PLAYER_ENTERING_WORLD(login, reload) ns.Game.Arrived(login or reload) end
function on.PLAYER_LOGOUT()
    ns.Hide.Logout()
    ns.Sound.Logout()
end
function on.PLAYER_REGEN_ENABLED() ns.Hide.CombatEnded() end
function on.GROUP_ROSTER_UPDATE() ns.Roster.Update() end
function on.GLOBAL_MOUSE_DOWN() ns.Watch.MouseDown() end
function on.GLOBAL_MOUSE_UP() ns.Watch.MouseUp() end
function on.PLAYER_TARGET_CHANGED() ns.Watch.TargetChanged() end
function on.PLAYER_FOCUS_CHANGED() ns.Watch.FocusChanged() end
function on.AUTOFOLLOW_BEGIN(name) ns.Watch.Following(name) end
function on.AUTOFOLLOW_END() ns.Watch.StoppedFollowing() end
function on.CHAT_MSG_RAID_WARNING(text) ns.Announce.HeardWarning(text) end

function on.CHAT_MSG_ADDON(prefix, text, channel, sender)
    if ns.Plain(prefix) == ns.Net.PREFIX and ns.Plain(channel) == "RAID" and ns.Plain(text) then
        ns.Game.Receive(text, ns.Plain(sender))
    end
end

local frame = CreateFrame("Frame", "HideNseekEvents")
for event in pairs(on) do
    pcall(frame.RegisterEvent, frame, event) -- some may not exist on this version of the game
end
frame:SetScript("OnEvent", function(_, event, ...)
    if loaded or event == "ADDON_LOADED" then
        on[event](...)
    end
end)
frame:SetScript("OnUpdate", function(_, elapsed)
    if loaded then
        for _, job in ipairs(jobs) do
            job(elapsed)
        end
    end
end)

SLASH_HIDENSEEK1 = "/hns"
SLASH_HIDENSEEK2 = "/hidenseek"
SlashCmdList.HIDENSEEK = function(text)
    local command, rest = strtrim(text):match("^(%S*)%s*(.-)$")
    command = command:lower()
    if command == "" then
        ns.Window.Toggle()
    elseif command == "on" then
        ns.Game.SetOn(true)
        ns.Print("on. Your own settings are saved, and come back after each round.")
    elseif command == "off" then
        ns.Game.SetOn(false)
        ns.Print(InCombatLockdown() and "off. Your own settings come back when combat ends."
            or "off. Your own settings are back.")
    elseif command == "sound" then
        if rest ~= "on" and rest ~= "off" then
            return ns.Print("sound is " .. (ns.Sound.On() and "on" or "off") .. ". Type /hns sound on, or /hns sound off.")
        end
        ns.Sound.SetOn(rest == "on")
        ns.Print("sound " .. rest .. ".")
    elseif command == "stop" then
        ns.Window.Report(ns.Game.Stop())
    elseif command == "undo" then
        ns.Window.Report(ns.Game.Undo(rest))
    else
        ns.Print("/hns opens the window. Also: /hns on, /hns off, /hns sound on or off, /hns stop, /hns undo Name.")
    end
end
