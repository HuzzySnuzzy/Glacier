-- ModuleScript: BodyBoxes
-- Parent: Player
--
-- OTHER BODIES IN YOUR WAY, players and NPCs: each is its COLLISION BOX to
-- you -- a player's RawBody, an NPC's hull -- standing where its body is
-- drawn, square to the world as your own is. Never the puppet: its arms, its
-- head and whatever it wears are no more in your way than air.
--
--   mv_playerBlock      other players are in your way (0: walk through them)
--   mv_npcBlock         NPCs are
--   mv_npcBlockAbove    an NPC's box counts this much higher, so a horde is
--                       not hopped over (a player's, and a bot's playing as
--                       one, is just the box)
--   cl_showbody         draws them all, and your own
--
-- You can't walk into one or stand on it (you are slid off the side as you
-- come down). Only ever pushed SIDEWAYS, by a move swept against the world,
-- so one walking into you never puts you inside a wall: pinned against one,
-- you stay where you are -- and on YOUR side of it: which side that is is
-- remembered while you overlap (sides), so being pressed past its middle
-- never lets you out the far side.
--
-- WHERE A PLAYER'S BOX IS comes from them: from the root they send to the
-- middle of the box, and how tall it is just now (crouched, prone). Their
-- RawBody is put there on this screen -- the server's copy never leaves the
-- place they spawned. Nothing sent (noclip, a vehicle, dead): not in the way.
--
-- Plain Lua 5.1 (tools/test_bodyboxes.lua runs it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local BodyBox = require(Modules:WaitForChild("BodyBox"))
local State = require(script.Parent.State)

local BodyBoxes = {}

local GAP = 0.02            -- kept between you and a wall you are pushed at
local TOUCHING = 0.15       -- this close is touching: no going any closer
local OUT = 24              -- studs/s you are eased out of a player (what you see of them is a moment old)
local FAR_OFF = 4           -- a box further than this from its body's root is nonsense

local boxes = {}            -- [Player] = { puppet, at, size }
local sides = setmetatable({}, { __mode = "k" })   -- [Player | an NPC's hull] = the way from it to you
local hulls, listed = {}, nil   -- the other players' RawBodies in the world, and the same as a list
local npcs                  -- workspace.NPCs

local function on(name) return Config[name] ~= false end

--=====================================================================
-- THE OTHER PLAYERS' HULLS
--=====================================================================

local mine = tostring(Players.LocalPlayer.UserId) .. "RawBody"

local function heed(child)
	if string.sub(child.Name, -7) ~= "RawBody" or child.Name == mine or not child:IsA("BasePart") then return end
	hulls[child], listed = true, nil
	-- (Nothing on this screen casts at it or bumps into it: it is for this.)
	child.CanCollide, child.CanQuery, child.CanTouch = false, false, false
	child.LocalTransparencyModifier = 1
end
workspace.ChildAdded:Connect(heed)
workspace.ChildRemoved:Connect(function(child)
	if hulls[child] then hulls[child], listed = nil, nil end
end)
for _, child in ipairs(workspace:GetChildren()) do heed(child) end

-- All of them, bodies and all: what a cast that asks after the map leaves out.
function BodyBoxes.Hulls()
	if not listed then
		listed = {}
		for hull in pairs(hulls) do table.insert(listed, hull) end
	end
	return listed
end

-- YOURS, for the others: from the root you send to the middle of your box,
-- and how tall it is. nil: you are not in anybody's way.
function BodyBoxes.Mine()
	local body = State.playerBody
	if not body or State.dead or State.noclip or State.ufoFlying or State.inVehicle or not State.puppetBox then return nil end
	return State.puppetBox, body.Size.Y
end

-- Another player's, as they are being drawn: root, and what they sent of it. Gives the
-- middle of their box, and the height of its bottom -- the end their feet are at: its top,
-- of one on their head (UpsideDown); nil: they have none now.
function BodyBoxes.Place(plr, puppet, root, off, tall)
	local hull = puppet.Parent
	if not (hull and typeof(off) == "Vector3" and type(tall) == "number" and off.Magnitude <= FAR_OFF) then
		boxes[plr], sides[plr] = nil, nil
		return nil
	end
	-- (How wide is not theirs to say, nor that they are a tower.)
	local scale = puppet:FindFirstChild("BodyScale")
	local base = State.baseSize * (scale and scale:IsA("NumberValue") and scale.Value or 1)
	local size = Vector3.new(base.X, math.max(math.min(tall, base.Y), 0.5), base.Z)
	local at = root.Position + off
	local box = boxes[plr] or {}
	boxes[plr] = box
	box.puppet, box.at, box.size = puppet, at, size
	if hull.Size ~= size then hull.Size = size end
	hull.CFrame = CFrame.new(at)
	return at, at.Y - (root.UpVector.Y < 0 and -size.Y or size.Y) / 2
end

--=====================================================================
-- IN YOUR WAY
--=====================================================================

-- fn(key, middle, size, above, soft) for each there is.
local function each(fn)
	-- (Down, you are nobody's obstacle and nobody is yours: whoever kneels to
	-- pick you up would push you away.)
	if on("mv_playerBlock") and not State.isDowned then
		for plr, box in pairs(boxes) do
			local puppet = box.puppet
			if not (plr.Parent and puppet.Parent) then
				boxes[plr] = nil
			elseif puppet:GetAttribute("Dead") ~= true and puppet:GetAttribute("Downed") ~= true then
				fn(plr, box.at, box.size, 0, true)
			end
		end
	end
	if not on("mv_npcBlock") then return end
	if not (npcs and npcs.Parent) then npcs = workspace:FindFirstChild("NPCs") end
	if not npcs then return end
	local above = tonumber(Config.mv_npcBlockAbove) or 3
	for _, hull in ipairs(npcs:GetChildren()) do
		local puppet = hull:IsA("BasePart") and hull:FindFirstChild("Puppet")
		local root = puppet and puppet.PrimaryPart
		if root and puppet:GetAttribute("Dead") ~= true and puppet:GetAttribute("Downed") ~= true then
			-- Its box, where it is drawn (the server's stands a moment ahead).
			local at = root.Position
			fn(hull, Vector3.new(at.X, hull.Position.Y, at.Z), hull.Size, puppet:GetAttribute("BotPlayer") ~= nil and 0 or above, false)
		end
	end
end

-- Within `margin` of touching that one: the way from it to you (a flat unit
-- vector), how far along it until you are clear, and how much of you is
-- behind that face, sideways. nil: nowhere near.
local function touch(key, at, box, above, soft, pos, vel, size, margin)
	if pos.Y + size.Y / 2 <= at.Y - box.Y / 2 or pos.Y - size.Y / 2 >= at.Y + box.Y / 2 + above then
		sides[key] = nil
		return nil
	end
	local dx, dz = pos.X - at.X, pos.Z - at.Z
	local nx, nz = (size.X + box.X) / 2, (size.Z + box.Z) / 2
	local depth, ox, oz = BodyBox.In(dx, dz, nx, nz)
	if depth <= -margin then
		if depth < -1 then sides[key] = nil end
		return nil
	end
	local side = sides[key]
	if not side or depth < math.min(nx, nz) * 0.6 then
		-- One right inside the other: two players go opposite ways; off an
		-- NPC, back the way you came.
		if math.abs(dx) < 0.05 and math.abs(dz) < 0.05 then
			if soft then
				ox, oz = Players.LocalPlayer.UserId < key.UserId and -1 or 1, 0
			elseif math.abs(vel.X) > math.abs(vel.Z) then
				ox, oz = vel.X > 0 and -1 or 1, 0
			else
				ox, oz = 0, vel.Z > 0 and -1 or 1
			end
		end
		side = Vector3.new(ox, 0, oz)
		sides[key] = side
	end
	if side.X ~= 0 then return side, nx - dx * side.X, nz - math.abs(dz) end
	return side, nz - dz * side.Z, nx - math.abs(dx)
end

-- BEFORE a move: none of your velocity goes into one you touch, so you slide
-- along it -- but for one only a corner of you would catch on (mv_cornerSlide),
-- which you slip round.
function BodyBoxes.Clip(pos, vel, size)
	local corner = tonumber(Config.mv_cornerSlide) or 0
	each(function(key, at, box, above, soft)
		local side, _, behind = touch(key, at, box, above, soft, pos, vel, size, TOUCHING)
		if not side or behind <= corner then return end
		local into = -(vel.X * side.X + vel.Z * side.Z)
		if into > 0 then vel = vel + side * into end
	end)
	return vel
end

-- AFTER it: out of any you are in, to your side of it. sweep(from, by): what
-- in the world stops that, if anything.
function BodyBoxes.Block(pos, vel, size, dt, sweep)
	local corner = tonumber(Config.mv_cornerSlide) or 0
	each(function(key, at, box, above, soft)
		local side, along, behind = touch(key, at, box, above, soft, pos, vel, size, 0)
		if not side or along <= 1e-4 then return end
		-- (Only a corner of you is caught: out sideways to the way you are
		-- going, not back.)
		local x, z = math.abs(vel.X), math.abs(vel.Z)
		if behind <= corner and (along > corner or (side.X ~= 0 and x > z) or (side.X == 0 and z > x)) then
			if side.X ~= 0 then
				side = Vector3.new(0, 0, pos.Z < at.Z and -1 or 1)
			else
				side = Vector3.new(pos.X < at.X and -1 or 1, 0, 0)
			end
			along = behind
		end
		if soft then along = math.min(along, OUT * dt) end
		local hit = sweep(pos, side * along)
		if hit then along = math.max(hit.Distance - GAP, 0) end
		pos = pos + side * along
		local into = -(vel.X * side.X + vel.Z * side.Z)
		if into > 0 then vel = vel + side * into end
	end)
	return pos, vel
end

--=====================================================================
-- SEEN  (cl_showbody)
--=====================================================================

local drawn = {}

function BodyBoxes.Draw()
	local n = 0
	if Config.cl_showbody == true then
		each(function(_, at, box)
			n = n + 1
			local part = drawn[n]
			if not (part and part.Parent) then
				part = Instance.new("Part")
				part.Name = "BodyBox"
				part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
				part.Material, part.Color, part.Transparency = Enum.Material.ForceField, Color3.fromRGB(120, 255, 160), 0
				part.Parent = workspace.CurrentCamera
				drawn[n] = part
			end
			part.Size, part.CFrame = box, CFrame.new(at)
		end)
	end
	for i = #drawn, n + 1, -1 do
		drawn[i]:Destroy()
		drawn[i] = nil
	end
end

return BodyBoxes
