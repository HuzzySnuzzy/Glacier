-- Zombie Shield -- the Zombies pack's shield, built from three parts at a
-- workbench (Gamemodes/Zombies/Craftables: shield; Shield has the rules).
--
-- Held (slot 4: key 4, d-pad up) it takes zombies' blows from in front; on
-- your back it takes them from behind (holster "back_shield"); fire bashes
-- every zombie in front of you, throwing them back (`shield.bash`). Its
-- strength, `shield.durability`, comes off with every blow it takes; at
-- none it breaks. It doesn't aim (ads = false). In first person it is held
-- as the Knife is (holdLike), moved by viewmodelOffset -- give it a `grip`
-- (or a GripAttachment) to hold it another way.
--
-- Its model is the boxes beside this module: Handle (held), Body, Top and
-- Bottom -- the three parts found round a map are copies of those pieces,
-- so a model of your own wants pieces with the same names (or its own part
-- looks: Craftables). HolsterAttachment, in Body, is how it sits on a back:
-- its -z is the shield's face. It borrows the Knife's animations and sounds;
-- give it its own by replacing those ids.
local Knife = "Knife"

return {
	name = "Zombie Shield",
	slot = "any",
	-- Never in the Mystery Crate, the gunsmith or give-all: it is built.
	hidden = true,
	holdLike = Knife,
	-- Carried, not held: flat on your back, over any slung gun (BodyGear).
	holster = "back_shield",
	holsterSound = "gear_rattle",
	holsterJiggle = 0.8,
	-- No aiming down its sights: it has none, and up the middle it hid
	-- everything.
	ads = false,

	maxPlayerSpeed = 19,
	isAuto = false,
	fireRate = 60,
	magSize = math.huge,
	maxReserve = math.huge,
	reloadTime = 0,
	-- The bash's damage is shield.bash's, to everything in front: none from
	-- the swing itself.
	damage = 0,

	-- In first person: low on the left, its face toward the view.
	viewmodelOffset = CFrame.new(-0.55, -0.25, 0.35),
	range = 6,
	recoilPitch = 4.0,
	recoilRoll = 2.0,
	equipTime = 0.5,

	armorRatio = 0.6,
	piercesHelmet = true,
	falloffStart = 100,
	falloffEnd = 400,
	falloffMin = 0.5,

	shield = {
		durability = 1500,   -- damage it takes before it breaks
		front = 0.3,         -- held: blows from this far round in front (a dot; 0.3 is about 72 degrees each side)
		back = true,         -- on your back: blows from behind too
		behind = 0.4,        -- how far round behind
		lets = 0,            -- share of a blocked blow that still reaches you
		bashPush = 30,       -- studs a second a bash throws a zombie back
		-- THE BASH (fire): every zombie this near, in front, hurt and thrown back.
		bash = {
			damage = 150,    -- each one (the knife's, sv_melee_damage)
			range = 6.5,     -- studs
			cone = 0.35,     -- how far round in front (a dot: about 70 degrees each side)
			stagger = 0.7,   -- seconds it reels once it lands
		},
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
		Fire    = { id = "rbxassetid://118786671060829", volume = 0.8, pitch = 0.6, pitchVar = 0.06, netKey = "fire_" .. Knife },
		DryFire = { id = "rbxassetid://118786671060829", volume = 0.4 },
		Equip   = { id = "rbxassetid://120927697011937", volume = 0.6, pitch = 0.8 },
		Inspect = { id = "rbxassetid://118779505214540", volume = 0.5, pitchVar = 0.06 },
	},
	recoil = {
		scale = 1.0,
		variance = 0.6,
		jitterDegrees = 0.12,
		pattern = { Vector2.new(0, 0), Vector2.new(0.05, 0.6) },
	},
	accuracy = {
		base = 0.0020, moving = 0.048, air = 0.16, crouchMul = 0.80,
		perShot = 0.0060, max = 0.12, recovery = 0.080, maxSpeed = 17.9,
	},
	cooldownMul = 0.45,
	tracer = { color = Color3.fromRGB(200, 200, 200), width = 0.05, life = 0.06, chance = 0 },
	impact = { particles = 10, holeSize = 0.3 },
	puppetAnims = {},
}
