-- Script: TimescaleServer
-- child of Glacier1
--
-- Ramps host_timescale over real time. Owns the cvar exclusively: anything
-- that wants slow-mo fires the bindable rather than writing the cvar directly,
-- so two effects can't fight over it mid-ramp.
--
--   ReplicatedStorage.GlacierRemotes.SetTimescale:Fire(0.25, 1.2)  -- ease to 0.25 over 1.2s
--   ReplicatedStorage.GlacierRemotes.SetTimescale:Fire(1, 0.6)     -- ease back
--   ReplicatedStorage.GlacierRemotes.SetTimescale:Fire(1, 0)       -- snap, cancels any ramp
--
-- THE BIG MOMENTS (Glacier.SlowMotion(kind): the kill that wins it, a bomb,
-- game over) go down and come back by themselves: GlacierModules/SlowMotion has
-- how slow and how long. sv_slowmo 0: none of them. While one plays, every
-- screen is told which (ReplicatedStorage's GlacierSlowMotion) and draws what
-- goes with it (Player/SlowMotionFX).
--
-- THE PAUSE (Registry.TimeScale.Pause(true / false), GamePauseServer's): time
-- eases down and stops -- host_timescale 0 -- and eases back to what it was.
-- Nothing else moves the scale while it lasts, but somebody typing one.
--
-- EVERYTHING FOLLOWS IT. Players' movement, animations and recoil run on
-- their client's game time; every other gameplay timer, on either side, on
-- ReplicatedStorage.GlacierModules.GameClock. And Roblox's own physics, which has no time
-- scale, is given one here: gravity times the scale squared, and the
-- velocity of every loose part the server simulates times the change -- so
-- a dropped gun or a shard falls and bounces along the same path, slower.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local SlowMotion = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SlowMotion"))
local Registry = require(script.Parent:WaitForChild("Registry"))

-- Bumped on every new request. An in-flight ramp captures the value it started
-- under and aborts the moment it no longer matches -- same generation-guard
-- pattern as roundId, and for the same reason: a ramp scheduled just before a
-- round cycles must not keep writing during the next round.
local generation = 0

-- What the safety (below) is for: a slow-motion EFFECT (the bindable) that
-- never came back. A value set by hand -- `host_timescale 0.3`, the
-- `timescale` command -- is meant, and stays.
local byEffect = false
local lastApplied = nil

local playing = nil        -- the moment being played: its def
local handScale = 1        -- the time scale without the effect: what a moment comes back to

local heading = nil        -- where a change under way will leave it, when that is meant to stay
local paused = nil         -- { back }: the pause, and the time scale it goes back to
local PAUSE_DOWN, PAUSE_UP = 0.9, 0.7   -- real seconds to stop, and to be going again

-- Which moment it is, for every screen.
local function show(kind)
	ReplicatedStorage:SetAttribute("GlacierSlowMotion", kind)
end

local function clampScale(v)
	local min = Config.Get("host_timescaleMin") or 0.05
	return math.clamp(tonumber(v) or 1, min, 10)
end

-- Smoothstep. Linear reads as a mechanical slider; this eases out of 1.0 and
-- settles into the target, which is what sells the "the world is stopping"
-- read rather than "someone turned a dial".
local function ease(t)
	return t * t * (3 - 2 * t)
end

local function apply(value)
	-- Server-side Set skips the permission block and fires
	-- OnServerVarChanged, which is what pushes it to every client.
	lastApplied = value
	Config.Set("host_timescale", value, true)
end

local function ramp(target, duration, fromEffect)
	if paused and fromEffect then return end   -- nothing is going on to be slowed
	generation += 1
	local myGen = generation

	target = clampScale(target)
	byEffect = fromEffect == true and target < 0.999
	playing, handScale = nil, 1
	heading = not byEffect and target or nil
	if paused then paused.back = target end     -- typed: that is meant, and stays
	show(byEffect and "effect" or nil)

	if not duration or duration <= 0 then
		apply(target)
		heading = nil
		return
	end

	local from = Config.Get("host_timescale") or 1
	if math.abs(from - target) < 1e-3 then
		apply(target)
		heading = nil
		return
	end

	task.spawn(function()
		-- os.clock, deliberately. Driving this off State.gameTime would mean
		-- the ramp slows itself down as timescale falls, decelerating
		-- asymptotically and never arriving at the target.
		local t0 = os.clock()
		local hz = math.max(1, Config.Get("host_timescaleHz") or 20)
		local step = 1 / hz

		while true do
			if generation ~= myGen then return end   -- superseded

			local alpha = (os.clock() - t0) / duration
			if alpha >= 1 then break end

			apply(from + (target - from) * ease(alpha))
			task.wait(step)
		end

		if generation ~= myGen then return end
		apply(target)   -- land exactly on it; the loop never quite does
		heading = nil
	end)
end

-- Down to a stop, or back from one.
local looseAt = -math.huge   -- (when the loose parts were last gathered: below)
local function glide(target, seconds)
	generation += 1
	local myGen = generation
	playing, byEffect, handScale = nil, false, 1
	show(nil)
	heading = target > 0 and target or nil
	looseAt = -math.huge     -- (everything in the air is stopped, and set going again)
	local from = tonumber(Config.Get("host_timescale")) or 1
	task.spawn(function()
		local t0 = os.clock()
		local step = 1 / math.max(1, tonumber(Config.Get("host_timescaleHz")) or 20)
		while true do
			local alpha = math.min((os.clock() - t0) / seconds, 1)
			apply(alpha >= 1 and target or from + (target - from) * ease(alpha))
			if alpha >= 1 then break end
			task.wait(step)
			if generation ~= myGen then return end   -- superseded
			-- Set by hand meanwhile: that is meant, and stays.
			if math.abs((tonumber(Config.Get("host_timescale")) or 1) - lastApplied) > 1e-4 then break end
		end
		heading = nil
	end)
end

local function pause(on)
	if (on == true) == (paused ~= nil) then return end
	local from = tonumber(Config.Get("host_timescale")) or 1
	local ours = lastApplied ~= nil and math.abs(from - lastApplied) < 1e-4
	if on then
		-- Back to: where it was on its way to, or was before an effect.
		paused = { back = ours and (heading or (byEffect and handScale)) or from }
		glide(0, PAUSE_DOWN)
	else
		local back = paused.back
		paused = nil
		if ours then glide(back, PAUSE_UP) end
	end
end

-- ONE OF THE BIG MOMENTS. `own`: some of its numbers changed. Returns the real
-- seconds until it starts to come back (when what it was about can be said),
-- and until it is over; 0 and 0 when it is not played: there are none
-- (sv_slowmo), or a bigger one is on.
local function moment(kind, own)
	if Config.Get("sv_slowmo") == false or paused then return 0, 0 end
	local def = SlowMotion.Def(kind, own)
	if not def then
		warn(("[Timescale] there is no slow motion called %q"):format(tostring(kind)))
		return 0, 0
	end
	if playing and playing.rank >= def.rank then return 0, 0 end

	local from = tonumber(Config.Get("host_timescale")) or 1
	-- Somebody's own (host_timescale 0.5, typed) is what it comes back to.
	local asLeft = lastApplied ~= nil and math.abs(from - lastApplied) < 1e-4
	if not (byEffect and asLeft) then handScale = asLeft and heading or from end
	generation += 1
	local myGen = generation
	playing, byEffect, heading = def, true, nil
	looseAt = -math.huge     -- (what the last blow threw is slowed with the rest)
	show(kind)

	task.spawn(function()
		local t0 = os.clock()
		local step = 1 / math.max(1, tonumber(Config.Get("host_timescaleHz")) or 20)
		while true do
			local scale, over = SlowMotion.At(def, os.clock() - t0, from, handScale)
			apply(over and scale or clampScale(scale))
			if over then break end
			task.wait(step)
			if generation ~= myGen then return end   -- superseded
			-- Set by hand meanwhile: that is meant, and stays.
			if math.abs((tonumber(Config.Get("host_timescale")) or 1) - lastApplied) > 1e-4 then break end
		end
		playing, byEffect = nil, false
		show(nil)
	end)
	return SlowMotion.Length(def)
end

Registry.TimeScale = { SlowMotion = moment, Pause = pause }

--=====================================================================
-- BINDABLE
--=====================================================================
-- Safe in ReplicatedStorage: BindableEvents don't cross the network boundary,
-- so a client firing this reaches nothing.

local SetTimescale = Instance.new("BindableEvent")
SetTimescale.Name = "SetTimescale"
SetTimescale.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")

SetTimescale.Event:Connect(function(target, duration)
	ramp(target, duration, true)
end)

--=====================================================================
-- CONSOLE
--=====================================================================

Config.Command("timescale", {
	args = { "number", "number" },
	flag = Config.FCVAR.CHEAT,
	help = "ramp host_timescale to <target> over <seconds>",
	run = function(ctx, target, duration)
		ramp(target, duration)
		return true
	end,
})

Config.Command("slowmo", {
	args = { "string?" },
	flag = Config.FCVAR.CHEAT,
	help = "play one of the big moments' slow motion, to see it: kill, big, finish, blast, down, final",
	run = function(ctx, kind)
		kind = string.lower(kind or "final")
		if not SlowMotion.KINDS[kind] then return false, ("no slow motion called %s"):format(kind) end
		if select(2, moment(kind)) == 0 then return false, "not now: sv_slowmo is off, or one is playing" end
		return true
	end,
})

--=====================================================================
-- SAFETY
--=====================================================================
-- An error inside a ramp, or a script restart in Studio, can strand the server
-- at 0.25 with no ramp running to bring it back. This notices a stuck value
-- and restores it rather than leaving the whole server in slow motion.

local STUCK_AFTER = 30   -- seconds of unchanged sub-1 timescale before we intervene

task.spawn(function()
	local heldSince = nil

	while true do
		task.wait(5)

		local current = Config.Get("host_timescale") or 1
		local ramping = false

		-- A live ramp writes at host_timescaleHz, so if the value is still
		-- moving we leave it alone. Cheap check: sample twice.
		local before = current
		task.wait(0.2)
		ramping = (Config.Get("host_timescale") ~= before)

		-- Only an effect's slow motion, still where the effect left it.
		local stranded = byEffect and lastApplied ~= nil and math.abs(current - lastApplied) < 1e-4
		if current < 0.999 and not ramping and stranded then
			heldSince = heldSince or os.clock()
			if os.clock() - heldSince > STUCK_AFTER then
				warn(("[Timescale] stuck at %.3f for %ds; restoring to 1"):format(current, STUCK_AFTER))
				ramp(1, 0)
				heldSince = nil
			end
		else
			heldSince = nil
		end
	end
end)

--=====================================================================
-- ROBLOX PHYSICS
--=====================================================================
-- Scaling time by s scales a velocity by s and an acceleration by s^2, so
-- that is what is done to the parts Roblox simulates: gravity by s^2, and
-- every loose assembly the server owns by the change in s. (Players, NPCs and
-- grenades are the engine's own and follow game time already; a client
-- rescales the loose parts it makes itself -- shards -- the same way.)

local baseGravity = workspace.Gravity / (GameClock.Scale() ^ 2)
local setGravity = nil
local loose = {}

-- Unanchored parts in the world, gathered at most every two seconds: a ramp
-- changes the scale twenty times a second.
local function looseParts()
	if os.clock() - looseAt > 2 then
		loose = {}
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") and not d.Anchored then table.insert(loose, d) end
		end
		looseAt = os.clock()
	end
	return loose
end

-- What comes into the world since they were gathered (a gun dropped just then),
-- so that it speeds up with everything else. (Later than that, they are
-- gathered again anyway.)
workspace.DescendantAdded:Connect(function(d)
	if os.clock() - looseAt <= 2 and d:IsA("BasePart") then table.insert(loose, d) end
end)

GameClock.ScaleChanged:Connect(function(new, old)
	-- Someone else set gravity since: theirs is the new base, at the old scale.
	if setGravity and math.abs(workspace.Gravity - setGravity) > 1e-3 then
		baseGravity = workspace.Gravity / (old > 0.005 and old * old or 1)
	end
	workspace.Gravity = baseGravity * new * new
	setGravity = workspace.Gravity

	local owned = {}
	for _, part in ipairs(looseParts()) do
		if part.Parent then
			local ok, owner = pcall(part.GetNetworkOwner, part)
			if ok and owner == nil then table.insert(owned, part) end
		end
	end
	GameClock.Follow(owned, new, old)
end)
