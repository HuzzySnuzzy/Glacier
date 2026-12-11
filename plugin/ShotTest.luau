-- ModuleScript: ShotTest
-- A WEAPON'S SHOT, played out in Studio without pressing Play: a small range
-- far above the map with the gun on it, and the round and the spent case
-- that one shot makes -- with the weapon's own speed, drop, models, nose
-- (ForwardAxis) and shell settings. Six passes:
--
--   1  full speed                 4  slow motion, following the round
--   2  slow motion                5  full speed, following the case
--   3  full speed, following the round   6  slow motion, following the case
--
-- The round flies as the game flies it (straight-line steps along its
-- falling curve, nose first). The case is a stand-in for Roblox's physics:
-- thrown out of the ShellEject attachment as the game throws it, then
-- tumbling, bouncing, sliding and lying down by a few simple rules -- close
-- to what Play does, not the same. Studio's edit mode runs no physics.
--
-- Everything is built in workspace.GlacierShotTest (not saved with the
-- place) and removed when it ends; the camera goes back where it was.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Axis = require(script.Parent.Axis)

local ShotTest = {}

local ORIGIN = Vector3.new(0, 2000, 0)
local RANGE = 260            -- studs of range the round is watched over
local FLOOR_DROP = 4         -- the floor, below the gun
local BULLET_G = 72.7        -- sv_gravity's default, as a round's drop uses
local PASS_CAP = 8           -- real seconds a pass may last at most
local PAUSE = 0.7            -- real seconds between passes

ShotTest.PASSES = {
	{ name = "full speed", slow = false, follow = nil },
	{ name = "slow motion", slow = true, follow = nil },
	{ name = "full speed, following the round", slow = false, follow = "round" },
	{ name = "slow motion, following the round", slow = true, follow = "round" },
	{ name = "full speed, following the case", slow = false, follow = "case" },
	{ name = "slow motion, following the case", slow = true, follow = "case" },
}

local run = nil   -- the test playing: { conn, folder, cam }

local function anchorAll(inst)
	for _, d in ipairs(inst:IsA("BasePart") and { inst } or inst:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then d:Destroy() end
	end
end

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	for k, v in pairs(props) do p[k] = v end
	return p
end

-- The gun's forward, in its pivot's space: the pivot axis nearest the way
-- from its middle to its muzzle (or its longest side, without a muzzle).
local function gunAxes(gun)
	local pivot = gun:GetPivot()
	local boxCF = Axis.Box(gun)
	local muzzle = gun:FindFirstChild("MuzzleAttachment", true)
	local towards
	if muzzle and muzzle:IsA("Attachment") and boxCF then
		towards = pivot:VectorToObjectSpace(muzzle.WorldPosition - boxCF.Position)
	end
	local candidates = { Vector3.xAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.yAxis, Vector3.zAxis, -Vector3.zAxis }
	local forward
	if towards and towards.Magnitude > 1e-3 then
		local best = -math.huge
		for _, a in ipairs(candidates) do
			local d = a:Dot(towards)
			if d > best then best, forward = d, a end
		end
	else
		forward = (Axis.Long(gun))
		if forward == -Vector3.zAxis then forward = -Vector3.zAxis end
	end
	-- Up: of the rest, the pivot axis nearest the world's up as it stands.
	local up, best = nil, -math.huge
	for _, a in ipairs(candidates) do
		if math.abs(a:Dot(forward)) < 0.5 then
			local d = pivot:VectorToWorldSpace(a).Y
			if d > best then best, up = d, a end
		end
	end
	return forward, up
end

-- The range, and the gun on it pointing down +X.
local function buildScene(info)
	local old = workspace:FindFirstChild("GlacierShotTest")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "GlacierShotTest"
	folder.Archivable = false
	folder.Parent = workspace

	local floorY = ORIGIN.Y - FLOOR_DROP
	part({ Name = "Floor", Size = Vector3.new(RANGE + 80, 1, 60), CFrame = CFrame.new(ORIGIN.X + RANGE / 2, floorY - 0.5, 0),
		Color = Color3.fromRGB(110, 112, 118), Material = Enum.Material.Concrete, Parent = folder })
	for d = 25, RANGE, 25 do
		part({ Name = "Mark" .. d, Size = Vector3.new(0.15, 0.05, 6), CFrame = CFrame.new(ORIGIN.X + d, floorY + 0.03, 0),
			Color = d % 100 == 0 and Color3.fromRGB(255, 200, 80) or Color3.fromRGB(200, 200, 200),
			Material = Enum.Material.Neon, Parent = folder })
	end

	local gun = info.gun and info.gun:Clone() or nil
	if gun and gun:IsA("Model") then
		anchorAll(gun)
		local forward, up = gunAxes(gun)
		local localFrame = CFrame.fromMatrix(Vector3.zero, forward, up, forward:Cross(up))
		local worldFrame = CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, Vector3.yAxis, Vector3.xAxis:Cross(Vector3.yAxis))
		gun:PivotTo(CFrame.new(ORIGIN) * worldFrame * localFrame:Inverse())
		gun.Parent = folder
	elseif gun then
		gun:Destroy()
		gun = nil
	end

	local muzzle = gun and gun:FindFirstChild("MuzzleAttachment", true)
	local muzzlePos = (muzzle and muzzle:IsA("Attachment")) and muzzle.WorldPosition or (ORIGIN + Vector3.new(1.5, 0, 0))
	return folder, gun, muzzlePos, floorY
