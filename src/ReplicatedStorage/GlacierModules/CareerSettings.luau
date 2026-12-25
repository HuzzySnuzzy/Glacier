-- CREDITS, RANKS AND PRICES: the numbers (GlacierModules.Career has the
-- rules; docs/CAREER.md). One for the whole game: what a player earns is in
-- their own save, the same in every mode, map and pack.
return {
	-- WHAT IS PAID, for what. Times sv_career_scale. A pack pays with
	-- Glacier.CareerEarn(plr, "win"), and may name one of its own here.
	pay = {
		kill      = { xp = 100, credits = 10 },     -- a player
		headshot  = { xp = 50,  credits = 5 },      -- more, when it was to the head
		bot       = { xp = 50,  credits = 5 },      -- a match's bot
		npc       = { xp = 15,  credits = 1 },      -- anyone else: a zombie, a guard
		npcHead   = { xp = 5,   credits = 0.5 },
		assist    = { xp = 30,  credits = 3 },
		objective = { xp = 1,   credits = 0.1 },    -- a point of the match's score for one (a flag is 100 to 200)
		match     = { xp = 500, credits = 100 },    -- a match seen through to its end
		win       = { xp = 500, credits = 100 },    -- and won
		medal     = { xp = 1,   credits = 0 },      -- a medal's own bonus, for each of its `xp` (GlacierModules/Medals)
		round     = { xp = 50,  credits = 10 },     -- a round of Zombies survived, times its number (to 20)
	},
	promotion = 150,           -- credits for each new rank
	prestige = 3000,           -- and for each prestige
	start = 0,                 -- what a new player has

	-- ELEVEN RANKS, lowest first: { name, XP to fill it }. Filling the last
	-- is what lets a player prestige. Each prestige takes `longer` more of
	-- the first one's XP than the one before (0.1: a tenth).
	ranks = {
		{ "Recruit", 500 }, { "Private", 1000 }, { "Corporal", 1750 }, { "Sergeant", 2500 },
		{ "Staff Sergeant", 3500 }, { "Master Sergeant", 4500 }, { "Lieutenant", 5500 }, { "Captain", 6500 },
		{ "Major", 7500 }, { "Colonel", 8750 }, { "General", 10000 },
	},
	longer = 0.1,
	prestiges = 10,
	final = "Red Star",        -- the last rank of the last prestige

	-- WHAT A GUN COSTS. Its own module's `price` goes over these (Dev Tools >
	-- Weapons, and the balance sheet, write that). 0: everybody has it.
	prices = {
		M4A1 = 0, M1897_Trench_Gun = 0, M1911 = 0, USP = 0, Knife = 0, Bayonet = 0, Non = 0,
		glock = 500, ak47 = 1500, mp40 = 1500, ["M-14"] = 2000, flintlock = 2500, negev = 3500, hellock = 4000,
		["RPG-7"] = 5000, Railgun = 10000,
	},
	-- One with no price anywhere: by its sort (Loadouts.SortOf), or by where
	-- it goes in a class.
	sorts = {
		melee = 500, grenade = 0, pistol = 750, smg = 1500, ar = 2000, shotgun = 1500, lmg = 3500, sniper = 2500,
		launcher = 5000, special = 10000, other = 1000,
	},
	-- (A camo's price is in the camo: `price = 2500`. One without is not
	-- bought: a gun's level unlocks it, for that gun -- WeaponLevels.)
}
