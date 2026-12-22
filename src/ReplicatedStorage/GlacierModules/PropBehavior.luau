-- ModuleScript: ReplicatedStorage.GlacierModules.PropBehavior
--
-- A PART OR MODEL THAT DOES SOMETHING, IN ITS OWN CODE. A ModuleScript
-- named `Behavior` inside a thing tagged Destructible or GlacierUse is run
-- by the engine at the moments that matter to it:
--
--   return {
--       server = {
--           Init      = function(ctx) end,   -- once, when its map loads
--           OnUse     = function(ctx) end,   -- +use pressed on it (GlacierUse)
--           OnDamaged = function(ctx) end,   -- hit (Destructible); return a number to change the damage
--           OnBreak   = function(ctx) end,   -- health at 0; return false to skip the built-in break
--           OnRepair  = function(ctx) end,   -- whole again after RespawnTime
--       },
--       client = {
--           OnUse     = function(ctx) end,   -- on the presser's own screen: a UI, a sound
--       },
--   }
--
-- The same server/client split an item's module has (ItemRegistry): the
-- server table is the one that may change the world. The module sits in the
-- map, so it is required on BOTH sides -- keep anything server-only inside
-- the server functions, not at its top level. docs/PROPS.md has what ctx
-- carries; Glacier Dev Tools adds one from a template (Tag tab: Add script).

local PropBehavior = {}

PropBehavior.MODULE = "Behavior"

local cache = setmetatable({}, { __mode = "k" })   -- [ModuleScript] = table | false

function PropBehavior.ModuleOf(inst)
	local module = inst and inst:FindFirstChild(PropBehavior.MODULE)
	if module and module:IsA("ModuleScript") then return module end
	return nil
end

-- The module's table, required once per module (a reloaded map is new
-- modules, so new code is picked up with it). nil when there is none or it
-- does not load -- which is said once, with where.
function PropBehavior.Of(inst)
	local module = PropBehavior.ModuleOf(inst)
	if not module then return nil end
	local def = cache[module]
	if def == nil then
		local ok, result = pcall(require, module)
		if ok and type(result) == "table" then
			def = result
		else
			warn(("[Behavior] %s did not load: %s"):format(module:GetFullName(),
				ok and "it should return a table" or tostring(result)))
			def = false
		end
		cache[module] = def
	end
	return def or nil
end

-- Calls side.hook(ctx) when there is one. Returns ran, result: ran is false
-- when there is no such hook or it errored (the error is reported, with the
-- thing it belongs to, and goes no further).
function PropBehavior.Call(inst, side, hook, ctx)
	local def = PropBehavior.Of(inst)
	local tbl = def and def[side]
	local fn = type(tbl) == "table" and tbl[hook] or nil
	if type(fn) ~= "function" then return false, nil end
	local ok, result = pcall(fn, ctx)
	if not ok then
		warn(("[Behavior] %s %s.%s errored: %s"):format(inst:GetFullName(), side, hook, tostring(result)))
		return false, nil
	end
	return true, result
end

return PropBehavior
