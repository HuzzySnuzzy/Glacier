-- An attachment (ReplicatedStorage.Gunsmith; docs/ATTACHMENTS.md). Its model is
-- the Flashlight Model inside it: one box to replace with your own, its Mount where
-- it meets the gun, its Emitter where the beam comes out (pointing the way it shines).
return {
	name = "Weapon Light",
	slot = "rail",
	desc = "Shines where you aim (the flashlight key)",
	flashlight = { range = 75, angle = 26, brightness = 2.8, color = { 255, 244, 228 } },
}
