-- ModuleScript: Player/Shells
-- SPENT SHELLS thrown from a weapon (docs/BULLETS.md, Shells): each screen
-- throws its own -- yours, and everyone else's from their gun in their
-- hands -- as little physical parts that bounce off the world and lie there
-- a while. Nothing about them crosses the network.
--
--   shells = {
--       fire = { marker = "Eject" },          -- each shot: when its Fire,
--                                             -- FireAim or ScopeFire animation
--                                             -- reaches the event "Eject"
--       reload = { marker = "Dump", count = 6 },  -- a revolver: six, when the
--                                             -- Reload animation reaches "Dump"
--       model = "RifleCasing",                -- a Model or part at the
--                                             -- ReplicatedStorage root; when left
--                                             -- out, sv_shell_model's (a pack's
--                                             -- Case), else a brass cylinder;
--                                             -- false: the cylinder
--       color = Color3.fromRGB(200, 160, 70), size = 0.25,
--       speed = 8, spin = 6,                  -- studs/s it leaves at, and
--                                             -- turns a second, end over end
--       sound = "shell_drop",                 -- a tink on landing: a sound
--                                             -- key or an asset id; left out,
--                                             -- sv_shell_sound's; false: none
--       life = 20, fade = 1.5,                -- seconds on the ground, and
--                                             -- the last of them fading out
--   }
--
-- fire / reload: `true` throws one at once (the shot, the reload starting);
-- a table says more -- marker (an animation EVENT, Animation Editor: Add
-- Animation Event; a named keyframe works too), count, delay (seconds after,
-- when there is no marker). Either, both, or neither.
--
-- A SHOT WITH NO SUCH EVENT still throws its shell: aimed down the sights with
-- no FireAim (no animation plays: it would take the gun off the line), or in
-- an animation that turns out not to have it. Then it comes out as long after
-- the shot as the event last did.
--
-- WHERE FROM: an Attachment named ShellEject on the weapon's model, along
-- its yellow arrow (Axis) and a little up; without one, the gun's right side.
-- It leaves lying along the barrel (MuzzleAttachment), neck forward, and
-- swings out end over end (ModelAxis.Throw). A model whose neck comes out at
-- the back says which way it faces: ForwardAxis (ModelAxis.Long).
--
-- MAGAZINE DROP: on reload, a copy of the gun's magazine falls from where
-- it is at that moment and lies with the shells:
--
--   magDrop = {
--       marker = "MagOut",   -- when the Reload animation reaches this event;
--                            -- left out: as the reload finishes
--       part = "Magazine",   -- the mag in the weapon's model (a Model or a
--                            -- part, by name); left out: found by itself --
--                            -- a moving part's joint named Mag..., or the
--                            -- biggest Model or part named mag / magazine /
--                            -- clip / drum (not a release, catch or well)
--       speed = 1.5,         -- studs/s it is pushed out, down the gun
--       tumble = 5,          -- radians/s it turns end over end as it falls
--                            -- (0: straight down); one that still comes to
--                            -- rest standing on its end is pushed over
--       life = 20, fade = 1.5,
--   }
--   magDrop = true           -- all of that by default
--
-- SHOT AT: a round passing close to a shell or a mag knocks it along, and
-- one striking the floor or a wall beside them throws them off it -- a
-- sleeping one wakes for it (Shells.ShotThrough / Shells.Splash, from
-- Player/Bullets and Player/Ballistics for every round this screen draws).
--
-- AT REST: a shell that has all but stopped is anchored and stops colliding
-- -- it costs the physics nothing more while it lies there -- and over its
-- last `fade` seconds it fades out. At most cl_shells_max lie around; past
-- that the oldest goes first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HandlePart = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("HandlePart"))
local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))   -- GlacierAssets / GlacierContent
local RunService = game:GetService("RunService")

