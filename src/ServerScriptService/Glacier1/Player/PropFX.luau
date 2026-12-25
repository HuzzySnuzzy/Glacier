-- ModuleScript: PropFX
-- Parent: Player
--
-- WHAT A BREAK LOOKS LIKE. When a Destructible breaks, the server hides it
-- and sends each of its parts' frame, size and look here (PropServer,
-- "PropBreakFX"); this throws shards of them out from where it was hit,
-- lets them fall and tumble, and fades them away. Client-side only: shards
-- are a sight, not a thing anyone collides with in play -- they sit in
-- BulletFX, which the movement sweeps ignore, so nobody trips on glass.
--
--   shatter   thin wedges, the part's own colour and see-through-ness
--   crumble   chunks
--   vanish    nothing thrown: it is simply gone
--
-- cl_prop_debris scales how many (0 none). A cap keeps a room of windows
-- going at once from flooding the client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local PropFX = {}

local PER_BREAK = 48       -- shards a break throws at cl_prop_debris 1
local POP_SOUND = "rbxasset://sounds/clickfast.wav"
local MAX_LIVE = 260       -- shards alive at once, oldest go first
local LIFE = 5             -- seconds before a shard fades
local FADE = 0.8

local DEFAULT_SOUND = {
	shatter = "rbxasset://sounds/glassbreak.wav",
	crumble = "rbxasset://sounds/collide.wav",
}

local live = {}            -- shards, oldest first
local rng = Random.new()

local function folder()
	local f = workspace:FindFirstChild("BulletFX")
	if not f then
		f = Instance.new("Folder")
		f.Name = "BulletFX"
		f.Parent = workspace
	end
	return f
end

local function retire(shard)
	if shard.Parent then shard:Destroy() end
end

local function track(shard)
	table.insert(live, shard)
	while #live > MAX_LIVE do
		retire(table.remove(live, 1))
	end
	GameClock.Delay(LIFE * rng:NextNumber(0.8, 1.2), function()
		if not shard.Parent then return end
		local tween = TweenService:Create(shard, TweenInfo.new(FADE), { Transparency = 1 })
		tween:Play()
		tween.Completed:Wait()
		retire(shard)
		local i = table.find(live, shard)
		if i then table.remove(live, i) end
	end)
end

local function shardSize(effect, size)
	local biggest = math.max(size.X, size.Y, size.Z)
	local thinnest = math.min(size.X, size.Y, size.Z)
	if effect == "shatter" then
		local face = math.clamp(biggest / 4, 0.3, 1.6)
		return Vector3.new(math.clamp(thinnest, 0.05, 0.2),
			rng:NextNumber(0.25, face), rng:NextNumber(0.25, face))
	end
	local chunk = math.clamp(biggest / 5, 0.3, 1.8)
	return Vector3.new(rng:NextNumber(0.25, chunk), rng:NextNumber(0.25, chunk), rng:NextNumber(0.25, chunk))
end

local function throwPiece(effect, piece, count, point, direction, into)
	local cf, size, color, material, transparency = piece[1], piece[2], piece[3], piece[4], piece[5]
	if typeof(cf) ~= "CFrame" or typeof(size) ~= "Vector3" then return end
	for _ = 1, count do
		local shard = Instance.new(effect == "shatter" and "WedgePart" or "Part")
		shard.Size = shardSize(effect, size)
		shard.CFrame = cf * CFrame.new(
			rng:NextNumber(-0.5, 0.5) * size.X,
			rng:NextNumber(-0.5, 0.5) * size.Y,
			rng:NextNumber(-0.5, 0.5) * size.Z)
			* CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28))
		if typeof(color) == "Color3" then shard.Color = color end
		if typeof(material) == "EnumItem" then shard.Material = material end
		shard.Transparency = tonumber(transparency) or 0
		shard.TopSurface = Enum.SurfaceType.Smooth
		shard.BottomSurface = Enum.SurfaceType.Smooth
		shard.CastShadow = false
		shard.CanTouch = false
		shard.Anchored = false
		shard.Parent = into

		-- Out from where it was hit, along the hit, and a little up.
		local from = typeof(point) == "Vector3" and point or cf.Position
		local away = shard.Position - from
		away = away.Magnitude > 1e-3 and away.Unit or Vector3.new(rng:NextNumber(-1, 1), 0.5, rng:NextNumber(-1, 1)).Unit
		local push = typeof(direction) == "Vector3" and direction or Vector3.zero
		-- (At the game's time scale, as everything Roblox moves.)
		local pace = GameClock.Scale()
		shard.AssemblyLinearVelocity = (away * rng:NextNumber(4, 14) + push * rng:NextNumber(4, 12)
			+ Vector3.new(0, rng:NextNumber(2, 7), 0)) * pace
		shard.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12)) * pace
		track(shard)
	end
end

local function playSound(id, at)
	if id == nil or id == "" or typeof(at) ~= "Vector3" then return end
	-- An id typed as digits (the attribute is text) is an asset id.
	if type(id) == "number" or (type(id) == "string" and string.match(id, "^%d+$")) then
		id = "rbxassetid://" .. id
	end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Position = at
	holder.Parent = folder()
	local sound = Instance.new("Sound")
	sound.SoundId = tostring(id)
	sound.Volume = 0.9
	sound.RollOffMaxDistance = 220
	sound.Parent = holder
	sound:Play()
	GameClock.Delay(4, function() holder:Destroy() end)
end

