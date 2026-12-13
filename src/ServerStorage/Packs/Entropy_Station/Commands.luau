-- ModuleScript: Entropy_Station/Commands
--
-- The pack's page in the mod menu (the engine's ReplicatedStorage.
-- PackCommands reads this). Its commands themselves -- entropy_give,
-- entropy_clearbuilds -- live with the rest of its server code
-- (Systems/Entropy_Station/Server); here they are given the mod menu level
-- that may run them, and buttons.

local function give(class, n)
	return { label = ("%s x%d"):format(class, n), run = ("entropy_give %s %d"):format(class, n) }
end

return {
	levels = {
		entropy_give = "VIP",
		entropy_clearbuilds = "Admin",
	},

	menu = {
		title = "Entropy Station",
		level = "VIP",
		items = {
			{ label = "Materials", items = {
				give("ScrapMetal", 20), give("Wire", 10), give("Tape", 10), give("Plastic", 10),
				give("Cloth", 10), give("Pipe", 5), give("Circuit", 5), give("Battery", 5),
			} },
			{ label = "Food & Water", items = {
				give("RationBar", 5), give("CannedFood", 5), give("WaterBottle", 5),
			} },
			{ label = "Medical", items = {
				give("Bandage", 5), give("FirstAidKit", 2),
			} },
			{ label = "Clear Every Build", run = "entropy_clearbuilds" },
		},
	},
}
