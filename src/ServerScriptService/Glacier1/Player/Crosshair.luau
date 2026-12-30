-- ModuleScript: Crosshair
-- CS 1.6 style crosshair. Static or dynamic; when dynamic the gap is the
-- weapon's actual spread cone projected to screen space, so what you see is
-- literally where bullets can land.
--
-- Setup:
--   local Crosshair = require(script.Crosshair)
--   Crosshair.Init()
--   -- in RenderStepped:
--   Crosshair.Update(deltaTime)
--
-- Weapons calls Crosshair.HitMarker() on a confirmed hit.

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Config"))
local Recoil = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Recoil"))
local CrosshairFor = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("CrosshairFor"))
local State  = require(script.Parent.State)
local Flip = require(script.Parent:WaitForChild("Flip"))
local Input  = require(script.Parent.Input)
local FreeLook = require(script.Parent:WaitForChild("FreeLook"))

local Players = game:GetService("Players")
local plr = Players.LocalPlayer
local cam = workspace.CurrentCamera

local Crosshair = {}

local gui
local top, bottom, left, right, dot
local hitGui, hitBars = nil, {}     -- the hit marker: a layer of its own, four ticks
local hit = nil                    -- the marker showing: { at, life, strength, kind, tilt, run }
local adsDot, adsTicks = nil, {}   -- the aimed-down-the-sights reticle
local hideAds                      -- (below)
local adsSpread = 0                -- its ticks' gap, smoothed
local smoothedGap = 0
local awayFade = 1     -- 0: all there, 1: gone (sprinting, or nothing in your hands to aim)
local fresh = true     -- just back from being hidden: no fade, straight to how it should be
local thirdAt = nil   -- the third-person crosshair's smoothed screen position
local thirdScale = nil   -- and its smoothed size (cl_crosshair_thirdperson_dist)

-- What the third-person aim ray ignores: EXACTLY what the shot's own ray
-- ignores (Bullets.Fire) -- our body, our puppet, the viewmodel, the camera,
-- effects. It used to skip every player's body as well, so with someone in
-- front of you the crosshair fell through them onto the wall behind, and
-- from a camera over your shoulder that is a different place on screen.
-- Rebuilt twice a second.
local aimParams = RaycastParams.new()
aimParams.FilterType = Enum.RaycastFilterType.Exclude
local aimFilterAt = -math.huge

local function aimFilter()
	if os.clock() - aimFilterAt < 0.5 then return aimParams end
	aimFilterAt = os.clock()
	local ignore = {}
	-- Counted, not ipairs: ipairs stops at the first nil (no viewmodel), and
	-- everything after it went unfiltered.
	local list = table.pack(State.playerBody, State.playerPuppet, State.viewmodel, cam,
		workspace:FindFirstChild("BulletFX"))
	for i = 1, list.n do
		if list[i] then table.insert(ignore, list[i]) end
	end
	aimParams.FilterDescendantsInstances = ignore
	return aimParams
end

-- Where a ray first enters a part's box (studs along `dir`, a unit
-- vector), or nil. Slabs, in the part's own space.
local function rayIntoBox(origin, dir, part)
	local cf = part.CFrame
	local o = cf:PointToObjectSpace(origin)
	local d = cf:VectorToObjectSpace(dir)
	local h = part.Size * 0.5
	local tmin, tmax = 0, math.huge
	for _, k in ipairs({ "X", "Y", "Z" }) do
		local oa, da, ha = o[k], d[k], h[k]
		if math.abs(da) < 1e-8 then
			if oa < -ha or oa > ha then return nil end
		else
			local t1, t2 = (-ha - oa) / da, (ha - oa) / da
			if t1 > t2 then t1, t2 = t2, t1 end
			if t1 > tmin then tmin = t1 end
			if t2 < tmax then tmax = t2 end
			if tmin > tmax then return nil end
		end
	end
	return tmin
end

