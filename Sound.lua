-- Music and sound effects. They're the game's own files, so nothing extra is downloaded.
--
-- An addon can't choose how loud one sound is, only move the player's own volume sliders. So for a round the
-- music and effects sliders are borrowed, and given back once the last sound has finished.

local _, ns = ...
local C = ns.Config

local Sound = {}
ns.Sound = Sound

local EFFECTS = { -- file, and length in seconds
    hide = { 569423, 1.9 },     -- Rogue Stealth: hiding begins
    release = { 565564, 4.0 },  -- Troll Gong: the seekers are let loose
    found = { 551682, 3.6 },    -- Headless Horseman Laugh
    cheat = { 546623, 3.1 },    -- C'Thun: "You will betray..."
    victory = { 567495, 12.0 }, -- Horde Victory Fanfare: the round is over
    prize = { 567413, 0.6 },    -- Loot Gold: the winners are shown
}
local PLAYLIST = { { 53234, 62.1 }, { 53235, 60.0 }, { 53232, 39.7 }, { 53217, 85.6 }, { 539003, 47.6 } }
local FINAL = { 53254, 84.4 } -- Zul'Gurub Voodoo: the last 30 seconds
local PRIZE_AFTER = 2         -- seconds into the fanfare

local sliders = ns.Settings.New("soundSaved", "soundChanged",
    { "Sound_EnableMusic", "Sound_EnableSFX", "Sound_MusicVolume", "Sound_SFXVolume" })

local db
local running = false -- the sliders are ours, and sounds may play
local playing         -- "playlist" or "final", or nil for no music
local fade            -- moving from the playlist to the final track: when it started
local nextTrackAt, lastTrack
local order = {}
local later = {}      -- effects waiting their turn
local handle          -- the last effect, so it can be cut off
local busyUntil = 0
local doneAt          -- when to give the sliders back

function Sound.Load(saved)
    db = saved
    sliders:Load(saved)
end

function Sound.On()
    return not db.mute
end

---------------------------------------------------------------- effects

local function play(name)
    local effect = EFFECTS[name]
    local _, _, played = pcall(PlaySoundFile, effect[1], "SFX")
    handle = played
    busyUntil = GetTime() + effect[2]
end

function Sound.Play(name)
    if running then
        play(name)
    end
end

---------------------------------------------------------------- music

-- How loud this player wants the music during a round, 0 to 1. The scoreboard has a slider for it.
function Sound.Level()
    return db.musicLevel or C.VOLUME
end

local function setVolume(share)
    sliders:Set("Sound_MusicVolume", ("%.2f"):format(Sound.Level() * share))
end

local function startTrack(track)
    StopMusic() -- or the old one can carry on underneath
    pcall(PlayMusic, track[1])
    db.music = true
end

local function stopMusic()
    if db.music then
        StopMusic()
        db.music = nil
    end
    playing, fade, nextTrackAt = nil, nil, nil
end

-- Every track once in a random order, then again, and never the same one twice in a row.
local function nextTrack()
    if #order == 0 then
        for i = 1, #PLAYLIST do
            table.insert(order, math.random(#order + 1), i)
        end
        if order[#order] == lastTrack then
            order[1], order[#order] = order[#order], order[1]
        end
    end
    lastTrack = table.remove(order)
    startTrack(PLAYLIST[lastTrack])
    nextTrackAt = GetTime() + PLAYLIST[lastTrack][2] - 0.25 -- just before the game would loop it
end

local function tickMusic()
    local now = GetTime()
    if fade then
        local age = now - fade
        if age < C.MUSIC_FADE then
            setVolume(1 - age / C.MUSIC_FADE)
        else
            if playing ~= "final" then
                playing, nextTrackAt = "final", nil
                setVolume(0)
                startTrack(FINAL)
            end
            setVolume(math.min(1, age / C.MUSIC_FADE - 1))
            if age >= 2 * C.MUSIC_FADE then
                fade = nil
            end
        end
    elseif playing == "playlist" and now >= nextTrackAt then
        nextTrack()
    end
end

---------------------------------------------------------------- the round

-- Stops everything and gives the sliders back, at once.
function Sound.Quiet()
    stopMusic()
    if running and handle then
        pcall(StopSound, handle, 500)
    end
    later, handle, doneAt, running = {}, nil, nil, false
    sliders:Restore()
end

-- Called all through a round, for someone who's playing in it.
function Sound.Update(phase, secondsLeft)
    if db.mute or ns.Settings.Read("Sound_EnableAllSound") == "0" then -- all sound off stays off
        return
    end
    if not running or doneAt then
        running, doneAt, later = true, nil, {}
        sliders:Save()
        sliders:Set("Sound_EnableMusic", "1")
        sliders:Set("Sound_EnableSFX", "1")
        sliders:Set("Sound_SFXVolume", ("%.2f"):format(C.VOLUME))
        setVolume(1)
    end
    local final = phase == "settling" or (phase == "seeking" and secondsLeft <= C.FINAL_TIME)
    if not playing and not fade then
        if final then -- back from a reload
            playing = "final"
            startTrack(FINAL)
        else
            playing = "playlist"
            nextTrack()
        end
    elseif final and playing == "playlist" and not fade then
        fade = GetTime()
    end
end

-- won: somebody did, so there's a fanfare. It waits for a laugh that's still going.
function Sound.Finish(won)
    if not running then
        return
    elseif not won then
        return Sound.Quiet()
    end
    stopMusic()
    setVolume(1)
    local at = math.max(GetTime(), busyUntil)
    later = { { "victory", at }, { "prize", at + PRIZE_AFTER } }
    doneAt = at + EFFECTS.victory[2] + 0.5
end

-- Ten times a second.
function Sound.Tick()
    if not running then
        return
    end
    tickMusic()
    while later[1] and GetTime() >= later[1][2] do
        play(table.remove(later, 1)[1])
    end
    if doneAt and GetTime() >= doneAt then
        handle = nil
        Sound.Quiet()
    end
end

function Sound.SetLevel(level)
    db.musicLevel = math.max(0, math.min(1, level))
    if running and not fade then -- a fade is already moving the volume, from this level
        setVolume(1)
    end
end

function Sound.SetOn(on)
    db.mute = not on or nil
    if not on then
        Sound.Quiet()
    end
end

-- The game can keep playing our music through a reload.
function Sound.Arrived()
    if not running then
        stopMusic()
        sliders:Restore()
    end
end

function Sound.Logout()
    stopMusic()
    sliders:Restore()
end
