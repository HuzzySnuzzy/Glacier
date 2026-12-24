-- ModuleScript: SoundClock
-- Parent: Player
--
-- EVERY SOUND AT host_timescale, for as long as it plays. A sound's speed
-- (and so its pitch) is its own times the scale -- and the scale changes in
-- the middle of sounds: a shot rings out, the last kill slows the world, the
-- shot goes on ringing. Given its speed once, as it started, it went on at
-- full speed through the slow motion, and one started in the slow motion
-- stayed slow long after it was over.
--
-- So a sound's OWN speed is told here, and it is set again each time the
-- scale changes:
--
--   SoundClock.Set(sound, own)    a Sound's or an AudioPlayer's own speed
--   SoundClock.Real(sound, speed) at that speed, however slow the game is
--   SoundClock.Track(sound)       as it was authored (Player/TimeScaleFX:
--                                 every one in the world)
--   SoundClock.Release(sound)     back to its own, and no longer followed
--
-- What is not told follows real time: menus, the chat, the HUD's cues.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local SoundClock = {}

local FASTEST = 20   -- what Roblox plays at the most

-- [sound] = { own, set }: its own speed, and the one last written.
-- (Not weak keys: Roblox may drop such an entry while its sound plays on, and
-- it would stay slow. Let go of when the sound is destroyed instead.)
local playing = {}

local function write(sound, e)
	local speed = math.clamp(e.own * GameClock.Scale(), 0, FASTEST)
	if e.set == speed then return end
	e.set = speed
	sound.PlaybackSpeed = speed
end

function SoundClock.Set(sound, own)
	local e = playing[sound]
	if not e then
		e = {}
		playing[sound] = e
		sound.Destroying:Once(function() playing[sound] = nil end)
	end
	e.own = own
	write(sound, e)
end

function SoundClock.Track(sound)
	if not playing[sound] then SoundClock.Set(sound, sound.PlaybackSpeed) end
end

function SoundClock.Real(sound, speed)
	playing[sound] = nil
	sound.PlaybackSpeed = math.clamp(speed, 0, FASTEST)
end

function SoundClock.Release(sound)
	local e = playing[sound]
	if e then SoundClock.Real(sound, e.own) end
end

GameClock.ScaleChanged:Connect(function()
	for sound, e in pairs(playing) do
		-- Somebody else gave it a speed since (a map's script): that is its own now.
		if math.abs(sound.PlaybackSpeed - e.set) > 1e-3 then e.own = sound.PlaybackSpeed end
		write(sound, e)
	end
end)

return SoundClock
