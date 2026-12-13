-- ModuleScript: Zombies/Sounds -- the pack's own sound keys (SoundKeys'
-- shape; merged on the server and every client at install).
--
-- fire_upgraded: an upgraded gun's shot (the Upgrader's, unless Loot or the
-- gun names another), heard by you and everyone near. Dev Tools' Hooks tab
-- (Zombies, Upgrader) writes this file when a shot is given as an id:
-- fire_upgraded for every upgraded gun, fire_upgraded_<gun> for one.
return {
	fire_upgraded = { ids = { "rbxassetid://10998895498" }, volume = 0.85, range = 300 },
}