local function onBreak(packet)
	if type(packet) ~= "table" or type(packet.pieces) ~= "table" or #packet.pieces == 0 then return end
	local effect = tostring(packet.effect or "crumble")
	local first = packet.pieces[1]
	local at = typeof(packet.point) == "Vector3" and packet.point
		or (typeof(first[1]) == "CFrame" and first[1].Position) or nil

	local amount = math.clamp(tonumber(Config.cl_prop_debris) or 1, 0, 3)
	if effect ~= "vanish" and amount > 0 then
		local into = folder()
		local budget = math.floor(PER_BREAK * amount)
		local per = math.max(1, math.floor(budget / #packet.pieces))
		for _, piece in ipairs(packet.pieces) do
			local size = piece[2]
			local volume = typeof(size) == "Vector3" and size.X * size.Y * size.Z or 1
			local count = math.clamp(math.floor(volume ^ (1 / 3) * 3 * amount), 2, per)
			throwPiece(effect, piece, count, packet.point, packet.direction, into)
		end
	end
	playSound(packet.sound or DEFAULT_SOUND[effect], at)
end

-- A BODY THAT SHATTERS (DeathEffect "Shatter" on it: an NPC kind's
-- deathEffect): gone at once on this screen, and in its place shards of
-- every part of it -- glassy, its own colours -- thrown out from where it was
-- hit and pushed the way the blow went, with the sound of breaking glass.
-- `info` is the death's (BodyDied, Health.RagdollInfo): where it was hit
-- (at) and the way the blow went (dir), when it has them.
function PropFX.ShatterBody(puppet, info)
	info = type(info) == "table" and info or {}
	local pieces = {}
	for _, d in ipairs(puppet:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Name ~= "HumanoidRootPart" and d.Transparency < 0.95 and d.Size.Magnitude > 0.3 then
				table.insert(pieces, { d.CFrame, d.Size, d.Color, Enum.Material.Glass, 0.15 })
			end
			d.LocalTransparencyModifier = 1
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.LocalTransparencyModifier = 1
		elseif d:IsA("ParticleEmitter") then
			d.Enabled = false
		end
	end
	if #pieces == 0 then return end
	local root = puppet.PrimaryPart
	local at = typeof(info.at) == "Vector3" and info.at or (root and root.Position) or pieces[1][1].Position
	local push = typeof(info.dir) == "Vector3" and info.dir or nil
	if push and push.Magnitude > 1e-3 then push = push.Unit else push = nil end

	local amount = math.clamp(tonumber(Config.cl_prop_debris) or 1, 0, 3)
	if amount > 0 then
		local into = folder()
		local per = math.max(1, math.floor(PER_BREAK * amount / #pieces))
		for _, piece in ipairs(pieces) do
			local size = piece[2]
			local count = math.clamp(math.floor((size.X * size.Y * size.Z) ^ (1 / 3) * 3 * amount), 2, per)
			throwPiece("shatter", piece, count, at, push, into)
		end
	end
	playSound(DEFAULT_SOUND.shatter, at)
end

-- CONFETTI, out of the middle of a body (BodyFun's): bits of bright paper
-- thrown up, that come down slowly.
local PAPER = 26
function PropFX.Confetti(puppet)
	local root = puppet.PrimaryPart or puppet:FindFirstChildWhichIsA("BasePart")
	local amount = math.clamp(tonumber(Config.cl_prop_debris) or 1, 0, 3)
	if not root or amount <= 0 then return end
	local into, pace = folder(), GameClock.Scale()
	for _ = 1, math.floor(PAPER * amount) do
		local bit = Instance.new("Part")
		bit.Name = "Confetti"
		bit.Size = Vector3.new(rng:NextNumber(0.14, 0.26), 0.03, rng:NextNumber(0.1, 0.18))
		bit.CFrame = root.CFrame * CFrame.new(rng:NextNumber(-0.7, 0.7), rng:NextNumber(-0.5, 1.5), rng:NextNumber(-0.4, 0.4))
		bit.Color = Color3.fromHSV(rng:NextNumber(), 0.75, 1)
		bit.Material = Enum.Material.SmoothPlastic
		bit.CastShadow, bit.CanCollide, bit.CanTouch, bit.CanQuery = false, false, false, false
		local at = Instance.new("Attachment")
		at.Parent = bit
		-- Most of its weight held up, and drag: paper.
		local hold = Instance.new("VectorForce")
		hold.Attachment0, hold.RelativeTo, hold.ApplyAtCenterOfMass = at, Enum.ActuatorRelativeTo.World, true
		hold.Force = Vector3.new(0, bit:GetMass() * workspace.Gravity * 0.88, 0)
		hold.Parent = bit
		bit.Parent = into
		local a = rng:NextNumber(0, math.pi * 2)
		local out = rng:NextNumber(2, 9)
		bit.AssemblyLinearVelocity = Vector3.new(math.cos(a) * out, rng:NextNumber(8, 20), math.sin(a) * out) * pace
		bit.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-14, 14), rng:NextNumber(-14, 14), rng:NextNumber(-14, 14)) * pace
		track(bit)
	end
	playSound(POP_SOUND, root.Position)
end

-- Every shard gone (Player/MapClean).
function PropFX.Clear()
	for _, shard in ipairs(live) do retire(shard) end
	table.clear(live)
end

function PropFX.Init()
	local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("PropBreakFX", 10)
	if not remote then
		warn("[PropFX] PropBreakFX remote missing -- breaks will not throw shards")
		return
	end
	remote.OnClientEvent:Connect(function(packet)
		local ok, err = pcall(onBreak, packet)
		if not ok then warn("[PropFX] " .. tostring(err)) end
	end)
end

return PropFX
