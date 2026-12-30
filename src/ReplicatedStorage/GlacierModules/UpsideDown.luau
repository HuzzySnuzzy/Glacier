-- ModuleScript: ReplicatedStorage.GlacierModules.UpsideDown
--
-- AS ABOVE, SO BELOW: a player whose down is the world's up. They fall to the
-- ceiling, stand on it, run, jump, crouch, climb and swim there, and see the
-- room the way someone on their head would.
--
--   sv_upsidedown            everyone (a cheat, the server's to set)
--   the player's UpsideDown  one player, over that: true, false, or not there
--                            (an attribute only the server can set for all to see:
--                            UpsideDown.Set, Glacier.SetUpsideDown, a trigger's
--                            TriggerUpsideDown, the mod menu)
--
-- HOW: nothing about moving knows of it. The player's screen works everything
-- out in the player's OWN world, where up is up as ever, and only what goes out
-- to the real one and comes back is turned: half a turn about the X axis. That
-- is a turn, not a mirror, so left stays left. It is its own undoing: the same
-- turn takes a point there and back.
--
-- So on that player's screen these are in their own world: State.velocity,
-- wishDir, groundNormal, cameraX and cameraY (goX, faceX, aimX as well). Where
-- things ARE is always the real one: the body's CFrame, State.curBodyPos, every
-- packet. Anything that uses one with the other goes through Turn (or Up, Eye).
--
-- Bullets, grenades, dropped guns and NPCs fall as they always do.
-- (Plain Lua 5.1: tools/test_upsidedown.lua and tools/test_movement.lua run it.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local UpsideDown = {}

UpsideDown.ATTRIBUTE = "UpsideDown"
UpsideDown.TIME = 0.45      -- seconds the view and the body take to roll over

--=====================================================================
-- WHO
--=====================================================================

-- Is this player upside down, by the server's word?
function UpsideDown.Of(player)
	local own = player and player:GetAttribute(UpsideDown.ATTRIBUTE)
	if type(own) == "boolean" then return own end
	return Config.sv_upsidedown == true
end

-- The same of a body: the player's whose it is (their puppet, or its RawBody).
function UpsideDown.OfBody(body)
	while body and body ~= workspace do
		local id = tonumber(string.match(body.Name, "^(%-?%d+)RawBody$"))
		if id then
			local player = Players:GetPlayerByUserId(id)
			return player ~= nil and UpsideDown.Of(player)
		end
		body = body.Parent
	end
	return false
end

-- What a word means for someone who is `now`: true, false, or nil for "as the
-- server has it". "flip" is the other way from now.
local WORDS = {
	["true"] = true, on = true, up = true, yes = true, ["1"] = true, upsidedown = true, ceiling = true,
	["false"] = false, off = false, down = false, no = false, ["0"] = false, normal = false, floor = false,
}
function UpsideDown.Word(word, now)
	if type(word) == "boolean" then return word, true end
	word = string.lower((string.gsub(tostring(word), "[%s_%-]", "")))
	if word == "flip" or word == "toggle" then return not now, true end
	if WORDS[word] ~= nil then return WORDS[word], true end
	return nil, word == "default" or word == "nil"
end

-- THE SERVER'S: this player is (true), is not (false), or is as sv_upsidedown has
-- everyone (nil). `life`: only until they die -- a trigger's: the next body starts
-- as they were before the first one of this life.
local before = setmetatable({}, { __mode = "k" })   -- [Player] = { was = }
function UpsideDown.Set(player, on, life)
	if not life then
		before[player] = nil
	elseif not before[player] then
		before[player] = { was = player:GetAttribute(UpsideDown.ATTRIBUTE) }
	end
	if player:GetAttribute(UpsideDown.ATTRIBUTE) ~= on then player:SetAttribute(UpsideDown.ATTRIBUTE, on) end
end

-- A new body for them (PlayerLifecycleServer).
function UpsideDown.NewLife(player)
	local b = before[player]
	if b then UpsideDown.Set(player, b.was) end
end

-- THE SERVER'S TOO: may this player be that way up just now? As it has them, or as it
-- did until a moment ago (word of it is still on its way, or they are still rolling over).
local LATE = 1.5
local known, since = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
function UpsideDown.May(player, over)
	local now, t = UpsideDown.Of(player), os.clock()
	if known[player] ~= now then
		since[player] = known[player] == nil and -math.huge or t
		known[player] = now
	end
	return over == now or t - since[player] < LATE
end

-- Nothing says where the sky ends: so many studs over the last ceiling they stood on, or
-- where they turned over, they have fallen out of the world.
UpsideDown.LOST = 700

-- Is that body, its root at `cf`, on its head? (Lying down is not.)
function UpsideDown.OnItsHead(cf) return cf.UpVector.Y < -0.5 end

-- What a player says of their body (PuppetSync): on its feet, and on its head without
-- the server's leave, it is put the right way up where it is before anybody hears of it.
function UpsideDown.Righted(player, packet)
	local cf, box = packet.CFRAME, packet.BOX
	local over = UpsideDown.OnItsHead(cf)
	if UpsideDown.May(player, over) or not over then return cf, box end
	-- (About the middle of the box they move as, so that it stays where it was.)
	local from = typeof(box) == "Vector3" and box or Vector3.new(0, 0, 0)
	local to = Vector3.new(from.X, -from.Y, from.Z)
	local at = cf.Position + from - to
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	look = look.Magnitude > 1e-3 and look.Unit or Vector3.new(0, 0, -1)
	return CFrame.lookAt(at, at + look), box and to
end

--=====================================================================
-- THE TURN
--=====================================================================

-- (In numbers, not by an angle: half a turn by CFrame.Angles is a hair off.)
UpsideDown.TURN = CFrame.fromMatrix(Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), Vector3.new(0, -1, 0), Vector3.new(0, 0, -1))

function UpsideDown.Point(v) return Vector3.new(v.X, -v.Y, -v.Z) end
function UpsideDown.Frame(cf) return UpsideDown.TURN * cf end

-- A point, a direction or a CFrame out of one world into the other. `over`: is
-- there any difference (State.upsideDown)?
function UpsideDown.Turn(what, over)
	if not over then return what end
	if typeof(what) == "CFrame" then return UpsideDown.TURN * what end
	return Vector3.new(what.X, -what.Y, -what.Z)
end

-- View angles (degrees) that look the same way in the other world.
function UpsideDown.Angles(yaw, pitch, over)
	if not over then return yaw, pitch end
	return 180 - yaw, -pitch
end

-- That player's up, in the world, so long.
function UpsideDown.Up(studs, over)
	return Vector3.new(0, over and -studs or studs, 0)
end

--=====================================================================
-- ROLLING OVER
--=====================================================================

-- How far there still is to roll, in radians, `since` seconds after turning: all of
-- half a turn at first (as you were), none at the end. Eased both ends.
function UpsideDown.Roll(since)
	local t = since / UpsideDown.TIME
	if t >= 1 then return 0 end
	if t <= 0 then return math.pi end
	return math.pi * (1 - t * t * (3 - 2 * t))
end

--=====================================================================
-- THE WORLD, ASKED FROM YOUR OWN
--=====================================================================
-- What the movement asks of the world (Player/Physics, HullCollision,
-- TerrainHull): the same questions as workspace's own, answered turned over
-- while `World.over` is set. Physics sets it, for as long as one step of it takes;
-- to everyone else, NPCs among them, this is workspace.

local World = { over = false }
UpsideDown.World = World

local function point(v) return Vector3.new(v.X, -v.Y, -v.Z) end

local function turned(hit)
	return hit and {
		Instance = hit.Instance, Material = hit.Material, Distance = hit.Distance,
		Position = point(hit.Position), Normal = point(hit.Normal),
	} or nil
end

function World.Raycast(from, by, params)
	if not World.over then return workspace:Raycast(from, by, params) end
	return turned(workspace:Raycast(point(from), point(by), params))
end

-- A box square to the world, its middle at `from`. (Turned over it is the same box.)
function World.Boxcast(from, size, by, params)
	if not World.over then return workspace:Blockcast(CFrame.new(from), size, by, params) end
	return turned(workspace:Blockcast(CFrame.new(point(from)), size, point(by), params))
end

function World.PartsIn(at, size, params)
	return workspace:GetPartBoundsInBox(CFrame.new(World.over and point(at) or at), size, params)
end

-- Where a part is.
function World.FrameOf(part)
	if not World.over then return part.CFrame end
	return UpsideDown.TURN * part.CFrame
end

function World.NearestOn(part, at)
	if not World.over then return part:GetClosestPointOnSurface(at) end
	return point(part:GetClosestPointOnSurface(point(at)))
end

-- Any point or direction: there, or back.
function World.Turn(v)
	return World.over and point(v) or v
end

return UpsideDown
