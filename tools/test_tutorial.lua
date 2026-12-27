-- The first steps a new player is shown (GlacierModules/Tutorial): which, in what order,
-- once each, and what a pack makes of them. lua5.1 tools/test_tutorial.lua <repo>
local root = arg[1] or "."
local T = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/Tutorial.luau"))()
local n, bad = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end

local KEYS = { togglemenu = "M", slot1 = "1", slot2 = "2", ["+sprint"] = "Shift", ["+jump"] = "Space", ["+duck"] = "C", ["+hotbarwheel"] = "L1", dpad = "D-pad", buttonr3 = "R3", camlock = "Ctrl", ["+use"] = "E" }
local function mark(c) return KEYS[c] end
local function world(over)
	local c = { menu = false, used = {}, ways = { { command = "drop" } }, v = { sv_hotbar = true, sv_camera_zoom = true }, by = "keys", third = false, thirdWas = false }
	for k, v in pairs(over or {}) do c[k] = v end
	return c
end
-- Run through them all; `act(c, at)` is what the player does with a card. Gives the ids in order.
local function through(c, act, saved, seconds)
	local run, out, how = T.New(), {}, {}
	saved = saved or "-"
	for _ = 1, (seconds or 400) * 10 do
		local up = not c.menu
		local what = T.Step(run, 0.1, up, T.Seen(saved), c, mark)
		if what == "new" then
			table.insert(out, run.at)
		elseif what then
			how[run.at.id] = what
			saved = T.Mark(saved, run.at.id)
			c.menu, c.running = false, false
		elseif run.at and not run.over and run.shown > 3 and act then
			act(c, run.at)
		end
	end
	return out, saved, how
end
local function ids(list) local o = {} for i, at in ipairs(list) do o[i] = at.id end return table.concat(o, " ") end

-- SOMEONE WHO DOES AS THEY ARE TOLD, on a keyboard.
local function good(c, at)
	if at.id == "menu" then c.menu = true end
	if at.id == "dial" then c.used.drop = true end
	if at.id == "hotbar" then c.used.slot2 = true end
	if at.id == "zoom" then c.third = true end
	if at.id == "look" then c.turned = true end
	if at.id == "run" then c.running = true end
end
local list, saved, how = through(world(), good)
check(ids(list) == "menu dial hotbar zoom look run", "in order: " .. ids(list))
check(list[5].more == "Ctrl locks the camera behind you, and lets it go again.", "the lock's key: " .. tostring(list[5].more))
for id, what in pairs(how) do check(what == "done", id .. " is done, not waited out") end
check(list[1].text == "Press M for the main menu", "with the key on it: " .. tostring(list[1].text))
check(list[1].n == 1 and list[1].of == 5 and list[6].n == 6 and list[6].of == 6, "1 of 5 to 6 of 6")
check(#(through(world(), good, saved)) == 0, "never twice")
-- SOMEONE WHO DOES NOTHING: they go by themselves, and are had all the same.
list, saved, how = through(world())
check(ids(list) == "menu dial hotbar zoom run", "waited out: " .. ids(list))
check(ids((through(world({ third = true }), nil, saved))) == "look", "looking round waits until they are out of their eyes")
check(ids((through(world({ third = true, v = { sv_hotbar = true, sv_camera_zoom = true, cl_camera_free = false } }), nil, saved))) == "", "and is not told where it is locked")
check(how.menu == "read" and #(through(world(), nil, saved)) == 0, "waited out counts as seen")
-- NOT WHILE A MENU OR DEATH IS OVER IT, and its time does not run then.
do
	local run, c = T.New(), world()
	check(T.Step(run, 0.1, false, {}, c, mark) == nil and run.at == nil, "nothing comes up under a menu")
	T.Step(run, 0.1, true, {}, c, mark)
	for _ = 1, 2000 do T.Step(run, 0.1, false, {}, c, mark) end
	check(run.at and run.at.id == "menu" and run.shown == 0, "and one that is up waits")
end
-- WHAT IS NOT HERE IS NOT TAUGHT: no dial, no inventory, no zoom.
list = through(world({ ways = {}, v = {} }), good)
check(ids(list) == "menu run", "no dial, bar or zoom: " .. ids(list))
KEYS["+duck"] = nil
check(ids((through(world({ ways = {}, v = {} }), good))) == "menu", "a key on nothing is not taught")
KEYS["+duck"] = "C"
-- ...AND COMES LATER, where it is.
list = through(world(), good, "menu run")
check(ids(list) == "dial hotbar zoom look" and list[1].n == 2, "the rest in another game: " .. ids(list))
-- A CONTROLLER, AND A PHONE.
list = through(world({ by = "pad" }), good)
check(ids(list) == "menu dial hotbar zoom run" and list[4].text == "Press R3 to step the camera out", "on a controller: " .. ids(list))
check(ids((through(world({ by = "pad", v = { sv_hotbar = true, sv_camera_zoom = true, cl_camera_zoom_stick = false } }), good))) == "menu dial hotbar run", "not a stick that does not zoom")
KEYS.togglemenu, KEYS.thirdperson = "MENU", "VIEW"
list = through(world({ by = "touch" }), good)
check(ids(list) == "menu dial hotbar zoom run" and list[1].text == "Press MENU for the main menu" and list[4].text == "VIEW steps the camera out", "on a phone: " .. ids(list))
KEYS.togglemenu, KEYS.thirdperson = "M", nil

-- A PACK'S OWN.
T.Set("Ice", { skip = { "run" }, steps = {
	{ key = "hello", title = "HELLO", text = "Hello", first = true, stays = 3 },
	{ key = "sell", title = "THE BELT", text = "Hold {+use}", done = function(c) return c.used["+use"] end },
	{ key = "broken", title = "BROKEN", text = "x", when = function() error("no") end },
} })
list, saved = through(world(), function(c, at) good(c, at) if at.step.key == "sell" then c.used["+use"] = true end end)
check(#list == 7 and list[1].step.key == "hello" and list[2].id == "menu" and list[7].step.key == "sell", "a pack's, before and after: " .. ids(list))
check(list[7].text == "Hold E" and #list[7].id == 5, "saved short: " .. list[7].id)
check(#(through(world(), good, saved)) == 0, "a pack's are not shown twice either")
T.Set("Ice", { skip = true })
check(ids((through(world(), good))) == "", "none of the engine's")
T.Set("Ice", nil)
check(#T.List() == 6, "the pack gone, the engine's are back")
check(not pcall(T.Set, "Ice", { steps = { { key = "x" } } }), "one without words is refused")
-- WHAT IS SAVED fits, whatever many packs there are; the engine's never go.
local s = "-"
for _, step in ipairs(T.STEPS) do s = T.Mark(s, step.key) end
for i = 1, 200 do s = T.Mark(s, "~" .. ("%04d"):format(i)) check(#s <= T.ROOM, "room for it") end
local seen = T.Seen(s)
for _, step in ipairs(T.STEPS) do check(seen[step.key], step.key .. " is kept") end
check(seen["~0200"] and not seen["~0001"], "the packs' oldest go first")
check(T.Mark("menu dial", "menu") == "menu dial", "once")
print(("tutorial: %d checks, %d failed"):format(n, bad))
