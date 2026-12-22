-- tools/test_beat_tracker.lua: the Zombies lobby's BeatTracker on made-up
-- songs, outside Roblox. Each song: kicks on the beat at a tempo, hats on the
-- off-beats (quieter), noise, loudness only refreshed 30 times a second (as
-- PlaybackLoudness can be), read at an uneven 60 frames a second. Checks
-- that it finds the tempo, that its beats land on the kicks (also where some
-- kicks are left out), that it does not add beats of its own, and that
-- silence stops it. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_beat_tracker.lua <repo root>

local root = arg[1] or "."
local BeatTracker = dofile(root .. "/src/ServerStorage/Packs/Zombies/Systems/Zombies/BeatTracker.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

-- A song as a loudness at time t. kicks: the beat times (some left out).
local function song(bpm, offset, length, dropEvery, seed)
	math.randomseed(seed)
	local p = 60 / bpm
	local kicks, playing = {}, {}
	local i = 0
	local t = offset
	while t < length do
		i = i + 1
		table.insert(kicks, t)
		-- Every dropEvery-th kick quiet (a fill, a gap).
		playing[#kicks] = not (dropEvery and i % dropEvery == 0)
		t = t + p
	end
	local function loud(at)
		local v = 260
		for k, kt in ipairs(kicks) do
			if at >= kt and at - kt < 0.4 and playing[k] then
				v = v + 420 * math.exp(-(at - kt) / 0.09)
			end
			local hat = kt + p / 2
			if at >= hat and at - hat < 0.2 then
				v = v + 110 * math.exp(-(at - hat) / 0.04)
			end
		end
		return v
	end
	return kicks, loud
end

-- Runs the tracker over a song: the beats it gave, and its tempo at the end.
local function run(bpm, offset, length, dropEvery, seed, silenceFrom)
	local kicks, loud = song(bpm, offset, length, dropEvery, seed)
	local tracker = BeatTracker.new()
	local beats = {}
	local t, held, heldAt = 0, 0, -1
	while t < length do
		-- Refreshed 30 times a second, with a little noise.
		if t - heldAt >= 1 / 30 then
			heldAt = t
			held = loud(t) + (math.random() - 0.5) * 50
			if silenceFrom and t >= silenceFrom then held = (math.random()) * 8 end
		end
		local beat = tracker:Update(held, t)
		if beat then table.insert(beats, t) end
		t = t + (1 / 60) * (0.8 + math.random() * 0.4)
	end
	return kicks, beats, tracker
end

-- How the beats from `from` on line up with the kicks: the share of kicks
-- with a beat within `within` seconds, and the share of beats on no kick.
local function lineUp(kicks, beats, from, to, within)
	local hit, total = 0, 0
	for _, k in ipairs(kicks) do
		if k >= from and k <= to then
			total = total + 1
			for _, b in ipairs(beats) do
				if math.abs(b - k) <= within then
					hit = hit + 1
					break
				end
			end
		end
	end
	local stray, counted = 0, 0
	for _, b in ipairs(beats) do
		if b >= from and b <= to then
			counted = counted + 1
			local near = false
			for _, k in ipairs(kicks) do
				if math.abs(b - k) <= within then near = true break end
			end
			if not near then stray = stray + 1 end
		end
	end
	return total > 0 and hit / total or 0, counted > 0 and stray / counted or 0
end

for _, case in ipairs({
	{ bpm = 128, offset = 0.31, seed = 1 },
	{ bpm = 90, offset = 0.12, seed = 2 },
	{ bpm = 150, offset = 0.47, seed = 3 },
	{ bpm = 100, offset = 0.2, seed = 4, drop = 5 },   -- every fifth kick quiet
}) do
	local kicks, beats, tracker = run(case.bpm, case.offset, 30, case.drop, case.seed)
	local name = ("%d bpm%s"):format(case.bpm, case.drop and " with kicks left out" or "")
	check(tracker.bpm ~= nil and math.abs(tracker.bpm - case.bpm) < 1.5,
		("%s: tempo found (%s)"):format(name, tostring(tracker.bpm and math.floor(tracker.bpm * 10 + 0.5) / 10)))
	-- After it has had time to settle (the first eight seconds), and within
	-- 60 ms: the kicks' share it lands on, and its beats on no kick.
	local onKicks, stray = lineUp(kicks, beats, 8, 29.5, 0.06)
	check(onKicks >= 0.9, ("%s: beats land on the kicks (%d%%)"):format(name, math.floor(onKicks * 100)))
	check(stray <= 0.1, ("%s: few beats of its own (%d%% off the kicks)"):format(name, math.floor(stray * 100)))
	check(tracker.confidence >= BeatTracker.SURE, ("%s: sure of it by the end"):format(name))
end

-- Silence after a while: it stops being sure, and gives no beats after.
do
	local _, beats, tracker = run(120, 0.1, 20, nil, 5, 12)
	local late = 0
	for _, b in ipairs(beats) do if b > 16 then late = late + 1 end end
	check(late == 0, ("silence: no beats four seconds into it (%d)"):format(late))
	check(tracker.confidence < BeatTracker.SURE, "silence: not sure of a tempo any more")
end

-- Reset: from nothing.
do
	local _, _, tracker = run(128, 0.2, 10, nil, 6)
	tracker:Reset()
	check(tracker.bpm == nil and tracker.confidence == 0 and #tracker.hits == 0, "reset forgets the song")
end

print(("beat tracker: %d failures"):format(fails))
os.exit(fails == 0 and 0 or 1)
