-- An attachment (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the Laser Model inside it: one box to replace with your own, its Mount where
-- it meets the gun, its Emitter where the beam comes out (pointing the way it shines).
return {
	name = "Laser",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	slot = "rail",
	desc = "Tighter from the hip",
	laser = { color = { 255, 40, 40 }, range = 250, width = 0.035, dot = 0.12 },
	stats = { scale = { ["accuracy.base"] = 0.85, ["accuracy.moving"] = 0.9 } },
}
