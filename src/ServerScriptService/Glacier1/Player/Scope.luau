-- ModuleScript: Player/Scope
-- A weapon's SCOPE (docs/BULLETS.md, Scopes): alt fire (+attack2) zooms in
-- while it is held (cl_scope_hold, the default) -- or, with that off, a
-- step further each press, then out.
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
-- AIMING DOWN THE SIGHTS (ReplicatedStorage.GlacierModules.WeaponScope: a gun's `ads`, or
-- every gun with sv_ads) is a scope without a picture, held while alt fire
-- is (cl_ads_hold). Its Aim animation plays once going in and holds its last
-- frame, and runs backwards coming out, timed to the aim; with none, the gun
-- is brought to the middle of the view by its sight (Player/Visuals reads
-- State.adsAmount). Shots aimed play FireAim (or ScopeFire) if it has one,
-- and no hip Fire over the sights otherwise. The arms are still while aimed
-- (Visuals: holdIdle) unless the gun has an AimIdle or AimWalk of its own.
--
-- While in: the crosshair is hidden, the view narrows (eased), the mouse
-- slows, and the viewmodel plays ScopeIn, then ScopeIdle (looped) -- with
-- ScopeFire for its shots and ScopeOut on the way out, each if the weapon
-- has it -- and the weapon's ScopeIn / ScopeOut sounds. Out on a reload, a
-- weapon change, a sprint or death. The server is told (ScopeSignal), and
-- only counts the tighter spread once it has seen you in for long enough.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local WeaponScope = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponScope"))
local State  = require(script.Parent:WaitForChild("State"))

local Scope = {}

local plr = Players.LocalPlayer
-- Not kept: the camera can be replaced, and a stale one measures nothing.
local cam = setmetatable({}, { __index = function(_, k) return workspace.CurrentCamera[k] end })

local level = 0          -- 0: out; 1..n: the zoom level
local progress = 0       -- 0..1, eased in and out
local lastDown = false
local weaponKey = nil    -- the weapon it is for
local rescopeAt = nil    -- a bolt action's way back in: { time, level }
local signal = nil
local gui, lens, picture, sides = nil, nil, nil, nil
local idleTrack = nil
local aimTrack, aimDir, aimLast = nil, 0, 0   -- the Aim animation: going in (1), held (0), coming out (-1)
local thirdBefore = false   -- in third person when the scope went in: back to it when out

-- The weapon's scope settings, filled in; nil when it has none (shared:
-- the server reads the same numbers).
Scope.Of = WeaponScope.Of

-- Spread times this for a shot with `stats` now (in or out of the scope).
function Scope.SpreadScale(stats)
	local sc = Scope.Of(stats)
	if not sc then return 1 end
	-- (A scope's own shot is also halved -- weapon_spread_ads_scale -- as
	-- the server rolls it: WeaponScope.SpreadScale.)
	if level > 0 and progress >= 0.8 then return sc.ads and 1 or (sc.spread * WeaponScope.AdsSpreadScale()) end
	return sc.hipSpread
end

-- Aimed down the sights and settled: the settings Recoil.inaccuracy takes.
function Scope.Aimed(stats)
	local sc = Scope.Of(stats)
	if sc and sc.ads and level > 0 and progress >= 0.8 then return sc end
	return nil
end

function Scope.Level() return level end

