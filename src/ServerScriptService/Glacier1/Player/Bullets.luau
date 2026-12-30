-- ModuleScript: Bullets  (client)
-- Sends shots to the server and renders everyone's tracers and impacts.
--
-- The client sends its BASE view angles (mouse only, no recoil punch) plus a
-- shotId. The server applies its own recoil punch and its own seeded spread to
-- rebuild the direction, then re-resolves the hit against rewound hitboxes.
-- Nothing the client says about where the bullet went is trusted.
--
-- Setup:
--   local Bullets = require(script.Bullets)
--   Bullets.onRecoilSync = Weapons.ApplyRecoilSync   -- before Init
--   Bullets.onShot = function(body)                  -- somebody else fired
--   Bullets.Init()

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Debris            = game:GetService("Debris")
local RunService        = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local State  = require(script.Parent.State)

local plr = Players.LocalPlayer
local cam = workspace.CurrentCamera

local FireWeapon = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("FireWeapon", 10)
local BulletFX   = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("BulletFX", 10)
local RecoilSync = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("RecoilSync")   -- waited for in Init, however long
local Visuals = require(script.Parent:WaitForChild("Visuals"))
local WeaponRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponRegistry"))
local BulletPath = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))

local function statsFor(name)
	return WeaponRegistry.Stats(name)
end

local Crosshair = require(script.Parent:WaitForChild("Crosshair"))
local UiSound = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UiSound"))
local Ragdoll = require(script.Parent:WaitForChild("Ragdoll"))
local Shells = require(script.Parent:WaitForChild("Shells"))
local Gore = require(script.Parent:WaitForChild("Gore"))
local BulletSounds = require(script.Parent:WaitForChild("BulletSounds"))
local Projectiles = require(script.Parent:WaitForChild("Projectiles"))
local Ballistics = require(script.Parent:WaitForChild("Ballistics"))
local SpecialFX = require(script.Parent:WaitForChild("SpecialFX"))
local ImpactFX = require(script.Parent:WaitForChild("ImpactFX"))
local MuzzleFlash = require(script.Parent:WaitForChild("MuzzleFlash"))

local Bullets = {}

-- Set by Player to Weapons.ApplyRecoilSync. A require would be circular:
-- Weapons already requires Bullets.
Bullets.onRecoilSync = nil
Bullets.onShot = nil

local fxFolder
local fadeConn

--=====================================================================
-- TRACER POOL
--=====================================================================

local POOL_SIZE = 24
local tracerPool = {}
local tracerBorn = {}    -- gameTime the tracer was fired
local tracerLife = {}    -- how long it should live
local poolIndex = 1

local function makeTracer()
	local p = Instance.new("Part")
	p.Name = "Tracer"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = Config.cl_tracerColor or Color3.fromRGB(255, 230, 150)
	p.Size = Vector3.new(0.05, 0.05, 1)
	p.Transparency = 1
	p.Parent = fxFolder
	return p
end

local function acquireTracer()
	local i = poolIndex
	poolIndex = (poolIndex % POOL_SIZE) + 1
	return tracerPool[i], i
end

-- HITSCAN TRAILS AND BEAMS. A hitscan shot is drawn down its whole path at
-- once, so the trail a flying round leaves behind it lingers here instead,
-- and fades: faint on every shot (cl_bullet_trails, bullet.trail), or the
-- weapon's `beam` -- { color, width, life, glow, shrink, transparency } --
-- for a railgun's beam. Cylinders, so a thick one is round.
local BEAM_POOL = 48
local beamPool, beamBorn, beamLife, beamStart, beamWidth, beamLen = {}, {}, {}, {}, {}, {}
local beamIndex = 1

local function makeBeam()
	local p = Instance.new("Part")
	p.Name = "HitscanTrail"
	p.Shape = Enum.PartType.Cylinder
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Size = Vector3.new(1, 0.05, 0.05)
	p.Transparency = 1
	pcall(function() p.AudioCanCollide = false end)
	p.Parent = fxFolder
	return p
