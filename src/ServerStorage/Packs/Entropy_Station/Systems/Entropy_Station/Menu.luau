-- ModuleScript: Entropy_Station/Menu
--
-- THE MAIN MENU, IN ORBIT. While this pack is loaded the engine's menu
-- (PlayerGui.menu) is titled ENTROPY STATION and sits on a space scene of
-- its own instead of on the map behind it: a starfield drifting past, a
-- nebula's glow, a planet turning below, and the station itself with its
-- ring spinning and a beacon blinking.
--
-- Nothing of the engine's menu is replaced. The title's text and font are
-- set, one status line goes in under it, and the scene is a ScreenGui of
-- this pack's one step BELOW the menu's DisplayOrder, shown exactly while the
-- menu is -- so the menu's own darkening still lies over it, and its buttons,
-- dialogs and open/close animation are untouched.
--
-- Built from frames and parts, with no image assets to upload. Any piece can
-- be swapped for real art later; nothing else depends on how it looks.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Menu = {}

local plr = Players.LocalPlayer

local TITLE_FONT_NAME = "Michroma"   -- wide and technical; GothamBlack if this client lacks it
local ACCENT = Color3.fromRGB(143, 216, 255)
local STATUS = "DECAYING ORBIT  \u{00B7}  CREW ONLINE %d"

local function make(class, props, parent)
	local inst = Instance.new(class)
	for key, value in pairs(props) do inst[key] = value end
	inst.Parent = parent
	return inst
end

local function round(parent)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, parent)
end

local function fontNamed(name, fallback)
	local ok, font = pcall(function() return Enum.Font[name] end)
	return (ok and font) or fallback
end

--=====================================================================
-- THE SKY (2D)
--=====================================================================

-- A SOFT ROUND GLOW. GUI has no blur, so it is rings of one faint colour,
-- each smaller than the last: the middle builds up and the edge fades out.
local function glow(parent, position, size, color, layers, alpha, z)
	local holder = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = position, Size = size,
		BackgroundTransparency = 1, ZIndex = z,
	}, parent)
	for i = 1, layers do
		local k = 1 - (i - 1) / layers * 0.85
		local ring = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(k, k), BackgroundColor3 = color,
			BackgroundTransparency = alpha, BorderSizePixel = 0, ZIndex = z,
		}, holder)
		round(ring)
	end
	return holder
end

-- Stars, each with its own twinkle and its own speed across the sky: the
-- near ones (bigger, brighter) drift faster, which reads as depth.
local function addStars(parent, rng, count)
	local stars = {}
	for _ = 1, count do
		local roll = rng:NextNumber()
		local size = roll < 0.06 and 3 or roll < 0.3 and 2 or 1
		local tint = rng:NextNumber()
		local color = tint < 0.15 and Color3.fromRGB(255, 226, 190)
			or tint < 0.4 and Color3.fromRGB(190, 215, 255)
			or Color3.new(1, 1, 1)
		local x, y = rng:NextNumber(), rng:NextNumber()
		local base = 0.05 + rng:NextNumber() * 0.55
		local star = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(x, y),
			Size = UDim2.fromOffset(size, size), BackgroundColor3 = color,
			BackgroundTransparency = base, BorderSizePixel = 0, ZIndex = 3,
		}, parent)
		if size > 1 then round(star) end
		table.insert(stars, {
			frame = star, x = x, y = y, base = base,
			speed = 0.5 + rng:NextNumber() * 2.5,
			phase = rng:NextNumber() * math.pi * 2,
			drift = 0.0015 * size * (0.5 + rng:NextNumber()),
		})
	end
	return stars
end

--=====================================================================
-- THE PLANET AND THE STATION (3D, in a ViewportFrame)
--=====================================================================

local PLANET_AT = Vector3.new(30, -30, -120)
local PLANET_R = 38
local STATION_AT = Vector3.new(14, 6, -52)
local STATION_TILT = CFrame.Angles(math.rad(64), math.rad(-24), math.rad(10))

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in pairs(props) do p[key] = value end
	p.Parent = parent
	return p
end

