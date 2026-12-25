-- ModuleScript: Zombies/Powerups -- what a dead zombie sometimes drops
--
-- A kill (by a player or the companion) drops one now and then: Loot's
-- powerups.chance, at most perRound a round. It hovers where the zombie
-- fell for `life` seconds (blinking at the end) and anyone walking into it
-- takes it, for everyone:
--
--   Full Reload   every gun full, grenades topped up
--   One Hit       zombies die to one hit                   (duration)
--   Double Pay    points twice over                        (duration)
--   Blast         every zombie on the map gone, 400 points each
--   Boards Up     every window boarded, 200 points each
--   Bargain       the Mystery Crate for 10                 (duration)
--
-- The game mode gives it what it needs (env) and calls OnKill, Step and
-- NewRound; Active says whether a timed one is on.
--
-- THE LOOK (Loot's powerups.looks, size, glow): each is a mesh in neon of
-- its colour, `size` studs the longest way, with a light and a cloud of
-- sparks about it in the glow colour. Clients turn, bob and rock it and make
-- the light breathe (the Zombies system's client). Build makes one: the
-- game here, and Dev Tools' preview of them (Hooks tab), which requires a
-- copy of this module.

local CollectionService = game:GetService("CollectionService")
local AssetService = game:GetService("AssetService")

local Powerups = {}
Powerups.__index = Powerups

Powerups.KINDS = {
	fullreload = { name = "Full Reload", colour = Color3.fromRGB(90, 210, 100) },
	onehit = { name = "One Hit", colour = Color3.fromRGB(230, 60, 60), timed = true },
	doublepay = { name = "Double Pay", colour = Color3.fromRGB(255, 205, 60), timed = true },
	blast = { name = "Blast", colour = Color3.fromRGB(255, 130, 40) },
	boardsup = { name = "Boards Up", colour = Color3.fromRGB(170, 120, 70) },
	bargain = { name = "Bargain", colour = Color3.fromRGB(80, 175, 255), timed = true },
}
Powerups.ORDER = { "fullreload", "onehit", "doublepay", "blast", "boardsup", "bargain" }

local TAG = "ZombiesPowerup"
local REACH = 4.5
local BLINK = 5

local DEFAULT_COLOUR = Color3.fromRGB(255, 196, 70)
local DEFAULT_GLOW = Color3.fromRGB(120, 255, 110)
local DEFAULT_SIZE = 2.4
local GLOW_TEXTURE = "rbxassetid://123412038886388"
local SPARK_TEXTURE = "rbxassetid://106836991467301"

--=====================================================================
-- THE LOOK
--=====================================================================

local function rgb(t)
	if typeof(t) == "Color3" then return t end
	if type(t) ~= "table" then return nil end
	local r, g, b = tonumber(t[1]), tonumber(t[2]), tonumber(t[3])
	if not (r and g and b) then return nil end
	return Color3.fromRGB(math.clamp(r, 0, 255), math.clamp(g, 0, 255), math.clamp(b, 0, 255))
end

local function meshUrl(v)
	local id = string.match(tostring(v or ""), "%d+")
	return id and ("rbxassetid://" .. id) or nil
end

-- What one looks like, from Loot's powerups table (anything missing: the
-- defaults).
function Powerups.Look(id, cfg)
	cfg = type(cfg) == "table" and cfg or {}
	local looks = type(cfg.looks) == "table" and cfg.looks or {}
	local own = type(looks[id]) == "table" and looks[id] or {}
	local kind = Powerups.KINDS[id]
	return {
		mesh = meshUrl(own.mesh),
		colour = rgb(own.colour) or DEFAULT_COLOUR,
		glow = rgb(cfg.glow) or DEFAULT_GLOW,
		size = math.clamp(tonumber(cfg.size) or DEFAULT_SIZE, 0.5, 12),
		name = kind and kind.name or tostring(id),
	}
end

-- A mesh made into a part once (Roblox reads its true size), then copied:
-- [url] = MeshPart, false when it could not be, nil before it was asked.
local meshes, loading = {}, {}

local function makeMeshPart(url)
	local options = { CollisionFidelity = Enum.CollisionFidelity.Box }
	local ok, made = pcall(function() return AssetService:CreateMeshPartAsync(url, options) end)
	if not (ok and made) then
		-- Newer Studios take the id as a Content.
		if Content and Content.fromUri then
			ok, made = pcall(function() return AssetService:CreateMeshPartAsync(Content.fromUri(url), options) end)
		end
	end
	if ok and typeof(made) == "Instance" and made:IsA("MeshPart") then return made end
	return nil, ok and "no mesh came back" or tostring(made)
end

-- Starts reading a mesh, without waiting. `done(ok)` when it is ready.
function Powerups.Preload(url, done)
	if not url then return end
	if meshes[url] ~= nil then
		if done then done(meshes[url] ~= false) end
		return
	end
	if loading[url] then
		if done then table.insert(loading[url], done) end
		return
	end
	loading[url] = done and { done } or {}
	task.spawn(function()
		local made, why = makeMeshPart(url)
		meshes[url] = made or false
		if not made then
			warn(("[Zombies] power-up mesh %s did not load (%s) -- shown as uploaded instead"):format(url, tostring(why)))
		end
		local waiting = loading[url]
		loading[url] = nil
		for _, f in ipairs(waiting) do task.spawn(f, made ~= nil) end
	end)
end

-- A power-up's part, not yet placed: its look, light, sparks.
function Powerups.Build(id, look)
	look = look or Powerups.Look(id, nil)
	local part
	local template = look.mesh and meshes[look.mesh]
	if template then
		part = template:Clone()
		local native = part.Size
		pcall(function() native = part.MeshSize end)
		local longest = math.max(native.X, native.Y, native.Z)
		if longest > 0 then part.Size = native * (look.size / longest) end
	else
		part = Instance.new("Part")
		if look.mesh then
			-- Not read (yet, or Roblox would not): the mesh as uploaded.
			part.Size = Vector3.one * look.size * 0.6
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = look.mesh
			mesh.Parent = part
			if template == nil then Powerups.Preload(look.mesh) end
		else
			part.Size = Vector3.one * look.size * 0.65
		end
	end
	part.Name = "Powerup_" .. tostring(id)
	part.Material = Enum.Material.Neon
	part.Color = look.colour
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.Massless = true

	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Color, light.Range, light.Brightness, light.Shadows = look.glow, 12, 2.2, false
	light.Parent = part

	-- A soft cloud that stays round it, and sparks that drift up and away.
	local aura = Instance.new("ParticleEmitter")
	aura.Name = "Aura"
	aura.Texture = GLOW_TEXTURE
	aura.Color = ColorSequence.new(look.glow)
	aura.LightEmission, aura.LightInfluence = 1, 0
	aura.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, look.size * 0.9),
		NumberSequenceKeypoint.new(1, look.size * 1.6),
	})
	aura.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	aura.Lifetime = NumberRange.new(0.7, 1.2)
	aura.Rate = 10
	aura.Speed = NumberRange.new(0.2, 0.6)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.Rotation = NumberRange.new(0, 360)
	aura.RotSpeed = NumberRange.new(-40, 40)
	aura.LockedToPart = true
	aura.ZOffset = -0.5
	aura.Parent = part

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = SPARK_TEXTURE
	sparks.Color = ColorSequence.new(look.glow:Lerp(Color3.new(1, 1, 1), 0.35), look.glow)
	sparks.LightEmission, sparks.LightInfluence = 1, 0
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new(0, 0.3)
	sparks.Lifetime = NumberRange.new(0.8, 1.5)
	sparks.Rate = 16
	sparks.Speed = NumberRange.new(1, 2.6)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, 2.5, 0)
	sparks.Drag = 1.5
	sparks.Rotation = NumberRange.new(0, 360)
	sparks.Parent = part

	-- A halo behind it, for the glow from afar.
	local halo = Instance.new("BillboardGui")
	halo.Name = "Halo"
	halo.Size = UDim2.fromScale(look.size * 2.2, look.size * 2.2)
	halo.LightInfluence = 0
	halo.MaxDistance = 250
	local img = Instance.new("ImageLabel")
	img.Name = "Image"
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.Image = GLOW_TEXTURE
	img.ImageColor3 = look.glow
	img.ImageTransparency = 0.45
	img.Parent = halo
	halo.Parent = part

	if not look.mesh then
		-- A box says what it is.
		local board = Instance.new("BillboardGui")
		board.Name = "Label"
		board.Size = UDim2.fromOffset(160, 26)
		board.StudsOffset = Vector3.new(0, look.size * 0.5 + 1.2, 0)
		board.MaxDistance = 90
		board.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 16
		label.TextColor3 = look.colour
		label.TextStrokeTransparency = 0.4
		label.Text = look.name
		label.Parent = board
		board.Parent = part
	end
	return part
