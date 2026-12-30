-- ModuleScript: Spectate
-- Parent: CustomController (sibling of State / Input / Physics)
--
-- Owns the camera for as long as State.playerBody is nil. Modes mirror CS:GO
-- observer modes: in-eye, chase, roaming.
--
-- WHO: the other players, and any NPC a game mode marks as one of yours to
-- watch -- its puppet's Spectatable attribute true (Zombies' companion
-- soldiers), named by its SpectateName. A target is a Player or an NPC's
-- body Model.
--
-- WHO GOT YOU, and nobody else, where the game mode says so on the server: the
-- player attribute SpectateOnly, a player's UserId or an NPC's SpectateId (an
-- attribute of its puppet, the same for each body it has). Their eyes from a
-- second after you fell; the view stays where it was once they are dead, and
-- goes back to them if they are up again. 0: nobody, only your own body.
--
-- Controls while spectating:
--   Mouse1 / Mouse2  next / previous target (a tap: next, on the left previous)
--   Space            cycle mode
--   WASD + Space/Ctrl  freecam move (LeftShift fast, LeftAlt slow)
--   Wheel            freecam speed

local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local UpsideDown = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local Emblems = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Emblems"))
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local ButtonIcons = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))
local Press = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Press"))
local R15Skin = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("R15Skin"))
local State  = require(script.Parent.State)
local LocalHide = require(script.Parent.LocalHide)
local Gamepad = require(script.Parent.Gamepad)
local SlowMotionFX = require(script.Parent:WaitForChild("SlowMotionFX"))

local LocalPlayer = Players.LocalPlayer

local Spectate = {}

Spectate.MODE = { FIRST = 0, THIRD = 1, FREE = 2 }
local MODE_NAME = { [0] = "First Person", [1] = "Third Person", [2] = "Freecam" }

-- Match this to whatever Input.lua multiplies raw mouse delta by, or the
-- freecam will feel faster/slower than your normal look.
local SENS_SCALE = 0.3

Spectate.active = false
Spectate.target = nil
Spectate.mode   = Spectate.MODE.FIRST

-- NOT weak-keyed, deliberately. A __mode="k" table here gets collected out from
-- under us mid-round and first-person pitch silently flattens to zero.
local remoteInfo = {}   -- [Player] = { pitch = number, crouched = boolean }

local camera      = workspace.CurrentCamera
local camYaw      = 0     -- degrees
local camPitch    = 0     -- degrees
local freePos     = Vector3.zero
local freeVel     = Vector3.zero
local freeSpeed   = 30
local snapNext    = true
local holdUntil   = 0
local holdCFrame  = nil

local savedMouseBehaviour, savedFov
local castParams = RaycastParams.new()
castParams.FilterType = Enum.RaycastFilterType.Exclude

local hudGui, hudLabel

--=====================================================================
-- HELPERS
--=====================================================================

local function alphaFor(rate, dt)
	if rate <= 0 then return 1 end
	return 1 - math.exp(-rate * dt)   -- framerate independent lerp
end

local function isPlayer(t)
	return typeof(t) == "Instance" and t:IsA("Player")
end

local function getRawBody(t)
	if isPlayer(t) then return workspace:FindFirstChild(t.UserId .. "RawBody") end
	return (typeof(t) == "Instance" and t.Parent) and t or nil   -- an NPC's body
end

local function getPuppet(t)
	local rb = getRawBody(t)
	local p = rb and rb:FindFirstChild("Puppet")
	if p and not p.PrimaryPart and not isPlayer(t) then
		local root = p:FindFirstChild("HumanoidRootPart") or p:FindFirstChild("Torso")
		if root then pcall(function() p.PrimaryPart = root end) end
	end
	if p and p.PrimaryPart then return p end
	return nil
end

-- What the HUD calls a target.
local function nameOf(t)
	if isPlayer(t) then return Emblems.Name(t.DisplayName, Emblems.MarkOf(t)) end
	local p = t and t:FindFirstChild("Puppet")
	local name = p and (p:GetAttribute("SpectateName") or p:GetAttribute("ZombiesName"))
	return type(name) == "string" and Emblems.Name(name, Emblems.MarkOf(p)) or (t and t.Name or "?")
