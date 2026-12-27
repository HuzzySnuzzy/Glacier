-- Mending Wand -- Entropy Station pack weapon (HEALER).
--
-- Fires slow green bolts (projectile, below): one that reaches a friend
-- MENDS them (heal; with Entropy every player is a friend, mp_coop), one
-- that reaches anything else HURTS it. A healer's gear adds to both: `heal`
-- to the mending, `damage` to the hurting (Classes). Borrows the Knife's
-- animations; its world model is the box beside this module.
local Knife = "Knife"

return {
	name = "Mending Wand",
	slot = "secondary",
	class = "healer",
	holdLike = Knife,
	ads = false,   -- a wand has no sights

	isAuto = true,
	fireRate = 150,
	magSize = 12,
	maxReserve = math.huge,
	reloadTime = 1.6,
	damage = 12,
	range = 150,
	equipTime = 0.5,
	armorRatio = 0.8,
	headshotMultiplier = 1.25,

	projectile = {
		speed = 75,
		gravity = 0,
		radius = 0.35,
		life = 2,
		heal = 14,
		color = Color3.fromRGB(110, 235, 130),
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
		Fire    = { id = "rbxassetid://7644992112", volume = 0.5, pitch = 1.6, pitchVar = 0.1, netKey = "power_switch" },
		DryFire = { id = "rbxassetid://118786671060829", volume = 0.3 },
		Equip   = { id = "rbxassetid://120927697011937", volume = 0.5 },
	},
	recoil = {
		scale = 0.3,
		variance = 0.3,
		jitterDegrees = 0.05,
		pattern = { Vector2.new(0, 0), Vector2.new(0, 0.2) },
	},
	accuracy = {
		base = 0.001, moving = 0.01, air = 0.04, crouchMul = 0.8,
		perShot = 0.002, max = 0.03, recovery = 0.1, maxSpeed = 17.9,
	},
	tracer = { chance = 0 },
	impact = { particles = 4, holeSize = 0 },
	puppetAnims = {},

	survival = {
		category = "Weapon",
		stack = 1,
		description = "Green bolts that mend a friend and sting anything else. A healer's.",
		recipe = {
			station = "Workbench",
			inputs = { { "Pipe", 1 }, { "Battery", 1 }, { "Circuit", 1 } },
		},
	},
}
