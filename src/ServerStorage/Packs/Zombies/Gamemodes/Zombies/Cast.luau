-- ModuleScript: Gamemodes/Zombies/Cast
--
-- THE FOUR: who the players are. Each player in a game is one of them --
-- the first four each a different one, more than four sharing -- and keeps
-- them while they stay in the server. What each says, and when, is in
-- Lines; how often, in Voice.
--
-- Four countries, four mouths, and every cliche about where they're from
-- played for laughs, and no swearing: each curses the clean way where
-- they're from (Lines). None of them knows a thing
-- about what is really going on here. They found themselves in it, and
-- they are here to fight their way out.
--
--   id        what Lines and the game call them
--   name      shown with their lines and in the points list
--   full      their whole name
--   from      where they're from
--   colour    their name's colour
--   about     who they are (for you, writing their lines)

return {
	{
		id = "einar",
		name = "Einar",
		full = "Einar Grimstad",
		from = "the United States",
		colour = Color3.fromRGB(143, 183, 222),
		about = "American, from the north woods of Minnesota; his grandpa came over from Norway. "
			.. "Hunting guide, ice fisherman, drives a pickup older than you. Fifty-odd, says as "
			.. "little as he can and says it dry. Guns, football, hotdish, freedom, coffee you could "
			.. "stand a spoon in, and no idea what a metre is. \"Uff da\", \"ope\", \"dagnabbit\", \"jeez Louise\": a farmer's "
			.. "cussing, clean. Calls Gerrit \"Professor\".",
	},
	{
		id = "maude",
		name = "Maude",
		full = "Maude \"Mad Maude\" Rafferty",
		from = "Australia",
		colour = Color3.fromRGB(127, 217, 154),
		about = "Australian stunt pilot from a flying circus out of Queensland. Loud, cocky, "
			.. "counts her kills out loud, a flamin' this and a crikey that. Grew up with snakes, "
			.. "spiders and drop bears, so a few dead blokes don't scare her. Wants a cold beer "
			.. "and a barbie. Calls Einar \"Yank\" or \"Cowboy\", Horst \"Big Fella\", Gerrit \"Clogs\".",
	},
	{
		id = "horst",
		name = "Horst",
		full = "Horst \"Der Bär\" Pfefferkorn",
		from = "Germany",
		colour = Color3.fromRGB(232, 192, 96),
		about = "German circus strongman from Bavaria, billed as Der Bär, the bear. A gentle giant: "
			.. "polite even to zombies, always hungry, and a stickler for order, rules and being "
			.. "on time. Beer by the litre, sausage, proper bread, and a sense of humour he has to "
			.. "announce. Quotes his Mutti and his Oma. Ketchup on a Weisswurst is the real horror. "
			.. "Curses in German (Mist! Donnerwetter!). Calls Einar \"Herr Grimstad\", Maude \"Fräulein\", Gerrit \"Herr Ingenieur\".",
	},
	{
		id = "gerrit",
		name = "Gerrit",
		full = "Gerrit Hoogendijk",
		from = "the Netherlands",
		colour = Color3.fromRGB(255, 138, 51),
		about = "Dutch optics engineer from Eindhoven. Builds the machines that print computer "
			.. "chips at Helderlicht, a firm nobody outside the trade has heard of, which he finds "
			.. "personally offensive. Very tall, blunt to the point of rude, precise to the "
			.. "nanometre and careful with every cent. Bikes everywhere, lives on cheese, salty "
			.. "liquorice and one sandwich at lunch, misses the rain. Explains everything with "
			.. "science. Curses in Dutch (potverdorie!). Calls Einar \"cowboy\".",
	},
}
