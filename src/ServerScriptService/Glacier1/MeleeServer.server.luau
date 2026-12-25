-- Script: MeleeServer
-- Parent: Glacier1
--
-- QUICK MELEE (+melee, Z): a swing with whatever is in your hands, as Call
-- of Duty's knife. The client sends where it is looking (Player/Weapons);
-- here the server finds what that swing reaches -- the nearest player, NPC
-- or training dummy within sv_melee_range, in front of you, with nothing
-- solid between -- and hurts it by sv_melee_damage (150: a player in one
-- blow; a zombie on round 1 in one, round 2 in two). THE SAME IN EVERY MODE,
-- and with none: no pack has numbers of its own for it. Window clips
-- (PlayerClip) do not stop it: a zombie at the boards can be knifed through.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Glacier  = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Registry = require(script.Parent:WaitForChild("Registry"))
local Health   = require(script.Parent:WaitForChild("Health"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))

-- THE KNIFE a player swings: the melee weapon in their hands, else theirs
-- (the MeleeKnife attribute a game mode sets -- Zombies' map knife, one off a
-- wall), else everyone's (sv_melee_knife). Its module's `meleeDamage`, when it
-- has one, is what a blow does instead of sv_melee_damage. Third: whether it
-- is the one in their hands.
local function knifeOf(plr)
	local okH, held = pcall(Glacier.HeldClass, plr)
	held = okH and ItemRegistry.BladeOf(held) or nil
	if held then
		local okS, stats = pcall(ItemRegistry.Stats, held)
		return held, okS and stats or nil, true
	end
	local own = plr:GetAttribute("MeleeKnife")
	local class = ItemRegistry.KnifeClass((type(own) == "string" and own ~= "") and own or Config.Values.sv_melee_knife)
	if not class then return nil, nil, false end
	local okS, stats = pcall(ItemRegistry.Stats, class)
	return class, okS and stats or nil, false
end

local function knifeDamage(plr)
	local _, stats = knifeOf(plr)
	local dmg = type(stats) == "table" and tonumber(stats.meleeDamage) or nil
	return dmg and math.max(dmg, 0) or nil
end

local remote = Glacier.EnsureRemote("GlacierMelee", "RemoteEvent")

local CONE = math.cos(math.rad(55))   -- how far off where you look it still reaches
local IGNORE_FOLDERS = { "BulletFX", "WeaponDrops" }

local lastSwing = {}

local function castParams(attacker)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, name in ipairs(IGNORE_FOLDERS) do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	for _, f in ipairs(workspace:GetChildren()) do
		if f:GetAttribute("GlacierLoose") == true then table.insert(ignore, f) end
	end
	-- Bodies are not walls: only the world stops a swing.
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = Glacier.RawBody(plr)
		if body then table.insert(ignore, body) end
		local puppet = Glacier.PuppetOf(plr)
		if puppet then table.insert(ignore, puppet) end
	end
	local npcs = Registry.NPC
	if npcs and npcs.List then
		for _, npc in ipairs(npcs.List()) do
			if npc.model then table.insert(ignore, npc.model) end
		end
	end
	for _, model in ipairs(CollectionService:GetTagged("TrainingDummy")) do
		table.insert(ignore, model)
	end
	params.FilterDescendantsInstances = ignore
	pcall(function() params.RespectCanCollide = true end)
	return params
end

-- Nothing solid between: a window's clip (PlayerClip) does not count.
local function reaches(from, to, params)
	local at = from
	for _ = 1, 3 do
		local delta = to - at
		if delta.Magnitude < 0.05 then return true end
		local hit = workspace:Raycast(at, delta, params)
		if not hit then return true end
		if hit.Instance:GetAttribute("PlayerClip") ~= true then return false end
		at = hit.Position + delta.Unit * 0.05
	end
	return true
end

-- WHERE IT LANDS on the world, straight ahead: a window's clip and what
-- can't be seen are passed through.
local function surfaceAhead(eye, look, dist, params)
	local at, left = eye, dist
	for _ = 1, 3 do
		local hit = workspace:Raycast(at, look * left, params)
		if not hit then return nil end
		local inst = hit.Instance
		if inst:GetAttribute("PlayerClip") ~= true and not (inst:IsA("BasePart") and inst.Transparency >= 0.95) then
			return hit
		end
		left -= (hit.Position - at).Magnitude + 0.05
		at = hit.Position + look * 0.05
		if left <= 0 then return nil end
	end
	return nil
end

