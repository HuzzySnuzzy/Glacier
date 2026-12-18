-- An attachment (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the Flashlight Model inside it: one box to replace with your own, its Mount where
-- it meets the gun, its Emitter where the beam comes out (pointing the way it shines).
return {
	name = "Weapon Light",
	onlyFor = "examples",                   -- an engine example: only its owner sees it (ReplicatedStorage.GlacierModules.OnlyFor)
	slot = "rail",
	desc = "Shines where you aim (the flashlight key)",
	flashlight = { range = 75, angle = 26, brightness = 2.8, color = { 255, 244, 228 } },
}