-- WHERE A SHOT WOULD GO, on screen, from the third-person camera: the
-- shot leaves the EYE (the body), not the camera behind your shoulder, so
-- the middle of the screen is not where it lands. Traced from the eye along
-- the aim -- the SAME aim the shot takes (Weapons.fire), recoil punch and
-- all, so a spray climbs on screen as it climbs in the world -- to the
-- first thing it meets, and that point projected.
--
-- Returns the screen point, how many pixels the spread cone (spreadDeg)
-- covers THERE -- from behind the shoulder a cone looks narrower far away
-- and wider close up than it does from the eye, so the dynamic gap is
-- measured on screen rather than converted from the angle -- and how far the
-- point is in front of the camera. Nil when the point is behind the camera.
local function thirdPersonPoint(spreadDeg)
	local body = State.playerBody
	if not body then return nil end
	local base = (State.curBodyPos and State.prevBodyPos)
		and State.prevBodyPos:Lerp(State.curBodyPos, State.tickAlpha or 1)
		or body.Position
	local eye = base + Flip.Eyes()
	local aim = Recoil.aimCFrame(eye, State.aimX or State.cameraX or 0, State.aimY or State.cameraY or 0,
		State.recoilPunch or Vector2.zero, State.upsideDown)
	local dir = aim.LookVector
	local reach = math.min((State.currentWeaponStats and tonumber(State.currentWeaponStats.range)) or 500, 1000)
	local hit = workspace:Raycast(eye, dir * reach, aimFilter())
	local point = hit and hit.Position or (eye + dir * reach)
	-- Is your hull between the camera and that point -- the camera of THIS
	-- frame (Visuals placed it before this runs)? Visuals fades your body
	-- by it (updateSelfFade).
	local camPos = cam.CFrame.Position
	local toAim = point - camPos
	local far = toAim.Magnitude
	local t = far > 0.1 and rayIntoBox(camPos, toAim / far, body) or nil
	State.thirdAimHidden = t ~= nil and t < far
	local screen, onScreen = cam:WorldToViewportPoint(point)
	if not onScreen or screen.Z <= 0 then return nil end

	local spreadPx = nil
	if spreadDeg and spreadDeg > 0 then
		local far = (point - eye).Magnitude
		local edge = point + aim.UpVector * far * math.tan(math.rad(math.min(spreadDeg, 60)))
		local e = cam:WorldToViewportPoint(edge)
		spreadPx = (Vector2.new(e.X, e.Y) - Vector2.new(screen.X, screen.Y)).Magnitude
	end
	return Vector2.new(screen.X, screen.Y), spreadPx, screen.Z
end

-- HOW BIG the third-person crosshair is for a point `depth` studs in front
-- of the camera: as if it were painted on what it lies on, so it shrinks as
-- that gets further away -- normal size at cl_crosshair_thirdperson_dist,
-- half at twice that -- between cl_crosshair_thirdperson_min and _max so it
-- never vanishes or swamps the screen. Done on screen rather than with an
-- always-on-top BillboardGui sized in studs: the same shrink, but the bars
-- stay whole pixels (a billboard's would blur and go uneven) and the
-- settings preview, the hit marker and the dynamic gap all keep working.
-- dist 0 turns it off.
local function thirdScaleFor(depth)
	local ref = tonumber(Config.cl_crosshair_thirdperson_dist) or 0
	if ref <= 0 or not depth or depth <= 0 then return 1 end
	local lo = math.max(tonumber(Config.cl_crosshair_thirdperson_min) or 0.4, 0.05)
	local hi = math.max(tonumber(Config.cl_crosshair_thirdperson_max) or 1.5, lo)
	return math.clamp(ref / depth, lo, hi)
end

-- WHEN THERE IS NOTHING ON SCREEN AT ALL: dead or spectating, a menu or panel open
-- (the console, the pause menu, a backpack), driving unless asked for, and
-- third person when cl_crosshair_thirdperson is off.
local function hiddenNow()
	if Config.cl_crosshair == false then return true end
	if not State.playerBody then return true end
	if Input.IsModal() then return true end
	if State.wheelOpen then return true end   -- the hotbar wheel is up
	if State.inVehicle == true and Config.cl_vehicle_crosshair ~= true then return true end
	if State.isThirdPerson and Config.cl_crosshair_thirdperson == false then return true end
	return false
end

--=====================================================================
-- CONSTRUCTION
--=====================================================================

local function makeBar(parent, name)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BorderSizePixel = 0
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.Parent = parent

	local stroke = Instance.new("UIStroke")
	stroke.Name = "Outline"
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = f

	return f
end

-- A CHARGE weapon's charge (State.chargeFraction, from Weapons): a bar under
-- the crosshair, grey until a release would fire, then filling green, white
-- when full.
local chargeBack, chargeFill = nil, nil
local CHARGE_W, CHARGE_H, CHARGE_BELOW = 44, 4, 26

local function updateCharge(cx, cy)
	if not chargeBack then return end
	local fraction = State.chargeFraction
	if not fraction then
		chargeBack.Visible = false
		return
	end
	local s = State.currentWeaponStats
	local minimum = (type(s) == "table" and type(s.charge) == "table" and tonumber(s.charge.minimum)) or 0.25
	chargeBack.Visible = true
	chargeBack.Position = UDim2.fromOffset(math.floor(cx), math.floor(cy) + CHARGE_BELOW)
	chargeFill.Size = UDim2.new(math.clamp(fraction, 0, 1), 0, 1, 0)
	if fraction >= 1 then
		chargeFill.BackgroundColor3 = Color3.new(1, 1, 1)
	elseif fraction >= minimum then
		chargeFill.BackgroundColor3 = Color3.fromRGB(120, 230, 120)
	else
		chargeFill.BackgroundColor3 = Color3.fromRGB(150, 150, 150)
	end
end

-- A ROGUE'S STEALTH (Classes; WeaponServer publishes Stealth and
-- StealthMax on the Player): a bar under the charge bar, violet while it
-- fills, bright when full -- the next rogue attack is a stealth strike.
local stealthBack, stealthFill = nil, nil
local STEALTH_BELOW = CHARGE_BELOW + CHARGE_H + 4