end
Spectate.NameOf = nameOf

-- Teams aren't in yet. Until a player actually has a Team assigned this returns
-- true, so spec_everyone false doesn't lock you out of spectating entirely.
local function sameTeam(a, b)
	if a.Team == nil or b.Team == nil then return true end
	return a.Team == b.Team
end

-- Health lives in Instance Attributes. Checks the usual spots; if nothing is
-- set anywhere we assume alive rather than filtering everyone out.
local function isAlive(plr, puppet)
	local hp = puppet:GetAttribute("Health")
	if hp == nil and puppet.Parent then hp = puppet.Parent:GetAttribute("Health") end
	if hp == nil then hp = plr:GetAttribute("Health") end
	if hp == nil then return true end
	return hp > 0
end

-- `any`: whichever side they are on.
local function isValidTarget(t, any)
	if t == LocalPlayer or typeof(t) ~= "Instance" then return false end
	local puppet = getPuppet(t)
	if not puppet then return false end
	if isPlayer(t) then
		if not isAlive(t, puppet) then return false end
		if not any and not Config.spec_everyone and not sameTeam(LocalPlayer, t) then return false end
		return true
	end
	-- An NPC: only one marked to be watched, and not dead.
	if puppet:GetAttribute("Spectatable") ~= true or puppet:GetAttribute("Dead") == true then return false end
	-- (One on the other side, where only your own may be watched.)
	local side = puppet:GetAttribute("NPCTeam")
	if not any and not Config.spec_everyone and type(side) == "string" and LocalPlayer.Team and LocalPlayer.Team.Name ~= side then return false end
	return isAlive(t, puppet)
end

-- The players by UserId, then the NPCs marked to be watched by name, so
-- cycling order is stable for everyone.
function Spectate.Targets()
	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if isValidTarget(plr) then table.insert(out, plr) end
	end
	table.sort(out, function(a, b) return a.UserId < b.UserId end)
	local npcs = workspace:FindFirstChild("NPCs")
	if npcs then
		local found = {}
		for _, body in ipairs(npcs:GetChildren()) do
			if body:IsA("Model") and isValidTarget(body) then table.insert(found, body) end
		end
		table.sort(found, function(a, b) return nameOf(a) < nameOf(b) end)
		for _, body in ipairs(found) do table.insert(out, body) end
	end
	return out
end

-- The one to watch and nobody else (SpectateOnly): nil, anyone as usual.
local function onlyId()
	local id = LocalPlayer:GetAttribute("SpectateOnly")
	return type(id) == "number" and id or nil
end

-- Whoever has this number, if they can be watched now.
local function withId(id)
	if id == 0 then return nil end
	local who = Players:GetPlayerByUserId(id)
	if who then return isValidTarget(who, true) and who or nil end
	local npcs = workspace:FindFirstChild("NPCs")
	for _, body in ipairs(npcs and npcs:GetChildren() or {}) do
		local puppet = body:FindFirstChild("Puppet")
		if puppet and puppet:GetAttribute("SpectateId") == id and isValidTarget(body, true) then return body end
	end
	return nil
end

