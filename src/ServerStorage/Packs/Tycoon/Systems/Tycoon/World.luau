-- ModuleScript: Tycoon/World -- the map as it is for YOU, drawn here:
--
--   gates       open once you have been reborn often enough (only on your screen; the server
--               has its own say about the ice behind one)
--   outposts    the flag up and green when it is yours, a price over its pad while it is not
--   relics      gone from where they lay once you have them, and on their stands in the
--               museum on the plot -- everybody's own, on everybody's
--   motherlode  a pillar of light over it, seen from anywhere
--   dynamite    the stick by the ice, its fuse, and the bang
--
-- What is what follows from the players' attributes (Growing) and TycoonGame's; looked at
-- again twice a second, which also puts right whatever has just streamed in.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")

local Growth  = require(script.Parent:WaitForChild("Growth"))
local Growing = require(script.Parent:WaitForChild("Growing"))
local Look    = require(script.Parent:WaitForChild("Look"))
local Read    = require(script.Parent:WaitForChild("Read"))
local Rules   = require(script.Parent:WaitForChild("Rules"))

local World = {}
World.__index = World

local EVERY = 0.5
local SEEN = 110                 -- studs: a sign further off is not read
local HIGH = 260                 -- the pillar's
local RED = Color3.fromRGB(230, 70, 60)

-- kit: make, label, look, plr, clock, signs (a ScreenGui), folder (loose things go in it),
-- sound(key, at), burst(at, colour, n, speed, neon)
function World.New(kit)
	return setmetatable({ kit = kit, was = {}, signs = {}, fuses = {}, acc = math.huge }, World)
end

