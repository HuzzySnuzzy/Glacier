-- An attachment (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the RedDot Model inside it: one box to replace with your own, its Mount where
-- it meets the gun, its AimPoint where the eye looks through.
return {
	name = "Red Dot",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	slot = "optic",
	desc = "A dot to aim by, a little closer",
	zoom = 55,                          -- field of view aimed
	eyeRelief = 1.1,                    -- studs from the eye, aimed
	stats = { scale = { ["recoil.scale"] = 0.97 } },
}
