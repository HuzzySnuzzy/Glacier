-- ModuleScript: ReplicatedStorage.GlacierModules.GameClock
--
-- GAME TIME: seconds of play at host_timescale -- each frame's real time
-- times the scale, added up. Every gameplay timer counts in it: a cooldown, a
-- fuse, a respawn, an NPC's reaction and its footsteps, a need draining, a
-- prop coming back. So at host_timescale 0.25 all of it takes four times as
-- long in real seconds, as the players' own movement, animations and recoil
-- already do (Player/State.gameTime, which this matches).
--
-- Real time stays for what must not slow: menus, the console, the HUD's own
-- fades, the network (lag compensation rewinds by server time; interpolation
-- buffers run on real time), and the ramp that changes the scale
-- (TimeScaleServer).
--
-- Each side counts its own. The server's game time and a client's are not
-- the same number -- they started at different moments -- so compare a game
-- time only with one taken on the same side.
--
--   GameClock.Now()                 game time, seconds
--   GameClock.Scale()               host_timescale, now
--   GameClock.Delta(dt)             a real frame time as game time
--   GameClock.Wait(seconds)         yield for that much GAME time
--   GameClock.Delay(seconds, fn, ...)  task.delay in game time; returns the thread (task.cancel)
--   GameClock.Debris(inst, seconds) destroy it after that much game time
--   GameClock.ScaleChanged          (new, old) whenever the scale changes
--   GameClock.Paused()              host_timescale is 0: nothing moves (below)
--   GameClock.Shared()              SHARED game time: the same number on the
--                                   server and every client (below)

local RunService = game:GetService("RunService")

local Config = require(script.Parent:WaitForChild("Config"))

local GameClock = {}

local MIN, MAX = 0.01, 10

-- PAUSED: host_timescale 0. Not quite nothing, because so much divides by the
-- scale (a speed measured on screen, a sound's rate): a ten-thousandth, at
-- which an hour's pause is a third of a second of the game.
local PAUSED = 1e-4

local function read()
	local v = tonumber(Config.Values.host_timescale) or 1
	if v ~= v then return 1 end
	if v <= 0 then return PAUSED end
	return math.clamp(v, MIN, MAX)
end

local now = 0
local scale = read()

local changed = Instance.new("BindableEvent")
GameClock.ScaleChanged = changed.Event

RunService.Heartbeat:Connect(function(dt)
	local s = read()
	now += dt * s
	if s ~= scale then
		local old = scale
		scale = s
		changed:Fire(s, old)
	end
end)

function GameClock.Now()
	return now
end

function GameClock.Scale()
	return read()
end

function GameClock.Paused()
	return read() <= PAUSED
end

function GameClock.Delta(dt)
	return (tonumber(dt) or 0) * read()
end

-- Yields until `seconds` of game time have passed (the scale may change on
-- the way; it is followed). Returns the game time waited.
function GameClock.Wait(seconds)
	seconds = math.max(tonumber(seconds) or 0, 0)
	local start = now
	local target = now + seconds
	-- (Slowed, no longer at a time than it would take at full speed: time may
	-- come back in the middle of it.)
	repeat
		task.wait(math.max((target - now) / math.max(read(), 1), 0))
	until now >= target - 1e-4
	return now - start
end

function GameClock.Delay(seconds, fn, ...)
	local args = table.pack(...)
	return task.spawn(function()
		GameClock.Wait(seconds)
		fn(table.unpack(args, 1, args.n))
	end)
end

function GameClock.Debris(inst, seconds)
	return GameClock.Delay(seconds, function()
		if inst and inst.Parent then inst:Destroy() end
	end)
end

-- SHARED GAME TIME: one game clock the server and every client agree on, to
-- the network's own clock (GetServerTimeNow), for what must be in the same
-- place on every screen at once -- a lift on its way up, a door half open
-- (Movers). It runs at host_timescale like the rest. The server keeps its
-- anchor on workspace -- when it was set, the shared time then, and the
-- scale since -- and moves it whenever the scale changes; everyone counts on
-- from it. Before the anchor arrives it is the network clock.
local isServer = RunService:IsServer()
local function netNow() return workspace:GetServerTimeNow() end

if isServer then
	workspace:SetAttribute("GlacierClockAt", netNow())
	workspace:SetAttribute("GlacierClockBase", 0)
	workspace:SetAttribute("GlacierClockScale", scale)
	changed.Event:Connect(function(new, old)
		local at = workspace:GetAttribute("GlacierClockAt") or netNow()
		local base = workspace:GetAttribute("GlacierClockBase") or 0
		local t = netNow()
		workspace:SetAttribute("GlacierClockBase", base + (t - at) * old)
		workspace:SetAttribute("GlacierClockAt", t)
		workspace:SetAttribute("GlacierClockScale", new)
	end)
end

function GameClock.Shared()
	local at = workspace:GetAttribute("GlacierClockAt")
	if type(at) ~= "number" then return netNow() end
	local base = tonumber(workspace:GetAttribute("GlacierClockBase")) or 0
	local s = tonumber(workspace:GetAttribute("GlacierClockScale")) or 1
	return base + (netNow() - at) * s
end

-- ROBLOX'S OWN PHYSICS has no time scale, so it is given one: velocities
-- times the change in scale, and (on the server, TimeScaleServer) gravity
-- times its square. Ballistic flight, bounces and sliding to a stop then
-- follow the same paths, slower. Here: the assemblies among `parts`
-- (unanchored, and the root of their assembly).
function GameClock.RescaleVelocities(parts, ratio)
	if not ratio or ratio == 1 or ratio ~= ratio then return end
	for _, part in ipairs(parts) do
		if part:IsA("BasePart") and not part.Anchored and part.AssemblyRootPart == part then
			part.AssemblyLinearVelocity *= ratio
			part.AssemblyAngularVelocity *= ratio
		end
	end
end

-- THE SAME, for a change of the scale (ScaleChanged's new and old), a pause
-- among them: too slow to keep a speed at -- Roblox puts what hardly moves to
-- sleep, and a shard in the air would hang there for good -- so it is taken
-- off them, kept, and given back as time starts again.
local held = {}   -- [part] = { its speed, its turning }, at full pace

function GameClock.Follow(parts, new, old)
	if new <= PAUSED then
		for _, part in ipairs(parts) do
			if part:IsA("BasePart") and not part.Anchored and part.AssemblyRootPart == part and not held[part] then
				local speed, spin = part.AssemblyLinearVelocity, part.AssemblyAngularVelocity
				if speed.Magnitude + spin.Magnitude > 1e-4 then
					held[part] = { speed / old, spin / old }
					part.AssemblyLinearVelocity, part.AssemblyAngularVelocity = speed * 0, spin * 0
				end
			end
		end
	elseif old <= PAUSED then
		for part, was in pairs(held) do
			held[part] = nil
			if part.Parent and not part.Anchored then
				part.AssemblyLinearVelocity, part.AssemblyAngularVelocity = was[1] * new, was[2] * new
			end
		end
	else
		GameClock.RescaleVelocities(parts, new / old)
	end
end

return GameClock
