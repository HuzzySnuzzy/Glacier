-- ModuleScript: Gamemodes/Zombies/Cast
--
-- THE FOUR: who the players are. Each player in a game is one of them --
-- the first four each a different one, more than four sharing -- and keeps
-- them while they stay in the server. What each says, and when, is in
-- Lines; how often, in Voice.
--
-- Four countries, four mouths, and every cliche about where they're from
-- played for laughs -- the pack is 18+, and they swear like it (Bleep
-- bleeps it, with the lobby's Bleep Swearing). None of them knows a thing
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
		from = "Norway",
		colour = Color3.fromRGB(143, 183, 222),
		about = "Norwegian. Kept a lighthouse on a frozen rock in the North Sea for forty years. "
			.. "Sixty-odd, calm as a fjord, says as little as he can. Cold is not weather to him, "
			.. "small talk is torture, coffee is life, and dried fish is a meal. Underplays "
			.. "everything, mutters \"uff da\", swears in Norwegian. Has opinions about Swedes.",
	},
	{
		id = "maude",
		name = "Maude",
		full = "Maude \"Mad Maude\" Rafferty",
		from = "Australia",
		colour = Color3.fromRGB(255, 122, 89),
		about = "Australian stunt pilot from a flying circus out of Queensland. Loud, cocky, "
			.. "counts her kills out loud, swears in every sentence. Grew up with snakes, "
			.. "spiders and drop bears, so a few dead blokes don't scare her. Wants a cold beer "
			.. "and a barbie. Calls Einar \"Gramps\" or \"Viking\", Gennaro \"Big Fella\", Dottie \"Yank\".",
	},
	{
		id = "gennaro",
		name = "Gennaro",
		full = "Gennaro \"Il Toro\" Esposito",
		from = "Italy",
		colour = Color3.fromRGB(232, 192, 96),
		about = "Italian circus strongman from Naples, billed as Il Toro, the bull. A gentle giant: polite even to zombies, "
			.. "always hungry, cries at opera, talks with his hands, and quotes his Mamma and his "
			.. "Nonna. Food is how he loves people. Pineapple on pizza is the real horror. "
			.. "Swears in Italian. Calls Einar \"Nonno\" and Dottie and Maude \"signorina\".",
	},
	{
		id = "dottie",
		name = "Dottie",
		full = "Dorothy \"Dottie\" McCready",
		from = "the United States",
		colour = Color3.fromRGB(127, 217, 154),
		about = "American radio operator from New Mexico (Dottie: dot-dash, her Morse handle), sure it is all a cover-up -- the "
			.. "government, the Russians, the water, the moon. Talks fast, takes notes, a theory "
			.. "for everything and wrong every time. Freedom, big portions, coffee by the pot, "
			.. "and a gun is the answer to most things. Suspects Einar is a spy.",
	},
}