local function updateStealth(cx, cy)
	if not stealthBack then return end
	local most = tonumber(plr:GetAttribute("StealthMax")) or 0
	if most <= 0 then
		stealthBack.Visible = false
		return
	end
	local fraction = math.clamp((tonumber(plr:GetAttribute("Stealth")) or 0) / most, 0, 1)
	stealthBack.Visible = true
	stealthBack.Position = UDim2.fromOffset(math.floor(cx), math.floor(cy) + STEALTH_BELOW)
	stealthFill.Size = UDim2.new(fraction, 0, 1, 0)
	stealthFill.BackgroundColor3 = fraction >= 0.999 and Color3.fromRGB(230, 170, 255)
		or Color3.fromRGB(130, 80, 190)
end

function Crosshair.Init()
	if gui then return end

	gui = Instance.new("ScreenGui")
	gui.Name = "Crosshair"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.Parent = plr:WaitForChild("PlayerGui")

	top    = makeBar(gui, "Top")
	bottom = makeBar(gui, "Bottom")
	left   = makeBar(gui, "Left")
	right  = makeBar(gui, "Right")
	dot    = makeBar(gui, "Dot")

	-- THE HIT MARKER, on a layer of its own over everything (a scope's
	-- picture too), so it shows aimed down the sights, scoped, and with the
	-- crosshair turned off.
	hitGui = Instance.new("ScreenGui")
	hitGui.Name = "HitMarker"
	hitGui.ResetOnSpawn = false
	hitGui.IgnoreGuiInset = true
	hitGui.DisplayOrder = 52
	hitGui.Enabled = false
	hitGui.Parent = gui.Parent
	for i = 1, 4 do hitBars[i] = makeBar(hitGui, "Hit" .. i) end

	chargeBack = Instance.new("Frame")
	chargeBack.Name = "Charge"
	chargeBack.AnchorPoint = Vector2.new(0.5, 0)
	chargeBack.Size = UDim2.fromOffset(CHARGE_W, CHARGE_H)
	chargeBack.BackgroundColor3 = Color3.new(0, 0, 0)
	chargeBack.BackgroundTransparency = 0.45
	chargeBack.BorderSizePixel = 0
	chargeBack.Visible = false
	chargeBack.Parent = gui
	chargeFill = Instance.new("Frame")
	chargeFill.Name = "Fill"
	chargeFill.BorderSizePixel = 0
	chargeFill.Size = UDim2.new(0, 0, 1, 0)
	chargeFill.Parent = chargeBack

	stealthBack = chargeBack:Clone()
	stealthBack.Name = "Stealth"
	stealthBack.Parent = gui
	stealthFill = stealthBack:FindFirstChild("Fill")

	-- AIMED DOWN THE SIGHTS (cl_ads_crosshair): a small round dot, and four
	-- tiny ticks round it that open with the spread -- moving, jumping.
	adsDot = makeBar(gui, "AdsDot")
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = adsDot
	adsDot.Visible = false
	for _, name in ipairs({ "AdsTop", "AdsBottom", "AdsLeft", "AdsRight" }) do
		local tick = makeBar(gui, name)
		tick.Visible = false
		table.insert(adsTicks, tick)
	end
	
	
