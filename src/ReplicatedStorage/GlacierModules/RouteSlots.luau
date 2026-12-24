-- ModuleScript: ReplicatedStorage.GlacierModules.RouteSlots
--
-- SO MANY ROUTES AT ONCE, server-wide (NPCServer): each one being worked out
-- has a slot, and an NPC that finds none free asks again. A slot ALWAYS comes
-- back: when the route is in, when working it out went wrong, and after LATE
-- seconds if it never answers at all (the map taken away under it). One that
-- did not would be gone for good, and with the last of them so would every
-- NPC's way anywhere: all of them standing still.
--
--   local slots = RouteSlots.New(6, task.delay)
--   slots:Free()                 is there one?
--   slots:Run(who, flag, fn)     takes one and calls fn (which may wait) ->
--                                true, what it returned; or false, the error.
--                                who[flag] is set meanwhile, if given.
--
-- (No Roblox in here: tools/test_routeslots.lua.)

local RouteSlots = {}
RouteSlots.__index = RouteSlots

RouteSlots.LATE = 5

function RouteSlots.New(most, delay)
	return setmetatable({ most = most, busy = 0, delay = delay }, RouteSlots)
end

function RouteSlots:Free()
	return self.busy < self.most
end

function RouteSlots:Run(who, flag, fn)
	local mine, back = {}, false
	self.busy = self.busy + 1
	if flag then who[flag] = mine end
	local function done()
		if back then return end
		back = true
		self.busy = self.busy - 1
		-- (Only if it is still this one's: another may be under way by now.)
		if flag and who[flag] == mine then who[flag] = nil end
	end
	self.delay(RouteSlots.LATE, done)
	local ok, result = pcall(fn)
	done()
	return ok, result
end

return RouteSlots
