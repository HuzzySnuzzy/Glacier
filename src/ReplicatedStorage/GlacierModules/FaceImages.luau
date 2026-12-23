-- ModuleScript: FaceImages
-- Parent: ReplicatedStorage.GlacierModules
--
-- FACES an NPC can wear (NPCLook: `picture`; Dev Tools' NPCs tab: Face
-- picture). Skin shows through where they are clear, so one does for any
-- skin colour.
--
-- The PNGs are in the repo, in assets/faces (tools/make_face_textures.py
-- draws them; no blood, no wounds, nothing red: Roblox takes such pictures
-- down). Upload them in Studio -- View > Asset Manager > Bulk Import,
-- then right-click each > Copy Asset ID -- and paste the ids here. One left
-- at 0 is not put on: the face is the usual one. (The glow of the eyes needs
-- no picture of these: NPCLook.Eyes.)

return {
	zombie     = 120305225100984,   -- zombieface2.png      long dead, its eyes burning amber
	zombie_ice = 140417851656738,   -- zombieface2_ice.png  the ice zombie's: frozen, its eyes blue
}
