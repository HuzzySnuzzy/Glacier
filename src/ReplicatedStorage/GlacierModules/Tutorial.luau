-- ModuleScript: ReplicatedStorage/GlacierModules/Tutorial
-- THE FIRST STEPS a new player is shown, one card at a time (Player/Welcome draws them):
-- the main menu, the dial, what they carry, the camera, getting about. Each once per
-- player, ever: which they have had is kept with their settings (cl_tutorial_seen).
--
-- A PACK HAS STEPS OF ITS OWN, after these (client):
--
--   Glacier.Tutorial("MyPack", {
--       steps = {
--           { key = "sell", title = "THE BELT",      its name for good: not shown twice
--             text = "Hold {+use} by the belt.",     one line. {command}: the key or button it
--                                                    is on; not on any, the step is left out.
--                                                    Or { keys = , pad = , touch = }
--             more = "What is on it is sold.",       two lines, small, under it
--             done = function(c) return ... end,     they have done it: on to the next
--             when = function(c) return ... end,     whether it is any use here (else it waits)
--             point = function() return gui end,     a GuiObject to put a ring round
--             stays = 20,                            seconds it is up at most
--             first = true },                        before the engine's own
--       },
--       skip = { "hotbar" },                         of the engine's: menu, dial, hotbar,
--                                                    zoom, look, run. Or true: none of them
--   })
--
-- `c`, what done and when are told: { menu, used = { [command] = true } since the step
-- came up, ways = the dial's four, v = Config.Values, state = Player/State, by = "keys",
-- "pad" or "touch", third = scrolled out of their eyes, turned = turning a loose
-- camera (Player/FreeLook), shown = seconds it has been up }.
--
-- sv_tutorial 0: none in this game. Plain Lua, no Roblox: tools/test_tutorial.lua.

local Tutorial = {}

Tutorial.LEAST = 1.2       -- seconds a card is up at the very least
Tutorial.STAYS = 20        -- and at most, unless it says otherwise
Tutorial.GAP = 0.9         -- between one done and the next
Tutorial.ROOM = 190        -- letters there is room for in what is saved

local function on(value) return value == true or (type(value) == "number" and value ~= 0) end

Tutorial.STEPS = {
	{ key = "menu", title = "THE MAIN MENU", stays = 45,
		text = "Press {togglemenu} for the main menu",
		more = "Friends, controls and every setting are in there. The same again closes it.",
		done = function(c) return c.menu == true end },
	{ key = "dial", title = "THE DIAL", stays = 24, ways = true, point = "dial",
		text = { keys = "The dial shows your quick actions:", pad = "The dial is your {dpad}:", touch = "Tap a mark on the dial:" },
		more = "It also counts what you have left of whatever you are holding.",
		when = function(c) return #c.ways > 0 end,
		done = function(c)
			for _, way in ipairs(c.ways) do if c.used[way.command] then return true end end
			return false
		end },
	{ key = "hotbar", title = "WHAT YOU CARRY", point = "hotbar",
		text = { keys = "Take things up with {slot1}, {slot2} and so on", pad = "Hold {+hotbarwheel} and pick with the right stick", touch = "Tap a box to take it up" },
		more = "Everything you have is in the boxes along the bottom. The one in your hands is lit.",
		when = function(c) return on(c.v.sv_hotbar) and c.carried ~= false end,
		done = function(c)
			for command in pairs(c.used) do
				if string.find(command, "^slot%d") or command == "invnext" or command == "invprev" or command == "+hotbarwheel" then return true end
			end
			return c.slot ~= nil and c.slot ~= c.slotWas
		end },
	{ key = "zoom", title = "THE CAMERA",
		text = { keys = "Scroll to see yourself, and to come back in", pad = "Press {buttonr3} to step the camera out", touch = "{thirdperson} steps the camera out" },
		more = "All the way in, you look out of your own eyes.",
		when = function(c) return on(c.v.sv_camera_zoom) and (c.by ~= "pad" or c.v.cl_camera_zoom_stick ~= false) end,
		done = function(c) return c.third ~= c.thirdWas end },
	-- (Only scrolled out, where there is something to look round.)
	{ key = "look", title = "LOOKING ROUND",
		text = "Hold the right mouse button to look round yourself",
		more = "{camlock} locks the camera behind you, and lets it go again.",
		when = function(c)
			return c.by == "keys" and c.third == true and on(c.v.sv_camera_zoom) and c.v.sv_camera_zoom_free ~= false and c.v.cl_camera_free ~= false
		end,
		done = function(c) return c.used.camlock == true or (c.turned == true and (c.shown or 0) > 2) end },
	{ key = "run", title = "GETTING ABOUT", stays = 16,
		text = { keys = "{+sprint} runs, {+jump} jumps, {+duck} crouches", pad = "{+sprint} runs, {+jump} jumps, {+duck} crouches", touch = "Push the stick all the way to run" },
		more = "Hold crouch to lie down. Any of these can go on another key: Options > Controls.",
		done = function(c) return c.running == true end },
}

--=====================================================================
-- WHICH THERE ARE
--=====================================================================

local packs = {}           -- { owner, spec }

