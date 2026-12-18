-- ModuleScript: Player/SpecialFX
--
-- What a special weapon does, drawn (the server's Specials):
--   CHAIN LIGHTNING: a jagged neon arc from body to body, flickering into a
--     new shape a few times before it fades, a flash of light where it lands.
--   AN AIR BLAST: rings of pushed air thrown out along the cone, widening as
--     they go and fading by its end; a shove of dust off the floor.
--   A SHOCK: little arcs crawling over the body it struck, jumping from limb
--     to limb many times a second, and a flickering light on it, while it
--     is stunned and burning (until it dies).
-- On game time (host_timescale slows it too). Your own blast is drawn the
-- moment you fire (SpecialFX.Own), not when the server's word comes back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local SpecialFX = {}

local ARC_LIFE = 0.28      -- seconds an arc stays
local ARC_FLICKERS = 3     -- new shapes it takes in that time
local ARC_STEPS = 7        -- kinks in it
local BLAST_LIFE = 0.38    -- seconds the rings take to reach the cone's end
local BLAST_RINGS = 3

local live = {}            -- { parts, born, life, step(age, k) }

local function folder()
	local f = workspace:FindFirstChild("BulletFX")
	if not f then
		f = Instance.new("Folder")
		f.Name = "BulletFX"
		f.Parent = workspace
	end
	return f
end

local function part(colour, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Neon
	p.Color = colour
	p.Shape = shape or Enum.PartType.Block
	p.Size = Vector3.new(0.1, 0.1, 0.1)
	p.Parent = folder()
	return p
end

local function colourOf(t, default)
	if type(t) == "table" and tonumber(t[1]) then
		return Color3.fromRGB(tonumber(t[1]) or 0, tonumber(t[2]) or 0, tonumber(t[3]) or 0)
	end
	return default
end

-- A jagged line a..b out of `bits` parts: kinked sideways at each step.
local function shapeArc(bits, a, b)
	local len = (b - a).Magnitude
	if len < 1e-3 then return end
	local dir = (b - a).Unit
	local side = dir:Cross(math.abs(dir.Y) < 0.95 and Vector3.yAxis or Vector3.xAxis).Unit
	local up = side:Cross(dir).Unit
	local jag = math.min(len * 0.12, 1.4)
	local prev = a
	for i = 1, #bits do
		local t = i / #bits
		local p = a:Lerp(b, t)
		if i < #bits then
			p += side * (math.random() * 2 - 1) * jag + up * (math.random() * 2 - 1) * jag
		end
		local seg = p - prev
		local bit = bits[i]
		bit.Size = Vector3.new(0.12, 0.12, math.max(seg.Magnitude, 0.05))
		bit.CFrame = CFrame.lookAt(prev + seg / 2, p)
		prev = p
	end
end

local function chain(data)
	local colour = colourOf(data.color, Color3.fromRGB(130, 220, 255))
	for _, arc in ipairs(type(data.arcs) == "table" and data.arcs or {}) do
		local a, b = arc[1], arc[2]
		if typeof(a) == "Vector3" and typeof(b) == "Vector3" then
			local bits = {}
			for i = 1, ARC_STEPS do bits[i] = part(colour) end
			shapeArc(bits, a, b)
			local flash = part(colour, Enum.PartType.Ball)
			flash.Size = Vector3.new(1.2, 1.2, 1.2)
			flash.Position = b
			flash.Transparency = 0.3
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = colour, 12, 3
			light.Parent = flash
			local all = table.clone(bits)
			table.insert(all, flash)
			local shapes = 0
			table.insert(live, {
				parts = all, born = GameClock.Now(), life = ARC_LIFE,
				step = function(_, k)
					local want = math.floor(k * ARC_FLICKERS)
					if want > shapes then
						shapes = want
						shapeArc(bits, a, b)
					end
					for _, bit in ipairs(bits) do bit.Transparency = k * k end
					flash.Transparency = 0.3 + 0.7 * k
					light.Brightness = 3 * (1 - k)
				end,
			})
		end
	end
end

local function blast(data)
	local origin, dir = data.origin, data.dir
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3" or dir.Magnitude < 1e-3 then return end
	dir = dir.Unit
	local range = math.clamp(tonumber(data.range) or 20, 1, 120)
	local spread = math.tan(math.rad(math.clamp(tonumber(data.cone) or 25, 1, 80)))
	local colour = colourOf(data.color, Color3.fromRGB(200, 230, 255))
	local rings = {}
	for i = 1, BLAST_RINGS do
		local ring = part(colour, Enum.PartType.Cylinder)
		ring.Material = Enum.Material.ForceField
		ring.Transparency = 0.2
		rings[i] = ring
	end
	-- A cylinder's axis is its X: turned to lie along the shot.
	local facing = CFrame.lookAt(origin, origin + dir) * CFrame.Angles(0, math.rad(90), 0)
	table.insert(live, {
		parts = rings, born = GameClock.Now(), life = BLAST_LIFE,
		step = function(_, k)
			for i, ring in ipairs(rings) do
				-- Each a little behind the one before.
				local t = math.clamp(k * 1.3 - (i - 1) * 0.15, 0, 1)
				local dist = range * t
				local radius = math.max(dist * spread, 0.4)
				ring.Size = Vector3.new(0.3, radius * 2, radius * 2)
				ring.CFrame = facing + dir * dist
				ring.Transparency = 0.2 + 0.8 * t
			end
		end,
	})
end

local SHOCK_ARCS = 3       -- arcs crawling over a shocked body at once
local SHOCK_BITS = 4       -- kinks in each
local SHOCK_EVERY = 0.07   -- seconds between new shapes

-- A point somewhere on one of the body's parts.
local function onBody(list)
	local p = list[math.random(1, #list)]
	local h = p.Size / 2
	return p.CFrame:PointToWorldSpace(Vector3.new(
		(math.random() * 2 - 1) * h.X, (math.random() * 2 - 1) * h.Y, (math.random() * 2 - 1) * h.Z))
end

local function shock(data)
	local model = data.model
	if typeof(model) ~= "Instance" or not model.Parent then return end
	local body = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.Transparency < 0.9 then table.insert(body, d) end
	end
	if #body == 0 then return end
	local colour = colourOf(data.color, Color3.fromRGB(130, 220, 255))
	local arcs, all = {}, {}
	for a = 1, SHOCK_ARCS do
		arcs[a] = {}
		for i = 1, SHOCK_BITS do
			local bit = part(colour)
			arcs[a][i] = bit
			table.insert(all, bit)
		end
	end
	local glow = part(colour, Enum.PartType.Ball)
	glow.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = colour, 10, 2
	light.Parent = glow
	table.insert(all, glow)
	local nextShape = 0
	table.insert(live, {
		parts = all, born = GameClock.Now(), life = math.clamp(tonumber(data.time) or 3, 0.2, 15),
		step = function(age, k)
			-- Gone, or dead (its body is a ragdoll now): it stops.
			if not model.Parent or model:GetAttribute("Dead") then
				for _, p in ipairs(all) do p.Transparency = 1 end
				light.Enabled = false
				return
			end
			if age >= nextShape then
				nextShape = age + SHOCK_EVERY
				for _, bits in ipairs(arcs) do
					shapeArc(bits, onBody(body), onBody(body))
					local on = math.random() < 0.8
					for _, bit in ipairs(bits) do bit.Transparency = on and 0.1 or 1 end
				end
				glow.Position = onBody(body)
				light.Brightness = (1.2 + math.random() * 1.8) * (1 - k * 0.5)
			end
		end,
	})
end

function SpecialFX.Play(data)
	if type(data) ~= "table" then return end
	if data.kind == "chain" then
		chain(data)
	elseif data.kind == "shock" then
		shock(data)
	elseif data.kind == "blast" then
		-- Your own was drawn when you fired.
		if data.shooter and data.shooter == Players.LocalPlayer then return end
		blast(data)
	end
end

-- Your own air blast, drawn the moment you fire.
function SpecialFX.Own(stats, origin, dir)
	local cfg = type(stats) == "table" and stats.blast
	if type(cfg) ~= "table" then return end
	blast({ origin = origin, dir = dir, range = cfg.range, cone = cfg.cone, color = cfg.color })
end

local function update()
	local now = GameClock.Now()
	for i = #live, 1, -1 do
		local fx = live[i]
		local k = (now - fx.born) / fx.life
		if k >= 1 then
			for _, p in ipairs(fx.parts) do p:Destroy() end
			table.remove(live, i)
		else
			fx.step(now - fx.born, math.max(k, 0))
		end
	end
end

function SpecialFX.Init()
	local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("SpecialFX", 30)
	if remote then
		remote.OnClientEvent:Connect(SpecialFX.Play)
	end
	RunService.RenderStepped:Connect(update)
end

return SpecialFX