end

local function acquireBeam()
	local i = beamIndex
	beamIndex = (beamIndex % BEAM_POOL) + 1
	if not (beamPool[i] and beamPool[i].Parent) then beamPool[i] = makeBeam() end
	return beamPool[i], i
end

-- One loop over the pool instead of a RenderStepped connection per shot.
-- The old per-shot connection kept fading a part after the pool had already
-- handed it to a newer bullet, so at high RPM tracers flickered out early.
-- Driven by gameTime, so tracer lifetimes scale with host_timescale.
local function fadeStep()
	local now = State.gameTime or 0
	for i = 1, POOL_SIZE do
		local born = tracerBorn[i]
		if born then
			local life = tracerLife[i] or 0.06
			local t = (now - born) / life
			local p = tracerPool[i]
			if t >= 1 then
				p.Transparency = 1
				tracerBorn[i] = nil
			else
				p.Transparency = 0.3 + 0.7 * t
			end
		end
	end
	for i = 1, BEAM_POOL do
		local born = beamBorn[i]
		if born then
			local t = (now - born) / (beamLife[i] or 0.3)
			local p = beamPool[i]
			if not p then
				beamBorn[i] = nil
			elseif t >= 1 then
				p.Transparency = 1
				beamBorn[i] = nil
			else
				-- Quick to start fading, slow to finish: it hangs a moment.
				local ease = 1 - (1 - t) * (1 - t)
				local start = beamStart[i] or 0.75
				p.Transparency = start + (1 - start) * ease
				local w = beamWidth[i]
				if w then
					local now_w = w * (1 - 0.7 * ease)
					p.Size = Vector3.new(beamLen[i] or p.Size.X, now_w, now_w)
				end
			end
		end
	end
end

--=====================================================================
-- MUZZLE
--=====================================================================

-- Tracers originate from the gun, not the eye. The shot itself comes from the
-- eye (that is where the crosshair points), so the two disagree slightly at
-- close range -- which is correct and what every shooter does.
-- Found once per gun model, not searched for through every part (and every
-- camo texture) each time: [gun] = the attachment, or false.
local muzzleFound = setmetatable({}, { __mode = "k" })
local function findOnGun(gun, name)
	local got = muzzleFound[gun]
	if got == nil or (got and not got.Parent) then
		got = gun:FindFirstChild(name, true) or false
		muzzleFound[gun] = got
	end
	return got or nil
end

local function muzzleOf(model)
	if not model then return nil end
	local weapon = model:FindFirstChild("LocalWeapon") or model:FindFirstChild("Holding")
	if not weapon then return nil end

	local att = findOnGun(weapon, "MuzzleAttachment")
	if att and att:IsA("Attachment") then return att.WorldPosition end

	local handle = weapon.PrimaryPart
	return handle and handle.Position or nil
end

-- The viewmodel's muzzle in first person; in third person (no viewmodel)
-- the gun our own body holds, so the tracer leaves the barrel you can see
-- rather than the middle of your head.
local function localMuzzle(fallback)
	return muzzleOf(State.viewmodel) or muzzleOf(State.playerPuppet) or fallback
end

local function remoteMuzzle(shooter)
	local rawBody = workspace:FindFirstChild(shooter.UserId .. "RawBody")
	local puppet = rawBody and rawBody:FindFirstChild("Puppet")
	return muzzleOf(puppet) or (puppet and puppet.PrimaryPart and puppet.PrimaryPart.Position)
end

--=====================================================================
-- FX
--=====================================================================

-- The trail (or beam) down one stretch of a hitscan shot.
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

