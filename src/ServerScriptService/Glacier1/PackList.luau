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
--
-- PER PLACE: `places` lists more packs for one place by its PlaceId (the
-- number in its URL), loaded after the ones above -- an Entropy Station
-- place and a Zombies place from the same engine. A listed pack always
-- installs (PackInfo's Enabled = false only holds a repo pack back).
-- tools/build_packs.py builds a repo pack for uploading (docs/PACKS.md,
-- Publishing a pack).

return {
	126380397734028,   -- Glacier1 Base Pack: THE core pack -- the weapons, their
	                   -- world models, the vehicles. There is no local fallback any
	                   -- more: if this cannot load, the game has no weapons. (The
	                   -- old repo Base pack, grenades and Torch included, is kept
	                   -- in docs/examples/Base to copy from.)

	places = {
		-- [1234567890] = {       -- the Entropy Station place
		-- 	1111111111,       -- Entropy_Station
		-- },
		-- [2345678901] = {       -- the Zombies place
		-- 	2222222222,       -- Zombies
		-- },
	},
}
