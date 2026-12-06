-- The Survival pack: scavenging, a stacked backpack, crafting at stations,
-- building, storage, and hunger and thirst. Every model is a placeholder box
-- named after its item -- replace any of them with real art of the same
-- name. docs/SURVIVAL.md describes the whole thing.
return {
	Name = "Survival",
	Author = "Glacier",
	Version = "1",
	-- Off until `pack_load Survival`: it changes the hotbar (ten free slots)
	-- and makes Shift sprint for everyone, which a plain CS-style server
	-- does not want.
	Enabled = false,
}
