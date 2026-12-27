-- ModuleScript: ReplicatedStorage/GlacierModules/SoundKeys
-- Shared client/server registry. The wire carries these keys; only the client
-- ever resolves one to an asset. Server requires this purely to allowlist
-- incoming keys and to know each sound's audible range for recipient culling.
--
-- A PACK ADDS ITS OWN with a `Sounds` module (see PACKS' SOUNDS at the
-- bottom): merged here on the server and on every client alike, checked, and
-- never silently over an engine key or another pack's.

local SoundKeys = {}

-- range is in studs. At Glacier's 1 stud = 11 units, 90 studs = ~1000 units,
-- which is roughly CS:GO footstep audibility.
--
-- fallback = "<key>" is played when none of a key's ids load (taken down,
-- private). Feet fall back to step_default without one (Player/Sounds).
--
-- loop = true marks a CONTINUOUS asset -- a walking track rather than a
-- single step. It is played as one loop and networked as a state (on/off,
-- pitch) instead of as one event per stride; see Player/Sounds, LOOPS. Leave
-- it off for single samples, which are played once per stride. The step keys
-- below share a walking track, so they loop.
SoundKeys.Defs = {
	-- FEET on a floor with no track of its own (MaterialSteps, below, has
	-- one per material): a material Roblox added later, or none at all.
	-- `rate` is the pace at a full run (the Sound's PlaybackSpeed).
	--
	-- SPRINTING: what your feet sound like while you sprint, so it is heard
	-- -- by you and by everyone near -- and not mistaken for a run. Louder,
	-- carried further, and a quicker stride (`rate`). MaterialSteps makes a
	-- sprint key for every material the same way.
	step_default        = { ids = {"rbxassetid://498010135"}, volume = 0.6, range = 90, loop = true, rate = 1 },
	step_default_sprint = { ids = {"rbxassetid://498010135"}, volume = 0.96, range = 130, loop = true, rate = 1.15 },

	jump         = { ids = {"rbxasset://sounds/action_jump.mp3"}, volume = 0.5, range = 60 },
	-- A JUMP PAD throwing someone (JumpPadServer); a pad's LaunchSound
	-- attribute plays its own instead.
	jump_pad     = { ids = {"rbxasset://sounds/action_jump.mp3"}, volume = 1, range = 120 },
	-- GEAR ON A BODY rattling on each step of a run (Player/GearJiggle): a
	-- slung or holstered gun without its own holsterSound, a worn shield.
	gear_rattle  = { ids = {"rbxassetid://9113815240"}, volume = 0.16, range = 30 },
	-- LADDER: one rung, a random one of these, every 0.35 s of climbing
	-- (Player/Sounds), in place of steps -- as CS's ladder1-4.
	ladder       = { ids = {
		"rbxassetid://132473964674158", "rbxassetid://84250734989129",
		"rbxassetid://98963245122177", "rbxassetid://131423923611717",
	}, volume = 0.6, range = 80 },
	-- WATER: a splash going in from a height, and the stroke while you swim
	-- (a loop, on the feet channel, in place of steps). Roblox's own until
	-- something better is put here.
	splash       = { ids = {"rbxasset://sounds/impact_water.mp3"}, volume = 0.7, range = 90 },
	-- BULLET IMPACTS, one of a set at random where a round lands (Player/
	-- BulletSounds), the surface's set (ImpactEffects.SOUNDS: every material
	-- matched to the nearest). No fallback to another set when one won't
	-- load: flesh must never sound like dirt -- `sound_check impact` shows
	-- which ids load.
	impact_concrete = { ids = { "rbxassetid://131554175554758", "rbxassetid://78578946566141", "rbxassetid://91269662967532" }, volume = 0.65, range = 70 },
	impact_glass    = { ids = { "rbxassetid://93748663519982", "rbxassetid://99255639682760", "rbxassetid://122511104023124" }, volume = 0.7, range = 70 },
	impact_metal    = { ids = { "rbxassetid://98609496290942", "rbxassetid://93157546246483", "rbxassetid://110295421669790", "rbxassetid://79474907970393" }, volume = 0.7, range = 80 },
	impact_wood     = { ids = { "rbxassetid://100725736694571", "rbxassetid://131036980739699", "rbxassetid://79898560742269" }, volume = 0.65, range = 70 },
	impact_sand     = { ids = { "rbxassetid://109671418379503", "rbxassetid://104300505318787" }, volume = 0.6, range = 55 },
	impact_dirt     = { ids = { "rbxassetid://72423161893546" }, volume = 0.6, range = 55 },
	-- EXPLOSIONS (Player/Explosions), by grade -- a hand grenade or 40 mm
	-- round is `explosion`; a firecracker-sized one `explosion_small`; a
	-- rocket, a barrel, a car `explosion_large`. They carry like gunshots
	-- (gunshot = true): heard out to their reach, late by the distance, dull
	-- and distant far off. `pitch` sets how high each plays: the small and
	-- large ones are the grenade's own pitched up and down until theirs go in.
	explosion       = { ids = { "rbxassetid://126212934401370", "rbxassetid://101767123218902" }, volume = 1.2, range = 400, gunshot = true },
	explosion_small = { ids = { "rbxassetid://126212934401370", "rbxassetid://101767123218902" }, volume = 0.9, range = 250, gunshot = true, pitch = 1.25 },
	explosion_large = { ids = { "rbxassetid://126212934401370", "rbxassetid://101767123218902" }, volume = 1.5, range = 600, gunshot = true, pitch = 0.72 },
	-- A HEADSHOT: the ding round the head that was hit, heard by everyone
	-- within range (and by the shooter however far: WeaponServer).
	headshot        = { ids = { "rbxassetid://122699784909910" }, volume = 1, range = 90 },
	impact_flesh    = { ids = { "rbxassetid://121630173864664", "rbxassetid://137127080014551" }, volume = 0.7, range = 60 },
	-- A round going by close to you, someone else's: now and then (Player/BulletSounds).
	bullet_whiz     = { ids = { "rbxassetid://108893721768018", "rbxassetid://120992871261386", "rbxassetid://92387458125824", "rbxassetid://107896098783996", "rbxassetid://102419286509601", "rbxassetid://98869219249636" }, volume = 0.75, range = 30 },
	-- A round FASTER THAN SOUND (snd_speed) going by: its shock wave's crack,
	-- every time (Player/BulletSounds), by how near it passed you: close (up
	-- to 5 studs), medium (up to 14), far (up to 40). Slower rounds whiz.
	-- `pitch` scales how high each plays (1: as recorded).
	bullet_crack_close  = { ids = { "rbxassetid://101124856598291", "rbxassetid://75426408164683", "rbxassetid://83764201058620", "rbxassetid://101171025741916" }, volume = 1, range = 40, fallback = "bullet_crack" },
	bullet_crack        = { ids = { "rbxassetid://101124856598291", "rbxassetid://83764201058620", "rbxassetid://101171025741916" }, volume = 0.9, range = 60, fallback = "bullet_whiz" },   -- medium
	bullet_crack_far    = { ids = { "rbxassetid://139922274678259", "rbxassetid://120389249013892", "rbxassetid://131549499505021", "rbxassetid://115079219996927" }, volume = 0.8, range = 120, fallback = "bullet_crack" },

	swim         = { ids = {"rbxasset://sounds/action_swim.mp3"}, volume = 0.45, range = 60, loop = true },
	land         = { ids = {"rbxassetid://137033663835090"}, volume = 0.6, range = 80 },
	-- SPENT SHELLS: a casing's tink as it first lands, one of these at random
	-- (Player/Shells; the game's default, sv_shell_sound -- a weapon's
	-- shells.sound picks another, or false for none).
	shell_drop   = { ids = {
		"rbxassetid://7836829426", "rbxassetid://7836831778", "rbxassetid://7836829019",
		"rbxassetid://7836831369", "rbxassetid://7836831993", "rbxassetid://7836831025", "rbxassetid://7836830697",
	}, volume = 0.35, range = 40 },
	-- A landing that HURTS, on top of the land thud: played for any landing
	-- over sv_falldamage_safe (Player/Sounds), the same test that reports the
	-- damage. Swap the id here to change it.
	falldamage   = { ids = {"rbxassetid://155288625"}, volume = 0.8, range = 100 },
	-- An NPC's melee swing landing (the Entropy Station pack's zeds).
	zed_swipe    = { ids = {"rbxassetid://136650469995272"}, volume = 0.7, range = 60 },
	-- QUICK MELEE (+melee): the knife's swing (one of these at random), and
	-- the blow landing on a body (a placeholder thud). Landing on a surface
	-- it plays that surface's bullet impact (Player/ImpactFX).
	melee_swing  = { ids = {
		"rbxassetid://7801336419", "rbxassetid://7801329626", "rbxassetid://7801324162",
	}, volume = 0.6, range = 40, fallback = "zed_swipe" },
	melee_hit    = { ids = {"rbxassetid://137033663835090"}, volume = 0.8, range = 50, fallback = "land" },
	-- A soldier calling out as it spots someone and tells its side (the
	-- Entropy Station pack's soldiers: sounds.alert). At most every few
	-- seconds per soldier (NPCServer's ALERT_COOLDOWN).
	soldier_alert = { ids = {"rbxassetid://6066104082"}, volume = 0.9, range = 140 },
	-- ANYONE DYING: a player, a dummy, an NPC (PlayerLifecycleServer). An NPC
	-- kind can have its own (sounds.death = key) or none (false).
	death        = { ids = {"rbxassetid://9125651364"}, volume = 0.9, range = 120 },
	-- YOUR HEART near death (Player/LowHealth), heard only by you: a loop,
	-- played for as long as you are low, quicker and louder the lower. (A
	-- single beat -- loop off -- is played once a beat instead.)
	heartbeat    = { ids = {"rbxassetid://139481207162657"}, volume = 0.6, range = 0, loop = true },

	-- A SLOWED MOMENT (Player/SlowMotionFX), heard only by you: a low hit
	-- under it.
	slowmo       = { ids = { "rbxassetid://126212934401370", "rbxassetid://101767123218902" }, volume = 0.7, range = 200, speed = 0.45 },

	-- RAIN (Player/Rain), heard only by you: a loop, for as long as it rains,
	-- quieter and duller under a roof.
	rain_loop    = { ids = {"rbxassetid://1516791621"}, volume = 0.7, range = 0, loop = true },

	-- WIND (Player/Wind), heard only by you: a loop, from a breeze up, louder as
	-- it gusts, low and dull indoors.
	wind_loop    = { ids = {"rbxassetid://93035214379043"}, volume = 0.5, range = 0, loop = true },

	-- A CARD (Player/CardHand): drawn off the deck, and burning away in the
	-- hand: assets/sounds/card_pull.ogg and card_burn.ogg
	-- (tools/make_card_sounds.py).
	card_pull    = { ids = {"rbxassetid://94029164218759"}, volume = 1.3, range = 30 },
	card_burn    = { ids = {"rbxassetid://128446508665618"}, volume = 1.4, range = 60 },

	-- HEARD BY YOU ALONE, from nowhere in the world (GlacierModules/UiSound,
	-- which says what voices, gap, by and on are).
	-- (Set higher than a gun's own 0.3 to 0.8: they have to be heard over the
	-- shooting. 1 is as recorded, 10 the most.)
	--   A HIT: a tick, and a heavier one for a headshot.
	hitmarker      = { ids = {"rbxassetid://137166459647708"}, volume = 1.5, range = 0, voices = 3, gap = 0.03, by = "snd_hitsound_volume", on = "snd_hitsound" },
	hitmarker_crit = { ids = {"rbxassetid://75881627871349"}, volume = 1.8, range = 0, voices = 3, gap = 0.03, by = "snd_hitsound_volume", on = "snd_hitsound" },
	--   XP or points for a kill, a flag, an assist.
	xp_gain        = { ids = {"rbxassetid://116080744084010"}, volume = 1, range = 0, voices = 2, gap = 0.12, by = "snd_hud_volume" },
	--   A MEDAL (Player/MedalStrip): once for each that comes in, however quickly
	--   (no gap). Two at once at most, so the one before is not cut dead.
	medal          = { ids = {"rbxassetid://1843650492"}, volume = 1.4, range = 0, voices = 2, by = "snd_hud_volume" },
	--   A RANK UP, by how much of one it is (Player/MyCareer, GunLevels).
	rankup_low     = { ids = {"rbxassetid://9047014318"}, volume = 1.3, range = 0, by = "snd_hud_volume" },
	rankup_medium  = { ids = {"rbxassetid://9046538585"}, volume = 1.4, range = 0, by = "snd_hud_volume" },
	rankup_high    = { ids = {"rbxassetid://9046536508"}, volume = 1.6, range = 0, by = "snd_hud_volume" },
	--   A MATCH WON: one of these.
	victory        = { ids = {"rbxassetid://9047024402", "rbxassetid://9047024260"}, volume = 1.8, range = 0, by = "snd_hud_volume" },
	--   THE CLOCK RUNNING OUT, or a game about to start: a tick as each of the
	--   last ten seconds comes up (UiSound.Tick). The recording goes on
	--   ticking, so only its first `cut` seconds are played.
	clock_low      = { ids = {"rbxassetid://107785733040651"}, volume = 1.1, range = 0, cut = 0.3, gap = 0.5, by = "snd_hud_volume" },
	--   THE MENUS: picking something, moving onto another line, going back, and being told no.
	ui_click       = { ids = {"rbxassetid://111174530730534"}, volume = 1.1, range = 0, voices = 2, by = "snd_ui_volume" },
	ui_move        = { ids = {"rbxassetid://116080744084010"}, volume = 0.6, range = 0, voices = 3, gap = 0.04, by = "snd_ui_volume" },
	ui_back        = { ids = {"rbxassetid://88442833509532"}, volume = 1.1, range = 0, by = "snd_ui_volume" },
	ui_error       = { ids = {"rbxassetid://91660275693179"}, volume = 1.1, range = 0, gap = 0.4, by = "snd_ui_volume" },
	--   A NOTE COMES UP: one that asks something of you (an invite), and, deeper, one
	--   that only tells you something (UiSound.Notify).
	ui_notify      = { ids = {"rbxassetid://17208361335"}, volume = 1.2, range = 0, gap = 0.3, by = "snd_ui_volume" },
	ui_notify_low  = { ids = {"rbxassetid://17208372272"}, volume = 1.2, range = 0, gap = 0.3, by = "snd_ui_volume" },

	-- DOORS (MoverServer), on every toggle mover unless it says otherwise:
	-- MoverSoundOpen / Close / Shut / Locked / Unlock / Lock on the door name
	-- another key here ("none" for silence), MoverSounds = false silences
	-- them all. Swap the ids here and every door changes.
	door_open    = { ids = {"rbxassetid://120873363783894"}, volume = 0.5, range = 60, fallback = "dryfire" },   -- starts opening
	door_close   = { ids = {"rbxassetid://122398964277913"}, volume = 0.4, range = 60, fallback = "dryfire" },   -- starts closing
	door_shut    = { ids = {"rbxassetid://121381393291287"}, volume = 0.6, range = 70 },                        -- finished closing
	door_locked  = { ids = {"rbxassetid://107803296853903"}, volume = 0.6, range = 40, fallback = "dryfire" }, -- refused: locked, no keycard, no power
	door_unlock  = { ids = {"rbxassetid://85947633367352"}, volume = 0.5, range = 40, fallback = "dryfire" },
	door_lock    = { ids = {"rbxassetid://18688856307"}, volume = 0.5, range = 40, fallback = "dryfire" },

	-- THE FLASHLIGHT's click (Player/Flashlight), on and off. A PLACEHOLDER
	-- (the breaker's sound, quietly) until a real click goes in.
	flashlight   = { ids = {"rbxassetid://7644992112"}, volume = 0.3, range = 25 },

	-- POWER (PowerServer).
	power_down   = { ids = {"rbxassetid://124307033081669"}, volume = 0.8, range = 200 },                       -- a grid goes dead: heard by everyone in it
	power_up     = { ids = {"rbxassetid://9078877103"}, volume = 0.6, range = 200, fallback = "dryfire" },
	power_switch = { ids = {"rbxassetid://7644992112"}, volume = 0.6, range = 50, fallback = "dryfire" },    -- a breaker or generator thrown

	-- AMMO BOXES (AmmoServer). Placeholder.
	ammo_pickup  = { ids = {"rbxasset://sounds/clickfast.wav"}, volume = 0.6, range = 40, fallback = "dryfire" },

	-- Weapon keys. Add one per weapon; WeaponServer already speaks in keys.
	fire_default = { ids = {"rbxasset://sounds/action_get_up.mp3"}, volume = 0.8, range = 250 },
	dryfire      = { ids = {"rbxasset://sounds/action_get_up.mp3"}, volume = 0.3, range = 30 },
	
	
	fire_ak47 = { ids = {"rbxassetid://76827549463931"}, volume = 0.85, range = 300 },
	fire_M4A1 = { ids = {"rbxassetid://18511610136"}, volume = 0.85, range = 250 },
	fire_USP = { ids = {"rbxassetid://118438076092471"}, volume = 0.85, range = 250 },
	fire_Knife = { ids = {"rbxassetid://118786671060829"}, volume = 0.85, range = 50, gunshot = false },   -- a swing: does not carry
	fire_glock = { ids = {"rbxassetid://139943212269145"}, volume = 0.85, range = 300 },
	fire_Non = { ids = {"rbxassetid://118786671060829"}, volume = 0.85, range = 150 },
	fire_flintlock = { ids = {"rbxassetid://130315587754040"}, volume = 0.85, range = 250 },
	fire_hellock = { ids = {"rbxassetid://130315587754040"}, volume = 0.85, range = 250 },
	fire_negev = { ids = {"rbxassetid://1112852139"}, volume = 0.85, range = 250 },
	
	reload_ak47 = { ids = {"rbxassetid://132828889771041"}, volume = 0.85, range = 55 },
	reload_M4A1 = { ids = {"rbxassetid://138089881272812"}, volume = 0.85, range = 55 },
	reload_USP = { ids = {"rbxassetid://3603370582"}, volume = 0.85, range = 55 },
	reload_Knife = { ids = {"rbxassetid://118786671060829"}, volume = 0.85, range = 50 },
	reload_glock = { ids = {"rbxassetid://5445945972"}, volume = 0.85, range = 55 },
	
	inspect_Non = { ids = {"rbxassetid://134342749421977"}, volume = 0.85, range = 150 },
}

-- The looping sounds a player can have going at once, one per channel. The
-- relay accepts loop state only for these names.
SoundKeys.LoopChannels = {
	steps = true,    -- feet
	weapon = true,   -- a held weapon's own loop (a minigun spin, a flamethrower)
	item = true,     -- a held item's (a torch's crackle)
}

-- FOOTSTEPS ON EACH FLOOR: one walking track per material, as tuned on a
-- Sound in Studio -- its asset, PlaybackSpeed and Volume, copied across.
-- `speed` is the track's pace at a full run (Player/Sounds slows it as you
-- walk slower); `volume` its loudness, as a Sound's Volume. A material
-- given no id here is silent (Air). Each becomes two keys: step_<Material>
-- and step_<Material>_sprint -- quicker, louder, heard further. A material
-- not listed at all walks on step_default, or on MaterialStep below.
SoundKeys.MaterialSteps = {
	Air          = { id = nil,        speed = 1,    volume = 0.6 },
	Asphalt      = { id = 277067660,  speed = 1,    volume = 0.35 },
	Basalt       = { id = 277067660,  speed = 1.25, volume = 0.35 },
	Brick        = { id = 277067660,  speed = 1.25, volume = 0.35 },
	Cobblestone  = { id = 277067660,  speed = 1,    volume = 0.35 },
	Concrete     = { id = 277067660,  speed = 1.25, volume = 0.35 },
	CrackedLava  = { id = 772157562,  speed = 1,    volume = 0.6 },
	DiamondPlate = { id = 3477114901, speed = 1.5,  volume = 0.35 },
	Fabric       = { id = 1124822722, speed = 1.2,  volume = 0.25 },
	Foil         = { id = 498010135,  speed = 1.75, volume = 0.6 },
	ForceField   = { id = 498010135,  speed = 1.75, volume = 0.6 },
	Glacier      = { id = 772157562,  speed = 1,    volume = 0.6 },
	Glass        = { id = 1236071978, speed = 1.4,  volume = 0.6 },
	Granite      = { id = 277067660,  speed = 1,    volume = 0.35 },
	Grass        = { id = 3205597457, speed = 1,    volume = 2 },
	Ground       = { id = 4085862552, speed = 1.17, volume = 0.75 },
	Ice          = { id = 772157562,  speed = 1,    volume = 0.6 },
	LeafyGrass   = { id = 3205597457, speed = 1,    volume = 2 },
	Limestone    = { id = 277067660,  speed = 1,    volume = 0.35 },
	Marble       = { id = 277067660,  speed = 1.65, volume = 0.3 },    -- Pavement's: 424216234 no longer loads
	Metal        = { id = 3477114901, speed = 1.5,  volume = 0.35 },
	CorrodedMetal= { id = 3477114901, speed = 1.5,  volume = 0.35 },   -- as Metal
	Mud          = { id = 344520856,  speed = 1.25, volume = 0.75 },
	Neon         = { id = 498010135,  speed = 1.7,  volume = 0.6 },
	Pavement     = { id = 277067660,  speed = 1.25, volume = 0.35 },
	Pebble       = { id = 178054124,  speed = 1,    volume = 0.35 },
	Plastic      = { id = 498010135,  speed = 1.7,  volume = 0.6 },
	Rock         = { id = 277067660,  speed = 1,    volume = 0.35 },
	Salt         = { id = 134456884,  speed = 2.5,  volume = 0.6 },
	Sand         = { id = 336575096,  speed = 1,    volume = 0.6 },
	Sandstone    = { id = 277067660,  speed = 1.25, volume = 0.35 },
	Slate        = { id = 277067660,  speed = 1,    volume = 0.35 },
	SmoothPlastic= { id = 498010135,  speed = 1.7,  volume = 0.6 },
	Snow         = { id = 134456884,  speed = 2.5,  volume = 0.6 },
	Wood         = { id = 1612936942, speed = 1,    volume = 0.35 },
	WoodPlanks   = { id = 1612936942, speed = 1,    volume = 0.35 },
}