-- An ocean world with land and cloud lying on it: each patch is a sphere
-- sunk into the planet so only a thin cap shows, which is what makes the
-- turning visible on a ball that would otherwise look still.
local function buildPlanet(viewport, rng)
	local model = make("Model", { Name = "Planet" }, viewport)
	local centre = CFrame.new(PLANET_AT)
	part({ Shape = Enum.PartType.Ball, Size = Vector3.one * PLANET_R * 2,
		Color = Color3.fromRGB(30, 70, 112), CFrame = centre }, model)

	local patches = {
		Color3.fromRGB(70, 98, 72), Color3.fromRGB(96, 112, 76), Color3.fromRGB(122, 104, 80),
		Color3.fromRGB(226, 232, 240), Color3.fromRGB(226, 232, 240), Color3.fromRGB(210, 220, 232),
	}
	for i = 1, 14 do
		local d = 14 + rng:NextNumber() * 18
		local dir = Vector3.new(rng:NextNumber() * 2 - 1, rng:NextNumber() * 1.6 - 0.8, rng:NextNumber() * 2 - 1).Unit
		local color = patches[(i - 1) % #patches + 1]
		local cloud = color.R > 0.8
		part({ Shape = Enum.PartType.Ball, Size = Vector3.one * d, Color = color,
			CFrame = centre + dir * (PLANET_R - d / 2 + (cloud and 0.9 or 0.6)) }, model)
	end
	-- The air: a thin bright shell, lit or not.
	part({ Shape = Enum.PartType.Ball, Size = Vector3.one * (PLANET_R + 1.6) * 2,
		Color = Color3.fromRGB(120, 200, 255), Material = Enum.Material.Neon,
		Transparency = 0.88, CFrame = centre }, model)
	model.WorldPivot = centre
	return model
end

-- The station: a spine with solar wings and a hub (the CORE), and a ring of
-- lit habitat segments on spokes that turns round it (the RING).
local function buildStation(viewport)
	local core = make("Model", { Name = "StationCore" }, viewport)
	local ring = make("Model", { Name = "StationRing" }, viewport)
	local metal = Color3.fromRGB(150, 156, 168)
	local dark = Color3.fromRGB(70, 76, 88)
	local upright = CFrame.Angles(0, 0, math.pi / 2)   -- a cylinder's axis is X; this stands it on Y

	part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(7, 3.2, 3.2), Color = metal, CFrame = upright }, core)
	part({ Size = Vector3.new(0.8, 18, 0.8), Color = dark }, core)
	for _, y in ipairs({ -8, 8 }) do
		part({ Size = Vector3.new(1.4, 1.4, 1.4), Color = metal, CFrame = CFrame.new(0, y, 0) }, core)
		for _, side in ipairs({ -1, 1 }) do
			part({ Size = Vector3.new(10, 0.12, 3.4), Color = Color3.fromRGB(28, 46, 96),
				Reflectance = 0.15, CFrame = CFrame.new(side * 6.2, y, 0) }, core)
		end
	end
	local beacon = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.7,
		Color = Color3.fromRGB(255, 70, 60), Material = Enum.Material.Neon, CFrame = CFrame.new(0, 9.4, 0) }, core)

	local segments, radius = 24, 9
	for i = 1, segments do
		local at = CFrame.Angles(0, (i / segments) * math.pi * 2, 0) * CFrame.new(0, 0, -radius)
		part({ Size = Vector3.new(2.5, 1.4, 1.3), Color = metal, CFrame = at }, ring)
		-- Lit windows on the outer face, a few dark, as a station has.
		local lit = i % 5 ~= 0
		part({ Size = Vector3.new(2, 0.3, 0.1),
			Color = lit and Color3.fromRGB(255, 214, 140) or Color3.fromRGB(40, 44, 52),
			Material = lit and Enum.Material.Neon or Enum.Material.SmoothPlastic,
			CFrame = at * CFrame.new(0, 0, -0.66) }, ring)
	end
	for i = 0, 3 do
		part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(8, 0.45, 0.45), Color = dark,
			CFrame = CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 0, -5) * CFrame.Angles(0, math.pi / 2, 0) }, ring)
	end

	core.WorldPivot = CFrame.identity
	ring.WorldPivot = CFrame.identity
	return core, ring, beacon
end

--=====================================================================
-- PUTTING IT TOGETHER
--=====================================================================

