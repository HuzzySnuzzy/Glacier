-- ModuleScript: Player/Scope
-- A weapon's SCOPE (docs/BULLETS.md, Scopes): alt fire (+attack2) zooms in
-- -- through each zoom level, then out -- or, with cl_scope_hold, while it
-- is held.
--
--   scope = {
--       zoom = { 40, 15 },       -- field of view at each level (or one number)
--       overlay = true,          -- a scope picture over the screen; false: an
--                                -- iron sight or red dot (the gun stays)
--       image = "rbxassetid://", -- the picture; a plain black lens when left out
--       sensitivity = 0.45,      -- look speed while in, times this
--       spread = 0.25,           -- inaccuracy while in, times this
--       hipSpread = 1,           -- inaccuracy out of it, times this (a sniper: 4)
--       time = 0.15,             -- seconds to zoom in
--       unscopeOnFire = false,   -- a bolt action: out after each shot, back in
--                                -- when it is ready to fire again
--       hideViewmodel = true,    -- the gun out of sight while in (overlay's default)
--   }
--
-- While in: the crosshair is hidden, the view narrows (eased), the mouse
-- slows, and the viewmodel plays ScopeIn, then ScopeIdle (looped) -- with
-- ScopeFire for its shots and ScopeOut on the way out, each if the weapon
-- has it -- and the weapon's ScopeIn / ScopeOut sounds. Out on a reload, a
-- weapon change, a sprint or death. The server is told (ScopeSignal), and
-- only counts the tighter spread once it has seen you in for long enough.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local WeaponScope = require(ReplicatedStorage:WaitForChild("WeaponScope"))
local State  = require(script.Parent:WaitForChild("State"))

local Scope = {}

local plr = Players.LocalPlayer
local cam = workspace.CurrentCamera

local level = 0          -- 0: out; 1..n: the zoom level
local progress = 0       -- 0..1, eased in and out
local lastDown = false
local weaponKey = nil    -- the weapon it is for
local rescopeAt = nil    -- a bolt action's way back in: { time, level }
local signal = nil
local gui, lens, picture, sides = nil, nil, nil, nil
local idleTrack = nil

-- The weapon's scope settings, filled in; nil when it has none (shared:
-- the server reads the same numbers).
Scope.Of = WeaponScope.Of

-- Spread times this for a shot with `stats` now (in or out of the scope).
function Scope.SpreadScale(stats)
	local sc = Scope.Of(stats)
	if not sc then return 1 end
	if level > 0 and progress >= 0.8 then return sc.spread end
	return sc.hipSpread
end

function Scope.Level() return level end

local function hasAnim(stats, name)
	return type(stats) == "table" and type(stats.viewmodelAnims) == "table" and stats.viewmodelAnims[name] ~= nil
end

local function hasSound(stats, name)
	return type(stats) == "table" and type(stats.sounds) == "table" and stats.sounds[name] ~= nil
end

-- The overlay: the weapon's picture, or a black lens with a fine cross.
local function buildGui()
	if gui then return end
	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierScope"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 45
	gui.Enabled = false
	gui.Parent = plr:WaitForChild("PlayerGui")

	-- The plain lens: a clear circle, black round it (a stroke as wide as
	-- the screen), and a fine cross.
	lens = Instance.new("Frame")
	lens.Name = "Lens"
	lens.AnchorPoint = Vector2.new(0.5, 0.5)
	lens.Position = UDim2.fromScale(0.5, 0.5)
	lens.BackgroundTransparency = 1
	lens.Parent = gui
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = lens
	local edge = Instance.new("UIStroke")
	edge.Thickness = 3000
	edge.Color = Color3.new(0, 0, 0)
	edge.Parent = lens
	for _, horizontal in ipairs({ true, false }) do
		local line = Instance.new("Frame")
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromScale(0.5, 0.5)
		line.Size = horizontal and UDim2.new(1, 0, 0, 1) or UDim2.new(0, 1, 1, 0)
		line.Parent = lens
	end

	-- The weapon's own picture: square in the middle, black either side.
	picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.AnchorPoint = Vector2.new(0.5, 0.5)
	picture.Position = UDim2.fromScale(0.5, 0.5)
	picture.BackgroundTransparency = 1
	picture.ScaleType = Enum.ScaleType.Fit
	picture.Parent = gui
	sides = {}
	for i = 1, 2 do
		local side = Instance.new("Frame")
		side.BorderSizePixel = 0
		side.BackgroundColor3 = Color3.new(0, 0, 0)
		side.AnchorPoint = Vector2.new(i == 1 and 0 or 1, 0)
		side.Position = UDim2.fromScale(i == 1 and 0 or 1, 0)
		side.Parent = gui
		sides[i] = side
	end
end

local function showOverlay(sc, on)
	buildGui()
	gui.Enabled = on
	if not on then return end
	local view = cam.ViewportSize
	local square = math.min(view.X, view.Y)
	local useImage = sc.image ~= nil
	lens.Visible = not useImage
	lens.Size = UDim2.fromOffset(square * 0.94, square * 0.94)
	picture.Visible = useImage
	for _, side in ipairs(sides) do side.Visible = useImage end
	if useImage then
		picture.Image = sc.image
		picture.Size = UDim2.fromOffset(square, square)
		local bar = math.max((view.X - square) / 2, 0) + 1
		for _, side in ipairs(sides) do side.Size = UDim2.fromOffset(bar, view.Y) end
	end