local Config    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local State     = require(script.Parent:WaitForChild("State"))
local Flip = require(script.Parent:WaitForChild("Flip"))
local RoundView = require(script.Parent:WaitForChild("RoundView"))
local ModelAxis = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ModelAxis"))
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
local Sounds    = require(script.Parent:WaitForChild("Sounds"))
local ImpactFX  = require(script.Parent:WaitForChild("ImpactFX"))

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
local magHooked = setmetatable({}, { __mode = "k" })   -- the same, for a Reload track's mag drop

local FIRE_TRACKS = { Fire = true, FireAim = true, ScopeFire = true }
local FAR = 120            -- studs: past this, nobody else's shells are thrown (too small to see)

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
	-- Its landing sound: its own, else the game's (sv_shell_sound); false: none.
	local sound = sh.sound
	if sound ~= false and (type(sound) ~= "string" or sound == "") then sound = Config.sv_shell_sound end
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
		spin = math.clamp(tonumber(sh.spin) or 6, 0, 30),
		life = math.clamp(tonumber(sh.life) or 20, 0.5, 300),
		fade = math.max(tonumber(sh.fade) or 1.5, 0),
		sound = type(sound) == "string" and sound ~= "" and sound or nil,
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
-- Found once per gun model, not searched for through every part (and every
-- camo texture) each time: [gun] = the attachment, or false.
local ejectFound = setmetatable({}, { __mode = "k" })
local function findOnGun(gun, name)
	local got = ejectFound[gun]
	if got == nil or (got and not got.Parent) then
		got = gun:FindFirstChild(name, true) or false
		ejectFound[gun] = got
	end
	return got or nil
end

local function portOf(gun)
	if not gun then return nil end
	local att = findOnGun(gun, "ShellEject")
	if att and att:IsA("Attachment") then
		return att.WorldPosition, att.WorldAxis
	end
	local root = HandlePart.Of(gun)
	if not root then return nil end
	return root.Position + root.CFrame.RightVector * (root.Size.X * 0.3), root.CFrame.RightVector
end

-- Which way its barrel points, now. Worked out once a gun, and kept as its
-- muzzle sees it.
local barrelFound = setmetatable({}, { __mode = "k" })
local function barrelOf(gun)
	local got = barrelFound[gun]
	if got == nil or (got and not got.att.Parent) then
		local att = gun:FindFirstChild("MuzzleAttachment", true)
		got = false
		if att and att:IsA("Attachment") then
			local parts = {}
			for _, d in ipairs(gun:GetDescendants()) do
				if d:IsA("BasePart") then table.insert(parts, d) end
			end
			got = { att = att, way = att.WorldCFrame:VectorToObjectSpace(ModelAxis.Barrel(att, parts)) }
		end
		barrelFound[gun] = got
	end
	return got and got.att.WorldCFrame:VectorToWorldSpace(got.way) or nil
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

-- The box that does the physics, around `look`, which rides on it.
local function wrap(look, physics, touchy, name)
	-- The outline, turned as the look's pivot is (the space `fix` is in).
	local boxCF, boxSize = ModelAxis.Box(look)

	local shell = Instance.new("Model")
	shell.Name = name
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(math.max(boxSize.X, MIN_SIDE), math.max(boxSize.Y, MIN_SIDE), math.max(boxSize.Z, MIN_SIDE))
	body.CFrame = boxCF
	body.Transparency = 1
	body.Anchored = false
	body.CanCollide = true
	body.CanQuery = false   -- ignored while CanCollide is on: see getFolder
	body.CanTouch = touchy
	body.CastShadow = false
	body.CustomPhysicalProperties = physics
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
	return shell, body
end

local function makeShell(cfg)
	local look = nil
	local fix = CFrame.identity
	if cfg.model then
		local template = Content.Find(cfg.model)
		if template and (template:IsA("BasePart") or template:IsA("Model")) then
			-- Its long side where the cylinder's is (X), its front at the +X end.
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
	local shell, body = wrap(look, SHELL_PHYSICS, cfg.sound ~= nil, "Shell")
	return shell, body, fix