-- Whether a shot now is a SCOPED one (the scope's spread): in, and settled.
-- Sent with the shot, so the server rolls the same spread as this screen.
function Scope.Settled() return level > 0 and progress >= 0.8 end

local function hasAnim(stats, name)
	return type(stats) == "table" and type(stats.viewmodelAnims) == "table" and stats.viewmodelAnims[name] ~= nil
end

local function hasSound(stats, name)
	return type(stats) == "table" and type(stats.sounds) == "table" and stats.sounds[name] ~= nil
end

-- The overlay: the weapon's picture, or a black lens with a fine cross --
-- square in the middle of the screen, black beyond it either side (the
-- scope's sideBars; off, the world shows there).
--
-- The lens's black corners are a stroke just wide enough to reach the
-- square's corners (a quarter of its width), not a screen-wide one: a
-- stroke thousands of pixels thick drew unreliably and flickered.
local LENS = 0.94          -- the clear circle, of the square
local function buildGui()
	if gui then return end
	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierScope"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 45
	gui.Enabled = false
	gui.Parent = plr:WaitForChild("PlayerGui")

	-- The square everything is laid in, centred; the bars fill past it.
	local square = Instance.new("Frame")
	square.Name = "Square"
	square.AnchorPoint = Vector2.new(0.5, 0.5)
	square.Position = UDim2.fromScale(0.5, 0.5)
	square.BackgroundTransparency = 1
	square.ClipsDescendants = true
	square.Parent = gui

	-- The plain lens: a clear circle, black to the square's edges, a fine cross.
	lens = Instance.new("Frame")
	lens.Name = "Lens"
	lens.AnchorPoint = Vector2.new(0.5, 0.5)
	lens.Position = UDim2.fromScale(0.5, 0.5)
	lens.Size = UDim2.fromScale(LENS, LENS)
	lens.BackgroundTransparency = 1
	lens.Parent = square
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = lens
	local edge = Instance.new("UIStroke")
	edge.Name = "Edge"
	edge.Color = Color3.new(0, 0, 0)
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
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

	-- The weapon's own picture, filling the square.
	picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.AnchorPoint = Vector2.new(0.5, 0.5)
	picture.Position = UDim2.fromScale(0.5, 0.5)
	picture.Size = UDim2.fromScale(1, 1)
	picture.BackgroundTransparency = 1
	picture.ScaleType = Enum.ScaleType.Fit
	picture.Parent = square

	-- Black either side of the square (top and bottom on a tall screen).
	sides = {}
	for i = 1, 4 do
		local side = Instance.new("Frame")
		side.Name = "Bar" .. i
		side.BorderSizePixel = 0
		side.BackgroundColor3 = Color3.new(0, 0, 0)
		side.Parent = gui
		sides[i] = side
	end
end

local laidFor = nil   -- the screen size and look the overlay was last laid out for

-- HOW MUCH OF IT SHOWS (0..1): it grows from GROW_FROM of its size to its
-- full size and fades in as you go in, and shrinks and fades the same way
-- out -- quick, a small touch. Laid out again only while it moves.
local GROW_FROM = 0.82
local shownAmount = -1

local function showOverlay(sc, amount)
	buildGui()
	local on = amount > 0
	if gui.Enabled ~= on then gui.Enabled = on end
	if not on then
		shownAmount = -1
		return
	end
	local view = cam.ViewportSize
	local useImage = sc.image ~= nil
	local key = ("%d|%d|%s|%s|%s|%s"):format(view.X, view.Y, tostring(sc.image), tostring(useImage), tostring(sc.sideBars),
		tostring(sc.scale))
	if laidFor == key and shownAmount == amount then return end   -- laid out already: nothing to move
	laidFor, shownAmount = key, amount

	local e = 1 - (1 - amount) ^ 3   -- eased out: quick, then settling
	local full = math.min(view.X, view.Y) * (sc.scale or 1)
	local size = math.floor(full * (GROW_FROM + (1 - GROW_FROM) * e))
	local fade = 1 - e
	local square = gui:FindFirstChild("Square")
	square.Size = UDim2.fromOffset(size, size)
	lens.Visible = not useImage
	-- From the circle (0.47 of the square out) past the corner (0.707).
	local edge = lens:FindFirstChild("Edge")
	edge.Thickness = math.ceil(size * 0.25)
	edge.Transparency = fade
	for _, line in ipairs(lens:GetChildren()) do
		if line:IsA("Frame") then line.BackgroundTransparency = fade end
	end
	picture.Visible = useImage
	if useImage then
		picture.Image = sc.image
		picture.ImageTransparency = fade
	end

	-- Left, right, top, bottom of the square, each a pixel over its edge.
	local sideW = math.max(math.ceil((view.X - size) / 2), 0) + 1
	local sideH = math.max(math.ceil((view.Y - size) / 2), 0) + 1
	local layout = {
		{ Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.new(0, sideW, 1, 0) },
		{ Vector2.new(1, 0), UDim2.fromScale(1, 0), UDim2.new(0, sideW, 1, 0) },
		{ Vector2.new(0, 0), UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, sideH) },
		{ Vector2.new(0, 1), UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, sideH) },
	}
	for i, side in ipairs(sides) do
		side.AnchorPoint, side.Position, side.Size = layout[i][1], layout[i][2], layout[i][3]
		side.BackgroundTransparency = fade
		side.Visible = sc.sideBars and ((i <= 2 and view.X > size) or (i > 2 and view.Y > size))
	end