local function drawTrail(from, to, stats)
	local beam = type(stats) == "table" and stats.beam
	if beam == false then return end
	local look = type(stats) == "table" and type(stats.bullet) == "table" and stats.bullet or {}
	local custom = type(beam) == "table"
	if not custom and (look.trail == false or Config.cl_bullet_trails == false) then return end
	local delta = to - from
	local dist = delta.Magnitude
	if dist < 0.5 then return end
	local width = custom and math.clamp(tonumber(beam.width) or 0.12, 0.01, 10) or 0.03
	local p, i = acquireBeam()
	p.Material = (custom and beam.glow == false) and Enum.Material.SmoothPlastic or Enum.Material.Neon
	p.Color = fxColorOf(stats) or (custom and typeof(beam.color) == "Color3" and beam.color)
		or (typeof(look.color) == "Color3" and look.color) or Color3.fromRGB(255, 225, 170)
	p.Size = Vector3.new(dist, width, width)
	-- A cylinder's length is its X: turned to lie along the shot.
	p.CFrame = CFrame.lookAt(from + delta * 0.5, to) * CFrame.Angles(0, math.rad(90), 0)
	local start = custom and math.clamp(tonumber(beam.transparency) or 0.1, 0, 0.95) or 0.7
	p.Transparency = start
	beamBorn[i] = State.gameTime or 0
	beamLife[i] = custom and math.clamp(tonumber(beam.life) or 0.6, 0.05, 10) or 0.25
	beamStart[i] = start
	beamWidth[i] = (custom and beam.shrink ~= false) and width or nil
	beamLen[i] = dist
end

local function drawTracer(from, to, stats)
	if not from then return end
	-- (A blade throws nothing: no streak from the hand to what it hit -- unless its
	-- module gives it a beam of its own.)
	if BulletPath.Blade(stats) and type(stats.beam) ~= "table" then return end
	-- A hitscan shot's trail, or its beam -- which stands in for the tracer.
	drawTrail(from, to, stats)
	if type(stats) == "table" and type(stats.beam) == "table" then return end
	if Config.cl_tracers == false then return end

	local cfg = (stats and stats.tracer) or {}
	if (cfg.chance or 1) < 1 and math.random() > (cfg.chance or 1) then return end

	local delta = to - from
	local dist = delta.Magnitude
	if dist < 0.5 then return end

	local width = cfg.width or Config.cl_tracerWidth or 0.05

	local p, i = acquireTracer()
	p.Color = fxColorOf(stats) or cfg.color or Config.cl_tracerColor or Color3.fromRGB(255, 230, 150)
	p.Size = Vector3.new(width, width, dist)
	p.CFrame = CFrame.lookAt(from + delta * 0.5, to)
	p.Transparency = 0.3

	tracerBorn[i] = State.gameTime or 0
	tracerLife[i] = cfg.life or Config.cl_tracerLife or 0.06
end

-- Where a shot lands: its surface's particles (ImpactEffects, per material)
-- and a bullet hole (Player/ImpactFX). `noHole` is a body's -- a player's,
-- an NPC's, a ragdoll's: blood, and no hole hanging in the air where it was.
local function drawImpact(pos, normal, material, stats, noHole)
	ImpactFX.Play(pos, normal, material, stats, noHole == true, fxFolder)
end

-- A WHOLE PATH (BulletPath): a tracer down every stretch -- the first from
-- the gun -- a hole and a puff where it ends on a surface, another where it
-- came out of something it pierced, and a mark where it glanced off. Stretches
-- are { f, t, k = kind, n = normal, m = material, x = exit }.
-- `remote`: someone else's, which may whiz past you (BulletSounds).
local function drawPath(path, muzzle, stats, remote)
	for i, seg in ipairs(path) do
		local from = (i == 1 and muzzle) or seg.f
		local to = seg.t
		if from and to then
			drawTracer(from, to, stats)
			if remote then BulletSounds.PassBy(from, to, path, stats) end
			-- A ragdoll on the way is pushed (and shows the hit), but does
			-- not stop the round: the server has no ragdolls, and a tracer
			-- that stopped at one would lie about where the shot went.
			local through = Ragdoll.ShotThrough(from, to, stats and stats.damage)
			if through then
				drawImpact(through.Position, through.Normal, nil, stats, true)
				Gore.BodyHit(through.Position, to - from, stats and stats.damage)
			end
			-- Shells and dropped mags on the way are knocked along, and the
			-- ones where it lands are thrown off the surface.
			Shells.ShotThrough(from, to, stats and stats.damage)
			if seg.k == "body" then
				local back = from - to
				drawImpact(to, back.Magnitude > 1e-3 and back.Unit or Vector3.yAxis, nil, stats, true)
				-- Blood on what is behind them (Player/Gore).
				Gore.BodyHit(to, to - from, stats and stats.damage)
			elseif seg.n then
				drawImpact(to, seg.n, seg.m, stats)
				Shells.Splash(to, seg.n, stats and stats.damage)
			end
			if seg.k == "pierce" and seg.x then
				local along = to - (seg.f or from)
				drawImpact(seg.x, along.Magnitude > 1e-3 and along.Unit or Vector3.yAxis, seg.m, stats)
			end
		end
	end
