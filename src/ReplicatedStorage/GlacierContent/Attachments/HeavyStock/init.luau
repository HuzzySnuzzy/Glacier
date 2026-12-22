-- An attachment (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the HeavyStock Model inside it: one box to replace with your own, its Mount where
-- it meets the gun.
return {
	name = "Heavy Stock",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	slot = "stock",
	desc = "Less kick, heavier to carry",
	stats = { scale = { ["recoil.scale"] = 0.8, equipTime = 1.15, maxPlayerSpeed = 0.97 } },
}
