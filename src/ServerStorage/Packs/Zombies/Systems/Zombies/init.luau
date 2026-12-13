-- System: Zombies
--
-- Only the HUD lives here (the client half): the rules are the Zombies game
-- mode (Gamemodes/Zombies), which the engine runs with `gamemode Zombies`.
-- The HUD shows itself while ReplicatedStorage's ZombiesActive is true.
return {
	Client = function(ctx)
		require(script:WaitForChild("Client")).Start(ctx)
	end,
}
