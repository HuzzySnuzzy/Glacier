-- ModuleScript: ReplicatedStorage/GlacierModules/RapidFire
--
-- THE MOD MENU'S FAST TRIGGERS, and what they do to a pump gun. One set of
-- rules for the shot on your screen (Player/Weapons) and the server's check
-- of it (WeaponServer).
--
--   RapidFire   four times the gun's rate, and at least 900 a minute: the
--               pump, the bolt and the charge are skipped, not hurried --
--               a slow gun's own rate times four was still slow
--   SuperFire   Super Rapid Fire: as fast as any gun goes, 2400 (the old
--               perk_weapRateMultiplier 0)
--   FullAuto    any gun fires while the trigger is held, at its own rate
--
-- A launcher (it fires a projectile) stops at 480, and 900 with SuperFire:
-- each round is a thing in the air. No gun is ever made slower.
--
-- THE STUCK GUN, as World at War's menus had it. Not an option: it comes of
-- turning these on together, on a pump gun (Pump, below) --
--
--   any one of the three above, AND
--   a magazine that never empties (Infinite Ammo, the lab's Bottomless Mag),
--     or a Bullets mode (rockets, explosive...) with Auto Reload
--
-- -- and firing once. The loop never sees the trigger let go: the gun fires
-- by itself whenever it is in your hands. Another gun out, it waits; back,
-- it goes on. Turning the options off does NOT stop it. What does, as then:
--   the option on again, one shot, and off again;
--   losing that gun (another off the wall or the crate, upgraded);
--   going down, or dying.
-- (Upgraded with the options still on, the new one sticks at its first shot.)
--
-- The server decides (Fired, Step) and says so in the player's StuckGuns
-- attribute, which both sides read: a client cannot give itself one.

local RapidFire = {}

RapidFire.FLAGS = { "RapidFire", "SuperFire", "FullAuto" }

local TIMES, LEAST, MOST = 4, 900, 2400
local LAUNCHER_RAPID, LAUNCHER_SUPER = 480, 900

local function on(p, name) return p ~= nil and p:GetAttribute(name) == true end

-- Any of the three: the trigger may be held.
function RapidFire.Forced(p)
	return on(p, "RapidFire") or on(p, "SuperFire") or on(p, "FullAuto")
end

-- Worked by hand between shots: a shotgun (its ammo, its pellets) or a gun
-- loaded a round at a time, that is not an automatic. A module's own
-- `pumpAction` (true or false) says otherwise.
function RapidFire.Pump(s)
	if type(s) ~= "table" then return false end
	if type(s.pumpAction) == "boolean" then return s.pumpAction end
	if s.isAuto == true or s.slot == "melee" then return false end
	return s.reloadStyle == "shell" or (tonumber(s.pellets) or 1) > 1
		or s.ammoType == "shotgun" or s.limbClass == "shotgun"
end

-- Whether this gun of theirs is stuck.
function RapidFire.Stuck(p, class)
	local list = p and class and p:GetAttribute("StuckGuns")
	return type(list) == "string" and string.find(list, "|" .. class .. "|", 1, true) ~= nil
end

-- The rate a gun fires at for this player, from its own (`rate`, with any
-- class or perk in it).
function RapidFire.Rate(p, s, class, rate)
	local launcher = type(s) == "table" and type(s.projectile) == "table"
	local want
	if on(p, "SuperFire") then
		want = launcher and LAUNCHER_SUPER or math.max(MOST, rate * TIMES)
	elseif on(p, "RapidFire") or RapidFire.Stuck(p, class) then
		want = launcher and LAUNCHER_RAPID or math.max(LEAST, rate * TIMES)
	else
		return rate
	end
	return math.max(want, rate)
end

-- Whether a charge gun fires at once, fully charged. (Full Auto keeps the
-- charge: held, it fires itself each time it is full.)
function RapidFire.SkipsCharge(p)
	return on(p, "RapidFire") or on(p, "SuperFire")
end

-- Whether the options they have on stick this gun.
function RapidFire.Sticks(p, s)
	if not (RapidFire.Forced(p) and RapidFire.Pump(s)) then return false end
	if on(p, "InfiniteAmmo") or s.bottomless == true then return true end
	return type(p:GetAttribute("BulletMode")) == "string" and on(p, "AutoReload")
end

--=====================================================================
-- THE SERVER'S: which guns are stuck
--=====================================================================

-- guns[class]: the spell of the options being on that it stuck in, and
-- whether it has fired in a later one (its way out). `spell` counts them.
function RapidFire.New()
	return { guns = {}, spell = 0, was = false }
end

local function publish(p, st)
	local list = {}
	for class in pairs(st.guns) do table.insert(list, class) end
	table.sort(list)
	local text = #list > 0 and ("|" .. table.concat(list, "|") .. "|") or nil
	if p:GetAttribute("StuckGuns") ~= text then p:SetAttribute("StuckGuns", text) end
end

-- As the options change, and now and then. `carried`: { [class] = true },
-- the guns they have ({} when down or dead); nil: not looked at.
function RapidFire.Step(p, st, carried)
	local forced = RapidFire.Forced(p)
	if forced and not st.was then
		st.spell = st.spell + 1
	elseif st.was and not forced then
		for class, gun in pairs(st.guns) do
			if gun.again then st.guns[class] = nil end
		end
	end
	st.was = forced
	if carried then
		for class in pairs(st.guns) do
			if not carried[class] then st.guns[class] = nil end
		end
	end
	publish(p, st)
end

-- A shot the server took from this gun.
function RapidFire.Fired(p, st, class, s)
	RapidFire.Step(p, st, nil)
	local gun = st.guns[class]
	if gun then
		if st.was and gun.spell ~= st.spell then gun.again = true end
	elseif RapidFire.Sticks(p, s) then
		st.guns[class] = { spell = st.spell }
		publish(p, st)
	end
end

return RapidFire
