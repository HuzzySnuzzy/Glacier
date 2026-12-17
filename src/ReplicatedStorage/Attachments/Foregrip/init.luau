-- An attachment (ReplicatedStorage.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the Foregrip Model inside it: one box to replace with your own, its Mount where
-- it meets the gun.
return {
	name = "Foregrip",
	slot = "grip",
	desc = "Steadier",
	stats = { scale = { ["recoil.scale"] = 0.85, ["accuracy.moving"] = 0.9 } },
}