end

-- A round: the weapon's model (nose first) or the sphere, with a trail.
local function makeRound(info, folder)
	local inst, fix
	if info.bulletModel then
		inst = info.bulletModel:Clone()
		anchorAll(inst)
		if inst:IsA("Model") and not inst.PrimaryPart then
			Axis.SetPrimary(inst, inst:FindFirstChildWhichIsA("BasePart", true))
		end
		fix = Axis.Fix(info.bulletModel, -Vector3.zAxis)
	else
		inst = part({ Name = "Round", Shape = Enum.PartType.Ball, Size = Vector3.one * (info.bulletSize or 0.12),
			Material = Enum.Material.Neon, Color = info.bulletColor or Color3.fromRGB(255, 225, 170) })
		fix = CFrame.identity
	end
	local root = inst:IsA("BasePart") and inst or inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	if root then
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = Vector3.new(0, 0.02, 0), Vector3.new(0, -0.02, 0)
		a0.Parent, a1.Parent = root, root
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Lifetime = 0.08
		trail.Color = ColorSequence.new(info.bulletColor or Color3.fromRGB(255, 225, 170))
		trail.Transparency = NumberSequence.new(0.4, 1)
		trail.LightEmission = 0.6
		trail.FaceCamera = true
		trail.Parent = root
	end
	inst.Parent = folder
	return inst, fix
end

-- A case: the model (or the brass cylinder), its box, and the turn that
-- lays its long side where the cylinder's is -- as Player/Shells.
local function makeCase(info, folder)
	local look, fix
	if info.caseModel then
		look = info.caseModel:Clone()
		fix = Axis.Fix(info.caseModel, Vector3.xAxis)
	else
		local s = info.caseSize or 0.22
		look = part({ Name = "Shell", Shape = Enum.PartType.Cylinder, Size = Vector3.new(s, s * 0.38, s * 0.38),
			Material = Enum.Material.Metal, Color = info.caseColor or Color3.fromRGB(205, 165, 75) })
		fix = CFrame.identity
	end
	anchorAll(look)
	local boxCF, size = Axis.Box(look)
	size = size or Vector3.one * 0.1
	local offset = boxCF:ToObjectSpace(look:IsA("Model") and look:GetPivot() or look.CFrame)
	look.Parent = folder
	return look, fix, Vector3.new(math.max(size.X, 0.08), math.max(size.Y, 0.08), math.max(size.Z, 0.08)) / 2, offset
