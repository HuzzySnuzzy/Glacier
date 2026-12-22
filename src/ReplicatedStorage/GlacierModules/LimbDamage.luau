-- ModuleScript: LimbDamage
-- Parent: ReplicatedStorage
--
-- DAMAGE BY LIMB: how much a hit on each part of an R6 body counts, times a
-- weapon's damage. Health.Damage asks here for every shot that carries its
-- weapon's stats.
--
-- A weapon module says its own with `limbDamage` (any of the six; the rest
-- come from its class):
--
--   limbDamage = { Head = 4, Torso = 1, LeftArm = 1, RightArm = 1, LeftLeg = 0.75, RightLeg = 0.75 },
--
-- Its CLASS is its ammo type (ammoType: pistol, smg, ar, shotgun, lmg,
-- sniper), or melee for a melee weapon, or `limbClass` to name one outright.
-- A class here has its defaults (CLASS below); none of these (a pack's own
-- ammo type, no ammo type at all): the engine's, Counter-Strike's.
--
-- What wins, most to least: the weapon's own limbDamage, then a body's own
-- HitMult_<group> attribute (a game mode's: Zombies hits legs in full), then
-- the class defaults, then the engine's.
--
-- Dev Tools' Weapons tab edits a weapon's (Damage by limb). Plain Lua, so
-- the plugin can read it too.

local LimbDamage = {}

-- The six, as they are written in a module, and the part each is.
LimbDamage.KEYS = { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }
LimbDamage.PART = {
	Head = "Head", Torso = "Torso", LeftArm = "Left Arm", RightArm = "Right Arm",
	LeftLeg = "Left Leg", RightLeg = "Right Leg",
}
-- A part's key. (The root counts as the torso.)
LimbDamage.KEY_OF = {
	Head = "Head", Torso = "Torso", HumanoidRootPart = "Torso",
	["Left Arm"] = "LeftArm", ["Right Arm"] = "RightArm",
	["Left Leg"] = "LeftLeg", ["Right Leg"] = "RightLeg",
}

-- THE ENGINE'S: Counter-Strike's hitgroups (Health's own table).
LimbDamage.ENGINE = { Head = 4, Torso = 1, LeftArm = 1, RightArm = 1, LeftLeg = 0.75, RightLeg = 0.75 }

-- BY CLASS. Rifles and pistols keep Counter-Strike's 4x head; the spray
-- guns less (a whole mag at the head would be over at once), a shotgun's
-- pellets much less, a sniper's body shot a little more.
LimbDamage.CLASS = {
	pistol  = { Head = 4,   Torso = 1,    LeftArm = 1, RightArm = 1, LeftLeg = 0.75, RightLeg = 0.75 },
	ar      = { Head = 4,   Torso = 1,    LeftArm = 1, RightArm = 1, LeftLeg = 0.75, RightLeg = 0.75 },
	smg     = { Head = 3,   Torso = 1,    LeftArm = 1, RightArm = 1, LeftLeg = 0.75, RightLeg = 0.75 },
	lmg     = { Head = 3,   Torso = 1,    LeftArm = 1, RightArm = 1, LeftLeg = 0.8,  RightLeg = 0.8 },
	shotgun = { Head = 2,   Torso = 1,    LeftArm = 1, RightArm = 1, LeftLeg = 0.8,  RightLeg = 0.8 },
	sniper  = { Head = 4,   Torso = 1.25, LeftArm = 1, RightArm = 1, LeftLeg = 0.85, RightLeg = 0.85 },
	melee   = { Head = 1.5, Torso = 1,    LeftArm = 1, RightArm = 1, LeftLeg = 1,    RightLeg = 1 },
}

-- A weapon's class, or nil.
function LimbDamage.ClassOf(stats)
	if type(stats) ~= "table" then return nil end
	local named = stats.limbClass or stats.ammoType
	if type(named) == "string" and named ~= "" then
		named = string.lower(named)
		if LimbDamage.CLASS[named] then return named end
	end
	if stats.slot == "melee" then return "melee" end
	return nil
end

-- What a weapon's class (or the engine) gives a limb, by its key.
function LimbDamage.Default(stats, key)
	local class = LimbDamage.ClassOf(stats)
	local set = class and LimbDamage.CLASS[class] or LimbDamage.ENGINE
	return set[key] or LimbDamage.ENGINE[key] or 1
end

-- HOW MUCH A HIT ON `partName` COUNTS for this weapon: the multiplier, and
-- whether the weapon said so itself (true) or it is its class's (false).
-- nil: nothing to say (no stats, or not one of the six).
function LimbDamage.For(stats, partName)
	if type(stats) ~= "table" then return nil end
	local key = LimbDamage.KEY_OF[partName]
	if not key then return nil end
	local own = type(stats.limbDamage) == "table" and tonumber(stats.limbDamage[key]) or nil
	if own then return math.max(own, 0), true end
	local class = LimbDamage.ClassOf(stats)
	if class then return LimbDamage.CLASS[class][key], false end
	return nil
end

return LimbDamage