end

local function tell(n)
	signal = signal or ReplicatedStorage:FindFirstChild("ScopeSignal")
	if signal then signal:FireServer(n, State.currentWeaponStats and State.currentWeaponStats.name or nil) end
end

local function stopIdle(fade)
	if idleTrack then
		pcall(function() idleTrack:Stop(fade or 0.15) end)
		idleTrack = nil
	end
end

local function setLevel(n, stats, quiet)
	local Visuals = require(script.Parent:WaitForChild("Visuals"))
	local Sounds = require(script.Parent:WaitForChild("Sounds"))
	if n == level then return end
	local was = level
	level = n
	tell(n)
	if was == 0 and n > 0 then
		if not quiet then
			if hasAnim(stats, "ScopeIn") then Visuals.PlayAnim("ScopeIn", 0.05, nil, false, true) end
			if hasSound(stats, "ScopeIn") then Sounds.Push("weapon", "ScopeIn") end
		end
		local track = State.vmWeaponTracks and State.vmWeaponTracks.ScopeIdle
		if track then
			idleTrack = track
			pcall(function()
				track.Looped = true
				track:Play(0.15)
			end)
		end
	elseif was > 0 and n == 0 then
		stopIdle()
		if not quiet then
			if hasAnim(stats, "ScopeOut") then Visuals.PlayAnim("ScopeOut", 0.05, nil, false, true) end
			if hasSound(stats, "ScopeOut") then Sounds.Push("weapon", "ScopeOut") end
		end
	end
end

-- Out, now: a reload, a weapon change, death.
function Scope.Out(quiet)
	rescopeAt = nil
	setLevel(0, State.currentWeaponStats, quiet)
end

-- A shot fired. The name of the animation to play for it ("ScopeFire"
-- while in, if the weapon has one), and a bolt action comes out.
function Scope.OnFire(stats, interval)
	local sc = Scope.Of(stats)
	if not sc or level == 0 then return "Fire" end
	local anim = hasAnim(stats, "ScopeFire") and "ScopeFire" or "Fire"
	if sc.unscopeOnFire then
		local back = level
		setLevel(0, stats, true)
		rescopeAt = { time = (State.gameTime or 0) + (interval or 1), level = back }
	end
	return anim
end

-- Every frame, before the camera: input, easing, and what it shows.
function Scope.Update(deltaTime)
	local stats = State.currentWeaponStats
	local sc = Scope.Of(stats)
	local key = stats and stats.name or nil
	if key ~= weaponKey then
		weaponKey = key
		if level > 0 then Scope.Out(true) end
		rescopeAt = nil
	end
	local down = State.trigger2Down == true
	local alive = State.playerBody ~= nil
	local blocked = not sc or not alive or State.isReloading or State.isSprinting or State.inVehicle
	if blocked then
		if level > 0 then Scope.Out(not alive) end
		rescopeAt = nil
	elseif Config.cl_scope_hold == true then
		if down and level == 0 and not rescopeAt then setLevel(1, stats)
		elseif not down and level > 0 then Scope.Out() end
		-- Let go while a bolt action cycles: it stays out.
		if not down then rescopeAt = nil end
	elseif down and not lastDown then
		if rescopeAt then
			rescopeAt = nil   -- pressed while the bolt cycles: stays out
		elseif level < #sc.levels then
			setLevel(level + 1, stats)
		else
			Scope.Out()
		end
	end
	lastDown = down
	-- A bolt action back in, ready to fire again.
	if rescopeAt and sc and (State.gameTime or 0) >= rescopeAt.time then
		local back = rescopeAt.level
		rescopeAt = nil
		if not blocked and level == 0 then setLevel(math.min(back, #sc.levels), stats, true) end
	end

	-- Eased in and out.
	local time = sc and sc.time or 0.15
	local target = level > 0 and 1 or 0
	if time <= 0 then
		progress = target
	else
		local stepTo = deltaTime / time
		progress = target > progress and math.min(progress + stepTo, 1) or math.max(progress - stepTo * 1.5, 0)
	end

	-- What the rest reads: the view, the mouse, the crosshair, the gun.
	if sc and progress > 0 then
		local base = Config.fov or 70
		local zoomed = sc.levels[math.max(level, 1)] or base
		local e = progress * progress * (3 - 2 * progress)
		State.scopeFov = base + (zoomed - base) * e
		State.scopeSensitivity = 1 + (sc.sensitivity - 1) * e
		State.scoped = level > 0
		State.scopeHideViewmodel = sc.hideViewmodel and progress >= 0.9
		showOverlay(sc, sc.overlay and level > 0 and progress >= 0.9)
	else
		State.scopeFov = nil
		State.scopeSensitivity = nil
		State.scoped = false
		State.scopeHideViewmodel = false
		if gui then gui.Enabled = false end
	end
end

return Scope