end

local function tell(n)
	signal = signal or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ScopeSignal")
	if signal then signal:FireServer(n, State.currentWeaponStats and State.currentWeaponStats.name or nil) end
end

local function stopIdle(fade)
	if idleTrack then
		pcall(function() idleTrack:Stop(fade or 0.15) end)
		idleTrack = nil
	end
end

-- THE AIM ANIMATION (viewmodelAnims.Aim, or ADS): played over the arms'
-- idle at Action3 (the same priority would only blend half of it in),
-- looped so it never finishes and fades by itself -- held on its last frame
-- by hand (stepAim), and run backwards coming out, then stopped. Its speed
-- makes it last as long as the aim does.
-- (A gun that aims but was given ScopeIn rather than Aim: that, the same way.)
local function aimTrackOf()
	-- An optic on the gun: aimed through it by its sight (Player/Visuals),
	-- not by the gun's Aim animation.
	local st = State.currentWeaponStats
	if type(st) == "table" and type(st.ads) == "table" and st.ads.useSight == true then return nil end
	local wt = State.vmWeaponTracks
	return wt and (wt.Aim or wt.ADS or wt.ScopeIn) or nil
end

-- A gun with an animation to hold the sights with (AimIdle, AimWalk; Visuals
-- plays it under this one): once in, the Aim animation is thinned away to
-- show it, and is back as you come out.
local thinned = false
local function thinAim(on)
	if thinned == on or not aimTrack then return end
	thinned = on
	pcall(aimTrack.AdjustWeight, aimTrack, on and 0.001 or 1, on and 0.15 or 0.05)
end
local function hasAimedPose()
	local wt = State.vmWeaponTracks
	return wt ~= nil and (wt.AimIdle or wt.AimWalk) ~= nil
end

local function aimSpeed(sc, out)
	local len = aimTrack and aimTrack.Length or 0
	local time = math.max((sc and sc.time or 0.2) / (out and 1.5 or 1), 0.05)
	if len <= 0 then return out and -1 or 1 end
	return (out and -1 or 1) * len / time * (State.timeScale or 1)
end

local function aimIn(sc)
	local track = aimTrackOf()
	if not track then return end
	aimTrack = track
	aimDir = 1
	thinAim(false)
	pcall(function()
		track.Looped = true
		if track.Priority.Value < Enum.AnimationPriority.Action3.Value then
			track.Priority = Enum.AnimationPriority.Action3
		end
		if not track.IsPlaying then
			track:Play(0.08)
			track.TimePosition = 0
		end
		track:AdjustSpeed(aimSpeed(sc, false))
	end)
	aimLast = 0
end

local function aimOut(sc, now)
	if not aimTrack then return end
	if now then
		pcall(function() aimTrack:Stop(0.1) end)
		aimTrack, aimDir = nil, 0
		return
	end
	aimDir = -1
	thinAim(false)
	aimLast = aimTrack.TimePosition
	pcall(function() aimTrack:AdjustSpeed(aimSpeed(sc, true)) end)
end

-- Every frame: held at its end once there; stopped once back at its start.
local function stepAim()
	local track = aimTrack
	if not track then return end
	if not track.IsPlaying then
		aimTrack, aimDir = nil, 0
		return
	end
	local len = track.Length
	if len <= 0 then return end
	local tp = track.TimePosition
	-- Held, and something set it going again (a change of host_timescale
	-- re-speeds every track): pinned back on the last frame.
	if aimDir == 0 then
		if math.abs(track.Speed) > 1e-3 or tp < len - 0.05 then
			pcall(function()
				track:AdjustSpeed(0)
				track.TimePosition = math.max(len - 0.001, 0)
			end)
		end
		return
	end
	if aimDir > 0 then
		-- At the end, or looped round past it: held on the last frame.
		if tp >= len - 0.03 or tp < aimLast - 0.001 then
			pcall(function()
				track.TimePosition = math.max(len - 0.001, 0)
				track:AdjustSpeed(0)
			end)
			aimDir = 0
			thinAim(hasAimedPose())
		end
	elseif aimDir < 0 then
		if tp <= 0.03 or tp > aimLast + 0.001 then
			pcall(function() track:Stop(0.08) end)
			aimTrack, aimDir = nil, 0
			return
		end
	end
	aimLast = tp
