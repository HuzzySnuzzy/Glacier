-- ModuleScript: Zombies/LobbyArt -- the lobby background's layers
--
-- The lobby's picture (sv_zombies_lobby_image, `base` below) cut into what
-- lies at different depths, so the lobby can move them apart (LobbyFX):
-- space and the Earth at the back, the shards behind, the shards in front,
-- and a sheet of sprites for what flies about.
--
-- The PNGs are in the repo, in art/zombies_lobby (tools/art/zombies_backdrop.py
-- --layer ... draws them; render.js turns them into PNGs). Upload them in
-- Studio -- View > Asset Manager > Bulk Import, then right-click each > Copy
-- Asset ID -- and paste the ids here: a number, or "rbxassetid://123".
--
-- Any left at 0 are done without: the lobby shows the one picture (`base`)
-- instead of the three layers, and draws its shards and sparks from plain
-- shapes. Everything still moves, and still moves to the music.
--
-- Plain data (no Luau-only syntax).

return {
	sky = 125738956720810,        -- sky.png        space and the corrupted Earth (opaque)
	iceBack = 138802143883054,    -- ice_back.png   the tall shards behind, and their glow
	iceFront = 92801462694609,    -- ice_front.png  the shards in front, and the dark edges
	sprites = 102252819486805,    -- sprites.png    the particles: a 4x4 sheet of 256px cells

	-- The whole picture these were cut from: the layers (and the Earth's
	-- rings) are only used while the lobby shows this one, so a lobby image of
	-- your own never gets them laid over it.
	base = "129017123346368",

	-- The picture's size, and where its Earth is on it (fractions of the
	-- width and height; its radius a fraction of the height).
	size = { 1920, 1080 },
	earth = { x = 1230 / 1920, y = 480 / 1080, r = 345 / 1080 },

	-- The sprite sheet's cells, numbered left to right, top to bottom.
	sheet = {
		cell = 256,
		chips = { 0, 1, 2, 3, 4, 5, 6, 7 },
		slivers = { 8, 9, 10, 11 },
		ember = 12,
		spark = 13,
		glow = 14,
		hex = 15,
	},
}
