-- ModuleScript: Zombies/BeatTracker -- finding the beat in a song, from its
-- loudness alone (Sound.PlaybackLoudness, read once a frame)
--
-- 1. HITS: a jump in loudness well over the usual jump lately (log loudness
--    over a slow average of it, against the mean and spread of that over the
--    last second and a half) is a hit, each with how hard it was.
-- 2. TEMPO: the gaps between the hits of the last eight seconds, matched
--    against every tempo from MIN_BPM to MAX_BPM: the one most gaps are whole
--    beats of. Harder hits count for more, so a kick drum outweighs hats.
-- 3. WHERE THE BEAT FALLS: the hits laid on that tempo's circle, newer and
--    harder ones counting more, give the beat's phase -- and how well they
--    agree, how sure it is.
-- 4. BEATS: once sure, beats come on that grid -- on time even where a hit
--    is quiet or missing, and never twice for one. Not sure (the song just
--    started, a breakdown, silence): each hit is a beat.
--
-- Plain Lua (no Luau-only syntax): tools/test_beat_tracker.lua runs it on
-- made-up songs.

local BeatTracker = {}
BeatTracker.__index = BeatTracker

BeatTracker.MIN_BPM = 80
BeatTracker.MAX_BPM = 175
BeatTracker.WINDOW = 8          -- seconds of hits the tempo is found from
BeatTracker.FLUX_WINDOW = 1.5   -- seconds the "usual jump" is measured over
BeatTracker.REFRACTORY = 0.18   -- no two hits closer than this
BeatTracker.SURE = 0.45         -- how sure it must be to go by the grid
BeatTracker.LEAD = 0            -- seconds early to fire a grid beat (a look that takes a moment to show)
BeatTracker.QUIET = 20          -- quieter than this is silence: no hits in it
BeatTracker.MIN_JUMP = 0.12     -- the least jump (in log loudness, about 13%) that can be a hit

function BeatTracker.new()
	local self = setmetatable({}, BeatTracker)
	self:Reset()
	return self
end

-- From nothing: a new song.
function BeatTracker:Reset()
	self.avg = nil
	self.lastT = nil
	self.flux = {}
	self.hits = {}
	self.lastHit = -math.huge
	self.prevFlux = 0
	self.period = nil
	self.phase0 = nil
	self.confidence = 0
	self.bpm = nil
	self.lastEval = -math.huge
	self.lastGrid = nil
	self.count = 0
end

local function meanStd(list)
	local n = #list
	if n == 0 then return 0, 0 end
	local s = 0
	for i = 1, n do s = s + list[i][2] end
	local mean = s / n
	local v = 0
	for i = 1, n do
		local d = list[i][2] - mean
		v = v + d * d
	end
	return mean, math.sqrt(v / n)
end

-- The tempo and the beat's phase, from the hits kept.
function BeatTracker:estimate(now)
	local hits = self.hits
	local n = #hits
	if n < 4 then
		self.confidence = 0
		return
	end
	local function score(p)
		local total = 0
		local sigma2 = 2 * 0.025 * 0.025
		for i = 1, n - 1 do
			local ti, si = hits[i][1], hits[i][2]
			for j = i + 1, n do
				local dt = hits[j][1] - ti
				if dt > p * 4.5 then break end
				local k = math.floor(dt / p + 0.5)
				if k >= 1 then
					local err = dt - k * p
					total = total + math.exp(-(err * err) / sigma2) * math.sqrt(si * hits[j][2]) / k
				end
			end
		end
		return total
	end
	local bestP, bestScore = nil, 0
	for bpm = BeatTracker.MIN_BPM, BeatTracker.MAX_BPM, 1 do
		local p = 60 / bpm
		local sc = score(p)
		if sc > bestScore then bestP, bestScore = p, sc end
	end
	if not bestP then
		self.confidence = 0
		return
	end
	-- Finer, round the best.
	local bpm0 = 60 / bestP
	for bpm = bpm0 - 1, bpm0 + 1, 0.1 do
		local p = 60 / bpm
		local sc = score(p)
		if sc > bestScore then bestP, bestScore = p, sc end
	end
	-- Where on it the hits fall.
	local sx, sy, sw = 0, 0, 0
	for i = 1, n do
		local t, s = hits[i][1], hits[i][2]
		local w = s * math.exp(-(now - t) / 3)
		local a = 2 * math.pi * (t / bestP)
		sx = sx + math.cos(a) * w
		sy = sy + math.sin(a) * w
		sw = sw + w
	end
	if sw <= 0 then
		self.confidence = 0
		return
	end
	local r = math.sqrt(sx * sx + sy * sy) / sw
	local ang = math.atan2(sy, sx)
	if ang < 0 then ang = ang + 2 * math.pi end
	self.period = bestP
	self.bpm = 60 / bestP
	self.phase0 = (ang / (2 * math.pi)) * bestP
	local sure = r * math.min(1, n / 8)
	-- Gone quiet (a breakdown, the end): not sure any more.
	if now - self.lastHit > 2.5 then sure = sure * 0.3 end
	self.confidence = sure
end

-- One reading: loud (0 to about 1000, as Roblox gives it) at time now (in
-- seconds, rising). Returns beat (on the grid when sure, else each hit) and
-- hit (a hit heard just now).
function BeatTracker:Update(loud, now)
	local l = math.log(1 + math.max(0, tonumber(loud) or 0))
	if not self.avg then
		self.avg, self.lastT = l, now
		return false, false
	end
	local dt = now - self.lastT
	if dt <= 0 then return false, false end
	self.lastT = now
	local f = l - self.avg
	if f < 0 then f = 0 end
	self.avg = self.avg + (l - self.avg) * math.min(1, dt / 0.15)

	local flux = self.flux
	table.insert(flux, { now, f })
	while #flux > 0 and now - flux[1][1] > BeatTracker.FLUX_WINDOW do table.remove(flux, 1) end
	local mean, std = meanStd(flux)
	local threshold = math.max(mean + 1.5 * std + 0.05, BeatTracker.MIN_JUMP)
	local hit = false
	if f > threshold and self.prevFlux <= threshold and now - self.lastHit > BeatTracker.REFRACTORY
		and (tonumber(loud) or 0) >= BeatTracker.QUIET then
		hit = true
		self.lastHit = now
		table.insert(self.hits, { now, f })
	end
	self.prevFlux = f
	while #self.hits > 0 and now - self.hits[1][1] > BeatTracker.WINDOW do table.remove(self.hits, 1) end

	if now - self.lastEval >= 0.5 then
		self.lastEval = now
		self:estimate(now)
	end

	local beat = false
	if self.period and self.confidence >= BeatTracker.SURE then
		-- The last grid beat at or before now (a little early: LEAD).
		local p = self.period
		local at = now + BeatTracker.LEAD
		local k = math.floor((at - self.phase0) / p)
		local gridT = self.phase0 + k * p
		if not self.lastGrid or gridT > self.lastGrid + p * 0.5 then
			if at - gridT < 0.12 then beat = true end
			self.lastGrid = gridT
		end
	else
		beat = hit
		if hit then self.lastGrid = now end
	end
	if beat then self.count = self.count + 1 end
	return beat, hit
end

-- How far through the beat it is now (0 at a beat, rising to 1), when sure
-- of the tempo; nil when not.
function BeatTracker:Phase(now)
	if not (self.period and self.confidence >= BeatTracker.SURE) then return nil end
	local x = ((now + BeatTracker.LEAD - self.phase0) / self.period) % 1
	return x
end

return BeatTracker