end

-- The client's own trace, in the shape the server sends.
local function asFx(segments)
	local out = {}
	for _, seg in ipairs(segments) do
		table.insert(out, {
			f = seg.from, t = seg.to, k = seg.kind, x = seg.exit,
			n = seg.hit and seg.hit.Normal or nil,
			m = seg.hit and seg.hit.Material or nil,
		})
	end
	return out
end

--=====================================================================
-- REMOTES
--=====================================================================



-- A SHOTGUN's other pellets, sent with its shot (packet.pellets): each
-- one's path, drawn as the first is.
local function drawPellets(packet, from, stats)
	if type(packet.pellets) ~= "table" then return end
	for _, extra in ipairs(packet.pellets) do
		if type(extra) == "table" and type(extra.path) == "table" and #extra.path > 0 then
			drawPath(extra.path, from, stats, true)
		end
	end
end

local MELEE_IMPACT = { impact = { particles = 5, size = 0.8, holeSize = 0.14 } }

-- Somebody else fired: their body (Player/Minimap marks where).
local function heard(body)
	if body and type(Bullets.onShot) == "function" then pcall(Bullets.onShot, body) end
end

local function onBulletFX(packet)
	if type(packet) ~= "table" then return end

	-- A KNIFE LANDING (MeleeServer): a round's impact, smaller -- blood on a
	-- body; on a surface its particles, a small mark and its sound.
	if packet.melee then
		if typeof(packet.hitPos) == "Vector3" then
			ImpactFX.Play(packet.hitPos, packet.hitNormal, packet.material, MELEE_IMPACT, packet.body == true, fxFolder)
		end
		return
	end

	-- Server-confirmed hit. No shooter field on this packet.
	if packet.hitmarker then
		local hit = {
			healed = packet.healed == true, killed = packet.killed == true,
			headshot = packet.headshot == true, damage = tonumber(packet.damage),
		}
		Crosshair.HitMarker(hit)
		UiSound.Hit(hit)
		return
	end

	-- A ROUND THAT FLIES (sv_ballistics): launched -- the shooter's body
	-- fires, and it is drawn leaving the gun in its hands -- or stopped.
	if packet.stop ~= nil then
		Ballistics.OnPacket(packet)
		return
	end
	if packet.launch ~= nil then
		local muzzle = nil
		if packet.shooter ~= plr then
			local model = typeof(packet.npc) == "Instance" and packet.npc or nil
			if typeof(packet.shooter) == "Instance" and packet.shooter:IsA("Player") then
				local rawBody = workspace:FindFirstChild(packet.shooter.UserId .. "RawBody")
				model = rawBody and rawBody:FindFirstChild("Puppet")
				muzzle = remoteMuzzle(packet.shooter)
			elseif model then
				muzzle = muzzleOf(model)
			end
			-- A shotgun's pellets each fly: the gun fires once, for the first.
			if model and (tonumber(packet.pellet) or 1) <= 1 then
				Visuals.PlayRemoteOneShot(model, "Fire", packet.weapon)
				MuzzleFlash.Remote(model, statsFor(packet.weapon))
				heard(model)
			end
		end
		Ballistics.OnPacket(packet, muzzle)
		return
	end

	-- AN NPC'S SHOT (WeaponServer.ShootFrom): its body fires the way a
	-- player's does, and the tracer leaves the gun in its hands.
	if packet.npc ~= nil or (packet.shooter == nil and typeof(packet.origin) == "Vector3") then
		local stats = statsFor(packet.weapon)
		local model = typeof(packet.npc) == "Instance" and packet.npc or nil
		if model then
			Visuals.PlayRemoteOneShot(model, "Fire", packet.weapon)
			MuzzleFlash.Remote(model, stats)
			heard(model)
		end
		local from = (model and muzzleOf(model)) or packet.origin
		drawPellets(packet, from, stats)
		if type(packet.path) == "table" and #packet.path > 0 then
			drawPath(packet.path, from, stats, true)
			return
		end
		if from and packet.hitPos then
			drawTracer(from, packet.hitPos, stats)
			BulletSounds.PassBy(from, packet.hitPos, packet, stats)
		end
		if packet.hitPos and packet.hitNormal then
			drawImpact(packet.hitPos, packet.hitNormal, packet.material, stats)
		end
		return
	end

	if not packet.shooter then return end
	if packet.shooter == plr then return end   -- we already drew our own

	local rawBody = workspace:FindFirstChild(packet.shooter.UserId .. "RawBody")
	local puppet  = rawBody and rawBody:FindFirstChild("Puppet")

	-- Fire animation rides this UNRELIABLE packet rather than AnimationSync.
	-- A 600 RPM weapon would push ten un-droppable packets per second per
	-- player through the reliable channel; a dropped one here costs a single
	-- missed muzzle flick, which is invisible at that rate.
	--
	-- Played before the hitPos guards below: a shot that hits nothing still
	-- needs the shooter's arms to move.
	local stats = statsFor(packet.weapon)
	if puppet then
		Visuals.PlayRemoteOneShot(puppet, "Fire", packet.weapon)
		MuzzleFlash.Remote(puppet, stats)
		heard(puppet)
	end

	local from = remoteMuzzle(packet.shooter)
	drawPellets(packet, from, stats)
	if type(packet.path) == "table" and #packet.path > 0 then
		drawPath(packet.path, from, stats, true)
		return
	end
	if from and packet.hitPos then
		drawTracer(from, packet.hitPos, stats)
		BulletSounds.PassBy(from, packet.hitPos, packet, stats)
	end
	if packet.hitPos and packet.hitNormal then
		drawImpact(packet.hitPos, packet.hitNormal, packet.material, stats)
	end