end

local function setLevel(n, stats, quiet)
	local Visuals = require(script.Parent:WaitForChild("Visuals"))
	local Sounds = require(script.Parent:WaitForChild("Sounds"))
	if n == level then return end
	local was = level
	level = n
	tell(n)
	local sc = Scope.Of(stats)
	if sc and sc.ads then
		if was == 0 and n > 0 then
			aimIn(sc)
			if not quiet and hasSound(stats, "AimIn") then Sounds.Push("weapon", "AimIn") end
		elseif was > 0 and n == 0 then
			aimOut(sc, quiet)
			if not quiet and hasSound(stats, "AimOut") then Sounds.Push("weapon", "AimOut") end
		end
		return
	end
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
	if quiet then aimOut(nil, true) end
end

-- NO BODY (dead, out, spectating): all the way out at once, nothing of it
-- left on screen. Update stops running once the body is gone, so a scope you
-- died in kept its zoom and its picture through the death cam and the
-- spectator. Cheap when already out.
function Scope.Drop()
	if level == 0 and progress <= 0 and not State.scopeFov and not (gui and gui.Enabled) then return end
	rescopeAt = nil
	setLevel(0, nil, true)
	aimOut(nil, true)
	progress = 0
	lastDown = false
	if thirdBefore then
		thirdBefore = false
		State.isThirdPerson = true
	end
	State.adsAmount = 0
	State.aimAmount = 0
	State.aimMoveScale = 1
	State.adsSpec = nil
	State.scopeFov = nil
	State.scopeSensitivity = nil
	State.scoped = false
	State.scopeHideViewmodel = false
	State.scopeFade = 0
	if gui and gui.Enabled then gui.Enabled = false end
	shownAmount = -1
end

-- A shot fired. The name of the animation to play for it ("ScopeFire"
-- while in, if the weapon has one), and a bolt action comes out.
function Scope.OnFire(stats, interval)
	local sc = Scope.Of(stats)
	if not sc or level == 0 then return "Fire" end
	if sc.ads then
		-- Aimed: its own aimed shot, or none -- the hip Fire would throw the
		-- gun out of the sights (the kick still moves it).
		if hasAnim(stats, "FireAim") then return "FireAim" end
		if hasAnim(stats, "ScopeFire") then return "ScopeFire" end
		return nil
	end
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
	-- The knife out (Player/Knife) drops your aim; still holding aim, you are
	-- back in once it is away.
	local knifing = State.knife ~= nil and State.knife.pull == true
	local blocked = not sc or not alive or State.isReloading or State.isSprinting or State.inVehicle or knifing
	if blocked then
		if level > 0 then Scope.Out(not alive) end
		rescopeAt = nil
	elseif (sc.ads and Config.cl_ads_hold ~= false) or (not sc.ads and Config.cl_scope_hold == true) then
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
	-- (Pressed out of a sprint it ends, sv_sprint_cancel: still a press once
	-- it has.)
	if not (blocked and State.isSprinting and Config.sv_sprint_cancel == true) then lastDown = down end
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
		-- Up to the target and STOP there. This used to step down whenever it
		-- was not below the target -- so once fully in, every other frame
		-- pulled it back out a step: the zoom shook, and the scope picture
		-- and the gun swapped places every frame (both turn on at 0.9).
		local stepTo = deltaTime / time
		if progress < target then
			progress = math.min(progress + stepTo, target)
		elseif progress > target then
			progress = math.max(progress - stepTo * 1.5, target)
		end
	end

	-- THROUGH A SCOPE YOU LOOK FROM YOUR EYE. In third person the zoom
	-- narrowed the view behind your own head: first person while in, and
	-- back to third once fully out (unless you switched while in).
	if level > 0 and State.isThirdPerson then
		State.isThirdPerson = false
		thirdBefore = true
	elseif level == 0 and progress <= 0 and thirdBefore then
		thirdBefore = false
		State.isThirdPerson = true
	end

	stepAim()

	-- What the rest reads: the view, the mouse, the crosshair, the gun.
	local eased = progress * progress * (3 - 2 * progress)
	State.adsAmount = (sc and sc.ads) and eased or 0
	State.aimAmount = sc and eased or 0                                  -- (any scope: the gun held still, ViewBob and Visuals)
	State.aimMoveScale = sc and 1 + (sc.moveSpeed - 1) * eased or 1   -- (Physics)
	State.adsSpec = (sc and sc.ads) and sc or nil
	State.adsAnimated = aimTrack ~= nil or aimTrackOf() ~= nil
	if sc and progress > 0 then
		local base = Config.fov or 70
		local zoomed = sc.levels[math.max(level, 1)] or base
		local e = progress * progress * (3 - 2 * progress)
		State.scopeFov = base + (zoomed - base) * e
		State.scopeSensitivity = 1 + (sc.sensitivity - 1) * e
		State.scoped = level > 0
		State.scopeHideViewmodel = sc.hideViewmodel and progress >= 0.9
		-- The crosshair fades out over the first part of the way in (and
		-- back over the last part of the way out); the overlay grows in over
		-- the last part.
		State.scopeFade = math.clamp(progress / 0.4, 0, 1)
		showOverlay(sc, sc.overlay and math.clamp((progress - 0.55) / 0.45, 0, 1) or 0)
	else
		State.scopeFov = nil
		State.scopeSensitivity = nil
		State.scoped = false
		State.scopeHideViewmodel = false
		State.scopeFade = 0
		if gui and gui.Enabled then gui.Enabled = false end
		shownAmount = -1
	end
	local aimName = nil
	if sc and sc.ads then
		local track = aimTrack or aimTrackOf()
		local wt = State.vmWeaponTracks or {}
		local slot = (wt.Aim and "Aim") or (wt.ADS and "ADS") or (wt.ScopeIn and "ScopeIn") or nil
		aimName = track and ("%s animation (%s, %s)"):format(slot or "?", aimDir > 0 and "going in" or aimDir < 0 and "coming out"
			or (aimTrack and "held" or "not playing"), track.Length > 0 and ("%.2f s"):format(track.Length) or "NOT LOADED")
			or "no Aim / ScopeIn animation: placed by its sight"
	end
	Scope.debugLast = { level = level, progress = progress, fov = State.scopeFov, down = down, aim = aimName,
		blocked = blocked and (not sc and "no scope" or not alive and "dead" or State.isReloading and "reloading"
			or State.isSprinting and "sprinting" or State.inVehicle and "in a vehicle" or knifing and "knifing" or "?") or nil }
