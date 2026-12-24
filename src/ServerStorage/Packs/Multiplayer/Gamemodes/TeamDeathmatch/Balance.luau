-- ModuleScript: Multiplayer's weapon numbers, for every one of its modes
-- (Dev Tools > Weapons > Balance, TeamDeathmatch).
--
-- While a match runs these replace the weapon modules' (Glacier.
-- ApplyWeaponBalance, by Core); everywhere else the modules' stand. Only what
-- differs is kept. A mode that wants its own has a Balance module beside its
-- code (Gamemodes/Hardpoint/Balance), and what is in it goes over this. A
-- class's attachments scale these. Keys are pack/weapon, as the Balance sheet
-- has them.
--
-- In the manner of Black Ops' multiplayer, against 100 health and no armour:
--   three or four hits kill (a rifle in 0.2 to 0.3 seconds), one more far off;
--   a headshot is 1.4 of a hit, not four, and a leg as good as a chest;
--   from the hip rounds spread, worse on the move or in the air; down the
--     sights they go where the sights are (weapon_spread_ads_scale 0);
--   what you carry sets your pace: a sidearm, the MP40 or the shotgun 1, a rifle 0.95,
--     the machine gun 0.875 of a run;
--   the knife kills in one.
--
--   AK-47    3 hits out to 150 studs, then 4       harder to hold
--   M4A1     3 hits out to 100, then 4             faster and steadier
--   M-14     2 hits out to 170, then 3             a round a click
--   MP40     3 hits out to 80, 4 to 105, then 5    slow to fire, but it hardly spreads on the
--            move: from the hip it beats a rifle past 25 studs or so, and loses to it
--            down the sights. A head and a body kill inside 55
--   Negev    4 hits at any range                   150 rounds, slow on its feet
--   Trench Gun   one shell inside 25 studs or so, two past it
--   M1911, USP   3 hits up close, 5 and 4 far off; Glock 4, then 5
--   RPG-7    kills within ten studs or so of where it lands, and hurts its owner

return {
	["Glacier1_Base_Pack/ak47"] = { damage = 38, falloffStart = 120, falloffEnd = 200, falloffMin = 0.72, maxPlayerSpeed = 21.6,
		["limbDamage.Head"] = 1.4, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.026, ["accuracy.moving"] = 0.045, ["accuracy.air"] = 0.1, ["accuracy.perShot"] = 0.005, ["accuracy.max"] = 0.05, ["accuracy.recovery"] = 0.12 },
	["Glacier1_Base_Pack/Bayonet"] = { meleeDamage = 150 },
	["Glacier1_Base_Pack/flintlock"] = { ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.022, ["accuracy.moving"] = 0.04, ["accuracy.air"] = 0.12 },
	["Glacier1_Base_Pack/glock"] = { falloffStart = 40, falloffEnd = 100, falloffMin = 0.7, maxPlayerSpeed = 22.7,
		["limbDamage.Head"] = 1.4, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.018, ["accuracy.moving"] = 0.03, ["accuracy.air"] = 0.08, ["accuracy.max"] = 0.05, ["accuracy.recovery"] = 0.12 },
	["Glacier1_Base_Pack/hellock"] = { ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.022, ["accuracy.moving"] = 0.04, ["accuracy.air"] = 0.12 },
	["Glacier1_Base_Pack/Knife"] = { meleeDamage = 150 },
	["Glacier1_Base_Pack/M-14"] = { damage = 52, falloffStart = 160, falloffEnd = 260, falloffMin = 0.75, maxPlayerSpeed = 21.6,
		["limbDamage.Head"] = 1.4, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.03, ["accuracy.moving"] = 0.05, ["accuracy.air"] = 0.12, ["accuracy.max"] = 0.05, ["accuracy.recovery"] = 0.12 },
	["Glacier1_Base_Pack/M1897_Trench_Gun"] = { damage = 26, falloffStart = 16, falloffEnd = 50, falloffMin = 0.35, maxPlayerSpeed = 22.7,
		["limbDamage.Head"] = 1, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1 },
	["Glacier1_Base_Pack/M1911"] = { damage = 40, falloffStart = 45, falloffEnd = 110, falloffMin = 0.6, maxPlayerSpeed = 22.7,
		["limbDamage.Head"] = 1.4, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.018, ["accuracy.moving"] = 0.03, ["accuracy.air"] = 0.08, ["accuracy.max"] = 0.05, ["accuracy.recovery"] = 0.12 },
	["Glacier1_Base_Pack/M4A1"] = { damage = 35, falloffStart = 85, falloffEnd = 170, falloffMin = 0.75, maxPlayerSpeed = 21.6,
		["limbDamage.Head"] = 1.4, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.024, ["accuracy.moving"] = 0.04, ["accuracy.air"] = 0.1, ["accuracy.perShot"] = 0.004, ["accuracy.max"] = 0.045, ["accuracy.recovery"] = 0.12 },
	["Glacier1_Base_Pack/mp40"] = { damage = 42, fireRate = 550, magSize = 32, falloffStart = 55, falloffEnd = 120, falloffMin = 0.5, maxPlayerSpeed = 22.7,
		["limbDamage.Head"] = 1.4, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.014, ["accuracy.moving"] = 0.016, ["accuracy.air"] = 0.06, ["accuracy.perShot"] = 0.003, ["accuracy.max"] = 0.04, ["accuracy.recovery"] = 0.12 },
	["Glacier1_Base_Pack/negev"] = { damage = 30, falloffStart = 160, falloffEnd = 300, falloffMin = 0.84, maxPlayerSpeed = 19.9,
		["limbDamage.Head"] = 1.4, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.045, ["accuracy.moving"] = 0.06, ["accuracy.air"] = 0.14, ["accuracy.perShot"] = 0.002, ["accuracy.max"] = 0.03, ["accuracy.recovery"] = 0.12 },
	["Glacier1_Base_Pack/RPG-7"] = { maxReserve = 2, maxPlayerSpeed = 19.9, ["projectile.explode.damage"] = 170,
		["projectile.explode.radius"] = 24, ["projectile.explode.selfDamage"] = 0.8 },
	["Glacier1_Base_Pack/USP"] = { damage = 35, falloffStart = 40, falloffEnd = 100, falloffMin = 0.72, maxPlayerSpeed = 22.7,
		["limbDamage.Head"] = 1.4, ["limbDamage.LeftLeg"] = 1, ["limbDamage.RightLeg"] = 1,
		["accuracy.base"] = 0.018, ["accuracy.moving"] = 0.03, ["accuracy.air"] = 0.08, ["accuracy.max"] = 0.05, ["accuracy.recovery"] = 0.12 },
}
