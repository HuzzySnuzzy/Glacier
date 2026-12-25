-- CARDS: which there are, how likely, and what they cost (GlacierModules.Cards
-- has the rules; docs/CARDS.md). In a game of Zombies a card machine gives you
-- one of the five on your Zombies class (Create a Class); D-pad up, and it burns
-- away in your hand and does what it says, once.
--
-- NEVER FOR MONEY. Cards come from playing, and so does Essence. Nothing here
-- is sold for Robux, nor for anything Robux buys, and no player can give,
-- sell or swap a card. `paid` says so to the rules below: were it ever true,
-- the draws at random close for everyone Roblox says may not be sold one
-- (PolicyService). Leave it false.
return {
	paid = false,

	deck = 5,              -- cards in a class
	most = 99,             -- of one card you can hold

	-- WHAT A NEW PLAYER HAS.
	start = { SlickMags = 2, KeenEye = 2, Haggle = 1, FieldMedic = 1, Whiteout = 1 },
	startEssence = 100,

	-- ESSENCE, for playing: by what a mode pays its players for
	-- (Glacier.CareerEarn). `round` is one round of Zombies survived.
	essence = { match = 30, win = 15, round = 5 },

	-- DISTILLING: Essence into one card, any that runs out, by the odds below.
	-- Every one of those can be had without it (its rarity's `price`), and at least one in
	-- so many is `sure.rarity` or better, whatever the odds say.
	distil = { cost = 100, sure = { rarity = "epic", within = 15 } },

	-- FOR A GAME OF ZOMBIES, at its end: by the rounds you lasted (all of
	-- them you were in for), the best line you reached. `least`: one of them
	-- is that or better.
	awards = {
		{ rounds = 5, cards = 1 },
		{ rounds = 10, cards = 2 },
		{ rounds = 15, cards = 3, least = "rare" },
		{ rounds = 20, cards = 4, least = "rare" },
		{ rounds = 25, cards = 4, least = "epic" },
		{ rounds = 30, cards = 5, least = "epic" },
	},

	-- THE RARITIES, commonest first: how often each comes (out of a hundred),
	-- what choosing one of its cards costs, and what melting one gives back.
	--   endless   everyone has these and they never run out: never drawn
	--   earned    yours for good once you have it, and never drawn either: from
	--             easter eggs, missions and the developers
	rarities = {
		{ id = "common", name = "Common", endless = true, colour = { 168, 184, 196 } },
		{ id = "uncommon", name = "Uncommon", odds = 56, price = 120, melt = 20, colour = { 92, 200, 130 } },
		{ id = "rare", name = "Rare", odds = 28, price = 250, melt = 50, colour = { 74, 160, 255 } },
		{ id = "epic", name = "Epic", odds = 12, price = 600, melt = 120, colour = { 178, 104, 255 } },
		{ id = "legendary", name = "Legendary", odds = 4, price = 1800, melt = 300, colour = { 255, 176, 58 } },
		{ id = "exotic", name = "Exotic", earned = true, colour = { 255, 96, 168 } },
	},

	-- MISSIONS: what earns an Exotic, besides being given one. `what` is what a
	-- mode says was done (Glacier.CardMission); `n` of it, over as many games
	-- as it takes -- `best`: in one go. In Zombies: "egg" (a map's easter egg
	-- finished), "melee" and "headshot" (kills), "revive", "round" (reached).
	missions = {
		{ id = "egg", card = "Featherweight", what = "egg", n = 1, text = "Finish a map's easter egg." },
		{ id = "melee", card = "Haymaker", what = "melee", n = 250, text = "Kill 250 zombies hand to hand." },
		{ id = "headshot", card = "Porcelain", what = "headshot", n = 1000, text = "Kill 1,000 zombies with a shot to the head." },
		{ id = "revive", card = "DiscoDead", what = "revive", n = 25, text = "Get 25 teammates back up." },
		{ id = "round", card = "PartyPopper", what = "round", n = 25, best = true, text = "Reach round 25." },
	},

	-- THE CARDS. `text`: what it does, as the player reads it. `seconds`: how
	-- long it lasts (its bar on the screen). What each really does is the
	-- mode's: Zombies' Gamemodes/Zombies/Cards, by the id. `image` (an asset
	-- id): a picture of its own, for a card that is not on the sheets.
	cards = {
		-- common
		{ id = "LooseChange", rarity = "common", name = "Loose Change", text = "500 points, at once." },
		{ id = "SpareRounds", rarity = "common", name = "Spare Rounds", text = "The gun in your hands is filled, magazine and spare rounds." },
		{ id = "ThickCoat", rarity = "common", name = "Thick Coat", text = "You take half the damage.", seconds = 60 },
		{ id = "Tailwind", rarity = "common", name = "Tailwind", text = "You move a fifth faster.", seconds = 60 },
		{ id = "BoardedIn", rarity = "common", name = "Boarded In", text = "Every window is boarded up again." },
		{ id = "SteadyHand", rarity = "common", name = "Steady Hand", text = "Your guns do not kick.", seconds = 60 },
		{ id = "FullPockets", rarity = "common", name = "Full Pockets", text = "Your grenades filled, and two over." },
		-- uncommon
		{ id = "SlickMags", rarity = "uncommon", name = "Slick Mags", text = "You reload twice as fast.", seconds = 90 },
		{ id = "KeenEye", rarity = "uncommon", name = "Keen Eye", text = "Every kill to the head pays 100 more.", seconds = 60 },
		{ id = "Haggle", rarity = "uncommon", name = "Haggle", text = "The next thing you buy costs half." },
		{ id = "ColdSnap", rarity = "uncommon", name = "Cold Snap", text = "Every zombie near you freezes where it stands, for 8 seconds." },
		{ id = "FieldMedic", rarity = "uncommon", name = "Field Medic", text = "You get a teammate up in a moment.", seconds = 180 },
		{ id = "LongNight", rarity = "uncommon", name = "Long Night", text = "The next break between rounds is 25 seconds longer." },
		-- rare
		{ id = "Whiteout", rarity = "rare", name = "Whiteout", text = "No zombie can see you.", seconds = 15 },
		{ id = "GlassJaw", rarity = "rare", name = "Glass Jaw", text = "One Hit, for everyone: whatever lands kills." },
		{ id = "Payday", rarity = "rare", name = "Payday", text = "Double Pay, for everyone." },
		{ id = "SupplyDrop", rarity = "rare", name = "Supply Drop", text = "Full Reload, for everyone: every gun and every grenade." },
		{ id = "Bulwark", rarity = "rare", name = "Bulwark", text = "A whole shield on your back, no parts and no bench." },
		-- epic
		{ id = "Avalanche", rarity = "epic", name = "Avalanche", text = "The Blast: every zombie on the map goes at once." },
		{ id = "OnTheHouse", rarity = "epic", name = "On the House", text = "A perk you have not got, for nothing." },
		{ id = "ColdForge", rarity = "epic", name = "Cold Forge", text = "The gun in your hands, upgraded on the spot." },
		{ id = "NotToday", rarity = "epic", name = "Not Today", text = "Go down, and you get up by yourself with every perk you had.", seconds = 180 },
		-- legendary
		{ id = "TheWorks", rarity = "legendary", name = "The Works", text = "Every perk there is." },
		{ id = "DeadOfWinter", rarity = "legendary", name = "Dead of Winter", text = "Every zombie on the map freezes solid.", seconds = 20 },
		{ id = "Sunrise", rarity = "legendary", name = "Sunrise", text = "Everyone back on their feet, the lost ones too, as good as new." },
		-- exotic: for fun. What they do changes nothing but the look and the
		-- sound of it, for everyone in the game. `from`: where one with no
		-- mission comes from.
		{ id = "Featherweight", rarity = "exotic", name = "Featherweight", text = "The dead do not fall. They float away.", seconds = 120 },
		{ id = "Haymaker", rarity = "exotic", name = "Haymaker", text = "Whatever kills a zombie sends it flying, ten times as hard.", seconds = 120 },
		{ id = "Porcelain", rarity = "exotic", name = "Porcelain", text = "Every zombie shatters as it dies.", seconds = 120 },
		{ id = "DiscoDead", rarity = "exotic", name = "Disco Dead", text = "The dead light up, and go through every colour there is.", seconds = 120 },
		{ id = "PartyPopper", rarity = "exotic", name = "Party Popper", text = "Every kill goes off in confetti.", seconds = 120 },
		{ id = "Helium", rarity = "exotic", name = "Helium", text = "Zombies have had too much of it. Listen to them.", seconds = 120, from = "Given out by the developers." },
	},
}
