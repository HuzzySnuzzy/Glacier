-- An attachment (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the FastMag Model inside it: one box to replace with your own, its Mount where
-- it meets the gun.
return {
	name = "Fast Mag",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	slot = "mag",
	desc = "Quicker to change",
	stats = { scale = { reloadTime = 0.75 } },
}
