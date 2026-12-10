-- ModuleScript: ReplicatedStorage/SoundKeys
-- Shared client/server registry. The wire carries these keys; only the client
-- ever resolves one to an asset. Server requires this purely to allowlist
-- incoming keys and to know each sound's audible range for recipient culling.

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
	swim         = { ids = {"rbxasset://sounds/action_swim.mp3"}, volume = 0.45, range = 60, loop = true },
	land         = { ids = {"rbxassetid://137033663835090"}, volume = 0.6, range = 80 },
	-- A landing that HURTS, on top of the land thud: played for any landing
	-- over sv_falldamage_safe (Player/Sounds), the same test that reports the
	-- damage. Swap the id here to change it.
	falldamage   = { ids = {"rbxassetid://155288625"}, volume = 0.8, range = 100 },
	-- An NPC's melee swing landing (the Entropy Station pack's zeds). Roblox's own
	-- sword lunge until something better is put here.
	zed_swipe    = { ids = {"rbxasset://sounds/swordlunge.wav"}, volume = 0.7, range = 60 },
	-- A soldier calling out as it spots someone and tells its side (the
	-- Entropy Station pack's soldiers: sounds.alert). At most every few
	-- seconds per soldier (NPCServer's ALERT_COOLDOWN).
	soldier_alert = { ids = {"rbxassetid://6066104082"}, volume = 0.9, range = 140 },
	-- ANYONE DYING: a player, a dummy, an NPC (PlayerLifecycleServer). An NPC
	-- kind can have its own (sounds.death = key) or none (false).
	death        = { ids = {"rbxassetid://9125651364"}, volume = 0.9, range = 120 },

	-- DOORS (MoverServer), on every toggle mover unless it says otherwise:
	-- MoverSoundOpen / Close / Shut / Locked / Unlock / Lock on the door name
	-- another key here ("none" for silence), MoverSounds = false silences
	-- them all. PLACEHOLDERS: Roblox's own built-in sounds until real ones
	-- go in -- swap the ids here and every door changes.
	door_open    = { ids = {"rbxasset://sounds/swoosh.wav"}, volume = 0.5, range = 60, fallback = "dryfire" },   -- starts opening
	door_close   = { ids = {"rbxasset://sounds/swoosh.wav"}, volume = 0.4, range = 60, fallback = "dryfire" },   -- starts closing
	door_shut    = { ids = {"rbxasset://sounds/collide.wav"}, volume = 0.6, range = 70 },                        -- finished closing
	door_locked  = { ids = {"rbxasset://sounds/clickfast.wav"}, volume = 0.6, range = 40, fallback = "dryfire" }, -- refused: locked, no keycard, no power
	door_unlock  = { ids = {"rbxasset://sounds/electronicpingshort.wav"}, volume = 0.5, range = 40, fallback = "dryfire" },
	door_lock    = { ids = {"rbxasset://sounds/electronicpingshort.wav"}, volume = 0.5, range = 40, fallback = "dryfire" },

	-- POWER (PowerServer). Placeholders too.
	power_down   = { ids = {"rbxasset://sounds/collide.wav"}, volume = 0.8, range = 200 },                       -- a grid goes dead: heard by everyone in it
	power_up     = { ids = {"rbxasset://sounds/electronicpingshort.wav"}, volume = 0.6, range = 200, fallback = "dryfire" },
	power_switch = { ids = {"rbxasset://sounds/switch.wav"}, volume = 0.6, range = 50, fallback = "dryfire" },    -- a breaker or generator thrown

	-- Weapon keys. Add one per weapon; WeaponServer already speaks in keys.
	fire_default = { ids = {"rbxasset://sounds/action_get_up.mp3"}, volume = 0.8, range = 250 },
	dryfire      = { ids = {"rbxasset://sounds/action_get_up.mp3"}, volume = 0.3, range = 30 },
	
	
	fire_ak47 = { ids = {"rbxassetid://76827549463931"}, volume = 0.85, range = 300 },
	fire_M4A1 = { ids = {"rbxassetid://18511610136"}, volume = 0.85, range = 250 },
	fire_USP = { ids = {"rbxassetid://118438076092471"}, volume = 0.85, range = 250 },
	fire_Knife = { ids = {"rbxassetid://118786671060829"}, volume = 0.85, range = 50 },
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

-- Sprinting: the material's `_sprint` key, when there is one.
function SoundKeys.StepFor(material, sprinting)
	local key = (material and SoundKeys.MaterialStep[material]) or "step_default"
	if sprinting and SoundKeys.Defs[key .. "_sprint"] then return key .. "_sprint" end
	return key
end

return SoundKeys