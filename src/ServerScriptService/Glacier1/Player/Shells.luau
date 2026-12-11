-- ModuleScript: Player/Shells
-- SPENT SHELLS thrown from a weapon (docs/BULLETS.md, Shells): each screen
-- throws its own -- yours, and everyone else's from their gun in their
-- hands -- as little physical parts that bounce off the world and lie there
-- a while. Nothing about them crosses the network.
--
--   shells = {
--       fire = { marker = "Eject" },          -- each shot: when its Fire (or
--                                             -- ScopeFire) animation reaches
--                                             -- the event "Eject"
--       reload = { marker = "Dump", count = 6 },  -- a revolver: six, when the
--                                             -- Reload animation reaches "Dump"
--       model = "RifleCasing",                -- a Model or part at the
--                                             -- ReplicatedStorage root; when left
--                                             -- out, sv_shell_model's (a pack's
--                                             -- Case), else a brass cylinder;
--                                             -- false: the cylinder
--       color = Color3.fromRGB(200, 160, 70), size = 0.25,
--       speed = 8, sound = "rbxassetid://...",  -- a tink on landing
--       life = 20, fade = 1.5,                -- seconds on the ground, and
--                                             -- the last of them fading out
--   }
--
-- fire / reload: `true` throws one at once (the shot, the reload starting);
-- a table says more -- marker (an animation EVENT, Animation Editor: Add
-- Animation Event; a named keyframe works too), count, delay (seconds after,
-- when there is no marker). Either, both, or neither.
--
-- WHERE FROM: an Attachment named ShellEject on the weapon's model, along
-- its yellow arrow (Axis) and a little up; without one, the gun's right side.
--
-- AT REST: a shell that has all but stopped is anchored and stops colliding
-- -- it costs the physics nothing more while it lies there -- and over its
-- last `fade` seconds it fades out. At most cl_shells_max lie around; past
-- that the oldest goes first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config    = require(ReplicatedStorage:WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GameClock"))
local State     = require(script.Parent:WaitForChild("State"))
local ModelAxis = require(ReplicatedStorage:WaitForChild("ModelAxis"))

local Shells = {}

local folder = nil
local live = {}   -- { inst, root, parts, born, life, fade, still, asleep }, oldest first
local REST_SPEED = 1       -- studs/s: under this (and barely turning)...
local REST_SPIN = 3        -- ...radians/s...
local REST_TIME = 0.2      -- ...for this long, and it is put to sleep
local REST_AFTER = 0.2     -- never sooner than this after it leaves the gun
local SPIN_DAMP = 6        -- per second: a shell all but stopped stops turning
local SETTLE_BY = 2.5      -- seconds: by now anything slow is put to sleep, spinning or not
local stepConn = nil
local hooked = setmetatable({}, { __mode = "k" })   -- [track] = true once its marker is connected

local FIRE_TRACKS = { Fire = true, ScopeFire = true }

-- One side's settings, filled in: { marker, count, delay } or nil.
local function sideOf(v)
	if v == true then return { count = 1, delay = 0 } end
	if type(v) ~= "table" then return nil end
	return {
		marker = type(v.marker) == "string" and v.marker ~= "" and v.marker or nil,
		count = math.clamp(math.floor(tonumber(v.count) or 1), 1, 30),
		delay = math.max(tonumber(v.delay) or 0, 0),
	}
end

-- A weapon's shells, filled in; nil when it throws none.
function Shells.Of(stats)
	local sh = type(stats) == "table" and stats.shells
	if type(sh) ~= "table" then return nil end
	local fire, reload = sideOf(sh.fire), sideOf(sh.reload)
	if not (fire or reload) then return nil end
	return {
		fire = fire,
		reload = reload,
		-- Its own model, or the game's (sv_shell_model: a pack's Case);
		-- false: the brass cylinder.
		model = (sh.model == false and nil) or (type(sh.model) == "string" and sh.model ~= "" and sh.model)
			or (type(Config.sv_shell_model) == "string" and Config.sv_shell_model ~= "" and Config.sv_shell_model) or nil,
		color = typeof(sh.color) == "Color3" and sh.color or nil,
		size = tonumber(sh.size),
		speed = tonumber(sh.speed) or 8,
		life = math.clamp(tonumber(sh.life) or 20, 0.5, 300),
		fade = math.max(tonumber(sh.fade) or 1.5, 0),
		sound = type(sh.sound) == "string" and sh.sound ~= "" and sh.sound or nil,
	}
