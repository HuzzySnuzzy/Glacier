-- ModuleScript: ReplicatedStorage/GlacierModules/PlayerMods
--
-- WHAT THE MOD MENU HAS TURNED ON FOR A PLAYER, read the same way on the
-- server and on that player's screen. Each is a player attribute only the
-- server sets (ModMenuServer), so a client cannot grant itself one; both
-- sides read it from here so a shot's spread, its recoil and how fast it
-- may fire agree.
--
--   NoRecoil         true   the aim never kicks
--   NoSpread         true   every round goes dead centre
--   RapidFire, SuperFire, FullAuto   true   how fast, and held: GlacierModules/RapidFire,
--                           with what they do to a pump gun
--   InfiniteAmmo     true   (Weapons / WeaponServer read it directly)
--   InfiniteReserve  true   reloads never use up the reserve: the mag still
--                           empties and is reloaded (Weapons / WeaponServer)
--   InfiniteGrenades true   throws use none up (GrenadeServer)
--   Invisible        true   NPCs ignore you, other players cannot see you
--   ModSpeed         number run speed scale (1 = normal)
--   JumpScale        number jump strength scale
--   GravityScale     number gravity on you (1 = normal)
--   Jetpack          true   hold jump to fly up
--   NoStamina        true   no tiring from jumps

local PlayerMods = {}

function PlayerMods.On(p, name)
	return p ~= nil and p:GetAttribute(name) == true
end

-- A number attribute, clamped, or 1 when none.
function PlayerMods.Scale(p, name, lo, hi)
	local v = p and tonumber(p:GetAttribute(name))
	if not v or v ~= v then return 1 end
	return math.clamp(v, lo or 0, hi or 10)
end

return PlayerMods
