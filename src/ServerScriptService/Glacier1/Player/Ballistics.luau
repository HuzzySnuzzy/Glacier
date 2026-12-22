-- ModuleScript: Player/Ballistics
-- Draws ROUNDS IN FLIGHT (sv_ballistics; docs/BULLETS.md): a gun's bullet
-- travelling, dropping, going through and off what it meets -- flown here
-- by BulletPath's own flight, in the same fixed steps and with the same
-- seed as the server's, so it goes where the server's goes.
--
--   YOUR OWN leaves your muzzle the moment you fire (Predict).
--   EVERYONE ELSE'S -- players, NPCs, turrets -- from the server's launch
--   packet (Bullets routes it here).
--   BODIES are the server's to decide: its stop packet says where a round
--   ended, and the one drawn here ends when it gets there.
--
-- HOW ONE LOOKS, from the weapon's `bullet` table:
--   model    a Model or part at the ReplicatedStorage root (a pack's Assets),
--            nose first along its flight (its long side, or its ForwardAxis
--            attribute: ModelAxis); left out, sv_bullet_model's (a pack's
--            BulletProjectile), else a small sphere; false: the sphere
--   size     the sphere's size, studs (0.12)
--   color    the sphere's colour
--   trail    false: no trail behind it
-- TRACER ROUNDS (the weapon's `tracer`: chance, color, width) glow and
-- leave a bright streak; the rest a faint one (cl_bullet_trails).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))   -- GlacierAssets / GlacierContent
local RunService        = game:GetService("RunService")
local Players           = game:GetService("Players")

local Config     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local BulletPath = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))
local State      = require(script.Parent:WaitForChild("State"))
local Ragdoll    = require(script.Parent:WaitForChild("Ragdoll"))
local Shells     = require(script.Parent:WaitForChild("Shells"))
local BulletSounds = require(script.Parent:WaitForChild("BulletSounds"))
local ModelAxis  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ModelAxis"))
local ImpactFX   = require(script.Parent:WaitForChild("ImpactFX"))

local Ballistics = {}

local plr = Players.LocalPlayer
local hooks = {}          -- impact(pos, normal, material, stats, noHole), statsFor(name)
local live = {}           -- flights being drawn
local byId = {}           -- server id -> flight
local ownByShot = {}      -- your own, by shotId, until the server names them
local folder = nil
local MAX_LIVE = 400
local MERGE_TIME = 0.06   -- seconds a round drawn from the muzzle takes to join its true line

-- Bullets gives its impact drawer and weapon lookup (it requires this).
function Ballistics.SetHooks(h)
	hooks = h or {}
end

local function getFolder()
	if folder and folder.Parent then return folder end
	folder = Instance.new("Folder")
	folder.Name = "Ballistics"
	folder.Parent = workspace
	return folder
end

