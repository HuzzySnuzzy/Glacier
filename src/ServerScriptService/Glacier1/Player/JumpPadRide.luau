-- ModuleScript: Player/JumpPadRide -- stepping onto a jump pad
--
-- Each physics step (Player/Physics) asks whether your feet are on a live
-- pad that throws players (GlacierModules/JumpPads); if so, State.padFlight
-- is set and Physics flies you along its curve. The server hears of it
-- (JumpPadLaunched) for the sound and an at-once pad's rest; it runs a
-- charging pad's countdown and says when it's live (JumpPadState).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local JumpPads = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("JumpPads"))
local State = require(script.Parent.State)

local Ride = {}

local pads = {}
local listedAt = -math.huge
local landedAt = -math.huge
local remote = nil

local function list()
	local t = os.clock()
	if t - listedAt > 0.5 then
		listedAt = t
		pads = JumpPads.All()
	end
	return pads
end

local function tell(pad)
	if not remote then
		local folder = ReplicatedStorage:FindFirstChild("GlacierRemotes")
		remote = folder and folder:FindFirstChild("JumpPadLaunched")
	end
	if remote then pcall(remote.FireServer, remote, pad) end
end

-- Your feet at `feet`: on a live pad, thrown (true). Not while flying
-- already, noclipping, down or just landed. (All out in the world. `over`: you
-- are upside down: thrown by a pad on a ceiling, face down as you see it from below, and
-- not by the back of one on a floor.)
function Ride.Check(feet, over)
	if State.padFlight or State.noclip or State.ufoFlying then return false end
	if (State.gameTime or 0) - landedAt < JumpPads.AGAIN then return false end
	local me = Players.LocalPlayer
	if me:GetAttribute("Downed") == true or me:GetAttribute("Frozen") == true then return false end
	for _, pad in ipairs(list()) do
		if pad.Parent and JumpPads.On(pad, feet) and (not over or JumpPads.Hangs(pad)) and JumpPads.Allows(pad, "player") and JumpPads.Live(pad) then
			local p0, c1, c2, p3 = JumpPads.Curve(pad, feet)
			if p0 then
				State.padFlight = {
					p0 = p0, c1 = c1, c2 = c2, p3 = p3, pad = pad,
					start = State.gameTime or 0, time = JumpPads.Read(pad).time,
				}
				tell(pad)
				return true
			end
		end
	end
	return false
end

-- Where the flight has you now: feet, velocity, and whether it's over.
function Ride.Step()
	local f = State.padFlight
	if not f then return nil end
	local t = math.clamp(((State.gameTime or 0) - f.start) / f.time, 0, 1)
	local feet = JumpPads.At(f.p0, f.c1, f.c2, f.p3, t)
	local vel = JumpPads.Velocity(f.p0, f.c1, f.c2, f.p3, t, f.time)
	local done = t >= 1
	if done then
		State.padFlight = nil
		landedAt = State.gameTime or 0
	end
	return feet, vel, done
end

return Ride
