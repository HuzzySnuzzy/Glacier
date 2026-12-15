-- ModuleScript: Zombies/Song -- the hidden song
--
-- A FEW THINGS HIDDEN ON A MAP -- three, as a rule -- each a part or model
-- tagged ZombieSongEgg. Hold use on one: nothing says it can be used (no
-- prompt, no outline: UseHidden), you have to find it. It gives the easter
-- egg's sound (zombies_egg) where it is, and is done for the game. The last
-- one found starts the map's song for everyone: the map model's Song
-- attribute (an asset id), else DEFAULT_SONG. A new game puts them back and
-- stops the song.

local Song = {}
Song.__index = Song

local TAG = "ZombieSongEgg"
local DEFAULT_SONG = "rbxassetid://131238313348302"
local EGG_SOUND = "zombies_egg"
local HOLD = 0.3

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	return inst:GetPivot().Position
end

-- env: tagged, useable, sound, eventAll (the mode's EXTRA_ENV).
function Song.new(map, env)
	local self = setmetatable({ env = env, map = map, eggs = {}, total = 0, found = 0, playing = false }, Song)
	for _, inst in ipairs(env.tagged(map, TAG)) do
		self.eggs[inst] = { inst = inst, found = false }
		self.total += 1
		env.useable(inst, "Use", "", false, HOLD)
		-- No prompt, no outline: it is a secret.
		inst:SetAttribute("UseHidden", true)
	end
	self:Refresh()
	return self
end

function Song:Any()
	return self.total > 0
end

function Song:Refresh()
	for inst, rec in pairs(self.eggs) do
		inst:SetAttribute("UseEnabled", not rec.found)
	end
end

-- The map's own song, or the default.
function Song:songId()
	local own = self.map and self.map:GetAttribute("Song")
	local digits = own ~= nil and string.match(tostring(own), "%d+") or nil
	return digits and ("rbxassetid://" .. digits) or DEFAULT_SONG
end

-- +use. True when it was one of the song's, so the mode looks no further.
function Song:OnUsed(_plr, inst)
	local rec = nil
	for egg, r in pairs(self.eggs) do
		if inst == egg or inst:IsDescendantOf(egg) then rec = r end
	end
	if not rec then return false end
	if rec.found then return true end
	rec.found = true
	self.found += 1
	self.env.sound(EGG_SOUND, centreOf(rec.inst))
	self:Refresh()
	if self.found >= self.total and not self.playing then
		self.playing = true
		self.env.eventAll("song", self:songId())
	end
	return true
end

-- A new game: all hidden again, the song stopped.
function Song:Reset()
	for _, rec in pairs(self.eggs) do rec.found = false end
	self.found = 0
	if self.playing then self.env.eventAll("song_stop") end
	self.playing = false
	self:Refresh()
end

return Song
