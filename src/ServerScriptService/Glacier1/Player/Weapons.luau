-- ModuleScript: Weapons  (client)
-- Owns the fire/reload/equip state machine. Input only sets intent flags;
-- everything timed or stateful happens here, at a fixed point in the frame.
--
-- FRAME ORDER -- this is a contract, not a suggestion:
--   Weapons.PreRender(dt)   -- publishes State.recoilViewPunch
--   Visuals.Update(dt)      -- builds the camera from it
--   Weapons.Update(dt)      -- fire/reload state machine
-- If PreRender runs after Visuals, every kick renders a frame late and reads
-- as a flick on the first shot.
--
-- WIRING (in Player, after both modules are required):
--   Visuals.onWeaponEquipped = Weapons.OnEquipped
--   Bullets.onRecoilSync     = Weapons.ApplyRecoilSync
-- Both are callbacks rather than requires because Weapons already requires
-- Visuals and Bullets, so a direct require either way would be circular.
--
-- Per-weapon hooks (all optional), flat on the stats module. These are the
-- WEAPON hooks and they predate the item split, so they stay where they are:
--   OnFire(stats, ctx)     -- ctx.origin / ctx.direction; return false to veto
--   OnReloadStart(stats)
--   OnReloadEnd(stats)
--   OnEquip(stats)
--
-- An ITEM's hooks live in stats.client / stats.server (see ItemRegistry).
-- The trigger routes to whichever the item is: something with a fire rate is
-- fired, and anything else that declares a use is USED -- one press, one
-- request to the server, which is the only side that may act on it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Config  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Recoil  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Recoil"))
local PlayerMods = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PlayerMods"))
local RapidFire = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("RapidFire"))
local State   = require(script.Parent.State)
local Flip = require(script.Parent:WaitForChild("Flip"))
local Visuals = require(script.Parent.Visuals)
local Sounds  = require(script.Parent.Sounds)
local Knife   = require(script.Parent.Knife)
local CardHand = require(script.Parent.CardHand)
local Water   = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Water"))
local Bullets = require(script.Parent.Bullets)
local Scope = require(script.Parent.Scope)
local Reload = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Reload"))
local Shells = require(script.Parent.Shells)
local RoundView = require(script.Parent:WaitForChild("RoundView"))
local ViewSway = require(script.Parent.ViewSway)
local FreeLook = require(script.Parent:WaitForChild("FreeLook"))
local Interact = require(script.Parent.Interact)
local PropBehavior = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PropBehavior"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Players = game:GetService("Players")
local clientUseReady = setmetatable({}, { __mode = "k" })   -- [instance] = GameClock.Now(), for UseCooldown
-- A thing that takes items (UseRequires / UseConsumes) runs its client OnUse
-- only once the server has said yes (UseResult): the server is the one that
-- knows whether you had them. [instance] = os.clock() it stops waiting at.
local awaitingUse = setmetatable({}, { __mode = "k" })

-- The thing's own client code, on this screen only: a terminal's UI, a sound
-- (ReplicatedStorage.GlacierModules.PropBehavior, client.OnUse). Held to its UseCooldown
-- here as the server holds the real use to it.
local function runClientUse(inst)
	local cooldown = tonumber(inst:GetAttribute("UseCooldown")) or 0
	local now = GameClock.Now()   -- a cooldown is game time, as on the server
	if clientUseReady[inst] and now < clientUseReady[inst] then return end
	if cooldown > 0 then clientUseReady[inst] = now + cooldown end
	PropBehavior.Call(inst, "client", "OnUse", {
		instance = inst, player = game:GetService("Players").LocalPlayer, Glacier = Glacier,
	})
end

local function takesItems(inst)
	local function set(v) return type(v) == "string" and v:match("%S") ~= nil end
	return set(inst:GetAttribute("UseRequires")) or set(inst:GetAttribute("UseConsumes"))
end

task.spawn(function()
	local useResult = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("UseResult", 60)
	if not useResult then return end
	useResult.OnClientEvent:Connect(function(inst, accepted, why)
		if typeof(inst) ~= "Instance" then return end
		local waiting = awaitingUse[inst]
		awaitingUse[inst] = nil
		if accepted then
			if waiting and os.clock() <= waiting then runClientUse(inst) end
		else
			Interact.Deny(inst, why)
		end
	end)
end)
local Gamepad = require(script.Parent.Gamepad)
local Input = require(script.Parent.Input)   -- Holdable / SelectSlot (a grenade is not held)
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local WeaponCharge = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponCharge"))
local Classes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Classes"))
local HudMotion = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudMotion"))

local ReloadWeapon = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("ReloadWeapon", 10)
-- Resolved on USE, not at load. WaitForChild here would cache a nil for the
-- whole session if WeaponDropServer happened to publish its remotes after this
-- module was required -- and a nil cached behind an `if remote then` guard
-- fails silently forever, which is indistinguishable from a dead keybind.
local function remote(name)
	local found = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild(name)
	if not found then
		warn(("[Weapons] remote '%s' is missing -- is WeaponDropServer in ServerScriptService.Glacier1?")
			:format(name))
	end
	return found
end

local Weapons = {}

local lastTriggerDown = false

-- THE WEAPON'S STATE, one name for what the hands are doing this frame
-- (State.weaponPhase; Debug shows it): equipping, reloading, using, melee,
-- diving, sprinting, blocked, cycling (between shots) or ready. A trigger
-- PULL only counts in the state it was made in: nothing is saved up and
-- fired later, so a reload, a swap or a dive that ends never lets off a
-- shot by itself -- the press that cuts a shell reload short is spent on
-- that (Update), and a semi-automatic or a pump action fires on the press,
-- never on a held trigger, from every state. (The stuck-trigger loop old
-- engines had with near-zero fire and reload times came from a saved
-- "fire pending" surviving the reload; there is none here, but for the
-- mod menu's, put there on purpose: GlacierModules/RapidFire.)
--
-- The one grace: a pull made in the gap between two shots ("cycling"), at
-- most wp_trigger_buffer seconds before the gun can fire again, fires the
-- moment it can -- so clicking a semi-auto as fast as you can never loses
-- a click by a hair. It goes nowhere else: into any other state, dropped.
local lastPhase = nil
local lastRise = false   -- the pull waiting was made as the gun came up out of a sprint
local pullAt = nil   -- when the trigger was last pulled, until it fires or is dropped

-- However fast a gun is made to fire (a perk, the weapon lab, rapid
-- fire), never more than one shot a frame's worth apart: a near-zero
-- interval cannot fire several times in one step or skip a state.
local MIN_SHOT_GAP = 1 / 60

-- Rebuilt once per frame in PreRender, reused by fire() in the same frame.
-- Reading nine cvars per bullet at 600 RPM is pure waste.
local cfg = nil

-- Throttles the "no salt yet" retry so a client that hasn't been handed its
-- seed doesn't re-enter fire() every single frame while the trigger is held.
local nextSaltComplaint = 0

--=====================================================================
-- HELPERS
--=====================================================================

local function stats()
	return State.currentWeaponStats
end

local function busy()
	local now = State.gameTime
	if now < (State.equipEndTime or 0) then return true, "equipping" end
	if State.isReloading then return true, "reloading" end
	if now < (State.useEndTime or 0) then return true, "using" end
	return false
end

-- A class's attack speed (worn gear: Classes) fires it faster; the server
-- allows the same.
-- Fires without spending a round: the weapon's Bottomless Mag (the weapon
-- lab), or your Infinite Ammo (the mod menu). The server spends none either,
-- and fires one even from an empty magazine.
local function endless(s)
	return (type(s) == "table" and s.bottomless == true)
		or PlayerMods.On(Players.LocalPlayer, "InfiniteAmmo")