function Tutorial.Set(owner, spec)
	for i = #packs, 1, -1 do if packs[i].owner == owner then table.remove(packs, i) end end
	if spec == nil then return end
	if type(spec) ~= "table" then error("[Glacier] Tutorial: a table, or nil to take it away", 3) end
	for i, step in ipairs(spec.steps or {}) do
		if type(step) ~= "table" or type(step.key) ~= "string" or type(step.title) ~= "string" or step.text == nil then
			error(("[Glacier] Tutorial: step %d of %s needs a key, a title and a text"):format(i, tostring(owner)), 3)
		end
	end
	table.insert(packs, { owner = owner, spec = spec })
end

-- What a pack's step is saved as: short, however long its name.
local function short(owner, key)
	local sum = 0
	for ch in string.gmatch(owner .. "/" .. key, ".") do sum = (sum * 131 + string.byte(ch)) % 1679616 end   -- (36 ^ 4)
	local out = ""
	for _ = 1, 4 do
		local d = sum % 36
		out = string.char(d < 10 and 48 + d or 87 + d) .. out
		sum = (sum - d) / 36
	end
	return "~" .. out
end

-- All of them now, in order: { id, step }.
function Tutorial.List()
	local first, out, last, skip = {}, {}, {}, {}
	for _, pack in ipairs(packs) do
		local s = pack.spec.skip
		if s == true then
			for _, step in ipairs(Tutorial.STEPS) do skip[step.key] = true end
		end
		for _, key in ipairs(type(s) == "table" and s or {}) do skip[key] = true end
		for _, step in ipairs(pack.spec.steps or {}) do
			table.insert(step.first and first or last, { id = short(pack.owner, step.key), step = step })
		end
	end
	for _, at in ipairs(first) do table.insert(out, at) end
	for _, step in ipairs(Tutorial.STEPS) do
		if not skip[step.key] then table.insert(out, { id = step.key, step = step }) end
	end
	for _, at in ipairs(last) do table.insert(out, at) end
	return out
end

--=====================================================================
-- WHICH THEY HAVE HAD
--=====================================================================

function Tutorial.Seen(saved)
	local out = {}
	for id in string.gmatch(tostring(saved or ""), "[%w~_]+") do out[id] = true end
	return out
end

function Tutorial.Mark(saved, id)
	local list, have = {}, {}
	for at in string.gmatch(tostring(saved or ""), "[%w~_]+") do
		if not have[at] then have[at] = true table.insert(list, at) end
	end
	if not have[id] then table.insert(list, id) end
	-- (Too many: the packs' oldest go, never the engine's.)
	local text = table.concat(list, " ")
	while #text > Tutorial.ROOM do
		local gone = nil
		for i, at in ipairs(list) do if string.sub(at, 1, 1) == "~" and at ~= id then gone = i break end end
		if not gone then break end
		table.remove(list, gone)
		text = table.concat(list, " ")
	end
	return text
end

--=====================================================================
-- WHAT IT SAYS
--=====================================================================

-- `mark(command)`: the key or button it is on, as it is to be shown, or nil. nil when
-- one of them is on none: there is nothing to tell them to press.
function Tutorial.Say(text, by, mark)
	if type(text) == "function" then text = text(by) end
	if type(text) == "table" then text = text[by] or text.keys end
	if type(text) ~= "string" then return nil end
	local missing = false
	local out = string.gsub(text, "{([^}]+)}", function(command)
		local at = mark(command)
		if not at then missing = true end
		return at or ""
	end)
	if missing then return nil end
	return out
end

--=====================================================================
-- FROM ONE TO THE NEXT
--=====================================================================
-- run = Tutorial.New(); every frame Tutorial.Step(run, dt, up, seen, c, mark):
--   up     a card may be on the screen (alive, no menu over the game)
--   seen   Tutorial.Seen(...) of now
--   gives  "new" (run.at = { id, step, text, more, n, of } came up), "done" (they did it) or
--          "read" (it has been up long enough) of run.at, whose id is to be marked; or nil
-- run.at stays a moment (GAP) after "done", with run.over set; then it is nil.

function Tutorial.New() return { at = nil, over = nil, shown = 0 } end

local function fits(step, c)
	if not step.when then return true end
	local ok, yes = pcall(step.when, c)
	return ok and yes and true or false
end

function Tutorial.Step(run, dt, up, seen, c, mark)
	if run.over then
		run.over = run.over - dt
		if run.over > 0 then return nil end
		run.over, run.at = nil, nil
	end
	if run.at then
		c.shown = run.shown
		local step = run.at.step
		-- (Done with a menu over it counts: that is how the first one is.)
		local ok, did = pcall(step.done or function() return false end, c)
		if ok and did and run.shown > 0 then
			run.over = Tutorial.GAP
			return "done"
		end
		if not up then return nil end
		run.shown = run.shown + dt
		if run.shown >= math.max(tonumber(step.stays) or Tutorial.STAYS, Tutorial.LEAST) then
			run.over = 0
			return "read"
		end
		return nil
	end
	if not up then return nil end
	local new, of, n = nil, 0, 0
	for _, at in ipairs(Tutorial.List()) do
		if fits(at.step, c) then
			local text = Tutorial.Say(at.step.text, c.by, mark)
			if text then
				of = of + 1
				if not new and not seen[at.id] then
					new = { id = at.id, step = at.step, text = text, more = Tutorial.Say(at.step.more, c.by, mark) }
					n = of
				end
			end
		end
	end
	if not new then return nil end
	new.n, new.of = n, of
	run.at, run.shown = new, 0
	c.used, c.slotWas, c.thirdWas = {}, c.slot, c.third
	return "new"
end

return Tutorial
