-- Entropy Station: Abiotic Factor, in space. Scavenging, a stacked backpack,
-- crafting at stations, building, storage, needs, research and skills, and
-- hostile NPCs. Every model is a placeholder box
-- named after its item -- replace any of them with real art of the same
-- name. docs/ENTROPY_STATION.md describes the whole thing.
return {
	Name = "Entropy_Station",
	Author = "Glacier",
	Version = "1",
	Glacier = "1.2.0",   -- the oldest one it works with (GlacierModules/Version)
	-- Off until `pack_load Entropy_Station`: it changes the hotbar (ten free
	-- slots), which a plain CS-style server does not want.
	Enabled = false,
}
