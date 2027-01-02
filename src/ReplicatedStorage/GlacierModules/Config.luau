-- ModuleScript: Config
-- Every tunable in one place. Change at runtime with Config.Set("key", value)
-- from the console; types are coerced from strings automatically.
--
-- Units: 1 stud is roughly 11 GoldSrc units. CS 1.6 cvar values are noted in
-- comments where a setting has a direct counterpart, so it's clear what is
-- faithful and what is a deliberate departure.
--
-- FLAG DISCIPLINE, since the two are easy to conflate:
--   CHEAT      gates a write behind sv_cheats. It does NOT replicate.
--   REPLICATED means the server owns the value and pushes it to clients.
-- Anything the movement simulation reads must be REPLICATED, or a server-side
-- change never reaches the predicting client and validation diverges from
-- prediction. Most sim cvars want both flags.

local RunService = game:GetService("RunService")
local isServer = RunService:IsServer()

local Config = {}

-- Store actual values here so we can separate them from metadata
Config.Values = {}
Config.Defaults = {}    -- pristine values, for `reset`
Config.Flags = {}
Config.Listeners = {}   -- [key] = { fn, fn, ... }
Config.Commands = {}
Config.CommandListeners = {}
Config.RemoteCommands = {}

-- FCVAR enum equivalents
local FCVAR = {
	CLIENT     = 1, -- Client can change freely
	REPLICATED = 2, -- Server enforces; syncs to clients
	CHEAT      = 4, -- Locked behind sv_cheats 1
}

function Config.HasFlag(key, flag)
	return bit32.band(Config.Flags[key] or FCVAR.CLIENT, flag) ~= 0
end

Config.FCVAR = FCVAR

-- RENAMED. Everything to do with a body people see -- the puppet, the avatar laid over it,
-- what it wears, how it falls -- is avi_. What these were called before is still
-- understood wherever a name is given (a saved setting, a bind, a cfg, a pack made for an
-- older Glacier), and is in no list: there is one name for each.
local RENAMED = {
	-- How it stands, moves and is drawn.
	mv_puppetLean = "avi_lean",
	mv_puppetLeanRate = "avi_leanrate",
	cl_lookPose = "avi_look",
	cl_plantFeet = "avi_plantfeet",
	cl_puppetArmsOnly = "avi_armsonly",
	cl_sharedWeaponAnims = "avi_weaponanims",
	cl_noOrient = "avi_noturn",
	cl_hidepuppet = "avi_hide",
	-- R15, and the player's own avatar.
	roblox_r15 = "avi_r15",
	roblox_r15_npcs = "avi_r15_npcs",
	roblox_avataranims = "avi_anims",
	roblox_animspeed = "avi_animspeed",
	roblox_spawneffects = "avi_spawneffects",
	-- Seen by yourself, and close to the camera.
	cl_firstPersonBody = "avi_firstperson",
	spec_firstPersonBody = "avi_spectate_body",
	cl_nearview = "avi_nearview",
	cl_thirdperson_fade = "avi_seethrough",
	cl_thirdperson_fadedist = "avi_seethrough_dist",
	cl_thirdperson_fadeamount = "avi_seethrough_amount",
	cl_thirdperson_fadeinside = "avi_seethrough_inside",
	-- What is on it.
	sv_holsters = "avi_holsters",
	cl_holster_anims = "avi_holster_anims",
	cl_gear_jiggle = "avi_gear_jiggle",
	cl_gear_jiggle_scale = "avi_gear_jiggle_scale",
	cl_gear_sounds = "avi_gear_sounds",
	sv_gear_looks = "avi_gear_looks",
	cl_tail_sway = "avi_tail_sway",
	cl_ear_move = "avi_ear_move",
	sv_hide_handheld = "avi_hide_handheld",
	cl_weather_bodies = "avi_weather",
	-- Falling down.
	cl_ragdolls = "avi_ragdolls",
	cl_ragdoll_time = "avi_ragdoll_time",
	cl_ragdoll_max = "avi_ragdoll_max",
	cl_ragdoll_force = "avi_ragdoll_force",
	cl_ragdoll_friction = "avi_ragdoll_friction",
	sv_ragdoll_command = "avi_ragdoll_command",
}

-- The name a cvar goes by now.
function Config.NameOf(key)
	return RENAMED[key] or key
end

-- (Read by its old name. pairs() goes over the real ones only.)
for _, t in ipairs({ Config.Values, Config.Defaults, Config.Flags }) do
	setmetatable(t, { __index = function(own, key)
		local now = RENAMED[key]
		return now and rawget(own, now)
	end })
end

-- Helper to cleanly define cvars with their flags
local function Define(key, default, flag)
	Config.Values[key] = default
	Config.Defaults[key] = default
	Config.Flags[key] = flag or FCVAR.CLIENT
end

--=====================================================================
-- MOVEMENT  (CS 1.6 / GoldSrc)
--=====================================================================
-- REPLICATED + CHEAT throughout: the client predicts movement locally, so it
-- needs the same numbers the server validates against.

