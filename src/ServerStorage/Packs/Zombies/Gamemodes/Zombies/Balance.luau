-- ModuleScript: Zombies's own weapon numbers (Dev Tools > Weapons > Balance, Zombies).
--
-- While a game of Zombies runs these replace the weapon modules' (Glacier.
-- ApplyWeaponBalance); everywhere else the modules' stand. Only what differs
-- is kept. An upgraded or kitted copy of a gun gets its gun's numbers here,
-- scaled as the copy is. Keys are pack/weapon, as the Balance sheet has them.
--
-- Worked out against the zombies' health (sv_zombies_health_*: 150 on round
-- 1, 100 more a round to 950 on round 9, then 1.1 times a round -- about
-- 1,035 on 10, 1,680 on 15, 2,700 on 20) and a headshot's 4 times:
--   the starting pistol (M1911): 5 to the body or 2 to the head on round 1,
--     falling off by round 3 -- buy something;
--   the wall rifles (M-14, AK, M4A1): 1 headshot, 2-4 to the body on round
--     1, still worth having on 10 (6-9 headshots);
--   the MP40: 3 to the body on round 1 or 1 to the head, as much a second to
--     the body as the AK and less to the head (an SMG's is 3 times, not 4);
--   the crate's (Negev, Flintlock, Hellock, Railgun): carry you, and go
--     through a line of them (collateral, with the penetration to pay for
--     it: 2.5 a body, sv_penetration_body, or it stops short);
--   the Trench Gun: 50 a pellet, 8 pellets (the module's, weapons_balance_2):
--     one shell on round 1, two on 5, three on 10, close in;
--   the RPG-7: 1,200 for a direct hit, a 700 blast over 60 studs on top
--     (PvP's is far smaller: weapons_balance_3), and next to none on you;
--   the Railgun: fires from a quarter charge, where PvP needs over half;
--   the starting knife (Bayonet): kills outright on round 1, two on 2;
--   reserves as Zombies has them: many magazines, bought back at a wall.

return {
	["Glacier1_Base_Pack/ak47"] = { damage = 52, maxReserve = 270 },
	["Glacier1_Base_Pack/Bayonet"] = { meleeDamage = 150 },
	["Glacier1_Base_Pack/flintlock"] = { damage = 400, maxReserve = 40, penetration = 7.5, collateral = 3 },
	["Glacier1_Base_Pack/glock"] = { damage = 28, maxReserve = 180 },
	["Glacier1_Base_Pack/hellock"] = { damage = 1200, maxReserve = 60, penetration = 12.5, collateral = 5 },
	["Glacier1_Base_Pack/M-14"] = { damage = 110, maxReserve = 120, penetration = 5, collateral = 2 },
	["Glacier1_Base_Pack/M1897_Trench_Gun"] = { damage = 50, maxReserve = 56, penetration = 5, collateral = 2 },
	["Glacier1_Base_Pack/M1911"] = { damage = 30, maxReserve = 80 },
	["Glacier1_Base_Pack/M4A1"] = { damage = 42, maxReserve = 270 },
	["Glacier1_Base_Pack/mp40"] = { damage = 55, fireRate = 550, magSize = 32, maxReserve = 192 },
	["Glacier1_Base_Pack/negev"] = { damage = 55, maxReserve = 600 },
	["Glacier1_Base_Pack/Railgun"] = { damage = 2500, maxReserve = 30, reloadTime = 1, penetration = 100, collateral = 8, ["charge.minimum"] = 0.25 },
	["Glacier1_Base_Pack/RPG-7"] = { damage = 1200, maxReserve = 20, ["projectile.explode.damage"] = 700,
		["projectile.explode.radius"] = 60, ["projectile.explode.selfDamage"] = 0.05 },
	["Glacier1_Base_Pack/USP"] = { damage = 40, maxReserve = 108 },
}