local function buildScene(order)
	local rng = Random.new(1977)
	local scene = make("ScreenGui", {
		Name = "EntropyMenuScene", ResetOnSpawn = false, IgnoreGuiInset = true,
		DisplayOrder = order, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, plr:WaitForChild("PlayerGui"))

	local sky = make("Frame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 1,
	}, scene)
	make("UIGradient", {
		Rotation = 35,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(9, 11, 26)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(5, 6, 15)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 9, 24)),
		}),
	}, sky)

	glow(scene, UDim2.fromScale(0.74, 0.28), UDim2.fromScale(0.95, 0.75), Color3.fromRGB(118, 70, 200), 6, 0.95, 2)
	glow(scene, UDim2.fromScale(0.52, 0.8), UDim2.fromScale(0.85, 0.5), Color3.fromRGB(40, 128, 160), 6, 0.96, 2)
	glow(scene, UDim2.fromScale(0.97, 0.62), UDim2.fromScale(0.5, 0.65), Color3.fromRGB(176, 60, 140), 5, 0.965, 2)

	local stars = addStars(scene, rng, 170)

	-- The sun, top right -- where the 3D light comes from.
	glow(scene, UDim2.fromScale(0.95, 0.08), UDim2.fromOffset(560, 560), Color3.fromRGB(255, 214, 160), 8, 0.95, 4)
	local sun = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.95, 0.08), Size = UDim2.fromOffset(22, 22),
		BackgroundColor3 = Color3.fromRGB(255, 250, 238), BorderSizePixel = 0, ZIndex = 4,
	}, scene)
	round(sun)

	local viewport = make("ViewportFrame", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5,
		Ambient = Color3.fromRGB(30, 34, 54), LightColor = Color3.fromRGB(255, 240, 222),
		LightDirection = Vector3.new(-0.8, -0.35, -0.5),
	}, scene)
	local camera = make("Camera", { FieldOfView = 40, CFrame = CFrame.new() }, viewport)
	viewport.CurrentCamera = camera

	local planet = buildPlanet(viewport, rng)
	local core, ring, beacon = buildStation(viewport)

	local planetTilt = CFrame.new(PLANET_AT) * CFrame.Angles(0.35, 0, 0.22)
	local started = os.clock()

	local function step()
		local t = os.clock() - started
		for _, s in ipairs(stars) do
			s.frame.Position = UDim2.fromScale((s.x - t * s.drift) % 1, s.y)
			s.frame.BackgroundTransparency = math.clamp(s.base + math.sin(t * s.speed + s.phase) * 0.22, 0, 0.95)
		end
		planet:PivotTo(planetTilt * CFrame.Angles(0, t * 0.025, 0))
		local frame = CFrame.new(STATION_AT + Vector3.new(0, math.sin(t * 0.25) * 0.5, 0))
			* STATION_TILT * CFrame.Angles(0, t * 0.03, 0)
		core:PivotTo(frame)
		ring:PivotTo(frame * CFrame.Angles(0, t * 0.22, 0))
		beacon.Transparency = (t % 1.6) < 0.18 and 0 or 0.85
	end

	return scene, step
end

-- The title and the status line, on the engine's own menu panel.
local function retitle(menu)
	local panel = menu:FindFirstChild("Frame")
	local title = panel and panel:FindFirstChild("Title")
	if not (title and title:IsA("TextLabel")) then
		warn("[Entropy Station] the menu has no Frame.Title -- its title is left as it is")
		return
	end
	local function byte(c) return math.floor(c * 255 + 0.5) end
	local hex = ("#%02x%02x%02x"):format(byte(ACCENT.R), byte(ACCENT.G), byte(ACCENT.B))
	title.Font = fontNamed(TITLE_FONT_NAME, Enum.Font.GothamBlack)
	title.RichText = true
	title.TextSize = 58
	title.Text = ('ENTROPY\n<font size="28" color="%s">S T A T I O N</font>'):format(hex)

	local status = make("TextLabel", {
		Name = "EntropyStatus", BackgroundTransparency = 1, BorderSizePixel = 0,
		Position = UDim2.fromOffset(6, 86), Size = UDim2.new(1, -6, 0, 18),
		Font = fontNamed("RobotoMono", Enum.Font.Code), TextSize = 14,
		TextColor3 = ACCENT, TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Left,
	}, panel)
	local function crew()
		status.Text = STATUS:format(#Players:GetPlayers())
	end
	crew()
	Players.PlayerAdded:Connect(crew)
	Players.PlayerRemoving:Connect(function()
		task.defer(crew)   -- the leaver is still listed while this fires
	end)
end

function Menu.Start()
	local menu = plr:WaitForChild("PlayerGui"):WaitForChild("menu", 60)
	if not (menu and menu:IsA("ScreenGui")) then
		warn("[Entropy Station] no main menu found -- it keeps its own look")
		return
	end
	retitle(menu)

	local scene, step = buildScene(menu.DisplayOrder - 1)
	local conn = nil
	local function sync()
		scene.Enabled = menu.Enabled
		if menu.Enabled and not conn then
			step()
			conn = RunService.RenderStepped:Connect(step)
		elseif not menu.Enabled and conn then
			conn:Disconnect()
			conn = nil
		end
	end
	menu:GetPropertyChangedSignal("Enabled"):Connect(sync)
	menu:GetPropertyChangedSignal("DisplayOrder"):Connect(function()
		scene.DisplayOrder = menu.DisplayOrder - 1
	end)
	sync()
end

return Menu
