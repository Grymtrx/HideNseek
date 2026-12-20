-- Borrows some of the player's own game settings, and gives them back.
--
-- Nothing is saved while ours are in place, so our settings can never be mistaken for theirs. Both notes are
-- kept with the addon's saved data, so a reload or a crash can't lose them.

local _, ns = ...

local Settings = {}
Settings.__index = Settings
ns.Settings = Settings

-- savedKey and changedKey are where the notes go in the saved data.
function Settings.New(savedKey, changedKey, names)
    return setmetatable({ savedKey = savedKey, changedKey = changedKey, names = names }, Settings)
end

function Settings:Load(db)
    self.db = db
end

local function read(name)
    local value = ns.Ask(C_CVar.GetCVar, name)
    return type(value) == "string" and value or nil
end
Settings.Read = read

-- The game can write a number back a little differently, like 0.30000001192093 for 0.3.
local function same(a, b)
    local x, y = tonumber(a), tonumber(b)
    return a == b or (x ~= nil and y ~= nil and math.abs(x - y) < 0.001)
end

function Settings:Changed()
    return self.db[self.changedKey] == true
end

function Settings:Save()
    if self:Changed() then
        return
    end
    local saved = {}
    for _, name in ipairs(self.names) do
        saved[name] = read(name)
    end
    self.db[self.savedKey] = saved
end

function Settings:Set(name, value)
    self.db[self.changedKey] = true
    if self.db[self.savedKey][name] then -- nil if this version of the game doesn't have it
        pcall(C_CVar.SetCVar, name, value)
    end
end

function Settings:Restore()
    if not self:Changed() then
        return
    end
    local all = true
    for name, value in pairs(self.db[self.savedKey] or {}) do
        pcall(C_CVar.SetCVar, name, value)
        all = all and same(read(name), value)
    end
    if all then
        self.db[self.changedKey] = nil
    end
end
