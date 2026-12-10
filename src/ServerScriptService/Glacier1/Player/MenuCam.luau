-- ModuleScript: Player/MenuCam
--
-- THE MENU'S CAMERA. While the main menu (PlayerGui.menu) is open the game
-- behind it is blurred, and the camera leaves your eyes and circles slowly
-- around you -- a cinematic shot of the world you are in, instead of a dark
-- panel over a frozen first-person view.
--
--   cl_menu_cinematic        on (default) / off: the circling camera
--   cl_menu_cinematic_speed  degrees a second it travels round (5)
--   cl_menu_cinematic_dist   studs from what it circles (9, times your size)
--   cl_menu_blur             how blurred the game is behind the menu (16; 0 off)
--
-- WHAT IT CIRCLES, first that applies:
--   1. you, while you are alive;
--   2. a part tagged MenuCamera on the map (its MenuRadius, MenuHeight and
--      MenuSpeed attributes, when given, beat the settings above) -- the
--      shot a map maker picks for the join screen;
--   3. whoever you are spectating;
--   4. a spawn point;
--   5. nothing: the camera stays where it is and turns slowly on the spot.
--
-- HOW IT TAKES THE CAMERA. Visuals and Spectate place the camera every frame
-- and neither reads back where it was, so this runs LAST in the frame and
-- moves it on from there: the shot is a blend from the game's camera to the
-- circling one, eased in over about a second as the menu opens and back out
-- quickly as it closes -- so closing the menu settles into your eyes rather
-- than cutting. Restore() at the top of the next frame puts the game's own
-- camera back before anything else reads it (Spectate lerps from it,
-- Interact aims along it).
--
-- WHILE IT HOLDS THE SHOT (State.menuShot) your whole body is drawn, solid,
-- and the first-person weapon is moved out of the way -- not destroyed, so
-- closing the menu does not play its draw again.
--
-- REAL TIME, like every other part of the interface: host_timescale slows
-- the world behind the menu, not the menu.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local State = require(script.Parent.State)
local Spectate = require(script.Parent.Spectate)

local MenuCam = {}

local plr = Players.LocalPlayer

local EASE_IN = 1.2       -- seconds to settle into the shot as the menu opens
local EASE_OUT = 0.35     -- seconds back to your eyes as it closes
local CAM_RADIUS = 0.6    -- the ball swept out to keep the camera out of walls
local SHOT_FOV = 55       -- a touch narrower than play: reads as a lens

local menuGui = nil
local blur = nil
local blend = 0           -- 0 the game's camera, 1 the shot
local angle = nil         -- where round the focus the camera is (radians)
local shownDist = nil     -- the distance after walls, smoothed outward
local startedAt = 0
local saved = nil         -- { cframe, fov } the game's camera, while overridden

local function smooth(t)
	return t * t * (3 - 2 * t)
end

local function findMenu()
	if menuGui and menuGui.Parent then return menuGui end
	local gui = plr:FindFirstChildOfClass("PlayerGui")
	local menu = gui and gui:FindFirstChild("menu")
	menuGui = (menu and menu:IsA("ScreenGui")) and menu or nil
	return menuGui
end

local function menuOpen()
	local menu = findMenu()
	return menu ~= nil and menu.Enabled
end

local function blurAmount()
	return math.clamp(tonumber(Config.cl_menu_blur) or 0, 0, 56)
end

local function ensureBlur(camera)
	if blur and blur.Parent == camera then return blur end
	if blur then blur:Destroy() end
	-- Under the camera, not Lighting: only this client draws it, and nothing
	-- that resets the Lighting (regions, presets) can take it away.
	blur = Instance.new("BlurEffect")
	blur.Name = "GlacierMenuBlur"
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = camera
	return blur
end

--=====================================================================
-- WHAT TO CIRCLE
--=====================================================================

local function firstTagged(tag)
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(workspace) then return inst end
	end
	return nil
end

