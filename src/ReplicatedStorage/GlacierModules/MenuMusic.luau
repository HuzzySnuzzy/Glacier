-- ModuleScript: MenuMusic -- what plays over the game, on this screen: the
-- title songs while the main menu is up (Player/FrontMenu) or Zombies' lobby
-- is, the hidden song once every one of a zombies map's song eggs is found.
--
-- Heard at the music volume (Settings > Audio > Music: snd_music) times
-- the master one. One thing plays at a time; a new one takes over, the old
-- fading out as it fades in. Songs fade in and out (FADE_IN, FADE_OUT), and
-- the title songs cross into each other (CROSS seconds) -- and play on from
-- one menu to the next.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local Music = {}

-- THE TITLE SONGS: the first of a visit one of FIRST, then one of REST
-- after another, at random, never the same twice running.
Music.TITLE_FIRST = {
	"rbxassetid://99540235355808",
	"rbxassetid://9046475327",
	"rbxassetid://9046474891",
}
Music.TITLE_REST = {
	"rbxassetid://78295579624694",
	"rbxassetid://128468971620003",
	"rbxassetid://91274623683720",
	"rbxassetid://107178268830325",
	"rbxassetid://95448771173736",
	"rbxassetid://136732085144524",
}

-- How loud music is against everything else, before the settings.
local LEVEL = 0.6

-- FADES: a song fades in as it starts and out as it stops, and the title
-- songs cross: the next fades in over the last seconds of the one before.
Music.FADE_IN = 1.5
Music.FADE_OUT = 1.5
Music.CROSS = 3

Music.mode = nil      -- "title", "song" or nil
Music.serial = 0      -- counts the songs started (a new one: MenuBackdrop finds its beat afresh)
local current = nil   -- the entry playing now: { sound, fade, target, rate, onEnded, handed }
local playing = {}    -- it, and any still fading out

local function volume()
	if Config.cl_soundsEnabled == false then return 0 end
	return LEVEL * (tonumber(Config.volume) or 1) * (tonumber(Config.snd_music) or 1)
end

-- Fade an entry out over `secs`, and let it go when silent. (What comes
-- after it is no longer its to start.)
local function release(entry, secs)
	entry.handed = true
	entry.target = 0
	entry.rate = 1 / math.max(0.05, secs)
	entry.dying = true
end

local function start(id, onEnded)
	if current then release(current, Music.FADE_OUT) end
	Music.serial += 1
	local s = Instance.new("Sound")
	s.Name = "GlacierMusic"
	s.SoundId = id
	s.Volume = 0
	s.Parent = SoundService
	local entry = { sound = s, fade = 0, target = 1, rate = 1 / Music.FADE_IN, onEnded = onEnded }
	current = entry
	table.insert(playing, entry)
	s.Ended:Connect(function()
		entry.fade, entry.target, entry.dying = 0, 0, true
		if current == entry then current = nil end
		-- Over before the cross could start the next (a short one).
		if not entry.handed then
			entry.handed = true
			if entry.onEnded then entry.onEnded() end
		end
	end)
	s:Play()
end

local function pick(list, avoid)
	if #list == 0 then return nil end
	if #list == 1 then return list[1] end
	local id = list[math.random(1, #list)]
	for _ = 1, 8 do
		if id ~= avoid then break end
		id = list[math.random(1, #list)]
	end
	return id
end

-- The title songs, on and on, until Stop("title") (or something else).
function Music.Title()
	if Music.mode == "title" and current then return end
	Music.mode = "title"
	local function nextSong(last)
		if Music.mode ~= "title" then return end
		local id = pick(#Music.TITLE_REST > 0 and Music.TITLE_REST or Music.TITLE_FIRST, last)
		if id then start(id, function() nextSong(id) end) end
	end
	local id = pick(Music.TITLE_FIRST)
	if id then start(id, function() nextSong(id) end) end
end

-- One song, once (the hidden song).
function Music.Song(id)
	if type(id) ~= "string" or id == "" then return end
	Music.mode = "song"
	start(id, function()
		if Music.mode == "song" then Music.mode = nil end
	end)
end

-- Stopped, fading out -- only if it is `mode` that is playing, when one is
-- given.
function Music.Stop(mode)
	if mode and Music.mode ~= mode then return end
	Music.mode = nil
	if current then
		release(current, Music.FADE_OUT)
		current = nil
	end
end

-- How loud the music is right now, as Roblox hears it (0 to about 1000):
-- what a menu's background moves to (MenuBackdrop). The song playing now
-- (the one fading in, in a cross); else the loudest still fading out.
function Music.Loudness()
	local function read(e)
		local ok, loud = pcall(function() return e.sound.PlaybackLoudness end)
		return (ok and type(loud) == "number") and loud or 0
	end
	if current and current.sound.Parent then return read(current) end
	local most = 0
	for _, e in ipairs(playing) do most = math.max(most, read(e) * e.fade) end
	return most
end

-- The fades, the cross into the next title song, and the settings followed
-- as they change.
RunService.Heartbeat:Connect(function(dt)
	for i = #playing, 1, -1 do
		local e = playing[i]
		local s = e.sound
		-- Near its end: the next one starts, fading in, while this fades out.
		if e == current and not e.handed and e.onEnded and s.IsLoaded
			and s.TimeLength > Music.CROSS * 3 and s.TimePosition >= s.TimeLength - Music.CROSS then
			release(e, Music.CROSS)
			current = nil
			e.onEnded()
		end
		if e.fade < e.target then
			e.fade = math.min(e.target, e.fade + e.rate * dt)
		elseif e.fade > e.target then
			e.fade = math.max(e.target, e.fade - e.rate * dt)
		end
		if s.Parent then s.Volume = volume() * e.fade end
		if not s.Parent or (e.dying and e.fade <= 0) then
			table.remove(playing, i)
			if s.Parent then s:Destroy() end
			if current == e then current = nil end
		end
	end
end)

return Music