end

-- Reloads that never use up the reserve: the mod menu's Unlimited Reserve
-- (the server reloads the same way). `need` rounds, or what the reserve has.
local function takeReserve(item, need)
	if PlayerMods.On(Players.LocalPlayer, "InfiniteReserve") then return need end
	return item and Inventory.TakeReserve(State, item, need) or 0
end

local function fireInterval(s)
	local me = Players.LocalPlayer
	local held = Inventory.Active(State)
	return math.max(60 / math.max(RapidFire.Rate(me, s, held and held.class,
		(s.fireRate or 600) * Classes.SpeedScale(me, s)), 1), MIN_SHOT_GAP)
end

-- BURST FIRE (fireMode = "burst"; burst = { count = 3, delay = 0.3 }): one
-- pull fires `count` rounds at the fire rate, then `delay` seconds pass
-- before the next pull is taken. Anything that takes the hands -- a reload,
-- a swap, a sprint, running dry -- ends a burst where it is.
local burstLeft = 0
local burstReady = 0

local function burstOf(s)
	if type(s) ~= "table" or s.fireMode ~= "burst" then return nil end
	local b = type(s.burst) == "table" and s.burst or {}
	return {
		count = math.clamp(math.floor(tonumber(b.count) or 3), 2, 10),
		delay = math.max(tonumber(b.delay) or 0.3, 0),
	}
end

-- Created lazily: the module can be required before the player has a body,
-- and Recoil.reset on a nil state would throw.
local function recoilState()
	if not State.recoil then
		State.recoil = Recoil.newState()
	end
	return State.recoil
end

local function resetRecoil()
	Recoil.reset(recoilState(), State.gameTime or 0)
end

-- Eye position, NOT cam.CFrame.Position: the camera has viewbob baked in and
-- bob must never move a bullet.
local function eyePosition()
	local body = State.playerBody
	if not body then return nil end
	local base = (State.curBodyPos and State.prevBodyPos)
		and State.prevBodyPos:Lerp(State.curBodyPos, State.tickAlpha)
		or body.Position
	-- eyeHeight: the camera's height, kept under a low ceiling (Visuals).
	return base + Flip.Eyes()
end

--=====================================================================
-- PER-FRAME RECOIL  (runs before Visuals)
--=====================================================================

