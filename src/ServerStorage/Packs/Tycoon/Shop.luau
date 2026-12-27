-- ModuleScript: Tycoon/Shop -- what the store sells, for Robux, through Roblox.
--
-- MAKE EACH ONE on the Creator Hub (your game > Monetization > Passes, or Developer
-- Products), and put its id here. With id = 0 a thing is not for sale: only you, a
-- developer, see it on the page, and `shop_give double` tries it for nothing.
--
--   key    what the mode knows it by (Gamemodes/Tycoon/Sales does what it does)
--   kind   pass: bought once, theirs for good. product: as often as they like
--
-- Nothing in here is left to chance: what it says is what they get, every time.
return {
	{ key = "double", kind = "pass", id = 0, icon = "coin", name = "Double Cash", desc = "Everything you sell is worth twice as much, for good." },
	{ key = "cold", kind = "pass", id = 0, icon = "flake", name = "Cold Hands", desc = "What you haul melts half as fast, on any sled." },
	{ key = "arm", kind = "pass", id = 0, icon = "pick", name = "Strong Arm", desc = "Every blow of your pick counts for two." },
	{ key = "shift", kind = "product", id = 0, icon = "crate", name = "Fifteen Minutes' Work", desc = "What your drones bring in fifteen minutes, at once. Never less than $500." },
	{ key = "storm", kind = "product", id = 0, icon = "storm", name = "Call a Blizzard", desc = "A minute and a half of it for everybody here: ice melts half as fast, and cosmic ice is out." },
}