end

local function onRecoilSync(packet)
	if type(Bullets.onRecoilSync) == "function" then
		pcall(Bullets.onRecoilSync, packet)
	end
end

--=====================================================================
-- PUBLIC
--=====================================================================

function Bullets.Init()
	if fxFolder then return end
	Ballistics.SetHooks({ impact = drawImpact, statsFor = statsFor })

	-- Shells may have made it first (Player/Shells): one folder, not two.
	fxFolder = workspace:FindFirstChild("BulletFX")
	if not (fxFolder and fxFolder:IsA("Folder")) then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "BulletFX"
		fxFolder.Parent = workspace
	end

	for i = 1, POOL_SIZE do
		tracerPool[i] = makeTracer()
	end
	for i = 1, BEAM_POOL do
		beamPool[i] = makeBeam()
	end
	fadeConn = RunService.RenderStepped:Connect(fadeStep)

	-- CLIENT-PULL, here -- not a server broadcast on PlayerAdded, which fires
	-- before this listener exists. Without the salt the player cannot shoot
	-- at all, so it is asked for until it lands -- and the remote itself is
	-- waited for as long as the server takes to make it (a slow start while
	-- packs install), not given up on after ten seconds.
	task.spawn(function()
		local remote = RecoilSync or ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("RecoilSync")
		RecoilSync = remote
		remote.OnClientEvent:Connect(onRecoilSync)
		local tries = 0
		while not State.recoilSalt do
			remote:FireServer()
			tries += 1
			if tries == 20 then
				warn("[Bullets] no recoil salt from the server yet -- still asking.")
			end
			task.wait(tries < 20 and 0.5 or 2)
		end
	end)

	if BulletFX then
		BulletFX.OnClientEvent:Connect(onBulletFX)
	else
		warn("[Bullets] BulletFX remote missing -- no FX will render.")
	end
