-- ModuleScript: ReplicatedStorage/GlacierModules/Classes
--
-- CLASSES, AS TERRARIA HAS THEM: nobody picks one. Every weapon belongs to a
-- class, and what you wear makes that class stronger -- so you are whatever
-- you hold and wear.
--
--   melee     swords, knives, clubs: anything swung
--   ranged    guns, bows: anything fired
--   rogue     thrown weapons; worn rogue gear adds STEALTH: it fills while
--             you hold back, and full, your next rogue attack is a stealth
--             strike (more damage; it goes through everyone in its way)
--   healer    heal-or-harm bolts: they heal teammates they touch and hurt
--             enemies
--   engineer  drone stations, turret sites and the drones that build them
--             from the base's stockpile (DroneServer)
--
-- A WEAPON'S CLASS: `class = "rogue"` on its module, else as it is -- a
-- bolt that heals is a healer's, anything swung is melee, anything fired is
-- ranged.
--
-- BONUSES come from SOURCES -- each piece of gear worn, a perk, a buff --
-- and add up. Gear says them on its module:
--
--   gear = { slot = "body", bonuses = { rogue = { damage = 0.1, stealth = 100 } } },
--
-- and whatever decides what is worn (the Entropy Station pack's backpack)
-- tells the engine: Glacier.SetClassBonus(player, "body", gear.bonuses).
-- `all` is every class. The server publishes the sum as attributes on the
-- Player (Class_<class>_<key>), so both sides read the same numbers.

local Classes = {}

Classes.LIST = { "melee", "ranged", "rogue", "healer", "engineer" }
Classes.LABEL = { melee = "Melee", ranged = "Ranged", rogue = "Rogue", healer = "Healer", engineer = "Engineer" }

-- What a bonus can say, by class ("all": every class). Others are kept but
-- nothing reads them.
Classes.KEYS = {
	all = {
		damage = "more damage, as a share (0.1: +10%)",
		speed = "attacks faster, as a share (0.1: +10%)",
	},
	rogue = {
		stealth = "stealth: how much the meter holds (0: no stealth; 100 is a full one)",
		stealthRegen = "stealth fills faster, as a share",
		stealthStrike = "a stealth strike's extra damage, as a share, on top of the base 1.5x",
	},
	healer = {
		heal = "heals more, as a share",
	},
	engineer = {
		drones = "more drones at each station",
		turrets = "more turrets at once",
		buildSpeed = "drones build faster, as a share",
	},
}

local KNOWN = { all = true }
for _, c in ipairs(Classes.LIST) do KNOWN[c] = true end

function Classes.Valid(class)
	return type(class) == "string" and KNOWN[class] == true
end

-- The class a weapon or item fights as, or nil (it does not fight).
function Classes.Of(stats)
	if type(stats) ~= "table" then return nil end
	if type(stats.class) == "string" and Classes.LABEL[stats.class] then return stats.class end
	local proj = stats.projectile
	if type(proj) == "table" and (tonumber(proj.heal) or 0) > 0 then return "healer" end
	if stats.slot == "melee" or (tonumber(stats.range) or 500) < 20 then return "melee" end
	if stats.fireRate then return "ranged" end
	return nil
end

local function attr(player, class, key)
	if typeof(player) ~= "Instance" then return 0 end
	return tonumber(player:GetAttribute(("Class_%s_%s"):format(class, key))) or 0
end

-- A player's bonus for one class, `all` included: 0 when none.
function Classes.Bonus(player, class, key)
	if not (class and key) then return 0 end
	local v = attr(player, "all", key)
	if class ~= "all" then v += attr(player, class, key) end
	return v
end

-- Damage times this, for what `stats` is (never below a tenth).
function Classes.DamageScale(player, stats)
	local class = Classes.Of(stats)
	if not class then return 1 end
	return math.max(1 + Classes.Bonus(player, class, "damage"), 0.1)
end

-- Attacks this many times as fast (never below a fifth).
function Classes.SpeedScale(player, stats)
	local class = Classes.Of(stats)
	if not class then return 1 end
	return math.max(1 + Classes.Bonus(player, class, "speed"), 0.2)
end

-- Every bonus a player has: { [class] = { [key] = n } }, read back from the
-- attributes.
function Classes.All(player)
	local out = {}
	if typeof(player) ~= "Instance" then return out end
	for name, value in pairs(player:GetAttributes()) do
		local class, key = string.match(name, "^Class_(%a+)_(%w+)$")
		if class and type(value) == "number" then
			out[class] = out[class] or {}
			out[class][key] = value
		end
	end
	return out
end

return Classes
