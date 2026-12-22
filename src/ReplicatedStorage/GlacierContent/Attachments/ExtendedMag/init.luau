-- An attachment (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the ExtendedMag Model inside it: one box to replace with your own, its Mount where
-- it meets the gun.
return {
	name = "Extended Mag",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	slot = "mag",
	desc = "More rounds, slower to change",
	stats = { add = { magSize = 10 }, scale = { reloadTime = 1.12, maxPlayerSpeed = 0.98 } },
}
