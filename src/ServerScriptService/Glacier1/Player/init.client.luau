-- LocalScript: CustomController
-- Child of Glacier1, Gets injected into the players PlayerGui.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local AnimationSync = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("AnimationSync")
local PuppetSync = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("PuppetSync")
local Weapons = require(script.Weapons)
local Lifecycle = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("PlayerLifecycle")   -- ADD
local ConfigSync = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("ConfigSync")
-- Require all our modules
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Config"))
local State = require(script.State)
local Input = require(script.Input)
local Character = require(script.Character)
local Physics = require(script.Physics)
local Vehicle = require(script.Vehicle)
local Visuals = require(script.Visuals)
local Debug = require(script.Debug)
local Sounds = require(script.Sounds)
local Crosshair = require(script.Crosshair)
local Interact = require(script.Interact)
local Grenades = require(script.Grenades)
local Throwables = require(script.Throwables)
local HotbarWheel = require(script.HotbarWheel)
local Bullets = require(script.Bullets)
local Spectate = require(script.Spectate)
local Flares = require(script.Flares)
local PackSystems = require(script.PackSystems)
local Hud = require(script.Hud)
local HudMotion = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("HudMotion"))
HudMotion.setting = function() return Config.Values.cl_hud_motion end
local LookPose = require(script.LookPose)
local BodyPose = require(script.BodyPose)
local BodyBoxes = require(script.BodyBoxes)
local Flip = require(script.Flip)                    -- you, upside down
local UpsideDown = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown"))
local FootGround = require(script.FootGround)        -- feet on the ground there is, slopes and stairs
local BodyWatch = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BodyWatch"))
local Leaderboard = require(script.Leaderboard)
local Chat = require(script.Chat)
local RobloxMenu = require(script.RobloxMenu)
local PacksPage = require(script.PacksPage)
local MapLoading = require(script.MapLoading)
local SoundReceiver = require(script.SoundReceiver)
local ServerDebug = require(script.ServerDebug)
local Gamepad = require(script.Gamepad)
local AimAssist = require(script.AimAssist)
local PropFX = require(script.PropFX)
local BodyFun = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BodyFun"))
local RegionFX = require(script.RegionFX)
local Wetness = require(script.Wetness)              -- bodies and guns wet in the rain, frozen in the cold
local FrostEdge = require(script.FrostEdge)          -- and the edges of your view
local Breath    = require(script.Breath)             -- breath that shows in the cold
local Heat = require(script.Heat)                    -- somewhere hot
local LivePictures = require(script.LivePictures)    -- pictures that change on a gun without touching it
local Weather = require(script.Weather)              -- the server's weather (fog) rolled in and out
local TimeScaleFX = require(script.TimeScaleFX)
local SettingsSave = require(script.SettingsSave)
local TriggerFX = require(script.TriggerFX)
local MenuCam = require(script.MenuCam)
-- A pack's shot for a few seconds (Glacier.Cutscene): a teleport's scene.
local Cutscene = require(script.Cutscene)
local Flashlight = require(script.Flashlight)
local WeaponGear = require(script.WeaponGear)        -- lasers, keychains, moving camos
local GearJiggle = require(script.GearJiggle)        -- slung guns and worn gear swing and rattle
local WornSway   = require(script.WornSway)          -- tails sway, ears move
local HandsFull  = require(script.HandsFull)         -- nothing worn in a hand that holds something
local HolsterDraw = require(script.HolsterDraw)      -- a gun swapped on a body: stowed, then drawn
local GunsmithMenu = require(script.GunsmithMenu)    -- N: attachments and camo
local MyCareer = require(script.MyCareer)            -- your credits, rank and what you own, the PROMOTED banner
local MyCards = require(script.MyCards)              -- your cards, deck and Essence
local GunLevels = require(script.GunLevels)          -- your guns' XP and levels, the level-up banner
local Flinch = require(script.Flinch)
Flinch.Init()
local Suppression = require(script.Suppression)
local SlowMotionFX = require(script.SlowMotionFX)
local LowHealth = require(script.LowHealth)
local Gore = require(script.Gore)
local BarrelHeat = require(script.BarrelHeat)
local MuzzleFlash = require(script.MuzzleFlash)
local Outlines = require(script.Outlines)
local NameTags = require(script.NameTags)
local Minimap = require(script.Minimap)
local Explosions = require(script.Explosions)
local RoundView = require(script.RoundView)
local InView = require(script.InView)
Explosions.Init()
-- What special weapons do, drawn: chain lightning, air blasts (Specials).
require(script.SpecialFX).Init()
local Ragdoll = require(script.Ragdoll)
local Drones = require(script.Drones)
local Scope = require(script.Scope)
local FreeLook = require(script.FreeLook)
local Water = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Water"))
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local Movers = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Movers"))
local BodyDetail = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BodyDetail"))
local InventorySync = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("InventorySync")
Debug.Physics = Physics     -- lets it read the step counter

-- Initialize
Input.Init()
-- TOUCH CONTROLS (a phone or tablet): presses go through Input, the use
-- button comes up when there is something to use, hotbar slots tap.
require(script.Touch).Init({
	down = Input.TouchDown, up = Input.TouchUp, isModal = Input.IsModal,
	target = Interact.Target, slotAt = Hud.SlotAt,
	padKey = function(way) return (Input.CommandOn("dpad" .. way)) end,
})
task.spawn(SettingsSave.Init)   -- your saved settings and binds, back from the server
TriggerFX.Init()                -- triggers' client hooks, for you
--Character.Spawn()
Debug.Init()
Sounds.Init()
Crosshair.Init()
Interact.Init()
Grenades.Init()
Throwables.Init()
HotbarWheel.Init()
require(script.MenuSounds).Init()    -- every button on the screen: a tick onto it, a click on it
GunsmithMenu.Init()
GunLevels.Init()
MyCareer.Init()
MyCards.Init()
require(script.MedalStrip).Init()    -- the medals you win, across the top
require(script.CardHand).Init()    -- a card burnt, in your hand and in others'
require(script.FrontMenu).Init()   -- the main menu, and the class editor over it
require(script.InvitePop).Init()   -- a friend has asked you in: up on the screen
require(script.Welcome).Init()     -- the first steps, for whoever is new here
require(script.PauseSay).Init()    -- tells the server when the pause menu is up
Bullets.onRecoilSync     = Weapons.ApplyRecoilSync
Bullets.onShot           = Minimap.Shot
Visuals.onWeaponEquipped = Weapons.OnEquipped
Bullets.Init()
task.spawn(PropFX.Init)   -- waits for its remote; nothing else should
task.spawn(require(script.MapClean).Init)   -- a round's litter gone, when the server says
task.spawn(RegionFX.Init) -- its own loop, for as long as the client runs
Weather.Init()
TimeScaleFX.Init()        -- particles and loose shards at host_timescale
Spectate.Init()

-- FOLDER ICONS on the folders this client makes (BulletFX, Shells, outlines
-- and the like) and gets, while a test runs in Studio
-- (ReplicatedStorage.GlacierModules.FolderStyle; the server does its own).
if game:GetService("RunService"):IsStudio() then
	task.delay(3, function()
		local ok, FolderStyle = pcall(require, (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("FolderStyle", 10))
		if not (ok and type(FolderStyle) == "table") then return end
		pcall(FolderStyle.ApplyAll, workspace)
		if FolderStyle.Supported() ~= false then FolderStyle.Watch(workspace) end
	end)
end
Flares.Init()
Hud.Init()
Leaderboard.Init()
Chat.Init()
RobloxMenu.Init()
require(script.R15Drive).Start()       -- the R15 bodies over the R6 ones (avi_r15)
WornSway.Start()
HandsFull.Start()
require(script.SpawnGuard).Start()     -- a Roblox character comes in for a moment (avi_spawneffects)
PacksPage.Init()
MapLoading.Init()
SoundReceiver.Init()
ServerDebug.Init()
Vehicle.Init()
-- Last: a pack system's client half may reach for any module above.
PackSystems.Init()
-- Packs' own console commands that run on this screen (a pack's Commands
-- module, side = "client"); the server registers the rest.
require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PackCommands")).Start("client")
--=====================================================================
-- Lifecycle helpers (shared by loadhere / unload)
--=====================================================================

