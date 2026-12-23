-- ModuleScript: Player/MenuCam
--
-- THE MENU'S CAMERA. While the main menu (PlayerGui.menu) is open the game
-- behind it is blurred, and the camera leaves your eyes and circles slowly
-- around you -- a cinematic shot of the world you are in, instead of a dark
-- panel over a frozen first-person view.
--
--   cl_menu_cinematic        on (default) / off: the circling camera
--   cl_menu_cinematic_speed  degrees a second it travels round (5)
--   cl_menu_cinematic_dist   the farthest out it goes, in studs (35)
--   cl_menu_blur             how blurred the game is behind the menu (16; 0 off)
--
-- WHAT IT CIRCLES, first that applies:
--   1. you, while you are alive;
--   2. where you fell, once you are dead (or never came back): your body as
--      it lies (its ragdoll: Player/Ragdoll), then the spot when that is
--      gone -- the join screen after a death shows the death;
--   3. a part tagged MenuCamera on the map (its MenuRadius, MenuHeight and
--      MenuSpeed attributes, when given, beat the settings above) -- the
--      shot a map maker picks for the join screen;
--   4. whoever you are spectating;
--   5. a spawn point;
--   6. nothing: the camera stays where it is and turns slowly on the spot.
--
-- SELECT A CLASS (Player/ClassMenu), with no menu under it, has the same shot
-- behind it.
--
-- HOW FAR OUT: as far as the place allows. Twice a second it measures the
-- room round what it circles -- a ring of sweeps out to the walls, and one
-- up to the ceiling -- and goes round most of the way to the walls, up to
-- cl_menu_cinematic_dist (35 studs): close in a cupboard, wide in a hall,
-- all the way out in the open. It rides lower under a low ceiling, and a
-- wall in the way still pulls it in at once.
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

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local State = require(script.Parent.State)
local Spectate = require(script.Parent.Spectate)
local Ragdoll = require(script.Parent.Ragdoll)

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
local lastSelf = nil      -- { puppet, at }: your body while alive, and where its head was -- every frame
local focusShown = nil    -- what the shot looks at, eased toward its focus

-- The room round what is circled: measured, then eased toward.
local ROOM_DIRS = 12
local ROOM_EVERY = 0.5    -- seconds between measurements
local ROOM_MIN = 4        -- studs: never closer than this
local ROOM_MAX = 35
local room = { key = nil, at = nil, radius = nil, ceiling = nil, measuredAt = -math.huge }
local radiusShown = nil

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
	return (menu ~= nil and menu.Enabled) or State.pickingClass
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

-- { at = Vector3, speed = deg/s, ignore = {...}, key = what it is, and,
-- when a map maker set them, radius and height } -- or nil for "turn on
-- the spot".
local function focus()
	local speed = tonumber(Config.cl_menu_cinematic_speed) or 5

	local puppet = State.playerBody and State.playerPuppet
	if puppet and puppet.Parent and lastSelf and lastSelf.puppet == puppet then
		return { at = lastSelf.at, speed = speed, ignore = { puppet, State.playerBody }, key = "self" }
	end

	-- Dead: where you fell. Your body while it lies there, then the spot.
	if lastSelf then
		local lying = Ragdoll.TorsoPosition(lastSelf.puppet)
		local at = lying and (lying + Vector3.new(0, 1, 0)) or lastSelf.at
		local ignore = {}
		if lastSelf.puppet.Parent then table.insert(ignore, lastSelf.puppet.Parent) end
		return { at = at, speed = speed, ignore = ignore, key = "fell" }
	end

	local marker = firstTagged("MenuCamera")
	if marker then
		marker.LocalTransparencyModifier = 1
		return {
			at = marker.Position,
			radius = tonumber(marker:GetAttribute("MenuRadius")),
			height = tonumber(marker:GetAttribute("MenuHeight")),
			speed = tonumber(marker:GetAttribute("MenuSpeed")) or speed,
			ignore = { marker }, key = marker,
		}
	end

	local target = Spectate.active and Spectate.target
	local theirs = target and (target:IsA("Player") and workspace:FindFirstChild(target.UserId .. "RawBody") or target)
	theirs = theirs and theirs:FindFirstChild("Puppet") or nil
	if theirs then
		local at = headOf(theirs)
		if at then
			return { at = at - Vector3.new(0, 0.4, 0), speed = speed, ignore = { theirs, theirs.Parent }, key = theirs }
		end
	end

	local spawn = spawnPoint()
	if spawn then
		return { at = spawn.Position + Vector3.new(0, 3, 0), speed = speed, ignore = { spawn }, key = spawn }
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
	local ragdolls = workspace:FindFirstChild("Ragdolls")
	if ragdolls then table.insert(list, ragdolls) end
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