local function spawnPoint()
	local any = firstTagged("spawn_any")
	if any then return any end
	for _, tag in ipairs(CollectionService:GetAllTags()) do
		if tag:sub(1, 6) == "spawn_" then
			local part = firstTagged(tag)
			if part then return part end
		end
	end
	return nil
end

local function headOf(model)
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then return head.Position end
	local ok, pivot = pcall(model.GetPivot, model)
	return ok and pivot.Position + Vector3.new(0, 1.5, 0) or nil
end

-- { at = Vector3, dist = studs, height = studs, speed = deg/s, ignore = {...} }
-- or nil for "turn on the spot".
local function focus(camera)
	local dist = math.max(tonumber(Config.cl_menu_cinematic_dist) or 9, 2)
	local speed = tonumber(Config.cl_menu_cinematic_speed) or 5

	local puppet = State.playerBody and State.playerPuppet
	if puppet and puppet.Parent then
		local scaleValue = puppet:FindFirstChild("BodyScale")
		local scale = (scaleValue and scaleValue:IsA("NumberValue")) and scaleValue.Value or 1
		local at = headOf(puppet)
		if at then
			return { at = at - Vector3.new(0, 0.4 * scale, 0), dist = dist * scale,
				height = 1.6 * scale, speed = speed, ignore = { puppet, State.playerBody } }
		end
	end

	local marker = firstTagged("MenuCamera")
	if marker then
		marker.LocalTransparencyModifier = 1
		return {
			at = marker.Position,
			dist = tonumber(marker:GetAttribute("MenuRadius")) or dist * 1.6,
			height = tonumber(marker:GetAttribute("MenuHeight")) or 3,
			speed = tonumber(marker:GetAttribute("MenuSpeed")) or speed,
			ignore = { marker },
		}
	end

	local target = Spectate.active and Spectate.target
	local theirs = target and workspace:FindFirstChild(target.UserId .. "RawBody")
	theirs = theirs and theirs:FindFirstChild("Puppet") or nil
	if theirs then
		local at = headOf(theirs)
		if at then
			return { at = at - Vector3.new(0, 0.4, 0), dist = dist, height = 1.6, speed = speed,
				ignore = { theirs, theirs.Parent } }
		end
	end

	local spawn = spawnPoint()
	if spawn then
		return { at = spawn.Position + Vector3.new(0, 3, 0), dist = dist * 1.6, height = 3,
			speed = speed, ignore = { spawn } }
	end
	return nil
end

--=====================================================================
-- THE SHOT
--=====================================================================

local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude
castParams.IgnoreWater = true

-- How far out the camera can go before something solid is in the way.
-- Bodies, effects, glass you see through and anything you walk through are
-- no wall (they are skipped and the sweep tried again).
local function clearDistance(from, dir, length, ignore)
	local list = { workspace.CurrentCamera }
	for _, inst in ipairs(ignore) do table.insert(list, inst) end
	for _, p in ipairs(Players:GetPlayers()) do
		local raw = workspace:FindFirstChild(p.UserId .. "RawBody")
		if raw then table.insert(list, raw) end
	end
	local fx = workspace:FindFirstChild("BulletFX")
	if fx then table.insert(list, fx) end
	for _ = 1, 6 do
		castParams.FilterDescendantsInstances = list
		local hit = workspace:Spherecast(from, CAM_RADIUS, dir * length, castParams)
		if not hit then return length end
		local part = hit.Instance
		if part:IsA("BasePart") and (not part.CanCollide or part.Transparency >= 0.9) then
			table.insert(list, part)
		else
			return math.max(hit.Distance, 0.5)
		end
	end
	return length
end