-- Three values, and they are NOT interchangeable:
--   recoilPunch     -- full punch; the angle bullets travel along
--   recoilViewPunch -- scaled by view_ratio and view_punch_extra; the camera
--   recoilCrosshair -- the residual the crosshair must draw
-- Feeding recoilViewPunch to a bullet silently desyncs it from the server,
-- because the server has no camera and always uses the full punch.
-- THE FIRST-SHOT KICK (recoil.firstShotKick): the CAMERA jolts on the
-- first shot -- every shot of a semi-auto, the first of each burst of an
-- automatic -- and settles back: the view only. The round went where you
-- aimed (the pattern's first point stays zero), and the crosshair shows
-- where the gun still points while the view is up. Up in KICK_RISE
-- seconds, eased all the way back over recoil.kickRecover.
local KICK_RISE = 0.03
local function kickOffset()
	local k = State.firstKick
	if not k then return Vector2.zero end
	local t = (State.gameTime or 0) - k.at
	if t < 0 then return Vector2.zero end
	local envelope
	if t < KICK_RISE then
		local u = t / KICK_RISE
		envelope = 1 - (1 - u) * (1 - u)
	else
		local u = (t - KICK_RISE) / math.max(k.recover, 0.02)
		if u >= 1 then
			State.firstKick = nil
			return Vector2.zero
		end
		envelope = 1 - u * u * (3 - 2 * u)
	end
	return k.amount * envelope
end

local function publishRecoil(st)
	-- The mod menu's No Recoil (PlayerMods): nothing kicks, on screen or in
	-- the aim (fire, below), as the server.
	if PlayerMods.On(Players.LocalPlayer, "NoRecoil") then
		State.firstKick = nil
		State.recoilPunch, State.recoilViewPunch, State.recoilCrosshair = Vector2.zero, Vector2.zero, Vector2.zero
		return
	end
	local kick = kickOffset()
	State.recoilPunch     = st.punch
	State.recoilViewPunch = Recoil.viewPunch(st, cfg) + kick
	State.recoilCrosshair = Recoil.crosshairPunch(st, cfg) - kick
end

local function clearRecoilPublish()
	State.firstKick       = nil
	State.recoilPunch     = Vector2.zero
	State.recoilViewPunch = Vector2.zero
	State.recoilCrosshair = Vector2.zero
	State.spreadDegrees   = 0
end

function Weapons.PreRender()
	cfg = Recoil.readCfg(Config)

	local s = stats()
	if not s then
		clearRecoilPublish()
		return
	end

	-- A NON-WEAPON HAS NO RECOIL, and asking it for some is an error rather
	-- than a zero: Recoil.step reads weapon.recoil.cooldownMul and
	-- weapon.accuracy.recovery directly, both of which an apple simply does
	-- not have. Published as zeroes instead, which is also what the crosshair
	-- should be drawing -- there is no cone to show for a torch.
	--
	-- Nothing is lost by skipping the decay while a non-weapon is out:
	-- OnEquipped resets the recoil state on every swap, so the burst you
	-- fired before reaching for the apple is already gone by the time you
	-- swap back.
	if not (s.recoil and s.accuracy) then
		clearRecoilPublish()
		return
	end

	local st = recoilState()

	-- Unconditional. Decay must run whether or not the player can currently
	-- shoot -- gating it behind the fire checks is what leaves the view stuck
	-- kicked up after a burst, or the index stuck mid-pattern.
	Recoil.step(st, State.gameTime, s, cfg)
	publishRecoil(st)

	-- Crosshair gap shows the authoritative cone, so what the player sees is
	-- what the server will actually roll against.
	State.spreadDegrees = PlayerMods.On(Players.LocalPlayer, "NoSpread") and 0 or math.deg(Recoil.inaccuracy(st, s,
		Visuals.lastSpeed or 0, State.isGrounded, State.isCrouching, Scope.Aimed(s), cfg) * Scope.SpreadScale(s))
end

--=====================================================================
-- FIRING
--=====================================================================

local function fire(s, charge)
	-- The salt seeds every spread vector. Without it the client would roll a
	-- different cone than the server, so refuse before anything is consumed.
	if not State.recoilSalt then
		if State.gameTime >= nextSaltComplaint then
			nextSaltComplaint = State.gameTime + 1
			warn("[Weapons] no recoil salt yet -- shot suppressed; asking the server again.")
			local sync = (game:GetService("ReplicatedStorage"):FindFirstChild("GlacierRemotes") or game:GetService("ReplicatedStorage")):FindFirstChild("RecoilSync")
			if sync then sync:FireServer() end
		end
		State.nextFireTime = State.gameTime + 0.1
		return false
	end

	local eye = eyePosition()
	if not eye then return false end

	local st = recoilState()

	-- Veto hook sees the pre-shot aim, before any state is mutated. Vetoing
	-- after Recoil.fire would consume a pattern index for a shot that never
	-- happened and desync the whole rest of the magazine.
	if type(s.OnFire) == "function" then
		local ctx = {
			origin = eye,
			direction = Recoil.aimCFrame(eye, State.aimX or State.cameraX, State.aimY or State.cameraY, st.punch, State.upsideDown).LookVector,
		}
		local ok, result = pcall(s.OnFire, s, ctx)
		if not ok then
			warn("[Weapons] OnFire error on " .. tostring(s.name) .. ": " .. tostring(result))
		elseif result == false then
			return false
		end
	end

	-- ---- commit ----
	-- InfiniteAmmo (a player attribute the server sets: the mod menu) keeps
	-- the magazine full; the server spends none either.
	if not endless(s) then
		State.currentAmmo = math.max((State.currentAmmo or 0) - 1, 0)
	end
	Inventory.Push(State)   -- ADD: write through, don't wait for unequip
	State.nextFireTime = State.gameTime + fireInterval(s)

	-- PRE-increment shotId; Recoil.fire bumps it internally. Reading it after
	-- offsets every bullet's spread by one seed from the server's.
	local shotId = st.shotId
	local seed   = Recoil.shotSeed(State.recoilSalt, shotId)

	-- Scoped AS THE SHOT IS ROLLED (sent with it: the server rebuilds its
	-- recoil and spread the same way). A bolt action drops out of the scope
	-- as it fires (Scope.OnFire, below), after this. Aimed or scoped, the
	-- recoil pattern is a fraction of the hip's (Recoil.aimScale).
	local scopedShot = Scope.Of(s) ~= nil and Scope.Settled()
	local punch = Recoil.fire(st, State.gameTime, s, cfg, seed, Recoil.aimScale(s, cfg, scopedShot))
	local noRecoil = PlayerMods.On(Players.LocalPlayer, "NoRecoil")
	if noRecoil then punch = Vector2.zero end
	-- The first shot: the camera's kick, if the weapon has one. Every pull of
	-- a semi-auto's trigger is a first shot; an automatic's is the first
	-- after a pause longer than one and a half shots. (Not the recoil
	-- pattern's index: that takes over half a second to settle, so tapped
	-- shots after the first never counted.)
	local gap = State.gameTime - (State.kickLastShot or -math.huge)
	State.kickLastShot = State.gameTime
	local firstShot = not (s.isAuto or burstOf(s) or RapidFire.Forced(Players.LocalPlayer)) or gap > math.max(fireInterval(s) * 1.5, 0.2)
	local rec = s.recoil
	local kickUp = type(rec) == "table" and tonumber(rec.firstShotKick) or nil
	if kickUp and kickUp ~= 0 and firstShot and not noRecoil then
		local side = (tonumber(rec.firstShotKickYaw) or 0) * (math.random() * 2 - 1)
		State.firstKick = {
			amount = Vector2.new(side, kickUp) * Recoil.aimKick(s, cfg, scopedShot),
			at = State.gameTime,
			recover = tonumber(rec.kickRecover) or 0.3,
		}
	end
	publishRecoil(st)

	-- ON THE SIGHTS: aimed down them, a shot goes where the view points as
	-- it is fired -- its recoil as shown, the first-shot kick, a flinch --
	-- since that is where the sights are. Sent as the angles (the server
	-- rebuilds the shot from them and its own recoil, so they carry what the
	-- view shows beyond the recoil).
	local aimed = Scope.Aimed(s)
	-- (With the camera loose, where the cursor is: Player/FreeLook.)
	local yaw, pitch = State.aimX or State.cameraX, State.aimY or State.cameraY
	if aimed then
		local shown = State.cameraPunchShown or State.recoilViewPunch or Vector2.zero
		yaw = State.cameraX - (shown.X - punch.X)
		pitch = State.cameraY + (shown.Y - punch.Y)
	end
	local aimCF = Recoil.aimCFrame(eye, yaw, pitch, punch, State.upsideDown)
	-- In or out of a scope (Player/Scope): its spread, as the server rolls it.
	local moveSpeed = Visuals.lastSpeed or 0
	local inacc = Recoil.inaccuracy(st, s,
		moveSpeed, State.isGrounded, State.isCrouching, aimed, cfg) * Scope.SpreadScale(s)
	if PlayerMods.On(Players.LocalPlayer, "NoSpread") then inacc = 0 end
	local dir   = Recoil.spreadDirection(aimCF, inacc, seed)

	State.spreadDegrees = math.deg(inacc)

	-- The gun gets shoved as well as the camera, and harder the wider the cone
	-- is -- which is mostly how fast you are moving.
	ViewSway.Fire(State.spreadDegrees)

	-- Through a scope its own fire animation (ScopeFire), and a bolt action
	-- comes out of it; aimed down the sights, its FireAim or none.
	local fireAnim = Scope.OnFire(s, fireInterval(s))
	if fireAnim then Visuals.PlayAnim(fireAnim, 0.02, nil, false) end
	Sounds.Push("weapon", "Fire")
	Shells.Fired(s, fireAnim)   -- a spent shell, unless that animation's event throws it
	-- A kick in the hands on a controller, harder for a harder-hitting gun.
	local kick = math.clamp((tonumber(s.damage) or 30) / 100, 0.15, 0.7)
	Gamepad.Rumble(kick, 0.06, false)
	if kick > 0.5 then Gamepad.Rumble(kick * 0.6, 0.05, true) end
	HudMotion.Kick(kick)

	-- dir is for the local tracer only. Bullets puts the BASE angles on the
	-- wire and the server rebuilds direction from its own recoil state, so a
	-- modified client cannot zero its own spread.
	Bullets.Fire(s, eye, dir, shotId, yaw, pitch, seed, charge,
		{ gt = State.gameTime, speed = moveSpeed, scoped = scopedShot, spread = inacc })

	return true
end

--=====================================================================
-- RELOAD
--=====================================================================

local function hasAnim(s, name)
	return type(s.viewmodelAnims) == "table" and s.viewmodelAnims[name] ~= nil
end

-- Room in it, and something to put there.
local function reloadable(s)
	if type(s.magSize) ~= "number" then return false end
	-- (Reload.Wanted: a chambered gun with rounds left takes one more.)
	if not Reload.Wanted(s, State.currentAmmo or 0) then return false end
	return (State.reserveAmmo or 0) > 0 or PlayerMods.On(Players.LocalPlayer, "InfiniteReserve")
end

local function beginReload(s)
	if State.isReloading or not reloadable(s) then return end
	local ammo = State.currentAmmo or 0

	Scope.Out()
	State.isReloading = true
	State.reloadingWeapon, State.reloadingSlot = s.name, State.activeSlot
	local reloading = Inventory.Active(State)
	State.reloadingItem = reloading and reloading.id or nil
	State.reloadCap = Reload.Cap(s, ammo)
	RoundView.ReloadStarted()   -- the round you see back at the reload's event

	if ReloadWeapon then
		ReloadWeapon:FireServer(s.name, State.activeSlot)
	end

	if type(s.OnReloadStart) == "function" then
		pcall(s.OnReloadStart, s)
	end

	-- ONE ROUND AT A TIME (Reload.IsShell): stepped in Weapons.Update.
	if Reload.IsShell(s) then
		local start, each = Reload.ShellTimes(s, Players.LocalPlayer)
		State.shellReload = { nextAt = State.gameTime + start, each = each, loaded = 0 }
		State.reloadEndTime = math.huge
		-- At the reload's pace (a perk's ReloadSpeed), its sounds with it.
		local pace = Reload.SpeedOf(Players.LocalPlayer)
		pace = Visuals.PlayAnim(hasAnim(s, "ReloadStart") and "ReloadStart" or "Reload", 0.05, pace ~= 1 and pace or nil)
		Sounds.Push("weapon", "ReloadStart", pace)
		return
	end

	Shells.Reloaded(s)   -- shells out, unless the Reload animation's event throws them
	-- From empty: its own time (reloadTimeEmpty) and animation (ReloadEmpty).
	local time, empty = Reload.Time(s, ammo, Players.LocalPlayer)
	State.reloadEndTime = State.gameTime + time
	local fromEmpty = empty and hasAnim(s, "ReloadEmpty")
	-- THE ANIMATION LASTS THE RELOAD: played at the pace that fills its time
	-- (reloadTime / reloadTimeEmpty, a perk's ReloadSpeed already in it),
	-- so the mag goes in as the rounds do. reloadAnimFit = false in a
	-- weapon's module plays it as authored (a perk still speeds it up).
	local speed = Reload.SpeedOf(Players.LocalPlayer)
	local pace = Visuals.PlayAnim(fromEmpty and "ReloadEmpty" or "Reload", 0.05, speed ~= 1 and speed or nil, nil, nil,
		s.reloadAnimFit ~= false and time or nil)
	-- ITS SOUND AT THE ANIMATION'S PACE: a reload fitted to a shorter time (a
	-- perk, a fast mag) plays its sound faster too, so the clicks land with
	-- the hands.
	Sounds.Push("weapon", (empty and type(s.sounds) == "table" and s.sounds.ReloadEmpty) and "ReloadEmpty" or "Reload", pace)
