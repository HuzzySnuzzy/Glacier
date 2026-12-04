-- ModuleScript: PackList
-- Parent: Glacier1
--
-- Packs to install from Roblox when the server starts, by asset ID, in this
-- order. A later pack replaces anything an earlier one defined under the same
-- name, so an override pack goes after the pack it overrides. The packs in
-- ServerStorage.Packs (src/ServerStorage/Packs/) are installed before these.
--
-- InsertService only loads assets the game's owner owns, or that Roblox made:
-- put a pack in the owning account's (or group's) inventory before listing
-- it here. A pack is code -- its modules run on your server and every client
-- -- so list only packs you trust. docs/PACKS.md has the format.
--
-- Also from the console, for trying one out: pack_load <id>, pack_list.

return {
	126380397734028,   -- GLA1 Base Pack: the core weapons, with their world models.
	                   -- Overrides ServerStorage.Packs.Base where both have a thing;
	                   -- Base still supplies the rest (grenades, Torch) and is what
	                   -- you play with when this cannot load.
}