end

--=====================================================================
-- SPREAD -> PIXELS
--=====================================================================

-- Roblox FieldOfView is the VERTICAL fov in degrees. A cone half-angle theta
-- lands at this many pixels from the centre:
local function degreesToPixels(deg)
	local viewport = cam.ViewportSize
	local halfFov = math.rad(cam.FieldOfView) / 2
	if halfFov <= 0 then return 0 end
	return (viewport.Y / 2) * math.tan(math.rad(deg)) / math.tan(halfFov)
end

--=====================================================================
-- PUBLIC
--=====================================================================

-- THE HIT MARKER: an X of four ticks round the crosshair, and it moves.
-- Each hit snaps it in from further out -- bigger the more the hit did, and
-- bigger again for hits in a run -- tilted a touch, and it fades. White a
-- hit, gold a headshot, red, bigger and turning a little a kill, green a
-- heal (a healer's bolt mending an ally).
local HIT_POP = 0.07   -- seconds it takes to snap in

local function hitColourOf(kind)
	if kind == "heal" then return Color3.fromRGB(110, 235, 130) end
	if kind == "kill" then return Config.cl_crosshairKillColor or Color3.fromRGB(255, 60, 60) end
	if kind == "head" then return Config.cl_crosshairHeadColor or Color3.fromRGB(255, 190, 60) end
	return Config.cl_crosshairHitColor or Color3.new(1, 1, 1)
end

local function drawHitMarker(cx, cy)
	if not hitGui then return end
	if not hit or Config.cl_crosshairHitMarker == false or not State.playerBody or State.menuOpen then
		hitGui.Enabled = false
		return
	end
	local age = os.clock() - hit.at
	if age >= hit.life then
		hit = nil
		hitGui.Enabled = false
		return
	end
	hitGui.Enabled = true
	local size = math.max(tonumber(Config.cl_crosshairHitSize) or 1, 0.3) * hit.strength
	local pop = 1 - math.clamp(age / HIT_POP, 0, 1)
	pop = pop * pop                                   -- in fast, settling
	local kill = hit.kind == "kill"
	local inner = (6 + 11 * pop) * size               -- from further out, in
	local length = (7 + 5 * pop) * size * (kill and 1.3 or 1)
	local thickness = math.max(1.6 * size + (kill and 0.9 or 0), 1)
	-- Solid, then fading over the last 60% of its life.
	local fade = math.clamp((hit.life - age) / (hit.life * 0.6), 0, 1)
	local colour = hitColourOf(hit.kind)
	local spin = kill and (age / hit.life) * 14 or 0
	for i, bar in ipairs(hitBars) do
		local angle = math.rad(45 + 90 * (i - 1) + hit.tilt + spin)
		local d = inner + length / 2
		bar.Position = UDim2.fromOffset(cx + math.cos(angle) * d, cy + math.sin(angle) * d)
		bar.Size = UDim2.fromOffset(length, thickness)
		bar.Rotation = math.deg(angle)
		bar.BackgroundColor3 = colour
		bar.BackgroundTransparency = 1 - fade
		bar.Outline.Transparency = 1 - fade * 0.85
		bar.Outline.Thickness = 1
	end
end

hideAds = function()
	if adsDot then adsDot.Visible = false end
	for _, tick in ipairs(adsTicks) do tick.Visible = false end
end

-- AIMED DOWN THE SIGHTS: the small reticle, `shown` (0..1) of the way in.
-- "dot": the dot, and ticks that open only when the spread does (moving,
-- jumping); "cross": the ticks always; "off": nothing.
local function drawAds(cx, cy, shown, deltaTime)
	local style = tostring(Config.cl_ads_crosshair or "dot")
	if style == "off" or shown <= 0 or not adsDot then
		hideAds()
		return
	end
	local colour = Config.cl_crosshaircolor or Color3.new(1, 1, 1)
	local alpha = 1 - (Config.cl_crosshairalpha or 1) * shown
	local outline = 1 - shown
	local px, py = math.floor(cx), math.floor(cy)
	adsDot.AnchorPoint = Vector2.new(0.5, 0.5)
	adsDot.Position = UDim2.fromOffset(px + 0.5, py + 0.5)
	adsDot.Size = UDim2.fromOffset(4, 4)
	adsDot.BackgroundColor3 = colour
	adsDot.BackgroundTransparency = alpha
	adsDot.Outline.Transparency = outline
	adsDot.Outline.Thickness = 1
	adsDot.Visible = true

	local spreadPx = degreesToPixels(State.spreadDegrees or 0)
	local rate = (spreadPx > adsSpread) and 30 or 10
	adsSpread += (spreadPx - adsSpread) * (1 - math.exp(-rate * deltaTime))
	local tickShown = shown
	if style ~= "cross" then tickShown = shown * math.clamp((adsSpread - 1.5) / 4, 0, 1) end
	if tickShown <= 0.01 then
		for _, tick in ipairs(adsTicks) do tick.Visible = false end
		return
	end
	local gap = 5 + adsSpread
	local len = 4
	local specs = {
		{ 0, -(gap + len / 2), 1, len }, { 0, gap + len / 2, 1, len },
		{ -(gap + len / 2), 0, len, 1 }, { gap + len / 2, 0, len, 1 },
	}
	for i, tick in ipairs(adsTicks) do
		local sp = specs[i]
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.fromOffset(px + 0.5 + sp[1], py + 0.5 + sp[2])
		tick.Size = UDim2.fromOffset(sp[3], sp[4])
		tick.BackgroundColor3 = colour
		tick.BackgroundTransparency = 1 - (Config.cl_crosshairalpha or 1) * tickShown
		tick.Outline.Transparency = 1 - tickShown
		tick.Outline.Thickness = 1
		tick.Visible = true
	end
end
-- A confirmed hit (Bullets, from the server): { killed, headshot, damage,
-- healed } -- or just `healed`, as it used to be called.
function Crosshair.HitMarker(info)
	if Config.cl_crosshairHitMarker == false then return end
	if type(info) ~= "table" then info = { healed = info == true } end
	local now = os.clock()
	local kind = info.healed and "heal" or (info.killed and "kill") or (info.headshot and "head") or "hit"
	-- A kill still showing is not turned back into a hit by the next round.
	if hit and hit.kind == "kill" and kind ~= "kill" and now - hit.at < hit.life * 0.5 then kind = "kill" end
	local damage = tonumber(info.damage)
	local strength = damage and math.clamp(0.6 + damage / 120, 0.65, 1.4) or 0.85
	if kind == "kill" then strength = math.max(strength, 1.25) end
	if kind == "head" then strength = math.max(strength, 1.05) end
	-- IN A RUN (another within a moment): each punches a little harder.
	local run = (hit and now - hit.at < 0.35) and math.min((hit.run or 0) + 1, 4) or 0
	local base = math.max(tonumber(Config.cl_crosshairHitTime) or 0.3, 0.05)
	hit = {
		at = now,
		life = base * (kind == "kill" and 1.8 or 1),
		strength = strength * (1 + run * 0.08),
		kind = kind,
		tilt = (math.random() - 0.5) * 10,
		run = run,
	}
end

--=====================================================================
-- UPDATE
--=====================================================================

-- WHERE THE BARS GO, as offsets from the centre, for one set of numbers.
--
-- Pulled out of Update so the settings menu's preview can call it. A preview
-- that re-derived this geometry would be a second implementation of it, and
-- the whole value of a preview is that it shows you what you are about to
-- get -- which it stops doing the first time the two drift apart.
--
-- Deliberately takes the numbers rather than reading the cvars: the preview
-- needs to draw a value the player is dragging toward, not the one currently
-- committed.
--
-- WHOLE PIXELS, MIRRORED. Each bar comes back as { name, dx, dy, w, h }: its
-- TOP-LEFT corner as an offset from the centre pixel, for AnchorPoint 0, 0.
-- Everything is laid out round one centre square the thickness wide, so
-- opposite arms are exact mirror images. The bars used to be centred
-- (AnchorPoint 0.5) at gap + length / 2: with an odd length -- 7 -- every
-- edge fell on a half pixel, and Roblox rounded each one its own way, so one
-- arm of each pair sat a pixel nearer the middle than its opposite.
--
-- `gap` is measured from the centre line, as before: an arm's inner edge is
-- that far from the middle, rounded to the pixel.
function Crosshair.Layout(gap, length, thickness, wantDot)
	local t = math.max(math.floor((tonumber(thickness) or 2) + 0.5), 1)
	local l = math.max(math.floor((tonumber(length) or 7) + 0.5), 0)
	local g = math.max(math.floor((tonumber(gap) or 0) - t / 2 + 0.5), 0)
	local c = -math.floor(t / 2)   -- the centre square's top-left

	local bars = {
		{ name = "top",    dx = c,         dy = c - g - l, w = t, h = l },
		{ name = "bottom", dx = c,         dy = c + t + g, w = t, h = l },
		{ name = "left",   dx = c - g - l, dy = c,         w = l, h = t },
		{ name = "right",  dx = c + t + g, dy = c,         w = l, h = t },
	}

	if wantDot then
		table.insert(bars, { name = "dot", dx = c, dy = c, w = t, h = t })
	end

	return bars
end

function Crosshair.Update(deltaTime)
	if not gui then return end

	-- The hit marker first, whatever the crosshair does (hidden, scoped, off):
	-- round the middle, or where the third-person crosshair last was.
	do
		local view = cam.ViewportSize
		local hx, hy = view.X / 2, view.Y / 2
		if State.isThirdPerson and thirdAt then hx, hy = thirdAt.X, thirdAt.Y end
		drawHitMarker(hx, hy)
	end

	-- The crosshair belongs to a weapon. In a car there is nothing to aim,
	-- and a dot pinned to the middle of the screen while you are looking
	-- through a corner is something in the way -- so it is off by default and
	-- cl_vehicle_crosshair brings it back for anyone shooting out of a window.
	local visible = not hiddenNow()
	gui.Enabled = visible
	if not visible then
		thirdAt, thirdScale = nil, nil
		State.thirdAimHidden = false
		fresh = true
		return
	end

	local viewport = cam.ViewportSize
	local cx, cy = viewport.X / 2, viewport.Y / 2

	-- LOOKING THROUGH A SCOPE (Player/Scope): it has its own cross, so none
	-- of ours -- but a charge weapon's charge and the rogue's stealth bars
	-- stay, under the middle, over the scope's picture (DisplayOrder 50 >
	-- the scope's 45).
	-- Faded out as the scope comes in (State.scopeFade), not cut: gone
	-- once it is all the way.
	local scopeFade = math.clamp(tonumber(State.scopeFade) or 0, 0, 1)
	-- Aimed down the sights (not a scope): a small reticle of its own fades
	-- in as the crosshair fades out, and hits still show.
	local aimed = State.adsSpec ~= nil and scopeFade > 0
	if scopeFade >= 0.999 then
		for _, f in ipairs({ top, bottom, left, right, dot }) do
			f.Visible = false
		end
		thirdAt, thirdScale = nil, nil
		State.thirdAimHidden = false
		updateCharge(cx, cy)
		updateStealth(cx, cy)
		if aimed then
			drawAds(cx, cy, scopeFade, deltaTime)
		else
			hideAds()
		end
		return
	end

	-- THIRD PERSON: drawn where the shot would land, eased so the trace
	-- crossing an edge does not flick it across the screen.
	local thirdSpreadPx = nil
	local scale = 1   -- the third-person crosshair's size by distance
	if State.isThirdPerson then
		local point, spreadPx, depth = thirdPersonPoint(State.spreadDegrees)
		thirdSpreadPx = spreadPx
		if not point then
			gui.Enabled = false
			return
		end
		local ease = 1 - math.exp(-30 * deltaTime)
		thirdAt = thirdAt and thirdAt:Lerp(point, ease) or point
		cx, cy = thirdAt.X, thirdAt.Y
		local want = thirdScaleFor(depth)
		thirdScale = thirdScale and (thirdScale + (want - thirdScale) * ease) or want
		scale = thirdScale
	else
		thirdAt, thirdScale = nil, nil
		State.thirdAimHidden = false
	end

	-- NOTHING TO AIM: empty hands, a blade, a bandage (GlacierModules/
	-- CrosshairFor), or SPRINTING with no firing from a sprint
	-- (wp_noFireWhileSprinting). The crosshair fades out, and back in with a
	-- gun in your hands. Only the crosshair: the charge and stealth bars
	-- (a rogue's, who carries a blade) stay.
	-- (Nor over the cursor, which is what aims with the camera loose: Player/FreeLook.)
	local aims = CrosshairFor.Held(State.currentWeaponStats, State.throwBusy) and not FreeLook.Cursor()
	local away = (not aims or (State.isSprinting and Config.wp_noFireWhileSprinting ~= false)) and 1 or 0
	awayFade = fresh and away or awayFade + (away - awayFade) * (1 - math.exp(-12 * deltaTime))
	fresh = false
	if not aims then State.thirdAimHidden = false end   -- (your body need not fade to show it)

	-- Scaled in third person (thirdScaleFor). Not the spread: that part of
	-- the gap is already measured on screen at the point's distance.
	local thickness = math.max((Config.cl_crosshairthickness or 2) * scale, 1)
	local length    = (Config.cl_crosshairsize or 7) * scale
	local baseGap   = (Config.cl_crosshairgap or 4) * scale
	local colour    = Config.cl_crosshaircolor or Color3.new(1, 1, 1)
	local alpha     = 1 - (Config.cl_crosshairalpha or 1) * (1 - awayFade) * (1 - scopeFade)

	-- ---- gap ----
	local gap = baseGap

	if Config.cl_dynamiccrosshair ~= false then
		-- State.spreadDegrees is the current cone half-angle, maintained by
		-- Weapons. Projecting it means the gap grows exactly as fast as the
		-- weapon actually loses accuracy.
		local spreadPx = thirdSpreadPx or degreesToPixels(State.spreadDegrees or 0)
		gap = baseGap + spreadPx

		-- Smooth so single shots read as a pulse rather than a flicker. CS 1.6
		-- snaps outward and eases back; matching that reads better than
		-- symmetric smoothing.
		local rate = (gap > smoothedGap) and 40 or 12
		smoothedGap = smoothedGap + (gap - smoothedGap) * (1 - math.exp(-rate * deltaTime))
		gap = smoothedGap
	else
		smoothedGap = baseGap
	end

	gap = math.clamp(gap, 0, viewport.Y * 0.45)

	updateCharge(cx, cy)
	updateStealth(cx, cy)

	-- ---- bars ----
	local outlineThickness = Config.cl_crosshair_drawoutline and 1 or 0

	-- The centre PIXEL: the layout is whole pixels from here.
	local px, py = math.floor(cx), math.floor(cy)
	local function place(bar, spec)
		bar.AnchorPoint = Vector2.zero
		bar.Position = UDim2.fromOffset(px + spec.dx, py + spec.dy)
		bar.Size = UDim2.fromOffset(spec.w, spec.h)
		bar.BackgroundColor3 = colour
		bar.BackgroundTransparency = alpha
		bar.Outline.Thickness = outlineThickness
		bar.Outline.Transparency = 1 - (1 - awayFade) * (1 - scopeFade)
		bar.Visible = awayFade < 0.995
	end

	local bars = { top = top, bottom = bottom, left = left, right = right, dot = dot }
	dot.Visible = false

	for _, spec in ipairs(Crosshair.Layout(gap, length, thickness, Config.cl_crosshairdot)) do
		place(bars[spec.name], spec)
	end

	if aimed and not State.isThirdPerson then
		drawAds(math.floor(viewport.X / 2), math.floor(viewport.Y / 2), scopeFade, deltaTime)
	else
		hideAds()
	end
end

return Crosshair