end

function Bullets.Shutdown()
	if fadeConn then fadeConn:Disconnect() end
	fadeConn = nil
	if fxFolder then fxFolder:Destroy() end
	fxFolder = nil
	ImpactFX.Reset()
	table.clear(tracerPool)
	table.clear(tracerBorn)
	table.clear(tracerLife)
	poolIndex = 1
	table.clear(beamPool)
	table.clear(beamBorn)
	beamIndex = 1
end

-- Called from Weapons.fire.
--   origin    -- eye position (no viewbob)
--   direction -- locally predicted direction, tracer only
--   shotId    -- PRE-increment seed basis, must match what the server expects
--   yaw/pitch -- BASE view angles in degrees, recoil punch NOT included
--   seed      -- the shot's seed (Recoil.shotSeed): the same ricochets the
--                server will roll
-- move: { gt, speed } -- the game time and speed the shot's recoil and
-- spread were rolled at, for the server to roll the same.
function Bullets.Fire(stats, origin, direction, shotId, yaw, pitch, seed, charge, move)
	local range = (stats and stats.range) or 500
	MuzzleFlash.Own(stats)

	-- Local prediction: raycast purely to pick a visual endpoint. The server
	-- decides the real one and it can legitimately differ under lag comp.
	local params = RaycastParams.new()
	-- Built without holes: with no viewmodel (hidden, or world only) a nil
	-- in the middle of this list cut off everything after it.
	local ignore = {}
	for _, inst in ipairs({ "playerBody", "playerPuppet", "viewmodel" }) do
		if State[inst] then table.insert(ignore, State[inst]) end
	end
	if cam then table.insert(ignore, cam) end
	if fxFolder then table.insert(ignore, fxFolder) end
	-- Ragdolls are this client's alone; the server's shot goes through them.
	table.insert(ignore, Ragdoll.Folder())
	params.FilterDescendantsInstances = ignore
	params.FilterType = Enum.RaycastFilterType.Exclude

	-- The whole path, as the server will trace it from the same seed: through
	-- what it pierces, off what it glances from (BulletPath).
	-- A weapon that throws or fires something that flies (Projectiles): the
	-- server flies the real one; this screen draws its own from the muzzle
	-- at once. No hitscan path.
	-- A SHOTGUN's pellets (BulletPath.PelletDirs): each its own round, rolled
	-- from the shot's seed as the server rolls them. One for anything else.
	local dirs = BulletPath.PelletDirs(direction, stats, seed)
	local many = #dirs > 1
	local segments
	local pelletPaths = { }
	if type(stats) == "table" and type(stats.blast) == "table" then
		-- AN AIR BLAST (a special weapon): no round -- the cone of force,
		-- drawn now; the server hits what is in it (Specials).
		segments = {}
		SpecialFX.Own(stats, localMuzzle(origin), direction)
	elseif type(stats) == "table" and type(stats.projectile) == "table" then
		segments = {}
		Projectiles.Predict(stats, localMuzzle(origin), direction, shotId, params)
	elseif BulletPath.Ballistic(stats) then
		-- A ROUND THAT FLIES: from your eye, as the server flies it, drawn
		-- leaving your muzzle (Ballistics). Pellets are keyed shotId/n.
		segments = {}
		for i, d in ipairs(dirs) do
			Ballistics.Predict(stats, origin, d, BulletPath.PelletSeed(seed, i, #dirs),
				many and (tostring(shotId) .. "/" .. i) or shotId, localMuzzle(origin))
		end
	else
		for i, d in ipairs(dirs) do
			local segs = BulletPath.Trace(origin, d, range, stats, params, BulletPath.PelletSeed(seed, i, #dirs))
			drawPath(asFx(segs), localMuzzle(origin), stats)
			for _, seg in ipairs(segs) do
				if seg.hit then ImpactFX.Mark(seg.kind == "body" and seg.to or seg.hit.Position, fxFolder) end
			end
			pelletPaths[i] = segs
		end
		segments = pelletPaths[1]
	end
	-- For the debug HUD: what the last shot did, stretch by stretch.
	do
		local kinds, last = {}, segments[#segments]
		for _, seg in ipairs(segments) do table.insert(kinds, seg.kind) end
		State.dbgLastShot = {
			path = table.concat(kinds, " > "),
			dist = last and last.dist or 0,
			mult = last and last.mult or 1,
			material = segments[1] and segments[1].hit and segments[1].hit.Material.Name or "-",
		}
	end
	-- AN NPC IN THE WAY, as this screen drew it: which body, which part,
	-- where. The server holds NPCs only at rest and takes this as a claim to
	-- check (WeaponServer, claimedNpcHit) -- the arm raised round a gun, the
	-- leg mid-stride. A hat counts as the head it sits on. On the first
	-- stretch only: the one the claim is checked along. A shotgun's: the
	-- first pellet that met one.
	local npc, npcPart, npcPoint = nil, nil, nil
	local result = nil
	local npcs = workspace:FindFirstChild("NPCs")
	for i = 1, math.max(#pelletPaths, 1) do
		local segs = pelletPaths[i] or segments
		local first = segs and segs[1]
		local hit = first and first.hit or nil
		if i == 1 then result = hit end
		if hit and first.kind == "body" and npcs then
			local puppet = hit.Instance:FindFirstAncestor("Puppet")
			if puppet and puppet:IsDescendantOf(npcs) then
				npc = puppet
				npcPoint = hit.Position
				if hit.Instance:FindFirstAncestorOfClass("Accessory") then
					npcPart = "Head"
				elseif hit.Instance.Name == "HumanoidRootPart" then
					npcPart = "Torso"
				else
					npcPart = hit.Instance.Name
				end
				break
			end
		end
	end

	if FireWeapon then
		FireWeapon:FireServer({
			origin   = origin,
			yaw      = yaw,
			pitch    = pitch,
			over     = State.upsideDown or nil,   -- (angles of someone upside down: UpsideDown)
			shotId   = shotId,
			crouched = State.isCrouching == true,
			grounded = State.isGrounded ~= false,
			weapon   = stats and stats.name or nil,
			-- The slot it was fired from: the copy whose magazine it spends,
			-- with two of the same weapon (WeaponServer.heldItem).
			slot     = State.activeSlot,
			time     = workspace:GetServerTimeNow(),
			-- The server time NPCs were being drawn at (init.client): they are
			-- rewound to it, so the one you aimed at is where you saw it.
			view     = State.npcViewTime,
			npc      = npc,
			npcPart  = npcPart,
			npcPoint = npcPoint,
			-- A charge weapon's charge, 0..1 (WeaponCharge): the server
			-- times it itself and takes the smaller.
			charge   = charge,
			-- What this shot's recoil and spread were rolled from, so the
			-- server rolls the same (WeaponServer, "the spread's inputs").
			gt       = move and move.gt or nil,
			speed    = move and move.speed or nil,
			-- Fired through the scope (its spread): the server takes it if it
			-- saw the scope go in on this weapon (WeaponServer, scopedFor).
			scoped   = move and move.scoped,   -- (false too: `or nil` would drop it)
			-- sv_debug_hitreg: where this screen's shot went and its spread,
			-- for the server to say how far apart the two were.
			seen     = Config.sv_debug_hitreg and direction or nil,
			seenSpread = Config.sv_debug_hitreg and move and move.spread or nil,
		})
	end

	return result
end

return Bullets