-- ModuleScript: ReplicatedStorage/GlacierModules/WeaponCharge
--
-- CHARGE-UP WEAPONS: hold the trigger to charge, let go to fire. A weapon
-- module opts in with
--
--   fireMode = "charge",
--   charge = {
--       time      = 1.2,   -- seconds (game time) to a full charge
--       minimum   = 0.25,  -- of a full charge, to fire at all: let go sooner and it cancels
--       damageMin = 0.35,  -- damage at the minimum, times `damage`; a full charge does all of it
--       maxHold   = 0,     -- seconds it can be held full before it fires itself; 0: as long as you like
--   },
--
-- and, all optional, sounds ChargeStart (as it begins: a wind-up, cut off
-- if you let go early), ChargeReady (full), ChargeCancel (let go too soon),
-- and a viewmodelAnims.Charge played while it charges. Fire, as ever, on
-- release.
--
-- Shared: the client charges and shows it; the server times the charge for
-- itself (WeaponServer, from the moment it is told charging began) and
-- scales the damage by what it measured, never by more than the client
-- says.

local WeaponCharge = {}

function WeaponCharge.Is(stats)
	return type(stats) == "table" and stats.fireMode == "charge"
end

-- time, minimum, damageMin, maxHold: from the module, kept sane.
function WeaponCharge.Config(stats)
	local c = (type(stats) == "table" and type(stats.charge) == "table") and stats.charge or {}
	local time = math.max(tonumber(c.time) or 1, 0.05)
	local minimum = math.clamp(tonumber(c.minimum) or 0.25, 0, 1)
	local damageMin = math.clamp(tonumber(c.damageMin) or 0.35, 0, 1)
	local maxHold = math.max(tonumber(c.maxHold) or 0, 0)
	return time, minimum, damageMin, maxHold
end

-- The damage multiplier at `fraction` of a full charge (0..1): damageMin at
-- the minimum, rising to 1 at full. 0 under the minimum (it does not fire).
function WeaponCharge.DamageScale(stats, fraction)
	local _, minimum, damageMin = WeaponCharge.Config(stats)
	fraction = math.clamp(tonumber(fraction) or 0, 0, 1)
	if fraction < minimum then return 0 end
	if minimum >= 1 then return 1 end
	local t = (fraction - minimum) / (1 - minimum)
	return damageMin + (1 - damageMin) * t
end

return WeaponCharge