end

-- INSIDE workspace.BulletFX, which your movement, camera, crosshair, aim
-- assist and +use all leave out of their casts. A shell must collide to
-- bounce off the floor, and Roblox casts hit every colliding part whatever
-- its CanQuery says -- so a shell anywhere else was ground and wall to the
-- movement code: rolling under your feet it lifted, shoved and flung you,
-- and could push you down through the floor.
local function getFolder()
	local fx = workspace:FindFirstChild("BulletFX")
	if folder and folder.Parent and (not fx or folder.Parent == fx) then return folder end
	if not fx then
		fx = Instance.new("Folder")
		fx.Name = "BulletFX"
		fx.Parent = workspace
	end
	if not (folder and folder.Parent == fx) then
		local old = folder
		folder = Instance.new("Folder")
		folder.Name = "Shells"
		folder.Parent = fx
		if old and old.Parent then
			for _, inst in ipairs(old:GetChildren()) do inst.Parent = folder end
			old:Destroy()
		end
	end
	return folder
end

-- Where shells leave a gun model: its ShellEject attachment's place and
-- the way it points, or the gun's right side.
local function portOf(gun)
	if not gun then return nil end
	local att = gun:FindFirstChild("ShellEject", true)
	if att and att:IsA("Attachment") then
		return att.WorldPosition, att.WorldAxis
	end
	local root = gun:IsA("BasePart") and gun or (gun:IsA("Model") and (gun.PrimaryPart or gun:FindFirstChildWhichIsA("BasePart", true)))
	if not root then return nil end
	return root.Position + root.CFrame.RightVector * (root.Size.X * 0.3), root.CFrame.RightVector
end

-- A SHELL is a small box that does the physics, carrying the look welded to
-- it. A real casing is a few hundredths of a stud: thrown as itself, Roblox
-- gave it next to no inertia, it stood on its tip and spun, crawled about on
-- its points and never came to rest. The box has a casing's outline (no
-- smaller than MIN_SIDE a side), brass's weight and grip and little bounce,
-- so it tumbles, lands and lies down; the model -- the pack's Case, or the
-- brass cylinder -- rides on it, weightless and touching nothing.
local MIN_SIDE = 0.08
local SHELL_PHYSICS = PhysicalProperties.new(8, 0.8, 0.12, 1, 1)   -- density, friction, elasticity