end

-- Room for one more: past cl_shells_max lying around, the oldest goes.
local function makeRoom()
	local most = math.clamp(math.floor(tonumber(Config.cl_shells_max) or 120), 1, 500)
	while #live >= most do
		local old = table.remove(live, 1)
		if old and old.inst.Parent then old.inst:Destroy() end
	end
end

-- Kept track of: settled when it stops, faded and gone after `life`.
-- `long`: its long side, in the root's space -- one that comes to rest
-- standing on it is pushed over (a mag), `topple` times at most.
local function keep(inst, root, life, fade, long, topple)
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
		born = GameClock.Now(), life = life, fade = math.min(fade, life),
		still = 0, asleep = false, long = long, topple = topple or 0,
	})
	Shells.Watch()
end

-- `count` shells out of `gun` (its model), going with `carry` (the
-- shooter's velocity, if known).
function Shells.Eject(gun, cfg, count, carry)
	if Config.cl_shells == false or not cfg then return end
	local pos, out = portOf(gun)
	if not pos then return end
	carry = carry or Vector3.zero
	local barrel = barrelOf(gun)
	-- A breath of smoke out of the port with it.
	ImpactFX.Throw("eject", pos, out + Vector3.new(0, 0.35, 0), 1)
	for i = 1, count or 1 do
		makeRoom()
		local inst, root, fix = makeShell(cfg)
		if root then
			local turn, velocity, spin = ModelAxis.Throw(out, barrel, cfg.speed, cfg.spin, i, math.random)
			inst:PivotTo(CFrame.new(pos) * turn * fix)
			inst.Parent = getFolder()
			-- (At the game's time scale, as everything Roblox moves.)
			local pace = GameClock.Scale()
			root.AssemblyLinearVelocity = (carry + velocity) * pace
			root.AssemblyAngularVelocity = spin * pace
			-- A tink when it first lands -- on the world, not off a body (the
			-- shooter's arm as it leaves the gun, anyone's) or a part that
			-- doesn't collide (a viewmodel, a held gun). A sound key plays as
			-- one of its ids at random (shell_drop has seven); an id plays as is.
			if cfg.sound then
				local played = false
				root.Touched:Connect(function(other)
					if played or not other.CanCollide or other:IsDescendantOf(getFolder()) then return end
					local model = other:FindFirstAncestorOfClass("Model")
					if model and model:FindFirstChildOfClass("Humanoid") then return end
					played = true
					local pitch = 0.9 + math.random() * 0.25
					if SoundKeys.Defs[cfg.sound] then
						Sounds.PlayAt(cfg.sound, root.Position, pitch, nil, { now = true })
						return
					end
					local s = Instance.new("Sound")
					s.SoundId = cfg.sound
					s.Volume = 0.35
					s.PlaybackSpeed = pitch
					s.RollOffMaxDistance = 40
					s.Parent = root
					s:Play()
				end)
			end
			keep(inst, root, cfg.life, cfg.fade)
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
	return typeof(v) == "Vector3" and Flip.Turn(v) or Vector3.zero
end

local function later(seconds, fn)
	if seconds and seconds > 0 then GameClock.Delay(seconds, fn) else fn() end
end

-- WHOSE EVENT IS STILL TO COME: a shot whose animation (`track`) throws its
-- shell. One whose event never came is found out by the next shot.
local due = setmetatable({}, { __mode = "k" })      -- ["own", or a puppet] = { track, at, name }
local without = setmetatable({}, { __mode = "k" })  -- [track] = true: played through, and no event came
local eventAfter = {}                               -- [weapon] = seconds from the shot to its event, last time

-- A shot, by an event: whether a shell is to be thrown here all the same, and
-- how long from now.
local function unseen(who, track, stats)
	local last, now = due[who], GameClock.Now()
	due[who] = nil
	if not track then return true, eventAfter[stats.name] end
	local late = last ~= nil and last.track == track
	if late then
		local ok, length = pcall(function() return track.Length end)
		if ok and length > 0 and now - last.at > length + 0.1 then without[track], late = true, false end
	end
	if without[track] then return true, eventAfter[stats.name] end
	due[who] = { track = track, at = now, name = stats.name }
	-- (Fired again before the last one's event could come: that one's, now.)
	return late, 0
end

-- `track`'s event has come: false when that shot's shell is out already.
local function seen(who, track)
	local shot = due[who]
	if without[track] then
		without[track] = nil
		return false
	end
	if shot and shot.track == track then
		due[who] = nil
		if shot.name then eventAfter[shot.name] = math.clamp(GameClock.Now() - shot.at, 0, 1.5) end
	end
	return true
end

-- YOUR SHOT: thrown now (or after its delay) -- unless the event of the
-- animation played for it (`anim`; nil: none) throws it.
function Shells.Fired(stats, anim)
	local cfg = Shells.Of(stats)
	local side = cfg and cfg.fire
	if not side then return end
	local delay = side.delay
	if side.marker then
		local tracks = State.vmWeaponTracks
		if State.isThirdPerson then tracks = State.puppetWeaponTracks end
		local now, after = unseen("own", anim and tracks and tracks[anim] or nil, stats)
		if not now then return end
		delay = after or delay
	end
	later(delay, function() Shells.Eject(ownGun(), cfg, side.count, ownCarry()) end)
end

-- YOUR RELOAD starting.
function Shells.Reloaded(stats)
	local cfg = Shells.Of(stats)
	local side = cfg and cfg.reload
	if not side or side.marker then return end
	later(side.delay, function() Shells.Eject(ownGun(), cfg, side.count, ownCarry()) end)
end

--=====================================================================
-- MAGAZINE DROP
--=====================================================================

-- A mag is lighter than brass for its size, grips and bounces a little.
local MAG_PHYSICS = PhysicalProperties.new(2.5, 0.6, 0.15, 1, 1)
local MAG_WORDS = { "magazine", "mag", "clip", "drum" }
local NOT_MAG = { "release", "catch", "well", "button", "lever", "magnif", "magnet" }

-- A weapon's mag drop, filled in; nil when it drops none.
function Shells.MagOf(stats)
	local m = type(stats) == "table" and stats.magDrop
	if m == true then m = {} end
	if type(m) ~= "table" then return nil end
	return {
		marker = type(m.marker) == "string" and m.marker ~= "" and m.marker or nil,
		part = type(m.part) == "string" and m.part ~= "" and m.part or nil,
		speed = tonumber(m.speed) or 1.5,
		tumble = math.max(tonumber(m.tumble) or 5, 0),
		life = math.clamp(tonumber(m.life) or 20, 0.5, 300),
		fade = math.max(tonumber(m.fade) or 1.5, 0),
	}
end

local function isMagName(name)
	name = string.lower(name)
	for _, w in ipairs(NOT_MAG) do
		if string.find(name, w, 1, true) then return false end
	end
	for _, w in ipairs(MAG_WORDS) do
		if string.find(name, w, 1, true) then return true end
	end
	return false
end
Shells.IsMagName = isMagName

local function volumeOf(inst)
	if inst:IsA("BasePart") then return inst.Size.X * inst.Size.Y * inst.Size.Z end
	local v = 0
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then v += d.Size.X * d.Size.Y * d.Size.Z end
	end
	return v
end

-- The mag in a gun model: the one named, or found -- a moving part's joint
-- named Mag... (the part it moves, or the mag Model that part heads), else
-- the biggest Model or part named like a mag.
function Shells.MagIn(gun, name)
	if not gun then return nil end
	if name then
		local found = gun:FindFirstChild(name, true)
		if found and (found:IsA("Model") or found:IsA("BasePart")) then return found end
		return nil
	end
	for _, d in ipairs(gun:GetDescendants()) do
		if d:IsA("Motor6D") and isMagName(d.Name) and d.Part1 and d.Part1:IsDescendantOf(gun) then
			local holder = d.Part1.Parent
			if holder and holder:IsA("Model") and holder ~= gun and isMagName(holder.Name) then return holder end
			return d.Part1
		end
	end
	local best, bestV = nil, -1
	for _, d in ipairs(gun:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("BasePart")) and isMagName(d.Name) then
			local v = volumeOf(d) * (d:IsA("Model") and 1.01 or 1)   -- a Model over a part of it
			if v > bestV then best, bestV = d, v end
		end
	end
	return best
end

-- A copy of `gun`'s mag, falling from where it is now, going with `carry`.
function Shells.DropMag(gun, mcfg, carry)
	if Config.cl_magdrop == false or not (gun and mcfg) then return end
	local mag = Shells.MagIn(gun, mcfg.part)
	if not mag then return end
	local look = mag:Clone()
	if not look then return end   -- not Archivable
	local all = look:GetDescendants()
	if look:IsA("BasePart") then table.insert(all, look) end
	for _, d in ipairs(all) do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") or d:IsA("Script")
			or d:IsA("LocalScript") or d:IsA("Sound") or d:IsA("ParticleEmitter") or d:IsA("Light") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.LocalTransparencyModifier = 0
		end
	end
	makeRoom()
	local inst, root = wrap(look, MAG_PHYSICS, false, "Mag")
	inst.Parent = getFolder()
	local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
	local pace = GameClock.Scale()
	root.AssemblyLinearVelocity = ((carry or Vector3.zero) + Vector3.new(0, -mcfg.speed, 0) + jitter) * pace
	-- END OVER END as it falls, about a level line across its long side, so
	-- it lands at a slant and falls on its side -- dropped straight, a mag
	-- lands on its base and can stay standing.
	local size = root.Size
	local long = (size.X >= size.Y and size.X >= size.Z) and Vector3.xAxis
		or (size.Y >= size.Z and Vector3.yAxis or Vector3.zAxis)
	local across = root.CFrame:VectorToWorldSpace(long):Cross(Vector3.yAxis)
	if across.Magnitude < 0.2 then
		local a = math.random() * math.pi * 2
		across = Vector3.new(math.cos(a), 0, math.sin(a))
	end
	local turn = mcfg.tumble * (0.7 + math.random() * 0.6) * (math.random() < 0.5 and -1 or 1)
	root.AssemblyAngularVelocity = (across.Unit * turn
		+ Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)) * pace
	keep(inst, root, mcfg.life, mcfg.fade, long, 2)
end

-- YOUR RELOAD finishing: the mag, unless the Reload animation's event drops it.
function Shells.ReloadFinished(stats)
	local mag = Shells.MagOf(stats)
	if not mag or mag.marker then return end
	Shells.DropMag(ownGun(), mag, ownCarry())
end

local function tooFar(model)
	local cam = workspace.CurrentCamera
	return cam ~= nil and (model:GetPivot().Position - cam.CFrame.Position).Magnitude > FAR
end

-- SOMEONE ELSE'S shot or reload ("Fire" / "Reload"), from `model` (their
-- puppet or an NPC's). `track`: the animation their body plays for it, if any,
-- whose event throws them if it has one.
function Shells.Remote(model, stats, kind, track)
	-- Their mag, as their reload finishes (no event to wait for): still the
	-- gun they started it with.
	local mag = kind == "Reload" and Shells.MagOf(stats) or nil
	if mag and not mag.marker and model then
		local holding = model:FindFirstChild("Holding")
		local seconds = tonumber(type(stats) == "table" and stats.reloadTime) or 2
		if holding then
			GameClock.Delay(seconds, function()
				if holding.Parent == model then Shells.DropMag(holding, mag) end
			end)
		end
	end
	local cfg = Shells.Of(stats)
	local side = cfg and (kind == "Reload" and cfg.reload or cfg.fire)
	if not side or not model or tooFar(model) then return end
	local delay = side.delay
	if side.marker then
		if kind ~= "Fire" then return end
		local now, after = unseen(model, track, stats)
		if not now then return end
		delay = after or delay
	end
	later(delay, function() Shells.Eject(model:FindFirstChild("Holding"), cfg, side.count) end)
end

-- A weapon's animations, loaded: its events throw shells. `whose` is
-- "viewmodel", "self" (your body) or "remote"; `model` the puppet for a
-- remote one. Called by Visuals each time it loads a weapon's set.
function Shells.Hook(tracks, stats, whose, model)
	if type(tracks) ~= "table" then return end
	-- The round you see in the gun, back at the reload's event (RoundView).
	RoundView.Hook(tracks, stats, whose, model)
	-- The mag, at the Reload animation's event.
	local mag = Shells.MagOf(stats)
	local reload = tracks.Reload
	if mag and mag.marker and reload and not magHooked[reload] then
		magHooked[reload] = true
		local function drop()
			local gun, carry = nil, nil
			if whose == "viewmodel" then
				if State.isThirdPerson then return end
				gun, carry = ownGun(), ownCarry()
			elseif whose == "self" then
				if not State.isThirdPerson then return end
				gun, carry = ownGun(), ownCarry()
			else
				gun = model and model:FindFirstChild("Holding")
			end
			Shells.DropMag(gun, mag, carry)
		end
		pcall(function()
			reload:GetMarkerReachedSignal(mag.marker):Connect(drop)
		end)
		pcall(function()
			reload.KeyframeReached:Connect(function(keyframe)
				if keyframe == mag.marker then drop() end
			end)
		end)
	end
	local cfg = Shells.Of(stats)
	if not cfg then return end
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
				if FIRE_TRACKS[name] and not seen(whose == "remote" and model or "own", track) then return end
				if whose == "remote" and model and tooFar(model) then return end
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

-- Every shell on the ground gone (Player/MapClean).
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

-- STANDING ON ITS END: a mag come to rest upright (its long side within
-- about 35 degrees of straight up), with a push left to give.
local function standing(rec)
	if not rec.long or rec.topple <= 0 or not (rec.root and rec.root.Parent) then return false end
	return math.abs(rec.root.CFrame:VectorToWorldSpace(rec.long).Y) > 0.82
end

-- Pushed over: turned about a level line, its top tipped that way, a
-- little lifted; given a moment before it may settle again.
local function topple(rec, age)
	rec.topple -= 1
	rec.still = 0
	local a = math.random() * math.pi * 2
	local axis = Vector3.new(math.cos(a), 0, math.sin(a))
	local root = rec.root
	local pace = GameClock.Scale()
	root.AssemblyAngularVelocity = axis * 6 * pace
	root.AssemblyLinearVelocity = root.AssemblyLinearVelocity + (axis:Cross(Vector3.yAxis) * 1.2 + Vector3.new(0, 1.5, 0)) * pace
	rec.freeUntil = age + 0.5    -- its turning not damped away meanwhile
	rec.settleBy = age + 1.5
end

--=====================================================================
-- SHOT AT
--=====================================================================

local SHOT_SHELL = 18     -- studs/s a round passing by gives a shell (at 30 damage)
local SHOT_MAG = 9        -- ...and a mag
local SPLASH_REACH = 1.6  -- studs around a round's impact that things are thrown from
local SPLASH_SHELL = 12   -- studs/s at the impact itself, falling off to nothing at the reach
local SPLASH_MAG = 6

-- Awake again: loose, colliding, given time before it may settle.
local function wake(rec, age)
	if rec.asleep then
		rec.asleep = false
		for _, d in ipairs(rec.parts) do
			if d.Parent then d.Anchored = false end
		end
		if rec.root and rec.root.Parent then rec.root.CanCollide = true end
	end
	rec.still = 0
	rec.settleBy = age + 2.5
	rec.freeUntil = age + 0.3
end

local function kick(rec, dv)
	local root = rec.root
	if not (root and root.Parent) then return end
	wake(rec, GameClock.Now() - rec.born)
	local pace = GameClock.Scale()
	root.AssemblyLinearVelocity = root.AssemblyLinearVelocity + dv * pace
	local spin = (rec.long and 6 or 18) * pace
	root.AssemblyAngularVelocity = root.AssemblyAngularVelocity
		+ Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1) * spin
	Shells.Watch()
