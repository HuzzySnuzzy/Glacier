-- Pipe Club -- Entropy Station pack weapon.
--
-- The core pack's Knife, made heavier: slower swings that hit harder, a
-- little more reach, and it slows you down. It borrows the Knife's
-- animations and sounds, so it needs no assets of its own; give it its own
-- by replacing those ids. Its world model is the box beside this module.
local Knife = "Knife"

return {
	name = "Pipe Club",
	slot = "melee",
	-- Held in first person as the Knife is (its animations below are the
	-- Knife's): the pipe along the blade, the hand near one end.
	holdLike = Knife,

	maxPlayerSpeed = 21,
	isAuto = true,
	fireRate = 75,
	magSize = math.huge,
	maxReserve = math.huge,
	reloadTime = 0,
	damage = 45,
	range = 6.5,
	recoilPitch = 6.0,
	recoilRoll = 4.0,
	equipTime = 0.7,

	armorRatio = 0.6,
	piercesHelmet = true,
	falloffStart = 100,
	falloffEnd = 400,
	falloffMin = 0.5,

	viewmodelAnims = {
		Idle    = { id = "rbxassetid://116630545706868", looped = true },
		Walk    = { id = "rbxassetid://116630545706868", looped = true },
		Jump    = { id = "rbxassetid://116630545706868", looped = true },
		Equip   = { id = "rbxassetid://79310579214716", looped = false, priority = Enum.AnimationPriority.Action3 },
		Fire    = { id = "rbxassetid://99908256457115", looped = false, priority = Enum.AnimationPriority.Action3 },
		Inspect = { id = "rbxassetid://97549876305545", looped = false, priority = Enum.AnimationPriority.Action3 },
	},
	sounds = {
		Fire    = { id = "rbxassetid://118786671060829", volume = 0.8, pitch = 0.8, pitchVar = 0.06, netKey = "fire_" .. Knife },
		DryFire = { id = "rbxassetid://118786671060829", volume = 0.4 },
		Equip   = { id = "rbxassetid://120927697011937", volume = 0.5 },
		Inspect = { id = "rbxassetid://118779505214540", volume = 0.5, pitchVar = 0.06 },
	},
	recoil = {
		scale = 1.0,
		variance = 0.6,
		jitterDegrees = 0.12,
		pattern = { Vector2.new(0, 0), Vector2.new(0.05, 0.8), Vector2.new(0.1, 1.5) },
	},
	accuracy = {
		base = 0.0020, moving = 0.048, air = 0.16, crouchMul = 0.80,
		perShot = 0.0060, max = 0.12, recovery = 0.080, maxSpeed = 17.9,
	},
	cooldownMul = 0.45,
	tracer = { color = Color3.fromRGB(255, 230, 150), width = 0.05, life = 0.06, chance = 0 },
	impact = { particles = 10, holeSize = 0.3 },
	puppetAnims = {},

	survival = {
		category = "Weapon",
		stack = 1,
		description = "A steel pipe with a taped grip. Slow, heavy, and better than nothing.",
		recipe = {
			station = "Workbench",
			inputs = { { "Pipe", 1 }, { "Tape", 2 }, { "ScrapMetal", 1 } },
		},
	},
}