-- How far each floor is heard: soft ones less far, metal further.
local STEP_RANGE_SOFT = { Grass = true, LeafyGrass = true, Sand = true, Snow = true,
	Fabric = true, Mud = true, Ground = true, Carpet = true }
local STEP_RANGE_METAL = { Metal = true, DiamondPlate = true, CorrodedMetal = true, Foil = true }

-- Material -> step key, filled from MaterialSteps (above). Anything
-- unlisted falls back to step_default.
SoundKeys.MaterialStep = {}

-- Each MaterialSteps entry -> its walking and sprinting keys, and the
-- material -> key. Shared module: client and server make the same keys, so
-- the relay accepts them and everyone hears them.
for name, step in pairs(SoundKeys.MaterialSteps) do
	local ok, material = pcall(function() return Enum.Material[name] end)
	local key = "step_" .. name
	if not ok or not material then
		warn(("[SoundKeys] MaterialSteps: no material %q"):format(tostring(name)))
	elseif step.id then
		local range = STEP_RANGE_SOFT[name] and 60 or STEP_RANGE_METAL[name] and 110 or 90
		local ids = { "rbxassetid://" .. tostring(step.id) }
		local volume = tonumber(step.volume) or 0.5
		local speed = tonumber(step.speed) or 1
		SoundKeys.Defs[key] = { ids = ids, volume = volume, range = range, loop = true, rate = speed }
		SoundKeys.Defs[key .. "_sprint"] = { ids = ids, volume = volume * 1.6, range = math.floor(range * 1.45),
			loop = true, rate = speed * 1.15 }
	else
		SoundKeys.Defs[key] = { ids = {}, volume = 0, range = 0, loop = true }   -- silent
	end
	if ok and material then SoundKeys.MaterialStep[material] = key end