Define("sv_maxspeed", 22.7, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("sv_walkspeed", 11, FCVAR.REPLICATED + FCVAR.CHEAT)
-- SPRINT (Half-Life 2's): its own key, +sprint, beside the walk key rather
-- than instead of it. 29.1 studs/s is HL2's 320 units. sv_sprint 0 turns it
-- off for a mode that wants CS movement and nothing else.
Define("sv_sprint", true, FCVAR.REPLICATED)
Define("sv_sprintspeed", 29.1, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("sv_duckspeed", 7.5, FCVAR.REPLICATED + FCVAR.CHEAT) -- ~0.33x walk
Define("mv_proneSpeed", 9, FCVAR.REPLICATED + FCVAR.CHEAT)

Define("sv_accelerate", 5, FCVAR.REPLICATED + FCVAR.CHEAT)   -- sv_accelerate 5
Define("sv_airaccelerate", 10, FCVAR.REPLICATED + FCVAR.CHEAT)     -- sv_airaccelerate 10
Define("sv_air_max_wishspeed", 2.72, FCVAR.REPLICATED + FCVAR.CHEAT)       -- 30 units
Define("sv_friction", 4, FCVAR.REPLICATED + FCVAR.CHEAT)       -- sv_friction 4
Define("sv_stopspeed", 9.1, FCVAR.REPLICATED + FCVAR.CHEAT)          -- sv_stopspeed 100
-- Ground acceleration scaled by max(sv_maxspeed, target speed), as CS:GO has
-- it, so crouching, walking and heavy weapons get up to speed as quickly as a
-- run. 0 = GoldSrc, where a crouch walk creeps up to its speed for seconds.
Define("mv_csgoAccel", true, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_landFrictionMult", 1.5, FCVAR.REPLICATED + FCVAR.CHEAT)   -- extra bite on the landing tick

Define("sv_gravity", 72.7, FCVAR.REPLICATED)              -- sv_gravity 800
Define("sv_jump_impulse", 24.4, FCVAR.REPLICATED)            -- 268 units; apex = v^2/2g = 4.09 studs
-- AS ABOVE, SO BELOW (UpsideDown): every player falls up and walks on the ceilings, seen on
-- their head and seeing the world on its. The server's to say; one player alone by
-- Glacier.SetUpsideDown, or a trigger (TriggerUpsideDown).
Define("sv_upsidedown", false, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("sv_maxfallspeed", 181, FCVAR.REPLICATED)          -- terminal velocity, 2000 units
Define("sv_stepsize", 1.63, FCVAR.REPLICATED)        -- 18 units

Define("mv_surfOverbounce", 1.0, FCVAR.REPLICATED)        -- 1.0 exactly; anything more mints speed
Define("mv_maxHorizontalSpeed", 0, FCVAR.REPLICATED)      -- 0 = uncapped

-- sv_maxvelocity 3500. Source clamps each AXIS independently rather than the
-- magnitude, so a diagonal legitimately reaches cap * sqrt(2). Distinct from
-- sv_maxfallspeed, which is the tighter terminal-velocity clamp on Y alone.
Define("sv_maxvelocity", 320, FCVAR.REPLICATED + FCVAR.CHEAT)

-- Source steps DOWN only a fraction of max step height; below that you enter
-- air-move and let gravity do it. 1.0 keeps the current glued-to-slopes feel.
Define("mv_stepDownFraction", 1.0, FCVAR.REPLICATED + FCVAR.CHEAT)

-- HandleSlopeBoosting: clamps a clip that RAISES speed back to the incoming
-- magnitude. That gain IS surf, so leaving this false is what keeps surf maps
-- working. Only turn it on for a mode that shouldn't have surf at all.
Define("mv_slopeBoostFix", false, FCVAR.REPLICATED + FCVAR.CHEAT)

-- surface friction  (Source m_surfaceFriction)
-- Source scales BOTH the friction term and ground acceleration by the
-- surface's value, which is why ice is slippery to stop on AND slow to get
-- moving on. Roblox Plastic sits at 0.3 friction, so that is our stand-in for
-- Source's 1.0 reference.
Define("sv_surfacefriction", true, FCVAR.REPLICATED)
Define("mv_surfaceFrictionRef", 0.3, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_minSurfaceFriction", 0.1, FCVAR.REPLICATED + FCVAR.CHEAT) -- floor; ice never goes frictionless

-- edge friction  (sv_edgefriction)
-- Doubled friction when there's nothing under the point ahead of your feet.
-- This is the entire reason Source players stop on a crate rim instead of
-- sliding off it. Set to 1 to disable.
Define("sv_edgefriction", 2.0, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_edgeFrictionDist", 1.45, FCVAR.REPLICATED + FCVAR.CHEAT)   -- 16 units ahead
Define("mv_edgeFrictionHeight", 3.1, FCVAR.REPLICATED + FCVAR.CHEAT)  -- 34 units of probe depth
Define("mv_edgeFrictionOnlyWhenBraking", true, FCVAR.REPLICATED)      -- PB behaviour; GoldSrc applied it always
Define("mv_edgeFrictionAlwaysWhenCrouching", true, FCVAR.REPLICATED)

-- Grounded time before friction is allowed to bite at all. This is what lets
-- a frame-perfect bhop keep all its speed rather than paying one tick.
Define("mv_brakingWindow", 0.015, FCVAR.REPLICATED + FCVAR.CHEAT)

-- stance transitions  (Source TIME_TO_DUCK / TIME_TO_UNDUCK)
-- Ducking is timed on the ground but INSTANT in the air, which is what snaps
-- the feet up in a crouch-jump. Uncrouch inverts it: fast on the ground, slow
-- in the air, so you can't insta-extend to grab a ledge. Set all four to 0
-- for instant, pre-Source stance changes.
Define("mv_crouchTime", 0.4, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_uncrouchTime", 0.2, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_crouchJumpTime", 0.0, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_uncrouchJumpTime", 0.8, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_crouchHeightFrac", 0.6, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_proneHeightFrac", 0.3, FCVAR.REPLICATED + FCVAR.CHEAT)
-- false = speed follows the HULL, so you keep run speed until the duck
-- actually completes (Source). true = speed follows the keypress.
Define("mv_instantCrouchSpeed", false, FCVAR.REPLICATED)

-- ladder
Define("mv_ladderClimbSpeed", 18.2, FCVAR.REPLICATED + FCVAR.CHEAT)  -- 200 units
Define("mv_ladderSideScale", 0.5, FCVAR.REPLICATED + FCVAR.CHEAT)    -- horizontal speed on a ladder, times this: harder to slip off its edge (1 = as Source)
Define("mv_carryScale", 1.2, FCVAR.REPLICATED)   -- leaving a moving floor: its velocity times this is added to yours (1: exactly it; 0: none)
Define("mv_ladderPushOff", 24.5, FCVAR.REPLICATED + FCVAR.CHEAT)     -- 270 units, the jump-off impulse
Define("mv_ladderGrabRange", 0.6, FCVAR.REPLICATED + FCVAR.CHEAT)    -- studs of reach past the hull
Define("mv_ladderTopPush", 6, FCVAR.REPLICATED + FCVAR.CHEAT)      -- climbing out over a ladder's top, carried forward onto the ledge at this
-- LADDER_MOUNT_TIMEOUT. Without it, pushing off re-grabs on the next tick
-- because you're still inside the grab volume.
Define("mv_ladderTimeout", 0.2, FCVAR.REPLICATED + FCVAR.CHEAT)

-- WATER (ReplicatedStorage.GlacierModules.Water, Player/Physics). Source's PM_WaterMove:
-- waist-deep you swim where you look, Jump rises, Crouch sinks, and with no
-- input you drift down; nothing falls in water and nothing sprints. At an
-- edge, Jump with forward held hops you out (the water jump). Units noted
-- are Source's; 1 stud = 11.
Define("sv_terrainwater", true, FCVAR.REPLICATED)                  -- Roblox Terrain water swims, as Water-tagged parts do
Define("sv_swimspeed", 0.8, FCVAR.REPLICATED + FCVAR.CHEAT)        -- of the speed you would walk at (Source's 0.8)
Define("sv_swimup", 9.1, FCVAR.REPLICATED + FCVAR.CHEAT)           -- studs/s Jump or Crouch adds up or down (100 units)
Define("sv_watersink", 4.4, FCVAR.REPLICATED + FCVAR.CHEAT)        -- studs/s you drift down with no input (60 units x 0.8)
Define("sv_waterfriction", 1, FCVAR.REPLICATED + FCVAR.CHEAT)      -- times sv_friction, on every axis
Define("sv_waterjump", 23.3, FCVAR.REPLICATED + FCVAR.CHEAT)       -- studs/s up when hopping out at an edge (256 units)
Define("sv_waterjump_push", 4.5, FCVAR.REPLICATED + FCVAR.CHEAT)   -- studs/s onto the edge meanwhile (50 units)
Define("sv_water_noguns", true, FCVAR.REPLICATED)                  -- a gun will not fire with your head under (blades and grenades do)
Define("cl_underwater_fx", true, FCVAR.CLIENT)                     -- tint, blur and muffle while your view is under
Define("cl_lasers_others", true, FCVAR.CLIENT)                     -- other players' (and NPCs') gun lasers drawn; 0: only yours
Define("cl_menu_fx", true, FCVAR.CLIENT)                           -- menu backgrounds that move (layers, particles, to the music); 0: still

-- REGIONS (ReplicatedStorage.GlacierModules.Regions, Player/RegionFX): each region's
-- lighting, atmosphere, sky and ambience, on your own screen.
Define("cl_regions", true, FCVAR.CLIENT)                           -- 0: no region looks or ambience
Define("cl_region_fade", 2, FCVAR.CLIENT)                          -- seconds to fade from one region's look to the next
Define("cl_ambience_volume", 1, FCVAR.CLIENT)                      -- times volume, for region ambience

Define("sv_noclipspeed", 45, FCVAR.CHEAT)

--=====================================================================
-- MOVEMENT TOGGLES
--=====================================================================

Define("sv_autobunnyhopping", false, FCVAR.REPLICATED + FCVAR.CHEAT)
-- THE CROUCH KEY CHANGES STANCE, as B / Circle on a controller: a tap crouches (or
-- stands; from prone, crouches), held mv_proneHoldTime it goes prone, sprinting it
-- dives. false = the key only crouches, held or toggled (mv_crouchHold), and prone
-- wants a key of its own.
Define("mv_crouchStance", true, FCVAR.CLIENT)
Define("mv_crouchHold", true, FCVAR.CLIENT)               -- with mv_crouchStance off: false = toggle crouch
Define("mv_walkKeyToggle", false, FCVAR.CLIENT)           -- false = hold to walk
Define("mv_crouchSprint", false, FCVAR.REPLICATED)        -- the sprint key works crouched too (crouch speed x sprint/run)
Define("cl_sprintFov", 6, FCVAR.CLIENT)                  -- degrees the view widens at full sprint speed; 0 = none
Define("mv_sprintKeyToggle", false, FCVAR.CLIENT)         -- false = hold to sprint; true = press once, stops when you stop
-- WHICH ONE SHIFT IS. 1, the norm in every mode: Shift sprints and Alt walks
-- slowly, as Half-Life 2, Call of Duty and most games have it. 0: Shift walks
-- and Alt sprints, as CS has it. Changing it SWAPS THE KEYS of +speed and
-- +sprint (Player/Input), so the Controls page always shows what each key
-- really does.
Define("cl_shiftsprint", true, FCVAR.CLIENT)
-- THE GAME MODE'S SAY over that, for everyone while it runs: -1 leaves it
-- to each player (cl_shiftsprint), 1 makes Shift sprint, 0 makes it walk.
-- A mode sets it in Start and puts it back in Stop (Zombies: 1).
Define("mp_shiftsprint", -1, FCVAR.REPLICATED)
-- SPRINT TIME, as Call of Duty has it: seconds of sprint before you run
-- dry (0: as long as you like). Dry, you slow to a run and need
-- sv_sprint_min seconds of it back -- and the key pressed again -- before
-- you can go again; it refills from empty in sv_sprint_recharge seconds.
Define("sv_sprint_time", 0, FCVAR.REPLICATED)
-- QUICK MELEE (+melee, Z): a swing with whatever is in your hands
-- (MeleeServer). The nearest thing alive within range, in front, takes the
-- damage: 150 is a player in one blow, a zombie on round 1 in one and round 2
-- in two. THE SAME EVERYWHERE: no pack or mode sets these.
Define("sv_melee", true, FCVAR.REPLICATED)
Define("sv_melee_damage", 150, FCVAR.REPLICATED)
Define("sv_melee_range", 5, FCVAR.REPLICATED)       -- studs from your eyes (~55 units)
Define("sv_melee_cooldown", 0.75, FCVAR.REPLICATED) -- seconds between swings
-- THE KNIFE (Player/Knife): the weapon whose model comes out and whose Melee
-- animation (else Fire) plays; not installed, or no animation: a built-in
-- knife and slash. THE LUNGE: something in front, in sight, within
-- sv_melee_lunge studs (0: none) and you are carried at it at
-- sv_melee_lunge_speed, the blade landing when you get there.
Define("sv_melee_knife", "Bayonet", FCVAR.REPLICATED)   -- (not installed: "Knife", then the built-in one)
Define("sv_melee_lunge", 9, FCVAR.REPLICATED)
Define("sv_melee_lunge_speed", 40, FCVAR.REPLICATED)
-- EVERYONE'S PACE, as a share: every stance, sprint included, after the
-- held weapon's speed. A mode with a slower, heavier feel sets it (Zombies:
-- 0.8, Call of Duty's 190 units against CS's 250).
Define("sv_movescale", 1, FCVAR.REPLICATED)
-- BACKWARDS AND SIDEWAYS, as shares of your speed forwards (Call of Duty:
-- 0.7 and 0.8). 1: the same every way, as CS and Quake have it.
Define("sv_backspeed", 1, FCVAR.REPLICATED)
Define("sv_sidespeed", 1, FCVAR.REPLICATED)
-- AIMED (down the sights or a scope), your speed times this, unless the gun
-- says its own (ads.moveSpeed, scope.moveSpeed). 1: not slowed.
Define("sv_ads_movespeed", 1, FCVAR.REPLICATED)
-- PULLING THE TRIGGER OR AIMING ENDS A SPRINT, as in Call of Duty: the gun
-- comes up in sv_sprint_outtime seconds, then fires (a click made while it
-- is coming up counts). Off, a gun does nothing until you let go of sprint.
Define("sv_sprint_cancel", false, FCVAR.REPLICATED)
Define("sv_sprint_outtime", 0, FCVAR.REPLICATED)    -- seconds after any sprint before a gun fires
Define("sv_sprint_recharge", 3, FCVAR.REPLICATED)
Define("sv_sprint_min", 1, FCVAR.REPLICATED)
-- Per-weapon movement speed (CS:GO MaxPlayerSpeed). Each weapon module may
-- carry maxPlayerSpeed in studs/second; the held weapon's value becomes a
-- ratio of sv_maxspeed and scales every stance with it. A knife runs at the
-- full 250 units, a rifle at 215, a Negev at 150 -- which is what makes
-- switching to the knife to rotate an actual decision. Off = every weapon
-- moves at sv_maxspeed.
Define("mv_weaponSpeed", true, FCVAR.REPLICATED)

Define("mv_canWalk", true, FCVAR.REPLICATED)
Define("mv_canProne", true, FCVAR.REPLICATED)
Define("mv_proneHoldTime", 0.4, FCVAR.REPLICATED)      -- the crouch key (C; B / Circle) held this long goes prone; a tap crouches
-- DOWNED (the player attribute Downed, set by the server: Glacier.SetDowned):
-- on your back, legs out in front, crawling at this pace; no standing,
-- jumping or sprinting until you are back up. A game mode's last stand.
Define("mv_downedSpeed", 3.2, FCVAR.REPLICATED)
-- THE DIVE, as Call of Duty's: sprinting, hold crouch a moment (a tap still
-- crouches), or press prone, or a `dive` key, and you throw yourself forward
-- onto your front and land prone, sliding on what is left of the run. No
-- steering and no firing in the air. sv_dive 0 turns it off for a mode.
Define("sv_dive", true, FCVAR.REPLICATED)
Define("mv_diveHoldTime", 0.12, FCVAR.REPLICATED)       -- how long crouch is held, sprinting, before it dives (0: on the press)
Define("mv_diveForceForward", 30, FCVAR.REPLICATED)     -- studs a second along the run, at least
Define("mv_diveSpeedScale", 1.25, FCVAR.REPLICATED)     -- or the run's own speed times this, if that is more
Define("mv_diveForceUp", 12, FCVAR.REPLICATED)          -- the hop: about a third of a second in the air

Define("mv_coyoteTime", 0.05, FCVAR.REPLICATED)           -- grace after leaving ground
Define("mv_jumpBuffer", 0.05, FCVAR.REPLICATED)           -- early jump press still fires

-- Departure from GoldSrc: lets step-up keep working at supersonic speeds.
Define("mv_scaleStepWithSpeed", true, FCVAR.REPLICATED)

-- Stepping while AIRBORNE. Source only steps in WalkMove, which is why a lip
-- an inch high stops a bhop dead and a seam between two surf brushes ends the
-- run. Airborne steps carry no walkable-surface requirement (there is nothing
-- to stand on) and hand the lift back in full when nothing is under the
-- landing, so clearing an edge never grants height -- only the horizontal
-- progress is kept. A lift that buys no distance is discarded, which is what
-- stops it becoming a way to climb walls -- and one that lands back on the
-- very face that stopped it, too steep to stand on, is refused, which is what
-- stops it climbing a steep slope a step a tick.
Define("mv_airStep", true, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_airStepHeight", 1.63, FCVAR.REPLICATED + FCVAR.CHEAT)  -- 18 units, same as the ground step
-- How steep a blocking surface has to be before an airborne step will try to
-- get over it, as |normal.Y|. 0.3 is about 72 degrees. Anything flatter is a
-- ramp and must be CLIPPED rather than stepped -- clipping along a ramp is
-- what surf is, and stepping over one instead skips it entirely.
Define("mv_airStepMaxNormalY", 0.3, FCVAR.REPLICATED + FCVAR.CHEAT)

-- ROUND CORNERS. You move as a box, and a box catches on every edge: a door
-- frame, a trim, a pillar met a little off. If going up to this many studs to
-- one side would clear what stopped you, you slip round it and keep your
-- speed (Physics, RoundCorner). 0: stopped dead, as Source is.
Define("mv_cornerSlide", 0.25, FCVAR.REPLICATED + FCVAR.CHEAT)

-- Reports, once a second at most, every time the slide resolver costs you more
-- than half your horizontal speed in a single tick -- naming which branch did
-- it and how many planes were involved. The console captures client warnings,
-- so this answers "what just ate my run" without a debug build.
Define("mv_debugStops", false, FCVAR.CLIENT)


--=====================================================================
-- ADVANCED MOVEMENT TECH
--=====================================================================

-- TRICKS THAT TAKE TIMING (Player/Physics; README, Movement tricks). mv_tricks
-- is both of them on or off, a rule in custom games. Official Multiplayer
-- matches have bounces, and no downhill hops.
Define("mv_tricks", true, FCVAR.REPLICATED + FCVAR.CHEAT)
-- DOWNHILL HOPS: jump as you land running down a slope, and this share of
-- what the fall gives along it is yours. 0: none. Within mv_hopWindow seconds
-- of the landing, and best on it: the ground slows you from then on.
Define("mv_hopDownhill", 0.5, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_hopWindow", 0.08, FCVAR.REPLICATED + FCVAR.CHEAT)
-- BOUNCES, as in the older Call of Duty games: fall at mv_bounceMinFall
-- studs/s or more (28: from about 5.5 studs up) onto a face too steep to stand
-- on at a STRAFE ANGLE (a forward or back key with a side one, going the way
-- the two push), and you are thrown up along it with all of your speed, times
-- mv_bounceScale. Run straight at it, you slide off.
Define("mv_bounce", true, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_bounceMinFall", 28, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_bounceScale", 1, FCVAR.REPLICATED + FCVAR.CHEAT)
-- The fastest over the ground either can make you, in studs/s (0: no limit).
Define("mv_trickMaxSpeed", 60, FCVAR.REPLICATED + FCVAR.CHEAT)
-- RAMP SLIDES, as in Source: jump into a slope you could walk up, going faster
-- than this (studs/s; a sprint is about 29), and you slide up it and off its top
-- until you are slower. Slower, you land on it and run on. 0: you always land.
Define("mv_rampSlide", 45, FCVAR.REPLICATED + FCVAR.CHEAT)

-- Accelerated Back Hopping (Source PM_Jump bug). The speed cap correction is
-- applied along the VIEW vector rather than the movement vector, so moving
-- backwards turns a reduction into a gain.
Define("mv_abh", false, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_abhBoostPerc", 0.5, FCVAR.REPLICATED + FCVAR.CHEAT)         -- normal stance
Define("mv_abhBoostPercDucked", 0.1, FCVAR.REPLICATED + FCVAR.CHEAT)   -- ducked/walking: lower cap, more gain

-- Ground strafing. Ducking briefly unglues you from the floor; those airborne
-- frames run air-accel instead of friction.
Define("mv_groundStrafe", false, FCVAR.REPLICATED + FCVAR.CHEAT)   -- off: a speed trick; a mode that wants it turns it on
Define("mv_duckLiftTime", 0.12, FCVAR.REPLICATED + FCVAR.CHEAT)        -- SECONDS of airborne window per duck; 0 also disables it
Define("mv_sgsCapMult", 4, FCVAR.REPLICATED + FCVAR.CHEAT)             -- raises the air cap during lift frames
Define("mv_sgsFrictionMult", 0.3, FCVAR.REPLICATED + FCVAR.CHEAT)      -- friction between notches; 1 = authentic
Define("mv_sgsGraceTime", 0.15, FCVAR.REPLICATED + FCVAR.CHEAT)        -- how long that softening lasts

-- Whether the movement sweeps ignore parts with CanCollide off.
--
-- On is right: it makes the sweeps agree with depenetration, which has always
-- read CanCollide, and it stops decorative non-colliding parts acting as
-- invisible walls. But it is a change in what counts as solid, and a map built
-- against the old behaviour -- a ramp or a smoothing brush left non-colliding
-- because the casts hit it anyway -- loses that surface the moment it goes on.
-- Toggleable so that is one command to confirm rather than a guess.
--
-- Ladders are NOT affected either way: they are searched with their own query
-- that never filters on CanCollide, because a ladder is a thing you walk into.
Define("mv_respectCanCollide", true, FCVAR.REPLICATED + FCVAR.CHEAT)

-- COLLISION FIDELITY. Whether a part that is not a box is collided with as
-- the shape it actually is, or as the box that bounds it.
--
-- Off is the old behaviour and it is not subtle: a WedgePart's bounding box
-- is twice the solid, so the sloped half a player surfs on is empty space the
-- depenetration pass treats as filled -- it ejects you out of a face of the
-- box every tick, which is why surf stopped working. A MeshPart is bounded by
-- its bounding box, so an arch or a pipe is a crate.
--
-- On costs, for each part the bounding box says you are inside AND that is not
-- a box, one question how near it is, and a cast or two where it is near: none
-- in a map of blocks, a handful in a room that is one mesh. Left as a cvar
-- because it changes what is solid, and a map built against the boxes is a map
-- that will feel different.
Define("mv_collisionFidelity", true, FCVAR.REPLICATED)
-- What the movement walks on: boxes and brushes. Meshes and unions, and
-- wedges, lying in the map are left out of the movement's queries (players'
-- and NPCs'); Roblox's own physics still meets them (ReplicatedStorage.GlacierModules.MoveShapes).
-- Not those tagged WalkMesh: Dev Tools, "Walk on mesh". 0: every mesh is walked on.
Define("mv_ignoreMeshes", true, FCVAR.REPLICATED)
Define("mv_ignoreWedges", true, FCVAR.REPLICATED)
-- Other bodies in a player's way: each its collision box (a player's RawBody,
-- an NPC's hull), not the body drawn in it -- not walked into, not stood on
-- (slid off); one walking into you pushes you sideways, never into a wall
-- (Player/BodyBoxes). An NPC's counts this many studs higher, so a horde is
-- not hopped over. 0: walk through them.
Define("mv_playerBlock", true, FCVAR.REPLICATED)
Define("mv_npcBlock", true, FCVAR.REPLICATED)
Define("mv_npcBlockAbove", 3, FCVAR.REPLICATED)

-- 0 = raw input (authentic), 1 = the optimal strafe angle computed for you.
-- Server-owned: this is an aim assist for movement.
Define("mv_strafeAssist", 0, FCVAR.REPLICATED + FCVAR.CHEAT)

--=====================================================================
-- CS:GO JUMP LIMITS  (stamina, PreventBunnyJumping)
--=====================================================================
-- The two things CS:GO added on top of GoldSrc movement, and the reason
-- bunnyhopping does not work there. BOTH SHIP OFF: this engine's surf, ABH
-- and ground-strafe tech all assume a jump you can repeat, and turning either
-- of these on by default would quietly undo work that has been tuned around
-- their absence. Turn them on for CS:GO-accurate movement.
--
-- Modelled on CS:GO's behaviour and named after its cvars. The costs are
-- expressed as a FRACTION of sv_staminamax, and recovery in stamina per
-- second; CS:GO's internal float scaling is not reproduced exactly.

Define("sv_stamina", false, FCVAR.REPLICATED + FCVAR.CHEAT)  -- master toggle
Define("sv_staminamax", 80, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("sv_staminajumpcost", 0.08, FCVAR.REPLICATED + FCVAR.CHEAT)   -- per jump
Define("sv_staminalandcost", 0.05, FCVAR.REPLICATED + FCVAR.CHEAT)   -- per landing
Define("sv_staminarecoveryrate", 60, FCVAR.REPLICATED + FCVAR.CHEAT) -- per second

-- CS:GO's PreventBunnyJumping: horizontal speed is clamped to this multiple of
-- your max speed at the moment you jump, which is what stops a chain of hops
-- compounding. 1.2 is CS:GO's number; 0 disables the clamp entirely.
Define("mv_bunnyJumpCap", 0, FCVAR.REPLICATED + FCVAR.CHEAT)

--=====================================================================
-- SERVER / TICKRATE
--=====================================================================

Define("sv_PhysicsHz", 240, FCVAR.REPLICATED)             -- CS 1.6 ran 100; KZ servers pin theirs
Define("sv_MaxCatchupSteps", 20, FCVAR.REPLICATED)        -- accumulator clamp; raise for 240Hz

--=====================================================================
-- CAMERA
--=====================================================================

Define("fov", 80, FCVAR.CLIENT)
Define("sensitivity", 0.2, FCVAR.CLIENT)

-- MOUSE, the Half-Life set. sensitivity above is the overall figure; these are
-- the per-axis trims that go with it, and they are the options a settings menu
-- is expected to have.
Define("m_yaw", 1, FCVAR.CLIENT)          -- horizontal multiplier
Define("m_pitch", 1, FCVAR.CLIENT)        -- vertical multiplier
Define("m_invert", false, FCVAR.CLIENT)   -- HL's "Reverse mouse"

-- HL's "Mouse filter": each frame's delta is averaged with the last one.
--
-- Off by default and it should stay off for anyone aiming. It exists because
-- it is the option people look for, and because saying what it does is more
-- useful than pretending the engine has no opinion: it halves the effect of a
-- single noisy sample at the cost of half a frame of latency on every real
-- one.
--
-- There is deliberately no "raw input" toggle. Roblox reports mouse movement
-- as a relative delta with no acceleration or ballistics applied, so raw input
-- is the only mode there is -- a switch would be a lie either way round.
Define("m_filter", false, FCVAR.CLIENT)

-- A CONTROLLER (Player/Gamepad). Source called its stick settings joy_*, and
-- so does this. The buttons are ordinary binds; these are the sticks.
Define("joy_enable", true, FCVAR.CLIENT)            -- off: the pad's sticks do nothing
Define("joy_lookspeed", 260, FCVAR.CLIENT)          -- degrees a second, stick fully over
Define("joy_pitchscale", 0.7, FCVAR.CLIENT)         -- up/down speed as a share of left/right
Define("joy_response_look", 2, FCVAR.CLIENT)        -- curve: 1 linear, higher = finer near centre
Define("joy_lookaccel", 1, FCVAR.CLIENT)            -- held at the edge, turning ramps up to (1 + this) times
Define("joy_invert", false, FCVAR.CLIENT)
Define("joy_deadzone_move", 0.15, FCVAR.CLIENT)     -- left stick, share of its travel
Define("joy_deadzone_look", 0.12, FCVAR.CLIENT)     -- right stick
Define("joy_sprintToggle", true, FCVAR.CLIENT)      -- the stick click sprints until you stop
Define("joy_vibration", 0.6, FCVAR.CLIENT)          -- rumble strength, 0 = off
-- Button names in prompts: 0 from the pad connected, 1 Xbox (A B X Y),
-- 2 PlayStation (Cross Circle Square Triangle).
Define("joy_glyphs", 0, FCVAR.CLIENT)

-- AIM ASSIST (Player/AimAssist): controller only, never for a mouse.
Define("joy_aimassist", true, FCVAR.CLIENT)
Define("joy_aimassist_strength", 0.5, FCVAR.CLIENT) -- how much of a target's drift the view follows
Define("joy_aimassist_slowdown", 0.4, FCVAR.CLIENT) -- how much the look stick slows on a target
Define("joy_aimassist_snap", false, FCVAR.CLIENT)
-- TOUCH (Player/Touch): the on-screen controls on a phone or tablet.
Define("cl_touch", 1, FCVAR.CLIENT)              -- 0 never, 1 on a touch screen you last touched, 2 always
Define("cl_touch_sens", 0.3, FCVAR.CLIENT)       -- degrees the view turns per point dragged
Define("cl_touch_scale", 1, FCVAR.CLIENT)        -- the buttons' size
Define("cl_touch_opacity", 0.6, FCVAR.CLIENT)    -- how solid they are drawn
Define("cl_touch_aimassist", true, FCVAR.CLIENT) -- the aim assist for touch (sv_aimassist allowing)
Define("cl_touch_autosprint", true, FCVAR.CLIENT) -- push the stick on past its ring, forwards, to sprint
Define("cl_touch_leftfire", true, FCVAR.CLIENT)  -- a second fire button on the left, over the stick
Define("cl_touch_lefty", false, FCVAR.CLIENT)    -- mirrored: the stick on the right, the buttons on the left   -- aiming (+attack2) turns onto a nearby target
-- The server's say: 0 turns aim assist off for everyone, whatever they chose.
Define("sv_aimassist", true, FCVAR.REPLICATED)

-- NPCS (NPCServer). Source's names where it has them.
Define("ai_disable", false, FCVAR.REPLICATED + FCVAR.CHEAT)       -- freeze every NPC
Define("ai_ignoreplayers", false, FCVAR.REPLICATED + FCVAR.CHEAT) -- NPCs do not see players
Define("ai_showpaths", false, FCVAR.REPLICATED)                   -- every NPC's route drawn live (crowds sharing one in one colour, where it falls short in red)
Define("sv_npc_max", 32, FCVAR.REPLICATED)                        -- alive at once
Define("sv_npc_corpsetime", 15, FCVAR.REPLICATED)                 -- seconds a dead one lies
Define("sv_npc_crowd", 1.2, FCVAR.REPLICATED)                     -- studs of room NPCs keep between their bodies (a horde, not a heap); 0: none
Define("sv_npc_flock", true, FCVAR.REPLICATED)                     -- NPCs close together after the same thing share one route (a crowd moves as one)
Define("sv_npc_flock_spread", 1.0, FCVAR.REPLICATED)              -- studs each keeps to its own side of a route (its lane: a crowd, not a queue); 0: none, and no horde wall to wall either (ai:Tune fill)
Define("sv_npc_spawners", true, FCVAR.REPLICATED)                 -- maps' NPCSpawner parts fill themselves (NPCSpawnerServer)
-- Tell each player, in their console, every hit they take: how much, where,
-- and from whom or what (ScoreServer). For working out where damage comes from.
Define("sv_damagelog", false, FCVAR.REPLICATED)

-- PROPS (PropServer, docs/PROPS.md): things tagged Destructible take damage
-- from bullets and blasts and break at 0; their Behavior modules run.
Define("sv_destructibles", true, FCVAR.REPLICATED)        -- 0: nothing breaks
Define("sv_prop_damage_scale", 1, FCVAR.REPLICATED)       -- every hit on a prop, times this
Define("cl_prop_debris", 1, FCVAR.CLIENT)                 -- how many shards a break throws (0 none, 2 twice)

-- BULLETS THROUGH AND OFF THINGS (ReplicatedStorage.GlacierModules.BulletPath, docs/BULLETS.md).
Define("sv_flinch", 1, FCVAR.REPLICATED)                        -- how hard a hit knocks your view (0: off) (Player/Flinch)
Define("sv_tagging", 0.55, FCVAR.REPLICATED)                    -- your speed just after a hit, as a share (1: not slowed)
Define("sv_tagging_time", 0.4, FCVAR.REPLICATED)                -- seconds it takes to get your speed back
Define("sv_water_bullet_reach", 6, FCVAR.REPLICATED)            -- studs a round goes on under water (at half damage) before it stops; 0: water stops it (BulletPath)
Define("sv_penetration", true, FCVAR.REPLICATED)                       -- 0: every bullet stops at the first thing it hits
Define("sv_penetration_scale", 1, FCVAR.REPLICATED + FCVAR.CHEAT)      -- every weapon's penetration power, times this
Define("sv_penetration_body", 2.5, FCVAR.REPLICATED)                    -- penetration power a body costs a round going through it (a rifle's ~3 gets through one)
Define("sv_collateral_max", 5, FCVAR.REPLICATED)                        -- bodies one round can go through; 0: every round stops in the first
Define("sv_ricochet", true, FCVAR.REPLICATED)                          -- 0: no bullet glances off anything
Define("sv_ricochet_scale", 1, FCVAR.REPLICATED + FCVAR.CHEAT)         -- every weapon's ricochet chance, times this
-- FLYING ROUNDS (BulletPath's flight; docs/BULLETS.md): a gun's bullet
-- travels and drops instead of arriving at once. A weapon can say
-- ballistic = false, and its own bullet = { speed, drop } -- blades never fly.
Define("sv_ballistics", true, FCVAR.REPLICATED)                         -- 0: every gun is hitscan again
Define("sv_bullet_speed", 2200, FCVAR.REPLICATED)                       -- studs/s a round leaves at, for a weapon that does not say
Define("sv_bullet_drag", 0.2, FCVAR.REPLICATED)                         -- air drag: share of a round's speed lost a second, for a weapon that does not say (bullet.drag); 0: none
Define("sv_bullet_drop", 1, FCVAR.REPLICATED)                           -- of sv_gravity, for a weapon that does not say; 0: rounds fly straight
-- How they look (Player/Ballistics).
Define("cl_bullet_trails", true, FCVAR.CLIENT)                          -- a faint trail behind every round in flight
Define("cl_bullet_size", 1, FCVAR.CLIENT)                               -- rounds in flight drawn this many times their size
-- The models every gun uses unless it names its own (bullet.model,
-- shells.model; false on a weapon: the sphere / the brass cylinder): a Model
-- or part at the ReplicatedStorage root -- a pack's Assets. Neither there:
-- the sphere and the cylinder. Turned by their long side (ModelAxis).
Define("sv_bullet_model", "BulletProjectile", FCVAR.REPLICATED)
Define("sv_shell_model", "Case", FCVAR.REPLICATED)
Define("sv_shell_sound", "shell_drop", FCVAR.REPLICATED)                -- a spent shell's tink as it lands (a sound key or an asset id; "" none), unless its gun names its own
Define("cl_camo_motion", 2, FCVAR.CLIENT)                              -- moving camos (Player/CamoMotion): 0 still, 1 only your own gun's, 2 everyone's (one picture for each camo, however many guns; camo_info)
Define("cl_camo_rate", 30, FCVAR.CLIENT)                               -- times a second a moving camo's picture is drawn
Define("cl_shells", true, FCVAR.CLIENT)                                 -- spent shells thrown from guns that throw them
Define("cl_shells_max", 120, FCVAR.CLIENT)                              -- most lying around at once (dropped mags too); past it the oldest goes
Define("cl_magdrop", true, FCVAR.CLIENT)                                -- guns that drop their mag on reload drop it
Define("cl_shells_shootable", true, FCVAR.CLIENT)                       -- rounds knock shells and dropped mags about
Define("cl_scope_hold", true, FCVAR.CLIENT)                             -- alt fire zooms only while held (0: each press a step in, then out)
Define("cl_ads_hold", true, FCVAR.CLIENT)                               -- aiming down the sights while alt fire is held (0: each press toggles)
Define("sv_gunsmith", true, FCVAR.REPLICATED)                          -- the gunsmith on the gun in your hands opens (N); 0: it doesn't, and only a game mode changes guns (presets stay)
Define("sv_attachments", true, FCVAR.REPLICATED)                       -- players change their guns' attachments (the gunsmith, N); 0: only a game mode does
Define("sv_weapon_xp", true, FCVAR.REPLICATED)                        -- guns earn XP and levels from kills, kept in each player's save for the whole game (docs/WEAPON_LEVELS.md)
Define("sv_weapon_xp_scale", 1, FCVAR.REPLICATED + FCVAR.CHEAT)              -- XP a kill gives, times this (Zombies: 0.5)
Define("sv_weapon_unlocks", true, FCVAR.REPLICATED)                    -- attachments and camos wait for the gun's level (ReplicatedStorage.GlacierModules.WeaponLevels); 0: all open
Define("sv_career", true, FCVAR.REPLICATED)                            -- players earn credits and ranks, kept in their save for the whole game (docs/CAREER.md); 0: none of it, and every gun is everybody's
Define("sv_career_scale", 1, FCVAR.REPLICATED + FCVAR.CHEAT)           -- what is paid for a kill, a match, a round, times this (2: a double XP weekend)
Define("sv_custom_pay", 0.5, FCVAR.REPLICATED + FCVAR.CHEAT)           -- the share of XP and credits, weapon XP too, a custom game or a private server pays (1: as an official one; 0: none)
Define("sv_career_unlocks", true, FCVAR.REPLICATED)                    -- guns and camos with a price have to be bought (CareerSettings); 0: all open here
Define("sv_cards", true, FCVAR.REPLICATED)                             -- players earn Essence and cards, kept in their save for the whole game, and take a deck into a mode that plays with them (Zombies; docs/CARDS.md); 0: none of it
Define("sv_bot_friends", true, FCVAR.REPLICATED)                       -- bots (Multiplayer's, Zombies' soldiers) take the name and avatar of an offline friend of somebody playing (docs/HUB.md, Friends); 0: all of them made up
Define("sv_party_max", 6, FCVAR.REPLICATED)                            -- the most friends in a party, who go from game to game together (docs/HUB.md, Parties); 0 or 1: no parties
Define("sv_camos", true, FCVAR.REPLICATED)                             -- players change their guns' camos (the gunsmith); 0: only a game mode does
Define("sv_ads", true, FCVAR.REPLICATED)                                -- every gun with no scope of its own aims down its sights with alt fire (0: only guns whose module has `ads`)
-- Under the health bar, what last hurt you and how much (Player/Hud).
Define("cl_hurtinfo", true, FCVAR.CLIENT)
Define("sv_aimassist_range", 300, FCVAR.REPLICATED) -- studs

-- REPLICATED as well as CHEAT: eye height is a wallhack vector, and CHEAT
-- alone only holds while sv_cheats is 0.
Define("cl_standingCamHeight", 2, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("cl_crouchingCamHeight", 1, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("cl_proneCamHeight", 0.6, FCVAR.REPLICATED + FCVAR.CHEAT)   -- above the prone hull's middle (downed sits 0.7 higher)
-- LYING DOWN the arms in view are raised this far (studs), eased in: at a
-- prone eye their usual place, 1.5 under it, is in the floor.
Define("vm_proneLift", 0.9, FCVAR.CLIENT)
-- The eye at the body's head, standing and crouched, rather than at the fixed
-- heights above -- so crouching lowers the view as far as the head goes. Only
-- your stance moves it, never a reload, a shot or a nod (Player/EyeHeight).
-- mv_camHeadOffset is studs above the head's centre (eye level).
Define("mv_camAtHead", true, FCVAR.REPLICATED)
Define("mv_camHeadOffset", 0.1, FCVAR.REPLICATED)
-- ...but never more than this many studs above or below the fixed height, so
-- a rig or a crouch of odd proportions cannot put the view -- and where shots
-- start -- in the floor or through a wall.
Define("mv_camHeadRange", 1, FCVAR.REPLICATED)
-- Keep the eye under a ceiling the head pokes through (vents, low beams).
-- Bodies are no ceiling, yours least of all. eye_debug says what holds it down.
Define("mv_camCeilingClip", true, FCVAR.REPLICATED)
-- The body leans into its motion, up to this many degrees; 0 = upright.
Define("avi_lean", 12, FCVAR.REPLICATED)
Define("avi_leanrate", 6, FCVAR.REPLICATED)

-- STAIR SMOOTHING (Source's smoothstairs). A step is climbed in one physics
-- tick; the view follows it over about a tenth of a second instead of
-- jolting. _speed is the slowest it catches up, in studs/s (Source's 150
-- units/s); _rate is how much faster it goes per stud it is behind.
Define("cl_smoothstairs", true, FCVAR.CLIENT)
Define("cl_smoothstairs_speed", 13.6, FCVAR.CLIENT)
Define("cl_smoothstairs_rate", 16, FCVAR.CLIENT)

--=====================================================================
-- VIEW BOB  (GoldSrc cvar names)
--=====================================================================

Define("cl_bobEnabled", true, FCVAR.CLIENT)
-- 1 MODERN (Player/ViewBob, HeadBob): the view goes as a head does on a body
-- that walks or runs, a dip for each foot your own body puts down and over
-- whichever leg it stands on, eyes on what is ahead; the weapon swings after it
-- in a wide figure eight and is carried lower as you move; a sprint pose, a lean into strafes, breath (deeper
-- after a sprint), a drop on landings. 0 SOURCE: the HL2/CS:GO viewmodel bob
-- (the cl_bob* below), the camera only punched.
Define("cl_bobStyle", 1, FCVAR.CLIENT)
Define("cl_bob_amount", 1, FCVAR.CLIENT)          -- modern: the weapon's bob, times
Define("cl_bob_camera_amount", 1, FCVAR.CLIENT)   -- modern: the camera's bob and landing drop, times (cl_bobCamera turns it off; less aiming)
Define("cl_bob_movepose", 1, FCVAR.CLIENT)        -- modern: how much lower and closer in the gun is carried as you move; 0 as standing
Define("cl_bob_sprintpose", 1, FCVAR.CLIENT)      -- modern: how far the gun tucks aside sprinting; 0 none
Define("cl_bob_tilt", 1, FCVAR.CLIENT)            -- modern: how far it leans into a strafe
Define("cl_bob_idle", 1, FCVAR.CLIENT)            -- modern: breathing, standing still: the weapon and, a little, the view
Define("cl_bob_rate", 1, FCVAR.CLIENT)            -- modern: stride speed, times
Define("cl_bob_sync", true, FCVAR.CLIENT)         -- modern: each step as your body's own foot comes down; false: a pace by speed
Define("cl_bob", 0.005, FCVAR.CLIENT)                 -- Source coefficient; leave it, the clamp is just above
Define("cl_bobcycle", 0.6, FCVAR.CLIENT)
Define("cl_bobup", 0.5, FCVAR.CLIENT)

Define("cl_rollangle", 1, FCVAR.CLIENT)                  -- degrees of view tilt at full strafe speed; 0 = level
Define("cl_rollspeed", 18.2, FCVAR.CLIENT)
Define("cl_idleScale", 0, FCVAR.CLIENT)

-- Master amplitude over the Source bob term, applied AFTER the (-7,+4) unit
-- clamp so it can exceed it without clipping the sine. 1.0 = Source-exact,
-- which reads as nearly nothing at this FOV and viewmodel distance.
Define("cl_bobamt_vert", 2.5, FCVAR.CLIENT)
Define("cl_bobamt_lat", 2.5, FCVAR.CLIENT)

-- Source translates the gun by only 0.1x the bob and lets the ANGLES carry
-- the motion. Faithful, and invisible here. This scales translation alone,
-- so the angle-dominant character survives while the slide becomes readable.
Define("cl_bobTrans", 3.0, FCVAR.CLIENT)

-- CS:GO lowers the viewmodel while you move (cl_bob_lower_amt, which ships at
-- 21 of 30 there -- it is not a subtle effect in that game). This shipped at 0,
-- so the gun sat at exactly the same height standing still and sprinting.
-- 0.03 is the settle this file's own note recommends; raise toward 0.06 for
-- something closer to CS:GO's droop.
Define("cl_bob_lower_amt", 0.03, FCVAR.CLIENT)

-- Set to walk speed, not 320 units. Source's 320 leaves a running player at a
-- 0.78 ratio, which stretches every cycle by 28%. At walk speed the ratio
-- reaches 1.0 and cl_bobcycle means what it says.
Define("cl_bobMaxSpeed", 22.7, FCVAR.CLIENT)
Define("cl_bobSpeedSlew", 60, FCVAR.CLIENT)           -- Source's 320u/s^2 takes 0.78s to spin up; too slow to feel
Define("cl_bobInAir", true, FCVAR.CLIENT)
Define("cl_bobCamera", true, FCVAR.CLIENT)            -- the camera bobs too (modern: gently, every step; Source style: GoldSrc's)

-- PUNCH_SPRING_CONSTANT / PUNCH_DAMPING from CBasePlayer::DecayPunchAngle.
-- Defined twice, identically, until now -- the second pair simply overwrote
-- the first, so nothing behaved differently; it just read as though one of
-- them meant something else.
Define("cl_punchStiffness", 65, FCVAR.CLIENT)
Define("cl_punchDamping", 9, FCVAR.CLIENT)

--=====================================================================
-- VIEWMODEL
--=====================================================================

Define("viewmodel_offset_x", -0.8, FCVAR.CLIENT)
Define("viewmodel_offset_y", -1.5, FCVAR.CLIENT)
Define("viewmodel_offset_z", 0.25, FCVAR.CLIENT)
Define("vm_pitch", 0, FCVAR.CLIENT)
Define("vm_yaw", 0, FCVAR.CLIENT)
Define("vm_roll", 0, FCVAR.CLIENT)
Define("vp_lockPitch", false, FCVAR.CLIENT)               -- arms stay level when looking up/down

Define("vm_pushback", true)         -- master toggle
Define("vm_pushbackMax", 1.5)       -- studs, hard clamp on retraction
Define("vm_pushbackMargin", 0.25)   -- clearance the muzzle keeps off the surface
Define("vm_pushbackRadius", 0.3)    -- spherecast radius; handles corners/edges
Define("vm_pushbackInSpeed", 30)    -- retract rate (fast)
Define("vm_pushbackOutSpeed", 12)   -- return rate (slower, CS-ish)
-- Swinging something: an arm that would come right past your eyes moves the lot off from
-- them, at most this many studs (Player/ArmsClear; 0 never). Guns stay where they aim.
Define("vm_armclear", 0.8)
Define("vm_pushbackRotate", 28)     -- deg the gun tips muzzle-down at full push (past a third of the way back); 0: it only slides back
Define("wp_wallBlock", 0.6, FCVAR.REPLICATED)   -- share of the full push-back at which a gun against a wall will not fire; 1: always fires

Define("cl_showViewmodelMode", 0, FCVAR.CLIENT)           -- 0 show, 1 hide, 2 serverside
-- YOUR OWN BODY IN FIRST PERSON (Character.UpdateVisibility): 0 nothing,
-- 1 legs, 2 legs and arms, 3 arms. Arms while your hands are empty -- the
-- viewmodel is only drawn while something is held, so these are your arms
-- then, crouching and walking as the body does, with what is worn on them or
-- held in the hand (a sword, a cup, a bracelet). Head and torso, and what is
-- worn on those, never: the camera is inside them.
Define("avi_firstperson", 3, FCVAR.CLIENT)
-- What of your own body or arms comes right up to the camera goes see-through, in first
-- person and third (GlacierModules/NearView). Off unless a player wants it.
Define("avi_nearview", false, FCVAR.CLIENT)
-- How far from the camera, in studs, your avatar's parts start to fade; gone at two fifths
-- of that. In first person (your arms with empty hands; they are 1.1 or more off standing,
-- walking and running), whatever avi_nearview is; and from outside, with that on. 0: never
-- by how near they are.
Define("avi_fadeoutdist", 1, FCVAR.CLIENT)
Define("avi_fadeoutdist_third", 4, FCVAR.CLIENT)
Define("avi_weaponanims", true, FCVAR.CLIENT)             -- puppet reuses viewmodel weapon poses
Define("avi_look", true, FCVAR.CLIENT)                   -- players' arms and heads aim with their view (Player/LookPose)
Define("avi_plantfeet", true, FCVAR.CLIENT)              -- your body's feet stand on the floor in whatever pose plays (a shallow crouch no longer floats)
Define("avi_armsonly", true, FCVAR.CLIENT)                -- the puppet's weapon poses drive the arms only, so crouch/jump/fall show under them (Player/Visuals)

-- Viewmodel sway (master toggle)
Define("vm_sway", true)

-- Rotational lag from mouse movement
Define("vm_lagYaw", -0.010)       -- deg of gun yaw per deg/s of mouse yaw
Define("vm_lagPitch", -0.008)
Define("vm_lagMax", 6)            -- deg clamp, both axes
Define("vm_lagPosX", -0.0022)     -- studs of lateral slide per deg/s
Define("vm_lagPosY", -0.0018)
Define("vm_lagPosMax", 0.35)      -- studs clamp
Define("vm_lagSmooth", 11)        -- response rate; lower = floatier
Define("vm_lagDamp", 0.55)        -- how soon it is still again; 1: never swings past

-- Movement sway
Define("vm_moveSide", 0.020)      -- studs per stud/s of strafe velocity
Define("vm_moveFwd", 0.01)
Define("vm_moveVert", 0.008)
Define("vm_moveRoll", 1.0)        -- deg of bank per stud/s of strafe
Define("vm_moveMax", 0.50)        -- studs clamp per axis
Define("vm_moveRollMax", 15)      -- deg clamp
Define("vm_moveSmooth", 7)

-- Fire kick. CS:GO jolts the VIEWMODEL on every shot, separately from the aim
-- punch it puts on the camera -- this engine had the camera half only, so the
-- gun itself never moved when you pulled the trigger.
--
-- The kick scales with the current inaccuracy cone, and the cone is mostly
-- movement, so firing on the run visibly throws the gun around more than
-- firing planted. That is the velocity connection: it is the same number the
-- crosshair gap is drawn from.
Define("vm_fireKick", 0.055)          -- studs of backward travel per shot, at rest
Define("vm_fireKickPitch", 85)        -- deg of muzzle rise per stud of kick
Define("vm_fireKickYaw", 10)          -- deg of random lateral whip
Define("vm_fireKickRoll", 7)
Define("vm_fireKickFreq", 9)          -- Hz; stiffer than the landing spring
Define("vm_fireKickDamp", 0.5)
Define("vm_fireKickMoveMult", 1.5)    -- extra kick at a full-size cone; 0 = ignore movement
Define("vm_fireKickSpreadRef", 3)     -- degrees of cone that counts as "full"

-- Jump / land impulses
Define("vm_jumpKick", 0.05)       -- studs, downward on takeoff
Define("vm_landDip", 0.0015)      -- studs per stud/s of impact speed
Define("vm_landDipMax", 0.55)
Define("vm_landPitch", 45)        -- deg of pitch per stud of dip
Define("vm_springFreq", 4.5)      -- Hz
Define("vm_springDamp", 0.42)     -- <1 underdamped, gives the bounce back

-- Sprint pose
Define("vm_sprintPose", true)
Define("vm_sprintX", 0.25)
Define("vm_sprintY", -0.18)
Define("vm_sprintZ", 0.15)
Define("vm_sprintPitch", -8)
Define("vm_sprintYaw", 22)
Define("vm_sprintRoll", -12)
Define("vm_sprintBlend", 8)       -- blend rate in/out

--=====================================================================
-- CHARACTER RENDERING
--=====================================================================

--=====================================================================
-- REMOTE INTERPOLATION  (Source cl_interp)
--=====================================================================
-- Remote puppets are rendered in the PAST, between the two snapshots that
-- bracket now - cl_interp, rather than snapped to the newest packet. PuppetSync
-- is unreliable and fires from a RenderStepped loop, so packets arrive at an
-- irregular rate and some never arrive at all -- snapping to each one shows
-- every bit of that as jitter.
--
-- The cost is latency: a remote player is drawn cl_interp seconds behind where
-- they say they are. Hit registration already rewinds, so this does not cost
-- accuracy -- only the size of the lead you have to give a moving target.

Define("cl_interpolateRemotes", true, FCVAR.CLIENT)
Define("cl_interp", 0.1, FCVAR.CLIENT)            -- seconds of buffer
-- Ran dry (a gap longer than cl_interp): coast on the last known velocity for
-- up to this long before freezing. Beyond it, a stale pose beats a wrong one.
Define("cl_extrapolate", true, FCVAR.CLIENT)
Define("cl_extrapolateMax", 0.25, FCVAR.CLIENT)

Define("avi_noturn", false, FCVAR.CLIENT)
Define("avi_hide", false, FCVAR.CLIENT)
Define("cl_showbody", false, FCVAR.CLIENT)           -- draws the collision boxes bodies move as (debug): yours, other players', NPCs'

--=====================================================================
-- WEAPONS
--=====================================================================

Define("wp_noFireWhileSprinting", true, FCVAR.REPLICATED) -- Game mechanic, must be enforced globally
Define("wp_autoReloadOnEmpty", false, FCVAR.CLIENT)       -- CS doesn't
Define("wp_trigger_buffer", 0.15, FCVAR.CLIENT)           -- seconds: a semi-auto clicked this soon before it can fire again fires the moment it can (0 off)
Define("weapon_recoil_scale", 1.5, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("weapon_recoil_variance", 0.0, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("weapon_recoil_cooldown", 0.25, FCVAR.REPLICATED)
Define("weapon_recoil_reset_rate", 14, FCVAR.REPLICATED)
Define("weapon_recoil_decay_exp", 2.0, FCVAR.REPLICATED)
Define("weapon_recoil_decay_lin", 6.0, FCVAR.REPLICATED)
-- A spray longer than the gun's recoil pattern: how much of its climb it
-- holds, swaying, for as long as you fire (0: sinks back to centre).
Define("weapon_recoil_sustain", 0.9, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("weapon_accuracy_delay", 0.15, FCVAR.REPLICATED)
Define("weapon_recoil_view_punch_extra", 0, FCVAR.REPLICATED)
Define("weapon_recoil_view_ratio", 1, FCVAR.REPLICATED)
-- Aimed down the sights or scoped: how much of the recoil pattern a shot
-- gets, and of the first-shot view kick (1 = as from the hip). A gun can
-- say its own: recoil.adsScale, recoil.adsKick.
Define("weapon_recoil_ads_scale", 0.35, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("weapon_recoil_ads_kick", 0.35, FCVAR.REPLICATED)
-- Spread: from the hip, how much moving widens it; aimed or scoped, how
-- much of all of it (1 = as before). The server rolls the same cone.
Define("weapon_spread_move_scale", 0.5, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("weapon_spread_ads_scale", 0.5, FCVAR.REPLICATED + FCVAR.CHEAT)
-- Was the number 1, which made `cl_spray_debug false` fail type coercion.
Define("cl_spray_debug", false, FCVAR.CLIENT + FCVAR.CHEAT)

--=====================================================================
-- DROP / PICKUP
--=====================================================================
-- REPLICATED throughout: the server owns every inventory change, and the
-- client only needs these to decide whether to show a prompt.

Define("sv_dropWeapons", true, FCVAR.REPLICATED)    -- master toggle for dropping
-- Gentle on purpose. A hard throw lands the weapon well outside pickup range,
-- which looks exactly like a broken pickup: you drop a rifle, walk to where
-- you think it went, and nothing happens.
Define("sv_dropForce", 14, FCVAR.REPLICATED)        -- studs/s of forward toss
Define("sv_dropUpForce", 6, FCVAR.REPLICATED)       -- studs/s of lift, so it arcs
Define("sv_dropSpin", 9, FCVAR.REPLICATED)          -- rad/s of tumble; 0 = none
Define("sv_dropJitter", 3, FCVAR.REPLICATED)        -- studs/s of random scatter on the toss
Define("sv_dropInherit", 1, FCVAR.REPLICATED)       -- how much of the thrower's velocity carries
Define("sv_dropOnDeath", true, FCVAR.REPLICATED)    -- a corpse leaves its weapon behind
Define("sv_dropMelee", false, FCVAR.REPLICATED)     -- CS won't let you drop the knife (a weapon whose module says slot = "melee")
Define("sv_dropAllOnDeath", false, FCVAR.REPLICATED) -- dying drops every slot, not only what was in hand

-- Measured from the RawBody's centre, not the player's feet or hands, so this
-- wants to be roomier than the arm's-length number it looks like.
Define("sv_pickupRange", 12, FCVAR.REPLICATED)      -- studs from the body to +use
Define("sv_pickupFeedback", true, FCVAR.REPLICATED) -- say why a drop or pickup was refused
Define("sv_pickupAuto", false, FCVAR.REPLICATED)    -- walk-over pickup into an EMPTY slot
Define("sv_pickupAutoRange", 4, FCVAR.REPLICATED)   -- tighter: you must walk onto it
Define("sv_pickupAmmo", "scavenger", FCVAR.REPLICATED) -- walk over a gun of a kind you carry and take its rounds: "scavenger" (players whose class has that ability), "all", or "off"
Define("sv_pickupOwnerDelay", 1, FCVAR.REPLICATED)  -- seconds before you can re-grab your own drop
Define("sv_pickupLifetime", 60, FCVAR.REPLICATED)   -- seconds before a drop despawns; 0 = never
Define("sv_loose_push", 1, FCVAR.REPLICATED)        -- how hard rounds push guns and items lying loose (0: not at all)
Define("sv_pickupMax", 24, FCVAR.REPLICATED)        -- oldest is culled past this; 0 = unlimited

--=====================================================================
-- USE PROMPTS
--=====================================================================
-- What +use would do, shown before you press it. CLIENT throughout: none of
-- this decides what the server allows, only what this player is told and how
-- forgiving their aim has to be.
--
-- The RANGE is deliberately not here. Reach is sv_pickupRange, which the
-- server enforces -- a client range of its own would produce prompts for
-- things the server then refuses, which is a worse failure than no prompt.
Define("cl_usePrompts", true)      -- show "Press E to pick up ..." on what you are looking at
Define("cl_useSlack", 1.5)         -- studs of aim forgiveness around a thing's own size
Define("cl_useLos", true)          -- and you must be able to see it
Define("cl_useRate", 20)           -- scans per second; the label does not need your frame rate
Define("cl_use_hold", 0.2, FCVAR.CLIENT)    -- seconds the use key is held to use something (a thing's UseHold wins); 0 = a press

--=====================================================================
-- CROSSHAIR  (CS 1.6 cvar names)
--=====================================================================

Define("cl_crosshair", true, FCVAR.CLIENT)
Define("cl_crosshair_thirdperson", true, FCVAR.CLIENT)   -- in third person, a crosshair where the shot would land
Define("cl_crosshair_thirdperson_dist", 30, FCVAR.CLIENT) -- ...normal size this many studs from the camera, smaller further off; 0 = always normal
Define("cl_crosshair_thirdperson_min", 0.4, FCVAR.CLIENT) -- ...never smaller than this times its size
Define("cl_crosshair_thirdperson_max", 1.5, FCVAR.CLIENT) -- ...nor bigger than this, up close
-- SCROLL TO ZOOM (GlacierModules/CameraZoom, Player/ZoomCam): out of your eyes, over your
-- shoulder and up, and back in. A mode turns it on while it runs (Tycoon does).
Define("sv_camera_zoom", false, FCVAR.REPLICATED)       -- the wheel zooms the camera in and out, in place of changing weapon
Define("sv_camera_zoom_max", 45, FCVAR.REPLICATED)      -- ...studs, the furthest out
Define("sv_camera_zoom_free", true, FCVAR.REPLICATED)   -- ...and scrolled out it goes round you, as Roblox's own does (Ctrl locks it); 0: always behind you
Define("cl_camera_free", true, FCVAR.CLIENT)            -- ...yours, where the mode lets it: 0 keeps it locked behind you
Define("cl_camera_turn", false, FCVAR.CLIENT)           -- ...1: loose, you turn to the mouse as you shoot or swing; 0: you stay facing your own way (what you do goes to the mouse all the same)
Define("avi_facevelocity", true, FCVAR.CLIENT)          -- ...1: loose, your body is turned the way you are really moving (a glide, a hop, a slide); 0: the way you press. What you see: how you move is the same
Define("cl_camera_zoom_wheel", true, FCVAR.CLIENT)      -- ...0: your wheel goes on changing weapon (zoomin and zoomout can go on keys)
Define("cl_camera_zoom_stick", true, FCVAR.CLIENT)      -- ...a controller's right stick pressed in goes round Roblox's zoom levels, in place of the quick melee (0: it is the melee there too)
Define("cl_camera_zoom_speed", 1, FCVAR.CLIENT)         -- ...how far a notch goes, times this
Define("cl_camera_zoom_rush", true, FCVAR.CLIENT)       -- ...the view opens as it flies out and closes as it dives in
Define("cl_thirdperson_collide", true, FCVAR.CLIENT)    -- the third-person camera stops short of walls; 0 goes through them
Define("avi_seethrough", false, FCVAR.CLIENT)           -- your body goes see-through when in the way: camera close, or hiding what you aim at (off: only with the camera inside you)
Define("avi_seethrough_dist", 5, FCVAR.CLIENT)          -- ...the camera nearer than this many studs to your collision hull
Define("avi_seethrough_amount", 0.75, FCVAR.CLIENT)     -- ...this see-through (0 solid, 1 gone)
Define("avi_seethrough_inside", 0.95, FCVAR.CLIENT)     -- ...and this with the camera inside you
Define("cl_crosshairthickness", 2, FCVAR.CLIENT)
Define("cl_crosshairsize", 7, FCVAR.CLIENT)
Define("cl_crosshairgap", 4, FCVAR.CLIENT)
Define("cl_crosshairalpha", 1, FCVAR.CLIENT)
Define("cl_crosshairdot", false, FCVAR.CLIENT)
Define("cl_ads_crosshair", "dot", FCVAR.CLIENT)   -- aimed down the sights: "dot" (ticks open as it spreads), "cross" (ticks always), "off"
Define("cl_crosshair_drawoutline", true, FCVAR.CLIENT)
Define("cl_dynamiccrosshair", true, FCVAR.CLIENT)

Define("cl_crosshaircolor", Color3.fromRGB(255, 255, 255), FCVAR.CLIENT)
-- THE HIT MARKER (Player/Crosshair): white a hit, gold a headshot, red a kill.
Define("cl_crosshairHitColor", Color3.fromRGB(255, 255, 255), FCVAR.CLIENT)
Define("cl_crosshairHeadColor", Color3.fromRGB(255, 190, 60), FCVAR.CLIENT)
Define("cl_crosshairKillColor", Color3.fromRGB(255, 60, 60), FCVAR.CLIENT)
Define("cl_crosshairHitSize", 1, FCVAR.CLIENT)   -- its size (a big hit or a run of them grows it further)
Define("cl_crosshairHitMarker", true, FCVAR.CLIENT)
Define("cl_crosshairHitTime", 0.3, FCVAR.CLIENT)

--=====================================================================
-- BULLET FX
--=====================================================================

Define("cl_tracers", true, FCVAR.CLIENT)
Define("cl_tracerColor", Color3.fromRGB(255, 230, 150), FCVAR.CLIENT)
Define("cl_tracerWidth", 0.05, FCVAR.CLIENT)
Define("cl_tracerLife", 0.06, FCVAR.CLIENT)

Define("cl_impactFX", true, FCVAR.CLIENT)              -- particles where shots land, per surface (ImpactEffects)
Define("cl_impactParticles", 8, FCVAR.CLIENT)          -- how many: 8 as ImpactEffects says, 16 twice, 0 none
Define("cl_impactBlood", true, FCVAR.CLIENT)           -- blood on hits to bodies (off: a plain puff)
Define("cl_bullet_impact_sounds", true, FCVAR.CLIENT)  -- a sound where rounds land, by what they hit
Define("cl_bullet_whiz", true, FCVAR.CLIENT)           -- others' rounds going by close whiz past now and then
Define("cl_bullet_crack", true, FCVAR.CLIENT)          -- others' rounds faster than sound crack as they go by (0: they whiz)
Define("cl_debug_impact_sounds", false, FCVAR.CLIENT)  -- print each impact: what it hit, the sound key, the id it played
Define("cl_muzzleflash", true, FCVAR.CLIENT)           -- guns flash at the muzzle (Player/MuzzleFlash)
Define("cl_muzzleflash_light", true, FCVAR.CLIENT)     -- ...and light up what is around them
Define("cl_weaponfx", true, FCVAR.CLIENT)              -- the extras: flame and sparks out of the barrel, hot metal, lingering dust, shock rings, electricity (WeaponFX)
Define("cl_muzzledust", 1, FCVAR.CLIENT)               -- how much dust a big gun's blast raises round whoever fires it, 0..2 (0: none) (Player/MuzzleDust)
Define("cl_bulletHoles", true, FCVAR.CLIENT)
Define("cl_bulletHoleLife", 12, FCVAR.CLIENT)
Define("cl_bulletHoleTexture", "rbxassetid://6032220890", FCVAR.CLIENT)

Define("cl_hud", true, FCVAR.CLIENT)                 -- health, armour and ammo (Player/Hud)
Define("cl_hud_motion", 1, FCVAR.CLIENT)             -- how much the HUD hangs back as you look, leans as you move and jumps as you fire, 0..2 (0: it is still) (GlacierModules/HudMotion)

-- THE HOTBAR'S SHAPE. Up to ten slots exist (Inventory.SLOTS); mp_slots is
-- how many are in play, on keys 1-9 and 0. mp_slotrules "strict" keeps each
-- weapon to the slot it names (a rifle in 1, a knife in 3 -- CS); "free"
-- lets anything sit anywhere, and is what a survival game wants. Set by a
-- mode or a pack -- the Entropy Station pack sets 10 and free.
Define("mp_slots", 4, FCVAR.REPLICATED)
-- SLOTS SHOWN: the first this many are on the hotbar and the controller's
-- wheel, and taken with their keys and the scroll wheel; the rest are
-- pockets -- Zombies keeps its grenades in the 5th, thrown with G and never
-- held. 0: every slot in play.
Define("mp_slots_shown", 0, FCVAR.REPLICATED)
Define("mp_slotrules", "strict", FCVAR.REPLICATED)
-- 0: no hotbar and no wheel, whatever a player set: a mode where what is in your hands is
-- all there is.
Define("sv_hotbar", true, FCVAR.REPLICATED)
-- 1: it is always up, whatever cl_hotbar_fade says: a mode where what you carry is things to
-- pick up and put away rather than guns (Tycoon).
Define("sv_hotbar_keep", false, FCVAR.REPLICATED)
-- 1: the key of the slot you are holding puts it away, and takes it up again -- as Roblox's
-- own backpack does.
Define("mp_slots_toggle", false, FCVAR.REPLICATED)
Define("cl_hotbar", true, FCVAR.CLIENT)              -- the slot bar along the bottom
Define("cl_hotbar_fade", true, FCVAR.CLIENT)         -- ...only as you switch (it stays on touch, and past five slots)
Define("cl_tutorial", true, FCVAR.CLIENT)            -- new here: the first steps, a card at a time (Player/Welcome). Off and on again: all of them once more
Define("cl_tutorial_seen", "-", FCVAR.CLIENT)        -- ...which of them you have had (it writes this itself)
Define("sv_tutorial", true, FCVAR.REPLICATED)        -- 0: none in this game
Define("cl_medals", true, FCVAR.CLIENT)              -- medals crossing the top of the screen (Player/MedalStrip)
Define("cl_scoreboard", true, FCVAR.CLIENT)          -- keep the leaderboard docked top right; it always shows while Tab is held

--=====================================================================
-- CHAT  (Player/Chat, in place of Roblox's chat window)
--=====================================================================
-- Sent and filtered by Roblox's TextChatService as before; only the window
-- is Glacier's. T says to everyone, Y to your team (messagemode,
-- messagemode2). ^ codes colour and animate text (ReplicatedStorage/GlacierModules/ChatText).
Define("cl_chat", true, FCVAR.CLIENT)                -- Glacier's chat; off brings Roblox's own window back
Define("cl_chat_time", 10, FCVAR.CLIENT)             -- seconds a line stays before it fades
Define("cl_chat_lines", 6, FCVAR.CLIENT)             -- lines shown while you are not typing
Define("cl_chat_width", 470, FCVAR.CLIENT)           -- pixels
Define("cl_chat_size", 17, FCVAR.CLIENT)             -- text size
Define("cl_chat_height", 250, FCVAR.CLIENT)          -- how far above the bottom of the screen it sits
Define("cl_chat_effects", true, FCVAR.CLIENT)        -- ^R ^W ^S ... move; off shows them still
Define("cl_chat_joins", true, FCVAR.CLIENT)          -- "joined" / "left" lines
Define("cl_chat_sound", true, FCVAR.CLIENT)          -- a tick for each message
-- ROBLOX'S OWN, where a game would rather have them (the server's to say; a pack sets
-- them for its mode, docs/PACKS.md). roblox_chat 1: Roblox's chat window and bubbles,
-- and Glacier's chat off by itself, whatever cl_chat says. roblox_allowrespawn 1: the
-- Respawn button in Roblox's Esc menu works (Player/RobloxMenu); 0, it is greyed out.
Define("roblox_chat", false, FCVAR.REPLICATED)
Define("roblox_allowrespawn", false, FCVAR.REPLICATED)
-- R15 (docs/R15.md). avi_r15 1: every body in the world is seen as an R15 one, at once
-- and for everyone; the arms and guns you see of your own stay R6, and so does what a round
-- hits. avi_r15_npcs 0: players only. avi_anims 1: on an R15 body, a player
-- stands, walks, runs, jumps, falls, climbs and swims as their own avatar does.
Define("avi_r15", false, FCVAR.REPLICATED)
Define("avi_r15_npcs", true, FCVAR.REPLICATED)
Define("avi_anims", false, FCVAR.REPLICATED)
-- avi_footik 1: an R15 body's feet are on the ground there is under each, on slopes, stairs
-- and rocks, whichever animation plays (Player/FootGround); what a round hits goes with it.
Define("avi_footik", true, FCVAR.REPLICATED)
-- avi_animspeed: times how fast those play. 1: as fast as they are measured to need for
-- the ground they cover (GlacierModules/Stride); 0.8: slower legs, 1.2: quicker ones.
Define("avi_animspeed", 1, FCVAR.REPLICATED)
-- avi_spawneffects 1: a player's own spawn effect (Roblox Plus) plays as they come in and
-- come back. The place needs it on too: Studio, File > Avatar Settings (docs/R15.md).
Define("avi_spawneffects", false, FCVAR.REPLICATED)
-- What ^ codes may do, for everyone: 2 colours and effects, 1 colours
-- only, 0 none (they are taken out and the text shown plain).
Define("sv_chat_codes", 2, FCVAR.REPLICATED)

--=====================================================================
-- LIGHT GLARE / LENS FLARE  (Player/Flares)
--=====================================================================
-- From lights a map tags LightGlare or LensFlare. Strength is the light's
-- Brightness times the scale here, so a map sets how bright its lights are
-- and each player sets how much that blinds them.

Define("r_glare", true, FCVAR.CLIENT)            -- halo, streak and veil
Define("r_flare", true, FCVAR.CLIENT)            -- lens ghosts across the screen
Define("r_glare_scale", 0.7, FCVAR.CLIENT)         -- x the light's Brightness
Define("r_flare_scale", 0.7, FCVAR.CLIENT)         -- x the light's Brightness
Define("r_glare_distance", 150, FCVAR.CLIENT)    -- studs at which a light's effect has halved
Define("r_sun_flare", true, FCVAR.CLIENT)        -- the sun and moon glare and flare (Player/Flares)
Define("r_sun_scale", 0.7, FCVAR.CLIENT)           -- how bright the sun's
Define("r_moon_scale", 0.25, FCVAR.CLIENT)       -- how bright the moon's
Define("r_lensdirt", true, FCVAR.CLIENT)         -- dirt on the lens, lit by bright lights in view
Define("r_lensdirt_scale", 0.1, FCVAR.CLIENT)      -- how strongly it lights up

--=====================================================================
-- HURT, BLOOD, HEAT, OUTLINES  (Player/LowHealth, Player/Gore, Player/Outlines)
--=====================================================================
Define("cl_lowhealth", 1, FCVAR.CLIENT)          -- 0..2: red edges, heartbeat, colour drain, muffling (0 off)
Define("cl_lowhealth_at", 0.4, FCVAR.CLIENT)     -- the share of your health it starts below
Define("cl_lowhealth_sound", true, FCVAR.CLIENT) -- the heartbeat (SoundKeys heartbeat) and muffled hearing
Define("cl_blood", true, FCVAR.CLIENT)           -- 0: no blood at all on your screen -- on hits, on walls, under bodies -- and bodies come down whole
Define("cl_gore", true, FCVAR.CLIENT)            -- blood on walls behind hits and pools under bodies
Define("cl_blood_time", 90, FCVAR.CLIENT)        -- seconds blood stays before it fades
Define("cl_blood_max", 60, FCVAR.CLIENT)         -- the most splashes and pools at once; the oldest go first
Define("cl_barrel_smoke_trail", true, FCVAR.CLIENT)   -- barrel smoke as a rising ribbon off the muzzle; 0: puffs of particles
Define("cl_barrel_smoke", true, FCVAR.CLIENT)    -- smoke from a gun's muzzle after sustained fire
Define("cl_barrel_glow", true, FCVAR.CLIENT)     -- a hot barrel glows (Player/BarrelGlow; a weapon's barrelGlow = false: not its)
Define("cl_outline_use", true, FCVAR.CLIENT)     -- an outline on what your use key would use
Define("cl_outline_team", true, FCVAR.CLIENT)    -- teammates outlined through walls, in co-op or on your team
-- NAMES OVER HEADS (Player/NameTags): your own side in view; anybody else in
-- plain sight, close or under your crosshair.
Define("cl_names", true, FCVAR.CLIENT)
Define("cl_names_friends", true, FCVAR.CLIENT)   -- your Roblox friends stand out: FRIEND beside the name, in green (FriendMark)
Define("sv_names", "all", FCVAR.REPLICATED)      -- "all", "friends" (your own side alone) or "off"
Define("sv_names_near", 30, FCVAR.REPLICATED)    -- studs: an enemy this close is named without aiming at them; 0: never
Define("sv_names_range", 300, FCVAR.REPLICATED)  -- studs: past this, not under your crosshair either
-- THE MINIMAP (Player/Minimap), top left: the map from above, without what is
-- over your head.
Define("cl_minimap", true, FCVAR.CLIENT)
Define("cl_minimap_rotate", true, FCVAR.CLIENT)  -- turns with your view; 0: north stays up
Define("cl_hud_dial", true, FCVAR.CLIENT)       -- the engine's instrument in the corner (Player/CoreDial: ammo and d-pad), where a mode has none of its own; 0: the plain ammo
Define("cl_hud_device_size", 1, FCVAR.CLIENT)   -- how big the device in the corner is, that one or a mode's (HudDevice, HudHolo, HudSteel), 0.6..1.6
Define("cl_minimap_size", 200, FCVAR.CLIENT)     -- px across, 100..400 (a phone: 0.6 of it)
Define("cl_minimap_range", 140, FCVAR.CLIENT)    -- studs across it, 40..600
Define("cl_minimap_smooth", 0.1, FCVAR.CLIENT)   -- seconds it turns behind your view, 0..0.5 (0: with it)
Define("cl_minimap_zone", true, FCVAR.CLIENT)    -- the name of where you are, under it (a region's DisplayName)
-- Its icons' colours: you, your side, one of them down, an enemy's shot, a gun
-- for sale on a wall. (A thing with a Color3 attribute MapColor has its own.)
Define("cl_minimap_color_me", Color3.fromRGB(255, 226, 120), FCVAR.CLIENT)
Define("cl_minimap_color_team", Color3.fromRGB(150, 208, 255), FCVAR.CLIENT)
Define("cl_minimap_color_down", Color3.fromRGB(255, 170, 70), FCVAR.CLIENT)
Define("cl_minimap_color_enemy", Color3.fromRGB(255, 62, 44), FCVAR.CLIENT)
Define("cl_minimap_color_guns", Color3.fromRGB(236, 231, 216), FCVAR.CLIENT)
Define("sv_minimap", "all", FCVAR.REPLICATED)    -- "all", "friends" (no enemies' shots) or "off"

--=====================================================================
-- SOUND
--=====================================================================

Define("cl_soundsEnabled", true, FCVAR.CLIENT)
Define("volume", 1, FCVAR.CLIENT)
Define("cl_weaponVolume", 1, FCVAR.CLIENT)
Define("snd_music", 1, FCVAR.CLIENT)                 -- music: a mode's title songs, a hidden song
Define("snd_voices", 1, FCVAR.CLIENT)                -- characters talking: a mode's recorded lines (Zombies' four)
Define("snd_voice_ducking", true, FCVAR.CLIENT)      -- the rest of the game dips while someone talks to you (Sounds.Duck)
Define("snd_voice_duck", 0.5, FCVAR.CLIENT)          -- ...to this much of its volume
Define("cl_jumpVolume", 0.5, FCVAR.CLIENT)
Define("cl_landVolume", 0.6, FCVAR.CLIENT)
Define("cl_falldamageVolume", 1, FCVAR.CLIENT)   -- scales the fall-damage sound (SoundKeys.falldamage)

Define("cl_footstepVolume", 0.5, FCVAR.CLIENT)
Define("cl_npcFootsteps", true, FCVAR.CLIENT)   -- hear NPCs' steps (per floor, as a player's)

-- RAGDOLLS (Player/Ragdoll): every body that dies falls as a body, laid
-- down by each client from the pose it was drawing, carried on at its speed
-- and pushed by what killed it.
Define("cl_explosion_shake", 1, FCVAR.CLIENT)        -- how hard a blast near you shakes your view, 0..2 (0: off) (Player/Explosions)
Define("cl_explosion_scorch", true, FCVAR.CLIENT)     -- blast marks on what an explosion went off against
Define("cl_explosion_deafen", true, FCVAR.CLIENT)     -- a blast close by muffles everything for a few seconds
Define("cl_slowmo", 1, FCVAR.CLIENT)                 -- how much goes with a slowed moment -- the drained picture, the bars, the hit -- 0..2 (0: none) (Player/SlowMotionFX)
Define("cl_suppression", 1, FCVAR.CLIENT)            -- how strongly near misses shake and drain your screen, 0..2 (0: off) (Player/Suppression)
Define("cl_flashlight_shadows", true, FCVAR.CLIENT)  -- your flashlight's beam casts shadows (Player/Flashlight)
Define("cl_flashlight_others", true, FCVAR.CLIENT)   -- other players' flashlights are drawn
Define("avi_ragdolls", true, FCVAR.CLIENT)          -- bodies fall as ragdolls; 0: the Death animation
Define("avi_ragdoll_time", 10, FCVAR.CLIENT)        -- seconds a ragdoll lies there before it fades
Define("avi_ragdoll_max", 10, FCVAR.CLIENT)         -- the most at once; the oldest fades first
Define("avi_ragdoll_force", 1, FCVAR.CLIENT)        -- how hard a killing shot or blast throws one
Define("avi_ragdoll_friction", 1, FCVAR.CLIENT)     -- stiffness in the joints: 0 swings freely
Define("cl_deathcam", true, FCVAR.CLIENT)           -- dead, the camera pulls back to watch your body fall
Define("avi_ragdoll_command", true, FCVAR.REPLICATED) -- players may go limp with `ragdoll`
-- GEAR ON THE BODY (BodyGearServer, Player/GearJiggle): guns carried but not
-- held shown slung on the back and holstered on the hips; what's worn (a
-- shield) swings a little as you move and rattles on your steps.
Define("avi_holsters", true, FCVAR.REPLICATED)      -- 0: guns not in hand aren't shown on bodies
Define("avi_gear_jiggle", true, FCVAR.CLIENT)       -- gear on bodies swings as they move
Define("avi_gear_jiggle_scale", 1, FCVAR.CLIENT)    -- how much, every piece at once, live (2 twice, 0.5 half, 0 still)
Define("avi_gear_sounds", true, FCVAR.CLIENT)       -- and rattles on their steps
Define("avi_tail_sway", 1, FCVAR.CLIENT)            -- tails people wear on the hip or back sway as they move, 0..2 (Player/WornSway; 0 still)
Define("avi_ear_move", 1, FCVAR.CLIENT)             -- ears people wear (cat ears, bunny ears) move, 0..2 (Player/WornSway; 0 still)
Define("avi_breath", 1, FCVAR.CLIENT)               -- breath shows in the cold, 0..2 (Player/Breath; 0 none)
Define("avi_hide_handheld", true, FCVAR.REPLICATED)  -- an accessory in the hand is out of sight while the hand holds something (Player/HandsFull)
Define("avi_holster_anims", true, FCVAR.CLIENT)     -- a body's gun swapped: stowed and drawn by hand (Player/HolsterDraw)
Define("cl_weather_ground", true, FCVAR.CLIENT)     -- weather fog drifts along the floor too (Player/Weather)
Define("cl_weather_rain", 1, FCVAR.CLIENT)          -- how thick rain and snow fall on your screen, 0..2 (Player/Rain; 0 none, its sound stays)
Define("cl_weather_lens", 1, FCVAR.CLIENT)          -- rain running down your lens, 0..2 (0 none)
Define("cl_weather_wet", 1, FCVAR.CLIENT)           -- how wet your arms and gun look out in the rain and out of water, 0..2 (Player/Wetness)
Define("cl_weather_frost", 1, FCVAR.CLIENT)         -- how far your arms, gun and the edges of your view freeze over in the cold, 0..2 (Player/Wetness, Player/FrostEdge)
Define("avi_weather", false, FCVAR.CLIENT)         -- wet and frozen: everyone, not only your own arms and gun (Player/Wetness)
Define("cl_weather_heat", 1, FCVAR.CLIENT)          -- how warm the light and the air of a hot region look, 0..2 (Player/Heat; 0 none)
Define("cl_weather_wind", 1, FCVAR.CLIENT)          -- how much of the wind there is on your screen: grass, clouds, smoke, dust, slanting rain, 0..2 (Player/Wind; 0 still air)
Define("r_rainlens_clear", 0.9, FCVAR.CLIENT)       -- how clear its glass drops are, 0..0.99
Define("r_rainlens_bulge", 0.6, FCVAR.CLIENT)       -- how far they bulge: more bends the view more, 0.05..2
-- GORE on a killing blow (Health.RagdollInfo decides, once, so every screen
-- sees the same body; Player/Ragdoll shows it, cl_gore 0 hides it): a
-- headshot that kills can take the head off, a blast that kills limbs (and
-- sometimes the head), a kill to an arm or leg that limb, a heavy kill to
-- the body a limb. And on CORPSES, each screen its own (its ragdolls are
-- its own): a shot to one's head or limb, or a blast near it, the same.
Define("sv_blood", true, FCVAR.REPLICATED)             -- 0: no blood in this game, on anybody's screen, and bodies come down whole (a pack for all ages: the Tycoon)
Define("sv_gore", true, FCVAR.REPLICATED)              -- 0: bodies come down whole
Define("sv_gore_head", 0.75, FCVAR.REPLICATED)         -- the chance a killing headshot (or a shot to a corpse's head) takes it
Define("sv_gore_limbs", 0.5, FCVAR.REPLICATED)         -- the chance a limb goes: hit by a killing shot, or in a blast
Define("sv_gore_limb_damage", 25, FCVAR.REPLICATED)    -- a shot to an arm or leg doing this much can take it
Define("sv_gore_burst_damage", 120, FCVAR.REPLICATED)  -- a kill to the body doing this much takes a limb with it
Define("sv_gore_players", false, FCVAR.REPLICATED)     -- players' bodies too (else NPCs only)

-- THE MAIN MENU'S BACKGROUND (Player/MenuCam): the game blurred behind it,
-- and the camera circling slowly round you -- or where you fell, a
-- MenuCamera part on the map, whoever you spectate, or a spawn -- while it
-- is open, as far out as the room round it allows.
Define("cl_menu_cinematic", true, FCVAR.CLIENT)       -- circle the camera round you while the menu is open
Define("cl_menu_cinematic_speed", 5, FCVAR.CLIENT)    -- ...degrees a second round
Define("cl_menu_cinematic_dist", 35, FCVAR.CLIENT)    -- ...the farthest out, in studs (the room decides, up to this; 4..35)
Define("cl_menu_blur", 16, FCVAR.CLIENT)              -- how blurred the game is behind the menu; 0 off
-- What an item with no viewmodel animations, or no grip, of its own is held
-- like in first person (ItemRegistry.HoldLike): that weapon's animations,
-- and its hand. "" for none: the plain idle, arms at your sides.
Define("cl_holdlike", "Knife", FCVAR.CLIENT)
-- Loop or single steps is the ASSET's to say (SoundKeys: loop = true), not a
-- setting: a walking track and a single step each only work one way.
Define("cl_silentCrouch", true, FCVAR.REPLICATED)         -- local changes would desync audio feedback
-- Sprinting sounds like it: louder, heard further, a quicker stride
-- (SoundKeys step_*_sprint). The server's call, like cl_silentCrouch: it is
-- what everyone else hears of you.
Define("sv_sprintsteps", true, FCVAR.REPLICATED)

Define("snd_hitsound", true, FCVAR.CLIENT)
Define("snd_hitsound_volume", 1, FCVAR.CLIENT)
Define("snd_hud_volume", 1, FCVAR.CLIENT)       -- medals, XP, rank ups, a match won, the clock running out (GlacierModules/UiSound)
Define("snd_ui_volume", 1, FCVAR.CLIENT)        -- the menus: moving, picking, going back
Define("snd_impact_volume", 1, FCVAR.CLIENT)

Define("snd_checkAssets", true, FCVAR.CLIENT)             -- check each sound loads once; one that does not plays its fallback (0: play every id as given)
Define("snd_acousticSim", true, FCVAR.CLIENT)             -- per-emitter/listener acoustic sim (Roblox's own; off on world sounds while snd_raytrace is on)
Define("snd_delay", true, FCVAR.CLIENT)                   -- sounds arrive late by their distance, at snd_speed (Player/SoundSpace)
Define("snd_speed", 1125, FCVAR.CLIENT)                   -- the speed of sound, studs a second
Define("snd_raytrace", true, FCVAR.CLIENT)                -- rays to each sound: quieter and duller through walls, less if it comes round a corner or a door
Define("snd_reverb", true, FCVAR.CLIENT)                  -- a reverb on all you hear, shaped to the room round you
Define("snd_distant", true, FCVAR.CLIENT)                 -- gunshots past their range are heard as distant gunfire, with an echo outdoors

-- Whether Sounds authored in a model are converted to the Advanced Audio API
-- at runtime, so they go through the acoustic simulation rather than Roblox's
-- flat 3D panner. See Player/AudioVoice.
--
-- On, because it is strictly better audio for art that does not have to
-- change. Off is the escape hatch: a client old enough to lack the classes
-- falls back on its own, but a bug in the conversion would otherwise need a
-- rebuild to get around.
Define("snd_audioApi", true, FCVAR.CLIENT)
Define("snd_broadcast", true, FCVAR.CHEAT)                -- mute your own network audio
Define("cl_strideLength", 4.5, FCVAR.CLIENT)              -- studs per footstep, for single-step sounds

--=====================================================================
-- INPUT
--=====================================================================

Define("cl_scrollPulseTime", 0.01, FCVAR.CLIENT)          -- SECONDS a wheel notch holds an action
--Define("cl_defaultScrollCrouch", true, FCVAR.CLIENT)      -- bind duck to both wheel directions

--=====================================================================
-- SPAWNS
--=====================================================================

Define("sv_spawnHeight", 3.5, FCVAR.REPLICATED)       -- studs above the part's centre; clear the hull's feet
Define("sv_spawnClearRadius", 4, FCVAR.REPLICATED)    -- a spawn with a live body inside this is skipped
Define("sv_spawnAvoidRepeat", true, FCVAR.REPLICATED) -- don't hand out the same point twice running
Define("sv_spawnHideParts", true, FCVAR.REPLICATED)   -- make tagged parts invisible/non-solid on load
Define("sv_spawnDebug", false, FCVAR.CHEAT)           -- log every resolution
Define("sv_spawnStrict", true, FCVAR.REPLICATED)      -- false = allow any-team fallback (map testing only)

--=====================================================================
-- GAMEMODE  (mp_* , CS convention)
--=====================================================================

-- REPLICATED: clients branch on the active mode for HUD and scoring.
Define("mp_gamemode", "Custom", FCVAR.REPLICATED + FCVAR.CHEAT)   -- module name under Glacier1.Gamemode
-- A PACK'S OWN GAME MODE at boot: a pack installed at Play whose PackInfo
-- says Gamemode = "Zombies" starts that mode instead of mp_gamemode's
-- default (the first such pack, in install order). A place that set
-- mp_gamemode itself keeps its own. 0: always mp_gamemode.
Define("mp_packmode", true, FCVAR.REPLICATED)
-- THE HUB (HubServer; docs/HUB.md): public servers are the main menu, from
-- which players go to matches on servers of their own. "auto": unless the
-- place plays something of its own (mp_gamemode set, or a pack with a game
-- mode ticked to load at Play). "on", "off". Read once, as a server starts.
Define("sv_hub", "auto", FCVAR.REPLICATED)
-- CLASSES (GlacierModules.Loadouts): weapons nobody can start with, by name
-- ("Railgun, RPG-7"). They can still be found, bought or given.
Define("sv_class_banned", "Railgun, hellock", FCVAR.REPLICATED)
-- Music in the main menu while you are in the hub (cl_menu_music), and how
-- loud: Settings > Audio > Music.
Define("cl_menu_music", true, FCVAR.CLIENT)
-- GRENADES IN HAND: off, as in Call of Duty, a grenade (anything with
-- `throwable`) is only thrown -- the grenade key, from whatever you hold --
-- never selected and held; 1 lets the hotbar take one out (CS).
Define("sv_hold_throwables", false, FCVAR.REPLICATED)
-- EMPTY HANDS: 0 and an empty slot can't be chosen (its number key, the
-- wheel or scroll, last slot, hands down) -- you always hold something, and
-- are put onto a gun when your hands are empty. Zombies turns it off.
Define("sv_select_empty", true, FCVAR.REPLICATED)

Define("mp_freezetime", 6, FCVAR.REPLICATED)
Define("mp_roundtime", 115, FCVAR.REPLICATED)
Define("mp_maxrounds", 24, FCVAR.REPLICATED)
Define("mp_halftime", true, FCVAR.REPLICATED)      -- swap sides at maxrounds/2
Define("mp_autoteambalance", true, FCVAR.REPLICATED)
Define("mp_limitteams", 1, FCVAR.REPLICATED)       -- max size difference; 0 = no limit
Define("mp_autojoin", true, FCVAR.REPLICATED)      -- false = players must pick a side
-- CO-OP: every player is on your side -- a healer's bolts heal them, and
-- Classes' ally rules count them. Off, allies are players on the same real
-- team (not FFA). A pack like Entropy Station turns it on.
Define("mp_coop", false, FCVAR.REPLICATED)

-- ENGINEERS' DRONES AND TURRETS (EngineerServer; docs/CLASSES.md).
Define("sv_drone_speed", 22, FCVAR.REPLICATED)        -- studs/s a drone flies
Define("sv_drone_linkrange", 40, FCVAR.REPLICATED)    -- route points this close, in sight, join up
Define("sv_turret_cost", 5, FCVAR.REPLICATED)         -- materials a turret takes from a depot
Define("sv_turret_buildtime", 6, FCVAR.REPLICATED)    -- seconds a drone builds it (less with buildSpeed)
Define("sv_turret_cap", 2, FCVAR.REPLICATED)          -- an engineer's turrets, before gear adds `turrets`
Define("avi_gear_looks", true, FCVAR.REPLICATED)      -- worn gear's clothes and accessories go on the body (GearServer)
Define("sv_drone_stations", 1, FCVAR.REPLICATED)      -- drone stations each engineer may place
Define("mp_respawn", false, FCVAR.REPLICATED)      -- true = deathmatch respawning
Define("mp_respawnwavetime", 3, FCVAR.REPLICATED)     -- only used when mp_respawn is true
-- AUTORESPAWN: a dead player is put back in after mp_autorespawn_delay
-- seconds -- a fresh body at a spawn point for their team, with the starting
-- kit -- by the engine, whatever the gamemode. Off by default: a round-based
-- mode wants death to stick until the round ends.
Define("mp_autorespawn", false, FCVAR.REPLICATED)
Define("mp_autorespawn_delay", 3, FCVAR.REPLICATED)
Define("sv_dummy_respawn", 3, FCVAR.REPLICATED)       -- seconds before a TrainingDummy gets back up
-- Where your shots landed, both ways: red where your screen drew it, blue
-- where the server's round did. Where they part is a shot that didn't count.
Define("sv_showimpacts", false, FCVAR.REPLICATED + FCVAR.CHEAT)
-- Each hitscan shot, told to the shooter's console: refused and why, what
-- the server's trace went through, and what each hit was worth (WeaponServer).
Define("sv_debug_hitreg", false, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("sv_pack_respawn", true, FCVAR.REPLICATED)     -- pack_load of a pack with systems respawns everyone playing
Define("mp_round_restart_delay", 5, FCVAR.REPLICATED)
Define("mp_minPlayers", 2, FCVAR.REPLICATED)                    -- 1 = solo testing
-- A MATCH (the Multiplayer pack's modes; docs/HUB.md). At what they are here
-- each mode has its own numbers.
Define("mp_scorelimit", 0, FCVAR.REPLICATED)           -- what wins it (rounds, in Search and Destroy); 0: the mode's own
Define("mp_timelimit", -1, FCVAR.REPLICATED)           -- minutes (a round's, in rounds); 0: no clock, -1: the mode's own
Define("mp_respawndelay", -1, FCVAR.REPLICATED)        -- seconds dead before you may come back in; -1: the mode's own
Define("mp_respawnauto", 5, FCVAR.REPLICATED)         -- seconds dead and you are back in without asking; 0: as soon as you may be
Define("mp_countdown", 8, FCVAR.REPLICATED)            -- seconds held at the spawn before it starts
Define("mp_pickclass", true, FCVAR.REPLICATED)         -- SELECT A CLASS on the way into a match; 0: in with the last one
Define("mp_spawnshield", 1.5, FCVAR.REPLICATED)        -- seconds nothing hurts you after spawning, or until you fire
Define("mp_regen", 5, FCVAR.REPLICATED)                -- seconds unhurt before health comes back; 0: it does not
Define("mp_hardpoint_time", 60, FCVAR.REPLICATED)      -- seconds before the hardpoint moves
Define("mp_flagtime", 8, FCVAR.REPLICATED)             -- seconds one person takes to bring a flag down, and to put theirs up
Define("mp_planttime", 5, FCVAR.REPLICATED)            -- seconds of holding use to plant the bomb
Define("mp_defusetime", 7, FCVAR.REPLICATED)           -- and to defuse it
Define("mp_bombtimer", 45, FCVAR.REPLICATED)           -- seconds from planted to bang
Define("mp_bots", -1, FCVAR.REPLICATED)                -- a match is made up to this many with bots; 0: none, -1: the mode's own
Define("mp_bots_most", 4, FCVAR.REPLICATED)            -- more players in it than this, and there are none
Define("mp_bots_level", "mixed", FCVAR.REPLICATED)     -- how good they are: easy, normal, hard, pro; mixed: at random, with one pro on each side
Define("mp_ignoreRoundWinConditions", false, FCVAR.REPLICATED)  -- rounds only end on the clock

--=====================================================================
-- GRENADES
--=====================================================================
-- REPLICATED throughout: the client predicts the arc so you can aim with it
-- and the server decides where the thing actually landed, so both ends have
-- to be throwing with the same numbers or the line you practised is not the
-- line you get.
Define("sv_nades", true, FCVAR.REPLICATED)             -- master switch
Define("sv_nade_inherit", 0.6, FCVAR.REPLICATED)       -- how much of your own speed carries
Define("sv_nade_gravity", 0, FCVAR.REPLICATED)         -- 0 = follow sv_gravity
Define("sv_nade_hz", 60, FCVAR.REPLICATED)             -- simulation ticks per second
Define("sv_nade_maxlife", 20, FCVAR.REPLICATED)        -- seconds before one is culled whatever it is doing
Define("sv_nade_maxlive", 24, FCVAR.REPLICATED)        -- in flight at once, server-wide

-- Friendly fire is the server's switch; a grenade that is gentler than
-- another under it says so on its own def.
Define("mp_friendlyfire", false, FCVAR.REPLICATED)

-- The arc you aim with. Off is CS 1.6, on is every modern shooter, and it
-- is a preference rather than an advantage: the server throws the same
-- either way.
Define("cl_nade_arc", true)
Define("cl_nade_arcpoints", 28)       -- how far ahead it is drawn
Define("cl_flash_effect", true)       -- the white; off is for people who cannot take it

  -- rounds only end on the clock
Define("mp_death_drop_time", 0, FCVAR.REPLICATED)              -- corpse lingers before cleanup

Define("mp_warmuptime", 15, FCVAR.REPLICATED)        -- grace period AFTER enough players join
Define("mp_warmup_pausetimer", false, FCVAR.REPLICATED) -- true = never leave warmup (map testing)
Define("mp_warmupRespawnDelay", 1, FCVAR.REPLICATED)
-- Read every frame by the client to gate input during freezetime. Persistent
-- state, so a cvar is right here -- unlike spawn, which is a verb.
Define("mp_frozen", false, FCVAR.REPLICATED)

Define("mp_map", "", FCVAR.REPLICATED)
Define("mp_startmap", "Dev_Baseplate", FCVAR.REPLICATED)   -- loaded once at boot; ships in the repo
-- The map loading screen (Player/MapLoading): the map's picture (MapImage)
-- and a bar, shown at least this long -- a quick load still reads as one.
-- 0: only while the map is arriving. cl_maploading 0: never shown to you.
Define("sv_maploading_min", 3, FCVAR.REPLICATED)
Define("cl_maploading", true, FCVAR.CLIENT)

--=====================================================================
-- SPECTATOR  (CS:GO observer-mode flavoured)
--=====================================================================

-- Game rules. Server-hard-locked: a client flipping these locally would be
-- ghosting the enemy team.
Define("spec_everyone", true, FCVAR.REPLICATED)      -- false = same team only
Define("spec_allowFreecam", true, FCVAR.REPLICATED)  -- false = roaming cam disabled
Define("spec_freeze_time", 1.5, FCVAR.REPLICATED)   -- SECONDS frozen before spectating starts
-- The server's say over how the dead watch: -1 = each player picks (spec_mode),
-- 0 = first person only, 1 = third person only, 2 = freecam only (needs
-- spec_allowFreecam). Forced, Space no longer changes it. First person only
-- by default; spec_forcemode -1 hands the choice back to players.
Define("spec_forcemode", 0, FCVAR.REPLICATED)

-- 0 = first person (in-eye), 1 = third person (chase), 2 = freecam (roaming)
Define("spec_mode", 0, FCVAR.CLIENT)
Define("avi_spectate_body", false, FCVAR.CLIENT)     -- in first person, show the watched player's whole body, not just arms and weapon
Define("spec_hud", true, FCVAR.CLIENT)
Define("spec_fov", 0, FCVAR.CLIENT)                  -- 0 = inherit fov
Define("spec_mouseSensitivity", 0, FCVAR.CLIENT)     -- 0 = inherit sensitivity
Define("spec_lerp", 18, FCVAR.CLIENT)                -- camera follow rate; 0 = snap (raw puppet jitter)
Define("spec_cycleOnTargetLost", true, FCVAR.CLIENT) -- auto-advance when your target dies

-- First person
Define("spec_firstPersonHeight", 0.8, FCVAR.CLIENT)  -- fallback eye offset if the rig has no Head

-- Third person / chase
Define("spec_thirdPersonDist", 6, FCVAR.CLIENT)
Define("spec_thirdPersonHeight", 1.2, FCVAR.CLIENT)
Define("spec_thirdPersonSide", 1.0, FCVAR.CLIENT)      -- shoulder offset; 0 = centred
Define("spec_thirdPersonFreeLook", true, FCVAR.CLIENT) -- false = camera rides the target's aim
Define("spec_thirdPersonCollide", true, FCVAR.CLIENT)
Define("spec_collideRadius", 0.4, FCVAR.CLIENT)        -- pull-in margin off the hit surface

-- Freecam (roaming). Speeds are studs/sec, so ~11x these numbers in GoldSrc units.
Define("spec_freecamSpeed", 30, FCVAR.CLIENT)
Define("spec_freecamFastMult", 3, FCVAR.CLIENT)      -- LeftShift
Define("spec_freecamSlowMult", 0.25, FCVAR.CLIENT)   -- LeftAlt
Define("spec_freecamAccel", 14, FCVAR.CLIENT)        -- velocity smoothing rate; 0 = instant
Define("spec_freecamScrollStep", 1.15, FCVAR.CLIENT) -- speed multiplier per wheel notch
Define("spec_freecamMinSpeed", 1, FCVAR.CLIENT)
Define("spec_freecamMaxSpeed", 300, FCVAR.CLIENT)

--=====================================================================
-- SAVES  (SaveServer: DataStore, one save per player and one per world)
--=====================================================================
Define("sv_save", true, FCVAR.REPLICATED)              -- keep saves at all (0: nothing is loaded or written)
Define("sv_save_interval", 180, FCVAR.REPLICATED)      -- seconds between autosaves
Define("sv_save_world", "host", FCVAR.REPLICATED)      -- "host": the host's own world (a private server's owner, else the host / first player in); "auto": a private server's own world, else this place's; "off"; or a key of your own
Define("cl_settings_advanced", false, FCVAR.CLIENT)    -- the settings menu shows every setting, not just the everyday ones
Define("cl_save_settings", true, FCVAR.CLIENT)         -- keep your settings and binds between sessions

--=====================================================================
-- DEBUG
--=====================================================================

-- Off by default: they are for whoever is working on the engine, and a
-- player's screen is not theirs. Settings > Network > Debug turns them on.
-- The HUD a player needs -- health, armour, ammo -- is Player/Hud (cl_hud).
Define("cl_debugHud", false, FCVAR.CLIENT)
Define("cl_debugGraph", false, FCVAR.CLIENT)
Define("cl_debugWeapon", false, FCVAR.CLIENT)
Define("cl_debugHull", false, FCVAR.CLIENT)
Define("cl_debugVectors", false, FCVAR.CLIENT)
Define("cl_debugGraphScale", 0, FCVAR.CLIENT)             -- 0 = auto ceiling

Define("cl_serverDebug", false, FCVAR.CLIENT)
Define("cl_serverDebugPlayers", false, FCVAR.CLIENT)      -- per-player rows; needs sv_cheats
Define("cl_serverDebugScale", 1, FCVAR.CLIENT)
Define("sv_debugSnapshotHz", 5, FCVAR.REPLICATED)         -- broadcast rate; 0 = off

--=====================================================================
-- ENGINE DEVELOPMENT
--=====================================================================
-- loadhere and unload were cvars used as latches -- verbs stored as state,
-- which the ConVar/ConCommand split below says they should not be. They are
-- Config.Commands now, registered by Player, and take no argument: `loadhere`
-- places you rather than `loadhere 1` leaving behind a setting that reads false
-- a moment later.
--
-- The two below really are settings, read at the moment the verb runs.
Define("loadhere_matchEye", true, FCVAR.CHEAT)
Define("unload_keepCamera", true, FCVAR.CHEAT)

--=====================================================================
-- CONSOLE
--=====================================================================

-- Whether the developer console opens at all.
--
-- CLIENT, and default ON, because that is what the game already does and
-- silently taking the console away from an existing install is worse than
-- leaving a switch unflipped. It is a client cvar rather than a server one on
-- purpose: this is a "get this out of my way" preference, not a permission --
-- what a console can actually DO is already gated by FCVAR.CHEAT and by the
-- server refusing replicated sets.
--
-- Reachable from the settings menu, which matters more than it sounds: turn
-- this off and the console is the one place you can no longer turn it back on
-- from, so it has to have a home outside the console.
Define("cl_developer", true, FCVAR.CLIENT)

Define("con_maxlines", 512, FCVAR.CLIENT)      -- ring buffer; oldest lines are destroyed
Define("con_history", 64, FCVAR.CLIENT)        -- recalled with Up/Down
Define("con_suggestions", 12, FCVAR.CLIENT)    -- rows in the autocomplete dropdown
-- Mirrors client print/warn into the console, the way Source shows engine
-- spew. Does NOT capture server output -- that still needs ctx.reply.
Define("con_spew", true, FCVAR.CLIENT)
Define("con_timestamp", false, FCVAR.CLIENT)
-- Startup is the noisiest moment a client ever has: Roblox's own CoreScripts
-- talk to themselves, every module reports in, and one print of an Instance
-- can be two thousand characters. Spew is held back for this long after the
-- console loads so the first thing you see is a console, not a wall.
Define("con_spewDelay", 3, FCVAR.CLIENT)
-- Longer lines are cut. A printed Instance or table dump is unreadable in a
-- 440px panel anyway, and one of them can fill the whole ring buffer.
Define("con_maxlinelength", 300, FCVAR.CLIENT)
-- Roblox's own engine and CoreScript output. Off by default: it is not this
-- game's, you cannot act on it, and it is most of the startup flood.
Define("con_spewRoblox", false, FCVAR.CLIENT)

-- DevConsole: a command line across the top of the screen and a separate,
-- draggable output panel. The panel lives in its own ScreenGui so it can stay
-- up with the prompt closed -- Input treats a ScreenGui named "Console" as
-- modal, so keeping output in that one would mean a pinned log held the cursor
-- free and gameplay input dead.
Define("con_pin", false, FCVAR.CLIENT)        -- keep the output panel up when the prompt is closed
-- Roblox's Backpack owns the backquote/tilde key and opens the inventory with
-- it; that CoreGui binding cannot be unbound, so the console switches the
-- Backpack off to take the key. Costs this game nothing -- weapons live in the
-- Inventory module, not in a Roblox backpack. Set false to keep the backpack
-- and bind the console elsewhere.
Define("con_freeToggleKey", true, FCVAR.CLIENT)
Define("con_syntax", true, FCVAR.CLIENT)      -- colour the command line as you type
Define("con_hint", true, FCVAR.CLIENT)        -- show the live value/usage beside the prompt
Define("con_opacity", 0.12, FCVAR.CLIENT)     -- panel background transparency
-- Panel geometry in pixels. X of -1 means "dock to the right edge"; dragging
-- writes real coordinates here, so the panel keeps its place for the session.
Define("con_panelX", -1, FCVAR.CLIENT)
Define("con_panelY", 88, FCVAR.CLIENT)
Define("con_panelW", 440, FCVAR.CLIENT)
Define("con_panelH", 540, FCVAR.CLIENT)
Define("sv_lifecycleDebug", false, FCVAR.CHEAT)   -- announce body/puppet create and destroy

--=====================================================================
-- SERVER DEFINITIONS
--=====================================================================

-- Ships FALSE. Every FCVAR.CHEAT lock in this file is a no-op while this is
-- true, including the camera heights above.
Define("sv_cheats", false, FCVAR.REPLICATED)
Define("host_timescale", 1, FCVAR.REPLICATED + FCVAR.CHEAT)

-- THE HOST (ModMenuServer) is always an admin. In a private server it is the
-- owner; otherwise an admin who is here. With this on, a public server's
-- first player in hosts when no admin is here -- for a game where each
-- world is its host's (Entropy Station turns it on). Off, a public server
-- with no admin in it has no host.
Define("sv_host_public", false, FCVAR.REPLICATED)

-- THE MOD MENU (Console/ModMenu): a menu down the side of the screen,
-- scrolled with the arrow keys or the d-pad, opened with a combo -- Aim +
-- Inspect by default, Inspect standing in for the knife. A cheat: it opens
-- only with sv_cheats 1 AND sv_modmenu 1.
Define("sv_modmenu", false, FCVAR.REPLICATED + FCVAR.CHEAT)    -- the mod menu may be opened (with sv_cheats 1)
Define("cl_modmenu_combo", "aim+melee", FCVAR.CLIENT)       -- what opens it: aim+melee, aim+inspect, crouch+inspect, aim+use
Define("cl_modmenu_theme", "cyan", FCVAR.CLIENT)            -- its colour: cyan, red, green, purple, orange, gold, rainbow
Define("cl_modmenu_side", "right", FCVAR.CLIENT)            -- where it sits: right, left, center
Define("cl_modmenu_sounds", true, FCVAR.CLIENT)             -- a tick as you scroll, a click as you pick
Define("cl_modmenu_bar", "theme", FCVAR.CLIENT)             -- the scroll bar's colour (a colour name, or theme)
Define("cl_modmenu_bg", "black", FCVAR.CLIENT)              -- the panel's colour
Define("cl_modmenu_title", "theme", FCVAR.CLIENT)           -- the title's colour
Define("cl_modmenu_text", "white", FCVAR.CLIENT)            -- the options' colour
Define("cl_modmenu_alpha", 0.28, FCVAR.CLIENT)              -- how see-through the panel is, 0..0.9
Define("cl_modmenu_anim", true, FCVAR.CLIENT)               -- slides in and out
Define("cl_modmenu_hints", true, FCVAR.CLIENT)              -- the controls under it, and the how-to-open line
Define("cl_modmenu_freeze", false, FCVAR.CLIENT)            -- open, you stand still (you still look, aim and fire)
Define("cl_modmenu_scroll", 0.07, FCVAR.CLIENT)             -- seconds between steps while a scroll is held
Define("sv_slowmo", true, FCVAR.REPLICATED)                       -- the big moments in slow motion: a round's last kill, the kill that wins, the bomb, game over (Glacier.SlowMotion)
Define("host_timescaleMin", 0.05, FCVAR.REPLICATED + FCVAR.CHEAT) -- the slowest slow motion goes (host_timescale 0 is a pause)
Define("host_timescaleHz", 20, FCVAR.REPLICATED + FCVAR.CHEAT)    -- network step rate during a ramp
Define("sv_pause_all", false, FCVAR.REPLICATED)                   -- with every player's pause menu up, the game slows to a stop until one of them is back (GamePauseServer; Zombies turns it on)
Define("sv_lockLoadout", false, FCVAR.REPLICATED + FCVAR.CHEAT)

--=====================================================================
-- FALL DAMAGE
--=====================================================================
-- Defined by its two ENDPOINTS, the way Source defines it: nothing at or below
-- the safe speed, exactly 100 at the fatal speed, linear between them and
-- carrying on past. 580 and 1024 units/s are the Source constants; at 11 units
-- per stud that is 52.7 and 93.1.
--
-- Deriving the slope from the endpoints is what keeps them honest. The first
-- version carried a separate scale of 0.0605 per unit -- the right shape but
-- a quarter of the steepness, so the speed that is supposed to kill outright
-- took 27 damage and you walked away from falls CS would not let you.
--
-- The client owns the impact (it owns the movement), so it reports the landing
-- speed and the SERVER decides the damage. The only thing a lying client can
-- do with it is hurt itself.
Define("sv_falldamage", true, FCVAR.REPLICATED)
Define("sv_falldamage_safe", 52.7, FCVAR.REPLICATED)   -- studs/s; 580 units, no damage below
Define("sv_falldamage_fatal", 93.1, FCVAR.REPLICATED)  -- studs/s; 1024 units, exactly 100 damage
Define("sv_falldamage_scale", 1, FCVAR.REPLICATED)     -- multiplier over the whole curve
-- A landing that hurts holds you crouched (no standing, no jumping) for up
-- to mv_fallCrouchTime seconds -- the full time at mv_fallCrouchFullDamage
-- damage or more, proportionally less below it. 0 turns it off.
Define("mv_fallCrouchTime", 0.5, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("mv_fallCrouchFullDamage", 60, FCVAR.REPLICATED + FCVAR.CHEAT)


--=====================================================================
-- MAP CHANGE
--=====================================================================
-- A map change deletes the world every live body is standing in and every
-- spawn point they would respawn at, so leaving people where they were means
-- players floating in the void of the old geometry, holding the old map's
-- weapons, at coordinates the new map has never heard of.
--
-- Engine-level rather than per-gamemode: it is true of every mode, and a mode
-- that has its own opinion (a round system that reloads the map as part of
-- starting a round, and deploys everyone itself a moment later) turns it off
-- rather than every other mode having to remember to turn it on.
Define("mp_respawn_on_mapchange", true, FCVAR.REPLICATED)

-- What to do with someone who was dead when the map changed. Off by default:
-- a map change is not a free life, and a mode with a respawn timer or a
-- round-based deploy has its own idea about when they come back.
Define("mp_mapchange_revives_dead", false, FCVAR.REPLICATED)


--=====================================================================
-- VEHICLES
--=====================================================================
-- The per-class handling numbers live in VehicleDefs, not here: there are
-- twenty of them per class and putting each one behind a cvar would be a
-- hundred names nobody will ever type. These are the GLOBAL knobs -- the ones
-- that apply to every car at once, or that decide whether the system does
-- anything at all.
--
-- REPLICATED throughout for the same reason movement is: the driver's client
-- simulates the car and the server range-checks the result, so both ends have
-- to be reading the same numbers.

Define("sv_vehicles", true, FCVAR.REPLICATED)          -- master switch
Define("sv_vehicle_maxcount", 24, FCVAR.REPLICATED)    -- spawned at once, server-wide
Define("sv_vehicle_userange", 12, FCVAR.REPLICATED)    -- studs; how close +use has to be
Define("sv_vehicle_exitclear", 4.5, FCVAR.REPLICATED)  -- how far to the side you step out

-- Multipliers over every class at once, for tuning by feel without editing
-- VehicleDefs and reloading. 1 is the class's own number.
Define("sv_vehicle_powerscale", 1, FCVAR.REPLICATED + FCVAR.CHEAT)
Define("sv_vehicle_gripscale", 1, FCVAR.REPLICATED + FCVAR.CHEAT)
-- 0 means "whatever sv_gravity is", which is what it should almost always be.
--
-- This was 196 -- nearly three times the 72.7 the rest of the engine falls at
-- -- for no reason anyone wrote down. A car cannot climb a slope steeper than
-- its drive divided by its gravity, so at 196 a sedan making 26 studs/s^2
-- could not get up a 15-degree ramp: gravity was pulling it back down that
-- slope at 50.7. It also meant cars fell out of a jump nearly three times
-- harder than the player standing next to them.
Define("sv_vehicle_gravity", 0, FCVAR.REPLICATED + FCVAR.CHEAT)

-- The speed the sim is allowed to leave a step at, whatever the maths says.
-- Same role as sv_maxvelocity for a player: a guard against one bad frame
-- turning into a car in orbit.
Define("sv_vehicle_maxvelocity", 400, FCVAR.REPLICATED + FCVAR.CHEAT)

-- How hard the car shoves a player it runs into, and how much that hurts.
-- 0 damage means cars are pure bumper-cars, which is the safer default until
-- you have decided what a road death should cost.
Define("sv_vehicle_pushforce", 1.15, FCVAR.REPLICATED)
Define("sv_vehicle_ramdamage", 0, FCVAR.REPLICATED)

-- CLIENT-side feel. The camera is the driver's own, so it never leaves this VM.
Define("cl_vehicle_camdist", 17, FCVAR.CLIENT)
Define("cl_vehicle_camheight", 5.2, FCVAR.CLIENT)
Define("cl_vehicle_campitch", -11, FCVAR.CLIENT)   -- degrees, negative looks down
Define("cl_vehicle_camlag", 7, FCVAR.CLIENT)       -- higher is stiffer; 0 pins it rigid
Define("cl_vehicle_camfovgain", 14, FCVAR.CLIENT)  -- extra FOV at top speed
Define("cl_vehicle_freelook", true, FCVAR.CLIENT)  -- mouse orbits instead of steering the camera

-- Seconds of no mouse movement before the chase camera swings back behind the
-- car by itself. 0 turns it off and leaves free-look where you pointed it.
--
-- The point is that free-look and driving want opposite things: looking out of
-- a window is worth a whole mouse for, and then you want to be facing forward
-- again without having to put it back. A timer is what lets one control do
-- both without a second keybind.
Define("cl_vehicle_camautocenter", 1.6, FCVAR.CLIENT)
-- How fast it swings back once it decides to, in the same units as camlag.
Define("cl_vehicle_camautorate", 3.2, FCVAR.CLIENT)

-- Mouse sensitivity WHILE DRIVING, as a multiplier on the usual one. A chase
-- camera sweeps a much wider arc for the same wrist movement than an
-- over-the-shoulder aim does, so the sensitivity that suits shooting is
-- usually too fast in a car.
Define("cl_vehicle_sensitivity", 0.7, FCVAR.CLIENT)
-- How far above a seat's cushion a sitting body's root goes, in studs (R6:
-- 1.5 puts the hips on it). Server-owned so every screen seats people alike.
Define("sv_vehicle_sitlift", 1.5, FCVAR.REPLICATED)

-- The crosshair is for a weapon. In a car there is nothing to aim, and a dot
-- pinned to the middle of the screen while you are trying to look at a corner
-- is just something in the way.
Define("cl_vehicle_crosshair", false, FCVAR.CLIENT)
Define("cl_vehicle_debug", false, FCVAR.CLIENT)    -- draw suspension rays and force vectors

-- How often the driver tells the server where their car is. 0 sends every
-- frame, which is what it used to do.
--
-- Twenty is plenty: every receiver draws from an interpolation buffer
-- cl_interp seconds deep -- 0.1 by default, two whole packets -- so sending
-- faster than this cannot make anyone's car smoother. It only multiplies the
-- relay, which is one send per packet per OTHER player.
Define("cl_vehicle_synchz", 20, FCVAR.CLIENT)


--=====================================================================
-- CONSOLE / SETTER
--=====================================================================

-- Routes every message to the player's console when there is one, and to the
-- server log when there isn't (boot-time Exec, autoexec, server-to-server).
-- print() would only ever reach the log, which is the recurring footgun.
local function reply(ctx, msg)
	if ctx and type(ctx.reply) == "function" then
		ctx.reply(msg)
	else
		warn("[Config] " .. msg)
	end
end

Config.Reply = reply

-- Returns (ok, reason). Deliberately does NOT warn: the caller decides where
-- the message goes. Exec sends it to the console; __newindex warns, since a
-- direct assignment has nobody to reply to.
-- forceOverride is used internally by the RemoteEvent listener to bypass locks.
local anyListeners = {}   -- Config.OnAnyChange

function Config.Set(key, value, forceOverride)
	key = Config.NameOf(key)
	local oldValue = Config.Values[key]

	if oldValue == nil then
		return false, ("'%s' does not exist."):format(tostring(key))
	end

	-- PERMISSION CHECKS (Only restrict clients)
	if not isServer and not forceOverride then
		local flag = Config.Flags[key] or FCVAR.CLIENT

		if bit32.band(flag, FCVAR.REPLICATED) ~= 0 then
			return false, ("'%s' is controlled by the server."):format(key)
		end
		if bit32.band(flag, FCVAR.CHEAT) ~= 0 and not Config.Values.sv_cheats then
			return false, ("'%s' is locked. Enable sv_cheats 1."):format(key)
		end
	end

	local t = typeof(oldValue)

	-- Type Coercion Logic
	if type(value) == "string" then
		local cleaned = string.match(value, "^%s*(.-)%s*$") or value

		if t == "number" then
			value = tonumber(cleaned)
		elseif t == "boolean" then
			local lower = string.lower(cleaned)
			if lower == "true" or lower == "1" or lower == "yes" or lower == "on" then
				value = true
			elseif lower == "false" or lower == "0" or lower == "no" or lower == "off" then
				value = false
			end
		elseif t == "Color3" then
			local r, g, b = string.match(cleaned, "(%d+)[%s,]+(%d+)[%s,]+(%d+)")
			if r then
				value = Color3.fromRGB(tonumber(r), tonumber(g), tonumber(b))
			end
		end
	end

	if typeof(value) ~= t then
		local wants = t == "boolean" and "1 or 0 (true / false)" or (t == "number" and "a number")
			or (t == "Color3" and "three numbers, 0-255 (r g b)") or t
		local got = type(value) == "string" and ('"' .. value .. '"') or typeof(value)
		return false, ("%s takes %s, not %s"):format(key, wants, got)
	end

	Config.Values[key] = value

	-- If the SERVER changes a replicated/cheat variable, broadcast it.
	if isServer and Config.OnServerVarChanged then
		Config.OnServerVarChanged(key, value)
	end

	-- Snapshot first, so a listener that disconnects itself doesn't reindex
	-- the list mid-iteration. pcall so one bad handler can't poison every
	-- other cvar write.
	local listeners = Config.Listeners[key]
	if listeners then
		for _, fn in ipairs(table.clone(listeners)) do
			local ok, err = pcall(fn, value, oldValue, key)
			if not ok then
				warn(("[Config] listener for '%s' errored: %s"):format(key, tostring(err)))
			end
		end
	end
	for _, fn in ipairs(table.clone(anyListeners)) do
		local ok, err = pcall(fn, key, value, oldValue)
		if not ok then
			warn(("[Config] OnAnyChange listener errored: %s"):format(tostring(err)))
		end
	end

	return true
end

-- Every cvar change, whichever it is: fn(key, value, old). For what keeps
-- track of all of them -- the settings save. Returns a disconnect function.
function Config.OnAnyChange(fn)
	table.insert(anyListeners, fn)
	return function()
		local i = table.find(anyListeners, fn)
		if i then table.remove(anyListeners, i) end
	end
end

function Config.Get(key)
	return Config.Values[key]
end

function Config.GetDefault(key)
	return Config.Defaults[key]
end

-- Subscribe to changes on a single cvar. Fires for console sets, server
-- replication, and direct assignment alike, since everything routes through Set.
-- Returns a disconnect function.
function Config.OnChange(key, fn)
	key = Config.NameOf(key)
	if Config.Values[key] == nil then
		warn(("[Config] OnChange on unknown cvar '%s'."):format(tostring(key)))
		return function() end
	end

	local list = Config.Listeners[key]
	if not list then
		list = {}
		Config.Listeners[key] = list
	end
	table.insert(list, fn)

	return function()
		for i, f in ipairs(list) do
			if f == fn then
				table.remove(list, i)
				return
			end
		end
	end
end

-- Sorted key list for console autocomplete or a settings menu.
-- prefix: "mv_", "cl_", "sv_", etc. Omit for everything.
function Config.List(prefix)
	local out = {}
	for k in pairs(Config.Values) do
		if not prefix or string.sub(k, 1, #prefix) == prefix then
			table.insert(out, k)
		end
	end
	table.sort(out)
	return out
end

-- Commands live in a separate table, so List() stays settings-only. The
-- console needs both for autocomplete.
function Config.ListCommands(prefix)
	local out = {}
	for k in pairs(Config.Commands) do
		if not prefix or string.sub(k, 1, #prefix) == prefix then
			table.insert(out, k)
		end
	end
	table.sort(out)
	return out
end

--=====================================================================
-- CONSOLE COMMANDS  (ConCommand, as distinct from ConVar)
--=====================================================================
-- A cvar is state. A command is a verb with arguments. Registering commands
-- separately keeps Config.List() returning only settings, and means two
-- callers firing the same command can't stomp each other's arguments.

local Players = game:GetService("Players")

-- Each parser eats one or more tokens and returns (value, tokensConsumed).
-- On failure: (nil, 0, reason).
local ArgParsers = {}

ArgParsers.number = function(tokens, i)
	local n = tonumber(tokens[i])
	if not n then return nil, 0, ("expected a number, got '%s'"):format(tostring(tokens[i])) end
	return n, 1
end

ArgParsers.string = function(tokens, i)
	if tokens[i] == nil then return nil, 0, "expected a string" end
	return tokens[i], 1
end

ArgParsers.bool = function(tokens, i)
	local t = string.lower(tokens[i] or "")
	if t == "1" or t == "true"  then return true,  1 end
	if t == "0" or t == "false" then return false, 1 end
	return nil, 0, ("expected 0/1, got '%s'"):format(tostring(tokens[i]))
end

-- Three tokens, Source-style: `move huzz 100 20 -300`
ArgParsers.vector3 = function(tokens, i)
	local x, y, z = tonumber(tokens[i]), tonumber(tokens[i + 1]), tonumber(tokens[i + 2])
	if not (x and y and z) then return nil, 0, "expected three numbers (x y z)" end
	return Vector3.new(x, y, z), 3
end

-- Consumes every remaining token as one string. Must be declared last.
-- This is how a bound command reaches `bind` intact: Exec tokenizes on
-- whitespace with no concept of quoting, so the command rejoins them itself.
ArgParsers.rest = function(tokens, i)
	if tokens[i] == nil then return nil, 0, "expected a command" end
	return table.concat(tokens, " ", i), #tokens - i + 1
end

-- NAMES, TYPED SHORT. `pack_load entropy` means Entropy_Station and
-- `loadmap out` the outpost: what was typed resolves to the NEAREST name
-- among `candidates`, case and punctuation ignored, trying in order --
--
--   1. the name exactly
--   2. a name that STARTS with it          entropy  -> Entropy_Station
--   3. a name that CONTAINS it             station  -> Entropy_Station
--   4. a name with its letters IN ORDER    entst    -> Entropy_Station
--
-- Within the first tier that has any, the shortest name wins (the least
-- left unsaid), then the alphabetically first. Every command that takes the
-- name of a thing -- a map, a pack, an item, a mode, an NPC kind, a vehicle
-- -- resolves it through here.
--
-- `candidates` is a list of names or a table keyed by them. Returns the
-- name, and a second value: the other names that tied for it (a list, maybe
-- empty). On no match: nil, a reason naming a few of what there is.
local function squash(text)
	return (string.gsub(string.lower(tostring(text)), "[^%w]", ""))
end

local function inOrder(needle, hay)
	local at = 1
	for i = 1, #needle do
		local found = string.find(hay, string.sub(needle, i, i), at, true)
		if not found then return false end
		at = found + 1
	end
	return true
end

function Config.Match(query, candidates, what)
	what = what or "name"
	if type(query) ~= "string" or query == "" then return nil, ("expected a %s"):format(what) end
	local names = {}
	if type(candidates) == "table" then
		if #candidates > 0 then
			for _, name in ipairs(candidates) do table.insert(names, tostring(name)) end
		else
			for name in pairs(candidates) do table.insert(names, tostring(name)) end
		end
	end
	table.sort(names)

	local q = squash(query)
	if q == "" then return nil, ("expected a %s"):format(what) end
	local tiers = { {}, {}, {}, {} }
	for _, name in ipairs(names) do
		local n = squash(name)
		if n == q then table.insert(tiers[1], name)
		elseif string.sub(n, 1, #q) == q then table.insert(tiers[2], name)
		elseif string.find(n, q, 1, true) then table.insert(tiers[3], name)
		elseif inOrder(q, n) then table.insert(tiers[4], name) end
	end
	for _, tier in ipairs(tiers) do
		if #tier > 0 then
			table.sort(tier, function(a, b)
				if #a ~= #b then return #a < #b end
				return a < b
			end)
			local best, ties = tier[1], {}
			for i = 2, #tier do
				if #squash(tier[i]) == #squash(best) then table.insert(ties, tier[i]) end
			end
			return best, ties
		end
	end

	local some = {}
	for i = 1, math.min(#names, 8) do some[i] = names[i] end
	if #names == 0 then return nil, ("no %s matches '%s' -- there are none"):format(what, query) end
	return nil, ("no %s matches '%s' -- there are: %s%s"):format(what, query,
		table.concat(some, ", "), #names > #some and ", ..." or "")
end

-- Exported so a command that takes a player ALONGSIDE other spellings -- an
-- "all" keyword, a team name -- can reuse the same partial matching and
-- ambiguity rules instead of hand-rolling a weaker copy.
-- Returns player | nil, reason.
--
-- The same nearest-name rule as everything else (Config.Match), with ONE
-- difference: two players tied for nearest is an error, not a coin toss.
-- Picking the wrong one of two "jo..." is how you kill the wrong player.
function Config.ResolvePlayer(query)
	if type(query) ~= "string" or query == "" then
		return nil, "expected a player name"
	end
	local byName = {}
	for _, plr in ipairs(Players:GetPlayers()) do byName[plr.Name] = plr end
	local name, tiesOrWhy = Config.Match(query, byName, "player")
	if not name then return nil, ("no player matching '%s'"):format(query) end
	if #tiesOrWhy > 0 then
		return nil, ("'%s' is ambiguous: %s, %s"):format(query, name, table.concat(tiesOrWhy, ", "))
	end
	return byName[name]
end

-- Partial, case-insensitive, and AMBIGUITY IS AN ERROR. Silently picking the
-- first of two matches is how you respawn the wrong player mid-round.
ArgParsers.player = function(tokens, i)
	if tokens[i] == nil then return nil, 0, "expected a player name" end
	local plr, reason = Config.ResolvePlayer(tokens[i])
	if not plr then return nil, 0, reason end
	return plr, 1
end

-- A trailing "?" marks an arg optional: "string?" parses a string if a token
-- is there and stops the arg loop cleanly if it isn't.
local function splitArg(decl)
	if string.sub(decl, -1) == "?" then
		return string.sub(decl, 1, -2), true
	end
	return decl, false
end

function Config.OnCommandsChanged(fn)
	table.insert(Config.CommandListeners, fn)
	return function()
		for i, f in ipairs(Config.CommandListeners) do
			if f == fn then table.remove(Config.CommandListeners, i) return end
		end
	end
end

local function notifyCommandsChanged()
	for _, fn in ipairs(table.clone(Config.CommandListeners)) do
		pcall(fn)
	end
end

-- spec: { args = {"player", "vector3", "string?"}, flag = FCVAR.CHEAT,
--         help = "...", run = fn }
-- run receives (ctx, ...parsed args). Returning nothing counts as success;
-- return false, "reason" to fail.
function Config.Command(name, spec)
	if type(spec) ~= "table" then
		warn(("[Config] Command('%s', ...) takes a spec TABLE, not a function. "
			.. "Use { flag = ..., args = {...}, run = fn }."):format(tostring(name)))
		return
	end
	if type(spec.run) ~= "function" then
		warn(("[Config] command '%s' has no run function."):format(name))
		return
	end
	if Config.Values[name] ~= nil then
		warn(("[Config] '%s' is already a cvar; pick another command name."):format(name))
		return
	end
	if Config.Commands[name] ~= nil then
		warn(("[Config] command '%s' is being redefined."):format(name))
	end

	spec.args = spec.args or {}
	spec.flag = spec.flag or FCVAR.CLIENT

	local sawOptional = false
	for idx, decl in ipairs(spec.args) do
		local argType, optional = splitArg(decl)
		if not ArgParsers[argType] then
			warn(("[Config] command '%s' declares unknown arg type '%s'."):format(name, argType))
			return
		end
		-- 'rest' swallows the remainder, so anything after it is unreachable.
		if argType == "rest" and idx ~= #spec.args then
			warn(("[Config] command '%s': 'rest' must be the last arg."):format(name))
			return
		end
		if sawOptional and not optional then
			warn(("[Config] command '%s': required arg '%s' follows an optional one.")
				:format(name, decl))
			return
		end
		sawOptional = sawOptional or optional
	end

	Config.Commands[name] = spec
	notifyCommandsChanged()
end

function Config.RemoveCommand(name)
	if Config.Commands[name] == nil then return end
	Config.Commands[name] = nil
	notifyCommandsChanged()
end

function Config.SetRemoteCommands(list)
	Config.RemoteCommands = list or {}
	notifyCommandsChanged()
end

function Config.Usage(name)
	local cmd = Config.Commands[name]
	if not cmd then return nil end
	local parts = { name }
	for _, decl in ipairs(cmd.args) do
		local argType, optional = splitArg(decl)
		local body = (argType == "vector3") and "x y z"
			or (argType == "rest") and "command..."
			or argType
		table.insert(parts, optional and ("[" .. body .. "]") or ("<" .. body .. ">"))
	end
	return table.concat(parts, " ") .. (cmd.help and ("  -- " .. cmd.help) or "")
end

-- A cvar somebody typed. ctx.lockCheats: a CHEAT one is locked until sv_cheats
-- is on, as a cheat command is (init.server sets it for a live server's hosts
-- and admins; Config.Set by itself never asks: code sets what it likes).
local function setFor(ctx, key, value)
	if ctx.lockCheats and Config.HasFlag(key, FCVAR.CHEAT) and not Config.Values.sv_cheats then
		return false, ("'%s' is locked. Enable sv_cheats 1."):format(key)
	end
	return Config.Set(key, value, ctx.forceOverride)
end

-- ctx = { player = <who typed it>, admin = <bool>, reply = fn, source = "console"|"server" }
local function runCommand(name, tokens, ctx)
	local cmd = Config.Commands[name]
	if not cmd then return false, ("unknown command '%s'"):format(name) end

	-- ctx.ignoreCheats: run for a developer by the mod menu (ModMenuServer
	-- sets it, on the server; a client's own only reaches its own screen).
	if bit32.band(cmd.flag, FCVAR.CHEAT) ~= 0 and not Config.Values.sv_cheats and not ctx.ignoreCheats then
		return false, ("'%s' is locked. Enable sv_cheats 1."):format(name)
	end
	if bit32.band(cmd.flag, FCVAR.REPLICATED) ~= 0 and not isServer and not ctx.admin then
		return false, ("'%s' is server-only."):format(name)
	end

	local parsed, i = {}, 2   -- tokens[1] is the command name
	for _, decl in ipairs(cmd.args) do
		local argType, optional = splitArg(decl)
		if optional and tokens[i] == nil then break end

		local value, consumed, reason = ArgParsers[argType](tokens, i)
		if consumed == 0 then
			return false, ("%s: %s\n  usage: %s"):format(name, reason, Config.Usage(name))
		end
		table.insert(parsed, value)
		i += consumed
	end

	-- A command that returns nothing has succeeded. Passing nil straight
	-- through made every well-behaved command read as a failure with no
	-- reason attached, so the console printed nothing at all.
	local ok, reason = cmd.run(ctx, table.unpack(parsed))
	if ok == nil then return true end
	return ok, reason
end

-- Single entry point for a typed line. Dispatches to a command if one matches,
-- otherwise falls through to a cvar set, so `sv_gravity 50` still works.
function Config.Exec(line, ctx)
	ctx = ctx or {}
	if type(line) ~= "string" then return false, "not a string" end

	local tokens = {}
	for token in string.gmatch(line, "%S+") do table.insert(tokens, token) end
	if #tokens == 0 then return false end

	-- A CVAR SET WITH AN = (sv_cheats = 1, sv_cheats=1, sv_cheats =1): the
	-- = is not part of the value.
	do
		local before, after = string.match(tokens[1], "^([^=]+)=(.*)$")
		if before and Config.Values[before] ~= nil then
			tokens[1] = before
			if after ~= "" then table.insert(tokens, 2, after) end
		end
		if Config.Values[tokens[1]] ~= nil and tokens[2] then
			if tokens[2] == "=" then
				table.remove(tokens, 2)
			elseif string.sub(tokens[2], 1, 1) == "=" then
				tokens[2] = string.sub(tokens[2], 2)
			end
		end
	end

	local name = tokens[1]
	if RENAMED[name] then
		name = RENAMED[name]
		reply(ctx, ("%s is called %s now"):format(tokens[1], name))
	end

	if Config.Commands[name] then
		local ok, reason = runCommand(name, tokens, ctx)
		if not ok and reason then reply(ctx, reason) end
		return ok, reason
	end

	if Config.Values[name] ~= nil then
		if tokens[2] == nil then
			local def = Config.Defaults[name]
			reply(ctx, ("%s = %s  (default %s)")
				:format(name, tostring(Config.Values[name]), tostring(def)))
			return true
		end
		-- Rejoin the tail so `cl_crosshaircolor 0 255 0` still parses; quotes
		-- round the whole of it ("false", 'Zombies_Depot') come off.
		local value = table.concat(tokens, " ", 2)
		value = string.match(value, '^"(.*)"$') or string.match(value, "^'(.*)'$") or value
		local ok, reason = setFor(ctx, name, value)
		if not ok and reason then reply(ctx, reason) end
		return ok, reason
	end

	reply(ctx, ("unknown command or cvar: '%s'"):format(name))
	return false
end

--=====================================================================
-- BUILT-IN COMMANDS
--=====================================================================

-- A cvar named short, for the commands that take one (reset, toggle,
-- incrementvar): the nearest there is, or the name as typed.
function Config.MatchCvar(key)
	key = Config.NameOf(key)
	return Config.Match(tostring(key), Config.Values, "cvar") or key
end

Config.Command("help", {
	args = { "string?" },
	help = "list commands, or show usage for one",
	run = function(ctx, name)
		if name then
			-- The nearest command or cvar: `help pack` is pack_list.
			local names = {}
			for k in pairs(Config.Commands) do names[k] = true end
			for k in pairs(Config.Values) do names[k] = true end
			name = Config.Match(name, names, "command or cvar") or name
			local usage = Config.Usage(name)
			if usage then reply(ctx, usage) return end
			if Config.Values[name] ~= nil then
				return Config.Exec(name, ctx)
			end
			return false, ("no command or cvar named '%s'"):format(name)
		end

		local names = Config.ListCommands()
		reply(ctx, ("%d commands: %s"):format(#names, table.concat(names, ", ")))
	end,
})

Config.Command("reset", {
	args = { "string" },
	help = "restore a cvar to its declared default",
	run = function(ctx, key)
		key = Config.MatchCvar(key)
		local def = Config.Defaults[key]
		if def == nil then return false, ("'%s' does not exist."):format(key) end

		local ok, reason = setFor(ctx, key, def)
		if not ok then return false, reason end
		reply(ctx, ("%s = %s"):format(key, tostring(def)))
	end,
})

Config.Command("toggle", {
	args = { "string" },
	help = "flip a boolean cvar",
	run = function(ctx, key)
		key = Config.MatchCvar(key)
		local cur = Config.Values[key]
		if cur == nil then return false, ("'%s' does not exist."):format(key) end
		if typeof(cur) ~= "boolean" then
			return false, ("'%s' is a %s, not a boolean."):format(key, typeof(cur))
		end

		local ok, reason = setFor(ctx, key, not cur)
		if not ok then return false, reason end
		reply(ctx, ("%s = %s"):format(key, tostring(not cur)))
	end,
})

Config.Command("find", {
	args = { "string" },
	help = "search cvar and command names",
	run = function(ctx, needle)
		local lower = string.lower(needle)
		local hits = {}
		for _, k in ipairs(Config.List()) do
			if string.find(string.lower(k), lower, 1, true) then table.insert(hits, k) end
		end
		for _, k in ipairs(Config.ListCommands()) do
			if string.find(string.lower(k), lower, 1, true) then table.insert(hits, k .. "()") end
		end

		if #hits == 0 then reply(ctx, ("nothing matching '%s'"):format(needle)) return end
		table.sort(hits)
		reply(ctx, table.concat(hits, "\n"))
	end,
})

--=====================================================================
-- ONE NAME PER THING
--=====================================================================
-- There used to be an alias layer here: Glacier's own mv_*/cam_*/vm_* names,
-- with CS spellings registered as commands on top that read and wrote them.
-- Two names for one number is two things to keep in your head, two things to
-- search for, and two entries in every listing.
--
-- The cvars ARE the CS names now -- sv_gravity, sv_accelerate, sensitivity,
-- fov, viewmodel_offset_x -- so there is nothing to translate. The user-macro
-- `alias` command went with it; a bind carrying several commands does the same
-- job and is already quote-aware.
--
-- (One that has been renamed is understood by its old name too: RENAMED, at the top.)

--=====================================================================
-- MORE BUILT-INS  (Source names)
--=====================================================================

Config.Command("cvarlist", {
	args = { "string?" },
	help = "list cvars with their values; give a prefix to narrow it",
	run = function(ctx, prefix)
		local keys = Config.List(prefix)
		if #keys == 0 then
			reply(ctx, ("no cvars matching '%s'"):format(tostring(prefix)))
			return true
		end

		-- A full dump is 300-odd lines into a ring buffer that holds 512, which
		-- costs you every line of scrollback you had. Truncate and say so.
		local LIMIT = 60
		local lines = {}
		for i = 1, math.min(#keys, LIMIT) do
			local key = keys[i]
			local tags = {}
			if Config.HasFlag(key, FCVAR.REPLICATED) then table.insert(tags, "rep") end
			if Config.HasFlag(key, FCVAR.CHEAT) then table.insert(tags, "cheat") end
			table.insert(lines, ("%-32s %s%s"):format(
				key, tostring(Config.Values[key]),
				#tags > 0 and ("  [" .. table.concat(tags, ",") .. "]") or ""))
		end
		if #keys > LIMIT then
			table.insert(lines, ("... %d more; narrow it with a prefix"):format(#keys - LIMIT))
		end

		reply(ctx, table.concat(lines, "\n"))
		return true
	end,
})

Config.Command("differences", {
	args = {},
	help = "list every cvar that no longer matches its default",
	run = function(ctx)
		local lines = {}
		for _, key in ipairs(Config.List()) do
			local now, def = Config.Values[key], Config.Defaults[key]
			if now ~= def then
				table.insert(lines, ("%-32s %s  (default %s)")
					:format(key, tostring(now), tostring(def)))
			end
		end

		if #lines == 0 then reply(ctx, "everything is at its default") return true end
		reply(ctx, table.concat(lines, "\n"))
		return true
	end,
})

Config.Command("incrementvar", {
	args = { "string", "number", "number", "number" },
	help = "step a numeric cvar, wrapping at the bounds (Source's bind helper)",
	run = function(ctx, key, minValue, maxValue, delta)
		key = Config.MatchCvar(key)
		local current = Config.Values[key]
		if current == nil then return false, ("'%s' does not exist."):format(key) end
		if typeof(current) ~= "number" then
			return false, ("'%s' is a %s, not a number."):format(key, typeof(current))
		end

		local next_ = current + delta
		-- Source wraps rather than clamps, which is what makes a single key
		-- cycle a setting instead of parking it at one end.
		if next_ > maxValue then next_ = minValue
		elseif next_ < minValue then next_ = maxValue end

		local ok, reason = setFor(ctx, key, next_)
		if not ok then return false, reason end
		reply(ctx, ("%s = %s"):format(key, tostring(next_)))
		return true
	end,
})

--=====================================================================
-- METATABLE (Backward Compatibility)
--=====================================================================
setmetatable(Config, {
	-- Triggers when a script tries to READ a value that isn't directly in the Config table
	__index = function(self, key)
		if self.Values[key] ~= nil then
			return self.Values[key]
		end
		return nil
	end,

	-- Triggers when a script tries to WRITE to a value (e.g., Config.sv_gravity = 50)
	__newindex = function(self, key, value)
		if self.Values[key] ~= nil then
			-- Direct assignment has no console attached, so this is the one
			-- path that warns on its own behalf.
			local ok, reason = self.Set(key, value)
			if not ok and reason then warn("[Config] " .. reason) end
		else
			rawset(self, key, value)
		end
	end
})

-- For code outside this file -- a pack's system -- to add cvars of its own.
-- A name that already exists is left exactly as it is, value included, so a
-- system that starts after a cfg has set its cvar does not reset it, and two
-- halves of one system can both define it.
function Config.Define(key, default, flag)
	if type(key) ~= "string" or Config.Defaults[key] ~= nil then return false end
	Define(key, default, flag)
	return true
end

return Config