local function shot(camera, dt, gameCF)
	local f = focus(camera)
	local t = os.clock() - startedAt

	if not f then
		-- Nothing to circle: hold where the game's camera is and turn on the
		-- spot, slowly, a few degrees down.
		angle = (angle or 0) + math.rad(tonumber(Config.cl_menu_cinematic_speed) or 5) * 0.6 * dt
		return CFrame.new(gameCF.Position) * CFrame.Angles(0, angle, 0) * CFrame.Angles(math.rad(-8), 0, 0)
	end

	if not angle then
		-- Start behind whatever is circled, on the side the game's camera
		-- looks from, so the shot opens over the shoulder instead of spinning
		-- round to it.
		local from = gameCF.Position - f.at
		local flat = Vector3.new(from.X, 0, from.Z)
		if flat.Magnitude < 1 then
			local look = gameCF.LookVector
			flat = -Vector3.new(look.X, 0, look.Z)
		end
		if flat.Magnitude < 1e-3 then flat = Vector3.new(0, 0, 1) end
		angle = math.atan2(flat.X, flat.Z)
	end
	angle += math.rad(f.speed) * dt

	-- A slow rise and fall as it goes round, so the shot never sits still.
	local height = f.height * (0.75 + 0.5 * math.sin(t * 0.15))
	local out = Vector3.new(math.sin(angle), 0, math.cos(angle)) * f.dist + Vector3.new(0, height, 0)
	local length = out.Magnitude
	local dir = out / length

	local allowed = length
	if Config.cl_thirdperson_collide ~= false then
		allowed = clearDistance(f.at, dir, length, f.ignore)
	end
	-- In at once (never a wall seen from inside), back out smoothly.
	if not shownDist or allowed < shownDist then
		shownDist = allowed
	else
		shownDist += (allowed - shownDist) * (1 - math.exp(-2 * dt))
	end

	local pos = f.at + dir * shownDist
	return CFrame.lookAt(pos, f.at)
end

--=====================================================================
-- EVERY FRAME
--=====================================================================

-- Top of the frame: the game's own camera back, before anything reads it.
function MenuCam.Restore()
	if not saved then return end
	local camera = workspace.CurrentCamera
	if camera then
		camera.CFrame = saved.cframe
		camera.FieldOfView = saved.fov
	end
	saved = nil
end

-- Last in the frame, once the game has placed the camera. Real seconds.
function MenuCam.Update(dt)
	local camera = workspace.CurrentCamera
	if not camera then return end

	local open = menuOpen()
	local cinematic = open and Config.cl_menu_cinematic ~= false
	local blurTo = open and blurAmount() or 0

	-- Blend toward the shot while the menu is open, back while it is shut.
	local target = cinematic and 1 or 0
	if blend < target then
		if blend == 0 then
			startedAt = os.clock()
			angle, shownDist = nil, nil
		end
		blend = math.min(target, blend + dt / EASE_IN)
	elseif blend > target then
		blend = math.max(target, blend - dt / EASE_OUT)
	end

	-- The blur fades on its own, so it works with the circling camera off.
	local b = ensureBlur(camera)
	local size = b.Size + (blurTo - b.Size) * (1 - math.exp(-8 * dt))
	if math.abs(size - blurTo) < 0.05 then size = blurTo end
	b.Size = size
	b.Enabled = size > 0.05

	if blend <= 0 then
		State.menuShot = false
		angle, shownDist = nil, nil
		return
	end

	local gameCF = camera.CFrame
	local fov = camera.FieldOfView
	local ok, goal = pcall(shot, camera, dt, gameCF)
	if not ok then
		warn("[MenuCam] " .. tostring(goal))
		blend = 0
		State.menuShot = false
		return
	end

	local k = smooth(blend)
	saved = { cframe = gameCF, fov = fov }
	camera.CFrame = gameCF:Lerp(goal, k)
	camera.FieldOfView = fov + (SHOT_FOV - fov) * k
	-- The body is drawn whole once the camera is far enough out to see it.
	State.menuShot = k > 0.05
end

-- Whether the shot holds the screen (for Hud and anything else that asks).
function MenuCam.Active()
	return blend > 0
end

return MenuCam