local function rawBodyName()
	return Players.LocalPlayer.UserId .. "RawBody"
end

-- Waits for the server's destroy to land as a replication removal. Without
-- this, loadhere fires its spawn request while the old body is still on the
-- wire and the server's destroy-then-build can race against it.
local function waitForRawBodyGone(timeout)
	local deadline = os.clock() + (timeout or 3)
	while workspace:FindFirstChild(rawBodyName()) do
		if os.clock() >= deadline then return false end
		RunService.Heartbeat:Wait()
	end
	return true
end

local function waitForRawBody(timeout)
	local deadline = os.clock() + (timeout or 5)
	while not State.playerBody do
		if os.clock() >= deadline then return false end
		RunService.Heartbeat:Wait()
	end
	return true
end

local function clearLocalState()
	State.playerBody = nil
	State.playerPuppet = nil
	State.curBodyPos  = nil
	State.prevBodyPos = nil
	State.snapRender  = true
	-- (Where that body was drawn: the next one's first packet must not say it.)
	State.puppetRootCFrame, State.puppetBox = nil, nil
	--- FIELD NAMES: adjust to match your State module -------------------
	State.currentWeaponStats = nil
	if State.velocity then State.velocity = Vector3.zero end
	----------------------------------------------------------------------
	-- Limp (`ragdoll`) ends with the body: a death keeps the ragdoll as the
	-- corpse, an unload drops it.
	State.limp = false
end
--=====================================================================
-- loadhere
--=====================================================================

local pendingLoadHere = false
local loadHereBusy = false

-- Raised by the command below rather than by a cvar write. loadhere and unload
-- are VERBS -- `loadhere` should place you, not need `loadhere 1` and then read
-- back as a setting that is somehow false again afterwards.
--
-- Still a latch and not a direct call: Character.Spawn yields, and the command
-- can run from the console thread or off a bind, neither of which should be
-- left waiting on a spawn.
local function requestLoadHere()
	pendingLoadHere = true
end


local function loadHereCFrame()
	local cam = workspace.CurrentCamera
	local pos = cam.CFrame.Position

	if Config.loadhere_matchEye then
		local eye = Config.cl_standingCamHeight
		pos -= Vector3.new(0, eye, 0)
	end

	-- Keep the body upright; only carry the camera's yaw across.
	local look = cam.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	return CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
end
local function yawOf(cf)
	local _, y = cf:ToEulerAnglesYXZ()
	return y
end
local function doLoadHere()
	local cf = loadHereCFrame()

	if not State.playerBody then
		-- Back to the client path. This is what actually assigns
		-- State.playerBody; the server LOADHERE route created the instance but
		-- left State nil, so we sat in spectate forever. Safe again now that
		-- unload is server-side and can't leave a stale body behind.
		Character.Spawn()

		if not waitForRawBody(5) then
			warn("[loadhere] Character.Spawn() produced no State.playerBody within 5s.")
			return
		end
	end

	local body = State.playerBody
	if body:IsA("BasePart") then
		body.CFrame = cf
	elseif body:IsA("Model") then
		body:PivotTo(cf)
	end

	--- FIELD NAMES ------------------------------------------------------
	if State.velocity then State.velocity = Vector3.zero end
	if State.cameraX then State.cameraX = math.deg(yawOf(Flip.Turn(cf))) end
	----------------------------------------------------------------------

	print(string.format("[loadhere] placed at %.1f, %.1f, %.1f",
		cf.Position.X, cf.Position.Y, cf.Position.Z))
end

--=====================================================================
-- unload
--=====================================================================

local pendingUnload = false
local unloadBusy = false

local function requestUnload()
	pendingUnload = true
end


local function doUnload()
	if not State.playerBody and not workspace:FindFirstChild(rawBodyName()) then
		print("[unload] nothing to unload.")
		return
	end

	local lastCam = workspace.CurrentCamera.CFrame

	-- Clear State first so the render/physics loops stop touching the rig a
	-- frame before it disappears. We do NOT :Destroy() locally — the server
	-- owns that, and a local destroy is exactly what desyncs the two.
	clearLocalState()

	Lifecycle:FireServer("UNLOAD")

	if Config.unload_keepCamera then
		workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
		workspace.CurrentCamera.CFrame = lastCam
	end

	if waitForRawBodyGone(3) then
		print("[unload] server destroyed body; spectating.")
	else
		warn("[unload] RawBody still present after 3s — server didn't destroy it. Check PlayerLifecycleServer.")
	end
end

--=====================================================================
-- loadhere / unload, as commands
--=====================================================================
-- They were cvars used as latches, which the Config header itself calls out as
-- the wrong shape: "verbs stored as state". As commands they take no argument
-- and stop pretending to hold a value.
--
-- loadhere_matchEye and unload_keepCamera stay cvars -- those really are
-- settings, and they are read at the moment the verb runs.

Config.Command("loadhere", {
	args = {},
	flag = Config.FCVAR.CHEAT,
	help = "place your body where you are looking",
	run = function(ctx)
		requestLoadHere()
		if ctx and ctx.reply then ctx.reply("[loadhere] placing") end
	end,
})

Config.Command("unload", {
	args = {},
	flag = Config.FCVAR.CHEAT,
	help = "destroy your body and drop to spectate",
	run = function(ctx)
		requestUnload()
		if ctx and ctx.reply then ctx.reply("[unload] unloading") end
	end,
})

RunService.Heartbeat:Connect(function()
	if not pendingUnload or unloadBusy then return end
	pendingUnload = false
	unloadBusy = true

	task.spawn(function()
		local ok, err = pcall(doUnload)
		if not ok then warn("[unload]", err) end
		unloadBusy = false
	end)
end)

----
--Maine
----
ConfigSync.OnClientEvent:Connect(function(a, b)
	if type(a) == "table" then
		for key, value in pairs(a) do Config.Set(key, value, true) end
	else
		Config.Set(a, b, true)
	end
end)
-- Pull the full server state. Do this before requiring gameplay modules so
-- OnChange listeners aren't racing a half-applied snapshot.
ConfigSync:FireServer()

RunService.Heartbeat:Connect(function()
	if not pendingLoadHere or loadHereBusy then return end
	pendingLoadHere = false
	loadHereBusy = true

	task.spawn(function()
		local ok, err = pcall(doLoadHere)
		if not ok then warn("[loadhere]", err) end
		loadHereBusy = false
	end)
end)


-- The Frame
--
-- ONE connection, and the order inside it is the whole reason the camera is
-- smooth. The sim used to run in PreSimulation, which Roblox fires AFTER
-- PreRender -- so every frame was rendered from a physics accumulator that was
-- a full frame stale. With a 240Hz sim and a 60Hz display that meant the
-- rendered position always sat on a step boundary, advancing in whole 4.17ms
-- quanta while real frame times varied around 16.7ms. The interpolation could
-- not help: by render time the leftover already exceeded a step, so tickAlpha
-- clamped to 1 and the lerp collapsed onto the newest step.
--
-- Measured, constant velocity with ordinary frame-time jitter, as error between
-- displayed movement and real elapsed time:
--
--            before                 after
--    60fps   worst 47%  rms 18%     0%
--   144fps   worst 48%  rms 31%     0%
--    30fps   worst 32%  rms 16%     0%
--
-- Stepping first makes the accumulator fresh, so the leftover is a real
-- fraction of a step and the lerp lands exactly where real time says it should
-- -- one step behind, constantly, which reads as smooth rather than as lag.
-- Lying limp (the `ragdoll` command): set below, where the body can be put back.
local updateLimp = nil

local function frame(deltaTime)
	local ts = require(ReplicatedStorage.GlacierModules.GameClock).Scale()
	State.timeScale = ts

	local sdt = deltaTime * ts
	State.gameTime += sdt
	State.stepsSeen = nil           -- (said again by Visuals, where the view bobs)

	Spectate.Update(deltaTime)      -- REAL time: freecam should stay responsive
	ServerDebug.Update(deltaTime)   -- REAL time: it's a HUD

	-- WHAT +USE WOULD DO, decided before anything acts on the press.
	--
	-- ABOVE THE BODY GUARD, like the two HUDs over it. A prompt is a thing on
	-- screen, and everything below here stops running the moment you die --
	-- so a prompt drawn below it would be left hanging over the corpse with
	-- nothing able to take it down.
	--
	-- Above Vehicle for a second reason: Vehicle.TryConsumeUse asks Interact
	-- whether the press was aimed at a car, and a target computed after that
	-- call is a frame stale on the one frame that matters.
	Interact.Update(deltaTime)

	-- ABOVE THE BODY GUARD with the rest of the screen, and for the same
	-- reason: a flash must not be left hanging on the screen because the
	-- player it blinded then died to the grenade that did it.
	Grenades.Update()

	if not State.playerBody then
		-- Dead or out: nothing of yours in first person (Visuals.PutAway),
		-- and a scope you died in is out (Scope.Drop).
		Visuals.PutAway()
		Scope.Drop()
		return
	end

	-- WHICH WAY UP you are, by the server's word (GlacierModules/UpsideDown), before
	-- anything asks.
	Flip.Follow()

	-- LIMP: the body is a ragdoll and the camera follows it; nothing moves,
	-- shoots or animates until you get up.
	if State.limp and updateLimp then
		updateLimp(deltaTime)
		Debug.Update(deltaTime)
		Sounds.Update(sdt)
		return
	end

	-- Simulate, THEN draw. Physics.Update publishes State.tickAlpha from what
	-- is left in the accumulator, so everything below reads a fraction that is
	-- current as of this frame.
	-- Input.UpdateMouse is NOT called here any more.
	--
	-- It is Input.Refresh, which decides whether the cursor is free and
	-- whether the menu can be clicked, and it sat below the playerBody guard
	-- above -- so it never ran on the join screen, which is the one place a
	-- free cursor is the entire point. Input polls it on Heartbeat itself
	-- now; see the note at the end of Input.Init. Do not add it back here,
	-- and especially not below a guard.
	Input.UpdateWishDir()

	-- THE CONTROLLER'S LOOK, with the aim assist's help (both do nothing
	-- unless the pad is what you last touched): before anything reads the
	-- view angles this frame, and in real time, like the mouse.
	if not Input.IsModal() then
		-- (Its slowdown is kept for the touch look too, which moves the view
		-- as the finger moves rather than here.)
		local slow = AimAssist.Update(deltaTime)
		State.aimAssistSlow = slow
		Gamepad.Look(deltaTime, slow)
	end

	-- THE CAMERA LOOSE, where a mode has it zoom: which way you are turned under
	-- it, and where what you do goes -- before anything asks.
	FreeLook.Step(sdt)

	-- Vehicle first, and it returns whether it has taken over. Driving and
	-- walking both write the RawBody and both write the camera, so exactly one
	-- of them may run per frame -- running both is the fight, not the fix.
	-- It is called unconditionally because it also draws every car OTHER
	-- people are driving, which has to happen whether we are seated or not.
	if Vehicle.Update(sdt) then
		-- Weapons deliberately does NOT run while seated. Its update owns the
		-- viewmodel, the muzzle and the recoil punch, and all three are drawn
		-- by Visuals, which is skipped here -- so letting it fire would leave
		-- the effects frozen wherever they were when you got in. Drive-by
		-- shooting is a real feature and this is where it would go; it needs
		-- a seated viewmodel pass first, not just this call back.
		--
		-- The BODY is still ours to draw, though: all of it (the car's camera
		-- is outside it), in the sit pose.
		Character.UpdateVisibility()
		Visuals.UpdateSeated()
		Debug.Update(deltaTime)

		-- The crosshair still has to be MAINTAINED, and this is the reason
		-- cl_vehicle_crosshair did nothing: skipping the update does not hide
		-- the crosshair, it freezes it at whatever it was when you got in --
		-- which is on. A setting that decides whether something is drawn is
		-- worth nothing if the code that draws it never runs.
		Sounds.Update(sdt)
		return
	end

	Physics.Update(sdt)

	Character.UpdateVisibility()
	Weapons.PreRender(sdt)
	Scope.Update(sdt)   -- before the camera: the zoom it reads
	Visuals.Update(sdt)
	Weapons.Update(sdt)
	Debug.Update(deltaTime)         -- REAL time
	Sounds.Update(sdt)
end

-- WHAT ONLY DRAWS, one by one: an error in one is said (once each, with where)
-- and the rest go on. Without this, one of them failing takes everything after
-- it off the screen, every frame -- the ammo and the crosshair, for a name tag.
local told, tellings = {}, 0
local function said(err)
	local text = tostring(err)
	if not told[text] and tellings < 30 then
		told[text], tellings = true, tellings + 1
		warn("[Player] " .. text .. "\n" .. debug.traceback(nil, 2))
	end
end
local function draw(update, ...)
	xpcall(update, said, ...)
end

RunService.RenderStepped:Connect(function(deltaTime)
	-- The game's own camera back from the menu's shot (MenuCam) and any
	-- cutscene's (Cutscene, put on last: taken off first), before anything
	-- this frame reads it.
	Cutscene.Restore()
	MenuCam.Restore()
	-- Lifts, platforms and doors where they are now (shared clock), BEFORE
	-- you move: you are carried by what you stand on, as it is this frame.
	Movers.StepAll()
	frame(deltaTime)
	-- Ragdolls: fading, kept hidden bodies, the fallen-out cleared away.
	Ragdoll.Update(deltaTime)
	-- THE MENU'S SHOT: blur, and the camera circling you while the main
	-- menu is open. Last to touch the camera, whichever way frame() went
	-- (alive, dead, driving), and before Flares, which draws glare where
	-- lights are on the screen the camera ended up on.
	MenuCam.Update(deltaTime)
	-- A pack's cutscene (a teleport): over everything, while it lasts.
	Cutscene.Update(deltaTime)
	-- The flashlight follows the camera wherever it ended up this frame.
	Flashlight.Update(deltaTime)
	draw(WeaponGear.Update, deltaTime)
	draw(GearJiggle.Update, deltaTime)
	draw(HolsterDraw.Update, deltaTime)   -- after GearJiggle: a gun being carried is ours this frame
	draw(HandsFull.Update)
	draw(WornSway.Update, deltaTime)      -- tails and ears people wear
	Weather.Update(deltaTime)       -- the fog over the region's, before the frame is drawn
	draw(Wetness.Update, deltaTime, Weather.Cold())   -- what is out in its rain, or its frost
	draw(FrostEdge.Update, deltaTime)
	draw(Breath.Update, deltaTime, Weather.Cold())
	draw(Heat.Update, deltaTime)          -- a hot region's warm light and rising air
	draw(LivePictures.Update)           -- after what draws them: moving camos, beads of rain, frost
	-- Being shot at: the screen's drain and blur (Player/Suppression).
	if State.dead or not State.playerBody then Suppression.Reset() end
	draw(SlowMotionFX.Update, deltaTime)  -- REAL time: what goes with a slowed moment
	draw(Suppression.Update, deltaTime)
	draw(LowHealth.Update, deltaTime)
	-- Blood fading, hot guns cooling (Player/Gore, Player/BarrelHeat).
	draw(Gore.Update)
	draw(BarrelHeat.Update, deltaTime)
	-- A charge gun crackling as it charges (Player/MuzzleFlash).
	draw(MuzzleFlash.Update)
	-- What your use key would use, and teammates through walls (Player/Outlines).
	draw(Outlines.Update, deltaTime)
	-- Names over heads (Player/NameTags).
	draw(NameTags.Update, deltaTime)
	-- The map from above (Player/Minimap).
	draw(Minimap.Update)
	-- Old blast marks fading (Player/Explosions).
	draw(Explosions.Update)
	-- A fired rocket gone from its launcher until the reload (Player/RoundView).
	draw(RoundView.Update)
	-- AFTER the frame, whichever way it went -- dead, driving or on foot --
	-- because it draws where lights are on screen, and that is only known
	-- once something has placed the camera. Inside frame() it would be cut
	-- off by the early returns, and a glare would hang on screen through a
	-- death or a ride in a car.
	draw(Flares.Update, deltaTime)
	draw(Hud.Update)
	-- The HUD hangs in front of the camera, wherever that ended up.
	draw(HudMotion.Update, deltaTime, State.adsAmount, State.stepsSeen)
	-- Out here for the same reason: it decides for itself when to hide --
	-- dead, spectating, a menu open -- and inside frame() a death froze it
	-- on screen as it was.
	draw(Crosshair.Update, deltaTime)
end)

-- THE ZOOM HAS THE LAST WORD before the frame is drawn. A scope's field of
-- view is written in the frame above; anything else in the place that sets
-- the camera's FOV later in the render step (a leftover zoom script) would
-- otherwise win every frame. Only while scoped, alive, on foot and out of
-- the menu, so the menu's shot and the car's camera keep theirs.
RunService:BindToRenderStep("GlacierScopeFov", Enum.RenderPriority.Last.Value + 50, function()
	local fov = State.scopeFov
	if fov and State.playerBody and not State.inVehicle and not MenuCam.Active() then
		local cam = workspace.CurrentCamera
		if cam and math.abs(cam.FieldOfView - fov) > 1e-3 then cam.FieldOfView = fov end
	end
end)

-- OUR BODY'S POSE, for the server's hitboxes: where each R6 part is relative
-- to the root right now -- crouched, mid-jump, arms aimed. The server has only
-- the root's transform and a body that never animates there, so without this
-- it could only guess. Ten times a second is plenty for a box; the root
-- transform still goes every packet. Bounded on the server (WeaponServer).
local HIT_PARTS = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
local POSE_INTERVAL = 0.1
local lastPoseAt = -math.huge
local syncPace = {}

local function measurePose(puppet)
	local root = puppet.PrimaryPart
	local inv = root.CFrame:Inverse()
	local pose = {}
	for _, name in ipairs(HIT_PARTS) do
		local part = puppet:FindFirstChild(name)
		if part and part:IsA("BasePart") then pose[name] = inv * part.CFrame end
	end
	return pose
end

-- Server Sync
RunService.Heartbeat:Connect(function()
	-- The car we are driving, if any. On Heartbeat rather than per frame for
	-- the same reason PuppetSync is: the server relays it to other clients,
	-- and there is no point sending faster than they can draw.
	Vehicle.Sync()

	-- SIXTY A SECOND and no more (BodyDetail.Pace): it was once a frame, so a
	-- screen running at 240 sent, and had passed on, four times the rest's.
	if State.playerPuppet and State.playerPuppet.PrimaryPart and BodyDetail.Pace(syncPace, os.clock(), 60) then
		
		-- WHAT IS IN OUR HANDS NOW, and "" when nothing is. This used to send
		-- the last weapon we HAD held, kept across an empty slot -- so everyone
		-- else went on seeing that weapon's arm pose on us after we had put it
		-- away. "" rather than nil, so the field is plainly there and plainly
		-- empty; Visuals.ApplyRemoteState resolves it to no weapon layer.
		local stats = State.currentWeaponStats
		local weaponName = stats and type(stats.name) == "string" and stats.name or ""

		local pose = nil
		if os.clock() - lastPoseAt >= POSE_INTERVAL then
			lastPoseAt = os.clock()
			pose = measurePose(State.playerPuppet)
		end

		local box, tall = BodyBoxes.Mine()
		PuppetSync:FireServer({
			-- Shared clock, so the receiver can order and interpolate these.
			-- os.clock() would be each machine's own epoch and meaningless
			-- anywhere but the sender.
			T = workspace:GetServerTimeNow(),
			-- Where Visuals PUT the root this frame, not where the part is now:
			-- by Heartbeat the Animator has run, and on a rig whose root part
			-- is not the HumanoidRootPart that can have shifted it.
			CFRAME = State.puppetRootCFrame or State.playerPuppet.PrimaryPart.CFrame,
			LOOK_PITCH = State.faceY or State.cameraY or 0,
			CROUCHED = State.isCrouching or State.isProne,
			GROUNDED = State.isGrounded,
			ANIM = Visuals.lastTargetState,
			ANIM_SPEED = Visuals.lastAnimSpeed,
			WEAPON = weaponName,
			POSE = pose,
			-- Your collision box: from CFRAME to its middle, and how tall it is.
			BOX = box,
			TALL = tall,
		})
	end
	
	
	
end)

--=====================================================================
-- REMOTE PUPPET INTERPOLATION
--=====================================================================
-- Remote puppets used to be snapped straight onto whatever CFrame last
-- arrived. PuppetSync is an UnreliableRemoteEvent fired from a RenderStepped
-- loop, so packets arrive at an irregular rate, out of order, and sometimes
-- not at all -- and every bit of that showed up as jitter.
--
-- Instead each packet goes into a small buffer keyed on the SENDER's clock,
-- and rendering happens at (now - cl_interp), between the two snapshots that
-- bracket it. Standard Source snapshot interpolation.

-- Keyed by Player for players, and by the Puppet itself for an NPC: the
-- same bodies, the same buffer, the same interpolation.
local remoteBuffers = {}   -- [Player | Puppet] = { {t, cf, pitch}, ... } oldest first
local MAX_SNAPSHOTS = 32

local function pushSnapshot(plr, packet)
	local buf = remoteBuffers[plr]
	if not buf then
		buf = {}
		remoteBuffers[plr] = buf
	end

	-- Sender's stamp where there is one. Receive time is the fallback, and it
	-- is strictly worse: a packet delayed in flight carries an OLD pose with a
	-- NEW arrival time, which is exactly the reordering this is meant to undo.
	local t = (type(packet.T) == "number") and packet.T or workspace:GetServerTimeNow()

	-- recv is our own clock at arrival. Pairing it with the sender's stamp is
	-- what lets the render clock below absorb latency instead of fighting it.
	local snapshot = { t = t, recv = os.clock(), cf = packet.CFRAME, pitch = packet.LOOK_PITCH or 0,
		box = typeof(packet.BOX) == "Vector3" and packet.BOX or nil, tall = tonumber(packet.TALL) }

	-- Insert in time order rather than appending: a late packet belongs where
	-- it was sent, not at the end.
	local i = #buf
	while i > 0 and buf[i].t > t do i -= 1 end
	if i > 0 and buf[i].t == t then return end   -- duplicate
	table.insert(buf, i + 1, snapshot)

	while #buf > MAX_SNAPSHOTS do table.remove(buf, 1) end
end

local function puppetOf(plr)
	if typeof(plr) == "Instance" and plr:IsA("Model") then
		return plr.Parent and plr or nil   -- an NPC's puppet is its own key
	end
	local rawBody = workspace:FindFirstChild(plr.UserId .. "RawBody")
	return rawBody and rawBody:FindFirstChild("Puppet") or nil
end

-- Their collision box at renderTime (BodyBoxes): its middle from the root,
-- and how tall. nil: in nobody's way.
local function boxAt(buf, renderTime)
	local a, b
	for i = 1, #buf do
		b = buf[i]
		if b.t >= renderTime then break end
		a = b
	end
	if not (b and b.box and b.tall) then return nil end
	if not (a and a ~= b and a.box and a.tall) then return b.box, b.tall end
	local alpha = math.clamp((renderTime - a.t) / math.max(b.t - a.t, 1e-6), 0, 1)
	return a.box:Lerp(b.box, alpha), a.tall + (b.tall - a.tall) * alpha
end

-- Position at renderTime, or nil when the buffer cannot answer.
local function sampleAt(buf, renderTime)
	if #buf == 0 then return nil end

	-- Ahead of everything we hold: the buffer ran dry.
	if renderTime >= buf[#buf].t then
		local newest = buf[#buf]
		if not Config.cl_extrapolate or #buf < 2 then return newest.cf, newest.pitch end

		local gap = renderTime - newest.t
		if gap > (Config.cl_extrapolateMax or 0.25) then return newest.cf, newest.pitch end

		-- Coast on the last known velocity. Rotation is deliberately NOT
		-- extrapolated: a spinning player would wind up like a top.
		local prev = buf[#buf - 1]
		local dt = newest.t - prev.t
		if dt <= 0 then return newest.cf, newest.pitch end

		local vel = (newest.cf.Position - prev.cf.Position) / dt
		return newest.cf + vel * gap, newest.pitch
	end

	-- Behind everything: hold the oldest rather than guessing backwards.
	if renderTime <= buf[1].t then return buf[1].cf, buf[1].pitch end

	for i = 1, #buf - 1 do
		local a, b = buf[i], buf[i + 1]
		if renderTime >= a.t and renderTime <= b.t then
			local span = b.t - a.t
			local alpha = (span > 0) and ((renderTime - a.t) / span) or 1
			-- CFrame:Lerp slerps the rotation, so a turning player sweeps
			-- through the turn instead of snapping across it.
			return a.cf:Lerp(b.cf, alpha), a.pitch + (b.pitch - a.pitch) * alpha
		end
	end

	local newest = buf[#buf]
	return newest.cf, newest.pitch
end

-- The render clock, in the SENDER's timebase.
--
-- Not GetServerTimeNow() - cl_interp, which is the obvious version and is
-- wrong: that measures the buffer from a clock the packet has already spent
-- its latency travelling under, so the depth actually available is
-- cl_interp MINUS latency. At 100ms of ping and cl_interp 0.1 there is no
-- buffer left at all, every frame extrapolates, and the jitter is back.
--
-- Instead the offset between the two clocks is observed directly from the
-- newest packet (which folds latency in), so the buffer is cl_interp deep no
-- matter how far away the sender is. Smoothed, because a single delayed
-- packet reports a smaller offset and would otherwise yank the clock; snapped
-- when the two disagree wildly, which means the sender respawned, rejoined,
-- or the connection stalled long enough that easing back would take seconds.
local function renderClock(buf, interp)
	local newest = buf[#buf]
	local offset = newest.t - newest.recv

	if not buf.offset or math.abs(offset - buf.offset) > 0.5 then
		buf.offset = offset
	else
		buf.offset += (offset - buf.offset) * 0.1
	end

	return os.clock() + buf.offset - interp
end

local remoteHolding = {}   -- [Player] = true while their last packet named something held
-- NPC BODIES STAND ON THEIR FEET as yours does (Visuals, avi_plantfeet): the
-- server places an NPC's root at a guessed height over its feet (FEET in
-- its packet -- lower crouched), and every client moves it to where the
-- feet of the pose actually playing reach the ground. Without it a crouch
-- (or any pose whose legs differ from the server's guess) floated or sank.
local npcFeet = {}         -- [puppet] = { placed = root height the server used, air = bool, reach = eased }
local lastRemoteUpdate = os.clock()

-- One of them, as it was at the time being drawn. Where it is, every frame;
-- how it holds itself, as often as anyone can see (BodyDetail).
local function drawRemote(plr, buf, interp, dt)
	local renderTime = renderClock(buf, interp)
	-- NPCs' clock is the server's: what time they are being drawn at
	-- is what a shot at one is rewound to (Bullets).
	if not plr:IsA("Player") then State.npcViewTime = renderTime end
	local puppet = puppetOf(plr)
	-- Someone sitting in a car we are drawing is put in their seat by
	-- Vehicle, on the car as it is drawn this frame; their own stream
	-- arrives on a different clock and would shake them about in it.
	if plr:IsA("Player") and Vehicle.RiderDrawn(plr.UserId) then puppet = nil end
	if puppet and puppet.PrimaryPart then
		local cf, pitch = sampleAt(buf, renderTime)
		local due, since, far = false, 0, 0
		if cf then
			local seen, looks
			seen, far, looks = InView.Of(cf.Position)
			due, since = BodyDetail.Due(buf, dt, seen, looks)
		end
		if pitch and plr:IsA("Player") then Spectate.NotePitch(plr, pitch) else buf.pitch = pitch end
		local feet = cf and not plr:IsA("Player") and npcFeet[plr]
		-- (The floor it stands on, as the server has it: its feet go there.)
		local floor = feet and feet.placed and not feet.air and cf.Y - feet.placed or nil
		local at = cf and cf.Position
		-- (Not in the middle of an act -- a climb, clawing at boards: the
		-- legs are lifted on purpose, BodyPose.)
		if feet and feet.placed and not feet.air and Config.avi_plantfeet ~= false
			and puppet:GetAttribute("PoseAct") == nil and puppet:GetAttribute("FreeBody") ~= true then
			if due or not feet.reach then
				local reach = Visuals.FeetBelowRoot(puppet)
				local hip = Visuals.HipHeightOf(puppet)
				if reach and hip then
					reach = math.clamp(reach, hip * 0.3, hip * 1.2)
					feet.reach = feet.reach and (feet.reach + (reach - feet.reach) * (1 - math.exp(-20 * since))) or reach
				end
			end
			if feet.reach then cf = cf + Vector3.new(0, feet.reach - feet.placed, 0) end
		end
		-- A crawler, or one down: its animation may lie it down itself.
		if cf and not plr:IsA("Player") then cf = Visuals.RemoteLie(puppet, cf) end
		if cf then
			-- Aim first, root last: see LookPose.Apply.
			if due then
				BodyPose.Apply(puppet, remoteHolding[plr], since)
				LookPose.Apply(puppet, pitch, remoteHolding[plr], since)
			end
			if plr:IsA("Player") then
				at, floor = BodyBoxes.Place(plr, puppet, cf, boxAt(buf, renderTime))
			end
			-- On the ground that is there under an R15 one: on a slope, lower than its box.
			local over = UpsideDown.OnItsHead(cf)
			puppet.PrimaryPart.CFrame = cf - UpsideDown.Up(FootGround.Lower(puppet, floor, at, dt, over), over)
			-- An NPC's feet are heard from how it is drawn (Sounds), as far
			-- off as any step can be.
			if far <= Sounds.STEPS_HEARD and not plr:IsA("Player") then Sounds.NPCStep(puppet, cf.Position, dt) end
		end
	end

	-- Anything older than the two samples bracketing renderTime is
	-- dead weight; keep one spare for the extrapolation velocity.
	-- Reusing renderTime rather than asking again: renderClock steps
	-- the offset filter, and calling it twice a frame would advance
	-- that filter at double rate.
	while #buf > 2 and buf[2].t < renderTime do table.remove(buf, 1) end
end

-- Each on its own: something wrong with one body (a limb gone from under an
-- animation) is said once, and never leaves the rest standing still.
local remoteTold = {}
local function alone(what, fn, ...)
	local ok, err = pcall(fn, ...)
	if ok or remoteTold[what] then return end
	remoteTold[what] = true
	warn(("[Remote bodies] %s: %s"):format(what, tostring(err)))
end

-- Where an NPC looks, for whoever watches through its eyes.
Spectate.PitchOfNPC = function(puppet)
	local buf, feet = remoteBuffers[puppet], npcFeet[puppet]
	return buf and buf.pitch or feet and feet.pitch or 0
end

local function updateRemotePuppets()
	local interp = Config.cl_interp or 0.1
	local now = os.clock()
	local dt = math.min(now - lastRemoteUpdate, 0.1)
	lastRemoteUpdate = now
	InView.Look()

	for plr, buf in pairs(remoteBuffers) do
		if not plr.Parent then
			remoteBuffers[plr] = nil
			npcFeet[plr] = nil
		elseif #buf > 0 then   -- (else nothing to draw from yet)
			alone("drawing one", drawRemote, plr, buf, interp, dt)
		end
	end
end

Players.PlayerRemoving:Connect(function(plr)
	remoteBuffers[plr] = nil
	remoteHolding[plr] = nil
end)

-- NPC BODIES (NPCServer): the server sends each one's state the way a
-- player's client sends theirs -- root, look pitch, animation state and
-- speed, weapon -- batched, and they are drawn by exactly the code that
-- draws other players. One-shots (reload, melee, death) come on NPCAnim.
task.spawn(function()
	local NPCSync = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("NPCSync", 60)
	if NPCSync then
		local NPCPacket = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("NPCPacket"))
		local function hear(packet, t)
			local puppet, cf, reach, pitch, anim, animSpeed = NPCPacket.Read(packet)
			if not (typeof(puppet) == "Instance" and puppet:IsA("Model") and puppet.Parent and typeof(cf) == "CFrame") then return end
			-- (What is in its hands is on the body: a gun's name is too long
			-- to be said fifteen times a second, NPCPacket.)
			local weapon = puppet:GetAttribute("NPCWeapon")
			if type(weapon) ~= "string" then weapon = "" end
			if Config.cl_interpolateRemotes == false then
				BodyPose.Apply(puppet, remoteHolding[puppet], nil)
				LookPose.Apply(puppet, pitch, remoteHolding[puppet], nil)
				if puppet.PrimaryPart then puppet.PrimaryPart.CFrame = cf end
				if type(t) == "number" then State.npcViewTime = t end
			else
				pushSnapshot(puppet, { T = t, CFRAME = cf, LOOK_PITCH = pitch })
			end
			remoteHolding[puppet] = weapon ~= ""
			local feet = npcFeet[puppet] or {}
			npcFeet[puppet] = feet
			feet.placed, feet.pitch = tonumber(reach), pitch
			-- (Lying, a crawler or one down: no feet to stand it on.)
			feet.air = anim == "Jump" or anim == "Fall" or anim == "Swim"
				or anim == "Prone" or anim == "ProneMove"
				or anim == "Downed" or anim == "DownedMove"
			if feet.air then feet.reach = nil end
			-- Its legs just gone (a crawler, NPCServer's Crawl): blood
			-- thrown on the floor under the hips, once.
			if puppet:GetAttribute("Legless") == true and not feet.legless then
				feet.legless = true
				local torso = puppet:FindFirstChild("Torso") or puppet.PrimaryPart
				if torso then Gore.BodyHit(torso.Position, Vector3.new(0, -1, 0), 150) end
			end
			Visuals.ApplyRemoteState(puppet, anim, animSpeed, weapon)
		end
		NPCSync.OnClientEvent:Connect(function(t, batch)
			if type(batch) ~= "table" then return end
			for _, packet in ipairs(batch) do alone("hearing of one", hear, packet, t) end
		end)
	end
	-- ANY BODY DYING -- a player's (yours too), an NPC's, a dummy's: it
	-- falls as a ragdoll from the pose it is drawn in, pushed by what killed
	-- it (Player/Ragdoll). With avi_ragdolls off, its Death animation, held.
	local BodyDied = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("BodyDied", 60)
	if BodyDied then
		BodyDied.OnClientEvent:Connect(function(puppet, info)
			if typeof(puppet) ~= "Instance" or not puppet.Parent then return end
			info = type(info) == "table" and info or {}
			-- Your own: the viewmodel goes at once, not when the body is
			-- taken away later (Visuals); back with the next body. Only the
			-- body you are in now: a late word about an old one must not
			-- take the viewmodel off the new one.
			if puppet == State.playerPuppet then
				State.dead = true
			end
			-- Stops drawing it from the stream (an NPC's).
			remoteBuffers[puppet] = nil
			npcFeet[puppet] = nil
			remoteHolding[puppet] = nil
			local fun = BodyFun.For(puppet)
			if fun and fun.confetti then alone("confetti", PropFX.Confetti, puppet) end
			-- ONE THAT SHATTERS (an ice zombie: DeathEffect; or all of them, for
			-- fun): it breaks like glass where it stood -- no ragdoll, no pool
			-- (Player/PropFX).
			if puppet:GetAttribute("DeathEffect") == "Shatter" or fun and fun.shatter then
				local okS, errS = pcall(PropFX.ShatterBody, puppet, info)
				if not okS then warn("[PropFX] " .. tostring(errS)) end
				return
			end
			local mine = puppet.Parent.Name == Players.LocalPlayer.UserId .. "RawBody"
			local function fallen(rec)
				if not puppet.Parent then return end
				if not rec then
					Visuals.PlayRemoteDeath(puppet, type(info.weapon) == "string" and info.weapon or "")
				elseif mine then
					-- Your own: the death camera watches it fall.
					Spectate.SetDeathFocus(function() return Ragdoll.TorsoPosition(puppet) end)
				else
					Visuals.ForgetRemote(puppet)
				end
				-- A pool spreading under it once it lands (Player/Gore).
				Gore.Pool(puppet, rec and function() return Ragdoll.TorsoPosition(puppet) end or nil)
			end
			if Config.Values.avi_ragdolls == false then
				fallen(nil)
			else
				-- (Several dying at once lie down a frame apart; yours at once.)
				Ragdoll.Soon(puppet, info, fallen, mine)
			end
		end)
	end
	local NPCAnim = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("NPCAnim", 60)
	if NPCAnim then
		NPCAnim.OnClientEvent:Connect(function(puppet, name, weapon)
			if typeof(puppet) ~= "Instance" or not puppet.Parent then return end
			if name == "Death" then
				remoteBuffers[puppet] = nil
				npcFeet[puppet] = nil
				remoteHolding[puppet] = nil
				Visuals.PlayRemoteDeath(puppet, weapon)
			else
				Visuals.PlayRemoteOneShot(puppet, name, weapon)
			end
		end)
	end
end)

PuppetSync.OnClientEvent:Connect(function(plr, packet)
	if plr == Players.LocalPlayer then return end
	if type(packet) ~= "table" then return end
	
	local rawBody = workspace:FindFirstChild(plr.UserId .. "RawBody")
	local puppet = rawBody and rawBody:FindFirstChild("Puppet")
	if not puppet then return end

	Spectate.NoteRemote(plr, packet)    -- ADD


	if typeof(packet.CFRAME) == "CFrame" and puppet.PrimaryPart then
		if Config.cl_interpolateRemotes == false then
			-- Escape hatch: snap straight to the packet, the old behaviour.
			BodyPose.Apply(puppet, remoteHolding[plr], nil)
			LookPose.Apply(puppet, packet.LOOK_PITCH, remoteHolding[plr], nil)
			puppet.PrimaryPart.CFrame = packet.CFRAME
			BodyBoxes.Place(plr, puppet, packet.CFRAME, packet.BOX, packet.TALL)
		else
			pushSnapshot(plr, packet)
		end
	end

	remoteHolding[plr] = type(packet.WEAPON) == "string" and packet.WEAPON ~= ""

	-- Idempotent, so a dropped packet self-corrects next frame.
	Visuals.ApplyRemoteState(puppet, packet.ANIM, packet.ANIM_SPEED, packet.WEAPON)
end)

-- Its own connection rather than a line in the main render loop, for two
-- reasons: that loop returns early when the local player has no body, and
-- remote puppets still have to move while you are dead or spectating; and
-- updateRemotePuppets is declared below it, so it could not be called from
-- there without a forward declaration.
RunService.RenderStepped:Connect(function()
	BodyBoxes.Draw()
	if Config.cl_interpolateRemotes == false then return end
	updateRemotePuppets()
end)


AnimationSync.OnClientEvent:Connect(function(plr, packet)
	if type(packet) ~= "table" then return end

	if plr == Players.LocalPlayer then
		-- Normally this is our own one-shot coming back off the relay, and we
		-- played it before it ever left -- replaying it here would cut the
		-- animation off and restart it a round trip late.
		--
		-- A SERVER-ORIGINATED one is the exception, and the only way an
		-- item's server hook can reach our own viewmodel: nothing on this
		-- client has played it. replicate = false, or acting on it would send
		-- it straight back out and round the loop again.
		if packet.fromServer then
			Visuals.PlayAnim(packet.track, packet.fade, packet.speed, false)
		end
		return
	end

	local rawBody = workspace:FindFirstChild(plr.UserId .. "RawBody")
	local puppet = rawBody and rawBody:FindFirstChild("Puppet")
	if not puppet then return end

	Visuals.PlayRemoteOneShot(puppet, packet.track, packet.weapon)
end)


InventorySync.OnClientEvent:Connect(function(packet)
	if type(packet) ~= "table" then return end
	-- Rounds out of a gun you walked over (WeaponDropServer): only those.
	if type(packet.gained) == "table" then
		Hud.GainedAmmo(packet.gained.n, Inventory.Gained(State, packet.gained.slot, packet.gained.key, packet.gained.n))
		return
	end

	-- The ammo pools first: ApplyAll ends by reading the held gun's reserve,
	-- which for a gun of an ammo class is its pool.
	Inventory.ApplyPool(State, packet.ammoPool)
	Inventory.ApplyAll(State, packet.slots)

	-- The slot it has you holding -- unless you have switched since (Weapons).
	if type(packet.activeSlot) == "number" then
		Weapons.ServerSlot(packet.activeSlot, tonumber(packet.heard), packet.moved ~= false)
		Inventory.Pull(State)
	end
end)


local function snapTo(pos)
	State.curBodyPos  = pos
	State.prevBodyPos = pos
	State.tickAlpha   = 1
	State.snapRender  = true
end

--=====================================================================
-- RAGDOLL, FOR FUN: `ragdoll [seconds]` -- go limp, get up where you lie
--=====================================================================
-- Your body becomes a ragdoll (Player/Ragdoll) and falls as it is, with
-- the speed you had; everyone else sees it too (RagdollLimp). The camera
-- follows it, turned by the mouse. You get up -- on your feet, over where
-- your body lies -- when the time is up (4 s; 0 for until you say), on
-- Jump after a moment, or on `ragdoll` again. Shot dead while limp, the
-- ragdoll is your corpse. avi_ragdoll_command 0 turns it off.

local RagdollLimp = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("RagdollLimp", 10)
local limp = nil   -- { puppet, untilT, minUntil }

local limpParams = RaycastParams.new()
limpParams.FilterType = Enum.RaycastFilterType.Exclude
limpParams.IgnoreWater = true

local function refreshLimpFilter()
	local ignore = { Ragdoll.Folder(), workspace.CurrentCamera }
	for _, p in ipairs(Players:GetPlayers()) do
		local raw = workspace:FindFirstChild(p.UserId .. "RawBody")
		if raw then table.insert(ignore, raw) end
	end
	local npcs = workspace:FindFirstChild("NPCs")
	if npcs then table.insert(ignore, npcs) end
	limpParams.FilterDescendantsInstances = ignore
end

local function getUp()
	local l = limp
	limp = nil
	State.limp = false
	if not l then return end
	local torso = Ragdoll.TorsoPosition(l.puppet)
	-- Moving as the body was (game time): getting up in mid-fall carries
	-- the fall on, so it cannot be used to land soft.
	local scale = math.max(tonumber(State.timeScale) or 1, 0.01)
	local bodyVel = (Ragdoll.TorsoVelocity(l.puppet) or Vector3.zero) / scale
	Ragdoll.Remove(l.puppet, false)
	if RagdollLimp then RagdollLimp:FireServer(false) end
	local body = State.playerBody
	local landed = false
	if body and body:IsA("BasePart") and torso then
		-- On your feet over where the body lies, when it lies on something:
		-- on that. In the air, where it is.
		refreshLimpFilter()
		-- (Upside down, Flip: on the ceiling.)
		local hit = workspace:Raycast(torso + Flip.Up(2), Flip.Up(-14), limpParams)
		local pos
		if hit and math.abs(torso.Y - hit.Position.Y) < 3.5 then
			pos = Vector3.new(torso.X, hit.Position.Y, torso.Z) + Flip.Up(body.Size.Y / 2 + 0.05)
			landed = true
		else
			pos = torso
		end
		body.CFrame = Flip.Turn(CFrame.new(Flip.Turn(pos)) * CFrame.Angles(0, math.rad(State.cameraX or 0), 0))
		snapTo(pos)
	end
	bodyVel = Flip.Turn(bodyVel)
	if landed then
		State.velocity = Vector3.new(bodyVel.X, 0, bodyVel.Z) * 0.5
	else
		State.velocity = bodyVel
	end
end

-- HURT AS A BODY IS: a limp body that stops hard -- a fall, a wall at
-- speed -- costs what a landing at that speed would (FallDamageServer's
-- curve, over sv_falldamage_safe), through the same report. The stop is
-- the speed lost within LIMP_WINDOW seconds. Not in water, and not when it
-- settles (anchored: a stop that is no impact).
local LIMP_WINDOW = 0.15
local function limpImpact(l, now)
	local vel, settled = Ragdoll.TorsoVelocity(l.puppet)
	if not vel or settled then
		l.samples = {}
		return
	end
	-- Game time: slow motion slows the fall and the stop alike.
	local scale = math.max(tonumber(State.timeScale) or 1, 0.01)
	vel = vel / scale
	l.samples = l.samples or {}
	table.insert(l.samples, { t = now, v = vel })
	while #l.samples > 0 and now - l.samples[1].t > LIMP_WINDOW do table.remove(l.samples, 1) end
	local impact = 0
	for _, s in ipairs(l.samples) do
		if s.v.Magnitude > vel.Magnitude then impact = math.max(impact, (s.v - vel).Magnitude) end
	end
	local safe = tonumber(Config.Values.sv_falldamage_safe) or 52.7
	if impact <= safe or Config.Values.sv_falldamage == false then return end
	if now - (l.lastHurt or 0) < 0.4 then return end
	local torso = Ragdoll.TorsoPosition(l.puppet)
	if torso and Water.Contains(torso) then return end
	l.lastHurt = now
	l.samples = {}
	local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("FallDamage")
	if remote then remote:FireServer(impact) end
	State.lastLandSpeed = impact
	if torso and (tonumber(Config.Values.sv_falldamage_scale) or 1) > 0 then
		local pitch = 0.95 + math.random() * 0.1
		Sounds.PlayAt("falldamage", torso, pitch, Config.Values.cl_falldamageVolume or 1)
		Sounds.Broadcast("falldamage", torso, pitch, 1)
	end
end

local function goLimp(seconds)
	local puppet = State.playerPuppet
	if not (puppet and State.playerBody) then return false, "you have no body" end
	if State.inVehicle then return false, "not while driving" end
	if Config.Values.avi_ragdoll_command == false then return false, "the server has turned it off (avi_ragdoll_command 0)" end
	local rec = Ragdoll.Become(puppet, { vel = Flip.Turn(State.velocity or Vector3.zero) }, { limp = true, keepHeld = true })
	if not rec then return false, "your body could not be made a ragdoll" end
	local now = os.clock()
	limp = { puppet = puppet, untilT = (seconds and seconds > 0) and (now + seconds) or math.huge, minUntil = now + 0.75 }
	State.limp = true
	-- The first-person weapon out of the way: nothing draws it until you are up.
	if State.viewmodel then State.viewmodel:PivotTo(CFrame.new(0, -1e4, 0)) end
	if RagdollLimp then RagdollLimp:FireServer(true, Flip.Turn(State.velocity or Vector3.zero)) end
	return true
end

updateLimp = function(dt)
	local l = limp
	if not l then
		State.limp = false
		return
	end
	local torso = Ragdoll.TorsoPosition(l.puppet)
	if not torso then
		getUp()   -- the ragdoll is gone (fell out of the world)
		return
	end
	limpImpact(l, os.clock())
	-- Where the body lies is where you are: the hull, and what the server
	-- hears, follow it -- getting up starts there, and shots find you there.
	local body = State.playerBody
	if body and body:IsA("BasePart") then body.CFrame = CFrame.new(torso) end
	State.curBodyPos, State.prevBodyPos = torso, torso
	State.puppetRootCFrame = Flip.Turn(CFrame.new(Flip.Turn(torso)) * CFrame.Angles(0, math.rad(State.cameraX or 0), 0))
	State.velocity = Vector3.zero

	-- The camera round the body, turned by the mouse, out of walls.
	local cam = workspace.CurrentCamera
	local rot = Flip.Turn(CFrame.Angles(0, math.rad(State.cameraX or 0), 0) * CFrame.Angles(math.rad(State.cameraY or 0), 0, 0)
		* CFrame.Angles(0, 0, Flip.Roll()))
	local focus = torso + Flip.Up(1.2)
	local out = rot:VectorToWorldSpace(Vector3.new(0, 0, 9))
	refreshLimpFilter()
	local hit = workspace:Spherecast(focus, 0.5, out, limpParams)
	local dist = hit and math.max(hit.Distance - 0.2, 0.5) or out.Magnitude
	cam.CFrame = CFrame.new(focus + out.Unit * dist) * rot
	cam.FieldOfView = Config.Values.fov or 80

	local now = os.clock()
	if now >= l.untilT or (State.spaceHeld and now >= l.minUntil) then getUp() end
end

Config.Command("ragdoll", {
	args = { "number?" },
	help = "ragdoll [seconds] -- go limp and fall as you are (4 s; 0 until you run it again, or press Jump); again to get up",
	run = function(ctx, seconds)
		if State.limp then
			getUp()
			if ctx and ctx.reply then ctx.reply("[ragdoll] up") end
			return true
		end
		local ok, why = goLimp(seconds == nil and 4 or math.clamp(seconds, 0, 120))
		if not ok then return false, why end
		if ctx and ctx.reply then ctx.reply("[ragdoll] limp -- Jump or `ragdoll` to get up") end
		return true
	end,
})

-- Everyone else going limp or getting up (yours is done above).
if RagdollLimp then
	RagdollLimp.OnClientEvent:Connect(function(puppet, on, vel)
		if typeof(puppet) ~= "Instance" or not puppet.Parent then return end
		if puppet == State.playerPuppet then return end
		if on then
			if Config.Values.avi_ragdolls == false then return end
			pcall(Ragdoll.Become, puppet, { vel = typeof(vel) == "Vector3" and vel or Vector3.zero }, { limp = true, keepHeld = true })
		elseif not puppet:GetAttribute("Dead") then
			Ragdoll.Remove(puppet, false)
		end
	end)
end
-- INTO A BODY THE SERVER BUILT for you: the setup the client-driven path runs.
local function enterBody(body)
	if not Character.Adopt(body) then
		warn("[Lifecycle] ADOPT: Character.Adopt failed.")
		return false
	end
	snapTo(body:IsA("BasePart") and body.Position or body:GetPivot().Position)
	for _, v in ipairs(State.playerPuppet:GetDescendants()) do
		if v:IsA("BasePart") then
			v.CanCollide = false
			v.CanQuery = false
			v.CanTouch = false
			v.Massless = true
			v.Anchored = true   -- stops gravity dragging the puppet down
			v.AudioCanCollide = false
		end
	end
	return true
end

-- THE RIGHT BODY, or none: twice a second, whatever the server's word did
-- (GlacierModules/BodyWatch).
local bodyWatch, watchedAt = BodyWatch.New(), 0
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	if t - watchedAt < 0.25 or loadHereBusy or unloadBusy then return end
	watchedAt = t
	local what = BodyWatch.Look(bodyWatch, t, State.playerBody, BodyWatch.Find(workspace, rawBodyName()))
	if what == "leave" then
		clearLocalState()
	elseif what == "enter" then
		local body = BodyWatch.Find(workspace, rawBodyName())
		if body and enterBody(body) then print("[Lifecycle] in the body the server had ready.") end
	end
end)

local adoptions = 0   -- the last word is the one that counts

Lifecycle.OnClientEvent:Connect(function(action, detail, life)
	if action == "DENIED" then
		warn(("[Lifecycle] '%s' refused: not admin, or sv_cheats is 0."):format(tostring(detail)))

	elseif action == "SPAWN_FAILED" then
		warn("[Lifecycle] server could not spawn a body.")

	elseif action == "ADOPT" then
		-- The server built us a body: the one with that number, once it is here
		-- (the last one had the same name, and may still be).
		adoptions += 1
		local mine = adoptions
		task.spawn(function()
			local body = BodyWatch.Await(workspace, rawBodyName(), life, function() RunService.Heartbeat:Wait() end, os.clock, 5,
				function() return adoptions ~= mine end)
			if adoptions ~= mine then return end
			if not body then
				warn("[Lifecycle] ADOPT but the RawBody never replicated.")
				return
			end
			if body ~= State.playerBody and enterBody(body) then print("[Lifecycle] adopted server-spawned body.") end
		end)

	elseif action == "TELEPORT" then
		if not State.playerBody then return end
		if State.playerBody:IsA("BasePart") then
			State.playerBody.CFrame = detail
		else
			State.playerBody:PivotTo(detail)
		end
		-- Kill inherited momentum, or you arrive still carrying your old
		-- velocity and slide out of the spawn box.
		if State.velocity then State.velocity = Vector3.zero end
		snapTo(detail.Position)
	elseif action == "DIED" then
		-- Hand control to the spectator immediately; the corpse lingers
		-- server-side but this client shouldn't still be driving it.
		clearLocalState()
	end
end)