local function refreshCastFilter()
	local ignore = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local rb = getRawBody(plr)
		if rb then table.insert(ignore, rb) end
	end
	-- Ragdolls are no wall for the camera (and one's own is what it looks at),
	-- nor are NPCs (one may be what it looks at).
	local ragdolls = workspace:FindFirstChild("Ragdolls")
	if ragdolls then table.insert(ignore, ragdolls) end
	local npcs = workspace:FindFirstChild("NPCs")
	if npcs then table.insert(ignore, npcs) end
	castParams.FilterDescendantsInstances = ignore
end

--=====================================================================
-- THE DEATH CAMERA
--=====================================================================
-- Dead, before spectating starts: the camera leaves your eyes and pulls
-- back and up to watch your body fall (your ragdoll: Player/Ragdoll), as
-- CS's death camera does. cl_deathcam 0: the view simply holds.
local deathFocus = nil      -- function() -> Vector3, where your body is now
local holdStart = 0
local watchedOnly = false   -- seen through the eyes of whoever got you yet, this time
local DEATHCAM_MIN = 2.5    -- seconds held at least, with a body to watch
local ONLY_AFTER = 1        -- and before the eyes of whoever got you

function Spectate.SetDeathFocus(fn)
	deathFocus = fn
	if fn and Spectate.active and Config.cl_deathcam ~= false then
		holdUntil = math.max(holdUntil, holdStart + DEATHCAM_MIN)
	end
end

local function deathCamera()
	local focus = deathFocus and Config.cl_deathcam ~= false and deathFocus()
	if not (focus and holdCFrame) then return false end
	local span = math.max(holdUntil - holdStart, 0.01)
	local t = math.clamp((os.clock() - holdStart) / span, 0, 1)
	local k = 1 - (1 - t) ^ 3
	local look = holdCFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then flat = Vector3.new(0, 0, -1) end
	local want = focus - flat.Unit * 8 + Vector3.new(0, 4, 0)
	refreshCastFilter()
	local hit = workspace:Raycast(focus, want - focus, castParams)
	if hit then want = hit.Position + hit.Normal * 0.6 end
	local pos = holdCFrame.Position:Lerp(want, k)
	if (pos - focus).Magnitude < 0.5 then return false end
	camera.CFrame = CFrame.lookAt(pos, focus)
	return true
end

-- (Someone upside down is watched as they see it, the world on its head: UpsideDown. Yaw
-- and pitch are then those of their own world, and `viewOf` turns them into this one.)
local function isOver(puppet) return UpsideDown.OnItsHead(puppet.PrimaryPart.CFrame) end

local function eyePos(puppet)
	local head = puppet:FindFirstChild("Head")
	if head then return head.Position end
	return puppet.PrimaryPart.Position + UpsideDown.Up(Config.spec_firstPersonHeight, isOver(puppet))
end

local function puppetYawDeg(puppet)
	local _, y = UpsideDown.Turn(puppet.PrimaryPart.CFrame, isOver(puppet)):ToEulerAnglesYXZ()
	return math.deg(y)
end

local function viewOf(puppet, yaw, pitch)
	return UpsideDown.Turn(CFrame.fromEulerAnglesYXZ(math.rad(pitch), math.rad(yaw), 0), isOver(puppet))
end

-- An NPC's, as its body is drawn: set by init.client, which draws them.
Spectate.PitchOfNPC = nil    -- function(puppet) -> degrees, up is more

local function targetPitchDeg(plr)
	if not isPlayer(plr) then
		local puppet = getPuppet(plr)
		return puppet and Spectate.PitchOfNPC and Spectate.PitchOfNPC(puppet) or 0
	end
	local info = remoteInfo[plr]
	-- SIGN NOTE: this assumes State.cameraY is positive-up, same convention the
	-- torso bend in CustomController uses. If in-eye spectating looks inverted
	-- vertically, negate this one return value.
	-- As its body is drawn (NotePitch), else as it last said.
	return info and (info.drawn or info.pitch) or 0
end

-- THE MODE THE SERVER INSISTS ON (spec_forcemode), or nil when the player
-- may choose. A forced freecam falls back to third person where freecam is
-- not allowed at all.
local function forcedMode()
	local forced = math.floor(tonumber(Config.spec_forcemode) or -1)
	if forced < 0 or forced > 2 then return nil end
	if forced == Spectate.MODE.FREE and not Config.spec_allowFreecam then
		return Spectate.MODE.THIRD
	end
	return forced
end

-- The mode to be in: forced, or the player's own (spec_mode).
local function wantedMode()
	local mode = forcedMode() or math.clamp(math.floor(tonumber(Config.spec_mode) or 0), 0, 2)
	if mode == Spectate.MODE.FREE and not Config.spec_allowFreecam then
		mode = Spectate.MODE.THIRD
	end
	return mode
end

--=====================================================================
-- FIRST PERSON: ONLY THE HANDS
--=====================================================================
-- Seen from inside their head, a body is a wall of torso and the inside of
-- a skull. In first person the watched player's body is hidden except their
-- arms and what they hold, which is what their own screen shows them; with
-- empty hands, what is worn on those arms too (Player/Character).
-- Local only (LocalTransparencyModifier), put back on any change of target
-- or mode, and when spectating ends. avi_spectate_body 1 shows it all.

local ARM_PARTS = {
	["Left Arm"] = true, ["Right Arm"] = true,
	LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
	RightUpperArm = true, RightLowerArm = true, RightHand = true,
}

local hiddenPuppet = nil
local hiddenBare = false -- ...with nothing in its hands
local hiddenParts = {}   -- [BasePart | Decal] = true, everything we turned invisible
local lastHideScan = 0

local function keptInFirstPerson(d)
	-- What they are holding: the server's equipped model on the puppet.
	local node = d
	while node and node ~= hiddenPuppet do
		if node:GetAttribute("IsEquippedWeapon") then return true end
		if node:IsA("Accessory") then
			-- A watch, a bracelet, a sword that is only worn: with empty hands.
			local limb = hiddenBare and R15Skin.WornOn(d)
			return limb ~= nil and limb ~= false and ARM_PARTS[limb.Name] == true
		end
		if node:IsA("BasePart") and ARM_PARTS[node.Name] then return true end
		node = node.Parent
	end
	return false
end

local function hideBodyOf(puppet)
	local bare = puppet ~= nil and puppet:FindFirstChild("Holding") == nil
	if hiddenPuppet == puppet and hiddenBare == bare then
		-- New parts (an accessory loading late) since last time; twice a
		-- second is plenty, and a walk over every part each frame is not.
		if puppet and os.clock() - lastHideScan >= 0.5 then
			lastHideScan = os.clock()
			for _, d in ipairs(puppet:GetDescendants()) do
				if (d:IsA("BasePart") or d:IsA("Decal")) and not hiddenParts[d] and not keptInFirstPerson(d) then
					d.LocalTransparencyModifier = 1
					hiddenParts[d] = true
				elseif LocalHide.IsEffect(d) and not keptInFirstPerson(d) then
					-- An effect (fire on the torso, a GUI) goes with the
					-- part it hangs from (Player/LocalHide), every scan: the
					-- server may turn it back on.
					LocalHide.Set(d, true)
					hiddenParts[d] = "effect"
				end
			end
		end
		return
	end

	for d, how in pairs(hiddenParts) do
		if d.Parent then
			if how == "effect" then LocalHide.Set(d, false) else d.LocalTransparencyModifier = 0 end
		end
	end
	table.clear(hiddenParts)
	hiddenPuppet, hiddenBare = puppet, bare
	lastHideScan = 0   -- a new body is hidden now, not on the next half-second
	if puppet then hideBodyOf(puppet) end
end

--=====================================================================
-- HUD
--=====================================================================

local function buildHud()
	local pg = LocalPlayer:WaitForChild("PlayerGui")

	hudGui = Instance.new("ScreenGui")
	hudGui.Name = "SpectateHud"
	hudGui.ResetOnSpawn = false
	hudGui.IgnoreGuiInset = true
	pcall(function() hudGui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	hudGui.Enabled = false
	hudGui.Parent = pg

	hudLabel = Instance.new("TextLabel")
	hudLabel.AnchorPoint = Vector2.new(0.5, 1)
	hudLabel.Position = UDim2.new(0.5, 0, 1, -40)
	hudLabel.Size = UDim2.new(0, 700, 0, 44)
	hudLabel.BackgroundTransparency = 1
	hudLabel.Font = Enum.Font.Code
	hudLabel.TextSize = 18
	hudLabel.TextColor3 = Color3.fromRGB(235, 235, 235)
	hudLabel.TextStrokeTransparency = 0.35
	hudLabel.Text = ""
	hudLabel.Parent = hudGui
end

local function updateHud()
	if not hudLabel then return end
	hudGui.Enabled = Spectate.active and Config.spec_hud == true
	if not hudGui.Enabled then return end

	-- The controls named for whatever was touched last: Space and the mouse,
	-- or the pad's own buttons (see Spectate.Init for what each does).
	local modeHint, switchHint, speedHint = "Space", "Mouse1/Mouse2", "Wheel"
	if Gamepad.UsingPad() then
		local mark = ButtonIcons.Mark
		modeHint = mark("buttona")
		switchHint = mark("buttonr1") .. "/" .. mark("buttonl1")
		speedHint = mark("dpadup") .. "/" .. mark("dpaddown")
	elseif TouchHud.Using() then
		switchHint = "Tap"
	end

	-- (Whoever got you: there is nothing to switch.)
	if onlyId() then
		ButtonIcons.Write(hudLabel, Spectate.target and "SPECTATING  " .. nameOf(Spectate.target) or "")
		return
	end

	local forced = forcedMode() ~= nil
	local modeStr = forced and "" or ("   [%s]"):format(MODE_NAME[Spectate.mode] or "?")
	local modeKey = forced and "" or ("   " .. modeHint .. ": mode")
	if Spectate.mode == Spectate.MODE.FREE then
		ButtonIcons.Write(hudLabel, string.format(
			"FREECAM%s   %.0f studs/s   |%s   %s: speed",
			forced and " (forced)" or "", freeSpeed, modeKey, speedHint))
	elseif Spectate.target then
		ButtonIcons.Write(hudLabel, string.format(
			"SPECTATING  %s%s   |   %s: switch%s",
			nameOf(Spectate.target), modeStr, switchHint, modeKey))
	else
		ButtonIcons.Write(hudLabel, "NO ONE TO SPECTATE" .. (forced and "" or ("   |   " .. modeHint .. ": mode")))
	end
end

--=====================================================================
-- TARGET / MODE
--=====================================================================

function Spectate.SetTarget(plr)
	if plr and not isValidTarget(plr) then return false end
	Spectate.target = plr
	snapNext = true
	refreshCastFilter()

	-- Seat the free-look angles behind the new target so the camera doesn't
	-- start facing a wall.
	if plr then
		local puppet = getPuppet(plr)
		if puppet then
			camYaw = puppetYawDeg(puppet)
			camPitch = math.clamp(targetPitchDeg(plr), -89, 89)
		end
	end
	return true
end

function Spectate.Cycle(dir)
	local list = Spectate.Targets()
	if #list == 0 then
		Spectate.target = nil
		return
	end

	local cur = 0
	for i, p in ipairs(list) do
		if p == Spectate.target then cur = i break end
	end

	local nextIdx
	if cur == 0 then
		nextIdx = (dir >= 0) and 1 or #list
	else
		nextIdx = ((cur - 1 + dir) % #list) + 1
	end
	Spectate.SetTarget(list[nextIdx])
end

function Spectate.SetMode(mode)
	local forced = forcedMode()
	if forced then mode = forced end
	if mode == Spectate.MODE.FREE and not Config.spec_allowFreecam then
		mode = Spectate.MODE.THIRD
	end

	if mode == Spectate.MODE.FREE and Spectate.mode ~= Spectate.MODE.FREE then
		-- Detach from wherever we currently are rather than teleporting.
		freePos = camera.CFrame.Position
		freeVel = Vector3.zero
		local look = camera.CFrame.LookVector
		camYaw = math.deg(math.atan2(-look.X, -look.Z))
		camPitch = math.deg(math.asin(math.clamp(look.Y, -1, 1)))
	end

	Spectate.mode = mode
	snapNext = true
	-- Keep the cvar honest -- but only for a choice the player made. A
	-- forced mode is the server's, and the player's own pick comes back
	-- when the force is lifted.
	if not forced then Config.Set("spec_mode", mode) end
end

function Spectate.CycleMode()
	if forcedMode() then return end
	local order = { Spectate.MODE.FIRST, Spectate.MODE.THIRD, Spectate.MODE.FREE }
	local cur = 1
	for i, m in ipairs(order) do
		if m == Spectate.mode then cur = i break end
	end
	for i = 1, #order do
		local candidate = order[((cur - 1 + i) % #order) + 1]
		if candidate ~= Spectate.MODE.FREE or Config.spec_allowFreecam then
			Spectate.SetMode(candidate)
			return
		end
	end
end

--=====================================================================
-- CAMERA MODES
--=====================================================================

local lastLookAt = os.clock()

local function updateLook()
	local delta = UserInputService:GetMouseDelta()
	local sens = Config.spec_mouseSensitivity
	if sens <= 0 then sens = Config.sensitivity end
	camYaw -= delta.X * sens * SENS_SCALE
	camPitch = math.clamp(camPitch - delta.Y * sens * SENS_SCALE, -89, 89)

	-- And the look stick. Polled here: the play loop that normally polls
	-- the pad does not run while you are dead.
	local now = os.clock()
	local dt = math.min(now - lastLookAt, 0.1)
	lastLookAt = now
	Gamepad.Poll()
	local dx, dy = Gamepad.LookDelta(dt, 1)
	camYaw += dx
	camPitch = math.clamp(camPitch + dy, -89, 89)
end

local function applyGoal(goal, dt)
	if snapNext then
		camera.CFrame = goal
		snapNext = false
	else
		camera.CFrame = camera.CFrame:Lerp(goal, alphaFor(Config.spec_lerp, dt))
	end
end

local function updateFirstPerson(dt, puppet)
	local rot = viewOf(puppet, puppetYawDeg(puppet), targetPitchDeg(Spectate.target))
	applyGoal(CFrame.new(eyePos(puppet)) * rot, dt)
end

-- THE EYES OF WHOEVER GOT YOU (SpectateOnly), and only theirs.
local onlyLook = 0
local function updateOnly(dt, id)
	local target = Spectate.target
	if target and not isValidTarget(target, true) then target = nil end
	if not target and os.clock() >= onlyLook then
		onlyLook = os.clock() + 0.2
		target = withId(id)
	end
	if target ~= Spectate.target then
		Spectate.target = target
		snapNext = true
		watchedOnly = watchedOnly or target ~= nil
	end
	local puppet = target and getPuppet(target)
	hideBodyOf(puppet and Config.avi_spectate_body ~= true and puppet or nil)
	if puppet then
		updateFirstPerson(dt, puppet)
	elseif not watchedOnly then
		deathCamera()
	end
end

local function updateThirdPerson(dt, puppet)
	local yaw, pitch
	if Config.spec_thirdPersonFreeLook then
		updateLook()
		yaw, pitch = camYaw, camPitch
	else
		yaw = puppetYawDeg(puppet)
		pitch = targetPitchDeg(Spectate.target)
	end

	local rot = viewOf(puppet, yaw, pitch)
	local focus = eyePos(puppet) + UpsideDown.Up(Config.spec_thirdPersonHeight, isOver(puppet))

	local offset = (-rot.LookVector * Config.spec_thirdPersonDist)
		+ (rot.RightVector * Config.spec_thirdPersonSide)
	local desired = focus + offset

	if Config.spec_thirdPersonCollide then
		local hit = workspace:Raycast(focus, desired - focus, castParams)
		if hit then
			local dir = (desired - focus).Unit
			local dist = math.max((hit.Position - focus).Magnitude - Config.spec_collideRadius, 0.2)
			desired = focus + dir * dist
		end
	end

	applyGoal(CFrame.new(desired) * rot, dt)
end

local function updateFreecam(dt)
	updateLook()
	local rot = CFrame.fromEulerAnglesYXZ(math.rad(camPitch), math.rad(camYaw), 0)

	local wish = Vector3.zero
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then wish += rot.LookVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then wish -= rot.LookVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then wish += rot.RightVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then wish -= rot.RightVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) then wish += Vector3.yAxis end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then wish -= Vector3.yAxis end

	-- A controller: the left stick flies, the triggers rise and sink.
	local stick = Gamepad.Move()
	wish += rot.LookVector * stick.Y + rot.RightVector * stick.X
	local sink, rise = Gamepad.Triggers()
	wish += Vector3.yAxis * (rise - sink)

	if wish.Magnitude > 1 then wish = wish.Unit end

	local speed = freeSpeed
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then speed *= Config.spec_freecamFastMult end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt)   then speed *= Config.spec_freecamSlowMult end

	freeVel = freeVel:Lerp(wish * speed, alphaFor(Config.spec_freecamAccel, dt))
	freePos += freeVel * dt

	camera.CFrame = CFrame.new(freePos) * rot   -- no lerp; input is already smoothed
	snapNext = false
end

--=====================================================================
-- LIFECYCLE
--=====================================================================

function Spectate.Start()
	if Spectate.active then return end
	Spectate.active = true

	camera = workspace.CurrentCamera
	savedFov = camera.FieldOfView
	savedMouseBehaviour = UserInputService.MouseBehavior

	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter

	freeSpeed = Config.spec_freecamSpeed
	freeVel = Vector3.zero
	freePos = camera.CFrame.Position
	holdCFrame = camera.CFrame
	holdStart = os.clock()
	holdUntil = holdStart + math.max(Config.spec_freeze_time, 0)
	-- The body may have fallen already (the death arrives before or after
	-- the body goes): then watch it for long enough to see it land.
	if deathFocus and Config.cl_deathcam ~= false then
		holdUntil = math.max(holdUntil, holdStart + DEATHCAM_MIN)
	end
	snapNext, watchedOnly = true, false

	Spectate.mode = wantedMode()

	refreshCastFilter()
end

function Spectate.Stop()
	if not Spectate.active then return end
	Spectate.active = false

	if camera then
		-- (Always the engine's: what it was before this began is Roblox's own on
		-- the way in, and Roblox's camera scripts then had a hand in every life.)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = savedFov or Config.fov
	end
	UserInputService.MouseBehavior = savedMouseBehaviour or Enum.MouseBehavior.LockCenter

	Spectate.target = nil
	freeVel = Vector3.zero
	deathFocus = nil
	hideBodyOf(nil)
	if hudGui then hudGui.Enabled = false end
end

-- Fed from the PuppetSync listener in CustomController.
function Spectate.NoteRemote(plr, packet)
	local info = remoteInfo[plr]
	if not info then
		info = { pitch = 0, crouched = false }
		remoteInfo[plr] = info
	end
	info.pitch = packet.LOOK_PITCH or info.pitch
	info.crouched = packet.CROUCHED or false
	if Config.cl_interpolateRemotes == false then info.drawn = nil end
end

-- Its pitch as drawn this frame, eased between what it said as its body is.
function Spectate.NotePitch(plr, pitch)
	local info = remoteInfo[plr]
	if info then info.drawn = pitch end
end

function Spectate.Update(dt)
	-- Self-managing: this runs every frame, alive or dead.
	if State.playerBody then
		if Spectate.active then Spectate.Stop() end
		return
	end
	if not Spectate.active then Spectate.Start() end

	camera.FieldOfView = ((Config.spec_fov > 0) and Config.spec_fov or Config.fov) - SlowMotionFX.Push()

	-- Death cam: hold the last view for a beat before the observer takes over.
	local only = onlyId()
	if os.clock() < (only and holdStart + ONLY_AFTER or holdUntil) then
		if not deathCamera() and holdCFrame then camera.CFrame = holdCFrame end
		updateHud()
		return
	end

	if only then
		updateOnly(dt, only)
		updateHud()
		return
	end

	-- Console changes to spec_mode, and the server forcing or freeing the
	-- mode, apply live.
	local wanted = wantedMode()
	if wanted ~= Spectate.mode then Spectate.SetMode(wanted) end

	if Spectate.mode == Spectate.MODE.FREE then
		hideBodyOf(nil)
		updateFreecam(dt)
		updateHud()
		return
	end

	-- Target still legal? spec_everyone flipping off mid-round drops you too.
	if Spectate.target and not isValidTarget(Spectate.target) then
		if Config.spec_cycleOnTargetLost then
			Spectate.Cycle(1)
		else
			Spectate.target = nil
		end
	end
	if not Spectate.target then Spectate.Cycle(1) end

	local puppet = Spectate.target and getPuppet(Spectate.target)
	if not puppet then
		hideBodyOf(nil)
		-- Nobody to watch. Roam if we're allowed (and not held to a mode),
		-- otherwise freeze.
		if Config.spec_allowFreecam and not forcedMode() then
			Spectate.SetMode(Spectate.MODE.FREE)
			updateFreecam(dt)
		end
		updateHud()
		return
	end

	if Spectate.mode == Spectate.MODE.FIRST then
		hideBodyOf(Config.avi_spectate_body ~= true and puppet or nil)
		updateFirstPerson(dt, puppet)
	else
		hideBodyOf(nil)
		updateThirdPerson(dt, puppet)
	end

	updateHud()
end

--=====================================================================
-- INIT
--=====================================================================

function Spectate.Init()
	buildHud()

	UserInputService.InputBegan:Connect(function(input, gpe)
		if gpe or not Spectate.active or onlyId() then return end
		-- (With a menu up, its buttons are the menu's: Owned, Used.)
		if input.KeyCode ~= Enum.KeyCode.Unknown and (Press.Owned() or Press.Used(input)) then return end
		if input.UserInputType == Enum.UserInputType.Touch then
			-- (In the other modes a finger may be turning the view.)
			if Spectate.mode == Spectate.MODE.FIRST and os.clock() >= holdUntil then
				Spectate.Cycle(input.Position.X < camera.ViewportSize.X / 3 and -1 or 1)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			Spectate.Cycle(1)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			Spectate.Cycle(-1)
		elseif input.KeyCode == Enum.KeyCode.Space then
			Spectate.CycleMode()

		-- A CONTROLLER: A for the mode, the bumpers through the players,
		-- the d-pad for the freecam's speed (the wheel's job on a mouse).
		elseif input.KeyCode == Enum.KeyCode.ButtonA then
			Spectate.CycleMode()
		elseif input.KeyCode == Enum.KeyCode.ButtonR1 then
			Spectate.Cycle(1)
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 then
			Spectate.Cycle(-1)
		elseif (input.KeyCode == Enum.KeyCode.DPadUp or input.KeyCode == Enum.KeyCode.DPadDown)
			and Spectate.mode == Spectate.MODE.FREE then
			local step = Config.spec_freecamScrollStep
			freeSpeed = math.clamp(
				freeSpeed * ((input.KeyCode == Enum.KeyCode.DPadUp) and step or (1 / step)),
				Config.spec_freecamMinSpeed, Config.spec_freecamMaxSpeed)
		end
	end)

	UserInputService.InputChanged:Connect(function(input, gpe)
		if gpe or not Spectate.active then return end
		if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
		if Spectate.mode ~= Spectate.MODE.FREE then return end

		local step = Config.spec_freecamScrollStep
		freeSpeed = math.clamp(
			freeSpeed * ((input.Position.Z > 0) and step or (1 / step)),
			Config.spec_freecamMinSpeed, Config.spec_freecamMaxSpeed)
	end)

	Players.PlayerRemoving:Connect(function(plr)
		remoteInfo[plr] = nil
		if Spectate.target == plr then hideBodyOf(nil) end
		if Spectate.target == plr then
			if onlyId() then Spectate.target = nil else Spectate.Cycle(1) end
		end
		refreshCastFilter()
	end)
	Players.PlayerAdded:Connect(refreshCastFilter)
end

return Spectate