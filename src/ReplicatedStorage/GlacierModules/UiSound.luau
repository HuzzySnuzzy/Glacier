-- ModuleScript: UiSound (client)
-- SOUNDS THAT ARE NOWHERE: heard by you alone, from no place in the world --
-- a hit, a medal, a rank up, the clock running out, the menus. By their key
-- in SoundKeys (a pack's own too), always at their own speed: slow motion is
-- for what is in the world.
--
--   UiSound.Play("medal")          once; true if it played
--   UiSound.Tick("clock_low", left, "lobby")   once as each of the last ten
--                                  seconds comes up; true when it does
--   UiSound.Loop("my_hum", on, "mine")   round and round while it is on
--   UiSound.Stop("medal")          cut short
--   UiSound.Menu("move")           a menu's: "move" (onto another line),
--                                  "click", "back", "error" (it was refused)
--   UiSound.Notify("asks")         a note coming up: "asks" something of you, or
--                                  "tells" you something (deeper)
--   UiSound.Rank("low")            a rank up's: "low", "medium", "high"
--   UiSound.Hit(info)              a hit's: { headshot, killed, healed }
--
-- What a key may say of itself, on top of what every key has:
--   voices  how many of it may be heard at once (1: the next cuts it off)
--   gap     seconds before it plays again: what comes sooner is dropped
--   cut     seconds of it that are played, once: the rest is left off
--   by      a setting that is its volume, times Master
--   on      a setting that turns it off
-- One with several ids plays them in turn, at random, never the same twice.
--
-- Plain Lua 5.1 (tools/test_uisound.lua runs it outside Roblox).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService      = game:GetService("SoundService")

local Modules   = ReplicatedStorage:WaitForChild("GlacierModules")
local Config    = require(Modules:WaitForChild("Config"))
local SoundKeys = require(Modules:WaitForChild("SoundKeys"))

local UiSound = {}

local folder = nil
local loops = {}       -- [key] = { [who asked for it] = true }
local playing = {}     -- [key] = { sounds = { [id] = { Sound, ... } }, turn, at, last }

local function setting(name)
	if type(name) ~= "string" then return nil end
	local v = Config[name]
	if v == nil and Config.Values then v = Config.Values[name] end
	return v
end

-- How loud it is by the settings, 0 for not at all.
function UiSound.Level(key)
	local def = SoundKeys.Defs[key]
	if not def or setting("cl_soundsEnabled") == false then return 0 end
	if def.on and setting(def.on) == false then return 0 end
	local level = (tonumber(def.volume) or 0.5) * (tonumber(setting("volume")) or 1)
	if def.by then level = level * (tonumber(setting(def.by)) or 1) end
	return math.max(0, math.min(level, 10))
end

local function voice(key, def, id)
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "GlacierUiSounds"
		folder.Parent = SoundService
		playing = {}
	end
	local p = playing[key]
	if not p then
		p = { sounds = {}, turn = 0 }
		playing[key] = p
	end
	local list = p.sounds[id]
	if not list then
		list = {}
		p.sounds[id] = list
	end
	p.turn = p.turn % math.max(math.floor(tonumber(def.voices) or 1), 1) + 1
	local s = list[p.turn]
	if not s then
		s = Instance.new("Sound")
		s.Name = key
		s.SoundId = id
		s.Parent = folder
		list[p.turn] = s
	end
	return s
end

local function each(key, fn)
	local p = playing[key]
	if not p then return end
	for _, list in pairs(p.sounds) do
		for _, s in pairs(list) do fn(s) end
	end
end

-- `volume`: times what it would be.
function UiSound.Play(key, volume)
	local def = SoundKeys.Defs[key]
	local n = def and type(def.ids) == "table" and #def.ids or 0
	if n == 0 then return false end
	local level = UiSound.Level(key) * (tonumber(volume) or 1)
	if level <= 0 then return false end
	local now, p = os.clock(), playing[key]
	if p and p.at and now - p.at < (tonumber(def.gap) or 0) then return false end
	local i = math.random(1, n)
	if n > 1 and p and p.last == i then i = i % n + 1 end
	local one = (tonumber(def.voices) or 1) <= 1
	if one and n > 1 then each(key, function(s) s:Stop() end) end
	local s = voice(key, def, def.ids[i])
	p = playing[key]
	p.at, p.last = now, i
	s.Looped = false
	s.Volume = level
	s.PlaybackSpeed = tonumber(def.speed) or 1
	s.TimePosition = 0
	s:Play()
	local cut = tonumber(def.cut)
	if cut then
		task.delay(cut, function()
			-- (Unless it has been played again since.)
			if p.at == now and p.last == i then s:Stop() end
		end)
	end
	return true
end

function UiSound.Stop(key)
	each(key, function(s) s:Stop() end)
end

-- A COUNTDOWN, asked every frame with the seconds left (nil: none is on). Once
-- as each whole second comes up, as a clock shows it (3.2 left is "4"), from
-- `from` (10) down to 1. Come upon in the middle of a second -- a menu closed,
-- a match joined -- it waits for the next. True when it is a new second, for
-- the number on the screen to change with it.
local START = 0.3          -- this far into a second is still its start
local counts = {}          -- [key] = { [who] = the second it is }

function UiSound.Tick(key, left, who, from)
	who = who or "any"
	local at = counts[key]
	if not at then
		at = {}
		counts[key] = at
	end
	left = tonumber(left)
	if not left then
		at[who] = nil
		return false
	end
	local second, was = math.ceil(left), at[who]
	if second == was then return false end
	at[who] = second
	if second >= 1 and second <= (from or 10) and (was or second - left < START) then UiSound.Play(key) end
	return true
end

-- `who` asks for it: it plays for as long as any of them does. (Asked as often
-- as you like: it starts once, and follows the settings.)
function UiSound.Loop(key, on, who)
	who = who or "any"
	local wants = loops[key]
	if on then
		if not wants then
			wants = {}
			loops[key] = wants
		end
		wants[who] = true
	elseif wants then
		wants[who] = nil
	end
	local p = playing[key]
	if not wants or next(wants) == nil then
		if p and p.looping then
			p.looping = nil
			UiSound.Stop(key)
		end
		return
	end
	local def = SoundKeys.Defs[key]
	local id = def and type(def.ids) == "table" and def.ids[1]
	if not id then return end
	local level = UiSound.Level(key)
	if p and p.looping then
		if p.looping.Volume ~= level then p.looping.Volume = level end
		return
	end
	local s = voice(key, def, id)
	s.Looped = true
	s.Volume = level
	s.PlaybackSpeed = tonumber(def.speed) or 1
	s:Play()
	playing[key].looping = s
end

--=====================================================================
-- THE MENUS
--=====================================================================

-- One press is many things at once -- the button, the page it opens, the line
-- the pointer is then on. The most telling of them is heard, once.
local MENU = { move = 1, click = 2, back = 3, error = 4 }
local AFTER = 0.12         -- seconds a press goes on covering what moves with it
local waiting, pressedAt = nil, -10

function UiSound.Menu(what)
	if not MENU[what] then return end
	if waiting then
		if MENU[what] > MENU[waiting] then waiting = what end
		return
	end
	waiting = what
	task.delay(0, function()
		local now = os.clock()
		what, waiting = waiting, nil
		if what == "move" then
			if now - pressedAt < AFTER then return end
		else
			pressedAt = now
		end
		UiSound.Play("ui_" .. what)
	end)
end

-- (Both at once are the one that asks.)
local asked = -10
function UiSound.Notify(what)
	local now = os.clock()
	if what == "asks" then
		asked = now
		UiSound.Stop("ui_notify_low")
		return UiSound.Play("ui_notify")
	end
	if now - asked < 0.4 then return false end
	return UiSound.Play("ui_notify_low")
end

--=====================================================================
-- RANKS AND HITS
--=====================================================================

-- A rank and a gun's level can come from the same kill: the bigger of them.
local RANKS = { low = 1, medium = 2, high = 3 }
local OVER = 2.5           -- seconds one is not cut short by a lesser
local rank = { size = 0, at = -10 }

function UiSound.Rank(size)
	local n = RANKS[size]
	if not n then return false end
	local now = os.clock()
	if now - rank.at < OVER and rank.size >= n then return false end
	for name in pairs(RANKS) do UiSound.Stop("rankup_" .. name) end
	rank.size, rank.at = n, now
	return UiSound.Play("rankup_" .. size)
end

function UiSound.Hit(info)
	if type(info) ~= "table" or info.healed then return false end
	return UiSound.Play(info.headshot and "hitmarker_crit" or "hitmarker")
end

return UiSound
