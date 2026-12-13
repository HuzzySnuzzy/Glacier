-- ModuleScript: BloodImages
-- Parent: ReplicatedStorage
--
-- THE PICTURES blood is drawn with (Player/Gore): splashes on walls behind
-- a hit, and pools under bodies.
--
-- The PNGs are in the repo, in assets/blood (tools/make_blood_textures.py
-- draws them). Upload them in Studio -- View > Asset Manager > Bulk Import,
-- then right-click each > Copy Asset ID -- and paste the ids here: a number
-- or "rbxassetid://123".
--
-- Left empty, blood is built from plain shapes instead (round blobs and
-- streaks on the surface), which works everywhere but costs more parts and
-- looks plainer. They are grey on transparency: the blood's colour is laid
-- over them as each is drawn (a kind of NPC can set its own: BloodColor).

return {
	splash = { "", "", "" },   -- splash1.png, splash2.png, splash3.png: one picked at random
	pool   = "",               -- pool.png
}
