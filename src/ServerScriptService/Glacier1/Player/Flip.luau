-- ModuleScript: Player/Flip -- you, upside down (GlacierModules/UpsideDown says how it works).
--
-- The server says who is; this turns you over as that changes, and has what the
-- rest of your screen needs to go between your own world, up being up, and the
-- real one. State.upsideDown is what it goes by.
--
-- What you had stays yours: where you are, how fast you go through the real
-- world and what you were looking at. Only down is the other way, and the view and
-- your body roll over to it (UpsideDown.TIME). Sat in a car you are the right way up;
-- out of it, over you go.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UpsideDown = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local State = require(script.Parent:WaitForChild("State"))

local Flip = {}

local turnedAt = -math.huge     -- game time
local body = nil                -- whose way up it is
local told = {}                 -- fn(over): the rest that keeps something of its own

-- What else has to be turned with you: fn(over), once State has been.
function Flip.OnTurn(fn) table.insert(told, fn) end

function Flip.Over() return State.upsideDown == true end

-- A point, a direction or a CFrame, out of your own world into the real one, or back.
function Flip.Turn(what) return UpsideDown.Turn(what, State.upsideDown == true) end

-- So many studs up, as you have it, in the real world.
function Flip.Up(studs) return UpsideDown.Up(studs, State.upsideDown == true) end

-- From the middle of your hull to your eyes, in the real world.
function Flip.Eyes(without)
	return UpsideDown.Up(State.eyeHeight or State.currentCamHeight or without or 0, State.upsideDown == true)
end

-- Along `to`, a direction in the real world: your view's angles (degrees).
function Flip.AnglesTo(to)
	to = Flip.Turn(to)
	return math.deg(math.atan2(-to.X, -to.Z)), math.deg(math.atan2(to.Y, math.sqrt(to.X * to.X + to.Z * to.Z)))
end

-- How much of the roll is still to come (radians), and is there any?
function Flip.Roll()
	return UpsideDown.Roll((State.gameTime or 0) - turnedAt)
end

local function turnState(over)
	local P = UpsideDown.Point
	-- What a moving floor or a belt had you at is yours now (Physics hands it over the
	-- same way when you jump off one).
	local vel = State.velocity or Vector3.new(0, 0, 0)
	if State.carryPart and State.carryVel then vel = vel + State.carryVel end
	if State.beltVel then vel = vel + State.beltVel end
	if State.slideVel then vel = vel + State.slideVel end
	State.velocity = P(vel)
	State.wishDir = State.wishDir and P(State.wishDir)
	State.carryPart, State.carryCF, State.carryVel = nil, nil, Vector3.new(0, 0, 0)
	State.beltVel, State.slideVel, State.landFlat, State.hopGain = nil, nil, nil, 0
	if State.lunge then State.lunge.vel = P(State.lunge.vel) end
	-- Off the floor, whatever held you to it: nothing of it left to jump off, or to have
	-- fallen from.
	State.groundNormal = Vector3.new(0, 1, 0)
	State.isGrounded, State.isJumping, State.onLadder, State.fallHeld = false, false, false, false
	State.coyoteTimer, State.fallSpeed, State.duckLift = 0, 0, 0
	State.waterJumpUntil, State.waterJumpPush, State.padFlight = nil, nil, nil
	-- What you were looking at.
	local A = UpsideDown.Angles
	State.cameraX, State.cameraY = A(State.cameraX or 0, State.cameraY or 0, true)
	if State.goX then State.goX = A(State.goX, 0, true) end
	if State.faceX then State.faceX, State.faceY = A(State.faceX, State.faceY or 0, true) end
	if State.aimX then State.aimX, State.aimY = A(State.aimX, State.aimY or 0, true) end
	State.turned = nil
	State.upsideDown = over
end

function Flip.Set(over, atOnce)
	if (State.upsideDown == true) == over then return end
	turnState(over)
	turnedAt = atOnce and -math.huge or (State.gameTime or 0)
	for _, fn in ipairs(told) do fn(over) end
end

-- Each frame, before anything asks which way up you are.
function Flip.Follow()
	local new = State.playerBody ~= body
	body = State.playerBody
	if not body then return end
	-- (A new body starts the way up it is to be: no roll.)
	Flip.Set(UpsideDown.Of(Players.LocalPlayer) and State.inVehicle ~= true, new)
	if new then turnedAt = -math.huge end
end

return Flip
