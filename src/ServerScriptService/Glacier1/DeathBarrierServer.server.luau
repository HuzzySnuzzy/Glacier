-- Script: DeathBarrierServer
-- Parent: Glacier1
--
-- Kills whoever touches a DEATH BARRIER (ReplicatedStorage.GlacierModules.
-- DeathBarriers has what they are and what they can say): players and NPCs, by
-- Health.Kill -- armour, a shield or being down don't come into it, nobody is
-- credited, and an NPC counts as dead (a Zombies round still ends). A vehicle
-- goes too, with who is in it. God mode is spared, and so is one sheltered (a
-- teleport warming up).
--
-- It also gets the parts ready: not solid, not met by rounds or the camera,
-- hidden unless BarrierVisible, and never on an NPC's route.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules   = ReplicatedStorage:WaitForChild("GlacierModules")
local Barriers  = require(Modules:WaitForChild("DeathBarriers"))
local Config    = require(Modules:WaitForChild("Config"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local Glacier   = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry  = require(script.Parent:WaitForChild("Registry"))

local STEP = 0.1
local FASTEST = 250        -- studs a second: further than this between two looks is a teleport, not a way
local ROUTE = "GlacierBarrierRoute"

--=====================================================================
-- THE PARTS
--=====================================================================

-- Kept off NPCs' routes while it kills them (NPCServer: DangerZone is never
-- crossed).
local function route(part, tagged)
	local mod = part:FindFirstChild(ROUTE)
	if Barriers.Enabled(tagged) and Barriers.For(tagged, "npc") then
		if mod then return end
		mod = Instance.new("PathfindingModifier")
		mod.Name = ROUTE
		mod.Label = "DangerZone"
		mod.Parent = part
	elseif mod then
		mod:Destroy()
	end
end

Barriers.Each(function(part, tagged)
	if not part:IsDescendantOf(workspace) then return end
	if not part.Anchored and #part:GetJoints() == 0 then part.Anchored = true end   -- (loose, it would fall away)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	pcall(function() part.AudioCanCollide = false end)
	if tagged:GetAttribute("BarrierVisible") ~= true then
		part.Transparency = 1
		for _, d in ipairs(part:GetDescendants()) do
			if d:IsA("Decal") or d:IsA("Texture") then d.Transparency = 1 end
			if d:IsA("SurfaceGui") or d:IsA("BillboardGui") then d.Enabled = false end
		end
	end
	route(part, tagged)
	for _, name in ipairs({ "BarrierEnabled", "BarrierFor" }) do
		tagged:GetAttributeChangedSignal(name):Connect(function()
			if part.Parent then route(part, tagged) end
		end)
	end
end)

--=====================================================================
-- WHO IS IN ONE
--=====================================================================

local was = {}   -- [body or vehicle] = where it was at the last look

-- A body from its feet to over its head, `root` being the middle of it: the
-- middle and half the size of that. Just clear of the floor it stands on, so a
-- slab lying on it is touched and one under it is not.
local function span(root, feet)
	local lo, hi = feet + 0.05, math.max(root.Y + 1.6, feet + 1)
	return Vector3.new(root.X, (lo + hi) / 2, root.Z), Vector3.new(Barriers.BODY.X, (hi - lo) / 2, Barriers.BODY.Z)
end

-- Where a player's feet are: the lowest of the boxes shots are tested against
-- (crouched, mid-jump, prone), else a standing body's.
local function feetOf(plr, root)
	local ws, low = Registry.WeaponServer, nil
	local ok, boxes = pcall(function() return ws.BoxesNow(plr) end)
	if ok and type(boxes) == "table" then
		for _, b in pairs(boxes) do
			local cf, s = b.cf, b.size
			if typeof(cf) == "CFrame" and typeof(s) == "Vector3" then
				local y = cf.Position.Y - (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
				low = low and math.min(low, y) or y
			end
		end
	end
	return math.clamp(low or root.Y - 3, root.Y - 3.2, root.Y - 0.5)
end

-- The barrier `body` has met since the last look, now that it is at `at`.
local function met(seen, body, at, kind, dt, half)
	local from = was[body]
	if not from or (at - from).Magnitude > FASTEST * math.max(dt, STEP * 2) then from = at end
	seen[body] = at
	return Barriers.Hit(from, at, kind, half)
end

local function spared(puppet)
	return puppet:GetAttribute("God") == true or puppet:GetAttribute("Sheltered") == true
end

local function kill(who, puppet, barrier)
	-- (For a game that gets one up again where it fell: not in there.)
	puppet:SetAttribute("InBarrier", true)
	Glacier.Kill(who, nil, Barriers.Cause(barrier))
end

local function step(dt)
	local seen, dead = {}, {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local puppet = Glacier.IsAlive(plr) and Glacier.PuppetOf(plr)
		local at = puppet and Glacier.PositionOf(plr, "player")
		local barrier, half = nil, nil
		if at then
			at, half = span(at, feetOf(plr, at))
			barrier = met(seen, puppet, at, "player", dt, half)
		end
		if barrier and not spared(puppet) then table.insert(dead, { plr, puppet, barrier }) end
	end
	local npcs = Registry.NPC
	local listed, list = pcall(function() return npcs.List() end)
	if listed and type(list) == "table" then
		for _, npc in ipairs(list) do
			local model = npc.model
			local root = model and model.Parent and model:GetAttribute("Dead") ~= true and model.PrimaryPart
			local barrier = nil
			if root then
				local at, half = span(root.Position, typeof(npc.pos) == "Vector3" and npc.pos.Y or root.Position.Y - 3)
				barrier = met(seen, model, at, "npc", dt, half)
			end
			if barrier and not spared(model) then table.insert(dead, { model, model, barrier }) end
		end
	end
	local cars, gone = Registry.Vehicles, {}
	if cars then
		for _, model in ipairs(cars.All()) do
			local cf, chassis = cars.PoseOf(model), model.PrimaryPart
			local r = chassis and math.min(chassis.Size.X, chassis.Size.Y, chassis.Size.Z) / 2 or 1
			local barrier = cf and met(seen, model, cf.Position, "player", dt, Vector3.new(r, r, r))
			if barrier then
				table.insert(gone, model)
				for _, plr in ipairs(Players:GetPlayers()) do
					local puppet = cars.SeatOf(plr) == model and Glacier.PuppetOf(plr)
					if puppet and not spared(puppet) then table.insert(dead, { plr, puppet, barrier }) end
				end
			end
		end
	end
	was = seen   -- (whoever died, left or respawned starts afresh)
	for _, d in ipairs(dead) do
		local ok, err = pcall(kill, d[1], d[2], d[3])
		if not ok then warn("[DeathBarriers] " .. tostring(err)) end
	end
	for _, model in ipairs(gone) do pcall(cars.Remove, model) end
end

task.spawn(function()
	while true do
		local waited = GameClock.Wait(STEP)
		local ok, err = pcall(step, waited)
		if not ok then warn("[DeathBarriers] " .. tostring(err)) task.wait(1) end
	end
end)

Config.Command("barrier_list", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "every death barrier in the world, who it kills and whether it is on",
	run = function(ctx)
		local lines = {}
		for _, b in ipairs(Barriers.All()) do
			table.insert(lines, ("  %-40s %s%s"):format(b.part:GetFullName(),
				tostring(b.tagged:GetAttribute("BarrierFor") or "all"), Barriers.Enabled(b.tagged) and "" or "  (off)"))
		end
		table.sort(lines)
		ctx.reply(#lines > 0 and table.concat(lines, "\n") or "[barriers] none in the world")
		return true
	end,
})