end

local function powerOf(damage)
	return math.clamp((tonumber(damage) or 30) / 30, 0.4, 3)
end

-- A round from `from` to `to`: every shell and mag it passes within reach
-- of (their size, a little more) knocked along it, a little up.
function Shells.ShotThrough(from, to, damage)
	if #live == 0 or Config.cl_shells_shootable == false then return end
	local seg = to - from
	local len = seg.Magnitude
	if len < 1e-3 then return end
	local dir = seg / len
	local power = powerOf(damage)
	for _, rec in ipairs(live) do
		local root = rec.root
		if root and root.Parent then
			local p = root.Position
			local t = math.clamp((p - from):Dot(dir), 0, len)
			local miss = (p - (from + dir * t)).Magnitude
			if miss <= root.Size.Magnitude * 0.5 + 0.15 then
				local speed = (rec.long and SHOT_MAG or SHOT_SHELL) * power
				kick(rec, dir * speed + Vector3.new(0, speed * 0.3, 0))
			end
		end
	end
end

-- A round striking a surface at `at` (facing `normal`): shells and mags
-- around it thrown off it, the nearer the harder.
function Shells.Splash(at, normal, damage)
	if #live == 0 or Config.cl_shells_shootable == false then return end
	local power = powerOf(damage)
	local reach = SPLASH_REACH * math.sqrt(power)
	normal = (typeof(normal) == "Vector3" and normal.Magnitude > 1e-3) and normal.Unit or Vector3.yAxis
	for _, rec in ipairs(live) do
		local root = rec.root
		if root and root.Parent then
			local away = root.Position - at
			local d = away.Magnitude
			if d < reach then
				local out = d > 1e-3 and away / d or normal
				local speed = (rec.long and SPLASH_MAG or SPLASH_SHELL) * power * (1 - d / reach)
				kick(rec, (out + normal * 1.2).Unit * speed)
			end
		end
	end