end

-- scope_debug [seconds]: what the scope and the camera do, frame by frame,
-- to find what fights the zoom.
--
--   WHEN in the frame the camera's FOV is off what the scope wants, and
--     what it was: at the start of rendering, after the game's own frame
--     (which writes the zoom), before physics and after it.
--   HOW MUCH the view turns on its own (not from the mouse), per frame.
--   WHICH client scripts are running that are not Glacier's: a leftover
--     zoom or camera script in the place writes the FOV too, and Roblox's
--     own PlayerModule is listed if it is there.
Config.Command("scope_debug", {
	args = { "number?" },
	help = "log the scope and the camera for a few seconds (default 3): who changes the FOV, and when",
	run = function(ctx, seconds)
		local RunService = game:GetService("RunService")
		local camera = workspace.CurrentCamera
		local duration = math.clamp(tonumber(seconds) or 3, 0.5, 15)
		local reply = ctx and type(ctx.reply) == "function" and ctx.reply or print

		local points, order = {}, {}
		local function sample(name)
			local want = State.scopeFov
			local fov = camera.FieldOfView
			local pt = points[name]
			if not pt then
				pt = { n = 0, off = 0, min = math.huge, max = -math.huge }
				points[name] = pt
				table.insert(order, name)
			end
			pt.n += 1
			if want and math.abs(fov - want) > 0.01 then
				pt.off += 1
				pt.min = math.min(pt.min, fov)
				pt.max = math.max(pt.max, fov)
			end
		end

		-- The view turning on its own: the camera's yaw and pitch against the
		-- mouse's, frame to frame.
		local turn = { frames = 0, sum = 0, most = 0 }
		local lastCam, lastMouse = nil, nil
		local function measureTurn()
			local _, yaw = camera.CFrame:ToEulerAnglesYXZ()
			local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
			local camAngles = Vector2.new(math.deg(yaw), math.deg(pitch))
			local mouse = Vector2.new(State.cameraX or 0, State.cameraY or 0)
			if lastCam then
				local dCam = camAngles - lastCam
				local dMouse = mouse - lastMouse
				local dx = (dCam.X - dMouse.X + 180) % 360 - 180
				local own = Vector2.new(dx, dCam.Y - dMouse.Y).Magnitude
				turn.frames += 1
				turn.sum += own
				turn.most = math.max(turn.most, own)
			end
			lastCam, lastMouse = camAngles, mouse
		end

		local conns = {}
		local bindFirst, bindLast = "GlacierScopeDebugFirst", "GlacierScopeDebugLast"
		RunService:BindToRenderStep(bindFirst, Enum.RenderPriority.First.Value, function() sample("1 render starts") end)
		table.insert(conns, RunService.RenderStepped:Connect(function()
			sample("2 after the game's frame")
			measureTurn()
		end))
		RunService:BindToRenderStep(bindLast, Enum.RenderPriority.Last.Value + 60, function() sample("3 last before drawing") end)
		table.insert(conns, RunService.Stepped:Connect(function() sample("4 before physics") end))
		table.insert(conns, RunService.Heartbeat:Connect(function() sample("5 after physics") end))
		local changes = 0
		table.insert(conns, camera:GetPropertyChangedSignal("FieldOfView"):Connect(function() changes += 1 end))

		reply(("scope_debug: watching for %.1f s..."):format(duration))
		task.delay(duration, function()
			for _, c in ipairs(conns) do c:Disconnect() end
			pcall(function() RunService:UnbindFromRenderStep(bindFirst) end)
			pcall(function() RunService:UnbindFromRenderStep(bindLast) end)

			local lines = {}
			local d = Scope.debugLast or {}
			table.insert(lines, ("scope: level %s, progress %.2f, wanted FOV %s, camera FOV %.2f, alt fire %s%s, third person %s, overlay %s"):format(
				tostring(d.level), d.progress or 0, d.fov and ("%.2f"):format(d.fov) or "none", camera.FieldOfView,
				d.down and "held" or "up", d.blocked and (", BLOCKED: " .. d.blocked) or "", tostring(State.isThirdPerson),
				gui and tostring(gui.Enabled) or "never built"))
			if d.aim then table.insert(lines, "aiming down the sights: " .. d.aim) end
			table.insert(lines, ("%d FOV changes"):format(changes))
			table.sort(order)
			for _, name in ipairs(order) do
				local pt = points[name]
				if pt.off > 0 then
					table.insert(lines, ("  %s: off in %d of %d frames (FOV %.2f..%.2f)"):format(name, pt.off, pt.n, pt.min, pt.max))
				else
					table.insert(lines, ("  %s: as the scope wants in all %d frames"):format(name, pt.n))
				end
			end
			if turn.frames > 0 then
				table.insert(lines, ("view turning on its own: %.3f deg a frame on average, %.3f at most"):format(
					turn.sum / turn.frames, turn.most))
			end

			-- Client scripts that are not Glacier's.
			local foreign = {}
			-- Glacier's own: under something it marked (its GUIs and client), or
			-- with Glacier in the path.
			local function ours(d)
				local node = d
				while node and node ~= game do
					if node:GetAttribute("Glacier") == true then return true end
					node = node.Parent
				end
				return d:GetFullName():find("Glacier", 1, true) ~= nil
			end
			local function scan(root)
				if not root then return end
				for _, d in ipairs(root:GetDescendants()) do
					if (d:IsA("LocalScript") or (d:IsA("Script") and d.RunContext == Enum.RunContext.Client))
						and not ours(d) then
						table.insert(foreign, d:GetFullName())
					end
				end
			end
			pcall(scan, plr:FindFirstChild("PlayerScripts"))
			pcall(scan, plr:FindFirstChild("PlayerGui"))
			pcall(scan, game:GetService("ReplicatedFirst"))
			pcall(scan, workspace)
			pcall(scan, game:GetService("ReplicatedStorage"))
			if #foreign > 0 then
				table.sort(foreign)
				table.insert(lines, ("client scripts that are not Glacier's (%d):"):format(#foreign))
				for i = 1, math.min(#foreign, 15) do table.insert(lines, "  " .. foreign[i]) end
			else
				table.insert(lines, "no client scripts but Glacier's")
			end
			reply(table.concat(lines, "\n"))
		end)
		return true
	end,
})

return Scope
