-- ModuleScript: Player/Suppression
-- UNDER FIRE: rounds passing close (BulletSounds.PassBy -- someone else's,
-- a player's or an NPC's) build up suppression, more the closer they came.
-- While it is up the view shakes a little and the picture drains of colour,
-- darkens and softens; it fades a moment after the last one.
--
--   cl_suppression        0..2: how strong the effect on your screen is (1;
--                         0 off). It never changes where your shots go.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local Suppression = {}

local RADIUS = 8          -- studs from your head a round counts within
local HOLD = 0.6          -- seconds at full before it starts to fade
local FADE = 0.45         -- level lost per second after that
local SHAKE = 0.7         -- degrees of shake at full

local level = 0
local lastAt = -math.huge
local cc, blur = nil, nil

local function strength()
	return math.clamp(tonumber(Config.cl_suppression) or 1, 0, 2)
end

-- A round went by `miss` studs from your head.
function Suppression.Near(miss)
	if typeof(miss) ~= "number" or miss > RADIUS then return end
	local add = 0.1 + 0.3 * (1 - math.clamp(miss / RADIUS, 0, 1))
	level = math.min(level + add, 1)
	lastAt = os.clock()
end

function Suppression.Level() return level end

-- The camera's shake this frame (Visuals adds it to the view punch).
function Suppression.ViewOffset()
	local amp = level * SHAKE * strength()
	if amp <= 1e-3 then return Vector2.zero end
	local t = os.clock() * 11
	return Vector2.new(math.noise(t, 3.1) * amp, math.noise(t, 7.7) * amp)
end

local function ensureEffects(cam)
	if not (cc and cc.Parent == cam) then
		if cc then cc:Destroy() end
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "GlacierSuppression"
		cc.Parent = cam
	end
	if not (blur and blur.Parent == cam) then
		if blur then blur:Destroy() end
		blur = Instance.new("BlurEffect")
		blur.Name = "GlacierSuppressionBlur"
		blur.Size = 0
		blur.Parent = cam
	end
end

function Suppression.Update(dt)
	if level > 0 and os.clock() - lastAt > HOLD then
		level = math.max(level - FADE * math.max(dt, 0), 0)
	end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local k = level * strength()
	if k <= 1e-3 and not cc then return end
	ensureEffects(cam)
	cc.Enabled = k > 1e-3
	cc.Saturation = -0.45 * math.min(k, 1.5)
	cc.Contrast = 0.12 * math.min(k, 1.5)
	cc.Brightness = -0.06 * math.min(k, 1.5)
	blur.Size = 3 * math.min(k, 1.5)
	blur.Enabled = blur.Size > 0.05
end

-- Dead, or a new body: it goes at once.
function Suppression.Reset()
	level = 0
	lastAt = -math.huge
end

return Suppression
