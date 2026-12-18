-- An attachment (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the Scope4x Model inside it: one box to replace with your own, its Mount where
-- it meets the gun, its AimPoint where the eye looks through.
return {
	name = "4x Scope",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	slot = "optic",
	desc = "Further, slower to aim",
	zoom = 22,
	eyeRelief = 0.9,                    -- studs from the eye, aimed
	adsTime = 0.32,                     -- seconds to aim in
	stats = { scale = { ["accuracy.moving"] = 1.15 } },
}
