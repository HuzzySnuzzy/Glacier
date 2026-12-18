-- ModuleScript: ReplicatedStorage.GlacierContent.GlacierItems.dev_nade
--
-- THE DEV NADE: the engine's own throwable, for testing throwing -- the
-- quick throw on G (R1), the pin, cooking, the throw and the lob -- before a pack
-- has a grenade of its own. `give dev_nade` (or `give dev_nade 16` for a
-- full stack). Each throw uses one up; 16 to a slot.
--
-- A THROWABLE is any item with a `throwable` table (Player/Throwables on
-- the client, GrenadeServer on the server):
--
--   PRESS   (trigger, alt fire, or G from any weapon: the grenade is swapped
--           in, thrown and swapped back out) -- the PIN comes out: the Pull
--           animation plays, then Hold loops while you keep holding.
--   RELEASE -- it is THROWN: the Throw animation (Lob on alt fire, or with
--           Aim held as G is let go), and it leaves your hand at the
--           animation's "Release" event.
--
-- Its world and held model is the box at ReplicatedStorage.GlacierAssets.dev_nade.

return {
	name = "Dev Nade",
	slot = "utility",
	equipTime = 0.2,
	stack = 16,                     -- how many one slot holds (Inventory.StackOf)

	throwable = {
		kind = "hegrenade",         -- the GrenadeDefs kind: its blast, bounce and sounds
		cook = true,                -- the fuse runs from the pin: hold it too long and it goes off in your hand
		fuse = 3.5,                 -- seconds, from the pin (cook) or from the throw
		pullTime = 0.45,            -- seconds the pin takes before it can be thrown (the Pull animation's length when it has one)
		releaseMarker = "Release",  -- the Throw / Lob animation's event where it leaves the hand
		releaseAt = 0.15,           -- seconds into the throw it leaves, when that animation has no such event
		speed = 80,                 -- studs/s out of the hand (an HE's is 68)
		-- keep = true,             -- never used up
		-- Any GrenadeDefs number goes here too and overrides the kind's:
		-- speed, lift, damage, radius, falloff, restitution, friction, selfDamage.
	},

	-- Animate these (Dev Tools: Items > dev_nade > Animating). Ids of 0 are
	-- left out, and the timings above stand in for them.
	viewmodelAnims = {
		Idle  = { id = 0, looped = true },
		Equip = { id = 0, looped = false },
		Pull  = { id = 0, looped = false },  -- the pin coming out
		Hold  = { id = 0, looped = true },   -- holding it, cooking
		Throw = { id = 0, looped = false },  -- overarm; put an animation event "Release" where it leaves the hand
		Lob   = { id = 0, looped = false },  -- underhand (Throw when there is none)
	},

	sounds = {
		-- Pull = { id = "rbxassetid://...", volume = 0.6 },   -- the pin
		-- Throw = { id = "rbxassetid://...", volume = 0.6 },  -- the arm
	},
}
