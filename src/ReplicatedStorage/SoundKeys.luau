-- ModuleScript: ReplicatedStorage/SoundKeys
-- Shared client/server registry. The wire carries these keys; only the client
-- ever resolves one to an asset. Server requires this purely to allowlist
-- incoming keys and to know each sound's audible range for recipient culling.

local SoundKeys = {}

-- range is in studs. At Glacier's 1 stud = 11 units, 90 studs = ~1000 units,
-- which is roughly CS:GO footstep audibility.
--
-- loop = true marks a CONTINUOUS asset -- a walking track rather than a
-- single step. It is played as one loop and networked as a state (on/off,
-- pitch) instead of as one event per stride; see Player/Sounds, LOOPS. Leave
-- it off for single samples, which are played once per stride. The step keys
-- below share a walking track, so they loop.
SoundKeys.Defs = {
	step_default = { ids = {"rbxassetid://107959629397549"}, volume = 0.5, range = 90, loop = true },
	step_metal   = { ids = {"rbxassetid://107959629397549"}, volume = 0.6, range = 110, loop = true },
	step_soft    = { ids = {"rbxassetid://107959629397549"}, volume = 0.35, range = 60, loop = true },

	-- SPRINTING: what your feet sound like while you sprint, so it is heard
	-- -- by you and by everyone near -- and not mistaken for a run. Louder,
	-- carried further, and a quicker stride: `rate` multiplies the pace the
	-- speed already gives the track, and `gain` is how much louder than the
	-- walking key it is in your own mix (cl_footstepVolume). The same track
	-- as walking until a running one is put here: swap the id.
	step_default_sprint = { ids = {"rbxassetid://107959629397549"}, volume = 0.8, range = 130, loop = true, rate = 1.15, gain = 1.6 },
	step_metal_sprint   = { ids = {"rbxassetid://107959629397549"}, volume = 0.95, range = 150, loop = true, rate = 1.15, gain = 1.6 },
	step_soft_sprint    = { ids = {"rbxassetid://107959629397549"}, volume = 0.55, range = 90, loop = true, rate = 1.15, gain = 1.6 },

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

-- Material -> step key. Anything unlisted falls back to step_default.
SoundKeys.MaterialStep = {
	[Enum.Material.Metal]        = "step_metal",
	[Enum.Material.DiamondPlate] = "step_metal",
	[Enum.Material.CorrodedMetal]= "step_metal",
	[Enum.Material.Grass]        = "step_soft",
	[Enum.Material.Sand]         = "step_soft",
	[Enum.Material.Snow]         = "step_soft",
	[Enum.Material.Fabric]       = "step_soft",
	[Enum.Material.Concrete]     = "step_default",
	[Enum.Material.Wood]         = "step_default",
	[Enum.Material.WoodPlanks]   = "step_default",
}

-- Sprinting: the material's `_sprint` key, when there is one.
function SoundKeys.StepFor(material, sprinting)
	local key = (material and SoundKeys.MaterialStep[material]) or "step_default"
	if sprinting and SoundKeys.Defs[key .. "_sprint"] then return key .. "_sprint" end
	return key
end

return SoundKeys