local function makeShell(cfg)
	local look = nil
	local fix = CFrame.identity
	if cfg.model then
		local template = ReplicatedStorage:FindFirstChild(cfg.model)
		if template and (template:IsA("BasePart") or template:IsA("Model")) then
			-- Its long side where the cylinder's is (X), however it was built.
			fix = ModelAxis.Fix(template, Vector3.xAxis)
			look = template:Clone()
		end
	end
	if not look then
		local size = cfg.size or 0.22
		local p = Instance.new("Part")
		p.Name = "Shell"
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(size, size * 0.38, size * 0.38)
		p.Material = Enum.Material.Metal
		p.Color = cfg.color or Color3.fromRGB(205, 165, 75)
		look = p
	end
	for _, d in ipairs(look:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
	end

	-- The outline, in the look's own pivot space (the space `fix` is in).
	local boxCF, boxSize
	if look:IsA("BasePart") then
		boxCF, boxSize = look.CFrame, look.Size
	else
		boxCF, boxSize = look:GetBoundingBox()
		if look.PrimaryPart == nil then
			-- Its pivot as the box's, so `fix` still holds.
			boxCF = look:GetPivot().Rotation + boxCF.Position
		end
	end

	local shell = Instance.new("Model")
	shell.Name = "Shell"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(math.max(boxSize.X, MIN_SIDE), math.max(boxSize.Y, MIN_SIDE), math.max(boxSize.Z, MIN_SIDE))
	body.CFrame = boxCF
	body.Transparency = 1
	body.Anchored = false
	body.CanCollide = true
	body.CanQuery = false   -- ignored while CanCollide is on: see getFolder
	body.CanTouch = cfg.sound ~= nil
	body.CastShadow = false
	body.CustomPhysicalProperties = SHELL_PHYSICS
	body.CollisionGroup = "GlacierShells"
	body.Parent = shell

	local parts = look:IsA("BasePart") and { look } or {}
	for _, d in ipairs(look:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(parts, d) end
	end
	for _, d in ipairs(parts) do
		d.Anchored = false
		d.CanCollide = false
		d.CanQuery = false
		d.CanTouch = false
		d.CastShadow = false
		d.Massless = true
		d.CollisionGroup = "GlacierShells"
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = body, d
		weld.Parent = d
	end
	look.Parent = shell
	shell.PrimaryPart = body
	return shell, body, fix
end

-- `count` shells out of `gun` (its model), going with `carry` (the
-- shooter's velocity, if known).
function Shells.Eject(gun, cfg, count, carry)
	if Config.cl_shells == false or not cfg then return end
	local pos, out = portOf(gun)
	if not pos then return end
	carry = carry or Vector3.zero
	for i = 1, count or 1 do
		local most = math.clamp(math.floor(tonumber(Config.cl_shells_max) or 120), 1, 500)
		while #live >= most do
			local old = table.remove(live, 1)
			if old and old.inst.Parent then old.inst:Destroy() end
		end
		local inst, root, fix = makeShell(cfg)
		if root then
			local cf = CFrame.lookAt(pos, pos + out) * CFrame.Angles(0, math.rad(90), 0) * fix
			if inst:IsA("Model") then inst:PivotTo(cf) else inst.CFrame = cf end
			local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2
			local speed = cfg.speed * (0.85 + math.random() * 0.3) * (i > 1 and 0.6 or 1)
			inst.Parent = getFolder()
			root.AssemblyLinearVelocity = carry + out * speed + Vector3.new(0, 3 + math.random() * 2, 0) + jitter
			root.AssemblyAngularVelocity = Vector3.new(math.random() * 20 - 10, math.random() * 20 - 10, math.random() * 20 - 10)
			-- A tink when it first lands.
			if cfg.sound then
				local played = false
				root.Touched:Connect(function(other)
					if played or other:IsDescendantOf(getFolder()) then return end
					played = true
					local s = Instance.new("Sound")
					s.SoundId = cfg.sound
					s.Volume = 0.35
					s.PlaybackSpeed = 0.9 + math.random() * 0.25
					s.RollOffMaxDistance = 40
					s.Parent = root
					s:Play()
				end)
			end
			local parts, looks = {}, {}
			for _, d in ipairs(inst:IsA("BasePart") and { inst } or {}) do table.insert(parts, d) end
			for _, d in ipairs(inst:GetDescendants()) do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				elseif d:IsA("Decal") or d:IsA("Texture") then
					table.insert(looks, d)
				end
			end
			local base = {}
			for _, d in ipairs(parts) do base[d] = d.Transparency end
			for _, d in ipairs(looks) do base[d] = d.Transparency end
			table.insert(live, {
				inst = inst, root = root, parts = parts, looks = looks, base = base,
				born = GameClock.Now(), life = cfg.life, fade = math.min(cfg.fade, cfg.life),
				still = 0, asleep = false,
			})
			Shells.Watch()
		end
	end
end

-- WHICH GUN YOU SEE: the viewmodel's in first person, your body's in third.
local function ownGun()
	if State.isThirdPerson then
		local puppet = State.playerPuppet
		return puppet and puppet:FindFirstChild("Holding")
	end
	local vm = State.viewmodel
	return vm and vm:FindFirstChild("LocalWeapon")
end

local function ownCarry()
	local v = State.velocity
	return typeof(v) == "Vector3" and v or Vector3.zero
end

local function later(seconds, fn)
	if seconds and seconds > 0 then GameClock.Delay(seconds, fn) else fn() end
end

-- YOUR SHOT: thrown now (or after its delay) -- unless the Fire animation's
-- event throws it.
function Shells.Fired(stats)
	local cfg = Shells.Of(stats)
	local side = cfg and cfg.fire
	if not side or side.marker then return end
	later(side.delay, function() Shells.Eject(ownGun(), cfg, side.count, ownCarry()) end)
end

-- YOUR RELOAD starting.
function Shells.Reloaded(stats)
	local cfg = Shells.Of(stats)
	local side = cfg and cfg.reload
	if not side or side.marker then return end
	later(side.delay, function() Shells.Eject(ownGun(), cfg, side.count, ownCarry()) end)
end

-- SOMEONE ELSE'S shot or reload ("Fire" / "Reload"), from `model` (their
-- puppet or an NPC's), with no animation event to wait for.
function Shells.Remote(model, stats, kind)
	local cfg = Shells.Of(stats)
	local side = cfg and (kind == "Reload" and cfg.reload or cfg.fire)
	if not side or side.marker or not model then return end
	later(side.delay, function() Shells.Eject(model:FindFirstChild("Holding"), cfg, side.count) end)
end

-- A weapon's animations, loaded: its events throw shells. `whose` is
-- "viewmodel", "self" (your body) or "remote"; `model` the puppet for a
-- remote one. Called by Visuals each time it loads a weapon's set.
function Shells.Hook(tracks, stats, whose, model)
	local cfg = Shells.Of(stats)
	if not (cfg and type(tracks) == "table") then return end
	for name, track in pairs(tracks) do
		local side = (FIRE_TRACKS[name] and cfg.fire) or (name == "Reload" and cfg.reload) or nil
		if side and side.marker and not hooked[track] then
			hooked[track] = true
			local function throw()
				local gun, carry
				if whose == "viewmodel" then
					if State.isThirdPerson then return end
					gun, carry = ownGun(), ownCarry()
				elseif whose == "self" then
					if not State.isThirdPerson then return end
					gun, carry = ownGun(), ownCarry()
				else
					gun = model and model:FindFirstChild("Holding")
				end
				Shells.Eject(gun, cfg, side.count, carry)
			end
			pcall(function()
				track:GetMarkerReachedSignal(side.marker):Connect(throw)
			end)
			pcall(function()
				track.KeyframeReached:Connect(function(keyframe)
					if keyframe == side.marker then throw() end
				end)
			end)
		end
	end
end

-- Every shell on the ground gone (a map change).
function Shells.Clear()
	for _, rec in ipairs(live) do
		if rec.inst.Parent then rec.inst:Destroy() end
	end
	table.clear(live)
end

-- Asleep: anchored where it lies, no longer colliding or touching, so the
-- physics forgets it.
local function sleep(rec)
	rec.asleep = true
	for _, d in ipairs(rec.parts) do
		if d.Parent then
			d.AssemblyLinearVelocity = Vector3.zero
			d.AssemblyAngularVelocity = Vector3.zero
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
		end
	end
end

local function setFade(rec, u)
	for d, t in pairs(rec.base) do
		if d.Parent then d.Transparency = t + (1 - t) * u end
	end
end

-- Every shell, each frame: settle the ones that have stopped, fade the ones
-- near their end, and go quiet when none are left.
local function step(dt)
	local now = GameClock.Now()
	local gdt = GameClock.Delta(dt)
	local i = 1
	while i <= #live do
		local rec = live[i]
		local age = now - rec.born
		if not rec.inst.Parent or age >= rec.life then
			if rec.inst.Parent then rec.inst:Destroy() end
			table.remove(live, i)
		else
			if not rec.asleep and age >= REST_AFTER then
				local root = rec.root
				if root and root.Parent then
					local speed = root.AssemblyLinearVelocity.Magnitude
					local spin = root.AssemblyAngularVelocity
					-- Down, or as good as: its turning dies away, as friction
					-- would take it from a real one.
					if speed < 2 and spin.Magnitude > 0 then
						root.AssemblyAngularVelocity = spin * math.exp(-SPIN_DAMP * gdt)
					end
					if speed < REST_SPEED and spin.Magnitude < REST_SPIN then
						rec.still += gdt
						if rec.still >= REST_TIME then sleep(rec) end
					else
						rec.still = 0
					end
					if not rec.asleep and age >= SETTLE_BY and speed < 3 then sleep(rec) end
				end
			end
			local left = rec.life - age
			if rec.fade > 0 and left < rec.fade then
				setFade(rec, 1 - left / rec.fade)
			end
			i += 1
		end
	end
	if #live == 0 and stepConn then
		stepConn:Disconnect()
		stepConn = nil
	end
end

function Shells.Watch()
	if not stepConn then stepConn = RunService.Heartbeat:Connect(step) end
end

return Shells