-- AN IMPACT everyone sees and hears, as a round's (Player/ImpactFX):
-- blood on a body; on a surface its particles, a small mark and its own
-- impact sound.
local function impact(pos, normal, material, body)
	local fx = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("BulletFX")
	if fx and fx:IsA("BaseRemoteEvent") then
		fx:FireAllClients({ melee = true, hitPos = pos, hitNormal = normal, material = material, body = body or nil })
	end
end

-- WHAT IT LANDED ON, for game modes (Glacier.On("MeleeHit")): the body,
-- or the part of the world in front of you.
local ServerStorage = game:GetService("ServerStorage")
local function landed(plr, instance, position, isBody)
	local e = ServerStorage:FindFirstChild("OnMeleeHit")
	if not e then
		e = Instance.new("BindableEvent")
		e.Name = "OnMeleeHit"
		e.Parent = ServerStorage
	end
	e:Fire(plr, instance, position, isBody == true)
end

local function friendly(attacker, victim)
	if Config.Values.mp_friendlyfire == true then return false end
	return Glacier.SameSide(attacker, victim)
end

-- THE KNIFE IN THE HAND, for everyone watching (Player/Knife does your own
-- view): a box knife on the right arm and the arm's stab (BodyPose's Stab
-- act), for as long as the swing.
local STAB_TIME = 0.5
local KnifeTrail = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("KnifeTrail"))
local function showStab(plr, knife, lunged)
	local puppet = Glacier.PuppetOf(plr)
	if not puppet then return end
	local start = GameClock.Shared()
	puppet:SetAttribute("PoseActLength", STAB_TIME)
	puppet:SetAttribute("PoseActStart", start)
	-- A lunge's blow is a stab straight ahead; any other, a swipe.
	puppet:SetAttribute("PoseAct", lunged and "Stab" or "Swipe")
	-- (One in its hands already swings that.)
	local class, _, inHand = knifeOf(plr)
	local arm = knife and not inHand and puppet:FindFirstChild("Right Arm")
	local made = nil
	local handPoint = nil   -- where the hand holds it, in the knife's place as it lies
	-- The knife's own model when it has one, held as a weapon is held.
	local template = arm and class and ItemRegistry.HeldModel(class)
	local armGrip = arm and arm:FindFirstChild("RightGripAttachment")
	if template and armGrip and arm:IsA("BasePart") and not arm:FindFirstChild("GlacierKnife") then
		made = template:Clone()
		made.Name = "GlacierKnife"
		local handle = made:IsA("Model") and (made.PrimaryPart or made:FindFirstChildWhichIsA("BasePart", true)) or nil
		if handle then
			for _, d in ipairs(made:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CanCollide, d.CanQuery, d.CanTouch, d.Massless = false, false, false, true
				end
			end
			ItemRegistry.HoldTogether(made, handle)
			local grip = Instance.new("Motor6D")
			grip.Name = "KnifeGrip"
			grip.Part0, grip.Part1 = arm, handle
			grip.C0 = armGrip.CFrame
			grip.C1 = ItemRegistry.GripFor(class, handle, armGrip.CFrame, "puppet")
			grip.Parent = handle
			handPoint = (handle.CFrame * grip.C1).Position
			made.Parent = arm
		else
			made:Destroy()
			made = nil
		end
	end
	if not made and arm and arm:IsA("BasePart") and not arm:FindFirstChild("GlacierKnife") then
		made = Instance.new("Model")
		made.Name = "GlacierKnife"
		local function piece(name, size, offset, colour, material)
			local p = Instance.new("Part")
			p.Name = name
			p.Size, p.Color, p.Material = size, colour, material
			p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless = false, false, false, false, true
			p.CFrame = arm.CFrame * offset
			local weld = Instance.new("Weld")
			weld.Part0, weld.Part1, weld.C0 = arm, p, offset
			weld.Parent = p
			p.Parent = made
		end
		piece("KnifeHandle", Vector3.new(0.2, 0.5, 0.24), CFrame.new(0, -1.15, -0.05),
			Color3.fromRGB(35, 32, 30), Enum.Material.SmoothPlastic)
		piece("KnifeBlade", Vector3.new(0.04, 1, 0.2), CFrame.new(0, -1.9, 0),
			Color3.fromRGB(185, 190, 196), Enum.Material.Metal)
		made.Parent = arm
	end
	-- Its streak through the cut (ReplicatedStorage.GlacierModules.KnifeTrail).
	if made then
		local trail = KnifeTrail.Make(made, handPoint or (arm and (arm.CFrame * CFrame.new(0, -1, 0)).Position) or nil)
		if trail then
			trail.Enabled = true
			GameClock.Delay(STAB_TIME * 0.6, function() if trail.Parent then trail.Enabled = false end end)
		end
	end
	GameClock.Delay(STAB_TIME + 0.05, function()
		if made then made:Destroy() end
		if puppet.Parent and puppet:GetAttribute("PoseActStart") == start then
			puppet:SetAttribute("PoseAct", nil)
		end
	end)
end

-- `lunged`: the client carried you at it first (Player/Knife), so it is
-- allowed the lunge's reach -- the server sees you a little behind where
-- you got to. `knife`: a knife came out (not a weapon's own swing).
remote.OnServerEvent:Connect(function(plr, look, lunged, knife)
	if Config.Values.sv_melee == false then return end
	if typeof(look) ~= "Vector3" or look.Magnitude < 0.5 or look.Magnitude > 1.5 then return end
	look = look.Unit
	local now = os.clock()
	local cooldown = math.max(tonumber(Config.Values.sv_melee_cooldown) or 0.75, 0.2)
	-- A little slack for the network: the client keeps the real pace.
	if lastSwing[plr] and now - lastSwing[plr] < cooldown * 0.8 then return end
	lastSwing[plr] = now
	if not Glacier.IsAlive(plr) then return end

	local root = Glacier.PositionOf(plr, "player")
	if not root then return end
	local eye = root + Vector3.new(0, 1.5, 0)
	local range = math.clamp(tonumber(Config.Values.sv_melee_range) or 5, 1, 20)
	if lunged == true then
		range = math.max(range, math.clamp(tonumber(Config.Values.sv_melee_lunge) or 0, 0, 20) + 1)
	end
	local damage = math.max(tonumber(Config.Values.sv_melee_damage) or 150, 0)
	-- A knife that came out, with its own say over what it does.
	if knife == true then damage = knifeDamage(plr) or damage end

	pcall(Glacier.SoundKeyAt, "melee_swing", eye)
	pcall(showStab, plr, knife == true, lunged == true)

	-- The nearest thing alive in reach, in front.
	local best, bestDist, bestPoint, bestVictim = nil, math.huge, nil, nil
	local function consider(model, point, victim)
		if not point then return end
		local to = point - eye
		local dist = to.Magnitude
		-- Measured to its middle; a body is about a stud deep.
		if dist > range + 1 then return end
		if dist > 0.5 and to.Unit:Dot(look) < CONE then return end
		if dist < bestDist then best, bestDist, bestPoint, bestVictim = model, dist, point, victim end
	end
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr and Glacier.IsAlive(other) and not friendly(plr, other) then
			local puppet = Glacier.PuppetOf(other)
			if puppet then consider(puppet, Glacier.PositionOf(other, "player"), other) end
		end
	end
	local npcs = Registry.NPC
	if npcs and npcs.List then
		for _, npc in ipairs(npcs.List()) do
			local model = npc.model
			if model and model.Parent and not model:GetAttribute("Dead") and not friendly(plr, model) then
				local r = npc.root or model.PrimaryPart
				consider(model, r and r.Position or model:GetPivot().Position, model)
			end
		end
	end
	for _, model in ipairs(CollectionService:GetTagged("TrainingDummy")) do
		if model:IsA("Model") and model:IsDescendantOf(workspace) and not model:GetAttribute("Dead") then
			consider(model, model:GetPivot().Position, model)
		end
	end
	if not (best and reaches(eye, bestPoint, castParams(plr))) then
		-- Nobody in reach (or a wall in the way): the knife lands on what is there.
		local hit = surfaceAhead(eye, look, range + 0.5, castParams(plr))
		if hit then
			impact(hit.Position, hit.Normal, hit.Material.Name, false)
			landed(plr, hit.Instance, hit.Position, false)
		end
		return
	end

	local push = Vector3.new(bestPoint.X - eye.X, 0, bestPoint.Z - eye.Z)
	local dealt = Health.Damage(best, damage, {
		attacker = plr,
		hitPart = "Torso",
		cause = "melee",
		direction = push.Magnitude > 1e-3 and push.Unit or look,
		at = bestPoint,
	})
	pcall(Glacier.SoundKeyAt, "melee_hit", bestPoint)
	do
		-- Blood where the blade went in: the near side of the body.
		local into = bestPoint - eye
		local dir = into.Magnitude > 1e-3 and into.Unit or look
		impact(bestPoint - dir * 0.6, -dir, nil, true)
	end
	landed(plr, best, bestPoint, true)
	if (tonumber(dealt) or 0) > 0 then
		local fx = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("BulletFX")
		if fx and fx:IsA("BaseRemoteEvent") then
			fx:FireClient(plr, { hitmarker = true, killed = best:GetAttribute("Dead") == true })
		end
	end
end)

Players.PlayerRemoving:Connect(function(plr) lastSwing[plr] = nil end)
