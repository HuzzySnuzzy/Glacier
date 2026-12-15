-- ModuleScript: Zombies/Music -- what plays over the game, on this screen:
-- the title songs while the lobby is up (Lobby), the hidden song once every
-- one of a map's song eggs is found (Client, from Gamemodes/Zombies/Song).
--
-- Heard at the music volume (Settings > Audio > Music: snd_music) times
-- the master one. One thing plays at a time; a new one takes over.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))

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

Music.mode = nil      -- "title", "song" or nil
local current = nil   -- { sound }

local function volume()
	if Config.cl_soundsEnabled == false then return 0 end
	return LEVEL * (tonumber(Config.volume) or 1) * (tonumber(Config.snd_music) or 1)
end

local function start(id, onEnded)
	if current then
		current.sound:Destroy()
		current = nil
	end
	local s = Instance.new("Sound")
	s.Name = "ZombiesMusic"
	s.SoundId = id
	s.Volume = volume()
	s.Parent = SoundService
	local entry = { sound = s }
	current = entry
	s.Ended:Connect(function()
		if current ~= entry then return end
		current = nil
		s:Destroy()
		if onEnded then onEnded() end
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

-- Stopped -- only if it is `mode` that is playing, when one is given.
function Music.Stop(mode)
	if mode and Music.mode ~= mode then return end
	Music.mode = nil
	if current then
		current.sound:Destroy()
		current = nil
	end
end

-- The settings followed as they change.
RunService.Heartbeat:Connect(function()
	if current and current.sound.Parent then current.sound.Volume = volume() end
end)

return Music