-- The world as the server's flight sees it: everyone's body, NPCs,
-- turrets and drones left out (bodies are the server's to decide), and
-- this screen's own effects too.
local function worldParams()
	local exclude = {}
	local function add(inst) if inst then table.insert(exclude, inst) end end
	for _, name in ipairs({ "BulletFX", "NPCs", "Turrets", "Drones", "Ballistics", "Projectiles", "Ragdolls" }) do
		add(workspace:FindFirstChild(name))
	end
	add(Ragdoll.Folder and Ragdoll.Folder() or nil)
	for _, other in ipairs(Players:GetPlayers()) do
		add(workspace:FindFirstChild(other.UserId .. "RawBody"))
	end
	add(State.viewmodel)
	add(workspace.CurrentCamera)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	return params
end

local function bulletLook(stats)
	local b = type(stats) == "table" and type(stats.bullet) == "table" and stats.bullet or {}
	return b
end

-- The model a round is drawn as: the weapon's bullet.model, or the game's
-- (sv_bullet_model: a pack's BulletProjectile) -- nil for the sphere.
local function roundModel(look)
	if look.model == false then return nil end
	local name = (type(look.model) == "string" and look.model ~= "") and look.model or Config.sv_bullet_model
	if type(name) ~= "string" or name == "" then return nil end
	local template = Content.Find(name)
	if template and (template:IsA("Model") or template:IsA("BasePart")) then return template end
	return nil
end

local function isTracer(stats, seed)
	local cfg = type(stats) == "table" and type(stats.tracer) == "table" and stats.tracer or {}
	local chance = tonumber(cfg.chance) or 1
	if chance >= 1 then return true, cfg end
	return Random.new((tonumber(seed) or 0) + 31):NextNumber() < chance, cfg
end

-- A weapon's EFFECTS COLOUR (`fxColor = { r, g, b }`, plain data so a
-- derived gun -- an upgraded one, a camo's -- can carry it): its flash and
-- tracers in that colour.
local function fxColorOf(stats)
	local c = type(stats) == "table" and stats.fxColor or nil
	if typeof(c) == "Color3" then return c end
	if type(c) == "table" and tonumber(c[1]) then
		return Color3.fromRGB(tonumber(c[1]) or 0, tonumber(c[2]) or 0, tonumber(c[3]) or 0)
	end
	return nil
end

-- The round you see: a sphere, or the weapon's bullet model.
local function makeVisual(stats, tracer, tcfg)
	if Config.cl_tracers == false and Config.cl_bullet_trails == false then return nil end
	local look = bulletLook(stats)
	local scale = tonumber(Config.cl_bullet_size) or 1
	local color = fxColorOf(stats) or (tracer and (tcfg.color or Config.cl_tracerColor or Color3.fromRGB(255, 230, 150))
		or (typeof(look.color) == "Color3" and look.color) or Color3.fromRGB(255, 225, 170))
	local inst, root, fix = nil, nil, CFrame.identity
	do
		local template = roundModel(look)
		if template then
			inst = template:Clone()
			-- Nose first, however it was built (ModelAxis).
			fix = ModelAxis.Fix(template, -Vector3.zAxis)
			if scale ~= 1 and inst:IsA("Model") then pcall(function() inst:ScaleTo(inst:GetScale() * scale) end) end
			for _, d in ipairs(inst:GetDescendants()) do
				if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then d:Destroy() end
			end
			local parts = inst:IsA("BasePart") and { inst } or {}
			for _, d in ipairs(inst:GetDescendants()) do
				if d:IsA("BasePart") then table.insert(parts, d) end
			end
			for _, p in ipairs(parts) do
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			end
			if inst:IsA("Model") and not inst.PrimaryPart then ModelAxis.SetPrimary(inst, parts[1]) end
			root = inst:IsA("BasePart") and inst or inst.PrimaryPart
			if not root then
				inst:Destroy()
				inst = nil
			end
		end
	end
	if not inst then
		local size = (tonumber(look.size) or 0.12) * scale * (tracer and 1.3 or 1)
		local ball = Instance.new("Part")
		ball.Name = "Round"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * math.max(size, 0.05)
		ball.Material = tracer and Enum.Material.Neon or Enum.Material.SmoothPlastic
		ball.Color = color
		ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch, ball.CastShadow = true, false, false, false, false
		inst, root = ball, ball
	end
	-- The streak behind it.
	if look.trail ~= false and (tracer or Config.cl_bullet_trails ~= false) then
		local width = tracer and (tonumber(tcfg.width) or Config.cl_tracerWidth or 0.05) or 0.03
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position = Vector3.new(0, width / 2, 0)
		a1.Position = Vector3.new(0, -width / 2, 0)
		a0.Parent, a1.Parent = root, root
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Lifetime = tracer and (tonumber(tcfg.life) or 0.06) + 0.02 or 0.04
		trail.Color = ColorSequence.new(color)
		trail.Transparency = tracer and NumberSequence.new(0.1, 1) or NumberSequence.new(0.75, 1)
		trail.LightEmission = tracer and 1 or 0.3
		trail.FaceCamera = true
		trail.WidthScale = NumberSequence.new(1, 0.3)
		trail.Parent = root
	end
	inst.Parent = getFolder()
	return inst, fix
end

local function place(fl, pos)
	local inst = fl.visual
	if not inst or not inst.Parent then return end
	local look = fl.f.vel.Magnitude > 1e-3 and fl.f.vel.Unit or Vector3.zAxis
	local cf = CFrame.lookAt(pos, pos + look) * (fl.visualFix or CFrame.identity)
	if inst:IsA("Model") then inst:PivotTo(cf) else inst.CFrame = cf end
end

local function finish(fl)
	if fl.finished then return end
	fl.finished = true
	if fl.id then byId[fl.id] = nil end
	if fl.shotId ~= nil and ownByShot[fl.shotId] == fl then ownByShot[fl.shotId] = nil end
	local inst = fl.visual
	if inst then
		-- Its streak fades out where it ended rather than vanishing.
		local trail = inst:FindFirstChildWhichIsA("Trail", true)
		if trail then
			for _, d in ipairs(inst:IsA("BasePart") and { inst } or inst:GetDescendants()) do
				if d:IsA("BasePart") then d.Transparency = 1 end
			end
			GameClock.Debris(inst, trail.Lifetime + 0.05)
		else
			inst:Destroy()
		end
	end
end

-- What a step met: a hole, a spark, a puff, a ragdoll pushed.
local function effects(fl, segments)
	local impact = hooks.impact
	for _, seg in ipairs(segments) do
		if Ragdoll.ShotThrough then
			local through = Ragdoll.ShotThrough(seg.from, seg.to, fl.stats and fl.stats.damage)
			if through and impact then impact(through.Position, through.Normal, nil, fl.stats, true) end
		end
		Shells.ShotThrough(seg.from, seg.to, fl.stats and fl.stats.damage)
		-- Someone else's going past your head: a whiz, now and then.
		if not fl.own then BulletSounds.PassBy(seg.from, seg.to, fl, fl.f.vel.Magnitude) end
		local hit = seg.hit
		if hit and seg.kind ~= "body" then Shells.Splash(hit.Position, hit.Normal, fl.stats and fl.stats.damage) end
		if hit and fl.own then ImpactFX.Mark(seg.kind == "body" and seg.to or hit.Position) end
		if hit and impact then
			if seg.kind == "body" then
				local back = seg.from - seg.to
				impact(seg.to, back.Magnitude > 1e-3 and back.Unit or Vector3.yAxis, nil, fl.stats, true)
			else
				impact(hit.Position, hit.Normal, hit.Material, fl.stats)
			end
			if seg.kind == "pierce" and seg.exit then
				local along = seg.to - seg.from
				impact(seg.exit, along.Magnitude > 1e-3 and along.Unit or Vector3.yAxis, hit.Material, fl.stats)
			end
		end
	end
end

local function start(stats, origin, velocity, seed, opts)
	if #live >= MAX_LIVE then finish(table.remove(live, 1)) end
	local f = BulletPath.NewFlight(origin, velocity, stats, worldParams(), seed)
	if opts.drop then f.drop = opts.drop end
	if opts.drag then f.drag = opts.drag end
	if opts.range then f.range = opts.range end
	if opts.life then f.life = opts.life end
	local tracer, tcfg = isTracer(stats, seed)
	local visual, visualFix = makeVisual(stats, tracer, tcfg)
	local fl = {
		f = f, stats = stats, pending = 0, prevPos = origin, age = 0,
		offset = opts.muzzle and (opts.muzzle - origin) or Vector3.zero,
		own = opts.own == true, shotId = opts.shotId, origin = origin,
		visual = visual, visualFix = visualFix,
	}
	table.insert(live, fl)
	place(fl, origin + fl.offset)
	return fl
end

-- YOUR OWN round: `origin` is your eye (the server flies it from there),
-- `muzzle` where it is drawn leaving from.
function Ballistics.Predict(stats, origin, direction, seed, shotId, muzzle)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then return end
	local speed = BulletPath.BulletOf(stats)
	local fl = start(stats, origin, direction.Unit * speed, seed, { own = true, shotId = shotId, muzzle = muzzle })
	if shotId ~= nil then ownByShot[shotId] = fl end
end

-- The server's word: a round launched (someone else's -- or yours, named),
-- or where one stopped.
function Ballistics.OnPacket(packet, muzzle)
	if packet.stop ~= nil then
		local fl = byId[packet.stop]
		if fl and typeof(packet.pos) == "Vector3" then
			fl.stopPos = packet.pos
			fl.stopDist = (packet.pos - fl.origin).Magnitude
		end
		return
	end
	if packet.launch == nil then return end
	if packet.shooter == plr then
		local fl = packet.shotId ~= nil and ownByShot[packet.shotId]
		if fl then
			ownByShot[packet.shotId] = nil
			fl.id = packet.launch
			byId[packet.launch] = fl
		end
		return
	end
	if typeof(packet.origin) ~= "Vector3" or typeof(packet.velocity) ~= "Vector3" then return end
	local stats = hooks.statsFor and hooks.statsFor(packet.weapon) or nil
	local fl = start(stats, packet.origin, packet.velocity, packet.seed, {
		muzzle = muzzle, drop = tonumber(packet.drop), drag = tonumber(packet.drag), range = tonumber(packet.range), life = tonumber(packet.life),
	})
	fl.id = packet.launch
	byId[packet.launch] = fl
end

local function step(realDt)
	if #live == 0 then return end
	local dt = GameClock.Delta(realDt)
	local g = tonumber(Config.sv_gravity) or 72.7
	local stepLen = BulletPath.FLIGHT_STEP
	for i = #live, 1, -1 do
		local fl = live[i]
		if not fl.finished then
			fl.pending += dt
			fl.age += dt
			while fl.pending >= stepLen and not fl.f.done do
				fl.pending -= stepLen
				fl.prevPos = fl.f.pos
				local segs = BulletPath.StepFlight(fl.f, g)
				effects(fl, segs)
				-- Where the server said it stopped (a body): no further.
				if fl.stopDist and (fl.f.pos - fl.origin).Magnitude >= fl.stopDist - 0.25 then
					fl.f.pos = fl.stopPos
					fl.f.done = true
				end
			end
			-- Drawn between its last two steps, and -- just out of the
			-- barrel -- from the muzzle, joining its true line.
			local alpha = math.clamp(fl.pending / stepLen, 0, 1)
			local pos = fl.f.done and fl.f.pos or fl.prevPos:Lerp(fl.f.pos, alpha)
			local merge = math.clamp(1 - fl.age / MERGE_TIME, 0, 1)
			place(fl, pos + fl.offset * merge)
			if fl.f.done then finish(fl) end
		end
		if fl.finished then table.remove(live, i) end
	end
end

local started = false
function Ballistics.Init()
	if started then return end
	started = true
	RunService.RenderStepped:Connect(step)
end

Ballistics.Init()

return Ballistics
