-- ModuleScript: OnlyFor
-- CONTENT FOR SOME PLAYERS ONLY (docs/PACKS.md, "Only for some players"): an
-- attachment, a camo or a map shown to, and usable by, only the players it
-- names, by UserId. Everyone else never sees it listed, and the server
-- refuses it.
--
--   a module's table:  onlyFor = { 32358526 }   or   onlyFor = "examples"
--   an Instance:       attribute OnlyFor = "32358526, 1234"   or   "examples"
--
-- "examples" is the engine's own examples -- its built-in attachments and
-- camos, the Zombies test map: the players in EXAMPLES below.

local OnlyFor = {}

-- Who sees the engine's own examples.
OnlyFor.EXAMPLES = { 32358526 }

-- THE DEVELOPERS: the mod menu is always theirs, at its top level, with
-- sv_cheats and sv_modmenu off (ModMenuServer; the console lets what the
-- menu runs for them past the cheat lock).
OnlyFor.DEVELOPERS = { 32358526 }

-- Whether `who` (a Player or a UserId) is one of them.
function OnlyFor.IsDeveloper(who)
	local id = (typeof(who) == "Instance" and who:IsA("Player")) and who.UserId or tonumber(who)
	if not id then return false end
	for _, dev in ipairs(OnlyFor.DEVELOPERS) do
		if dev == id then return true end
	end
	return false
end

-- The UserIds a spec names, as a set; nil for everyone.
function OnlyFor.Ids(spec)
	if spec == nil or spec == false or spec == "" then return nil end
	local out = {}
	local function add(v)
		if v == "examples" or v == true then
			for _, id in ipairs(OnlyFor.EXAMPLES) do out[id] = true end
		else
			local n = tonumber(v)
			if n then out[n] = true end
		end
	end
	if type(spec) == "table" then
		for _, v in ipairs(spec) do add(v) end
	elseif type(spec) == "string" then
		for part in string.gmatch(spec, "[^,%s]+") do add(part) end
	else
		add(spec)
	end
	return out
end

-- A thing's spec: a table's `onlyFor`, an Instance's OnlyFor attribute.
function OnlyFor.Of(thing)
	if type(thing) == "table" then return thing.onlyFor end
	if typeof(thing) == "Instance" then return thing:GetAttribute("OnlyFor") end
	return nil
end

-- Whether `who` (a Player, or a UserId) may see and use `thing`.
function OnlyFor.Allows(who, thing)
	local ids = OnlyFor.Ids(OnlyFor.Of(thing))
	if not ids then return true end
	local id = nil
	if typeof(who) == "Instance" and who:IsA("Player") then id = who.UserId else id = tonumber(who) end
	return id ~= nil and ids[id] == true
end

-- Whether anyone in the server may: a map the server picks by itself.
function OnlyFor.AnyoneHere(thing)
	if not OnlyFor.Ids(OnlyFor.Of(thing)) then return true end
	for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
		if OnlyFor.Allows(p, thing) then return true end
	end
	return false
end

return OnlyFor
