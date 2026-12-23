-- System: Multiplayer
--
-- Only what players see of a match (the client half): the rules are the
-- game modes (Gamemodes/), which the engine runs. It shows itself while
-- there is a match (ReplicatedStorage.MultiplayerMatch).
return {
	Client = function(ctx)
		require(script:WaitForChild("Client")).Start(ctx)
	end,
}
