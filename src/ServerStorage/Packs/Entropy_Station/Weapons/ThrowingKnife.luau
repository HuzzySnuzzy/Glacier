-- Throwing Knife -- Entropy Station pack weapon (ROGUE).
--
-- Thrown, not swung: each one flies (projectile, below) under gravity, end
-- over end, and the server decides what it hits. A rogue's stealth makes
-- the throw after a quiet spell a STEALTH STRIKE (Classes): more damage, and
-- the knife goes through everyone in its way. Borrows the Knife's
-- animations and sounds; its world model is the box beside this module.
local Knife = "Knife"

return {
	name = "Throwing Knife",
	slot = "secondary",
	class = "rogue",
	holdLike = Knife,
	ads = false,   -- thrown, not sighted

	isAuto = false,
	fireRate = 110,
	magSize = 4,
	maxReserve = math.huge,
	reloadTime = 1.1,
	damage = 34,
	range = 120,
	equipTime = 0.4,
	armorRatio = 0.7,
	headshotMultiplier = 2,

	-- FLIES: 110 studs/s at the start, a third of gravity, spinning
	-- (model = "self": a copy of this weapon's own model).
	projectile = {
		speed = 110,
		gravity = 0.35,
		radius = 0.2,
		life = 2.5,
		pierce = 0,
		model = "self",
	},

	viewmodelAnims = {
		Idle    = { id = "rbxassetid://116630545706868", looped = true },
		Walk    = { id = "rbxassetid://116630545706868", looped = true },
		Jump    = { id = "rbxassetid://116630545706868", looped = true },
		Equip   = { id = "rbxassetid://79310579214716", looped = false, priority = Enum.AnimationPriority.Action3 },
		Fire    = { id = "rbxassetid://99908256457115", looped = false, priority = Enum.AnimationPriority.Action3 },
		Inspect = { id = "rbxassetid://97549876305545", looped = false, priority = Enum.AnimationPriority.Action3 },
	},
	sounds = {
		Fire    = { id = "rbxassetid://118786671060829", volume = 0.7, pitch = 1.25, pitchVar = 0.08, netKey = "fire_" .. Knife },
		DryFire = { id = "rbxassetid://118786671060829", volume = 0.3 },
		Equip   = { id = "rbxassetid://120927697011937", volume = 0.5 },
	},
	recoil = {
		scale = 0.6,
		variance = 0.4,
		jitterDegrees = 0.1,
		pattern = { Vector2.new(0, 0), Vector2.new(0, 0.4), Vector2.new(0.05, 0.8) },
	},
	accuracy = {
		base = 0.0015, moving = 0.02, air = 0.08, crouchMul = 0.75,
		perShot = 0.004, max = 0.05, recovery = 0.1, maxSpeed = 17.9,
	},
	tracer = { chance = 0 },
	impact = { particles = 6, holeSize = 0.2 },
	puppetAnims = {},

	survival = {
		category = "Weapon",
		stack = 1,
		description = "Balanced blades for throwing. A rogue's: quiet first, then a stealth strike.",
		recipe = {
			station = "Workbench",
			inputs = { { "ScrapMetal", 3 }, { "Tape", 1 } },
		},
	},
}