local function vec(p) return Vector3.new(p.x, p.y, p.z) end
local function put(inst, key, value) if inst[key] ~= value then inst[key] = value end end
local function tagged(tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do if inst:IsDescendantOf(workspace) then table.insert(out, inst) end end
	return out
end

-- Something of the map's, otherwise than it was made; and as it was, when this stops.
function World:change(inst, key, value)
	local was = self.was[inst]
	if not was then
		was = {}
		self.was[inst] = was
	end
	if was[key] == nil then was[key] = inst[key] end
	if value == nil then value = was[key] end
	put(inst, key, value)
end

function World:hide(root, gone)
	local list = root:IsA("BasePart") and { root } or {}
	for _, d in ipairs(root:GetDescendants()) do table.insert(list, d) end
	for _, d in ipairs(list) do
		if d:IsA("BasePart") then
			put(d, "LocalTransparencyModifier", gone and 1 or 0)
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") then
			-- (Back: as it was made, which may have been off.)
			if gone then self:change(d, "Enabled", false) else self:change(d, "Enabled", nil) end
		end
	end
end

-- Two lines over something.
function World:sign(inst, high, title, under, colour)
	local s = self.signs[inst]
	if not s then
		local make, label = self.kit.make, self.kit.label
		local board = make("BillboardGui", self.kit.signs, { Name = "WorldSign", Adornee = inst, Size = UDim2.fromOffset(300, 56), StudsOffsetWorldSpace = Vector3.new(0, high, 0), MaxDistance = SEEN, LightInfluence = 0, AlwaysOnTop = false, ResetOnSpawn = false })
		s = { board = board, title = label(board, { Size = UDim2.new(1, 0, 0, 28), TextSize = 24, TextStrokeTransparency = 0.35 }), under = label(board, { Position = UDim2.fromOffset(0, 27), Size = UDim2.new(1, 0, 0, 26), TextSize = 21, TextStrokeTransparency = 0.35 }) }
		self.signs[inst] = s
	end
	s.stays = true
	put(s.title, "Text", title)
	put(s.under, "Text", under)
	put(s.under, "TextColor3", colour)
end

function World:Look()
	local kit = self.kit
	local plr, clock = kit.plr, kit.clock
	local state = Growing.Of(plr)
	local cash = tonumber(plr:GetAttribute("TycoonCash")) or 0
	for _, s in pairs(self.signs) do s.stays = false end

	for _, inst in ipairs(tagged("tycoon_gate")) do
		local g = Read.Gate(inst)
		local open = state.times >= g.times
		self:change(inst, "CanCollide", not open)
		self:change(inst, "Transparency", open and 1 or nil)
		if not open then
			self:sign(inst, 0, g.label, g.times == 1 and "OPENS WHEN YOU ARE REBORN" or ("OPENS AFTER %d REBIRTHS"):format(g.times), Look.DEAR)
		end
	end

	for _, inst in ipairs(tagged("tycoon_post")) do
		local p = Read.Post(inst)
		local yours, price = state.posts[p.area] == true, Growth.Off(state, p.price)
		local pad, flag = inst:FindFirstChild("Pad", true), inst:FindFirstChild("Flag", true)
		local colour = yours and Look.MONEY or cash >= price and Look.MONEY or Look.DEAR
		if flag then self:change(flag, "Color", yours and Look.MONEY or RED) end
		if pad then
			self:change(pad, "Color", colour)
			self:sign(pad, 5, p.label, yours and "YOURS: BRING YOUR ICE HERE" or Rules.Money(price) .. " TO BUILD", colour)
		end
	end

	for _, inst in ipairs(tagged("tycoon_relic")) do
		self:hide(inst, state.relics[Read.Relic(inst).number] == true)
	end
	-- (On whoever's plot it is, what they have.)
	local owner = {}
	for _, plot in ipairs(tagged("tycoon_plot")) do
		local id = tonumber(plot:GetAttribute("Owner")) or 0
		local who = id ~= 0 and Players:GetPlayerByUserId(id) or nil
		owner[plot] = who and Growing.Of(who) or false
	end
	for _, inst in ipairs(tagged("tycoon_stand")) do
		local at = inst.Parent
		while at and owner[at] == nil do at = at.Parent end
		local theirs = at and owner[at]
		self:hide(inst, not (theirs and theirs.relics[math.floor(tonumber(inst:GetAttribute("Number")) or 0)]))
	end

	for inst, s in pairs(self.signs) do
		if not s.stays or not inst:IsDescendantOf(workspace) then
			s.board:Destroy()
			self.signs[inst] = nil
		end
	end
	for inst in pairs(self.was) do if not inst.Parent then self.was[inst] = nil end end

	-- The motherlode's.
	local game_ = self.game
	local at, till = game_:GetAttribute("LodeAt"), tonumber(game_:GetAttribute("LodeTill")) or 0
	local on = typeof(at) == "Vector3" and till > clock()
	if on and not self.pillar then
		local function column(wide, colour, clear)
			return kit.make("Part", kit.folder, {
				Name = "Lode", Shape = Enum.PartType.Cylinder, Size = Vector3.new(HIGH, wide, wide), Material = Enum.Material.Neon, Color = colour, Transparency = clear,
				Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false,
			})
		end
		self.pillar = { column(5, Look.WARM, 0.75), column(1.6, Color3.fromRGB(255, 236, 190), 0.35) }
		kit.make("PointLight", self.pillar[2], { Color = Look.WARM, Range = 40, Brightness = 3 })
	end
	if self.pillar then
		if not on then
			for _, p in ipairs(self.pillar) do p:Destroy() end
			self.pillar = nil
		else
			for _, p in ipairs(self.pillar) do p.CFrame = CFrame.new(at + Vector3.new(0, HIGH / 2 - 4, 0)) * CFrame.Angles(0, 0, math.pi / 2) end
		end
	end
end

--=====================================================================
-- DYNAMITE
--=====================================================================

function World:Fuse(inst, by, at)
	if typeof(inst) ~= "Instance" or not inst:IsDescendantOf(workspace) then return end
	local n = Read.Node(inst)
	local make = self.kit.make
	local from = typeof(by) == "Instance" and workspace:FindFirstChild(by.UserId .. "RawBody") or nil
	local off = from and from:IsA("BasePart") and Vector3.new(from.Position.X - n.x, 0, from.Position.Z - n.z) or Vector3.zAxis
	off = off.Magnitude > 0.1 and off.Unit or Vector3.zAxis
	local spot = Vector3.new(n.x, n.y - n.high / 2 + 0.6, n.z) + off * (n.r + 0.4)
	local function stick(size, cf, colour, material, round)
		return make("Part", self.kit.folder, {
			Name = "Dynamite", Shape = round and Enum.PartType.Cylinder or Enum.PartType.Block, Size = size, CFrame = cf, Color = colour, Material = material,
			Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false,
		})
	end
	local up = CFrame.new(spot) * CFrame.Angles(0.15, 0, math.pi / 2)
	local parts = {
		stick(Vector3.new(1.5, 0.42, 0.42), up * CFrame.new(0, 0, 0.24), RED, Enum.Material.SmoothPlastic, true),
		stick(Vector3.new(1.5, 0.42, 0.42), up * CFrame.new(0, 0.3, -0.15), RED, Enum.Material.SmoothPlastic, true),
		stick(Vector3.new(1.5, 0.42, 0.42), up * CFrame.new(0, -0.3, -0.15), RED, Enum.Material.SmoothPlastic, true),
		stick(Vector3.new(0.24, 0.24, 0.24), CFrame.new(spot + Vector3.new(0, 1.1, 0)), Color3.fromRGB(255, 214, 120), Enum.Material.Neon),
	}
	local spark = parts[4]
	pcall(function() make("Sparkles", spark, { SparkleColor = Color3.fromRGB(255, 190, 90) }) end)
	local glow = make("PointLight", spark, { Color = Color3.fromRGB(255, 180, 80), Range = 12, Brightness = 3 })
	self.fuses[inst] = self.fuses[inst] or {}
	table.insert(self.fuses[inst], { parts = parts, spark = spark, light = glow, at = tonumber(at) or self.kit.clock() + 2.5 })
end

local function clear(list) for _, p in ipairs(list) do p:Destroy() end end

function World:Blast(inst, at)
	local list = typeof(inst) == "Instance" and self.fuses[inst] or nil
	if list and list[1] then clear(table.remove(list, 1).parts) end
	if list and not list[1] then self.fuses[inst] = nil end
	local camera = workspace.CurrentCamera
	if typeof(at) ~= "Vector3" or not camera or (camera.CFrame.Position - at).Magnitude > 300 then return end
	-- (Only to be looked at: it pushes and breaks nothing.)
	pcall(function()
		local e = Instance.new("Explosion")
		e.BlastPressure, e.BlastRadius, e.DestroyJointRadiusPercent, e.ExplosionType = 0, 8, 0, Enum.ExplosionType.NoCraters
		e.Position = at
		e.Parent = workspace
	end)
	self.kit.burst(at, Look.ICE, 30, 22, false)
end

function World:Step(dt, game_)
	self.game = game_
	self.acc += dt
	if self.acc >= EVERY then
		self.acc = 0
		self:Look()
	end
	if not next(self.fuses) then return end
	local now = self.kit.clock()
	for inst, list in pairs(self.fuses) do
		for i = #list, 1, -1 do
			local f = list[i]
			-- (Quicker, the less there is of it. One that never went off is not left there.)
			local left = f.at - now
			local lit = math.sin(now * (left < 1 and 40 or 22)) > 0
			put(f.light, "Enabled", lit)
			if left < -2 then
				clear(f.parts)
				table.remove(list, i)
			end
		end
		if #list == 0 then self.fuses[inst] = nil end
	end
end

-- As it was built, and nothing of this left.
function World:Off()
	for inst, was in pairs(self.was) do
		if inst.Parent then for key, value in pairs(was) do pcall(function() inst[key] = value end) end end
	end
	for _, tag in ipairs({ "tycoon_relic", "tycoon_stand" }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do self:hide(inst, false) end
	end
	for _, s in pairs(self.signs) do s.board:Destroy() end
	for _, list in pairs(self.fuses) do for _, f in ipairs(list) do clear(f.parts) end end
	for _, p in ipairs(self.pillar or {}) do p:Destroy() end
	self.was, self.signs, self.fuses, self.pillar, self.acc = {}, {}, {}, nil, math.huge
end

return World
