-- A keychain (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md): no model -- its
-- picture on a card, hanging on a little chain from the gun's Charm point.
return {
	name = "Glacier Charm",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	slot = "charm",
	desc = "Swings as you move",
	image = "rbxassetid://139773569388926",   -- the card's front (and back, unless `back` says)
	size = 0.3,                               -- the card, studs across
	chain = 0.4,                              -- the chain's length, studs
	links = 4,
}
