-- System: Survival
--
-- Started by the engine (PackServer on the server, Player/PackSystems on
-- each client); see docs/PACKS.md for how a pack's systems run, and
-- docs/SURVIVAL.md for what this one does. The halves live in their own
-- modules so neither VM ever loads the other's code.
return {
	Server = function(ctx)
		require(script.Server).Start(ctx)
	end,
	Client = function(ctx)
		require(script.Client).Start(ctx)
	end,
}
