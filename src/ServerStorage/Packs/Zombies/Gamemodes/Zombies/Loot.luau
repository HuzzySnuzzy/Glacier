-- ModuleScript: Zombies/Loot
--
-- What the Mystery Crate holds, what the Upgrader makes of each gun, and the
-- power-ups. Dev Tools' Hooks tab (Zombies) writes this file (Save); it is plain
-- data, so editing it by hand works too. Weapon names are their modules'
-- names (case does not matter).
return {
	crate = {
		cost = 950,          -- points a go
		moveAfter = 4,       -- goes before it may move on
		moveChance = 0.25,   -- the chance it moves on, each go after that
		upgraded = false,    -- upgraded guns come out too (a quarter as often as their own)
		specials = 0.25,     -- a special weapon comes out this often against a gun of the same weight
		-- What it can give, and how often against the rest (a weight).
		-- Empty: every installed gun, the same.
		weapons = {
		},
		-- A map's own list, used instead of `weapons` on that map (its name,
		-- with or without "Zombies_"): Depot = { ak47 = 1, Arc_Pistol = 1 }.
		maps = {
		},
	},

	-- SPECIAL WEAPONS: each made at the start of a game from a gun that is
	-- installed (`base`; it looks like it), with `set` over its numbers and
	-- `scale` times them. The Mystery Crate's only (rarer: crate.specials),
	-- and one at a time each. What makes one special (engine, Specials):
	--   chain = { hops, range, falloff, damage, color }   lightning that jumps
	--                                                     from a hit body on
	--   blast = { cone, range, falloff, push, lift, color } a cone of force in
	--                                                     place of a round that
	--                                                     throws what it hits
	--   shock = { stun, time, dps, percent, color }       every body struck
	--                                                     stands stunned and
	--                                                     burns (percent: of
	--                                                     its full health/sec)
	--   projectile = { ..., explode = ... }               a splash on impact
	-- And in its `set`, ANOTHER WAY OF FIRING, d-pad right changes over to:
	--   alt = { name, scale, set }                        over the numbers above
	specials = {
		Arc_Pistol = {
			base = "USP",
			name = "Arc Pistol",
			set = {
				damage = 1200, fireRate = 150, magSize = 6, maxReserve = 42, reloadTime = 2.4,
				chain = { hops = 8, range = 16, falloff = 1, color = { 130, 220, 255 } },
				shock = { stun = 2.5, time = 3, dps = 400, percent = 0.35, color = { 130, 220, 255 } },
				-- Slower, and further from one to the next.
				alt = {
					name = "Arc Pistol: Storm", scale = { fireRate = 0.45, damage = 1.4 },
					set = {
						chain = { hops = 16, range = 26, falloff = 1, color = { 190, 140, 255 } },
						shock = { stun = 4, time = 4, dps = 500, percent = 0.35, color = { 190, 140, 255 } },
					},
				},
			},
		},
		Gale_Cannon = {
			base = "M4A1",
			name = "Gale Cannon",
			set = {
				damage = 1500, fireRate = 70, isAuto = false, magSize = 2, maxReserve = 24, reloadTime = 2.6,
				blast = { cone = 28, range = 24, falloff = 0.5, push = 85, lift = 40, color = { 200, 230, 255 } },
				-- A narrow one, twice as far.
				alt = {
					name = "Gale Cannon: Lance",
					set = { blast = { cone = 9, range = 52, falloff = 0.3, push = 130, lift = 18, color = { 150, 255, 220 } } },
				},
			},
		},
	},

	upgrade = {
		cost = 5000,
		suffix = " Mk II",   -- added to an upgraded gun's name
		-- An upgraded gun's shot: a sound key (the pack's Sounds; fire_upgraded
		-- is 10998895498). A gun's own `sound` below, or a FireUpgraded in its
		-- module, comes first; one that becomes another weapon keeps that one's.
		sound = "fire_upgraded",
		-- The camo every upgraded gun wears, over the player's own (a camo's
		-- name; "" for none): the pack's Camos/Obsidian, in one of its colours
		-- at random (Obsidian_Red: always that one), or Camos/Upgraded. A gun's
		-- own entry below can say another (`camo`).
		camo = "Obsidian",
		-- Every gun the Upgrader takes: its numbers times these (a path with
		-- dots reaches inside: "projectile.explode.damage").
		boost = {
			damage = 2,
			magSize = 1.5,
			maxReserve = 2,
			fireRate = 1.1,
			reloadTime = 0.85,
			reloadTimeEmpty = 0.85,
			-- A gun loaded a round at a time (reloadStyle "shell"): these instead.
			reloadStartTime = 0.85,
			shellTime = 0.85,
			reloadFinishTime = 0.85,
			["projectile.explode.damage"] = 2,
		},
		-- A gun of its own: `to` another weapon instead, or its own `name`
		-- and numbers (any of boost's, over the ones above).
		weapons = {
			flintlock = { to = "hellock" },
		},
	},

	-- THE KNIFE everyone starts with (the quick melee's): a melee weapon's
	-- module name, its model, animation and meleeDamage. Blank: the engine's
	-- (sv_melee_knife). A map's own (its name, with or without "Zombies_")
	-- over that. A melee weapon on a wall buy changes yours for the game.
	knife = {
		default = "Bayonet",
		maps = {
		},
	},

	-- THE STARTING WEAPON everyone starts each life with, and the companion
	-- soldiers too: a gun's module name, or several with commas (the first
	-- installed). A map's own (its name, with or without "Zombies_") over
	-- that. None of them installed: sv_zombies_start_weapon.
	start = {
		default = "M1911",
		maps = {
		},
	},

	-- What the HUD shows for each perk, and for each thing the easter egg has
	-- you carry (a ZombieEgg part's Gives): an image id. Blank: its initials
	-- on its colour.
	icons = {
		perks = {
			ironhide = "71741627857477",
			quickhands = "129073564404522",
			rapidround = "110891104198319",
			fleetfoot = "86903235908437",
			thirdhand = "122931210817886",
			secondwind = "73920331425547",
		},
		items = {
			Fuse = "124926471192535",
		},
	},

	powerups = {
		chance = 0.03,       -- each kill
		perRound = 4,        -- the most dropped in one round
		life = 25,           -- seconds one lies there before it goes
		duration = 30,       -- seconds a timed one lasts
		size = 2.4,          -- studs across, the longest way
		glow = { 120, 255, 110 },   -- the light and the sparks around every one
		-- What each looks like: a mesh id, shown in neon of its colour. No
		-- mesh: a glowing box with its name over it.
		looks = {
			blast = { mesh = "117530185970951", colour = { 255, 196, 70 } },
			bargain = { mesh = "135750928580865", colour = { 255, 196, 70 } },
			boardsup = { mesh = "3631395533", colour = { 255, 196, 70 } },
			doublepay = { mesh = "2622877048", colour = { 255, 196, 70 } },
			fullreload = { mesh = "725833400", colour = { 255, 196, 70 } },
			onehit = { mesh = "7498770281", colour = { 255, 196, 70 } },
		},
		enabled = {
			fullreload = true,   -- Full Reload: every gun full
			onehit = true,       -- One Hit: zombies die to one hit (timed)
			doublepay = true,    -- Double Pay: points twice over (timed)
			blast = true,        -- Blast: every zombie on the map gone, 400 points each
			boardsup = true,     -- Boards Up: every window boarded, 200 points each
			bargain = true,      -- Bargain: the Mystery Crate for 10 (timed)
		},
	},
}
