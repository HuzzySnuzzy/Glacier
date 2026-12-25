-- ModuleScript: Zombies/Sounds -- the pack's own sound keys (SoundKeys'
-- shape; merged on the server and every client at install).
--
-- fire_upgraded: an upgraded gun's shot (the Upgrader's, unless Loot or the
-- gun names another), heard by you and everyone near. Dev Tools' Hooks tab
-- (Zombies, Upgrader) writes this file when a shot is given as an id:
-- fire_upgraded for every upgraded gun, fire_upgraded_<gun> for one.
--
-- The rest are the mode's: zombie_growl (each zombie now and then),
-- zombie_bite (a zombie's hit, and its swipe through a window), and the
-- round start (on every screen), a purchase (anything bought) and a door's
-- debris clearing; zombies_egg, the easter egg's (a part of it done, a
-- hidden song's egg found); zombies_box_gone, the mystery box leaving for
-- somewhere else. zombies_shield_block and zombies_shield_break:
-- the shield taking a blow, and giving out (Shield). `speed` is the playback speed, `eq` an equalizer's gains
-- in dB, as Studio's PlaybackSpeed and EqualizerSoundEffect.
return {
	fire_upgraded = { ids = { "rbxassetid://10998895498" }, volume = 0.85, range = 300 },
	zombie_growl = { ids = { "rbxassetid://129294628821291", "rbxassetid://130156156621885", "rbxassetid://106129958887908" }, volume = 0.75, range = 80 },
	zombie_bite = { ids = { "rbxassetid://186580721", "rbxassetid://79777687180289", "rbxassetid://117770793603412" }, volume = 0.9, range = 60 },
	zombies_round_start = { ids = { "rbxassetid://1838029764" }, volume = 0.8, range = 1 },
	zombies_purchase = { ids = { "rbxassetid://87123900728301" }, volume = 0.8, range = 50 },
	zombies_egg = { ids = { "rbxassetid://91344957998781" }, volume = 0.9, range = 70 },
	zombies_box_gone = { ids = { "rbxassetid://88953322380025" }, volume = 4.5, range = 120 },
	zombies_door = { ids = { "rbxassetid://73307031750307" }, volume = 0.9, range = 90, speed = 0.35,
		eq = { low = -8.9, mid = 0, high = 0 } },
	zombies_shield_block = { ids = { "rbxassetid://98609496290942", "rbxassetid://93157546246483", "rbxassetid://110295421669790" },
		volume = 0.8, range = 60, speed = 0.8 },
	zombies_shield_break = { ids = { "rbxassetid://73307031750307" }, volume = 1, range = 80, speed = 0.6 },
}
