-- ModuleScript: MenuArt -- the menus' background pictures, in layers
--
-- What lies behind the main menu ("glacier": a frozen world, blue ice) and
-- behind Zombies' lobby ("zombies": the corrupted Earth, orange ice), each
-- cut into what lies at different depths so MenuBackdrop can move them
-- apart: space and the planet at the back, the shards behind, the shards in
-- front, and a sheet of sprites for what flies about.
--
-- The PNGs: tools/art/zombies_backdrop.py [--look glacier] --layer ... draws
-- them, tools/art/render.js turns them into PNGs; art/menu_backdrop has the main
-- menu's. Upload them in Studio -- View > Asset Manager > Bulk Import, then
-- right-click each > Copy Asset ID -- and paste the ids here: a number, or
-- "rbxassetid://123".
--
-- A look with any of its three layers at 0 borrows "zombies"' pictures and
-- colours (the main menu turns ice blue once its own are in). Without those either, the backdrop shows the one picture
-- (`base`) or nothing, and draws its shards and sparks from plain shapes:
-- everything still moves, and still moves to the music.
--
-- Plain data (no Luau-only syntax).

return {
	-- THE MAIN MENU.
	glacier = {
		sky = 0,          -- art/menu_backdrop/sky.png        space and the frozen planet (opaque)
		iceBack = 0,      -- art/menu_backdrop/ice_back.png   the tall shards behind, and their glow
		iceFront = 0,     -- art/menu_backdrop/ice_front.png  the shards in front, and the dark edges
		sprites = 0,      -- art/menu_backdrop/sprites.png    the particles: a 4x4 sheet of 256px cells
	},

	-- ZOMBIES' LOBBY, and its page of the main menu.
	zombies = {
		sky = 125738956720810,
		iceBack = 138802143883054,
		iceFront = 92801462694609,
		sprites = 102252819486805,
		-- The whole picture these were cut from (sv_zombies_lobby_image's
		-- default): the layers, and the Earth's rings, are only used while
		-- the lobby shows this one, so an image of your own never gets them
		-- laid over it.
		base = "129017123346368",
	},

	-- The pictures' size, and where the planet is on them (fractions of the
	-- width and height; its radius a fraction of the height).
	size = { 1920, 1080 },
	earth = { x = 1230 / 1920, y = 480 / 1080, r = 345 / 1080 },

	-- The sprite sheets' cells, numbered left to right, top to bottom.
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
