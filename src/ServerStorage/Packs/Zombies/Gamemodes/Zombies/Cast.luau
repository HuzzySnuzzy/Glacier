-- ModuleScript: Gamemodes/Zombies/Cast
--
-- THE FOUR: who the players are. Each player in a game is one of them --
-- the first four each a different one, more than four sharing -- and keeps
-- them while they stay in the server. What each says, and when, is in
-- Lines; how often, in Voice.
--
-- None of them knows a thing about what is really going on here. They
-- found themselves in it, and they are here to fight their way out.
--
--   id        what Lines and the game call them
--   name      shown with their lines and in the points list
--   full      their whole name
--   colour    their name's colour
--   about     who they are (for you, writing their lines)

return {
	{
		id = "rook",
		name = "Rook",
		full = "Rook Halvorsen",
		colour = Color3.fromRGB(143, 183, 222),
		about = "Kept a lighthouse on a fog-bound island for forty years. Sixty-odd, calm as a "
			.. "flat sea, says as little as he can. Talks like a sailor, underplays everything, "
			.. "and has seen worse storms. Misses tea.",
	},
	{
		id = "viv",
		name = "Viv",
		full = "Vivian Sharpe",
		colour = Color3.fromRGB(255, 122, 89),
		about = "Stunt pilot with a travelling flying circus. Loud, cocky, counts her kills out "
			.. "loud and wants an audience for every one. Swears like a mechanic (bleeped). "
			.. "Calls Rook \"Gramps\", Bricks \"Big Guy\", Ada \"Sparky\".",
	},
	{
		id = "bricks",
		name = "Bricks",
		full = "Barnaby \"Bricks\" Thorne",
		colour = Color3.fromRGB(232, 192, 96),
		about = "Circus strongman and dock loader. A gentle giant: polite even to zombies, "
			.. "always hungry, a little scared of everything, names his guns, quotes his Ma.",
	},
	{
		id = "ada",
		name = "Ada",
		full = "Ada Quill",
		colour = Color3.fromRGB(127, 217, 154),
		about = "Radio operator and tinkerer, sure it is all a cover-up -- the government, the "
			.. "water, a signal, the moon. Talks fast, takes notes, has a theory for everything "
			.. "and is wrong every time.",
	},
}
