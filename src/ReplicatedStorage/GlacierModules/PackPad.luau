-- ModuleScript: ReplicatedStorage/GlacierModules/PackPad
-- WHAT A PACK HAS ON THE D-PAD, and on the instrument in the corner that shows it
-- (Player/CoreDial), on the client:
--
--   local pad = Glacier.DPad("MyPack", {
--       left = {
--           command = "mypack_home",       its name: in Settings > Controls, and `bind`
--           label = "My Pack: Go Home", key = "z",      its key on a keyboard
--           press = function() end, release = function() end,
--           icon = "home",                 a piece of the skin (icon_home), one of the
--                                          instrument's own (scores, person, drop, torch,
--                                          inspect, classes, bomb, bag, spare), an id of
--                                          yours; or a list: the first there is
--           state = function() end,        { use, on, count, colour }: whether it would do
--                                          anything, whether it is on, a number by it
--       },
--       down = { command = "drop" },       one of the engine's, or a bind of a player's
--       up = ..., right = ...,             (a way that is not here is as it was)
--       look = { sheet, pieces, slices },  the instrument in your own pictures: steel.png's
--                                          (GlacierModules/SteelImages), redrawn; what is
--                                          not in `pieces` is where it is on that one
--       show = function() end,             on the counters, in place of the gun's rounds:
--                                          { have, of, name, warn = "low" or "out",
--                                            rounds = { Color3, ... }, round = a piece }
--       middle = function() end,           over the compass: { icon, colour }; or a count
--                                          down: { till = game time, long, colour }
--   })
--   pad.Set("down", { ... })               that way does something else from now on
--   pad.Remove()                           the d-pad as it was
--
-- A player's own binds are left alone: a button they chose for something stays that
-- (Input.Overlay), and each of yours can be put on another.

local UiSkin = require(script.Parent:WaitForChild("UiSkin"))

local PackPad = {}

local WAYS = { up = "dpadup", down = "dpaddown", left = "dpadleft", right = "dpadright" }
local now = nil                -- { owner, spec, ways, skin }
local known = {}               -- commands made: [command] = the way of `now` it is for
local version = 0

-- (Its number goes up whenever something has changed.)
function PackPad.Now() return now, version end

local function lay(Input)
	version = version + 1
	local over = nil
	for way, what in pairs(now and now.ways or {}) do
		over = over or {}
		over[WAYS[way]] = what.command
	end
	Input.Overlay(over)
end

local function define(Input, what)
	known[what.command] = what
	if type(what.press) ~= "function" and type(what.release) ~= "function" then return end
	-- (Made once; what it does is whatever it is for by then.)
	local function call(which)
		return function()
			local at = known[what.command]
			local fn = now and at and at[which]
			if fn then fn() end
		end
	end
	pcall(Input.DefineCommand, what.command, {
		label = what.label or what.command, order = what.order or 43, onPress = call("press"), onRelease = call("release"),
	}, what.key)
end

function PackPad.New(Input, owner, spec)
	spec = spec or {}
	local mine = { owner = owner, spec = spec, ways = {}, skin = UiSkin.Of(spec.look) }
	local pad = {}
	local function set(way, what)
		if not WAYS[way] then error("[Glacier] DPad: up, down, left or right, not " .. tostring(way), 3) end
		if what ~= nil and (type(what) ~= "table" or type(what.command) ~= "string") then error("[Glacier] DPad: " .. way .. " needs { command = ... }", 3) end
		mine.ways[way] = what
		if what then define(Input, what) end
	end
	for way in pairs(WAYS) do if spec[way] then set(way, spec[way]) end end
	now = mine
	lay(Input)
	function pad.Set(way, what)
		set(way, what)
		if now == mine then lay(Input) end
	end
	function pad.Remove()
		if now ~= mine then return end
		now = nil
		lay(Input)
	end
	return pad
end

-- Which of its own ways `command` is for: what it looks like, and how it is doing.
function PackPad.Of(command)
	for _, what in pairs(now and now.ways or {}) do
		if what.command == command then return what end
	end
	return nil
end

return PackPad
