-- ModuleScript: AimAssist
-- Parent: Player
--
-- HELP FOR A THUMBSTICK, and only for one: nothing here runs unless the
-- controller is what you last touched (Gamepad.UsingPad), so a mouse never
-- gets it. A server turns it off for everyone with sv_aimassist 0.
--
-- Two parts, the ones console shooters settled on:
--
--   SLOWDOWN   while the crosshair is on or near a target the look stick
--              turns slower (joy_aimassist_slowdown), so the small
--              correction that lands on a head does not fly past it.
--
--   TRACKING   while you are steering -- the look stick or the move stick
--              in use -- the view follows a part of the way
--              (joy_aimassist_strength) as the target moves across it,
--              including the drift your own strafing causes. Standing still
--              with your thumbs off the sticks it does nothing: it helps a
--              player aim, it does not aim for them.
--
-- And one, off by default, that some like and some call cheating:
--
--   SNAP       pressing aim (+attack2) with a target close to the crosshair
--              turns onto it over a fraction of a second (joy_aimassist_snap).
--
-- WHAT COUNTS AS A TARGET: another player who is alive and not on your team,
-- a TrainingDummy, and anything tagged AimAssistTarget (a pack's bots). Only
-- in sight: a wall between you is no help to anyone. The point aimed for is
-- the chest.
--
-- Client-side only, and that is fine: it moves the same view angles the
-- mouse does, which are what the server already accepts.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Recoil = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Recoil"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local State = require(script.Parent.State)
local Gamepad = require(script.Parent.Gamepad)
local Touch = require(script.Parent.Touch)

local AimAssist = {}

local TAGS = { "TrainingDummy", "AimAssistTarget" }
local OUTER_R = 4.5     -- studs either side of the chest where help starts
local INNER_R = 1.6     -- studs: "on" the target, full slowdown
local MIN_CONE, MAX_CONE = 2, 12   -- degrees, so far and near stay sane
local MAX_STEP = 6      -- degrees per frame tracking may add; a teleport is not a target moving

local plr = Players.LocalPlayer

local candidates = {}
local candidatesAt = -math.huge
local track = nil        -- { root, yaw, pitch } of last frame's target
local slowShown = 1
local snapFor, snapRoot = 0, nil
local aimWasDown = false

AimAssist.target = nil   -- the model being helped onto, for anyone curious

local function teammates(a, b)
	if not a or not b then return false end
	if a.Neutral or b.Neutral then return false end
	return a.Team ~= nil and a.Team == b.Team
end

-- Who could be helped onto, rebuilt a few times a second.
local function candidateList()
	local now = os.clock()
	if now - candidatesAt < 0.25 then return candidates end
	candidatesAt = now
	table.clear(candidates)
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr and not teammates(plr, other) then
			local body = workspace:FindFirstChild(other.UserId .. "RawBody")
			local puppet = body and body:FindFirstChild("Puppet")
			if puppet then table.insert(candidates, { root = body, model = puppet }) end
		end
	end
	for _, tag in ipairs(TAGS) do
		for _, model in ipairs(CollectionService:GetTagged(tag)) do
			if model:IsA("Model") and model:IsDescendantOf(workspace) then
				table.insert(candidates, { root = model, model = model })
			end
		end
	end
	return candidates
end

local function chestOf(model)
	local part = model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso")
		or model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	return part and part:IsA("BasePart") and part or nil
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

local function inSight(eye, point, root)
	local ignore = {}
	-- Counted, not ipairs: ipairs stops at the first nil (no viewmodel).
	local list = table.pack(State.playerBody, State.playerPuppet, State.viewmodel,
		workspace.CurrentCamera, workspace:FindFirstChild("BulletFX"))
	for i = 1, list.n do
		if list[i] then table.insert(ignore, list[i]) end
	end
	losParams.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(eye, point - eye, losParams)
	-- The target's own hull counts as the target: a player's RawBody is the
	-- part their puppet hangs from.
	return hit == nil or hit.Instance == root or hit.Instance:IsDescendantOf(root)
end

local function wrap(deg)
	return (deg + 180) % 360 - 180
end

-- The direction from the eye to a point as view angles, the way cameraX and
-- cameraY measure them.
local function anglesTo(v)
	local flat = math.sqrt(v.X * v.X + v.Z * v.Z)
	return math.deg(math.atan2(-v.X, -v.Z)), math.deg(math.atan2(v.Y, flat))
end

local function eyePosition()
	local body = State.playerBody
	if not body then return nil end
	local base = (State.curBodyPos and State.prevBodyPos)
		and State.prevBodyPos:Lerp(State.curBodyPos, State.tickAlpha or 1)
		or body.Position
	return base + Vector3.new(0, State.eyeHeight or State.currentCamHeight or 0, 0)
end

local function active()
	return Config.sv_aimassist ~= false
		and Config.joy_aimassist ~= false
		and (Gamepad.UsingPad() or (Touch.InUse() and Config.cl_touch_aimassist ~= false))
		and State.playerBody ~= nil
		and State.currentWeaponStats ~= nil
		and not State.inVehicle
end

-- The best target in the cone, or nil: { root, angle, outer, inner, yaw, pitch }.
local function pick(eye, look)
	local range = math.max(tonumber(Config.sv_aimassist_range) or 300, 0)
	local found = {}
	for _, c in ipairs(candidateList()) do
		if c.root.Parent and Glacier.Alive(c.root) then
			local chest = chestOf(c.model)
			if chest then
				local point = chest.Position
				local to = point - eye
				local dist = to.Magnitude
				if dist > 1 and dist <= range then
					local angle = math.deg(math.acos(math.clamp(look:Dot(to / dist), -1, 1)))
					local outer = math.clamp(math.deg(math.atan(OUTER_R / dist)), MIN_CONE, MAX_CONE)
					-- The snap reaches a little wider than the rest.
					local reach = outer * ((Config.joy_aimassist_snap == true) and 1.5 or 1)
					if angle < reach then
						table.insert(found, {
							root = c.root, model = c.model, point = point,
							angle = angle, outer = outer,
							inner = math.min(math.deg(math.atan(INNER_R / dist)), outer * 0.9),
							score = angle / outer,
						})
					end
				end
			end
		end
	end
	table.sort(found, function(a, b) return a.score < b.score end)
	-- Nearest the crosshair first; only the first few are worth a ray.
	for i = 1, math.min(#found, 3) do
		local f = found[i]
		if inSight(eye, f.point, f.root) then
			f.yaw, f.pitch = anglesTo(f.point - eye)
			return f
		end
	end
	return nil
end

-- Once a frame, before the look stick is applied. Applies the tracking and
-- the snap to the view, and returns the slowdown for the stick (1 = none).
function AimAssist.Update(dt)
	local slowTarget = 1
	local target = nil

	if active() then
		local eye = eyePosition()
		if eye then
			local look = Recoil.aimCFrame(eye, State.cameraX or 0, State.cameraY or 0, Vector2.zero).LookVector
			target = pick(eye, look)
		end
	end

	-- SNAP, on the press of aim.
	local aimDown = State.trigger2Down == true
	if aimDown and not aimWasDown and target and Config.joy_aimassist_snap == true then
		snapFor, snapRoot = 0.18, target.root
	end
	aimWasDown = aimDown

	if target then
		local engaged = Gamepad.LookAmount() > 0
			or (State.wishDir or Vector3.zero).Magnitude > 0.1

		if snapFor > 0 and snapRoot == target.root then
			snapFor -= dt
			local k = 1 - math.exp(-24 * dt)
			State.cameraX = (State.cameraX or 0) + wrap(target.yaw - (State.cameraX or 0)) * k
			State.cameraY = math.clamp((State.cameraY or 0) + (target.pitch - (State.cameraY or 0)) * k, -89, 89)
		elseif target.angle <= target.outer then
			snapFor = 0
			-- TRACKING: follow a share of how far the target moved across the
			-- view since last frame, strongest dead on and fading to nothing
			-- at the cone's edge.
			if engaged and track and track.root == target.root then
				local strength = math.clamp(tonumber(Config.joy_aimassist_strength) or 0.5, 0, 1)
				local falloff = 1 - (target.angle / target.outer) ^ 2
				local k = strength * falloff
				local dyaw = math.clamp(wrap(target.yaw - track.yaw), -MAX_STEP, MAX_STEP)
				local dpitch = math.clamp(target.pitch - track.pitch, -MAX_STEP, MAX_STEP)
				State.cameraX = (State.cameraX or 0) + dyaw * k
				State.cameraY = math.clamp((State.cameraY or 0) + dpitch * k, -89, 89)
			end

			-- SLOWDOWN: full on the body, fading out to the cone's edge.
			local near = 1
			if target.angle > target.inner then
				near = math.clamp(1 - (target.angle - target.inner)
					/ math.max(target.outer - target.inner, 1e-3), 0, 1)
			end
			slowTarget = 1 - math.clamp(tonumber(Config.joy_aimassist_slowdown) or 0.4, 0, 0.9) * near
		end
		track = { root = target.root, yaw = target.yaw, pitch = target.pitch }
	else
		track = nil
		snapFor = 0
	end

	AimAssist.target = target and target.model or nil
	slowShown += (slowTarget - slowShown) * (1 - math.exp(-14 * dt))
	return slowShown
end

return AimAssist
