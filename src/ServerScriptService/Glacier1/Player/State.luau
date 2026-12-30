-- ModuleScript: State
return {
	
	surfaceFriction       = 1,      -- last known ground material friction, 0..1
	brakingWindowElapsed  = 0,      -- grounded time, gates friction
	ladderTimeout         = 0,      -- blocks ladder re-grab after pushing off
	prevCrouchStance      = false,  -- edge detect for the duck-lift trigger
	duckFraction          = 0,      -- 0 standing .. 1 fully ducked (Visuals reads this)
	isDucked              = false,  -- hull has FINISHED shrinking
	isProneStance         = false,
	isInStanceTransition  = false,
	cameraRoll            = 0,      -- degrees (Visuals reads this)
	noclip                = false,
	groundInstance        = nil,
	-- Player Objects
	playerBody = nil,
	playerPuppet = nil,

	-- DRIVING, off the vehicle bind set rather than the walking one. See the
	-- note on the two bind tables in Input.
	vehicleThrottleAxis = 0,
	vehicleSteerAxis = 0,
	vehicleHandbrake = false,
	vehicleExitRequested = false,

	-- WHAT +USE IS LOOKING AT, published for the debug HUD. Nil target with a
	-- reason beside it is the whole point: this system fails by showing
	-- nothing, which is also what it does when there is nothing to show.
	useScans = nil,
	useCandidates = nil,
	useTarget = nil,
	useWhy = nil,
	viewmodel = nil,
	prevBodyPos  = nil,
	curBodyPos   = nil,
	pos = nil,
	stepInterval = 1/60,
	tickAlpha    = 1,
	snapRender   = false,
	recoilPunch = Vector2.zero,
	recoil      = nil,
	
	baseSize = Vector3.new(2, 5, 2),
	gameTime  = 0,
	timeScale = 1,
	-- Movement States
	isSprinting = false,   -- actually sprinting this tick (Physics); wantsSprint is the key
	wantsSprint = false,
	meleeRequested = false, -- +melee pressed (Input); Weapons swings this frame
	meleeStart = nil,       -- game time the swing began (Visuals shoves the gun)
	meleeUntil = nil,       -- the gun does not fire until then
	meleeAnim = false,      -- the weapon has a Melee animation of its own
	knife = nil,            -- the knife swing under way (Player/Knife)
	lunge = nil,            -- { vel, untilTime }: carried at a knife's target (Physics)
	nextMelee = 0,
	sprintLeft = nil,      -- seconds of sprint left, while sv_sprint_time limits it (Physics)
	sprintDry = false,     -- ran out: no sprint until some comes back and the key is pressed again
	isCrouching = false,
	isProne = false,
	ufoMode = false,         -- the mod menu's UFO mode: the grenade key flies you too (Effects)
	ufoFlying = false,       -- ...and it is held right now (Physics flies as noclip, the way you look)
	isDowned = false,        -- the Downed attribute (a game mode's last stand): on your back (Physics, Visuals)
	padDuckHeld = false,     -- a controller's crouch is down (Input); held long enough it goes prone
	padDuckAt = 0,
	padDuckProned = false,
	padDuckKey = false,      -- ...and it is a keyboard's crouch key (mv_crouchStance)
	airDuck = false,         -- that key pressed in the air (or water): held, a crouch-jump
	airDuckWas = false,      -- ...and whether you were crouched already
	padDuckDive = false,     -- ...pressed while sprinting: held mv_diveHoldTime it dives instead
	diveHeld = false,        -- a keyboard crouch pressed while sprinting, waiting to see if it is a dive (Input, Physics)
	diveHeldAt = 0,
	diveRequested = false,   -- Physics makes the dive on its next tick (Config sv_dive)
	diveSwallow = false,     -- the crouch that dived: its release does nothing (you stay prone)
	proneOnLanding = false,  -- prone pressed in the air: lie down on landing (Physics)
	wasProne = false,        -- lying down as of the last tick on the ground (Physics)
	beltVel = nil,           -- the conveyor under you: what it carries you at (Physics, GlacierModules/Conveyors)
	slideVel = nil,          -- the slide under you: the way it takes you
	sliding = false,         -- on a slide, or off its end and still in the air: prone until you land
	slideWasProne = false,   -- you were lying down before it: you stay so after
	landFlat = nil,          -- the pace of a fall that just met a floor (Physics)
	hopGain = 0,             -- speed a jump right now would take off the slope landed on (Physics)
	hopAt = 0,               -- gameTime of that landing
	fallHeld = false,        -- something that is no ground stopped the last tick's fall (Physics)
	standJumpUntil = nil,    -- a jump from prone or a crouch, waiting for you to be fully up (Physics)
	isGrounded = false,
	isJumping = false,
	jumpStartTime = -1e9,   -- gameTime of the last jump; Visuals holds the jump pose 0.31 s from it
	isDiving = false,
	velocity = Vector3.new(),   -- (in your own world: Player/Flip turns it into the real one)
	upsideDown = false,         -- your down is the world's up, just now (Player/Flip)
	lastSafePos = nil,
	stuckTicks = 0,
	dbgWishCalls = 0,
	forwardMoveAxis = 0,   -- -1 (S), 0, or 1 (W)
	sideMoveAxis    = 0,   -- -1 (A), 0, or 1 (D); raw, for vehicle steering

	-- Vehicles. inVehicle gates the whole player sim: when it is true, Physics
	-- does not run and Vehicle owns the RawBody and the camera.
	inVehicle       = false,
	vehicleSeat     = nil,
	vehicleSpeed    = 0,
	vehicleSlip     = 0,
	vehicleGrounded = false,
	-- Ladder
	onLadder = false,
	ladderNormal = Vector3.zAxis,
	-- Water (Physics 1a): 0 dry, 1 feet, 2 waist (swimming), 3 eyes under.
	-- waterJumpUntil/waterJumpPush while hopping out at an edge.
	waterLevel = 0,
	-- Timers
	coyoteTimer = 0,        -- seconds of grace remaining since last grounded
	jumpBufferTimer = 0,    -- seconds of grace remaining since space was pressed
	dbgAirtime = 0,
	dbgJumpHeight = 0,
	stepUpCount = 0,
	-- Input States
	spaceHeld = false,
	cPressTime = 0,
	cIsHeld = false,
	holdThreshold = 0.25,
	wishDir = Vector3.new(),
	duckLift = 0,
	-- Camera & Visuals
	cameraX = 0,
	cameraY = 0,
	isThirdPerson = false,
	-- The main menu's cinematic camera holds the screen (MenuCam): the
	-- body is drawn whole and the first-person weapon kept out of the shot.
	menuShot = false,
	-- The main/pause menu is up (MenuCam, every frame). HUDs hide under it --
	-- the engine's (Hud) and a pack's, which can read this too.
	menuOpen = false,
	-- SELECT A CLASS is up (ClassMenu): as good as the menu, to all of those.
	pickingClass = false,
	currentCamHeight = 2,
	currentPuppetPitch = 0,

	-- Animations
	tracks = {},
	currentTrack = nil,
	vmTracks = {},
	currentVmTrack = nil,

	-- Loadout (UPDATED FOR CS 1.6 STYLE)
	primary = "ak47", 
	secondary = "USP", 
	melee = "Bayonet",
	activeSlot = 1, -- Starts with Slot 1 (Primary) equipped
	currentWeaponStats = nil, -- Holds the data from the weapon module
	-- Held weapon's maxPlayerSpeed as a fraction of sv_maxspeed. Published by
	-- Physics each tick; 1 means no penalty.
	weaponSpeedScale = 1,
	currentAmmo = 0,
	reserveAmmo = 0,
	isShooting = false,       -- True if holding left click
	isReloading = false,
	lastFireTime = 0,         -- Used to calculate fire rate
	
	
	-- weapons
	triggerDown = false,
	reloadRequested = false,
	inspectRequested = false,
	-- Set by Input on a keypress, consumed by Weapons, which fires the remote.
	dropRequested = false,
	useRequested = false,
	useHeld = false,          -- the use key is down (Input); Interact times the hold
	useHoldReload = false,    -- ...and it is the controller's tap-to-reload one

	-- CS:GO jump fatigue. Only read when sv_stamina is on; 0 is "rested".
	stamina = 0,
	nextFireTime = 0,
	reloadEndTime = 0,
	equipEndTime = 0,
}

