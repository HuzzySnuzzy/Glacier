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
--                                             -- ReplicatedStorage root; a small
--                                             -- brass cylinder when left out
--       color = Color3.fromRGB(200, 160, 70), size = 0.25,
--       speed = 8, life = 4, sound = "rbxassetid://...",  -- a tink on landing
--   }
--
-- fire / reload: `true` throws one at once (the shot, the reload starting);
-- a table says more -- marker (an animation EVENT, Animation Editor: Add
-- Animation Event; a named keyframe works too), count, delay (seconds after,
-- when there is no marker). Either, both, or neither.
--
-- WHERE FROM: an Attachment named ShellEject on the weapon's model, along
-- its yellow arrow (Axis) and a little up; without one, the gun's right side.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config    = require(ReplicatedStorage:WaitForChild("Config"))
local GameClock = require(ReplicatedStorage:WaitForChild("GameClock"))
local State     = require(script.Parent:WaitForChild("State"))

local Shells = {}

local folder = nil
local live = {}
local MAX_SHELLS = 80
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
		model = type(sh.model) == "string" and sh.model ~= "" and sh.model or nil,
		color = typeof(sh.color) == "Color3" and sh.color or nil,
		size = tonumber(sh.size),
		speed = tonumber(sh.speed) or 8,
		life = math.clamp(tonumber(sh.life) or 4, 0.5, 30),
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

local function makeShell(cfg)
	local inst = nil
	if cfg.model then
		local template = ReplicatedStorage:FindFirstChild(cfg.model)
		if template and template:IsA("BasePart") then
			inst = template:Clone()
		elseif template and template:IsA("Model") then
			-- One part to throw: a model's parts welded to its first.
			local copy = template:Clone()
			local root = copy.PrimaryPart or copy:FindFirstChildWhichIsA("BasePart", true)
			if root then
				for _, d in ipairs(copy:GetDescendants()) do
					if d:IsA("BasePart") and d ~= root then
						local weld = Instance.new("WeldConstraint")
						weld.Part0, weld.Part1 = root, d
						weld.Parent = d
						d.Anchored = false
						d.Massless = true
					end
				end
				inst = copy
			else
				copy:Destroy()
			end
		end
	end
	if not inst then
		local size = cfg.size or 0.22
		local p = Instance.new("Part")
		p.Name = "Shell"
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(size, size * 0.38, size * 0.38)
		p.Material = Enum.Material.Metal
		p.Color = cfg.color or Color3.fromRGB(205, 165, 75)
		inst = p
	end
	local parts = inst:IsA("BasePart") and { inst } or {}
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(parts, d) end
		if d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
	end
	for _, p in ipairs(parts) do
		p.Anchored = false
		p.CanCollide = true
		p.CanQuery = false   -- ignored while CanCollide is on: see getFolder
		p.CanTouch = cfg.sound ~= nil
		p.CastShadow = false
		p.CollisionGroup = "GlacierShells"
	end
	local root = inst:IsA("BasePart") and inst or (inst.PrimaryPart or parts[1])
	return inst, root
end

-- `count` shells out of `gun` (its model), going with `carry` (the
-- shooter's velocity, if known).
function Shells.Eject(gun, cfg, count, carry)
	if Config.cl_shells == false or not cfg then return end
	local pos, out = portOf(gun)
	if not pos then return end
	carry = carry or Vector3.zero
	for i = 1, count or 1 do
		if #live >= MAX_SHELLS then
			local old = table.remove(live, 1)
			if old and old.Parent then old:Destroy() end
		end
		local inst, root = makeShell(cfg)
		if root then
			local cf = CFrame.lookAt(pos, pos + out) * CFrame.Angles(0, math.rad(90), 0)
			if inst:IsA("Model") then inst:PivotTo(cf) else inst.CFrame = cf end
			local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2
			local speed = cfg.speed * (0.85 + math.random() * 0.3) * (i > 1 and 0.6 or 1)
			inst.Parent = getFolder()
			root.AssemblyLinearVelocity = carry + out * speed + Vector3.new(0, 3 + math.random() * 2, 0) + jitter
			root.AssemblyAngularVelocity = Vector3.new(math.random() * 30 - 15, math.random() * 30 - 15, math.random() * 30 - 15)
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
			table.insert(live, inst)
			GameClock.Debris(inst, cfg.life)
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
	for _, inst in ipairs(live) do
		if inst.Parent then inst:Destroy() end
	end
	table.clear(live)
end

return Shells
