-- Ice Pick -- the Tycoon pack's tool: what everybody starts with, and what the other
-- three are made from.
--
-- A melee weapon to the engine, so it is held, swung, seen in your hands and on your
-- body as any other is; a swing near ice is a blow to it (Gamemodes/Tycoon/Mine). What
-- ice it can break is the plot's to say (a tycoon_perk's Pick and Power), not this
-- module's. It hurts nobody: the mode sees to that.
--
-- It borrows the Knife's animations and sounds, so it needs no assets of its own; give
-- it its own by replacing those ids. The models (tools/build_picks.py makes them) are a few
-- boxes each: swap in yours, its handle the first part in it, the head at the handle's
-- back end (+Z) and the point to its left (-X): that is away from you as you hold it.
local Knife = "Knife"

return {
	name = "Ice Pick",
	slot = "melee",
	holdLike = Knife,
	-- Where along its handle your hand closes: in the wrapping (first person).
	holdAt = Vector3.new(0, 0, -0.9),
	-- Where the arms and it are in your view: straight ahead of you, not off to the left. (The
	-- engine's viewmodel_offset_x is -0.8, and this goes on top: 0 between them.)
	viewmodelOffset = CFrame.new(0.8, 0, 0),
	-- In a body's hand (yours from behind, everybody else's): by the grip, the head up and
	-- a little forward, the point ahead.
	bodyGrip = CFrame.fromMatrix(Vector3.new(0, -0.22, -0.82), Vector3.new(0, 0.966, -0.259), Vector3.new(1, 0, 0), Vector3.new(0, -0.259, -0.966)),

	maxPlayerSpeed = 22.73,
	isAuto = true,
	fireRate = 80,
	magSize = math.huge,
	maxReserve = math.huge,
	reloadTime = 0,
	damage = 20,
	range = 7,
	recoilPitch = 5.0,
	recoilRoll = 4.0,
	equipTime = 0.5,

	armorRatio = 0.5,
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
		Fire    = { id = "rbxassetid://118786671060829", volume = 0.7, pitch = 0.85, pitchVar = 0.08, netKey = "fire_" .. Knife },
		DryFire = { id = "rbxassetid://118786671060829", volume = 0.4 },
		Equip   = { id = "rbxassetid://120927697011937", volume = 0.5 },
		Inspect = { id = "rbxassetid://118779505214540", volume = 0.5, pitchVar = 0.06 },
	},
	recoil = {
		scale = 0.8,
		variance = 0.5,
		jitterDegrees = 0.1,
		pattern = { Vector2.new(0, 0), Vector2.new(0.05, 0.6), Vector2.new(0.1, 1.1) },
	},
	accuracy = {
		base = 0.0020, moving = 0.048, air = 0.16, crouchMul = 0.80,
		perShot = 0.0060, max = 0.12, recovery = 0.080, maxSpeed = 17.9,
	},
	cooldownMul = 0.45,
	tracer = { color = Color3.fromRGB(200, 236, 255), width = 0.05, life = 0.06, chance = 0 },
	-- (No bullet's sound where it lands: the ice has its own, Sounds' ty_chip.)
	impact = { particles = 14, holeSize = 0, sound = false },
	puppetAnims = {},
}
