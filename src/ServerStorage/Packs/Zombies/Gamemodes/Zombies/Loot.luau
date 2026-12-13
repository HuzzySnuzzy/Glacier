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
		-- What it can give, and how often against the rest (a weight).
		-- Empty: every installed gun, the same.
		weapons = {
		},
	},

	upgrade = {
		cost = 5000,
		suffix = " Mk II",   -- added to an upgraded gun's name
		-- An upgraded gun's shot: a sound key (the pack's Sounds; fire_upgraded
		-- is 10998895498). A gun's own `sound` below, or a FireUpgraded in its
		-- module, comes first; one that becomes another weapon keeps that one's.
		sound = "fire_upgraded",
		-- Every gun the Upgrader takes: its numbers times these (a path with
		-- dots reaches inside: "explosion.damage").
		boost = {
			damage = 2,
			magSize = 1.5,
			maxReserve = 2,
			fireRate = 1.1,
			reloadTime = 0.85,
			reloadTimeEmpty = 0.85,
			["explosion.damage"] = 2,
		},
		-- A gun of its own: `to` another weapon instead, or its own `name`
		-- and numbers (any of boost's, over the ones above).
		weapons = {
			flintlock = { to = "hellock" },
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
