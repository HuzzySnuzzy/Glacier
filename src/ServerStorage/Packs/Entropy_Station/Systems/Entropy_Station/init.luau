-- System: Entropy_Station
--
-- Started by the engine (PackServer on the server, Player/PackSystems on
-- each client); see docs/PACKS.md for how a pack's systems run, and
-- docs/ENTROPY_STATION.md for what this one does. The halves live in their own
-- modules so neither VM ever loads the other's code.
--
-- WaitForChild, not script.Client: a pack loaded mid-game reaches a client
-- in pieces, and this module can be there before the halves under it are.
return {
	Server = function(ctx)
		require(script:WaitForChild("Server")).Start(ctx)
	end,
	Client = function(ctx)
		require(script:WaitForChild("Client")).Start(ctx)
	end,
}
