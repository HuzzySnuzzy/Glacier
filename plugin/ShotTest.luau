-- ModuleScript: ShotTest
-- A WEAPON'S SHOT, played out in Studio without pressing Play: a small range
-- far above the map with the gun on it, and the round and the spent case
-- that one shot makes -- with the weapon's own speed, drop, models, nose
-- (ForwardAxis) and shell settings. Eight passes:
--
--   1  full speed                        5  full speed, following the case
--   2  slow motion                       6  slow motion, following the case
--   3  full speed, following the round   7  full speed, from the side
--   4  slow motion, following the round  8  slow motion, from the side
--
-- FROM THE SIDE: the camera well off to the gun's right, framing the round's
-- whole flight down the range, which it leaves drawn as a line (with a
-- faint straight one at the muzzle's height, to read the drop against).
--
-- NO WAITING ON NOTHING: a pass ends once there is nothing left to watch --
-- the fixed view near the gun stops at the round leaving it, a reload's
-- case comes after its delay in real time even in slow motion, and a case
-- that falls off the range or will not settle is let go.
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
local Backdrop = require(script.Parent.Backdrop)

local ShotTest = {}

local ORIGIN = Vector3.new(0, 2000, 0)
local RANGE = 260            -- studs of range the round is watched over
local FLOOR_DROP = 4         -- the floor, below the gun
local BULLET_G = 72.7        -- sv_gravity's default, as a round's drop uses

-- One short step of a round's flight, as the game flies it: gravity, and
-- the air's drag (a share of its speed lost a second; BulletPath).
local function flightStep(pos, vel, drop, drag, s)
	local k = (drag and drag > 0) and -math.log(1 - math.min(drag, 0.95)) or 0
	local fall = Vector3.new(0, -BULLET_G * drop, 0)
	if k > 1e-6 then
		local e = math.exp(-k * s)
		local terminal = fall / k
		local v1 = terminal + (vel - terminal) * e
		return pos + terminal * s + (vel - terminal) * ((1 - e) / k), v1
	end
	local v1 = vel + fall * s
	return pos + (vel + v1) * 0.5 * s, v1
end
local PASS_CAP = 8           -- real seconds a pass may last at most
local PAUSE = 0.7            -- real seconds between passes

ShotTest.PASSES = {
	{ name = "full speed", slow = false, follow = nil },
	{ name = "slow motion", slow = true, follow = nil },
	{ name = "full speed, following the round", slow = false, follow = "round" },
	{ name = "slow motion, following the round", slow = true, follow = "round" },
	{ name = "full speed, following the case", slow = false, follow = "case" },
	{ name = "slow motion, following the case", slow = true, follow = "case" },
	{ name = "full speed, from the side", slow = false, follow = "side" },
	{ name = "slow motion, from the side", slow = true, follow = "side" },
}
ShotTest.ALL = { 1, 2, 3, 4, 5, 6, 7, 8 }

local NEAR_VIEW = 30         -- studs down the range the fixed view near the gun shows
local SIDE_HOLD = 1.5        -- real seconds the side view stays on the drawn flight
local SIDE_NEAR = 0.6        -- the side camera's distance, of what would fit the whole flight
local SIDE_BACK = 4          -- studs behind the flight the black backdrop stands
local SIDE_LINE_PX = 5       -- how thick the drawn flight shows, in pixels
local CASE_GIVE_UP = 6       -- sim seconds a case may take to settle

local run = nil   -- the test playing: { conn, folder, cam }

local function anchorAll(inst)
	for _, d in ipairs(inst:IsA("BasePart") and { inst } or inst:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Locked = true   -- not to be picked up or moved by a stray click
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
	p.Locked = true   -- everything in the test: a stray click doesn't pick it up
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

-- The hand's grip, in the right arm's space: the place's R6Rig's
-- RightGripAttachment (what the game's arms are built from), else where the
-- engine and Dev Tools' animation rig put it, unturned.
local function handGrip()
	local assets = ReplicatedStorage:FindFirstChild("GlacierAssets")
	local rig = (assets and assets:FindFirstChild("R6Rig")) or ReplicatedStorage:FindFirstChild("R6Rig")
	local arm = rig and rig:FindFirstChild("Right Arm")
	local att = arm and arm:FindFirstChild("RightGripAttachment")
	if att and att:IsA("Attachment") then return att.CFrame end
	return CFrame.new(0, -1, 0)
end

-- The gun's pivot as the hands hold it, about the world's origin: its
-- barrel down +X, its top up +Y. Held by its GripAttachment as the game
-- holds it (the right arm raised straight ahead, the grip on the hand's
-- RightGripAttachment -- what a weapon's idle does); without one, its
-- muzzle's side (or longest side) forward and its most upright side up.
-- Second: whether a grip decided it.
function ShotTest.Held(gun)
	local grip = gun:FindFirstChild("GripAttachment", true)
	if grip and grip:IsA("Attachment") then
		local facing = CFrame.lookAt(Vector3.zero, Vector3.xAxis, Vector3.yAxis)
		local arm = facing * CFrame.Angles(math.rad(90), 0, 0)
		local held = arm * handGrip()
		return held * grip.WorldCFrame:ToObjectSpace(gun:GetPivot()), true
	end
	local forward, up = gunAxes(gun)
	local localFrame = CFrame.fromMatrix(Vector3.zero, forward, up, forward:Cross(up))
	local worldFrame = CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, Vector3.yAxis, Vector3.xAxis:Cross(Vector3.yAxis))
	return worldFrame * localFrame:Inverse(), false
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

	-- A BLACK ROOM round the whole range -- walls, ceiling and ground past
	-- the floor -- so every pass, from every camera, is against black:
	-- the rounds, their lines and the cases stand out. Not casting shadows,
	-- so the light still reaches in.
	Backdrop.Room(folder, Vector3.new(ORIGIN.X - 90, floorY - 2, -40),
		Vector3.new(ORIGIN.X + RANGE + 90, ORIGIN.Y + 160, 320))

	local gun = info.gun and info.gun:Clone() or nil
	if gun and gun:IsA("Model") then
		anchorAll(gun)
		-- As the hands hold it in a weapon's idle (with the arm hanging --
		-- R6's rest pose -- the same gun would point at the floor).
		gun:PivotTo(CFrame.new(ORIGIN) * (ShotTest.Held(gun)))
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
	local passes = opts.passes or ShotTest.ALL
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

	-- FROM THE SIDE: the round's whole flight, flown ahead of time, and a
	-- camera off the gun's right that frames it; `w` is a line that shows a
	-- few pixels thick from there.
	local function planSide()
		local from = muzzlePos
		local to, low, high = from + Vector3.xAxis * RANGE, from.Y, from.Y
		if info.ballistic then
			local pos, vel = from, Vector3.xAxis * (info.bulletSpeed or 2200)
			local s = 1 / 120
			for _ = 1, 120 * 30 do
				pos, vel = flightStep(pos, vel, info.bulletDrop or 1, info.bulletDrag or 0.2, s)
				low, high = math.min(low, pos.Y), math.max(high, pos.Y)
				if pos.X - from.X > RANGE or pos.Y < floorY then break end
			end
			to = pos
		end
		local width = math.max(to.X - from.X, 10)
		local height = math.max(high - low, 0.5)
		local mid = Vector3.new((from.X + to.X) / 2, (low + high) / 2, from.Z)
		local view = cam.ViewportSize
		local aspect = (view.Y > 0) and view.X / view.Y or 16 / 9
		local tanHalf = math.tan(math.rad(cam.FieldOfView / 2))
		-- Closer than the whole flight would need: it pans along with the
		-- round, between showing the muzzle and showing the end.
		local whole = (width / 2 * 1.08) / (tanHalf * aspect)
		local d = math.max(whole * SIDE_NEAR, (height / 2 * 1.4 + 1) / tanHalf, 8)
		local halfView = d * tanHalf * aspect
		local lowX = math.min(from.X + halfView * 0.85, mid.X)
		local highX = math.max(to.X - halfView * 0.85, mid.X)
		local pxPerStud = math.max(view.Y, 300) / (2 * d * tanHalf)
		local side = { w = math.clamp(SIDE_LINE_PX / pxPerStud, 0.05, 4), from = from, width = width,
			d = d, midY = mid.Y, lowX = lowX, highX = highX, z = from.Z }
		-- Where the camera is for the round at `x`.
		function side.at(x)
			local cx = math.clamp(x, lowX, highX)
			local target = Vector3.new(cx, side.midY, side.z)
			return CFrame.lookAt(target + Vector3.new(0, d * 0.05, d), target)
		end
		side.cf = side.at(lowX)
		-- The backdrop: everything the camera sees behind the flight, at any
		-- point of its pan.
		local backD = d + SIDE_BACK
		local backHalf = backD * tanHalf * aspect
		side.backSize = Vector3.new((highX - lowX) + backHalf * 2 + 20, backD * tanHalf * 2 * 1.3 + 10, 0.2)
		side.backCF = CFrame.new((lowX + highX) / 2, mid.Y + d * 0.05, from.Z - SIDE_BACK)
		return side
	end

	local function segment(a, b, w, color, transparency, parent)
		local len = (b - a).Magnitude
		if len < 1e-3 then return end
		part({ Name = "Path", Size = Vector3.new(w, w, len), CFrame = CFrame.lookAt((a + b) / 2, b),
			Material = Enum.Material.Neon, Color = color, Transparency = transparency, Parent = parent })
	end

	local function clearShot()
		if not shot then return end
		if shot.drawn then shot.drawn:Destroy() end
		for _, inst in ipairs({ shot.round, shot.flash }) do
			if inst and inst.Parent then inst:Destroy() end
		end
		for _, c in ipairs(shot.cases or {}) do
			if c.look and c.look.Parent then c.look:Destroy() end
		end
		shot = nil
	end

	local function fire()
		clearShot()
		-- Cases: on the shot, or -- a weapon that throws its cases on reload
		-- -- a moment after it, as the reload starts.
		local onFire = info.casesOnFire or 0
		local total = onFire > 0 and onFire or (info.casesOnReload or 0)
		shot = { roundDone = not info.ballistic, cases = {}, casesLeft = total, caseWhen = onFire > 0 and 0 or 0.35,
			since = 0, caseDone = total <= 0 }
		local side = pass.follow == "side" and run.side or nil
		local color = info.bulletColor or Color3.fromRGB(255, 225, 170)
		if side then
			-- The flight drawn as it goes, a straight line to read the drop
			-- against, and the distances.
			shot.drawn = Instance.new("Folder")
			shot.drawn.Name = "Drawn"
			shot.drawn.Parent = folder
			shot.lastMark = muzzlePos
			shot.markEvery = math.max(side.width / 120, 0.4)
			-- (Black behind it: the room the range is in.)
			if info.ballistic and (info.bulletDrop or 1) > 0 then
				segment(muzzlePos, muzzlePos + Vector3.xAxis * side.width, side.w * 0.4, Color3.fromRGB(150, 150, 165), 0.35, shot.drawn)
			end
			for d = 50, side.width, 50 do
				local tag = part({ Name = "Dist" .. d, Size = Vector3.one * 0.1, Transparency = 1,
					CFrame = CFrame.new(muzzlePos.X + d, floorY + 0.1, 0), Parent = shot.drawn })
				local bb = Instance.new("BillboardGui")
				bb.Size = UDim2.fromOffset(60, 18)
				bb.StudsOffsetWorldSpace = Vector3.new(0, 0, 3)
				bb.AlwaysOnTop = true
				bb.Parent = tag
				local label = Instance.new("TextLabel")
				label.BackgroundTransparency = 1
				label.Size = UDim2.fromScale(1, 1)
				label.Text = ("%d"):format(d)
				label.TextColor3 = Color3.fromRGB(255, 210, 110)
				label.TextStrokeTransparency = 0.4
				label.TextScaled = true
				label.Font = Enum.Font.GothamBold
				label.Parent = bb
			end
		end
		-- The round.
		if info.ballistic then
			local round, fix = makeRound(info, folder)
			shot.round, shot.roundFix = round, fix
			shot.pos = muzzlePos
			shot.vel = Vector3.xAxis * (info.bulletSpeed or 2200)
			place(round, CFrame.lookAt(shot.pos, shot.pos + shot.vel) * fix)
			if side then
				-- Too small to see from out there: a dot on it.
				local root = round:IsA("BasePart") and round or round.PrimaryPart or round:FindFirstChildWhichIsA("BasePart", true)
				if root then
					local bb = Instance.new("BillboardGui")
					bb.Size = UDim2.fromOffset(10, 10)
					bb.AlwaysOnTop = true
					bb.Parent = root
					local dot = Instance.new("Frame")
					dot.Size = UDim2.fromScale(1, 1)
					dot.BackgroundColor3 = color
					dot.BorderSizePixel = 0
					dot.Parent = bb
					local corner = Instance.new("UICorner")
					corner.CornerRadius = UDim.new(1, 0)
					corner.Parent = dot
				end
			end
		else
			-- Hitscan: a tracer down the range, there at once.
			local w = side and side.w or 0.05
			shot.round = part({ Name = "Tracer", Size = Vector3.new(RANGE, w, w),
				CFrame = CFrame.new(muzzlePos + Vector3.new(RANGE / 2, 0, 0)), Material = Enum.Material.Neon,
				Color = info.bulletColor or Color3.fromRGB(255, 230, 150), Transparency = 0.3, Parent = folder })
			shot.tracerLeft = side and math.huge or 0.08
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
	end

	-- One case, thrown as Player/Shells throws it (`i` > 1: the rest of a
	-- handful, slower).
	local function throwCase(i)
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
		local c = { look = look, half = half, offset = offset, still = 0, done = false }
		c.pos = port
		c.rot = (CFrame.lookAt(port, port + out) * CFrame.Angles(0, math.rad(90), 0) * fix).Rotation
		local speed = (info.caseSpeed or 8) * (0.85 + rng:NextNumber() * 0.3) * (i > 1 and 0.6 or 1)
		c.vel = out * speed + Vector3.new(0, 3 + rng:NextNumber() * 2, 0)
			+ Vector3.new(rng:NextNumber() - 0.5, rng:NextNumber() - 0.5, rng:NextNumber() - 0.5) * 2
		c.spin = Vector3.new(rng:NextNumber(-10, 10), rng:NextNumber(-10, 10), rng:NextNumber(-10, 10))
		c.long = (Axis.Long(info.caseModel or look))
		place(look, CFrame.new(c.pos) * c.rot * offset)
		table.insert(shot.cases, c)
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
		if pass.follow == "case" and (info.casesOnFire or 0) <= 0 and (info.casesOnReload or 0) <= 0 then
			status("Shot test: this weapon throws no cases; skipped")
			return nextPass()
		end
		status(("Shot test %d/%d: %s"):format(passIndex, #passes, pass.name))
		passTime = 0
		camCF = nil
		if pass.follow == "side" then run.side = planSide() end
		fire()
		return true
	end

	local function stepCase(c, dt)
		local h = c.half
		local sub = math.max(1, math.ceil(dt / (1 / 240)))
		local s = dt / sub
		for _ = 1, sub do
			c.vel = c.vel - Vector3.new(0, g * s, 0)
			c.pos = c.pos + c.vel * s
			local spin = c.spin
			if spin.Magnitude > 1e-4 then
				c.rot = CFrame.fromAxisAngle(spin.Unit, spin.Magnitude * s) * c.rot
			end
			local low = c.pos.Y - reachDown(c.rot, h)
			local grounded = low <= floorY + 0.01
			if low < floorY then
				c.pos = c.pos + Vector3.new(0, floorY - low, 0)
				if c.vel.Y < 0 then
					c.vel = Vector3.new(c.vel.X * 0.7, -c.vel.Y * 0.12, c.vel.Z * 0.7)
					c.spin = c.spin * 0.7
				end
			end
			if grounded then
				local flat = Vector3.new(c.vel.X, 0, c.vel.Z)
				local slow = 0.8 * g * s
				flat = flat.Magnitude <= slow and Vector3.zero or flat - flat.Unit * slow
				c.vel = Vector3.new(flat.X, c.vel.Y, flat.Z)
				c.spin = c.spin * math.exp(-12 * s)
				-- Lying down: its long side laid flat.
				local longW = c.rot * c.long
				local level = Vector3.new(longW.X, 0, longW.Z)
				if level.Magnitude > 1e-3 then
					local target = Axis.Turn(longW.Unit, level.Unit) * c.rot
					c.rot = c.rot:Lerp(target, 1 - math.exp(-8 * s))
				end
				if c.vel.Magnitude < 0.3 and c.spin.Magnitude < 1.5 then
					c.still = c.still + s
				else
					c.still = 0
				end
			end
		end
		place(c.look, CFrame.new(c.pos) * c.rot * c.offset)
		c.age = (c.age or 0) + dt
		-- Lying still -- or off the range's edge, or never settling.
		if c.still > 0.2 or c.pos.Y < floorY - 10 or c.age > CASE_GIVE_UP then c.done = true end
	end

	local function stepRound(dt)
		local sub = math.max(1, math.ceil(dt / (1 / 120)))
		local s = dt / sub
		for _ = 1, sub do
			shot.pos, shot.vel = flightStep(shot.pos, shot.vel, info.bulletDrop or 1, info.bulletDrag or 0.2, s)
		end
		place(shot.round, CFrame.lookAt(shot.pos, shot.pos + shot.vel) * shot.roundFix)
		if shot.drawn and (shot.pos - shot.lastMark).Magnitude >= shot.markEvery then
			segment(shot.lastMark, shot.pos, run.side.w, info.bulletColor or Color3.fromRGB(255, 225, 170), 0, shot.drawn)
			shot.lastMark = shot.pos
		end
		local gone = shot.pos.X - muzzlePos.X > RANGE or shot.pos.Y < floorY
		-- The fixed view near the gun has seen all of it once it is past.
		if not pass.follow and shot.pos.X - muzzlePos.X > NEAR_VIEW then gone = true end
		if gone then
			if shot.drawn then
				segment(shot.lastMark, shot.pos, run.side.w, info.bulletColor or Color3.fromRGB(255, 225, 170), 0, shot.drawn)
			end
			shot.roundDone = true
			shot.round:Destroy()
		end
	end

	local function placeCamera(realDt)
		local want
		if pass.follow == "side" and run.side then
			-- Along with the round (the tracer's end, hitscan: the middle).
			local x
			if info.ballistic then
				x = shot.pos and shot.pos.X or run.side.lowX
			else
				-- A tracer is there at once: the camera runs along it.
				local t = 1 - math.clamp((shot.holdLeft or SIDE_HOLD) / SIDE_HOLD, 0, 1)
				x = run.side.lowX + (run.side.highX - run.side.lowX) * t
			end
			local want = run.side.at(x)
			camCF = camCF and camCF:Lerp(want, 1 - math.exp(-10 * realDt)) or want
			cam.CFrame = camCF
			cam.Focus = CFrame.new(camCF.Position + camCF.LookVector * 10)
			return
		end
		if pass.follow == "round" and shot.round and shot.round.Parent and shot.pos then
			local dir = shot.vel.Magnitude > 1e-3 and shot.vel.Unit or Vector3.xAxis
			local size = info.bulletModel and (Axis.Extent(info.bulletModel) or Vector3.one * 0.1) or Vector3.one * 0.12
			local L = math.max(size.X, size.Y, size.Z, 0.1)
			want = CFrame.lookAt(shot.pos - dir * L * 6 + Vector3.new(0, L * 2.2, L * 3.5), shot.pos + dir * L)
		elseif pass.follow == "case" and shot.cases[1] then
			local c = shot.cases[1]
			local L = math.max(c.half.X, c.half.Y, c.half.Z) * 2
			want = CFrame.lookAt(c.pos + Vector3.new(-L * 4, L * 3, L * 7), c.pos)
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
		-- A reload's case comes after its delay in real time: nothing moves
		-- meanwhile to watch in slow motion.
		shot.since = shot.since + (shot.casesLeft > 0 and math.max(dt, realDt) or dt)
		if shot.casesLeft > 0 and shot.since >= shot.caseWhen then
			for i = 1, shot.casesLeft do throwCase(i) end
			shot.casesLeft = 0
		end
		if not shot.caseDone and shot.casesLeft == 0 then
			local all = true
			for _, c in ipairs(shot.cases) do
				if not c.done and c.look.Parent then stepCase(c, dt) end
				if not c.done then all = false end
			end
			shot.caseDone = all
		end
		placeCamera(realDt)
		local finished = shot.roundDone and shot.caseDone
		if pass.follow == "round" then finished = shot.roundDone end
		if pass.follow == "case" then finished = shot.caseDone end
		if pass.follow == "side" then
			-- The drawn flight stays up a moment to be looked at.
			if shot.roundDone or not info.ballistic then
				shot.holdLeft = (shot.holdLeft or SIDE_HOLD) - realDt
			end
			finished = (shot.holdLeft or 1) <= 0
		end
		if finished or passTime > PASS_CAP + (pass.follow == "side" and SIDE_HOLD or 0) then
			pauseLeft = PAUSE
		end
	end)
end

return ShotTest