end

local function place(inst, cf)
	if inst:IsA("Model") then inst:PivotTo(cf) else inst.CFrame = cf end
end

-- How far below its centre a box turned `rot` reaches.
local function reachDown(rot, h)
	return math.abs(rot.RightVector.Y) * h.X + math.abs(rot.UpVector.Y) * h.Y + math.abs(rot.LookVector.Y) * h.Z
end

--=====================================================================
-- PLAYING IT
--=====================================================================

function ShotTest.Running()
	return run ~= nil
end

function ShotTest.Stop()
	if not run then return end
	if run.conn then run.conn:Disconnect() end
	if run.folder then run.folder:Destroy() end
	local cam = workspace.CurrentCamera
	if cam and run.cam then
		cam.CameraType = run.cam.type
		cam.CFrame = run.cam.cframe
		cam.Focus = run.cam.focus
		cam.FieldOfView = run.cam.fov
	end
	local done = run.onDone
	run = nil
	if done then pcall(done) end
end

-- info: gun (Model), ballistic, bulletSpeed, bulletDrop, bulletModel,
-- bulletSize, bulletColor, casesOnFire, caseModel, caseSize, caseColor,
-- caseSpeed, flash (false: none), flashColor.
-- opts: passes (indexes into PASSES, all by default), slow (0..1),
-- status(text), onDone().
function ShotTest.Run(info, opts)
	ShotTest.Stop()
	opts = opts or {}
	local passes = opts.passes or { 1, 2, 3, 4, 5, 6 }
	local slowScale = math.clamp(tonumber(opts.slow) or 0.05, 0.005, 1)
	local status = opts.status or function() end

	local folder, gun, muzzlePos, floorY = buildScene(info)
	local cam = workspace.CurrentCamera
	run = {
		folder = folder,
		onDone = opts.onDone,
		cam = { type = cam.CameraType, cframe = cam.CFrame, focus = cam.Focus, fov = cam.FieldOfView },
	}
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 50

	local g = workspace.Gravity
	local passIndex, pass = 0, nil
	local shot = nil      -- this pass's round and case
	local passTime, pauseLeft = 0, 0
	local camCF = nil

	local function clearShot()
		if not shot then return end
		for _, inst in ipairs({ shot.round, shot.case, shot.flash }) do
			if inst and inst.Parent then inst:Destroy() end
		end
		shot = nil
	end

	local function fire()
		clearShot()
		shot = { roundDone = not info.ballistic, caseDone = (info.casesOnFire or 0) <= 0 }
		-- The round.
		if info.ballistic then
			local round, fix = makeRound(info, folder)
			shot.round, shot.roundFix = round, fix
			shot.pos = muzzlePos
			shot.vel = Vector3.xAxis * (info.bulletSpeed or 2200)
			place(round, CFrame.lookAt(shot.pos, shot.pos + shot.vel) * fix)
		else
			-- Hitscan: a tracer down the range, there at once.
			shot.round = part({ Name = "Tracer", Size = Vector3.new(RANGE, 0.05, 0.05),
				CFrame = CFrame.new(muzzlePos + Vector3.new(RANGE / 2, 0, 0)), Material = Enum.Material.Neon,
				Color = info.bulletColor or Color3.fromRGB(255, 230, 150), Transparency = 0.3, Parent = folder })
			shot.tracerLeft = 0.08
		end
		-- The flash.
		if info.flash ~= false then
			shot.flash = part({ Name = "Flash", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.5,
				CFrame = CFrame.new(muzzlePos), Material = Enum.Material.Neon,
				Color = info.flashColor or Color3.fromRGB(255, 196, 120), Transparency = 0.2, Parent = folder })
			local light = Instance.new("PointLight")
			light.Range, light.Brightness, light.Color = 10, 4, shot.flash.Color
			light.Parent = shot.flash
			shot.flashLeft = 0.05
		end
		-- The case, thrown as Player/Shells throws it.
		if (info.casesOnFire or 0) > 0 then
			local look, fix, half, offset = makeCase(info, folder)
			local port, out
			local att = gun and gun:FindFirstChild("ShellEject", true)
			if att and att:IsA("Attachment") then
				port, out = att.WorldPosition, att.WorldAxis
			else
				local root = gun and (gun.PrimaryPart or gun:FindFirstChildWhichIsA("BasePart", true))
				if root then
					port, out = root.Position + root.CFrame.RightVector * (root.Size.X * 0.3), root.CFrame.RightVector
				else
					port, out = ORIGIN, Vector3.zAxis
				end
			end
			local rng = Random.new()
			shot.case, shot.caseHalf, shot.caseOffset = look, half, offset
			shot.cpos = port
			shot.crot = (CFrame.lookAt(port, port + out) * CFrame.Angles(0, math.rad(90), 0) * fix).Rotation
			local speed = (info.caseSpeed or 8) * (0.85 + rng:NextNumber() * 0.3)
			shot.cvel = out * speed + Vector3.new(0, 3 + rng:NextNumber() * 2, 0)
				+ Vector3.new(rng:NextNumber() - 0.5, rng:NextNumber() - 0.5, rng:NextNumber() - 0.5) * 2
			shot.cspin = Vector3.new(rng:NextNumber(-10, 10), rng:NextNumber(-10, 10), rng:NextNumber(-10, 10))
			shot.cstill = 0
			shot.long = (Axis.Long(info.caseModel or look))
			place(look, CFrame.new(shot.cpos) * shot.crot * offset)
		end
	end

	local function nextPass()
		passIndex = passIndex + (1)
		local index = passes[passIndex]
		if not index then
			status("Shot test: done")
			ShotTest.Stop()
			return false
		end
		pass = ShotTest.PASSES[index]
		if pass.follow == "round" and not info.ballistic then
			status("Shot test: hitscan -- no round to follow; skipped")
			return nextPass()
		end
		if pass.follow == "case" and (info.casesOnFire or 0) <= 0 then
			status("Shot test: this weapon throws no case on a shot; skipped")
			return nextPass()
		end
		status(("Shot test %d/%d: %s"):format(passIndex, #passes, pass.name))
		passTime = 0
		camCF = nil
		fire()
		return true
	end

	local function stepCase(dt)
		local h = shot.caseHalf
		local sub = math.max(1, math.ceil(dt / (1 / 240)))
		local s = dt / sub
		for _ = 1, sub do
			shot.cvel = shot.cvel - (Vector3.new(0, g * s, 0))
			shot.cpos = shot.cpos + (shot.cvel * s)
			local spin = shot.cspin
			if spin.Magnitude > 1e-4 then
				shot.crot = CFrame.fromAxisAngle(spin.Unit, spin.Magnitude * s) * shot.crot
			end
			local low = shot.cpos.Y - reachDown(shot.crot, h)
			local grounded = low <= floorY + 0.01
			if low < floorY then
				shot.cpos = shot.cpos + (Vector3.new(0, floorY - low, 0))
				if shot.cvel.Y < 0 then
					shot.cvel = Vector3.new(shot.cvel.X * 0.7, -shot.cvel.Y * 0.12, shot.cvel.Z * 0.7)
					shot.cspin = shot.cspin * (0.7)
				end
			end
			if grounded then
				local flat = Vector3.new(shot.cvel.X, 0, shot.cvel.Z)
				local slow = 0.8 * g * s
				flat = flat.Magnitude <= slow and Vector3.zero or flat - flat.Unit * slow
				shot.cvel = Vector3.new(flat.X, shot.cvel.Y, flat.Z)
				shot.cspin = shot.cspin * (math.exp(-6 * s))
				-- Lying down: its long side laid flat.
				local longW = shot.crot * shot.long
				local level = Vector3.new(longW.X, 0, longW.Z)
				if level.Magnitude > 1e-3 then
					local target = Axis.Turn(longW.Unit, level.Unit) * shot.crot
					shot.crot = shot.crot:Lerp(target, 1 - math.exp(-8 * s))
				end
				if shot.cvel.Magnitude < 0.3 and shot.cspin.Magnitude < 0.5 then
					shot.cstill = shot.cstill + (s)
				else
					shot.cstill = 0
				end
			end
		end
		place(shot.case, CFrame.new(shot.cpos) * shot.crot * shot.caseOffset)
		if shot.cstill > 0.2 then shot.caseDone = true end
	end

	local function stepRound(dt)
		local sub = math.max(1, math.ceil(dt / (1 / 120)))
		local s = dt / sub
		for _ = 1, sub do
			shot.vel = shot.vel - (Vector3.new(0, BULLET_G * (info.bulletDrop or 1) * s, 0))
			shot.pos = shot.pos + (shot.vel * s)
		end
		place(shot.round, CFrame.lookAt(shot.pos, shot.pos + shot.vel) * shot.roundFix)
		if shot.pos.X - muzzlePos.X > RANGE or shot.pos.Y < floorY then
			shot.roundDone = true
			shot.round:Destroy()
		end
	end

	local function placeCamera(realDt)
		local want
		if pass.follow == "round" and shot.round and shot.round.Parent and shot.pos then
			local dir = shot.vel.Magnitude > 1e-3 and shot.vel.Unit or Vector3.xAxis
			local size = info.bulletModel and (Axis.Extent(info.bulletModel) or Vector3.one * 0.1) or Vector3.one * 0.12
			local L = math.max(size.X, size.Y, size.Z, 0.1)
			want = CFrame.lookAt(shot.pos - dir * L * 6 + Vector3.new(0, L * 2.2, L * 3.5), shot.pos + dir * L)
		elseif pass.follow == "case" and shot.case and shot.cpos then
			local half = shot.caseHalf or Vector3.one * 0.1
			local L = math.max(half.X, half.Y, half.Z) * 2
			want = CFrame.lookAt(shot.cpos + Vector3.new(-L * 4, L * 3, L * 7), shot.cpos)
		else
			want = CFrame.lookAt(ORIGIN + Vector3.new(1.5, 1.6, 9), ORIGIN + Vector3.new(4, -0.5, 0))
		end
		if pass.follow == "round" or not camCF then
			camCF = want
		else
			camCF = camCF:Lerp(want, 1 - math.exp(-8 * realDt))
		end
		cam.CFrame = camCF
		cam.Focus = CFrame.new((camCF * CFrame.new(0, 0, -5)).Position)
	end

	if not nextPass() then return end
	run.conn = RunService.Heartbeat:Connect(function(realDt)
		if not run then return end
		if pauseLeft > 0 then
			pauseLeft = pauseLeft - (realDt)
			if pauseLeft <= 0 then
				if not nextPass() then return end
			end
			return
		end
		local dt = realDt * (pass.slow and slowScale or 1)
		passTime = passTime + (realDt)
		if shot.flash and shot.flash.Parent then
			shot.flashLeft = shot.flashLeft - (dt)
			if shot.flashLeft <= 0 then shot.flash:Destroy() end
		end
		if shot.tracerLeft then
			shot.tracerLeft = shot.tracerLeft - (dt)
			if shot.tracerLeft <= 0 and shot.round and shot.round.Parent then shot.round:Destroy() end
		end
		if not shot.roundDone and shot.round and shot.round.Parent then stepRound(dt) end
		if not shot.caseDone and shot.case and shot.case.Parent then stepCase(dt) end
		placeCamera(realDt)
		local finished = shot.roundDone and shot.caseDone
		if pass.follow == "round" then finished = shot.roundDone end
		if pass.follow == "case" then finished = shot.caseDone end
		if finished or passTime > PASS_CAP then
			pauseLeft = PAUSE
		end
	end)
end

return ShotTest