end

local function finishReload(s)
	State.isReloading = false

	-- Fresh mag, fresh spray. The server resets on its own reload timer and
	-- pushes a RecoilSync, so both sides re-enter the pattern at index 0.
	resetRecoil()

	-- Out of the player's pool of this gun's ammo class first, then its own
	-- (Inventory.TakeReserve -- the server's reload runs the same rule).
	-- Up to what it holds after this reload: one more with a round chambered.
	local cap = State.reloadCap or s.magSize
	State.reloadCap = nil
	local need = math.max(0, cap - (State.currentAmmo or 0))
	local item = Inventory.Active(State)
	local take = takeReserve(item, need)
	State.currentAmmo = (State.currentAmmo or 0) + take
	Inventory.Push(State)
	Inventory.Pull(State)   -- the reserve shown, from the pool as it now is

	Shells.ReloadFinished(s)   -- the old mag, unless the Reload animation's event drops it

	if type(s.OnReloadEnd) == "function" then
		pcall(s.OnReloadEnd, s)
	end
end

-- A shell-by-shell reload over: full, out of rounds, or stopped (a shot).
-- It can fire again after its finish time; the server is told when it was
-- stopped early, with how many went in.
local function endShellReload(s, stopped)
	local sr = State.shellReload
	State.shellReload = nil
	State.isReloading = false
	State.reloadCap = nil
	local _, _, finish = Reload.ShellTimes(s, Players.LocalPlayer)
	State.reloadEndTime = 0
	State.nextFireTime = math.max(State.nextFireTime or 0, State.gameTime + finish)
	resetRecoil()
	local pace = Reload.SpeedOf(Players.LocalPlayer)
	if hasAnim(s, "ReloadEnd") then pace = Visuals.PlayAnim("ReloadEnd", 0.05, pace ~= 1 and pace or nil) end
	Sounds.Push("weapon", "ReloadEnd", pace)
	if stopped and ReloadWeapon then
		ReloadWeapon:FireServer(s.name, State.activeSlot, "stop", sr and sr.loaded or 0)
	end
	if type(s.OnReloadEnd) == "function" then
		pcall(s.OnReloadEnd, s)
	end
end

-- One round in each shellTime; a pull of the trigger with a round in
-- stops it. THE LAST ONE HAS ITS TIME TOO: it is over the next time round, not
-- as that round goes in -- ReloadEnd played on the same frame wiped out the
-- last ReloadShell, and with one round to load that was all of them.
local function stepShellReload(s, pressed)
	local sr = State.shellReload
	if not sr then return end
	if pressed and (State.currentAmmo or 0) > 0 then
		endShellReload(s, true)
		return
	end
	local guard = 0
	while State.shellReload == sr and State.gameTime >= sr.nextAt and guard < 32 do
		guard += 1
		if (State.currentAmmo or 0) >= (State.reloadCap or s.magSize or 0) then
			endShellReload(s, false)
			return
		end
		local item = Inventory.Active(State)
		local take = takeReserve(item, 1)
		if take <= 0 then
			endShellReload(s, false)
			return
		end
		State.currentAmmo = (State.currentAmmo or 0) + take
		sr.loaded += take
		Inventory.Push(State)
		Inventory.Pull(State)
		local pace = Reload.SpeedOf(Players.LocalPlayer)
		pace = Visuals.PlayAnim(hasAnim(s, "ReloadShell") and "ReloadShell" or "Reload", 0.03, pace ~= 1 and pace or nil)
		Sounds.Push("weapon", "ReloadShell", pace)
		sr.nextAt += sr.each
	end
end

--=====================================================================
-- USE
--=====================================================================

-- USING an item, as opposed to firing a weapon: eating, lighting a torch,
-- applying a bandage.
--
-- The client's half is a window and an animation. THE SERVER DECIDES what
-- actually happens, because everything an item is interesting for -- health,
-- hunger, what is left in your slots -- is the server's to change, and a
-- client that changed it would be changing a number nobody else can see.
--
-- Nothing here waits for the answer, and nothing here predicts one either. A
-- consumed item comes back as an inventory push, through exactly the path a
-- reload correction already takes; predicting the removal would mean undoing
-- it on every refusal, and a refusal is the normal case for "not hungry".
local function beginUse(s)
	-- The window the animation plays in, and the reason busy() blocks a
	-- second press: without it a held trigger sends one request per frame and
	-- the server's cooldown becomes the only thing standing between an apple
	-- and sixty remote calls a second.
	State.useEndTime = State.gameTime + math.max(tonumber(s.useTime) or 0, 0.2)

	local hook = ItemRegistry.ClientHook(s, "OnUseStart")
	local played = false

	if hook then
		local ok, err = pcall(hook, Inventory.Active(State), {
			stats = s,
			slot = State.activeSlot,

			-- THE ITEM'S OWN ANIMATION, by whatever name it gave it.
			--
			-- An item may call its poses anything -- Bite, Swig, Chop -- and
			-- the whole point is that the engine has never heard of them, so
			-- there is nothing to look up: the hook says which, because the
			-- hook is the thing that knows what the item just did.
			--
			-- Handed in rather than reached for. Visuals is a client module
			-- under Player and items live in ReplicatedStorage, so an item
			-- cannot require it -- and should not: this is the entire surface
			-- an item is given, which is what keeps it a surface.
			PlayAnim = function(name, fade, speed)
				if type(name) ~= "string" or name == "" then return end
				played = true
				Visuals.PlayAnim(name, fade or 0.05, speed)
			end,

			PlaySound = function(key)
				if type(key) ~= "string" or key == "" then return end
				Sounds.Push("weapon", key)
			end,
		})
		if not ok then
			warn("[Weapons] OnUseStart error on " .. tostring(s.name) .. ": " .. tostring(err))
		end
	end

	-- The DEFAULT, and only if the hook did not choose for itself. An item
	-- that played its own Bite must not also get the generic Use on top --
	-- two one-shots in the same frame means the second cuts the first off,
	-- which reads as the animation being broken.
	--
	-- Guarded the way Inspect is: an item with no Use pose is a normal item,
	-- not a misconfigured one.
	if not played and s.viewmodelAnims and s.viewmodelAnims.Use then
		Visuals.PlayAnim("Use", 0.05)
	end
	if s.sounds and s.sounds.Use then
		Sounds.Push("weapon", "Use")
	end

	-- A HINT, which the item may use or ignore.
	--
	-- It exists for the four grenade throws: the same pin and four lineups is
	-- most of why grenades are a skill, and without this a lob would need its
	-- own slot, its own key and its own path through the item system. Alt
	-- fire lobs, exactly as CS:GO does it.
	--
	-- A HINT rather than an instruction: the server validates it like
	-- anything else off the wire, and every item that has no opinion about it
	-- never sees it.
	local use = remote("UseItem")
	if use then
		use:FireServer(State.activeSlot, State.trigger2Down and "lob" or nil)
	end
end

--=====================================================================
-- UPDATE
--=====================================================================

-- Which slot is EQUIPPED is decided here on the client (Input writes it on a
-- keypress), and the server needs it to know where `give` should land and what
-- `drop` should throw. Reported on change only -- it is one small packet per
-- weapon swap, not per frame.
local lastReportedSlot

-- The server moves you to a slot itself (a pickup into empty hands, a drop,
-- a pack's hotbar) and says so in its inventory push: what it last said is
-- what it believes, so a slot is sent whenever ours differs from it -- not
-- only when ours changes, which left it believing the old one.
--
-- AND EVERY OTHER PUSH SAYS IT TOO: ammo, a perk, a grenade picked up. One
-- already on its way as you switched still names the gun you had, and put it
-- back in your hands -- the switch key that "did not work". So each report is
-- numbered, and a push says the last one the server had had (`heard`) and
-- whether it moved you itself (`moved`): one that is only behind is not obeyed.
local reports = 0

function Weapons.ServerSlot(slot, heard, moved)
	local behind = heard ~= nil and heard < reports
	if not moved and (behind or State.activeSlot ~= lastReportedSlot)
		and State.activeSlot ~= slot and Inventory.Get(State, State.activeSlot) then
		return
	end
	-- (Hands put away on purpose, slot 0: they stay so until the server moves you.)
	if not moved and State.activeSlot == 0 then return end
	Input.HoldSlot(slot)
	-- (A report still on its way would leave the server on that one: said again.)
	lastReportedSlot = not behind and slot or nil
end

local function reportActiveSlot()
	local slot = State.activeSlot
	if slot == lastReportedSlot then return end
	lastReportedSlot = slot
	reports += 1
	local sync = remote("InventorySync")
	if sync then sync:FireServer({ activeSlot = slot, n = reports }) end
end

-- Drop and pickup are inventory changes, so the SERVER performs them: this
-- only asks. Both are consumed before the no-weapon early return below --
-- picking a rifle up off the floor is exactly what you do with empty hands.
local function serviceInventoryRequests()
	reportActiveSlot()

	if State.dropRequested then
		State.dropRequested = false
		local drop = remote("DropWeapon")
		-- The server cannot read our velocity: the RawBody it would read it
		-- from is anchored and moved by CFrame, so it is always zero there.
		if drop then drop:FireServer(State.activeSlot, State.velocity and Flip.Turn(State.velocity)) end
	end

	if State.useRequested then
		-- Vehicle.Update runs earlier in the frame and clears this when the
		-- press was aimed at a car, so a press that survives to here is
		-- genuinely "pick that up".
		State.useRequested = false

		-- THE THING THE PROMPT NAMED, sent with the request.
		--
		-- The server used to choose for itself, nearest-first, which is a
		-- different answer from the one on screen the moment two guns are
		-- lying near each other: the label said one and the hands took the
		-- other. It still range-checks whatever it is handed and still falls
		-- back to nearest when it is handed nothing, so a client that has not
		-- aimed at anything -- or has prompts turned off -- behaves as before.
		-- A TAGGED thing (GlacierUse) is not a pickup: the server is told
		-- which one, and whatever server code listens on Glacier.On("Used")
		-- decides what using it does. Sent INSTEAD of a pickup, so pressing E
		-- on a door never also grabs the rifle lying in front of it.
		local aimed = Interact.Target()
		if aimed and aimed.kind == "tagged" then
			local use = remote("UseTagged")
			if use then use:FireServer(aimed.instance) end
			-- Its client OnUse: at once, or -- when it takes items -- when the
			-- server says the use went through.
			local inst = aimed.instance
			if takesItems(inst) then
				awaitingUse[inst] = os.clock() + 5
			else
				runClientUse(inst)
			end
			return
		end

		local target = Interact.TargetOfKind("pickup")

		local pickup = remote("PickupWeapon")
		if pickup then pickup:FireServer(target and target.instance or nil) end
	end
end

--=====================================================================
-- CHARGE-UP (WeaponCharge): hold the trigger to charge, let go to fire
--=====================================================================
-- State.charge = { weapon, start, ready } while charging; State.
-- chargeFraction (0..1) for the crosshair's bar. The server is told when
-- charging starts and stops, and times the charge itself.

local chargeRemote = nil
local function chargeSignal(weapon, on)
	chargeRemote = chargeRemote or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ChargeSignal")
	if chargeRemote then chargeRemote:FireServer(weapon, on) end
end

-- Stopped without firing. silent: no cancel sound (a swap, a death -- the
-- weapon it was is no longer the one in hand).
-- QUICK MELEE (+melee): the knife, as Call of Duty's -- with whatever is in
-- your hands, nothing at all included. It stops a reload and a charge, ends
-- a sprint, and holds the trigger for a moment. The gun goes down and a
-- knife comes up and slashes (Player/Knife: sv_melee_knife's model and
-- animation, else a built-in one), lunging at anything in reach; a weapon
-- with a Melee animation of its own swings that instead. The server
-- (MeleeServer) works out what it hit, from where you are looking as the
-- blade lands.
local meleeRemote = nil
local quickMelee   -- below, once endCharge is defined

local function endCharge(silent)
	local c = State.charge
	if not c then return end
	State.charge = nil
	State.chargeFraction = nil
	Sounds.StopHeld()
	Visuals.StopAnim("Charge", 0.15)
	if not silent then Sounds.Push("weapon", "ChargeCancel") end
	chargeSignal(c.weapon, false)
end

local function chargeTrigger(s, triggerDown, pressed)
	local time, minimum, _, maxHold = WeaponCharge.Config(s)
	local c = State.charge
	-- Full Auto (the mod menu): held, it charges again and again.
	local fullAuto = PlayerMods.On(Players.LocalPlayer, "FullAuto")
	if not c then
		if not (pressed or (fullAuto and triggerDown)) then return end
		-- What stops a shot stops a charge from starting.
		if Players.LocalPlayer:GetAttribute("HoldFire") == true then return end
		if (State.waterLevel or 0) >= 3 and Water.GunsBlocked() and Water.IsGun(s) then
			Sounds.Push("weapon", "DryFire")
			return
		end
		if State.gameTime < (State.nextFireTime or 0) then return end
		local item = Inventory.Active(State)
		if item and item.usesAmmo and (State.currentAmmo or 0) <= 0 and not endless(s) then
			Sounds.Push("weapon", "DryFire")
			if Config.wp_autoReloadOnEmpty then beginReload(s) end
			return
		end
		State.charge = { weapon = s.name, stats = s, start = State.gameTime, ready = false }
		State.chargeFraction = 0
		Sounds.HoldWeapon("ChargeStart")
		if s.viewmodelAnims and s.viewmodelAnims.Charge then Visuals.PlayAnim("Charge", 0.1) end
		chargeSignal(s.name, true)
		return
	end

	local heldFor = State.gameTime - c.start
	local fraction = math.clamp(heldFor / time, 0, 1)
	State.chargeFraction = fraction
	if fraction >= 1 and not c.ready then
		c.ready = true
		Sounds.Push("weapon", "ChargeReady")
	end
	-- Held full past maxHold: it goes off by itself.
	local overheld = (maxHold > 0 and heldFor >= time + maxHold) or (fullAuto and fraction >= 1)
	if triggerDown and not overheld then return end

	if fraction >= minimum then
		State.charge = nil
		State.chargeFraction = nil
		Sounds.StopHeld()
		Visuals.StopAnim("Charge", 0.05)
		fire(s, fraction)
	else
		endCharge(false)
	end
end

function Weapons.Update()
	local s = stats()

	local triggerDown = State.triggerDown == true
	local pressedThisFrame = triggerDown and not lastTriggerDown
	lastTriggerDown = triggerDown

	serviceInventoryRequests()

	-- ---- a grenade in hand ----
	-- Put there by the server (a pickup into empty hands, a give): it is
	-- thrown, not held (Input.Holdable, sv_hold_throwables) -- back to the
	-- last thing that can be held, or hands down.
	-- EMPTY HANDS ruled out (sv_select_empty 0: Zombies) -- an empty slot, or
	-- none, is not held either: onto the last gun, or any.
	local emptyBanned = Config.sv_select_empty == false
	local inHand = State.activeSlot and State.activeSlot > 0 and Inventory.Get(State, State.activeSlot)
	if Input.Holdable and State.activeSlot and not State.throwBusy
		and ((State.activeSlot > 0 and not Input.Holdable(State.activeSlot)) or (emptyBanned and not inHand)) then
		local last = State.lastSlot
		if not (last and last > 0 and Input.SelectSlot(last)) then
			local found = false
			for i = 1, Inventory.ActiveCount() do
				if Input.SelectSlot(i) then
					found = true
					break
				end
			end
			-- Nothing that can be held: hands down after all.
			if not found and (State.activeSlot or 0) > 0 then Input.SelectSlot(0, true) end
		end
	end

	-- ---- quick melee ----
	if State.meleeRequested then
		State.meleeRequested = false
		quickMelee(s)
	end
	Knife.Update()
	CardHand.Update()
	if State.meleeUntil and (State.gameTime or 0) >= State.meleeUntil then State.meleeUntil = nil end

	if not s then
		State.reloadRequested = false
		endCharge(true)
		return
	end

	-- PreRender should have built this; guard in case the call order is wrong.
	cfg = cfg or Recoil.readCfg(Config)

	-- ---- reload completion ----
	-- (The slot changes a moment before OnEquipped hears of it: nothing may go
	-- into the gun just taken out.)
	if State.isReloading and State.reloadingSlot ~= nil and State.activeSlot ~= State.reloadingSlot then Weapons.CancelReload() end
	if State.isReloading and State.shellReload then
		stepShellReload(s, pressedThisFrame)
		if not State.isReloading then pressedThisFrame = false end   -- that pull stopped it
	elseif State.isReloading and State.gameTime >= (State.reloadEndTime or 0) then
		finishReload(s)
	end

	local isBusy, busyWhy = busy()

	-- ---- reload request ----
	if State.reloadRequested then
		State.reloadRequested = false
		-- NOTHING TO RELOAD -- full, no rounds left to put in it, or a thing that
		-- takes none: you look it over instead (inspect, below).
		if (not isBusy or busyWhy == "equipping") and not reloadable(s) then
			State.inspectRequested = true
		elseif not isBusy then
			beginReload(s)
			isBusy, busyWhy = busy()
		end
	end
	-- AUTO RELOAD (the mod menu): empty, it starts by itself (and the
	-- server makes it four times as fast: ReloadSpeed).
	if not isBusy and (State.currentAmmo or 0) <= 0 and not endless(s) and type(s.magSize) == "number"
		and PlayerMods.On(Players.LocalPlayer, "AutoReload") then
		beginReload(s)
		isBusy, busyWhy = busy()
	end

	-- ---- the state, and what changing it drops ----
	local phase = busyWhy
		or (State.meleeUntil and "melee")
		or (State.isDiving and "diving")
		or ((State.isSprinting and Config.wp_noFireWhileSprinting ~= false) and "sprinting")
		or ((State.gameTime < (State.sprintOutUntil or 0) and Config.wp_noFireWhileSprinting ~= false) and "raising")
		or (State.gunBlocked and "blocked")
		or (State.gameTime < (State.nextFireTime or 0) and "cycling")
		or "ready"
	-- (The grace for an early pull: only across the gap between shots.)
	-- A sprint the trigger ends (sv_sprint_cancel; Physics) keeps the pull
	-- that ended it, until the gun is up.
	local rising = phase == "raising" or (phase == "sprinting" and Config.sv_sprint_cancel == true and s.slot ~= "melee")
	if phase ~= "cycling" and phase ~= "ready" and not rising then pullAt = nil end
	if pressedThisFrame then pullAt = State.gameTime end
	if rising and pullAt then pullAt = State.gameTime end
	if phase ~= lastPhase then
		-- Into or out of anything but the gap between two shots: a burst
		-- still owed ends there. (A pull is never carried over at all: it
		-- is this frame's press or nothing.)
		if lastPhase ~= nil and phase ~= "cycling" and lastPhase ~= "cycling" then
			burstLeft = 0
		end
		lastPhase = phase
	end
	State.weaponPhase = phase
	if rising then lastRise = true elseif pullAt == nil or pullAt == State.gameTime then lastRise = false end
	-- ---- inspect ----
	-- A press during a reload or a use is dropped: an inspect that fires the
	-- moment a reload ends is not what the player asked for. A press during
	-- the DRAW is kept until the draw ends -- pulling a weapon out and
	-- looking at it is the most natural moment to press the key, and
	-- dropping that press is why the key seemed to work only sometimes.
	if State.inspectRequested then
		State.inspectRequested = false
		local _, why = busy()
		if why == "equipping" or not isBusy then State.inspectQueued = true end
	end
	if State.inspectQueued and not isBusy then
		State.inspectQueued = false
		-- (Not over the sights: the arms are still while you aim.)
		local aiming = State.adsSpec ~= nil and State.scoped == true
		if s.viewmodelAnims and s.viewmodelAnims.Inspect and not aiming then
			Visuals.PlayAnim("Inspect", 0.1)
			Sounds.Push("weapon", "Inspect")
		end
	end
	
	-- ---- trigger ----
	-- A charge stops when anything else takes the hands: a reload, a swap,
	-- a sprint, diving.
	if State.charge and (isBusy or State.isDiving or not WeaponCharge.Is(s) or State.charge.weapon ~= s.name
		or (State.isSprinting and Config.wp_noFireWhileSprinting ~= false)) then
		endCharge(false)
	end
	if isBusy or State.isDiving or State.meleeUntil then
		burstLeft = 0
		return
	end

	-- Sprinting lowers the weapon in most shooters; firing from it feels wrong
	-- and it gives sprint a real cost.
	if State.isSprinting and Config.wp_noFireWhileSprinting ~= false then
		burstLeft = 0
		return
	end
	if phase == "raising" then
		burstLeft = 0
		return
	end

	-- Pushed back against a wall far enough to be lowered (Visuals,
	-- wp_wallBlock): it does not fire until you step back.
	if State.gunBlocked then
		burstLeft = 0
		return
	end

	-- WHAT THE TRIGGER MEANS for the thing in your hands. A weapon is fired;
	-- an apple is used; a rock with neither is carried and does nothing.
	--
	-- Derived from the item's own numbers rather than a `kind` field it would
	-- have to keep in step -- and checked BEFORE the shot path, which would
	-- otherwise take an item with no fireRate straight into a division by a
	-- rate of fire it does not have.
	local action = ItemRegistry.Action(s)
	-- A grenade: the trigger pulls the pin and letting go throws it, which
	-- Throwables does from the buttons themselves.
	if action == "throw" then return end
	if action == "use" then
		-- Press only, never a held trigger: eating is not automatic fire.
		if pressedThisFrame then beginUse(s) end
		return
	end
	if action ~= "fire" then return end

	-- Rapid Fire skips the charge: every round goes full, straight away.
	local skipsCharge = WeaponCharge.Is(s) and RapidFire.SkipsCharge(Players.LocalPlayer)
	if skipsCharge then
		endCharge(true)
	elseif WeaponCharge.Is(s) then
		-- (A pull that ended a sprint, still held, starts it.)
		local waited = lastRise and pullAt ~= nil and triggerDown and State.gameTime - pullAt <= 0.15
		pullAt = nil
		chargeTrigger(s, triggerDown, pressedThisFrame or waited)
		return
	end

	-- A pull this frame -- or one made a moment before the gun could fire
	-- again, still waiting (wp_trigger_buffer).
	local buffer = math.clamp(tonumber(Config.wp_trigger_buffer) or 0.15, 0, 0.5)
	local pulled = pressedThisFrame or (pullAt ~= nil and State.gameTime - pullAt <= (lastRise and math.max(buffer, 0.1) or buffer))
	-- The mod menu's Rapid Fire and Full Auto: held down like an automatic
	-- (a burst gun too, with no wait between bursts). A gun they left stuck
	-- needs no trigger at all.
	local forced = RapidFire.Forced(Players.LocalPlayer)
	local held = Inventory.Active(State)
	if held and RapidFire.Stuck(Players.LocalPlayer, held.class) then pulled = true end
	local burst = not forced and burstOf(s) or nil
	local wantsShot
	if burst then
		if pulled and burstLeft <= 0 and State.gameTime >= burstReady then
			burstLeft = burst.count
			pullAt = nil
		end
		wantsShot = burstLeft > 0
	else
		local auto = s.isAuto or forced
		wantsShot = (auto and triggerDown) or pulled
	end
	if not wantsShot then return end

	-- WEAPONS HELD (HoldFire on you: a game mode's countdown): nothing fires.
	if Players.LocalPlayer:GetAttribute("HoldFire") == true then return end

	-- HEAD UNDER WATER: a gun will not fire (Water.IsGun, sv_water_noguns);
	-- a blade still swings. A click, once per pull.
	if (State.waterLevel or 0) >= 3 and Water.GunsBlocked() and Water.IsGun(s) then
		if pressedThisFrame then Sounds.Push("weapon", "DryFire") end
		return
	end

	if State.gameTime < (State.nextFireTime or 0) then return end

	local item = Inventory.Active(State)
	if item and item.usesAmmo and (State.currentAmmo or 0) <= 0 and not endless(s) then
		burstLeft = 0
		pullAt = nil
		-- Dry fire once per trigger pull, not once per frame.
		if pressedThisFrame then
			Sounds.Push("weapon", "DryFire")
			if Config.wp_autoReloadOnEmpty then
				beginReload(s)
			end
		end
		return
	end

	local shot = fire(s, skipsCharge and 1 or nil)
	if shot then pullAt = nil end
	-- AUTO DROP SHOT (the mod menu): firing on the ground drops you prone.
	if shot and State.isGrounded and not State.isProne and PlayerMods.On(Players.LocalPlayer, "AutoProne") then
		State.isProne, State.isCrouching, State.wantsStand = true, false, false
	end
	if shot and burst then
		burstLeft -= 1
		if burstLeft <= 0 then burstReady = State.gameTime + burst.delay end
	end
end

--=====================================================================
-- PUBLIC
--=====================================================================

-- Called by Visuals via onWeaponEquipped when the active slot changes.
function Weapons.OnEquipped(s)
	endCharge(true)
	burstLeft = 0
	pullAt = nil
	-- SWAPPED AWAY MID-RELOAD: the reload is over. (Not when it is still the
	-- same gun in the same hands and something else you carry has changed.)
	local item = Inventory.Active(State)
	local same = State.isReloading and item ~= nil and s ~= nil and item.id == State.reloadingItem
		and State.activeSlot == State.reloadingSlot and s.name == State.reloadingWeapon
	if not same then Weapons.CancelReload() end
	State.nextFireTime = 0
	-- Or swapping away mid-bite leaves the next weapon "using" for the rest
	-- of the old item's window and refusing to fire.
	State.useEndTime = 0
	lastTriggerDown = true   -- swallow a held trigger across the swap

	-- Switching mid-spray must not carry the index onto the new weapon: its
	-- pattern is a different length and the indices don't correspond.
	resetRecoil()

	if s and type(s.OnEquip) == "function" then
		pcall(s.OnEquip, s)
	end
end

-- Called by Bullets via onRecoilSync whenever the server pushes authoritative
-- recoil state: salt on spawn, and a correction whenever it rejects a shot the
-- client already predicted.
function Weapons.ApplyRecoilSync(packet)
	if type(packet) ~= "table" then return end

	if packet.salt then
		State.recoilSalt = packet.salt
	end

	if packet.shotId == nil then return end

	local st = recoilState()

	-- shotId is the seed basis: if it drifts, every subsequent bullet rolls a
	-- different cone than the server and tracers stop matching hits. This is
	-- the field that actually has to be right.
	st.shotId = packet.shotId

	local idx = packet.index or 0
	st.index = idx
	st.tail = tonumber(packet.tail) or 0
	st.indexAtFire = idx   -- the anchor, not the live value, is what step() reads

	-- Punch is deliberately left to decay on its own rather than being
	-- recomputed. It is at most one pattern step out after a rejected shot,
	-- it is cosmetic on this side (the server owns bullet direction), and any
	-- attempt to reconstruct it would have to guess how much decay the server
	-- applied between the two clocks.
end

quickMelee = function(s)
	if Config.sv_melee == false then return end
	if not State.playerBody then return end
	local now = State.gameTime or 0
	if now < (State.nextMelee or 0) then return end
	State.nextMelee = now + math.max(tonumber(Config.sv_melee_cooldown) or 0.75, 0.2)
	State.meleeStart = now
	State.meleeUntil = now + 0.45
	State.wantsSprint = false
	if State.isReloading then Weapons.CancelReload() end
	if State.charge then endCharge(false) end
	State.meleeAnim = (s and s.viewmodelAnims and s.viewmodelAnims.Melee) and true or false
	local item = s and Inventory.Active(State) or nil
	if State.meleeAnim then Visuals.PlayAnim("Melee", 0.05) end
	-- Sent when the blade lands -- after a lunge, at the end of it.
	Knife.Start(s, function(lunged, pulled)
		meleeRemote = meleeRemote or (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("GlacierMelee")
		if meleeRemote then meleeRemote:FireServer(FreeLook.Look(), lunged == true, pulled == true) end
	end, item and item.class or nil)
end

-- A RELOAD CUT SHORT (a swap, a knife): here, on the server -- which would
-- otherwise finish it and fill the magazine anyway --, on the body and in the
-- ear. What a shell-by-shell one had put in stays in.
function Weapons.CancelReload()
	if State.isReloading and State.reloadingWeapon then
		if ReloadWeapon then ReloadWeapon:FireServer(State.reloadingWeapon, State.reloadingSlot, "cancel") end
		for _, name in ipairs({ "Reload", "ReloadEmpty", "ReloadStart", "ReloadShell", "ReloadEnd" }) do
			pcall(Visuals.StopAnim, name, 0.1)
		end
		Sounds.StopReload()
	end
	State.reloadingWeapon, State.reloadingSlot, State.reloadingItem = nil, nil, nil
	State.isReloading = false
	State.shellReload = nil
	State.reloadCap = nil
	State.reloadEndTime = 0
end

-- Death, respawn, round start.
function Weapons.ResetRecoil()
	endCharge(true)
	resetRecoil()
end

function Weapons.Debug()
	local st = State.recoil
	if not st then
		print("[Weapons] no recoil state yet")
		return
	end
	print(("[Weapons] salt=%s shotId=%d index=%.2f (anchor %.2f) punch=(%.2f, %.2f) cone=%.3f deg")
		:format(tostring(State.recoilSalt), st.shotId, st.index, st.indexAtFire,
			st.punch.X, st.punch.Y, State.spreadDegrees or 0))
end

return Weapons