local function farthest()
	return math.clamp(tonumber(Config.cl_menu_cinematic_dist) or ROOM_MAX, ROOM_MIN, ROOM_MAX)
end

-- How big the place round `at` is: the radius to go round at -- most of the
-- way to the walls, by the middle of a ring of sweeps (a corridor's far
-- ends do not count for more than its near sides) -- and the room up to
-- the ceiling.
local function measureRoom(at, ignore)
	local far = farthest()
	local d = {}
	for i = 1, ROOM_DIRS do
		local a = (i - 1) / ROOM_DIRS * math.pi * 2
		local dir = Vector3.new(math.sin(a), 0.2, math.cos(a)).Unit
		table.insert(d, clearDistance(at, dir, far + 2, ignore))
	end
	table.sort(d)
	local half = ROOM_DIRS / 2
	local middle = (d[half] + d[half + 1]) / 2
	local radius = math.clamp(middle * 0.75, ROOM_MIN, far)
	local ceiling = clearDistance(at, Vector3.yAxis, far, ignore)
	return radius, ceiling
end

local function shot(camera, dt, gameCF)
	local f = focus()
	local t = os.clock() - startedAt
	-- What it looks at moves smoothly from one thing to the next (you, then
	-- your body falling) -- never a jump, even for a frame.
	if f then
		if not focusShown then
			focusShown = f.at
		else
			focusShown = focusShown:Lerp(f.at, 1 - math.exp(-6 * dt))
		end
		f.at = focusShown
	end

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

	-- How far out, from the size of the room (re-measured twice a second,
	-- or at once when what is circled changes or moves off).
	local radius, ceiling = f.radius, nil
	if not radius then
		local clock = os.clock()
		if room.key ~= f.key or not room.at or (room.at - f.at).Magnitude > 4 or clock - room.measuredAt > ROOM_EVERY then
			room.radius, room.ceiling = measureRoom(f.at, f.ignore)
			room.key, room.at, room.measuredAt = f.key, f.at, clock
		end
		radius, ceiling = room.radius, room.ceiling
	end
	if not radiusShown then
		radiusShown = radius
	else
		radiusShown += (radius - radiusShown) * (1 - math.exp(-1.2 * dt))
	end

	-- Up a little with the distance, under the ceiling, and a slow rise
	-- and fall as it goes round so the shot never sits still.
	local base = f.height or math.clamp(radiusShown * 0.3, 0.8, math.max((ceiling or 20) - 1.2, 0.8))
	local height = base * (0.75 + 0.5 * math.sin(t * 0.15))
	local out = Vector3.new(math.sin(angle), 0, math.cos(angle)) * radiusShown + Vector3.new(0, height, 0)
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

-- Where you are, every frame you are alive -- not only while the menu is
-- open: the moment you die, the shot must already know where you fell.
-- Noted only from the frame your body is placed, after the frame that
-- puts it there.
local function noteSelf()
	local puppet = State.playerBody and State.playerPuppet
	if not (puppet and puppet.Parent and State.curBodyPos) then return end
	local at = headOf(puppet)
	if not at then return end
	local scaleValue = puppet:FindFirstChild("BodyScale")
	local scale = (scaleValue and scaleValue:IsA("NumberValue")) and scaleValue.Value or 1
	lastSelf = { puppet = puppet, at = at - Vector3.new(0, 0.4 * scale, 0) }
end

-- Last in the frame, once the game has placed the camera. Real seconds.
function MenuCam.Update(dt)
	local camera = workspace.CurrentCamera
	if not camera then return end
	noteSelf()

	local open = menuOpen()
	State.menuOpen = open
	local cinematic = open and Config.cl_menu_cinematic ~= false
	local blurTo = open and blurAmount() or 0

	-- Blend toward the shot while the menu is open, back while it is shut.
	local target = cinematic and 1 or 0
	if blend < target then
		if blend == 0 then
			startedAt = os.clock()
			angle, shownDist, radiusShown, focusShown = nil, nil, nil, nil
			room.key = nil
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
		angle, shownDist, radiusShown, focusShown = nil, nil, nil, nil
		room.key = nil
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