end

-- Every shell, each frame: settle the ones that have stopped, fade the ones
-- near their end, and go quiet when none are left.
local function step(dt)
	if GameClock.Paused() then return end   -- (hanging in the air is not lying at rest)
	local now = GameClock.Now()
	local gdt = GameClock.Delta(dt)
	local pace = math.max(GameClock.Scale(), 0.01)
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
					-- (In the game's time: one falling in slow motion is not at rest.)
					local speed = root.AssemblyLinearVelocity.Magnitude / pace
					local spin = root.AssemblyAngularVelocity
					-- Down, or as good as: its turning dies away, as friction
					-- would take it from a real one.
					if speed < 2 and spin.Magnitude > 0 and age >= (rec.freeUntil or 0) then
						root.AssemblyAngularVelocity = spin * math.exp(-SPIN_DAMP * gdt)
					end
					if speed < REST_SPEED and spin.Magnitude / pace < REST_SPIN then
						rec.still += gdt
						if rec.still >= REST_TIME then
							if standing(rec) then topple(rec, age) else sleep(rec) end
						end
					else
						rec.still = 0
					end
					if not rec.asleep and age >= (rec.settleBy or SETTLE_BY) and speed < 3 then
						if standing(rec) then topple(rec, age) else sleep(rec) end
					end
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