end

-- Where it is drawn, `t` seconds on: turned, bobbing, rocking. `phase`
-- keeps two side by side out of step. (The Zombies system's client does the
-- same sum.)
function Powerups.Pose(base, t, phase)
	phase = phase or 0
	return base * CFrame.new(0, math.sin(t * 2.2 + phase) * 0.35, 0)
		* CFrame.Angles(0, t * 1.8 + phase, 0)
		* CFrame.Angles(math.sin(t * 1.6 + phase) * 0.22, 0, math.cos(t * 1.3 + phase) * 0.22)
end

-- How bright its light is then, as a share of its own.
function Powerups.Breath(t, phase)
	phase = phase or 0
	return 0.8 + 0.3 * math.sin(t * 4.2 + phase) + 0.1 * math.sin(t * 11.3 + phase * 2)
end

-- env: now(), shared() (GameClock.Shared: the screens' own), sound(key, at), eventAll(...), players() -> standing players,
--      positionOf(plr), bots() -> { { who = name, pos, avoids(id) } } (the
--      soldiers on their feet: they take them too), refillAll(), killAll(),
--      boardAll(), earnAll(n),
--      hasCrate(), hasWindows()
function Powerups.new(env, cfg)
	cfg = type(cfg) == "table" and cfg or {}
	local folder = workspace:FindFirstChild("ZombiesPowerups")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "ZombiesPowerups"
		folder.Parent = workspace
	end
	-- Read every mesh now, so the first one dropped is already shaped.
	for _, id in ipairs(Powerups.ORDER) do
		Powerups.Preload(Powerups.Look(id, cfg).mesh)
	end
	return setmetatable({
		env = env,
		chance = math.clamp(tonumber(cfg.chance) or 0.03, 0, 1),
		perRound = math.max(math.floor(tonumber(cfg.perRound) or 4), 0),
		life = math.max(tonumber(cfg.life) or 25, 3),
		duration = math.max(tonumber(cfg.duration) or 30, 1),
		enabled = type(cfg.enabled) == "table" and cfg.enabled or {},
		cfg = cfg,
		folder = folder,
		drops = {},      -- [part] = { id, untilT }
		active = {},     -- [id] = until (game time)
		thisRound = 0,
		quietUntil = 0,
	}, Powerups)
end

function Powerups:Active(id)
	return (self.active[id] or 0) > self.env.now()
end

function Powerups:NewRound()
	self.thisRound = 0
end

function Powerups:choices()
	local out = {}
	for _, id in ipairs(Powerups.ORDER) do
		local on = self.enabled[id] ~= false
		if id == "bargain" and not self.env.hasCrate() then on = false end
		if id == "boardsup" and not self.env.hasWindows() then on = false end
		if on then table.insert(out, id) end
	end
	return out
end

function Powerups:Drop(id, pos)
	local kind = Powerups.KINDS[id]
	if not kind or typeof(pos) ~= "Vector3" then return nil end
	local part = Powerups.Build(id, Powerups.Look(id, self.cfg))
	part.CFrame = CFrame.new(pos + Vector3.new(0, 2.5, 0))
	part:SetAttribute("Powerup", id)
	CollectionService:AddTag(part, TAG)
	part.Parent = self.folder
	self.drops[part] = { id = id, untilT = self.env.now() + self.life }
	return part
end

-- A zombie died at `pos`, killed by a player or the companion. `toward`:
-- where the killer stood, when it died out of reach (outside, not yet
-- climbed in) -- the power-up drifts over to there (Glide).
function Powerups:OnKill(pos, toward)
	if self.env.now() < self.quietUntil or self.thisRound >= self.perRound then return end
	if math.random() >= self.chance then return end
	local list = self:choices()
	if #list == 0 then return end
	local part = self:Drop(list[math.random(1, #list)], pos)
	if part then
		self.thisRound += 1
		if typeof(toward) == "Vector3" then self:Glide(part, toward) end
	end
end

-- INTO PLAY: one dropped out of reach drifts slowly (GLIDE_SPEED) over to
-- `to` (the floor there), through whatever is between, and lies there --
-- with its full life left once it gets there. Every screen draws it on
-- the way (the Zombies client, from its Glide attributes).
local GLIDE_SPEED = 4
function Powerups:Glide(part, to)
	local drop = self.drops[part]
	if not drop or typeof(to) ~= "Vector3" then return end
	local from = part.Position
	local goal = to + Vector3.new(0, 2.5, 0)
	local time = math.clamp((goal - from).Magnitude / GLIDE_SPEED, 1.5, 15)
	local start = self.env.shared()
	drop.glide = { from = from, to = goal, start = start, time = time }
	drop.untilT = self.env.now() + time + self.life
	part:SetAttribute("GlideFrom", from)
	part:SetAttribute("GlideTo", goal)
	part:SetAttribute("GlideTime", time)
	part:SetAttribute("GlideStart", start)
end

function Powerups:apply(id, who, by)
	local env, kind = self.env, Powerups.KINDS[id]
	local now = env.now()
	if kind.timed then
		self.active[id] = now + self.duration
	end
	if id == "fullreload" then
		env.refillAll()
	elseif id == "blast" then
		-- Its own kills drop nothing.
		self.quietUntil = now + 2
		env.killAll()
		env.earnAll(400)
	elseif id == "boardsup" then
		env.boardAll()
		env.earnAll(200)
	end
	env.eventAll("powerup", id, kind.name, kind.timed and self.duration or nil, who)
	-- Whoever took it says something (the mode's Voice): `by`, the player or
	-- the soldier (`who` is only their name).
	if env.voice and typeof(by) == "Instance" then env.voice(by, "powerup", { sub = id }) end
end

function Powerups:take(part, who, by)
	local drop = self.drops[part]
	if not drop then return end
	self.drops[part] = nil
	self.env.sound("power_up", part.Position)
	part:Destroy()
	self:apply(drop.id, who, by)
end

-- Several times a second: taken, blinking, gone.
function Powerups:Step()
	if next(self.drops) == nil then return end
	local now = self.env.now()
	local here = {}
	for _, p in ipairs(self.env.players()) do
		local pos = self.env.positionOf(p)
		if pos then table.insert(here, { who = p.DisplayName, by = p, pos = pos }) end
	end
	-- The soldiers take them too -- not one they leave alone (avoids).
	if self.env.bots then
		for _, b in ipairs(self.env.bots()) do table.insert(here, b) end
	end
	for part, drop in pairs(self.drops) do
		-- On its way (Glide): where it has got to, for who reaches it.
		local g = drop.glide
		if g and part.Parent then
			local a = math.clamp((self.env.shared() - g.start) / g.time, 0, 1)
			a = a * a * (3 - 2 * a)
			part.CFrame = CFrame.new(g.from:Lerp(g.to, a))
			if a >= 1 then drop.glide = nil end
		end
		if not part.Parent or now >= drop.untilT then
			self.drops[part] = nil
			if part.Parent then part:Destroy() end
		else
			if drop.untilT - now < BLINK and part:GetAttribute("Blink") ~= true then part:SetAttribute("Blink", true) end
			for _, h in ipairs(here) do
				if (h.pos - part.Position).Magnitude <= REACH and not (h.avoids and h.avoids(drop.id)) then
					self:take(part, h.who, h.by)
					break
				end
			end
		end
	end
end

-- The nearest one lying within `range` of `pos` that `avoids` (id -> bool)
-- doesn't rule out, and its id: for a soldier to go and take.
function Powerups:Nearest(pos, range, avoids)
	local best, bestId, bestD = nil, nil, range or math.huge
	for part, drop in pairs(self.drops) do
		if part.Parent and not (avoids and avoids(drop.id)) then
			local d = (part.Position - pos).Magnitude
			if d < bestD then best, bestId, bestD = part, drop.id, d end
		end
	end
	return best, bestId
end

-- The console: one dropped in front of someone.
function Powerups:Give(id, pos)
	id = string.lower(tostring(id or ""))
	if not Powerups.KINDS[id] then
		return false, ("no power-up %s (%s)"):format(id, table.concat(Powerups.ORDER, ", "))
	end
	return self:Drop(id, pos) ~= nil
end

-- A new game, or the mode stopping: nothing lying about, nothing on.
function Powerups:Clear()
	for part in pairs(self.drops) do
		if part.Parent then part:Destroy() end
	end
	table.clear(self.drops)
	table.clear(self.active)
	self.thisRound = 0
	self.env.eventAll("powerup_clear")
end

return Powerups
