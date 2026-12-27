-- System: Tycoon
--
-- What players see of a tycoon (the client half): the money, the names and prices
-- over their buttons, the blocks coming down every line, what goes up as it is
-- bought. The game itself is the mode (Gamemodes/Tycoon). It shows itself while there
-- is one (ReplicatedStorage.TycoonGame).
--
-- Rules and Read, beside it, are the mode's and Glacier Dev Tools' too.
return {
	Client = function(ctx)
		require(script:WaitForChild("Client")).Start(ctx)
	end,
}