end

-- GUNSHOTS carry: past their range they are still heard, as DISTANT
-- gunfire (Player/Sounds, Player/SoundSpace), fading slowly out to their
-- `reach` -- seven times the range unless a def says (up to 5000 studs). A
-- gunshot is a key named fire_... (any case), or a def with gunshot = true
-- (gunshot = false: one that is not, a knife's swing). `distant = "<key>"`
-- names a sound to play past its range instead (else <key>_distant, if
-- there is one); with none, or one that will not load, the shot itself is
-- played, muffled by the distance.
function SoundKeys.IsGunshot(key)
	local def = SoundKeys.Defs[key]
	if def and def.gunshot ~= nil then return def.gunshot == true end
	return type(key) == "string" and key:sub(1, 5):lower() == "fire_"
end

-- How far away a sound is still heard at all.
function SoundKeys.Reach(key)
	local def = SoundKeys.Defs[key]
	if not def then return 0 end
	local range = tonumber(def.range) or 60
	if tonumber(def.reach) then return math.max(tonumber(def.reach), range) end
	if SoundKeys.IsGunshot(key) then return math.min(range * 7, 5000) end
	return range
end

-- The sound a gunshot is heard as from past its range, or nil (itself).
function SoundKeys.DistantOf(key)
	local def = SoundKeys.Defs[key]
	if def and type(def.distant) == "string" and SoundKeys.Defs[def.distant] then return def.distant end
	if type(key) == "string" and SoundKeys.Defs[key .. "_distant"] then return key .. "_distant" end
	return nil
end

-- Sprinting: the material's `_sprint` key, when there is one.
function SoundKeys.StepFor(material, sprinting)
	local key = (material and SoundKeys.MaterialStep[material]) or "step_default"
	if sprinting and SoundKeys.Defs[key .. "_sprint"] then return key .. "_sprint" end
	return key
end

--=====================================================================
-- PACKS' SOUNDS
--=====================================================================
-- A pack carries a ModuleScript named `Sounds` that returns its keys, in the
-- shape of Defs above:
--
--   return {
--       vault_open = { ids = { "rbxassetid://123" }, volume = 0.7, range = 60 },
--       door_open  = { ids = { 456 }, volume = 0.5, range = 60, replaces = true },
--   }
--
-- PackServer puts it in ReplicatedStorage.GlacierContent.PackSounds (one module per pack,
-- with its install Order), and this merges them -- on the server, which
-- allows the keys on the wire, and on every client, which plays them -- the
-- same way on both, from scratch each time one arrives, in install order.
--
-- SAFELY:
--   names    letters, digits and _, starting with a letter, up to 64
--   ids      numbers, "rbxassetid://<number>" or "rbxasset://..."; up to 16.
--            An entry with none it can use is left out.
--   numbers  volume 0..4 (0.5), range 1..2000 studs (60), rate 0.25..4
--   taken    a key the engine or an earlier pack already has is REFUSED,
--            unless the entry says replaces = true. Then it takes over, and
--            the sound it replaced stays as its fallback (<key>__engine, or
--            <key>__before for a pack's): a pack id that will not load plays
--            the old sound rather than nothing.
--   fallback must name a key that exists.
-- What was refused or changed is in SoundKeys.Problems ({ pack, key, text });
-- PackServer reports each with the pack, and `sound_list` shows them.
-- SoundKeys.Owner[key] is "engine" or the pack's name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

SoundKeys.PACK_FOLDER = "PackSounds"
SoundKeys.Owner = {}
SoundKeys.Problems = {}

local changed = Instance.new("BindableEvent")
SoundKeys.Changed = changed.Event

-- The engine's own, as this file made them: what every merge starts from.
local engineDefs = {}
for key, def in pairs(SoundKeys.Defs) do
	engineDefs[key] = def
	SoundKeys.Owner[key] = "engine"
end

local MAX_IDS = 16
local FIELDS = { ids = true, id = true, volume = true, range = true, loop = true,
	reach = true, distant = true, gunshot = true, speed = true, eq = true,
	rate = true, fallback = true, replaces = true, note = true, weapon = true, pitch = true,
	voices = true, gap = true, by = true, on = true }

-- An equalizer's three gains (dB, -80 .. 10), as Studio's
-- EqualizerSoundEffect has them: { low = -8.9, mid = 0, high = 0 }.
local function cleanEq(eq)
	if type(eq) ~= "table" then return nil end
	local function gain(v) return math.clamp(tonumber(v) or 0, -80, 10) end
	local out = { low = gain(eq.low or eq.LowGain), mid = gain(eq.mid or eq.MidGain), high = gain(eq.high or eq.HighGain) }
	if out.low == 0 and out.mid == 0 and out.high == 0 then return nil end
	return out
end

local function cleanId(v)
	if type(v) == "number" then
		if v > 0 and v == math.floor(v) then return "rbxassetid://" .. string.format("%d", v) end
		return nil
	end
	if type(v) ~= "string" then return nil end
	v = v:match("^%s*(.-)%s*$")
	if v:match("^%d+$") then return "rbxassetid://" .. v end
	if v:match("^rbxassetid://%d+$") then return v end
	if v:match("^rbxasset://[%w_%./%- ]+$") then return v end
	return nil
end
SoundKeys.CleanId = cleanId

function SoundKeys.ValidKeyName(key)
	return type(key) == "string" and #key <= 64 and key:match("^[%a][%w_]*$") ~= nil
end

-- A pack's entry made safe: the def and any notes, or nil and why.
function SoundKeys.Clean(def)
	if type(def) ~= "table" then return nil, "is not a table" end
	local notes = {}
	local raw = def.ids
	if raw == nil and def.id ~= nil then raw = { def.id } end
	if type(raw) ~= "table" then return nil, "has no ids" end
	local ids = {}
	for _, v in ipairs(raw) do
		local id = cleanId(v)
		if not id then
			table.insert(notes, ("%s is not a sound id (a number, or rbxassetid://number)"):format(tostring(v)))
		elseif #ids < MAX_IDS then
			table.insert(ids, id)
		end
	end
	if #ids == 0 then return nil, "has no id it can use" end
	for field in pairs(def) do
		if not FIELDS[field] then
			table.insert(notes, ("%s is not a sound setting -- left out"):format(tostring(field)))
		end
	end
	return {
		ids = ids,
		volume = math.clamp(tonumber(def.volume) or 0.5, 0, 4),
		range = math.clamp(tonumber(def.range) or 60, 1, 2000),
		loop = def.loop == true or nil,
		rate = def.rate ~= nil and math.clamp(tonumber(def.rate) or 1, 0.25, 4) or nil,
		pitch = def.pitch ~= nil and math.clamp(tonumber(def.pitch) or 1, 0.25, 4) or nil,
		fallback = type(def.fallback) == "string" and def.fallback or nil,
		reach = tonumber(def.reach) and math.clamp(tonumber(def.reach), 1, 5000) or nil,
		distant = type(def.distant) == "string" and def.distant or nil,
		gunshot = type(def.gunshot) == "boolean" and def.gunshot or nil,
		weapon = type(def.weapon) == "boolean" and def.weapon or nil,   -- follows the Weapons volume when heard from others
		-- PLAYBACK SPEED (Studio's PlaybackSpeed): slower is lower and longer.
		speed = tonumber(def.speed) and math.clamp(tonumber(def.speed), 0.05, 4) or nil,
		-- HEARD BY YOU ALONE (GlacierModules/UiSound, which says what these are).
		voices = tonumber(def.voices) and math.clamp(math.floor(tonumber(def.voices)), 1, 8) or nil,
		gap = tonumber(def.gap) and math.clamp(tonumber(def.gap), 0, 60) or nil,
		by = type(def.by) == "string" and def.by or nil,
		on = type(def.on) == "string" and def.on or nil,
		-- AN EQUALIZER over it (Studio's EqualizerSoundEffect): gains in dB.
		eq = cleanEq(def.eq),
	}, notes
end

local loaded = {}     -- [module] = its table, or false when it would not load
local loadError = {}  -- [module] = why it would not load

-- (ReplicatedStorage.GlacierContent's, or the root's: GlacierModules/Content.)
local function packFolder()
	local root = ReplicatedStorage:FindFirstChild("GlacierContent")
	return (root and root:FindFirstChild(SoundKeys.PACK_FOLDER)) or ReplicatedStorage:FindFirstChild(SoundKeys.PACK_FOLDER)
end

local function packModules()
	local folder = packFolder()
	local list = {}
	if not folder then return list end
	for _, m in ipairs(folder:GetChildren()) do
		if m:IsA("ModuleScript") then table.insert(list, m) end
	end
	table.sort(list, function(a, b)
		local oa, ob = tonumber(a:GetAttribute("Order")) or 0, tonumber(b:GetAttribute("Order")) or 0
		if oa ~= ob then return oa < ob end
		return a.Name < b.Name
	end)
	return list
end

-- Every pack's keys, from the engine's own up, in install order.
function SoundKeys.Refresh()
	for key in pairs(SoundKeys.Defs) do
		if not engineDefs[key] then SoundKeys.Defs[key] = nil end
	end
	table.clear(SoundKeys.Owner)
	for key, def in pairs(engineDefs) do
		SoundKeys.Defs[key] = def
		SoundKeys.Owner[key] = "engine"
	end
	table.clear(SoundKeys.Problems)
	local function problem(pack, key, text)
		table.insert(SoundKeys.Problems, { pack = pack, key = key, text = text })
	end

	for _, module in ipairs(packModules()) do
		local pack = module:GetAttribute("Pack") or module.Name
		local defs = loaded[module]
		if defs == nil then
			local ok, result = pcall(require, module)
			defs = (ok and type(result) == "table") and result or false
			loaded[module] = defs
			if not defs then
				loadError[module] = ok and "its Sounds module should return a table"
					or ("its Sounds module did not load: " .. tostring(result))
			end
		end
		if not defs then problem(pack, nil, loadError[module] or "its Sounds module did not load") end
		if defs then
			local keys = {}
			for key in pairs(defs) do table.insert(keys, key) end
			table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
			local added = {}
			for _, key in ipairs(keys) do
				local raw = defs[key]
				if not SoundKeys.ValidKeyName(key) then
					problem(pack, tostring(key), "is not a usable key: letters, digits and _, starting with a letter, up to 64")
				else
					local clean, notes = SoundKeys.Clean(raw)
					if not clean then
						problem(pack, key, notes)
					else
						for _, note in ipairs(notes) do problem(pack, key, note) end
						local owner = SoundKeys.Owner[key]
						if owner and owner ~= pack and raw.replaces ~= true then
							problem(pack, key, ("is already %s -- left out; set replaces = true to take it over")
								:format(owner == "engine" and "the engine's" or (owner .. "'s")))
						else
							if owner and owner ~= pack then
								local keep = key .. (owner == "engine" and "__engine" or "__before")
								SoundKeys.Defs[keep] = SoundKeys.Defs[key]
								SoundKeys.Owner[keep] = owner
								if not clean.fallback then clean.fallback = keep end
							end
							SoundKeys.Defs[key] = clean
							SoundKeys.Owner[key] = pack
							added[key] = clean
						end
					end
				end
			end
			for key, def in pairs(added) do
				if def.fallback and not SoundKeys.Defs[def.fallback] then
					problem(pack, key, ("falls back to %s, which is no sound key -- no fallback"):format(def.fallback))
					def.fallback = nil
				end
			end
		end
	end
	changed:Fire()
end

-- What a pack's merge said about it.
function SoundKeys.ProblemsOf(pack)
	local out = {}
	for _, p in ipairs(SoundKeys.Problems) do
		if p.pack == pack then table.insert(out, p) end
	end
	return out
end

-- Kept up to date on whichever side this runs: a pack installed later
-- (pack_load) merges in as its module arrives.
task.spawn(function()
	local folder = packFolder()
	if not folder then
		local Content = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Content"))
		folder = RunService:IsServer() and Content.Make(SoundKeys.PACK_FOLDER) or Content.WaitFolder(SoundKeys.PACK_FOLDER, 60)
	end
	if not folder then return end
	local queued = false
	local function soon(module)
		if module then
			loaded[module] = nil
			loadError[module] = nil
		end
		if queued then return end
		queued = true
		task.defer(function()
			queued = false
			SoundKeys.Refresh()
		end)
	end
	folder.ChildAdded:Connect(soon)
	folder.ChildRemoved:Connect(soon)
	if #folder:GetChildren() > 0 then SoundKeys.Refresh() end
end)

--=====================================================================
-- A WEAPON'S OWN SOUNDS, HEARD BY EVERYONE
--=====================================================================
-- What others hear of a weapon travels as a sound key. A weapon module's
-- sound with no netKey (sounds.Fire = { id = ..., volume = ... }) -- or one
-- no pack registered -- was heard by the one firing it and nobody else, and
-- an NPC firing that gun made the engine's stand-in noise. Such a sound is
-- given a key of its own, w_<class>_<sound> (w_M1911_Fire), worked out from
-- the installed weapons the same way on the server and on every screen: a
-- shot is heard by everyone, an NPC's included, in the gun's own voice.

local weaponBuiltAt = -math.huge
local classOfStats = setmetatable({}, { __mode = "k" })

local function weaponKeyName(class, soundName)
	local n = string.gsub(tostring(soundName), "[^%w_]", "_")
	local c = string.gsub(tostring(class), "[^%w_]", "_")
	return "w_" .. string.sub(c, 1, math.max(64 - 3 - #n, 1)) .. "_" .. n
end
SoundKeys.WeaponKeyName = weaponKeyName

local function itemRegistry()
	local folderOk, module = pcall(function() return (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("ItemRegistry") end)
	if not (folderOk and module) then return nil end
	local ok, registry = pcall(require, module)
	if ok and type(registry) == "table" then return registry end
	return nil
end

local function buildWeaponKeys()
	weaponBuiltAt = os.clock()
	local registry = itemRegistry()
	if not (registry and registry.All) then return end
	local ok, all = pcall(registry.All)
	if not (ok and type(all) == "table") then return end
	for class, stats in pairs(all) do
		if type(stats) == "table" and type(stats.sounds) == "table" then
			classOfStats[stats] = class
			for soundName, sd in pairs(stats.sounds) do
				if type(sd) == "table" and type(soundName) == "string" then
					local own = sd.netKey
					if not (type(own) == "string" and SoundKeys.Defs[own]) then
						local key = weaponKeyName(class, soundName)
						if not SoundKeys.Defs[key] then
							local fire = string.lower(soundName) == "fire"
							local clean = SoundKeys.Clean({ ids = sd.ids, id = sd.id,
								volume = tonumber(sd.volume) or 0.8, range = fire and 300 or 60,
								gunshot = fire, pitch = sd.pitch, weapon = true })
							if clean then
								SoundKeys.Defs[key] = clean
								SoundKeys.Owner[key] = "weapon"
							end
						end
					end
				end
			end
		end
	end
end

-- A key's sound, a weapon's own key (w_...) worked out when first asked.
function SoundKeys.Get(key)
	if type(key) ~= "string" then return nil end
	local def = SoundKeys.Defs[key]
	if def then return def end
	if string.sub(key, 1, 2) == "w_" and os.clock() - weaponBuiltAt > 2 then
		buildWeaponKeys()
		return SoundKeys.Defs[key]
	end
	return nil
end

-- The key others hear a weapon's `soundName` (Fire, Reload...) by: its
-- module's netKey when that is a sound key, else its own (w_...). nil when
-- the weapon has no such sound.
function SoundKeys.NetKeyFor(stats, soundName)
	if type(stats) ~= "table" or type(stats.sounds) ~= "table" then return nil end
	local sd = stats.sounds[soundName]
	if type(sd) ~= "table" then return nil end
	if type(sd.netKey) == "string" and SoundKeys.Get(sd.netKey) then return sd.netKey end
	local class = classOfStats[stats]
	if not class then
		local registry = itemRegistry()
		class = registry and registry.ClassOf and registry.ClassOf(stats) or nil
		if class then classOfStats[stats] = class end
	end
	if not class then return nil end
	local key = weaponKeyName(class, soundName)
	if not SoundKeys.Get(key) then buildWeaponKeys() end
	return SoundKeys.Defs[key] and key or nil
end

return SoundKeys